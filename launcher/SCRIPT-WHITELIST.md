# Script whitelist

Every file the game can load as code is blocked unless its MD5 is allowed:

| Folder | Checked files | Subfolders |
|---|---|---|
| GTA root | `.asi` | no |
| `scripts/`, `plugins/` | `.asi` | yes |
| `moonloader/` | `.lua`, CLEO scripts | yes |
| `cleo/`, `CLEO/` | `.lua`, CLEO scripts, `.cleo` plugins | yes |
| `modloader/` | `.asi`, CLEO scripts, `.cleo` plugins | yes |

CLEO scripts are `.cs`, `.cm`, `.csa`, `.csi`, `.cs3`, `.cs4` and `.cs5`. Each kind has its own list:
`moonloader` (`.lua`), `cleo` (CLEO scripts), `asi` and `cleo_plugins`.

Allowed hashes come from two places:

1. `launcher/script-whitelist.json`, compiled into the launcher.
2. The hashes published in `mods/updates/updates.json` and `mods/suggested/suggested.json`. The launcher saves those on each mods sync. Adding a script there does not need a new `.exe`.
3. The `cef.asi` the launcher extracts from the CEF bundle. Its MD5 is saved to `%LOCALAPPDATA%\omp-launcher\trusted-cef.json` together with the release tag. If that record is missing or from another tag, the launcher downloads the bundle again before trusting it.

## How it works

For every checked file in those folders:

1. Compute MD5 of the file contents.
2. Check if that hash is in either list.
3. Filename and path do not matter. Renaming a cheat does not bypass the check.

## Allow a script from the CDN

Add the file under `mods/updates/` or `mods/suggested/` and put its lowercase MD5 in that folder's JSON. Players pick it up the next time the launcher syncs.

## Allow a script in the embedded list

Use this only for scripts that are not published on the mods CDN.

1. Get the MD5 of the script file.

**PowerShell** — use `-LiteralPath` if the filename has `[` or `]`:

```powershell
Get-FileHash -LiteralPath "D:\Rockstar Games\rebuild cold 4000!\cleo\aim[CapsLock].cs" -Algorithm MD5
```

Copy the `Hash` value in **lowercase**.

2. Add the hash to `launcher/script-whitelist.json`:

```json
{
  "moonloader": [
    "abc123..."
  ],
  "cleo": [
    "deadbeef..."
  ]
}
```

3. Rebuild and release the launcher.

**Dev (`npm start`):** edits to `launcher/script-whitelist.json` apply on the next JUGAR press. Restart the launcher if it still looks stale.

Empty arrays in the embedded file block any script that is also missing from the CDN manifests.
