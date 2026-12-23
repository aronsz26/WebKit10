#!/usr/bin/env python3
"""builds the engine as a library for the safari of ios 10 on arm64: . env.sh && python3 scripts/ios10/build_safari.py  ->  $WEBKIT10_ROOT/out/
same sources and flags as the app (meow.toml) plus safari10/*.m. "compile" stops before the link, "loader" builds the small loader alone"""
import os, sys, tomllib, subprocess, shutil, shlex, pathlib, concurrent.futures as cf
S = pathlib.Path(__file__).resolve().parents[2]; os.chdir(S)
W = pathlib.Path(os.environ['WEBKIT10_ROOT']).resolve(); I = W
T = tomllib.load(open('meow.toml', 'rb')); app = T['target']['app-arm64']
TC, SDK, DEPS = os.environ['YOZORA_TC'], os.environ['YOZORA_SDK_V64'], os.environ['YOZORA_CORE_DEPS']
base = [TC+'/clang', '-target', 'arm64-apple-ios'+os.environ['YOZORA_ARM64_MIN'], '-mcpu='+os.environ['YOZORA_ARM64_CPU'], '-isysroot', SDK]
exp = lambda a: a.replace('${DEPS}', DEPS).replace('${slice}', 'arm64')
count = 'YOZORA_PROFILE_LIBS' in os.environ
if count: base.append('-DYZ_PROFILE_COUNTS')
objdir = I/('work/safariobj-zaehlen' if count else 'work/safariobj'); objdir.mkdir(parents=True, exist_ok=True); (S/'build/arm64').mkdir(parents=True, exist_ok=True)
out = I/'out'; res = out/'webkit10'; lib = res/'WebKit10Safari.dylib'; out.mkdir(exist_ok=True)
if 'loader' not in sys.argv:
    files = [f for src in app['src'] for f in src['files'] if not f.endswith('app_main.m')]+['safari10/YZSafariEnvironment.m', 'safari10/YZSafariPage10.m', 'safari10/YZSafariHooks10.m', 'safari10/YZSafariReader10.m', 'safari10/YZNoMetal.mm']
    hdr = max(p.stat().st_mtime for d in ('app', 'core', 'core/core', 'safari10') for p in pathlib.Path(d).glob('*.h'))
    def cc(f):
        o = objdir/(f.replace('/', '_')+'.o')
        if o.exists() and o.stat().st_mtime > max(hdr, os.stat(f).st_mtime): return o, 0, ''
        r = subprocess.run(base+[exp(a) for a in app['cflags'] if not (f.endswith('.mm') and a.startswith('-std='))]+['-Wno-cast-function-type-mismatch', '-Wno-deprecated-declarations']+([] if f.endswith('.mm') else ['-include', 'safari10/YZSafariPrefix.h'])+['-c', f, '-o', str(o)], capture_output=True, text=True)
        return o, r.returncode, r.stderr
    objs, bad = [], False
    with cf.ThreadPoolExecutor(8) as ex:
        for o, rc, err in ex.map(cc, files):
            objs.append(str(o))
            if rc: bad = True; print(err[:5000])
    if bad: sys.exit('compile failed')
    if 'compile' in sys.argv: sys.exit(0)
    build = pathlib.Path(os.environ['YOZORA_WEBCORE_IOS_BUILD'])/'arm64'
    subprocess.run([sys.executable, '-B', 'scripts/export_link_line.py', str(build), 'build/arm64/link.rsp'], check=True)
    words = [w if not (w.endswith(('.a', '.o')) and not w.startswith('/')) else str(build/w) for w in shlex.split(open('build/arm64/link.rsp').read())]
    shutil.rmtree(res, ignore_errors=True); res.mkdir(parents=True)
    # only the entry point is exported, or dyld merges our weak c++ symbols with those of apple's javascriptcore
    r = subprocess.run(base+['-dynamiclib', '-install_name', '/private/var/lib/webkit10/WebKit10Safari.dylib', '-Wl,-exported_symbol,_webkit10_safari_start', '-Wl,-headerpad_max_install_names',
                       '-Wl,-dead_strip', '-Wl,-map,build/arm64/WebKit10Safari.map', '-o', str(lib)]+objs+words+['-framework', 'CoreLocation', '-framework', 'SystemConfiguration', '-framework', 'Security'], capture_output=True, text=True)
    print('\n'.join(l[:300] for l in r.stderr.splitlines()[:60] if 'was built for newer' not in l))
    if r.returncode: sys.exit('link failed')
    shutil.copy(lib, 'build/arm64/WebKit10Safari.unstripped')
    subprocess.run([TC+'/strip', '-x', '-S', str(lib)], check=True)
    # no paths of the build machine in the package
    data = lib.read_bytes()
    for here in sorted({str(W).encode(), str(S).encode(), str(pathlib.Path(TC).resolve().parent).encode()}, key=len, reverse=True): data = data.replace(here, b'/build'.ljust(len(here), b'/'))
    lib.write_bytes(data)
    subprocess.run([TC+'/ldid', '-S', str(lib)], check=True)
    for key in ('file', 'tree'):
        for e in T['ipa']['ipa-arm64'].get(key, []):
            p, to = pathlib.Path(e['from']), e['to']
            if to in ('Yozora', 'WebKit10', 'Info.plist') or to.startswith(('Default', 'Icon', 'AppIcon', 'LaunchScreen')) or p.name == 'Yozora': continue
            if to.startswith(('LaunchImage', 'Fox', 'fox', 'senko', 'yozora', 'yz-logo', 'yz-wordmark', 'zh-Hans')): continue
            dst = res/to; dst.parent.mkdir(parents=True, exist_ok=True)
            shutil.copytree(p, dst, dirs_exist_ok=True) if p.is_dir() else shutil.copy(p, dst)
    shutil.copy('LICENSE', res/'LICENSE')
    for n in ('fonts/AppleColorEmoji.ttf', 'NOTICE-Emoji.txt'): (res/n).unlink(missing_ok=True)
sub = out/'DynamicLibraries'; sub.mkdir(exist_ok=True); small = sub/'WebKit10Safari.dylib'
subprocess.run(base+['-fno-objc-arc', '-Os', '-Wall', '-Wextra', '-Wno-deprecated-declarations', '-dynamiclib', '-install_name', '/Library/MobileSubstrate/DynamicLibraries/WebKit10Safari.dylib', 'safari10/WebKit10Loader.m',
                '-framework', 'Foundation', '-framework', 'UIKit', '-lobjc', '-o', str(small)], check=True)
subprocess.run([TC+'/ldid', '-S', str(small)], check=True)
(sub/'WebKit10Safari.plist').write_text('{ Filter = { Bundles = ( "com.apple.mobilesafari" ); }; }\n')
print(out, sum(p.stat().st_size for p in out.rglob('*') if p.is_file())//1024//1024, 'MB')
