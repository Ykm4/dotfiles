#!/bin/bash
# home/dot_local/libexec/executable_tool-updates のテスト
# 実行: bash tests/tool-updates.test.sh
# brew・mise・claude・通知・選択の画面は偽物に差し替え、HOME も使い捨てにするので、実物は更新されない。
# shellcheck disable=SC1090,SC2016,SC2034,SC2154,SC2329 # 偽コマンドの中身は展開させない。変数は読み込んだスクリプトのものを使う。
set -uo pipefail

root="$(cd "$(dirname "$0")/.." && pwd)"
script="${root}/home/dot_local/libexec/executable_tool-updates"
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
# claude に頼っていれば、呼び出しが記録に残る。
stub claude <<'S'
echo "claude $*" >>"${FAKE}/calls"
exit 1
S
stub terminal-notifier <<'S'
printf '%s|' "$@" >>"${FAKE}/notes"; echo >>"${FAKE}/notes"
S
stub curl <<<'exit 0'

setup() {
  export FAKE="${work}/$1"
  mkdir -p "${FAKE}/home/Library/Logs"
  : >"${FAKE}/up"; : >"${FAKE}/calls"; : >"${FAKE}/notes"; : >"${FAKE}/mise.err";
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
  st="${FAKE}/home/.local/state/tool-updates"
}
# 標準出力は ${FAKE}/out、標準エラーは ${FAKE}/err に残し、終了コードを出す。
run() {
  (
    export HOME="${FAKE}/home"
    source "${script}"
    PATH="${stubs}:/usr/bin:/bin"
    cert="${FAKE}/cert" ca_bundle="${FAKE}/bundle"
    main "$@"
  ) >"${FAKE}/out" 2>"${FAKE}/err"
  echo $?
}
# 本物の更新の呼び出しだけを取り出す。
upgrades() { grep -E '^(mise|brew) upgrade' "${FAKE}/calls" | grep -v -- --dry-run | tr '\n' ';'; }
names() { "/usr/bin/jq" -r 'map(.name) | join(",")' "$1"; }

out() { /usr/bin/jq -r "$1" "${FAKE}/out"; }

# patch の更新
setup daily
check "patch の更新は成功する" 0 "$(run patch)"
check "patch だけを、部品も含めて更新し、mise を先にする" "mise upgrade --no-prune --global aws;brew upgrade --formula lima;brew upgrade --formula libfix;" "$(upgrades)"
check "更新したものを版と一緒に出す" "aws 2.44.5 2.44.11,lima 2.3.1 2.3.2,libfix 1.0.0 1.0.1" "$(out '.updated | map("\(.name) \(.from) \(.to)") | join(",")')"
check "失敗・確認できないもの・頼む操作が無ければ空にする" "[[],[],[],[]]" "$(/usr/bin/jq -c '[.failed, .changed, .actions, .errors]' "${FAKE}/out")"
check "Mac の通知を出さない" 0 "$(grep -c . "${FAKE}/notes")"
check "claude を使わない" 0 "$(grep -c '^claude' "${FAKE}/calls")"
check "今の版は、残っている版の中で一番新しいもの" 1 "$(grep -c '更新した: lima 2.3.1 → 2.3.2' "${FAKE}/home/Library/Logs/tool-updates.log")"
check "対象外は patch でも更新しない" 0 "$(upgrades | grep -c stray)"
check "削除の命令を使わない" 0 "$(grep -cE 'autoremove|cleanup|uninstall|(^|[^-])prune' "${FAKE}/calls")"
check "ロックを残さない" no "$([ -e "${st}/lock" ] && echo yes || echo no)"

# 判断待ちの一覧
: >"${FAKE}/calls"
check "一覧は成功する" 0 "$(run list)"
check "一覧を出すだけで更新しない" "" "$(upgrades)"
check "名指しで入れたものだけを判断に回す" "npm:cf,tool,held,app" "$(/usr/bin/jq -r '.waiting | map(.name) | join(",")' "${FAKE}/out")"
check "記録した一覧と同じものを出す" "$(names "${st}/pending.json")" "$(/usr/bin/jq -r '.waiting | map(.name) | join(",")' "${FAKE}/out")"
check "patch でないものが一緒に上がるなら理由を残す" "一緒に libbig 1.9.8 → 2.0.0 が上がる" "$(/usr/bin/jq -r '.waiting[] | select(.name == "tool").reason' "${FAKE}/out")"
check "cask と pin は選べない" "app,held" "$(/usr/bin/jq -r '.waiting | map(select(.selectable | not).name) | sort | join(",")' "${FAKE}/out")"
check "部品と対象外は名前だけを出す" "libbig stray 0" "$(/usr/bin/jq -r '"\(.parts[0].name) \(.unmanaged[0].name) \(.errors | length)"' "${FAKE}/out")"

