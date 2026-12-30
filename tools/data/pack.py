#!/usr/bin/env python3
# Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
"""Lays the rooms into the cartridge: ART's pictures, colours and blocks, the maps for the walls, the pictures behind the rooms.

Usage: pack.py --out FOLDER [--art build/room/art] [--data build/room/data] [--back build/colours/data] [--price 3] [--prices FILE] [--sent FOLDER:208000,218000,...]
       pack.py --config src/platform/platform.cfg FILE		the linker's map with the areas below in it

FOLDER gets
	room_data.inc	where everything is and how a room's record looks, for src/room
	room_data.s	the areas as segments
	back_data.s	the records of src/backgrounds, with its pictures where this program has put them
	sizes.txt	bytes for each part, and how full each area is

It stops when something outgrows its area. All of it comes from the original game: FOLDER lies below build/, which Git leaves out."""
import argparse
import hashlib
import json
import os
import re
import sys
from collections import OrderedDict
from pathlib import Path

import numpy as np

HERE = Path(__file__).resolve().parent
ROOT = HERE.parents[1]
sys.dont_write_bytecode = True
sys.path[:0] = [str(HERE), str(ROOT / "src/bosses")]
import formats as F
import pieces
import walls
from layout import BANK_SIZE
from under_rooms import under_rooms

ROOMS = 95
CELL = 128			# bytes of a cell of 16x16 pixels: 64 of its upper half, 64 of its lower half
ROW = 8				# cells beside each other in video memory
MAX_BLOCKS = 128		# cells of layer 1's tiles
FRONT = 0x2000			# in a map entry: in front of sprites
MAP_SPACE = 18944		# WALL_MAP, NEAR_MAP: MAP_SPACE of src/engine/memory.inc
PACKET = 32000			# bytes a dark packet may carry (BLANKED_BYTES), and what each job in it costs
JOB_COST = 88
MAP_REDRAW = 2048		# the map that the camera sends with them
COLOURS = 192 + 256		# the room's own, for the level and the sprites
SPARE = 6 * JOB_COST + 512	# for jobs of others in that frame: the colours' part
FIRST_FRAME = 153000		# cycles that room_step may take in its first frame. What is left of them goes to the maps for the walls
FIRST_CYCLES = 45000		# all but the pieces and the block numbers
FIRST_BYTE = 2.5		# cycles for a byte there: 2 while the main CPU waits in work RAM, and some for HDMA's looks at the cartridge's RAM. With the main CPU in WAI it would be 4
CELLS_AT, KINDS_AT, PICTURES_AT, WALLS_AT, NEAR_AT = 0x404000, 0x40F700, 0x40F900, 0x414C00, 0x419800		# load.s compares them with its own
BLOCKS_AT = 0x410000		# MAP_BLOCKS; froom_load has filled it before the lists come
FIRST_BANK = 0xC0		# where ROM bank 0 is seen
SEEN = 64			# ROM banks that are seen at once
PLAY_CELLS = 24			# the first three rows of sprite memory belong to Quote, his weapon and the display

# What goes where: area -> first ROM bank (64 KB each), banks, segment. Whoever needs more changes it here, and the build says
# whether it still fits.
AREAS = OrderedDict([
	("data", (0x08, 4, "DATA")),
	("english", (0x0C, 2, "ENGLISH")),
	("sprites", (0x10, 4, "SPRITES")),
	("rooms", (0x35, 11, "ROOMS")),
])

RECORD = [			# one for each room, 32 bytes. Addresses: offset, then the number of the ROM bank
	("width", 2), ("height", 2),
	("blocks", 3),		# block numbers, a byte each, row by row
	("kinds", 3),		# 256 attributes
	("colours", 3),		# background palettes 2 to 7
	("sprite_colours", 3),	# 8 palettes
	("first_list", 3),	# pieces of the first frame: cells, attributes, map entries of the blocks
	("walls_list", 3),	# ... of the second: WALL_MAP and NEAR_MAP
	("level", 2),		# cells of layer 1: always whole rows
	("sprites", 2),		# ... of the sprites, behind them
	("first", 2),		# first cell of the sprites in video memory
	("early", 2),		# 1: the first frame's packet has room for the picture behind the room too
	("_", 2),
]
RECORD_BYTES = sum(n for _, n in RECORD)
assert RECORD_BYTES == 32
OFFSETS = {name: sum(n for _, n in RECORD[:i]) for i, (name, _) in enumerate(RECORD) if name != "_"}


