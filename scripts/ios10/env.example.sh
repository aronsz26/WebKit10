# copy to env.sh, fill in the paths, then: . env.sh
export WEBKIT10_ROOT=$HOME/webkit10            # everything built lands in here, keep this checkout inside it
export WEBKIT10_LD_HOST=user@linuxbox          # linux machine with dpkg-deb, reached over ssh, packs the .deb

export YOZORA_TC=$WEBKIT10_ROOT/tc             # clang, clang++, ld, lipo, ldid, strip, libtool, llvm-ar, llvm-nm, llvm-ranlib
export YOZORA_SDK_V64=$WEBKIT10_ROOT/sdk/iPhoneOS16.5.sdk   # the patched one from theos
export YOZORA_SDK_V7=$WEBKIT10_ROOT/sdk/iPhoneOS6.1.sdk     # only looked at, nothing is built for armv7
export PATH=$YOZORA_TC:$PATH

W=$WEBKIT10_ROOT/work
export YOZORA_CORE_SOURCES=$W/sources YOZORA_CORE_CACHE=$W/cache YOZORA_WEB_CACHE=$W/cache
export YOZORA_CORE_DEPS=$W/deps YOZORA_CORE_TOOLS=$W/deps/host/tools YOZORA_TOOLS_BUILD=$W/tools-build
export YOZORA_TEXT_BUILD=$W/text-build YOZORA_WEB_DEPS_BUILD=$W/web-build YOZORA_WEBCORE_IOS_BUILD=$W/webcore
export YOZORA_CORE_JOBS=8 YOZORA_FETCH_JOBS=8
export YOZORA_SLICES=arm64 YOZORA_WEB_DEPS_ARCHES=arm64 YOZORA_BUILD_APP=0
export YOZORA_WEBGL=ON YOZORA_JXL=OFF YOZORA_MALLOC=mimalloc
export YOZORA_ARM64_MIN=9.3 YOZORA_ARM64_CPU=apple-a9

# faster code with a profile recorded on the phone, the released package has one:
# export YOZORA_PROFILE_FLAGS="-fprofile-use=$W/webkit10.profdata -Wno-profile-instr-unprofiled -Wno-profile-instr-out-of-date -Wno-profile-instr-missing"
