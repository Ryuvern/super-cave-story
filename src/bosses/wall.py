# Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
"""The colours of the room's picture on layer 3, line by line.

Two palettes of three colours and colour 0 for a picture of ten shades. Each tile has one of the two, and on every line HDMA channel 3 gives one of the six colours a new
value, from a finished table: so each line has the shades that ITS row of the picture needs, in the light of the gradient. `plan` finds which tile has which palette and which
colour changes where; `fit` gives the values and `table` the bytes for HDMA.
"""
import itertools

import numpy as np

LEAD = 32			# lines of a table above the first one: they set up the colours above the screen (colour.inc, WALL_LEAD)
SLOTS = 6			# colours that change: 0 to 2 the first palette's, 3 to 5 the second one's
WEIGHT = np.array([3, 4, 2])	# what a step of red, green and blue counts in a wrong colour
SQUARE = 0.01			# ... and how much more large ones count: they are the picture's edges
WRITE = 2			# what a change costs in the first search, so that lines are left over for the light
OLD, OLDEST = 0.1, 40		# a colour that has not been written for more than 10 lines: per line; for more than LEAD - 2 lines
STARTS, ROUNDS = 12, 2


def shades_of(points):
	"""(number of the shade of each point, the shades)"""
	colours, inverse = np.unique(points.reshape(-1, 3), axis=0, return_inverse=True)
	return inverse.reshape(points.shape[:2]), colours


class Plan:
	"""colours: the picture's shades. palettes: 8 x 8 of 0 and 1. writes: [(slot, shade)] of the lines, which go round. index: the colour number, 0 to 3, of each point"""

	def __init__(self, colours, palettes, writes, index):
		self.colours, self.palettes, self.writes, self.index = colours, palettes, writes, index


