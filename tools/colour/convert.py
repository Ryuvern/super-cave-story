# Cave Story for the SNES, by Ryuvern, 2027. Licence: GPLv3, see LICENCES.md
"""What a room's colour effects lie on: the tiles and maps of layer 2, the palettes of a light that changes, the table of the water. For src/colour/convert.py,
which takes it through parts.py.
"""
import numpy as np

import art as A
import lights as L
import original as O
import picture as Q
import water as T

# VRAM, word addresses
BG2_CHR, BG2_MAP, WIDE_MAP = 0x2000, 0x3800, 0x7000
VIEW_ROWS = 16
RUN_ROWS = 7				# an entry of an HDMA table holds 127 lines at most
LINES_BYTES = 4352			# room for the table of lines in work RAM (colour.inc)
LIGHT_PALETTE = 32			# bytes
# What a gradient hangs on, for each other effect: colour.s, "works"
WORKS = {'NONE': ('NONE', 'SCREEN', 'HALF', 'FULL', 'PLAIN'), 'WATER': ('NONE', 'SCREEN', 'HALF', 'FULL', 'PLAIN'), 'SURFACE': ('SURFACE',),
	'LIGHT': ('NONE',)}
FRONT = 0x2000				# priority bit of a map entry

LEVEL, PICTURE, TEXT, OBJ, BACKDROP, SUBTRACT, ON_SUB = 1, 2, 4, 0x10, 0x20, 0x80, 2
CH_LINES, CH_WINDOW = 0x40, 0x80


def planar(tile, planes):
	"""An 8 x 8 tile of colour numbers as SNES bit planes."""
	out = bytearray()
	for pair in range(0, planes, 2):
		for row in tile:
			for plane in (pair, pair + 1):
				out.append(sum((int(p) >> plane & 1) << 7 - x for x, p in enumerate(row)))
	return bytes(out)


# Tiles of layer 2, counted from BG2_CHR: 192, then the text layer's map, then 64 more. The skies with a moon need more. There layer 2
# counts from 0, and what the level leaves free of the first 512 tiles follows
TILES = [*range(192), *range(320, 384)]
SKY_BASE = BG2_CHR >> 4
SKY_TILES = [SKY_BASE + n for n in TILES] + [*range(320, SKY_BASE)]


