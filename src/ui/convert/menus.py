#!/usr/bin/env python3
# Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
"""Data of the screens around the game: inventory, map, title, saved games, options, teleporter.

Usage: menus.py <output folder>

Runs convert.py first and adds menu_gen.inc, menu_data.s and their binary files to its output. The tiles of layer 3 come behind
convert.py's, so both sets are in video memory together.
"""
import re

import numpy as np

import convert as C
import lz
import saving
import super as over_title
from art import CLEAR, CREAM, WHITE, frame_picture, image, maker_picture, sprite
from art import le16 as words
from convert import EDGE, FILL, FRONT, HFLIP, LIGHT_BLUE, OUT, SHADOW, VFLIP, colour, pack

TILE_MENU = len(C.tiles)
SELECT_A, SELECT_B = 0x10001, 0x10002		# colours that the program changes: selector of the weapons, of the items
FIRST_FREE = C.TILE_HEALTH				# tiles from here on belong to bars, stage name and text: a menu may use them and gives them back

tiles, known, rodata, constants, files = [], {}, [], [], {}


def entry(cell, palette, colours, own=None):
	"""An 8x8 cell of colour words as a map entry. colours: what the numbers 1 to 3 of this palette are. own: [tiles], first number: tiles that are sent only when they are needed"""
	a = np.zeros((8, 8), np.uint8)
	for i, c in enumerate(colours):
		a[cell == c] = i + 1
	assert ((a > 0) == (cell != CLEAR)).all(), [hex(c) for c in set(cell.ravel().tolist())]
	for flip, b in ((0, a), (HFLIP, a[:, ::-1]), (VFLIP, a[::-1]), (HFLIP | VFLIP, a[::-1, ::-1])):
		for table, first in ((C.known, 0), (known, TILE_MENU)):
			if b.tobytes() in table:
				return table[b.tobytes()] + first | flip | palette << 10 | FRONT
	if own:
		own[0].append(a)
		return own[1] + len(own[0]) - 1 | palette << 10 | FRONT
	known[a.tobytes()] = len(tiles)
	tiles.append(a)
	return known[a.tobytes()] + TILE_MENU | palette << 10 | FRONT


def cells(picture, palette, colours):
	h, w = picture.shape
	return [[entry(picture[y:y + 8, x:x + 8], palette, colours) for x in range(0, w, 8)] for y in range(0, h, 8)]


def canvas(w, h, c=CLEAR):
	return np.full((h, w), c, np.int32)


def put(a, x, y, p):
	part = a[y:y + p.shape[0], x:x + p.shape[1]]
	p = p[:part.shape[0], :part.shape[1]]
	part[p != CLEAR] = p[p != CLEAR]


def over(a, c=FILL):
	a = a.astype(np.int32).copy()
	a[a == CLEAR] = c
	return a


def table(name, rows, comment=''):
	rows = rows if isinstance(rows[0], (list, tuple)) else [rows]
	rodata.append(f'{name}:{"	; " + comment if comment else ""}')
	rodata.extend('	.word ' + ', '.join('$%04X' % (v & 0xFFFF) for v in r) for r in rows)


def constant(name, value, comment=''):
	constants.append(f'{name}\t= {value}' + (f'\t\t; {comment}' if comment else ''))


def textbox(x, y, w, h):
	return image('TextBox.pbm')[y:y + h, x:x + w]


TEXT = (FILL, WHITE, SHADOW)			# palette 0
FRAME = (FILL, EDGE, C.ORANGE)			# palette 1
SELECT = (FILL, SELECT_A, SELECT_B)		# palette 2 while a menu is open
SEE_THROUGH = (SELECT_A, WHITE, SHADOW)		# palette 4 while a menu is open: where four colours meet, the first is a sprite behind

# ---------------------------------------------------------------- the frame, 244 wide at x = 6, and what stands in it

