#!/bin/bash
# Builds build/あとでやろメモ.app. Needs macOS 14 or later and Apple's Command Line Tools (the full Xcode also works).
set -euo pipefail
cd "$(dirname "$0")"

if [[ "$(uname)" != Darwin ]]; then
  echo "アプリを作れるのは Mac だけです（swift test は Linux でも動きます）" >&2
  exit 1
fi
if ! xcode-select -p >/dev/null 2>&1; then
  echo "Apple の開発ツールがありません。xcode-select --install を実行し、入れ終わったらもう一度どうぞ。" >&2
  exit 1
fi

swift build -c release --product AtodeyaroMenuBar
bin="$(swift build -c release --show-bin-path)"

app="build/あとでやろメモ.app"
rm -rf "$app"
mkdir -p "$app/Contents/MacOS" "$app/Contents/Resources"
cp "$bin/AtodeyaroMenuBar" "$app/Contents/MacOS/"
cp Support/Info.plist "$app/Contents/"

icons="build/AppIcon.iconset"
mkdir -p "$icons"
for size in 16 32 128 256 512; do
  sips -z "$size" "$size" Support/icon.png --out "$icons/icon_${size}x${size}.png" >/dev/null
  if ((size < 512)); then
    sips -z $((size * 2)) $((size * 2)) Support/icon.png --out "$icons/icon_${size}x${size}@2x.png" >/dev/null
  fi
done
iconutil -c icns "$icons" -o "$app/Contents/Resources/AppIcon.icns"

# "-" signs for this Mac only. Set SIGN_IDENTITY to use a certificate of your own.
codesign --force --sign "${SIGN_IDENTITY:--}" "$app"
echo "できました: $app"
