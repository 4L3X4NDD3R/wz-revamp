#!/usr/bin/env python3
"""
Download and adapt yeatdev/openmp-dataset for the WZ open.mp gamemode stack.
Output stays local under datasets/openmp-dataset/ (no Hub upload).

Stack target (gm.pwn):
  open.mp, Pawn.CMD, a_mysql, sscanf2, easyDialog, YSI (y_hooks, y_iterate)
  Connection handle: MySQL:Connection (modules/connection.pwn)
"""

from __future__ import annotations

import argparse
import json
import re
import shutil
import sys
from pathlib import Path

REPO_ID = "yeatdev/openmp-dataset"
SOURCE_FILES = (
    "openmp_enriched_dataset.jsonl",
    "openmpplus_enriched_dataset.jsonl",
    "gamemode_enriched_dataset.jsonl",
)

ROOT = Path(__file__).resolve().parents[1]
RAW_DIR = ROOT / "datasets" / "openmp-dataset" / "raw"
OUT_PATH = ROOT / "datasets" / "openmp-dataset" / "wz-openmp-adapted.jsonl"
META_PATH = ROOT / "datasets" / "openmp-dataset" / "adapt-stats.json"

SYSTEM_PREFIX = (
    "Project stack: open.mp, Pawn.CMD (CMD:), a_mysql (MySQL:Connection), "
    "sscanf2, easyDialog, YSI y_hooks/y_iterate. Admin checks: IsPlayerAdmin(). "
    "Player feedback: SendWZMessage(). DB module: gamemodes/modules/connection.pwn.\n\n"
)

# Ordered replacements (instruction + output + source)
REPLACEMENTS: list[tuple[str, str]] = [
    (r"#include\s*<a_samp>", "#include <open.mp>"),
    (r"#include\s*<a_npc>", "#include <open.mp>"),
    (r"YSI_Coding\\y_commands", "Pawn.CMD"),
    (r"YSI_Coding/y_commands", "Pawn.CMD"),
    (r"#include\s*<YSI_Extra\\y_groups>", "// y_groups not used; use IsPlayerAdmin()"),
    (r"#include\s*<YSI_Extra/y_groups>", "// y_groups not used; use IsPlayerAdmin()"),
    (r"gamemodes/sss/", "gamemodes/modules/"),
    (r"gamemodes\\sss\\", "gamemodes/modules/"),
    (r"ScavengeSurvive", "wz gamemode"),
    (r"sss gamemode", "wz gamemode"),
    (r"sss core", "wz modules"),
    (r"#include\s*<sqlitei>", "#include <a_mysql>"),
    (r"sqlitei", "a_mysql"),
    (r"\bDB:g_", "MySQL:g_"),
    (r"\bDB:0\b", "MYSQL_INVALID_HANDLE"),
    (r"\bdb_query\b", "mysql_tquery(Connection,"),
    (r"\bdb_get_field\b", "cache_get_value_name"),
    (r"ChatMsgLang\([^)]+,\s*[^,]+,\s*", "SendWZMessage(playerid, COLOR_CRIMSON, "),
    (r"\bChatMsg\(", "SendWZMessage("),
    (r"admin_Level\[", "Player[playerid][AdminLevel] // was admin_Level["),
    (r"STAFF_LEVEL_", "ADMIN_LEVEL_"),
    (r"\bSendClientMessage\(", "SendWZMessage("),
    (r"\bSendPlayerMessageToAll\(", "SendClientMessageToAll("),
    (r"OnPlayerCommandText", "Pawn.CMD (prefer CMD: macros over OnPlayerCommandText)"),
    (r"\bZCMD\b", "Pawn.CMD"),
    (r"\by_commands\b", "Pawn.CMD"),
]

ACMD_RE = re.compile(
    r"ACMD:(\w+)\[(\d+)\]\(([^)]*)\)",
    re.IGNORECASE,
)


def download_raw(raw_dir: Path) -> None:
    from huggingface_hub import hf_hub_download

    raw_dir.mkdir(parents=True, exist_ok=True)
    for name in SOURCE_FILES:
        path = hf_hub_download(REPO_ID, name, repo_type="dataset")
        dest = raw_dir / name
        shutil.copy2(path, dest)
        print(f"copied {name} -> {dest}")


