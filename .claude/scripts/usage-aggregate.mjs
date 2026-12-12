#!/usr/bin/env node
// Claude Code のセッション履歴 (JSONL) から、期間内のトークンの使用量を集計する。
// I/O (fs, argv, 時刻, stdout) は main に置き、集計と整形は純粋関数にする。
// 実行: node usage-aggregate.mjs --since <ISO 8601> [--until <ISO 8601>] [--root <dir>] [--top 15]
// マシンの間で結果を比較するときは、--since と --until に同じ時刻を指定する。
import { readdirSync, readFileSync, realpathSync, statSync } from "fs";
import { homedir } from "os";
import { join, sep } from "path";
import { fileURLToPath } from "url";
import { parseArgs } from "util";

const DAY_MS = 24 * 60 * 60 * 1000;
const RECORD_MARKERS = ['"type":"assistant"', '"type":"ai-title"', '"type":"api-request"'];
const TITLE_WIDTH = 28;

const safeJson = (line) => {
  try {
    return JSON.parse(line);
  } catch {
    return undefined;
  }
};

const isDefined = (value) => {
  return value !== undefined;
};

const hasMarker = (line) => {
  return RECORD_MARKERS.some((marker) => line.includes(marker));
};

// JSON.parse の対象を、集計に使う種類の行だけに絞る (1 行が数 MB の記録があるため)。
const parseRecords = (text) => {
  return text.split("\n").filter(hasMarker).map(safeJson).filter(isDefined);
};

/**
 * 履歴のルートからの相対パスを、セッションの ID とサブエージェントかどうかに変換する。
 * <project>/<session>.jsonl か <project>/<session>/subagents/agent-*.jsonl を想定する。
 */
export const toFileInfo = (relativePath) => {
  const parts = relativePath.split(sep);

  return {
    relativePath,
    session: (parts[1] ?? "").replace(/\.jsonl$/, ""),
    isSubagent: parts.includes("subagents"),
  };
};

const toUsage = (file, home) => {
  return (record) => {
    const usage = record.message?.usage;
    const id = record.message?.id;

    if (record.type !== "assistant" || usage === undefined || id === undefined) {
      return undefined;
    }

    return {
      id,
      at: Date.parse(record.timestamp),
      model: record.message.model ?? "unknown",
      effort: record.effort ?? "-",
      cwd: (record.cwd ?? "unknown").replace(home, "~"),
      session: file.session,
      thread: file.isSubagent || record.isSidechain === true ? "subagent" : "main",
      input: usage.input_tokens ?? 0,
      cacheWrite: usage.cache_creation_input_tokens ?? 0,
      cacheRead: usage.cache_read_input_tokens ?? 0,
      output: usage.output_tokens ?? 0,
    };
  };
};

const toTitle = (file) => {
  return (record) => {
    if (record.type !== "ai-title" || typeof record.aiTitle !== "string") {
      return undefined;
    }

    return [file.session, record.aiTitle];
  };
};

const toRequest = (record) => {
  if (record.type !== "api-request" || record.id === undefined) {
    return undefined;
  }

  return { id: record.id, at: Date.parse(record.timestamp), source: record.querySource ?? "unknown" };
};

/**
 * 1 ファイル分のテキストから、使用量、タイトル、API リクエストの記録を取り出す。
 */
export const extract = (text, file, home) => {
  const records = parseRecords(text);

  return {
    usages: records.map(toUsage(file, home)).filter(isDefined),
    titles: records.map(toTitle(file)).filter(isDefined),
    requests: records.map(toRequest).filter(isDefined),
  };
};

// 同じ message.id が、コンテンツのブロックごとと、再開したセッションのファイルに重複して記録されるので、最後の 1 件だけを残す。
const dedupeById = (items) => {
  return [...new Map(items.map((item) => [item.id, item])).values()];
};

const inWindow = (since, until) => {
  return (item) => item.at >= since && item.at < until;
};

/**
 * ファイルごとの抽出の結果をまとめ、重複を除いて、期間内 (since 以上、until 未満) の記録だけにする。
 */
export const aggregate = (extracted, since, until) => {
  const within = inWindow(since, until);

  return {
    usages: dedupeById(extracted.flatMap((e) => e.usages)).filter(within),
    titles: Object.fromEntries(extracted.flatMap((e) => e.titles)),
    requests: dedupeById(extracted.flatMap((e) => e.requests)).filter(within),
  };
};

const sum = (values) => {
  return values.reduce((total, value) => total + value, 0);
};

const fresh = (totals) => {
  return totals.input + totals.cacheWrite + totals.output;
};

const totalsOf = (usages) => {
  return {
    calls: usages.length,
    input: sum(usages.map((u) => u.input)),
    cacheWrite: sum(usages.map((u) => u.cacheWrite)),
    cacheRead: sum(usages.map((u) => u.cacheRead)),
    output: sum(usages.map((u) => u.output)),
  };
};

/**
 * keyOf でグループにして合計し、新規に処理したトークン (入力 + キャッシュの作成 + 出力) の多い順に並べる。
 */
export const groupTotals = (usages, keyOf) => {
  return Object.entries(Object.groupBy(usages, keyOf))
    .map(([key, group]) => ({ key, ...totalsOf(group ?? []) }))
    .toSorted((a, b) => fresh(b) - fresh(a));
};

const jstDay = (at) => {
  return new Date(at).toLocaleDateString("sv-SE", { timeZone: "Asia/Tokyo" });
};

const jstMinute = (at) => {
  return new Date(at).toLocaleString("sv-SE", { timeZone: "Asia/Tokyo" }).slice(0, 16);
};

const millions = (tokens) => {
  return (tokens / 1e6).toFixed(2);
};

