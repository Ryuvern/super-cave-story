#!/usr/bin/env python3
# Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
"""The pictures of the nine bosses for picture.s and body.s, made from looks.txt: make_looks.py OUT [--art FOLDER] [--back FOLDER]

	looks.inc	the names of the looks, for the bosses' routines: LOOK_<BOSS>_<NAME> = the number that the low byte of r_look has
	boss_looks.s	their tables: the pictures of sprites as the drawing has them (src/sprites/pictures.py, the room's own), and the bodies
	boss_art.s	maps, tiles and colours of the bodies, a segment for each boss

--art: what tools/art made (build/room/art). --back: what src/colour/convert.py made (build/colours/data). Everything written belongs under build/: it is made from the original's sheets.
It stops when a picture is not whole in the room's sprites, when colours or tiles do not fit, and when looks.txt has a line that it does not know."""
import argparse
import os
import random
import re
import struct
import sys
from collections import Counter, namedtuple
from pathlib import Path

import numpy as np

import behind

sys.dont_write_bytecode = True
HERE = Path(__file__).resolve().parent
ROOT = HERE.parents[1]
BOSSES, PARTS = 10, 20
MAP_ROWS, MAP_COLUMNS = 32, 64		# of layer 2 while a boss has it. Pictures stand in the left half, the right one is empty
L2_MAP, L2_TILES = 0x3400, 0x7000
HIGH = 0x2000				# priority of a tile
RIGHT_HALF, HAS_MATE = 0x400, 0x200	# with a free picture's first line in the map: FREE_* of drawing.inc
MIXED, LOW, ASKS = 0x8000, 0x4000, 0x2000		# BODY_MIXED, BODY_LOW, BODY_ASKS
BODY_BYTES = 16
BLOB = 32768				# a boss's bytes are cut into pieces of at most this: one of the pieces of ROM that both processors always see
ART_BANKS = 9				# segments BOSSART0 to BOSSART8 (src/join/link.py)
UP_VRAM, UP_CGRAM = 0x80, 0x00

Look = namedtuple("Look", "name kind sheet right left flash free")		# kind: picture, body. Pieces of a body: (rect, x, y, low)
Boss = namedtuple("Boss", "number name rooms looks part palettes low sprites late under row edges legs between asks")		# sprites: {name of a list: the sprite that has to have it}; late: {sprite: first state of part 0 that needs it}; row: Row or None; edges: rows of the room; between: (name of the looks, their places); asks: (body, the other one)
Row = namedtuple("Row", "sheet place palette y")
Legs = namedtuple("Legs", "name part at by")		# at: the corner of each from the body's; by: so many pixels to either side of it


# A boss's layer as `main` writes it, in this order: name in drawing.inc, words
LAYER_WORDS = [(name, int(words)) for name, words in (one.split(":") for one in """BODIES:1 JOBS:1 PART:1 ROWS:1 PLACES:1 SHARES:1 SENT:1 LINES:4 STARTS:4 RUN:3 RUN_2:3 BANK:1 FREE:1 EMPTY:2
	OUTLINES:1 CLEAR:4 SHADES:2 EDGES:1 ROW:2 OPENS:1 LEG:1 LEG_X:1 FEET:2 FEET_LINE:1""".split())]


def numbers_in(file):
	"""{name: value} of a source file: the lines NAME = number, also when it is worked out from numbers that stand above it"""
	found = {}
	for name, text in re.findall(r"^(\w+)[ \t]*=[ \t]*([^;\n]+)", Path(file).read_text(), re.M):
		text = re.sub(r"\$([0-9A-Fa-f]+)", r"0x\1", text)
		if re.fullmatch(r"[\w\s+*()|-]+", text) and all(word in found or word[0].isdigit() for word in re.findall(r"\w+", text)):
			found[name] = eval(text, {}, found)
	return found


def agree():
	"""The numbers of this program that the assembler's files have, too: it stops, and the build with it, when one is another there"""
	def same(file, **mine):
		there = numbers_in(file)
		for name, value in mine.items():
			if there.get(name) != value:
				sys.exit(f"{file}: {name} is {there.get(name)}, and the pictures' program (make_looks.py, behind.py, wall.py) has {value}")
	at, places = 0, {}
	for name, count in LAYER_WORDS:
		places[f"LAYER_{name}"], at = at, at + 2 * count
	same(HERE / "drawing.inc", **places, PARTS_ALL=PARTS, L2_MAP=L2_MAP, FREE_RIGHT=RIGHT_HALF, FREE_HAS_MATE=HAS_MATE, BODY_MIXED=MIXED, BODY_LOW=LOW, BODY_ASKS=ASKS, BODY_SENT=BODY_BYTES - 2,
		OPEN_BESIDE=OPEN_BESIDE, OPEN_ABOVE=OPEN_ABOVE, OPEN_HEIGHT=OPEN_LINES, FEET_LINES=FEET_LINES, FEET_WIDE=FEET_WIDE)
	same(HERE / "body.s", CUT_LEFT=CUT_LEFT, CUT_ROW=2 * CUT_COLUMNS, CUT_H=CUT_LINES, CUT_SOME=CUT_SOME)
	same(HERE.parent / "platform/platform.inc", UP_VRAM=UP_VRAM, UP_CGRAM=UP_CGRAM)
	same(HERE.parent / "colour/colour.inc", WALL_LEAD=behind.LEAD)
	same(HERE.parent / "ui/behind.s", MODE_ASKED=128 * (len(behind.PLACES) - 1))		# the last one. For each 8 x 8 entries of a map
	same(ROOT / "src/backgrounds/backgrounds.inc", WATER_ROW=behind.ROW, BEHIND_ROWS=behind.ROWS)


def layer_agrees(lines):
	"""The lines of one layer: does each one begin at the word whose name its comment has first?"""
	at, places, met = 0, {}, set()
	for name, count in LAYER_WORDS:
		places[name], at = at, at + count
	at = 0
	for line in lines:
		data, _, note = line.partition("\t; ")
		name = re.match(r"LAYER_(\w+)", note)[1]
		name, _ = f"{name}_2" if name in met else name, met.add(name)
		if places.get(name) != at:
			sys.exit(f"a boss's layer: LAYER_{name} is word {at}, and LAYER_WORDS has it at {places.get(name)}")
		at += data.count(",") + 1
	if at != sum(count for _, count in LAYER_WORDS):
		sys.exit(f"a boss's layer has {at} words, and LAYER_WORDS other ones")


def rect(text):
	return tuple(int(v) for v in text.split(","))


def read(path=HERE / "looks.txt"):
	bosses = []
	for number, line in enumerate(Path(path).read_text().splitlines(), 1):
		words = line.split()
		if not words or line.startswith(";"):
			continue
		bad = lambda what="": sys.exit(f"{path}:{number}: {what or 'what is this'}: {line!r}")
		word, *rest = words
		if word == "boss":
			if len(rest) != 4 or rest[2] != "room" or not 1 <= int(rest[0]) < BOSSES:
				bad()
			bosses.append(Boss(int(rest[0]), rest[1], [int(r) for r in rest[3].split(",")], [], None, [], False, {}, {}, False, None, [], None, None, None))
			continue
		if not bosses:
			bad("no boss yet")
		boss = bosses[-1]
		if word == "pictures":
			for i, one in enumerate(rest[2:]):
				ways = [rect(w) if w != "none" else None for w in one.split("|")]
				boss.looks.append(Look((rest[0], i), "picture", rest[1], ways[0], ways[-1], None, False))
		elif word == "free":
			if not set(rest) <= {l.name[0] for l in boss.looks}:
				bad("no such pictures")
			boss.looks[:] = [l._replace(free=l.free or l.name[0] in rest) for l in boss.looks]
		elif word == "sprite":
			boss.sprites.update({name: int(rest[0]) for name in rest[1:]})
		elif word == "late":
			boss.late.update({int(sprite): int(rest[0]) for sprite in rest[1:]})
		elif word == "layer":
			bosses[-1] = boss._replace(part=int(rest[1]), palettes=[int(p) for p in rest[3].split(",")], low="low" in rest[4:] or "under" in rest[4:], under="under" in rest[4:])
		elif word == "row":
			if boss.part is None or boss.row or len(rest) != 6 or rest[2] != "palette" or rest[4] != "y":
				bad()
			bosses[-1] = boss._replace(row=Row(rest[0], rect(rest[1]), int(rest[3]), int(rest[5])))
		elif word == "edges":
			if not boss.under or boss.edges:
				bad("only under the room, and once")
			boss.edges.extend(int(r) for r in rest)
		elif word == "legs":
			if boss.part is None or boss.legs or len(rest) < 6 or rest[1] != "part" or rest[-2] != "by":
				bad()
			bosses[-1] = boss._replace(legs=Legs(rest[0], int(rest[2]), [tuple(map(int, at.split(","))) for at in rest[3:-2]], int(rest[-1])))
		elif word == "between":
			if boss.part is None or boss.between or len(rest) < 2:
				bad()
			bosses[-1] = boss._replace(between=(rest[0], [tuple(map(int, at.split(","))) for at in rest[1:]]))
		elif word == "asks":
			if boss.part is None or boss.asks or len(rest) != 3:
				bad()
			bosses[-1] = boss._replace(asks=((rest[0], 0), (rest[1], int(rest[2]))))
		elif word in ("body", "bodies"):
			if boss.part is None:
				bad("no layer yet")
			count = range(1)
			if word == "bodies":
				first, last = rest[2].split("..")
				count = range(int(first), int(last) + 1, int(rest[3]))
				del rest[2:4]
			for i, n in enumerate(count):
				def pieces(words):
					out = []
					for w in words:
						low = w.startswith("-")
						place, at = w.lstrip("-").split("@")
						x, y = (eval(v, {"__builtins__": {}}, {"n": n}) if re.fullmatch(r"[-+n\d]+", v) else bad() for v in at.split(","))
						out.append((rect(place), x, y, low or boss.low))
					return out
				normal, _, flash = " ".join(rest[2:]).partition("/")
				boss.looks.append(Look((rest[0], i), "body", rest[1], pieces(normal.split()), None, None if not flash.strip() else [] if flash.strip() == "none" else pieces(flash.split()), False))
		else:
			bad()
	numbers = [b.number for b in bosses]
	if not bosses or len(set(numbers)) != len(numbers):
		sys.exit(f"{path}: no boss, or one twice")
	return bosses


