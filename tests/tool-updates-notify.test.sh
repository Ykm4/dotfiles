#!/bin/bash
# home/dot_local/libexec/executable_tool-updates-notify のテスト
# 実行: bash tests/tool-updates-notify.test.sh
# brew・mise・claude・通知・選択の画面は偽物に差し替え、HOME も使い捨てにするので、実物は更新されない。
# shellcheck disable=SC1090,SC2016,SC2034,SC2154,SC2329 # 偽コマンドの中身は展開させない。変数は読み込んだスクリプトのものを使う。
set -uo pipefail

root="$(cd "$(dirname "$0")/.." && pwd)"
script="${root}/home/dot_local/libexec/executable_tool-updates-notify"
work="$(mktemp -d)"
trap 'rm -rf "${work}"' EXIT
pass=0 fail=0

check() { # 説明 期待 実際
  if [ "$2" = "$3" ]; then
    pass=$((pass + 1))
  else
    fail=$((fail + 1))
    printf 'NG %s\n  期待: %s\n  実際: %s\n' "$1" "$2" "$3"
  fi
}

# ---------- 分類 ----------
classify_all() { (source "${script}"; while read -r from to want; do printf '%s %s %s %s\n' "${from}" "${to}" "${want}" "$(classify "${from}" "${to}")"; done); }
while read -r from to want got; do
  check "classify ${from} → ${to}" "${want}" "${got}"
done < <(classify_all <<'CASES'
2.44.5 2.44.11 patch
2.9.9 2.9.10 patch
1.08.08 1.08.09 patch
0.12.0 0.12.2 patch
0.0.3 0.0.4 patch
0.21.6 0.22.2 minor
0.9.9 1.0.0 major
12.30.1 12.31.0 minor
1.9.8 2.0.0 major
0.23.5 0.23.5_1 patch
0.23.5_1 0.23.5_2 patch
0.23.5_2 0.23.6 patch
0.23.5_1 0.24.0 minor
0.23.5_1 0.23.5 other
1.2.3 1.2.3 other
1.2.4 1.2.3 other
1.3.0 1.2.9 other
2.0.0 1.9.9 other
2026.12.15 2026.12.23 other
2026.1 2026.2 other
20261209 20261231 other
1.2.3 1.2.4-rc.1 other
1.2.4-rc.1 1.2.4 other
1.2.4-beta.1 1.2.4-beta.2 other
7.1.2-38 7.1.2-39 other
3.8a 3.8b other
1.2 1.3 other
1.2.3.4 1.2.3.5 other
未導入 1.2.3 other
CASES
)

# ---------- 自動で更新してよいか ----------
allowed() { (source "${script}"; auto_ok "$@" && echo yes || echo no); }
check "patch は自動" yes "$(allowed formula lima 2.3.1 2.3.2)"
check "minor は自動にしない" no "$(allowed formula lz4 1.11.1 1.12.0)"
check "ca-certificates は日付の版でも自動" yes "$(allowed formula ca-certificates 2026-12-02 2027-01-05)"
check "ca-certificates の revision も自動" yes "$(allowed formula ca-certificates 2026-12-02 2026-12-02_1)"
check "ca-certificates でも下がる版は自動にしない" no "$(allowed formula ca-certificates 2026-12-02 2026-11-04)"
check "ca-certificates でも日付でない版は自動にしない" no "$(allowed formula ca-certificates 2026-12-02 3.0)"
check "ほかの日付の版は自動にしない" no "$(allowed formula ruby-build 2026-12-02 2027-01-05)"
check "Homebrew 以外の同じ名前は自動にしない" no "$(allowed mise ca-certificates 2026-12-02 2027-01-05)"

