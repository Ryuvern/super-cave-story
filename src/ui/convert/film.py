#!/usr/bin/env python3
# Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
"""The film of the falling island: sky, trees and island as tiles, maps and colours. Usage: film.py <output folder>.

The original draws three parts of its stage's picture into a window of 160x80 (0x40DB70), one behind the other: sky, island, trees. Here the sky
is layer 2, the trees are layer 1, whose tiles have 16x16 points, and the island is sprites between the two.
"""
import sys
from pathlib import Path

import numpy as np

import lz
from art import CLEAR, image
from places import FILM_X, FILM_Y, FILM_W, FILM_H, FILM_TREES

PARTS = {'sky': (0, 0, 160, 80), 'island': (160, 0, 200, 24), 'trees': (160, 48, 320, 80)}	# left, top, right, bottom in the original's picture
PALETTES = {'sky': 3, 'trees': 2}
FRONT = 0x2000
OUT = Path(sys.argv[1])


def pack(a):
	"""8x8 colour numbers -> a tile of 16 colours."""
	bits = [np.packbits(a >> p & 1, axis=1).ravel() for p in range(4)]
	return b''.join(np.stack(bits[p:p + 2], 1).tobytes() for p in (0, 2))


def part(name):
	left, top, right, bottom = PARTS[name]
	return image('Npc/NpcIsland.pbm')[top:bottom, left:right]


def numbered(a):
	"""The picture with numbers 1 to 15, 0 = nothing there, and its 16 colours."""
	colours = sorted(set(np.unique(a).tolist()) - {CLEAR})
	assert len(colours) < 16
	out = np.zeros(a.shape, np.uint8)
	for i, c in enumerate(colours, 1):
		out[a == c] = i
	return out, [0] + colours + [0] * (15 - len(colours))


def cells_16(a):
	"""Squares of 16 points in rows of 8, as layers and sprites of that size want their tiles: [tiles], and the first tile of each square."""
	h, w = a.shape[0] // 16, a.shape[1] // 16
	count = h * w
	chars = np.zeros(((count + 7) // 8 * 32, 8, 8), np.uint8)
	first = np.zeros((h, w), int)
	for n in range(count):
		y, x = divmod(n, w)
		first[y, x] = n // 8 * 32 + n % 8 * 2
		for dy in (0, 1):
			for dx in (0, 1):
				chars[first[y, x] + 16 * dy + dx] = a[y * 16 + dy * 8:y * 16 + dy * 8 + 8, x * 16 + dx * 8:x * 16 + dx * 8 + 8]
	return chars, first


def words(values):
	return np.asarray(values, '<u2').tobytes()


files, colours = {}, {}
sky, colours['sky'] = numbered(part('sky'))
assert (sky > 0).all() and sky.shape == (FILM_H, FILM_W)
tiles, sky_map = [np.zeros((8, 8), np.uint8)], np.zeros((32, 32), int)		# tile 0 is empty
seen = {tiles[0].tobytes(): 0}
for y in range(FILM_H // 8):
	for x in range(FILM_W // 8):
		t = sky[y * 8:y * 8 + 8, x * 8:x * 8 + 8]
		for flip, f in ((0, t), (0x4000, t[:, ::-1]), (0x8000, t[::-1]), (0xC000, t[::-1, ::-1])):
			if f.tobytes() in seen:
				break
		else:
			flip = 0
			seen[t.tobytes()] = len(tiles)
			tiles.append(t)
			f = t
		sky_map[FILM_Y // 8 + y, FILM_X // 8 + x] = seen[f.tobytes()] | flip | PALETTES['sky'] << 10
files['film_sky'] = b''.join(pack(t) for t in tiles)
files['film_sky_map'] = words(sky_map)

trees, colours['trees'] = numbered(part('trees'))
chars, first = cells_16(trees)
chars = np.concatenate([np.zeros((32, 8, 8), np.uint8), chars])			# square 0 is empty
trees_map = np.zeros((32, 32), int)
top = (FILM_TREES - 8) // 16							# the layer stands 8 points lower than its map
trees_map[top:top + first.shape[0], FILM_X // 16:FILM_X // 16 + first.shape[1]] = first + 32 | FRONT | PALETTES['trees'] << 10
files['film_trees'] = b''.join(pack(t) for t in chars)
files['film_trees_map'] = words(trees_map)

island, colours['island'] = numbered(part('island'))
padded = np.zeros((32, 48), np.uint8)
padded[:island.shape[0], :island.shape[1]] = island
chars, _ = cells_16(padded)
files['film_island'] = b''.join(pack(t) for t in chars[:32])
files['film_colours'] = words(colours['trees'] + colours['sky'])			# palettes 2 and 3
files['film_island_colours'] = words(colours['island'])

lines = ['; Written by convert/film.py. Do not edit.', '.p816']
gen = ['; Written by convert/film.py. Do not edit.']
for name, data in files.items():
	packed = 'colours' not in name			# src/ui/unpack.s copies them out
	(OUT / (name + '.bin')).write_bytes(lz.pack(data) if packed else data)
	lines += [f'.segment "{"PACKED" if packed else "CODE7"}"', f'.export {name} : far', f'{name}: .incbin "{name}.bin"']
	gen += [f'{name.upper()}_BYTES = {len(data)}', f'.global {name} : far']
(OUT / 'film_data.s').write_text('\n'.join(lines) + '\n')
(OUT / 'film_gen.inc').write_text('\n'.join(gen) + '\n')
print({k: len(v) for k, v in files.items()})
