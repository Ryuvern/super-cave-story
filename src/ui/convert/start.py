#!/usr/bin/env python3
# Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
"""The screen at power-on: whose port this is, and whose game (src/platform/start.s shows it).

Usage: start.py <output folder>	Writes start.tiles, .map, .changes and .colours (layer 1), start_obj.shapes, .runs, .lists and .pictures (sprites), start.waves and start_gen.inc, for ca65.

The porter's name stands in src/PORTER and nowhere else: porter() in art.py gives it, here and to the credits. Every line is centred to the point with each
letter's own width, so a name of any length that fits stands in the middle.

Every letter comes by itself, along a slanting line from the top left to the bottom right: it falls into its place from a little further left and above, slower and slower, white, then
light blue, cooling down to its own colour. In the same order they fall out of their places again, down to the right, faster and faster, through a dark blue into black.
All of it bends like a picture on water while it comes and while it goes: every line of the screen stands up to BEND points beside its place, a letter that falls just as one that stands (wave()), and a letter that comes leans from its first picture on (lean()).
SWEEP says how long it takes, FALL and SLIDE how far the letters move.

The letters are the game's own, FONT of art.py, but bold: a stroke is two points wide. Only this screen has them so. The first line has larger ones, drawn below (LARGE).

ANOTHER NAME IN src/PORTER: LARGE has only the letters of "SNES Port by Ryuvern". A name with others stops the build, which says which ones are missing. Draw those in LARGE in the same
way: strokes of two points, a capital or a long stroke 9 rows high, small letters 6 rows, on the same line as the others; what hangs below that line (y) has two rows more.
Nothing else has to be changed. The letters that move at once are sprites, and the console has 128: a name of more than about ten letters needs a longer SWEEP. The build says so, too.
"""
import sys
from collections import Counter
from functools import lru_cache
from pathlib import Path

import numpy as np

from art import FONT, GLYPH_H, H, W, le16, porter

SAFE = 16						# points at each side, and lines above and below, that a television may hide
LINE, GAP = 13, 8					# from one line to the next, and what stands more between two paragraphs
RULE_W, RULE_AT, RULE_GAP = 48, 11, 12			# the thin line under the name: how wide, how far below the text's letters if they stood there, and what it adds to the gap
RULE_PIECES = 8						# so many pieces of it come one after the other, as the letters do
NAME, TEXT, SMALL, PORTER = 1, 2, 3, 4			# numbers of the colours. 0 is black
COLOURS = (255, 255, 255), (214, 214, 222), (150, 150, 165), (181, 222, 255)	# red, green, blue, 0 to 255. The first line is pure white, and the porter's name in it a light blue
WHITE, GLOW, GLOW_PORTER = (255, 255, 255), (130, 215, 255), (206, 123, 255)	# what a letter comes with: white, then a light blue, or a light purple for the name
SWEEP = 30						# pictures from the first letter to the last one: half a second. The one number for its speed
STANDS = SWEEP + 12 + 180				# pictures from the first letter until they go by themselves: all of them stand three seconds.
RINGS = 36						# black pictures behind the last letter when they have gone by themselves: a sound of ours (START_SOUND in start.s) rings on until then and becomes softer in
							# these. Behind a button it does so while the letters go, and nothing is added
SLANT = 1.15						# how much a line counts beside a column, in the order in which they come
STAGE, STAGES = 3, 5					# a letter comes with five looks one after the other, the first four for three pictures each
FALL, FALLS = (-9, -7), 18				# where it starts, right and down of its place, and the pictures in which it slows down into that
SLIDE, SLIDES = (7, 9), 16				# where it goes to, faster and faster, and the pictures in which it does. In the last one it is black
BEND = 9						# points that a line stands beside its place at the most,
CREST, PASSES, BEGINS = 150, 64, 2.8			# lines from one crest of the wave to the next, pictures in which one passes, and where in it the first line is when it begins: so the first letters
							# lean the same way until they have landed
