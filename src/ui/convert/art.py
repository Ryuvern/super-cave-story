# Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
"""Pictures of the original game cut for the screens, the text font, the scripts' text, and a canvas to compose with.

All pictures are arrays of SNES colour words ([y, x], 15 bits); CLEAR marks a transparent pixel. The files come from the
original freeware game through tools/art/common.py and tools/data/tsc.py.
"""
import glob
import importlib.util
import io
import os
import struct
import sys
from functools import lru_cache
from pathlib import Path

import numpy as np
from PIL import Image

sys.dont_write_bytecode = True
HERE = Path(__file__).resolve().parent
PROJECT = HERE.parents[2]
sys.path[:0] = [str(PROJECT / 'tools/art'), str(PROJECT / 'tools/data')]

import stages as S				# noqa: E402
import tsc						# noqa: E402
from common import CLEAR, DATA, GAME, image, rgb, snes, sprite_table		# noqa: E402

W, H = 256, 224

DARK_BLUE = int(snes((0, 0, 0x21)))		# what the original shows behind a room, and the colour of the fade
WHITE = int(snes((255, 255, 255)))
BLACK = 0
CREAM = int(snes((0xF7, 0xF7, 0xE7)))	# the name on the title, in Title.pbm. menus.py stops when the picture has another one; SUPER over it takes its white from here
SPR = {s.name[4:]: s for s in sprite_table()}


# ---------------------------------------------------------------- pictures

@lru_cache(None)
def sprite(name, frame=0, direction=0):
	"""One frame of a sprite of NXEngine's table."""
	s = SPR[name]
	d = s.frames[frame][min(direction, s.ndirs - 1)]
	return image(s.sheet)[d.y:d.y + s.h, d.x:d.x + s.w]


@lru_cache(None)
def ending_picture(number):
	"""Picture 1-18 of the credits (160x240), from the resources in the program file. There is no 13."""
	header = bytes.fromhex('424D764B000000000000760000002800' '0000A0000000F00000')
	index = number - 1 if number < 13 else number - 2
	offset = 0x117047 + index * 0x4B68
	data = open(GAME + '/Doukutsu.exe', 'rb').read()[offset:offset + 19293]
	return snes(np.array(Image.open(io.BytesIO(header + data)).convert('RGB')))


@lru_cache(None)
def maker_picture():
	""""2004.12 Studio Pixel" of the title screen (160x16)."""
	header = bytes.fromhex('424D7605000000000000760000002800' '0000A0000000100000')
	data = open(GAME + '/Doukutsu.exe', 'rb').read()[0x16722F:0x16722F + 1373]
	a = np.array(Image.open(io.BytesIO(header + data)).convert('RGB'))
	out = snes(a)
	out[(a == a[0, 0]).all(-1)] = CLEAR
	return out


# ---------------------------------------------------------------- text

GLYPH_H = 12
SPACE = 5				# width of a space in proportional text
FIXED = 6				# step per character in typed text


class Font:
	"""font.txt. bits[c]: 12 rows of 6 pixels (bool); left/width[c]: the columns that are used."""

	def __init__(self, path=HERE / 'font.txt'):
		self.bits, self.left, self.width = {32: np.zeros((GLYPH_H, 6), bool)}, {32: 0}, {32: SPACE - 1}
		lines = path.read_text().split('\n')
		for i, line in enumerate(lines):
			if line.startswith('char '):
				c = int(line.split()[1])
				a = np.array([[p == '#' for p in row] for row in lines[i + 1:i + 1 + GLYPH_H]])
				used = np.flatnonzero(a.any(0))
				self.bits[c], self.left[c], self.width[c] = a, int(used[0]), int(used[-1] - used[0] + 1)

	def text_width(self, text, proportional=False):
		if not proportional:
			return FIXED * len(text)
		return sum(self.width[ord(c)] + 1 for c in text) - 1 if text else 0


FONT = Font()

