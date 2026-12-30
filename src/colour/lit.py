# Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
"""Light of lamps in rooms whose layer 2 shows a picture: on the level's own blocks.

In some rooms the light is a picture on layer 2 that the screen adds to the level (tools/colour/lights.py). Where that layer has a picture of its own, the blocks in the light get
copies in background palettes 5 to 7, which no room without a boss uses. Each colour of these palettes stands for "this colour of the level in this ring of the light", so
the light flickers, goes out or is switched off by new colours alone. The rings, their colours and how they move are those of lights.py.

convert.py makes the palettes of it, tools/data/pack.py the blocks (lit.json).

A copy has a block number of its own that the room does not use, with the attribute of the block it was copied from: to walls, water, shots and the map it is the same block. What a script
changes, what breaks and what flows gets no copy.
"""
import json
import random
import re
from collections import Counter
from dataclasses import dataclass
from functools import lru_cache
from pathlib import Path

import numpy as np

from parts import A, B, L, O

ROOMS = {			# stage: the lamps whose light its blocks show
	1: ('screen', 'field'),		# Pens1 and Pens2, Arthur's house
	2: ('field',),			# Eggs
	6: ('fire',),			# Weed: Chako's hearth behind the small window. No block is left for its teleporter
	8: ('fire',),			# Chako
	10: ('field',),			# Sand
	24: ('screen', 'field'),
	43: ('field',),			# MazeB
	45: ('field',),			# MazeM
	49: ('field',),			# Eggs2
	73: ('screen',),		# Pixel, the cabin of the Waterway
}
FEW = {n: (('screen', 3, (1, 2, 4)), ('field', 1, (1, 1, 3))) for n in (1, 24)}		# (lamp, rings, colour). Two lights on a wall of five colours: with five rings each the 45 colours do
			# not suffice: a block loses rings that the next one has, and the light ends at the blocks' edges
IDEAS = dict(screen='computers', field='field')		# their words in lights.py, MORE
FIRST, COUNT = 5, 3		# palettes
SHADES = 15
MOST_BLOCKS = 128		# pictures of blocks in video memory
BREAKABLE = {0x43, 0x63}	# tools/art/rooms.py
TRIES = 60			# of the search for the palettes


@dataclass
class Lit:
	"""light: lights.py's. numbers: {new number of a block: (the block it is a copy of, its picture, its palette 0-2)}. places: {(column, row): new number}. pictures: colour numbers 1-15,
	16 x 16 each. shades: for each palette [(colour of the level, number in light's picture)] from colour 1 on. columns: the first and the last with light. left: how much of the light is not shown,
	because the store of blocks was full: (part of all, blocks)."""
	light: object
	numbers: dict
	places: dict
	pictures: list
	shades: list
	columns: tuple
	left: tuple

	def colours(self, step=0, level=None, shines=True):
		"""The 48 colours of palettes 5 to 7 in one of the light's steps. level: as L.colours_at's. shines: False = the blocks as they are without any light."""
		add = [channels(word) if shines else (0, 0, 0) for word in L.colours_at(self.light, step, level)]
		out = []
		for own in self.shades:
			row = [O.word([min(31, a + b) for a, b in zip(channels(word), add[n])]) for word, n in own]
			out += [0] + row + [0] * (SHADES - len(row))
		return out


def channels(word):
	return word & 31, word >> 5 & 31, word >> 10 & 31


def whole(cells):
	"""An array of blocks [h, w, 16, 16] as one picture."""
	h, w = cells.shape[:2]
	return cells.swapaxes(1, 2).reshape(h * 16, w * 16)


def scripted(room):
	"""A mask of the blocks that a script changes."""
	out = np.zeros(room.numbers.shape, bool)
	for x, y in re.findall(r'<[CS]MP(\d{4}).(\d{4})', A.script_text(room.stage.file)):
		if int(y) < room.h and int(x) < room.w:
			out[int(y), int(x)] = True
	return out


