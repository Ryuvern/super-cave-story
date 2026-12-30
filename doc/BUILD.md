# Building the cartridge

The build makes the finished cartridge file out of this source and your own copy of the freeware game. The game's own files are not in this repository.

## What you need

- **The freeware game in English**, version 1.0.0.6, as a zip file or an unpacked folder: "Cave Story (en)", with the translation by Aeon Genesis.
- **The source of nxengine-evo**, an open rewrite of the game. The build reads numbers and names from it.
- **Linux, or Windows with WSL.** In WSL, keep everything in the Linux home folder, not under `/mnt/c`, and get the source with the Git of WSL.
- **These programs:** Git, GNU make, gcc and g++ with binutils, rsync, Python 3.12 or newer with numpy and Pillow, and ca65 and ld65 of [cc65](https://cc65.github.io), built from its source as step 3 of [Build it](#build-it) shows.

## Build it

All commands are run in the folder of this source, and the zip file of the game lies in it, too.

1. Get the freeware game: the English version 1.0.0.6, for example the archive "Cave Story (en)" of the fan site cavestory.org (now www.cavestory.one). The zip file that this was tried with has the SHA-256 sum `b8e1b4ed667a6b075811abc52e468ef3c534e7e24e2ef0bc44d8ff95999c83fd`. With another archive the build compares the program inside, and stops when that is not the English 1.0.0.6.

2. Get the source of nxengine-evo, in the state this was built with:

   ```
   git clone https://github.com/nxengine/nxengine-evo
   git -C nxengine-evo checkout decfe2406e5b640153d0b77d34fc2d5c486ea433
   ```

3. Install the programs that [What you need](#what-you-need) names, and build cc65 in the state this was built with:

   ```
   git clone https://github.com/cc65/cc65
   git -C cc65 checkout 568b49d4794efd9e65b376452a2ea2883dde4363
   make -C cc65/src
   ```

4. Build:

   ```
   CC65=cc65/bin ./build.sh "Cave Story (en).zip" nxengine-evo
   ```

   The first word is your zip file or folder of the game, whatever its name is, the second the folder of nxengine-evo. `CC65` is the folder of ca65 and ld65; without it the build takes those that your system finds. `JOBS=8` in front lets it use eight processors instead of four. The original program is only read, never started, and nothing is fetched from anywhere.
   It takes ten to thirty minutes, by the number of processors; twenty-four at once want more than 8 GB of memory. Each step can be repeated alone; the head of `build.sh` names them, and `build/release/log` has the log of each.

5. The cartridge is `build/Super Cave Story (USA).sfc`, for emulators and the FXPak Pro. Everything that the build makes lies in `build/`.

## Is it the right cartridge?

The build ends with the SHA-256 sum of the cartridge. Version 1.0, built as above, is the same file as on the Releases page and has this one:

```
78b684c18c45ad6ae44532a667e5ce74b3a12c9402185d1b2b145f53abd4b0a4  build/Super Cave Story (USA).sfc
```

In the game, the first page of the options shows "SNES Version 1.0". A cartridge that was built from changed sources shows "SNES Version 1.0+".

If your sum is another, look at the build's notes first: it says when the game's files are not those of the original, and when nxengine-evo is at another commit. The sum above was made with cc65 at the commit of step 3, which the build does not check.
