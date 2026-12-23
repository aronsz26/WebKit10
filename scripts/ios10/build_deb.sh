#!/bin/bash
# packs $WEBKIT10_ROOT/out into a .deb next to it. dpkg-deb runs on the linux box, gzip so every cydia can read it
set -euo pipefail
P="$(cd "$(dirname "$0")/../../packaging/ios10" && pwd)"; O="$WEBKIT10_ROOT/out"; export COPYFILE_DISABLE=1
[ -f "$O/webkit10/WebKit10Safari.dylib" ] || { echo "run scripts/ios10/build_safari.py first"; exit 1; }
[ ! -e "$O/webkit10/fonts/AppleColorEmoji.ttf" ] || { echo "apple's emoji font must not go into a package"; exit 1; }
V=$(sed -n 's/^Version: //p' "$P/control"); T=$(mktemp -d); trap 'rm -rf "$T"' EXIT
mkdir -p "$T/DEBIAN" "$T/private/var/lib" "$T/Library/MobileSubstrate"
cp "$P"/* "$T/DEBIAN/"; cp -R "$O/webkit10" "$T/private/var/lib/"; cp -R "$O/DynamicLibraries" "$T/Library/MobileSubstrate/"
find "$T" -name .DS_Store -delete; find "$T" -type d -exec chmod 755 {} +; find "$T" -type f -exec chmod 644 {} +
chmod 755 "$T"/DEBIAN/p* "$T/private/var/lib/webkit10/WebKit10Safari.dylib" "$T/Library/MobileSubstrate/DynamicLibraries/WebKit10Safari.dylib"
echo "Installed-Size: $(du -sk "$T" | cut -f1)" >> "$T/DEBIAN/control"
F="com.aronsz26.webkit10_${V}_iphoneos-arm.deb"
tar -C "$T" --no-xattrs -czf - . | ssh "$WEBKIT10_LD_HOST" 'd=$(mktemp -d); mkdir $d/p; tar xzf - -C $d/p; dpkg-deb --root-owner-group -Zgzip -z9 --uniform-compression -b $d/p $d/o.deb >&2; cat $d/o.deb; rm -rf $d' > "$WEBKIT10_ROOT/$F"
echo "$WEBKIT10_ROOT/$F"