class Tiles:
	"""Collects different 8 x 8 tiles; mirrored ones count as the same."""

	def __init__(self, first=(), numbers=TILES):
		self.known, self.list, self.numbers = {}, [], numbers
		for t in first:
			self.entry(t)

	def entry(self, tile):
		"""Map entry bits (number and mirroring) for a tile."""
		for bits, t in ((0, tile), (0x4000, tile[:, ::-1]), (0x8000, tile[::-1]), (0xC000, tile[::-1, ::-1])):
			n = self.known.get(t.tobytes())
			if n is not None:
				return n | bits
		if len(self.list) == len(self.numbers):
			raise SystemExit(f'more than {len(self.list)} different tiles on layer 2')
		n = self.known[tile.tobytes()] = self.numbers[len(self.list)]
		self.list.append(tile.copy())
		return n

	def entries(self, art, bits):
		h, w = art.shape
		return np.array([[self.entry(art[y:y + 8, x:x + 8]) | bits for x in range(0, w, 8)] for y in range(0, h, 8)])

	def painted(self, numbers):
		"""The same for colour numbers of the whole palette memory: each tile with its own palette."""
		h, w = numbers.shape
		pal = (numbers >> 4).reshape(h // 8, 8, w // 8, 8).max((1, 3))
		if (numbers >> 4 != pal.repeat(8, 0).repeat(8, 1)).any() or not (numbers & 15).all():
			raise SystemExit('a tile of layer 2 with two palettes, or with a hole')
		return self.entries((numbers & 15).astype(np.uint8), 0) | pal << 10

	def jobs(self):
		"""(data, place) for each run of tiles."""
		out = []
		for n, tile in zip(self.numbers, self.list):
			at = (BG2_CHR if self.numbers is TILES else 0) + n * 16
			if not out or out[-1][1] + len(out[-1][0]) // 2 != at:
				out.append((bytearray(), at))
			out[-1][0].extend(planar(tile, 4))
		return [(bytes(data), at) for data, at in out]


def words(a):
	return np.asarray(a).astype('<u2').tobytes()


def tile_map(grid):
	"""A map of 32 or 64 columns and rows, screen by screen as the picture unit wants it."""
	h, w = grid.shape
	return b''.join(words(grid[y:y + 32, x:x + 32]) for y in range(0, h, 32) for x in range(0, w, 32))


class Labels:
	"""Small tables in the effects' own bank. Equal ones get one label."""

	def __init__(self):
		self.known, self.text = {}, []

	def add(self, name, lines):
		lines = tuple(lines)
		if lines not in self.known:
			self.known[lines] = name
			self.text += [f'{name}:', *lines]
		return self.known[lines]


def word_line(values):
	return '\t.word ' + ', '.join(f'${int(v):04X}' for v in values)


def layer_2(room, profile):
	"""Layer 2 of a stage: ([(data, place)], BG2SC and BG12NBA for it). In a room with a water level it is layer 1."""
	pal = A.PAL_PICTURE << 10
	narrow, wide = BG2_MAP >> 8, WIDE_MAP >> 8
	if profile.darkness:
		# The light stands in the first quarter of a map of 512 x 512 pixels; the other three are dark, so that no second light
		# comes in at the opposite edge of the screen
		tiles = Tiles([np.full((8, 8), T.DARKEST, np.uint8)])
		grid = np.full((64, 64), pal)
		grid[:32, :32] = tiles.entries(T.dark_map().astype(np.uint8), pal)
		return tiles.jobs() + [(tile_map(grid), WIDE_MAP)], wide | 3
	if profile.lamps:
		tiles = Tiles([np.zeros((8, 8), np.uint8)])
		part = tiles.entries(L.light_of(room).numbers, pal)
		grid = np.full((32 if part.shape[0] <= 32 else 64, 64), pal)		# most rooms are 32 tiles high
		grid[:part.shape[0], :part.shape[1]] = part
		return tiles.jobs() + [(tile_map(grid), WIDE_MAP)], wide | (1 if len(grid) == 32 else 3)
	if room.front_water is not None:		# 28 empty rows, the surface, then a pattern of 32 lines
		tiles = Tiles([np.zeros((8, 8), np.uint8)])
		art = tiles.entries(room.front_water, pal | FRONT)
		art[(art & 0x3FF) == 0] = 0
		grid = np.zeros((64, 32), int)
		for y, row in enumerate([0, 1, 4, 5] + [2, 3, 4, 5] * 8):
			grid[28 + y] = np.tile(art[row], 8)
		return tiles.jobs() + [(tile_map(grid), WIDE_MAP)], wide | 2
	painted = Q.of(room, profile)
	if painted.numbers is None:
		return [], narrow
	sky = profile.moon is not None
	if sky and (room.folder / 'bg1.chr').stat().st_size > SKY_TILES[len(TILES)] * 32:
		raise SystemExit(f'{room.stage.file}: the tiles of level and sky overlap')
	tiles = Tiles(numbers=SKY_TILES if sky else TILES)
	art = tiles.painted(painted.numbers)
	h, w = art.shape
	if room.bands:			# the picture from its first column in the upper half, from column 32 in the lower half
		grid = np.stack([art[y % 32 % h, (np.arange(64) + y // 32 * 32) % w] for y in range(64)])
		return tiles.jobs() + [(tile_map(grid), WIDE_MAP)], wide | 3
	if 32 % h:
		raise SystemExit(f'{room.stage.file}: a picture {h * 8} pixels high does not repeat within the map')
	if 32 % w:				# Gard, 48 pixels wide: a map of 64 columns reaches as far as the camera does
		if room.camera_limits()[0] // (2 if room.scroll == O.SCROLL_HALF else 1) + 256 > 512:
			raise SystemExit(f'{room.stage.file}: its picture does not reach the edge of the room')
		grid = art[np.arange(32) % h][:, np.arange(64) % w]
		return tiles.jobs() + [(tile_map(grid), WIDE_MAP)], wide | 1
	return tiles.jobs() + [(tile_map(np.tile(art, (32 // h, 32 // w))), BG2_MAP)], narrow


def channels_of(word):
	return word & 31, word >> 5 & 31, word >> 10 & 31


def light_palettes(light, colours):
	"""A set for each level of the light that comes and goes, level n at place n ^ 1: the palettes of its steps. colours(step, level): one palette."""
	return b''.join(words(colours(step, n ^ 1)) for n in range(L.levels_of(light) + 1) for step in range(L.steps_of(light)))


def water_table(room, labels, name):
	"""The map cut into runs of rows with the same water, and one word per map row: the address of its run (colour.s:water_window)."""
	rows = T.map_spans(room)
	for row in rows:
		most = max(sum(a * 16 - cam <= 255 and b * 16 + 15 - cam >= 0 for a, b in row) for cam in range(8, max(8, room.camera_limits()[0]) + 1))
		if most > T.MOST_SPANS:
			raise SystemExit(f'{room.stage.file}: {most} spans of water in one row of a view')
	rows = rows + [[]] * (max(len(rows) + 1, VIEW_ROWS) - len(rows))		# a view may reach a row below the map
	starts = [y for y, row in enumerate(rows) if y == 0 or row != rows[y - 1]]
	starts = [y for a, b in zip(starts, starts[1:] + [len(rows)]) for y in range(a, b, RUN_ROWS)]
	following, runs = '0', {}
	for a, b in reversed([*zip(starts, starts[1:] + [len(rows)])]):		# (from below: each names the next one)
		spans = [v for left, right in rows[a] for v in (left * 16, right * 16 + 15)]
		following = runs[a] = labels.add(f'{name}_water_{a}', [f'\t.word {b * 16}, .loword({following})', word_line([*spans, 0xFFFF])])
	return labels.add(f'{name}_water', [f'\t.addr {runs[max(a for a in starts if a <= y)]}' for y in range(room.h)])
