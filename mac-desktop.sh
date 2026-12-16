#!/bin/bash
# Claude via Proxy · macOS beta. Bash 3.2+, no sudo or system network changes.
set -euo pipefail
umask 077
PATH=/usr/bin:/bin:/usr/sbin:/sbin
export PATH
version='3.1.0'
offline=''
if [[ ${1:-} == --offline ]]; then
  offline=$(cd "$(dirname "$0")" && pwd)
fi
arch=$(uname -m)
if [[ $(uname -s) != Darwin || $(id -u) == 0 ]]; then
  echo 'Open Terminal on macOS without sudo.' >&2
  exit 1
fi
if [[ $(sysctl -n hw.optional.arm64 2>/dev/null || echo 0) == 1 ]]; then arch=arm64; fi
case "$arch" in
  arm64) cpu=arm64; digest='7dfcfc20ebfe8f956d258ac18705548a924899923c03c7d942a90914406344e8';;
  x86_64) cpu=amd64; digest='b322ba3167563f672d76486e82872ce8132802c2262ebe64e620eeb27fc9d6f5';;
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
if [[ -f "$app/Contents/Resources/cvp-managed" ]]; then
  prior=$(cat "$app/Contents/Resources/cvp-managed")
  if ! awk -v old="$prior" -v nextver="$version" 'BEGIN{
    if(old !~ /^[0-9]+[.][0-9]+[.][0-9]+$/)exit 1
    split(old,a,"[.]");split(nextver,b,"[.]")
    for(i=1;i<=3;i++)if(a[i]+0!=b[i]+0)exit (a[i]+0>b[i]+0)
  }'; then echo 'Refusing downgrade or invalid version.' >&2; exit 1; fi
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
  if [[ -n "$offline" ]]; then
    cp "$offline/${1##*/}" "$2"
  else
    curl -q -fsSL --proto '=https' --proto-redir '=https' --max-time 180 --retry 2 "$1" -o "$2"
  fi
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
if ! "$bin" selftest; then
  mv "$app" "$stage/rejected.app"
  if [[ -d "$previous" ]]; then mv "$previous" "$app"; fi
  echo 'Startup test failed. Installation rolled back.' >&2
  exit 1
fi
"$bin" menu </dev/tty
