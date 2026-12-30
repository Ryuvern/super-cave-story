# Cave Story for the SNES, by Ryuvern, 2027. Licence: GPLv3, see LICENCES.md
"""The arithmetic of the gradients: light at three heights -> a table with one colour per line.

Worked out on the PC. convert.py writes the finished tables to the ROM.

The console has 32 steps per channel, so an even fall of light needs a pattern that mixes two neighbouring steps. HDMA sets one
colour per line. A shade of the picture lies in video memory as two colours in a chequered pattern of single points (picture.py);
they take turns on the lines and get different steps. solve() chooses the step of each line so that an eye in front of a television (eye.py) sees as little
of the pattern as can be: it averages light, not numbers, and brightness is finer than colour, so where green goes up, red and blue go down.
Where the gradient stands on the screen and the picture has many colours, they need not take turns: a line sets the colour that needs it most (settle_lines).
"""
import itertools
import re
from dataclasses import dataclass
from functools import lru_cache
from pathlib import Path

import numpy as np

import eye as E
import original as O
import picture as Q

H, W = 224, 256
ONE = 64			# factor 1.0
LEAD = 16			# lines in the table above the first one: they set up the colours at the top of the screen
QUAKE = 8			# pixels that the camera may pass its highest place: the original's quake moves it by up to 5. The
				# table goes on that far with its last light, or HDMA would read lines that were never loaded
MOST_TURNS = 12		# colours that take turns: each costs the vertical blank 32 clocks, and COLOUR_COST keeps time for 12
SWAP = int(re.search(r'^SWAP\s*=\s*(\d+)', (Path(__file__).resolve().parents[2] / 'src/colour/colour.inc').read_text(), re.M)[1])
# With SWAP every second picture reads the table so many lines later: two chequered colours of a plain backdrop; one colour for the whole line; 0 for the pictures.
# The tables are made for a picture that stands still, but for those of MOVES
SHIFTS = {'chequered': 2, 'line': 1, 'picture': 0}
MOVES = {'sky'}				# profiles that have SWAP all the same: the sky of the flight (rooms 71 and 78). There the way of moving.py looks better; it mixes it

SCREEN, PICTURE, SURFACE = 'screen', 'picture', 'surface'		# what the gradient is tied to

BLUR, REACH = 1.5, 8			# the simple eye of picture.py: a blur in points, and half the width of its table
ROUNDS, HEAT = 40, 0.8		# solve(): rounds with some luck in them, which find better mixtures than always taking the best step, and how much of it at first
PICTURE_ROUNDS, PICTURE_HEAT = 120, 1.5		# ... for a picture's shades: their 9 to 12 lines of one step leave more ways to be wrong, and a short search lets single lines stand out
IN_PICTURE = 0.65, 1		# a difference of colour counts so much less in a picture's shades of one and of two colours: they lie in small pieces between drawn edges, and hold their
							# steps for 9 to 12 lines, so brightness needs every step that it can get
FREE_ROUNDS, FREE_HEAT = 10, 4		# settle_lines(): the same


@dataclass(frozen=True)
class Stop:
	"""Light at one height: colour * mul / 64 + add / 8, per channel."""
	mul: tuple = (ONE, ONE, ONE)
	add: tuple = (0, 0, 0)


FINE = 1 << 14			# shades are counted in this many parts of a step


def settle(shade):
	"""Whole parts of a step, as integers. From here on everything is integers: the last digits of a fraction differ from one computer to
	another, and the ROM must come out the same everywhere. (No exact fraction lies on the border this odd number makes.)"""
	return np.floor(np.asarray(shade) * FINE + 0.3183099).astype(np.int64)


def channels_of(word):
	return word & 31, word >> 5 & 31, word >> 10 & 31


def exact(p, base, lines):
	"""The exact shade of the colour word `base` on each of the lines, 0..31 with a fraction, whole FINE parts of a step: [lines, 3]."""
	if p.surface:					# the upper half lies above the water: nothing is added there
		return np.concatenate([np.zeros((H, 3)), exact(_below(p), base, lines - H)])
	at = np.arange(lines)
	middle = lines * p.middle // 256
	curve = lambda what: np.stack([np.interp(at, [0, middle, lines], [getattr(s, what)[c] for s in (p.top, p.mid, p.bottom)]) for c in range(3)], -1)
	return settle(np.clip(np.array(channels_of(base)) * curve('mul') / ONE + curve('add') / 8, 0, 31)) / FINE


@lru_cache(None)
def _below(p):
	from dataclasses import replace
	return replace(p, surface=False)