class Search:
	def __init__(self, points, zero):
		self.shade, self.colours = shades_of(points)
		self.count = count = len(self.colours)
		self.zero = int(np.flatnonzero((self.colours == zero).all(1))[0])
		far = (np.abs(self.colours[:, None] - self.colours[None]) * WEIGHT).sum(-1).astype(float)
		self.far = far + SQUARE * far * far
		points_of = np.array([[np.bincount(self.shade[y, x:x + 8], minlength=count) for x in range(0, 64, 8)] for y in range(64)], float)
		three = np.array(list(itertools.product(range(count), repeat=3)))
		near = np.minimum(self.far[:, three].min(2), self.far[:, self.zero][:, None])
		self.cost = points_of @ near				# [line, tile, three shades as a number]
		self.number = lambda a, b, c: (a * count + b) * count + c

	def lines(self, palettes):
		"""For each palette the cost of its tiles on each line, for each three shades"""
		of_line = palettes[np.arange(64) // 8]
		return [np.einsum('yxs,yx->ys', self.cost, (of_line == p) * 1.0) for p in (0, 1)]

	def best_palettes(self, held):
		"""held: [64, 6] shades"""
		each = [self.cost[np.arange(64), :, self.number(*held[:, 3 * p:3 * p + 3].T)].reshape(8, 8, 8).sum(1) for p in (0, 1)]
		return (each[1] < each[0]) * 1

	# ---- the first search: the best way of two unordered threes through the lines, exactly, for palettes that are given
	def way(self, palettes):
		if not hasattr(self, 'threes'):
			others = [k for k in range(self.count) if k != self.zero]
			self.threes = list(itertools.combinations(others, 3))
			at = {c: i for i, c in enumerate(self.threes)}
			self.next = np.array([[i] + [at[tuple(sorted(set(c) - {a} | {b}))] for a in c for b in others if b not in c] for i, c in enumerate(self.threes)])
			self.numbers = np.array([self.number(*c) for c in self.threes])
		first, second = (part[:, self.numbers].astype(np.float32) for part in self.lines(palettes))
		pay = np.r_[0, np.full(self.next.shape[1] - 1, WRITE)].astype(np.float32)
		cost, back = np.zeros((len(self.threes),) * 2, np.float32), []
		for t in range(2 * 64 + 16):
			a = cost[self.next] + pay[None, :, None]
			from_a = a.argmin(1)
			a = np.take_along_axis(a, from_a[:, None], 1)[:, 0]
			b = cost[:, self.next] + pay[None, None]
			from_b = b.argmin(2)
			b = np.take_along_axis(b, from_b[..., None], 2)[..., 0]
			cost = np.minimum(a, b) + first[t % 64][:, None] + second[t % 64][None]
			back.append((b < a, from_a, from_b))
		here, out = [int(n) for n in np.unravel_index(cost.argmin(), cost.shape)], []
		for use, from_a, from_b in back[::-1]:
			out.append(tuple(here))
			a, b = here
			if use[a, b]:
				here[1] = int(self.next[b, from_b[a, b]])
			else:
				here[0] = int(self.next[a, from_a[a, b]])
		way = out[::-1][63:128]
		return sum(first[y][way[y + 1][0]] + second[y][way[y + 1][1]] for y in range(64)), way

	def writes_of(self, way):
		"""The way as writes: a shade that comes takes the place of the one that goes. Behind the last line the places may be others than at the start: the second search sees to that."""
		held = [list(self.threes[way[0][0]]), list(self.threes[way[0][1]])]
		out = []
		for step in way[1:]:
			out.append(None)
			for p in (0, 1):
				want = set(self.threes[step[p]])
				for gone, new in zip(set(held[p]) - want, want - set(held[p])):
					at = held[p].index(gone)
					held[p][at] = new
					out[-1] = (3 * p + at, new)
		last = 0
		for y in range(64):		# lines without a change: the next place in turn once more
			if out[y] is None:
				last = (last + 1) % SLOTS
				before = [w for w in out[:y] if w and w[0] == last] or [w for w in out[y:] if w and w[0] == last]
				out[y] = (last, before[-1][1] if before else held[last // 3][last % 3])
		return out

	# ---- the second search: one line's write after the other, as long as it helps. Here the 64 lines go round, and a colour gets old
	def total(self, slots, shades, parts, places=SLOTS):
		"""[many, 64] writes -> cost of each. places: the first palette's three alone, or all six"""
		many = len(slots)
		held, age, out = np.full((many, SLOTS), self.zero), np.full((many, SLOTS), 64), np.zeros(many)
		who = np.arange(many)
		for t in range(128):
			y = t % 64
			age += 1
			held[who, slots[:, y]] = shades[:, y]
			age[who, slots[:, y]] = 0
			if t >= 64:
				out += parts[0][y][self.number(*held[:, :3].T)] + parts[1][y][self.number(*held[:, 3:].T)]
				out += OLD * np.maximum(age[:, :places] - 10, 0).sum(1) + OLDEST * (age[:, :places] >= LEAD - 2).sum(1)
		return out

	def held(self, writes):
		out, held = np.zeros((64, SLOTS), int), [self.zero] * SLOTS
		for t in range(128):
			held[writes[t % 64][0]] = writes[t % 64][1]
			out[t % 64] = held
		return out

	def polish(self, palettes, writes, places=SLOTS):
		slots, shades = (np.array(part) for part in zip(*writes))
		choices = np.array(list(itertools.product(range(places), range(self.count))))
		best, parts = None, self.lines(palettes)
		for _ in range(30):
			before = best
			for y in range(64):
				a, b = np.tile(slots, (len(choices) + 6, 1)), np.tile(shades, (len(choices) + 6, 1))
				a[:len(choices), y], b[:len(choices), y] = choices.T
				for k in range(6):			# ... or its write and that of one of the next lines change places
					z = (y + 1 + k) % 64
					a[len(choices) + k, [y, z]], b[len(choices) + k, [y, z]] = slots[[z, y]], shades[[z, y]]
				cost = self.total(a, b, parts, places)
				at = int(cost.argmin())
				if best is None or cost[at] < best - 1e-6:
					best, slots, shades = cost[at], a[at], b[at]
			if places == SLOTS:
				palettes = self.best_palettes(self.held(list(zip(slots, shades))))
				parts = self.lines(palettes)
			best = self.total(slots[None], shades[None], parts, places)[0]
			if before is not None and best > before - 1e-6:
				break
		return best, palettes, [(int(s), int(c)) for s, c in zip(slots, shades)]

	def index(self, palettes, held):
		out = np.zeros((64, 64), np.uint8)
		for y in range(64):
			for p in (0, 1):
				choice = self.far[:, [self.zero, *held[y, 3 * p:3 * p + 3]]].argmin(1)
				mine = palettes[y // 8, np.arange(64) // 8] == p
				out[y, mine] = choice[self.shade[y, mine]]
		return out


def plan(points, zero):
	"""For a gradient that hangs on the picture. About a minute."""
	search, rng = Search(points, zero), np.random.default_rng(39)

	def settled(palettes):
		last = None
		while True:
			cost, way = search.way(palettes)
			if last and cost >= last[0] - 1e-6:
				return last
			last = cost, palettes, way
			palettes = search.best_palettes(np.array([[*search.threes[a], *search.threes[b]] for a, b in way[1:]]))
	best = min((settled(rng.integers(0, 2, (8, 8))) for _ in range(STARTS)), key=lambda f: f[0])
	for _ in range(ROUNDS):			# one tile after the other in the other palette, and all that follows from it
		before = best[0]
		for tile in rng.permutation(64):
			other = best[1].copy()
			other[divmod(tile, 8)] ^= 1
			cost, way = search.way(other)
			if cost < best[0] + 60:
				best = min(best, settled(other), key=lambda f: f[0])
		if best[0] == before:
			break
	_, palettes, writes = search.polish(best[1], search.writes_of(best[2]))
	return Plan(search.colours, palettes, writes, search.index(palettes, search.held(writes)))


def plan_still(points, zero):
	"""For a gradient that hangs on the screen: the same six shades on all lines, and one after the other gets its light. (Six of its seven are all that the Heavy Press's picture has.)"""
	search = Search(points, zero)
	others = [k for k in range(search.count) if k != search.zero]
	best = None
	for a in itertools.combinations(others, 3):
		for b in itertools.combinations(others, 3):
			held = np.tile([*a, *b], (64, 1))
			palettes = search.best_palettes(held)
			parts = search.lines(palettes)
			cost = sum(parts[0][:, search.number(*a)]) + sum(parts[1][:, search.number(*b)])
			if best is None or cost < best[0] - 1e-6:
				best = cost, palettes, [*a, *b]
	return Plan(search.colours, best[1], list(enumerate(best[2])), search.index(best[1], np.tile(best[2], (64, 1))))


# ---------------------------------------------------------------- one palette alone

THREE = 3			# its colours


def alone(points, zero, still):
	"""While somebody else has the other palette: all tiles in one, with points of their own (tiles of their own in video memory), and every line may write one of its three colours"""
	search, palettes = Search(points, zero), np.zeros((8, 8), int)
	if still:
		others = [k for k in range(search.count) if k != search.zero]
		cost = search.lines(palettes)[0].sum(0)
		best = min(itertools.combinations(others, THREE), key=lambda three: cost[search.number(*three)])
		return Plan(search.colours, palettes, list(enumerate(best)), search.index(palettes, np.tile([*best, *best], (64, 1))))
	_, way = search.way(palettes)
	_, _, writes = search.polish(palettes, [(s % THREE, c) for s, c in search.writes_of([(one, one) for one, _ in way])], THREE)
	return Plan(search.colours, palettes, writes, search.index(palettes, search.held(writes)))


# ---------------------------------------------------------------- the tables

def fit(plan, light, lines):
	"""(slot, colour) of each line from -LEAD on. light(colour, line): the exact shade there, three of 31. Each write gives a shade the light of the middle of the lines on which it stands;
	what is too much in one is missing in the slot's next one."""
	total = LEAD + lines
	slots = np.array([plan.writes[(n - LEAD) % len(plan.writes)][0] for n in range(total)])
	out = np.zeros((total, 3), int)
	for s in sorted(set(slots.tolist())):
		left, at = np.zeros(3), np.flatnonzero(slots == s)
		for k, end in zip(at, [*at[1:], total]):
			exact = light(plan.colours[plan.writes[(k - LEAD) % len(plan.writes)][1]].astype(float), max((k + end - 1) / 2 - LEAD, 0))
			value = np.clip(np.floor(exact + left + .5), 0, 31).astype(int)
			left = np.clip(left + exact - value, -.5, .5) if (exact != value).any() else np.zeros(3)
			out[k] = value
	return slots, out


def shown(plan, zero, slots, colours, rows=None):
	"""What the lines from 0 on show: [lines, 64, 3]. rows: the picture's row on each"""
	held, out = np.zeros((SLOTS, 3), int), []
	for n, (s, c) in enumerate(zip(slots, colours)):
		held[s] = c
		if n >= LEAD:
			y = (rows[n - LEAD] if rows is not None else n - LEAD) % 64
			three = np.stack([np.vstack([[zero], held[3 * p:3 * p + 3]]) for p in (0, 1)])
			out.append(three[plan.palettes[y // 8, np.arange(64) // 8], plan.index[y]])
	return np.array(out)


# Which of layer 3's palettes the two have, and None where somebody else has it: then all tiles are in the first one, with points and writes of their own (alone)
PLACES = (4, 6), (4, None), (6, 5), (6, None)


def table(slots, colours, places):
	"""The bytes for HDMA: the colour's number twice, its value."""
	words = colours[:, 0] | colours[:, 1] << 5 | colours[:, 2] << 10
	numbers = np.array([places[s // 3] * 4 + 1 + s % 3 for s in slots.tolist()])
	return np.column_stack([numbers | numbers << 8, words]).astype('<u2').tobytes()


MODES = len(PLACES)			# behind.s has the same: MODE_...


def of_room(number, points, zero, exact, lines, still):
	"""All that behind.py and the colours' converter want to know of a room. exact(shade): the gradient's exact light of that colour, [lines, 3]. still: it hangs on the screen."""
	made = (plan_still if still else plan)(points, zero)
	lit = {tuple(c): np.pad(exact(c), ((0, lines + 1 - len(exact(c))), (0, 0)), 'edge') for c in made.colours.tolist()}

	def light(colour, line):
		light_of, n = lit[tuple(int(c) for c in colour)], min(line, lines - 1)
		return light_of[int(n)] + (light_of[int(n) + 1] - light_of[int(n)]) * (n % 1)
	how = light, lambda colour, line: colour
	fits = [fit(made, one, lines) for one in how]
	single = alone(points, zero, still)
	single_fits = [fit(single, one, lines) for one in how]
	rows, errors = np.arange(lines), []
	for one, (slots, colours), graded in ((made, fits[0], True), (made, fits[1], False), (single, single_fits[0], True), (single, single_fits[1], False)):
		if still:			# the picture may stand at any height
			want = [np.array([[lit[tuple(c)][n] if graded else c for c in points[(n + at) % 64].tolist()] for n in rows]) for at in range(0, 64, 16)]
			have = [shown(one, zero, slots, colours, rows + at) for at in range(0, 64, 16)]
		else:
			want = [np.array([[lit[tuple(c)][n] if graded else c for c in points[n % 64].tolist()] for n in rows])]
			have = [shown(one, zero, slots, colours)]
		errors.append(np.abs(np.array(want) - np.array(have)))
	for what, error in zip(("with the gradient", "without", "one palette, with", "one palette, without"), errors):
		print(f"wall {number}: {what} {(error.max(-1) < 1).mean() * 100:.0f} points of 100 less than one step of 31 away, {error.mean():.2f} on average, {error.max():.1f} at most")
	tables = {f"table_{mode}_{off}": np.frombuffer(table(*(fits if PLACES[mode][1] else single_fits)[off], PLACES[mode]), np.uint8) for mode in range(MODES) for off in (0, 1)}
	return dict(palettes=made.palettes, index=made.index, index_alone=single.index, zero=np.array(zero), still=np.array(still), lines=np.array(lines), **tables)
