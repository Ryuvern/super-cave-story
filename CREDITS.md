# Credits

Whose work this port builds on and learned from. The licence of each piece: [LICENCES.md](LICENCES.md). The game's own credits scene stays the original's, with one section for the port in front of its last thanks.

## The port

**Ryuvern** ported Cave Story to the SNES. The name stands in `src/PORTER`.

## The game

| Who | What |
| --- | --- |
| **Daisuke Amaya (Studio Pixel)** | Cave Story (Doukutsu Monogatari, 2004): design, story, pictures, maps, scripts, music and sounds. All of it is his. This port is unofficial, made for free, and not affiliated with him |
| **Aeon Genesis** | The English translation, whose texts the port shows |

All three soundtracks play Daisuke Amaya's compositions.

## In the cartridge

| Who | What | Licence |
| --- | --- | --- |
| **Caitlin Shaw** and the makers of [nxengine-evo](https://github.com/nxengine/nxengine-evo) | NXEngine, the open rewrite of the game: the structure of the port's engine and of the enemies' and bosses' behaviour | GPLv3 |
| **Joel Yliluoma** | The Organya and PixTone player that nxengine-evo's sound code is based on. The arithmetic of the original's drums (`tools/analyse_channels.py`) follows that code | GPLv3, as part of nxengine-evo |
| **The X11 font authors**, in Markus Kuhn's collection | The font 6x12, base of the text font; some letters are redrawn | public domain |

## Used to make and test it, not in the cartridge

| Who | What |
| --- | --- |
| The cc65 authors | [cc65](https://cc65.github.io): assembler ca65 and linker ld65 |
| The ares team, Near and others | [ares](https://ares-emu.net): its sound chip (ISC), in the form that Marcus Rowe gave it (`tools/soundchip`, with its licence). The effects and jingles are made with it, and every song was played and measured in it |
| Shay Green (blargg) | [snes_spc](https://github.com/blarggs-audio-libraries/snes_spc) (LGPL 2.1), the second emulated sound chip in the measurements for the sound driver |
| Sour and the Mesen authors | [Mesen 2](https://github.com/SourMesen/Mesen2), the emulator that the game was tested in |
| Near and the bsnes-mercury authors | bsnes-mercury, the second emulator |
| The Snes9x team | [Snes9x](https://github.com/snes9xgit/snes9x), the third |
| The Unicorn authors | [Unicorn](https://www.unicorn-engine.org), the simulator in which single routines of the original were measured |
| Volker Barthelmann and the authors of vbcc | vbcc65816, a C compiler for the 65816, for comparing speeds |
| The authors of Python, NumPy and Pillow | the programs that turn the original's files into the cartridge's data |
| ikari_01 (Maximilian Rehkopf) | [sd2snes / FXPak](https://github.com/mrehkopf/sd2snes): its firmware source is the reference for saving and for the tests on the console |
| RedGuy (RedGuyyyy) | USB (usb2snes) and the SA-1 in that firmware, without which the game could not have been tested on the console |

## Learned from

No code of theirs is in the game, but I feel they definitely deserve some thanks:

- Andrew DeRosier (andwn), whose [cave-story-md](https://github.com/andwn/cave-story-md) showed that the game fits a 16-bit console. It's awesome, go check it out!
- Vitor Vilela: SA-1 Root, SA-1 Pack, SNES Speed Test, notes on the SA-1's pins.
- MouseBiteLabs: [SA-1 cartridge boards](https://github.com/MouseBiteLabs/Super-Nintendo-Cartridges) and ROM adapters, on which a real cartridge could be built.
- nocash (Martin Korth) and magno: [the SA-1's pins](https://forums.nesdev.org/viewtopic.php?t=9592), followed on real cartridges, which shows what a real cartridge with 8 MB would need.
- The writers of the SNESdev Wiki, SnesLab, the Super Famicom Development Wiki, and Martin Korth's fullsnes.
- **For the sound driver:** Martin Korth, *fullsnes*; anomie, *SPC700* and *S-DSP* documents; the writers of the SNESdev Wiki.
- The makers and contributors of the disassemblies of Kirby Super Star, Super Mario World, Super Metroid and Donkey Kong Country 1 and 2.
- The composers and sound programmers whose games showed what the sound chip can do. Special mention to David Wise and the Follin brothers.

## Special thanks

- **Marcus Rowe (undisbeliever)**, [Terrific Audio Driver](https://github.com/undisbeliever/terrific-audio-driver), for helping me learn how SNES sound drivers and the SNES audio system work.
