# Cave Story for the SNES, by Ryuvern, 2027. Licence: GPLv3, see LICENCES.md
#
# The 95 stages of the original game: stage table (from the game's program file), maps, object lists and scripts.
import re
import struct
from collections import namedtuple
from functools import lru_cache

import numpy as np

from common import GAME, data_file

Stage = namedtuple('Stage', 'id tileset file scroll background npc1 npc2 boss title')
Thing = namedtuple('Thing', 'x y flag event type flags')		# one entry of an object list

NSTAGES = 95
STAGE_TABLE = 0x937B0				# in Doukutsu.exe; NXEngine reads it from the same place
RECORD = '<32s32si32s32s32sB35s'

APPEAR_ON_FLAG = 0x0800				# the object exists only when its flag is set ...
DISAPPEAR_ON_FLAG = 0x4000			# ... or only until it is set
SHOOTABLE = 0x0020


def _text(b):
	return b.split(b'\0')[0].decode('latin1')


@lru_cache(None)
def stages():
	exe = open(GAME + '/Doukutsu.exe', 'rb').read()
	out = []
	for i in range(NSTAGES):
		r = struct.unpack_from(RECORD, exe, STAGE_TABLE + i * struct.calcsize(RECORD))
		out.append(Stage(i, _text(r[0]), _text(r[1]), r[2], *map(_text, r[3:6]), r[6], r[7].split(b'\0')[0].decode('shift-jis', 'replace')))
	return out


# Block numbers of a map, [y, x].
@lru_cache(None)
def blocks(stage):
	b = open(data_file('Stage/%s.pxm' % stage.file), 'rb').read()
	w, h = struct.unpack_from('<HH', b, 4)
	return np.frombuffer(b, np.uint8, w * h, 8).reshape(h, w).astype(int)


# One attribute byte per block number of a tileset.
@lru_cache(None)
def attributes(tileset):
	return open(data_file('Stage/%s.pxa' % tileset), 'rb').read().ljust(256, b'\0')


def things(stage):
	b = open(data_file('Stage/%s.pxe' % stage.file), 'rb').read()
	n = struct.unpack_from('<i', b, 4)[0]
	out = [Thing(*struct.unpack_from('<6H', b, 8 + i * 12)) for i in range(n)]
	return [t for t in out if t.type or t.flag or t.event or t.flags]


# Text of a script file. The byte in the middle of the file is the key that was added to all others.
@lru_cache(None)
def script_text(name):
	b = bytearray(open(data_file(name), 'rb').read())
	mid = len(b) // 2
	key = b[mid] or 7
	return bytes(v if i == mid else (v - key) & 255 for i, v in enumerate(b)).decode('shift-jis', 'replace')


# A script file as {event number: text}.
@lru_cache(None)
def scripts(name):
	out = {}
	for m in re.finditer(r'#(\d{4})(.*?)(?=^#|\Z)', script_text(name), re.S | re.M):
		out.setdefault(int(m[1]), m[2])
	return out


# All uses of one command in a script text, as lists of numbers.
def commands(text, name, params):
	pattern = '<' + re.escape(name) + ':'.join([r'(\d{4})'] * params).replace(':', '.')
	return [tuple(map(int, m.groups())) for m in re.finditer(pattern, text)]


def stage_script(stage):
	return 'Stage/%s.tsc' % stage.file
