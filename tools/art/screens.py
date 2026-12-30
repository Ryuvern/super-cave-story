# Cave Story for the SNES, by Ryuvern, 2027. Licence: GPLv3, see LICENCES.md
#
# Everything that is neither level nor moving object: faces, items, weapon icons, the text box and the status line,
# the title, the pictures of the credits, and the bosses that are drawn on background layer 2.
from collections import namedtuple
from functools import lru_cache

import numpy as np

import cut
import fit
import level
from common import CLEAR, colours, image, rgb, sprite_table, tile_bytes
from stages import stages

FACE = 48

# A picture with a palette of its own: indices, and the colours 0-15.
Card = namedtuple('Card', 'name pixels palette merged')


# ---------------------------------------------------------------- pictures with a palette of their own (sprite palette 7)

# Reduce a picture to 15 colours by replacing the colour whose loss changes least. Returns the picture and what was replaced.
def fifteen(a):
	merged = []
	a = a.copy()
	while len(colours(a)) > 15:
		values, count = np.unique(a[a != CLEAR], return_counts=True)
		c = rgb(values).astype(int)
		best = min((int(((c[i] - c[j]) ** 2).sum()) * int(count[i]), i, j) for i in range(len(c)) for j in range(len(c)) if i != j)
		_, i, j = best
		a[a == values[i]] = values[j]
		merged.append((int(values[i]), int(values[j]), int(count[i])))
	return a, merged


def card(name, a, index=None):
	a, merged = fifteen(a)
	index = index or level.numbered(colours(a))
	return Card(name, level.indexed(a, index), level.palette_of(index), merged)