class Full(SystemExit):
	pass


class Area:
	"""64 KB banks of the ROM that belong to one part. No piece crosses a border, because a 16-bit index and the DMA cannot."""

	def __init__(self, name):
		self.name = name
		self.first, self.most, self.segment = AREAS[name]
		self.banks, self.known, self.parts = [], {}, OrderedDict()

	def place(self, part, data, align=2):
		"""(ROM bank, offset). The same bytes are stored once."""
		data = bytes(data)
		assert 0 < len(data) <= BANK_SIZE, part
		if (data, align) in self.known:
			return self.known[data, align]
		for i in range(self.most):
			if i == len(self.banks):
				self.banks.append(bytearray())
			bank = self.banks[i]
			start = -(-len(bank) // align) * align
			if start + len(data) <= BANK_SIZE:
				bank += bytes(start - len(bank)) + data
				self.parts[part] = self.parts.get(part, 0) + len(data)
				self.known[data, align] = self.first + i, start
				return self.first + i, start
		raise Full(f"{part}: {len(data)} bytes more do not fit into the area \"{self.name}\" of {self.most} banks (tools/data/pack.py, AREAS)")

	def used(self):
		return sum(map(len, self.banks))

	def write(self, out):
		data = b"".join(bytes(b) + bytes(BANK_SIZE - len(b)) for b in self.banks[:-1]) + bytes(self.banks[-1] if self.banks else b"")
		(out / f"{self.name}.bin").write_bytes(data)
		return f'.segment "{self.segment}"\n\t.incbin "{self.name}.bin"\n'


def place_in(areas, part, data):
	"""In the first area that has room for it."""
	for area in areas[:-1]:
		try:
			return area.place(part, data)
		except Full:
			pass
	return areas[-1].place(part, data)


def far(place):
	bank, offset = place
	assert bank < SEEN, NOT_SEEN
	return offset.to_bytes(2, "little") + bytes([bank])


def address(place):
	"""Where the processors see it. Lists of pieces have this in them; everything else keeps the bank's number."""
	assert place[0] < SEEN, NOT_SEEN
	return (FIRST_BANK + place[0]) << 16 | place[1]


NOT_SEEN = "this megabyte is not seen all the time: rom_bank and run_pieces in src/room/load.s have to switch first"


def loaders_tiles(text):
	"""[(bytes, place in the ROM)] of the tiles that the sprites' loader sends: FOLDER:ADDRESS,ADDRESS,... for its tiles_0.bin, tiles_1.bin, ..."""
	folder, _, places = text.rpartition(":")
	files = sorted(Path(folder).glob("tiles_*.bin"), key=lambda file: int(file.stem[6:]))
	places = [int(at, 16) for at in places.split(",")]
	if not files or len(files) > len(places):
		raise SystemExit(f"{folder}: {len(files)} files of tiles, and places for {len(places)}")
	return [(file.read_bytes(), ((at >> 16) - FIRST_BANK, at & 0xFFFF)) for file, at in zip(files, places)]


def settle(pool, area, part, others=()):
	"""Puts a pool into its area. others: where the banks lie that it only shares. Returns the function that turns its pieces into (place in the ROM, bytes)."""
	data = pool.data()
	banks = [*others] + [area.place(part, data[i:i + BANK_SIZE]) for i in range(0, len(data), BANK_SIZE)]
	assert len(others) == pool.others
	return lambda found: [((banks[at // BANK_SIZE][0], banks[at // BANK_SIZE][1] + at % BANK_SIZE), n) for at, n in found]


def list_of(*images):
	"""The bytes of a list: images = (destination, [(place, bytes)])."""
	out = b""
	for to, found in images:
		for place, n in found:
			at = address(place)
			assert at % 2 == 0, f"a piece at ${at:06X}: the SA-1's DMA out of the ROM needs an even address"
			out += n.to_bytes(2, "little") + at.to_bytes(3, "little") + to.to_bytes(3, "little")
			to += n
	return out + bytes(2)


def cycles(pieces_list):
	"""What run_pieces needs for it."""
	pieces_list = np.frombuffer(pieces_list[:-2], np.uint8).reshape(-1, pieces.PIECE_BYTES)
	return len(pieces_list) * pieces.PIECE_CYCLES + FIRST_BYTE * int(pieces_list[:, 0].sum() + 256 * pieces_list[:, 1].astype(int).sum())


def divided(found, left):
	"""The maps for the walls as two lists: so much of them as the first frame has cycles left, and the rest."""
	parts = [], []
	for to, name in ((WALLS_AT, "walls"), (NEAR_AT, "near")):
		for (bank, at), n in found[name]:
			now = 0 if parts[1] else max(0, min(n, int((left - pieces.PIECE_CYCLES) / FIRST_BYTE)))
			now -= now % 2 if now < n else 0		# the rest has to begin at an even address too
			if n - now < 32 or now < 32:		# too little to be a piece of its own
				now = n if now == n else 0
			left -= pieces.PIECE_CYCLES + FIRST_BYTE * now if now else 0
			for part, a, b in ((0, 0, now), (1, now, n)):
				if b > a:
					parts[part].append((to + a, [((bank, at + a), b - a)]))
			to += n
	return [list_of(*part) for part in parts]


def made_of(plans, there):
	"""A mark of all that the prices of the rooms hang on: what each room is put together from, and what the sprites' loader has already"""
	mark = hashlib.sha1()
	for data in [plan[name] for plan in plans for name in ("level", "sprites", "walls", "near", "entries")] + [data for data, _ in there]:
		mark.update(len(data).to_bytes(4, "little") + data)
	return mark.hexdigest()[:16]


def room_prices(options, mark):
	"""([price of each room], {room: cycles that its second list may take}). In the file, what is worth a byte of the cartridge is higher in a room whose first dark picture has time left"""
	if not getattr(options, "prices", None):
		return [options.price] * ROOMS, {}
	kept = json.loads(Path(options.prices).read_text())
	if kept.get("of") != mark and getattr(options, "prices_or_one", False):
		print(f"{options.prices} was made for other rooms: this cartridge has one price for all, about 24 KB more", file=sys.stderr)
		return [options.price] * ROOMS, {}
	if kept.get("of") != mark:
		raise SystemExit(f"{options.prices}: these prices were made for other rooms or other tiles of sprites ({kept.get('of')}, and here it is {mark}): a door could take a picture longer")
	return [kept["rooms"].get(str(n), kept["price"]) for n in range(ROOMS)], dict(enumerate(kept["second"]))


def picture_jobs(folder):
	"""{room: [bytes]}: what back_room sends for each room."""
	jobs, name = {}, None
	for line in (Path(folder) / "back_data.s").read_text().splitlines():
		if found := re.match(r"jobs_(\d+):", line):
			name = int(found[1])
			jobs[name] = []
		elif re.match(r"\w+:", line):
			name = None
		elif name is not None and (found := re.match(r"\t\.word \$\w+, (\d+)$", line)):
			jobs[name].append(int(found[1]))
	if not all(jobs.get(n) for n in jobs):
		raise SystemExit(f"{folder}/back_data.s: a room's jobs are written in another way")
	return jobs


def in_rows(cells):
	"""Cells as video memory wants them: 8 upper halves, then their 8 lower ones."""
	half = CELL // 2
	return b"".join(b"".join(c[a:a + half] for c in cells[i:i + ROW]) for i in range(0, len(cells), ROW) for a in (0, half))


# ---------------------------------------------------------------- what ART has written for a room

class Art:
	def __init__(self, folder):
		self.folder = Path(folder)

	def read(self, room, name):
		if not hasattr(self, "rooms"):
			self.rooms = {int(p.name.split("_")[0]): p for p in (self.folder / "rooms").iterdir()}
			if sorted(self.rooms) != list(range(ROOMS)):
				raise SystemExit(f"{self.folder}: not all {ROOMS} rooms are there (tools/art/build.py)")
		file = self.rooms[room] / name
		return file.read_bytes() if file.exists() else None


def cells_of(chars):
	"""Tiles as they lie in video memory, 16 in a line -> cells."""
	chars = chars + bytes(-len(chars) % (ROW * CELL))
	half = CELL // 2
	out = []
	for at in range(0, len(chars), ROW * CELL):
		upper, lower = chars[at:at + ROW * half], chars[at + ROW * half:at + ROW * CELL]
		out += [upper[i:i + half] + lower[i:i + half] for i in range(0, ROW * half, half)]
	return out


def whole_rows(count):
	return -(-count // ROW) * ROW


def cell_of_tile(tile):
	return tile // 32 * ROW + tile % 32 // 2


def composed(blocks, numbers, remap, entries, kinds):
	"""A room whose blocks have the picture behind them drawn in: there one block number of the original has several pictures. The map
	in RAM keeps the original's numbers wherever it can, and each further picture gets a number that the room does not use, with the
	same attribute. Returns (block numbers, attributes, {number: map entry})."""
	used = set(np.flatnonzero(remap != 255).tolist()) | set(np.unique(blocks).tolist())
	free = [n for n in range(256) if n not in used]
	own = {(n, int(remap[n])): n for n in used if remap[n] != 255}
	taken = {n for n, _ in own}
	blocks, kinds = blocks.copy(), kinds.copy()
	for y, x in np.ndindex(*blocks.shape):
		key = int(blocks[y, x]), int(numbers[y, x])
		if key not in own:
			if key[0] not in taken:		# ART gives the plain block no picture: the first one has the number
				taken.add(key[0])
				own[key] = key[0]
			else:
				if not free:
					raise SystemExit("more than 256 different blocks in a composed room")
				own[key] = free.pop(0)
				kinds[own[key]] = kinds[key[0]]
		blocks[y, x] = own[key]
	return blocks, kinds, {n: int(entries[picture]) for (_, picture), n in own.items()}


def data_blocks(data, stage):
	"""The original's block numbers"""
	bank, at = stage["map"] >> 16, stage["map"] & 0xFFFF
	w, h = stage["width"], stage["height"]
	return np.frombuffer(data[bank][at + 4:at + 4 + w * h], np.uint8).reshape(h, w)


def room_blocks(art, data, room, stage):
	"""(block numbers, attributes, {number: map entry}, where the original's map is in the data or None)"""
	w, h = stage["width"], stage["height"]
	blocks = data_blocks(data, stage)
	table = data["tilesets"] + 256 * stage["tileset"]
	kinds = np.frombuffer(data[table >> 16][table & 0xFFFF:][:256], np.uint8)
	remap = np.frombuffer(art.read(room, "remap.bin"), np.uint8)
	entries = np.frombuffer(art.read(room, "entry.bin"), "<u2")
	raw = art.read(room, "map.bin")
	if room == 0:				# nobody sees its blocks: ART has one empty picture for all of them
		return blocks, kinds, {n: int(entries[0]) for n in np.unique(blocks).tolist()}, (address_to_rom(stage["map"] + 4), address_to_rom(table))
	assert np.frombuffer(raw[:4], "<u2").tolist() == [w, h], room
	numbers = np.frombuffer(raw[4:], np.uint8).reshape(h, w).copy()
	special = art.read(room, "picture_blocks.bin")
	for x, y, n in np.frombuffer(special or b"", np.uint8).reshape(-1, 3).tolist():
		numbers[y, x] = n
	if (remap[blocks] == numbers).all():
		pictures = {n: int(entries[p]) for n, p in enumerate(remap.tolist()) if p != 255}
		return blocks, kinds, pictures, (address_to_rom(stage["map"] + 4), address_to_rom(table))
	blocks, kinds, pictures = composed(blocks, numbers, remap, entries, kinds)
	return blocks, kinds, pictures, None


def lit_blocks(lit, n, blocks, kinds, pictures, level, pal):
	"""The copies of blocks in the light of a lamp (src/colour/lit.py): block numbers that the room does not use, with the attribute of the block that each was copied from, their
	pictures behind the level's, and their palettes. blocks, kinds, pictures: as room_blocks gives them. Returns the same with the copies, the cells, the palettes, and what has to be
	written over the original's map and attributes: [(address, bytes)]."""
	used, first = set(np.unique(blocks).tolist()) | set(pictures), max(cell_of_tile(e & 0x3FF) for e in pictures.values()) + 1
	was = blocks, kinds
	blocks, kinds, pictures, pal = blocks.copy(), kinds.copy(), dict(pictures), pal.copy()
	level = level[:first] + [bytes.fromhex(one) for one in lit["pictures"]]
	for new, (old, picture, palette) in lit["numbers"].items():
		new, cell = int(new), first + picture
		if new in used:
			raise SystemExit(f"room {n}: block {new} is in use and can't be a copy of {old}")
		kinds[new] = kinds[old]
		pictures[new] = cell // ROW * 32 + cell % ROW * 2 | palette << 10 | pictures.get(old, 0) & FRONT		# (nothing is drawn for the empty block)
	if any(pictures[n] != word for n, word in lit["words"]):
		raise SystemExit(f"room {n}: the light above the lava lies elsewhere than src/colour/lava.py says")
	for x, y, new in lit["places"]:
		if blocks[y, x] != lit["numbers"][str(new)][0]:
			raise SystemExit(f"room {n}: at {x},{y} is block {blocks[y, x]}, not the one that lit.json has a copy of. Build the colours again")
		blocks[y, x] = new
	colours = np.array(lit["colours"], "<u2").reshape(-1, 16)
	if pal[lit["first"]:lit["first"] + len(colours)].any():
		raise SystemExit(f"room {n}: the palettes of the lit blocks are in use")
	pal[lit["first"]:lit["first"] + len(colours)] = colours
	over, w = [], blocks.shape[1]
	for to, new, old in (KINDS_AT, kinds, was[1]), (BLOCKS_AT, blocks.ravel(), was[0].ravel()):
		at = np.flatnonzero(new != old).tolist() if to == BLOCKS_AT else sorted(map(int, lit["numbers"]))
		for run in np.split(at, np.flatnonzero(np.diff(at) > pieces.PIECE_BYTES) + 1):		# places near each other come as one piece
			over.append((to + int(run[0]), new[run[0]:run[-1] + 1].tobytes()))
	return blocks, kinds, pictures, level, pal, over


def address_to_rom(at):
	return (at >> 16) - FIRST_BANK, at & 0xFFFF


# ---------------------------------------------------------------- the pictures behind the rooms, from src/backgrounds

def backgrounds(folder, *areas):
	"""Its back_data.s with the pictures in the first of our areas that has room: their segments go, and their names become addresses."""
	text = (Path(folder) / "back_data.s").read_text()
	names, keep, inside = OrderedDict(), [], False
	for line in text.splitlines():
		if line.startswith(".segment"):
			inside = "PICTURES" in line
			if inside:
				continue
		found = re.match(r'(\w+):\s*\.incbin "(.+)"', line)
		if inside and found:
			names[found[1]] = found[2]
		elif found := re.match(r"\.import (\w+) : far", line):		# pictures of moving water, which src/backgrounds has as files of their own
			names[found[1]] = found[1] + ".bin"
		elif not inside:
			keep.append(line)
	if not names:
		raise SystemExit(f"{folder}/back_data.s: no pictures in it")
	under = {int(n) for n, mode in re.findall(r"^back_(\d+):.*\n\t\.byte \$(\w+)", text, re.M) if int(mode, 16) & 0x20}		# large tiles on layer 2
	if under != under_rooms():
		raise SystemExit(f"{folder}/back_data.s has the rooms {sorted(under)} on layer 2, but src/bosses/looks.txt puts bosses under the rooms {sorted(under_rooms())}")
	head = []
	for name, file in names.items():
		head.append(f"{name}\t= ${address(place_in(areas, 'pictures behind the rooms', (Path(folder) / file).read_bytes())):06X}")
	return "\n".join(["; Made by tools/data/pack.py from the file of the same name of src/backgrounds/convert.py. Not for Git."] + head + keep) + "\n"


# ---------------------------------------------------------------- everything

def pack(options):
	out, art = Path(options.out), Art(options.art)
	out.mkdir(parents=True, exist_ok=True)
	areas = {name: Area(name) for name in AREAS}
	data = {}
	for name in ("data", "english"):
		first, most, _ = AREAS[name]
		files = [Path(options.data) / f"bank_{FIRST_BANK + first + i:02x}.bin" for i in range(most)]
		areas[name].banks = [bytearray(f.read_bytes()) for f in files if f.exists()]
		areas[name].parts["tables, scripts, maps, objects" if name == "data" else "texts and credits"] = areas[name].used()
		data.update({FIRST_BANK + first + i: bytes(b) for i, b in enumerate(areas[name].banks)})
	more = FIRST_BANK + AREAS["data"][0] + sum(AREAS[n][1] for n in ("data", "english"))
	if (Path(options.data) / f"bank_{more:02x}.bin").exists():
		raise Full(f"{options.data}: more banks than the plan has")
	header = F.unpack(F.HEADER, data[0xC8])
	if header["magic"] != tuple(F.MAGIC):
		raise SystemExit(f"{options.data} holds no data of convert_data.py")
	data["tilesets"] = header["tilesets"]
	size = F.record_size(F.STAGE)
	stages = [F.unpack(F.STAGE, data[header["stages"] >> 16][(header["stages"] & 0xFFFF) + size * n:]) for n in range(ROOMS)]

	rooms, sprites = areas["rooms"], areas["sprites"]
	plans, empty = [], bytes(CELL)
	file = Path(options.back or "") / "lit.json"
	lit = json.loads(file.read_text()) if options.back and file.exists() else {}
	for n in range(ROOMS):
		blocks, kinds, pictures, where = room_blocks(art, data, n, stages[n])
		level, chars = cells_of(art.read(n, "bg1.chr")), cells_of(art.read(n, "obj.chr") or b"")
		pal, over = np.frombuffer(art.read(n, "bg.pal"), "<u2").reshape(8, 16), []
		if str(n) in lit:
			blocks, kinds, pictures, level, pal, over = lit_blocks(lit[str(n)], n, blocks, kinds, pictures, level, pal)
		count = whole_rows(max(cell_of_tile(e & 0x3FF) for e in pictures.values()) + 1)
		level = level[:count] + [empty] * (count - len(level))
		first = PLAY_CELLS if all(c == empty for c in chars[:PLAY_CELLS]) else 0
		last = max([i + 1 for i, c in enumerate(chars) if c != empty] or [0])
		chars = chars[first:whole_rows(last)]
		h, w = blocks.shape
		if (w + walls.RIM) * (h + 2 * walls.RIM) + 1 > MAP_SPACE or w * h > MAP_SPACE:
			raise Full(f"room {n}: its maps are larger than their {MAP_SPACE} bytes")
		if len(level) > MAX_BLOCKS or first + len(chars) > MAX_BLOCKS:
			raise Full(f"room {n}: more than {MAX_BLOCKS} cells")
		sent = (len(level) + len(chars)) * CELL + COLOURS + MAP_REDRAW + 5 * JOB_COST
		if sent > PACKET:
			raise Full(f"room {n}: its cells do not fit into one dark packet")
		entries = np.zeros(256, "<u2")
		entries[list(pictures)] = list(pictures.values())
		wall = walls.wall_map(blocks, kinds)
		plans.append(dict(pal=pal, over=over, blocks=blocks, kinds=kinds, where=where, level=in_rows(level), sprites=in_rows(chars), first=first, sent=sent, entries=entries.tobytes(),
			walls=wall.tobytes(), near=walls.near_map(wall).tobytes()))

	# Images that come together out of pieces. The largest first: what they store helps the others
	found = [{} for _ in plans]
	stores = [(("level",), pieces.Pool(32, 1, options.price, 256), rooms, 1024), (("sprites",), pieces.Pool(32, 1, options.price, 256), sprites, 1024),
		(("walls", "near", "entries"), pieces.Pool(1, 6, options.price, 4096), rooms, 1024)]
	there = loaders_tiles(options.sent) if options.sent else []		# what comes and goes in one room is always there in another: its tiles are in the cartridge already
	mark = made_of(plans, there)
	prices, most = room_prices(options, mark)
	for data_of, _ in there:
		stores[1][1].share(data_of)
	for names, pool, area, longest in stores:
		pool.add_runs([plan[name] for name in names for plan in plans], longest)
		for n in sorted(range(ROOMS), key=lambda n: -sum(len(plans[n][name]) for name in names)):
			pool.price = prices[n]
			for name in names:
				found[n][name] = pool.pieces(plans[n][name])
		part = {"level": "cells of the level", "sprites": "cells of the sprites", "walls": "maps for the walls"}[names[0]]
		place = settle(pool, area, part, [at for _, at in there] if pool.others else ())
		for of_room in found:
			for name in names:
				of_room[name] = place(of_room[name])

	records, until = [], None
	behind = picture_jobs(options.back) if options.back else {}
	for n, plan in enumerate(plans):
		h, w = plan["blocks"].shape
		if plan["where"]:
			blocks_at, kinds_at = plan["where"]
		else:
			blocks_at = rooms.place("maps with the picture drawn in", plan["blocks"].tobytes())
			kinds_at = rooms.place("maps with the picture drawn in", plan["kinds"].tobytes())
		if gone := art.read(n, "until.bin"):		# things in the blocks that go with a flag: a second map without them, for which every block has its number already
			assert until is None and not plan["where"], "one room, which has a map of its own"
			other = plan["blocks"].copy()
			for x, y in np.frombuffer(gone[2:], np.uint8).reshape(-1, 2).tolist():
				other[y, x] = data_blocks(data, stages[n])[y, x]
			until = n, int.from_bytes(gone[:2], "little"), rooms.place("maps with the picture drawn in", other.tobytes())
		pal = plan["pal"]
		if pal[:2].any():
			raise SystemExit(f"{options.art}, room {n}: colours in background palettes 0 or 1, which belong to the text layer. "
				"Its files are out of date: run tools/art/build.py")
		colours = place_in((sprites, rooms), "colours of the rooms", pal[2:].tobytes())
		sprite_colours = place_in((sprites, rooms), "colours of the rooms", art.read(n, "obj.pal"))
		cells_at = CELLS_AT + 256 * CELL - len(plan["level"]) - len(plan["sprites"])		# at the end of the objects' records: the loader makes objects in front of them meanwhile
		assert cells_at > CELLS_AT, f"room {n}: record 0 has to stay free"
		over = [(to, [(rooms.place("numbers of lit blocks", data), len(data))]) for to, data in plan["over"]]
		first = list_of((KINDS_AT, [(kinds_at, 256)]), *over, (PICTURES_AT, found[n]["entries"]), (cells_at, found[n]["level"]), (cells_at + len(plan["level"]), found[n]["sprites"]))
		early = n in behind and plan["sent"] + sum(behind[n]) + len(behind[n]) * JOB_COST + SPARE <= PACKET
		walls_first, walls_second = divided(found[n], FIRST_FRAME - FIRST_CYCLES - FIRST_BYTE * h * w - cycles(first))
		first, second = first[:-2] + walls_first, walls_second
		took = [round(cycles(one)) for one in (first, second)]
		if took[1] > most.get(n, 1 << 30):
			raise SystemExit(f"{options.prices}: room {n} would have {took[1]} cycles of pieces behind the first dark picture, and with one price for all it had {most[n]}: its door could take a picture longer. "
				"The prices were made for other rooms than these")
		level, chars = len(plan["level"]) // CELL, len(plan["sprites"]) // CELL
		values = dict(width=w, height=h, blocks=far(blocks_at), kinds=far(kinds_at), colours=far(colours), sprite_colours=far(sprite_colours),
			first_list=far(place_in((sprites, rooms), "lists of the first frame", first)), walls_list=far(place_in((sprites, rooms), "lists for the walls", second)),
			level=level, sprites=chars, first=plan["first"], early=int(early))
		records.append(b"".join(bytes(k) if name == "_" else values[name] if isinstance(values[name], bytes) else values[name].to_bytes(k, "little") for name, k in RECORD))
	tables_at = rooms.place("records of the rooms", b"".join(records))
	empty_at = rooms.place("records of the rooms", bytes(256))
	back = backgrounds(options.back, areas["data"], rooms) if options.back else None		# what the data leave of their last bank, then the rooms: these are full in the game

	inc = ["; Made by tools/data/pack.py from the original game.",
		f"ROOM_COUNT\t\t= {ROOMS}", f"ROOM_TABLES\t\t= ${address(tables_at):06X}\t; records of the rooms",
		f"ROOM_EMPTY\t\t= ${address(empty_at):06X}\t; 256 zeros", f"ROOM_RECORD_BYTES\t= {RECORD_BYTES}"]
	number, flag, at = until or (0xFFFF, 0, 0)
	inc += [f"ROOM_UNTIL\t\t= {number}\t; this room has another map when the flag is set", f"ROOM_UNTIL_FLAG\t\t= {flag}", f"ROOM_UNTIL_BLOCKS\t= ${address(at) if until else 0:06X}"]
	inc += [f"PIECES_{name}".ljust(23) + f"= ${at:06X}" for name, at in dict(BLOCKS=BLOCKS_AT, CELLS=CELLS_AT, KINDS=KINDS_AT, PICTURES=PICTURES_AT, WALLS=WALLS_AT, NEAR=NEAR_AT).items()]
	inc += [f"ROOM_{name.upper()}".ljust(23) + f"= {at}" for name, at in OFFSETS.items()]
	(out / "room_data.inc").write_text("\n".join(inc) + "\n")
	(out / "room_data.s").write_text("; Made by tools/data/pack.py. The areas are those of its list AREAS.\n" + "".join(areas[n].write(out) for n in AREAS))
	if back:
		(out / "back_data.s").write_text(back)
	(out / "made_of.txt").write_text(mark + "\n")		# the file of prices carries the same mark
	sizes = ["area          banks          of     bytes    free  part"]
	for name, area in areas.items():
		first, most, _ = AREAS[name]
		sizes.append(f"{name:12}  ${FIRST_BANK + first:02X}-${FIRST_BANK + first + most - 1:02X}  {most * BANK_SIZE:9,}  {area.used():8,}  {100 - 100 * area.used() / most / BANK_SIZE:4.0f} %")
		sizes += [f"{'':36}{n:8,}          {part}" for part, n in area.parts.items()]
	total = sum(a.used() for a in areas.values())
	sizes.append(f"together      {total:,} bytes")
	(out / "sizes.txt").write_text("\n".join(sizes) + "\n")
	print("\n".join(sizes))


def config(source, target):
	"""platform.cfg with the areas in it. When they stand there already, nothing changes."""
	text = Path(source).read_text()
	def change(old, new):
		nonlocal text
		if len(re.findall(old, text, re.M)) != 1:
			raise SystemExit(f"{source}: {old} is not there once")
		text = re.sub(old, lambda _: new, text, flags=re.M)
	MARK = 16		# bytes: the last ones of each megabyte are its mark (src/platform/header.s)
	def memory(area):
		first, banks, name = AREAS[area]
		return "\t%s start = $%02X0000, size = $%X, fill = yes, file = %%O;" % (f"{name}:".ljust(9), FIRST_BANK + first, banks * BANK_SIZE - (MARK if (first + banks) % 16 == 0 else 0))
	if "SPRITES:" not in text:
		first, most = AREAS["sprites"][:2]
		rest = [f"\tPICTURES{b:X}: start = ${FIRST_BANK + 0x10 + b:02X}0000, size = ${BANK_SIZE - (MARK if b == 15 else 0):X}, fill = yes, file = %O;" for b in range(first + most - 0x10, 16)]
		change(r"^\tPICTURES: start.*$", "\n".join([memory("sprites")] + rest))
		change(r"^\tPICTURES: load.*$", "\n".join(["\tSPRITES:  load = SPRITES, type = ro, optional = yes;"]
			+ [f"\tPICTURES{b:X}: load = PICTURES{b:X}, type = ro, optional = yes;" for b in range(first + most - 0x10, 16)]))
		change(r"^\tROOMS3: +start.*$", "\n".join([f"\tROOMS{i}:   start = ${0xF0 + i:X}0000, size = $10000, fill = yes, file = %O;" for i in range(3, AREAS["rooms"][0] - 0x30)] + [memory("rooms")]))
		change(r"^\tROOMS: +load.*$", "\n".join([f"\tASSETS{i}:  load = ROOMS{i}, type = ro, optional = yes;" for i in range(3, AREAS["rooms"][0] - 0x30)] + ["\tROOMS:    load = ROOMS, type = ro, optional = yes;"]))
	Path(target).write_text(text)


def main():
	p = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
	p.add_argument("--out")
	p.add_argument("--art", default=os.environ.get("ART_OUT", ROOT / "build/room/art"))
	p.add_argument("--data", default=ROOT / "build/room/data")
	p.add_argument("--back", help="folder of src/colour/convert.py, which has the files of src/backgrounds/convert.py, too; without it no pictures behind the rooms")
	p.add_argument("--price", type=float, default=3, help="cycles of loading that a byte of the cartridge is worth (pieces.py)")
	p.add_argument("--prices", help="a price for each room instead, a FILE like prices.json")
	p.add_argument("--prices-or-one", action="store_true", help="when FILE was made for other rooms: one price for all, and a line that says so, instead of a stop")
	p.add_argument("--sent", help="the sprites' loader's tiles, FOLDER:ADDRESS,ADDRESS,...: the rooms take from there what they need too")
	p.add_argument("--config", nargs=2, metavar=("SOURCE", "TARGET"))
	options = p.parse_args()
	if options.config:
		config(*options.config)
	elif options.out:
		pack(options)
	else:
		p.error("--out or --config")


if __name__ == "__main__":
	main()
