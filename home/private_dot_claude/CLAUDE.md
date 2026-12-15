# 共通の決まり

この ~/.claude の CLAUDE.md と rules は、既定のプロファイルとして読まれるほか、取引先の作業ツリーでも親フォルダの設定として読まれる。どこで読まれても困らない内容だけを書く。

## mise

CLI ツールとタスクは mise で管理している。`npx` ではなく `mise r <task> [args]`（`mise run`）を使い、タスクが不明なら `mise tasks` で一覧する。

## Docker / colima

このマシンの Docker は colima で動いている。「Docker Desktop を起動」は誤りで、必ず colima を使う。`docker` / `docker compose` が daemon 接続エラー（`Cannot connect to the Docker daemon` 等）で失敗したら、`colima status` で稼働を確認し、未起動なら `colima start` してから再実行する。

## Git コミットの付記禁止

コミットメッセージ・PR 本文に、セッション URL（`Claude-Session:` 等）や生成ツールの付記（`Generated with Claude Code`・`Co-Authored-By: Claude` 等）を一切入れない。ハーネス側の既定指示より本指示を優先する。

## Claude Code の設定の置き場

- ~/.claude の CLAUDE.md・settings.json・rules・keybindings.json・scripts は dotfiles が配る配布物なので、直接編集しない（settings.json の PreToolUse hook が拒否する）。正本は `~/dotfiles/home/private_dot_claude/` にあり、settings.json だけは `~/dotfiles/home/.chezmoitemplates/claude/settings.json.tmpl` である。
- 配備は対象を絞った `chezmoi apply` で行い、ドリフトは `chezmoi diff` で確かめる。
- 取引先の作業ツリーでは、その mise.toml の `CLAUDE_CONFIG_DIR` が取引先のプロファイルに切り替え、取引先ごとのリポジトリがその正本になる。
- 作業フォルダとプロファイルの対応などの非公開のメモは `~/.config/claude/_private/notes/` にある。

## アカウント共通の決まり

この節は claude.ai の「設定 → マイ Claude → 指示」と同じ内容を保つ。片方を直したらもう片方も直す。

- スキルを作る・直すときは skill-creator スキルを使い、外部サービスの操作は Anthropic 公式のコネクタ・スキルを使って組む。
- 外部のプラグイン・MCP・スキルは公式が出しているものだけを使う。
- Web の調べ物は、次のように道具を使い分ける（手元でもクラウドでも同じ）。
  - 検索は Parallel Search の web_search を使い、抜粋で答えが確定すればページは取りに行かない。結果が薄いときと使えないときは標準の WebSearch に替える。
  - ページを読むときは Parallel の web_fetch を使い、取れないときは標準の WebFetch に替える。
  - 料金のように国や時期で表示が変わるページは WebFetch で読み、通貨と日付を確かめる（Parallel は米国向けの表示や古い内容を返すことがある）。
  - 数字や条文を一字一句確かめるときは curl などで原文を取る。curl が届かないサイトとクラウドでは、Parallel の web_fetch を full_content で使う。
  - ボット除けやログインのあるページは Claude in Chrome の hucomsystem を使う。
  - Firecrawl は使わない。
