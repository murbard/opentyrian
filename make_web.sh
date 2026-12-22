#!/bin/bash
# make_web.sh — build OpenTyrian for the browser with Emscripten.
#
#   ./make_web.sh           build into build/web/dist
#   ./make_web.sh serve     build, then serve it at http://localhost:8000
#
# Needs emcc on the PATH (source emsdk_env.sh), or an emsdk checkout next to
# this repository.  Set DATA_DIR to use existing Tyrian 2.1 data files.
set -euo pipefail
cd "$(dirname "$0")"

if ! command -v emcc >/dev/null; then
    [ -f ../emsdk/emsdk_env.sh ] || { echo "ERROR: emcc not found; install emsdk first" >&2; exit 1; }
    EMSDK_QUIET=1 source ../emsdk/emsdk_env.sh
fi

DATA_DIR="${DATA_DIR:-data}"
./get_data.sh "$DATA_DIR"

OUT=build/web
DIST=$OUT/dist
rm -rf "$DIST" "$OUT/data"
mkdir -p "$OUT/obj" "$OUT/data" "$DIST"

# Only the files the engine opens; leave out the DOS programs and documents.
for f in "$DATA_DIR"/*; do
    case "$(basename "$f")" in
        tshp2.pcx|*.shp|*.dat|*.lvl|*.snd|*.mus|*.pic|*.hdt|*.cdt|*.anm|demo.*) cp "$f" "$OUT/data/" ;;
    esac
done

VERSION=$(git describe --tags 2>/dev/null || git rev-parse --short HEAD 2>/dev/null || echo web)
FLAGS="-O2 ${WEB_FLAGS:-} -sUSE_SDL=2"

export OUT VERSION FLAGS
embuilder build sdl2 >/dev/null 2>&1 || true  # once, before the parallel compile
printf '%s\n' src/*.c | xargs -P "$(nproc)" -I{} sh -c '
    emcc -std=gnu99 -Wall -DTARGET_UNIX -DNDEBUG -DOPENTYRIAN_VERSION="\"$VERSION\"" \
        $FLAGS -c "$1" -o "$OUT/obj/$(basename "$1" .c).o"' _ {}

# Asyncify lets the blocking game loops yield to the browser in SDL_Delay().
emcc $FLAGS "$OUT"/obj/*.o -o "$DIST/index.html" \
    --shell-file web/shell.html \
    --preload-file "$OUT/data@/data" \
    -lidbfs.js \
    -sASYNCIFY -sASYNCIFY_STACK_SIZE=65536 \
    -sSTACK_SIZE=1MB -sALLOW_MEMORY_GROWTH \
    -sEXIT_RUNTIME \
    -sENVIRONMENT=web \
    -sEXPORTED_RUNTIME_METHODS=callMain,FS

cp linux/icons/tyrian-128.png "$DIST/icon.png"
cp COPYING "$DIST/COPYING.txt"

echo "OK: $DIST ($(du -sh "$DIST" | cut -f1))"

if [ "${1:-}" = serve ]; then
    exec python3 -m http.server --bind 127.0.0.1 --directory "$DIST" "${PORT:-8000}"
fi
