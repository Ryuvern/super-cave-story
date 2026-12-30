# Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
"""Reads what tools/art made: every frame of every sprite, and where each room has its cells. Used by all tools here."""
import os
import struct
import sys
from collections import namedtuple
from functools import lru_cache
from glob import glob
from pathlib import Path

PROJECT = Path(__file__).resolve().parents[2]
ART = Path(os.environ.get('ART', PROJECT / 'build/room/art'))		# the art that places.txt goes with
OUT = Path(os.environ.get('DRAWING_OUT', PROJECT / 'build/sprites'))
GAME = Path(os.environ.get('GAME', PROJECT / 'build/original/game'))		# the original freeware game
MIDDLES = Path(os.environ.get('MIDDLES', PROJECT / 'tools/original/places/middles.txt'))

FIXED, NEAR, SLOT = range(3)		# loaded with the room; loaded near the screen; the object has a slot
PRIORITY = 2 << 12			# in front of the layers 2 and 3, as the game draws objects
IN_FRONT = 3 << 12			# in front of the level's blocks, too: effects and rising numbers, which the original draws behind its blocks in front
FLIPS = 0xC000
BIG_CELL = 0x2000			# in a cell word: 16x16
SECOND = 0x1000				# ... its colours are the second group (the sky dragon)
IN_SLOT = 1000				# added to the number of a sprite that is loaded near the screen: its pictures for when it has a slot instead
QUARTERS = 0, 1, 16, 17			# tiles of a cell, for pieces of 8x8

Part = namedtuple('Part', 'x y size word')		# x, y from the frame's corner; word as in frames.bin
Frame = namedtuple('Frame', 'w h parts flash', defaults=(False,))	# flash: drawn with the colours of a flash
Sprite = namedtuple('Sprite', 'id name frames ways use palette')	# frames: a list of `ways` Frames each; use: 0, or the weapon and level it is for
Room = namedtuple('Room', 'number name sprites slots')	# sprites: id -> (kind, {cell word: tile word})


# NXEngine's sprite table, as tools/art reads it.
@lru_cache(None)
def sheet():
	sys.path.append(str(PROJECT / 'tools/art'))
	from common import sprite_table
	return sprite_table()