# The faces of the text box, 48x48: nine sprites of 16x16. Face 0 is empty.
@lru_cache(None)
def faces():
	src = image('Face.pbm')
	return [card('face %d' % n, src[n // 6 * FACE:n // 6 * FACE + FACE, n % 6 * FACE:n % 6 * FACE + FACE]) for n in range(src.shape[0] // FACE * 6)]


# Items (32x16) and weapon icons (16x16): each sheet has at most 15 colours, so each has one palette.
@lru_cache(None)
def items():
	src = image('ItemImage.pbm')
	index = level.numbered(colours(src))
	return [card('item %d' % n, src[n // 8 * 16:n // 8 * 16 + 16, n % 8 * 32:n % 8 * 32 + 32], index) for n in range(src.shape[0] // 16 * 8)]


@lru_cache(None)
def icons():
	src = image('ArmsImage.pbm')
	index = level.numbered(colours(src))
	return [card('weapon %d' % n, src[:, n * 16:n * 16 + 16], index) for n in range(src.shape[1] // 16)]


@lru_cache(None)
def places():
	src = image('StageImage.pbm')
	index = level.numbered(colours(src))
	return [card('place %d' % n, src[:16, n * 32:n * 32 + 32], index) for n in range(src.shape[1] // 32)]


# The figures of the credits, 24x24, each with its own palette.
@lru_cache(None)
def casts():
	s = next(s for s in sprite_table() if s.name == 'SPR_CASTS')
	return [card('cast %d' % f, cut.original(s.name, f, 0)) for f in range(s.nframes)]


# 16x16 cells of a card, as tiles in the order top left, top right, bottom left, bottom right.
def card_bytes(c):
	h, w = c.pixels.shape
	p = np.zeros(((h + 15) // 16 * 16, (w + 15) // 16 * 16), np.uint8)
	p[:h, :w] = c.pixels
	return b''.join(tile_bytes(p[y + dy:y + dy + 8, x + dx:x + dx + 8]) for y in range(0, p.shape[0], 16) for x in range(0, p.shape[1], 16)
		for dy in (0, 8) for dx in (0, 8))


# ---------------------------------------------------------------- layer 3: 3 colours besides transparent in an 8x8 tile

# Sprites of NXEngine's table that go on layer 3, with the place of their corner in the tile grid. The text box and the
# question stand 4 lines lower than a multiple of 8: then no tile of the box has more than three colours, and only three
# tiles of the question have three dots of a fourth.
PLAY = [('HEALTHBAR', 0, 1), ('HEALTHFILL', 0, 2), ('XPBAR', 0, 1), ('XPLEVELICON', 0, 0), ('AIR', 0, 0), ('BOSSHPICON', 0, 0), ('WHITENUMBERS', 0, 0),
	('NAAMMO', 0, 0), ('NIKU_CLOCK', 0, 0), ('NIKU_PUNC', 0, 0)]
TALK = [('TEXTBOX', 0, 4), ('YESNO', 0, 4), ('YESNOHAND', 0, 0), ('TEXTBULLET', 0, 0)]
MENU = [('TEXT_ARMS', 0, 0), ('TEXT_ITEMS', 0, 0), ('TEXT_WARP', 0, 0), ('SELECTOR_ITEMS', 0, 0), ('SELECTOR_ARMS', 0, 0), ('SAVESELECTOR_SIDES', 0, 0),
	('SAVESELECTOR_MIDDLE', 0, 0), ('SS_HEALTH_ICON', 0, 0), ('WHITENUMBERS', 0, 0), ('NAAMMO', 0, 0), ('XPLEVELICON', 0, 0), ('TEXTBOX', 0, 4)]
FILM = [('TITLE', 0, 0), ('PIXEL_FOREVER', 0, 0), ('MENU', 0, 0), ('FADE_DIAMOND', 0, 0), ('FADE_CIRCLE', 0, 0)]
SETS = {'play': PLAY, 'talk': TALK, 'menu': MENU, 'film': FILM}
WHITE, BOX = 0x7FFF, 0x2083
LETTERS = {'talk': frozenset({WHITE, BOX}), 'menu': frozenset({WHITE, BOX})}		# palettes that text needs too

Sheet = namedtuple('Sheet', 'chr palettes maps changed')		# maps: (sprite, frame, direction) -> array of map words


# The colours of a tile that stay: the three most frequent. Others become the nearest of them.
def three(t):
	values, count = np.unique(t[t != CLEAR], return_counts=True)
	if len(values) <= 3:
		return t, 0
	keep = values[np.argsort(-count, kind='stable')[:3]]
	out = t.copy()
	for v in values:
		if v not in keep:
			d = ((rgb(keep).astype(int) - rgb(v).astype(int)) ** 2).sum(-1)
			out[t == v] = keep[d.argmin()]
	return out, int((out != t).sum())


# Fewest palettes of three colours that hold all sets.
def triples(sets):
	sets = sorted((s for s in sets if not any(s < o for o in sets)), key=lambda q: (-len(q), sorted(q)))
	best = []

	def go(i, bins):
		if best and len(bins) >= len(best):
			return
		if i == len(sets):
			best[:] = [set(b) for b in bins]
			return
		for k in range(len(bins)):
			if len(bins[k] | sets[i]) <= 3:
				old = bins[k]
				bins[k] = old | sets[i]
				go(i + 1, bins)
				bins[k] = old
		bins.append(set(sets[i]))
		go(i + 1, bins)
		bins.pop()

	go(0, [])
	return [sorted(b) for b in best]


# One set of layer 3 pictures: its tiles (2 bits per pixel), palettes, and a map for every frame.
@lru_cache(None)
def sheet(name):
	parts, changed, found = [], 0, set()
	table = {s.name: s for s in sprite_table()}
	for sprite, ox, oy in SETS[name]:
		s = table['SPR_' + sprite]
		for f in range(s.nframes):
			for d in range(s.ndirs):
				a = cut.original(s.name, f, d)
				p = np.full(((a.shape[0] + oy + 7) // 8 * 8, (a.shape[1] + ox + 7) // 8 * 8), CLEAR, np.uint16)
				p[oy:oy + a.shape[0], ox:ox + a.shape[1]] = a
				for y in range(0, p.shape[0], 8):
					for x in range(0, p.shape[1], 8):
						t, n = three(p[y:y + 8, x:x + 8])
						p[y:y + 8, x:x + 8] = t
						changed += n
						found.add(colours(t))
				parts.append(((sprite, f, d), p))
	palettes = triples({f for f in found if f} | ({LETTERS[name]} if name in LETTERS else set()))
	chars, number, maps = [bytes(16)], {bytes(16): (0, 0)}, {}
	for key, p in parts:
		m = np.zeros((p.shape[0] // 8, p.shape[1] // 8), int)
		for y in range(m.shape[0]):
			for x in range(m.shape[1]):
				t = p[y * 8:y * 8 + 8, x * 8:x * 8 + 8]
				c = colours(t)
				if not c:
					continue
				pal = next(i for i, q in enumerate(palettes) if c <= set(q))
				i, flip = level.smallest_flip(level.indexed(t, {v: k + 1 for k, v in enumerate(palettes[pal])}))
				b = tile_bytes(i, 2)
				if b not in number:
					number[b] = len(chars), 0
					chars.append(b)
				m[y, x] = number[b][0] | flip | pal << 10
		maps[key] = m
	return Sheet(b''.join(chars), palettes, maps, changed)


# ---------------------------------------------------------------- the ending: pictures of a whole layer, 15 colours

# The 17 pictures that slide in beside the credits (160x240), and the film of the falling island: its scenery (two frames),
# the trees in front of it. The island itself is a sprite.
ENDING = ['endpic/credit%02d' % n for n in (*range(1, 13), 14, 15, 16, 17, 18)] + ['SPR_ISLAND_SCENE 0', 'SPR_ISLAND_SCENE 1', 'SPR_ISLAND_TREES 0']


# The original of one of them. In the credits' pictures black is a colour, not transparent.
def ending_original(name):
	if name.startswith('endpic'):
		return image(name, False)
	sprite, frame = name.split()
	return cut.original(sprite, int(frame), 0)


# (tiles, map words with palette 0, palette)
@lru_cache(None)
def ending(name):
	a = _padded(ending_original(name)).astype(np.uint16)
	index = level.numbered(colours(a))
	pixels = level.indexed(a, index)
	tiles, chars, m = {}, [], np.zeros((a.shape[0] // 8, a.shape[1] // 8), int)
	for y in range(m.shape[0]):
		for x in range(m.shape[1]):
			t, flip = level.smallest_flip(pixels[y * 8:y * 8 + 8, x * 8:x * 8 + 8])
			n = tiles.setdefault(t.tobytes(), len(chars))
			if n == len(chars):
				chars.append(t)
			m[y, x] = n | flip
	return b''.join(tile_bytes(t) for t in chars), m, level.palette_of(index)


# ---------------------------------------------------------------- bosses on layer 2

LayerBoss = namedtuple('LayerBoss', 'chr maps palettes flash')		# maps: (sprite, frame, direction) -> map words


# A picture made up to whole tiles.
def _padded(a):
	out = np.full(((a.shape[0] + 7) // 8 * 8, (a.shape[1] + 7) // 8 * 8), CLEAR, np.uint32)
	out[:a.shape[0], :a.shape[1]] = a
	return out


# The first background palette for a stage's bosses: behind those of the blocks that have the picture drawn in.
@lru_cache(None)
def boss_palette(stage_id):
	return max([level.PAL_COMPOSED - 1, *level.convert(stages()[stage_id]).palettes]) + 1


# The sprites that a stage draws on layer 2: 8x8 tiles, one palette (boss_palette), and the palette of the flash.
@lru_cache(None)
def layer_boss(stage_id):
	if stage_id == MACHINE:
		return sleeping_machine()
	names = sorted(fit.ON_LAYER_2[stage_id])
	table = {s.name: s for s in sprite_table()}
	tiles, chars, maps = {}, [], {}
	frames, codes = {}, set()
	for name in names:
		for key, f in cut.cut_sprite(table[name].id).items():
			a = np.full((f.h + 32, f.w + 32), CLEAR, np.uint32)
			for q in reversed(f.pieces):
				c = cut.flipped(cut.CELLS[q.cell], q.flip)
				spot = a[q.y:q.y + q.size, q.x:q.x + q.size]
				spot[c != CLEAR] = c[c != CLEAR]
			a = a[:(f.h + 7) // 8 * 8, :(f.w + 7) // 8 * 8]
			frames[(name,) + key] = a, f.tint
			codes |= set(np.unique(a).tolist()) - {CLEAR}
	groups = [codes]
	palettes, flash = [], []
	for g in groups:
		order = sorted(g)
		if len(order) > 15:
			raise ValueError('boss of stage %d: %d colours' % (stage_id, len(order)))
		palettes.append([0] + [int(cut.shown(np.array([c]))[0]) for c in order] + [0] * (15 - len(order)))
		flash.append([0] + [int(cut.shown(np.array([c]), 1)[0]) for c in order] + [0] * (15 - len(order)))
	for key, (a, tint) in frames.items():
		g = next(i for i, g in enumerate(groups) if set(np.unique(a).tolist()) - {CLEAR} <= g)
		index = {c: i + 1 for i, c in enumerate(sorted(groups[g]))}
		m = np.zeros((a.shape[0] // 8, a.shape[1] // 8), int)
		for y in range(m.shape[0]):
			for x in range(m.shape[1]):
				t = np.vectorize(lambda v: index.get(v, 0), otypes=[np.uint8])(a[y * 8:y * 8 + 8, x * 8:x * 8 + 8])
				t, flip = level.smallest_flip(t)
				if t.tobytes() not in tiles:
					tiles[t.tobytes()] = len(chars)
					chars.append(t)
				m[y, x] = tiles[t.tobytes()] | flip | (boss_palette(stage_id) + g) << 10 | (0 if 'CLOUD' in key[0] else level.FRONT)
		maps[key] = m, tint
	return LayerBoss(b''.join(tile_bytes(t) for t in chars), maps, palettes, flash)


# ---------------------------------------------------------------- Monster X

MACHINE = 39				# the stage of Monster X
DOORS_OPEN = 32				# pixels that each door moves
HURT_AT = 20, 32			# openings at which the inside can be hit, so that it flashes
# Its parts while it sleeps: sprite, frame, direction, left and top edge from its middle in pixels, the last one in front.
# Read in the original's boss 3 (places at the start, view sizes).
MACHINE_PARTS = [('SPR_X_BODY', 1, 0, -10, 12), ('SPR_X_BODY', 1, 1, -62, 12), ('SPR_X_BODY', 0, 0, -10, -44), ('SPR_X_BODY', 0, 1, -62, -44),
	('SPR_X_TREAD_LOWER', 0, 0, 28, 32), ('SPR_X_TREAD_LOWER', 0, 0, -100, 32), ('SPR_X_TREAD_UPPER', 0, 0, 28, -64), ('SPR_X_TREAD_UPPER', 0, 0, -100, -64),
	('SPR_X_INTERNALS', 2, 0, -52, -24), ('SPR_X_DOOR', 0, 0, 0, -24), ('SPR_X_DOOR', 0, 1, -48, -24)]

Doors = namedtuple('Doors', 'chr numbers words palette')	# numbers, words: (opening, hurt) -> tile numbers, map words without them


# Parts drawn over each other into a picture whose top left corner is at (left, top). Returns it and where a door is.
def _assembled(parts, left, top, w, h):
	out, doors = np.full((h, w), CLEAR, np.uint32), np.zeros((h, w), bool)
	for name, f, d, x, y in parts:
		a = cut.original(name, f, d)
		spot = np.s_[y - top:y - top + a.shape[0], x - left:x - left + a.shape[1]]
		out[spot][a != CLEAR] = a[a != CLEAR]
		doors[spot][a != CLEAR] = name == 'SPR_X_DOOR'
	return out, doors


def eighths(a):
	return {(y, x): a[y * 8:y * 8 + 8, x * 8:x * 8 + 8] for y in range(a.shape[0] // 8) for x in range(a.shape[1] // 8)}


# The inside with the doors in front of it at every opening. The doors slide a pixel at a time and layer 2 is one map, so each
# opening is a picture of its own; the game sends the tiles that are new. Tiles without a door are behind the targets.
@lru_cache(None)
def machine_doors():
	pictures = {}
	for k in range(DOORS_OPEN + 1):
		for hurt in (0, 1) if k in HURT_AT else (0,):
			pictures[(k, hurt)] = _assembled([('SPR_X_INTERNALS', hurt, 0, -52, -24), ('SPR_X_DOOR', 0, 0, k, -24), ('SPR_X_DOOR', 0, 1, -48 - k, -24)], -80, -24, 160, 48)
	colours = sorted(set().union(*(np.unique(a).tolist() for a, _ in pictures.values())) - {CLEAR})
	if len(colours) > 15:
		raise ValueError('the doors of Monster X: %d colours' % len(colours))
	index = np.zeros(CLEAR + 1, np.uint8)
	index[colours] = range(1, len(colours) + 1)
	tiles, numbers, words = {}, {}, {}
	for key, (a, doors) in pictures.items():
		numbers[key], words[key] = np.zeros((6, 20), int), np.zeros((6, 20), int)
		for at, q in eighths(a).items():
			t, flip = level.smallest_flip(index[q])
			numbers[key][at] = tiles.setdefault(t.tobytes(), (len(tiles), t))[0]
			words[key][at] = flip | boss_palette(MACHINE) << 10 | (level.FRONT if eighths(doors)[at].any() else 0)
	return Doors(b''.join(tile_bytes(t) for _, t in tiles.values()), numbers, words, [0] + colours + [0] * (15 - len(colours)))


# The still picture of the machine asleep. (The cat that falls out of the wreck is a sprite: src/engine/objects/159_x_defeated.inc.)
def sleeping_machine():
	import palettes as P
	pictures = {('SPR_X_INTERNALS', 2, 0): _assembled(MACHINE_PARTS, -100, -64, 200, 128)[0]}
	units = {(key,) + at: frozenset(np.unique(q).tolist()) - {CLEAR} for key, a in pictures.items() for at, q in eighths(a).items()}
	over, bins = P.pack([(k, c, None) for k, c in units.items()], [frozenset()] * 3)
	if over:
		raise ValueError('Monster X asleep needs more than three palettes')
	tiles, maps = {}, {key: (np.zeros((a.shape[0] // 8, a.shape[1] // 8), int), 0) for key, a in pictures.items()}
	palettes = []
	for g, group in enumerate(filter(None, bins)):
		colours = sorted(set().union(*(c for _, c, _ in group)))
		palettes.append([0] + colours + [0] * (15 - len(colours)))
		for (key, y, x), _, _ in group:
			q = eighths(pictures[key])[(y, x)]
			t, flip = level.smallest_flip(np.array([[0 if c == CLEAR else colours.index(c) + 1 for c in row] for row in q.tolist()], np.uint8))
			maps[key][0][y, x] = tiles.setdefault(t.tobytes(), (len(tiles), t))[0] | flip | (boss_palette(MACHINE) + 1 + g) << 10 | level.FRONT
	return LayerBoss(b''.join(tile_bytes(t) for _, t in tiles.values()), maps, [machine_doors().palette] + palettes, [machine_doors().palette] + palettes)


if __name__ == '__main__':
	print('faces', len(faces()), 'changed', [(c.name, c.merged) for c in faces() if c.merged])
	print('items', len(items()), 'icons', len(icons()), 'places', len(places()), 'casts', len(casts()), [c.name for c in casts() if c.merged])
	for n in SETS:
		s = sheet(n)
		print(n, 'tiles', len(s.chr) // 16, 'palettes', len(s.palettes), 'pixels changed', s.changed)
	d = machine_doors()
	print('doors of Monster X: tiles', len(d.chr) // 32, 'new in one step at most', max(len(set(d.numbers[(k + 1, 0)].flat) - set(d.numbers[(k, 0)].flat)) for k in range(DOORS_OPEN)))
	for i in fit.ON_LAYER_2:
		b = layer_boss(i)
		print('boss', i, 'tiles', len(b.chr) // 32, 'palettes', len(b.palettes), 'flash differs', b.palettes != b.flash)
