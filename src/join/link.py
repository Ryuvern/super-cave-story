#!/usr/bin/env python3
# Cave Story for the SNES, by Ryuvern, 2027. Licence: GPLv3, see LICENCES.md
"""The linker's file of the game: link.py FILE [BANKS]		(link.py --sent: where the sprites' loader's tiles lie)

FILE is the platform's file with the areas of the rooms' packer in it already (tools/data/pack.py --config). This adds what the engine, the
drawing, the rooms and the other parts need and src/platform/platform.cfg does not have. A line that is expected and
not found stops it. BANKS: how many banks the types' routines use beside the engine's own (objects.json of make_objects.py)."""
import re
import sys
from pathlib import Path

# The tiles that the sprites' loader sends, SPRITETILES0 to SPRITETILES9: pieces of 32 KB, which only the DMA reads
TILE_PIECE = 0x8000		# src/sprites/loads.py has it, too
TILE_PLACES = [(0x20 + bank, 0x8000 + at) for bank in range(10) for at in range(0, 0x8000, TILE_PIECE)]
if sys.argv[1:] == ["--sent"]:		# where they lie, for tools/data/pack.py
	print(*(f"{bank:02X}{at:04X}" for bank, at in TILE_PLACES), sep=",")
	raise SystemExit
path = Path(sys.argv[1])
text = path.read_text()
TYPE_BANKS = max(2, int(sys.argv[2]) if len(sys.argv) > 2 else 2)
# Where they lie: behind Quote's code, in the first half of the place for a second language, which the game does not have
# (its other half has the pool's pictures), in the banks of megabyte 3 that no room uses, in the sound's megabyte in its last bank, and in front of the credits' last pictures. build.sh tells make_kinds.py how much room each has
BANKS_OF_TYPES = "CODE5", "TYPESROM", "ROOMS0", "ROOMS1", "ROOMS2", "ROOMS3", "TYPESLAST", "SOUNDF", "SOUNDC"
if TYPE_BANKS > len(BANKS_OF_TYPES):
	sys.exit(f"{path}: the types' routines want {TYPE_BANKS} banks, and there is room for {len(BANKS_OF_TYPES)}")


def change(old, new):
	global text
	if text.count(old) != 1:
		sys.exit(f"{path}: {text.count(old)} times: {old!r}")
	text = text.replace(old, new)


memory = {
	"ROOMDP": "start = $30B8, size = $0048, type = rw, file = \"\"",		# the rooms' loader: nothing of it survives a call
	# For a variable that no part has: tools/names/empty.py makes an empty one, and these two places let the linker come to its end, so that its map names it. build.sh
	# then stops the build: in the game both have to be empty, for other parts have variables at these addresses
	"EMPTYCHIP": "start = $3510, size = $0010, type = rw, file = \"\"",
	"EMPTYCART": "start = $413000, size = $1000, type = rw, file = \"\"",
}
# The last 16 bytes of each megabyte are its mark (src/platform/header.s)
change("\tLANGUAGE2: start = $CE0000, size = $1FFF0, fill = yes, file = %O;\n", "\tTYPESROM: start = $CE0000, size = $10000, fill = yes, file = %O;\n\tPOOLROM: start = $CF0000, size = $FFF0, fill = yes, file = %O;\n")
text, found = re.subn(r"\tROOMS: +start = \$F50000, size = \$AFFF0, fill = yes, file = %O;\n",
	"\tROOMS: start = $F50000, size = $90000, fill = yes, file = %O;\n\tTYPESLAST: start = $FE0000, size = $10000, fill = yes, file = %O;\n\tROOMSLAST: start = $FF0000, size = $FFF0, fill = yes, file = %O;\n", text)
if found != 1:
	sys.exit(f"{path}: the rooms' area behind bank $F4 has another form")
change("\tLANGUAGE2: load = LANGUAGE2, type = ro, optional = yes;\n", "")
change("MEMORY {\n", "MEMORY {\n" + "".join(f"\t{name}: {what};\n" for name, what in memory.items()))
# The packer names the banks behind the sprites PICTURES4 to PICTURESF. The drawing's eight segments PICTURES0 to PICTURES7 go into the first
# eight of them, the loader's lists into the next one; the pictures of the small things into the rooms' last bank.
text, found = re.subn(r"\tPICTURES[4-9A-F]: +load = PICTURES[4-9A-F], type = ro, optional = yes;\n", "", text)
if found != 12:
	sys.exit(f"{path}: {found} segments PICTURES4 to PICTURESF, not 12")