def stays(room):
	"""A mask of the blocks that may get a copy."""
	kinds = O.kinds(room.stage)[room.numbers]
	return (room.numbers > 0) & ~np.isin(kinds, list(BREAKABLE)) & (O.attributes()[kinds] & O.ATTR_CURRENT == 0) & ~scripted(room)


def free_numbers(room):
	"""Numbers of blocks that the room does not use, the highest first."""
	remap = np.frombuffer((room.folder / 'remap.bin').read_bytes(), np.uint8)
	used = set(np.flatnonzero(remap != 255).tolist()) | set(np.unique(room.numbers).tolist())
	return [n for n in range(255, 0, -1) if n not in used]


def distance(rest, a, b):
	"""How different two rings are to the eye, in full light, and when the lamp that comes and goes is dark."""
	return sum((x - y) ** 2 for now in rest for x, y in zip(now[a], now[b]))


def palettes(blocks, near):
	"""Shares the blocks out among COUNT palettes, so that as few points as possible get another ring than theirs. blocks: Counter of (colour of the level, ring) for each;
	near: distance of two rings.
	Returns (palette of each block, the shades of each palette)."""
	def shades(own):
		left = Counter()
		for one in own:
			left.update(one)
		left = dict(left)
		while len(left) > SHADES:
			_, gone, to = min((near[a[1], b[1]] * left[a], a, b) for a in left for b in left if a != b and a[0] == b[0])
			left[to] += left.pop(gone)
		return sorted(left)

	def cost(one, palette):
		return sum(count * min((near[ring, r] for c, r in palette if c == colour), default=10 ** 5) for (colour, ring), count in one.items())
	best = None
	for seed in range(TRIES):
		rnd, last = random.Random(seed), None
		where = [rnd.randrange(COUNT) for _ in blocks]
		while True:
			found = [shades([one for one, k in zip(blocks, where) if k == palette]) for palette in range(COUNT)]
			where = [min(range(COUNT), key=lambda k: (cost(one, found[k]), k)) for one in blocks]
			total = sum(cost(one, found[k]) for one, k in zip(blocks, where))
			if last is not None and total >= last:
				break
			last = total
		if best is None or total < best[0]:
			best = total, where, found
	return best[1:]


def nearest(near, shade, palette):
	return min((one for one in palette if one[0] == shade[0]), key=lambda one: (near[shade[1], one[1]], one))


@lru_cache(None)
def of(number):
	"""The lit blocks of a stage, or None."""
	only = tuple(name for name in ROOMS.get(number, ()) if IDEAS.get(name) in (None, *L.MORE))
	if not only:
		return None
	room = A.room(number)
	light = L.light_of(room, only, FEW.get(number, ()))
	level, ring = whole(room.block_pixels[room.cells]), light.numbers.astype(int)
	if room.palettes[FIRST:FIRST + COUNT].any() or number in B.BOSS_ROOMS:
		raise SystemExit(f'{room.stage.file}: palettes {FIRST} to {FIRST + COUNT - 1} are not free')
	ring = np.where((level > 0) & stays(room).repeat(16, 0).repeat(16, 1), ring, 0)
	cut = lambda a, at: a[at[0] * 16:at[0] * 16 + 16, at[1] * 16:at[1] * 16 + 16]
	rest = [[channels(word) for word in L.colours_at(light, 0, level)] for level in ((None, 0) if len(light.groups) > 1 else (None,))]
	strength = np.array([sum(rest[0][n]) for n in range(16)])[ring].reshape(room.h, 16, room.w, 16).sum((1, 3))
	at = sorted(map(tuple, np.argwhere(strength).tolist()), key=lambda one: (-strength[one], one))		# the brightest first: what finds no place is the faintest
	word = lambda one: room.palettes[room.block_pal[room.cells[one]]]
	# Equal copies are one: the same block in the same light
	kinds = {}
	for one in at:
		key = int(room.numbers[one]), cut(ring, one).tobytes()
		if key in kinds or len(kinds) < MOST_BLOCKS - len(room.entries):
			kinds.setdefault(key, []).append(one)
	first = [places[0] for places in kinds.values()]
	blocks = [Counter(zip(word(one)[cut(level, one)][cut(level, one) > 0].tolist(), cut(ring, one)[cut(level, one) > 0].tolist())) for one in first]
	near = {(a, b): distance(rest, a, b) for a in range(16) for b in range(16)}
	where, shades = palettes(blocks, near)
	free = free_numbers(room)
	numbers, places, pictures = {}, {}, []
	for (old, _), own, one, k in zip(kinds, kinds.values(), first, where):
		new, picture = free.pop(0), np.zeros((16, 16), np.uint8)
		for y, x in np.argwhere(cut(level, one)).tolist():
			picture[y, x] = 1 + shades[k].index(nearest(near, (int(word(one)[cut(level, one)[y, x]]), int(cut(ring, one)[y, x])), shades[k]))
		numbers[new] = old, len(pictures), k
		pictures.append(picture)
		places.update({(x, y): new for y, x in own})
	left = [one for one in at if one[::-1] not in places]
	xs = [x for x, _ in places]
	return Lit(light, numbers, places, pictures, shades, (min(xs), max(xs)), (float(sum(strength[one] for one in left) / strength.sum()), len(left)))


