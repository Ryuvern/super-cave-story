# Cave Story for the SNES, by Ryuvern, 2027. Licence: GPLv3, see LICENCES.md
"""The 95 stages with the art of tools/art, read from its files in build/room/art.

A Room holds the level and the picture behind it as arrays of colour numbers with the platform's background palettes: 0-1 text layer, 2 level, 3 picture or light, 4 shared blocks, 5-7 bosses.
"""
import os
import re
import struct
import sys
from functools import lru_cache
from pathlib import Path

import numpy as np

import original as O
from original import CLEAR

HERE = Path(__file__).resolve().parent
ROOT = HERE.parents[1]
ART = Path(os.environ.get('COLOUR_ART', ROOT / 'build/room/art'))
if str(ROOT / 'src/bosses') not in sys.path:
	sys.path.append(str(ROOT / 'src/bosses'))
from behind import BACKDROPS  # noqa: E402

PAL_TEXT, PAL_LEVEL, PAL_PICTURE, PAL_SHARED = 0, 2, 3, 4
FRONT, HFLIP, VFLIP = 0x2000, 0x4000, 0x8000
ATTR_SOLID = 0x01


def words(b):
	return np.frombuffer(b, '<u2').astype(int)


def tiles(b, bits=4):
	"""Planar tiles as [tile, y, x] colour numbers."""
	a = np.frombuffer(b, np.uint8).reshape(-1, bits // 2, 8, 2)
	out = np.zeros((len(a), 8, 8), np.uint8)
	for pair in range(bits // 2):
		for k in (0, 1):
			out |= np.unpackbits(a[:, pair, :, k, None], axis=2) << (pair * 2 + k)
	return out


def turned(t, word):
	if word & HFLIP:
		t = t[:, ::-1]
	return t[::-1] if word & VFLIP else t


@lru_cache(None)
def script_text(file):
	b = open(O.data_file(f'Stage/{file}.tsc'), 'rb').read()
	mid = len(b) // 2
	return bytes(v if i == mid else v - (b[mid] or 7) & 255 for i, v in enumerate(b)).decode('shift-jis', 'replace')


class Room:
	def __init__(self, stage):
		self.stage, self.name = stage, f'{stage.id:02d}'
		self.folder = ART / 'rooms' / f'{stage.id:02d}_{stage.file}'
		read = lambda n: (self.folder / n).read_bytes()
		self._level(read)
		self._picture()

	# ---------------------------------------------------------------- level

	def _level(self, read):
		b = read('map.bin')
		self.w, self.h = struct.unpack_from('<HH', b)
		self.cells = np.frombuffer(b, np.uint8, offset=4).reshape(self.h, self.w)
		self.bg1 = tiles(read('bg1.chr'))
		self.entries = words(read('entry.bin')).tolist()
		self.palettes = words(read('bg.pal')).reshape(8, 16).astype(np.uint16)
		self.palettes[0] = [0, 0x4631, 0x7FFF, 0, 0, O.DARK_BLUE, 0, 0] + [0] * 8		# the text layer's grey and white; 5: the dissolve's colour
		self.palettes[1] = 0
		self.block_pixels = np.zeros((len(self.entries), 16, 16), np.uint8)
		for i, e in enumerate(self.entries):
			n = e & 0x3FF
			q = np.vstack([np.hstack([self.bg1[n], self.bg1[n + 1]]), np.hstack([self.bg1[n + 16], self.bg1[n + 17]])])
			self.block_pixels[i] = turned(q, e)
		self.block_pal = np.array([e >> 10 & 7 for e in self.entries])
		self.block_front = np.array([bool(e & FRONT) for e in self.entries])
		# What the blocks are: from the original's map, because ART numbers them anew
		s = self.stage
		numbers = O.blocks(s) if s.file != '0' else np.zeros((self.h, self.w), int)
		self.numbers = numbers
		kinds = O.kinds(s)[numbers] if s.file != '0' else np.zeros(numbers.shape, int)
		attr = O.attributes()[kinds]
		self.lava = kinds == O.KIND_LAVA
		self.water = (attr & O.ATTR_WATER > 0) & ~self.lava
		self.solid = attr & ATTR_SOLID > 0
		self.front = self.block_front[self.cells]
		self.water_y = self.h * 8 + 16 if s.scroll == O.SCROLL_WATER else None

	def opens(self):
		"""Does the level leave a pixel open, so that what lies behind it can be seen from some camera position?"""
		mx, my = self.camera_limits()
		clear = (self.block_pixels == 0)[self.cells].transpose(0, 2, 1, 3).reshape(self.h * 16, self.w * 16)
		return bool(clear[8:my + 224, 8:mx + 256].any())

	def opened_by_script(self):
		"""Blocks with open pixels that a script can put into the level."""
		if self.stage.file == '0':
			return False
		kind = [int(n) & 255 for n in re.findall(r'<CMP\d{4}.\d{4}.(\d{4})', script_text(self.stage.file))]
		remap = (self.folder / 'remap.bin').read_bytes()
		return any(remap[n] != 255 and (self.block_pixels[remap[n]] == 0).any() for n in kind)

	# ---------------------------------------------------------------- picture

	def _picture(self):
		"""picture: colour numbers 1-15 of the whole picture, or None: one plain colour, `backdrop`, in colour 0."""
		s = self.stage
		self.scroll = s.scroll
		self.backdrop, self.picture, self.picture_colours = O.DARK_BLUE, None, []
		self.front_water = None
		if s.scroll == O.SCROLL_WATER:
			art = O.image('bkWater.pbm')
			colours = np.unique(art[art != CLEAR]).tolist()
			self.front_water = np.vectorize(lambda c: colours.index(c) + 1 if c != CLEAR else 0)(art).astype(np.uint8)
			self.palettes[PAL_PICTURE] = 0
			self.palettes[PAL_PICTURE][1:1 + len(colours)] = colours
			return
		if s.scroll == O.SCROLL_NONE or s.background.lower() == 'bk0' or not (self.folder / 'bg2.chr').exists():
			return			# without bg2.chr the picture is in the level's blocks
		art = O.image(s.background + '.pbm', False)
		colours, uses = np.unique(art, return_counts=True)
		if len(colours) == 1:
			self.backdrop = int(colours[0])
			return
		pal = self.palettes[PAL_PICTURE].tolist()
		self.picture = np.vectorize(lambda c: pal.index(c, 1))(art).astype(np.uint8)
		if s.id in BACKDROPS:			# his lines show the picture on layer 3 with this for its fourth colour
			self.backdrop = O.word(BACKDROPS[s.id])
		# The most used colour comes first, so a profile can choose the sky alone
		self.picture_colours = [(int(c), pal.index(int(c), 1)) for c in colours[np.argsort(-uses, kind='stable')]]

	@property
	def bands(self):
		return self.scroll in (O.SCROLL_BANDS, O.SCROLL_BANDS2)

	def layer_2_free(self):
		"""Nothing of the original is ever seen on layer 2 while the player walks around."""
		if self.front_water is not None or self.stage.id == 87:
			return False
		return self.picture is None or not self.opens() and not self.opened_by_script()

	# ---------------------------------------------------------------- camera

	def camera_limits(self):
		"""Highest camera position; 8 pixels of the room's edge stay hidden, as in the game."""
		return max(8, self.w * 16 - 256 - 8), max(8, self.h * 16 - 224 - 8)

@lru_cache(None)
def room(number):
	return Room(O.stages()[number])


def rooms():
	return [room(n) for n in range(O.STAGES)]