def _at(curve, lines):
	"""The curve at any line; it goes on with its first and last light."""
	return np.stack([np.interp(lines, np.arange(len(curve)), curve[:, c]) for c in range(3)], -1)


def kernel(blur=BLUR):
	k = np.exp(-np.arange(-REACH, REACH + 1) ** 2 / (2 * blur * blur))
	return k / k.sum()


def whole_kernel(blur=BLUR):
	"""The same as integers; their sum is about 1024."""
	return np.floor(kernel(blur) * 1024 + 0.5).astype(np.int64)


def _luck(count, *place):
	"""Numbers from 0 to 65535 that look like chance and are the same on every computer."""
	x = np.arange(count, dtype=np.int64) + 1
	for n in place:
		x = (x * 69069 + 40503 * (n + 1)) & 0x7FFFFFFF
		x = (x ^ x >> 11) * 48271 & 0x7FFFFFFF
	return (x ^ x >> 13) >> 7 & 0xFFFF


class Mix:
	"""One shade on all lines, as one or two colours that stand for it (two: chequered), and how much of their pattern is seen. want: the exact shade, [rows, 3];
	colours: the colour numbers' values on each row, [one or two][rows, 3]. All in whole numbers (held as fractions, which is faster; no sum passes 2 ** 53)."""

	def __init__(self, want, colours, weight=1, hue=1, slow=E.SLOW):
		self.want, self.rows, self.two, self.weight = want, len(want), len(colours) == 2, weight
		self.value, aim = (np.floor(v * E.FINE_LIGHT + .5) for v in E.weights(want, hue))
		self.lines, self.points = E.matrices(self.rows, slow)
		self.sign = (1 - 2 * (np.arange(self.rows) % 2)).astype(float)[:, None]
		self.colours = [np.array(c) for c in colours]
		signal = [self.signal(c, 0) for c in self.colours]
		mean = (signal[0] + signal[-1]) - 2 * aim
		self.pull = self.weigh(self.lines, mean, 0, self.rows)
		self.total = float((mean * self.pull).sum())
		if self.two:
			half = (signal[0] - signal[1]) * self.sign
			self.pull_2 = self.weigh(self.points, half, 0, self.rows)
			self.total += float((half * self.pull_2).sum())

	def signal(self, steps, first):
		"""[..., rows, signals] of the steps [..., rows, 3] from row `first` on."""
		at = np.arange(first, first + steps.shape[-2])
		return sum(self.value[at, :, c, steps[..., c]] for c in range(3))

	@staticmethod
	def weigh(kernel, what, first, last, to=slice(None)):
		return np.stack([kernel[s % 3][to, first:last] @ what[:, s] for s in range(what.shape[1])], 1)

	def costs(self, which, first, last, steps):
		"""How much more is seen when colour `which` has each of the [count, 3] steps on the rows first..last."""
		return self._costs(self._change(which, first, last, steps[:, None]), which, first, last) * self.weight

	def _change(self, which, first, last, steps):
		change = self.signal(np.broadcast_to(steps, (*steps.shape[:-2], last - first, 3)), first) - self.signal(self.colours[which][first:last], first)
		return change if self.two else 2 * change

	def _costs(self, change, which, first, last):
		out = 2 * (change * self.pull[first:last]).sum((-1, -2))
		for s in range(change.shape[-1]):
			out = out + (change[..., s] @ self.lines[s % 3][first:last, first:last] * change[..., s]).sum(-1)
		if self.two:
			half = change * (self.sign[first:last] if which == 0 else -self.sign[first:last])
			out = out + 2 * (half * self.pull_2[first:last]).sum((-1, -2))
			for s in range(change.shape[-1]):
				out = out + (half[..., s] @ self.points[s % 3][first:last, first:last] * half[..., s]).sum(-1)
		return out

	def set(self, which, first, last, steps):
		"""Does it: steps [3] or [rows, 3]. Returns what `costs` says."""
		change = self._change(which, first, last, np.reshape(steps, (-1, 3)))
		cost = float(self._costs(change, which, first, last))
		near = slice(max(0, first - E.REACH), min(self.rows, last + E.REACH))
		self.pull[near] += self.weigh(self.lines, change, first, last, near)
		if self.two:
			self.pull_2[near] += self.weigh(self.points, change * (self.sign[first:last] if which == 0 else -self.sign[first:last]), first, last, near)
		self.colours[which][first:last] = steps
		self.total += cost
		return cost * self.weight

	def near(self, first, last):
		"""The eight colours around the exact shade on these rows: the step below or above in each channel, never another one. Where the shade is a whole step all the time, only that
		one (some of the eight are the same then): no red comes into a wall that has none."""
		want = self.want[first:last]
		low = np.minimum(np.floor(want.mean(0) + 1e-9), 30)
		below, above = low + ((want.min(0) > low + 1 - WHOLE) | (want.mean(0) > low + 1 - WHOLE / 10)), low + ((want.max(0) > low + WHOLE) & (want.mean(0) > low + WHOLE / 10))
		return (below + EIGHT * (above - below)).astype(int)