def tile(pixels):
	"""8 x 8 colour numbers in the console's four planes."""
	return b''.join(bytes(np.packbits(row >> plane & 1)[0] for row in pixels for plane in pair) for pair in ((0, 1), (2, 3)))


def write(path):
	"""lit.json, for tools/data/pack.py: the numbers with [block, picture, palette], [column, row, number] for each place, pictures as the tiles of the upper and of the lower half,
	the colours without light. words: of lava.py, the entries that these numbers must get, because convert.py has written them already."""
	out = {}
	import lava
	for number in sorted({*filter(of, ROOMS), *filter(lava.of, lava.ROOMS)}):
		lit = of(number) or lava.of(number)
		out[number] = dict(numbers={n: [old, picture, FIRST + k] for n, (old, picture, k) in lit.numbers.items()}, places=[[x, y, n] for (x, y), n in lit.places.items()],
			pictures=[b''.join(tile(p[y:y + 8, x:x + 8]) for y in (0, 8) for x in (0, 8)).hex() for p in lit.pictures], first=FIRST, colours=lit.colours(shines=False) if of(number) else lit.colours(False), words=[] if of(number) else lit.words())
	Path(path).write_text(json.dumps(out))


def main():
	"""What each room's light costs and how near it comes to the one on layer 2."""
	for number in filter(of, ROOMS):
		lit, room = of(number), A.room(number)
		ring, level, right, points = lit.light.numbers.astype(int), whole(room.block_pixels[room.cells]), Counter(), 0
		add = [channels(word) for word in L.colours_at(lit.light, 0)]
		for (x, y), n in lit.places.items():
			_, picture, k = lit.numbers[n]
			inside = np.s_[y * 16:y * 16 + 16, x * 16:x * 16 + 16]
			for own, wanted in zip(lit.pictures[picture][level[inside] > 0].tolist(), ring[inside][level[inside] > 0].tolist()):
				right[max(abs(a - b) for a, b in zip(add[lit.shades[k][own - 1][1]], add[wanted]))] += 1
				points += 1
		print(f'{number} {room.stage.file}: {len(lit.places)} blocks, {len(lit.pictures)} pictures beside {len(room.entries)} of the level; shades {[len(own) for own in lit.shades]}; '
			f'points in the very colour {right[0] / points:.2%}, a step off {right[1] / points:.2%}, further {1 - (right[0] + right[1]) / points:.2%}; '
			f'light left out {lit.left[0]:.2%} in {lit.left[1]} blocks')


if __name__ == '__main__':
	main()
