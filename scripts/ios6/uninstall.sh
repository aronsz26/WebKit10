#!/bin/bash
# uninstall.sh root@iphone : safari is stock again after its next start. also deletes cookies and data of the new engine
set -eu
ssh "$1" 'rm -rf /private/var/lib/webkit6 /Library/MobileSubstrate/DynamicLibraries/WebKit6Safari.* /Library/PreferenceLoader/Preferences/WebKit6.plist /Library/PreferenceLoader/Preferences/WebKit6.png /Library/PreferenceLoader/Preferences/WebKit6@2x.png /var/mobile/Library/Preferences/com.aronsz26.webkit6.safari*'
