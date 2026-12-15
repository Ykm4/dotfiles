#!/bin/bash
# Claude のクラウド環境（claude.ai/code）のセットアップスクリプトの本体。使い方は docs/runbooks/claude-multi-profile.md の「クラウド環境」。
# クラウドには ~/.claude が届かないので、公開しているこのリポジトリの main から、クラウドでも通用する指示だけを取って置く。
# mise・colima・設定の置き場の節は手元の Mac だけの話なので入れない。
# 失敗しても終了コードは 0 にする（0 以外だとセッションが起動しない）。
base=${CLAUDE_CLOUD_BASE:-https://raw.githubusercontent.com/Ykm4/dotfiles/main/home/private_dot_claude}
mkdir -p ~/.claude/rules
md=$(curl -fsSL "$base/CLAUDE.md") && awk '/^## /{p=/^## (Git コミットの付記禁止|アカウント共通の決まり)/} p' <<<"$md" >~/.claude/CLAUDE.md
[ -s ~/.claude/CLAUDE.md ] || echo "WARN: CLAUDE.md を取れなかった" >&2
for r in markdown bulk-commands; do
  curl -fsSL "$base/rules/$r.md" -o ~/.claude/rules/$r.md || echo "WARN: rules/$r.md を取れなかった" >&2
done
exit 0
