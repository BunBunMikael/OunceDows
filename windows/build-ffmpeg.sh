#!/usr/bin/env bash
set -euo pipefail

ROOT="$(cygpath -u "$1")"
FFMPEG_VERSION="8.0.4"
VPX_COMMIT="d168454ecd099805c675d4a98c66f4891373302a"
EXT="$ROOT/external"
FFMPEG_SRC="$EXT/ffmpeg-src"
VPX_SRC="$EXT/libvpx-src"
BUILD="$EXT/ffmpeg-build"
PREFIX="$EXT/ffmpeg-stage"
OUT="$EXT/ffmpeg"

for tool in git make gcc yasm nasm pkg-config tar gpg; do
    command -v "$tool" >/dev/null 2>&1 || { echo "build-ffmpeg: missing $tool" >&2; exit 1; }
done

rm -rf "$FFMPEG_SRC" "$BUILD" "$PREFIX" "$OUT"
mkdir -p "$FFMPEG_SRC" "$BUILD" "$PREFIX" "$OUT"
GNUPGHOME="$(mktemp -d)"
trap 'rm -rf "$GNUPGHOME"' EXIT
echo "build-ffmpeg: importing pinned FFmpeg signing key"
gpg --homedir "$GNUPGHOME" --batch --import "$EXT/ffmpeg-devel.asc"
FINGERPRINTS="$(gpg --homedir "$GNUPGHOME" --batch --with-colons --fingerprint | awk -F: '$1 == "fpr" { print $10 }')"
if ! printf '%s\n' "$FINGERPRINTS" | grep -qx 'FCF986EA15E6E293A5644F10B4322F04D67658D8'; then
    echo "build-ffmpeg: signing-key fingerprint mismatch; received: $FINGERPRINTS" >&2
    exit 1
fi
echo "build-ffmpeg: verifying FFmpeg source archive signature"
gpg --homedir "$GNUPGHOME" --batch --verify "$EXT/ffmpeg-$FFMPEG_VERSION.tar.xz.asc" "$EXT/ffmpeg-$FFMPEG_VERSION.tar.xz"
echo "build-ffmpeg: extracting FFmpeg source"
tar -xJf "$EXT/ffmpeg-$FFMPEG_VERSION.tar.xz" -C "$FFMPEG_SRC" --strip-components=1

if [ -f "$EXT/libvpx-$VPX_COMMIT.tar.gz" ]; then
    rm -rf "$VPX_SRC"
    mkdir -p "$VPX_SRC"
    tar -xzf "$EXT/libvpx-$VPX_COMMIT.tar.gz" -C "$VPX_SRC" --strip-components=1
else
    if [ ! -d "$VPX_SRC/.git" ]; then
        git clone --quiet https://github.com/webmproject/libvpx.git "$VPX_SRC"
    fi
    git -C "$VPX_SRC" fetch --quiet origin "$VPX_COMMIT"
    git -C "$VPX_SRC" checkout --quiet --force "$VPX_COMMIT"
    if [ "$(git -C "$VPX_SRC" rev-parse HEAD)" != "$VPX_COMMIT" ]; then
        echo "build-ffmpeg: libvpx source pin mismatch" >&2
        exit 1
    fi
fi

(
    cd "$VPX_SRC"
    ./configure --target=x86_64-win64-gcc --prefix="$PREFIX" \
        --disable-examples --disable-unit-tests --enable-vp9-highbitdepth --enable-static --disable-shared --as=yasm
    make -j"${NUMBER_OF_PROCESSORS:-4}"
    make install
)

(
    cd "$BUILD"
    PKG_CONFIG_PATH="$PREFIX/lib/pkgconfig" "$FFMPEG_SRC/configure" \
        --prefix="$PREFIX" --target-os=mingw32 --arch=x86_64 \
        --cc=gcc --cxx=g++ --ar=ar --ranlib=ranlib --nm=nm \
        --pkg-config=pkg-config --pkg-config-flags=--static \
        --disable-autodetect --enable-libvpx --enable-static --disable-shared \
        --disable-debug --disable-doc --disable-ffplay --enable-ffmpeg --enable-ffprobe \
        --extra-cflags="-I$PREFIX/include" --extra-ldflags="-L$PREFIX/lib"
    grep -qx '#define CONFIG_GPL 0' config.h || { echo "build-ffmpeg: GPL components are enabled" >&2; exit 1; }
    grep -qx '#define CONFIG_NONFREE 0' config.h || { echo "build-ffmpeg: nonfree components are enabled" >&2; exit 1; }
    make -j"${NUMBER_OF_PROCESSORS:-4}"
    make install
)

mkdir -p "$OUT/bin"
cp "$PREFIX/bin/ffmpeg.exe" "$PREFIX/bin/ffprobe.exe" "$OUT/bin/"
cp "$FFMPEG_SRC/COPYING.LGPLv2.1" "$OUT/COPYING.LGPLv2.1"
cp "$FFMPEG_SRC/COPYING.LGPLv3" "$OUT/COPYING.LGPLv3"
cp "$VPX_SRC/LICENSE" "$OUT/libvpx-LICENSE"
cp "$FFMPEG_SRC/README.md" "$OUT/FFmpeg-README"
"$OUT/bin/ffmpeg.exe" -hide_banner -encoders 2>&1 | grep -q 'libvpx-vp9'
"$OUT/bin/ffprobe.exe" -version >/dev/null
"$OUT/bin/ffmpeg.exe" -version >/dev/null
echo "build-ffmpeg: built LGPL FFmpeg $FFMPEG_VERSION with libvpx VP9 at $OUT"
