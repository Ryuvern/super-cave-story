# Cave Story for the SNES, by Ryuvern, 2027. Licence: GPLv3, see LICENCES.md
"""The picture on layer 2 behind the level as the cartridge holds it: which of its colours the gradient sets, with a second colour
number for as many of them as there is room for, and the glow around the moon.

A shade that has two numbers lies in video memory as a chequered pattern of single points. With the gradient off both have the
original's colour, so the picture is the original's.
"""
from collections import Counter
from dataclasses import dataclass, field
from functools import lru_cache

import numpy as np

import art as A
import original as O

FIRST = A.PAL_PICTURE * 16
MOST_TURNS = 12				# colours that take turns in a gradient (gradient.py)
RARE = 0.02					# a colour on fewer points of a picture than this gets no second number
# First column of the part of a sky that stands still, so that the moon is on the screen: as src/backgrounds does it
STILL = {'bkmoon': 64, 'bkfog': 16}
STILL_ROWS = 88				# height of that part


@dataclass
class Painted:
	"""numbers: colour numbers of the whole palette memory, [height, width], or None = layer 2 holds none of the original's pictures.
	kind: how the gradient's colours lie on the screen (gradient.py:SHIFTS). turns: (number, original colour) that take turns.
	others: the picture's other colours. first, bytes: colours that every look loads. fixed: other palettes that never change."""
	numbers: object
	kind: str
	turns: tuple
	others: tuple = ()
	first: int = FIRST
	bytes: int = 32
	fixed: dict = field(default_factory=dict)
	colours: object = None			# function(gradient on, glow on) -> the words that a look loads
	plain: object = None			# the first rows once more, for the gradient without the glow, or None = `numbers` serves


def chequer(h, w):
	y, x = np.mgrid[0:h, 0:w]
	return (x + y) % 2 == 1


def palette(room, second):
	"""The picture's palette with the second numbers: {second number: first number}."""
	out = room.palettes[A.PAL_PICTURE].astype(int).tolist()
	out[0] = 0
	for new, old in second.items():
		out[new] = out[old]
	return out


def order(count, doubled):
	"""The turns: (colour, 0 or 1 for its second number), the two of a colour half a round apart."""
	n = count + doubled
	out = [None] * n
	for k in range(doubled):
		a = out.index(None)
		out[a] = (k, 0)
		b = min((s for s in range(n) if out[s] is None), key=lambda s: abs((s - a) % n - n / 2))
		out[b] = (k, 1)
	for k in range(doubled, count):
		out[out.index(None)] = (k, 0)
	return out


@lru_cache(None)
def of(room, p):
	if p.surface:
		return Painted(None, 'line', ((0, 0),))
	if p.lamps or p.darkness:
		return Painted(None, 'line', ((0, room.backdrop),))
	if room.picture is None and p.gradient | bool(p.water):		# a plain backdrop: two colours, chequered
		pair = np.where(chequer(8, 8), FIRST + 2, FIRST + 1)
		return Painted(pair, 'chequered', ((FIRST + 1, room.backdrop), (FIRST + 2, room.backdrop)),
			colours=lambda gradient, glow: [0, room.backdrop, room.backdrop] + [0] * 13)
	if room.picture is None or not (room.opens() or room.opened_by_script()):		# nothing behind the level can be seen
		return Painted(None, 'picture', ())
	if p.moon:
		return moon(room, p)
	if not p.gradient:
		return Painted(room.picture.astype(int) + FIRST, 'picture', (), colours=lambda gradient, glow: palette(room, {}))
	colours = room.picture_colours[:p.count]
	free = [n for n in range(1, 16) if n not in room.picture]
	share = np.bincount(room.picture.ravel(), minlength=16) / room.picture.size
	doubled = min(len(free), MOST_TURNS - len(colours), sum(share[n] >= RARE for _, n in colours))
	pairs = {free[k]: colours[k][1] for k in range(doubled)}
	numbers, odd = room.picture.astype(int), chequer(*room.picture.shape)
	for new, old in pairs.items():
		numbers[(room.picture == old) & odd] = new
	second = {old: new for new, old in pairs.items()}
	turns = tuple((FIRST + (second[colours[k][1]] if again else colours[k][1]), colours[k][0]) for k, again in order(len(colours), doubled))
	return Painted(numbers + FIRST, 'chequered' if len(colours) == 1 else 'picture', turns, tuple(w for w, _ in room.picture_colours[p.count:]),
		colours=lambda gradient, glow: palette(room, pairs))


