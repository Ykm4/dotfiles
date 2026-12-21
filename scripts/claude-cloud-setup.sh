#!/bin/bash
# Claude のクラウド環境（claude.ai/code）のセットアップスクリプトの本体。使い方は docs/runbooks/claude-multi-profile.md の「クラウド環境」。
# クラウドには ~/.claude が届かないので、公開しているこのリポジトリの main から rules を取って置く。
# 失敗しても終了コードは 0 にする（0 以外だとセッションが起動しない）。
base=${CLAUDE_CLOUD_BASE:-https://raw.githubusercontent.com/Ykm4/dotfiles/main/home/private_dot_claude/rules}
mkdir -p ~/.claude/rules
for r in claude-ai-instructions git markdown bulk-commands ask-user; do
  curl -fsSL "$base/$r.md" -o ~/.claude/rules/$r.md || echo "WARN: rules/$r.md を取れなかった" >&2
done
# ponytail はレビューのスキルだけを使う。セッション開始時の指示を既定でオフにし、入力欄の上の表示を隠す。
mkdir -p ~/.config/ponytail
echo '{"defaultMode":"off"}' > ~/.config/ponytail/config.json
printf off > ~/.claude/.ponytail-band
# mise を入れる。リポジトリの mise.toml のタスクを mise run で使うため。タスクに要るツールは、最初の mise run が入れる。
# 公式の入れ方のうち npm を使う。mise.run と mise.jdx.dev は、クラウド環境の既定の許可ドメインに無い。
command -v mise >/dev/null || npm install -g mise || echo "WARN: mise を入れられなかった" >&2
exit 0