segments = {
	"ENGINE": "CODE2, type = ro, align = 2",		# engine, Quote, the main program's frame: all call each other with jsr
	"ENGINE_DATA": "ENGLISH, type = ro",			# read with long addresses; the walls tile by tile, which want one bank. Behind the texts
	"WALK": "CODE7, type = ro, align = 2",			# the engine's second walk (src/engine/walk.inc): everything goes in and out of it with jsl. Not beside the interface (CODE6): the two do not fit in one bank
	"KINDS": "CODE4, type = ro",				# begins a bank: the DMA takes the address from the type
	"NEAR_DATA": "BANK00, type = ro",			# read with DB = 0
	"QUOTE": "CODE5, type = ro, align = 2",			# Quote's code: the engine's bank does not hold him and the weapons too (banks.s)
	"BOSSES": "CODE1, type = ro, align = 2",		# the bosses' code (boss_bank.py)
	"BOSSDRAW": "CODE1, type = ro, align = 2",		# ... and their drawing (body.s, picture.s, draw.s of src/bosses): only these three call each other near, and the bank of the sprites is full
	# The sprites: their code with the line manager in one bank
	"DRAWCODE": "ROOMS4, type = ro, align = 2",
	"SPRITECODE": "ROOMS4, type = ro, align = 2",
	"DRAWROOMS": "CODE3, type = ro",
	"SMALLPICTURES": "ROOMSLAST, type = ro, align = 2",
	"SPRITELOADS": "PICTURESC, type = ro",
	"TURNLOADS": "CODE3, type = ro",			# what turns.s has to know of the rooms
	"WEAPONSLOT": "CODE1, type = ro, align = 2",		# which weapons' pictures are there (src/sprites/weapon.s)
	"SPRITETABLES0": "SOUNDD, type = ro",
	"SPRITETABLES1": "SOUNDE, type = ro",
	"BOSSDATA": "CODE4, type = ro",				# what the bosses' parts look like (src/bosses/make_looks.py)
	"POOLREST": "POOLROM, type = ro",			# the small things' drawing and pictures (src/pools): one bank, the second part from $8000 on
	"POOLFLY": "POOLROM, type = ro, start = $CF8000",
	"ROOMDP": "ROOMDP, type = bss",
	"EMPTYCHIP": "EMPTYCHIP, type = bss, optional = yes",
	"EMPTYCART": "EMPTYCART, type = bss, optional = yes",
	# The interface: its pictures behind the drawing's in megabyte 1 (the last of them in a bank of the drawing's that is half empty), the credits' in the sound's megabyte behind the Original set (8 banks)
	"PACKED": "CODE0, type = ro",				# the screens' packed pictures with what copies them out (src/ui/unpack.s), in one bank: $C0, which is free because the code lies in megabyte 7
	"UIPICS0": "PICTURESD, type = ro", "UIPICS1": "PICTURESE, type = ro", "UIPICS2": "PICTURESF, type = ro", "UIPICS3": "PICTURESB, type = ro",
	"CREDITS0": "SOUND8, type = ro", "CREDITS1": "SOUND9, type = ro", "CREDITS2": "SOUNDA, type = ro", "CREDITS3": "SOUNDB, type = ro",
	"CREDITS4": "SOUNDC, type = ro",
	# The colour part's tables want a bank that shows ROM from $8000 on and on-chip RAM at $3000: bank $01
	"COLOURDATA": "BANK01, type = ro",
}
# ... and what only its uploads read, in banks of 32 KB: the last ones of megabyte 3, LIGHT0 in the last of all
segments |= {f"LIGHT{n}": f"SMALL{0xBF - n:X}, type = ro, optional = yes" for n in range(12)}
# The table of the types' routines is the first thing in the engine's bank and in every bank of types: at the same place in all of them
first = {"ACTS": "CODE2, type = ro"}
for n in range(TYPE_BANKS):
	first[f"ACTS{n + 1}"] = f"{BANKS_OF_TYPES[n]}, type = ro"
	segments[f"TYPES{n + 1}"] = f"{BANKS_OF_TYPES[n]}, type = ro, align = 2"
change("SEGMENTS {\n", "SEGMENTS {\n" + "".join(f"\t{name}: load = {what};\n" for name, what in first.items()))
segments |= {f"PICTURES{n}": f"PICTURES{4 + n:X}, type = ro, align = 2, optional = yes" for n in range(8)}
# Pieces of 32 KB, which only the DMA reads: those tiles, and the bodies of the bosses on layer 2
segments |= {f"SPRITETILES{n}": f"SMALL{bank:X}, type = ro, optional = yes" for n, (bank, _) in enumerate(TILE_PLACES)}
segments["SPRITECUTS"] = "SMALL2B, type = ro"		# the SA-1 reads it: which tiles of a picture that is shown in part are where (src/sprites/cuts.py)
segments |= {f"BOSSART{n}": f"SMALL{0x30 + n if n < 7 else 0x33 + n:X}, type = ro, optional = yes" for n in range(9)}		# $30 to $36, $3A, $3B: $37 is the sound's, $38 and $39 are CUTS
segments |= {f"CUTS{n}": f"SMALL{0x38 + n:X}, type = ro, optional = yes" for n in range(2)}		# the SA-1 reads them: where windows cut decoration away behind a boss (src/bosses/make_looks.py, cut_tables)
change("\tLINECODE: load = CODE1, type = ro, align = 2;\n", "\tLINECODE: load = ROOMS4, type = ro, align = 2;\n")
there = text[text.index("SEGMENTS"):]
end = text.rindex("}")
text = text[:end] + "".join(f"\t{name}: load = {what};\n" for name, what in segments.items() if f"\t{name}:" not in there) + text[end:]
path.write_text(text)