FRAME_X = 6
frame = canvas(256, 32)
put(frame, FRAME_X, 0, frame_picture(244, 32))
frame[frame == C.EDGE_DARK] = FILL
rows = []
for y in (0, 8, 24):
	row = []
	for x in range(0, 256, 8):
		c = frame[y:y + 8, x:x + 8]
		if not set(c.ravel().tolist()) - {CLEAR} <= set(FRAME):
			raise SystemExit('frame: %s' % [hex(v) for v in set(c.ravel().tolist())])
		row.append(entry(c, 1, FRAME))
	rows.append(row)
for name, row in zip(('menu_top', 'menu_side', 'menu_bottom'), rows):
	table(name, row)
halves = []						# the bottom row four lines further up, for the rows in which a question stands
for y in (20, 28):
	c = np.vstack([frame[y:y + 8], canvas(256, 8)])[:8]
	halves.append([entry(c[:, x:x + 8], 1, FRAME) for x in range(0, 256, 8)])
table('menu_bottom_high', halves, 'upper and lower half')
# The question over the list stands half a tile off the rows of the items beside it, so it has tiles of its own, sent as they are needed: in its first two steps, 8 and 4 points
# lower, and at its place without the hand, at Yes and at No. 0 = an entry that stays: nothing of the question lies there. In the columns in which an item can lie below it, what
# is open shows the item, or a sprite in the colour of the frame
UNDER = np.vstack([frame[8:16], frame[8:16], frame[20:32], canvas(256, 4)])		# the frame on lines LIST_PROMPT_Y + 16 and on
OPEN_TO = 208
place = C.LIST_PROMPT_Y + 16
c0 = (C.YESNO_X + C.HAND_YES) // 8
sets = {'rising_low': ((8, None),), 'rising': ((4, None),), 'there': ((0, None), (0, C.HAND_YES), (0, C.HAND_NO))}
largest = 0
for name, states in sets.items():
	own = [], {}, C.TILE_QUESTION
	for n, (down, hand) in enumerate(states):
		q = C.canvas(256, 32)
		C.put(q, C.YESNO_X, C.YESNO_Y - place + down, sprite('YESNO'))
		if hand is not None:
			C.put(q, C.YESNO_X + hand, C.YESNO_Y - place + down + C.HAND_Y, sprite('YESNOHAND'))
		q[q == SHADOW] = CLEAR				# it lies below the box
		under = UNDER.copy()
		under[:16, :OPEN_TO][under[:16, :OPEN_TO] == FILL] = CLEAR		# the fourth row of items ends here
		both = np.where(q == CLEAR, under, q)
		result = []
		for y in range(0, 32, 8):
			result.append([0 if (q[y:y + 8, x:x + 8] == CLEAR).all() else C.entry(both[y:y + 8, x:x + 8].astype(np.uint16), (7, 0, 1, 3, 5), 'question over the list', own, True) for x in range(c0 * 8, 256, 8)])
		table(f'question_{name}' + ('', '_yes', '_no')[n], result)
	files[f'question_{name}_tiles'] = b''.join(pack(t, 2) for t in own[0])
	constant(f'QUESTION_{name.upper()}_BYTES', len(own[0]) * 16)
	largest = max(largest, len(own[0]))
if largest > C.TILE_CLOCK - C.TILE_QUESTION:
	raise SystemExit(f'the question over the list needs {largest} tiles, there are {C.TILE_CLOCK - C.TILE_QUESTION}')
constant('MENU_FILL', '$%04X' % entry(canvas(8, 8, FILL), 0, TEXT), 'map entry of the empty inside')

files['base_colours'] = words(FILL, 0, 0, 0, *C.QUESTION[3], 0, 0, WHITE, SHADOW)	# colours 9 to 19 while a menu is open; menu.s puts the changing ones in