# ---------- brew の試し実行の読み取り ----------
parse() { (source "${script}"; parse_brew_dry_run; echo "rc=$?") | tr '\t\n' ' ;'; }
check "依存と本体を読む" "libgit2 1.9.8 2.0.0;eza 0.23.5 0.23.5_1;rc=0;" "$(parse <<'OUT'
==> Downloading bottle manifests
✔︎ Bottle Manifest eza (0.23.5_1)
==> Would upgrade 1 dependency:
libgit2  1.9.8  -> 2.0.0
==> Would upgrade 1 requested outdated package
eza      0.23.5 -> 0.23.5_1  (762KB)
OUT
)"
check "新しく入る依存は読めないものとして扱う" "foo 1.0.0 1.0.1;rc=1;" "$(parse <<'OUT'
==> Would install 1 dependency:
bar 1.0.0
==> Would upgrade 1 requested outdated package
foo 1.0.0 -> 1.0.1 (1KB)
OUT
)"

# ---------- 時間の上限 ----------
limited() { (source "${script}"; run_limited "$@"; echo "$?"); }
check "終了コードを返す" 7 "$(limited 5 /bin/sh -c 'exit 7')"
check "上限を超えたら 124" 124 "$(limited 1 /bin/sleep 20)"
check "端末を持たない" 1 "$(limited 5 /bin/sh -c ': </dev/tty' 2>/dev/null)"

# ---------- 選択の画面 ----------
# osascript の代わりに、渡された行のうち 2 行目と、取り消しを返す。
pick() { # 返し方
  (
    source "${script}"
    tmp="$(mktemp -d "${work}/pick.XXXXXX")" log=/dev/null
    how="$1"
    run_limited() { if [ "${how}" = second ]; then printf '%s\n' "${*: -1}"; else echo "${how}"; fi; }
    choose p ok cancel <<<'[{"name":"a","from":"1.0.0","to":"1.1.0","source":"mise","class":"minor","together":[]},{"name":"a","from":"1.0.0","to":"1.1.0","source":"formula","class":"other","together":[{}]}]' | /usr/bin/jq -c 'map(.source)'
    echo "rc=${PIPESTATUS[0]}"
  ) | tr '\n' ' '
}
check "選んだ行から項目を引き直す" '["formula"] rc=0 ' "$(pick second)"
check "何も選ばなければ空" '[] rc=0 ' "$(pick '')"
check "取り消しは 1" 'rc=1 ' "$(pick @CANCEL)"

# ---------- 全体の流れ（偽物のコマンド） ----------
stubs="${work}/stubs"
mkdir -p "${stubs}"
stub() { { echo '#!/bin/bash'; cat; } >"${stubs}/$1"; chmod +x "${stubs}/$1"; }

# 更新すると ${FAKE}/up に名前が残り、以後は「更新済み」として振る舞う。
stub mise <<'S'
echo "mise $*" >>"${FAKE}/calls"
name="${*: -1}"
case "$*" in
  outdated*) /usr/bin/jq --rawfile up "${FAKE}/up" '($up | split("\n")) as $up | with_entries(select(.key as $k | $up | index($k) | not))' "${FAKE}/mise.json"; cat "${FAKE}/mise.err" >&2 2>/dev/null; exit 0 ;;
  upgrade\ --dry-run*) grep -qxF "${name}" "${FAKE}/up" && exit 0
    /usr/bin/jq -r --arg n "${name}" '"Would install \($n)@\(.[$n].latest)"' "${FAKE}/mise.json" ;;
  upgrade*) [ -e "${FAKE}/fail-${name}" ] && exit 1; echo "${name}" >>"${FAKE}/up" ;;
esac
S
stub brew <<'S'
echo "brew $*" >>"${FAKE}/calls"
name="${*: -1}"
case "$*" in
  outdated*) /usr/bin/jq --rawfile up "${FAKE}/up" '($up | split("\n")) as $up | .formulae |= map(select(.name as $n | $up | index($n) | not))' "${FAKE}/brew.json" ;;
  uses*) case "${name}" in lib* | ca-certificates) echo tool ;; esac ;;
  bundle*) [ -e "${FAKE}/fail-bundle" ] && exit 1; printf 'lima\ntool\n' ;;
  leaves*) printf 'tool\nheld\n' ;;
  upgrade\ --dry-run*) grep -qxF "${name}" "${FAKE}/up" || cat "${FAKE}/dry-${name}" ;;
  upgrade*) echo "${name}" >>"${FAKE}/up" ;;
  list*) /usr/bin/jq -r --arg n "${name}" '.formulae[] | select(.name == $n) | "\($n) \(.installed_versions | join(" ")) \(.current_version)"' "${FAKE}/brew.json" ;;
