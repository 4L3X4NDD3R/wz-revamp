# CEF client bundle for GitHub Releases

The launcher installs CEF from a GitHub Release zip via `cef_bundle_url`.

## Zip layout (root of the archive)

```
cef.asi
cef/
  libcef.dll
  client.dll
  ...
cef-version.txt          # optional, same value as release tag (e.g. v1.3.0)
```

## Build from omp-cef official release

1. Download `client-files-v1.3.0.zip` from [omp-cef releases](https://github.com/aurora-mp/omp-cef/releases).
2. Rename to `cef-warzone-v1.3.0.zip` (optional; launcher accepts `cef-warzone*` or `client-files*`).
3. Add `cef-version.txt` with content `v1.3.0` if you want a human-readable version file inside GTA.
4. Create a GitHub Release on your repo and upload the zip.
5. Set in `launcher-config.json`:

```json
"cef_bundle_url": "https://github.com/YOUR_ORG/YOUR_REPO/releases/latest"
```

## Version tracking

After install the launcher writes `{GTA}/cef/.warzone_version` from the GitHub release tag.
It skips re-download when the tag matches.

## Default (no custom release)

Warzone ships with:

```json
"cef_bundle_url": "https://github.com/aurora-mp/omp-cef/releases/latest"
```

This downloads `client-files-*.zip` from the official omp-cef project.
