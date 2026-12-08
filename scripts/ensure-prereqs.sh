#!/bin/bash
# hooks.read-source-state.pre から毎回実行される。
# 新マシンでは Homebrew と 1Password を導入する。
# 1Password の認証はここでは確かめない。確かめると、秘密を使わない対象の apply や diff でも毎回承認が要るため。
# 1Password を読むテンプレートは、未認証なら op のエラーを出して失敗する。
set -eu

export PATH="/opt/homebrew/bin:$PATH"

if ! command -v brew >/dev/null 2>&1; then
  echo "[ensure-prereqs] Homebrew をインストールします..." >&2
  /bin/bash -c "$(curl -fsSL https://raw.githubusercontent.com/Homebrew/install/HEAD/install.sh)"
fi

if ! command -v op >/dev/null 2>&1; then
  echo "[ensure-prereqs] 1Password (app + CLI) をインストールします..." >&2
  brew install --cask 1password 1password-cli
fi