esac
S
stub claude <<'S'
case "$*" in *Artifact*)
  printf '%s\n' "$*" >>"${FAKE}/publish-args"
  [ -e "${FAKE}/fail-claude" ] || [ -e "${FAKE}/fail-publish" ] && { echo '{"type":"result","result":"Please run /login"}'; exit 1; }
  url="$(grep -oE 'https://claude.ai/artifact/[a-z0-9]+' <<<"${*: -1}")"
  [ -e "${FAKE}/gone" ] && [ -n "${url}" ] && { echo '{"type":"result","result":"not found"}'; exit 0; }
  /usr/bin/jq -cn --arg u "${url:-https://claude.ai/artifact/new1}" '{type:"user",message:{content:[{type:"tool_result",content:"Published /x/summary.html at \($u) (Version 1, version id 1)"}]}}'
  exit ;;
esac
printf '%s\n' "${*: -1}" >>"${FAKE}/claude-input"
pwd >>"${FAKE}/claude-cwd"
[ -e "${FAKE}/fail-claude" ] && { echo '{"is_error":true,"result":"Please run /login"}'; exit 1; }
printf '%s' "${*: -1}" | /usr/bin/jq '{is_error: false, structured_output: {items: map({no, purpose: "<script>alert(1)</script>", changes: "c", impact: "i", verdict: "更新してよい", verdict_reason: "r", sources: ["https://example.com/a", "javascript:alert(1)"]})}}'
S
stub terminal-notifier <<'S'
printf '%s|' "$@" >>"${FAKE}/notes"; echo >>"${FAKE}/notes"
S
stub curl <<<'exit 0'
# 今日の日付を ${FAKE}/today にする。
stub date <<'S'
v=(); while [[ "${1:-}" == -v* ]]; do v+=("$1"); shift; done
exec /bin/date -j ${v[@]+"${v[@]}"} -f '%Y-%m-%d %H:%M:%S' "$(cat "${FAKE}/today") 11:10:00" "$@"
S

