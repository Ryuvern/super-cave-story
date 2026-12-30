#!/usr/bin/env python3
# Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
"""Writes every picture of the game as code for each room: build/sprites/pictures_N.s, a bank each, rooms.s with what a room has to know,
sprite_tables.s with the first picture of each sprite in each room for the engine, and loads.s for the loader (loads.py)."""
import hashlib
import json
import math
import os
import random
import struct
import sys
from collections import defaultdict
from functools import lru_cache
from pathlib import Path

import numpy as np

import art
import classes
import cuts
import loads
import small
from classes import EFFECT, PLAYER, SHOT

SIZES = Path(__file__).with_name('sizes.txt')

LEFT, UP, NARROW = -16, 16, -8	# as in draw.inc
WIDEST = 24				# a large picture counts as near the screen up to here at least: ORDINARY_REACH in draw.inc
ZONE_W, ZONE_H = 232, 256
LOOP_SIZE, LOOP_ENTRY = 0x13C0, 7	# room for the loop in each bank with its doors (DRAW_LOOP in loop.inc takes a little less), and what it has more for each entry of the largest picture
MOST_BANKS = 8				# PICTURES0 to PICTURES7; the last one has the pictures of shots and trails (small.py)
EVERY_ONE = 4				# as in draw.inc
UNCLEAR = 100				# in a picture that is wider the bytes of x can mean two places at the left edge
FIRST_BANK = int(os.environ.get('FIRST_BANK', 'C1'), 16)		# where PICTURES0 lies; the others follow
STARTS, TURNS = 2, 200000			# for pack: more of them pack closer
MOST_STARTS = 12			# ... and so many before it takes a bank more: the cartridge has eight (src/join/link.py)
INSTEAD = {132: 195}		# {sprite: the one that a room has at its place}: Balrog is greenish in the Gum Room, and his types (9, 12) ask for 132 everywhere
PIXEL = 6				# ... and so many bytes it gives for one pixel less that a room with 60 objects has to ask about beside the screen
TOO_FULL = 0.6, 1.5, 4		# what a byte too many costs against one that is there twice. The dearer ones only when no start fits: a ninth bank has no place in the ROM


def slot_words(parts, cells, palette):
	"""The tile words of an object with a slot, less the word in r_tile. A slot of up to 8 cells lies in one row, a longer one begins in the first column."""
	big = [p for p in parts if p.size == 16]
	small = [p for p in parts if p.size == 8]
	where = art.in_slot(parts)[2]
	places = [(art.cell_tile(k), 0) for k in range(len(big))] + [where[p.word & ~art.FLIPS] for p in small]
	return [(place + (cells[p.word & ~art.FLIPS] & 0x0E00) - (palette << 9) + (p.word & art.FLIPS ^ flip)) & 0xFFFF for (place, flip), p in zip(places, big + small)]


@lru_cache(None)
def loader():
	return loads.Loads()


def limits(parts):
	"""Between which places in the zone a picture needs no care: x_low, x_high, y_low, y_high; 0 = no limit. And its corner."""
	if not parts:
		return (0, 0, 0, 0), (0, 0)
	left, right = min(p.x for p in parts) - LEFT, max(p.x for p in parts) - LEFT
	top = min(p.y for p in parts) - UP
	x_low = max(0, -left)
	x_high = 256 - right if 256 - right < ZONE_W or x_low and right - left > UNCLEAR else 0
	y_low = max(0, -32 - top)
	y_high = min((257 if p.size == 16 else 264) - UP - (p.y - UP) for p in parts)
	y_high = 0 if y_high >= ZONE_H else y_high
	if not x_high:			# x may be below 0, and then the byte of y is one less: also 255 for 0
		y_high = y_high - 1 if y_high else 255 if y_low else 0
	return (x_low, x_high, y_low, y_high), (left, top)


def usual_sizes():
	"""{room: the size that most sprites have in its fullest frames}, from sizes.txt. 16 for all others. A picture pays for its sprites of the other size: so a room
	where smoke of 8x8 fills the screen begins its frames with a table of 8x8 sprites, and only the 16x16 ones cost more."""
	rows = [line.split('\t') for line in SIZES.read_text().splitlines() if not line.startswith('#')]
	return defaultdict(lambda: 16, {int(r[0]): int(r[1]) for r in rows})


