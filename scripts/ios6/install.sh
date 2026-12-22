#!/bin/bash
# install.sh root@iphone : puts out/safari on the phone over ssh. leave safari with the home button first, so it saves its tabs
set -eu
cd "$WEBKIT6_ROOT/out/safari"; export COPYFILE_DISABLE=1
[ -f webkit6/WebKit6Safari.dylib ] || { echo "run scripts/ios6/build_safari.py first"; exit 1; }
tar czf - webkit6 | ssh "$1" 'mkdir -p /private/var/lib && cd /private/var/lib && tar xzf - && chown -R root:wheel webkit6 && chmod 755 webkit6 && mkdir -p webkit6/data && chown -R mobile:mobile webkit6/data && chmod 700 webkit6/data'
tar czf - Preferences | ssh "$1" 'cd /Library/PreferenceLoader && tar xzf - && chown root:wheel Preferences Preferences/WebKit6* && chmod 755 Preferences && chmod 644 Preferences/WebKit6*'
tar czf - DynamicLibraries | ssh "$1" 'cd /Library/MobileSubstrate && tar xzf - && chown root:wheel DynamicLibraries DynamicLibraries/WebKit6Safari.* && chmod 755 DynamicLibraries'
echo "installed, close safari in the app switcher and open it again"