WHOLE = 0.05						# so near to a step a shade counts as that step
EIGHT = np.array(list(itertools.product((0, 1), repeat=3)))


def solve(want, writes, hue=1, rounds=ROUNDS, luck=HEAT, slow=E.SLOW):
	"""The steps, 0..31, that the writes give one shade. want: its exact values, [rows, 3]. writes: for each of the colours that stand for it (one or two) the lines on
	which it is set, the first before or on row 0; it keeps the value until its next line. rounds, luck: of the search; slow: eye.py, SLOW. Returns [writes of the first, writes of the second], each [count, 3]."""
	rows = len(want)
	spans = [[(max(a, 0), min(b, rows)) for a, b in zip(own, [*own[1:], rows])] for own in writes]
	order = np.array([7, 1, 3, 5]) / 8			# where to begin: four thresholds in turn
	colours, all_ = [], sorted((line, which, n) for which, own in enumerate(writes) for n, line in enumerate(own))
	place = {(which, n): k for k, (_, which, n) in enumerate(all_)}
	for which, own in enumerate(spans):
		colour = np.zeros((rows, 3), int)
		for n, (a, b) in enumerate(own):
			if b > a:
				colour[a:b] = np.minimum(np.floor(want[a:b].mean(0) + 1e-9 + order[place[which, n] % 4]), 31)
		colours.append(colour)
	mix = Mix(want, colours, hue=hue, slow=slow)
	jobs = [(which, n, *spans[which][n]) for _, which, n in all_ if spans[which][n][1] > spans[which][n][0]]
	near = [mix.near(a, b) for _, _, a, b in jobs]
	warm = np.mean([np.ptp(mix.costs(which, a, b, c)) for (which, _, a, b), c in zip(jobs, near)])
	for turn in range(rounds + 40):
		heat, moved = float(np.floor(warm * luck * max(0, 1 - turn / rounds) ** 2)), False
		for k, ((which, _, a, b), choice) in enumerate(zip(jobs, near)):
			cost, was = mix.costs(which, a, b, choice), int((choice == mix.colours[which][a]).all(1).argmax())		# (its own colour is always one of the eight)
			if heat:
				cost = cost + np.floor(_luck(8, turn, k) * heat / 65536)
			best = int(cost.argmin())
			if cost[best] < cost[was]:
				mix.set(which, a, b, choice[best])
				moved = True
		if not heat and not moved:
			break
	return [np.array([mix.colours[which][min(a, rows - 1)] for a, _ in own]) for which, own in enumerate(spans)]


@dataclass(frozen=True)
class Table:
	"""numbers: the colour that each line sets; words: its new value. LEAD lines come first. turns: after so many lines the same
	colour has its turn again. shift: lines that every second picture reads later."""
	numbers: np.ndarray
	words: np.ndarray
	turns: int
	shift: int


