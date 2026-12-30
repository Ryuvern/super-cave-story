#!/usr/bin/env python3
# Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
"""Turn the original's pictures and the font into the data of the interface.

Usage: convert.py <output folder>

Writes ui_gen.inc (numbers for the assembler), ui_data.s (tables in bank 0, .incbin lines) and the binary files. Everything
in the output folder comes from the original game and stays out of git.

Layer 3 has eight palettes of three colours (PALETTES). Each 8x8 cell of a picture gets the first palette that has all its
colours. A cell with too many colours gives some up in the order of SUBSTITUTES; the program lists how many pixels changed.
"""
import os
import sys
from pathlib import Path

import numpy as np

from art import BLACK, CLEAR, DARK_BLUE, FONT, NARROW, NARROW_BLANK, NARROW_STEP, NARROW_W, PROJECT, SPR, WHITE, frame_picture, image, rgb, snes, sprite, text_lines, tsc, with_edge
from art import le16 as words
from places import *		# noqa: F403

OUT = Path(sys.argv[1])
OUT.mkdir(parents=True, exist_ok=True)


def colour(text):
	return int(snes(tuple(bytes.fromhex(text))))


FILL, EDGE, EDGE_DARK = colour('182142'), colour('214263'), colour('081821')
SHADOW, ORANGE, BROWN = colour('391800'), colour('ffb500'), colour('8c4200')
RED, DARK_RED, LIGHT_BLUE = colour('e71842'), colour('8c0821'), colour('9cb5de')

PALETTES = [
	(FILL, WHITE, SHADOW),			# 0 text in the box; white digits and labels; white edges and shadows of the bars
	(FILL, EDGE, ORANGE),			# 1 box frames
	(ORANGE, BROWN, SHADOW),		# 2 experience bar
	(WHITE, SHADOW, DARK_RED),		# 3 the number in the health bar, and while a question is open ...
	(RED, DARK_RED, SHADOW),		# 4 the last tile of the health bar: status.s changes its first colour. In two rooms the Core's water has this palette
	(RED, ORANGE, DARK_RED),		# 5 health bar, and while a question is open ...
	(DARK_BLUE, WHITE, BLACK),		# 6 fade, stage name, text without a box
	(FILL, ORANGE, RED),			# 7 boss bar, edge of Yes/No
]
# ... these two: the display is away then (box.s, status.s)
QUESTION = {3: (WHITE, RED, DARK_RED), 5: (WHITE, RED, ORANGE)}
# While a text box is up the experience bar is away, and its palette has the darker teeth to the right of the frame and below it (frame_colours in box.s)
BOX = {2: (FILL, EDGE_DARK, ORANGE)}
SETS = {who: [some.get(p, colours) for p, colours in enumerate(PALETTES)] for who, some in ((False, {}), ('box', BOX), (True, {**QUESTION, **BOX}))}
SUBSTITUTES = [(EDGE_DARK, FILL), (LIGHT_BLUE, WHITE), (EDGE, FILL), (SHADOW, CLEAR), (DARK_RED, RED), (FILL, CLEAR)]
FRONT = 0x2000						# priority bit: in front of everything
HFLIP, VFLIP = 0x4000, 0x8000

# Tiles 0-287 are fixed or built one at a time; the text of the box follows
TILE_SOLID = 1						# colour 1 all over: the inside of the box, and the full fade in its own palette
TILE_TEXT = 512 - 4 * 2 * TEXT_COLS
NAME_COLS = 16
TILE_NAME = TILE_TEXT - NAME_COLS * 2
TILE_BOSS = TILE_NAME - 4
TILE_XP = TILE_BOSS - 5
TILE_HEALTH = TILE_XP - 5
TILE_QUESTION = 193					# the question where it does not stand on the grid of tiles, sent with it. In a room up to TILE_WATER, over the list up to TILE_CLOCK
TILE_WATER = 219						# the backgrounds', in the rooms with the Core's water
TILE_CLOCK = TILE_HEALTH - 5				# the race's counter; menus use this place, too, and it is sent again behind them

tiles, known, changed = [], {}, {}


# ---------------------------------------------------------------- 2 bits per pixel tiles

def pack(a, planes):
	"""8x8 colour numbers -> SNES tile."""
	bits = [np.packbits(a >> p & 1, axis=1).ravel() for p in range(planes)]
	return b''.join(np.stack(bits[p:p + 2], 1).tobytes() for p in range(0, planes, 2))


def numbered(cell, wanted=None, question=False):
	"""Colour numbers of a cell and its palette, or None. wanted: None = any palette, a number, or several. question: True or 'box' = the palettes of that time (SETS)"""
	used = set(cell.ravel().tolist()) - {CLEAR}
	for p, colours in enumerate(SETS[question] if question else PALETTES):
		if used <= set(colours) and (wanted is None or p in (wanted if isinstance(wanted, tuple) else (wanted,))):
			out = np.zeros((8, 8), np.uint8)
			for i, c in enumerate(colours):
				out[cell == c] = i + 1
			return out, p
	return None


def entry(cell, palette=None, what='', own=None, question=False):
	"""Add an 8x8 cell of colour words to the tiles. Returns its map entry. own: [tiles], {known}, first number: tiles that are sent only when they are needed"""
	cell = cell.copy()
	found = numbered(cell, palette, question)
	for old, new in SUBSTITUTES:
		if found:
			break
		if (cell == old).any():
			changed[what] = changed.get(what, 0) + int((cell == old).sum())
			cell[cell == old] = new
			found = numbered(cell, palette, question)
	if not found:
		raise SystemExit(f'{what}: no palette for {sorted(hex(c) for c in set(cell.ravel().tolist()))}')
	a, p = found
	for flip, b in ((0, a), (HFLIP, a[:, ::-1]), (VFLIP, a[::-1]), (HFLIP | VFLIP, a[::-1, ::-1])):
		if b.tobytes() in known:
			return known[b.tobytes()] | flip | p << 10 | FRONT
		if own and b.tobytes() in own[1]:
			return own[1][b.tobytes()] | flip | p << 10 | FRONT
	if own:
		own[1][a.tobytes()] = own[2] + len(own[0])
		own[0].append(a)
		return own[1][a.tobytes()] | p << 10 | FRONT
	known[a.tobytes()] = len(tiles)
	tiles.append(a)
	return known[a.tobytes()] | p << 10 | FRONT


