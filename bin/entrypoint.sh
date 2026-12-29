#!/bin/sh
# Default entry point of both images.
#
#   docker run IMAGE                            ->  deezy --help
#   docker run IMAGE encode ddp /work/x.wav ...  ->  deezy encode ddp ...   (a
#      leading word that is not a runnable program is handed to deezy, so the
#      "deezy" prefix is optional)
#   docker run IMAGE dee --help                 ->  the DEE launcher
#   docker run IMAGE /dee/dee --print-stages    ->  DEE itself, by full path
#   docker run IMAGE ffmpeg -version            ->  anything already on PATH
#
# The rule: if the first word names a program - an explicit path, or a name
# found on PATH - it is executed with the remaining arguments. Everything else
# goes to deezy: subcommands (encode, presets, ...) and any word starting with
# a dash (--help, --version, ...) alike. Consequence: a first word that happens
# to be a real command in the image (tar, sh, wc, ...) runs that command, not
# deezy.
#
# If it helps, every invocation below also works with an explicit `deezy`:
# `docker run IMAGE deezy encode ddp ...`.

if [ $# -eq 0 ]; then
    exec deezy --help
fi

first="$1"
shift

case "$first" in
    -*)
        # a flag, not a command: straight to deezy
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

exec deezy "$first" "$@"
