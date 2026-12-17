#!/usr/bin/env bash
# 会社用のプロファイルの Claude を、対話なしで 1 回実行する。
# 使い方: claude-work-run.sh <名前> <作業ディレクトリ> <依頼文のパス>
# 出力: <出力先>/<名前>.json (結果)、<名前>.err (標準エラー)、<名前>.time (開始と終了の時刻 (JST) と終了コード)
# 環境変数で既定値を変更できる:
#   CLAUDE_WORK_RUN_PROFILE    プロファイル (既定: ~/.claude-work)
#   CLAUDE_WORK_RUN_OUT        出力先 (既定: ~/.local/state/claude-work-run)
#   CLAUDE_WORK_RUN_MODEL      モデル (既定: opus)
#   CLAUDE_WORK_RUN_EFFORT     effort (既定: xhigh)
#   CLAUDE_WORK_RUN_PERMISSION 権限のモード (既定: auto)
set -uo pipefail

if [ $# -ne 3 ]; then
	echo "使い方: claude-work-run.sh <名前> <作業ディレクトリ> <依頼文のパス>" >&2
	exit 2
fi

NAME=$1
WORKDIR=$2
HANDOFF=$3

# 下で CLAUDE で始まる環境変数をすべて削除するので、設定はその前に読み取る
PROFILE=${CLAUDE_WORK_RUN_PROFILE:-$HOME/.claude-work}
OUT=${CLAUDE_WORK_RUN_OUT:-$HOME/.local/state/claude-work-run}
MODEL=${CLAUDE_WORK_RUN_MODEL:-opus}
EFFORT=${CLAUDE_WORK_RUN_EFFORT:-xhigh}
PERMISSION=${CLAUDE_WORK_RUN_PERMISSION:-auto}

if [ ! -d "$PROFILE" ]; then
	echo "プロファイルのディレクトリがありません: $PROFILE" >&2
	exit 2
fi

if [ ! -d "$WORKDIR" ]; then
	echo "作業ディレクトリがありません: $WORKDIR" >&2
	exit 2
fi

if [ ! -f "$HANDOFF" ]; then
	echo "依頼文のファイルがありません: $HANDOFF" >&2
	exit 2
fi

# 作業ディレクトリへ移動した後も読めるように、依頼文のパスを絶対パスにする
HANDOFF=$(realpath "$HANDOFF")

mkdir -p "$OUT"

# 前の実行の結果を上書きしない
if [ -e "$OUT/$NAME.json" ]; then
	echo "同じ名前の結果があります。別の名前を指定してください: $OUT/$NAME.json" >&2
	exit 2
fi

cd "$WORKDIR" || exit 2

# 親のセッションの環境変数 (セッションの ID、メッセージの接続先、effort) を引き継がない
for v in $(env | grep -E '^CLAUDE' | cut -d= -f1); do unset "$v"; done
export CLAUDE_CONFIG_DIR=$PROFILE

echo "開始 (JST): $(TZ=Asia/Tokyo date '+%Y-%m-%d %H:%M:%S')、作業ディレクトリ: $(pwd)" > "$OUT/$NAME.time"
claude -p "次のファイルが依頼文です。最初に全文を読み、その内容に従って作業してください: $HANDOFF" \
	--model "$MODEL" --effort "$EFFORT" --permission-mode "$PERMISSION" --output-format json --name "$NAME" \
	< /dev/null > "$OUT/$NAME.json" 2> "$OUT/$NAME.err"
RC=$?
echo "終了 (JST): $(TZ=Asia/Tokyo date '+%Y-%m-%d %H:%M:%S')、終了コード $RC" >> "$OUT/$NAME.time"
exit $RC