def cells(picture, what, palette=None, own=None, question=False):
	"""Cut a picture into map entries, row by row."""
	h, w = picture.shape
	return [[entry(picture[y:y + 8, x:x + 8], palette, what, own, question) for x in range(0, w, 8)] for y in range(0, h, 8)]


def canvas(w, h, colour=CLEAR):
	return np.full((h, w), colour, np.uint16)


def put(a, x, y, p):
	part = a[y:y + p.shape[0], x:x + p.shape[1]]
	p = p[:part.shape[0], :part.shape[1]]
	part[p != CLEAR] = p[p != CLEAR]


def solid(c, palette):
	return entry(np.full((8, 8), c, np.uint16), palette)


# ---------------------------------------------------------------- output

rodata, constants, files = [], [], {}


def table(name, rows, comment=''):
	rows = rows if isinstance(rows[0], (list, tuple)) else [rows]
	rodata.append(f'{name}:{"	; " + comment if comment else ""}')
	for r in rows:
		rodata.append('	.word ' + ', '.join('$%04X' % (v & 0xFFFF) for v in r))


def constant(name, value, comment=''):
	constants.append(f'{name}\t= {value}' + (f'\t\t; {comment}' if comment else ''))


# ---------------------------------------------------------------- box, prompts, bars

entry(canvas(8, 8), 0)
assert solid(FILL, 0) & 0x3FF == solid(DARK_BLUE, 6) & 0x3FF == TILE_SOLID

frame = frame_picture(BOX_W, BOX_H)
MAP_SHIFT = (-TEXT_X) % 8			# the box's rows of the map scroll by this much, so that text starts on a tile edge
box = canvas(256, 72)
put(box, BOX_X + MAP_SHIFT, 0, frame)
box_rows = cells(box[:64], 'box', question='box')
turned = canvas(256, 16)			# the sides again, half a tile further up, for the moments of scrolling
put(turned, 0, 0, box[12:28])
turned_row = cells(turned[:8], 'box', question='box')[0]
first = (TEXT_X + MAP_SHIFT) // 8
sides = [c for c in range(32) if not first <= c < first + TEXT_COLS]
table('box_top', box_rows[0], 'map entries of the frame: top row,')
table('box_side', box_rows[1], '  a row beside the text,')
table('box_side_turned', turned_row, '  the same while the text stands between two rows,')
table('box_bottom', box_rows[7], '  bottom row')