# ---------------------------------------------------------------- colours and tiles

def pack(sets, count, size=15, tries=400):
	"""The sets of colours in at most count palettes, or None."""
	keep = []
	for s in sorted(set(map(frozenset, sets)), key=lambda s: (-len(s), sorted(s))):
		if not any(s <= k for k in keep):
			keep.append(s)
	for attempt in range(tries):
		order = keep[:]
		if attempt:
			r = random.Random(attempt)
			order.sort(key=lambda s: r.random() * 6 - len(s))
		palettes = []
		for s in order:
			fits = [(len(p | s) - len(p), -len(p), i) for i, p in enumerate(palettes) if len(p | s) <= size]
			if fits:
				palettes[min(fits)[2]] |= s
			else:
				palettes.append(set(s))
		if len(palettes) <= count:
			return [sorted(p) for p in palettes]
	return None


def tile_bytes(a):
	"""8x8 numbers of colours -> 32 bytes."""
	planes = [np.packbits(a >> b & 1, axis=1)[:, 0] for b in range(4)]
	return np.concatenate([np.stack(planes[:2], 1).ravel(), np.stack(planes[2:], 1).ravel()]).astype(np.uint8).tobytes()


def flipped(a, flip):
	return a[::-1 if flip & 2 else 1, ::-1 if flip & 1 else 1]


def most_is_high(solid, high):
	"""Does this tile get the high priority? It goes by the side that has more of it"""
	return bool(high.any() and 2 * high.sum() >= solid.sum())