LEAN, LEAN_SOFT, LEAN_ROW = 0.32, 1.5, 6		# a letter that shows up leans at least so many points for each of its rows, around that row; how gently it goes over into the wave, in its FALLS pictures
CALM, CALM_LATER, CALM_SOFT = 90, 32, 1.6		# the way in: pictures until a line stands still, so much later for the lowest one than for the highest, and how gently that ends
STILL = CALM + CALM_LATER // 2				# from this picture on nothing of that wave is left in any line. The points stand still sooner: ready()
HOLD = 0.25						# a line moves on only when its true place is so much nearer to the next point than half way: so none trembles between two points
FIRST_LANDED = 26					# from this picture on a row of the first line of text stays home once it is there, until it goes: a few of them alone would step aside once more
LANDED, NEAR = 9, 12					# pictures after which layer 1 may take a letter that comes, and after which it may although a line of it still stands a point beside its place there
STAYS = 4						# pictures in which a letter that goes may still be in layer 1, behind the first one
SWELL, SWELL_FIRST, SWELL_LATER = 30, 3, 10		# the way out: pictures in which the wave grows from nothing, how far it is in the first one, and how much later the lowest line has it
TILES_MOST = 480					# what lies in front of layer 1's map
OBJECTS_MOST, OBJECTS_LINE = 128, 32			# sprites that the console has, and those that it shows on a line
OBSEL = 2						# sprites of 8 by 8, their tiles from word $4000 of video memory on
OBJECTS_FRONT = 2 << 4					# their priority: in front of layer 1
STRETCHED = b'mwMW'					# their strokes stand so close together that a second point would close the gaps: they become wider first
LARGE_ROWS, LARGE_UP = 14, 1				# the first line's letters: rows with an empty one above, and how much higher they stand than the text's would
LARGE = {
	'E': '####### ##..... ##..... ##..... ######. ##..... ##..... ##..... #######',
	'N': '##...## ###..## ###..## ####.## ##.#.## ##.#### ##..### ##..### ##...##',
	'P': '######. ##..### ##...## ##...## ##..### ######. ##..... ##..... ##.....',
	'R': '######. ##..### ##...## ##...## ##..### ######. ##.##.. ##..##. ##...##',
	'S': '.#####. ##...## ##..... ##..... .#####. .....## .....## ##...## .#####.',
	'b': '##..... ##..... ##..... ######. ##...## ##...## ##...## ##...## ######.',
	'd': '.....## .....## .....## .###### ##...## ##...## ##...## ##...## .######',
	'e': '. . . .#####. ##...## ####### ##..... ##...## .#####.',
	'n': '. . . ##.###. ###..## ##...## ##...## ##...## ##...##',
	'o': '. . . .#####. ##...## ##...## ##...## ##...## .#####.',
	'r': '. . . ##.### ###### ###... ##.... ##.... ##....',
	't': '. .##.. .##.. ##### .##.. .##.. .##.. .##.. ..###',
	'u': '. . . ##...## ##...## ##...## ##...## ##..### .###.##',
	'v': '. . . ##...## ##...## ##...## .##.##. .##.##. ..###..',
	'y': '. . . ##...## ##...## ##...## ##..### .###### .....## ##...## .#####.',
	' ': '....'}


def paragraphs(name):
	"""[(colour, its lines)]"""
	return [(NAME, [f'SNES Port by {name}']),
		(TEXT, ['This is a fan project,', 'based on NXEngine.']),
		(TEXT, ['Cave Story, its characters,', 'story and music belong to', 'Daisuke Amaya (Studio Pixel).']),
		(TEXT, ['If you enjoy it,', 'please buy Cave Story+!']),
		(SMALL, ['Free software under GPLv3,', 'without warranty.'])]


def letter(c):
	"""A letter in bold: each of its points and the one at its right"""
	bits = FONT.bits[c][:, FONT.left[c]:][:, :FONT.width[c]]
	if not bits.any():						# the space
		return bits
	at = np.arange(bits.shape[1])					# where each column goes to
	if c in STRETCHED:
		at = at * 3 // 2 + at % 2
	bold = np.zeros((GLYPH_H, at[-1] + 2), bool)
	for column, x in enumerate(at):
		bold[:, x:x + 2] |= bits[:, column:column + 1]
	return bold


def large(c):
	"""A letter of the first line"""
	rows = LARGE[c].split()
	return np.array([[False] * len(rows[-1])] + [[x < len(row) and row[x] == '#' for x in range(len(rows[-1]))] for row in rows + [''] * (LARGE_ROWS - 1 - len(rows))])


def letters_of(text, colour=TEXT):
	"""The points of each character of a line. The first line has larger ones"""
	if colour != NAME:
		return [letter(c) for c in text.encode('latin1')]
	missing = sorted(set(text) - set(LARGE))
	if missing:
		sys.exit(f'start.py: the first line of the screen at power-on, {text!r}, needs letters that are not drawn yet: {" ".join(missing)}. The name comes from src/PORTER; '
			f'draw them in LARGE in src/ui/convert/start.py, whose beginning says how.')
	return [large(c) for c in text]


def line_picture(text, colour=TEXT):
	"""The points of a line, [rows, width], from its first letter's first column to its last one's last. A point stands between two letters"""
	parts = []
	for points in letters_of(text, colour):
		parts += [points, np.zeros((len(points), 1), bool)]
	a = np.hstack(parts)
	columns = np.flatnonzero(a.any(0))
	return a[:, columns[0]:columns[-1] + 1]


