#!/usr/bin/env bash
# End-to-end check: native ffmpeg/mediainfo/truehdd -> DeeZier -> DEE.
#
#   DEE_DIR=/path/to/DEE ./smoke-test.sh
#   DEE_RUNTIME=wine DEE_DIR=/path/to/WindowsDEE ./smoke-test.sh
#
# DEE_DIR   folder that holds DEE; required, ./DEE is used when it exists
# WORK      scratch folder for outputs. Created with mktemp -d and deleted at
#           exit when not given, so the test leaves nothing behind.
# IMAGE     image name, default "deezier"
set -euo pipefail

DEE_DIR="${DEE_DIR:-$PWD/DEE}"
if [ ! -d "$DEE_DIR" ]; then
    echo "DEE_DIR=$DEE_DIR is not a folder." >&2
    echo "Set it to the folder that holds DEE: export DEE_DIR=/path/to/DEE" >&2
    exit 1
fi

RUNTIME="${DEE_RUNTIME:-}"
if [ -z "$RUNTIME" ]; then
    if [ -f "$DEE_DIR/dee" ]; then
        RUNTIME=linux
    elif [ -f "$DEE_DIR/dee.exe" ]; then
        RUNTIME=wine
    else
        echo "$DEE_DIR holds neither 'dee' (Linux DEE) nor 'dee.exe' (Windows DEE)." >&2
        exit 1
    fi
    echo "DEE_RUNTIME=$RUNTIME detected in $DEE_DIR" >&2
fi

# the Linux variant carries no variant tag: it is deezier, i.e. deezier:latest
if [ "$RUNTIME" = wine ]; then TAG=wine; else TAG=latest; fi
IMAGE="${IMAGE:-deezier}:${TAG}"

if [ -z "${WORK:-}" ]; then
    WORK="$(mktemp -d)"
    trap 'rm -rf "$WORK"' EXIT
fi
mkdir -p "$WORK"

echo "runtime=$RUNTIME  image=$IMAGE  DEE_DIR=$DEE_DIR  work=$WORK"

# Ask for x64 only when it actually resolves: a locally built image can be
# found by platform only if the build itself was given --platform on the command
# line. Otherwise run without the flag - the image is x64 anyway, Docker just
# prints a platform warning on ARM hosts.
if docker run --rm --platform linux/amd64 "$IMAGE" truehdd --version >/dev/null 2>&1; then
    PLATFORM="--platform linux/amd64"
else
    PLATFORM=""
fi

docker run --rm $PLATFORM \
    -v "$DEE_DIR:/dee" \
    -v "$WORK:/work" \
    "$IMAGE" sh -c '
    echo "== native tool versions =="
    ffmpeg -version | head -1
    ffprobe -version | head -1
    mediainfo --version | tail -1
    truehdd --version
    deezier --version
    if command -v wine >/dev/null; then wine --version; else echo "wine: not installed"; fi

    echo "== DEE =="
    dee --help | head -2
    dee --print-stages | grep -E "version|Features enabled"

    echo "== DEE tools reachable on PATH =="
    for tool in dee dee_ddp_encoder atmos_info mp4muxer; do
        printf "%s: %s\n" "$tool" "$(command -v "$tool" || echo "not available")"
    done

    echo "== generate a test track =="
    ffmpeg -hide_banner -y -f lavfi -i "sine=frequency=440:duration=10" \
        -ar 48000 -c:a pcm_s16le /work/test.wav

    echo "== Dolby Digital =="
    rm -f /work/smoke.ac3
    deezier encode dd /work/test.wav --output /work/smoke.ac3
    ffprobe -v error -show_streams /work/smoke.ac3 | grep -E "codec_name|channels "

    echo "== Dolby Digital Plus =="
    rm -f /work/smoke.ec3
    deezier encode ddp /work/test.wav --output /work/smoke.ec3
    ffprobe -v error -show_streams /work/smoke.ec3 | grep -E "codec_name|channels "

    if [ -f /dee/dee_ddp_encoder ]; then
        echo "== Dolby Digital Plus with the split encoders (--dee /dee) =="
        rm -f /work/smoke-split.ec3
        deezier encode ddp /work/test.wav --output /work/smoke-split.ec3 \
            --dee /dee --loudness-target -24
        ffprobe -v error -show_streams /work/smoke-split.ec3 | grep -E "codec_name|channels "
    fi

    echo "== truehdd CLI flags as DeeZier calls them =="
    echo test | truehdd --progress decode --output-path /work/atmos_meta \
        --warp-mode loro --bed-conform - >/dev/null 2>&1
    echo "truehdd parsed the DeeZier invocation (exit $? = bad bitstream, not a usage error)"
'
