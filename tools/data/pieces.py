# Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
"""Images of the cartridge's RAM as lists of pieces: each piece is copied from the ROM by one DMA of the SA-1. What several rooms have in
common is stored once, in a pool.

Every piece begins at an even address of the ROM: the chip's manual demands that of its DMA, and no emulator does.

A piece costs PIECE_CYCLES and 8 bytes of its list; a byte costs the same however it gets there. So a pool finds the cheapest way when a byte
of the cartridge is worth `price` cycles."""
from collections import Counter

BANK = 0x10000
PIECE_CYCLES, PIECE_BYTES = 64, 8		# src/room/load.s, run_pieces
KEPT = 40			# so many places of the same beginning are tried


class Pool:
	"""Bytes that images are put together from. unit = bytes that always stay together; shortest = units that a match has at least."""

	def __init__(self, unit, shortest, price, part=1 << 30):
		self.unit, self.shortest, self.price, self.part = unit, shortest, price, part
		self.units, self.places, self.names, self.runs = [], {}, {}, {}
		self.per_bank = BANK // unit
		self.others = 0			# banks at the beginning that lie in the cartridge already

	def share(self, data):
		"""Bytes of another part, which lie at the beginning of a bank or of the half of one: images may take pieces out of them. Before anything else."""
		assert len(self.units) == self.others * self.per_bank and len(data) <= BANK, "first what others have"
		self.add(self.split(data[:len(data) // self.unit * self.unit]))
		self.units += [-1] * (-len(self.units) % self.per_bank)		# no image has this one
		self.others += 1

	def split(self, data):
		"""The image as numbers, one for each different unit."""
		if self.unit == 1:
			return list(data)
		assert len(data) % self.unit == 0
		cut = (bytes(data[i:i + self.unit]) for i in range(0, len(data), self.unit))
		return [self.names.setdefault(u, len(self.names)) for u in cut]

	def add(self, units):
		"""Stores them side by side in one bank. Returns where."""
		if self.unit % 2 and len(self.units) % 2:
			self.units.append(0)
		left = self.per_bank - len(self.units) % self.per_bank
		if len(units) > left:
			self.units += [0 if self.unit == 1 else -1] * left
		at = len(self.units)
		self.units += units
		k = self.shortest
		for i in range(max(0, at - k + 1), len(self.units) - k + 1):
			if i * self.unit % 2:
				continue
			start = tuple(self.units[i:i + k])
			if k > 1 and start == start[:1] * k and start[0] in self.runs:
				continue			# a run has its own place
			kept = self.places.setdefault(start, [])
			kept.append(i)
			if len(kept) > KEPT:
				del kept[KEPT // 2]
		return at

	def add_runs(self, images, longest, seldom=3):
		"""The values that come in long rows get one row each. images: all that will be asked for."""
		found, length = Counter(), Counter()
		for image in images:
			units = self.split(image)
			start = 0
			for i in range(1, len(units) + 1):
				if i == len(units) or units[i] != units[start]:
					if (i - start) * self.unit >= 16 and i - start > 1:
						found[units[start]] += 1
						length[units[start]] = max(length[units[start]], i - start)
					start = i
		for value, n in length.items():
			if found[value] >= seldom:
				n = min(n, longest)
				self.runs[value] = None
				self.runs[value] = self.add([value] * n), n

	def match(self, units, i, run):
		"""(length, place) of the longest row in the pool that begins like units[i:]."""
		best = (0, 0)
		if units[i] in self.runs:
			at, n = self.runs[units[i]]
			best = min(run, n), at
		pool, end = self.units, len(units)
		for at in self.places.get(tuple(units[i:i + self.shortest]), ()):
			n, last = best[0], min(end - i, self.per_bank - at % self.per_bank, len(pool) - at)
			if n >= last or pool[at + n] != units[i + n] or pool[at:at + n] != units[i:i + n]:
				continue
			step = 8
			while n < last:
				if n + step <= last and pool[at + n:at + n + step] == units[i + n:i + n + step]:
					n += step
					step *= 2
				elif pool[at + n] == units[i + n]:
					n += 1
					step = 1
				else:
					break
			best = n, at
		return best

	def pieces(self, data):
		"""[(place in the pool in bytes, bytes)], one after another. Stores what is not there yet."""
		units, out = self.split(data), []
		for start in range(0, len(units), self.part):		# what one part stores the next one can use
			out += self._pieces(units[start:start + self.part])
		joined = []
		for at, n in out:
			if joined and sum(joined[-1]) == at and joined[-1][0] // BANK == (at + n - 1) // BANK:
				joined[-1] = joined[-1][0], joined[-1][1] + n
			else:
				joined.append((at, n))
		assert self.bytes(joined) == bytes(data)
		return joined

	def _pieces(self, units):
		n, far = len(units), float("inf")
		run = [1] * n
		for i in range(n - 2, -1, -1):
			run[i] = run[i + 1] + 1 if units[i + 1] == units[i] else 1
		new, here = PIECE_CYCLES + PIECE_BYTES * self.price, self.unit * self.price
		# The cheapest way to the first i units: done, or with a piece of new ones that is still open
		done, open_, how, how_open = [0] + [far] * n, [far] * (n + 1), [None] * (n + 1), [None] * (n + 1)
		for i in range(n):
			if open_[i] < done[i]:
				done[i], how[i] = open_[i], None
			start = done[i] + new
			best = start if start < open_[i] else open_[i]
			if best + here < open_[i + 1]:
				open_[i + 1], how_open[i + 1] = best + here, start < open_[i]
			length, at = self.match(units, i, run[i])
			if length and start < done[i + length]:
				done[i + length], how[i + length] = start, (i, at)
		if open_[n] < done[n]:
			how[n] = None
		out, i = [], n
		while i:
			if how[i]:
				begin, at = how[i]
				out.append((at, begin, i))
			else:
				begin = i
				while True:
					begin -= 1
					if how_open[begin + 1]:
						break
				out.append((None, begin, i))
			i = begin
		return [((self.add(units[a:b]) if at is None else at) * self.unit, (b - a) * self.unit) for at, a, b in reversed(out)]

	def data(self):
		"""What has to be stored: all but the banks of others"""
		own = self.units[self.others * self.per_bank:]
		if self.unit == 1:
			return bytes(own)
		names = {number: unit for unit, number in self.names.items()} | {-1: bytes(self.unit)}
		return b"".join(names[u] for u in own)

	def bytes(self, pieces):
		"""What a list of pieces makes, for the check."""
		if self.unit == 1:
			return b"".join(bytes(self.units[at:at + n]) for at, n in pieces)
		names = {number: unit for unit, number in self.names.items()}
		return b"".join(names[u] for at, n in pieces for u in self.units[at // self.unit:(at + n) // self.unit])