setup() {
  export FAKE="${work}/$1"
  mkdir -p "${FAKE}/home/Library/Logs"
  : >"${FAKE}/up"; : >"${FAKE}/calls"; : >"${FAKE}/notes"; : >"${FAKE}/mise.err"; : >"${FAKE}/claude-input"; : >"${FAKE}/publish-args"
  echo 2027-01-06 >"${FAKE}/today" # 水曜
  cat >"${FAKE}/mise.json" <<'J'
{"aws":{"name":"aws","current":"2.44.5","latest":"2.44.11"},"npm:cf":{"name":"npm:cf","current":"1.2.0","latest":"1.4.0"}}
J
  cat >"${FAKE}/brew.json" <<'J'
{"formulae":[
 {"name":"lima","installed_versions":["2.3.0","2.3.1"],"current_version":"2.3.2","pinned":false},
 {"name":"tool","installed_versions":["0.23.5"],"current_version":"0.23.5_1","pinned":false},
 {"name":"libbig","installed_versions":["1.9.8"],"current_version":"2.0.0","pinned":false},
 {"name":"libfix","installed_versions":["1.0.0"],"current_version":"1.0.1","pinned":false},
 {"name":"stray","installed_versions":["1.0.0"],"current_version":"1.0.1","pinned":false},
 {"name":"held","installed_versions":["1.0.0"],"current_version":"1.0.1","pinned":true}],
 "casks":[{"name":"app","installed_versions":["1.0.0"],"current_version":"1.0.1"}]}
J
  printf '==> Would upgrade 1 requested outdated package\nlima 2.3.1 -> 2.3.2 (1MB)\n' >"${FAKE}/dry-lima"
  printf '==> Would upgrade 1 requested outdated package\nlibfix 1.0.0 -> 1.0.1 (1MB)\n' >"${FAKE}/dry-libfix"
  printf '==> Would upgrade 1 dependency:\nlibbig 1.9.8 -> 2.0.0\n==> Would upgrade 1 requested outdated package\ntool 0.23.5 -> 0.23.5_1 (1KB)\n' >"${FAKE}/dry-tool"
  printf '==> Would upgrade 1 requested outdated package\nlibbig 1.9.8 -> 2.0.0\n==> Would upgrade 1 dependent\ntool 0.23.5 -> 0.23.5_1 (1KB)\n' >"${FAKE}/dry-libbig"
  st="${FAKE}/home/.local/state/tool-updates-notify"
}
# 選択の画面は、${FAKE}/pick-1・pick-2 に書いた名前を選んだことにする。ファイルが無ければ取り消しとする。
run() {
  rm -f "${FAKE}"/offered-*
  (
    export HOME="${FAKE}/home"
    source "${script}"
    PATH="${stubs}:/usr/bin:/bin"
    choose_no=0
    choose() {
      choose_no=$((choose_no + 1))
      cat >"${FAKE}/offered-${choose_no}"
      [ -e "${FAKE}/pick-${choose_no}" ] || return 1
      "${jq}" --rawfile p "${FAKE}/pick-${choose_no}" '($p | split("\n")) as $p | [.[] | select(.name as $n | $p | index($n))]' "${FAKE}/offered-${choose_no}"
    }
    # まとめのページをブラウザで開かせない。
    eval "$(declare -f run_review | sed 's#/usr/bin/open#true#')"
    main "$@"
  ) >"${FAKE}/out" 2>&1
  echo $?
}
# 本物の更新の呼び出しだけを取り出す。
upgrades() { grep -E '^(mise|brew) upgrade' "${FAKE}/calls" | grep -v -- --dry-run | tr '\n' ';'; }
names() { "/usr/bin/jq" -r 'map(.name) | join(",")' "$1"; }

setup scheduled
check "定期実行は成功する" 0 "$(run)"
check "patch だけを、部品も含めて更新し、mise を先にする" "mise upgrade --no-prune --global aws;brew upgrade --formula lima;brew upgrade --formula libfix;" "$(upgrades)"
check "名指しで入れたものだけを判断に回す" "npm:cf,tool,held,app" "$(names "${st}/pending.json")"
check "今の版は、残っている版の中で一番新しいもの" 1 "$(grep -c '更新した: lima 2.3.1 → 2.3.2' "${FAKE}/home/Library/Logs/tool-updates-notify.log")"
check "patch でないものが一緒に上がるなら理由を残す" "一緒に libbig 1.9.8 → 2.0.0 が上がる" "$(/usr/bin/jq -r '.[] | select(.name == "tool").reason' "${st}/pending.json")"
check "cask と pin は選べない" "app,held" "$(/usr/bin/jq -r 'map(select(.selectable | not).name) | sort | join(",")' "${st}/pending.json")"
check "claude に渡すのは番号・名前・版だけ" '["from","name","no","to"]' "$(/usr/bin/jq -cs 'map(.[] | keys) | unique | .[0]' "${FAKE}/claude-input")"
check "claude を HOME の外で動かす" 0 "$(grep -c "${FAKE}/home" "${FAKE}/claude-cwd")"
check "部品と対象外は名前だけを出す" "1 1" "$(grep -c '部品.*libbig 1.9.8 → 2.0.0' "${st}/summary.html") $(grep -c '名指しの記録も.*stray 1.0.0 → 1.0.1' "${st}/summary.html")"
check "対象外は patch でも更新しない" 0 "$(upgrades | grep -c stray)"
check "Artifact を新しく作る" "https://claude.ai/artifact/new1" "$(cat "${st}/page")"
check "公開する claude に Web の道具を渡さない" 0 "$(grep -c Web "${FAKE}/publish-args")"
check "判断待ちと自動更新を別の通知にする" "1 1" "$(grep -c 'group|tool-updates-review' "${FAKE}/notes") $(grep -c 'group|tool-updates-notify' "${FAKE}/notes")"
check "行った日を記録する" 2027-01-06 "$(cat "${st}/last_review")"
check "説明の文を無害にする" "0 4" "$(grep -c '<script>' "${st}/summary.html") $(grep -o '&lt;script&gt;' "${st}/summary.html" | grep -c .)"
check "https でないリンクを出さない" 0 "$(grep -c 'javascript:' "${st}/summary.html")"
check "通知のクリックで --review を動かす" 1 "$(grep -c -- '--review' "${FAKE}/notes")"
check "削除の命令を使わない" 0 "$(grep -cE 'autoremove|cleanup|uninstall|(^|[^-])prune' "${FAKE}/calls")"
check "ロックを残さない" no "$([ -e "${st}/lock" ] && echo yes || echo no)"

