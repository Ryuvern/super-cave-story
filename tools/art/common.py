# Cave Story for the SNES, by Ryuvern, 2027. Licence: GPLv3, see LICENCES.md
#
# Shared by all art tools: where the original files are, images as arrays of 15-bit colours, the sprite table of
# NXEngine, and the SNES formats for colours and tiles.
import io
import os
import re
import struct
import warnings
from collections import namedtuple
from functools import lru_cache

import numpy as np
from PIL import Image

import rectangles

warnings.filterwarnings('ignore', category=DeprecationWarning)

PROJECT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
GAME = os.environ.get('CAVE_GAME') or PROJECT + '/build/original/game'		# the original freeware game
NXE = os.environ.get('CAVE_NXE')						# NXEngine-evo: src/ and data/
if not NXE:
	raise SystemExit('CAVE_NXE is not set: the folder of nxengine-evo (build.sh sets it)')
DATA = GAME + '/data'
SRC = NXE + '/src'
OUT = os.environ.get('ART_OUT', PROJECT + '/build/room/art')				# where build.py writes and the others read

RT_BITMAP = 2		# kind of a resource in a Windows program
CLEAR = 0x8000		# marks a transparent pixel in an array of 15-bit colours


# ---------------------------------------------------------------- colours and images

# RGB with 8 bits per channel -> SNES colour word (blue high), each channel to the nearest of 32 steps.
def snes(rgb):
	c = (np.asarray(rgb, np.uint32) * 31 + 127) // 255
	return (c[..., 0] | c[..., 1] << 5 | c[..., 2] << 10).astype(np.uint16)


# SNES colour word -> RGB with 8 bits per channel, as an emulator shows it.
def rgb(word):
	w = np.asarray(word, np.uint32)
	c = np.stack([w & 31, w >> 5 & 31, w >> 10 & 31], -1)
	return (c << 3 | c >> 2).astype(np.uint8)


# Path of a data file of the original game, upper or lower case as it comes.
@lru_cache(None)
def data_file(name):
	folder, base = os.path.split(os.path.join(DATA, name))
	for f in os.listdir(folder):
		if f.lower() == base.lower():
			return os.path.join(folder, f)
	raise FileNotFoundError(name)


# The pictures of the ending are not files: they are in the program as bitmap resources (read here, never run).
@lru_cache(None)
def program_pictures():
	b = open(GAME + '/Doukutsu.exe', 'rb').read()
	pe, = struct.unpack_from('<I', b, 0x3C)
	count, header = struct.unpack_from('<H', b, pe + 6)[0], struct.unpack_from('<H', b, pe + 20)[0]
	parts = [struct.unpack_from('<4I', b, pe + 24 + header + 40 * i + 8) for i in range(count)]
	def place(address):
		return next(address - va + raw for size, va, length, raw in parts if va <= address < va + max(size, length))
	root = place(struct.unpack_from('<I', b, pe + 24 + 96 + 16)[0])
	def walk(at, path):
		named, numbered = struct.unpack_from('<HH', b, root + at + 12)
		for i in range(named + numbered):
			key, to = struct.unpack_from('<II', b, root + at + 16 + 8 * i)
			if key >> 31:
				p = root + (key & 0x7FFFFFFF)
				key = b[p + 2:p + 2 + 2 * struct.unpack_from('<H', b, p)[0]].decode('utf-16le')
			if to >> 31:
				yield from walk(to & 0x7FFFFFFF, path + [key])
			else:
				address, size = struct.unpack_from('<II', b, root + to)
				yield path + [key], b[place(address):place(address) + size]
	out = {}
	for path, d in walk(0, []):
		if path[0] == RT_BITMAP:
			size, bits, used = *struct.unpack_from('<I', d), struct.unpack_from('<H', d, 14)[0], struct.unpack_from('<I', d, 32)[0]
			start = 14 + size + (used or 1 << bits) * 4
			out['endpic/%s.bmp' % path[1].lower()] = b'BM' + struct.pack('<IHHI', 14 + len(d), 0, 0, start) + d
	return out


# An original image as 15-bit colours. The game's transparent colour is pure black.
@lru_cache(None)
def image(name, keyed=True):
	inside = name.lower() if '.' in name else name.lower() + '.bmp'
	source = io.BytesIO(program_pictures()[inside]) if name.startswith('endpic') else data_file(name)
	a = np.array(Image.open(source).convert('RGB'))
	out = snes(a)
	if keyed:
		out[(a == 0).all(-1)] = CLEAR
	return out


# The colours of an array of 15-bit colours, without transparent.
def colours(a):
	return frozenset(np.unique(a[a != CLEAR]).tolist())


# ---------------------------------------------------------------- SNES formats

# 8x8 colour indices (0-15 or 0-3) -> planar tile of 32 or 16 bytes.
def tile_bytes(t, bits=4):
	out = bytearray()
	for lo in range(0, bits, 2):
		for row in t:
			for p in (lo, lo + 1):
				out.append(int(sum(((int(v) >> p) & 1) << (7 - x) for x, v in enumerate(row))))
	return bytes(out)


# A palette (list of up to 16 colour words) -> 32 bytes.
def palette_bytes(pal, size=16):
	pal = list(pal) + [0] * (size - len(pal))
	return struct.pack('<%dH' % size, *pal)


# ---------------------------------------------------------------- NXEngine's sprite table (data/sprites.sif)

