#!/bin/sh
# Trim the image down to what a headless DEE audio pipeline actually needs.
# DEE itself is never touched: the user mounts it at /dee.
#
# Reads DEEZIER_DEE_RUNTIME (wine|linux), which the Dockerfile sets. The GPU
# stack and the apt data are dropped in both variants; the Wine-specific parts
# only run when Wine is installed.
#
# Measured on the linux variant: 573 MB -> 370 MB before the venv and truehdd.
# Measured on the wine variant:  DLL dir 717 -> 396 MB, drive_c 770 -> 460 MB.
# Both verified by encoding Dolby Digital and Digital Plus afterwards.

# ------------------------------------------------------------------ both variants
# GPU stack that mesa drags in (LLVM JIT for shaders, z3). Nothing in this image
# ever opens a GL context: DEE is a console app and ffmpeg/mediainfo are used for
# audio. libplacebo stays, because libavfilter is linked against it.
rm -f /usr/lib/x86_64-linux-gnu/libLLVM*.so*
rm -f /usr/lib/x86_64-linux-gnu/libgallium-*.so*
rm -f /usr/lib/x86_64-linux-gnu/libz3.so*

# apt data and locales nothing in the image reads
rm -rf /usr/share/doc /usr/share/iso-codes /usr/share/mime /usr/share/zoneinfo

# ------------------------------------------------------------------ wine variant
if [ "$DEEZIER_DEE_RUNTIME" != wine ]; then
    exit 0
fi

# The DLLs below can only be trimmed once the prefix exists. `wine --version`
# does not create one; wineboot -i does. Wine's very first run probes the absent
# 32-bit loader and answers with error lines - build noise, not a problem - so
# its output goes to a file that only surfaces if the prefix really fails to
# build.
LOG=/tmp/wineboot.log
wineboot -i > "$LOG" 2>&1
if [ $? != 0 ]; then
    echo "Wine could not create its prefix:" >&2
    cat "$LOG" >&2
    exit 1
fi
rm -f "$LOG"
echo "wine prefix created"

# Wine keeps its DLLs in two places: the installed copy and the copy it put in
# the prefix's system32. Both have to be trimmed.
WINE_DLLS=/usr/lib/x86_64-linux-gnu/wine/x86_64-windows
PREFIX_SYSTEM32=/wine/drive_c/windows/system32

# DEE imports only kernel32, user32, advapi32, crypt32, ws2_32 and dbghelp.
# Everything below is graphics, browser, Office, installer or an old MSVC
# runtime. msvcrt.dll and ucrtbase.dll are kept. shell32.dll must stay: without
# it DEE exits with code 53.
DROP='
wined3d.dll
opengl32.dll
vulkan-1.dll
d3d9.dll
d3d11.dll
d2d1.dll
dxgi.dll
ddraw.dll
gdiplus.dll
windowscodecs.dll
mshtml.dll
ieframe.dll
urlmon.dll
jscript.dll
jscript9.dll
vbscript.dll
msxml2.dll
msxml3.dll
msxml6.dll
riched20.dll
msi.dll
quartz.dll
mf.dll
mfplat.dll
comctl32.dll
light.msstyles
winedbg.exe
msvcr70.dll
msvcr71.dll
msvcr80.dll
msvcr90.dll
msvcr100.dll
msvcr110.dll
msvcr120.dll
msvcp60.dll
msvcp70.dll
msvcp71.dll
msvcp80.dll
msvcp90.dll
msvcp100.dll
msvcp110.dll
msvcp120.dll
msvcrtd.dll
crtdll.dll
'

for dir in "$WINE_DLLS" "$PREFIX_SYSTEM32"; do
    for dll in $DROP; do
        rm -f "$dir/$dll"
    done
    # 24 DirectX 9 variants, all useless here
    rm -f "$dir"/d3dx9_*.dll
done

# Wine probes the Wow64 (32-bit) loader when wine32 is missing and prints
# "failed to open C:\windows\syswow64\rundll32.exe" on every call.
rm -rf /wine/drive_c/windows/syswow64

rm -rf "$PREFIX_SYSTEM32"/Speech "$PREFIX_SYSTEM32"/WindowsPowerShell
