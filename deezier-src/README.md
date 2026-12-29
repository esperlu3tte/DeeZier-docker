# Local DeeZier source

Put a DeeZier checkout in this folder and the image builds from it instead of
downloading the source from GitHub:

```bash
rsync -a --exclude .git /path/to/DeeZier/ deezier-src/
```

The build uses this folder as soon as it finds `deezy/__init__.py` inside it.
Nothing here is committed (see `.gitignore`), so a published image always gets
its source from `DEEZIER_REPO` / `DEEZIER_REF` / `DEEZIER_URL`.
