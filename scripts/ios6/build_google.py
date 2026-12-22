#!/usr/bin/env python3
"""builds the engine as a library for the google app: . env.sh && python3 scripts/ios6/build_google.py  ->  out/google/
same sources and flags as the app (meow.toml) plus google/*.m, fonts and pictures come from the safari package. linked with ld64 on a linux box, apple's current linker makes no branch islands for more than 16 MB of armv7 code"""
import os, sys, tomllib, subprocess, shutil, shlex, pathlib, concurrent.futures as cf
S = pathlib.Path(__file__).resolve().parents[2]; os.chdir(S)
W = pathlib.Path(os.environ['WEBKIT6_ROOT']).resolve()
T = tomllib.load(open('meow.toml', 'rb'))
TC, SDK, DEPS = os.environ['YOZORA_TC'], os.environ['YOZORA_SDK_V7'], os.environ['YOZORA_CORE_DEPS']
base = [TC+'/clang', '-target', 'armv7-apple-ios5.0', '-mcpu=cortex-a9', '-B', TC, '-mlinker-version=253', '-isysroot', SDK]
exp = lambda a: a.replace('${DEPS}', DEPS).replace('${slice}', 'armv7')
app = T['target']['app-armv7']; objdir = W/'work/googleobj'; objdir.mkdir(exist_ok=True); (S/'build/armv7').mkdir(parents=True, exist_ok=True)
subprocess.run([sys.executable, '-B', 'scripts/export_link_line.py', str(pathlib.Path(os.environ['YOZORA_WEBCORE_IOS_BUILD'])/'armv7'), 'build/armv7/link.rsp'], check=True)
host = os.environ['WEBKIT6_LD_HOST']; R = 'webkit6-link'; LD = os.environ.get('WEBKIT6_LD', '~/theos/toolchain/linux/iphone/bin/ld'); rel = lambda p: os.path.relpath(p, W); out = W/'out/google'; res = out/'webkit6-google'; lib = res/'WebKit6Google.dylib'
# with the word loader only the small loader is built
if 'loader' not in sys.argv:
    files = [f for src in app['src'] for f in src['files'] if not f.endswith('app_main.m')]+['safari/YZSafariEnvironment.m', 'google/YZGooglePage.m', 'google/YZGoogleHooks.m']
    hdr = max(p.stat().st_mtime for d in ('app', 'core', 'core/core', 'safari', 'google') for p in pathlib.Path(d).glob('*.h'))
    def cc(f):
        o = objdir/(f.replace('/', '_')+'.o')
        if o.exists() and o.stat().st_mtime > max(hdr, os.stat(f).st_mtime): return o, 0, ''
        r = subprocess.run(base+[exp(a) for a in app['cflags']]+['-Wno-cast-function-type-mismatch', '-Wno-deprecated-declarations', '-include', 'google/YZGooglePrefix.h', '-c', f, '-o', str(o)], capture_output=True, text=True)
        return o, r.returncode, r.stderr
    objs, bad = [], False
    with cf.ThreadPoolExecutor(8) as ex:
        for o, rc, err in ex.map(cc, files):
            objs.append(str(o))
            if rc: bad = True; print(err[:4000])
    if bad: sys.exit('compile failed')
    B = pathlib.Path(os.environ['YOZORA_WEBCORE_IOS_BUILD'])/'armv7'; 
    words = [w if not (w.endswith(('.a', '.o')) and not w.startswith('/')) else str(B/w) for w in shlex.split(open('build/armv7/link.rsp').read())]
    dirs = [w[2:] for w in words if w.startswith('-L/')]
    words = [next((d+'/lib'+w[2:]+'.a' for d in dirs if w.startswith('-l') and os.path.exists(d+'/lib'+w[2:]+'.a')), w) for w in words if not w.startswith('-L/')]
    need = objs+[w for w in words if w.startswith('/')]
    listing = W/'work/link-google.txt'; listing.write_text('\n'.join(sorted({rel(p) for p in need}))+'\n')
    subprocess.run(['rsync', '-aL', '--files-from', str(listing), str(W)+'/', host+':'+R+'/'], check=True)
    subprocess.run(['rsync', '-a', '--exclude', '*.h', SDK+'/', host+':'+R+'/'+rel(SDK)+'/'], check=True)
    # only the entry point is exported, or dyld merges our weak c++ symbols with those of apple's javascriptcore
    args = ['-dylib', '-install_name', '/private/var/lib/webkit6-google/WebKit6Google.dylib', '-exported_symbol', '_webkit6_google_start',
            '-arch', 'armv7', '-iphoneos_version_min', '5.0', '-sdk_version', '6.1', '-syslibroot', rel(SDK), '-search_paths_first', '-headerpad_max_install_names', '-dead_strip',
            '-map', 'WebKit6Google.map', '-o', 'WebKit6Google.dylib']+[rel(o) for o in objs]
    for w in words:
        if w.startswith('-Wl,'): args += w[4:].split(',')
        elif w.startswith('/'): args.append(rel(w))
        else: args.append(w)
    args += ['-framework', 'CoreLocation', '-framework', 'SystemConfiguration', '-framework', 'Security', '-lSystem']
    r = subprocess.run(['ssh', host, 'cd '+R+' && '+LD+' '+shlex.join(args)], capture_output=True, text=True)
    lines = [l for l in r.stderr.splitlines() if 'was built for newer' not in l and 'was built for iOS' not in l]
    print('\n'.join(l[:300] for l in lines[:60]))
    if r.returncode: sys.exit('link failed')
    shutil.rmtree(out, ignore_errors=True); res.mkdir(parents=True)
    subprocess.run(['rsync', '-az', host+':'+R+'/WebKit6Google.dylib', str(lib)], check=True)
    subprocess.run(['rsync', '-az', host+':'+R+'/WebKit6Google.map', 'build/armv7/WebKit6Google.map'], check=True)
    subprocess.run(['cp', str(lib), 'build/armv7/WebKit6Google.unstripped'], check=True)
    subprocess.run([TC+'/strip', '-x', '-S', str(lib)], check=True); subprocess.run([TC+'/ldid', '-S', str(lib)], check=True)
# the small loader for substrate
sub = out/'DynamicLibraries'; sub.mkdir(exist_ok=True); small = sub/'WebKit6Google.dylib'
o = objdir/'loader-google.o'
subprocess.run(base+['-fno-objc-arc', '-fPIC', '-Os', '-Wall', '-Wextra', '-c', 'google/loader/WebKit6Google.m', '-o', str(o)], check=True)
subprocess.run(['rsync', '-a', str(o), host+':'+R+'/loader-google.o'], check=True)
subprocess.run(['ssh', host, 'cd '+R+' && '+LD+' -dylib -install_name /Library/MobileSubstrate/DynamicLibraries/WebKit6Google.dylib -arch armv7 -iphoneos_version_min 5.0 -sdk_version 6.1 -syslibroot '+shlex.quote(rel(SDK))+' -o loader-google.dylib loader-google.o -framework Foundation -framework UIKit -lobjc -lSystem'], check=True)
subprocess.run(['rsync', '-a', host+':'+R+'/loader-google.dylib', str(small)], check=True); subprocess.run([TC+'/ldid', '-S', str(small)], check=True)
(sub/'WebKit6Google.plist').write_text('{ Filter = { Bundles = ( "com.google.GoogleMobile" ); }; }\n')
print(lib, lib.stat().st_size//1024//1024, 'MB')