def marks(sizes, usual):
	"""The entries of a picture that are not of the usual size, as places from the last entry on. sizes: of the entries, the last one first."""
	return [k for k, size in enumerate(sizes) if size != usual][::-1]


def code(parts, words, slot, large, usual, cls):
	"""The lines of one picture, with NAME for its label. usual: the size that needs no mark. cls: its class for the line manager."""
	out = []
	count = len(parts)
	bounds, corner = limits(parts)
	if parts:
		count += 0x80 * (min(p.x for p in parts) >= NARROW) + 0x40 * (max(p.x for p in parts) <= 0)
	out.append(f'LARGE NAME, {cls}, {count}, {corner[0]}, {corner[1]}, ' + ', '.join(map(str, bounds)) if large else f'PICTURE NAME, {cls}, {count}')
	if not parts:
		return out + ['jmp nothing']
	if slot:
		out.append('ldx a:.loword(RECORDS) + r_tile,y')
	last, tile = 0, 0
	for k, (p, w) in enumerate(zip(parts, words)):
		place = ((p.y - UP) * 256 + p.x - LEFT) & 0xFFFF
		delta = f'${(place - last) & 0xFFFF:04X}'
		if slot:
			step = (w - tile + 0x8000) % 0x10000 - 0x8000
			out.append(f'FIRST_X {delta}' if k == 0 and step == 0 else f'ALSO_X {step}, {delta}')
		else:
			out.append(f'{"ALSO" if k else "FIRST"} ${w:04X}, {delta}')
		last, tile = place, w
	found = marks([p.size for p in reversed(parts)], usual)
	if found and len(parts) == 1 and usual == 16:
		return out + [f'DONE_SMALL {cls}']
	if found:
		out += [f'MARKS {0 if usual == 16 else 2}', *(f'MARK {place}' for place in found), 'MARKED']
	return out + [f'DONE {cls}, {len(parts)}']


def turning(lines, key):
	"""The same picture with its tiles wherever turns.s has put them"""
	assert lines[1] == 'ldx a:.loword(RECORDS) + r_tile,y'
	return [lines[0], f'TURN_PICTURE {key}', *lines[2:]]


SIZE = {'PICTURE': 2, 'TURN_PICTURE': 21, 'FIRST': 7, 'ALSO': 8, 'FIRST_X': 5, 'MARKS': 10, 'MARK': 4, 'MARKED': 2, 'DONE_SMALL': 3, 'jmp': 3, 'ldx': 3}


def size(lines):
	"""Bytes of a picture. The linker's map has the last word; this one only fills the banks."""
	n = 0
	for line in lines:
		op, *rest = line.replace(',', ' ').split()
		if op == 'LARGE':
			x_low, x_high, y_low, y_high = map(int, rest[5:])
			n += 14 + 2 * bool(x_low or x_high) + 5 * sum(map(bool, (x_low, x_high, y_low, y_high))) + 1 + 10 * (int(rest[2]) & 63 > EVERY_ONE)
		elif op == 'DONE':
			n += 3 if rest[1] == '1' else 5 + 3 * (rest[0] != '0')
		elif op == 'ALSO_X':
			step = int(rest[0])
			n += 6 + (abs(step) if abs(step) <= 4 else 10)
		else:
			n += SIZE[op]
	return n + n % 2		# each begins at an even address


