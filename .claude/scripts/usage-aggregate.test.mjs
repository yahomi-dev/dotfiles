// 実行: node --test usage-aggregate.test.mjs
import assert from "node:assert/strict";
import { describe, test } from "node:test";
import { aggregate, extract, groupTotals, report, toFileInfo } from "./usage-aggregate.mjs";

const HOME = "/home/u";
const MAIN_FILE = toFileInfo("-home-u-dev-x/s1.jsonl");
const SUBAGENT_FILE = toFileInfo("-home-u-dev-x/s1/subagents/agent-a1.jsonl");
const T0 = "2026-01-10T00:00:00.000Z";
const T1 = "2026-01-11T00:00:00.000Z";
const T2 = "2026-01-12T00:00:00.000Z";
const USAGE = { input_tokens: 10, cache_creation_input_tokens: 20, cache_read_input_tokens: 30, output_tokens: 40 };

const assistantLine = ({ id, timestamp = T1, model = "model-a", usage = USAGE }) => {
  return JSON.stringify({
    type: "assistant",
    timestamp,
    cwd: `${HOME}/dev/x`,
    effort: "high",
    isSidechain: false,
    message: { id, model, usage },
  });
};

const usageOf = ({ id, at = T1, model = "model-a", thread = "main", input, cacheWrite, cacheRead, output }) => {
  return {
    id,
    at: Date.parse(at),
    model,
    effort: "high",
    cwd: "~/dev/x",
    session: "s1",
    thread,
    input,
    cacheWrite,
    cacheRead,
    output,
  };
};

describe("extract", () => {
  test("アシスタントの応答から、トークンの内訳とモデルを取り出す", () => {
    const result = extract(assistantLine({ id: "m1" }), MAIN_FILE, HOME);

    assert.deepStrictEqual(result.usages, [
      usageOf({ id: "m1", input: 10, cacheWrite: 20, cacheRead: 30, output: 40 }),
    ]);
  });

  test("subagents の下のファイルは、親のセッションのサブエージェントとして扱う", () => {
    const result = extract(assistantLine({ id: "m1" }), SUBAGENT_FILE, HOME);

    assert.deepStrictEqual(
      result.usages.map((u) => [u.session, u.thread]),
      [["s1", "subagent"]],
    );
  });

  test("使用量のない記録と、JSON として読めない行は無視する", () => {
    const text = [
      JSON.stringify({ type: "assistant", timestamp: T1, message: { id: "m0" } }),
      '{"type":"assistant", broken',
      JSON.stringify({ type: "user", timestamp: T1, message: { content: "hello" } }),
      assistantLine({ id: "m1" }),
    ].join("\n");

    assert.deepStrictEqual(
      extract(text, MAIN_FILE, HOME).usages.map((u) => u.id),
      ["m1"],
    );
  });

  test("セッションのタイトルを取り出す", () => {
    const text = JSON.stringify({ type: "ai-title", sessionId: "s1", aiTitle: "サンプルの作業" });

    assert.deepStrictEqual(extract(text, MAIN_FILE, HOME).titles, [["s1", "サンプルの作業"]]);
  });

  test("API リクエストの発生元を取り出す", () => {
    const text = JSON.stringify({ type: "api-request", id: "r1", timestamp: T1, querySource: "repl_main_thread" });

    assert.deepStrictEqual(extract(text, MAIN_FILE, HOME).requests, [
      { id: "r1", at: Date.parse(T1), source: "repl_main_thread" },
    ]);
  });
});

describe("aggregate", () => {
  test("同じ message.id の記録は、ファイルをまたいでも 1 件として数える", () => {
    const text = [assistantLine({ id: "m1" }), assistantLine({ id: "m1" })].join("\n");
    const extracted = [extract(text, MAIN_FILE, HOME), extract(text, toFileInfo("-home-u-dev-x/s2.jsonl"), HOME)];

    assert.deepStrictEqual(
      aggregate(extracted, Date.parse(T0), Date.parse(T2)).usages.map((u) => u.id),
      ["m1"],
    );
  });

  test("期間は since 以上、until 未満で絞る", () => {
    const text = [
      assistantLine({ id: "before", timestamp: "2026-01-09T23:59:59.999Z" }),
      assistantLine({ id: "start", timestamp: T0 }),
      assistantLine({ id: "end", timestamp: T2 }),
    ].join("\n");
    const extracted = [extract(text, MAIN_FILE, HOME)];

    assert.deepStrictEqual(
      aggregate(extracted, Date.parse(T0), Date.parse(T2)).usages.map((u) => u.id),
      ["start"],
    );
  });
});

describe("groupTotals", () => {
  test("グループごとに合計し、新規 (入力 + キャッシュの作成 + 出力) の多い順に並べる", () => {
    const usages = [
      usageOf({ id: "a1", model: "model-a", input: 1, cacheWrite: 2, cacheRead: 1000, output: 3 }),
      usageOf({ id: "b1", model: "model-b", input: 10, cacheWrite: 20, cacheRead: 0, output: 30 }),
      usageOf({ id: "a2", model: "model-a", input: 4, cacheWrite: 5, cacheRead: 2000, output: 6 }),
    ];

    assert.deepStrictEqual(
      groupTotals(usages, (u) => u.model),
      [
        { key: "model-b", calls: 1, input: 10, cacheWrite: 20, cacheRead: 0, output: 30 },
        { key: "model-a", calls: 2, input: 5, cacheWrite: 7, cacheRead: 3000, output: 9 },
      ],
    );
  });
});

describe("report", () => {
  const usages = [
    usageOf({ id: "a1", model: "model-a", input: 1_000_000, cacheWrite: 1_000_000, cacheRead: 5_000_000, output: 1_000_000 }),
    usageOf({ id: "b1", model: "model-b", thread: "subagent", input: 0, cacheWrite: 500_000, cacheRead: 0, output: 500_000 }),
  ];
  const output = report({
    usages,
    titles: { s1: "サンプルの作業" },
    requests: [{ id: "r1", at: Date.parse(T1), source: "repl_main_thread" }],
    since: Date.parse(T0),
    until: Date.parse(T2),
    top: 5,
  });

  test("合計を 100 万トークンの単位で出す", () => {
    assert.ok(output.includes("- 合計: 回数 2、新規 4.00 M、キャッシュ読み取り 5.00 M"));
  });

  test("期間を JST で出す", () => {
    assert.ok(output.includes("- 期間 (JST): 2026-01-10 09:00 から 2026-01-12 09:00"));
  });

  test("モデル別の行に、新規の割合を出す", () => {
    assert.ok(output.includes("| model-a | 1 | 3.00 | 75% | 1.00 | 1.00 | 1.00 | 5.00 |"));
  });

  test("セッション別の行に、タイトルとサブエージェントの割合を出す", () => {
    assert.ok(output.includes("| s1 | サンプルの作業 | ~/dev/x | 2026-01-11 09:00 | model-a, model-b | 2 | 4.00 | 100% | 25% | 5.00 |"));
  });
});