digits = [entry(over(sprite('WHITENUMBERS', d)), 0, TEXT) for d in range(10)]
table('menu_digits', digits)
table('menu_level', cells(over(textbox(80, 80, 16, 8)), 0, TEXT)[0], '"Lv"')
table('menu_none', cells(over(textbox(80, 48, 16, 8)), 0, TEXT)[0], '"--"')
constant('MENU_SLASH', '$%04X' % entry(over(textbox(72, 48, 8, 8)), 0, TEXT))
heart = over(textbox(24, 48, 8, 8))
heart[heart == SHADOW] = FILL
constant('MENU_HEART', '$%04X' % entry(heart, 7, C.PALETTES[7]))

# Labels as bitmaps, because they slide in one pixel at a time: 8 cells of 8 words, on the colour of the frame
for name, y in (('label_arms', 48), ('label_items', 56)):
	files[name] = b''.join(pack(np.select([c == WHITE, c == SHADOW], [2, 3], 1).astype(np.uint8), 2) for c in (over(textbox(80 + x, y, 8, 8)) for x in range(0, 64, 8)))

# ---- The selector of the weapons, 40x40. The icon's cells are holes for a sprite, and it hides one point of the corner.
# Where letters lie on the line, the cell is a hole for a sprite in the colour of the frame.
line = canvas(40, 40)
line[textbox(0, 88, 40, 40) != CLEAR] = SELECT_A
constant('LINE_CORNER', '$%04X' % entry(over(line[:8, :8]), 2, SELECT), 'its corner without an icon')
line[1, 1] = CLEAR
arms = []
for y in range(0, 40, 8):
	for x in range(0, 40, 8):
		c = line[y:y + 8, x:x + 8]
		arms.append(entry(c if x < 16 and y < 16 else over(c), 2, SELECT))
table('arms_line', [arms[i:i + 5] for i in range(0, 25, 5)], 'the selector around a weapon, five rows of five')


rodata.append('line_low:	; its points in the first row of its cells, a word for each line')
rodata.append('	.word ' + ', '.join(str(257 * sum(int(line[y, x + i] == SELECT_A) << (7 - i) for i in range(8))) for x in range(0, 40, 8) for y in range(8)))
rodata.append('	.word ' + ', '.join(str(257 * sum(int(textbox(0, 88, 40, 40)[y, i] != CLEAR) << (7 - i) for i in range(8))) for y in range(8)) + '	; the first one without an icon')


def on_line(picture, x, y):
	a = line[y:y + 8, x:x + 8].copy()
	put(a, 0, 0, picture)
	return entry(a, 4, SEE_THROUGH)


constant('LINE_LEVEL', '$%04X' % on_line(textbox(80, 80, 8, 8), 0, 16), 'the L of "Lv" on the line')
constant('LINE_SLASH', '$%04X' % on_line(textbox(72, 48, 8, 8), 0, 32))
table('line_digits', [on_line(sprite('WHITENUMBERS', d), 8, 32) for d in range(10)], 'digits on its lower side')
table('line_none', [on_line(textbox(80 + x, 48, 8, 8), 8, 32) for x in (0, 8)])
constant('LINE_EMPTY', '$%04X' % on_line(canvas(8, 8), 8, 32), 'its lower side alone')