PROMPT_Y = ITEM_Y
prompt = canvas(256, 48)
put(prompt, ITEM_X, 0, frame_picture(ITEM_W, ITEM_H))
picture_x, hole_y = ITEM_X + 20, (ITEM_H - 16) // 2		# an item's picture begins 20 points behind the box's edge, a weapon's 28 (0x421F10)
hole_x, hole_end = picture_x // 8 * 8, (picture_x + 32 + 7) // 8 * 8
assert hole_y % 8 == 0
prompt[hole_y:hole_y + 16, hole_x:hole_end] = CLEAR
constant('FILL_X', hole_x, "the item box's hole for its picture")
constant('FILL_END', hole_end)
c0, c1 = ITEM_X // 8, (ITEM_X + ITEM_W + 7) // 8
constant('ITEM_COL', c0)
constant('ITEM_COLS', c1 - c0)
table('item_rows', [r[c0:c1] for r in cells(prompt[:32], 'item box', question='box')], 'item box, four rows')
c0, c1 = (YESNO_X + HAND_YES) // 8, 32
constant('YESNO_COL', c0)
constant('YESNO_COLS', c1 - c0)
constant('YESNO_ROW', (YESNO_Y - PROMPT_Y) // 8, 'its first row, counted from the item box')
for name, hand in (('yesno_rows', None), ('yesno_rows_yes', HAND_YES), ('yesno_rows_no', HAND_NO)):
	a = canvas(256, 32)
	put(a, YESNO_X, 0, sprite('YESNO'))
	if hand is not None:
		put(a, YESNO_X + hand, HAND_Y, sprite('YESNOHAND'))
	table(name, [r[c0:c1] for r in cells(a, name, question=True)])
# Its first column lies on the item box's right edge when both are open: this column's upper two cells with the edge in them, without the hand, at Yes, at No
beside = []
for hand in (None, HAND_YES, HAND_NO):
	a = canvas(256, 32)
	put(a, 0, 0, prompt[YESNO_Y - PROMPT_Y:])
	put(a, YESNO_X, 0, sprite('YESNO'))
	if hand is not None:
		put(a, YESNO_X + hand, HAND_Y, sprite('YESNOHAND'))
	beside += [r[0] for r in cells(a[:ITEM_H - YESNO_Y + PROMPT_Y, c0 * 8:c0 * 8 + 8], 'yesno beside an item', question=True)]
assert len(beside) == 6
table('item_beside_yesno', beside)
# Beside an item box the question rises alone, while the box stands still: in its second step it is half a tile lower. Its first column has nothing of it then
rising = [], {}, TILE_QUESTION
a = canvas(256, 40)
put(a, YESNO_X, 4, sprite('YESNO'))
table('yesno_rising', [r[c0 + 1:c1] for r in cells(a[:32], 'yesno_rising', own=rising, question=True)], 'four rows, without the first column')
files['yesno_rising_tiles'] = b''.join(pack(t, 2) for t in rising[0])
constant('YESNO_RISING_BYTES', len(files['yesno_rising_tiles']))
if len(rising[0]) > TILE_WATER - TILE_QUESTION:
	raise SystemExit(f'the rising question needs {len(rising[0])} tiles')
# Its end lies on the box below, over the frame's first row of the map: 10 lines of it in the first of these two steps, then 6, and 2 when it has come to rest. The two lines of the
# first step that lie behind this row are points of the darker teeth on the box's blue only. The tiles' numbers are those of the race's counter; box.s puts them
# behind the rising question's in a room
over_first = (YESNO_X + MAP_SHIFT) // 8
over_rows, over_tiles = [], []
for down in (8, 4, 0):
	own = [], {}, TILE_CLOCK
	a = box[:8].copy()
	put(a, YESNO_X + MAP_SHIFT, 0, sprite('YESNO')[BOX_LOW_Y - YESNO_Y - down:])
	over_rows.append(cells(a[:, over_first * 8:], 'yesno over the box', own=own, question=True)[0])
	over_tiles.append(b''.join(pack(t, 2) for t in own[0]))
over_tiles = [t.ljust(max(map(len, over_tiles)), b'\0') for t in over_tiles]
if len(over_tiles[0]) > (TILE_HEALTH - TILE_CLOCK) * 16:
	raise SystemExit(f'the question over the box needs {[len(t) // 16 for t in over_tiles]} tiles')
table('yesno_over_box', over_rows, "the frame's top row under the question: 8 lines lower, 4 lines lower, at rest")
files['yesno_over_tiles'] = b''.join(over_tiles)
constant('OVER_COL', over_first)
constant('OVER_COLS', 32 - over_first)
constant('OVER_BYTES', len(over_tiles[0]))

digits = [entry(sprite('WHITENUMBERS', d), 0, 'digit') for d in range(12)]
table('digit_tiles', digits, 'white digits, slash')
table('level_tiles', cells(sprite_wide := np.pad(sprite('XPLEVELICON'), ((0, 0), (0, 4)), constant_values=CLEAR), 'Lv')[0], '"Lv"')
table('no_ammo_tiles', cells(sprite('NAAMMO'), 'no ammunition')[0], '"--"')

# The bars. Their first, seventh and eighth line and what lies between have more than three colours together, so they are two rows of the map: a list of regions (ui.s) puts the
# lines of the one between those of the other. The outer lines ("rim") never change, and the inner ones have a palette without white
bar = sprite('HEALTHBAR').copy()
inner = bar.copy()
inner[7] = CLEAR
table('heart_tiles', cells(inner[:, :8], 'heart', 5)[0], 'the heart')
outer = bar.copy()
outer[1:6] = CLEAR
table('heart_rim', cells(outer[:, :8], 'heart', 4)[0] + cells(np.where(outer == RED, DARK_RED, outer)[:, :8], 'heart', 3)[0], 'its outer lines; the same without its lowest point, where palette 4 is the water')
hp_digits = []
for d in range(10):
	a = bar[:, 8:16].copy()
	put(a, 0, 0, sprite('WHITENUMBERS', d))
	hp_digits.append(entry(a, 3, 'health digit'))
table('health_digit_tiles', hp_digits + [entry(bar[:, 8:16], 3, 'health digit')], 'its number, and the place of a digit that is not there')
table('health_rim', cells(outer[:, 24:], 'health bar', 0)[0], 'the outer lines of the bar')

bar = sprite('XPBAR', 0)
outer = bar.copy()
outer[1:6] = CLEAR
table('xp_rim', cells(outer, 'experience bar', 0)[0])
most = bar.copy()
put(most, 0, 0, sprite('XPBAR', 3))
inner, outer = most.copy(), most.copy()
inner[[0, 6, 7]] = CLEAR
outer[1:6] = CLEAR
table('xp_max_tiles', cells(inner, 'MAX', 2)[0], 'experience bar with "MAX"')
# White and shadow have the first and the last tile, orange, brown and shadow the three between: six points at the corners have the wrong one of them
outer[:, 24:32][outer[:, 24:32] == WHITE] = BROWN
for x in (0, 32):
	outer[:, x:x + 8][np.isin(outer[:, x:x + 8], (ORANGE, BROWN))] = WHITE
table('xp_max_rim', cells(outer, 'MAX')[0])

# The red mark of the first picture has white in it: status.s gives it palette 7 with these colours, or with a boss's bar on the screen puts white in the place of palette 5's orange
# while no lost health shows
PALETTES[5] = (RED, WHITE, DARK_RED)
for f in range(2):
	table(f'air_tiles_{f}', [entry(sprite('AIR', f)[:, :8], 5, 'air')] + cells(sprite('AIR', f)[:, 8:], 'air')[0])
PALETTES[5] = (RED, ORANGE, DARK_RED)
def over_fade(a):
	"""The same picture on the colour of the fade, in the fade's palette: white stays, everything darker becomes black."""
	light = rgb(np.where(a == CLEAR, 0, a).astype(np.uint16)).astype(int).sum(-1) > 3 * 128
	return np.where(a == CLEAR, DARK_BLUE, np.where(light, WHITE, BLACK)).astype(np.uint16)


# While a fade runs under the display, what is not opaque needs the fade's colour behind it
filled = [], {}, TILE_QUESTION


def on_fade(a):
	return [entry(over_fade(a[:, x:x + 8]), 6, 'on the fade', filled) for x in range(0, a.shape[1], 8)]


# The Nikumaru counter (0x41A430). Its digits of ten and more minutes and its two pictures stand on the grid of tiles; behind them the minutes' last digit, 6 points further
# right a mark, the seconds half a tile off the grid, a mark, and the tenths are five tiles that are sent as they change: one picture for each number that a tile can show
table('clock_open', [entry(np.pad(p, ((0, 8 - p.shape[0]), (0, 8 - p.shape[1])), constant_values=CLEAR), None, 'clock')
	for p in [sprite('WHITENUMBERS', d) for d in range(10)] + [sprite('NIKU_CLOCK', f) for f in (0, 1)]] + [FRONT], 'ten digits, two pictures of the clock, an empty cell')


table('clock_filled', [entry(over_fade(np.pad(p, ((0, 8 - p.shape[0]), (0, 8 - p.shape[1])), constant_values=CLEAR)), 6, 'clock')
	for p in [sprite('WHITENUMBERS', d) for d in range(10)] + [sprite('NIKU_CLOCK', f) for f in (0, 1)]] + [solid(DARK_BLUE, 6)])


def clock_tile(column, minutes=0, seconds=0, tenths=0):
	"""The 8 points of the counter from this column of the screen's tiles on, as the original draws it from x = 16"""
	a = canvas(256, 8)
	for x, d in ((40, minutes), (52, seconds // 10), (60, seconds % 10), (72, tenths)):
		put(a, x, 0, sprite('WHITENUMBERS', d))
	put(a, 46, 0, sprite('NIKU_PUNC'))
	a = a[:, column * 8:column * 8 + 8]
	return np.where((a != CLEAR) & (a != WHITE), SHADOW, a).astype(np.uint16)		# (the marks' shadow is another dark brown)


CLOCK_TILES = [clock_tile(5, minutes=d) for d in range(10)] + [clock_tile(6, seconds=10 * d) for d in range(6)] + [clock_tile(7, seconds=n) for n in range(60)] \
	+ [clock_tile(8, seconds=d) for d in range(10)] + [clock_tile(9, tenths=d) for d in range(10)]
files['clock_tiles'] = b''.join(pack(numbered(a, p)[0], 2) for change, p in ((lambda a: a, 0), (over_fade, 6)) for a in map(change, CLOCK_TILES))

wide = np.pad(sprite('XPLEVELICON'), ((0, 0), (0, 4)), constant_values=CLEAR)
open_cells = digits[:12] + cells(wide, 'Lv')[0] + cells(sprite('NAAMMO'), 'no ammunition')[0]
filled_cells = [e for d in range(12) for e in on_fade(sprite('WHITENUMBERS', d))] + on_fade(wide) + on_fade(sprite('NAAMMO'))
table('fade_open', open_cells, 'cells of the display that the fade shows through,')
table('fade_filled', filled_cells, '  and the same on the fade')
constant('FADED_CELLS', len(open_cells))
files['fade_filled_tiles'] = b''.join(pack(t, 2) for t in filled[0])
constant('FADE_FILLED_BYTES', len(files['fade_filled_tiles']))

boss = canvas(256, 24)
top = BOSS_Y - 200
put(boss, BOSS_X, top, sprite('TEXTBOX', 0))
put(boss, BOSS_X, top + 8, sprite('TEXTBOX', 2))
put(boss, BOSS_X + 8, top + 4, sprite('BOSSHPICON'))
heart = boss[top + 4:top + 12, BOSS_X + 32:BOSS_X + 40]		# its shadow has no colour left: box inside, or the room would show through
changed['boss bar'] = int((heart == SHADOW).sum())
heart[heart == SHADOW] = FILL
boss_cells = cells(boss, 'boss bar')
table('boss_rows', boss_cells, 'three rows, the bar still empty')
# The map of the room has the colours of the frame's palette for itself. While it is open the frame has the bar's own palette, which has the gold but not EDGE
frame = sorted({v & 0x3FF for row in boss_cells for v in row if v >> 10 & 7 == 1})
constant('FRAME_TILE', frame[0], 'the first tile of the boss bar\'s frame')
constant('FRAME_TILES', frame[-1] + 1 - frame[0])
assert PALETTES[1] == (FILL, EDGE, ORANGE) and PALETTES[7][:2] == (FILL, ORANGE)
others = {v & 0x3FF for row in boss_cells for v in row if v >> 10 & 7 == 7 and frame[0] <= v & 0x3FF <= frame[-1]}
assert len(others) == 1
constant('FRAME_HEART', *others, 'the one tile between them that has the bar\'s palette anyway')
files['boss_frame_7'] = b''.join(pack(np.array([0, 1, 1, 2], np.uint8)[tiles[t]] if t in frame else tiles[t], 2) for t in range(frame[0], frame[-1] + 1))
constant('BOSS_COL', (BOSS_X + 40) // 8)
seen = np.flatnonzero((boss != CLEAR).any(1))
constant('BOSS_FROM', int(seen[0]), 'lines of the three rows that have something of the bar: the first one')
constant('BOSS_TO', int(seen[-1]) + 1, '... and the one behind the last')
gold = np.flatnonzero((boss == ORANGE).sum(1) > BOSS_W // 2)
constant('BOSS_BOX', int(gold[0]), 'the same without the darker teeth above and below its frame')
constant('BOSS_BOX_TO', int(gold[-1]) + 1)
constant('BOSS_COLS', (BOSS_W + 7) // 8)
assert (BOSS_X + 40) % 8 == 0
full = np.full((8, 8), FILL, np.uint16)
for name, c in (('BOSS_RED', RED), ('BOSS_ORANGE', ORANGE)):
	a = full.copy()
	a[1:6] = c
	constant(name, '$%04X' % entry(a, 7))
constant('BOSS_EMPTY', '$%04X' % (TILE_SOLID | 7 << 10 | FRONT))
constant('BOSS_DARK', '$%04X' % entry(np.full((8, 8), DARK_RED, np.uint16), 5), 'the first line of the red')

# ---------------------------------------------------------------- fade

# On the first and the last three lines of the text box its teeth stand on the fade. With the frame's gold a cell would have four colours, but the gold begins on the line behind
# them, so in the time of a fade these lines are rows of their own. Each picture of the fade has two tiles, the lower half of its cell, and they have both rows' teeth: the upper
# ones on their lines 4 to 6, the lower ones on 1 to 3. The lower row's teeth have the darker blue where the upper row's have the lighter one: the same number in another palette
assert BOX_LOW_Y % 16 == 12 and (BOX_LOW_Y + BOX_H) % 16 == 12
TEETH, TEETH_LOW = (FILL, EDGE, DARK_BLUE), (FILL, EDGE_DARK, DARK_BLUE)
teeth = b''
for f in range(16):
	for x in (0, 8):
		a = np.where(sprite('FADE_DIAMOND', f)[8:, x:x + 8] != CLEAR, DARK_BLUE, CLEAR).astype(np.uint16)
		for line, strip in ((4, sprite('TEXTBOX', 0)[:3]), (1, sprite('TEXTBOX', 2)[5:])):
			strip = np.roll(strip[:, 8:16], BOX_X, 1)
			a[line:line + 3] = np.where(strip == CLEAR, a[line:line + 3], np.where(strip == EDGE_DARK, EDGE, strip))
		number = np.zeros((8, 8), np.uint8)
		for i, c in enumerate(TEETH):
			number[a == c] = i + 1
		assert ((number > 0) == (a != CLEAR)).all()
		teeth += pack(number, 2)
files['teeth_tiles'] = teeth
files['teeth_colours'] = words(*TEETH_LOW, 0, *TEETH)		# palettes 3 and 4
constant('TILE_TEETH', TILE_QUESTION)

quarters, bits = [], b''
for f in range(16):
	a = np.where(sprite('FADE_DIAMOND', f) != CLEAR, DARK_BLUE, CLEAR).astype(np.uint16)
	quarters += sum(cells(a, 'fade', 6), [])
	for y in (0, 8):
		for x in (0, 8):
			bits += np.packbits(a[y:y + 8, x:x + 8] == DARK_BLUE, axis=1).tobytes()
RAMP_LOW, RAMP_HIGH = 24, 40			# the ramps reach from picture -24 to picture 39; fade.s needs -21 to 37


def step_cells(step, half):
	"""The two map entries of one half (0 upper, 1 lower) of a cell with this picture of the fade, 0 (empty) to 15 (full)."""
	return quarters[max(0, min(step, 15)) * 4 + half * 2:][:2]


# In the fade each cell is one picture further than its neighbour, so a row is a piece of one of these
lines = []
for name, steps in (('ramp_up', range(-RAMP_LOW, RAMP_HIGH)), ('ramp_down', range(RAMP_HIGH - 1, -RAMP_LOW - 1, -1))):
	for half in (0, 1):
		lines.append(f'{name}:' if half == 0 else f'{name}_lower:')
		lines += ['	.word ' + ', '.join('$%04X' % v for v in step_cells(s, half)) for s in steps]
for half, name in enumerate(('flat_upper', 'flat_lower')):
	lines.append(f'{name}:')
	lines += ['	.word ' + ', '.join('$%04X' % v for v in step_cells(s, half) * 16) for s in range(16)]
lines.append('fade_words:	; the same as pixels, for the stage name: 8 words for each quarter of each step')
for i in range(0, len(bits), 8):
	lines.append('	.word ' + ', '.join('$%04X' % b for b in bits[i:i + 8]))
lines += ['RAMP_BYTES	= ramp_up_lower - ramp_up', f'RAMP_LOW	= {RAMP_LOW}', f'RAMP_HIGH	= {RAMP_HIGH}']
(OUT / 'fade_ramps.inc').write_text('; Written by src/ui/convert/convert.py. Do not edit.\n' + '\n'.join(lines) + '\n')

# Beside the box the two windows make the fade (box_cuts.s): for each picture and each of its 16 lines what of the points beside the box is covered, as a window's two edges
BESIDE = 6							# points between the screen's edge and the box
JAGGED = 4							# ... and of the box's own edge, which has gaps
cuts = {'cut_left': [], 'cut_right': []}
for f in range(16):
	for row in sprite('FADE_DIAMOND', f) != CLEAR:
		left, right = row[:BESIDE], row[16 - BESIDE:]
		n, m = int(left.sum()), int(right.sum())
		assert left[:n].all() and right[BESIDE - m:].all(), 'the fade is no longer open in the middle of its cells'
		cuts['cut_left'].append(1 if n == 0 else (n if n < BESIDE else BESIDE + JAGGED) - 1 << 8)
		cuts['cut_right'].append(1 if m == 0 else 0xFF00 | 256 - (m if m < BESIDE else BESIDE + JAGGED))
(OUT / 'box_cuts.inc').write_text('; Written by src/ui/convert/convert.py. Do not edit.\n' + ''.join(f'{name}:\n' + ''.join('	.word ' + ', '.join('$%04X' % v for v in words[at:at + 16]) + '\n'
	for at in range(0, 256, 16)) for name, words in cuts.items()))

# The Core's water in a fade (fade_water.s): the fade's pictures with both planes set, and the points of the water's picture: line, column, colour 1 or 2. The third colour, that
# of two points of the surface, is the fade's meanwhile, and they have the second
water = image('bkWater.pbm')
surface = water[16:48].copy()						# as src/backgrounds/convert.py, water_data
surface[:16][water[:16] != CLEAR] = water[:16][water[:16] != CLEAR]
shades = sorted(set(np.unique(water).tolist()) - {CLEAR})
assert len(shades) == 3


def points(a):
	a = np.roll(a, 8, axis=1)					# the text layer's column 0 = the room's point 0
	return [int(y) << 8 | (32 if a[y, x] != shades[0] else 0) | int(x) for y, x in zip(*np.nonzero(a != CLEAR))]


crest, body = points(surface[:16]), points(water[16:48])
def strips(a, twice):
	"""The picture, 32 points wide, as columns of 8 points for each of eight places sideways: line by line, both planes of a line together"""
	a = np.roll(a, 8, axis=1)
	numbers = np.where(a == CLEAR, 0, np.searchsorted(shades, a) + 1)
	out = b''
	for shift in range(8):
		for column in range(4):
			part = np.roll(numbers, -(shift + 8 * column), axis=1)[:, :8]
			out += np.stack([np.packbits(part & 1, axis=1)[:, 0], np.packbits(part >> 1 & 1, axis=1)[:, 0]], 1).tobytes() * (2 if twice else 1)
	return out


# The same water between the cells of the status display (fade_water.s, beside_water)
files['water_strips'] = strips(water[16:48], True)
files['surface_strips'] = strips(np.concatenate([np.full((8, 32), CLEAR, water.dtype), surface[:24]]), False)

masks = [b * 0x101 for b in bits]
lines = [f'CREST_FIRST	= {crest[0] >> 8}			; the first line of the surface that has a point', f'CREST_DOTS	= {len(crest)}', f'BODY_DOTS	= {len(body)}', '.segment UI_CODE']
for name, values in (('crest_dots', crest), ('body_dots', body), ('water_masks', masks), ('water_dark_blue', [DARK_BLUE]), ('water_third', [shades[2]])):
	lines.append(f'{name}:')
	lines += ['	.word ' + ', '.join('$%04X' % v for v in values[at:at + 16]) for at in range(0, len(values), 16)]
(OUT / 'fade_water.inc').write_text('; Written by src/ui/convert/convert.py. Do not edit.\n' + '\n'.join(lines) + '\n')

# ---------------------------------------------------------------- font: the letters of the bitmap

LETTER_ROWS = 13					# 12 and the edge below
FIRST_CHAR = 32
CURSOR_CHAR = 127


# Every letter lies in the ROM once, and the SA-1's multiplier moves its rows to their place in the bitmap (letter_put and narrow_put in box.s). A row is a word.
# A point that stands p points right of the cell's left edge is bit 6 - p of a byte, so the row times 2 ^ (9 - x mod 8) has the left column of the bitmap in its high byte and
# the right one in its low byte. For the box both bytes of the word are the row: the product of the word then holds each column twice, which are its two bit
# planes, and the masks below take away what belongs to the other column. With an edge the low byte is the edge (colour 1) and the high byte the white, one
# point further right. A wide letter with its edge is eight points wide: there point p is bit 7 - p, the multiplier is half as large, and bit 15, the word's sign, stays 0, because
# white begins at point 1.


def letter_rows(code, edge):
	"""13 rows of a wide letter. With an edge the cursor stands one row further down: it alone is white in its first row."""
	g = FONT.bits.get(code, FONT.bits[32]).astype(bool)
	down = int(edge and code == CURSOR_CHAR)
	white = np.zeros((LETTER_ROWS + 2, 10), bool)		# with a border, so that no edge is lost unseen
	white[1 + down:13 + down, 1 + edge:7 + edge] = g
	dark = with_edge(white) & ~white
	assert not edge or not dark[[0, -1]].any() and not dark[:, [0, -1]].any() and not white[:, 1].any(), chr(code)
	bits = lambda a: [sum(int(p) << 6 + edge - x for x, p in enumerate(row)) for row in a[1:-1, 1:8 + edge]]
	return [d | w << 8 for d, w in zip(bits(dark), bits(white))] if edge else [w * 0x101 for w in bits(white)]	# exclusive-or turns colour 1 of the box into 2; colour 2 white, 1 the fade's dark blue, on 0


for name, edge in (('letters', False), ('letters_edge', True)):
	files[name] = b''.join(words(*letter_rows(c, edge)) for c in range(FIRST_CHAR, 128))
widths = [FONT.left.get(c, 0) | FONT.width.get(c, 4) + 1 << 8 for c in range(FIRST_CHAR, 128)]
table('letter_widths', [widths[i:i + 16] for i in range(0, 96, 16)], 'proportional text: empty columns to skip | step << 8')
constant('LETTER_BYTES', LETTER_ROWS * 2)

# The narrow letters (the option "Letters").
NARROW_LAST = 126


def narrow_rows(code, edge):
	g = NARROW.get(code, NARROW_BLANK)
	white = np.zeros((LETTER_ROWS + 2, NARROW_W + 4), bool)
	white[1:13, 1 + edge:1 + edge + NARROW_W] = g
	dark = with_edge(white) & ~white
	assert not edge or not dark[[0, -1]].any() and not dark[:, [0, -1]].any() and not white[:, -2].any(), chr(code)
	bits = lambda a: [sum(int(p) << 6 - x for x, p in enumerate(row)) for row in a[1:-1, 1:8]]
	return [d | w << 8 for d, w in zip(bits(dark), bits(white))] if edge else [w * 0x101 for w in bits(white)]


for name, edge in (('narrow_plain', False), ('narrow_edge', True)):
	files[name] = b''.join(words(*narrow_rows(c, edge)) for c in range(FIRST_CHAR, NARROW_LAST + 1))
table('narrow_shifts', [(1 << 9 - s, 0xFF00 | 0xFF >> s, 0xFF | (~(0xFF >> s) & 0xFF) << 8) for s in range(8)], 'for each place in a column: the multiplier, and what of the product is the left and the right column')
constant('NARROW_LAST', NARROW_LAST, 'the last narrow letter; the cursor is the wide font\'s')
constant('NARROW_STEP', NARROW_STEP)
# The lines that the author set in the middle with blanks (tools/data/tsc.py, centred) have other blanks in the data, for the wide letters. With the narrow ones
# they stand where the original has them: so many points further right. A line is known by its letters and its blanks.
leads = {}
for line in text_lines():
	theirs = line['text'].encode('latin1')
	ours = tsc.centred(theirs)
	key = len(ours) | len(ours) - len(ours.lstrip(b' ')) << 8
	if ours != theirs:
		assert line['whole'] and theirs.lstrip(b' ') == ours.lstrip(b' ') and leads.get(key, len(theirs) - len(ours)) == len(theirs) - len(ours), line
		leads[key] = len(theirs) - len(ours)
for line in text_lines():
	theirs = line['text'].encode('latin1')
	assert tsc.centred(theirs) != theirs or not line['whole'] or len(theirs) | len(theirs) - len(theirs.lstrip(b' ')) << 8 not in leads, line
table('narrow_leads', [(key, NARROW_STEP * more) for key, more in sorted(leads.items())], 'letters | blanks in front << 8 of a whole line; points')
constant('NARROW_LEADS', len(leads))
constant('FIRST_CHAR', FIRST_CHAR)
constant('CURSOR_CHAR', CURSOR_CHAR)

# ---------------------------------------------------------------- pictures shown with sprites


def sprite_data(picture, palette):
	"""A picture in 16x16 cells -> (upper halves, lower halves). Colour numbers from the list `palette` (number 1 first)."""
	h, w = picture.shape
	a = np.zeros((h, w), np.uint8)
	for i, c in enumerate(palette):
		a[picture == c] = i + 1
	assert ((a > 0) == (picture != CLEAR)).all()
	upper = b''.join(pack(a[y:y + 8, x:x + 8], 4) for y in range(0, h, 16) for x in range(0, w, 8))
	lower = b''.join(pack(a[y + 8:y + 16, x:x + 8], 4) for y in range(0, h, 16) for x in range(0, w, 8))
	return upper, lower


def merge_colours(a, most):
	"""Join the two nearest colours until no more than `most` are left. Returns how many pixels changed."""
	count = 0
	while True:
		used, n = np.unique(a[a != CLEAR], return_counts=True)
		if len(used) <= most:
			return count
		v = np.stack([used & 31, used >> 5 & 31, used >> 10 & 31], 1).astype(int)
		d = ((v[:, None] - v[None]) ** 2).sum(-1) * np.minimum(n[:, None], n[None])
		d[np.diag_indices(len(d))] = 1 << 30
		i, j = np.unravel_index(d.argmin(), d.shape)
		if n[i] > n[j]:
			i, j = j, i
		count += int(n[i])
		a[a == used[i]] = used[j]


def palette_words(colours):
	return words(0, *(list(colours) + [0] * (15 - len(colours))))


# Faces: nine cells; the first eight fill two rows of 16 tiles in VRAM
faces = b''
merged = {}
for f in range(len(SPR['FACES'].frames)):
	a = sprite('FACES', f).copy()
	n = merge_colours(a, 15)
	if n:
		merged[f] = n
	if (a != CLEAR).any():			# face 21 has two holes: the box shows there, but behind our sprites is the room
		a[a == CLEAR] = FILL
	colours = [int(c) for c in np.unique(a[a != CLEAR])]
	assert len(colours) <= 15
	upper, lower = sprite_data(a, colours)
	faces += lower[512:] + upper[:512] + lower[:512] + upper[512:] + palette_words(colours)		# load_face: the ninth part's lower half lies in front of the eight others
FACE_BYTES = 1152 + 32
files['faces'] = faces

# Weapon icons of the status display, 16x16, one palette for all
icons = [np.pad(sprite('ARMSICONS', f), ((0, 2), (0, 2)), constant_values=CLEAR) for f in range(len(SPR['ARMSICONS'].frames))]
colours = sorted({c for a in icons for c in a.ravel().tolist()} - {CLEAR})
assert len(colours) <= 15
files['icons'] = b''.join(b''.join(sprite_data(a, colours)) for a in icons)
assert len(colours) < 15
# ... and the same on the colour of the fade, for the rooms where it runs under the display
files['icons_filled'] = b''.join(b''.join(sprite_data(np.where(a == CLEAR, DARK_BLUE, a), colours + [DARK_BLUE])) for a in icons)
# What a cell of layer 3 keeps where an icon stands a point to the right of its corner and a point below (status.s, ammo_cut): for each of its 16 lines the points of the left tile that stay,
# in both bit planes, then the right one's
files['icon_covers'] = b''.join(b''.join(bytes([row >> 8, row >> 8, row & 0xFF, row & 0xFF]) for row in
	[0xFFFF] + [0xFFFF ^ sum(1 << 15 - x for x in range(16) if line[x] != CLEAR) >> 1 for line in a[:15]]) for a in icons)
files['icon_palette'] = palette_words(colours + [DARK_BLUE])

# Pictures for the item box, 32x16 with a palette each: weapons first, then items. A third cell in the box's colour comes with each. Beside a face
# they stand in the room's palette 6. At eight of these moments nothing on the screen has its colours; in Momo's hideout her rocket has, so the three
# items that she shows leave its entries as they are. So this belongs to the art of the game's rooms: src/join/room_items.py looks whether it is the same.
MOMOS_ITEMS, PAL_BESIDE = (27, 28, 29), 6
rooms = Path(os.environ.get('COLOUR_ART', PROJECT / 'build/room/art')) / 'rooms'
rocket = np.frombuffer((rooms / '58_Momo/obj.pal').read_bytes(), '<u2').reshape(8, 16)[PAL_BESIDE].tolist()
assert {c for f in range(len(SPR['ROCKET'].frames)) for c in sprite('ROCKET', f).ravel().tolist()} - {CLEAR} == set(rocket) - {0}, 'the rocket has other colours'
pictures = b''
for sheet in ('ARMSICONS', 'ITEMIMAGE'):
	for f in range(len(SPR[sheet].frames)):
		a = canvas(32, 16)
		p = sprite(sheet, f)
		put(a, (32 - p.shape[1]) // 2, (16 - p.shape[0]) // 2, p)
		colours = sorted(set(a.ravel().tolist()) - {CLEAR, FILL})
		entries = rocket[1:] if sheet == 'ITEMIMAGE' and f in MOMOS_ITEMS else [0] * 15
		*free, last = [n for n, c in enumerate(entries, 1) if not c]
		assert len(colours) <= len(free), (sheet, f)
		cell = np.zeros((16, 32), np.uint8)
		for c, n in (*zip(colours, free), (FILL, last)):
			cell[a == c] = n
			entries[n - 1] = c
		upper, lower = (b''.join(pack(cell[y:y + 8, x:x + 8], 4) for x in range(0, 32, 8)) for y in (0, 8))
		fill_row = pack(np.full((8, 8), last, np.uint8), 4) * 2
		pictures += upper + fill_row + lower + fill_row + palette_words(entries)
files['pictures'] = pictures
# An empty line of text: the box's colour, or nothing for text without a box
files['empty_line_box'] = b'\xff\0' * (TEXT_COLS * 16)
files['empty_line_bare'] = bytes(TEXT_COLS * 32)
constant('PICTURE_BYTES', 384 + 32)
constant('PICTURE_ITEMS', len(SPR['ARMSICONS'].frames), 'number of the first item picture')
constant('FACE_BYTES', FACE_BYTES)

# ---------------------------------------------------------------- numbers for the assembler

for name, value in dict(BOX_LOW_Y=BOX_LOW_Y, BOX_HIGH_Y=BOX_HIGH_Y, WINDOW_Y=WINDOW_Y, WINDOW_H=WINDOW_H, LINE_H=LINE_H, GLYPH_Y=GLYPH_Y,
		TEXT_X=TEXT_X, FACE_STEP=FACE_STEP, BOX_H=BOX_H, MAP_SHIFT=MAP_SHIFT, TEXT_COL=first, TEXT_COLS=TEXT_COLS, PROMPT_Y=PROMPT_Y,
		PICTURE_X=picture_x, LIST_PROMPT_Y=LIST_PROMPT_Y, TILE_QUESTION=TILE_QUESTION, TILE_WATER=TILE_WATER, PICTURE_Y=PROMPT_Y + hole_y, STATUS_X=STATUS_X, STATUS_Y=STATUS_Y, NAME_Y=NAME_Y, NAME_COLS=NAME_COLS,
		NAME_COL=(SCREEN_W // 8 - NAME_COLS) // 2, NAME_ROW=NAME_Y // 8, WEAPONS_X=WEAPONS_X, BOSS_W=BOSS_W, BOSS_ROW=25,
		TILE_SOLID=TILE_SOLID, TILE_TEXT=TILE_TEXT, TILE_NAME=TILE_NAME, TILE_BOSS=TILE_BOSS, TILE_XP=TILE_XP,
		TILE_HEALTH=TILE_HEALTH, TILE_CLOCK=TILE_CLOCK, TILES_FIXED=len(tiles), FRONT='$2000').items():
	constant(name, value)
constant('FADED', '$%04X' % (TILE_SOLID | 6 << 10 | FRONT), 'map entry of the full fade')
constant('BOX_EMPTY', '$%04X' % (TILE_SOLID | FRONT), 'map entry of the empty box')
if len(tiles) > TILE_HEALTH:
	raise SystemExit(f'{len(tiles)} fixed tiles, only {TILE_HEALTH} places')

files['ui_tiles'] = b''.join(pack(t, 2) for t in tiles)
files['bar_colours'] = words(RED, ORANGE, WHITE)
files['air_colours'] = words(RED, WHITE, DARK_RED)		# palette 7 while AIR shows and no boss's bar
files['question_colours'] = words(*QUESTION[3], *QUESTION[5], *BOX[2])
files['ui_palettes'] = b''.join(words(DARK_BLUE if i == 0 else 0, *p) for i, p in enumerate(PALETTES))
BANKS = {'pictures': 'UIPICS0', 'faces': 'UIPICS2', 'teeth_tiles': 'UIPICS2', 'teeth_colours': 'UIPICS2', 'clock_tiles': 'UIPICS3', 'water_strips': 'UIPICS3', 'surface_strips': 'UIPICS3',
	'icons': 'UIPICS3', 'icons_filled': 'UIPICS3', 'icon_covers': 'UIPICS3'}		# each file inside one bank
asm = ['; Written by src/ui/convert/convert.py. Do not edit.', '.segment "RODATA"'] + ['.export ' + r.split(':')[0] for r in rodata if ':' in r.split('	')[0]] + rodata
for name, data in files.items():
	(OUT / (name + '.bin')).write_bytes(data)
	asm += [f'.segment "{BANKS.get(name, "UIPICS1")}"', f'.export {name}', f'{name}: .incbin "{name}.bin"']
(OUT / 'ui_data.s').write_text('\n'.join(asm) + '\n')
(OUT / 'ui_gen.inc').write_text('; Written by src/ui/convert/convert.py. Do not edit.\n' + '\n'.join(constants) + '\n')

print(f'{len(tiles)} fixed tiles of {TILE_HEALTH}; pixels changed to fit three colours: {changed}; faces with merged colours: {merged}')
print('; '.join(f'{n} {len(d)}' for n, d in files.items()))
