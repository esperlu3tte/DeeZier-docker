# Local DeeZier source

Put a DeeZier checkout in this folder and the image builds from it instead of
downloading the source from GitHub:

```bash
rsync -a --exclude .git /path/to/DeeZier/ deezier-src/
```

The build uses this folder as soon as it finds `deezier/__init__.py` inside it
(the older `deezy/__init__.py` layout of DeeZy 1.5.0 still works, so a pin to an
even earlier tag can be built from a checkout too).
Nothing here is committed (see `.gitignore`), so a published image always gets
its source from `DEEZIER_REPO` / `DEEZIER_REF` / `DEEZIER_URL`.