# ---- The items, 32x16, with the frame's colour behind them. All have 15 colours together, so two palettes share them
sheet = image('ItemImage.pbm')
items = [sheet[i // 8 * 16:i // 8 * 16 + 16, i % 8 * 32:i % 8 * 32 + 32] for i in range(64)]
every = sorted({c for a in items for c in a.ravel().tolist()} - {CLEAR})
used = [set(a.ravel().tolist()) - {CLEAR} for a in items]
split = [(a, b) for a in every for b in every if a < b and not any({a, b} <= u for u in used)]
only_a, only_b = max(split, key=lambda p: sum(p[1] in u for u in used) and -sum(p[1] in u for u in used))
palettes = [[c for c in every if c != only_b], [c for c in every if c != only_a]]
which = [int(only_b in u) for u in used]
pictures = b''
for a, p in zip(items, which):
	a = np.where(a == CLEAR, FILL, a)
	pictures += b''.join(C.sprite_data(a, palettes[p] + [FILL]))
# Several jars of Jellyfish Juice: its picture with their number beside it, in the digits of the weapons' numbers. They take the places of three
# pictures that the original's sheet leaves empty, and their colours are a palette of their own
JUICE, JARS_PICTURE, JARS = 8, 41, (2, 3, 4)
jar_colours = sorted(used[JUICE]) + [WHITE, SHADOW]
for i, n in enumerate(JARS):
	assert (items[JARS_PICTURE + i] == CLEAR).all()
	a = items[JARS_PICTURE + i] = items[JUICE].copy()
	assert (a[7:15, 22:30] == CLEAR).all()
	put(a, 22, 7, sprite('WHITENUMBERS', n))
	at = (JARS_PICTURE + i) * 256
	pictures = pictures[:at] + b''.join(C.sprite_data(np.where(a == CLEAR, FILL, a), jar_colours + [FILL])) + pictures[at + 256:]
	which[JARS_PICTURE + i] = len(palettes)
files['jars_palette'] = C.palette_words(jar_colours + [FILL])
constant('ITEM_JUICE', JUICE)
constant('JARS_PICTURE', JARS_PICTURE, 'two jars, and behind it three and four')
constant('ITEM_PALETTES', len(palettes), 'an item with this number in item_palette has the palette of the jars')
files['menu_items'] = pictures
files['item_palettes'] = b''.join(C.palette_words(p + [FILL]) for p in palettes)
rodata.append('item_palette:	; which of the two each item has')
rodata.append('	.byte ' + ', '.join(map(str, which)))

outline = textbox(80, 88, 32, 16) != CLEAR
variants, number = [], []
for a in items:					# an item hides the points of the selector that it covers
	seen = np.where(outline & (a == CLEAR), 3, 0).astype(np.uint8)
	data = b''.join(pack(seen[y:y + 8, x:x + 8], 2) for y in (0, 8) for x in range(0, 32, 8))
	if data not in variants:
		variants.append(data)
	number.append(variants.index(data))
files['item_lines'] = b''.join(variants)
rodata.append('item_line:	; which form of the selector each item needs')
rodata.append('	.byte ' + ', '.join(map(str, number)))

# While the labels slide in, their last lines lie on the first row of the pictures' cells: which of its points a picture leaves open, a word for each line of a cell
def tops(picture):
	return np.repeat(np.packbits(picture[:8] == CLEAR, axis=1).T.ravel(), 2).tobytes()


covers = sorted({tops(a) for a in items})
files['item_tops'] = b''.join(covers)
rodata.append('item_top:	; which of item_tops each item has')
rodata.append('	.byte ' + ', '.join(str(covers.index(tops(a))) for a in items))

# ---- Weapon icons with the frame's colour behind them, in the colours of the status display's, and where the original's picture has them: one
# point further right and down. (The status display's sprites have that point in their place on the screen.)
icon_colours = [int(v) for v in np.frombuffer(C.files['icon_palette'], '<u2')[1:15]]			# without the fade's, the last one
last = len([c for c in icon_colours if c]) + 1
assert last == 15
data = b''
files['icon_tops'] = b''
for a in C.icons:
	assert (a[14:] == CLEAR).all() and (a[:, 14:] == CLEAR).all()
	a = np.roll(a, (1, 1), (0, 1))
	files['icon_tops'] += tops(a)
	data += b''.join(C.sprite_data(np.where(a == CLEAR, FILL, a), icon_colours[:14] + [FILL]))
files['menu_icons'] = data
files['menu_icon_palette'] = C.palette_words(icon_colours[:14] + [FILL])
FILL_CELL = pack(np.full((8, 8), 15, np.uint8), 4) * 2
files['fill_cell'] = FILL_CELL

# ---------------------------------------------------------------- map
# Layer 3 draws three of its four colours; the darkest and the black edges at the sides are sprites behind it. Two 16x16 cells, the right side
# mirrored: left edge and inside; the same two with only the first 0 to 15 lines, for the lowest row, so that no two rows of sprites overlap; an
# empty cell; and six 8x8 tiles with one point: black, darkest, white, and the three colours of layer 3.
DARKEST = colour('001800')
MAP_COLOURS = [int(c) for c in image('TextBox.pbm', False)[24, 240:244]]
assert MAP_COLOURS[0] == DARKEST
back = np.full((16, 32), 2, np.uint8)
back[:, 0] = 1
points = np.zeros((16, 48), np.uint8)
points[0, 16::8] = range(1, 5)
points[8, 16:32:8] = range(5, 7)
lows = [np.where(np.arange(16)[:, None] < lines, back, 0) for lines in range(16)]
files['map_back'] = b''.join(pack(a[:, x:x + 8], 4) for a in (back[:8], back[8:], points[:8], points[8:, :32]) for x in range(0, a.shape[1], 8))
files['map_back_low'] = b''.join(pack(a[y:y + 8, x:x + 8], 4) for a in lows for y in (0, 8) for x in range(0, 32, 8))
files['map_sprite_palette'] = words(0, 0, DARKEST, WHITE, *MAP_COLOURS[1:4], *[0] * 9)
files['map_palette'] = words(0, *MAP_COLOURS[1:4])
constant('MAP_BLACK', '$%04X' % entry(canvas(8, 8, 0), 6, C.PALETTES[6]))
table('map_half', [entry(np.where(np.arange(8)[None] < n, 0, CLEAR) + np.zeros((8, 1), int), 6, C.PALETTES[6]) for n in range(8)], 'the first 0 to 7 columns black')
kind = {0: 0, **{a: 1 for a in (1, 2, 64, 68, 81, 82, 85, 86, 96, 113, 114, 117, 118, *range(128, 132), *range(160, 164))},
	**{a: 2 for a in (67, 80, 83, 84, 87, 99, 112, 115, 116, 119)}}
files['map_kind'] = bytes(kind.get(a, 3) for a in range(256))		# attribute of a block -> which of the four colours

# ---------------------------------------------------------------- title
# A set of tiles of its own at the place of the text. All of it stays 8 lines higher than in the original
title = image('Title.pbm').astype(np.int32)
maker = maker_picture().astype(np.int32)
MAKER = int(max(set(maker.ravel().tolist()) - {CLEAR}))
# Over the moonlit sky every word has a dark edge of one point, a third colour of its cells. On the grey background that colour is the grey
NIGHT = colour('080818')
TITLE_COLOURS = (CREAM, MAKER, NIGHT)			# palette 2 while the title is shown
NUMBER_COLOURS = (WHITE, SHADOW, NIGHT)		# palette 3
title_tiles, title_known = [np.zeros((8, 8), np.uint8)], {bytes(64): 0}


def edged(picture):
	"""A picture with the edge around everything in it. It must not have a point on its own border."""
	ink = np.pad(picture != CLEAR, 1)
	assert not (ink[1] | ink[-2]).any() and not (ink[:, 1] | ink[:, -2]).any()
	near = np.zeros_like(ink)
	for dy in (-1, 0, 1):
		for dx in (-1, 0, 1):
			near |= np.roll(ink, (dy, dx), (0, 1))
	return np.where(near[1:-1, 1:-1] & (picture == CLEAR), NIGHT, picture)


def title_cells(name, picture, palette=2, colours=TITLE_COLOURS):
	picture = edged(picture)
	h, w = picture.shape
	out = []
	for y in range(0, h, 8):
		out.append([])
		for x in range(0, w, 8):
			c, a = picture[y:y + 8, x:x + 8], np.zeros((8, 8), np.uint8)
			for i, v in enumerate(colours):
				a[c == v] = i + 1
			assert ((a > 0) == (c != CLEAR)).all(), name
			if a.tobytes() not in title_known:
				title_known[a.tobytes()] = len(title_tiles)
				title_tiles.append(a)
			out[-1].append(C.TILE_TEXT + title_known[a.tobytes()] | palette << 10 | FRONT)
	table(name, out)
	constant(name.upper() + '_COLS', len(out[0]))
	constant(name.upper() + '_ROWS', len(out))


title_cells('title_logo', np.vstack([canvas(144, 8), title[0:40, 0:144]]))		# it begins one row higher than its letters
title_cells('title_new', title[0:16, 144:192])
title_cells('title_load_word', title[16:32, 144:192])
# "Options" in the same thin letters; the original has no such word. Rows 4 to 15, one block per letter
OPTIONS_LETTERS = """
..####..  ......  .#.  #  ......  ......  .....
.#....#.  ......  .#.  .  ......  ......  .....
#......#  #.###.  ###  #  .####.  #.###.  .###.
#......#  ##...#  .#.  #  #....#  ##...#  #...#
#......#  #....#  .#.  #  #....#  #....#  #....
#......#  #....#  .#.  #  #....#  #....#  .###.
#......#  #....#  .#.  #  #....#  #....#  ....#
.#....#.  ##...#  .#.  #  #....#  #....#  #...#
..####..  #.###.  .##  #  .####.  #....#  .###.
........  #.....  ...  .  ......  ......  .....
........  #.....  ...  .  ......  ......  .....
""".strip('\n').split('\n')
options = canvas(56, 16)
for y, row in enumerate(OPTIONS_LETTERS):
	for x, dot in enumerate(row):
		if dot == '#':
			options[4 + y, 2 + x] = CREAM
title_cells('title_options', options)
title_cells('title_maker', maker)
files['title_tiles'] = b''.join(pack(t, 2) for t in title_tiles)
TITLE_BACK = colour('202020')				# one colour, whatever the switches of the colour effects say
for name, edge in (('title_moon_colours', NIGHT), ('title_plain_colours', TITLE_BACK)):		# colours 8 to 15: palettes 2 and 3
	files[name] = words(*(v for p in (TITLE_COLOURS, NUMBER_COLOURS) for v in (0, *p[:2], edge)))
files['title_back_colour'] = words(TITLE_BACK)
files['title_edge_colours'] = words(*[NIGHT] * 16)	# a palette for sprites: the edge of who walks there
constant('TITLE_TILES', len(title_tiles))
# Who stands beside the choice: Quote, or whom the record of the counter brings: Curly, Toroko, King, Sue. Three pictures each; the
# first comes twice in every four
whole = [('MyChar.pbm', 16, (0, 16, 32)), ('Npc/NpcRegu.pbm', 112, (0, 16, 32)), ('Npc/NpcRegu.pbm', 80, (64, 80, 96)),
	('Npc/NpcRegu.pbm', 48, (224, 288, 304)), ('Npc/NpcRegu.pbm', 16, (0, 32, 48))]
walkers, walker_colours = b'', b''
for sheet_name, y, places in whole:
	three = [image(sheet_name)[y:y + 16, x:x + 16] for x in places]
	own = sorted({c for a in three for c in a.ravel().tolist()} - {CLEAR})
	assert len(own) <= 15
	halves = [C.sprite_data(a, own) for a in three]
	walkers += b''.join(h[0] for h in halves) + b''.join(h[1] for h in halves)
	walker_colours += C.palette_words(own)
files['title_walkers'], files['title_walker_colours'] = walkers, walker_colours

# ---------------------------------------------------------------- teleporter

stage = image('StageImage.pbm')
colours = sorted(set(stage.ravel().tolist()) - {CLEAR})
line_forms = [image('TextBox.pbm')[y:y + 16, 80:112] for y in (88, 104)]
line_colours = [sorted(set(a.ravel().tolist()) - {CLEAR}) for a in line_forms]
places = colours + [c for c in line_colours[0] + line_colours[1] if c not in colours]
assert len(places) <= 15
files['warp_pictures'] = b''.join(b''.join(C.sprite_data(stage[0:16, i * 32:i * 32 + 32], places)) for i in range(8))
files['warp_palette'] = C.palette_words(places)
files['warp_line'] = b''.join(b''.join(C.sprite_data(a, places)) for a in line_forms)
own = [], C.TILE_QUESTION			# nobody asks over this screen
table('warp_label', [entry(textbox(80 + x, 64, 8, 8).astype(np.int32), 0, TEXT, own) for x in range(0, 64, 8)], '"- WARP -"')
files['warp_label_tiles'] = b''.join(pack(t, 2) for t in own[0])
constant('WARP_LABEL_BYTES', len(files['warp_label_tiles']))

# ---------------------------------------------------------------- the hand in lists

hand = over(sprite('YESNOHAND')[:16, :16])
hand[hand == LIGHT_BLUE] = SHADOW
hand[(hand != WHITE) & (hand != SHADOW)] = FILL
hand = np.pad(hand, ((3, 16), (0, 16)), constant_values=FILL)[:16, :16]		# in the middle of a line of text
table('menu_hand', cells(hand, 0, TEXT), 'two rows of two')


# ---------------------------------------------------------------- the options' page for the title: super.s
# Its own tiles, the last ones: a window in the frame, in which the word stands, and the boxes. Without a room behind it the window is a hole, and the sky is seen
WINDOW_COLS, WINDOW_ROWS = 22, 5
window = canvas(WINDOW_COLS * 8, WINDOW_ROWS * 8)
window[[0, -1]] = window[:, [0, -1]] = EDGE
BOX = """
................
................
.#############..
.#...........#+.
.#...........#+.
.#...........#+.
.#...........#+.
.#...........#+.
.#...........#+.
.#...........#+.
.#...........#+.
.#...........#+.
.#...........#+.
.#############+.
..+++++++++++++.
................
""".strip().split('\n')
TICK = (3, 7), (4, 8), (5, 9), (6, 8), (7, 7), (8, 6), (9, 5), (10, 4), (11, 3)		# column, first of three lines
box = np.array([[{'.': FILL, '#': WHITE, '+': SHADOW}[c] for c in row] for row in BOX], np.int32)
ticked = box.copy()
for x, y in TICK:
	ticked[y + 1:y + 4, x] = WHITE
page_tiles = []


def page_cells(name, picture, palette, colours, comment):
	rows = []
	for y in range(0, picture.shape[0], 8):
		rows.append([])
		for x in range(0, picture.shape[1], 8):
			c = picture[y:y + 8, x:x + 8]
			if (c == c[0, 0]).all():
				rows[-1].append(FRONT if c[0, 0] == CLEAR else entry(canvas(8, 8, FILL), 0, TEXT))
				continue
			a = np.select([c == v for v in colours], (1, 2, 3)).astype(np.uint8)
			assert ((a > 0) == (c != CLEAR)).all(), name
			flips = (0, a), (HFLIP, a[:, ::-1]), (VFLIP, a[::-1]), (HFLIP | VFLIP, a[::-1, ::-1])
			found = next(((i, flip) for flip, b in flips for i, t in enumerate(page_tiles) if (t == b).all()), None)
			if not found:
				found = len(page_tiles), 0
				page_tiles.append(a)
			rows[-1].append((found[0], found[1] | palette << 10 | FRONT))
	return name, rows, comment


page_tables = [page_cells('page_window', window, 1, FRAME, 'behind the title: a hole'), page_cells('page_window_filled', over(window), 1, FRAME, 'over a room'),
	page_cells('page_boxes', np.vstack([box, ticked]), 0, TEXT, 'empty, ticked: two rows of two')]
PAGE_TILE = 512 - len(page_tiles)
for name, rows, comment in page_tables:
	table(name, [[PAGE_TILE + e[0] | e[1] if isinstance(e, tuple) else e for e in row] for row in rows], comment)
files['page_tiles'] = b''.join(pack(t, 2) for t in page_tiles)
constant('PAGE_TILE', PAGE_TILE)
constant('PAGE_TILES', len(page_tiles))
constant('WINDOW_COLS', WINDOW_COLS)
constant('WINDOW_ROWS', WINDOW_ROWS)
constant('PAGE_GREY', colour('686878'), 'letters of a line that cannot be chosen, and')
constant('PAGE_GREY_SHADOW', colour('101028'), '... their shadow')
constant('PAGE_LIGHT', colour('a8a8b8'), 'letters of the explanations below the lines')
super_source, super_files, super_constants = over_title.make()
rodata.extend(super_source)
files |= super_files
for name, value in super_constants.items():
	constant('SUPER_' + name, value)
saving_source, saving_files, saving_constants = saving.make()
rodata.extend(saving_source)
files |= saving_files
for name, value in saving_constants.items():
	constant('SAVING_' + name, value)


# The pictures that lie packed in the ROM, and the bytes of each piece of them. Only what a screen without a room sends: over a room there is no memory to unpack in but the packet, and it can be full
PACKED = {'title_tiles': len(files['title_tiles']), 'title_walkers': len(files['title_walkers']) // 5, 'super_pictures': super_constants['BYTES']}


def finish():
	if TILE_MENU + len(tiles) > C.TILE_QUESTION:		# (the question's, and the 44 of the pause's words and its plain frame, src/ui/pause.s, which end before the race's counter)
		raise SystemExit(f'{TILE_MENU + len(tiles)} fixed tiles, only {C.TILE_QUESTION} places')
	assert C.TILE_QUESTION + 44 <= C.TILE_CLOCK
	constant('TILE_MENU', TILE_MENU)
	constant('TILES_MENU', len(tiles))
	constant('TILE_FREE', TILE_MENU + len(tiles), 'from here on a menu may use all tiles')
	files['menu_tiles'] = b''.join(pack(t, 2) for t in tiles)
	names = [r.split(':')[0] for r in rodata if re.match(r'\w+:', r)]
	asm = ['; Written by convert/menus.py. Do not edit.', '.p816', '.segment "CODE7"'] + ['.export ' + n + ' : far' for n in names] + rodata
	# Bank C7 has the engine's second walk behind these tables: what is sent to video memory from wherever it lies goes to the pictures' bank when C7 is full
	away = {*saving_files, 'title_tiles', 'title_walkers'}
	small = [n for n, d in files.items() if len(d) < 6000 and n not in away]
	for name, data in files.items():
		if name in PACKED:			# src/ui/unpack.s copies them out, a piece at a time
			pieces = [lz.pack(data[i:i + PACKED[name]]) for i in range(0, len(data), PACKED[name])]
			at = [sum(map(len, pieces[:i])) for i in range(len(pieces))]
			(OUT / (name + '.bin')).write_bytes(b''.join(pieces))
			asm += ['.segment "PACKED"', f'.export {name} : far, {name}_at : far', f'{name}: .incbin "{name}.bin"', f'{name}_at:	.word ' + ', '.join(f'.loword({name}) + {n}' for n in at)]
			continue
		(OUT / (name + '.bin')).write_bytes(data)
		asm += [f'.segment "{"CODE7" if name in small and not name.endswith("_tops") else "UIPICS1" if name in super_files else "UIPICS2"}"', f'.export {name} : far', f'{name}: .incbin "{name}.bin"']
	(OUT / 'menu_data.s').write_text('\n'.join(asm) + '\n')
	(OUT / 'menu_gen.inc').write_text('; Written by convert/menus.py. Do not edit.\n' + '\n'.join(constants + ['.global %s : far' % n for n in names + list(files) + [n + '_at' for n in PACKED]]) + '\n')
	print(f'menus: {len(tiles)} more fixed tiles, {TILE_MENU + len(tiles)} of {FIRST_FREE}; {len(title_tiles)} tiles in the title; {len(variants)} forms of the selector; items in palette 1: {[i for i, w in enumerate(which) if w]}')
	print('; '.join(f'{n} {len(d)}' for n, d in files.items()))


if __name__ == '__main__':
	finish()
