# DeeZier-docker

[![build](https://github.com/esperlu3tte/DeeZier-docker/actions/workflows/build.yml/badge.svg)](https://github.com/esperlu3tte/DeeZier-docker/actions/workflows/build.yml)

Docker recipes to run **[DeeZier](https://github.com/esperlu3tte/DeeZier)** with
DEE, Dolby's Encoding Engine. DeeZier is a fork of DeeZy (1.x), and it drives DEE
**>= 5.2 and < 5.7**: that is the range of DEE versions compatible with the
XML-based filters. Everything in the image is a native Linux tool except DEE
itself.

| Tool | How it runs |
| --- | --- |
| `ffmpeg`, `ffprobe` | native (Debian trixie) |
| `mediainfo`, `libmediainfo` | native (used by `pymediainfo`) |
| `truehdd` | native Linux build ([truehdd/truehdd](https://github.com/truehdd/truehdd)) |
| DEE, Linux x64 build | native — no Wine, no emulation (`deezier`, the default) |
| DEE, Windows **x64** build | Wine 10 (`deezier:wine`) |

**DEE is yours.** It is Dolby-licensed, so it is never downloaded, never baked
into the image and never copied: you mount your own folder at `/dee` when the
container runs.

## Requirements

- Docker (Compose v2 for the Compose path)
- a DEE folder — the Linux x64 build if you have it (recommended), otherwise an
  **x64** Windows build (the Wine image is win64-only: a 32-bit DEE does not run
  in it)
- the image is x64 because DEE only exists for that architecture; on an x64 host
  everything inside it runs native.

## Quick start

CI publishes both variants to GitHub Container Registry, and `docker run` pulls
them when they are not cached yet. Neither contains DEE, so the only thing to
prepare is the folder that holds it:

```bash
docker run --rm -v /path/to/DEE:/dee -v "$PWD:/work" \
    ghcr.io/esperlu3tte/deezier deezier --version

docker run --rm -v /path/to/DEE:/dee -v "$PWD:/work" \
    ghcr.io/esperlu3tte/deezier \
    encode ddp /work/movie.mkv --output /work/movie.ec3 --bitrate 640
```

`/work` is whatever folder you mount there: DeeZier's container defaults keep its
temp and working directories inside it, so intermediates and outputs sit with
your media. The container's working directory is `/work`, so relative paths work.
DeeZier reads a `deezier-conf.toml` from the *current* folder before its own
defaults: drop one in your `/work` mount to override the image without rebuilding
(the image defaults live at `/etc/deezier/deezier-conf.toml`, copied to
`~/.config/deezier/` at build). Command-line flags beat both. A DeeZy-era
`deezy-conf.toml` is still honoured: in `/work`, beside the executable, or in
the old `~/.config/deezy/` folder, each tried after the new name, and reading
one logs an info line about the rename.

The image carries an `ENTRYPOINT`: if the first word is a program — an explicit
path like `/dee/dee`, or a name found on `PATH` like `ffmpeg` or the `dee`
launcher — it is executed with the remaining arguments; everything else goes to
`deezier`, so `encode dd ...` needs no `deezier` prefix and a bare
`docker run <image>` prints `deezier --help`. The transitional `deezy` command
is installed as well, so scripts written for DeeZy keep running.

## How to build locally

```bash
git clone https://github.com/esperlu3tte/DeeZier-docker && cd DeeZier-docker

DEE_DIR=/path/to/DEE docker compose build                 # both variants
DEE_DIR=/path/to/DEE docker compose run --rm deezier deezier --version
```

Compose requires `DEE_DIR`, mounts it at `/dee` and `./work` at `/work`; set
`IMAGE=ghcr.io/esperlu3tte/deezier` to use the published images instead of
building.

Plain `docker`, without Compose:

```bash
docker build --platform linux/amd64 -t deezier .
docker build --platform linux/amd64 --build-arg DEE_RUNTIME=wine -t deezier:wine .

docker run --rm \
    -v /path/to/DEE:/dee \
    -v "$PWD:/work" \
    deezier \
    encode ddp /work/movie.mkv --output /work/movie.ec3 --bitrate 640
```

## Two variants, one Dockerfile

| | `deezier` (default) | `deezier:wine` |
| --- | --- | --- |
| DEE binary expected | `/dee/dee` | `/dee/dee.exe` |
| Wine | not installed | installed, prefix pre-created |
| Content of the image (`du -sh /` inside it) | **445 MB** | 1.4 GB |

The Linux variant simply *is* `deezier` / `deezier:latest` — the base image —
and Wine is the fallback for people who only have a Windows DEE. The Compose file
exposes them as the services `deezier` and `deezier-wine`.

Wine and its DLLs are the whole difference between the two figures. Note that
`docker images` and `docker inspect` report different sizes depending on how the
daemon accounts for layers, so the `du` number is the one to compare.

## Published images

Every push to `main` or `dev` builds both variants. `main` feeds the stable
package `ghcr.io/esperlu3tte/deezier`; `dev` (or any other branch) feeds the
separate snapshot package `ghcr.io/esperlu3tte/deezier-dev`, so a development
build can never move a tag somebody is depending on. Only the stable package
carries DeeZier version pins, so a release stays pullable after `latest` moves
on:

| tag | what it is |
| --- | --- |
| `deezier` (= `deezier:latest`) | newest Linux-DEE build |
| `deezier:wine` | newest Wine build |
| `deezier:1.6.0` / `deezier:1.6.0-wine` | pinned to DeeZier 1.6.0 |
| `deezier:1.6` / `deezier:1.6-wine` | newest published DeeZier 1.6.x build |
| `deezier:1.5.0` / `deezier:1.5.0-wine` | frozen: pre-rename builds (DeeZy 1.5.0 code) |
| `deezier:1.5` / `deezier:1.5-wine` | the same builds, minor pin |

The 1.5 tags stay pullable, but nothing is pushed to them any more: no
recipe or workflow points at `DEEZIER_REF=1.5.0` since the rename, and a
1.5 image only carries the old `deezy` command.

`deezier-dev` is the rolling channel: its `:latest` and `:wine` move with every
push to `dev`.

The images contain no DEE (see above), so pulling one is not a way to get DEE.

## Where DeeZier comes from

The image installs the DeeZier Python package from source, fetched at build time:

```bash
docker build --platform linux/amd64 -t deezier .                                   # tag 1.6.0
docker build --platform linux/amd64 --build-arg DEEZIER_REF=dev \
             -t deezier:dev-snapshot .                                   # branch tip
```

- `DEEZIER_REF` — a **tag** (the default: `1.6.0`), branch or commit sha; tags
  are tried first. Pinning a tag is what makes a published image reproducible:
  a branch moves, and an image that says `latest` should not silently change
  with it.
- `DEEZIER_URL` — replaces the archive URL entirely (a release asset, a mirror,
  a file://-style build of your own).
- **Local source instead**: put a DeeZier checkout in `deezier-src/` and the
  build uses it, no download.
- **Develop against a live tree**: the package is installed editable, so
  `-v /path/to/DeeZier:/opt/deezier` makes the container run your working copy.

## Encoders: single DEE or split tools

- default `dee = "/opt/dee/dee"` → one DEE executable driven by JSON job files
  (Dolby Digital, Digital Plus, Atmos, AC-4)
- `--dee /dee` → the per-codec encoders driven by command-line options. That is
  what unlocks the split-encoder-only flags: `--loudness-target`, `--peak-limit`,
  `--loudness-preset`, `--user-data`, `--bluray-secondary`.

`/dee` is appended to `PATH` (last, so DEE's bundled `mediainfo` never shadows the
native one), which makes DEE's own tools reachable by name:
`dee_ddp_encoder`, `atmos_info`, `mp4muxer`, `tsmuxer`, …

DEE looks for `license.lic` next to its executable, so keep the licence file
inside the folder you mount.

## The executable-stack stub (`LD_PRELOAD`)

DEE for Linux `dlopen()`s its audio filter plugins (`dee_audio_filter_ddp.so` and
friends), and they are marked `PT_GNU_STACK RWE`: they need an executable stack.
`ld.so` can only grant that while loading the main program, so once `/dee/dee`
(RW stack) is loaded, every plugin fails:

```
ERROR: /dee/dee_audio_filter_ddp.so: cannot enable executable stack as shared
       object requires: Invalid argument
```

The image builds a 13 KB no-op library with `-z execstack` and `LD_PRELOAD`s it,
so the process stack is executable from the start and the plugins load. Your DEE
folder is left exactly as it is: the stub is a file the image ships, not a change
to DEE.

Clear it if your DEE build does not need it: `docker run --env LD_PRELOAD= ...`.

## Mounts and paths

`/opt/dee/dee` is a small launcher that looks at what you actually mounted:

- `/dee/dee` → run it directly
- `/dee/dee.exe` → run it under Wine (`deezier:wine`); in the default image,
  which has no Wine, it exits 127 and prints the exact command that builds the
  Wine image
- nothing mounted → `DEE not found. Mount your DEE folder: -v /path/to/DEE:/dee`

Under Wine the mount point stays `/dee`: `C:\dee` is a symlink to it, as is
`C:\work` → `/work`, because Wine only sees its own `C:` drive. **With a Windows
DEE every path DEE reads or writes must live under `/work`.** A Linux DEE has no
such restriction: mount media anywhere, e.g. `-v /other/media:/extra` and
`deezier encode dd /extra/in.wav --output /work/out.ac3`.

## Size work

`scripts/trim.sh` runs in the *same* layer as `apt-get install`, so everything it
deletes never makes it into the image:

- the GPU stack mesa drags in: `libLLVM.so.19` (~124 MB), `libgallium-*` (~41 MB),
  `libz3.so.4` (~27 MB). `libplacebo` stays: `libavfilter` is linked against it.
- apt data nothing reads: `/usr/share/doc`, `iso-codes`, `mime`, `zoneinfo`.
- Wine only: its unused DLLs, in *both* `/usr/lib/.../wine/x86_64-windows` and
  `C:\windows\system32` (717 MB → 396 MB and 770 MB → 460 MB). Justification:
  `objdump -p dee.exe` shows DEE imports only `kernel32, user32, advapi32,
  crypt32, ws2_32, dbghelp`. `shell32.dll` must stay (DEE exits with 53 without it).
- Wine only: `C:\windows\syswow64`, which Wine probes when `wine32` is absent
  and which would print `wine: failed to open …syswow64\rundll32.exe` on every
  call.

## Tests

`./smoke-test.sh` does the whole chain end to end — native ffmpeg → DeeZier → DEE →
`ffprobe` on the result — for DD, DDP and (when present) the split encoders:

```bash
DEE_DIR=/path/to/DEE ./smoke-test.sh
DEE_RUNTIME=wine DEE_DIR=/path/to/WindowsDEE ./smoke-test.sh
```

It writes into a temporary folder unless you set `WORK`, and needs a DEE mounted,
so it cannot run in CI (CI has no DEE) — there the native half is checked instead.
`probe/Dockerfile` installs nothing but Wine and runs the mounted DEE — natively
if it is the Linux build, through Wine if it is the Windows one — with no
`LD_PRELOAD` and no launcher in between, to see raw failure messages (a missing
licence, a missing DLL, the executable-stack errors) before blaming DeeZier:

```bash
docker build -f probe/Dockerfile -t dee-probe .
docker run --rm -v /path/to/DEE:/dee dee-probe
docker run --rm -v /path/to/DEE:/dee dee-probe sh   # poke around by hand
```

## Tested with

Requirements are "a DEE build", not these exact versions — this is what has been
run through the images:

| | build | notes |
| --- | --- | --- |
| DEE | 5.2.1 x64 Linux | single `dee` + `dee_ddp_encoder`; split encoders |
| DEE | 5.3.2 Windows x64 (`dee.exe` 5.3.0-master) | under Wine |
| truehdd | 0.8.0 | pinned by digest, overridable with `--build-arg TRUEHDD_VERSION`/`TRUEHDD_SHA256` |

## Known issues

- **Path length**: DeeZier caps DEE paths at 4095 characters on Linux and 259 on
  Windows. Under Wine the 259 limit applies in practice even though DeeZier asks
  for 4095.

## Layout

```
Dockerfile                     # one recipe, DEE_RUNTIME=linux|wine
docker-compose.yml             # services deezier and deezier-wine, DEE_DIR required
smoke-test.sh                  # end-to-end check (needs a mounted DEE)
README.md / LICENSE             # MIT
.dockerignore / .gitignore / .gitattributes
.github/workflows/build.yml    # builds both variants, publishes to GHCR
bin/dee                        # the launcher DeeZier calls as `dee`
bin/entrypoint.sh              # first word a program? run it; else hand to deezier
config/deezier-conf.toml       # container defaults (paths, temp dir)
scripts/trim.sh                # image size trim
deezier-src/                   # drop a DeeZier checkout here to build from it
probe/Dockerfile               # bare Wine + DEE diagnostic
```

## Licence

MIT. DEE is © Dolby and is **not** redistributed here: the images contain no DEE
binaries, only the recipe to run the copy you already own.