@lru_cache(None)
def table(p, room):
	painted = Q.of(room, p)
	turns, lines = painted.turns, table_lines(p, room)
	moves = SWAP or p.name in MOVES
	shift = SHIFTS[painted.kind] * moves
	rows = lines + spare_lines(p, room)
	total, n = LEAD + rows + shift, len(turns)
	numbers = np.array([turns[i % n][0] for i in range(total)])
	steps, aims, shades = np.zeros((total, 3), int), np.zeros((total, 3)), {}
	for k, (_, word) in enumerate(turns):
		shades.setdefault(word, []).append(k)
	for word, slots in shades.items():
		curve = exact(p, word, lines)
		if moves:
			import moving			# (it takes this file's numbers)
			writes = [list(range(k - LEAD, total - LEAD, n)) for k in slots]
			at = np.array(sorted(w for own in writes for w in own))
			steps[at + LEAD] = moving.solve(curve, writes, rows, shift)
			aims[at + LEAD] = settle(_at(curve, at + (n / len(slots) - 1) / 2)) / FINE
			continue
		want = _at(curve, np.arange(rows + shift))
		begin = H if p.surface else 0
		writes = [list(range((k - LEAD) % n - n if (k - LEAD) % n else 0, rows + shift - begin, n)) for k in slots]
		search = {'picture': (IN_PICTURE[len(writes) - 1], PICTURE_ROUNDS, PICTURE_HEAT), 'line': (1, ROUNDS, HEAT, 0)}.get(painted.kind, ())		# (lines of one colour have no steps
							# left for the slow bars: with SLOW every line gets rougher and no bar lower)
		for own, found in zip(writes, solve(want[begin:], writes, *search)):
			for line, step in zip(own, found):
				steps[line + begin + LEAD] = step
			steps[[i for i in range(own[0] + begin + LEAD) if i % n == (own[0] + begin + LEAD) % n]] = found[0]		# above the screen: as its first line
		at = np.array(sorted(w for own in writes for w in own)) + begin
		aims[at + LEAD] = _at(curve, at + (n / len(slots) - 1) / 2)
	if p.surface:					# above the water nothing may be added, in no picture
		steps[:LEAD + H + shift] = 0
	if len(shades) > 1:
		apart = keep_apart(steps, aims, [slots for slots in shades.values()], n, painted.others)
	if painted.kind == 'picture' and (p.tie == SCREEN or apart):
		numbers, steps = settle_lines(p, room, painted, numbers, steps, lines, rows, p.tie == SCREEN)
	return Table(numbers, steps[:, 0] | steps[:, 1] << 5 | steps[:, 2] << 10, n, shift)


def settle_lines(p, room, painted, numbers, steps, lines, rows, free):
	"""All shades of a picture together, so that no two of them become one. free: the gradient stands on the screen, so line 0 is always the same line of the table and the
	colours need no fixed turns: one line after the other goes to the colour that gains most by it. The lines above the screen set each colour once. Otherwise only the steps change.
	Starts from what `table` has found. Returns numbers and steps."""
	n, shades = len(painted.turns), {}
	for k, (_, word) in enumerate(painted.turns):
		shades.setdefault(word, []).append(k)
	place = {k: (s, w) for s, own in enumerate(shades.values()) for w, k in enumerate(own)}
	slot = {painted.turns[k][0]: k for k in range(n)}
	who = [slot[int(numbers[LEAD + i])] for i in range(rows)]
	at = LEAD + np.arange(rows)
	now = [steps[at - (at - k) % n] for k in range(n)]
	mixes = []
	for word, own in shades.items():
		points = np.isin(painted.numbers, [painted.turns[k][0] for k in own]).mean()		# how much of the picture has this shade
		mixes.append(Mix(_at(exact(p, word, lines), np.arange(rows)), [now[k] for k in own], max(10, round(1000 * float(points))), IN_PICTURE[len(own) - 1]))
	fixed = [np.array(channels_of(w)) * 2 for w in painted.others]

	def alike(a, b):
		"""Would two shades of the picture be one on any of these rows?"""
		sums = [m.colours[0][a:b] + m.colours[-1][a:b] for m in mixes] + [np.broadcast_to(c, (b - a, 3)) for c in fixed]
		return any((x == y).all(1).any() for x, y in itertools.combinations(sums, 2))

	def end_of(k, i):
		return next((j for j in range(i + 1, rows) if who[j] == k), rows)

	def colour(k):
		s, w = place[k]
		return mixes[s].colours[w]
	start = [colour(k)[0].copy() for k in range(n)]			# what the lines above the screen set
	start[who[0]] = steps[LEAD - n:LEAD][(who[0] - (LEAD - n)) % n].copy()
	warm = None
	for turn in range(FREE_ROUNDS + 20):
		moved = False
		for k in range(n):				# what the lines above the screen set
			(s, w), end = place[k], end_of(k, -1)
			if end:
				near, old = mixes[s].near(0, end), colour(k)[:end].copy()
				best = int(mixes[s].costs(w, 0, end, near).argmin())
				if mixes[s].set(w, 0, end, near[best]) >= 0 or alike(0, end):
					mixes[s].set(w, 0, end, old)
				else:
					start[k], moved = near[best].copy(), True
		for i in range(rows):
			was, end = who[i], end_of(who[i], i)
			s, w = place[was]
			old = mixes[s].colours[w][i:end].copy()
			back = mixes[s].set(w, i, end, colour(was)[i - 1].copy() if i else start[was])
			who[i], choice = None, []
			for k in range(n) if free else (was,):
				t, x = place[k]
				last = end_of(k, i)
				near = np.concatenate([mixes[t].near(i, last), old[:1]]) if k == was else mixes[t].near(i, last)
				choice += [(float(c) + back, k, last, tuple(v)) for c, v in zip(mixes[t].costs(x, i, last, near), near.tolist())]
			if warm is None:
				warm = float(np.floor(np.median([abs(c[0]) for c in choice])))
			heat = float(np.floor(warm * FREE_HEAT * max(0, 1 - turn / FREE_ROUNDS) ** 2))
			if heat:
				choice = [(c + float(np.floor(float(l) * heat / 65536)), k, last, v) for (c, k, last, v), l in zip(choice, _luck(len(choice), turn, i))]
			for cost, k, last, v in sorted(choice)[:12]:
				if cost >= 0 and not heat:
					break
				t, x = place[k]
				keep = colour(k)[i:last].copy()
				mixes[t].set(x, i, last, np.array(v))
				if alike(i, max(end, last)):
					mixes[t].set(x, i, last, keep)
					continue
				who[i], moved = k, moved or k != was or v != tuple(old[0])
				break
			if who[i] is None:
				mixes[s].set(w, i, end, old)
				who[i] = was
		if not heat and not moved:
			break
	lead = [(i - LEAD) % n if free else slot[int(numbers[i])] for i in range(LEAD)]
	return np.array([painted.turns[k][0] for k in [*lead, *who]]), np.array([start[k] for k in lead] + [colour(k)[i] for i, k in enumerate(who)])


