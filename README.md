# WebKit10

A current WebKit inside the real Safari of iOS 10, made for the first iPhone SE.

Safari on iOS 10 still runs Apple's engine from 2017. Many sites lose their layout or stay white. WebKit10 swaps the engine under Safari for WebKit 2.54.3 (the 2026 WebKitGTK release). Everything around the page is still Apple's Safari: the bars, tabs, bookmarks, history, Reader and search. There is no extra browser app and no proxy server, pages load and run on the phone itself.

It is the iOS 10 sibling of [WebKit6](https://github.com/aronsz26/WebKit6).

**Before**, stock Safari on an iPhone SE with iOS 10.3.3 (GitHub, MDN, Excalidraw):

![stock Safari: GitHub and MDN have no layout, Excalidraw stays white](docs/ios10/before.png)

**After**, same phone, same Safari, same pages:

![Safari with WebKit10: all three pages load and look right](docs/ios10/after.png)

## What works

- Modern HTTPS, CSS and JavaScript in Safari, with the JIT, WebAssembly and WebGL
- Tabs, back and forward, bookmarks, history, sharing, find on page, Reader, Request Desktop Site, restoring tabs after a restart
- Private Browsing keeps its cookies and storage apart
- YouTube, other videos and full screen
- Touch on pages that draw or drag: maps zoom with two fingers, chess boards, Excalidraw, sliders, galleries that snap
- Pop-ups, `alert()` and `confirm()`, select lists, date and file pickers, long press menus, downloads
- Turning the phone keeps your place on the page (1.0.3 beta)
- Safari asks about a certificate it does not know (1.0.3 beta)
- About 100 sites were opened and looked at on the SE, almost all of them work

Heavy pages load as fast as with Apple's engine or faster, light ones take a bit longer.

## Turning it off

Tap the share button in Safari, scroll the lower row to the end and tap **Turn WebKit10 Off**. Safari closes, your tabs stay. The same button turns it on again.

If Safari crashes three times right after starting, it goes back to Apple's engine by itself and tells you.

## Compatibility

- Tested on one phone: iPhone SE (1st generation) with iOS 10.3.3, doubleH3lix
- 64-bit devices only. Other iPhones on iOS 10 are untested, so are iPads. The iPhone 5s and 6 have half the memory of the SE, expect trouble with big sites
- Jailbreak with MobileSubstrate
- Meridian does not work yet: Safari may not read the engine there, so the package installs but nothing changes (seen on an iPhone 7)
- About 145 MB of free space

## Known limitations

- Silent videos do not start on their own, so the top of apple.com can stay empty
- Only Safari changes. Mail, the App Store and web views in other apps keep Apple's WebKit
- AVIF pictures and service workers are missing
- Big sites need a lot of memory. A chess game on chess.com takes about 800 MB, iOS ends Safari at 1400 MB on the SE
- Some sites ask for a check that you are human or refuse the browser, Tripadvisor, Etsy and the Guardian for example
- WebP pictures are missing in Reader, which Apple's engine still draws
- "Clear History and Website Data" in the settings does not clear the new engine. Its data is in `/private/var/lib/webkit10/data`
- Not tested yet: signing in, paying, long everyday use

## Installation

The stable version is 1.0.2. 1.0.3 is a beta and only on the releases page, marked as pre-release.

Add `http://cydia.classicproject.app/` in Cydia under Sources and install WebKit10. Or get the `.deb` from the [releases](https://github.com/aronsz26/WebKit10/releases) and install it with Filza, or over ssh with `dpkg -i`.

Then close Safari in the app switcher and open it again. No respring needed.

Removing the package brings back the stock Safari and deletes the cookies and data of the new engine.

## How it works

From iOS 8 on Safari shows pages in a `WKWebView`, whose pages run in a process of their own. The system copy of WebKit cannot be replaced, too much depends on it. So Safari keeps its web view, but it stays empty: a small Substrate loader opens the new engine in Safari only and hooks the calls Safari makes to that view. As long as a tab has a page of the new engine, the answers (address, title, progress, back and forward list, picture of the tab) come from there, and its page view lies on top.

- JavaScript is compiled into memory that is mapped twice, once writable and once executable
- scrolling moves finished tiles on a thread of its own, so the page keeps moving while scripts run
- the engine is built for arm64 with a profile recorded on the SE
- memory is watched while a page runs, unused memory goes back to the system
- script size and run time have limits per device (`core/yozora_budget.c`)

The Safari part is in `safari10/`, the engine in `core/`, the changes to WebKit in `core/patches/`.

## Building

You need a Mac, the patched iOS 16.5 SDK from [Theos](https://theos.dev), clang from LLVM, `ldid`, python 3.12, cmake, ninja, and a Linux machine with `dpkg-deb` that you can reach over ssh.

```bash
cp scripts/ios10/env.example.sh env.sh     # fill in the paths
. ./env.sh
for s in core text web; do python3 -B scripts/fetch_${s}_deps.py; done
python3 -B scripts/fetch_darwin_sources.py
python3 -B scripts/fetch_network_sources.py
bash scripts/build_core_deps.sh
python3 -B scripts/build_web_deps.py ios
bash scripts/build_text_deps.sh ios
bash scripts/build_webcore_ios.sh webcore
python3 scripts/ios10/build_safari.py
scripts/ios10/build_deb.sh
```

The package ends up in `$WEBKIT10_ROOT`.

## AI disclosure

The code WebKit10 adds to Yozora was written mostly with Claude Code, under my direction and tested on my own devices.

## Credits and license

WebKit10 is a modified version of [Yozora](https://github.com/sqmrak/yozora) by sqmrak and contributors, who ported WebKit to old iOS. Without that work this would not exist. Changed in December 2026: built into the Safari of iOS 10 instead of a browser of its own, touch and pointer events, find on page, memory, loading and font fixes. Yozora's own readme is in [docs/yozora.md](docs/yozora.md).

Free software under the GNU General Public License version 3, see [LICENSE](LICENSE). WebKit and the bundled libraries and fonts keep their own licenses. Not affiliated with Apple.