def room_pictures(room, usual, classes, quick, slots, turned={}):
	"""The pictures of a room: {sprite: (large, [[lines for each way] for each frame])}. quick: {sprite: its slot} of those with one slot for all copies.
	turned: {sprite: loads.Turn} of those whose pictures turn."""
	out, flashes = {}, art.flash_palettes(room.number)
	for number, (kind, cells) in room.sprites.items():
		sprite = art.in_room(number, cells)
		slot = kind == art.SLOT
		palette = next(iter(cells.values())) >> 9 & 7
		pictures = [[art.from_middle(number, f, d, sprite) for d in range(sprite.ways)] for f in range(len(sprite.frames))]
		large = any(any(limits(p)[0]) for f in pictures for p in f)

		def words(parts, flash):
			if not slot:
				found = [art.tile_word(cells, q) for q in parts]
				return [w & 0xF1FF | flashes[number] << 9 for w in found] if flash and number in flashes else found
			found = slot_words(parts, cells, palette)
			if number in quick and not large:
				first = art.cell_tile(slots[quick[number]][2]) | palette << 9 | art.PRIORITY
				return [(first + w) & 0xFFFF for w in found]
			return found
		if number in turned and turned[number].thing == loads.HERS:		# no object has it: a shot's own pictures show it (small.py, hers). The table wants a line all the same
			out[number] = large, [[code(pictures[0][0], words(pictures[0][0], False), True, large, usual, classes[number])]]
			continue
		if number in turned:
			assert slot and not large, (room.number, number)
			out[number] = large, [[turning(code(p, words(p, way.flash), True, False, usual, classes[number]), turned[number].key_of[f, d]) for d, (p, way) in enumerate(zip(ps, ways))]
				for f, (ps, ways) in enumerate(zip(pictures, sprite.frames))]
			continue
		out[number] = large, [[code(p, words(p, way.flash), slot and (large or number not in quick), large, usual, classes[number]) for p, way in zip(f, ways)] for f, ways in zip(pictures, sprite.frames)]
	return out


# Sprites that lie in a weapon's cells but are smoke and sparks, not shots: NXEngine makes them as effects (caret.cpp, missilehitsmoke in
# ai/weapons/missile.cpp). They give way first, as all effects do.
WEAPON_EFFECTS = 'MISSILEHITSMOKE', 'FISHY', 'BUBBLE_BURST', 'SPUR_HIT'


def common_class(use, sprite):
	return PLAYER if sprite.name == 'MYCHAR' or use == art.OWN_GUN else SHOT if use and sprite.name not in WEAPON_EFFECTS else EFFECT


def common_pictures(usual):
	"""The same for what every room has: {(use, place, sprite): (large, ...)}."""
	out = {}
	for use, place, sprite, words in art.common():
		cls = common_class(use, sprite)
		parts = [[art.from_middle(sprite.id, f, d, sprite) for d in range(sprite.ways)] for f in range(len(sprite.frames))]
		large = any(any(limits(p)[0]) for f in parts for p in f)
		out[use, place, sprite.id] = large, [[code(p, w, False, large, usual, cls) for p, w in zip(f, g)] for f, g in zip(parts, words)]
	return out


def table_rows(pictures):
	"""Rows of two words, right and left. A sprite with four ways has two rows for each frame."""
	for f in pictures:
		for d in range(0, max(len(f), 2), 2):
			yield f[min(d, len(f) - 1)], f[min(d + 1, len(f) - 1)]


def reach(found):
	"""How far the pictures of these (sprite, its number) reach from the middle: across, down."""
	x = y = 0
	for sprite, number in found:
		for f in range(len(sprite.frames)):
			for d in range(sprite.ways):
				for p in art.from_middle(number, f, d, sprite):
					x, y = max(x, -p.x, p.x + p.size), max(y, -p.y, p.y + p.size)
	return max(x + 2, WIDEST), max(y + 2, WIDEST)


def of_reach(room, pictures):
	"""The same for the large pictures of a room"""
	return reach([(art.in_room(n, room.sprites[n][1]), n) for n, (large, _) in pictures.items() if large])


def table_bytes(pictures, doors=()):
	"""Bytes of the tables of these sprites in front of their pictures, with those of their doors"""
	return sum(4 + 4 * len(list(table_rows(found))) * (1 + (key in doors)) + 4 * (key in doors) for key, (_, found) in pictures.items())


