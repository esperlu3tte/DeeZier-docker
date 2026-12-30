# DeeZier-docker: run DeeZier with DEE, Dolby's Encoding Engine.
#
# Everything in the image is a native Linux binary except DEE: ffmpeg, ffprobe,
# mediainfo and truehdd run for real; DEE - which Dolby ships for x64 Linux
# and for Windows only - runs either directly or under Wine.
#
#   docker build --platform linux/amd64 -t deezier .          # Linux DEE variant
#   docker build --platform linux/amd64 --build-arg DEE_RUNTIME=wine -t deezier:wine .
#
#   --platform pins the image to x64, the only architecture DEE exists for, and
#   the recipe does the same; give it to build and run alike, or to neither.
#
# Build from this folder: the build context is this repository and DEE is not in
# it. Mount your own DEE folder at /dee when the container runs (see the compose
# file and README for the two -v flags).
# DEE is never copied into the image, so swapping DEE version or licence needs
# no rebuild.
#
#   DEE_RUNTIME=linux  (default)  /dee/dee       native Linux, no Wine at all
#   DEE_RUNTIME=wine              /dee/dee.exe   Windows x64 DEE under Wine 10
#
# The image is x64, because DEE only exists for that architecture; on an
# x64 host everything inside it runs native. A 32-bit Windows DEE cannot
# run in the Wine image: the prefix is win64 and wine32 is not installed.
#
# Where DeeZier comes from: DEEZIER_REPO / DEEZIER_REF download the source at
# build time, DEEZIER_URL overrides the archive. If the deezier-src/ folder of
# this repository contains a DeeZier checkout, that copy is used instead.

# The variant to build. Declared at global scope, before the first FROM: an ARG
# declared between two FROM instructions does not reach the stage that follows.
ARG DEE_RUNTIME=linux
# x64 is the only architecture DEE exists for, so every binary stage is built
# for it: an ARM host then builds and runs the same image (translated) rather
# than an ARM image where DEE could not run at all. As an ARG rather than a
# literal, so linters do not flag the FROM lines.
ARG DEE_ARCH=linux/amd64

