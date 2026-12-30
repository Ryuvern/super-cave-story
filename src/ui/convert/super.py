# Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
"""SUPER over the title: the five letters, drawn for this game, and their four pictures and eight palettes. menus.py calls it.

Usage: super.py <file.png>	all 16 looks, for looking at
"""
import numpy as np

from art import CREAM, rgb

# 24 x 18 points each. Bars of 5, 4 and 5 lines, slits of 2, stems of 9 columns, every cut corner three steps of one point
S = '''
...##################...
..####################..
.######################.
########################
########################
#########...............
#########...............
#####################...
.#####################..
..#####################.
...#####################
...............#########
...............#########
########################
########################
.######################.
..####################..
...##################...'''
U = '#########......#########\n' * 13 + '''########################
########################
.######################.
..####################..
...##################...'''
P_TOP = '''#####################...
######################..
#######################.
########################
########################
#########......#########
#########......#########
########################
#######################.
######################..
#####################...
'''
P = P_TOP + '#########...............\n' * 7
E = '########################\n' * 5 + '#########...............\n' * 2 + '#####################...\n' * 4 + '#########...............\n' * 2 + '########################\n' * 5
R = P_TOP + '#########....#########..\n#########.....#########.\n' + '#########......#########\n' * 5
GAP = 3
X, Y = 61, 10				# the first letter on the title. The word covers 61 to 193, flush with "Cave Story" and the tail of its y below (62 to 193): left of the middle of the screen

COLS, ROWS = 18, 3			# what the sprites cover, in cells of 8 x 8: nine of 16 x 16, and under them a row of 8 x 8
LEFT, TOP = X - 5, Y - 2			# its corner on the title: the word stands in the middle of it, with outline and shadow
TILE, PALETTE = 288, 5			# free on the title: cells 72 to 79 and 88 to 91
FILLED = 15				# number of the frame's colour, where there is no sky behind the word
GRADIENT, RED, OUTLINED = 1, 2, 4	# bits of a palette's number
OUTLINE, SHADOW = 1, 2			# ... and of a picture's

WHITE = tuple(rgb(CREAM).tolist())	# the colour of the name below it, the same word in the palette. Red has it as its outline
FULL_RED, BLUE = (248, 24, 32), (40, 48, 120)
BRIGHTER = (248, 248, 248), (248, 248, 240)	# White's gradient: its first and second part; the third is the name's white: the lower part has the colour of "Cave Story", the upper one is brighter. Darker downwards looks like yellowed plastic


def colours(number):
	"""The points' numbers 1 to 5: the letters' three parts, shadow, outline."""
	red, gradient, outline = number & RED, number & GRADIENT, number & OUTLINED
	parts = [(248, 72, 64), FULL_RED, (208, 0, 40)] if red else [*BRIGHTER, WHITE]
	if not gradient:
		parts = [FULL_RED if red else WHITE] * 3
	return [*parts, BLUE if red else (120, 0, 32) if outline else (168, 0, 32), WHITE if red else FULL_RED]


def shift(m, x, y):
	return np.roll(m, (y, x), (0, 1))


def points(kind):
	"""The word on the title's 224 x 256 points, as numbers. It stands on the same points in all four."""
	m = np.zeros((224, 256), bool)
	for i, letter in enumerate((S, U, P, E, R)):
		part = np.array([[c == '#' for c in line] for line in letter.strip().split('\n')])
		m[Y:Y + 18, X + i * (24 + GAP):X + i * (24 + GAP) + 24] = part
	body = np.any([shift(m, x, y) for x in (-1, 0, 1) for y in (-1, 0, 1)], 0) if kind & OUTLINE else m
	out = np.zeros(m.shape, np.uint8)
	if kind & SHADOW:
		for deep in (1, 2):
			out[shift(body, deep, deep)] = 4
	if kind == OUTLINE | SHADOW:			# the shadow closes the narrow places between two letters, so that no dark specks stay
		full = body | (out > 0)
		rest = full & ~body
		full |= shift(body, 1, 0) & shift(body, -1, 0) | shift(rest, 1, 0) & shift(rest, -1, 0)
		around = np.zeros_like(full)
		around[0, 0] = True
		while True:
			more = (around | shift(around, 1, 0) | shift(around, -1, 0) | shift(around, 0, 1) | shift(around, 0, -1)) & ~full
			if (more == around).all():
				break
			around = more
		out[~around] = 4
	out[body] = 5 if kind & OUTLINE else 0
	lines = np.arange(224)[:, None]
	for part, first in ((1, Y), (2, Y + 5), (3, Y + 11)):		# the second and the third begin inside the slits
		out[m & (lines >= first)] = part
	return out


