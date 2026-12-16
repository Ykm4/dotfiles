#!/bin/bash
# Claude のクラウド環境（claude.ai/code）のセットアップスクリプトの本体。使い方は docs/runbooks/claude-multi-profile.md の「クラウド環境」。
# クラウドには ~/.claude が届かないので、公開しているこのリポジトリの main から rules を取って置く。
# 失敗しても終了コードは 0 にする（0 以外だとセッションが起動しない）。
base=${CLAUDE_CLOUD_BASE:-https://raw.githubusercontent.com/Ykm4/dotfiles/main/home/private_dot_claude/rules}
mkdir -p ~/.claude/rules
for r in claude-ai-instructions git markdown bulk-commands; do
  curl -fsSL "$base/$r.md" -o ~/.claude/rules/$r.md || echo "WARN: rules/$r.md を取れなかった" >&2
done
# ponytail が入力欄の上に出す表示を隠す（/ponytail band が書くファイルと同じ）。
printf off > ~/.claude/.ponytail-band
exit 0
