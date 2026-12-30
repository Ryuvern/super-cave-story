# Cave Story for the SNES, by Ryuvern, 2027. Licence: GPLv3, see LICENCES.md
"""What an eye in front of a television sees of a pattern of lines or of chequered points. gradient.py mixes its colours by this.

What it takes for granted, and from where:
  - Light, not numbers. A television makes light with the power GAMMA of the number, and the eye averages light: near black two steps mixed half and half are brighter than
    the number between them. How much brighter depends on the screen: a monitor or a video by sRGB is almost straight near black, where the power is flat. Tables made for one of
    the two show slow bars on the other. So both CURVES count, one as much as the other.
  - How large a difference is: CIELAB, a television's white as white, with FLOOR as the light that the room and the screen themselves lay over the black. A strong colour hides
    a difference of colour (CIE94). So a pattern has three signals: brightness, red against green, blue against yellow.
  - How fine it sees: brightness by Barten's formula (2003) for a dim picture of 20 degrees, colour by Mullen's measurements (1985): from about 11 changes a degree on no colour
    is seen, while brightness goes on to about 50. Below its best frequency an eye is less sensitive to a slow change, but what it sees there are bands, and it moves: so the
    curve stays at its height there, and SLOW higher: a pattern that is right in the mean of three lines but not of thirty makes bars. Slanted patterns are seen worse than upright ones: that is why chequered points are finer than lines.
  - The distance: 1.5, 2.5 and 4 times the height of the picture, one as important as the other.
Everything is in steps of CIELAB: 1 is about what is just seen beside each other. It is a model; eyes at a real screen come first."""
from functools import lru_cache

import numpy as np

GAMMA, FLOOR = 2.2, 0.01
CURVES = 'power', 'srgb'
SLOW, BARS = 0.5, 0.7			# so much more an error counts that is slower than about BARS changes a degree
DISTANCES = 1.5, 2.5, 4.0		# in heights of the picture
LINES = 240						# of the whole height of a television's picture
WIDE = 8 / 7					# a point's width in lines
BRIGHTNESS = 20.0				# candelas for each square metre: a dim picture
XYZ = np.array([[.4124, .3576, .1805], [.2126, .7152, .0722], [.0193, .1192, .9505]])		# light of red, green, blue -> X, Y, Z
XYZ /= XYZ.sum(1, keepdims=True)				# ... of its white
COLOUR = 0.8, 1.2				# what a difference of colour counts beside one of brightness: in the dark, where an eye sees few colours, and in the light. With less, bright skies get
DARK, BRIGHT = 20, 30			# ... slow stripes of green and violet, which are seen in a still; with more, dark rooms get coarser in brightness. These are CIELAB's L
REACH = 40						# half width of the kernels, in lines
FINE_LIGHT, FINE_KERNEL = 1 << 8, 1 << 10		# contrasts and kernels are whole numbers: every computer finds the same tables


def light(number, curve='power'):
	"""0..1 of a colour's number, 0..31 with a fraction."""
	x = np.asarray(number, float) / 31
	return x ** GAMMA if curve == 'power' else np.where(x <= .04045, x / 12.92, ((x + .055) / 1.055) ** 2.4)


def fineness(f):
	"""How much of each of the three signals is seen at f changes a degree, 1 = at its best."""
	f = np.maximum(np.asarray(f, float), 1e-3)
	bright = 5200 * np.exp(-.0016 * f ** 2 * (1 + 100 / BRIGHTNESS) ** .08) / np.sqrt((1 + 144 / 400 + .64 * f ** 2) * (63 / BRIGHTNESS ** .83 + 1 / (1 - np.exp(-.02 * f ** 2))))
	return np.stack([bright / 609.7, np.exp(-.45 * f), np.exp(-.45 * f)], -1)


def _flat_below(f, slow):
	"""`fineness`, but as high as its best for all that is slower than that, and what is very slow a little higher."""
	grid = np.linspace(.05, 60, 1200)
	best = grid[fineness(grid).argmax(0)]
	return np.stack([fineness(np.maximum(f, best[c]))[..., c] for c in range(3)], -1) * np.sqrt(1 + slow * np.exp(-(f / BARS) ** 2))[..., None]


