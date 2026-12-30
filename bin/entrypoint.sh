#!/bin/sh
# Default entry point of both images.
#
#   docker run IMAGE                            ->  deezier --help
#   docker run IMAGE encode ddp /work/x.wav ...  ->  deezier encode ddp ...   (a
#      leading word that is not a runnable program is handed to deezier, so the
#      "deezier" prefix is optional)
#   docker run IMAGE dee --help                 ->  the DEE launcher
#   docker run IMAGE /dee/dee --print-stages    ->  DEE itself, by full path
#   docker run IMAGE ffmpeg -version            ->  anything already on PATH
#
# The rule: if the first word names a program - an explicit path, or a name
# found on PATH - it is executed with the remaining arguments. Everything else
# goes to deezier: subcommands (encode, presets, ...) and any word starting with
# a dash (--help, --version, ...) alike. Consequence: a first word that happens
# to be a real command in the image (tar, sh, wc, ...) runs that command, not
# deezier.
#
# If it helps, every invocation below also works with an explicit `deezier`:
# `docker run IMAGE deezier encode ddp ...`. The DeeZy-era `deezy` command is
# installed too as a transitional alias, so old scripts keep working.

# DeeZier 1.6 renamed the command; an image built against an older DEEZIER_REF
# still carries only `deezy`, so use whichever the venv actually has.
if command -v deezier >/dev/null 2>&1; then
    DEEZIER_CMD=deezier
else
    DEEZIER_CMD=deezy
fi

if [ $# -eq 0 ]; then
    exec "$DEEZIER_CMD" --help
fi

first="$1"
shift

case "$first" in
    -*)
        # a flag, not a command: straight to deezier
        ;;
    */*)
        # an explicit path to something executable
        [ -x "$first" ] && exec "$first" "$@"
        ;;
    *)
        # a bare name that resolves on PATH (dee, ffmpeg, sh, ...)
        command -v "$first" >/dev/null 2>&1 && exec "$first" "$@"
        ;;
esac

exec "$DEEZIER_CMD" "$first" "$@"
