# Cave Story for the SNES

Welp, here it is! A Super Nintendo port of Cave Story (Doukutsu Monogatari, Studio Pixel, 2004). It contains the whole story, all bosses, and three soundtracks to choose from. The game leverages the SA-1 chip (no MSU-1) and targets a constant 60 fps at all times.

<table>
<tr>
<td><a href="screenshots/title.png"><img src="screenshots/title.png" width="410" alt="The title screen: SUPER Cave Story, Doukutsu Monogatari, over moonlit clouds, with the menu New, Load, Options and the line 2004.12 Studio Pixel"></a></td>
<td><a href="screenshots/misery.png"><img src="screenshots/misery.png" width="410" alt="The Shack: Misery, with her portrait in the text box, says &quot;So you're Sue, eh? The Doctor has called for you.&quot; Balrog stands beside her, Quote and Toroko in the grass to the right"></a></td>
</tr>
<tr>
<td><a href="screenshots/bushlands.png"><img src="screenshots/bushlands.png" width="410" alt="Bushlands: Quote in the air among green and blue critters, bats and jellyfish, with shots, damage numbers and a heart to pick up"></a></td>
<td><a href="screenshots/monster-x.png"><img src="screenshots/monster-x.png" width="410" alt="The fight against Monster X: the orange tank with its green eyes fills the middle of the screen, Quote is in the air in front of it, and the bar below shows the boss's health"></a></td>
</tr>
</table>

## Download

The finished ROM is in the [Releases](../../releases) tab, in a zip file. It is one file for emulators and for the console. This is an NTSC ROM.

Tested on emulators (Mesen 2, bsnes and Snes9x) and on the FXPak Pro.

What the game needs:

- SA-1 chip
- 8 MB of ROM
- 128 KB of cartridge RAM, with a battery for the saved games

## What's New

Some fun tweaks and SNES-ified things:

- Two new soundtracks beside the original one
- Glow around fires and screens
- Gradient skies and backdrops
- Tinted water
- Softer flashes
- A moonlit sky with clouds on the title screen
- Variants of Super above 'Cave Story' on the title screen
- Faster text, and an outline for words without a box
- Up to four jars of Jellyfish Juice instead of one
- Three button layouts, and a custom layout of your own if you so choose

All these can be toggled on or off, changed in the options at any time. Your choices are saved, so they persist after you turn the console off.

## Soundtracks

- **Original:** As close as I could get to the 2004 original.
- **Retro Mix** ("Retro"): As if it were made in the 90s.
- **Modern Mix** ("Modern"): As far as I could reasonably push the SNES' sound chip (or rather my knowledge of the SPC700).

All three play Daisuke Amaya's songs, and you can change between them in the middle of a song. Hope you enjoy my SNES arrangements :), took a lot of effort to get them to sound they way they do.

## Options

These settings can be accessed from the title screen or the pause menu.

| Page | What you can set |
| --- | --- |
| Sound | The soundtrack, the second song of the credits, and a sound test with every song and every effect |
| Picture | Water tint, shaded skies, glow around fires and screens, and soft or hard flashes |
| Text | Speed, wide or narrow letters, and dark outlines for words without a box |
| Title Screen | Moonlit sky or plain original gray; the word SUPER over the name, and how it looks |
| Gameplay | Damage numbers on or off; Jellyfish Juice: one jar as in the original, or up to four |
| Controls | The button layout. 3 preset layouts, and a custom one if you want to do it your own way |

You can have up to three separate saves on this.

## Compilation

The build runs on Linux, or on Windows in WSL (haven't tested build from WSL myself). You need make, gcc, g++, binutils and rsync, [cc65](https://cc65.github.io), Python 3.12 or newer with numpy and Pillow, the source of [nxengine-evo](https://github.com/nxengine/nxengine-evo), and the freeware game in English, version 1.0.0.6. The game's own files are not in this repository; the build reads them from your copy.

```
CC65=cc65/bin ./build.sh "Cave Story (en).zip" nxengine-evo
```

Every step, and the sum of version 1.0 to compare with: [doc/BUILD.md](doc/BUILD.md).

## Other Information

- [Differences from the original](doc/DIFFERENCES.md)
- [The source](doc/SOURCE.md)

## Licence

- **Source code:** [GPLv3](LICENSE)
- **Art, story, texts and music of Cave Story:** Copyright Studio Pixel
- **Retro and Modern arrangements:** [CC BY-NC-SA 4.0](music/LICENCE.md)

Further details in [LICENCES.md](LICENCES.md).

tldr; use, change and share the code under the same licence, and give and preserve credit. The game itself may not be sold or used in commercial works.

## Thanks

- **Daisuke Amaya (Studio Pixel)**, for the game
- **Caitlin Shaw** and the makers of nxengine-evo, for the engine that this one follows
- **Aeon Genesis**, for the English texts

[CREDITS.md](CREDITS.md) is a list of people and their hard work and tools that made this possible.

**SNES Port by Ryuvern.** An unofficial fan port, **not** affiliated with or endorsed by Studio Pixel, Nicalis or Nintendo. Cave Story belongs to Daisuke Amaya (Studio Pixel). If you enjoy it, please buy Cave Story+!
