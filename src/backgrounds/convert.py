# Cave Story for the SNES, by Ryuvern, 2027. Licence: GPLv3, see LICENCES.md
"""Makes the data of the moving backgrounds from ART's files (build/room/art) and the original's pictures. src/colour/convert.py calls `write`, which writes

  back_data.s	what the game needs: a record for each of the 95 rooms (backgrounds.inc), pictures, maps, water, clouds
  *.bin		the pictures, maps and colours that it names
  fit.txt	where everything lies in video memory, and whether it fits

All of it comes from the original game, so it lies below build/, which Git leaves out.
"""
import sys
from pathlib import Path

import numpy as np

HERE = Path(__file__).resolve().parent
ROOT = HERE.parents[1]
sys.dont_write_bytecode = True
sys.path[:0] = [str(HERE), str(ROOT / 'tools/art'), str(ROOT / 'tools/colour'), str(ROOT / 'src/bosses')]
import clouds as K
import original as O
import stages as S
from under_rooms import under_rooms

ART = ROOT / 'build/room/art'
ROOMS = 95

# Places in video memory, as in backgrounds.inc
BG1_CHR, BG2_CHR, BG1_MAP, BG2_MAP = 0x0000, 0x2000, 0x3C00, 0x3800
WIDE_CHR, WIDE_MAP, LONG_MAP = 0x7000, 0x1C00, 0x2400
TEXT_CHR, TEXT_MAP = 0x6000, 0x2C00
WATER_ROW, WATER_ROWS, WATER_TILE, WATER_PALETTE = 45, 11, 219, 4
TEXT_FRONT = 0x2000
# Rooms with a boss whose body is on layer 2 (src/bosses/body.s). His tiles are at $7000 and behind the
# room's own picture, his map of 64 x 32 entries is at $3400. So layer 2 counts its tiles from $7000 on here, where the picture's have
# numbers from 768 on, and the picture's map lies behind the level's tiles. Without a picture layer 2 is his at any time and stands on his map's
# empty half, the right one: this converter clears it
BOSS_ROOMS = {39, 47, 68, 82, 85, 87}
UNDER_ROOMS = under_rooms()		# ... and here the room is layer 2 and the boss layer 1, behind all blocks and in front of the decoration
assert UNDER_ROOMS <= BOSS_ROOMS
BOSS_MAP, BOSS_CHR, BOSS_PICTURE_MAP, BOSS_PICTURE_TILES = 0x3400, 0x7000, 0x1C00, 768
UP_VRAM, UP_CGRAM = 0x80, 0x00

FIXED, HALF, FULL, WATER, NONE, LEFT, SKY, SKY_STILL, CLOUDS_UP, CLOUDS_LEFT = range(10)
FALL, E_SKY, BALLO1 = K.FALL, K.E_SKY, 87
CLEAR_COLOUR = 0x1000			# (0, 0, 32): with it the original fills the screen first
SCREEN_H, SKY_H = 224, 240
CURRENT_KINDS = {k | m for k in range(0x80, 0x84) for m in (0, 0x20)}

# Between the original's picture of 320 x 240 and ours of 256 x 224: ours is its middle
CROP_X, CROP_Y = 32, 8
# The room's first block begins 8 pixels left of the original's place 0
HALF_BLOCK = 8


def words(*values):
	return np.asarray(values if len(values) != 1 else values[0]).astype('<u2').tobytes()


def planar(tile, planes=4):
	out = bytearray()
	for pair in range(0, planes, 2):
		for row in tile:
			for plane in (pair, pair + 1):
				out.append(sum((int(p) >> plane & 1) << 7 - x for x, p in enumerate(row)))
	return bytes(out)


