#!/bin/bash
# Claude via Proxy · macOS beta. Bash 3.2+, no sudo or system network changes.
set -euo pipefail
umask 077
PATH=/usr/bin:/bin:/usr/sbin:/sbin
export PATH
version='3.0.0'
arch=$(uname -m)
if [[ $(uname -s) != Darwin || $(id -u) == 0 ]]; then
  echo 'Open Terminal on macOS without sudo.' >&2
  exit 1
fi
if [[ $(sysctl -n hw.optional.arm64 2>/dev/null || echo 0) == 1 ]]; then arch=arm64; fi
case "$arch" in
  arm64) cpu=arm64; digest='5a772a356a70e2a711356ad2c8704417e1b8ede54e260868e3b90a106cae094f';;
  x86_64) cpu=amd64; digest='53235edf3ce962dca17d37b1a94fed49bf2d625c2155dec27889fadec72531a6';;
  *) echo 'Unsupported processor'; exit 1;;
esac
major=$(sw_vers -productVersion | cut -d. -f1)
if (( major < 13 )); then echo 'Requires macOS 13+'; exit 1; fi
base="$HOME/Applications"
app="$base/Claude via Proxy.app"
bin="$app/Contents/MacOS/ClaudeViaProxy"
mkdir -p "$base"
if [[ -e "$app" && ! -f "$app/Contents/Resources/cvp-managed" ]]; then
  echo 'An existing unmanaged Claude via Proxy.app was found. Move it aside first.' >&2
  exit 1
fi
if [[ -x "$bin" && -f "$app/Contents/Resources/cvp-managed" ]] &&
   [[ $(cat "$app/Contents/Resources/cvp-managed") == "$version" ]] &&
   codesign --verify --strict "$app" 2>/dev/null; then
  exec "$bin" menu </dev/tty
fi
echo "Claude via Proxy $version · macOS $arch · Beta"
echo 'macOS: нет системной блокировки прямого трафика. Без нотариального заверения Apple.'
echo 'No system firewall lock. The launcher is not notarized by Apple.'
printf 'Install in ~/Applications? [y/N] '
read -r answer </dev/tty
case "$answer" in y|Y|д|Д) ;; *) exit 0;; esac
stage=$(mktemp -d "$base/.cvp.XXXXXXXX")
clean() {
  case "$stage" in "$base"/.cvp.????????) rm -rf -- "$stage";; esac
}
trap clean EXIT
new="$stage/Claude via Proxy.app"
mkdir -p "$new/Contents/MacOS" "$new/Contents/Resources"
file="$new/Contents/MacOS/ClaudeViaProxy"
fetch() {
  curl -q -fsSL --proto '=https' --proto-redir '=https' --max-time 180 --retry 2 "$1" -o "$2"
  if [[ $(shasum -a 256 "$2" | cut -d ' ' -f1) != "$3" ]]; then echo 'SHA-256 mismatch' >&2; exit 1; fi
}
fetch "https://github.com/przzhk/claude-via-proxy/releases/download/v$version/cvp-darwin-$cpu" "$file" "$digest"
chmod 700 "$file"
fetch "https://raw.githubusercontent.com/przzhk/claude-via-proxy/v$version/assets/claude-3d-v2.png" "$stage/icon.png" 'ac4b2bda3f6ff3dd55f91b243f2288d6a744b082a42bef0de83408dabe87a0fa'
mkdir "$stage/Claude.iconset"
for size in 16 32 128 256 512; do
  sips -z "$size" "$size" "$stage/icon.png" --out "$stage/Claude.iconset/icon_${size}x${size}.png" >/dev/null
  sips -z "$((2*size))" "$((2*size))" "$stage/icon.png" --out "$stage/Claude.iconset/icon_${size}x${size}@2x.png" >/dev/null
done
iconutil -c icns "$stage/Claude.iconset" -o "$new/Contents/Resources/Claude.icns"
echo "$version" > "$new/Contents/Resources/cvp-managed"
cat > "$new/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<plist version="1.0"><dict>
<key>CFBundleIdentifier</key><string>io.github.przzhk.claude-via-proxy</string>
<key>CFBundleName</key><string>Claude via Proxy</string>
<key>CFBundleVersion</key><string>$version</string>
<key>CFBundleShortVersionString</key><string>$version</string>
<key>CFBundlePackageType</key><string>APPL</string>
<key>CFBundleExecutable</key><string>ClaudeViaProxy</string>
<key>CFBundleIconFile</key><string>Claude.icns</string>
<key>LSUIElement</key><true/>
<key>LSMinimumSystemVersion</key><string>13.0</string>
</dict></plist>
PLIST
plutil -lint "$new/Contents/Info.plist"
# Local ad-hoc signature only. Do not alter Apple security settings or the vendor app.
codesign --force --sign - "$new"
codesign --verify --strict "$new"
previous="$base/.cvp-previous-$(date +%s)"
if [[ -e "$app" ]]; then
  [[ ! -e "$previous" ]] || exit 1
  mv "$app" "$previous"
fi
if ! mv "$new" "$app"; then
  if [[ -d "$previous" && ! -e "$app" ]]; then mv "$previous" "$app"; fi
  exit 1
fi
"$bin" menu </dev/tty
