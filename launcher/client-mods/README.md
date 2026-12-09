# Warzone client mods

CDN layout for `mods_updates_url`. Required files and optional mods live in separate folders.

## Structure

```
mods/
  updates/
    updates.json          required files, installed on every launch
    CLEO/                 same path the file will have inside GTA
    modloader/
  suggested/
    suggested.json        optional mods shown in the Mods tab
    CLEO/
    modloader/
```

The launcher reads `{mods_updates_url}/updates/updates.json` and downloads `{mods_updates_url}/updates/{path}` into `{gta_path}/{path}`.

Suggested mods use `{mods_updates_url}/suggested/suggested.json` and, when install is wired, `{mods_updates_url}/suggested/{path}`.

Removing a path from `updates.json` does not delete the file from the GTA folder. Uninstall of a suggested mod deletes only the files listed for that mod.

`.cs` and `.lua` hashes published in either manifest are allowed on the next sync. Those hashes no longer need a new launcher exe. Other scripts stay blocked.

```json
{
  "mods": [
    {
      "id": "placeholder",
      "name": "Mod de ejemplo",
      "description": "El primer mod sugerido va a aparecer aca.",
      "version": "0.0.0",
      "files": []
    }
  ]
}
```

`path` is relative to the GTA folder. `hash` is a lowercase MD5.

```powershell
Get-FileHash -Path ".\updates\modloader\MiMod.asi" -Algorithm MD5
```

## Local test

```powershell
cd launcher\client-mods
python -m http.server 8765
```

Set `mods_updates_url` to `http://127.0.0.1:8765`.

## Production

```
https://pub-c6387e693b9441209fa888a5071ae879.r2.dev/mods
```
