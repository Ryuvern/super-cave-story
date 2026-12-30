# Cave Story for the SNES, by Ryuvern, 2027. Licence: GPLv3, see LICENCES.md
#
# Cuts sprite frames into SNES pieces of 16x16 and 8x8 pixels.
#
# A cut is judged by three things, in this order of weight: how many 8-pixel strips the hardware must fetch per line (34 at
# most), how much video memory it takes (512 tiles), and how many of the 128 sprite entries it uses.
from collections import namedtuple
from functools import lru_cache

import numpy as np

from common import CLEAR, image, sprite_table

Piece = namedtuple('Piece', 'x y size cell flip')	# offset from the frame's top left, 8 or 16, key of the picture, 0-3
Frame = namedtuple('Frame', 'w h pieces tint')		# size of the original rectangle; 1 = drawn with the second palette

COST_STRIP = 1		# one 8-pixel strip on one line
COST_TILE = 2		# one 8x8 tile in video memory
COST_ENTRY = 6		# one entry in the sprite table

HFLIP, VFLIP = 1, 2


# (8 or 16, bytes of the picture), with its hash kept: these keys are compared millions of times.
class Key(tuple):
	def __hash__(self):
		h = self.__dict__.get('h')
		if h is None:
			h = self.__dict__['h'] = tuple.__hash__(self)
		return h


_shared = {}

CELLS = {}			# key -> array of colour codes, the smallest of its four flips

# Large sprites whose frames differ only in their colours. The second frame of each pair is drawn with the tiles of the first
# and a second palette: a flash costs 32 bytes instead of up to 6 KB. The build checks every pair. Not Ballos' eyes: each of the eight flashes by itself, so the
# plain colours and those of the flash are seen side by side, and room 87 has no palette left for the second ones.
TINTED = {
	'SPR_UD_FRONT': [(0, 1)], 'SPR_UD_BACK': [(0, 1)], 'SPR_UD_ROTATOR': [(0, 2)], 'SPR_UDMINI_PLATFORM': [(0, 1)],
	'SPR_CORE_FRONT': [(0, 1)], 'SPR_CORE_BACK': [(0, 1)],
	'SPR_X_INTERNALS': [(0, 2)], 'SPR_BALFROG': [(2, 3)],
	'SPR_BALLOS_BODY': [(0, 1), (2, 3)],
	'SPR_IRONH': [(f, ('SPR_IRONH_HURT', f)) for f in range(8)],
}
# Directions that NXEngine's table holds but the game never draws: their rectangles lie across other pictures. They get the
# pictures of the other direction.
UNUSED = {'SPR_UD_MINICORE': 1, 'SPR_CORE_FRONT': 1, 'SPR_CORE_BACK': 1, 'SPR_MINICORE': 1, 'SPR_DOCTOR_CROWNED': 0, 'SPR_HEART': 1, 'SPR_HEART3': 1, 'SPR_MISSILE3': 1,
	'SPR_MISERY_MISSILE': 1, 'SPR_X_DEFEATED': 1, 'SPR_COUNTER_BOMB_NUMBER': 1}

# Frames that NXEngine's table holds but neither NXEngine nor the original ever draws (the original's listing: types 51 and 57
# show the crow's pictures 0, 1 and 4 only). They get the pictures of another frame. The build's report lists them.
NEVER_DRAWN = {'SPR_CROW': {2: 0, 3: 1}, 'SPR_UD_MINICORE': {1: 0}}		# the small cores that hang show its dark picture only (src/engine/objects/291_ud_minicore_idle.inc)

# Who sits in the Doctor's cages (65): sprite -> its place in the cage, whose bars are blocks of the level
CAGE, CAGED_Y = ('Stage/PrtWhite.pbm', 96, 112, 48, 32), 14
BEHIND_BARS = {'SPR_MIMIGA_CAGED': 17, 'SPR_MIMIGA_CAGED_2': 33, 'SPR_CHIE_CAGED': 15, 'SPR_CHACO_CAGED': 31, 'SPR_SANTA_CAGED': 17}

# Monster X's second target: two pixels of it lie behind the right door even when that is wide open, so nobody ever sees them. In our picture the target stands in front of the open doors, so it
# goes without them. Place of the picture on the sheet: the pixels
COVERED = {'SPR_X_TARGETS': {(16, 192): ((14, 7), (14, 8)), (16, 208): ((14, 7), (14, 8))}}

SECOND = 16			# shift to the second colour of a code
HAS_SECOND = 0x80000000