# ---------------------------------------------------------------- the glow around the moon, and around the evening sun

# The part of the sky with the moon, or the sun, stands still, so the glow is a matter of tiles and colours. Palettes 5 to 7 are free in these rooms, but for the
# Doctor's (65), whose cages and flowers are blocks of the level with palette 5: there palette 6 holds the sky, and 7 all of the glow.
# Palette 5 holds the whole sky: the two colours of the gradient, stars, the clouds' edge. A tile in the glow has 15 colours of its
# palette for the shades it needs. Each of them stands for "so much glow above such a sky", and has another value for each state of the
# two switches: sky and glow, sky alone, glow alone, nothing. So one picture serves all, and a switch only loads other colours.
SKY_PALETTE = 5				# ... and what else is said of 5: the first of the free ones (sky_palette)
INNER = 1.4					# tiles with less glow than this everywhere use palette 5
SPLIT = 40					# the others palette 6 above this row and 7 below
NOISE, PASSES = 0.06, 12	# paint(): weight of a single point's error, rounds
YELLOW = 0x5FFF				# the colour of both in the original
SKY = 'sky'					# a point that shows the gradient's own two colours


def the_moon(room):
	"""Its middle and its radius: the disc of its own yellow in the still part."""
	ys, xs = np.nonzero(room.palettes[A.PAL_PICTURE][room.picture[:STILL_ROWS]] == YELLOW)
	return (xs.min() + xs.max()) / 2, (ys.min() + ys.max()) / 2, (xs.max() - xs.min() + 1) / 2


def sky_palette(room):
	"""The palette that holds the whole sky. Those behind it are the glow's"""
	used = [n for n in range(SKY_PALETTE, 8) if room.palettes[n].any()]
	if used and used != [SKY_PALETTE]:
		raise SystemExit(f'{room.stage.file}: the level has background palettes {used}, and the sky with its glow needs two of 5 to 7')
	return SKY_PALETTE + len(used)