class Tiles:
	"""Collects different 8x8 tiles; mirrored ones count as the same."""

	def __init__(self, planes=4, first=()):
		self.planes, self.known, self.list = planes, {}, []
		for t in first:
			self.entry(t)

	def entry(self, tile):
		for bits, t in ((0, tile), (0x4000, tile[:, ::-1]), (0x8000, tile[::-1]), (0xC000, tile[::-1, ::-1])):
			n = self.known.get(t.tobytes())
			if n is not None:
				return n | bits
		self.known[tile.tobytes()] = len(self.list)
		self.list.append(tile.copy())
		return len(self.list) - 1

	def entries(self, art, first=0, bits=0):
		h, w = art.shape
		return np.array([[self.entry(art[y:y + 8, x:x + 8]) + first | bits for x in range(0, w, 8)] for y in range(0, h, 8)])

	def data(self):
		return b''.join(planar(t, self.planes) for t in self.list)


def tile_map(grid):
	"""A map of 32 or 64 columns and rows, screen by screen as the picture unit wants it."""
	h, w = grid.shape
	return b''.join(words(grid[y:y + 32, x:x + 32]) for y in range(0, h, 32) for x in range(0, w, 32))


def indexed(art, colours):
	"""Colour numbers 1, 2, ... for the colours in the list, 0 where the picture is clear."""
	out = np.zeros(art.shape, np.uint8)
	for n, c in enumerate(colours, 1):
		out[art == c] = n
	assert ((out == 0) == (art == O.CLEAR)).all(), 'a colour is missing in the palette'
	return out


class Files:
	"""Data files, each once, in banks of 64 KB: a transfer cannot cross their borders."""

	def __init__(self, folder, banks):
		self.folder, self.banks = folder, banks
		self.known, self.used, self.text = {}, dict.fromkeys(banks, 0), {b: [] for b in banks}

	def add(self, name, data):
		key = bytes(data)
		if key in self.known:
			return self.known[key]
		bank = next(b for b in self.banks if self.used[b] + len(key) <= 0x10000)
		self.used[bank] += len(key)
		(self.folder / f'{name}.bin').write_bytes(key)
		self.text[bank].append(f'{name}:\t.incbin "{name}.bin"')
		self.known[key] = name
		return name

	def lines(self):
		return [line for b in self.banks if self.text[b] for line in [f'.segment "PICTURES{b:X}"'] + self.text[b]]


def job_lines(jobs):
	out = []
	for name, kind, dest, size in jobs:
		out += [f'\t.word .loword({name})', f'\t.byte ^{name}, ${kind:02X}', f'\t.word ${dest:04X}, {size}']
	return out


# ---------------------------------------------------------------- the pictures

def art_folder(stage):
	return next((ART / 'rooms').glob(f'{stage:02d}_*'))


def read(stage, name):
	return (art_folder(stage) / name).read_bytes()


def one_colour(stage):
	"""The colour of a picture that has only one."""
	name = stage.background
	art = O.image(f'{name}.pbm', keyed=False)
	colours = np.unique(art)
	return int(colours[0]) if len(colours) == 1 else None


def water_data():
	"""The Core's water for the text layer: 32 lines with the surface over the body, then the body alone. The picture is 32
	pixels wide; the original puts it at every 32nd pixel, counted from its place 0."""
	art = O.image('bkWater.pbm')
	body, surface = art[16:48], art[:16]
	first = body.copy()
	first[:16][surface != O.CLEAR] = surface[surface != O.CLEAR]
	colours = sorted(set(np.unique(art).tolist()) - {O.CLEAR})
	assert len(colours) == 3, colours
	tiles = Tiles(2)
	columns = np.concatenate([first] + [body] * 4)[:WATER_ROWS * 8]
	columns = np.roll(np.tile(columns, 8), HALF_BLOCK, axis=1)		# the text layer's column 0 = the room's pixel 0
	grid = tiles.entries(indexed(columns, colours), WATER_TILE, TEXT_FRONT | WATER_PALETTE << 10)
	return tiles, tile_map(grid), colours


# Rooms of one screen where the camera stands: where our picture begins in the original's, which is 320 x 240 pixels of the room from its corner on
STANDS = K.STANDS


