# openmp-dataset (WZ adapted, local only)

Adapted from [yeatdev/openmp-dataset](https://huggingface.co/datasets/yeatdev/openmp-dataset) for this server's stack.

**Storage:** files live only on this machine under `datasets/openmp-dataset/`. Nothing is pushed to Hugging Face Hub. Large `.jsonl` files are gitignored (see repo `.gitignore`).

## Layout

| Path | Description |
|------|-------------|
| `raw/` | Original Hub jsonl (local cache after `--download`) |
| `wz-openmp-adapted.jsonl` | Merged + stack-adapted rows (4,658) — use this for RAG / fine-tune locally |
| `adapt-stats.json` | Row counts and leftover pattern flags |

## Target stack

- `#include <open.mp>`
- `#include <Pawn.CMD>` — `CMD:name(playerid, params[])`
- `#include <a_mysql>` — `MySQL:Connection`, `mysql_tquery`, `mysql_format`, `cache_get_*`
- `#include <sscanf2>`, `#include <easyDialog>`
- `#include <YSI_Coding/y_hooks>`, `#include <YSI_Data/y_iterate>`
- Admin: `IsPlayerAdmin(playerid)`, messages: `SendWZMessage`

## Regenerate (download from Hub ? adapt ? keep local)

```powershell
cd c:\Users\omarv\Documents\SAMP\Server
python tools/adapt_openmp_dataset.py --download
python tools/adapt_openmp_dataset.py
```

Adapt only (if `raw/` already exists):

```powershell
python tools/adapt_openmp_dataset.py
```

## Use locally

- **Cursor:** rule `.cursor/rules/wz-openmp-stack.mdc` + reference paths in chat (`@datasets/openmp-dataset/wz-openmp-adapted.jsonl`).
- **Fine-tune / RAG:** point your tooling at `wz-openmp-adapted.jsonl` on disk; no Hub repo required.

License of upstream dataset: non-commercial. Do not use for commercial fine-tunes without checking the Hub license.
