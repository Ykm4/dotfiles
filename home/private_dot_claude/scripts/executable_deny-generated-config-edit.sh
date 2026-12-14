#!/bin/bash
# PreToolUse hook: 配備先のプロファイル構成（chezmoi の配布物）への Edit/Write を拒否し、正本へ誘導する。
# 対象は既定プロファイル ~/.claude の構成項目（CLAUDE.md・settings.json・keybindings.json・statusline.ts・rules・scripts・commands）。取引先のプロファイルは取引先の dotfiles が自前の hook で守る。
# _private は非公開のメモの置き場なので対象外。
# Bash 経由の書き込みまでは止められない。最後の砦は chezmoi diff の検査。
set -euo pipefail

INPUT=$(cat || true)
[ -z "$INPUT" ] && exit 0

FILE_PATH=$(jq -r '.tool_input.file_path // .tool_input.notebook_path // empty' <<< "$INPUT")
[ -z "$FILE_PATH" ] && exit 0

REASON='このファイルは dotfiles が配る配布物なので直接編集しない。settings.json は基底 ~/dotfiles/home/.chezmoitemplates/claude/settings.json.tmpl と default.extra.json、CLAUDE.md は home/private_dot_claude/、rules・keybindings・scripts・statusline も home/private_dot_claude/ を編集し、chezmoi apply で配備する。'

deny() {
  jq -n --arg reason "$REASON" \
    '{hookSpecificOutput: {hookEventName: "PreToolUse", permissionDecision: "deny", permissionDecisionReason: $reason}}'
  exit 0
}

case "$FILE_PATH" in
  "$HOME/.config/claude/_private/"*) exit 0 ;;
esac

for root in "$HOME/.claude"; do
  [ -d "$root" ] || continue
  case "$FILE_PATH" in
    "$root/CLAUDE.md" | "$root/settings.json" | "$root/keybindings.json" | "$root/statusline.ts") deny ;;
    "$root/rules/"* | "$root/scripts/"* | "$root/commands/"*) deny ;;
  esac
done

exit 0
