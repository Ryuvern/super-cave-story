# The source

## What comes from where

| What | From |
| --- | --- |
| Pictures, maps, texts, scripts, the sound effects, and the Original soundtrack, its notes and its sounds | your copy of the original game |
| The Retro Mix and the Modern Mix: arrangements of Daisuke Amaya's songs made for this port, with their sounds | here, as finished data: `music/finished` |
| Speeds, heights, timers, damage, order of events | the original, as numbers in the source |
| Structure of the engine and of the enemies' behaviour | [NXEngine](https://github.com/nxengine/nxengine-evo), an open rewrite of the game |
| The program for the SNES, in 65816 assembly, and the sound driver | made for this port |

None of the original game's files are in this repository. What is in here from it: numbers such as speeds, times and the places of pictures on their sheets, which are written into the source, the notes of its songs in the two arrangements made for this port, with some of its drums worked over, and the four screenshots, which show Studio Pixel's art.

## What lies where

| Where | What it holds |
| --- | --- |
| `src/` | The game, in 65816 assembly for ca65: the engine and its objects (`src/engine`), the bosses, the weapons, the player, the rooms, the drawing of the sprites (`src/sprites`), the scripts, the menus and screens (`src/ui`), the colour effects, the backgrounds, the main processor's side of the sound, and what belongs to the console and the cartridge (`src/platform`). Beside the assembly lie the programs that make a part's tables. `src/join` puts all of it together into the cartridge and checks the finished file |
| `sound/own/` | The sound driver, which is the program on the console's sound chip (`driver`), with its assembler and the player for the emulated chip (`chip`), and the programs that turn songs and effects into the cartridge's bytes (`convert`, `effects`) |
| `music/` | The programs that make the Original soundtrack out of your copy of the game, and `music/finished`, the finished songs of Retro and Modern; their licence is [beside that folder](../music/LICENCE.md) |
| `sfx/` | How the original's sound effects sound, read from your copy, and the recipes by which the port's effects are made of them |
| `tools/` | The programs that make the cartridge's data out of your copy: pictures (`tools/art`), colours (`tools/colour`), maps, texts and scripts (`tools/data`), and numbers that are read from the original program (`tools/original`). `tools/analyse_channels.py` reads the original's songs, `tools/resting` says which objects may stand still while Quote is far away, and `tools/convert` holds two small helpers. `tools/names` gives a name that no part has an empty routine. `tools/soundchip` is an emulated sound chip, from the emulator ares, with which the build makes the effects and jingles. |
| `screenshots/` | The four pictures at the top of the README |
| `RELEASE` | Which build this source is: the version's name, the id and the date of its build, and a sum of the sources. `src/join/stamp.py` reads it |
| `LICENSE`, `LICENCES.md`, `CREDITS.md` | The licence of the program, every piece with its licence, and whose work this builds on |
| `doc/` | The pages about the game, the build and the source |
| `build/` | Made by the build, and not part of the source: your copy of the game unpacked, the data, the logs and the cartridge |
