# 共通の決まり

この ~/.claude の CLAUDE.md と rules は、既定のプロファイルで読まれる。取引先のプロファイルから読み込むこともあるので、どこで読まれても困らない内容だけを書く。

## mise

CLI ツールとタスクは mise で管理している。`npx` ではなく `mise r <task> [args]`（`mise run`）を使い、タスクが不明なら `mise tasks` で一覧する。

## Docker / colima

このマシンの Docker は colima で動いている。「Docker Desktop を起動」は誤りで、必ず colima を使う。`docker` / `docker compose` が daemon 接続エラー（`Cannot connect to the Docker daemon` 等）で失敗したら、`colima status` で稼働を確認し、未起動なら `colima start` してから再実行する。

## Claude Code の設定の置き場

- ~/.claude の設定は dotfiles が配るので、直接編集しない。`~/dotfiles/home/private_dot_claude/` を直し、対象を絞った `chezmoi apply` で配備する。正本と配備先の差分は `chezmoi diff` で確かめる。
- 取引先の作業ツリーの設定は、取引先ごとのリポジトリが配る。
- `rules/claude-ai-instructions.md` は claude.ai の「設定 → マイ Claude → 指示」と同じ内容を保つ。直したら `pbcopy < ~/.claude/rules/claude-ai-instructions.md` でコピーして貼り替えるよう、ユーザーに伝える。
