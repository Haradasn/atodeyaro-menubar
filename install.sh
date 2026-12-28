#!/bin/bash
# Builds the app, puts it in ~/Applications and opens it. Run it again to update.
set -euo pipefail
cd "$(dirname "$0")"
bash ./build.sh

name="あとでやろメモ.app"
pkill -x AtodeyaroMenuBar && sleep 1 || true
mkdir -p "$HOME/Applications"
rm -rf "$HOME/Applications/$name"
cp -R "build/$name" "$HOME/Applications/"
open "$HOME/Applications/$name"
echo "メニューバーの ✓ から開けます。"