Sprite = namedtuple('Sprite', 'id name sheet w h nframes ndirs frames')		# frames[f][d] = Dir; w, h: size of the first frame
Dir = namedtuple('Dir', 'x y dx dy w h')									# place on the sheet, draw point, size


# Name -> number from a header of #define lines.
def defines(path, prefix):
	return {m[1]: int(m[2]) for m in re.finditer(r'#define\s+(%s\w+)\s+(\d+)' % prefix, open(path).read())}


@lru_cache(None)
def sprite_names():
	return {**defines(SRC + '/autogen/sprites.h', 'SPR_'), **{name: new[0] for name, new in rectangles.NEW.items()}}


# Types of the original that NXEngine has no name for, because it makes another type instead: name -> (number, that type).
MORE_OBJECTS = {'OBJ_GIANT_BEETLE_2_SHOT': (209, 'OBJ_GIANT_BEETLE_SHOT')}


@lru_cache(None)
def object_names():
	return {**defines(SRC + '/object.h', 'OBJ_'), **{name: number for name, (number, _) in MORE_OBJECTS.items()}}


@lru_cache(None)
def _sections():
	b = open(NXE + '/data/sprites.sif', 'rb').read()
	return {kind: b[at:at + size] for kind, at, size in (struct.unpack_from('<BII', b, 5 + i * 9) for i in range(b[4]))}


# The names of the sheets, by NXEngine's numbers.
@lru_cache(None)
def sheet_names():
	b, p, sheets = _sections()[1], 2, []
	for _ in range(struct.unpack_from('<H', b)[0]):
		n = b[p]
		p += 1
		if n == 255:
			n = struct.unpack_from('<H', b, p)[0]
			p += 2
		sheets.append(b[p:p + n].decode('latin1').rstrip('\0'))
		p += n
	return sheets


@lru_cache(None)
def sprite_table():
	table = [_corrected(s) for s in _decode(sheet_names(), _sections()[2])]
	for name, (number, sheet, places, _) in rectangles.NEW.items():
		if number != len(table):
			raise ValueError('%s is not the next number' % name)
		frames = [[Dir(x, y, 0, h - 16, w, h) for x, y, w, h in ways] for ways in _ways(places)]		# it stands in its tile
		table.append(Sprite(number, name, sheet, frames[0][0].w, frames[0][0].h, len(frames), len(frames[0]), frames))
	return table


# A list of places, or one to the right and one to the left, as the ways of each frame.
def _ways(places, ndirs=1):
	return list(zip(*places, strict=True)) if isinstance(places, tuple) else [(p,) * ndirs for p in places]


# An entry of the table with the corrections of rectangles.py. A drawing keeps its place on the screen when it is cut out with other edges; another
# drawing stands where NXEngine's stood, middle on middle.
def _corrected(s):
	sheet, places = rectangles.ELSEWHERE.get(s.name, (s.sheet, rectangles.EXACT.get(s.name)))
	w, h = rectangles.GROWN.get(s.name, (s.w, s.h))
	frames = [[v._replace(w=w, h=h) for v in f] for f in s.frames]
	moved = rectangles.MOVED.get(s.name, {})
	frames = [[v._replace(**dict(zip('xy', moved.get((v.x, v.y), (v.x, v.y))))) for v in f] for f in frames]
	def instead(old, x, y, w, h):
		if sheet == s.sheet and abs(old.x - x) < 16 and abs(old.y - y) < 16:
			return Dir(x, y, old.dx + old.x - x, old.dy + old.y - y, w, h)
		return after(old, x, y, w, h)
	def after(first, x, y, w, h, *point):
		return Dir(x, y, *(point or (first.dx + (w - first.w) // 2, first.dy + (h - first.h) // 2)), w, h)
	if places:
		ways = list(_ways(places, s.ndirs))
		more = ways[len(frames):]
		frames = [[instead(old, *p) for old, p in zip(*pair)] for pair in zip(frames, ways)]
	else:
		more = rectangles.ADDED.get(s.name, ())
	frames += [[after(first, *p) for first, p in zip(frames[0], pair)] for pair in more]
	return s._replace(sheet=sheet, w=frames[0][0].w, h=frames[0][0].h, nframes=len(frames), frames=frames)


def _decode(sheets, d):
	names = {v: k for k, v in sprite_names().items()}
	pos = 2
	table = []

	def take(fmt):
		nonlocal pos
		v = struct.unpack_from('<' + fmt, d, pos)
		pos += struct.calcsize('<' + fmt)
		return v

	for i in range(struct.unpack_from('<H', d)[0]):
		w, h, sheet, nframes, ndirs = take('5B')
		take('%dh' % (4 * ndirs + 4 + 2))			# bounding boxes, solid box, spawn point
		for _ in range(4):							# the points that test for walls
			take('%dh' % (2 * take('B')[0]))
		frames = []
		for _ in range(nframes):
			dirs = []
			for _ in range(ndirs):
				x, y = take('2h')
				dx = dy = 0
				while True:
					t = take('B')[0]
					if t == 0:
						break
					v = take({1: '2h', 2: '2h', 3: '2h', 4: '4h'}[t])
					if t == 1:
						dx, dy = v
				dirs.append(Dir(x, y, dx, dy, w, h))
			frames.append(dirs)
		table.append(Sprite(i, names.get(i, 'SPR_%d' % i), sheets[sheet], w, h, nframes, ndirs, frames))
	return table
