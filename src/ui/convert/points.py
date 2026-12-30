# Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
"""Packs the big pictures of the credits: pictures of few colours, point by point. src/ui/points.s unpacks them.

A point is guessed from three that are known: the one before it, the one above and the one above and further right. Each guess is a question with the answer yes or no: is it the colour before
(0)? If not, is it the one above (1)? The one above right (2)? Only then its number is told, bit by bit. An arithmetic coder writes the answers: what was guessed well costs a small part of a bit.
How likely an answer is, is learned for each question and each three neighbours while it goes on (STATES), by both sides alike.
Behind each eight lines come the questions about their cells: is it a new one, else the same as the cell before or the one above, else its number.
"""
from functools import lru_cache

RANGE = 1 << 14				# the coder's range is kept from here up to twice as much: 15 bits, because the console's multiplier has signs
QUESTIONS, NEIGHBOURS = 3, 512		# contexts: three questions for each three neighbours (the lowest three bits of each), ...
TREE = QUESTIONS * NEIGHBOURS		# ... then 16 for each colour before: the bits of a colour's number, ...
CELLS = TREE + 256			# ... then the cells': new (by the one before and the one above), as before, as above, and the bits of a number
NEW, BEFORE, ABOVE, NUMBER = CELLS, CELLS + 4, CELLS + 5, CELLS + 6
NUMBER_BITS = 11			# number of the cell, and both flips above it
CONTEXTS = NUMBER + NUMBER_BITS
SURE = 12				# so many answers of a context are counted one by one