def pieces(name):
	"""[(colour, its first column, its first row, its points)]: every letter of the screen and RULE_PIECES of the line under the name. The lines stand in the middle from left to right, and all of it
	from top to bottom, as if the first line had the text's letters: its larger ones rise above that"""
	out, y = [], 0
	for number, (colour, lines) in enumerate(paragraphs(name)):
		for text in lines:
			width = line_picture(text, colour).shape[1]
			x = (W - width) // 2
			assert x >= SAFE, f'{text!r} is {width} points wide: {W - 2 * SAFE} is the most'
			letters = letters_of(text, colour)
			x -= np.flatnonzero(letters[0].any(0))[0]
			for at, points in enumerate(letters):
				if points.any():
					out.append((PORTER if colour == NAME and at >= len(text) - len(name) else colour, x, y - LARGE_UP * (colour == NAME), points))
				x += points.shape[1] + 1
			y += LINE
		if number == 0:
			size = RULE_W // RULE_PIECES
			out += [(SMALL, (W - RULE_W) // 2 + size * n, y - LINE + GLYPH_H - 2 + RULE_AT, np.ones((1, size), bool)) for n in range(RULE_PIECES)]
			y += RULE_GAP
		y += GAP
	first = np.flatnonzero(letter(ord('P')).any(1))[0]
	height = max(y + row for _, _, y, points in out for row in np.flatnonzero(points.any(1))) - first + 1
	down = (H - height) // 2 - first
	assert min(down, H - height - down - first) >= 0 and H - height >= 2 * SAFE, f'{height} lines are more than a television shows'
	return [(colour, x, y + down, points) for colour, x, y, points in out]


def moments(found):
	"""For each piece the picture of the sweep in which it comes, 0 to SWEEP: a slanting line goes from the top left to the bottom right"""
	at = np.array([x + points.shape[1] / 2 + SLANT * (y + points.shape[0] / 2) for _, x, y, points in found])
	return np.round((at - at.min()) / (at.max() - at.min()) * SWEEP).astype(int)


def picture(name):
	"""The whole screen, [224, 256], numbers of COLOURS"""
	a = np.zeros((H, W), np.uint8)
	for colour, x, y, points in pieces(name):
		a[y:y + points.shape[0], x:x + points.shape[1]][points] = colour
	return a


def groups(name):
	"""[(moment, colour, pictures)] for the numbers of the points in layer 1, 1, 2, ... in this order: the letters that look alike in every picture there. pictures: in which ones they are there, counted
	from the moment, on the way in until they stay and on the way out"""
	return sorted({one for one in group_of(name)})


def group_of(name):
	"""For each piece its group"""
	found = pieces(name)
	return [(int(moment), colour, (len(come), *(gone for gone in range(SLIDES - 1) if moment + gone not in go))) for (colour, *_), moment, (come, go) in zip(found, moments(found), paths(name))]


def numbered(name):
	"""The whole screen with the number of its group for each point. So start.s moves only colours"""
	a, found, order = np.zeros((H, W), np.uint8), pieces(name), groups(name)
	assert len(order) < 128						# the sprites have the others
	for (colour, x, y, points), group in zip(found, group_of(name)):
		a[y:y + points.shape[0], x:x + points.shape[1]][points] = 1 + order.index(group)
	return a


def console(rows):
	"""[look][colour - 1] as the console's colours, out of red, green, blue from 0 to 255"""
	return [[sum(int(round(v * 31 / 255)) << 5 * n for n, v in enumerate(colour)) for colour in row] for row in rows]


def mixed(colour, other, part):
	return tuple(c * (1 - part) + o * part for c, o in zip(colour, other))


def ages():
	"""How a piece looks when it comes, and after each STAGE pictures. White, then a light blue that cools down to its own colour"""
	return console([[WHITE] * len(COLOURS)] + [[mixed(GLOW_PORTER if number == PORTER else GLOW, colour, stage / (STAGES - 1)) for number, colour in enumerate(COLOURS, 1)] for stage in range(1, STAGES)])


def leaves():
	"""How it looks in each picture in which it goes: darker each time, and bluer, to black"""
	dim = tuple(0.55 * v for v in GLOW)
	return console([[tuple((1 - part) * v for v in mixed(colour, dim, part)) for colour in COLOURS] for part in (n / (SLIDES - 1) for n in range(SLIDES))])


def fall(age):
	"""How far a letter has still to fall, 1 to 0, so many pictures after it has come"""
	return (1 - min(age, FALLS) / FALLS) ** 3


def slide(gone):
	"""How far it has fallen out of its place, 0 to 1"""
	return (gone / SLIDES) ** 2


def bent(y, number, gone=-1):
	"""How far right of its place the line y of the screen stands in that picture. A wave runs down the screen: it dies away softly from the top down when the letters come, and grows
	from nothing when they go"""
	y = np.asarray(y, float)
	turn = lambda at: np.sin(2 * np.pi * (y / CREST - at / PASSES) + BEGINS)
	far = BEND * (0.5 + 0.5 * np.cos(np.pi * np.clip((number - CALM_LATER * (y - H / 2) / H) / CALM, 0, 1))) ** CALM_SOFT * turn(number)
	if gone >= 0:
		far = far + BEND * (0.5 - 0.5 * np.cos(np.pi * np.clip((gone + SWELL_FIRST - SWELL_LATER * y / H) / SWELL, 0, 1))) * turn(gone)
	return far


def lean(y, moment, age):
	"""How much more than the wave has it a letter leans, whose place is y, in points for each of its rows: what LEAN lacks at first, nothing when it has landed"""
	if age >= FALLS:
		return 0
	slope = float(bent(y - 0.5, moment) - bent(y - 1.5, moment))
	return (np.copysign(max(abs(slope), LEAN), slope) - slope) * (1 - age / FALLS) ** LEAN_SOFT


def held(true, before=None):
	"""True places in whole points, line by line: where they stood before, or the nearest point when that is too far away"""
	near = np.floor(true + 0.5).astype(int)
	return near if before is None else np.where(np.abs(true - before) > 0.5 + HOLD, near, before)


@lru_cache(None)
def waves():
	"""Where each line of layer 1 stands beside its place, in points: (for each picture of the way in, for each of the way out), [picture, 224]"""
	come, go, at = [], [], None
	for number in range(STILL + 1):
		at = held(bent(np.arange(H), number), at)
		come.append(at)
	come = np.array(come)
	first = pieces('')[0]
	for row in range(first[2], first[2] + len(first[3])):
		come[FIRST_LANDED + np.argmax(come[FIRST_LANDED:, row] == 0):, row] = 0
	assert not at.any()					# the way out begins with lines that stand still. So it is the same whenever it begins
	for gone in range(SWEEP + SLIDES):
		at = held(bent(np.arange(H), STILL + gone, gone), at)
		go.append(at)
	return come, np.array(go)


def wave(number, gone=-1):
	"""The same for one picture: number since the first letter has come, gone since the first one has begun to go"""
	come, go = waves()
	return go[gone] if 0 <= gone < len(go) else come[min(number, STILL)]


def path(piece, moment, near=NEAR, last=SLIDES - 1):
	"""The way of a letter: {picture: (down, [how far each row stands right of its place])} for the way in and for the way out, in points, with the pictures in which it is not in layer 1, or None when it is nowhere, from
	last on. The fall, the
	wave and the lean are true numbers, and only their sum is held to a point"""
	_, _, y, points = piece
	rows, lit = np.arange(points.shape[0]), points.any(1)
	come, go, at = {}, {}, None
	for age in range(FALLS):
		far = fall(age)
		at = held(FALL[0] * far + bent(rows + y + FALL[1] * far, moment + age) + lean(y, moment, age) * (rows - LEAN_ROW), at)
		down = round(FALL[1] * far)
		if not down and age >= LANDED and (np.abs(at - wave(moment + age)[y:][:len(rows)])[lit] <= (age >= near)).all():
			break
		come[moment + age] = down, at
	at = wave(STILL, moment - 1)[y:][:len(rows)]
	for gone in range(SLIDES - 1):				# in the last one it is black
		far = slide(gone)
		at = held(SLIDE[0] * far + bent(rows + y + SLIDE[1] * far, STILL + moment + gone, moment + gone), at)
		down = round(SLIDE[1] * far)
		if down or gone > STAYS or (at != wave(STILL, moment + gone)[y:][:len(rows)])[lit].any():
			go[moment + gone] = down, at
	return come, go | {moment + gone: None for gone in range(last, SLIDES - 1)}


# What the console needs for that. A letter that stands still is in layer 1, which HDMA moves line by line. While it is out of its place or leans, it is one sprite of 8 by 8 or a few.
# The console cannot bend a sprite: so each picture has the letters' sprites cut anew, out of the bent letters
WAVES_IN = max(number for number in range(STILL) if wave(number).any()) + 1	# pictures in which something bends
WAVES_OUT = SWEEP + SLIDES
PICTURES_OUT = SWEEP + SLIDES - 1			# pictures of the way out that can have sprites. How many the way in has: pictures_in()
PALETTES, PAGE = 8, 256					# what the console has for sprites; a page of their tiles. A picture has two of them
PLANES = (0,), (1,), (2,), (3,), (0, 1)			# a shape lies in one bit plane of its tile, so a picture can have 32 colours. Those beyond that have it in two
SHARED, LATER = 0, (4, 5)				# the page that every picture sees, beside one of the others: 1 and 2 for the way in, 3 and LATER for the way out. These take the places of 1 and 2 while all
							# letters stand
LATER_RUN = 20						# so many shapes go there in a picture: all of them are there before a button counts


def covers(rows):
	"""The smallest numbers of sprites that show a letter: [((x, y, eight rows of bits), ...)] with all ways to do that. rows: bits of each line, 1 = the first column"""
	best, found = [99], []

	def go(left, got):
		y = next((n for n, row in enumerate(left) if row), None)
		if y is None:
			if len(got) < best[0]:
				best[0] = len(got)
				found.clear()
			found.append(got)
		elif len(got) < best[0]:
			first = (left[y] & -left[y]).bit_length() - 1
			for x in range(max(first - 7, 0), first + 1):		# one of them has this point, and it need not begin higher
				cell = tuple(left[y + n] >> x & 255 if y + n < len(left) else 0 for n in range(8))
				if x == first or any(row & 1 for row in cell):
					go(tuple(row & ~(255 << x) if y <= n < y + 8 else row for n, row in enumerate(left)), got + ((x, y, cell),))
	go(rows, ())
	return found


def beside_each_other(one, other):
	"""Two letters as one, each (its first line, the columns of its points in each line)"""
	top, below = min(one[0], other[0]), max(y + len(lines) for y, lines in (one, other))
	return top, [[column for y, lines in (one, other) if y <= row < y + len(lines) for column in lines[row - y]] for row in range(top, below)]


def cut(name, ways_there):
	"""[(number of the picture among those with sprites, colour of the console, x, y, covers)]: each letter in each picture in which it is a sprite, the one in front first. ways_there: path() of each"""
	out, known, found = [], {}, pieces(name)
	letters = list(reversed(list(zip(found, moments(found), ways_there))))
	coming = pictures_in(ways_there)
	for picture in range(coming + PICTURES_OUT):
		away = picture >= coming
		number = picture - coming if away else picture
		shown = []
		for (colour, x, y, points), moment, way in letters:
			if not way[away].get(number):
				continue
			step = number - moment
			look = leaves()[step] if away else ages()[min(step // STAGE, STAGES - 1)]
			down, right = way[away][number]
			rows = np.flatnonzero(points.any(1))
			lines = [[int(x + right[row] + column) for column in np.flatnonzero(points[row])] for row in range(rows[0], rows[-1] + 1)]
			shown.append((look[colour - 1], int(y + down + rows[0]), lines))

		def ways(shown):
			for colour, top, lines in shown:
				left = min(min(line) for line in lines if line)
				key = tuple(sum(1 << column - left for column in line) for line in lines)
				if key not in known:
					known[key] = covers(key)
				yield picture, colour, left, top, known[key]
		cells = list(ways(shown))
		if sum(len(ways[0]) for *_, ways in cells) > OBJECTS_MOST:	# what other letters hide need not be there, and two thin letters of one colour may share a sprite
			hidden, seen = set(), []
			for colour, top, lines in shown:
				left = [[column for column in line if (top + n, column) not in hidden] for n, line in enumerate(lines)]
				hidden |= {(top + n, column) for n, line in enumerate(lines) for column in line}
				if any(left):
					if seen and seen[-1][0] == colour:
						both = colour, *beside_each_other(seen[-1][1:], (top, left))
						if sum(len(ways[0]) for *_, ways in ways((seen[-1], (colour, top, left)))) > len(next(ways((both,)))[-1][0]):
							seen[-1] = both
							continue
					seen.append((colour, top, left))
			cells = list(ways(seen))
		out += cells
	return out


def too_many(letters):
	"""What is wrong with these sprites for the console: a text, or nothing"""
	tops = {}
	for picture, _, _, top, ways in letters:
		tops.setdefault(picture, []).extend(top + y for _, y, _ in ways[0])
	most = max(map(len, tops.values()))
	line = max(sum(top <= row < top + 8 for top in some) for some in tops.values() for row in range(H))
	return (most > OBJECTS_MOST or line > OBJECTS_LINE) and (f'the letters that move at once are {most} sprites, {line} on a line. The console has {OBJECTS_MOST} and shows {OBJECTS_LINE}: '
		'a shorter name, or a longer SWEEP')


@lru_cache(None)
def shown(name):
	"""(path() of each piece, cut() with these). With a longer name that has more sprites than the console, layer 1 takes its letters some pictures
	sooner, and those that go are black some pictures sooner"""
	found = pieces(name)
	for near, last in zip([*range(NEAR, LANDED, -1), *[LANDED] * 5], [*[SLIDES - 1] * (NEAR - LANDED), *range(SLIDES - 1, SLIDES - 6, -1)]):
		some = [path(piece, int(moment), near, last) for piece, moment in zip(found, moments(found))]
		letters = cut(name, some)
		wrong = too_many(letters)
		if not wrong:
			return some, letters
	sys.exit(f'start.py: with the name {name!r} {wrong}')


def paths(name):
	return shown(name)[0]


def pictures_in(ways_there):
	"""So many pictures of the way in have sprites"""
	return max(max(come) for come, _ in ways_there) + 1


def ready(name):
	"""The first picture in which a button counts: every letter stands in its place and has its own colour, and no line that has letters bends any more. So it looks like every one behind it"""
	lit = picture(name).any(1)
	calm = max(number for number in range(STILL) if wave(number)[lit].any()) + 1
	return max(calm, pictures_in(paths(name)), SWEEP + STAGE * (STAGES - 1))


@lru_cache(None)
def turned(cell):
	"""(a shape that stands for this one and its mirror images, how far right and down of this one the sprite stands that shows it so, the bits of its look)"""
	best = None
	for across, over in (False, False), (True, False), (False, True), (True, True):
		rows = [int(f'{row:08b}'[::-1], 2) for row in cell] if across else list(cell)
		rows = rows[::-1] if over else rows
		right = down = 0
		while not rows[0]:
			rows, down = rows[1:] + [0], down + 1
		while not any(row & 1 for row in rows):
			rows, right = [row >> 1 for row in rows], right + 1
		# (turned back, what it was moved left and up lies at the other side)
		one = tuple(rows), -right if across else right, -down if over else down, 0x40 * across | 0x80 * over
		best = min(best or one, one, key=lambda one: one[0])
	return best


def objects(name, looks=None):
	"""[[(x, y, eight rows of bits, colour of the console, how it is turned)]]: the sprites of each picture that has some, the one in front first. Of all ways to cut them those with the fewest different
	shapes; with looks (planes_of() for the way in and out) with the fewest tiles"""
	letters, coming = shown(name)[1], pictures_in(paths(name))
	out = [[] for _ in range(coming + PICTURES_OUT)]
	choices = []
	for picture, colour, left, top, ways in letters:
		kind = looks and looks[picture >= coming][colour][0]
		choices.append([[(kind, turned(cell)[0]) for _, _, cell in way] for way in ways])
	chosen = [0] * len(letters)
	used = Counter(one for ways in choices for one in ways[0])
	for _ in range(3):
		for n, ways in enumerate(choices):
			used.subtract(ways[chosen[n]])
			chosen[n] = min(range(len(ways)), key=lambda way: sum(1 / (1 + 4 * used[one]) for one in ways[way]))
			used.update(ways[chosen[n]])
	for (picture, colour, left, top, ways), way in zip(letters, chosen):
		for x, y, cell in ways[way]:
			shape, right, down, look = turned(cell)
			out[picture].append((left + x + right, top + y + down, shape, colour, look))
	assert all(all(0 <= x < W and 0 <= y < H for x, y, *_ in sprites) for sprites in out)
	return out


def planes_of(pictures):
	"""{colour: (which of PLANES, palette, the first picture that has it)} for the sprites of one way. A shape is there once for all colours of one of PLANES, and at most eight of them are in use at once in
	each: so a palette goes from one colour to a later one. Colours that share shapes come together"""
	shapes, when = {}, {}
	for picture, sprites in enumerate(pictures):
		for _, _, cell, colour, _ in sprites:
			shapes.setdefault(colour, set()).add(cell)
			when.setdefault(colour, [picture, picture])[1] = picture
	fits = lambda some: all(sum(when[colour][0] <= picture <= when[colour][1] for colour in some) <= PALETTES for picture in range(len(pictures)))
	price = lambda kind, some: len(PLANES[kind]) ** 3 * len(set().union(*(shapes[colour] for colour in some)))
	kinds = [[] for _ in PLANES]
	for colour in sorted(shapes, key=lambda colour: (-len(shapes[colour]), colour)):
		next(some for some in kinds if fits(some + [colour])).append(colour)
	better = True
	while better:						# give one away, or exchange two, as long as that helps
		better = False
		for one in range(len(kinds)):
			for other in range(len(kinds)):
				for a in list(kinds[one]):
					for b in [None, *kinds[other]] if one != other and a in kinds[one] else ():
						new = [c for c in kinds[one] if c != a] + [b] * (b is not None), [c for c in kinds[other] if c != b] + [a]
						if price(one, new[0]) + price(other, new[1]) < price(one, kinds[one]) + price(other, kinds[other]) and fits(new[0]) and fits(new[1]):
							kinds[one], kinds[other] = new
							better = True
							break
	out = {}
	for kind, some in enumerate(kinds):
		free = [-1] * PALETTES				# the last picture that has this palette's colour
		for colour in sorted(some, key=lambda colour: (when[colour], colour)):
			palette = next(n for n in range(PALETTES) if free[n] < when[colour][0])
			free[palette] = when[colour][1]
			out[colour] = kind, palette, when[colour][0]
	return out


def pages_of(wanted):
	"""{page: its shapes}, for wanted = {(bit plane, shape): the pages besides SHARED that would do, one for each part of the pictures}. None if they do not fit"""
	kinds, shared = {}, []
	for one in sorted(wanted, reverse=True):
		kinds.setdefault(tuple(sorted(wanted[one])), []).append(one)
	over = {page: sum(len(ones) for kind, ones in kinds.items() if page in kind) - PAGE for page in (1, 2, 3, *LATER)}	# more than fit into it
	while len(shared) < PAGE and any(kinds.values()):		# SHARED takes what helps the fullest pages most
		kind = max(sorted(kind for kind, ones in kinds.items() if ones), key=lambda kind: (sum(max(over[page], 0) for page in kind), len(kind)))
		shared.append(kinds[kind].pop())
		for page in kind:
			over[page] -= 1
	pages = {SHARED: shared} | {page: [one for kind, ones in kinds.items() if page in kind for one in ones] for page in over}
	return {page: sorted(shapes) for page, shapes in pages.items()} if max(map(len, pages.values())) <= PAGE else None


def object_files(name):
	"""{name of a file: its bytes} for the sprites, and for each way [(the first of its pictures that needs it, number of a colour, that colour)], and numbers for start.s; RUNS_LATER: how many runs are for LATER, the last ones. The files:
	shapes	eight bytes each, a bit for a point
	runs	where they go in video memory: word address in the sprites' part, VMAIN and register for that bit plane, how many, where they are in shapes (two bytes each, but one for VMAIN and the register)
	lists	x, y, tile and look of each sprite, one picture behind the other
	pictures	for each: where its list begins (two bytes), how many sprites, OBSEL"""
	coming, looks = pictures_in(paths(name)), None
	for _ in range(3):						# which colours share a bit plane, and how the letters are cut, each with the other in mind
		pictures = objects(name, looks)
		looks = [planes_of(way) for way in (pictures[:coming], pictures[coming:])]
	pictures = objects(name, looks)
	begins = next(n for n, sprites in enumerate(pictures[coming:]) if sprites)	# the way out has none at first
	ends = max(n for n, sprites in enumerate(pictures) if sprites) + 1
	pictures = pictures[:coming] + pictures[coming + begins:ends]
	assert all(pictures)
	part = lambda picture, changes: 1 + sum(picture >= change for change in changes)

	def fits(places):						# where the page changes, so that the fewest tiles are there twice
		for changes in places:
			wanted = {}
			for picture, sprites in enumerate(pictures):
				for _, _, cell, colour, _ in sprites:
					wanted.setdefault((looks[picture >= coming][colour][0], cell), set()).add(part(picture, changes))
			pages = pages_of(wanted)
			if pages:
				yield sum(map(len, pages.values())), changes, pages
	last = len(pictures)
	some = [(first, coming, second, third) for first in range(coming // 2, coming + 1, 3) for second in range(coming + 12, last, 4) for third in [*range(second + 4, last, 4), last]]
	fit = min(fits(some), key=lambda fit: fit[:2], default=None)
	if not fit:
		sys.exit(f'start.py: with the name {name!r} the bent letters need more tiles than the sprites have: a shorter name, or a smaller BEND')
	_, changes, pages = fit
	place = {(page, *shape): n for page, shapes in pages.items() for n, shape in enumerate(shapes)}
	lists, rows = b'', b''
	for picture, sprites in enumerate(pictures):
		page = part(picture, changes)
		rows += le16(len(lists)) + bytes((len(sprites), OBSEL | (page - 1) % 3 << 3))
		for x, y, cell, colour, look in sprites:
			plane, palette, _ = looks[picture >= coming][colour]
			shared = (SHARED, plane, cell) in place
			lists += bytes((x, y, place[SHARED if shared else page, plane, cell], look | OBJECTS_FRONT | palette << 1 | (not shared)))
	runs, bits = [], b''
	for page, shapes in pages.items():
		for kind, planes in enumerate(PLANES):
			tiles = [n for n, shape in enumerate(shapes) if shape[0] == kind]
			for plane in planes:
				for some in [tiles[n:n + LATER_RUN] for n in range(0, len(tiles), LATER_RUN)] if page in LATER else [tiles] * bool(tiles):
					runs.append((page, le16(PAGE * 16 * (page % 3 if page in LATER else page) + 16 * some[0] + 8 * (plane // 2)) + bytes((0x80 * (plane % 2), 0x18 + plane % 2)) + le16(len(some), len(bits))))
					bits += bytes(int(f'{row:08b}'[::-1], 2) for n in some for row in shapes[n][1])
	later, clears = sum(page in LATER for page, _ in runs), 2 * sum(bool(pages[page]) for page in LATER)		# (two pictures make a page empty)
	assert coming + clears + later <= ready(name)
	colours = [[(first, PALETTES * 16 + 16 * palette + sum(1 << one for one in PLANES[kind]), colour) for colour, (kind, palette, first) in look.items()] for look in looks]
	facts = dict(PICTURES_IN=coming, PICTURES_OUT=len(pictures) - coming, GOES_FROM=begins, RUNS_LATER=later, CLEARS=clears)
	return dict(shapes=bits, runs=b''.join(run for _, run in runs), lists=lists, pictures=rows), colours, facts


def change_files(name, sprites):
	"""(changes, colours) for layer 1 and for the sprites (object_files). colours: every colour that there is, black first. changes: for each picture of the way in, then of the way out, the numbers that get another colour: how many
	one after the other, the first of them, and for each twice its place in colours; then more such runs, then 0. And how many pictures that are, for each way"""
	order, looks, last = groups(name), ages(), leaves()
	colours, out = [0], []
	before = {}
	coming = SWEEP + STAGE * STAGES
	for picture in range(coming + SWEEP + SLIDES):
		away = picture >= coming
		new = {number: colour for first, number, colour in sprites[away] if first == picture - away * coming}
		for n, (moment, colour, (comes, *there)) in enumerate(order, 1):
			step = picture - away * coming - moment
			now = before.get(n, 0)
			if away and step >= 0:
				now = last[step][colour - 1] if step in there else 0
			elif not away and step >= comes:
				now = looks[min(step // STAGE, STAGES - 1)][colour - 1]
			if now != before.get(n, 0):
				before[n] = new[n] = now
		data = b''
		for n in sorted(new):
			if n - 1 not in new:
				count = next(more for more in range(1, 256) if n + more not in new)
				data += bytes((count, n))
			if new[n] not in colours:
				colours.append(new[n])
			data += bytes((2 * colours.index(new[n]),))
		out.append(data + b'\0')
	return b''.join(out), le16(*colours), (coming, len(out) - coming), len(b''.join(out[:coming]))


def wave_file():
	"""The scroll values of layer 1 for each picture in which something bends, those of the way out behind those of the way in. For each: the first line's, then a byte for each run of equal lines: how
	many, up to 63, and in the two highest bits whether the value is one more ($40) or one less ($80) than before; then 0"""
	out = b''
	for lines in [wave(number) for number in range(WAVES_IN)] + [wave(STILL + gone, gone) for gone in range(WAVES_OUT)]:
		values = [-int(line) for line in lines]
		out += bytes((values[0] & 0xFF,))
		first, before = 0, values[0]
		for y in range(1, H + 1):
			if y == H or values[y] != values[first] or y - first == 63:
				step = values[first] - before
				assert abs(step) <= 1
				out += bytes((y - first | (0x40 if step > 0 else 0x80 if step < 0 else 0),))
				first, before = y, values[first]
		out += b'\0'
	return out


def tiles_of(a):
	"""(tiles of 8 by 8 with 8 bits for a point, map of 32 by 29, number of tiles) for layer 1. A tile is written as its different bit planes: which ones they are, a bit for each, and eight rows of
	bits; then 0. That shows its line 1 as the first one, so all of it stands a line lower in the map. Tile 0 is empty"""
	a = np.vstack([np.zeros((1, W), np.uint8), a, np.zeros((7, W), np.uint8)])
	cells = a.reshape(len(a) // 8, 8, W // 8, 8).swapaxes(1, 2).reshape(-1, 8, 8)
	found, places = [np.zeros((8, 8), np.uint8)], []
	for cell in cells:
		number = next((n for n, other in enumerate(found) if (other == cell).all()), None)
		if number is None:
			number = len(found)
			found.append(cell)
		places.append(number)
	assert len(found) <= TILES_MOST
	out = b''
	for cell in found[1:]:
		planes = {}						# {eight rows of bits: the bit planes that have them}
		for plane in range(8):
			planes[np.packbits(cell >> plane & 1, axis=1).tobytes()] = planes.get(np.packbits(cell >> plane & 1, axis=1).tobytes(), 0) | 1 << plane
		out += b''.join(bytes((which,)) + rows for rows, which in planes.items() if any(rows)) + b'\0'
	return out, le16(*places), len(found) - 1


def main():
	out = Path(sys.argv[1])
	name = porter()
	tiles, places, count = tiles_of(numbered(name))
	files, sprites, facts = object_files(name)
	changes, colours, changed, behind = change_files(name, sprites)
	for kind, data in dict(tiles=tiles, map=places, changes=changes, colours=colours, waves=wave_file()).items():
		(out / f'start.{kind}').write_bytes(data)
	for kind, data in files.items():
		(out / f'start_obj.{kind}').write_bytes(data)
	(out / 'start_gen.inc').write_text(f"""; Written by src/ui/convert/start.py
START_STANDS	= {STANDS}
START_READY	= {ready(name)}
START_GOES	= {SWEEP + SLIDES}
START_RINGS	= {RINGS}
START_TILES	= {count}
START_CHANGED_IN	= {changed[0]}
START_CHANGED_OUT	= {changed[1]}
START_CHANGES_IN	= {behind}
START_WAVES_IN	= {WAVES_IN}
START_WAVES_OUT	= {WAVES_OUT}
""" + ''.join(f'START_{what}	= {value}\n' for what, value in facts.items()))


if __name__ == '__main__':
	main()