: >"${FAKE}/claude-input"; : >"${FAKE}/publish-args"
run >/dev/null
check "同じ日にもう一度動いても、確認は繰り返さない" 0 "$(grep -c . "${FAKE}/publish-args")"
run --all >/dev/null
check "--all なら曜日にかかわらず確認する" 1 "$(grep -c . "${FAKE}/publish-args")"
check "前の Artifact を上書きする" 1 "$(grep -c 'https://claude.ai/artifact/new1 の Artifact に上書き' "${FAKE}/publish-args")"
check "説明済みの版は claude に渡さない" 0 "$(grep -c . "${FAKE}/claude-input")"

# 通知から tool を更新し、held を見送る。
: >"${FAKE}/calls"; echo tool >"${FAKE}/pick-1"; echo held >"${FAKE}/pick-2"
check "選択の実行は成功する" 0 "$(run --review)"
check "選べるものだけを一覧に出す" "npm:cf,tool" "$(names "${FAKE}/offered-1")"
check "選ばなかったものを見送りの一覧に出す" "npm:cf,held,app" "$(names "${FAKE}/offered-2")"
check "選んだものだけを更新する" "brew upgrade --formula tool;" "$(upgrades)"
check "見送りを記録する" '["formula:held@1.0.1"]' "$(/usr/bin/jq -c . "${st}/skipped.json")"
check "済んだものを一覧から除く" "npm:cf,app" "$(names "${st}/pending.json")"
run --all >/dev/null
check "見送った版は出さない" 0 "$(/usr/bin/jq 'map(select(.name == "held")) | length' "${st}/pending.json")"
sed -i '' 's/"current_version":"1.0.1","pinned":true/"current_version":"1.0.2","pinned":true/' "${FAKE}/brew.json"
run --all >/dev/null
check "次の版が出たら、また出す" 1 "$(/usr/bin/jq 'map(select(.name == "held")) | length' "${st}/pending.json")"

# 曜日。2027-01-06 は水曜、01-09 は土曜である。
setup days
on() { echo "$1" >"${FAKE}/today"; : >"${FAKE}/publish-args"; run >/dev/null; grep -c . "${FAKE}/publish-args"; }
check "最初の回が月曜なら、確認は水曜まで待つ" 0 "$(on 2027-01-04)"
check "確認しない日も patch は更新する" 3 "$(grep -c . "${FAKE}/up")"
check "確認しない日は、判断待ちを通知しない" 0 "$(grep -c 'tool-updates-review' "${FAKE}/notes")"
check "水曜に確認する" 1 "$(on 2027-01-06)"
check "木曜は確認しない" 0 "$(on 2027-01-07)"
check "土曜に動かなければ、日曜に確認する" 1 "$(on 2027-01-10)"
check "取り戻すのは 1 回だけ" 0 "$(on 2027-01-11)"
touch "${FAKE}/fail-bundle"
on 2027-01-13 >/dev/null
check "一覧が欠けた回は済んだことにしない" 2027-01-10 "$(cat "${st}/last_review")"