def tiles(kind, clear=0):
	"""The sprites' tiles in the order of video memory: 9 cells of 16 x 16 would leave holes there, so the ninth's halves stand behind the eight."""
	from convert import pack		# here, because convert.py writes its files as soon as it is imported
	a = points(kind)
	assert not np.delete(np.delete(a, np.s_[TOP:TOP + ROWS * 8], 0), np.s_[LEFT:LEFT + COLS * 8], 1).any()
	a = a[TOP:TOP + ROWS * 8, LEFT:LEFT + COLS * 8]
	assert (a > 0).sum() == (points(kind) > 0).sum(), 'the word is larger than its sprites'
	a = np.where(a == 0, clear, a).astype(np.uint8)
	cell = [[pack(a[y * 8:y * 8 + 8, x * 8:x * 8 + 8], 4) for x in range(COLS)] for y in range(ROWS)]
	return b''.join(cell[0][:16] + cell[1][:16] + cell[2][:16] + cell[0][16:] + cell[1][16:] + cell[2][16:])


def places():
	"""x, y from the corner, tile from the first one, size: 0 = 16 x 16."""
	out = [(x * 16, 0, x * 2, 0) for x in range(8)] + [(x * 8, 16, 32 + x, 1) for x in range(16)]
	return out + [(128 + x * 8, y * 8, 48 + y * 2 + x, 1) for y in range(ROWS) for x in range(2)]


TILES = COLS * ROWS


def bgr(c):
	return c[0] >> 3 | c[1] >> 3 << 5 | c[2] >> 3 << 10


def make():
	"""The lines of source and the binary files."""
	from convert import FILL
	source = ['super_places:	; x, y, tile, 1 = 8 x 8']
	source += ['	.byte ' + ', '.join(map(str, p)) for p in places()] + ['super_places_end:', 'super_colours:	; + 1 gradient, + 2 red, + 4 outline']
	for n in range(8):
		words = [0] + [bgr(c) for c in colours(n)] + [0] * 9 + [FILL]
		source.append('	.word ' + ', '.join('$%04X' % w for w in words))
	files = {'super_pictures': b''.join(tiles(k) for k in range(4)), 'super_pictures_filled': b''.join(tiles(k, FILLED) for k in range(4))}
	constants = dict(TILE=TILE, PALETTE=PALETTE, X=LEFT, Y=TOP, COLS=COLS, ROWS=ROWS, BYTES=TILES * 32)
	return source, files, constants


if __name__ == '__main__':
	import sys

	from PIL import Image
	sheet = np.zeros((8 * 32, 2 * 156, 3), np.uint8) + (8, 8, 24)
	for n in range(16):
		kind, palette = n >> 1 & 3, n & 1 | (n >> 3) * RED | (n >> 1 & 1) * OUTLINED
		look = points(kind)[4:36, 54:210]
		for i, c in enumerate(colours(palette), 1):
			sheet[n % 8 * 32:n % 8 * 32 + 32, n // 8 * 156:n // 8 * 156 + 156][look == i] = c
	Image.fromarray(sheet.astype(np.uint8)).resize((sheet.shape[1] * 4, sheet.shape[0] * 4), 0).save(sys.argv[1])