# Colours of an array of codes: tint 0 the normal ones, 1 those of the flash.
def shown(codes, tint=0):
	codes = np.asarray(codes, np.uint32)
	first = (codes & 0xFFFF).astype(np.uint16)
	if not tint:
		return first
	return np.where(codes & HAS_SECOND, (codes >> SECOND & 0x7FFF).astype(np.uint16), first)


# Two pictures of the same shape -> one picture of codes.
def joined(a, b, name):
	if ((a == CLEAR) != (b == CLEAR)).any():
		raise ValueError(name + ': the two frames do not have the same outline')
	out = a.astype(np.uint32) | b.astype(np.uint32) << SECOND | HAS_SECOND
	out[a == CLEAR] = CLEAR
	return out


def flipped(a, flip):
	if flip & HFLIP:
		a = a[:, ::-1]
	if flip & VFLIP:
		a = a[::-1]
	return a


# Register a picture of one piece. Returns its key and the flip that turns the stored picture into this one.
def cell(a):
	best = min(range(4), key=lambda f: flipped(a, f).tobytes())
	stored = np.ascontiguousarray(flipped(a, best))
	key = Key((a.shape[0], stored.tobytes()))
	CELLS.setdefault(key, stored)
	return _shared.setdefault(key, key), best


# The rectangle of one frame on its sheet. Parts beyond the sheet's edge are empty.
def frame_pixels(sheet, x, y, w, h):
	src = image(sheet)
	out = np.full((h, w), CLEAR, np.uint16)
	x0, y0 = max(x, 0), max(y, 0)
	part = src[y0:max(y + h, 0), x0:max(x + w, 0)]
	if part.size:
		out[y0 - y:y0 - y + part.shape[0], x0 - x:x0 - x + part.shape[1]] = part
	return out


def _pad(a):
	h, w = a.shape
	out = np.full((h + 32, w + 32), CLEAR, np.uint32)
	out[:h, :w] = a
	return out


# Best cut with free placement: the picture is divided into bands of 16 or 8 lines, each starting at the first line that is
# not empty, and each band into pieces starting at the first column that is not empty.
def cut_free(a):
	p = _pad(a)
	full = p != CLEAR
	h, w = a.shape

	def strip8(x, y):
		return bool(full[y:y + 8, x:x + 8].any())

	def band(y, tall):
		@lru_cache(None)
		def at(x):
			cols = full[y:y + tall, x:w].any(0)
			if x >= w or not cols.any():
				return 0, ()
			x += int(np.argmax(cols))
			best = None
			parts = [(x, y + dy, 8) for dy in range(0, tall, 8) if strip8(x, y + dy)]
			c, rest = at(x + 8)
			cost = c + len(parts) * (8 * COST_STRIP + COST_TILE + COST_ENTRY)
			best = cost, tuple(parts) + rest
			if tall == 16:
				c, rest = at(x + 16)
				cost = c + 32 * COST_STRIP + 4 * COST_TILE + COST_ENTRY
				if cost < best[0]:
					best = cost, ((x, y, 16),) + rest
			return best
		return at(0)

	@lru_cache(None)
	def rows(y):
		used = full[y:h].any(1)
		if y >= h or not used.any():
			return 0, ()
		y += int(np.argmax(used))
		options = []
		for tall in (16, 8):
			c1, p1 = band(y, tall)
			c2, p2 = rows(y + tall)
			options.append((c1 + c2, p1 + p2))
		return min(options, key=lambda o: o[0])

	return rows(0), p


# A picture that is up to 8 lines higher than whole pieces: cut_free puts what is over at the bottom. At the top it may take fewer pieces, where only the
# point of a sword stands out. The small pieces hold these lines alone and lie over the large ones.
def cut_below(a):
	(cost, parts), p = cut_free(a)
	used = np.flatnonzero((a != CLEAR).any(1))
	over = len(used) and (used[-1] + 1 - used[0]) % 16
	if not 0 < over <= 8 or used[-1] + 1 - used[0] < 16:
		return (cost, parts), p
	y = int(used[0])
	top, rest = a.copy(), a.copy()
	top[y + over:] = CLEAR
	rest[:y + over] = CLEAR
	(c1, above), _ = cut_free(top)
	(c2, below), _ = cut_free(rest)
	other = c1 + c2, above + below
	return (other if other[0] < cost and all(q[1] == y for q in above) else (cost, parts)), p