def cloud_data():
	"""The ending's clouds (clouds.py). For Fall ('up') and e_Sky ('left'): the tiles of all three layers; for Fall the rows and screens as they come, for e_Sky the maps."""
	art, out = K.art(), {}
	tiles = {room: Tiles(2, [np.zeros((8, 8), np.uint8)]) for room in ('up', 'left')}

	def entries(room, size, field, front=K.FRONT):
		return tiles[room].entries(indexed(field, K.COLOURS[size]), 0, front[size] << 13)
	out['rise'], out['fly'], out['left'] = [], [], []
	for size in range(K.LAYERS):
		field, starts = K.rise_field(size, art[size])
		out['rise'].append((entries('up', size, field, K.RISE_FRONT), starts))
		field = K.fly_field(size, art[size])
		out['fly'].append((np.split(entries('up', size, field), field.shape[1] // 256, 1), K.fly_order(field)))
		grid = entries('left', size, K.left_field(size, art[size]))
		if size < 2:			# the screens 0 and 1, below them 2 and 1 for the second half of the way
			first, second, third = np.split(grid, 3, 1)
			grid = np.block([[first, second], [third, second]])
		out['left'].append(grid)
	out['tiles'] = tiles
	return out


def cloud_lists(clouds, pictures, empty):
	"""What the game sends while Fall is shown: the rows of the clouds that rise, the screens of those that fly. Lines for back_data.s. Tile 0 and so entry 0 is empty,
	but an empty entry has the bit for the front, too: it is the same to look at, and so one empty row and one empty screen are enough."""
	def words_of(grid):
		return words(np.where(grid & 0x3FF, grid, 0).ravel())
	rows, order, lists, begins, ends = {bytes(64): 0}, [bytes(64)], [], [], []
	for size, (grid, (starts, first)) in enumerate(clouds['rise']):
		assert first >= K.RISE_FIRST, f'size {size}: a cloud is on the screen before the list begins'
		begins.append(2 * len(lists))
		for n in range(K.RISE_FIRST, len(grid)):
			row = words_of(grid[n])
			if row not in rows:
				rows[row] = len(order)
				order.append(row)
			lists.append(64 * rows[row] | (n in starts))
		lists.append(1)				# behind the last cloud: an empty row, and none goes on
		ends.append(2 * len(lists))
	assert len(order) <= 512, f'{len(order)} different rows'
	out = [f'back_rise_from:\t.word {", ".join(map(str, begins))}\t; of each size: where its rows begin in back_rise_list, a word each: 64 * its number in back_rise_rows, + 1 when no cloud goes on from the row above',
		f'back_rise_end:\t.word {", ".join(map(str, ends))}\t; ... and the place behind them, where the play begins again']
	firsts, agains, lasts, table = [], [], [], []
	for size, (screens, (order_, again)) in enumerate(clouds['fly']):
		assert not (screens[0] & 0x3FF).any()
		label = f'back_fly_{size + 1}'
		table.append(f'{label}:')
		for n in range(1, len(screens)):
			data = words_of(screens[n])
			assert len(data) == K.FLY_ROWS * 64
			name = pictures.add(f'back_fly_{size + 1}_{n}', data) if any(data) else empty
			table += [f'\t.word .loword({name}), ^{name}']
		firsts.append(label)
		agains.append(f'{label} + {4 * (again - 1)}')
		lasts.append(f'{label} + {4 * (len(screens) - 1)}')
	out += [f'{name}:\t.word {", ".join(one)}' for name, one in (('back_fly_first', firsts), ('back_fly_again', agains), ('back_fly_end', lasts))] + table
	names = pictures.add('back_rise_rows', b''.join(order)), pictures.add('back_rise_list', words(lists))
	assert names == ('back_rise_rows', 'back_rise_list')
	return ['.export back_rise_from, back_rise_end, back_fly_first, back_fly_again, back_fly_end', '.export back_rise_rows : far, back_rise_list : far'], out


# ---------------------------------------------------------------- moving water (currents)

def current_frames(directions, width):
	"""16 pictures of the moving water, one pixel each: both rows of tiles for all directions of a room, side by side.
	The original moves its part of the sheet; the picture repeats after 16 pixels."""
	sheet = O.image('Caret.pbm')
	part = sheet[0x30:0x50, 0xE0:0x100]
	assert (part[:16, :16] == part[16:, :16]).all() and (part[:16, :16] == part[:16, 16:]).all(), 'the picture does not repeat'
	out = []
	for phase in range(16):
		cells = [part[y:y + 16, x:x + 16] for y, x in
			[((0, phase), (phase, 0), (0, 16 - phase), (16 - phase, 0))[d] for d in directions]]
		out.append(np.concatenate(cells, 1))
	return out


def currents_of(stage, room):
	"""Directions and first tile of the moving water in a room, or None."""
	kinds = S.attributes(stage.tileset)
	remap, entry = np.frombuffer(read(stage.id, 'remap.bin'), np.uint8), np.frombuffer(read(stage.id, 'entry.bin'), '<u2')
	found = {}
	for n in np.unique(S.blocks(stage)):
		if kinds[n] in CURRENT_KINDS:
			found[int(kinds[n]) & 3] = int(entry[remap[n]])
	if not found:
		return None
	first = min(found)
	numbers = [found[d] & 0x3FF for d in sorted(found)]
	assert numbers == [numbers[0] + 2 * i for i in range(len(numbers))], 'their tiles are not side by side'
	palette = np.frombuffer(read(stage.id, 'bg.pal'), '<u2').reshape(8, 16)[found[first] >> 10 & 7]
	return sorted(found), numbers[0], palette


# ---------------------------------------------------------------- everything

class Repainted:
	"""A picture in other colour numbers, for the colour effects: tiles = [(data, first number)], counted from the place of the picture's tiles on,
	grid = map entries of the picture, [height, width] in tiles, colours = [(words, first colour)] that never change. kind: another kind of room."""

	def __init__(self, tiles=(), grid=None, colours=(), kind=None):
		self.tiles, self.grid, self.colours, self.kind = tiles, grid, colours, kind

	def map(self, wide):
		"""Bytes of a map of 32 x 32 entries, 64 x 32 (wide = 1) or, for a sky, 64 x 64 with the lower half 32 columns further on (wide = 2)."""
		h, w = self.grid.shape
		assert wide == 2 or 32 % h == 0, 'the picture does not repeat within its map'
		assert wide or 32 % w == 0, 'the picture does not repeat within its map'
		y, x = np.mgrid[0:64 if wide == 2 else 32, 0:64 if wide else 32]
		return tile_map(self.grid[y % 32 % h, (x + y // 32 * 32) % w])


def write(out, repaint):
	"""Everything into the folder `out`. repaint(stage): None, or the room's picture as Repainted."""
	stages = O.stages()
	pictures, moving = Files(out, range(4)), Files(out, range(4, 16))
	text, fit = [], []
	records = []
	empty_map = pictures.add('back_empty', bytes(2048 + 2 * K.FLY_ROW * 32))
	water_tiles, water_map, water_colours = water_data()
	clouds = cloud_data()
	cloud_exports, cloud_text = cloud_lists(clouds, pictures, empty_map)
	text += cloud_text
	currents = {}
	largest_level = 0

	for stage in S.stages():
		number, kind = stage.id, stage.scroll
		name = f'{number:02d}'
		level = read(number, 'bg1.chr')
		colour, screen = CLEAR_COLOUR, (0x19, BG1_MAP >> 8, BG2_MAP >> 8, BG2_CHR >> 12 << 4)
		x = y = sink = 0
		jobs = []
		plain = one_colour(stage) if kind not in (WATER, NONE) else None
		if kind not in (WATER, NONE) and plain is None and not (art_folder(number) / 'bg2.chr').exists():
			assert number == BALLO1, stage	# ART has drawn the picture into the level's blocks: layer 2 is the boss's
			kind = NONE
		mine = repaint(stage)
		if mine and mine.kind is not None:
			kind, plain = mine.kind, None
		if number == FALL:
			kind = CLOUDS_UP
		elif number == E_SKY:
			kind = CLOUDS_LEFT
		if kind in (CLOUDS_UP, CLOUDS_LEFT):
			colour = plain
			up = kind == CLOUDS_UP
			tiles = clouds['tiles']['up' if up else 'left']
			chars = tiles.data()
			assert len(tiles.list) <= 512, f'{len(tiles.list)} tiles of clouds'
			jobs = [(pictures.add(f'back_clouds_{"up" if up else "left"}', chars), UP_VRAM, K.TILES, len(chars))]
			if up:
				maps, size = K.RISE_MAPS, 2
				jobs += [(empty_map, UP_VRAM, place, K.RISE_FIRST * 64) for place in K.RISE_MAPS]		# what is on the screen when the room begins; all other rows are written before they are seen
				first, last = K.FLY_ROW * 32, (K.FLY_ROW + K.FLY_ROWS) * 32
				for place, (screens, _) in zip(K.FLY_MAPS, clouds['fly']):		# an empty screen, and beside it the first one with clouds
					data = words(np.where(screens[1] & 0x3FF, screens[1], 0).ravel())
					jobs += [(empty_map, UP_VRAM, place, 2048 + 2 * first), (pictures.add('back_fly', data) if any(data) else empty_map, UP_VRAM, place + 0x400 + first, len(data)),
						(empty_map, UP_VRAM, place + 0x400 + last, 2048 - 2 * last)]
				assert sum(size + 88 for _, _, _, size in jobs) < 26500, 'the gradient has its place in the same packet, 32,000 bytes: see sh_refused'
			else:
				maps, size = K.LEFT_MAPS, 3
				for layer, grid in enumerate(clouds['left']):		# in pieces: half of them are empty or there twice, and the cartridge has each once
					data = tile_map(np.where(grid & 0x3FF, grid, 0))
					for k in range(0, len(data), 2048):
						piece = data[k:k + 2048]
						jobs.append((pictures.add(f'back_clouds_left{layer + 1}_map_{k // 2048}', piece) if any(piece) else empty_map, UP_VRAM, maps[layer] + k // 2, 2048))
			screen = 0x00, TEXT_MAP >> 8 | 2, maps[0] >> 8 | size, TEXT_CHR >> 12 | K.TILES >> 12 << 4		# mode 0: layer 1 is the text's, layer 2 the largest clouds'
			fit.append(f'{number:2d} {stage.file:8} clouds on three layers: {len(tiles.list)} tiles')
			jobs += [(pictures.add(f'back_clouds_colours_{first}', words(colours)), UP_CGRAM, first, 2 * len(colours)) for first, colours in zip(K.FIRST_COLOUR, K.COLOURS)]
		elif kind in (WATER, NONE) or plain is not None:
			# No picture: an empty map on layer 2, so that nobody has to switch the layer off
			if plain is not None:
				colour = plain
			kind = WATER if kind == WATER else NONE
			jobs = [(empty_map, UP_VRAM, BG2_CHR, 32), (empty_map, UP_VRAM, BG2_MAP, 2048)]
			if mine and mine.tiles:		# a pattern of one tile for a gradient
				assert number not in BOSS_ROOMS and len(mine.tiles) == 1, stage
				data = mine.map(0)
				jobs = [(pictures.add('back_pattern', mine.tiles[0][0]), UP_VRAM, BG2_CHR, len(mine.tiles[0][0])),
					(pictures.add('back_pattern_map', data), UP_VRAM, BG2_MAP, len(data))]
			if kind == WATER:
				chars = water_tiles.data()
				assert WATER_TILE + len(water_tiles.list) <= 235, f'{len(water_tiles.list)} tiles of water'		# the word "Saving" has the next ones (src/ui/convert/saving.py)
				jobs += [(pictures.add('back_water_tiles', chars), UP_VRAM, TEXT_CHR + WATER_TILE * 8, len(chars)),
					(pictures.add('back_water_map', water_map), UP_VRAM, TEXT_MAP + WATER_ROW * 32, len(water_map)),
					(pictures.add('back_water_colours', words(water_colours)), UP_CGRAM, WATER_PALETTE * 4 + 1, 6)]
				fit.append(f'{number:2d} {stage.file:8} water: {len(water_tiles.list)} tiles of the text layer from {WATER_TILE} on')
		else:
			chars, grid = read(number, 'bg2.chr'), read(number, 'bg2.map')
			parts, look = [(chars, 0)], ''
			if mine:
				parts, look = mine.tiles, f'_{name}'
				grid = mine.map(2 if kind in (SKY, SKY_STILL) else int(len(grid) == 4096))
				jobs = [(pictures.add(f'back_colours_{name}_{first}', data), UP_CGRAM, first, len(data)) for data, first in mine.colours]
			if kind in (SKY, SKY_STILL):
				far = b'' if mine else read(number, 'bg2_far.map')
				tiles_at = [(data, (WIDE_CHR + n * 16) & 0x7FFF) for data, n in parts]		# (numbers from 256 on lie at the start of video memory)
				lowest = min(at for data, at in tiles_at)
				assert len(level) <= min(WIDE_MAP, lowest) * 2 and all(at >= WIDE_CHR and len(data) <= 0x2000 or at < WIDE_CHR and at * 2 + len(data) <= WIDE_MAP * 2
					for data, at in tiles_at), 'the sky does not fit'
				screen = 0x19, BG1_MAP >> 8, WIDE_MAP >> 8 | 3, WIDE_CHR >> 12 << 4
				data = grid + far
				jobs += [(pictures.add(f'back_sky_{stage.background}{look}' + '_more' * (at < WIDE_CHR), part), UP_VRAM, at, len(part)) for part, at in tiles_at]
				jobs.append((pictures.add(f'back_sky_{stage.background}{look}_map', data), UP_VRAM, WIDE_MAP, len(data)))
				# The moon must be on the screen: BkMoon has it at 256-287, BkFog at 73-104
				x = 64 if 'moon' in stage.background.lower() else 16
				width, height = S.blocks(stage).shape[::-1]
				way = height * 16 - 240				# how far the camera can go up and down (cam_max_y - 8)
				sink = -(-(16 << 16) // way) if way >= 33 else 0
				fit.append(f'{number:2d} {stage.file:8} sky: {len(chars) // 32} tiles at $7000, map $1C00-$2BFF, level to '
					f'${len(level) // 2 - 1:04X}; the camera has {way} lines, the sky sinks {sink / 65536:.4f} for each')
			else:
				(chars, first), = parts
				assert first == 0
				if len(grid) == 4096:
					assert len(chars) <= (LONG_MAP - BG2_CHR) * 2
					screen = 0x19, BG1_MAP >> 8, LONG_MAP >> 8 | 1, BG2_CHR >> 12 << 4
					place = LONG_MAP
				else:
					assert len(chars) <= 0x1800
					place = BG2_MAP
				label = f'back_{stage.background}{look}_map'
				if kind == FULL:	# the picture begins with the original's place 0, 8 pixels after our room's edge: the map does it
					assert len(grid) == 2048
					grid = words(np.roll(np.frombuffer(grid, '<u2').reshape(32, 32), (1, 1), (0, 1)).ravel())
					label += '_room'
				jobs += [(pictures.add(f'back_{stage.background}{look}', chars), UP_VRAM, BG2_CHR, len(chars)),
					(pictures.add(label, grid), UP_VRAM, place, len(grid))]
				if kind == HALF and number in STANDS:		# half as far as the room is reckoned from the middle of the original's picture, and it is not there
					assert S.blocks(stage).shape == (16, 21), stage
					kind = FIXED
				if kind in (FIXED, LEFT):
					x, y = STANDS.get(number, (CROP_X, CROP_Y))
		if number in BOSS_ROOMS:
			own = [k for k, job in enumerate(jobs) if job[1:3] == (UP_VRAM, BG2_MAP)]
			assert len(own) == 1 and jobs[own[0]][3] == 2048 and sink == 0, stage
			if kind in (WATER, NONE):
				screen = screen[0], screen[1], BOSS_MAP >> 8 | 1, BOSS_CHR >> 12 << 4
				x, y = 256, 0
				if number in UNDER_ROOMS:		# large blocks on layer 2 (BGMODE), and both layers' places change over
					screen = 0x29, screen[2], screen[1], BOSS_CHR >> 12 | BG1_CHR >> 12 << 4
				jobs = [(empty_map, UP_VRAM, BOSS_CHR, 32) if job[1:3] == (UP_VRAM, BG2_CHR) else job for job in jobs]
			else:
				assert len(level) <= BOSS_PICTURE_MAP * 2 and number not in UNDER_ROOMS, stage		# layer 1 has no place for a picture of the room's own
				screen = screen[0], screen[1], BOSS_PICTURE_MAP >> 8, BOSS_CHR >> 12 << 4
				high = words(np.frombuffer(grid, '<u2') + BOSS_PICTURE_TILES)
				jobs[own[0]] = pictures.add(label + '_boss', high), UP_VRAM, BOSS_PICTURE_MAP, len(high)
			fit.append(f'{number:2d} {stage.file:8} a boss on layer {1 if number in UNDER_ROOMS else 2}: his map at $3400, its tiles from $7000 on'
				+ ('' if kind in (WATER, NONE) else f'; the picture\'s map at ${BOSS_PICTURE_MAP:04X}'))
		if mine and kind == NONE and not mine.tiles:	# the effects have layer 2: their light (src/colour)
			jobs = jobs[:1]
		largest_level = max(largest_level, len(level))

		# Moving water in the level
		found = currents_of(stage, None)
		current_label = '0'
		if found:
			directions, tile, palette = found
			frames = current_frames(directions, 16)
			colours = palette[1:].tolist()
			upper, lower = [], []
			data = b''
			for frame in frames:
				index = np.zeros(frame.shape, np.uint8)
				for n, c in enumerate(palette.tolist()):
					if n and c:
						index[frame == c] = n
				assert ((index == 0) == (frame == O.CLEAR)).all(), 'colours of the moving water'
				for row in (0, 8):
					data += b''.join(planar(index[row:row + 8, k:k + 8]) for k in range(0, frame.shape[1], 8))
			current_label = f'current_{name}'
			size = len(data) // 32
			file = moving.add(f'back_current_{"".join(map(str, directions))}', data)
			text += [f'current_{name}:\t.word .loword({file})', f'\t.byte ^{file}, $80', f'\t.word ${tile * 16:04X}, {size}']
			fit.append(f'{number:2d} {stage.file:8} moving water: directions {directions}, tiles from {tile} on, 2 x {size} bytes a frame')

		job_label = f'jobs_{name}'
		text += [f'{job_label}:', f'\t.word {len(jobs)}'] + job_lines(jobs)
		records += [f'back_{name}:\t.word {kind} * 2', '\t.byte ' + ', '.join(f'${b:02X}' for b in screen),
			f'\t.word ${colour:04X}, .loword({x}), .loword({y}), {sink}, {job_label}, {current_label}']

	numbers = range(ROOMS)
	head = ['; Made by src/backgrounds/convert.py from the original game. Not for Git.', '.include "platform.inc"']
	(out / 'back_data.s').write_text('\n'.join(head + ['.export back_records'] + cloud_exports + ['.segment "RODATA"',
		'back_records:\t; the record of each stage'] + ['\t.addr ' + ', '.join(f'back_{n:02d}' for n in numbers[k:k + 10]) for k in range(0, ROOMS, 10)]
		+ records + text + pictures.lines()) + '\n')
	with open(out / 'back_data.s', 'a') as f:
		f.write(''.join(f'.import {line.split(":")[0]} : far\n' for line in sorted(line for lines in moving.text.values() for line in lines)))

	fit.append(f'pictures of all backgrounds: {sum(pictures.used.values())} bytes; the largest level: {largest_level // 32} tiles')
	(out / 'fit.txt').write_text('\n'.join(fit) + '\n')
	print('\n'.join(fit))
