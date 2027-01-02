#!/bin/bash
# このフォルダのセッションで使える道具を、ツール更新の確認に要るものだけに絞る PreToolUse フック。
# 断るときは 2 で終わる。許すときは何も決めず、settings.json の allow と ask に任せる。
# リリースノートなどの文に操作を乗っ取られても、ほかのコマンドを動かせないようにするためにある。
set -uo pipefail

deny() {
  echo "このフォルダでは使えない: $1。別の方法を試さず、ユーザーに伝える。" >&2
  exit 2
}

input="$(cat)"
field() { /usr/bin/jq -er "$1" <<<"${input}" 2>/dev/null; }
tool="$(field .tool_name)" || deny "道具の名前を読めない呼び出し"
dir="${CLAUDE_PROJECT_DIR:?}"

case "${tool}" in
  Bash)
    command="$(field .tool_input.command)" || deny "内容を読めないコマンド"
    # ID に使える文字を絞り、ほかのコマンドをつなげないようにする。改行もこの式に合わない。
    allowed='^~/\.local/libexec/tool-updates-notify (list|(apply|skip)( (mise|formula|cask):[A-Za-z0-9@._/+:-]+)+)$'
    [[ "${command}" =~ ${allowed} ]] || deny "tool-updates-notify の list・apply・skip 以外のコマンド"
    ;;
  Write | Edit)
    path="$(field .tool_input.file_path)" || deny "書き込み先を読めない呼び出し"
    case "${path}" in
      "${dir}/summary.html" | "${dir}/artifact-url.txt") ;;
      *) deny "summary.html と artifact-url.txt 以外への書き込み" ;;
    esac
    ;;
  Read)
    path="$(field .tool_input.file_path)" || deny "読む場所を読めない呼び出し"
    # バックグラウンドのコマンドの結果は、セッションごとの一時フォルダに出る。
    case "${path}" in
      *..*) deny "フォルダの外の読み取り" ;;
      "${dir}"/* | /private/tmp/claude-*/tasks/*.output | /tmp/claude-*/tasks/*.output) ;;
      *) deny "フォルダの外の読み取り" ;;
    esac
    ;;
  WebSearch | WebFetch | Artifact | AskUserQuestion | ToolSearch | TaskOutput | TaskStop | TodoWrite | TaskCreate | TaskUpdate | TaskList | TaskGet) ;;
  mcp__claude-artifacts__guide | mcp__claude-artifacts__get_artifact | mcp__claude-artifacts__list_files | mcp__claude-artifacts__read_artifact) ;;
  mcp__claude-artifacts__publish_files | mcp__claude-artifacts__publish_version | mcp__claude-artifacts__edit_version) ;;
  *) deny "${tool}" ;;
esac
exit 0