def held(t, k, at):
	"""The words that the k-th colour of a table has after each of the lines `at` (LEAD and more, counted from the table's beginning)."""
	number = t.numbers[LEAD - t.turns:LEAD][k]
	own = np.nonzero(t.numbers == number)[0]
	return t.words[own[np.searchsorted(own, at, side='right') - 1]]


def shades_now(steps, slots, n, i):
	"""The colour of each shade behind line i: the sum over the colours that stand for it, twice when it has only one."""
	return [tuple((sum(steps[i - (i - k) % n] for k in own) * (2 // len(own))).tolist()) for own in slots]


def keep_apart(steps, aims, slots, n, others):
	"""Two shades of the picture that become one would wipe out its pattern for some lines. Where that happens, the line that was
	set last takes the free colour nearest to its exact shade. Returns how many lines had to."""
	fixed = {tuple(2 * c for c in channels_of(w)) for w in others}
	of_slot = {k: s for s, own in enumerate(slots) for k in own}
	moved = 0
	for i in range(n - 1, len(steps)):
		mine, was = of_slot[i % n], steps[i].copy()
		for d in sorted(itertools.product((0, 1, -1), repeat=3), key=lambda d: (d != (0, 0, 0), float(((was + d - aims[i]) ** 2).sum()), d)):
			steps[i] = was + d
			if steps[i].min() < 0 or steps[i].max() > 31:
				continue
			now = shades_now(steps, slots, n, i)
			if now.count(now[mine]) == 1 and now[mine] not in fixed:
				moved += d != (0, 0, 0)
				break
		else:
			steps[i] = was
	return moved


def table_of(p, room):
	"""(the table of lines as HDMA wants it, how many colours take turns, lines that every second picture reads later)"""
	if not p.lines:
		return b'', 0, 0
	t = table(p, room)
	return np.stack([t.numbers | t.numbers << 8, t.words], -1).astype('<u2').tobytes(), t.turns, t.shift


def scroll_y(room, cam_y):
	"""How far the picture has moved up. A room without one takes half the camera's way, as if one lay there."""
	if room.picture is None or room.scroll == O.SCROLL_HALF:
		return cam_y // 2
	return cam_y if room.scroll == O.SCROLL_FULL else 0


def table_lines(p, room):
	"""Height of the gradient: the part of the picture that the camera can ever show."""
	if p.tie == SCREEN:
		return H
	return 2 * H if p.tie == SURFACE else H + scroll_y(room, room.camera_limits()[1])


def spare_lines(p, room):
	"""Lines behind the gradient that a camera up to QUAKE pixels below its highest place still shows."""
	if p.tie in (SCREEN, SURFACE):
		return 0
	limit = room.camera_limits()[1]
	return scroll_y(room, limit + QUAKE) - scroll_y(room, limit)


def start_line(p, room, cam_y):
	if p.tie == SCREEN:
		return 0
	return min(max(H - (room.water_y - cam_y), 0), H) if p.tie == SURFACE else scroll_y(room, cam_y)
