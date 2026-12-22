#!/bin/bash
# packs out/google into out/*.deb, the twin of build_deb.sh
set -euo pipefail
P="$(cd "$(dirname "$0")/../../packaging/ios6-google" && pwd)"; O="$WEBKIT6_ROOT/out"; export COPYFILE_DISABLE=1
[ -f "$O/google/webkit6-google/WebKit6Google.dylib" ] || { echo "run scripts/ios6/build_google.py first"; exit 1; }
V=$(sed -n 's/^Version: //p' "$P/control"); T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
mkdir -p "$T/DEBIAN" "$T/private/var/lib" "$T/Library/MobileSubstrate"
cp "$P"/* "$T/DEBIAN/"; cp -R "$O/google/webkit6-google" "$T/private/var/lib/"; cp "$P/../../LICENSE" "$T/private/var/lib/webkit6-google/"
cp -R "$O/google/DynamicLibraries" "$T/Library/MobileSubstrate/"
find "$T" -name .DS_Store -delete; find "$T" -type d -exec chmod 755 {} +; find "$T" -type f -exec chmod 644 {} +
chmod 755 "$T"/DEBIAN/p* "$T/private/var/lib/webkit6-google/WebKit6Google.dylib" "$T/Library/MobileSubstrate/DynamicLibraries/WebKit6Google.dylib"
echo "Installed-Size: $(du -sk "$T" | cut -f1)" >> "$T/DEBIAN/control"
F="com.aronsz26.webkit6.google_${V}_iphoneos-arm.deb"
tar -C "$T" --no-xattrs -czf - . | ssh "$WEBKIT6_LD_HOST" 'd=$(mktemp -d); mkdir $d/p; tar xzf - -C $d/p; dpkg-deb --root-owner-group -Zgzip -z9 --uniform-compression -b $d/p $d/o.deb >&2; cat $d/o.deb; rm -rf $d' > "$O/$F"
echo "$O/$F"