# The narrow letters of the option "Letters": the original's whole lines, room names and credits have letters 5 points apart, as it is delivered (640x480)
NARROW_W = 5				# a narrow letter's cell: four columns and an empty one; m, w, M, W, V and a few signs fill it
NARROW_STEP = 5				# ... and its step in whole lines; typed letters stand 6 apart in the original, too


def narrow_font(path=HERE / 'narrow.txt'):
	"""narrow.txt: {character: 12 rows of 5 points (bool)}. A character that it does not have is a blank."""
	out, lines = {}, path.read_text().split('\n')
	for i, line in enumerate(lines):
		if line.startswith('char '):
			rows = lines[i + 1:i + 1 + GLYPH_H]
			assert len(rows) == GLYPH_H and all(len(row) == NARROW_W and set(row) <= set('.#') for row in rows), line
			out[int(line.split()[1])] = np.array([[p == '#' for p in row] for row in rows])
	return out


NARROW = narrow_font()
NARROW_BLANK = np.zeros((GLYPH_H, NARROW_W), bool)


def narrow_points(text, step=NARROW_STEP):
	"""A line in narrow letters as points, [12, step * letters + 1]."""
	a = np.zeros((GLYPH_H, step * len(text) + NARROW_W), bool)
	for i, c in enumerate(text.encode('latin1') if isinstance(text, str) else text):
		a[:, i * step:i * step + NARROW_W] |= NARROW.get(c, NARROW_BLANK)
	return a[:, :step * len(text) + 1]


def with_edge(points):
	"""White points (bool, [y, x]) and those next to them, corners too, in the same frame. The edge of a word is this without the points themselves."""
	out = points.copy()
	out[1:] |= points[:-1]
	out[:-1] |= points[1:]
	down = out.copy()
	out[:, 1:] |= down[:, :-1]
	out[:, :-1] |= down[:, 1:]
	return out


class Canvas:
	"""A 256x224 picture of colour words."""

	def __init__(self, colour=DARK_BLUE, w=W, h=H):
		self.a = np.full((h, w), colour, np.uint16)

	def put(self, x, y, picture, clip=(0, 0, W, H)):
		h, w = picture.shape
		x0, y0 = max(x, clip[0]), max(y, clip[1])
		x1, y1 = min(x + w, clip[2], self.a.shape[1]), min(y + h, clip[3], self.a.shape[0])
		if x0 < x1 and y0 < y1:
			part = picture[y0 - y:y1 - y, x0 - x:x1 - x]
			solid = part != CLEAR
			self.a[y0:y1, x0:x1][solid] = part[solid]

	def fill(self, x, y, w, h, colour):
		self.a[max(y, 0):y + h, max(x, 0):x + w] = colour

	def glyph(self, x, y, c, colour):
		a = np.full((GLYPH_H, 6), CLEAR, np.uint16)
		a[FONT.bits[c]] = colour
		self.put(x, y, a)

	def text(self, x, y, text, colour=WHITE, shadow=None, proportional=False):
		"""Text as the game sets it: typed text in steps of 6 pixels, whole lines with each letter's own width."""
		if shadow is not None:
			self.text(x, y + 1, text, shadow, None, proportional)
		for c in text.encode('latin1'):
			c = c if c in FONT.bits else 32
			if proportional:
				self.glyph(x - FONT.left[c], y, c, colour)
				x += FONT.width[c] + 1
			else:
				self.glyph(x, y, c, colour)
				x += FIXED

	def narrow(self, x, y, text, colour=WHITE, step=NARROW_STEP):
		"""Text in the narrow letters, a letter every step points."""
		points = narrow_points(text, step)
		a = np.full(points.shape, CLEAR, np.uint16)
		a[points] = colour
		self.put(x, y, a)

	def save(self, path, scale=3):
		path.parent.mkdir(parents=True, exist_ok=True)
		img = Image.fromarray(rgb(self.a), 'RGB')
		img.resize((img.width * scale, img.height * scale), Image.NEAREST).save(path)