# 選んだものの更新
check "一覧に無い ID は断る" 1 "$(run apply formula:tool@0.23.5_1 formula:evil@1.0.0)"
check "1 つでも一覧に無ければ、ほかも更新しない" "" "$(upgrades)"
check "一覧と違う版は断る" 1 "$(run apply mise:npm:cf@9.9.9)"
check "部品は断る" 1 "$(run apply formula:libbig@2.0.0)"
check "cask は断る" 1 "$(run apply cask:app@1.0.1)"
check "ID が無ければ断る" 1 "$(run apply)"
check "断ったときは何も更新しない" "" "$(upgrades)"
check "選んだものを更新する" 0 "$(run apply formula:tool@0.23.5_1)"
check "選んだものだけを更新する" "brew upgrade --formula tool;" "$(upgrades)"
check "更新した ID を出す" '["formula:tool@0.23.5_1"]' "$(/usr/bin/jq -c '.updated | map(.id)' "${FAKE}/out")"
check "済んだものを一覧から除く" "npm:cf,held,app" "$(names "${st}/pending.json")"
check "済んだものをもう一度は受け付けない" 1 "$(run apply formula:tool@0.23.5_1)"

# 見送り
check "一覧に無いものは見送れない" 1 "$(run skip formula:held@9.9.9)"
check "見送る" 0 "$(run skip formula:held@1.0.1)"
check "見送りを記録する" '["formula:held@1.0.1"]' "$(/usr/bin/jq -c . "${st}/skipped.json")"
run list >/dev/null
check "見送った版は出さない" "npm:cf,app" "$(names "${st}/pending.json")"
sed -i '' 's/"current_version":"1.0.1","pinned":true/"current_version":"1.0.2","pinned":true/' "${FAKE}/brew.json"
run list >/dev/null
check "次の版が出たら、また出す" "npm:cf,held,app" "$(names "${st}/pending.json")"

check "知らない引数と、引数の無い起動は断る" "2 2 2" "$(run --review) $(run) $(run patch x)"

# 証明書の束
ca_setup() { # 名前 dry-run に足す行
  setup "$1"
  echo '{}' >"${FAKE}/mise.json"
  echo '{"formulae":[{"name":"ca-certificates","installed_versions":["2026-12-02"],"current_version":"2027-01-05","pinned":false}],"casks":[]}' >"${FAKE}/brew.json"
  printf '==> Would upgrade 1 requested outdated package\nca-certificates 2026-12-02 -> 2027-01-05 (1KB)\n%b' "$2" >"${FAKE}/dry-ca-certificates"
}
ca_setup ca ''
echo old >"${FAKE}/cert"; echo new >"${FAKE}/bundle"
check "入れ直しが要るだけなら失敗にしない" 0 "$(run patch)"
check "証明書の束が違えば、入れ直しを頼む" 1 "$(out '.actions[]' | grep -c 'sudo /usr/bin/install .*/bundle .*/cert$')"
cp "${FAKE}/bundle" "${FAKE}/cert"; run patch >/dev/null
check "入れ直したら頼まない" 0 "$(out '.actions | length')"
check "ca-certificates を自動で更新する" "brew upgrade --formula ca-certificates;" "$(upgrades)"
ca_setup ca-drag '==> Would upgrade 1 dependent\nlibbig 1.9.8 -> 2.0.0\n'
run patch >/dev/null
check "ほかの大きな更新が一緒なら ca-certificates も更新しない" "" "$(upgrades)"

# patch の結果の記録
setup history
summary() { run list >/dev/null; /usr/bin/jq -c "$1" "${FAKE}/out"; }
check "まだ動いていなければ、終わった日時は無い" null "$(summary .patch.last_finished)"
touch "${FAKE}/fail-aws"
run patch >/dev/null
run patch >/dev/null
check "更新したものを日時と一緒に出す" '["lima","libfix"] true' "$(summary '.patch.updated | map(.name)') $(out '.patch.updated | all(.at | test("^[0-9-]{10} [0-9:]{5}$"))')"
check "続いている失敗を 1 件にまとめる" '[["aws",2]]' "$(summary '.patch.failed | map([.name, .count])')"
echo 'mise WARN Could not check 1 tools for updates: pnpm' >"${FAKE}/mise.err"
cp "${FAKE}/mise.json" "${FAKE}/mise.bak"; echo '{}' >"${FAKE}/mise.json"
run patch >/dev/null
check "確認が欠けた回に出なくても、失敗は直ったとみなさない" '["aws"]' "$(summary '.patch.failed | map(.name)')"
check "確認できなかったものを出す" '[["mise の 1 件を確認できない",1]]' "$(summary '.patch.errors | map([.message, .count])')"
: >"${FAKE}/mise.err"; mv "${FAKE}/mise.bak" "${FAKE}/mise.json"; rm "${FAKE}/fail-aws"
run patch >/dev/null
check "直った失敗と確認は出さない" '[[],[]]' "$(summary '[.patch.failed, .patch.errors]')"
check "直った後の更新は出す" 1 "$(summary '.patch.updated | map(select(.name == "aws")) | length')"
/usr/bin/jq 'map(.time -= 5 * 86400 | .at = "2026-12-28 11:10")' "${st}/runs.json" >"${FAKE}/runs" && cp "${FAKE}/runs" "${st}/runs.json"
check "4 日より前の結果は出さず、止まっていれば日時で分かる" '[0,"2026-12-28 11:10"]' "$(summary '[(.patch.updated | length), .patch.last_finished]')"
echo old >"${FAKE}/cert"; echo new >"${FAKE}/bundle"
check "頼む操作は、今の状態を調べて出す" 1 "$(summary '.patch.actions | length')"

