#!/bin/sh
# Claude Code SessionStart hook (matcher: startup|resume|clear)
# 作業ディレクトリの状態ファイルが上限の行数を超えていたら、整理を提案するよう additionalContext で指示する。
# 上限は CLAUDE.md の「セッション状態ファイル」にある 150 行。
# fail-open: どんな場合も exit 0 で Claude Code 本体を止めない。

LIMIT=150

input=$(cat)
cwd=$(printf '%s' "$input" | python3 -c 'import json,sys; print(json.load(sys.stdin).get("cwd",""))' 2>/dev/null)
state_file="${cwd}/.claude-session-state.md"

if [ -z "$cwd" ] || [ ! -f "$state_file" ]; then
	exit 0
fi

lines=$(wc -l < "$state_file" 2>/dev/null | tr -d ' ')

if [ -z "$lines" ] || [ "$lines" -le "$LIMIT" ]; then
	exit 0
fi

context="状態ファイル ${state_file} は ${lines} 行で、上限の ${LIMIT} 行を超えている。作業に入る前に、古い経過を別のファイルに移して今の状態だけにする整理を、ユーザに提案する。整理はユーザの承認を得てから行う。"

printf '%s' "$context" | python3 -c 'import json,sys; print(json.dumps({"hookSpecificOutput":{"hookEventName":"SessionStart","additionalContext":sys.stdin.read()}}, ensure_ascii=False))' 2>/dev/null
exit 0
