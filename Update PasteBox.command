#!/usr/bin/env bash
# Double-click in Finder, or use "Update PasteBox…" in PasteBox's menu: pulls the latest code, rebuilds,
# replaces /Applications/PasteBox.app and relaunches it. Does nothing when the installed app is current.
set -euo pipefail
cd "$(dirname "$0")"
APP=/Applications/PasteBox.app

git fetch --quiet
latest="$(git rev-parse '@{u}')"
installed="$(plutil -extract PasteBoxCommit raw "$APP/Contents/Info.plist" 2>/dev/null || true)"
if [ "$installed" = "$latest" ]; then
    echo "PasteBox is up to date."
    exit 0
fi

git pull --ff-only
scripts/make-app.sh  # the running app is only replaced after a successful build

# SIGTERM makes PasteBox save and quit; wait up to 10 s so `open` starts the new build, not the old process.
pkill -x PasteBox || true
for _ in $(seq 50); do pgrep -x PasteBox >/dev/null || break; sleep 0.2; done
rm -rf "$APP"
mv PasteBox.app "$APP"
open "$APP"
echo "PasteBox updated to $(git rev-parse --short HEAD) and relaunched. You can close this window."
