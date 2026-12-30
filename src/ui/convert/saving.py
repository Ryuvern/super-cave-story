# Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
"""The words "Saving", "Repairing Save" and "Repair Failed" in the lower right corner. menus.py calls it.

Each is tiles of layer 3 with a dark edge one point wide, corners included, and all three end at the same point.

Usage: saving.py <file.png>	the words as they stand on the screen, for looking at
"""
import re
from pathlib import Path

import numpy as np

WORDS = 'Saving', 'Repairing Save', 'Repair Failed'	# in the order of their numbers (power_word in settings.s)
LETTER, EDGE = 2, 3				# numbers of white and black in layer 3's palette 6, the fade's and the stage name's
FADE = 1					# ... and of the fade's dark blue: on a faded screen the word's tiles have it where they are clear
ROWS = 3					# cells of layer 3. The letters fill the middle row; above it is only their edge, below it the end of the g and the p
AFTER, SHIFT_Y = 2, 7				# the word in these cells: free points behind it, lines above it. Only so eight tiles are enough for "Saving":
TILE = 235					# ... the first one on the title. In a room they lie where nobody else is just then (place in saving.s)
TILES = 8
TILES_LONG = 26					# most that the two others may have: the place that is left for them in the rooms with the Core's water
COL_END = 30					# the column behind the last one: the word ends two points before the point 240 of the screen


def font():
	text = (Path(__file__).parent / 'font.txt').read_text()
	return {32: np.zeros((12, 6), bool)} | {int(m[1]): np.array([[c == '#' for c in row] for row in m[2].split('\n')[:12]]) for m in re.finditer(r'char (\d+).*\n((?:[.#]{6}\n){12})', text)}


def word(text):
	"""A word with its edge: 0 clear, LETTER, EDGE. Its first line and column are the edge's."""
	glyphs = font()
	a = np.hstack([glyphs[ord(c)] for c in text])
	a = a[:, :np.flatnonzero(a.any(0))[-1] + 1]
	a = np.pad(a[np.flatnonzero(a.any(1))[0]:np.flatnonzero(a.any(1))[-1] + 1], 1)
	edge = np.zeros_like(a)
	for dy in (-1, 0, 1):
		for dx in (-1, 0, 1):
			edge |= np.roll(np.roll(a, dy, 0), dx, 1)
	return np.where(a, LETTER, np.where(edge, EDGE, 0)).astype(np.uint8)


def strip(text):
	"""The word in its cells: ROWS * 8 lines, as many columns as it needs."""
	w = word(text)
	cols = (w.shape[1] + AFTER + 7) // 8
	a = np.zeros((ROWS * 8, cols * 8), np.uint8)
	x = cols * 8 - AFTER - w.shape[1]
	a[SHIFT_Y:SHIFT_Y + w.shape[0], x:x + w.shape[1]] = w
	return a


def cells(text):
	"""The word's tiles, and for each one its row and column on the screen, counted from the letters' row."""
	a = strip(text)
	cols = a.shape[1] // 8
	found = [(a[y * 8:y * 8 + 8, x * 8:x * 8 + 8], y - 1, COL_END - cols + x) for y in range(ROWS) for x in range(cols) if a[y * 8:y * 8 + 8, x * 8:x * 8 + 8].any()]
	most = TILES if text == WORDS[0] else TILES_LONG
	assert len(found) <= most, f'{len(found)} tiles for "{text}", {most} are free'
	return [t for t, _, _ in found], [(y, x) for _, y, x in found]


def make():
	"""The lines of source, the binary files and the constants."""
	from convert import pack
	source, all_tiles, table = [], [], ['saving_words:	; for each word: its cells, its tiles from saving_tiles and saving_tiles_dark on, in bytes, and how many bytes they are']
	for n, text in enumerate(WORDS):
		tiles, places = cells(text)
		source += [f'saving_cells_{n}:	; "{text}": for each tile its place in the map, counted from the first column of the letters\' row',
			'	.word ' + ', '.join(f'.loword({y * 64 + x * 2})' for y, x in places)]
		table.append(f'	.word .loword(saving_cells_{n}), {len(all_tiles) * 16}, {len(tiles) * 16}, 0')
		all_tiles += tiles
	source += table
	files = {'saving_tiles': b''.join(pack(t, 2) for t in all_tiles), 'saving_tiles_dark': b''.join(pack(np.where(t == 0, FADE, t).astype(np.uint8), 2) for t in all_tiles)}
	constants = dict(TILE=TILE, TILES=TILES, TILES_LONG=TILES_LONG)
	return source, files, constants


if __name__ == '__main__':
	import sys

	from PIL import Image
	cols = max(strip(t).shape[1] for t in WORDS)
	a = np.vstack([np.pad(strip(t), ((0, 0), (cols - strip(t).shape[1], 0))) for t in WORDS])
	rgb = np.zeros(a.shape + (3,), np.uint8) + np.array((96, 128, 96), np.uint8)
	rgb[a == LETTER] = 255
	rgb[a == EDGE] = 0
	for t in WORDS:
		print(f'"{t}": {len(cells(t)[0])} tiles, {word(t).shape[1]} by {word(t).shape[0]} points')
	Image.fromarray(rgb).resize((a.shape[1] * 4, a.shape[0] * 4), 0).save(sys.argv[1])