def _power(across, down, distance, slow):
	"""Squared fineness for a wave of `across` and `down` changes a line's height."""
	degree = 1 / np.degrees(1 / (distance * LINES))			# lines in a degree
	slant = np.cos(4 * np.arctan2(down, across))
	return _flat_below(np.hypot(across, down) * degree / (.15 * slant + .85), slow) ** 2


@lru_cache(None)
def kernels(slow=SLOW):
	"""(lines, chequer): the weight that two errors so many lines apart have together, [lag, signal], whole numbers. lines: the same colour on the whole line. chequer: a colour
	that changes its sign from point to point and from line to line; the lines' own sign is in it."""
	f = (np.arange(4000) + .5) / 4000 - .5
	lag = np.arange(REACH + 1)
	fade = np.cos(np.pi / 2 * lag / (REACH + 1)) ** 2
	wave = np.cos(2 * np.pi * lag[:, None] * f) / len(f) * fade[:, None]
	out = [np.mean([wave @ _power(across, f, d, slow) for d in DISTANCES], 0) for across in (0., .5 / WIDE)]
	unit = FINE_KERNEL / out[0][0].max()
	return *(np.floor(k * unit + .5).astype(np.int64) for k in out), unit


def signals(want, hue=1, curve='power'):
	"""[lines, 3 numbers] of the wanted colour -> [lines, signal, red green blue]: what a unit of light more in each colour does to the three signals there. hue: a further weight
	for the two signals of colour."""
	at = light(want, curve) @ XYZ.T + FLOOR
	root = np.cbrt(at)
	rise = XYZ[None] / (3 * root ** 2)[..., None]
	a, b = 500 * (root[:, 0] - root[:, 1]), 200 * (root[:, 1] - root[:, 2])
	counts = np.interp(116 * root[:, 1] - 16, (DARK, BRIGHT), COLOUR) * hue
	strong = ((1 + .015 * np.hypot(a, b)) / counts)[:, None]
	return np.stack([116 * rise[:, 1], 500 * (rise[:, 0] - rise[:, 1]) / strong, 200 * (rise[:, 1] - rise[:, 2]) / strong], 1)


def weights(want, hue=1):
	"""For each curve one after the other: ([lines, signal, colour, step] what each of the 32 steps gives to the signals, [lines, signal] what the wanted colour gives)."""
	parts = [(signals(want, hue, c) / np.sqrt(len(CURVES)), c) for c in CURVES]
	return (np.concatenate([np.einsum('ysc,v->yscv', turn, light(np.arange(32), c)) for turn, c in parts], 1),
		np.concatenate([np.einsum('ysc,yc->ys', turn, light(want, c)) for turn, c in parts], 1))


@lru_cache(4)
def matrices(rows, slow=SLOW):
	"""The kernels as matrices of the lines, [signal, rows, rows] twice."""
	far = np.abs(np.arange(rows)[:, None] - np.arange(rows))
	near, far = far <= REACH, np.minimum(far, REACH)
	return [np.where(near[None], k.T[:, far], 0).astype(float) for k in kernels(slow)[:2]]


def seen(first, second, want):
	"""How well the pattern is seen, in steps of CIELAB, [brightness, red-green, blue-yellow, together], the mean of both curves. first, second: the colours of the two halves
	of the chequered points on each line, [lines, 3] whole steps (equal where a line has one colour); want: the colour that it should be."""
	rows, (value, aim) = len(want), weights(want)
	at = np.arange(rows)
	a, b = (sum(value[at, :, c, np.asarray(v)[:, c]] for c in range(3)) for v in (first, second))
	sign = 1 - 2 * (at % 2)
	mean, half = ((a + b) / 2 - aim).T, (a - b).T / 2 * sign
	lines, chequer = matrices(rows)
	each = [sum(mean[s] @ lines[s % 3] @ mean[s] + half[s] @ chequer[s % 3] @ half[s] for s in range(k, len(mean), 3)) / kernels()[2] / rows for k in range(3)]
	return np.sqrt(np.maximum([*each, sum(each)], 0))