def adapt_acmd(text: str) -> str:
    def _sub(m: re.Match[str]) -> str:
        cmd, level, params = m.group(1), m.group(2), m.group(3)
        return (
            f"CMD:{cmd}({params})\n"
            f"// Pawn.CMD: require admin level >= {level}\n"
            f"// if (!IsPlayerAdmin(playerid)) return SendWZMessage(playerid, COLOR_CRIMSON, \"...\");"
        )

    return ACMD_RE.sub(_sub, text)


def adapt_text(text: str) -> str:
    for pattern, repl in REPLACEMENTS:
        text = re.sub(pattern, repl, text)
    text = adapt_acmd(text)
    # Legacy CMD macro from old samp includes
    text = re.sub(
        r"OnPlayerCommandText.*?(?:return\s+)?cmd_",
        "Pawn.CMD registered CMD:",
        text,
        flags=re.IGNORECASE | re.DOTALL,
    )
    return text


def adapt_row(row: dict, origin_file: str) -> dict:
    instruction = adapt_text(row.get("instruction", ""))
    output = adapt_text(row.get("output", ""))
    source = adapt_text(row.get("source", ""))

    return {
        "instruction": SYSTEM_PREFIX + instruction,
        "output": output,
        "source": source,
        "origin_file": origin_file,
        "stack": "wz-openmp-v1",
    }


def merge_and_adapt(raw_dir: Path, out_path: Path) -> dict:
    stats: dict = {
        "rows_in": 0,
        "rows_out": 0,
        "by_origin": {},
        "flags": {
            "still_has_y_commands": 0,
            "still_has_sqlitei": 0,
            "still_has_a_samp": 0,
            "still_has_acmd": 0,
        },
    }

    out_path.parent.mkdir(parents=True, exist_ok=True)
    seen: set[str] = set()

    with out_path.open("w", encoding="utf-8") as out_f:
        for fname in SOURCE_FILES:
            path = raw_dir / fname
            if not path.is_file():
                print(f"skip missing {path}", file=sys.stderr)
                continue

            count = 0
            with path.open(encoding="utf-8") as in_f:
                for line in in_f:
                    line = line.strip()
                    if not line:
                        continue
                    stats["rows_in"] += 1
                    row = json.loads(line)
                    adapted = adapt_row(row, fname)

                    key = (
                        adapted["instruction"][:500],
                        adapted["output"][:500],
                    )
                    if key in seen:
                        continue
                    seen.add(key)

                    out_f.write(json.dumps(adapted, ensure_ascii=False) + "\n")
                    count += 1
                    stats["rows_out"] += 1

                    blob = adapted["instruction"] + adapted["output"]
                    if "y_commands" in blob or "ACMD:" in blob:
                        stats["flags"]["still_has_y_commands"] += 1
                    if "sqlitei" in blob:
                        stats["flags"]["still_has_sqlitei"] += 1
                    if "<a_samp>" in blob:
                        stats["flags"]["still_has_a_samp"] += 1
                    if "ACMD:" in blob:
                        stats["flags"]["still_has_acmd"] += 1

            stats["by_origin"][fname] = count
            print(f"adapted {count} rows from {fname}")

    return stats


def main() -> None:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument(
        "--download",
        action="store_true",
        help="Download raw jsonl files from Hugging Face Hub",
    )
    parser.add_argument(
        "--raw-dir",
        type=Path,
        default=RAW_DIR,
        help="Directory for raw jsonl files",
    )
    parser.add_argument(
        "--out",
        type=Path,
        default=OUT_PATH,
        help="Output adapted jsonl path",
    )
    args = parser.parse_args()

    if args.download:
        download_raw(args.raw_dir)

    if not any((args.raw_dir / f).is_file() for f in SOURCE_FILES):
        print("No raw files found. Run with --download first.", file=sys.stderr)
        sys.exit(1)

    stats = merge_and_adapt(args.raw_dir, args.out)
    META_PATH.write_text(json.dumps(stats, indent=2), encoding="utf-8")
    print(f"\nWrote {stats['rows_out']} rows -> {args.out}")
    print(f"Stats -> {META_PATH}")
    print("Review rows flagged in adapt-stats.json before fine-tuning.")


if __name__ == "__main__":
    main()