const percent = (part, whole) => {
  return whole === 0 ? "-" : `${Math.round((part / whole) * 100)}%`;
};

const table = (headers, rows) => {
  const lines = [headers, headers.map(() => "---"), ...rows].map((cells) => `| ${cells.join(" | ")} |`);

  return lines.join("\n");
};

const TOTAL_HEADERS = ["回数", "新規 (M)", "新規の割合", "入力", "キャッシュ作成", "出力", "キャッシュ読み取り (M)"];

const totalCells = (totals, grandFresh) => {
  return [
    String(totals.calls),
    millions(fresh(totals)),
    percent(fresh(totals), grandFresh),
    millions(totals.input),
    millions(totals.cacheWrite),
    millions(totals.output),
    millions(totals.cacheRead),
  ];
};

const section = (title, keyHeader, groups, grandFresh) => {
  const rows = groups.map((group) => [group.key, ...totalCells(group, grandFresh)]);

  return `## ${title}\n\n${table([keyHeader, ...TOTAL_HEADERS], rows)}`;
};

const truncate = (text, width) => {
  return text.length > width ? `${text.slice(0, width)}...` : text;
};

const sessionRow = (titles, grandFresh) => {
  return ([session, usages]) => {
    const all = totalsOf(usages);
    const subagent = totalsOf(usages.filter((u) => u.thread === "subagent"));
    const models = [...new Set(usages.map((u) => u.model))].join(", ");
    const first = Math.min(...usages.map((u) => u.at));

    return {
      freshTokens: fresh(all),
      cells: [
        session.slice(0, 8),
        truncate(titles[session] ?? "-", TITLE_WIDTH),
        usages[0]?.cwd ?? "-",
        jstMinute(first),
        models,
        String(all.calls),
        millions(fresh(all)),
        percent(fresh(all), grandFresh),
        percent(fresh(subagent), fresh(all)),
        millions(all.cacheRead),
      ],
    };
  };
};

const sessionSection = (usages, titles, grandFresh, top) => {
  const rows = Object.entries(Object.groupBy(usages, (u) => u.session))
    .map(([session, group]) => [session, group ?? []])
    .map(sessionRow(titles, grandFresh))
    .toSorted((a, b) => b.freshTokens - a.freshTokens)
    .slice(0, top)
    .map((row) => row.cells);
  const headers = ["ID", "タイトル", "ディレクトリ", "開始 (JST)", "モデル", "回数", "新規 (M)", "新規の割合", "うちサブエージェント", "キャッシュ読み取り (M)"];

  return `## セッション別 (上位 ${top} 件)\n\n${table(headers, rows)}`;
};

const requestSection = (requests) => {
  const rows = Object.entries(Object.groupBy(requests, (r) => r.source))
    .map(([source, group]) => [source, (group ?? []).length])
    .toSorted((a, b) => b[1] - a[1])
    .map(([source, count]) => [source, String(count)]);

  return `## API リクエストの発生元別の件数 (使用量は記録されていない)\n\n${table(["発生元", "件数"], rows)}`;
};

/**
 * 集計の結果を Markdown の文字列にする。
 */
export const report = ({ usages, titles, requests, since, until, top }) => {
  const grand = totalsOf(usages);
  const grandFresh = fresh(grand);
  const header = [
    `# Claude Code の使用量の集計`,
    ``,
    `- 期間 (JST): ${jstMinute(since)} から ${jstMinute(until)}`,
    `- 新規 = 入力 + キャッシュの作成 + 出力 (単位は 100 万トークン)`,
    `- 合計: 回数 ${grand.calls}、新規 ${millions(grandFresh)} M、キャッシュ読み取り ${millions(grand.cacheRead)} M`,
  ].join("\n");

  return [
    header,
    section("モデル別", "モデル", groupTotals(usages, (u) => u.model), grandFresh),
    section("モデルとスレッド別", "モデル / スレッド", groupTotals(usages, (u) => `${u.model} / ${u.thread}`), grandFresh),
    section("モデルと effort 別", "モデル / effort", groupTotals(usages, (u) => `${u.model} / ${u.effort}`), grandFresh),
    section("日別 (JST)", "日", groupTotals(usages, (u) => jstDay(u.at)).toSorted((a, b) => a.key.localeCompare(b.key)), grandFresh),
    section("ディレクトリ別", "ディレクトリ", groupTotals(usages, (u) => u.cwd), grandFresh),
    sessionSection(usages, titles, grandFresh, top),
    requestSection(requests),
  ].join("\n\n");
};

const main = () => {
  const { values } = parseArgs({
    options: {
      since: { type: "string" },
      until: { type: "string" },
      root: { type: "string" },
      top: { type: "string" },
    },
  });
  const now = Date.now();
  const until = values.until === undefined ? now : Date.parse(values.until);
  const since = values.since === undefined ? until - 7 * DAY_MS : Date.parse(values.since);
  const root = values.root ?? join(homedir(), ".claude", "projects");
  const home = homedir();
  const extracted = readdirSync(root, { recursive: true })
    .filter((path) => path.endsWith(".jsonl"))
    .filter((path) => statSync(join(root, path)).mtimeMs >= since)
    .map((path) => extract(readFileSync(join(root, path), "utf8"), toFileInfo(path), home));

  process.stdout.write(`${report({ ...aggregate(extracted, since, until), since, until, top: Number(values.top ?? "15") })}\n`);
};

// symlink 経由で起動されても判定できるように realpath で比較する。
const isEntryPoint = () => {
  const argv1 = process.argv[1];

  if (argv1 === undefined) {
    return false;
  }

  try {
    return realpathSync(argv1) === fileURLToPath(import.meta.url);
  } catch {
    return false;
  }
};

if (isEntryPoint()) {
  main();
}
