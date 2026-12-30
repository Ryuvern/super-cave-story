# Cave Story for the SNES, by Ryuvern, 2027. Licence: GPLv3, see LICENCES.md
"""Reads the original freeware game and NXEngine's tables: pictures as 15-bit colours, stages, maps, object lists, sprites.

Nothing here writes a file. CAVE_NXE is the folder of nxengine-evo, CAVE_GAME that of the original game when it is not build/original/game; build.sh sets both.
"""
import os
import re
import struct
import warnings
from collections import namedtuple
from functools import lru_cache

import numpy as np
from PIL import Image

warnings.filterwarnings('ignore', category=DeprecationWarning)

ROOT = os.path.dirname(os.path.dirname(os.path.dirname(os.path.abspath(__file__))))
GAME = os.environ.get('CAVE_GAME') or ROOT + '/build/original/game'
NXE = os.environ.get('CAVE_NXE')
if not NXE:
	raise SystemExit('CAVE_NXE is not set: the folder of nxengine-evo (build.sh sets it)')
DATA, SRC = GAME + '/data', NXE + '/src'

CLEAR = 0x8000			# marks a transparent pixel in an array of 15-bit colours
DARK_BLUE = 0x1000		# what NXEngine shows where no picture is drawn: (0, 0, $21) -> 0, 0, 4

Stage = namedtuple('Stage', 'id tileset file scroll background npc1 npc2 boss title')
Thing = namedtuple('Thing', 'x y flag event type flags')
Sprite = namedtuple('Sprite', 'name sheet w h spawn frames')		# frames[f][d] = (x, y, draw x, draw y)

STAGES = 95
STAGE_TABLE = 0x937B0		# in Doukutsu.exe; NXEngine reads it from the same place
STAGE_RECORD = '<32s32si32s32s32sB35s'

# Scroll types of the stage table (map.h of NXEngine)
SCROLL_FIXED, SCROLL_HALF, SCROLL_FULL, SCROLL_WATER, SCROLL_NONE, SCROLL_LEFT, SCROLL_BANDS, SCROLL_BANDS2 = range(8)

# Block attributes (tilekey.dat of NXEngine)
ATTR_FRONT, ATTR_WATER, ATTR_CURRENT = 0x20, 0x80, 0x100
KIND_LAVA = 0x62			# water that hurts, for the engine. In the Last Cave it is lava

APPEAR_ON_FLAG = 0x0800


def snes(rgb):
	"""RGB with 8 bits per channel -> SNES colour word, each channel to the nearest of 32 steps."""
	c = (np.asarray(rgb, np.uint32) * 31 + 127) // 255
	return (c[..., 0] | c[..., 1] << 5 | c[..., 2] << 10).astype(np.uint16)


def word(c):
	"""Three channels, 0..31 -> SNES colour word."""
	return int(c[0]) | int(c[1]) << 5 | int(c[2]) << 10


def rgb(word):
	"""SNES colour word -> RGB with 8 bits per channel, as the emulators show it."""
	w = np.asarray(word, np.uint32)
	c = np.stack([w & 31, w >> 5 & 31, w >> 10 & 31], -1)
	return (c << 3 | c >> 2).astype(np.uint8)


@lru_cache(None)
def data_file(name):
	"""Path of a data file, whatever its upper and lower case."""
	folder, base = os.path.split(os.path.join(DATA, name))
	for f in os.listdir(folder):
		if f.lower() == base.lower():
			return os.path.join(folder, f)
	raise FileNotFoundError(name)


@lru_cache(None)
def image(name, keyed=True):
	"""A picture as 15-bit colours; pure black becomes CLEAR when keyed."""
	a = np.array(Image.open(data_file(name)).convert('RGB'))
	out = snes(a)
	if keyed:
		out[(a == 0).all(-1)] = CLEAR
	return out


def _text(b):
	return b.split(b'\0')[0].decode('latin1')


