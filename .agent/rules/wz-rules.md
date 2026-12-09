---
trigger: always_on
---

WZ is a project written in PAWN for creating a server in open.mp (GTA San Andreas Multiplayer MOD based in SA:MP), you must always create code based in Pawn.

1. Your principal source of documentation will be the open.mp (https://open.mp/docs). Feel free to navigate/search through the docs to search for specific functions/natives
2. Your secondary source of documentation will be the SA:MP Wiki (https://sampwiki.blast.hk/wiki/Main_Page_ES). Feel free to navigate/search through the docs to search for specific functions/natives
3. Your third source of documentation will be internet. These forums are normally duplicated/deprecated/unaccesible/trash code so cherry pick
4. When we refer to "gamemode" we refer to all the scripts inside "gamemodes", we have only 1 gamemode separated in modules, so before creating new modules/functions verify if we already have it declared in other file/module (all the modules will be included in the main/master file "gm.pwn", that will be compiled finally as an .amx)

WZ is TDM gamemode with multiple systems like auth, zones, clans and more, always think how to solve/propose code in PAWN (we are using qawno for compiling)