@lru_cache(None)
def states():
	"""[(probability of "yes" in 1/256, state behind a yes, state behind a no)]. First how often each answer came, up to SURE of them; then likelihoods that move on by 1/12 of the way."""
	early = {(yes, n - yes): None for n in range(SURE + 1) for yes in range(n + 1)}
	for i, key in enumerate(early):
		early[key] = i
	level = [32768]
	while level[-1] > 256:			# of the rarer answer, in 1/65536
		level.append(level[-1] * 23 // 25)
	n = len(level)
	late = lambda i, yes_is_rare: len(early) + 2 * i + yes_is_rare
	nearest = lambda p: min(range(n), key=lambda i: (abs(level[i] - p), i))
	out = []
	for (yes, no), _ in early.items():
		p = (65536 * (20 * yes + 9)) // (20 * (yes + no) + 18)
		if yes + no < SURE:
			out.append((p, early[yes + 1, no], early[yes, no + 1]))
		else:
			after = p + (65536 - p) // (SURE + 2), p - p // (SURE + 2)
			out.append((p, *(late(nearest(min(q, 65536 - q)), int(q < 32768)) for q in after)))
	for i, p in enumerate(level):
		again = min(i + 1, n - 1)		# the usual answer came
		other = p + (65536 - p) * 2 // 25
		for rare in (0, 1):
			back = late(nearest(min(other, 65536 - other)), rare if other < 32768 else 1 - rare)
			if back == late(i, rare) and i:
				back = late(i - 1, rare)
			out.append((p if rare else 65536 - p, *((back, late(again, rare)) if rare else (late(again, rare), back))))
	return [(min(255, max(1, (p + 128) >> 8)), yes, no) for p, yes, no in out]


class Writer:
	def __init__(self):
		self.low, self.range, self.bits, self.states, self.asked = 0, 2 * RANGE - 1, 0, [0] * CONTEXTS, 0

	def say(self, context, yes):
		p, *after = states()[self.states[context]]
		self.asked += 1
		self.states[context] = after[not yes]
		bound = self.range * p >> 8
		if yes:
			self.range = bound
		else:
			self.low += bound
			self.range -= bound
		while self.range < RANGE:
			self.range <<= 1
			self.low <<= 1
			self.bits += 1

	def end(self):
		"""The shortest row of bytes that lies in what is left of the range, whatever follows it in the ROM"""
		bits = self.bits + 15
		for size in range((bits + 7) // 8, 0, -1):
			free = 8 * size - bits
			step = 1 << -free if free < 0 else 1
			some = -(-self.low // step) * step
			if some + step > self.low + self.range:
				break
			out = (some << free if free > 0 else some >> -free).to_bytes(size, "big")
		return out


class Reader:
	def __init__(self, data):
		self.data, self.at, self.range, self.states = data + b"\xA5" * 64, 15, 2 * RANGE - 1, [0] * CONTEXTS
		self.value = int.from_bytes(self.data[:2], "big") >> 1

	def ask(self, context):
		p, *after = states()[self.states[context]]
		bound = self.range * p >> 8
		yes = self.value < bound
		self.states[context] = after[not yes]
		if yes:
			self.range = bound
		else:
			self.value -= bound
			self.range -= bound
		while self.range < RANGE:
			self.range <<= 1
			self.value = self.value << 1 | self.data[self.at >> 3] >> (7 - (self.at & 7)) & 1
			self.at += 1
		return yes


def neighbours(points, i, width):
	"""The three, and their context"""
	one = lambda k: points[k] if k >= 0 else 0
	before, above, right = one(i - 1), one(i - width), one(i - width + 1)
	return before, above, right, before & 7 | (above & 7) << 3 | (right & 7) << 6


def pack(points, width, bits, cells):
	"""points: colour numbers row by row; bits: of the largest one; cells: for each cell row by row None = a new one, or the number of an earlier one, with 512 and 1024 for its flips."""
	w = Writer()
	columns, told, new = width // 8, [], []
	for i, colour in enumerate(points):
		before, above, right, context = neighbours(points, i, width)
		w.say(context, colour == before)
		if colour != before:
			seen = [before]
			for question, guess in ((1, above), (2, right)):
				if guess in seen:
					continue
				w.say(question * NEIGHBOURS + context, colour == guess)
				if colour == guess:
					break
				seen.append(guess)
			else:
				node = 1
				for b in range(bits - 1, -1, -1):
					bit = colour >> b & 1
					w.say(TREE + 16 * (before & 15) + node, bit)
					node = 2 * node + bit
		if (i + 1) % (8 * width) == 0:
			for _ in range(columns):
				k = len(told)
				cell = cells[k]
				one = lambda n: new[n] if n >= 0 else True
				w.say(NEW + one(k - 1) + 2 * one(k - columns), cell is None)
				new.append(cell is None)
				told.append(sum(new) if cell is None else cell)		# (the empty cell is number 0)
				if cell is not None:
					earlier = lambda n: told[n] if n >= 0 else 0
					w.say(BEFORE, cell == earlier(k - 1))
					if cell != earlier(k - 1):
						w.say(ABOVE, cell == earlier(k - columns))
						if cell != earlier(k - columns):
							for b in range(NUMBER_BITS - 1, -1, -1):
								w.say(NUMBER + b, cell >> b & 1)
	out = w.end()
	assert unpack(out, width, len(points) // width, bits) == (list(points), told), "a packed picture is another one"
	return out, w.asked


def unpack(data, width, height, bits):
	r = Reader(data)
	points, told, new, columns = [], [], [], width // 8
	for i in range(width * height):
		before, above, right, context = neighbours(points, i, width)
		if r.ask(context):
			colour = before
		elif above != before and r.ask(NEIGHBOURS + context):
			colour = above
		elif right not in (before, above) and r.ask(2 * NEIGHBOURS + context):
			colour = right
		else:
			node = 1
			for _ in range(bits):
				node = 2 * node + r.ask(TREE + 16 * (before & 15) + node)
			colour = node - (1 << bits)
		points.append(colour)
		if (i + 1) % (8 * width) == 0:
			for _ in range(columns):
				k = len(told)
				one = lambda n: new[n] if n >= 0 else True
				new.append(r.ask(NEW + one(k - 1) + 2 * one(k - columns)))
				earlier = lambda n: told[n] if n >= 0 else 0
				if new[-1]:
					told.append(sum(new))
				elif r.ask(BEFORE):
					told.append(earlier(k - 1))
				elif r.ask(ABOVE):
					told.append(earlier(k - columns))
				else:
					told.append(sum(r.ask(NUMBER + b) << b for b in range(NUMBER_BITS - 1, -1, -1)))
	return points, told
