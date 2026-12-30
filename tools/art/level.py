# Cave Story for the SNES, by Ryuvern, 2027. Licence: GPLv3, see LICENCES.md
#
# The level layer and the picture behind it, for each stage: tiles, block entries and maps in the formats of
# src/platform, and the background palettes.
#
# A stage uses at most 128 different blocks, so the blocks a stage can show are numbered anew: `remap` gives the new number
# for each of the original 256.
import struct
from collections import Counter, namedtuple
from functools import lru_cache

import numpy as np

import cut
import rooms as R
import stages as S
from common import CLEAR, colours, image, tile_bytes

MAX_BLOCKS = 128
PAL_TEXT, PAL_TILES, PAL_PICTURE, PAL_SHARED, PAL_COMPOSED = 0, 2, 3, 4, 5	# 0 and 1 are the text layer's
FRONT = 0x2000						# priority bit of a map entry
HFLIP, VFLIP = 0x4000, 0x8000
CHR_NEAR, CHR_FAR = 0x2000, 0x6000	# where the picture's tiles go: 192 tiles, or 512 in the rooms that need more

# Rooms where the picture is drawn into the level's own blocks, so that layer 2 is free for a boss: stage -> columns. It has to stand as still as the level there.
COMPOSED = {87: (0, 40)}
# Blocks that the program itself, not a script, puts into a map (blocks 0 of the balcony and the presses included).
PLACED = {35: [0], 82: [0], 85: [0], 92: [109]}
STAGE_31_EDGE = 0xF					# nxengine-evo closes the first and the last row of the Main Artery with this block

# blocks = pictures in video memory; entries = map entry of each block number (two numbers may show one picture, turned)
Level = namedtuple('Level', 'blocks remap entries chr palettes map placed')
Picture = namedtuple('Picture', 'chr maps palette wide base size')


# One tile of a picture in its smallest flip, and the flip bits that give the original back.
def smallest_flip(t):
	best = min(range(4), key=lambda f: cut.flipped(t, f).tobytes())
	return np.ascontiguousarray(cut.flipped(t, best)), (HFLIP if best & 1 else 0) | (VFLIP if best & 2 else 0)


# Colours -> indices 1-15 in the order of their value.
def numbered(found):
	if len(found) > 15:
		raise ValueError('more than 15 colours')
	return {c: i + 1 for i, c in enumerate(sorted(found))}


# An array of colours -> an array of indices, 0 where it is clear.
def indexed(a, index):
	table = np.zeros(0x8001, np.uint8)
	for c, i in index.items():
		table[c] = i
	return table[a]


def palette_of(index):
	out = [0] * 16
	for c, i in index.items():
		out[i] = c
	return out


# Numbers of all blocks a stage can show: those of its map, those its script puts there, what shots turn breakable blocks
# into, and what the program places.
def used_blocks(stage):
	if stage.file == '0':
		return {0}
	used = set(np.unique(S.blocks(stage)).tolist()) | set(PLACED.get(stage.id, ())) | {0}
	kinds = S.attributes(stage.tileset)
	text = S.script_text(S.stage_script(stage))
	b = S.blocks(stage).copy()
	for x, y, block in S.commands(text, 'CMP', 3):
		used.add(block & 255)
	for (x, y), times in Counter(S.commands(text, 'SMP', 2)).items():	# <SMP takes one off the block's number. In Sand (10) two events do it to the same blocks
		if y < b.shape[0] and x < b.shape[1]:
			used |= {max(int(b[y, x]) - n, 0) for n in range(1, times + 1)}
	used |= {n - 1 for n in list(used) if kinds[n] in (R.BREAKABLE, 0x63) and n}
	if stage.id == 31:
		used.add(STAGE_31_EDGE)
	return used


# The palette shared by all rooms: breakable blocks and the drops of moving water.
@lru_cache(None)
def shared_index():
	found = set()
	for name in ('SPR_DESTROYABLE', 'SPR_WATER_CURRENT'):
		for key in cut.cells_of(name):
			found |= set(colours(cut.shown(cut.CELLS[key])))
	return numbered(found)