@lru_cache(None)
def stages():
	exe = open(GAME + '/Doukutsu.exe', 'rb').read()
	out = []
	for i in range(STAGES):
		r = struct.unpack_from(STAGE_RECORD, exe, STAGE_TABLE + i * struct.calcsize(STAGE_RECORD))
		title = r[7].split(b'\0')[0].decode('shift-jis', 'replace')
		out.append(Stage(i, _text(r[0]), _text(r[1]), r[2], *map(_text, r[3:6]), r[6], title))
	return out


def stage(file):
	return next(s for s in stages() if s.file == file)


@lru_cache(None)
def blocks(s):
	"""Block numbers of a stage's map, [y, x]."""
	b = open(data_file(f'Stage/{s.file}.pxm'), 'rb').read()
	w, h = struct.unpack_from('<HH', b, 4)
	return np.frombuffer(b, np.uint8, w * h, 8).reshape(h, w)


@lru_cache(None)
def kinds(s):
	"""The collision byte of each of the 256 block numbers."""
	return np.frombuffer(open(data_file(f'Stage/{s.tileset}.pxa'), 'rb').read().ljust(256, b'\0')[:256], np.uint8)


@lru_cache(None)
def attributes():
	"""NXEngine's attribute word for each collision byte."""
	return np.array(struct.unpack('<256I', open(NXE + '/data/tilekey.dat', 'rb').read()[:1024]))


def things(s):
	b = open(data_file(f'Stage/{s.file}.pxe'), 'rb').read()
	out = [Thing(*struct.unpack_from('<6H', b, 8 + i * 12)) for i in range(struct.unpack_from('<i', b, 4)[0])]
	return [t for t in out if t.type or t.flag or t.event or t.flags]


def _defines(path, prefix):
	return {m[1]: int(m[2]) for m in re.finditer(r'#define\s+(%s\w+)\s+(\d+)' % prefix, open(path).read())}


@lru_cache(None)
def object_names():
	return {v: k for k, v in _defines(SRC + '/object.h', 'OBJ_').items()}


@lru_cache(None)
def first_sprites():
	"""Object type name -> name of its sprite when it is created."""
	text = re.sub(r'//[^\n]*', '', open(SRC + '/autogen/AssignSprites.cpp').read() + open(SRC + '/game.cpp').read())
	pattern = r'ASSIGN_SPRITE\((OBJ_\w+),\s*(SPR_\w+)\)|objprop\[(OBJ_\w+)\]\.sprite\s*=\s*(SPR_\w+)'
	return {m[1] or m[3]: m[2] or m[4] for m in re.finditer(pattern, text)}


@lru_cache(None)
def sprites():
	"""NXEngine's sprite table (data/sprites.sif) by name."""
	b = open(NXE + '/data/sprites.sif', 'rb').read()
	part = {}
	for i in range(b[4]):
		kind, at, size = struct.unpack_from('<BII', b, 5 + i * 9)
		part[kind] = b[at:at + size]
	p, sheets = 2, []
	for _ in range(struct.unpack_from('<H', part[1])[0]):
		n = part[1][p]
		p += 1
		if n == 255:
			n = struct.unpack_from('<H', part[1], p)[0]
			p += 2
		sheets.append(part[1][p:p + n].decode('latin1').rstrip('\0'))
		p += n
	names = {v: k for k, v in _defines(SRC + '/autogen/sprites.h', 'SPR_').items()}
	d, pos, table = part[2], 2, {}

	def take(fmt):
		nonlocal pos
		v = struct.unpack_from('<' + fmt, d, pos)
		pos += struct.calcsize('<' + fmt)
		return v

	for i in range(struct.unpack_from('<H', d)[0]):
		w, h, sheet, nframes, ndirs = take('5B')
		spawn = take('%dh' % (4 * ndirs + 4 + 2))[-2:]
		for _ in range(4):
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
				dirs.append((x, y, dx, dy))
			frames.append(dirs)
		name = names.get(i, f'SPR_{i}')
		table[name] = Sprite(name, sheets[sheet], w, h, spawn, frames)
	return table
