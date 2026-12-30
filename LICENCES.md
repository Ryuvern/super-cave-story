# Licences

What is under which licence: the port's own work, and every piece of somebody else's code or font that is in this source, or that the build puts from elsewhere into the cartridge, with what its licence asks and how it is kept. Who
they are and what they did: [CREDITS.md](CREDITS.md). This is a list made with care, not legal advice.

## At a glance

| What | Where | Licence | Its text |
| --- | --- | --- | --- |
| The program: the game, the sound driver and the programs that build the cartridge | everything here but the rows below | GNU General Public License, version 3, with two additional terms | [LICENSE](LICENSE); the terms: [below](#additional-terms-credit-is-required) |
| The port's own pictures, letters and sounds | `src`, `sound/own` | the same | the same |
| The Retro and Modern arrangements | `music/finished` | Creative Commons BY-NC-SA 4.0 | [music/CC-BY-NC-SA-4.0.txt](music/CC-BY-NC-SA-4.0.txt); [page beside the songs](music/LICENCE.md) |
| The emulated sound chip, from ares | `tools/soundchip` | ISC | `tools/soundchip/LICENSE` |
| The X11 font 6x12, with some letters redrawn | `src/ui/convert/font.txt` | public domain | none; its notice is [below](#the-x11-font-6x12) |
| Four screenshots of the running game | `screenshots` | none of these: the art they show belongs to Daisuke Amaya (Studio Pixel). They are here to show what the port looks like, and the build does not read them | |
| Cave Story itself: characters, story, pictures, maps, texts, scripts, sounds, music | not in this repository, but in every finished cartridge file, also in the one on the Releases page | all rights with Daisuke Amaya (Studio Pixel) | |

## The program

**The whole program is under the GNU General Public License, version 3** (text: [LICENSE](LICENSE)): its structure, and the behaviour of the objects, come from NXEngine (nxengine-evo), which is
under it. It is a changed work: rewritten in assembly for the SNES in 2026 by Ryuvern. You may use it, change it and give it on under the same licence, with its source. It comes with no warranty.
The licences of all other code and letters below go together with it; the songs of the Retro and Modern soundtracks are data beside the program and have their own.

Every code file has one line at its top with the name, the year and the way to this page. A file that follows NXEngine says so there.

### Additional terms: credit is required

Under section 7 of the GNU General Public License, version 3, these terms apply to everything that was made for this port, but for the songs, which have a licence of their own (below):

1. **The author's name stays** (section 7b). Whoever gives on this program or a part of it, changed or not, as source, as a cartridge file or on a cartridge, keeps the line with the author's name at the top of the files, and the credit "SNES Port by Ryuvern"
   in the README or whatever documents come with it. A work that shows legal notices on the screen shows this credit among them; the screen at power-on and the port's section in the end credits are such notices.
2. **Nobody may claim it as their own work** (section 7c). The origin of this program must not be misrepresented, and a changed version has to say plainly that it is changed, and by whom.

The port's own pictures, letters, sounds and sound driver are under the same licence and the same two terms.

## The Retro and Modern arrangements

**The arrangements and mixes of the Retro and Modern soundtracks** (`music/finished`) are by Ryuvern, 2027, and under the
[Creative Commons licence BY-NC-SA 4.0](https://creativecommons.org/licenses/by-nc-sa/4.0/) ([text](music/CC-BY-NC-SA-4.0.txt), [page beside the songs](music/LICENCE.md)): use them, change them and share them, with credit, under the same licence, and not commercially.
So neither the songs nor a cartridge file that holds them may be sold or put behind a paywall. The credit is "Music by Daisuke Amaya (Studio Pixel), SNES arrangement by Ryuvern".

The songs are data that the program plays, and no part of the program: without them it builds and runs with the Original soundtrack alone.

## What the licences do not cover

Cave Story, its characters, pictures, texts and compositions belong to Studio Pixel. These licences cover only what this port added; they give nobody a right to the original or to anything else that belongs to others, and this port is not sold. The four pictures in `screenshots` show Studio Pixel's art and are under none of these licences.
A finished cartridge file, also the one on the Releases page, contains Studio Pixel's pictures, texts and music. They stay Studio Pixel's, and the file may not be sold or used in commercial works. The complete source of the program in it is on the same Releases page.

## In the cartridge

| Piece | Where it is here | Licence | What it asks | State |
| --- | --- | --- | --- | --- |
| **NXEngine** and nxengine-evo: structure of the engine, behaviour of objects and bosses, order of the scripts' commands | most of `src`, `tools/data`, and some other programs: every file that says "Based on NXEngine" at its top | GPLv3 | Whoever gets the cartridge must be able to get the complete source with what builds it, under the same licence, with its text; changed files say that they are changed | This source builds it with one command (`build.sh`), and the files say from which routine they come. The files that it follows carry no copyright line; [CREDITS](CREDITS.md) names them |
| NXEngine's table of sprites, `data/sprites.sif` | not here; read from your copy of nxengine-evo | GPLv3 | the same | |
| X11 font "6x12" (misc-fixed), some letters redrawn; also the message of a cartridge without enough memory (`tools/art/small_font.py`) | `src/ui/convert/font.txt` | public domain | nothing | |
| **The arrangements and mixes of the Retro and Modern soundtracks** | `music/finished` | [CC BY-NC-SA 4.0](music/CC-BY-NC-SA-4.0.txt) | Credit: "Music by Daisuke Amaya (Studio Pixel), SNES arrangement by Ryuvern"; no commercial use; changed versions say so and stay under the same licence | It covers what was added here, and the compositions stay Studio Pixel's. The songs are data beside the program, which builds and runs without them. [Page beside them](music/LICENCE.md) |
| **This port's own pictures, letters, sounds and sound driver** | `src`, `sound/own` | GPLv3, with the two additional terms | Credit to Ryuvern; no claim that they are one's own; changed versions say so | |
| **The original game**: pictures, maps, texts, scripts, sounds, notes | read from your copy by the build. In this repository are only the notes of its songs in two arrangements, with some of its drums worked over (`music/finished`), and its art in the four pictures of `screenshots` | all rights with Studio Pixel. The game is freeware; the English texts are Aeon Genesis's | None of the licences here cover it. It is used here without permission | Every finished cartridge file contains it. Such a file may not be sold |

## In the source, not in the cartridge

| Piece | Where | Licence | What it asks | State |
| --- | --- | --- | --- | --- |
| The emulated sound chip, from ares, by itself as Marcus Rowe has made it. The effects and jingles are made with it | `tools/soundchip` | ISC | Notice and text stay | [tools/soundchip/LICENSE](tools/soundchip/LICENSE) |

## Only used, no file of them is here

ca65 and ld65 (zlib; asks nothing of what they assemble), Python, NumPy, Pillow, gcc, Mesen, bsnes-mercury, Snes9x, Shay Green's snes_spc (LGPL 2.1), and the simulator Unicorn. No code, letter or picture here comes
from another port of the game. The FXPak's firmware (GPLv2) was only read.

Two programs here hold facts about these. `src/join/header.py` applies, in Python, the rules by which Mesen, bsnes-mercury and the FXPak's firmware find the header of a cartridge file, and `src/join/fxpak_key.py` names five entries of the firmware's list of games: a sum, an address and a length each. No file of theirs is here.

## The notices of the others' work

### NXEngine and nxengine-evo

By Caitlin Shaw, and by the authors of [nxengine-evo](https://github.com/nxengine/nxengine-evo). GNU General Public License, version 3: the same text as [LICENSE](LICENSE). Those of their files that this port follows carry no copyright line; `src/sound/Pixtone.cpp` names Joel Yliluoma as the author of the player that it is based on. The files here that follow them say "Based on NXEngine" in their first line.

### The sound chip of ares

`tools/soundchip/src` is the sound chip (SPC700 and S-DSP) of the emulator [ares](https://ares-emu.net), by the ares team, Near and others, with modifications by Marcus Rowe. It is under the ISC licence. The copyright notice and the permission notice stand word for word in `tools/soundchip/LICENSE`, which stays with the folder; the permission notice reads:

```
Permission to use, copy, modify, and/or distribute this software for any
purpose with or without fee is hereby granted, provided that the above
copyright notice and this permission notice appear in all copies.

THE SOFTWARE IS PROVIDED "AS IS" AND THE AUTHOR DISCLAIMS ALL WARRANTIES
WITH REGARD TO THIS SOFTWARE INCLUDING ALL IMPLIED WARRANTIES OF
MERCHANTABILITY AND FITNESS. IN NO EVENT SHALL THE AUTHOR BE LIABLE FOR
ANY SPECIAL, DIRECT, INDIRECT, OR CONSEQUENTIAL DAMAGES OR ANY DAMAGES
WHATSOEVER RESULTING FROM LOSS OF USE, DATA OR PROFITS, WHETHER IN AN
ACTION OF CONTRACT, NEGLIGENCE OR OTHER TORTIOUS ACTION, ARISING OUT OF
OR IN CONNECTION WITH THE USE OR PERFORMANCE OF THIS SOFTWARE.
```

### The X11 font 6x12

`src/ui/convert/font.txt` is made of the font "6x12" of the X11 misc-fixed fonts, from Markus Kuhn's collection, with some letters redrawn. That font's own notice:

```
COPYRIGHT "Public domain terminal emulator font.  Share and enjoy."
```
