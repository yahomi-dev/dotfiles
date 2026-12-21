#!/usr/bin/env bash
# 指定したプロファイルの Claude を、対話なしで 1 回実行する (会社用 <-> 個人用のどちら向きでも使える)。
# 使い方: claude-profile-run.sh [--model <モデル>] [--effort <effort>] [--permission-mode <モード>] <work|personal> <名前> <作業ディレクトリ> <依頼文のパス>
# プロファイル: work = ~/.claude-work、personal = ~/.claude (既定のプロファイル)
# 出力: <出力先>/<名前>.json (結果)、<名前>.err (標準エラー)、<名前>.time (プロファイル、モデル、開始と終了の時刻 (JST)、終了コード)
# 既定値: モデル opus、effort xhigh、権限のモード auto、出力先 ~/.local/state/claude-profile-run
# 出力先は環境変数 CLAUDE_PROFILE_RUN_OUT で変更できる
set -uo pipefail

USAGE="使い方: claude-profile-run.sh [--model <モデル>] [--effort <effort>] [--permission-mode <モード>] <work|personal> <名前> <作業ディレクトリ> <依頼文のパス>"

# 下で CLAUDE で始まる環境変数をすべて削除するので、設定と呼び出し元のプロファイルはその前に読み取る
OUT=${CLAUDE_PROFILE_RUN_OUT:-$HOME/.local/state/claude-profile-run}
CALLER_PROFILE=${CLAUDE_CONFIG_DIR:-$HOME/.claude}
MODEL=opus
EFFORT=xhigh
PERMISSION=auto

while [ $# -gt 0 ]; do
	case $1 in
	--model)
		MODEL=${2:?$USAGE}
		shift 2
		;;
	--effort)
		EFFORT=${2:?$USAGE}
		shift 2
		;;
	--permission-mode)
		PERMISSION=${2:?$USAGE}
		shift 2
		;;
	--*)
		echo "不明なオプションです: $1" >&2
		echo "$USAGE" >&2
		exit 2
		;;
	*)
		break
		;;
	esac
done

if [ $# -ne 4 ]; then
	echo "$USAGE" >&2
	exit 2
fi

PROFILE_NAME=$1
NAME=$2
WORKDIR=$3
HANDOFF=$4

case $PROFILE_NAME in
work)
	PROFILE=$HOME/.claude-work
	;;
personal)
	PROFILE=$HOME/.claude
	;;
*)
	echo "プロファイルは work か personal を指定してください: $PROFILE_NAME" >&2
	exit 2
	;;
esac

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

# 別のプロファイルの利用枠を使うのが目的なので、呼び出し元と同じプロファイルなら警告する (実行は続ける)
if [ "$(realpath "$CALLER_PROFILE")" = "$(realpath "$PROFILE")" ]; then
	echo "警告: 呼び出し元と同じプロファイル ($PROFILE_NAME) で実行します" >&2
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

# 親のセッションの環境変数 (セッションの ID、メッセージの接続先、effort、プロファイル) を引き継がない
for v in $(env | grep -E '^CLAUDE' | cut -d= -f1); do unset "$v"; done

# 既定のプロファイル (~/.claude) は CLAUDE_CONFIG_DIR を設定せずに起動する
# 設定すると、状態のファイル (.claude.json) を通常の ~/.claude.json ではなく ~/.claude/.claude.json から読むため
if [ "$PROFILE_NAME" != personal ]; then
	export CLAUDE_CONFIG_DIR=$PROFILE
fi

echo "開始 (JST): $(TZ=Asia/Tokyo date '+%Y-%m-%d %H:%M:%S')、プロファイル: $PROFILE_NAME、モデル: $MODEL、effort: $EFFORT、作業ディレクトリ: $(pwd)" > "$OUT/$NAME.time"
claude -p "次のファイルが依頼文です。最初に全文を読み、その内容に従って作業してください: $HANDOFF" \
	--model "$MODEL" --effort "$EFFORT" --permission-mode "$PERMISSION" --output-format json --name "$NAME" \
	< /dev/null > "$OUT/$NAME.json" 2> "$OUT/$NAME.err"
RC=$?
echo "終了 (JST): $(TZ=Asia/Tokyo date '+%Y-%m-%d %H:%M:%S')、終了コード $RC" >> "$OUT/$NAME.time"
exit $RC