# Cut on a fixed grid from the frame's corner. Costs more strips, but frames that share a part then share its tiles.
def cut_grid(a, ox=0, oy=0):
	p = np.full((a.shape[0] + 48, a.shape[1] + 48), CLEAR, np.uint32)
	p[16:16 + a.shape[0], 16:16 + a.shape[1]] = a
	cost, parts = 0, []
	for y in range(16 - oy, 16 + a.shape[0], 16):
		for x in range(16 - ox, 16 + a.shape[1], 16):
			small = [(x + dx, y + dy, 8) for dy in (0, 8) for dx in (0, 8) if (p[y + dy:y + dy + 8, x + dx:x + dx + 8] != CLEAR).any()]
			c8, c16 = len(small) * (8 * COST_STRIP + COST_TILE + COST_ENTRY), 32 * COST_STRIP + 4 * COST_TILE + COST_ENTRY
			if c16 < c8:
				small, c8 = [(x, y, 16)], c16
			cost += c8
			parts += small
	return (cost, tuple((x - 16, y - 16, s) for x, y, s in parts)), p


# Turn a list of rectangles into pieces with registered pictures.
def _pieces(parts, p, off):
	out = []
	for x, y, s in parts:
		key, flip = cell(p[y + off:y + off + s, x + off:x + off + s])
		out.append(Piece(x, y, s, key, flip))
	return out


# The four 8x8 pictures in a 16x16 one, each as the smallest of its flips.
@lru_cache(None)
def quarters(key):
	a = CELLS[key]
	return frozenset(min(np.ascontiguousarray(flipped(a[y:y + 8, x:x + 8], f)).tobytes() for f in range(4)) for y in (0, 8) for x in (0, 8))


# Pictures of both sizes needed by a set of cell keys. An 8x8 picture that is a quarter of a 16x16 one needs no tile.
def tiles_needed(keys):
	keys = set(keys)
	big = [k for k in keys if k[0] == 16]
	inside = set().union(*map(quarters, big))
	small = {k for k in keys if k[0] == 8 and k[1] not in inside}
	return len(big), len(small)


def tile_count(keys):
	b, s = tiles_needed(keys)
	return b * 4 + (s + 3) // 4 * 4


# Colours that become another one, because the palettes that every room has are full by one entry: the light of the Whimsical Star
# becomes white, at most four steps of 31.
MERGED = {'SPR_WHIMSICAL_STAR': {0x6FBC: 0x7FFF}}


# Small pieces of these begin at their first line that is not empty, so that two lines of the screen have fewer sprites. The five beds of e_Maze (74) with
# who lies in them would want 37 strips of 8 pixels on a line where the feet of the beds have not begun yet, 3 more than the console shows, and pieces of them would flicker.
SLIDES = {'SPR_BED'}


# All frames of a sprite: a dictionary (frame, direction) -> Frame. Equal and mirrored frames get mirrored pieces, so they
# cost no tiles. Free and grid cuts are all tried; another one than the free cut wins only if it saves tiles without costing over 10 % more.
@lru_cache(None)
def cut_sprite(number):
	s = sprite_table()[number]
	if s.name == 'SPR_IRONH_HURT':
		body = cut_sprite(next(t.id for t in sprite_table() if t.name == 'SPR_IRONH'))
		return {(f, d): body[(f, d)]._replace(tint=1) for f in range(s.nframes) for d in range(s.ndirs)}
	dirs = [d for d in range(s.ndirs) if d != UNUSED.get(s.name)]
	instead = NEVER_DRAWN.get(s.name, {})
	pictures = {(f, d): original(s.name, f, d).astype(np.uint32) for f in range(s.nframes) if f not in instead for d in dirs}
	for old, new in MERGED.get(s.name, {}).items():
		for a in pictures.values():
			a[a == old] = new
	second = {}
	for a, b in TINTED.get(s.name, ()):
		other, frame = b if isinstance(b, tuple) else (s.name, b)
		for d in dirs:
			pictures[(a, d)] = joined(original(s.name, a, d), original(other, frame, d), s.name)
			if other == s.name:
				second[(frame, d)] = a, d
	pairs = {}
	for a in pictures.values():
		for code in np.unique(a).tolist():
			if code & HAS_SECOND:
				pairs.setdefault(code & 0xFFFF, code)
	for name, a in pictures.items():			# frames without a partner use the same colours, so the same palette serves
		if pairs and name not in second and not (a & HAS_SECOND).any():
			pictures[name] = np.vectorize(lambda v: pairs.get(v, v), otypes=[np.uint32])(a)
	out = _cut({n: a for n, a in pictures.items() if n not in second}, s.name in SLIDES)
	for name, a in second.items():
		out[name] = out[a]._replace(tint=1)
	for f, other in instead.items():
		for d in dirs:
			out[(f, d)] = out[(other, d)]
	if s.name in UNUSED:
		for f in range(s.nframes):
			out[(f, UNUSED[s.name])] = out[(f, 1 - UNUSED[s.name])]
	return out


