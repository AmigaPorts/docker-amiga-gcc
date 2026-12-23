#!/bin/bash

# exit when any command fails
set -e

#set compiler params
export TARGET='m68k-amigaos'
export SYSROOT=/opt/${TARGET}/usr
export M68K_CPU="-m68040 -mhard-float"
export M68K_COMMON="-s -ffast-math -fomit-frame-pointer"
export M68K_CFLAGS="${CFLAGS} ${M68K_CPU} ${M68K_COMMON}"
export M68K_CXXFLAGS="${CXXFLAGS} ${M68K_CPU} ${M68K_COMMON}"
export CURPATH="${PWD}"
export SUBMODULES="${CURPATH}/dependencies"

# ZLIB
git clone https://github.com/madler/zlib.git "${SUBMODULES}"/zlib
rm -rf "${SUBMODULES}"/zlib/build
mkdir -p "${SUBMODULES}"/zlib/build
cd "${SUBMODULES}"/zlib/build
cmake .. -DCMAKE_BUILD_TYPE=Release -DCMAKE_INSTALL_PREFIX=${SYSROOT} -DZLIB_BUILD_TESTING=OFF -DZLIB_BUILD_SHARED=OFF -DM68K_CPU=68040 -DM68K_FPU=hard -DM68K_COMMON="${M68K_COMMON} -O3 -fno-exceptions -w -DBIG_ENDIAN -DAMIGA -fpermissive -std=c++14"
cmake --build . --config Release --target install -- -j$(getconf _NPROCESSORS_ONLN)
cd "${SUBMODULES}"

# SDL1.2
if [ ! -d "${SUBMODULES}/SDL" ]; then
	git clone https://github.com/AmigaPorts/SDL_old.git "${SUBMODULES}"/SDL
fi
cd "${SUBMODULES}"/SDL
git checkout SDL-1.2-AmigaOS3
git pull
if ! git apply --reverse --check /patches/sdl-old-timerbase-device.patch 2>/dev/null; then
	git apply /patches/sdl-old-timerbase-device.patch
fi
rm -rf "${SUBMODULES}"/SDL/build
mkdir -p "${SUBMODULES}"/SDL/build
cd "${SUBMODULES}"/SDL/build
cmake .. -DCMAKE_BUILD_TYPE=Release -DCMAKE_INSTALL_PREFIX=${SYSROOT} -DM68K_CPU=68040 -DM68K_FPU=hard -DM68K_COMMON="${M68K_COMMON} -O3 -fno-exceptions -w -DBIG_ENDIAN -DAMIGA -fpermissive -std=c++14"
cmake --build . --config Release --target install -- -j$(getconf _NPROCESSORS_ONLN)
cd "${SUBMODULES}"

# Zziplib
#rm -rf "${SUBMODULES}"/zziplib/build
#mkdir -p "${SUBMODULES}"/zziplib/build
#cd "${SUBMODULES}"/zziplib/build
#cmake .. -DCMAKE_BUILD_TYPE=Release -DCMAKE_INSTALL_PREFIX=${SYSROOT} -DM68K_CPU=68040 -DM68K_FPU=hard -DM68K_COMMON="${M68K_COMMON} -O2 -fno-exceptions -w -DBIG_ENDIAN -DAMIGA -fpermissive -std=c++14"
#cmake --build . --config Release --target install -- -j$(getconf _NPROCESSORS_ONLN)
#cd "${SUBMODULES}"

# lhasa
#cd ${SUBMODULES}/lhasa
#./autogen.sh --host=${TARGET}
#CFLAGS="${M68K_CFLAGS}" CXXFLAGS="${M68K_CXXFLAGS}" ./configure --disable-sdltest --disable-shared --enable-static --host=${TARGET} --prefix=${SYSROOT}
#make -j$(getconf _NPROCESSORS_ONLN)
#make install
#cd ${SUBMODULES}

# volamos: runs AmigaOS command line programs on the host, so that a project can run its
# tests where it is built.
VOLAMOS_VERSION=0.28.0
case "$(uname -m)" in
	x86_64) VOLAMOS_SHA256=4206016ae916fdf1934e4fb2df3f4b1ec1e386c5381bf2984e18a7e9440899e5 ;;
	aarch64) VOLAMOS_SHA256=fbea3fadae66263b8950ed0fe626b1d8d53915e73b171a7a89ff0774f38d943a ;;
	*) echo "There is no volamos for $(uname -m)"; exit 1 ;;
esac
VOLAMOS="volamos-v${VOLAMOS_VERSION}-$(uname -m)-unknown-linux-musl"
curl -fsSL --retry 3 -o /tmp/volamos.tar.gz "https://github.com/sidick/volamos/releases/download/v${VOLAMOS_VERSION}/${VOLAMOS}.tar.gz"
echo "${VOLAMOS_SHA256}  /tmp/volamos.tar.gz" | sha256sum -c
tar xzf /tmp/volamos.tar.gz -C /tmp
install -m 755 "/tmp/${VOLAMOS}/volamos" /usr/local/bin/volamos
rm -rf /tmp/volamos.tar.gz "/tmp/${VOLAMOS}"
volamos --version

cd "${CURPATH}"