class Layer:
	"""What layer 2 shows of a boss. A body's look and its flash share map and tiles when they have the same outline and their pairs of colours fit into the
	palettes that are free: a pixel is then a pair (normal, flash), and a flash changes nothing but the colours."""

	def decide(self, colours, high, x, y, boss):
		"""Things stand between the pieces of low and of high priority (`between` of looks.txt). A tile can only be behind them or in front of them, all of it: so one with an edge is that by which fewer of their pixels are
		wrong, and `high` says the same for the whole tile"""
		name, places = boss.between
		there = np.zeros(high.shape, bool)
		for look, (at_x, at_y) in zip([l for l in boss.looks if l.name[0] == name], places):
			ys, xs = np.nonzero(self.pixels(look.sheet, *look.right) != self.clear)
			ys, xs = ys + at_y - y, xs + at_x - x
			inside = (ys >= 0) & (ys < high.shape[0]) & (xs >= 0) & (xs < high.shape[1])
			there[ys[inside], xs[inside]] = True
		solid = colours != self.clear
		for at_y in range(0, high.shape[0], 8):
			for at_x in range(0, high.shape[1], 8):
				tile = np.s_[at_y:at_y + 8, at_x:at_x + 8]
				front = (solid & high)[tile]
				covered, seen = (there[tile] & front).sum(), (there & solid & ~high)[tile].sum()		# nothing hides them where the body has a hole
				if front.any() and covered != seen:
					high[tile] = covered > seen

	def __init__(self, boss, sheets, free_numbers, room_colours=None):
		"""free_numbers: numbers of tiles that his rooms leave free (tile_numbers). room_colours: the room's palettes, for the strips of a boss under his room.
		What it leaves for `main`: data, numbers, first_sent: the tiles and where they go; start: the map when he comes; body_words, sent: each body's map and the tiles that go with it;
		rows, places: lines of 8 that a body has, and how many bodies are in the map at once; free_at: {free picture: its first row and column}; palettes; shows, of, tint_of: what each
		look shows, the number of its picture and whether its flash is the same map in other colours; strips; empty: lines that are empty in the right half"""
		self.boss, self.pixels, clear = boss, sheets.pixels, sheets.CLEAR
		self.clear = clear
		bodies = [l for l in boss.looks if l.kind == "body"]
		free = [l for l in boss.looks if l.free]
		shows = {}			# (look, flash) -> (colours, high, x, y)
		for i, l in enumerate(bodies):
			shows[i, 0] = self.compose(l.sheet, l.right)
			if l.flash:
				shows[i, 1] = self.compose(l.sheet, l.flash)
		if boss.between:
			for show in shows.values():
				self.decide(*show, boss)
		pair = lambda i: (i, 1) in shows and shows[i, 0][0].shape == shows[i, 1][0].shape and ((shows[i, 0][0] == clear) == (shows[i, 1][0] == clear)).all() \
			and (shows[i, 0][1] == shows[i, 1][1]).all()
		pairs = {i for i in range(len(bodies)) if pair(i)}
		self.free = {}
		for l in free:
			p = self.compose(l.sheet, [(l.right, 0, 0, boss.under)])
			self.free[l.right] = p
		# A picture = (codes, high). codes: normal colour + 65536 * the colour in a flash; -1 = clear. The second number is what tint its colours need
		pictures = {}
		def add(colours, other, high):
			codes = np.where(colours == clear, -1, colours.astype(np.int64) | other.astype(np.int64) << 16)
			return pictures.setdefault((codes.shape, codes.tobytes(), high.tobytes()), (len(pictures), codes, high))[0]
		self.of = {}			# (look, flash) -> number of its picture
		for i in range(len(bodies)):
			p = shows[i, 0]
			self.of[i, 0] = add(p[0], shows[i, 1][0] if i in pairs else p[0], p[1])
			if (i, 1) in shows:
				self.of[i, 1] = self.of[i, 0] if i in pairs else add(shows[i, 1][0], shows[i, 1][0], shows[i, 1][1])
		body_count = len(pictures)
		self.free_of = {place: add(p[0], p[0], p[1]) for place, p in self.free.items()}
		self.pictures = sorted(pictures.values(), key=lambda p: p[0])
		self.tint_of = {(i, f): int(f and i in pairs) for i, f in self.of}
		self.shows = shows
		# Colours
		self.strips = strips_of(boss, sheets) if boss.edges else []
		sets = [frozenset(np.unique(t).tolist()) - {-1} for _, codes, _ in self.pictures for t in self.tiles_of(codes)]
		palettes = pack(sets, len(boss.palettes))
		if palettes is None:
			sys.exit(f"boss {boss.number}: its colours do not fit into {len(boss.palettes)} palettes")
		self.palettes = palettes
		# Tiles
		found, data = {bytes(32): (0, 0)}, [bytes(32)]
		def word(t, high):
			colours = set(np.unique(t).tolist()) - {-1}
			if not colours:
				return 0, 0
			p = next(k for k, c in enumerate(palettes) if colours <= set(c))
			index = np.zeros((8, 8), np.uint8)
			for k, c in enumerate(palettes[p]):
				index[t == c] = k + 1
			for flip in range(4):
				if (b := tile_bytes(flipped(index, flip))) in found:
					number, turned = found[b], flip
					break
			else:
				b, turned = tile_bytes(index), 0
				number = found[b] = len(data), 0
				data.append(b)
			return number[0], turned << 14 | HIGH * most_is_high(t >= 0, high) | boss.palettes[p] << 10		# the side that has more of the tile: at the edge of a door a target is wrong in 4 columns at most, not in 7
		maps = [np.array([[word(codes[y:y + 8, x:x + 8], high[y:y + 8, x:x + 8]) for x in range(0, codes.shape[1], 8)] for y in range(0, codes.shape[0], 8)]) for _, codes, high in self.pictures]
		for strip in self.strips:
			maps += [self.strip_map(a, found, data, room_colours) for a in strip.pictures]
		self.sent = self.fit(data, maps, body_count, free_numbers)
		# The map: as many places for bodies as there are rows for, then the free pictures
		self.rows = max(len(m) for m in self.maps[:body_count])
		free_maps = [(place, self.maps[n]) for place, n in self.free_of.items()]
		height = sum(len(m) for _, m in free_maps)
		self.both = self.rows + height > MAP_ROWS
		self.free_at, row = {}, self.rows
		if self.both:			# two of them in the same rows, one in each half. Then each can be shown only while it is whole on the screen
			for i, (place, m) in enumerate(free_maps):
				self.free_at[place] = row, 32 * (i & 1)
				if i & 1 or i + 1 == len(free_maps):
					row += len(m)
		else:
			for place, m in free_maps:
				self.free_at[place] = row, 0
				row += len(m)
		if row > MAP_ROWS:
			sys.exit(f"boss {boss.number}: {row} rows of pictures, the map has {MAP_ROWS}")
		row_rows = len(STRIP_FROM) * sum(s.rows for s in self.strips)
		if row_rows and (free or row + row_rows > MAP_ROWS):
			sys.exit(f"boss {boss.number}: strips of the room have no place beside free pictures, nor under {row} rows")
		self.places = 1 if self.both else min((MAP_ROWS - row - row_rows) // self.rows + 1, body_count)
		if self.places > 1:		# the bodies first, the others behind them
			move = (self.places - 1) * self.rows
			self.free_at = {place: (r + move, c) for place, (r, c) in self.free_at.items()}
			row += move
		self.body_count = body_count
		self.empty = (0, 256) if not self.both else (row * 8, (MAP_ROWS - row + self.rows) * 8)		# lines that are empty in the right half
		if self.empty[1] < 32:
			sys.exit(f"{self.empty[1]} empty lines in the right half: body.s, shared_gap, takes at most 2 * 16 at once")
		start = np.zeros((MAP_ROWS, MAP_COLUMNS), np.uint16)
		for place, m in free_maps:
			r, c = self.free_at[place]
			start[r:r + len(m), c:c + m.shape[1]] = m
		self.body_words = []
		for m in self.maps[:body_count]:
			w = np.zeros((self.rows, 32), np.uint16)
			w[:m.shape[0], :m.shape[1]] = m
			self.body_words.append(w)
		for k in range(self.places):
			start[k * self.rows:(k + 1) * self.rows, :32] = self.body_words[k]
		# The strips of the room are last in the map: where nothing of him is seen, his layer shows the lines from 0 on of the right half (back_room)
		row, at = MAP_ROWS - row_rows, body_count + len(free_maps)
		for strip in self.strips:
			strip.words, strip.lines = self.maps[at:at + len(strip.pictures)], []
			at += len(strip.pictures)
			for first in STRIP_FROM:
				strip.lines.append(8 * row)
				start[row:row + strip.rows] = strip_part(strip.words[0], first)
				row += strip.rows
		if self.strips:
			self.empty = 0, 8 * (MAP_ROWS - row_rows)
		self.start = start

	def strip_map(self, picture, found, data, palettes):
		"""The tiles of a strip of the room, in the palettes that it has for its blocks."""
		theirs = {k: {c: i for i, c in reversed(list(enumerate(p))) if i} for k, p in enumerate(palettes) if k not in self.boss.palettes and k > 1}
		def word(t):
			colours = set(np.unique(t).tolist()) - {self.clear}
			if not colours:
				return 0, 0
			palette = next((k for k, p in theirs.items() if colours <= set(p)), None)
			if palette is None:
				sys.exit(f"boss {self.boss.number}: no palette of the room has the colours {sorted(colours)} of a tile of a strip")
			index = np.vectorize(lambda c: theirs[palette].get(c, 0))(t).astype(np.uint8)
			for flip in range(4):
				if (b := tile_bytes(flipped(index, flip))) in found:
					number, turned = found[b]
					return number, (flip ^ turned) << 14 | HIGH | palette << 10
			b = tile_bytes(index)
			found[b] = len(data), 0
			data.append(b)
			return found[b][0], HIGH | palette << 10
		return np.array([[word(picture[y:y + 8, x:x + 8]) for x in range(0, picture.shape[1], 8)] for y in range(0, picture.shape[0], 8)])

	def fit(self, data, maps, body_count, free_numbers):
		"""Which tiles stay and which ones are sent together with a body's map, to numbers that all bodies share: the fewest that fit."""
		sets = [set(m[..., 0].ravel().tolist()) - {0} for m in maps]
		always = {0}.union(*sets[body_count:])
		uses = Counter(n for s in sets[:body_count] for n in s - always)
		ranking = [n for n, _ in uses.most_common()]
		best = None
		for keep in [len(ranking)] if len(data) <= len(free_numbers) else range(len(ranking) + 1):
			kept = always | set(ranking[:keep])
			bank = max(len(s - kept) for s in sets[:body_count])
			if len(kept) + bank <= len(free_numbers) and (best is None or bank < best[0]):
				best = bank, kept
		if not best:
			sys.exit(f"boss {self.boss.number}: {len(data)} tiles, {len(free_numbers)} are free, and they cannot be sent in time")
		self.bank, kept = best
		number = {0: free_numbers[0]} | {n: free_numbers[1 + self.bank + i] for i, n in enumerate(sorted(kept - {0}))}
		self.numbers = [free_numbers[0]] + free_numbers[1:1 + self.bank] + [number[n] for n in sorted(kept - {0})]
		self.data = [data[0]] + [bytes(32)] * self.bank + [data[n] for n in sorted(kept - {0})]
		self.first_sent = free_numbers[1]
		if vram_of(free_numbers[1 + self.bank]) != vram_of(free_numbers[1]) + 16 * self.bank:
			sys.exit(f"boss {self.boss.number}: the tiles that are sent are not in one piece")
		self.maps, sent = [], []
		for m, s in zip(maps, sets):
			own = sorted(s - kept)
			names = number | {n: free_numbers[1 + i] for i, n in enumerate(own)}
			self.maps.append(np.array([[names[n] | w for n, w in row] for row in m.tolist()], np.uint16))
			sent.append(b"".join(data[n] for n in own))
		return sent

	def tiles_of(self, codes):
		return [codes[y:y + 8, x:x + 8] for y in range(0, codes.shape[0], 8) for x in range(0, codes.shape[1], 8)]

	def compose(self, sheet, pieces):
		"""(colours, high, x, y): the pieces on whole tiles; x, y = its corner from the part's."""
		left, top = min(p[1] for p in pieces), min(p[2] for p in pieces)
		left, top = left // 8 * 8, top // 8 * 8
		if any((p[1] - left) % 8 for p in pieces) and left > -32:
			pass				# a door between two tiles: its tiles are cut anew
		width = max(p[1] - left + p[0][2] - p[0][0] for p in pieces)
		height = max(p[2] - top + p[0][3] - p[0][1] for p in pieces)
		colours = np.full((-(-height // 8) * 8, -(-width // 8) * 8), self.clear, np.uint16)
		high = np.zeros(colours.shape, bool)
		for place, x, y, low in pieces:
			a = self.pixels(sheet, *place)
			spot = colours[y - top:y - top + a.shape[0], x - left:x - left + a.shape[1]]
			spot[a != self.clear] = a[a != self.clear]
			spot = high[y - top:y - top + a.shape[0], x - left:x - left + a.shape[1]]
			spot[a != self.clear] |= not low
		return colours, high, left, top


class Strip:
	"""Lines of the room that his layer shows in front of everything (body.s, strips): y = the first one, rows of 8 lines, pictures = the whole width of the room in colours: the edges of its blocks alone and, where a row
	stands on the floor (row of looks.txt), with that row behind them"""

	def __init__(self, y, pictures, clear):
		self.y, self.rows, self.pictures = y, pictures[0].shape[0] // 8, pictures
		self.edge = int(np.flatnonzero((pictures[0] != clear).any(1))[0])		# the first line that has one


STRIP_FROM = 0, 16			# the map has 64 columns, and a room can have 80: so each strip is there twice, from the first of these columns on for a camera at the left, from the second one for one at the right


def strip_part(m, first):
	"""The 64 columns of a strip from this one on, each in the column of the map that it has for the camera"""
	columns = np.arange(first, first + MAP_COLUMNS)
	assert m.shape[1] <= STRIP_FROM[-1] + MAP_COLUMNS, "a room wider than the strips' map"
	there = np.zeros((m.shape[0], MAP_COLUMNS), np.uint16)
	inside = columns[columns < m.shape[1]]
	there[:, inside % MAP_COLUMNS] = m[:, inside]
	return there


def strips_of(boss, sheets):
	"""The strips of a boss under his room. edges: tools/art has drawn the room's picture into these rows' blocks (COMPOSED of tools/art/level.py), so they cannot stand in front of things any more. Their own pixels can: on his layer"""
	sys.path[:0] = [str(ROOT / "tools/art")]
	import rooms
	import stages
	stage = next(s for s in stages.stages() if s.id == boss.rooms[0])
	pictures, front = rooms.stage_blocks(stage)
	blocks, out = stages.blocks(stage), []
	for r in sorted(boss.edges, reverse=True):		# the lowest first, as body.s wants them
		edge = np.concatenate([np.where(front[b] and (pictures[b] == sheets.cut.CLEAR).any(), pictures[b], sheets.cut.CLEAR) for b in blocks[r].tolist()], 1).astype(np.int64) & 0xFFFF
		first, y = 0, 16 * r
		rows = [k for k in range(2) if (edge[8 * k:8 * k + 8] != sheets.CLEAR).any()]
		if not rows:
			sys.exit(f"boss {boss.number}: no edge is in row {r} of the room")
		edge, y = edge[8 * rows[0]:8 * rows[-1] + 8], y + 8 * rows[0]
		if not boss.row or not boss.row.y < y + edge.shape[0] or y > boss.row.y + boss.row.place[3] - boss.row.place[1]:
			out.append(Strip(y, [edge], sheets.CLEAR))
			continue
		thing = sheets.pixels(boss.row.sheet, *boss.row.place).astype(np.int64)
		top, end = min(y, boss.row.y), max(y + edge.shape[0], boss.row.y + thing.shape[0])
		alone = np.full((end - top, edge.shape[1]), sheets.CLEAR, np.int64)
		alone[y - top:y - top + edge.shape[0]] = edge
		both = np.full_like(alone, sheets.CLEAR)
		at = boss.row.y - top
		both[at:at + thing.shape[0], thing.shape[1]:-thing.shape[1]] = np.tile(thing, (1, edge.shape[1] // thing.shape[1] - 2))		# from wall to wall
		both = np.where(alone != sheets.CLEAR, alone, both)
		out.append(Strip(top, [alone, both], sheets.CLEAR))
	return out


class Sheets:
	def __init__(self):
		sys.path[:0] = [str(ROOT / "tools/art")]
		import cut
		self.cut, self.CLEAR = cut, cut.CLEAR & 0xFFFF

	def pixels(self, sheet, left, top, right, bottom):
		return self.cut.frame_pixels(f"{sheet}.pbm" if "/" in sheet else f"Npc/{sheet}.pbm", left, top, right - left, bottom - top)


# ---------------------------------------------------------------- pictures of sprites

BALFROG, PARTS_FROM = 363, 450		# NXEngine's numbers for the bosses in met.txt: from Omega's body on all are their parts and what they shoot


def beside(room, coming):
	"""The pairs of sprites that lie on each other among those that the loader keeps as long as the boss is near (boss_needs in src/sprites/slots.s) and all that the
	groups of src/sprites/met.txt and met_story.txt have beside his parts."""
	import art
	import met
	import places
	known, out = places.read()[room], set()
	for sprites, slots in met.read()[room]:
		if any(thing == BALFROG or thing >= PARTS_FROM for thing in slots):
			out |= {pair for pair in met.clashes(known, sprites | {n for n in coming if n in known["near"]}, tuple(slots.items()), art.shared_places(room))
				if (room, *pair) not in met.NOT_SEEN}
	return sorted(out, key=str)

class RoomPictures:
	"""Where a picture of the original's sheet is among the room's sprites."""

	def __init__(self, room, sheets, folder):
		sys.path[:0] = [str(ROOT / "src/sprites")]
		import art
		self.art, self.sheets = art, sheets
		self.room = next(r for r in art.rooms() if r.number == room)
		self.sheet_of = {s.id: s for s in art.sheet()}
		self.colours = Colours(folder, self.room)
		self.flash = self.colours.flash

	def kind(self, number):
		return self.room.sprites[number][0]

	def in_slot(self, number):
		"""The number of the sprite's pictures for an object with a slot, 0 = it has none (slot_key of src/sprites/loads.py)"""
		return number if self.kind(number) == self.art.SLOT else number + self.art.IN_SLOT if number + self.art.IN_SLOT in self.room.sprites else 0

	def find(self, sheet, place, way, only=None):
		"""(sprite, row, way, x, y): the place of its middle from the corner of the rectangle. only: the sprite that has to have it."""
		a = self.sheets.pixels(sheet, *place)
		ys, xs = np.nonzero(a != self.sheets.CLEAR)
		if not len(ys):
			sys.exit(f"{sheet} {place}: nothing is there")
		box = place[0] + xs.min(), place[1] + ys.min(), place[0] + xs.max() + 1, place[1] + ys.max() + 1
		best = None
		for number in self.room.sprites:
			if number >= self.art.IN_SLOT or only not in (None, number):
				continue
			s = self.sheet_of[number]
			if str(s.sheet).lower() != f"npc/{sheet}.pbm".lower():
				continue
			for f, ways in enumerate(s.frames):
				if f in self.sheets.cut.NEVER_DRAWN.get(s.name, ()):		# its cells show another picture
					continue
				for d, v in enumerate(ways):
					if v.x <= box[0] and v.y <= box[1] and v.x + s.w >= box[2] and v.y + s.h >= box[3]:
						key = s.w * s.h, self.flash(number, f, d), d != way, number, f, d		# a flash changes a palette, so it comes last
						if best is None or key < best[0]:
							mx, my = self.art.middles()[number][min(f, len(self.art.middles()[number]) - 1)][d]
							best = key, (number, f, d, v.x - place[0] + mx, v.y - place[1] + my)
		if best is None:
			sys.exit(f"room {self.room.number}: no sprite has the picture {sheet} {place}")
		return best[1]

	def sprites_of(self, way):
		"""(x, y, size) of each sprite of a picture that `find` has found, from the corner of the rectangle"""
		number, f, d, x, y = way
		return [(p.x + x, p.y + y, p.size) for p in self.art.from_middle(number, f, d, self.art.in_room(number, self.room.sprites[number][1]))]

	def covers(self, ways):
		"""(left, right, top, bottom) of all sprites of these pictures, from the corner of the rectangle: the lines and columns behind the last ones."""
		parts = [p for way in ways for p in self.sprites_of(way)]
		return min(p[0] for p in parts), max(p[0] + p[2] for p in parts), min(p[1] for p in parts), max(p[1] + p[2] for p in parts)


class Colours:
	"""The colours of a boss's sprites that the room's palettes do not have when he comes. tools/art packs more sprites into a room than its palettes have
	colours for, as long as they are never on the screen together, and somebody has to load the others: boss_colours in picture.s."""

	def __init__(self, folder, room):
		self.folder, self.room = folder, room
		there = next((folder / "rooms").glob(f"{room.number:02d}_*"))
		self.start = np.fromfile(there / "obj.pal", "<u2").reshape(8, 16)
		self.frames, self.colours = (folder / "sprites/frames.bin").read_bytes(), (folder / "sprites/colours.bin").read_bytes()
		self.pointers, self.index = np.fromfile(folder / "sprites/pointers.bin", "<u4"), {}
		data = (folder / "sprites/sprites.idx").read_bytes()
		for at in range(0, len(data), 10):
			number, first, colours, _, ways, _, _ = struct.unpack_from("<HHHBBBB", data, at)
			self.index.setdefault(number, (first, colours, ways))		# the first one: a weapon's others are not in a room

	def flash(self, number, frame, way):
		"""Is this frame drawn with the tiles of another one and the flash's colours?"""
		first, _, ways = self.index[number]
		return bool(self.frames[self.pointers[first + frame * ways + way]] & 0x80)

	def entries(self, number, which):
		"""[(palette, entry, colour)] of a sprite. which: 0 the plain ones, 1 those of the flash"""
		at = self.index[number][1]
		count, = struct.unpack_from("<H", self.colours, at)
		of = [struct.unpack_from("<3H", self.colours, at + 2 + 6 * k) for k in range(count)]
		out = set()
		for cell, tile in self.room.sprites[number][1].items():
			out |= {(tile >> 9 & 7, entry & 15, pair[which]) for entry, *pair in of if entry >> 8 == (cell >> 12 & 1)}
		return out

	def rows(self, sheets, flashing):
		"""The three sets, each of 8 x 16 colours: the room's, with those of all sprites of the boss's sheets, and with the flash of some."""
		sets = [self.start.copy() for _ in range(3)]
		said = {}
		for number, ((_, sprite), _) in sorted(sheets.items(), key=lambda s: (s[1][1], s[0])):
			for palette, entry, colour in self.entries(number, 0):
				if said.setdefault((palette, entry), (colour, sprite))[0] == colour:
					sets[1][palette, entry] = sets[2][palette, entry] = colour
				else:
					print(f"room {self.room.number}: {sprite} and {said[palette, entry][1]} want other colours in palette {palette}, entry {entry}: {said[palette, entry][1]} gets its own")
		for number in flashing:
			for palette, entry, colour in self.entries(number, 1):
				sets[2][palette, entry] = colour
		return sets


# ---------------------------------------------------------------- all of it

def tile_numbers(boss, folder, back):
	"""The numbers of layer 2's tiles that his rooms leave free, 0 first: 0 to 255 are at $7000, the last of them for the room's picture on layer 3 (behind.py), 768 to 959 at $2000, where the room's own picture has the first ones,
	and 256 to 767 lie over the level's; the room's own map is in the level's last 64 (src/backgrounds/convert.py, BOSS_ROOMS)."""
	picture = level = 0
	own = 256
	for room in boss.rooms:
		there = next((folder / "rooms").glob(f"{room:02d}_*"))
		tiles = (there / "bg2.chr").stat().st_size // 32 if (there / "bg2.chr").exists() else 0
		picture = max(picture, tiles)
		own -= behind.his_tiles(back, room) if tiles else 0
		level = max(level, (there / "bg1.chr").stat().st_size // 32)
	return [*range(own), *range(768 + picture, 960), *range(256 + level, 256 + 448)]


def room_palettes(boss, folder):
	return np.fromfile(next((folder / "rooms").glob(f"{boss.rooms[0]:02d}_*")) / "bg.pal", "<u2").reshape(-1, 16).tolist()


def vram_of(number):
	return L2_TILES + 16 * number & 0x7FFF


def words(values, name=".word", per=16):
	values = [int(v) for v in values]
	return "\n".join(f"\t{name} " + ", ".join(f"${v & 0xFFFF:04X}" for v in values[i:i + per]) for i in range(0, len(values), per))


def layer_start(layer, place, map_of):
	"""BODY_PICTURE of the picture that the first map has in this place. One whose tiles are sent isn't there yet."""
	return map_of(place)[1] if place < layer.places and not layer.sent[place] else "0"


def names_of(bosses):
	lines = ["; Made by src/bosses/make_looks.py from looks.txt. What a part has in r_look: LOOK_... + the original's frame, and LOOK_FLASH for the picture of a hit that a body has."]
	for boss in bosses:
		seen = set()
		for number, look in enumerate(boss.looks, 1):
			if look.name[0] not in seen:
				seen.add(look.name[0])
				lines.append(f"LOOK_{boss.name.upper()}_{look.name[0]}\t= ${number + (0x100 if look.kind == 'body' else 0):04X}")
	return "\n".join(lines) + "\n"


def outline(shown, height):
	"""What a sprite in front of the body has to know: for each row of 8 lines and the one above it, together, the leftmost and the rightmost pixel."""
	rows = []
	for k in range(height // 8 + 1):
		xs = np.nonzero(shown[max(k * 8 - 8, 0):k * 8 + 8].any(0))[0]
		rows.append(int(xs[0]) | int(xs[-1]) << 8 if len(xs) else 0x00FF)
	return rows


def clear_box(boss, folder):
	"""LAYER_CLEAR: the largest box of blocks of which none stands in front of things, in all of his rooms: left, the edge behind it on the right, the same for the lines, in pixels"""
	free = None
	for room in boss.rooms:
		there = next((folder / "rooms").glob(f"{room:02d}_*"))
		words = np.fromfile(there / "entry.bin", "<u2")
		data = (there / "map.bin").read_bytes()
		width, height = np.frombuffer(data[:4], "<u2")
		here = words[np.frombuffer(data[4:], np.uint8).reshape(height, width)] & HIGH == 0
		if free is not None:
			height, width = np.minimum(free.shape, here.shape)
			here = here[:height, :width] & free[:height, :width]
		free = here
	best, found = 0, (0, 0, 0, 0)
	above = np.zeros(free.shape[1], int)			# free blocks up to this row, for each column
	for row, line in enumerate(free):
		above = (above + 1) * line
		for left in range(len(above)):
			lowest = np.minimum.accumulate(above[left:])
			areas = lowest * np.arange(1, len(lowest) + 1)
			if areas.max() > best:
				best, wide = int(areas.max()), int(areas.argmax()) + 1
				found = left, left + wide, row + 1 - int(lowest[wide - 1]), row + 1
	return [16 * k for k in found]


NO_WINDOW = 68 | 67 << 8		# its left edge is behind its right one, also when both are moved by the same number of pixels


# Of drawing.inc, and agree() compares them: a table begins so many columns and lines before his corner, and has so many lines. The last is OPEN_HEIGHT there:
# OPEN_LINES of drawing.inc is another thing, the place of a group's first table
OPEN_BESIDE, OPEN_ABOVE, OPEN_LINES = 16, 4, 58


def opens_of(layer, count, legs):
	"""{(body, flash): group} of the bodies that have tiles of low priority (MIXED): decoration of the room stands in front of those, where the original has it behind him. So the windows cut the room away there
	(body.s, open_table). What counts is the priority of the tile, not that of the pixel: at the edge of a door pixels of the door are low, too. Over a high tile of his a window changes nothing.
	His legs are behind him. A high tile is in front of them by itself, for a low one those of their sprites that meet it get a low priority, too, and the decoration would stand in front of them as well: so they are in
	the table. legs: (part of looks.txt, their pictures: [(pixels, corner, [(x, y, size) of each sprite])]).
	A group: first and last column of all its windows, moved by OPEN_BESIDE; then the columns that decide which sprites go behind him: the low tiles' in the lines that the legs reach; then a table for each place of the
	legs, from the leftmost on: for each of OPEN_LINES lines two pieces, first | last << 8, moved like the first word"""
	out, wrong, most = {}, 0, 0
	for i in range(count):
		for flash in range(2):
			at_look = (i, flash) if (i, flash) in layer.of else (i, 0)
			colours, high, x, y = layer.shows[at_look]
			solid, tall = colours != layer.clear, np.zeros_like(high)
			for at_y in range(0, high.shape[0], 8):
				for at_x in range(0, high.shape[1], 8):
					tile = np.s_[at_y:at_y + 8, at_x:at_x + 8]
					tall[tile] = most_is_high(solid[tile], high[tile])
			body = np.s_[OPEN_ABOVE:OPEN_ABOVE + high.shape[0], OPEN_BESIDE:OPEN_BESIDE + high.shape[1]]
			here = np.zeros((OPEN_LINES, high.shape[1] + 2 * OPEN_BESIDE), bool)
			low, covered, full = here.copy(), here.copy(), here.copy()
			low[body], covered[body], full[body] = solid & ~tall, solid & tall, solid
			if not low.any() or not (high & solid).any():
				continue
			met = np.zeros(OPEN_LINES, bool)
			for pixels, (leg_x, leg_y), sprites in legs[1]:
				for _, py, size in sprites:
					top = leg_y - y + py + OPEN_ABOVE
					met[max(top, 0):max(top + size, 0)] = True
			columns = np.flatnonzero(low[met].any(0))
			left, right = int(columns[0]), int(columns[-1]) + 1
			tables = []
			for by in range(-legs[0].by, legs[0].by + 1):
				must, shown = low.copy(), full.copy()
				for pixels, (leg_x, leg_y), sprites in legs[1]:
					to_x, to_y = leg_x + by - x + OPEN_BESIDE, leg_y - y + OPEN_ABOVE
					behind = np.zeros(pixels.shape, bool)
					for px, py, size in sprites:		# as `behind` of picture.s chooses them
						if to_x + px < right and to_x + px + size > left and to_y + py < OPEN_ABOVE + high.shape[0] and to_y + py + 16 > OPEN_ABOVE:
							behind[max(py, 0):py + size, max(px, 0):px + size] = True
					for where, what in ((must, pixels & behind), (shown, pixels)):
						ys, xs = np.nonzero(what)
						ys, xs = ys + to_y, xs + to_x
						inside = (ys >= 0) & (ys < OPEN_LINES) & (xs >= 0) & (xs < here.shape[1])
						if where is must:
							wrong += int((~inside).sum())
						where[ys[inside], xs[inside]] = True
				must &= ~covered
				table, bad_here = [], 0
				for line, empty in zip(must, ~shown):
					pieces, bad = spans_of(line, empty)
					bad_here += bad
					table += [first | last << 8 for first, last in pieces] + [NO_WINDOW] * (2 - len(pieces))
				wrong, most = wrong + bad_here, max(most, bad_here)
				tables.append(np.array(table, "<u2"))
			ends = [v for t in tables for v in t.tolist() if v != NO_WINDOW]
			first, last = min(v & 0xFF for v in ends), max(v >> 8 for v in ends)
			assert first <= NO_WINDOW & 0xFF and last >= NO_WINDOW >> 8, "NO_WINDOW"
			left, right = left - OPEN_BESIDE, right - OPEN_BESIDE
			assert 0 <= left < right < 256 and legs[0].by == 3, "OPEN_PLACES"
			out[i, flash] = np.concatenate([np.array([first | last << 8, left | right << 8], "<u2"), *tables]).astype("<u2").tobytes()
	print(f"boss {layer.boss.number}: between his doors {wrong} pixels in {len(set(out.values())) * (2 * legs[0].by + 1)} pictures that two windows cannot have right, at most {most} in one")
	return out


FEET_LINES, FEET_WIDE = 4, 528		# of drawing.inc
FLOOR, STANDS = 320, 204		# lines of room 87: the floor, and his corner when he lies on it


def feet_of(layer):
	"""(table, its first line in the room): where the floor's edge is in front of a boss under his room, for each column of the room that his corner may have: for each line two pieces, first | last << 8 from his corner
	(body.s, feet_table). He stands with FEET_LINES of his lines on those of the lowest strip's edge and the last ones in the floor; on the way there he is narrower on these lines, and a window beside him cuts nothing"""
	strip = layer.strips[0]			# the lowest one
	edge = strip.pictures[0][strip.edge:] != layer.clear
	assert edge.shape[0] == FEET_LINES and strip.y + strip.edge + FEET_LINES == FLOOR, "the edge of the floor"
	shapes = [colours != layer.clear for colours, _, x, y in (layer.shows[i, 0] for i in range(layer.body_count) if (i, 0) in layer.shows)]
	body = np.logical_or.reduce(shapes)[FLOOR - FEET_LINES - STANDS:FLOOR - STANDS]
	out, wrong, most = [], 0, 0
	for column in range(FEET_WIDE):
		here = np.zeros(body.shape, bool)
		there = edge[:, column:column + body.shape[1]]
		here[:, :there.shape[1]] = there
		bad_here = 0
		for one, line in zip(body, here):
			pieces, bad = spans_of(one & line, one & ~line)
			bad_here += bad
			out += [first | last << 8 for first, last in pieces] + [1] * (2 - len(pieces))
		wrong, most = wrong + bad_here, max(most, bad_here)
	print(f"boss {layer.boss.number}: at the floor's edge {wrong / FEET_WIDE:.1f} pixels in the mean that two windows cannot have right, at most {most}")
	return np.array(out, "<u2").tobytes(), strip.y + strip.edge


CUT_COLUMNS, CUT_ROWS, CUT_LEFT = 64, 18, 5		# of cut_blocks: the room's columns from -5 on
CUT_LINES = 40			# of a free picture, 64 pixels wide
CUT_SOME = 0x8000
CUT_BANKS = 2


def spans_of(must, never):
	"""The pixels `must` as two pieces [first, last] of a line that have none of `never` in them, and how many pixels are wrong when there would have to be more."""
	pieces = []
	for x in np.flatnonzero(must).tolist():
		if pieces and not never[pieces[-1][1] + 1:x].any():
			pieces[-1][1] = x
		else:
			pieces.append([x, x])
	if len(pieces) <= 2:
		return pieces, 0
	def wrong(way):
		cut = np.zeros(len(must), bool)
		for first, last in way:
			cut[first:last + 1] = True
		return int((must & ~cut).sum() + (never & cut).sum())
	n = range(len(pieces))
	ways = [[[pieces[a][0], pieces[b][1]], [pieces[c][0], pieces[d][1]]] for a in n for b in n[a:] for c in n[b + 1:] for d in n[c:]]		# each from the start of one to the end of another one
	best = min(ways, key=wrong)
	return best, wrong(best)


def cut_tables(boss, layer, folder):
	"""Where a picture of sprites behind the body lies over decoration, both windows cut the decoration away (body.s, cut_table): where the picture has a pixel and decoration is, but not
	in its holes and nowhere in a solid block, which is in front of it. For the free pictures 1 and 3, whose outlines are the same, one piece of ROM, CUTS0, and CUTS1 for picture 2, with the same names' places in each:
	cut_blocks	for each row of blocks and each column where a picture 5 blocks wide can begin: 0 = no decoration there, else the place in cut_places of what these five blocks are;
			+ CUT_SOME: some of the four rows from here on has decoration
	cut_places	... there, for each of 16 pixels in the first block where the picture can begin, the place of its windows
	then the windows: for each line of the picture first and last pixel of the one and of the other; 1, 0 = none"""
	there = next((folder / "rooms").glob(f"{boss.rooms[0]:02d}_*"))
	words, data = np.fromfile(there / "entry.bin", "<u2"), (there / "map.bin").read_bytes()
	width, height = np.frombuffer(data[:4], "<u2")
	entry = words[np.frombuffer(data[4:], np.uint8).reshape(height, width)]
	EMPTY, LOW, SOLID = range(3)
	kind = np.zeros((CUT_ROWS + 3, CUT_COLUMNS + 4), int)
	assert height <= CUT_ROWS and width <= CUT_COLUMNS - CUT_LEFT - 4, (width, height)
	kind[:height, CUT_LEFT:CUT_LEFT + width] = np.where(entry & HIGH, SOLID, np.where(entry & 0x3FF, LOW, EMPTY))
	fives, rows = {}, []
	for r in range(CUT_ROWS):
		row = []
		for c in range(CUT_COLUMNS):
			five, word = kind[r, c:c + 5], 0
			if (five == LOW).any():
				if not (five == SOLID).any():
					five = np.full(5, LOW)		# nothing can be cut away that must not
				word = 2 * 16 * fives.setdefault(tuple(five.tolist()), 1 + len(fives))
			if (kind[r:r + 4, c:c + 5] == LOW).any():
				word |= CUT_SOME
			row.append(word)
		rows.append(row)
	lines, wrong = [], 0
	outlines = [layer.free[place][0] != layer.clear for place in layer.free_at]
	if any(not np.array_equal(shown, outlines[n % CUT_BANKS]) for n, shown in enumerate(outlines)):
		sys.exit(f"{boss.name}: body.s, cut_one, takes the windows of picture n from bank n % {CUT_BANKS}, and the outlines of these pictures are not the same")
	for n, shown in enumerate(outlines[:CUT_BANKS]):
		assert shown.shape == (CUT_LINES, 64), shown.shape
		windows, places = {}, [[0] * 16]
		for five in fives:
			places.append([])
			for fine in range(16):
				kinds = np.repeat(five, 16)[fine:fine + 64]
				table = []
				for pixels in shown:
					pieces, bad = spans_of(pixels & (kinds == LOW), (kinds == SOLID) | (~pixels & (kinds == LOW)))
					wrong += bad
					table += [first | last << 8 for first, last in pieces + [[1, 0]] * (2 - len(pieces))]
				places[-1].append(windows.setdefault(tuple(table), len(windows)))
		head = [f'.segment "CUTS{n}"\t; cut_tables of make_looks.py: the free pictures {', '.join(str(k + 1) for k in range(n, len(outlines), CUT_BANKS))}']
		if not n:
			head += [".export cut_blocks : far, cut_places : far"]
		head += [f"{'cut_blocks' if not n else 'cut_blocks_' + str(n)}:"] + ["\t.word " + ", ".join(f"${w:04X}" for w in row) for row in rows]
		head += [f"{'cut_places' if not n else 'cut_places_' + str(n)}:"]
		head += ["\t.word " + ", ".join(f".loword(cut_windows_{n}) + {4 * CUT_LINES * k}" if row is not places[0] else "0" for k in row) for row in places]
		head += [f"cut_windows_{n}:"] + ["\t.word " + ", ".join(f"${w:04X}" for w in table) for table in windows]
		head += [f"cut_end_{n}:"]
		if n:				# body.s adds 0 or 1 to the bank only
			head += [f'.assert .loword(cut_blocks_{n}) = .loword(cut_blocks) .and .loword(cut_places_{n}) = .loword(cut_places) .and ^cut_blocks_{n} = ^cut_blocks + {n}, error, "cut_tables"']
		lines += head
	return lines + ['.segment "BOSSDATA"', f"; {len(fives)} kinds of five blocks. Pixels that two windows cannot have right, over all places of all pictures: {wrong}"]


def check_layers(bosses, folder):
	"""Whether the backgrounds' data, as it lies there and goes into the cartridge, has the room on layer 2 for exactly those bosses that looks.txt puts under it"""
	text = (folder / "back_data.s").read_text()
	for boss in bosses:
		for room in boss.rooms:
			record = re.search(rf"^back_{room}:.*\n\s*\.byte \$(\w+)", text, re.M)		# BACK_KIND, BGMODE
			if boss.part is not None and (not record or bool(int(record[1], 16) & 0x20) != boss.under):
				sys.exit(f"room {room}, {boss.name}: looks.txt says {'under' if boss.under else 'not under'} the room, but {folder}/back_data.s has the layers the other way round")


def main():
	parser = argparse.ArgumentParser()
	parser.add_argument("out", type=Path)
	parser.add_argument("--art", type=Path, default=ROOT / "build/room/art")
	parser.add_argument("--back", type=Path, default=ROOT / "build/colours/data")
	args = parser.parse_args()
	os.environ["ART"] = str(args.art)
	args.out.mkdir(parents=True, exist_ok=True)
	bosses = read()
	(args.out / "looks.inc").write_text(names_of(bosses))
	agree()
	check_layers(bosses, args.back)
	sheets = Sheets()
	tables = ["; Made by src/bosses/make_looks.py from looks.txt.", ".p816", ".smart -", ".include \"platform.inc\"", ".export boss_pictures, boss_sets, boss_layers, boss_comes, other_body : far", '.segment "BOSSDATA"']
	art = ["; Made by src/bosses/make_looks.py: maps, tiles and colours of the bodies on layer 2.", ".p816"]
	lists, layers, sets, pieces, come_lists, cuts = {}, {}, {}, [], {}, []
	for boss in bosses:
		pictures = RoomPictures(boss.rooms[0], sheets, args.art)
		colours, flashing, used = pictures.colours, set(), set()
		layer = None
		if boss.part is not None:
			layer = Layer(boss, sheets, tile_numbers(boss, args.art, args.back), room_palettes(boss, args.art) if boss.row else None)
		rows, comes = [], {}		# comes: pictures of sprites that the loader brings, and their numbers
		for number, l in enumerate(boss.looks, 1):
			group, frame = l.name
			if l.kind == "body":
				rows.append(f"\t.word 0, 0\n\t.byte 0, 0, 0, 0\n\t.word 0, 0, 0, 0\t; {number}: {group} + {frame}, a body")
				continue
			if l.right is None:
				rows.append(f"\t.word 0, 0\n\t.byte 0, 0, 0, 0\n\t.word 0, 0, 0, 0\t; {number}: {group} + {frame}, no picture")
				continue
			ways = [pictures.find(l.sheet, place, way, boss.sprites.get(group)) for way, place in enumerate((l.right, l.left))]
			if any(not 0 <= v < 256 for w in ways for v in w[3:]) or ways[0][4] != ways[1][4]:
				sys.exit(f"boss {boss.number}, {group} + {frame}: its middle is at {ways}")
			flash = [colours.flash(*w[:3]) for w in ways]
			if flash[0] != flash[1]:
				sys.exit(f"boss {boss.number}, {group} + {frame}: a flash one way only")
			if flash[0]:
				flashing.update(w[0] for w in ways)
			used.update(w[0] for w in ways)
			free = 0x80 * flash[0]
			if l.free:
				free += 1 + list(layer.free_at).index(l.right)
				if free & 0x40:
					sys.exit(f"boss {boss.number}: too many free pictures")
			fixed = [pictures.kind(w[0]) == pictures.art.FIXED for w in ways]
			if fixed[0] != fixed[1]:
				sys.exit(f"boss {boss.number}, {group} + {frame}: its sprite comes and goes one way only")
			if fixed[0]:
				label = lambda w: f".loword(t{boss.rooms[0]}_{w[0]} + {4 * w[1] + 2 * w[2]})"
				tables += [f".import t{boss.rooms[0]}_{w[0]} : far" for w in ways]
			else:
				free |= 0x40		# PICTURE_COMES
				label = lambda w: f".loword(comes_{boss.number}_{comes.setdefault(w[:3], len(comes))})"
			covers = pictures.covers(ways)
			rows.append(f"\t.word {label(ways[0])}, {label(ways[1])}\n\t.byte {ways[0][3]}, {ways[1][3]}, {ways[0][4]}, {free}\n\t.word {', '.join(f'.loword({v})' for v in covers)}\t; {number}: {group} + {frame}")
		if len(boss.looks) > 255:
			sys.exit(f"boss {boss.number}: {len(boss.looks)} looks")
		lists[boss.number] = f"pictures_{boss.number}"
		tables += [f"pictures_{boss.number}:\t; right, left; middle from the corner: x right, x left, y; free picture + 1; what its sprites cover, from the corner: left, right, top, bottom"] + rows
		come = [f"\t.word .loword(s_{boss.rooms[0]}_{n}), {4 * f + 2 * d}, " + (f".loword(t{boss.rooms[0]}_{pictures.in_slot(n)} + {4 * f + 2 * d})" if pictures.in_slot(n) else "0") for n, f, d in comes]
		tables += [f"comes_{boss.number}_{k}:{row}" for k, row in enumerate(come)]
		tables += [f'.assert comes_{boss.number}_0 .mod 2 = 0, lderror, "SPARE of src/sprites/slots.inc"'] if come else []
		coming = sorted({n for n, _, _ in comes})
		tables += [f".import s_{boss.rooms[0]}_{n} : far" for n in coming] + [f".import t{boss.rooms[0]}_{pictures.in_slot(n)} : far" for n in coming if pictures.in_slot(n)]
		if coming:
			if not set(boss.late) <= set(coming):
				sys.exit(f"boss {boss.number}: late: {boss.late}, but {coming} come")
			tables.append(f"come_{boss.number}:\t.word " + ", ".join(f".loword(s_{boss.rooms[0]}_{n}), {boss.late.get(n, 0)}" for n in coming) + ", 0")
			come_lists[boss.number] = f"come_{boss.number}"
			if bad := beside(boss.rooms[0], set(coming) - set(boss.late)):
				sys.exit(f"boss {boss.number} {boss.name}: while he is near the loader keeps the sprites {coming}, and the fight needs what lies on them: {bad}. looks.txt, sprite or late")
		own = {f"npc/{l.sheet}.pbm".lower() for l in boss.looks}
		family = {n: ((n, pictures.sheet_of[n].name), n not in used) for n in pictures.room.sprites if n < pictures.art.IN_SLOT and str(pictures.sheet_of[n].sheet).lower() in own}
		sets[boss.number] = colour_sets(boss, colours.rows(family, flashing), tables)
		if layer is None:
			continue
		# ---- his body
		blobs, own, at = [bytearray()], {}, {}
		def put(name, data, more=0, before=0, alone=False):
			"""The place as the assembler's words. more = bytes that have to follow in the same bank, before = so many have to be there in front of it. alone: a piece by itself, which fills what the large ones leave of a bank."""
			if alone:
				at[name] = f"boss_{name}_{boss.number}"
				own[at[name]] = data
				return
			if len(blobs[-1]) + len(data) + more > BLOB:
				blobs.append(bytearray())
			blobs[-1].extend(bytes(max(0, before - len(blobs[-1]))))
			at[name] = f"boss_art_{boss.number}_{len(blobs) - 1} + {len(blobs[-1])}"
			blobs[-1].extend(data)
		jobs = []			# (place, kind, dest, size)
		put("tiles", b"".join(layer.data))
		first = 0
		for k in range(1, len(layer.numbers) + 1):
			if k == len(layer.numbers) or vram_of(layer.numbers[k]) != vram_of(layer.numbers[k - 1]) + 16:
				jobs.append((f"{at['tiles']} + {32 * first}", UP_VRAM, vram_of(layer.numbers[first]), 32 * (k - first)))
				first = k
		put("start", layer.start[:, :32].astype("<u2").tobytes() + layer.start[:, 32:].astype("<u2").tobytes(), alone=True)
		jobs.append((at["start"], UP_VRAM, L2_MAP, 4096))
		tints = [[[0] + [c >> 16 * t & 0xFFFF for c in p] + [0] * (15 - len(p)) for p in layer.palettes] for t in range(2)]
		put("colours", np.array(tints, "<u2").tobytes())
		used_palettes = len(layer.palettes)
		jobs += [(f"{at['colours']} + {32 * p}", UP_CGRAM, 16 * boss.palettes[p], 32) for p in range(used_palettes)]
		shares = [r for r in boss.rooms if any((args.art / "rooms").glob(f"{r:02d}_*/bg2.chr"))]
		if shares:			# the room's picture on layer 3 too, for the lines on which layer 2 is his
			if len(shares) > 1:
				sys.exit(f"boss {boss.number}: two of his rooms have a picture of their own")
			more, record = behind.jobs(args.back, shares[0])
			for k, (data, kind, dest) in enumerate(more):
				put(f"behind{k}", data, alone=True)
				jobs.append((at[f"behind{k}"], kind, dest, len(data)))
			tables += record
			at["shades"] = f"shades_{shares[0]}"
		opens = {}
		if boss.legs:
			legs = []
			for look, corner in zip([l for l in boss.looks if l.name[0] == boss.legs.name], boss.legs.at, strict=True):
				legs.append((sheets.pixels(look.sheet, *look.right) != sheets.CLEAR, corner, pictures.sprites_of(pictures.find(look.sheet, look.right, 0))))
			opens = opens_of(layer, len([l for l in boss.looks if l.kind == "body"]), (boss.legs, legs))
			for k, group in enumerate(dict.fromkeys(opens.values())):
				put(f"opens{k}", group, before=4 * 16)		# open_table's index begins up to 16 lines before a table: that must not be before the bank
				opens |= {key: f"opens{k}" for key, value in opens.items() if value == group}
		feet, feet_line = feet_of(layer) if layer.strips else (b"", 0)
		if feet:
			put("feet", feet)
		for i, w in enumerate(layer.body_words):
			put(f"map{i}", w.astype("<u2").tobytes(), len(layer.sent[i]))
			put(f"sent{i}", layer.sent[i])		# right behind its map
		for name, blob in [*((f"boss_art_{boss.number}_{i}", blob) for i, blob in enumerate(blobs)), *own.items()]:
			pieces.append((len(blob), name))
			(args.out / f"{name}.bin").write_bytes(blob)
			tables.append(f".import {name} : far")
		n = boss.number
		tables.append(f"bodies_{n}:\t; two rows for each body, plain and LOOK_FLASH: width (0 = nothing), height, corner, its map, number of its picture + 1 and its map's bank, tint + 1, bytes of tiles behind the map")
		bodies, known = [l for l in boss.looks if l.kind == "body"], {}
		count = len(bodies)
		map_of = lambda picture: (f".loword({at[f'map{picture}']})", f"{picture + 1} + 256 * ^({at[f'map{picture}']})")
		outlines = []
		for i in range(count):
			for flash in range(2):
				one = bodies[i].flash if flash else bodies[i].right
				if one == []:			# "/ none"
					tables.append("\t.word " + ", ".join("0" * 8))
					outlines.append("0")
					continue
				at_look = (i, flash) if (i, flash) in layer.of else (i, 0)		# no flash was given: the plain one
				colours, high, x, y = layer.shows[at_look]
				picture, shown = layer.of[at_look], colours != layer.clear
				if colours.shape[0] > 127 or colours.shape[1] > 256 or len(layer.sent[picture]) >= ASKS:
					sys.exit(f"boss {n}: a body of {colours.shape}")
				kind = LOW if not high[shown].any() else 0 if high[shown].all() else MIXED
				if boss.asks and bodies[i].name == boss.asks[1] and not flash:
					tables.append("other_body:")
				asks = ASKS * bool(boss.asks and bodies[i].name == boss.asks[0])
				edge = "0"
				if kind != LOW:
					edge = known.setdefault(tuple(outline(shown, colours.shape[0])), f"edge_{n}_{len(known)}")
				outlines.append(edge)
				row = colours.shape[1], colours.shape[0], x, y, *map_of(picture), 32 * used_palettes * layer.tint_of[at_look] + 1, len(layer.sent[picture]) | kind | asks
				tables.append("\t.word " + ", ".join(v if isinstance(v, str) else f"{v & 0xFFFF}" for v in row))
		first_look = next(k for k, l in enumerate(boss.looks, 1) if l.kind == "body")
		if [l.kind for l in boss.looks[first_look - 1:]] != ["body"] * count:
			sys.exit(f"boss {n}: his bodies have to stand together")
		tables.append(f"jobs_{n}:\t.word {len(jobs)}")
		tables += [f"\t.word .loword({place})\n\t.byte ^({place}), ${kind:02X}\n\t.word ${dest:04X}, {size}" for place, kind, dest, size in jobs]
		if layer.free_at:
			tables.append(f"free_{n}:\t; width, height, first line in the map with FREE_RIGHT and FREE_HAS_MATE, 0")
			for place, (row, column) in layer.free_at.items():
				h, w = layer.free[place][0].shape
				tables.append(f"\t.word {w}, {h}, {row * 8 | RIGHT_HALF * bool(column) | HAS_MATE * layer.both}, 0")
		tables += [f"{name}:\n" + words(edge) for edge, name in known.items()]
		tables += [f"outlines_{n}:\t; for each row of bodies_{n}", "\t.word " + ", ".join(f".loword({edge})" for edge in outlines)]
		runs = []			# palettes side by side go in one job
		for k in range(used_palettes):
			if runs and boss.palettes[k] == boss.palettes[k - 1] + 1:
				runs[-1][2] += 32
			else:
				runs.append([k * 32, boss.palettes[k] * 16, 32])
		if len(runs) > 2:
			sys.exit(f"boss {n}: palettes {boss.palettes}: more than two groups")
		runs += [[0, 0, 0]] * (2 - len(runs))
		starts = [layer_start(layer, p, map_of) for p in range(4)]
		begins = len(tables) + 1
		tables += [f"layer_{n}:", f"\t.word .loword(bodies_{n} - {32 * first_look}), .loword(jobs_{n})\t; LAYER_BODIES, LAYER_JOBS",
			f"\t.word {boss.part * 128}, {layer.rows * 64}, {2 * layer.places}\t; LAYER_PART, LAYER_ROWS, LAYER_PLACES",
			f"\t.word {shares[0] if shares else 0xFFFF}, ${vram_of(layer.first_sent):04X}\t; LAYER_SHARES, LAYER_SENT",
			"\t.word " + ", ".join(str(p * layer.rows * 8 if p < layer.places else 0) for p in range(4)) + "\t; LAYER_LINES",
			"\t.word " + ", ".join(starts) + "\t; LAYER_STARTS"]
		tables += [f"\t.word .loword({at['colours']} + {start}) - 1, {dest}, {size}\t; LAYER_RUN" for start, dest, size in runs]
		tables += [f"\t.word ^({at['colours']}), {'.loword(free_%d - 8)' % n if layer.free_at else 0}\t; LAYER_BANK, LAYER_FREE",
			f"\t.word {layer.empty[0]}, {layer.empty[1]}, .loword(outlines_{n} - {4 * first_look})\t; LAYER_EMPTY, LAYER_OUTLINES",
			"\t.word " + ", ".join(map(str, clear_box(boss, args.art))) + "\t; LAYER_CLEAR",
			f"\t.word .loword({at.get('shades', 0)}), ^({at.get('shades', 0)})\t; LAYER_SHADES",
			f"\t.word {f'.loword(strips_{n})' if layer.strips else 0}, {boss.row.y if boss.row else 0}, {boss.row.place[3] - boss.row.place[1] if boss.row else 0}\t; LAYER_EDGES, LAYER_ROW",
			f"\t.word .loword(opens_{n} - {8 * first_look}), {128 * boss.legs.part}, {boss.legs.by - boss.legs.at[0][0]}\t; LAYER_OPENS, LAYER_LEG" if opens else "\t.word 0, 0, 0\t; LAYER_OPENS, LAYER_LEG",
			f"\t.word .loword({at['feet']}), ^({at['feet']}) * $0101, {feet_line}\t; LAYER_FEET" if feet else "\t.word 0, 0, 0\t; LAYER_FEET"]
		layer_agrees(tables[begins:])
		if opens:
			tables += [f"opens_{n}:\t; for each row of bodies_{n}", "\t.word " + ", ".join(f".loword({at[opens[i, f]]}), ^({at[opens[i, f]]}) * $0101" if (i, f) in opens else "0, 0" for i in range(count) for f in range(2))]
		if layer.strips:
			tables.append(f"strips_{n}:\t; STRIP_LINE, STRIP_LINES, STRIP_MAP, STRIP_MAP_2, STRIP_ROW, STRIP_EDGE: with the row that stands on the floor, 0 = none does")
			for k, strip in enumerate(layer.strips):
				tables.append(f"\t.word {strip.y}, {8 * strip.rows}, {strip.lines[0]}, {strip.lines[1]}, " + (f".loword(strip_{n}_{k})" if len(strip.words) > 1 else "0") + f", {strip.edge}")
			tables.append("\t.word $FFFF")
			tables += [f"strip_{n}_{k}:\t; {strip.rows} rows of {strip.words[1].shape[1]} columns\n" + words(strip.words[1].ravel()) for k, strip in enumerate(layer.strips) if len(strip.words) > 1]
		layers[n] = f".loword(layer_{n})"
		if boss.under and layer.free_at:
			if cuts:
				sys.exit(f"{boss.name}: body.s, cut_wanted, knows the tables of one boss under his room, and there are some already")
			cuts = cut_tables(boss, layer, args.art)
		print(f"boss {n} {boss.name}: {count} bodies in {layer.body_count} pictures of {layer.rows} rows, {layer.places} at once; {len(layer.free_at)} free pictures; {len(layer.data)} tiles, {layer.bank} of them sent, "
			f"colours {[len(p) for p in layer.palettes]}, {sum(map(len, [*blobs, *own.values()]))} bytes, loading {sum(j[3] for j in jobs)} bytes in {len(jobs)} jobs")
	free = [BLOB] * ART_BANKS
	for size, name in sorted(pieces, reverse=True):
		bank = next((k for k, left in enumerate(free) if left >= size), None)
		if bank is None:
			sys.exit(f"the bodies do not fit into {ART_BANKS} pieces of {BLOB} bytes: {sorted(pieces)}")
		free[bank] -= size
		art += [f'.segment "BOSSART{bank}"', f".export {name} : far", f'{name}:\t.incbin "{name}.bin"']
	tables.append("boss_pictures:\t; for 2 * the boss: his list - 16")
	tables.append("\t.word " + ", ".join(f".loword({lists[n]} - 16)" if n in lists else "0" for n in range(BOSSES)))
	tables.append("boss_sets:\t; for 2 * the boss: the colours of his sprites (SETS_...), 0 = the room has them all")
	tables.append("\t.word " + ", ".join(sets.get(n, "0") for n in range(BOSSES)))
	tables.append("boss_layers:\t; for 2 * the boss: his layer, 0 = all of him is sprites")
	tables.append("\t.word " + ", ".join(layers.get(n, "0") for n in range(BOSSES)))
	tables.append("boss_comes:\t; for 2 * the boss: those of his sprites that the loader brings (SD_* of src/sprites/slots.inc, first state of part 0 in which he needs it), 0 = none")
	tables.append("\t.word " + ", ".join(f".loword({come_lists[n]})" if n in come_lists else "0" for n in range(BOSSES)))
	tables += cuts or [".export cut_blocks : far, cut_places : far", "cut_blocks = 0\t; no boss under his room has pictures that can be on his layer: nobody asks (picture.s, @free)", "cut_places = 0"]
	(args.out / "boss_looks.s").write_text("\n".join(dict.fromkeys(tables[:6])) + "\n" + "\n".join(unique_imports(tables[6:])) + "\n")
	(args.out / "boss_art.s").write_text("\n".join(art) + "\n")
	print(f"{sum(len(b.looks) for b in bosses)} looks of {len(bosses)} bosses, {sum(p[0] for p in pieces)} bytes of bodies")


def colour_sets(boss, rows, tables):
	"""The list for boss_colours. Out: its label, or 0 when the room has all of his colours and nothing flashes."""
	jobs = []
	for palette in range(8):
		there = np.flatnonzero((rows[0][palette] != rows[1][palette]) | (rows[1][palette] != rows[2][palette]))
		if len(there):
			first, last = int(there[0]), int(there[-1])
			jobs.append((palette, first, last - first + 1))
	if not jobs:
		return "0"
	n = boss.number
	size = sum(2 * count for _, _, count in jobs)
	tables.append(f"sets_{n}:\t.word {size} + {len(jobs)} * JOB_COST, PKT_FX - {len(jobs)} * JOB_BYTES + 1, {len(jobs)}\t; SETS_COST, SETS_LAST, SETS_COUNT")
	tables += [f"\t.word .loword(set_{n}_{palette}), {128 + 16 * palette + first}, {2 * count}" for palette, first, count in jobs]
	for palette, first, count in jobs:
		tables.append(f"set_{n}_{palette}:\t; the room's, the boss's, the flash's")
		tables += [words(row[palette, first:first + count]) for row in rows]
	print(f"boss {n} {boss.name}: sprites' colours: " + ", ".join(f"palette {p}, {f} to {f + c - 1}" for p, f, c in jobs) + f": {size} bytes")
	return f".loword(sets_{n})"


def unique_imports(lines):
	seen = set()
	for line in lines:
		if line.startswith(".import"):
			if line in seen:
				continue
			seen.add(line)
		yield line


if __name__ == "__main__":
	main()