# The picture of a frame on the original sheet.
def original(name, frame, direction):
	s = sprite_table()[_numbers()[name]]
	v = s.frames[frame][direction]
	a = frame_pixels(s.sheet, v.x, v.y, v.w, v.h)
	if name in BEHIND_BARS:			# the bars of its cage are on layer 1 (rooms.py, IN_LEVEL), behind all sprites: it has holes where they are
		bars = frame_pixels(*CAGE)[CAGED_Y:CAGED_Y + v.h, BEHIND_BARS[name]:][:, :v.w] != CLEAR
		a[:bars.shape[0], :bars.shape[1]][bars] = CLEAR
	for x, y in COVERED.get(name, {}).get((v.x, v.y), ()):
		a[y, x] = CLEAR
	return a


@lru_cache(None)
def _numbers():
	return {s.name: s.id for s in sprite_table()}


def number_of(name):
	return _numbers()[name]


# The same small pieces, each so much lower as its first lines are empty.
def _slid(parts, a):
	p = _pad(a)
	out = []
	for q in parts:
		used = np.flatnonzero((p[q.y:q.y + q.size, q.x:q.x + q.size] != CLEAR).any(1))
		out += _pieces([(q.x, q.y + int(used[0]), q.size)], p, 0) if q.size == 8 and len(used) else [q]
	return out


def _cut(pictures, slides=False):
	unique = {}		# picture bytes -> (name of the first frame, flip)
	base = {}
	for name, a in pictures.items():
		for flip in range(4):
			k = (a.shape, np.ascontiguousarray(flipped(a, flip)).tobytes())
			if k in unique:
				base[name] = unique[k], flip
				break
		else:
			unique[(a.shape, np.ascontiguousarray(a).tobytes())] = name
			base[name] = name, 0
	results = []
	first = [n for n, (b, f) in base.items() if b == n]
	h, w = next(iter(pictures.values())).shape
	grids = [None, 'below'] + [(ox, oy) for ox in {0, -w % 16 // 2, -w % 16} for oy in {0, -h % 16 // 2, -h % 16}]
	for g in grids:
		cuts, cost = {}, 0
		for n in first:
			if g is None or g == 'below':
				(c, parts), p = (cut_below if g else cut_free)(pictures[n])
				cuts[n] = _pieces(parts, p, 0)
			else:
				(c, parts), p = cut_grid(pictures[n], *g)
				cuts[n] = _pieces(parts, p, 16)
			cost += c
		results.append((tile_count(q.cell for c in cuts.values() for q in c), cost, len(results), cuts))
	free = results[0][1]
	tiles, cost, _, cuts = min(r for r in results if r[1] <= free * 1.10)
	if slides:
		cuts = {n: _slid(parts, pictures[n]) for n, parts in cuts.items()}
	out = {}
	for name, (b, flip) in base.items():
		h, w = pictures[name].shape
		pieces = []
		for q in cuts[b]:
			x = w - q.x - q.size if flip & HFLIP else q.x
			y = h - q.y - q.size if flip & VFLIP else q.y
			pieces.append(Piece(x, y, q.size, q.cell, q.flip ^ flip))
		out[name] = Frame(w, h, pieces, 0)
	return out


# The most strips on one line of a frame.
def strips(frame):
	line = np.zeros(frame.h + 64, int)
	for q in frame.pieces:
		line[q.y + 32:q.y + 32 + q.size] += q.size // 8
	return int(line.max())


# All cells of some frames of a sprite (all frames without a list).
@lru_cache(None)
def cells_of(name, frames=None):
	return {q.cell for (f, d), v in cut_sprite(_numbers()[name]).items() if frames is None or f in frames for q in v.pieces}


# Tiles of the largest single frame: the size of the slot when the sprite is streamed.
@lru_cache(None)
def slot_of(name, frames=None):
	return max(tile_count(q.cell for q in v.pieces) for (f, d), v in cut_sprite(_numbers()[name]).items() if frames is None or f in frames)


# All cells of some sprites in some frames and one direction.
def cells_at(names, frames, direction):
	return {q.cell for n in names for f in frames for q in cut_sprite(_numbers()[n])[(f, direction)].pieces}
