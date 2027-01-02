#!/bin/bash
# ツールの更新は Claude の定期タスクが動かすので、以前の LaunchAgent を外す。
set -eu
label=com.ykm4.tool-updates
domain="gui/$(id -u)"

if launchctl print "$domain/$label" >/dev/null 2>&1; then
  launchctl bootout "$domain/$label"
fi
rm -f "$HOME/Library/LaunchAgents/$label.plist"