class Bank:
	"""64 KB: the loop, the tables of ordinary sprites, those of sprites with large pictures, the pictures.

	A table has a row for each frame: the places of its two pictures, right and left. Two words are in front of it: what the loader knows of the sprite
	(0: it is always there) and how many rows there are. A sprite that comes and goes has a second table, its doors: all of them lead to the loader."""

	def __init__(self, fields):
		self.fields = fields		# whose records its loop reads: r = objects, c = Quote, his guns and shots
		self.code, self.tables, self.bytes, self.rooms = {}, ([], []), 0, []
		self.far = WIDEST, WIDEST	# how far its pictures reach

	def more(self, pictures, doors=()):
		new = {tuple(p) for _, found in pictures.values() for f in found for p in f}
		return sum(size(p) for p in new if p not in self.code) + table_bytes(pictures, doors)

	def add(self, pictures, name, known={}, doors={}):
		"""name(key) = the label of a sprite's first word; known[key]: what the loader knows of it; doors: {key: (label, slot that all copies share or None)}"""
		self.bytes += self.more(pictures, doors)
		for key, (large, found) in pictures.items():
			rows = [[f'p{self.code.setdefault(tuple(p), len(self.code))}' for p in row] for row in table_rows(found)]
			self.tables[large].append((name(key), known.get(key, '0'), rows))
			if key in doors:
				label, shared = doors[key]
				to = 'asleep_large' if large else 'asleep' if shared is None else f'shared_{shared}'
				self.tables[large].append((label, known[key], [[to, to]] * len(rows)))

	def write(self, k):
		number = FIRST_BANK + k
		most = max((int(lines[0].split(',')[2]) & 63 for lines in self.code), default=1)
		names = sorted({known for tables in self.tables for _, known, _ in tables} - {'0'})
		out = [f'; The pictures of {self.what()}. Made by pictures.py.', '.include "loop.inc"', f'.segment "PICTURES{k}"', f'.export object_{k} := first, large_{k}',
			'.import draw_objects_done'] + ['.import ' + ', '.join(f'{name} : far' for name in names[n:n + 12]) for n in range(0, len(names), 12)]
		out += [f'DRAW_LOOP ${number:02X}0000, {max(most, 2)}, "{self.fields}", {self.far[0]}, {self.far[1]}']
		shared = sorted({int(to[7:]) for tables in self.tables for _, _, rows in tables for row in rows for to in row if to.startswith('shared_')})
		out += [f'SHARED {n}' for n in shared]
		for large in range(2):
			out += [f'large_{k}:'] * large
			for name, known, rows in self.tables[large]:
				out += [f'.export {name} : far', '\t.word ' + ('0' if known == '0' else f'.loword({known})') + f', {len(rows)}', f'{name}:'] + [f'\t.addr {a}, {b}' for a, b in rows]
		for lines, label in self.code.items():
			out += [lines[0].replace('NAME', f'p{label}')] + ['\t' + line for line in lines[1:]]
		(art.OUT / f'pictures_{k}.s').write_text('\n'.join(out) + '\n')

	def what(self):
		return 'the rooms ' + ', '.join(map(str, self.rooms)) if self.rooms else 'Quote, his guns, shots and words'


def objects(name):
	"""How many objects the original's list of this room has"""
	return struct.unpack_from('<I', next(p for p in art.GAME.rglob('*.pxe') if p.stem.lower() == name.lower()).read_bytes(), 4)[0]