# ---------------------------------------------------------------- DeeZier source
# Downloads and unpacks Python source only, so this stage runs natively even on
# an ARM host.
FROM debian:trixie-slim AS deezier-src
ARG DEEZIER_REPO=esperlu3tte/DeeZier
# a tag by default, so a given image always contains the same DeeZier code;
# a branch name or commit sha also works when you want the moving tip
ARG DEEZIER_REF=1.6.0
ARG DEEZIER_URL=
COPY deezier-src/ /src/
RUN if [ -f /src/deezier/__init__.py ] || [ -f /src/deezy/__init__.py ]; then \
        echo "using the DeeZier copy in deezier-src/"; \
        cp -a /src /opt/deezier; \
    else \
        apt-get update && apt-get install -y --no-install-recommends \
                curl \
                ca-certificates \
                tar \
        && rm -rf /var/lib/apt/lists/* \
        && mkdir -p /opt/deezier \
        && if [ -n "${DEEZIER_URL}" ]; then \
               echo "downloading ${DEEZIER_URL}"; \
               curl -fsSL "${DEEZIER_URL}" -o /deezier.tar.gz; \
           else \
               # DEEZIER_REF may be a tag (what a published image should pin),
               # a branch or a commit sha. Tags are tried first, then the bare
               # ref, which codeload accepts for branches and shas. The tag probe
               # answers 404 most of the time, so its error output is discarded.
               base="https://codeload.github.com/${DEEZIER_REPO}/tar.gz"; \
               if curl -fsSL "${base}/refs/tags/${DEEZIER_REF}" -o /deezier.tar.gz 2>/dev/null; then \
                   :; \
               elif curl -fsSL "${base}/${DEEZIER_REF}" -o /deezier.tar.gz; then \
                   :; \
               else \
                   echo "no DeeZier archive for '${DEEZIER_REF}' (tag, branch or sha)"; \
                   echo "point DEEZIER_REF at one, or set DEEZIER_URL to an archive"; \
                   exit 1; \
               fi; \
               echo "DeeZier source: ${DEEZIER_REPO} @ ${DEEZIER_REF}"; \
           fi \
        && tar -xzf /deezier.tar.gz --strip-components=1 -C /opt/deezier \
        && rm -f /deezier.tar.gz; \
    fi && (test -f /opt/deezier/deezier/__init__.py || test -f /opt/deezier/deezy/__init__.py)

# ---------------------------------------------------------------- execstack stub
# DEE's Linux audio filter plugins are marked PT_GNU_STACK RWE: they need an
# executable stack. ld.so can only grant that while loading the main program, so
# once /dee/dee (RW stack) is loaded, every plugin dlopen fails with
#   cannot enable executable stack as shared object requires: Invalid argument
# Preloading a library that asks for an executable stack makes the process stack
# executable from the start and the plugins load. The stub is 13 KB of padding
# around one empty function: DEE itself is never modified, not one byte.
# The stub must be an x64 ELF, because DEE is x64 only.
FROM --platform=${DEE_ARCH} debian:trixie-slim AS execstack-stub
RUN apt-get update && apt-get install -y --no-install-recommends gcc binutils \
    && rm -rf /var/lib/apt/lists/* \
    && printf 'void __deezier_noop(void){}\n' > /s.c \
    && gcc -shared -nostdlib -s -z execstack -o /execstack-stub.so /s.c \
    && readelf -lW /execstack-stub.so | grep -q "GNU_STACK.*RWE"

# ---------------------------------------------------------------- runtime image
FROM --platform=${DEE_ARCH} debian:trixie-slim

# re-declared inside the stage so RUN and ENV can read it
ARG DEE_RUNTIME
ARG TRUEHDD_VERSION=0.8.0
ARG TRUEHDD_SHA256=8b8b22c576422dd18f6518002f6dcc1131a9b9874b97e7c3877f77079f9d5176

# kept at runtime as well: /opt/dee/dee reads it to explain a DEE/Wine mismatch
ENV DEEZIER_DEE_RUNTIME=$DEE_RUNTIME
ENV DEBIAN_FRONTEND=noninteractive
ENV WINEPREFIX=/wine
ENV WINEARCH=win64
ENV WINEDEBUG=-all
ENV XDG_RUNTIME_DIR=/tmp

# ---------------------------------------------------------------- native tools,
# optional Wine, and the size trim, all in one layer: whatever gets thrown away
# again (apt lists, mesa's LLVM JIT, Wine's unused DLLs, the Wow64 probe) is
# deleted in the layer that created it, so it never sits in the image.
COPY scripts/trim.sh /usr/local/bin/deezier-trim
RUN apt-get update && apt-get install -y --no-install-recommends \
        ca-certificates \
        curl \
        tar \
        python3 \
        python3-venv \
        ffmpeg \
        mediainfo \
        libmediainfo0v5 \
    && if [ "$DEEZIER_DEE_RUNTIME" = wine ]; then \
        apt-get install -y --no-install-recommends wine; \
    fi \
    # the trim script creates the Wine prefix (wineboot) before cutting the
    # DLLs that only exist once it does
    && sh /usr/local/bin/deezier-trim \
    && rm -f /usr/local/bin/deezier-trim && rm -rf /var/lib/apt/lists/*

# ---------------------------------------------------------------- truehdd (native, Rust)
RUN curl -fsSL \
        "https://github.com/truehdd/truehdd/releases/download/${TRUEHDD_VERSION}/truehdd-${TRUEHDD_VERSION}-x86_64-unknown-linux-gnu.tar.gz" \
        -o /tmp/truehdd.tar.gz \
    && echo "${TRUEHDD_SHA256}  /tmp/truehdd.tar.gz" | sha256sum -c \
    && tar -xzf /tmp/truehdd.tar.gz -C /tmp \
    && install -m 755 "$(find /tmp -name truehdd -type f | head -1)" /usr/local/bin/truehdd \
    && rm -rf /tmp/truehdd.tar.gz

# ---------------------------------------------------------------- the `dee` command
# A launcher, so DeeZier's dependency detection sees an ordinary executable and the
# config file can point at one fixed path in both variants.
COPY bin/dee /opt/dee/dee
COPY bin/entrypoint.sh /usr/local/bin/deezier-entry
COPY --from=execstack-stub /execstack-stub.so /opt/dee/execstack-stub.so

# A Windows DEE has no Linux names for the split encoders, so they get launchers
# of their own. A Linux DEE needs none: /dee is on PATH and its real executables
# (dee_ddp_encoder, atmos_info, mp4muxer, ...) are used as they are.
RUN if [ "$DEEZIER_DEE_RUNTIME" = wine ]; then \
        for tool in dee_ddp_encoder dee_ddpjoc_encoder dee_ac4ims_encoder \
                    dee_dthd_encoder dee_measure_loudness dee_convert_sample_rate \
                    mp4demuxer mp4muxer atmos_info; do \
            printf '#!/bin/sh\nexec wine "C:\\dee\\%s.exe" "$@"\n' "$tool" \
                > /opt/dee/"$tool"; \
            chmod +x /opt/dee/"$tool"; \
        done; \
    fi && chmod +x /opt/dee/dee /usr/local/bin/deezier-entry

# ---------------------------------------------------------------- DeeZier
COPY --from=deezier-src /opt/deezier/ /opt/deezier/
RUN python3 -m venv /venv && \
    /venv/bin/pip install --no-cache-dir -e /opt/deezier

COPY config/deezier-conf.toml /etc/deezier/deezier-conf.toml
# DeeZier 1.6 reads deezier-conf.toml in ~/.config/deezier. An image built
# against an older DEEZIER_REF runs the DeeZy-era code, which looks for
# deezy-conf.toml in ~/.config/deezy instead, so the same defaults are
# dropped under both names; a 1.6 image finds the canonical file first.
RUN mkdir -p /root/.config/deezier /root/.config/deezy && \
    cp /etc/deezier/deezier-conf.toml /root/.config/deezier/deezier-conf.toml && \
    cp /etc/deezier/deezier-conf.toml /root/.config/deezy/deezy-conf.toml

# /dee is where the user mounts DEE, /work is the media area. Under Wine both
# must also be reachable from the C: drive, so they are symlinked into it.
RUN mkdir -p /work /dee && \
    if [ "$DEEZIER_DEE_RUNTIME" = wine ]; then \
        ln -s /work /wine/drive_c/work && ln -s /dee /wine/drive_c/dee; \
    fi

# DEE's audio plugins ask for an executable stack; preloading the stub makes
# ld.so set one at load time (see the execstack-stub stage above). Clear it with
# --env LD_PRELOAD= if your DEE build does not need it.
ENV LD_PRELOAD=/opt/dee/execstack-stub.so
# /dee last, so DEE's bundled copies of tools such as mediainfo never shadow the
# native ones.
ENV PATH=/venv/bin:/opt/dee:${PATH}:/dee
WORKDIR /work

# if the first word is a program (an explicit path, or a name on PATH) it is
# executed with the remaining arguments; otherwise everything goes to deezier.
# See bin/entrypoint.sh.
ENTRYPOINT ["/usr/local/bin/deezier-entry"]
CMD ["--help"]
