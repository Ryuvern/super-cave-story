# Cave Story for the SNES, by Ryuvern, 2027. Licence: GPLv3, see LICENCES.md
"""The mixture of the flight's sky (rooms 71 and 78): every second picture reads the table a line later, so two values take turns on each line.

The flight has this one, the title and the evening sky the still one of gradient.py. In a plain backdrop with one colour
for the whole line, two pictures together show steps that one picture does not have; solve() chooses the step of each line so that what the eye blurs together follows the
exact curve, and changes little from picture to picture. gradient.py calls it for the profiles in its MOVES.
"""
from functools import lru_cache

import numpy as np

import gradient as G

# solve(): what weighs how much beside a wrong shade behind the blur: a change between two pictures behind the blur, a line that differs from its neighbours
FLICKER, TEXTURE = 0.5, 0.15


@lru_cache(8)
def _blur(rows):
	"""The blur over rows as a matrix of integers; the edges go on."""
	out = np.zeros((rows, rows), np.int64)
	i = np.arange(rows)
	for d, w in zip(range(-G.REACH, G.REACH + 1), G.whole_kernel()):
		np.add.at(out, (i, np.clip(i + d, 0, rows - 1)), w)
	return out


def _shown(writes, rows, shift):
	"""Which writes a row shows. writes: for each of the colours that stand for one shade, the lines on which it is set. Returns
	all lines in order and a matrix [rows, writes]: how many of these colours have their value from that write."""
	lines = sorted(w for own in writes for w in own)
	place = {w: i for i, w in enumerate(lines)}
	out = np.zeros((rows, len(lines)), np.int64)
	for own in writes:
		last = np.searchsorted(own, np.arange(rows) + shift, side='right') - 1
		np.add.at(out, (np.arange(rows), [place[own[i]] for i in last]), 1)
	return np.array(lines), out


def solve(curve, writes, rows, shift):
	"""The steps, 0..31, that the writes give one shade. A write gets the step below or above the exact shade, never another one.
	Starts from four thresholds in turn and changes one or two writes at a time as long as that helps."""
	lines, first = _shown(writes, rows, 0)
	second = _shown(writes, rows, shift)[1]
	want, blur, both = G.settle(G._at(curve, np.arange(rows))), _blur(rows), first + second		# (both: 2 * len(writes) make one step)
	times = lambda a, b: (a.astype(float) @ b.astype(float)).astype(np.int64)		# (faster, and still exact: all sums are below 2 ** 53)
	seen, change = times(blur, both), times(blur, first - second)
	point = round(TEXTURE * 20) << 20			# (1024 squared; all weights are 20 times what they say)
	square = 20 * times(seen.T, seen) + round(FLICKER * 80) * times(change.T, change) + point * times(both.T, both)
	pull = (20 * times(seen.T, blur) + point * both.T) * 2 * len(writes)
	square_fine = square * G.FINE
	own = np.diag(square_fine)
	turn = len(lines) / max(1, lines[-1] - lines[0] + 1)			# writes per line
	near = G.settle(G._at(curve, lines + (len(writes) / turn - 1 - shift) / 2))		# the middle of the lines on which a write is seen
	low = np.minimum(near // G.FINE, 30)
	order = np.array([7, 1, 3, 5])[np.arange(len(lines)) % 4] * G.FINE // 8
	out = np.zeros((len(lines), 3), int)
	for c in range(3):
		up = (near[:, c] - low[:, c] * G.FINE + order >= G.FINE).astype(np.int64)
		slope = square_fine @ (low[:, c] + up) - pull @ want[:, c]
		for _ in range(20 * len(lines)):
			way = 1 - 2 * up
			gain = 2 * way * slope + own
			best = int(gain.argmin())
			least, moves = gain[best], (best,)
			for k in range(1, min(G.REACH, len(lines) - 1) + 1):
				pair = gain[:-k] + gain[k:] + 2 * way[:-k] * way[k:] * np.diagonal(square_fine, k)
				at = int(pair.argmin())
				if pair[at] < least:
					least, moves = pair[at], (at, at + k)
			if least >= 0:
				break
			for m in moves:
				slope += square_fine[:, m] * way[m]
				up[m] = 1 - up[m]
		out[:, c] = low[:, c] + up
	return out
