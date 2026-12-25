#!/bin/sh
# Builds build/Evenly.app, or the app at the path it is given, signed with the certificate from certificate.sh. The signature asks
# for that certificate, not for the exact build, so the screen recording permission outlives a rebuild.
set -e
cd "$(dirname "$0")/.."
CERTIFICATE=$(security find-certificate -c "Evenly Signing" -Z 2>/dev/null | awk '/^SHA-1 hash:/ { print $3 }')
[ -n "$CERTIFICATE" ] || { echo "Run scripts/certificate.sh first." >&2; exit 1; }
swift build -c release
APP=${1:-build/Evenly.app}
rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS"
cp .build/release/Evenly "$APP/Contents/MacOS/Evenly"
cat > "$APP/Contents/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleIdentifier</key><string>dev.d41sy.evenly</string>
    <key>CFBundleName</key><string>Evenly</string>
    <key>CFBundleExecutable</key><string>Evenly</string>
    <key>CFBundlePackageType</key><string>APPL</string>
    <key>CFBundleShortVersionString</key><string>0.1</string>
    <key>CFBundleVersion</key><string>1</string>
    <key>LSMinimumSystemVersion</key><string>26.0</string>
    <key>LSUIElement</key><true/>
</dict>
</plist>
PLIST
codesign --force --options runtime --sign "$CERTIFICATE" --requirements \
    "=designated => identifier \"dev.d41sy.evenly\" and certificate leaf = H\"$CERTIFICATE\"" "$APP"
echo "$APP"
