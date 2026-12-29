# Minimal diagnostic: can Wine, or Debian itself, start my DEE at all?
#
#   docker build -f probe/Dockerfile -t dee-probe .
#   docker run --rm -v /path/to/DEE:/dee dee-probe
#   docker run --rm -v /path/to/DEE:/dee dee-probe sh    # poke around by hand
#
# It runs `dee --print-stages` (or the .exe under Wine) with nothing installed
# and nothing LD_PRELOADED, so raw problems show up as they are: a missing
# licence, a missing DLL, or the executable-stack errors that the main image
# works around with its execstack stub.

# x64 only, like DEE itself: an ARM host has to translate Wine anyway.
ARG DEE_ARCH=linux/amd64
FROM --platform=${DEE_ARCH} debian:trixie-slim

ENV WINEPREFIX=/wine
ENV WINEARCH=win64
ENV WINEDEBUG=-all
ENV XDG_RUNTIME_DIR=/tmp

RUN apt-get update && apt-get install -y --no-install-recommends \
        wine \
        ca-certificates \
    && rm -rf /var/lib/apt/lists/* \
    # `wine --version` alone does not create the prefix; wineboot -i does. Its
    # first-run noise (the missing 32-bit loader) is kept out of the build log
    # and printed only if the prefix fails to build.
    && { wineboot -i > /tmp/wineboot.log 2>&1; \
         if [ $? != 0 ]; then echo "Wine could not create its prefix:"; cat /tmp/wineboot.log; exit 1; fi; \
         rm -f /tmp/wineboot.log; } \
    && rm -rf /wine/drive_c/windows/syswow64

# C:\dee is pointed at the mounted folder when the container starts, so Wine can
# see the DEE that was mounted at /dee.
CMD ["sh", "-c", "if [ -f /dee/dee ]; then exec /dee/dee --print-stages; else ln -sfn /dee /wine/drive_c/dee && exec wine \"C:\\dee\\dee.exe\" --print-stages; fi"]