# {number: its Sprites}. Shots have more than one: each weapon has cells of its own, with its colours, for the same frames.
@lru_cache(None)
def all_sprites():
	data = (ART / 'sprites/frames.bin').read_bytes()
	raw = (ART / 'sprites/pointers.bin').read_bytes()
	pointers = struct.unpack('<%dI' % (len(raw) // 4), raw)
	index = (ART / 'sprites/sprites.idx').read_bytes()

	def frame(at):
		big, small, w, h = struct.unpack_from('<4B', data, at)
		flash, big = big >= 128, big & 127
		return Frame(w, h, tuple(Part(x, y, 16 if k < big else 8, word) for k in range(big + small)
			for x, y, word in [struct.unpack_from('<hhH', data, at + 4 + 6 * k)]), flash)
	names = {s.id: s.name[4:] for s in sheet()}
	out = {}
	for at in range(0, len(index), 10):
		number, first, _, frames, ways, palette, use = struct.unpack_from('<HHHBBBB', index, at)
		pictures = [[frame(pointers[first + f * ways + d]) for d in range(ways)] for f in range(frames)]
		if ways == 4:			# the rolling block (330): the original's object looks to the right or to the left, NXEngine's also up and down. A frame has one row in the tables
			pictures, ways = [f[:2] for f in pictures], 2
		if ways == 1 and any(right != left for right, left, *_ in middles().get(number, ())):
			pictures, ways = [f * 2 for f in pictures], 2			# one picture for both directions, but not at the same place
		pictures += [pictures[f] for f, _, _ in BESIDE.get(number, ())]
		out.setdefault(number, []).append(Sprite(number, names[number], pictures, ways, use, palette))
	return out


# Frames that stand at another place for a moment: {sprite: [(frame, so many pixels to the right, so many lower)]}. They come behind its others.
# 438: a bute that stops falling (323) gets the box of one that flies a step before its picture, so the original shows the old one 4 pixels lower in that step.
# 390: the original divides the place of a picture's corner by 512 and drops what is left. In front of the room's upper or left edge the corner is less than 0, so there it goes
# towards the room: a small core (282) that flies past half above the ceiling stands a pixel lower, one at the left edge a pixel further to the right. +3: lower, +6: to the right, +9: both
BESIDE = {438: [(0, 0, 4)], 390: [(f, right, down) for right, down in ((0, 1), (1, 0), (1, 1)) for f in range(3)]}


@lru_cache(None)
def sprites():
	return {number: found[0] for number, found in all_sprites().items()}


# {(group, index): colour} of a sprite: group 1 is the second palette of the sky dragon
@lru_cache(None)
def entries(number):
	index, data = (ART / 'sprites/sprites.idx').read_bytes(), (ART / 'sprites/colours.bin').read_bytes()
	where = min((use, place) for n, _, place, _, _, _, use in struct.iter_unpack('<HHHBBBB', index) if n == number)[1]	# without a weapon, if there is such a record
	count, = struct.unpack_from('<H', data, where)
	return {(i >> 8, i & 15): colour for i, colour, _ in (struct.unpack_from('<3H', data, where + 2 + 6 * k) for k in range(count))}


@lru_cache(None)
def changing_colours(number):
	"""{place in the console's palette memory: colour} of a gun or a rising word: the colours that no room has, because the next gun or word puts others there"""
	sprite = sprites()[number]
	rooms = {struct.unpack('<128H', path.read_bytes()) for path in (ART / 'rooms').glob('*/obj.pal')}
	assert rooms and sprite.palette < 8, number
	places = {128 + 16 * sprite.palette + index: colour for (_, index), colour in entries(number).items()}
	return {place: colour for place, colour in places.items() if any(room[place - 128] != colour for room in rooms)}


@lru_cache(None)
def used_by_cell(word):
	"""The indices of its palette that a cell uses"""
	size = 128 if word & BIG_CELL else 32
	with open(ART / f'sprites/cells{"16" if size == 128 else "8"}.chr', 'rb') as file:
		file.seek((word & 0xFFF) * size)
		data = file.read(size)
	return {sum((data[t + 2 * y + (plane & 1) + 8 * (plane & 2)] >> x & 1) << plane for plane in range(4)) for t in range(0, size, 32) for y in range(8) for x in range(8)} - {0}


def colours_in(room, number):
	"""{place in the console's palette memory: colour} that a sprite needs in this room"""
	(kind, cells), known, out = room.sprites[number], entries(number % IN_SLOT), {}
	for cell, word in cells.items():
		for index in used_by_cell(cell):
			key = int(bool(cell & SECOND)), index
			if key in known or kind != FIXED:		# a shot has a record for each weapon: those colours come with the weapon
				out[128 + 16 * (word >> 9 & 7) + index] = known[key]
	return out


@lru_cache(None)
def first_colours(number):
	"""The room's eight palettes as they are at the door"""
	return struct.unpack('<128H', next((ART / 'rooms').glob(f'{number:02d}_*/obj.pal')).read_bytes())


@lru_cache(None)
def shared_places(number):
	"""The places of a room's palettes in which not all of its sprites want the same colour: {sprite: {place: colour}}. In a room where sprites come and go,
	two that are never seen together may share them; the loader sends the colours with the sprite"""
	room = next(r for r in rooms() if r.number == number)
	wanted = {n: colours_in(room, n) for n in room.sprites}
	at_first = first_colours(number)
	shared = {place for mine in wanted.values() for place, colour in mine.items() if at_first[place - 128] != colour}
	shared |= set(dark_colours(number))		# whoever shares it sends its own again
	out = {n: {place: colour for place, colour in mine.items() if place in shared} for n, mine in wanted.items()}
	assert not any(mine for n, mine in out.items() if room.sprites[n][0] == FIXED), (number, 'a sprite that is always there shares colours')
	return {n: mine for n, mine in out.items() if mine}


# Sprites with a picture in the colours of a flash that share places of a palette with others of their room. A boss's colours are the work of boss_colours
# (src/bosses/picture.s), plain ones and those of the flash: a list of the loader would put the plain ones over the flash.
BOSS_FLASHES = {28: 196}			# Balfrog


def flash_entries(number):
	"""The indices of its palette that a sprite changes in a flash, none when no picture of it is drawn that way"""
	index, colours = (ART / 'sprites/sprites.idx').read_bytes(), (ART / 'sprites/colours.bin').read_bytes()
	frames, pointers = (ART / 'sprites/frames.bin').read_bytes(), (ART / 'sprites/pointers.bin').read_bytes()
	first, where, count, ways = min((use, first, place, count, ways) for n, first, place, count, ways, _, use in struct.iter_unpack('<HHHBBBB', index) if n == number)[1:]
	if not any(frames[struct.unpack_from('<I', pointers, 4 * k)[0]] & 0x80 for k in range(first, first + count * ways)):
		return set()
	many, = struct.unpack_from('<H', colours, where)
	return {i & 15 for i, plain, flash in (struct.unpack_from('<3H', colours, where + 2 + 6 * k) for k in range(many)) if plain != flash}


@lru_cache(None)
def flash_palettes(number):
	"""{sprite: the palette of its flashing frames} of a room that has the colours of a flash in a palette of its own (tools/art/palettes.py, SECOND)"""
	return dict(struct.iter_unpack('<HH', next((ART / 'rooms').glob(f'{number:02d}_*/flashes.bin')).read_bytes()))


@lru_cache(None)
def dark_colours(number):
	"""{place in the console's palette memory: colour} that the pictures in the colours of a flash (flash_palettes) want otherwise than the room's palettes have it. turns.s sends them
	when an object shows such a picture for the first time (DARK_ASKED): the small cores beside the Undead Core, in whose palette Misery has a colour of hers"""
	index, colours, at_first, out = (ART / 'sprites/sprites.idx').read_bytes(), (ART / 'sprites/colours.bin').read_bytes(), first_colours(number), {}
	for n, palette in flash_palettes(number).items():
		where = min((use, place) for m, _, place, _, _, _, use in struct.iter_unpack('<HHHBBBB', index) if m == n)[1]
		many, = struct.unpack_from('<H', colours, where)
		for i, plain, flash in (struct.unpack_from('<3H', colours, where + 2 + 6 * k) for k in range(many)):
			if plain != flash and at_first[16 * palette + (i & 15)] != flash:
				out[128 + 16 * palette + (i & 15)] = flash
	return out


@lru_cache(None)
def sent_by_boss(number):
	"""The sprites of a room whose shared colours boss_colours sends, so that the loader has none to send for them"""
	shared = shared_places(number)
	flashing = {n for n in shared if n < IN_SLOT and flash_entries(n)}
	assert flashing <= {BOSS_FLASHES.get(number)}, (number, 'a sprite with a flash shares colours', flashing)
	if number not in BOSS_FLASHES:
		return set()
	boss = shared[BOSS_FLASHES[number]]
	changed = {place for place in boss if place & 15 in flash_entries(BOSS_FLASHES[number])}
	out = {n for n, mine in shared.items() if changed & set(mine)}
	assert all(boss.get(place, colour) == colour for n in out for place, colour in shared[n].items()), (number, 'not the boss\'s colours')
	return out


# The one of them whose cells a room has.
def in_room(number, cells):
	return next(s for s in all_sprites()[number % IN_SLOT] if all(p.word & ~FLIPS in cells for f in s.frames for x in f for p in x.parts))


@lru_cache(None)
def written():
	"""The rooms as tools/art wrote them: what comes and goes has no tiles yet"""
	return rooms(False)


@lru_cache(None)
def rooms(placed=True):
	import places
	own, out = places.read() if placed else {}, []
	for folder in sorted(glob(str(ART / 'rooms/*'))):
		data = open(folder + '/sprites.bin', 'rb').read()
		count, = struct.unpack_from('<H', data)
		at, found = 2, {}
		for _ in range(count):
			number, kind, _, cells = struct.unpack_from('<HBBH', data, at)
			found[number] = kind, dict(struct.unpack_from('<HH', data, at + 6 + 4 * k) for k in range(cells))
			at += 6 + 4 * cells
		data = open(folder + '/slots.bin', 'rb').read()
		slots = [struct.unpack_from('<HBB', data, 4 + 4 * k) for k in range(struct.unpack_from('<H', data)[0])]
		number, name = Path(folder).name.split('_', 1)
		# sprites.bin gives those that are loaded near the screen no tiles; places.txt does
		mine = own.get(int(number), {})
		in_slots = {n for s in mine.get('slot', ()) for n in s[5]}
		for sprite, (cells, rest) in mine.get('near', {}).items():
			kind, words = found[sprite]
			assert kind != FIXED, 'places.txt is older than the art'
			if kind == SLOT:			# met in larger numbers than there are slots
				words = {w: word & 0x0E00 for w, word in words.items()}
			if sprite in in_slots:
				found[sprite + IN_SLOT] = SLOT, words
			big = [w for w in words if w & BIG_CELL]
			small = [w for w in words if not w & BIG_CELL]
			tile = {w: cell_tile(c) for w, c in zip(big, cells)}
			tiles = [cell_tile(c) + q for c in cells[len(big):] for q in QUARTERS] + rest
			tile.update(zip(small, tiles, strict=True))
			found[sprite] = NEAR, {w: words[w] | tile[w] for w in words}
		out.append(Room(int(number), name, found, slots))
	return out


# The tile word of a part in a room: the cell may be there as a mirrored copy.
def tile_word(cells, part):
	return (cells[part.word & ~FLIPS] ^ part.word & FLIPS) | PRIORITY


# Where the middle of an object is, from the upper left corner of each frame: {sprite: [((x, y) facing right, (x, y) facing left, both again) of each frame]}.
# Measured in the original, which draws a picture by the box of its object and not by a point of the picture.
@lru_cache(None)
def middles():
	out = {}
	for line in MIDDLES.read_text().splitlines():
		if line and not line.startswith('#'):
			number, _, frames, rx, ry, _, lx, ly, _ = line.split()
			first, _, last = frames.partition('-')
			found = out.setdefault(int(number), [])
			assert len(found) == int(first), f'{MIDDLES}: {line}'
			found += [((int(rx), int(ry)), (int(lx), int(ly))) * 2] * (int(last or first) - int(first) + 1)		# twice: one sprite has four ways
	for number, some in BESIDE.items():
		out[number] += [tuple((x - right, y - down) for x, y in out[number][f]) for f, right, down in some]
	return out


REVERSED = bytes(int(f'{k:08b}'[::-1], 2) for k in range(256))


def flipped(tile, flip):
	"""The 32 bytes of a tile, mirrored: flip as in a tile word"""
	if flip & 0x4000:
		tile = tile.translate(REVERSED)
	if flip & 0x8000:
		tile = b''.join(tile[k ^ 14:(k ^ 14) + 2] for k in range(0, 32, 2))
	return tile


@lru_cache(None)
def cell_files():
	return [(ART / f'sprites/{n}.chr').read_bytes() for n in ('cells16', 'cells8')]


def tiles_of(word):
	"""The tiles of a cell: four for 16x16, or one"""
	at, big = word & 0xFFF, bool(word & BIG_CELL)
	return [cell_files()[0][at * 128 + k:at * 128 + k + 32] for k in range(0, 128, 32)] if big else [cell_files()[1][at * 32:at * 32 + 32]]


def in_slot(parts):
	"""What a slot has to hold for these parts: the cells of 16x16, one after the other, and behind them those of 8x8. Each of those is there once, and
	not at all when it is a quarter of a large one. And where each word is: {word: (tile from the slot's first one on, how it is mirrored there)}."""
	big = [p.word & ~FLIPS for p in parts if p.size == 16]
	quarters = {}
	for k, w in enumerate(big):
		for q, tile in zip(QUARTERS, tiles_of(w)):
			for flip in (0, 0x4000, 0x8000, 0xC000):
				quarters.setdefault(flipped(tile, flip), (cell_tile(k) + q, flip))
	small, where = [], {}
	for w in dict.fromkeys(p.word & ~FLIPS for p in parts if p.size == 8):
		tile, = tiles_of(w)
		if tile in quarters:
			where[w] = quarters[tile]
		else:
			where[w] = cell_tile(len(big) + len(small) // 4) + QUARTERS[len(small) % 4], 0
			small.append(w)
	return big, small, where


# A frame's parts as (x, y, size, word), measured from the object's middle.
def from_middle(number, f, d, sprite=None):
	number %= IN_SLOT
	mx, my = middles()[number][f][d]
	return [Part(p.x - mx, p.y - my, p.size, p.word) for p in (sprite or sprites()[number]).frames[f][d].parts]


# Cells of what is always there while the game is played, and the pictures that use them.
QUOTE_CELL, GUN_CELL, WORD_CELL, SHOTS_CELL, SHOTS_CELLS = 0, 1, 2, 5, 14
MIDDLE_MOST = 7			# a weapon with so many cells may lie in the middle of the slot, too, between two others (weapon.s)
WORDS = 'LEVELUP', 'LEVELDOWN', 'EMPTY'
OWN_GUN = 255


def cell_tile(c):
	return (c >> 3) * 32 + (c & 7) * 2


def middle_of(cells):
	"""The first cell in the slot of a weapon with so many when it lies between two others, 0 = it is too large for that"""
	return (SHOTS_CELLS - cells) // 2 if cells <= MIDDLE_MOST else 0


# The pictures of Quote, his gun, the rising words, and the shots of every weapon and level: a list of (use, place, Sprite,
# [[tile words of each way] of each frame]). The shots are there twice, from the first cell of their slot on and up to its last
# one, and with `middle` a third time between the two when they are few enough, so that several weapons can be in memory together.
@lru_cache(None)
def common(middle=False):		# middle: also the third place of the weapons that have one
	def placed(sprite, at):		# at(part) -> tile number
		return [[[at(way, k) | way.parts[k].word & FLIPS | PRIORITY | sprite.palette << 9 for k in range(len(way.parts))] for way in f] for f in sprite.frames]

	def one_frame(cell):		# the frame is sent to its cells when it is shown
		def at(way, k):
			big = sum(p.size == 16 for p in way.parts)
			return cell_tile(cell + k) if k < big else cell_tile(cell + big + (k - big) // 4) + (0, 1, 16, 17)[(k - big) % 4]
		return at
	out, weapons = [], {}
	for found in all_sprites().values():
		for s in found:
			if s.name == 'MYCHAR':
				out.append((0, 0, s, placed(s, one_frame(QUOTE_CELL))))
			elif s.name in WORDS:
				out.append((0, 0, s, placed(s, one_frame(WORD_CELL))))
			elif s.use == OWN_GUN:
				out.append((s.use, 0, s, placed(s, one_frame(GUN_CELL))))
			elif s.use:
				weapons.setdefault(s.use, []).append(s)
	for use, shots in sorted(weapons.items()):
		parts = {(p.size, p.word & ~FLIPS) for s in shots for f in s.frames for way in f for p in way.parts}
		big, small = sorted(w for size, w in parts if size == 16), sorted(w for size, w in parts if size == 8)
		cells = len(big) + (len(small) + 3) // 4
		assert cells <= SHOTS_CELLS, use
		for place, first in enumerate((SHOTS_CELL, SHOTS_CELL + SHOTS_CELLS - cells, *[SHOTS_CELL + middle_of(cells)] * (middle and middle_of(cells) > 0))):
			tile = {w: cell_tile(first + k) for k, w in enumerate(big)}
			tile.update({w: cell_tile(first + len(big) + k // 4) + (0, 1, 16, 17)[k % 4] for k, w in enumerate(small)})
			for s in shots:
				assert s.palette < 8
				out.append((use, place, s, placed(s, lambda way, k: tile[way.parts[k].word & ~FLIPS])))
	return out