def frame_picture(w, h):
	"""The text box frame in any size (NXEngine's TextBox::DrawFrame: left part, then the last 34 pixels)."""
	strips = [sprite('TEXTBOX', i) for i in range(3)]
	rows = [strips[0]] + [strips[1]] * ((h - 16) // 8) + [strips[2]]
	RIGHT = 34
	return np.concatenate([np.concatenate([r[:, :w - RIGHT], r[:, 244 - RIGHT:]], 1) for r in rows])


# ---------------------------------------------------------------- rooms

@lru_cache(None)
def room_picture(file, fg=True):
	"""A whole room (and its background picture tiled behind it, not moving) as one picture."""
	stage = next(s for s in S.stages() if s.file == file)
	b = S.blocks(stage)
	attr = S.attributes(stage.tileset)
	tiles = image('Stage/Prt%s.pbm' % stage.tileset)
	out = np.full((b.shape[0] * 16, b.shape[1] * 16), DARK_BLUE, np.uint16)
	back = image(stage.background + '.pbm', False)
	if stage.scroll not in (3, 4) and back.max() > 0:
		reps = (out.shape[0] // back.shape[0] + 1, out.shape[1] // back.shape[1] + 1)
		out[:] = np.tile(back, reps)[:out.shape[0], :out.shape[1]]
	breakable = sprite_cell('Npc/NpcSym.pbm', 256, 48)
	for y in range(b.shape[0]):
		for x in range(b.shape[1]):
			n = int(b[y, x])
			if attr[n] == 0x43:
				cell = breakable
			else:
				cell = tiles[n // 16 * 16:n // 16 * 16 + 16, n % 16 * 16:n % 16 * 16 + 16]
			if cell.shape == (16, 16):
				part = out[y * 16:y * 16 + 16, x * 16:x * 16 + 16]
				part[cell != CLEAR] = cell[cell != CLEAR]
	return out


def sprite_cell(sheet, x, y, w=16, h=16):
	return image(sheet)[y:y + h, x:x + w]


def view(file, x, y):
	"""The 256x224 window of a room at camera position (x, y)."""
	r = room_picture(file)
	c = Canvas()
	c.put(-x, -y, r)
	return c


# ---------------------------------------------------------------- scripts

def script_files():
	"""All script files with event numbers: rooms first, then the shared ones."""
	files = sorted(glob.glob(DATA + '/Stage/*.tsc'))
	return files + [DATA + '/' + n for n in ('Head.tsc', 'ArmsItem.tsc', 'StageSelect.tsc')]


@lru_cache(None)
def events(path):
	return tsc.compile_nx(tsc.decrypt(open(path, 'rb').read()))[0]


def text_lines():
	"""Every line of text of every event, with the state of the text box at that point.

	Yields dicts: file, event, text, face, whole (whole lines, proportional), box (MSG, MS2, MS3 or None).
	Follows each event from top to bottom, not its jumps.
	"""
	for path in script_files():
		name = os.path.basename(path)
		for number, script in events(path).items():
			box, face, whole, typed_off, line = None, 0, name in ('ArmsItem.tsc', 'StageSelect.tsc'), False, ''
			for op, value in script:
				if op in ('MSG', 'MS2', 'MS3', 'CLO', 'CLR', 'END', 'EVE', 'TRA') and line:
					yield dict(file=name, event=number, text=line, face=face, whole=whole, box=box)
					line = ''
				if op in ('MSG', 'MS2', 'MS3'):
					box, whole = op, typed_off
					if op == 'MS2':
						face = 0
				elif op == 'FAC':
					face = value[0]
				elif op == 'TUR':
					whole = True
				elif op in ('SAT', 'CAT'):
					typed_off = True
				elif op == tsc.TEXT:
					parts = value.decode('latin1').split('\r')
					for part in parts[:-1]:
						yield dict(file=name, event=number, text=line + part, face=face, whole=whole, box=box)
						line = ''
					line += parts[-1]
			if line:
				yield dict(file=name, event=number, text=line, face=face, whole=whole, box=box)



def le16(*values):
	return struct.pack('<%dH' % len(values), *values)


def porter(file=PROJECT / 'src/PORTER'):
	"""The name in src/PORTER"""
	name = file.read_text().strip()
	assert name and '\n' not in name and all(ord(c) in FONT.bits for c in name), f'{file}: one line in letters that the font has'
	return name


CREDIT_X, CREDIT_W = 156, 96	# the column beside it: 4 pixels from the picture and from the right edge
CAST = 24						# size of a cast picture
CREDIT_NAME_X = CREDIT_X + CAST + 2
LISTS_X = {40: 40, 48: 48, 63: 40, 64: 40, 120: 88}		# the original's columns and ours
CREDIT_LINE = 10				# a wrapped line under another; the original's own lines stand 9 pixels apart
CREDIT_START = 240				# so far below the top of the screen the list begins (credits.s, LIST_START)
SAVED_CURLY = 2000				# the flag the list asks for
PORT_HEADING = '= SNES Version ='	# the one section that the original does not have; the name in src/PORTER stands below it. (The screen at power-on says "SNES Port by")
PORT_HEADING_UP, PORT_NAME_UP = 24, 7	# the two stand so far above the original's height of "Thank you very much."
PORT_THANKS_DOWN = 20			# ... which stands so far below it, with its figure
PORT_NAME_W = 132				# the name ends in front of Quote, who stands at the right of the last stage


def wrap(text, limit, narrow=False):
	"""Lines of at most limit pixels with each letter's own width, or (narrow) with the narrow letters' step. A line may also end after a hyphen."""
	lines = ['']
	for word in text.replace('-', '-\0').replace(' ', ' \0').split('\0'):
		if lines[-1] and (NARROW_STEP * len((lines[-1] + word).rstrip()) if narrow else FONT.text_width((lines[-1] + word).rstrip(), True)) > limit:
			lines.append('')
		lines[-1] += word
	if narrow and len(lines) > 1 and len(lines[-1].rstrip()) < 2:		# a heading's last dash alone: a word goes down with it
		return wrap(text, limit - NARROW_STEP, narrow)
	return [line.rstrip() for line in lines]


def credit_commands(saved):
	"""The commands of the list with the step in which the original does each, with (saved) or without Curly saved.

	One command takes a step; SPACE waits as many steps more. The last one is END."""
	# this credits.py is taken by its place, not by its name on the path
	spec = importlib.util.spec_from_file_location('data_credits', PROJECT / 'tools/data/credits.py')
	module = importlib.util.module_from_spec(spec)
	spec.loader.exec_module(module)
	commands = module.parse(tsc.decrypt(open(DATA + '/Credit.tsc', 'rb').read()))[0]
	labels = {value[0]: i for i, (name, value) in enumerate(commands) if name == 'LABEL'}
	i = step = 0
	while True:
		name, value = commands[i]
		i += 1
		if name == 'LABEL':
			continue
		yield step, name, value
		step += 1
		if name == 'END':
			return
		if name == 'SPACE':
			step += max(value[0], 1)
		elif name == 'JUMP' or name == 'FLAGJUMP' and value[0] == SAVED_CURLY and saved:
			i = labels[value[-1]]


def port_section(thanks, last_row):
	"""The port's own section in the original's way, a heading and a name, and "Thank you very much." behind it, which makes room for it with its figure. Nothing else of the list moves.
	last_row: the list's row at the top of the screen when it stops. All of this has left the screen then, so the last picture is the original's."""
	name = porter()
	if len(name) * FIXED > PORT_NAME_W:
		raise SystemExit(f'art.py: the name {name!r} in src/PORTER is too long for the credits: it has {len(name)} letters, {PORT_NAME_W // FIXED} is the most')
	y = thanks['y']
	ours = [dict(y=y - up, x=LISTS_X[x], text=text, cast=0, cast_x=LISTS_X[x] - CAST, cast_y=y - up - 8, beside=False, moved=0, ours=True)
		for up, x, text in ((PORT_HEADING_UP, 40, PORT_HEADING), (PORT_NAME_UP, 48, name))]
	thanks = thanks | dict(y=y + PORT_THANKS_DOWN, cast_y=thanks['cast_y'] + PORT_THANKS_DOWN, moved=PORT_THANKS_DOWN)
	assert thanks['cast_y'] + CAST < last_row, 'the figure of the last thanks is still on the screen when the list stops'
	return [*ours, thanks]


@lru_cache(None)
def credit_lines(saved=True, narrow=False):
	"""The names at the end of the game, laid out for 256 pixels. narrow: for the narrow letters, which stand 5 points apart as the original's:
	the same but for the texts beside a picture, which need fewer lines.

	Returns a list of dicts: y, x, text, cast (its picture's number or 0), cast_x, cast_y, beside (stands beside a big
	picture), moved (pixels further down than in the original). y counts from the start of the list, half a pixel for each step
	of the original up to the line. The lists without a picture move to the left (LISTS_X), so that all figures stand on
	whole cells. Beside a picture the original has 128 pixels and we have 96: the lines
	of a description become one text that is wrapped again, and the cast picture stands below it, not left of it. A group
	begins at the original's height unless the one before it needs the place.

	Two lines are ours (their dicts have `ours`): the port's own section, port_section().
	"""
	out, about, x, low = [], [], 0, 0

	def describe():
		"""The description read so far, from its first line on."""
		nonlocal low
		if about:
			top = max(about[0][0], low)
			for i, line in enumerate(wrap(' '.join(text for _, text in about), CREDIT_W, narrow)):
				out.append(dict(y=top + i * CREDIT_LINE, x=CREDIT_X, text=line, cast=0, beside=True, moved=top - about[0][0]))
				low = top + i * CREDIT_LINE + GLYPH_H
			about.clear()

	for step, name, value in credit_commands(saved):
		if name == 'XOFF':
			x = value[0]
		elif name == 'END':
			describe()
			out[-2:-1] = port_section(out[-2], (step + 1) // 2 - CREDIT_START)
		elif name == 'TEXT':
			cast, text, y = value[0], value[1].decode('latin1'), step // 2
			if x < 150:
				describe()
				out.append(dict(y=y, x=LISTS_X[x], text=text, cast=cast, cast_x=LISTS_X[x] - CAST, cast_y=y - 8, beside=False, moved=0))
			elif not cast:
				if about and not text.startswith(' '):
					describe()
				about.append((y, text.strip()))
			else:
				describe()
				top = max(y - 8, low)
				lines = wrap(text.strip(), CREDIT_X + CREDIT_W - CREDIT_NAME_X, narrow)
				assert len(lines) <= 2, text
				for i, line in enumerate(lines):
					out.append(dict(y=top + (8 if len(lines) == 1 else i * CREDIT_LINE), x=CREDIT_NAME_X, text=line, cast=cast if i == 0 else 0,
						cast_x=CREDIT_X, cast_y=top, beside=True, moved=top + 8 - y))
				low = top + CAST
	describe()
	return out


def equals_sign():
	"""The original draws "=" as its round dot in the text box only. The credits' headings have the letter."""
	a = np.zeros((GLYPH_H, 6), bool)
	a[[5, 7], :5] = True
	return a


# The letters of the credits, the columns that they use, and the empty ones at their left
CREDIT_BITS, CREDIT_WIDTH, CREDIT_LEFT = FONT.bits | {ord('='): equals_sign()}, FONT.width | {ord('='): 5}, FONT.left | {ord('='): 0}


def narrow_equals():
	a = np.zeros((GLYPH_H, NARROW_W), bool)
	a[[5, 7], :4] = True
	return a


CREDIT_NARROW = NARROW | {ord('='): narrow_equals()}