setup publish
touch "${FAKE}/fail-publish"
check "公開できなくても成功する" 0 "$(run)"
check "公開できなければ手元のページを開く" "${st}/summary.html" "$(cat "${st}/page")"
check "公開できなかったことを通知に書く" 1 "$(grep -c '手元のページを開く' "${FAKE}/notes")"
rm "${FAKE}/fail-publish"; echo https://claude.ai/artifact/old1 >"${st}/artifact_url"; touch "${FAKE}/gone"
run --all >/dev/null
check "前の Artifact が無ければ作り直す" https://claude.ai/artifact/new1 "$(cat "${st}/artifact_url")"
: >"${FAKE}/publish-args"
sed -i '' 's/"c"/"c someone@example.com"/; s/purpose: "/purpose: "someone@example.com /' "${stubs}/claude"; echo '{}' >"${st}/explained.json"
run --all >/dev/null
check "メールアドレスが混ざったら公開しない" 0 "$(grep -c . "${FAKE}/publish-args")"

# 証明書の束
ca_setup() { # 名前 dry-run に足す行
  setup "$1"
  echo '{}' >"${FAKE}/mise.json"
  echo '{"formulae":[{"name":"ca-certificates","installed_versions":["2026-12-02"],"current_version":"2027-01-05","pinned":false}],"casks":[]}' >"${FAKE}/brew.json"
  printf '==> Would upgrade 1 requested outdated package\nca-certificates 2026-12-02 -> 2027-01-05 (1KB)\n%b' "$2" >"${FAKE}/dry-ca-certificates"
}
ca_setup ca ''
run >/dev/null
check "ca-certificates を自動で更新する" "brew upgrade --formula ca-certificates;" "$(upgrades)"
ca_setup ca-drag '==> Would upgrade 1 dependent\nlibbig 1.9.8 -> 2.0.0\n'
run >/dev/null
check "ほかの大きな更新が一緒なら ca-certificates も更新しない" "" "$(upgrades)"

setup cancel
run >/dev/null; : >"${FAKE}/calls"
run --review >/dev/null
check "取り消したら何も更新しない" "" "$(upgrades)"
check "取り消したら見送りにもしない" "[]" "$(/usr/bin/jq -c . "${st}/skipped.json")"

setup changed
run >/dev/null; : >"${FAKE}/calls"; echo npm:cf >"${FAKE}/pick-1"
sed -i '' 's/1\.4\.0/2.0.0/' "${FAKE}/mise.json"
check "説明と違う版になっていたら失敗で知らせる" 1 "$(run --review)"
check "説明と違う版は更新しない" "" "$(upgrades)"

setup failures
touch "${FAKE}/fail-aws" "${FAKE}/fail-claude"
echo 'mise WARN Could not check 2 tools for updates: http:gwscli, pnpm' >"${FAKE}/mise.err"
check "失敗があれば 1 で終わる" 1 "$(run)"
check "失敗を通知する" 1 "$(grep -c '失敗あり.*mise の 1 件を確認できない、1 件の自動更新に失敗' "${FAKE}/notes")"
check "1 件の失敗で残りを止めない" 1 "$(upgrades | grep -c 'brew upgrade --formula lima')"
check "サインインが切れても一覧は出す" 4 "$(grep -c 'まとめを作れなかった' "${st}/summary.html")"

setup none
check "サインインが切れても通知する" 1 "$(grep -c 'tool-updates-review' "${work}/failures/notes")"
echo '{}' >"${FAKE}/mise.json"; echo '{"formulae":[],"casks":[]}' >"${FAKE}/brew.json"
check "古いものが無ければ成功する" 0 "$(run)"
check "古いものが無ければ通知しない" 0 "$(grep -c . "${FAKE}/notes")"

setup dry
check "試運転は成功する" 0 "$(run --dry-run)"
check "試運転では更新しない" "" "$(upgrades)"
check "試運転の状態は別の場所に書く" "no yes" "$([ -e "${st}/pending.json" ] && echo yes || echo no) $([ -e "${st}/dry-run/pending.json" ] && echo yes || echo no)"

echo "成功 ${pass} 件・失敗 ${fail} 件"
[ "${fail}" = 0 ]