@lru_cache(None)
def moon(room, p):
	import gradient as G
	(light, reach, power, low), pic, (behind, black) = p.moon, room.picture.astype(int), room.picture_colours[0]
	whole = sky_palette(room)
	base = G.channels_of(behind)				# the sky's own colour: the moon's is black, the sun's violet
	alone = 0 if low else 1						# the sun's sky without the glow has rows of its own (plain)
	h, w = pic.shape
	y, x = np.mgrid[0:h, 0:w]
	mx, my, edge = the_moon(room)
	if my + reach >= STILL_ROWS and not low:
		raise SystemExit(f'{room.stage.file}: the glow reaches the moving clouds')
	dark, bayer = pic == black, np.tile(BAYER, (h // 4, w // 4)) / 16 + 1 / 32
	near = G.settle(np.clip(1 - (np.hypot(x - mx, y - my) - edge) / (reach - edge), 0, 1) ** power * (np.clip((STILL_ROWS - 1 - y) / low, 0, 1) if low else 1)) / G.FINE
	glow = near[..., None] * np.array(light, float)
	sky = np.vstack([G.exact(p, behind, G.H), np.repeat(G.exact(p, behind, G.H)[-1:], h - G.H, 0)])
	want = np.stack([alone * sky[y], np.add(base, glow), sky[y] + glow])		# gradient alone, glow alone, both
	steps = np.floor(glow + ((bayer + 0.5) % 1)[..., None]).astype(int), np.floor(sky[y] + bayer[..., None]).astype(int)
	tiles = [(ty, tx) for ty in range(0, STILL_ROWS, 8) for tx in range(0, w, 8)
		if (dark & steps[0].any(-1))[ty:ty + 8, tx:tx + 8].sum() > 1]
	inside = lambda t: (slice(t[0], t[0] + 8), slice(t[1], t[1] + 8))

	def use_of(t):
		if near[inside(t)][dark[inside(t)]].max() * max(light) < INNER:
			return whole
		return whole + 1 if t[0] < SPLIT and whole == SKY_PALETTE else 7
	use = {t: use_of(t) for t in tiles}

	def shade(at, pal):
		"""What a point would like: a colour of the picture, the sky itself, or (glow, sky below it)."""
		if not dark[at]:
			return ('picture', int(pic[at]))
		if pal == whole and not steps[0][at].any():
			return (SKY,)
		return tuple(steps[0][at].tolist()), tuple(steps[1][at].tolist())

	# The colours beside the sky, everywhere else: they are in palette 5
	beside = set()
	for ty in range(0, h, 8):
		for tx in range(0, w, 8):
			if (ty, tx) not in use and dark[inside((ty, tx))].any():
				beside |= {int(n) for n in np.unique(pic[inside((ty, tx))]) if n != black}
	if low:		# the sun: they are drawn once more without the glow
		beside |= {int(n) for t in tiles for n in np.unique(pic[inside(t)]) if n != black}
	points = {pal: [(i, j) for t in tiles if use[t] == pal for i in range(t[0], t[0] + 8) for j in range(t[1], t[1] + 8)] for pal in range(whole, 8)}
	shades = {}
	for pal, own in points.items():
		wished = Counter(shade(at, pal) for at in own)
		if pal == whole:
			for n in beside:
				wished.setdefault(('picture', n), 1)
		shades[pal] = fewer(wished, 14 if pal == whole else 15, alone)			# (the sky itself takes two)
	chosen = paint(want, dark, sky, points, shades, shade, base, alone)

	# Places in the palettes: colours that never change first in palette 5, the sky's two at its end, and last in palette 7
	place, fixed, load = {}, {pal: [0] * 16 for pal in points}, []
	for pal, own in shades.items():
		still, moving = [s for s in own if s[0] == 'picture'], [s for s in own if s[0] not in ('picture', SKY)]
		listed = still + [None] * (13 - len(still) - len(moving)) + moving if pal == whole else moving + [None] * (15 - len(own)) + still
		for n, s in enumerate(listed):
			if s:
				place[pal, s] = pal * 16 + n + 1
				if s[0] == 'picture':
					fixed[pal][n + 1] = int(room.palettes[A.PAL_PICTURE][s[1]])
				else:
					load.append((pal * 16 + n + 1, s))
	a, b = whole * 16 + 14, whole * 16 + 15
	first, last = min(n for n, _ in load), max(n for n, _ in load)
	fixed[whole][14:] = [behind] * 2

	def colours(gradient, light_on):
		out = {n: O.word([g * light_on + (s if gradient else b) for g, s, b in zip(*shade_, base)]) for n, shade_ in load}
		return [out.get(n, fixed[n // 16][n % 16]) for n in range(first, last + 1)]

	numbers, odd = pic + FIRST, chequer(h, w)
	still = lambda t: np.where(dark[t], np.where(odd[t], b, a), np.vectorize(lambda n: place.get((whole, ('picture', n)), 0))(pic[t]))
	for ty in range(0, h, 8):
		for tx in range(0, w, 8):
			t = inside((ty, tx))
			if (ty, tx) not in use and dark[t].any():
				numbers[t] = still(t)
	plain = numbers[:STILL_ROWS].copy() if low else None
	for t in map(inside, tiles if low else ()):
		plain[t] = still(t)
	for pal, own in points.items():
		for at in own:
			s = chosen[at] if dark[at] else ('picture', int(pic[at]))
			numbers[at] = (b if odd[at] else a) if s[0] == SKY else place[pal, s]
	others = tuple(w for w, n in room.picture_colours if n != black)
	return Painted(numbers, 'chequered', ((a, behind), (b, behind)), others, first, (last + 1 - first) * 2, fixed, colours, plain)


BAYER = np.array([[0, 8, 2, 10], [12, 4, 14, 6], [3, 11, 1, 9], [15, 7, 13, 5]])


def distance(a, b, alone=1):
	"""How different two shades of the glow are, over the three states of the switches that show them. alone: 0 when the sky without its glow has points of its own."""
	if a[0] in ('picture', SKY) or b[0] in ('picture', SKY):
		return 1e9
	glow, sky = np.subtract(a[0], b[0]), np.subtract(a[1], b[1])
	return int((glow ** 2).sum() + alone * (sky ** 2).sum() + ((glow + sky) ** 2).sum())


def fewer(wished, most, alone=1):
	"""At most so many shades: the ones that matter least go into the nearest that is left."""
	left = dict(wished)
	while len(left) > most:
		_, _, gone, to = min((min(left[a], left[b]) * distance(a, b, alone), str((a, b)), *((a, b) if left[a] <= left[b] else (b, a)))
			for a in left for b in left if str(a) < str(b))
		left[to] += left.pop(gone)
	return sorted(left, key=str)


def paint(want, dark, sky, points, shades, shade, base, alone=1):
	"""Chooses one of its palette's shades for each point so that the blurred picture is right in all three states at once."""
	import gradient as G			# (all in integers, as there)
	k = G.whole_kernel()[G.REACH - 5:G.REACH + 6]
	eye = np.outer(k, k) >> 10
	power, noise, eye3 = (eye ** 2).sum(), round(NOISE * float(eye.sum()) ** 2), eye[None, ..., None]
	want, sky = np.floor(want * 1024 + 0.5).astype(np.int64), np.floor(sky * 1024 + 0.5).astype(np.int64)
	lists = {pal: [s for s in own if s[0] != 'picture'] for pal, own in shades.items()}

	def values(pal, row):
		return np.array([[alone * sky[row], np.multiply(base, 1024), sky[row]] if s[0] == SKY else [np.multiply(s[1], alone * 1024), np.add(base, s[0]) * 1024, np.add(*s) * 1024] for s in lists[pal]], np.int64)
	table = {(pal, row): values(pal, row) for pal in points for row in {i for i, _ in points[pal]}}
	error = np.zeros((3, dark.shape[0] + 10, dark.shape[1] + 10, 3), np.int64)
	free, now = [(pal, at) for pal, own in points.items() for at in own if dark[at]], {}
	for pal, (i, j) in free:
		wish = shade((i, j), pal)
		now[i, j] = lists[pal].index(wish) if wish in lists[pal] else min(range(len(lists[pal])), key=lambda n: distance(wish, lists[pal][n], alone))
		error[:, i:i + 11, j:j + 11] += eye3 * (table[pal, i][now[i, j]] - want[:, i, j])[:, None, None]
	for _ in range(PASSES):
		changed = 0
		for pal, (i, j) in free:
			own, was, part = table[pal, i], now[i, j], error[:, i:i + 11, j:j + 11]
			step = own - own[was]
			cost = (2 * step * (part * eye3).sum((1, 2)) + step ** 2 * power
				+ noise * ((own - want[:, i, j]) ** 2 - (own[was] - want[:, i, j]) ** 2)).sum((1, 2))
			best = int(cost.argmin())
			if cost[best] < 0:
				part += eye3 * step[best][:, None, None]
				now[i, j] = best
				changed += 1
		if changed < 20:
			break
	return {at: lists[pal][now[at]] for pal, at in free}