def pack(rooms):
	"""Which bank each room's pictures go to: {room: 0, 1, ...}, and how many banks. rooms: {room: ({picture: its bytes}, bytes of its tables, how far its pictures
	reach, how many objects it has)}. A picture that two rooms of a bank have is there once, and what is far for the loop there is far for all of its rooms, so those with a very large picture
	better share a bank. Rooms are moved from bank to bank until nothing is too large and nothing more can be saved, a few times from the beginning."""
	names = sorted(rooms)
	pictures = {p: k for k, p in enumerate(dict.fromkeys(p for r in names for p in rooms[r][0]))}
	size = np.array(list({p: bytes_ for r in names for p, bytes_ in rooms[r][0].items()}.values()), np.int64)
	has = [np.array([pictures[p] for p in rooms[r][0]], np.int64) for r in names]
	tables = [rooms[r][1] for r in names]
	limit = 0x10000 - LOOP_SIZE - LOOP_ENTRY * max(int(p[0].split(',')[2]) & 63 for p in pictures)

	# The answer takes a minute or more to find and hangs on what is given here alone, so it is kept: the same art gives the same banks in every build
	key = hashlib.sha1(repr((limit, [(r, list(rooms[r][0].items()), rooms[r][1:]) for r in names])).encode() + Path(__file__).read_bytes()).hexdigest()
	kept = art.PROJECT / f'build/sprites/packed/{key}.json'
	if kept.exists():
		place, count = json.loads(kept.read_text())
		return dict(zip(names, place)), count

	reaches = [rooms[r][2] for r in names]
	weights = [rooms[r][3] * len(names) / sum(room[3] for room in rooms.values()) for r in names]

	def over(full):
		return max(0, full - limit)

	def beyond(members):
		"""Pixels between what is far in a bank with these rooms and what would be far for each of them, all together; a room counts by its objects"""
		return sum(weights[n] * (most - own) for of_all in zip(*(reaches[n] for n in members)) for most in [max(of_all)] for n, own in zip(members, of_all))
	for count in range(max(1, -(-(int(size.sum()) + sum(tables)) // limit)), len(names) + 1):
		found = []
		for start in range(MOST_STARTS):
			dear = TOO_FULL[min(start // STARTS, len(TOO_FULL) - 1)]
			if found and start % STARTS == 0:
				break				# one of the milder ones did it
			dice = random.Random(start)
			place = [dice.randrange(count) for _ in names]
			uses, full = np.zeros((count, len(size)), np.int64), [0] * count
			for own, k, more in zip(has, place, tables):
				uses[k][own] += 1
				full[k] += more
			full = [f + int(size[u > 0].sum()) for f, u in zip(full, uses)]
			members = [{n for n, k in enumerate(place) if k == bank} for bank in range(count)]
			lost = [beyond(m) for m in members]
			for turn in range(TURNS):
				n, b = dice.randrange(len(names)), dice.randrange(count)
				a, own = place[n], has[n]
				if a == b:
					continue
				less = tables[n] + int(size[own[uses[a][own] == 1]].sum())
				more = tables[n] + int(size[own[uses[b][own] == 0]].sum())
				worse = dear * (over(full[a] - less) + over(full[b] + more) - over(full[a]) - over(full[b])) + more - less
				new = beyond(members[a] - {n}), beyond(members[b] | {n})
				worse += PIXEL * (sum(new) - lost[a] - lost[b])
				if worse <= 0 or dice.random() < math.exp(-worse / (1000 * (1 - turn / TURNS) ** 2 + 5)):
					uses[a][own] -= 1
					uses[b][own] += 1
					full[a] -= less
					full[b] += more
					lost[a], lost[b] = new
					members[a].remove(n)
					members[b].add(n)
					place[n] = b
			if not any(map(over, full)):
				found.append((sum(full) + PIXEL * sum(lost), place))
		if found:
			place = min(found)[1]
			kept.parent.mkdir(parents=True, exist_ok=True)
			own = kept.with_suffix(f'.{os.getpid()}')
			own.write_text(json.dumps([place, count]))
			own.replace(kept)
			return dict(zip(names, place)), count
	sys.exit('no bank is large enough')


def entries(pictures):
	"""(entries that every object of these has to find free, most entries of a picture). A large picture with more than the first asks for itself."""
	most = [max((int(p[0].split(',')[2]) & 63 for large, found in pictures.values() if large == kind for f in found for p in f), default=1) for kind in (False, True)]
	return max(most[0], min(most[1], EVERY_ONE)), max(most)


def block(label, k, found, most, usual, sprites):
	"""What the drawing has to know of a room (draw_begin) or of the pictures that are always there (draw_use). most: from entries()."""
	across, down = reach(found)
	return [f'.export {label}', f'{label}:', f'\t.byte {2 * (usual == 16)}, ${FIRST_BANK + k:02X}', f'\t.word .loword(object_{k}), .loword(large_{k}), {across}, {down}', f'\t.byte {4 * most[0]}, {4 * most[1]}', '\t.word '
		+ ('$AAAA' if usual == 16 else '0') + f', {len(sprites)}'] + [f'\t.word {n}, .loword({t})' for n, t in (sprites if isinstance(sprites, list) else [])]


def write_tables(tables):
	"""What the engine's room_pictures points at: for 2 * a sprite's number the first word of its table, 0 = the room has none."""
	most = max(n for found in tables.values() for n in found)
	names = sorted({name for found in tables.values() for name in found.values()})
	out = ['; For every room: the first picture of each sprite. Made by pictures.py.', '.p816'] + ['.import ' + ', '.join(f'{name} : far' for name in names[k:k + 12]) for k in range(0, len(names), 12)]
	for k, number in enumerate(sorted(tables)):
		out += [f'.segment "SPRITETABLES{k * 2 // len(tables)}"', f'.export table_{number} : far', f'table_{number}:'] + ['\t.word ' + ', '.join(f'.loword({tables[number][n]})' if n in tables[number] else '0' for n in range(first, min(first + 16, most + 1))) for first in range(0, most + 1, 16)]
	out += ['.segment "SPRITELOADS"', '.export SPRITE_TABLES : far', 'SPRITE_TABLES:'] + [f'\t.faraddr table_{n}' if n in tables else '\t.faraddr 0' for n in range(max(tables) + 1)]
	(art.OUT / 'sprite_tables.s').write_text('\n'.join(out) + '\n')


def common_name(usual, key):
	return 'c%d_%d_%d_%d' % (usual, *key)


def main():
	rooms = art.rooms()
	art.OUT.mkdir(parents=True, exist_ok=True)
	usual = usual_sizes()
	class_of = classes.read()
	# Bank 0: what is there in every room, once for each usual size
	first = Bank('c')
	common, common_large = {}, {}
	for s in (16, 8):
		common[s] = common_pictures(s)
		first.add(common[s], lambda key: common_name(s, key))
	common_large = [(sprite, sprite.id) for use, place, sprite, _ in art.common() if common[16][use, place, sprite.id][0]]
	first.far = reach(common_large)
	banks = [first]
	bank_of, blocks, tables = {}, [], {}
	loader = loads.Loads()
	partly = cuts.Cuts(loader)
	words = sum(len(list(table_rows(found))) * 2 for p in common.values() for _, found in p.values())
	of_room = {}
	for room in rooms:
		moves = room.number in loader.places
		quick = loader.quick(room.number) if moves else {}
		turned = loader.turn_keys(room.number) if moves else {}
		pictures = room_pictures(room, usual[room.number], class_of, quick, loader.slots(room.number) if moves else (), turned)
		comes = [n for n, (kind, _) in room.sprites.items() if kind != art.FIXED and n not in turned]
		known = {n: f's_{room.number}_{n % art.IN_SLOT}' for n in comes}
		doors = {n: (f'd{room.number}_{n % art.IN_SLOT}', None if pictures[n][0] else quick.get(n)) for n in comes if n + art.IN_SLOT not in room.sprites}
		of_room[room.number] = room, moves, pictures, known, doors
	in_bank, count = pack({n: ({tuple(p): size(p) for _, found in pictures.values() for f in found for p in f}, table_bytes(pictures, doors), of_reach(room, pictures), objects(room.name)) for n, (room, _, pictures, _, doors) in of_room.items()})
	banks += [Bank('r') for _ in range(count)]
	for number in sorted(of_room, key=lambda n: (in_bank[n], n)):
		room, moves, pictures, known, doors = of_room[number]
		k = in_bank[number] + 1
		banks[k].add(pictures, lambda n: f't{room.number}_{n}', known, doors)
		banks[k].rooms.append(room.number)
		words += sum(len(list(table_rows(found))) * 2 for _, found in pictures.values())
		sprites = {n: art.in_room(n, room.sprites[n][1]) for n in pictures}
		if moves:
			loader.room(room.number, sprites, FIRST_BANK + k, table_rows, {n: len(list(table_rows(found))) for n, (_, found) in pictures.items()})
		partly.room(room, quick, loader.slots(room.number) if moves else (), loader.items.get(room.number, {}))
		tables[room.number] = {n: f'd{room.number}_{n}' if kind != art.FIXED and n not in (loader.turn_keys(room.number) if moves else ()) else f't{room.number}_{n}' for n, (kind, _) in room.sprites.items() if n < art.IN_SLOT}
		for usually, here in INSTEAD.items():
			if here in tables[room.number]:
				assert usually not in tables[room.number], (room.number, usually, here)
				tables[room.number][usually] = tables[room.number][here]
		large = [n for n in pictures if pictures[n][0]]
		far = of_reach(room, pictures)
		banks[k].far = tuple(map(max, banks[k].far, far))
		most = entries(pictures)
		blocks += [f'.import large_{k}, object_{k}' if len(banks[k].rooms) == 1 else '', '.import ' + ', '.join(f't{room.number}_{n} : far' for n in pictures) if pictures else '']
		blocks += block(f'room_{room.number}', k, [(sprites[n], n) for n in large], most, usual[room.number], [(n, f't{room.number}_{n}') for n in sorted(pictures)])
		bank_of[room.number] = k
	text = ['; What pictures.py knows of every room. Made by it.', '; A block: the bits of a free entry, bank, loop, first large picture, reach across and down, 4 * the entries that every object has to find free, 4 * those of the largest picture, draw_usual, sprites, then for each',
		"; sprite its number and the first word of its table. The blocks common_16 and common_8 have three numbers for each: weapon and level (0 = always,", "; 255 = a gun) + $100 when it is in the slot's upper half, sprite, first word.",
		'.p816', '.include "draw.inc"', '.segment "DRAWROOMS"', '.export ROOM_PICTURES', 'ROOM_PICTURES:', '.import large_0, object_0']
	for s in (16, 8):
		text.append('.import ' + ', '.join(f'{common_name(s, key)} : far' for key in common[s]))
		text += block(f'common_{s}', 0, common_large, entries(common[s]), s, common[s])[:6]
		text += [f'\t.word {use + 256 * place}, {number}, .loword({common_name(s, (use, place, number))})' for use, place, number in common[s]]
	where = ['; For each room its block: what draw_begin takes (room_draws)', '.export ROOM_BLOCKS : far', 'ROOM_BLOCKS:'] + [f'\t.word .loword(room_{n})' if n in bank_of else '\t.word 0' for n in range(max(bank_of) + 1)]
	# A block says in which bank its pictures are. The linker's file puts them there: when it does not, the drawing would jump into other data
	where += [f'.assert ^object_{k} = ${FIRST_BANK + k:02X}, lderror, "PICTURES{k} has to be in bank ${FIRST_BANK + k:02X}"' for k in range(len(banks))]
	(art.OUT / 'rooms.s').write_text('\n'.join(filter(None, text + blocks + where)) + '\n\t.byte $FF\n')
	found = small.write(loader, usual, FIRST_BANK + MOST_BANKS - 1, f'PICTURES{MOST_BANKS - 1}')
	loader.write()
	partly.write()
	write_tables(tables)
	for k, bank in enumerate(banks):
		bank.write(k)
		print(f'bank {FIRST_BANK + k:02X}: {bank.what() if k == 0 else f"{len(bank.rooms)} rooms"}, {len(bank.code)} pictures, {bank.bytes} bytes; they reach {bank.far[0]} pixels across, {bank.far[1]} down')
	if len(banks) > MOST_BANKS - 1:
		sys.exit(f'{len(banks)} banks of pictures, and the linker has {MOST_BANKS - 1} segments for them (src/join/link.py)')
	for k in range(len(banks), MOST_BANKS):		# not what an older state wrote there
		(art.OUT / f'pictures_{k}.s').write_text('; No room needs this bank\n')
	(art.OUT / 'pictures.json').write_text(json.dumps(dict(banks=len(banks))))		# src/join/build.sh reads it
	print(f'effects: {found["effects"][0]} pictures, {found["effects"][1]} bytes with their tables; numbers without a picture in tools/art: {found["numbers"]}')
	pictures = [lines for b in banks for lines in b.code]
	print(f'{words} words in tables, {len(pictures)} pictures, {sum(int(p[0].split(",")[2]) & 63 for p in pictures)} entries, {sum(p[0].startswith("LARGE") for p in pictures)} large pictures, '
		f'{sum(b.bytes for b in banks)} bytes and {len(banks)} loops')


if __name__ == '__main__':
	main()