@lru_cache(None)
def convert(stage):
	pictures, front = R.stage_blocks(stage)
	kinds = S.attributes(stage.tileset)
	tiles_index = numbered(colours(R.tileset(stage.tileset)))
	palettes = {PAL_SHARED: palette_of(shared_index()), PAL_TILES: palette_of(tiles_index)}
	chosen, entries, remap = [], [], {}

	def add(picture, palette, index, high):
		chosen.append(indexed(picture, index))
		n = len(chosen) - 1
		entries.append(place(n) | palette << 10 | (FRONT if high else 0))
		return n

	for n in sorted(used_blocks(stage)):
		kind = kinds[n]
		if kind in R.CURRENTS:		# the dots of moving water lie in front of everybody: the original draws them after Quote and the stars (0x413E40), before the blocks in front and the effects
			remap[n] = add(pictures[n], PAL_SHARED, shared_index(), True)
		elif kind == R.BREAKABLE:
			remap[n] = add(pictures[n], PAL_SHARED, shared_index(), front[n])
		else:
			remap[n] = add(pictures[n], PAL_TILES, tiles_index, front[n])
	numbers = np.zeros((1, 1), int) if stage.file == '0' else np.vectorize(remap.get)(S.blocks(stage))
	placed = {}
	if stage.id in COMPOSED:
		compose(stage, pictures, tiles_index, numbers, chosen, entries, palettes, remap, placed)
	if stage.id in R.IN_LEVEL:
		draw_in(stage, chosen, entries, palettes, placed)
	if len(chosen) > MAX_BLOCKS:
		raise ValueError('%s: %d blocks' % (stage.file, len(chosen)))
	chars = np.zeros(((len(chosen) + 7) // 8 * 32, 8, 8), np.uint8)
	for n, a in enumerate(chosen):
		for i in range(4):
			chars[place(n) + (i & 1) + (i >> 1) * 16] = a[(i >> 1) * 8:(i >> 1) * 8 + 8, (i & 1) * 8:(i & 1) * 8 + 8]
	return Level(chosen, remap, entries, b''.join(tile_bytes(t) for t in chars), palettes, numbers, placed)


# First tile of a block: 16x16 background tiles take the tiles n, n+1, n+16 and n+17.
def place(n):
	return (n >> 3) * 32 + (n & 7) * 2


# Draw the picture into the clear pixels of the level's blocks. Such a block takes one of two palettes: the tileset's, with
# the picture's colours in entries that the used blocks leave free, or one with the picture's colours only.
def compose(stage, pictures, tiles_index, numbers, chosen, entries, palettes, remap, placed):
	# The original counts places from the middle of block 0: the picture begins there
	back = image(stage.background + '.pbm', False)
	h, w = back.shape
	b = S.blocks(stage)
	first, last = COMPOSED[stage.id]
	found, want = {}, {}				# picture's bytes -> picture; place -> picture's bytes
	for y in range(b.shape[0]):
		for x in range(first, last):
			own = pictures[b[y, x]]
			if (own == CLEAR).any():
				a = np.where(own == CLEAR, back[np.ix_((np.arange(16) + y * 16 - 8) % h, (np.arange(16) + x * 16 - 8) % w)], own)
				found.setdefault(a.tobytes(), a)
				want[(y, x)] = a.tobytes()
	import palettes as P
	units = {k: colours(a) for k, a in found.items()}
	over, bins = P.pack([(k, c, None) for k, c in units.items()], [frozenset()] * 2, steps=3000)
	if over:
		raise ValueError(stage.file + ': the picture does not fit two palettes')
	number = {}
	for k, units in enumerate(bins):
		index = numbered(set().union(*(c for _, c, _ in units)))
		palettes[PAL_COMPOSED + k] = palette_of(index)
		for name, _, _ in units:
			chosen.append(indexed(found[name], index))
			number[name] = len(chosen) - 1
			entries.append(place(len(chosen) - 1) | (PAL_COMPOSED + k) << 10)
	for (y, x), name in want.items():
		placed[(y, x)] = number[name]
	if stage.id == 87:			# here the whole room is composed: blocks that are never seen without the picture go
		for (y, x), n in placed.items():
			numbers[y, x] = n
		# The door block of the script's <CMP is left out: that command stands behind an <END and is never reached.
		order = sorted(set(np.unique(numbers).tolist()))
		new = {n: i for i, n in enumerate(order)}
		numbers[:] = np.vectorize(new.get)(numbers)
		kept, at, words = [], {}, []
		for n in order:							# pictures that are mirrored copies share their tiles
			a, flip = smallest_flip(chosen[n])
			if a.tobytes() not in at:
				at[a.tobytes()] = len(kept)
				kept.append(a)
			words.append(place(at[a.tobytes()]) | flip | entries[n] & 0x3C00)
		chosen[:], entries[:] = kept, words
		for k in list(remap):
			if remap[k] in new:
				remap[k] = new[remap[k]]
			else:
				del remap[k]
		placed.clear()


# The places of the blocks in which two pictures of a level differ.
def changed(a, b):
	h, w = a.shape
	return [tuple(c) for c in np.argwhere((a != b).reshape(h // 16, 16, w // 16, 16).any((1, 3))).tolist()]


# Blocks with the objects of rooms.py's IN_LEVEL drawn over them: each is a new block with a palette of its own.
def draw_in(stage, chosen, entries, palettes, placed):
	full = R.level(stage, True)
	cells = changed(R.level(stage), full)
	found = {}
	for y, x in cells:
		found.setdefault(full[y * 16:y * 16 + 16, x * 16:x * 16 + 16].tobytes(), []).append((y, x))
	index = numbered(set().union(*(colours(full[y * 16:y * 16 + 16, x * 16:x * 16 + 16]) for y, x in cells)))
	palettes[PAL_COMPOSED] = palette_of(index)
	for (y, x), *more in found.values():
		chosen.append(indexed(full[y * 16:y * 16 + 16, x * 16:x * 16 + 16], index))
		entries.append(place(len(chosen) - 1) | PAL_COMPOSED << 10)
		placed.update({c: len(chosen) - 1 for c in [(y, x), *more]})


# The picture behind a stage, or None. Maps repeat the picture so that every scroll position works:
# - pictures whose width divides 256 fill a map of 32x32, which wraps by itself;
# - others need 256 pixels plus their width: a map of 64x32;
# - the two skies are 320 wide. Their second map starts 256 pixels further on. A line whose offset is 256 or more takes the
#   second map (HDMA to $2107+1 with the scroll table), so nothing is uploaded while the sky moves.
@lru_cache(None)
def picture(stage):
	if R.plain(stage) or stage.id == 87:
		return None
	a = image(stage.background + '.pbm', False)
	h, w = a.shape
	index = numbered(colours(a))
	tiles, words, chars = {}, np.zeros((h // 8, w // 8), int), []
	pixels = indexed(a, index)
	for y in range(h // 8):
		for x in range(w // 8):
			t, flip = smallest_flip(pixels[y * 8:y * 8 + 8, x * 8:x * 8 + 8])
			n = tiles.setdefault(t.tobytes(), len(tiles))
			if n == len(chars):
				chars.append(t)
			words[y, x] = n | flip | PAL_PICTURE << 10
	wide = 256 % w != 0
	sky = w == 320
	cols = np.arange(64 if wide else 32)
	rows = np.arange(32) % (h // 8)
	maps = [words[np.ix_(rows, (cols + start) % (w // 8))] for start in ((0, 32) if sky else (0,))]
	base = CHR_FAR if len(chars) > 192 else CHR_NEAR
	return Picture(b''.join(tile_bytes(t) for t in chars), maps, palette_of(index), wide, base, (w, h))


# A map of 32x32 or 64x32 in the order of video memory: the left screen first, then the right one.
def map_bytes(m):
	return b''.join(struct.pack('<1024H', *m[:, x:x + 32].flatten().tolist()) for x in range(0, m.shape[1], 32))


# The colours of all eight background palettes of a stage.
def background_palettes(stage):
	pal = dict(convert(stage).palettes)
	p = picture(stage)
	if p:
		pal[PAL_PICTURE] = p.palette
	return pal


if __name__ == '__main__':
	total = 0
	for s in S.stages():
		l, p = convert(s), picture(s)
		total += len(l.chr) + (len(p.chr) if p else 0)
		print(s.id, s.file, 'blocks', len(l.blocks), 'palettes', sorted(background_palettes(s)), 'picture tiles', len(p.chr) // 32 if p else 0, '%04X' % p.base if p else '', 'placed', len(l.placed))
	print('bytes', total)
