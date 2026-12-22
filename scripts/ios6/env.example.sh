# copy to env.sh, fill in the paths, then: . env.sh
export WEBKIT6_ROOT=$HOME/webkit6             # everything built lands in here, keep this checkout inside it
export WEBKIT6_LD_HOST=user@linuxbox          # linux machine with theos, reached over ssh, links the armv7 binary
export WEBKIT6_LD='~/theos/toolchain/linux/iphone/bin/ld'

export YOZORA_TC=$WEBKIT6_ROOT/tc             # clang, clang++, ld, lipo, ldid, strip, libtool, llvm-ar, llvm-nm, llvm-ranlib
export YOZORA_SDK_V7=$WEBKIT6_ROOT/sdk/iPhoneOS6.1.sdk
export YOZORA_SDK_V64=$WEBKIT6_ROOT/sdk/none  # not used, armv7 only
export PATH=$YOZORA_TC:$PATH

W=$WEBKIT6_ROOT/work
export YOZORA_CORE_SOURCES=$W/sources YOZORA_CORE_CACHE=$W/cache YOZORA_WEB_CACHE=$W/cache
export YOZORA_CORE_DEPS=$W/deps YOZORA_CORE_TOOLS=$W/deps/host/tools YOZORA_TOOLS_BUILD=$W/tools-build
export YOZORA_TEXT_BUILD=$W/text-build YOZORA_WEB_DEPS_BUILD=$W/web-build YOZORA_WEBCORE_IOS_BUILD=$W/webcore
export YOZORA_CORE_JOBS=8 YOZORA_FETCH_JOBS=8
export YOZORA_SLICES=armv7 YOZORA_WEB_DEPS_ARCHES=armv7 YOZORA_BUILD_APP=0
export YOZORA_WEBGL=OFF YOZORA_JXL=OFF YOZORA_MALLOC=mimalloc