setup changed
run list >/dev/null
sed -i '' 's/1\.4\.0/2.0.0/' "${FAKE}/mise.json"
check "説明と違う版になっていたら失敗にする" 1 "$(run apply mise:npm:cf@1.4.0)"
check "説明と違う版は更新しない" " mise:npm:cf@1.4.0" "$(upgrades) $(/usr/bin/jq -r '.changed[0].id' "${FAKE}/out")"

setup failures
touch "${FAKE}/fail-aws"
echo 'mise WARN Could not check 2 tools for updates: http:gwscli, pnpm' >"${FAKE}/mise.err"
check "失敗があれば 1 で終わる" 1 "$(run patch)"
check "失敗と、確認できなかったものを出す" "aws mise の 1 件を確認できない" "$(out '"\(.failed[0].name) \(.errors[0])"')"
check "失敗があっても、更新したものを出す" "lima,libfix" "$(out '.updated | map(.name) | join(",")')"
check "1 件の失敗で残りを止めない" 1 "$(upgrades | grep -c 'brew upgrade --formula lima')"
run list >/dev/null
check "一覧が欠けていることを出す" '["mise の 1 件を確認できない"]' "$(/usr/bin/jq -c .errors "${FAKE}/out")"

setup none
echo '{}' >"${FAKE}/mise.json"; echo '{"formulae":[],"casks":[]}' >"${FAKE}/brew.json"
check "古いものが無ければ成功する" 0 "$(run patch)"
check "古いものが無ければ更新したものも空" "[]" "$(/usr/bin/jq -c .updated "${FAKE}/out")"
run list >/dev/null
check "古いものが無ければ一覧は空" "[]" "$(/usr/bin/jq -c .waiting "${FAKE}/out")"

setup dry
check "試運転は成功する" 0 "$(run --dry-run patch)"
check "試運転でも出力は JSON だけにする" 3 "$(out '.updated | length')"
check "試運転では更新しない" "" "$(upgrades)"
run --dry-run list >/dev/null
check "試運転の状態は別の場所に書く" "no yes" "$([ -e "${st}/pending.json" ] && echo yes || echo no) $([ -e "${st}/dry-run/pending.json" ] && echo yes || echo no)"

# ---------- LaunchAgent の入れ替え ----------
setup agent
stub launchctl <<'S'
f="${FAKE}/loaded"
case "$1" in
  print) grep -qxF "${2##*/}" "${f}" ;;
  bootout) grep -vxF "${2##*/}" "${f}" >"${f}.new"; mv "${f}.new" "${f}" ;;
  bootstrap) basename "$3" .plist >>"${f}"; [ -e "$3" ] ;;
esac
S
agents="${FAKE}/home/Library/LaunchAgents"; old_st="${st}-notify"
mkdir -p "${agents}" "${old_st}"
touch "${agents}/com.ykm4.tool-updates-notify.plist" "${agents}/com.ykm4.tool-updates.plist"
echo com.ykm4.tool-updates-notify >"${FAKE}/loaded"
echo '["formula:held@1.0.1"]' >"${old_st}/skipped.json"; echo 前の記録 >"${FAKE}/home/Library/Logs/tool-updates-notify.log"
# テンプレートの記法は plist のハッシュのコメントだけなので、そのまま動かせる。
agent() { HOME="${FAKE}/home" PATH="${stubs}:/usr/bin:/bin" /bin/bash "${root}/home/.chezmoiscripts/run_onchange_after_40-tool-updates-agent.sh.tmpl"; }
agent
check "古い LaunchAgent を外し、新しいものだけを登録する" "com.ykm4.tool-updates" "$(cat "${FAKE}/loaded")"
check "古い plist を消す" "com.ykm4.tool-updates.plist" "$(ls "${agents}")"
run list >/dev/null
check "見送りの記録を引き継ぐ" 0 "$(out '.waiting | map(select(.name == "held")) | length')"
check "ログを引き継ぐ" 1 "$(grep -c 前の記録 "${FAKE}/home/Library/Logs/tool-updates.log")"
agent
check "もう一度動かしても 1 つだけにする" "com.ykm4.tool-updates" "$(cat "${FAKE}/loaded")"

echo "成功 ${pass} 件・失敗 ${fail} 件"
[ "${fail}" = 0 ]
