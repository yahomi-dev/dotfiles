#!/usr/bin/env bash
# 会社用のプロファイルの Claude を、対話なしで 1 回実行する (claude-profile-run.sh を work で呼ぶ、以前の呼び方の互換)。
# 使い方: claude-work-run.sh <名前> <作業ディレクトリ> <依頼文のパス>
# 出力: <出力先>/<名前>.json (結果)、<名前>.err (標準エラー)、<名前>.time
# 環境変数で既定値を変更できる:
#   CLAUDE_WORK_RUN_OUT        出力先 (既定: ~/.local/state/claude-work-run)
#   CLAUDE_WORK_RUN_MODEL      モデル (既定: opus)
#   CLAUDE_WORK_RUN_EFFORT     effort (既定: xhigh)
#   CLAUDE_WORK_RUN_PERMISSION 権限のモード (既定: auto)
# 新しく使うときは claude-profile-run.sh を直接呼ぶ (個人用のプロファイルへの依頼もできる)
set -uo pipefail

if [ $# -ne 3 ]; then
	echo "使い方: claude-work-run.sh <名前> <作業ディレクトリ> <依頼文のパス>" >&2
	exit 2
fi

CLAUDE_PROFILE_RUN_OUT=${CLAUDE_WORK_RUN_OUT:-$HOME/.local/state/claude-work-run} exec bash "$(dirname "$(realpath "$0")")/claude-profile-run.sh" \
	--model "${CLAUDE_WORK_RUN_MODEL:-opus}" \
	--effort "${CLAUDE_WORK_RUN_EFFORT:-xhigh}" \
	--permission-mode "${CLAUDE_WORK_RUN_PERMISSION:-auto}" \
	work "$1" "$2" "$3"
