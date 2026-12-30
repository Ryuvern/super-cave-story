# Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
"""What the loader has to know (slots.s): for each room that does not fit into sprite memory at once, who needs what and where it goes; what the turning
pictures of every room have to know (turns.s); and the tiles of everything that is sent while the game runs. pictures.py calls this and writes build/sprites/loads.s and tiles_N.bin.

	loads_N		the room: LOADS_* in slots.inc
	s_N_M		sprite M in room N: SD_*
	c_N_M		the colours that sprite M brings along in room N when it comes into a slot
	u_M		for each row of sprite M: what has to be sent for its two pictures (right, left)
"""
import re
from functools import lru_cache

import art
import places

NEAR_MOST, SLOTS_MOST = 32, 40		# bits in the masks of slots.inc
LENT_SLOT = 46				# ... LENT_LOW and LENT_HIGH in the third word of slots_used
LENDS = [5, 6, 7, 16, 17, 18]		# the shots' cells that they lend: weapon.s knows them as LOW_CELLS and HIGH_CELLS
UP_VRAM, UP_CGRAM = 0x80, 0
JOB_COST = 88				# as in platform.inc (agree)
AT_ONCE = 2900				# a picture that costs more is sent in several frames
PART = 1800				# ... of so much each
VRAM = 0x4000				# where sprite memory begins, in words
TILE_WORDS = 16
TILE_BYTES = 32
STARS = 473				# only rooms in which somebody plays have them
ICON_CELLS = 5				# cells 19 to 23: the interface (art.py)
PIECE = 0x8000				# the tiles are in pieces of 32 KB, so that they can lie in any bank of the cartridge: TILE_PIECE of src/join/link.py
TURN_CELLS_MOST, TURN_KEYS_MOST = 30, 40	# as in slots.inc (agree)
HERS = 438				# the object of Curly's shots on Quote's back, whose pictures turn as well: no object of the drawing shows them, but a shot (small.py, hers)
TURN_SIZE = 3				# a kind whose pictures take so many cells at most may turn
WORD_KEY, PUFF_KEY, OTHER_KEY = 0, 6, 10	# the numbers of the turning pictures: the words and the puff have the same ones in all rooms, so one piece of code does
COLOUR_OF_WORDS = 128 + 5 * 16 + 15	# LEVEL DOWN and EMPTY want two colours at this place (turns.s, word_colour)
TYPES = 512				# numbers of types: those of npc.tbl and NXEngine's own for the parts of bosses
# Types of the original that NXEngine does not have, or has under a number of its own: they need the sprites of these ones too
# (182 is Curly's Polar Star, 0x44C220, and not her machine gun: with the wrong one's sprites in its place it would never come)
SAME = {48: 453, 181: 422, 182: 420, 209: 84, 297: 42}
# The Plantation has a kind more than many_count of slots.s has places: (room, kinds, the last one, so many of it are a crowd). That one is the gunfish, and it is counted in the word
# behind the list, scan_at, which the loader writes anew before it reads it. So the gunfish are never a crowd, and need not be: only four near the screen would be one, and of the room's
# five no more than three are ever so near; no script makes another one. Any other room, and any other list of this one, stops the build
CROWD_TOO_MANY = 56, 9, 236, 4


def number_in(file, pattern):
	"""The number in the first line of a source file of src/ that the pattern fits, decimal or with $"""
	text = (art.PROJECT / 'src' / file).read_text()
	found = re.search(rf'^{pattern}(\$[0-9A-Fa-f]+|\d+)', text, re.M)
	assert found, f'src/{file} has no line {pattern}'
	return int(found[1][1:], 16) if found[1][0] == '$' else int(found[1])


def agree():
	"""The numbers above that the assembler's files have, too: the build stops when one is another there"""
	mine = dict(NEAR_MOST=NEAR_MOST, SLOTS_MOST=SLOTS_MOST, TURN_CELLS_MOST=TURN_CELLS_MOST, TURN_KEYS_MOST=TURN_KEYS_MOST, LENT_LOW=1 << LENT_SLOT - 32, LENT_HIGH=2 << LENT_SLOT - 32)
	for file, names in ('sprites/slots.inc', mine), ('platform/platform.inc', dict(JOB_COST=JOB_COST, UP_VRAM=UP_VRAM, UP_CGRAM=UP_CGRAM, VRAM_OBJ_CHR=VRAM)):
		for name, value in names.items():
			there = number_in(file, rf'{name}\s*=\s*')
			assert there == value, f'{name} is {value} in loads.py and {there} in src/{file}'


def word_places(cells):
	"""So many rising words can lie beside each other in these cells, three cells side by side each"""
	cells = set(cells)
	runs = [frozenset(range(c, c + 3)) for c in sorted(cells) if c % 8 < 6 and {c + 1, c + 2} <= cells]
	most = lambda left: max((1 + most([r for r in left if not r & first]) for first in left[:3]), default=0)
	return most(runs)


def with_same(rooms):
	"""The lines of places.txt, and for the types in SAME those of the types that they stand for"""
	for room in rooms.values():
		for mine, other in SAME.items():
			for what in 'needs', 'uses':
				if other in room[what]:
					room[what][mine] = list(dict.fromkeys([*room[what].get(mine, ()), *room[what][other]]))
			if other in room['many']:
				room['many'].setdefault(mine, room['many'][other])
	return rooms


class Tiles:
	"""All tiles, in pieces of 32 KB: a transfer cannot cross the end of a bank. What is asked for gets a name first; where it lies says `lay`, when all of it is
	known: each tile then lies there as seldom as whole transfers allow."""

	def __init__(self):
		self.names, self.banks, self.at = {}, [], {}		# {bytes: name}; the pieces; {name: (piece, address in it)}
		self.big = (art.ART / 'sprites/cells16.chr').read_bytes()
		self.small = (art.ART / 'sprites/cells8.chr').read_bytes()

	def halves(self, words):
		"""Upper and lower half of one cell: a piece of 16x16, or up to four of 8x8."""
		if words[0] & art.BIG_CELL:
			at = (words[0] & 0xFFF) * 128
			return self.big[at:at + 64], self.big[at + 64:at + 128]
		small = [self.small[(w & 0xFFF) * 32:(w & 0xFFF) * 32 + 32] for w in words]
		return b''.join(small[:2]), b''.join(small[2:])

	def put(self, data):
		"""The name of the place where these bytes will lie, for the assembler"""
		assert 0 < len(data) <= PIECE, len(data)
		assert not self.banks, 'all of it lies in its place already'
		return self.names.setdefault(bytes(data), f'sent_{len(self.names)}')

	def lay(self):
		"""Puts everything into pieces: nothing that is a part of something else, and what ends as another begins together with that one. Whole tiles in front of
		colours, so that every tile begins at a multiple of 32: the rooms' loader takes its own from here too (tools/data/pack.py)."""
		wanted = sorted(self.names, key=lambda data: (len(data) % TILE_BYTES != 0, -len(data), data))
		whole, seen = [], bytearray()
		for data in wanted:
			if seen.find(data) < 0:
				whole.append(data)
				seen += data + bytes((0xFF, 0, 0xFE))		# so that nothing is found across two
		for data in chained(whole):
			bank = next((k for k, there in enumerate(self.banks) if len(there) + len(data) - overlap(there, data) <= PIECE), len(self.banks))
			if bank == len(self.banks):
				self.banks.append(bytearray())
			self.banks[bank] += data[overlap(self.banks[bank], data):]
		for data, name in self.names.items():
			bank = next(k for k, there in enumerate(self.banks) if there.find(data) >= 0)
			self.at[name] = bank, self.banks[bank].find(data)


def once(tables):
	"""Lines `name:<tab>numbers`, for the assembler: those with the same numbers lie there once, with all their names"""
	names = {}
	for line in tables:
		name, numbers = line.split('\t', 1)
		names.setdefault(numbers, []).append(name)
	return ['\n'.join(some) + '\t' + numbers for numbers, some in names.items()]


def overlap(there, data):
	"""How many bytes at the end of these are the first ones of that, in whole tiles"""
	return next((n for n in range(min(len(there), len(data) - 1) // TILE_BYTES * TILE_BYTES, 0, -TILE_BYTES) if there.endswith(data[:n])), 0) if len(there) % TILE_BYTES == 0 else 0


def chained(whole):
	"""The same in an order in which neighbours share as much as possible: the longest common pieces first"""
	after, before, end = {}, {}, {k: k for k in range(len(whole))}		# end: for the first and the last of a chain the other end
	for n in range(max(map(len, whole), default=0) // TILE_BYTES * TILE_BYTES, 0, -TILE_BYTES):
		begins = {}
		for k, data in enumerate(whole):
			if k not in before and len(data) > n:
				begins.setdefault(data[:n], []).append(k)
		for k, data in enumerate(whole):
			if k in after or len(data) <= n or len(data) % TILE_BYTES:
				continue
			them = begins.get(data[-n:], ())
			if (other := next((j for j in them if end[k] != j), None)) is not None:		# not the first one of its own chain
				them.remove(other)
				after[k], before[other] = other, k
				first, last = end[k], end[other]
				end[first], end[last] = last, first
	out = []
	for k in range(len(whole)):
		if k not in before:
			while k is not None:
				out.append(whole[k])
				k = after.get(k)
	assert len(out) == len(whole)
	return out


def job(at, more, place, size):
	"""One line of a list: as in the packet. at: a name from Tiles.put; place: VRAM words from the first tile on, or the address there."""
	return f'\t.word .loword({at}) + {more}\n\t.byte ^{at}, ${UP_VRAM:02X}\n\t.word {place}, {size}'


def colour_runs(wanted, shared, at_first):
	"""[(first place, bytes)]: as few transfers as possible for {place in the palette memory: colour}. What lies between two of them is sent along when nobody
	else changes it: not another sprite's colour, not the weapons' (palette 4), not one of the two palettes that the interface borrows"""
	runs = []
	for place in sorted(wanted):
		if runs:
			last = runs[-1][-1]
			if place == last + 1 or place >> 4 == last >> 4 and 128 + 6 * 16 > place and place >> 4 != 12 and not any(k in shared for k in range(last + 1, place)):
				runs[-1] += range(last + 1, place + 1)
				continue
		runs.append([place])
	return [(run[0], b''.join(wanted.get(k, at_first[k - 128]).to_bytes(2, 'little') for k in run)) for run in runs]


def reach(sprite, number):
	"""How far its pictures reach from the middle: left, right, up, down, all of them >= 0"""
	parts = [p for f in range(len(sprite.frames)) for d in range(sprite.ways) for p in art.from_middle(number, f, d, sprite)] or [art.Part(0, 0, 8, 0)]
	return max(0, -min(p.x for p in parts)), max(p.x + p.size for p in parts), max(0, -min(p.y for p in parts)), max(p.y + p.size for p in parts)


def near_items(near, number):
	"""The near sprites of a room as the game counts them: the same tiles with the same pictures, the same item. Two others that are never needed together may lie
	in the same tiles as well: those are two items, and each is in the other's way. -> ([sprite of each item], {sprite: item})"""
	art_has = next(r for r in art.rooms(False) if r.number == number).sprites
	what = {n: (tuple(cells), tuple(tiles), frozenset(art_has[n][1])) for n, (cells, tiles) in near.items()}
	first = {}
	for n in near:
		first.setdefault(what[n], n)
	items = sorted(first.values())
	return items, {n: items.index(first[what[n]]) for n in near}


def turns(thing, cells, every):
	"""Are the pictures of a slot in places.txt turning ones?"""
	return thing == HERS or every == places.ALL and cells <= TURN_SIZE


def other_index(tiles, index, new):
	"""Tiles in which the pixels of one colour have another one"""
	out = bytearray(tiles)
	for t in range(0, len(tiles), TILE_BYTES):
		for y in range(8):
			rows = [t + 2 * y, t + 2 * y + 1, t + 16 + 2 * y, t + 17 + 2 * y]
			hit = 0xFF
			for plane, r in enumerate(rows):
				hit &= tiles[r] if index >> plane & 1 else ~tiles[r] & 0xFF
			for plane, r in enumerate(rows):
				out[r] = out[r] & ~hit & 0xFF | (hit if new >> plane & 1 else 0)
	return bytes(out)


class Turn:
	"""A kind of thing whose pictures turn: thing = the object that shows it (0: the puff and the words), key = the number of its first picture, places = cells that are kept for it"""

	def __init__(self, thing, number, key, sprite, where, priority, palette=None):
		self.thing, self.sprite, self.key, self.places, self.priority = thing, number, key, where, priority
		self.palette = sprite.palette if palette is None else palette
		self.pictures, self.rows, self.key_of, known = [], [], {}, {}
		each = max(max(map(len, sprite.frames)), 2) // 2
		def shows(f, d):
			big, small, _ = art.in_slot(sprite.frames[f][min(d, len(sprite.frames[f]) - 1)].parts)
			return tuple(big), tuple(small)
		for f, ways in enumerate(sprite.frames):
			for d, way in enumerate(ways):
				what = shows(f, d)
				if what not in known:
					known[what] = key + len(self.pictures)
					self.pictures.append(way.parts)
					at = 4 * (each * f + d // 2)
					self.rows.append(at if shows(f, d & ~1) == shows(f, d | 1) else at + 2 * (d % 2) + 1)
				self.key_of[f, d] = known[what]
		sizes = [(len(big), len(small)) for big, small in known]
		self.cells = max(b + (s + 3) // 4 for b, s in sizes)
		self.size = 0 if all(s == (0, 1) for s in sizes) else 2 * self.cells		# TG_SIZE


class Loads:
	def __init__(self):
		agree()
		self.crowds = number_in('sprites/slots.s', r'many_count:\s*\.res\s+') // 2		# so many kinds the loader can count, a word each
		self.stand_in = number_in('sprites/draw.inc', r'QUOTE_KEPT\s*=\s*') + 1		# entries that are free in every frame: Quote's, and the one that nobody gets
		self.places, self.tiles = with_same(places.read()), Tiles()
		self.out, self.needs, self.pictures, self.rows, self.rooms = [], [], {}, {}, []
		self.count = dict(pictures=0, most=0, parts=0)
		self.items = {}			# for each room the number of each near sprite
		self.named = set()		# lists that small.py's tables name
		self.turn_rooms, self.turn_cells, self.turn_out = {}, {}, []

	# ---- One picture of an object with a slot
	def picture(self, parts, colours=None, goes_to=0, instead=None):
		"""The label of the list of jobs (LIST_* in slots.inc) that puts these parts into a slot. The same parts get the same list.
		colours: {place in the palette memory: colour} that go with them; goes_to = the slot's place in VRAM then.
		instead: (index in the palette, another one that its pixels get)"""
		big, small, _ = art.in_slot(parts)
		key = tuple(big), tuple(small), tuple(sorted((colours or {}).items())), goes_to if colours else 0, instead
		if key in self.pictures:
			return self.pictures[key]
		cells = [[w] for w in big] + [small[k:k + 4] for k in range(0, len(small), 4)]
		jobs = []			# (at, more, place, size)
		for first in range(0, len(cells), 8):
			halves = [self.tiles.halves(c) for c in cells[first:first + 8]]
			if instead:
				halves = [tuple(other_index(h, *instead) for h in pair) for pair in halves]
			upper, lower = b''.join(h[0] for h in halves), b''.join(h[1] for h in halves)
			row = first // 8 * 32 * TILE_WORDS
			if len(upper) == 512:			# one transfer: they have to lie together
				jobs.append((self.tiles.put(upper + lower), 0, row, len(upper + lower)))
			else:
				jobs += [(self.tiles.put(half), 0, place, len(half)) for half, place in ((upper, row), (lower, row + 16 * TILE_WORDS)) if half]
		label = self.pictures[key] = f'l_{len(self.pictures)}'
		if colours:			# whoever sends the list adds goes_to to every place; of a colour's place the console takes the lower byte only
			first, data = min(colours), b''.join(colours[place].to_bytes(2, 'little') for place in sorted(colours))
			assert sorted(colours) == list(range(first, first + len(colours))), 'colours that do not lie together'
			at = self.tiles.put(data)
			cost = len(data) + JOB_COST + sum(j[3] + JOB_COST for j in jobs)
			assert cost <= AT_ONCE
			self.out += [f'{label}:\t.word {cost}, {8 * (1 + len(jobs))}, 0', f'\t.word .loword({at})\n\t.byte ^{at}, ${UP_CGRAM:02X}\n\t.word {first - goes_to & 0xFF}, {len(data)}']
			self.out += [job(*j) for j in jobs]
			self.count['pictures'] += 1
			return label
		groups, cost = [[]], sum(j[3] + JOB_COST for j in jobs)
		for j in jobs:
			if cost > AT_ONCE and sum(k[3] + JOB_COST for k in groups[-1] + [j]) > PART:
				groups.append([])
			groups[-1].append(j)
		for k, group in enumerate(groups):
			follows = f'{label}_{k + 1}' if k + 1 < len(groups) else '0'
			self.out += [f'{label}{f"_{k}" * bool(k)}:\t.word {sum(j[3] + JOB_COST for j in group)}, {8 * len(group)}, {follows}'] + [job(*j) for j in group]
		self.count['pictures'] += 1
		self.count['most'] = max(self.count['most'], cost)
		self.count['parts'] += len(groups) > 1
		return label

	def sprite_rows(self, number, sprite, table_rows):
		"""The label of a list with a row for each frame: what has to be sent for its two pictures (SD_ROWS). A sprite has it once for all rooms"""
		if number not in self.rows:
			labels = [[self.picture(w.parts) for w in f] for f in sprite.frames]
			self.rows[number] = f'u_{number}'
			self.out += [f'u_{number}:'] + [f'\t.word {a}, {b}' for a, b in table_rows(labels)]
		return self.rows[number]

	# ---- A room
	def slots(self, number):
		"""[(object, cells, first cell, all, sprites, the line in places.txt)], one for each place. Those that give way are second to 14th: only the numbers 1 to 13
		have a bit in ways_served (slots.s). Those of turning pictures are no slots: turning"""
		out = [(o, cells, p, every, sprites, k) for k, (o, _, cells, where, every, sprites) in enumerate(self.places[number]['slot']) if not turns(o, cells, every) for p in where]
		ways = [s for s in out if s[3] == places.WAY]
		if not ways:
			return out
		first = next(s for s in out if s[0] and s not in ways)
		return [first, *ways, *(s for s in out if s is not first and s not in ways)]

	@lru_cache(None)
	def turning(self, number):
		"""[Turn] of a room, the rising words first: kinds of which all copies would show one picture if each kind had only its slot. Its keys are the different pictures"""
		by_name = {s.name: n for n, s in art.sprites().items()}
		out, key = [], OTHER_KEY
		for k, name in enumerate(art.WORDS):		# each has two frames
			out.append(Turn(0, by_name[name], WORD_KEY + 2 * k, art.sprites()[by_name[name]], [art.WORD_CELL], art.IN_FRONT))
		for o, _, cells, where, every, sprites in self.places.get(number, {}).get('slot', ()):
			for n in sprites if turns(o, cells, every) else ():
				if same := next((t for t in out if (t.thing, t.sprite) == (o, n)), None):
					same.places = [*same.places, *where]		# its slots stand in several lines
					continue
				room = next(r for r in art.rooms(False) if r.number == number)
				sprite = art.in_room(n, room.sprites[n][1]) if n in room.sprites else art.sprites()[n]
				palette = next(iter(room.sprites[n][1].values())) >> 9 & 7
				out.append(Turn(o, n, key if o else PUFF_KEY, sprite, where, art.PRIORITY if o else art.IN_FRONT, palette))
				key += len(out[-1].pictures) if o else 0
		assert key < TURN_KEYS_MOST, (number, key)
		for t in out:			# turns_ask (turns.s) may show another picture of the kind than the one for which the drawing has asked for entries (loop.inc)
			entries = [len(parts) for parts in t.pictures]
			assert max(entries) - min(entries) <= self.stand_in, f'room {number}, sprite {t.sprite}: a picture that stands in for another one can need {max(entries) - min(entries)} entries more, and {self.stand_in} are free'
		return out

	def turn_keys(self, number):
		"""{sprite: Turn}, without the rising words: they are no sprites of a room"""
		return {t.sprite: t for t in self.turning(number)[len(art.WORDS):]}

	def near_where(self, number):
		"""The quarters that each near sprite has, in the order of their bits"""
		near = self.places.get(number, {}).get('near', {})
		return [{q for c in near[n][0] for q in range(4 * c, 4 * c + 4)} | {places.quarter(t) for t in near[n][1]} for n in (near_items(near, number)[0] if near else ())]

	def slots_held(self, number):
		"""The quarters that each slot of a room has, in the order of slots()"""
		return [places.whole(p, cells) for _, cells, p, _, _, _ in self.slots(number)] if number in self.places else []

	def turn_choice(self, room):
		"""Where turning pictures can lie: (cells, how many of them are homes, the quarters that something always has)"""
		number, kinds, where, held = room.number, self.turning(room.number), self.near_where(room.number), self.slots_held(room.number)
		always, homes = set(), []
		for n, (kind, cells) in room.sprites.items():
			if kind == art.FIXED and n < art.IN_SLOT:
				for w, word in cells.items():
					q = places.quarter(word & 0x1FF)
					always |= set(range(q, q + 4)) if w & art.BIG_CELL else {q}
		for t in kinds:
			homes += [c + k for c in t.places for k in range(t.cells if t.size else 1) if c + k not in homes]
		assert len(homes) <= 16, number
		of_slots = set().union(*held) if held else set()
		assert not {q // 4 for q in of_slots} & {q // 4 for q in always} & set(homes), number		# turn_hold empties a slot's cells
		def users(c):
			return sum(bool(w & places.whole(c, 1)) for w in where)
		first = art.SHOTS_CELL + art.SHOTS_CELLS + ICON_CELLS
		open_ = [c for c in range(first, places.CELLS) if c not in homes and not places.whole(c, 1) & of_slots]
		free = [c for c in open_ if not places.whole(c, 1) & always]
		small = any(not t.size for t in kinds)
		parts = [c for c in open_ if small and c not in free and not places.whole(c, 1) <= always]
		runs = [c for c in free if c % 8 < 6 and {c + 1, c + 2} <= set(free)]		# where a word can lie
		runs.sort(key=lambda c: (sum(users(c + k) for k in range(3)), c))
		cells = list(homes)
		def add(some):
			cells.extend(c for c in some if c not in cells and len(cells) < TURN_CELLS_MOST)
		if number in self.places or any(t.size == 0 for t in kinds):
			add(parts[:3])
		for c in runs[:1]:
			add(range(c, c + 3))
		if len(kinds) > len(art.WORDS):
			add(sorted(free, key=lambda c: (users(c), c)))
		else:
			for c in runs:			# nothing but words turns here
				if not set(range(c, c + 3)) & set(cells):
					add(range(c, c + 3))
				if len(cells) >= 12:
					break
		return cells, len(homes), always

	def turn_lends(self, room):
		"""In rooms with fewer than three places for a rising word: the first and the last three cells of the shots, which turns.s may borrow (weapon_lend in weapon.s)"""
		number, (cells, _, always) = room.number, self.turn_choice(room)
		if not any(art.sprites()[STARS].id == n for n in room.sprites) or word_places(cells) >= len(art.WORDS):
			return []
		lends = [*range(art.SHOTS_CELL, art.SHOTS_CELL + 3), *range(art.SHOTS_CELL + art.SHOTS_CELLS - 3, art.SHOTS_CELL + art.SHOTS_CELLS)]
		taken = set().union(always, *self.near_where(number), *self.slots_held(number))
		assert lends == LENDS and len(cells) + len(lends) <= TURN_CELLS_MOST and not any(places.whole(c, 1) & taken for c in lends), number
		return lends

	def turn_lines(self, room):
		"""What turns.s has to know of a room: TURN_* in slots.inc. Out: for each near sprite the bits of the cells that it shares with turning pictures"""
		number, kinds, where, held = room.number, self.turning(room.number), self.near_where(room.number), self.slots_held(room.number)
		cells, own, always = self.turn_choice(room)
		lends = self.turn_lends(room)
		cells = cells + lends
		homes, users = cells[:own], lambda c: sum(bool(w & places.whole(c, 1)) for w in where)
		index, name = {c: k for k, c in enumerate(cells)}, f'turns_of_{number}'
		out = [f'{name}_cells:']
		near_bits = [0] * len(where)
		for c in cells:
			mine = places.whole(c, 1)
			near = [k for k, w in enumerate(where) if w & mine]
			slots = [k for k, w in enumerate(held) if w & mine] + ([LENT_SLOT + lends.index(c) // 3] if c in lends else [])		# a slot that nobody has: its bit is set while the run is not lent
			for k in near:
				near_bits[k] |= 1 << index[c]
			out.append(f'\t.word {art.cell_tile(c)}, ' + ', '.join(f'${sum(1 << k for k in near) >> 16 * w & 0xFFFF:04X}' for w in range(2)) + ', '
				+ ', '.join(f'${sum(1 << k for k in slots) >> 16 * w & 0xFFFF:04X}' for w in range(3)) + ', 0, 0')
		lines, groups = {}, []
		for g, t in enumerate(kinds):
			group = f'{name}_g{g}'
			for k, parts_ in enumerate(t.pictures):
				lines[t.key + k] = f'\t.word {self.picture(parts_)}, .loword({group}), {t.rows[k]}, 0'
			at = index[t.places[0]]
			lists = '0'
			if t.size > 2:
				n = t.size // 2
				found = [c for c in cells if c not in lends and c % 8 + n <= 8 and all(c + k in index and c + k not in lends for k in range(n))]
				chosen = [c for c in t.places]
				for c in sorted(found, key=lambda c: (index[c] >= len(homes) and users(c), c in homes, index[c])):		# side by side in as many ways as there are
					if c not in chosen and (c in homes or not any(abs(c - d) < n for d in chosen)):
						chosen.append(c)
				chosen += lends[::3]			# last of all, what the shots lend
				lists = f'.loword({name}_p{g})'
				groups.append(f'{name}_p{g}:\t.word ' + ', '.join(', '.join(str(2 * index[c + k]) for k in range(n)) for c in chosen) + ', $FFFF')
			groups.append(f'{group}:\t.word {2 * t.key}, {2 * (t.key + len(t.pictures) - 1)}, {t.size}, {1 if not t.size else 2 if t.size == 2 else 4}, ${t.palette << 9 | t.priority:04X}, {int(not t.thing)}, {lists}, '
				+ f'{2 * at}, {2 * (at + len(t.places))}')
		count = max(lines) + 1
		out += [f'{name}_keys:'] + [lines.get(k, f'\t.word 0, .loword({name}_g0), 0, 0') for k in range(count)] + groups
		taken = [8 * index[c] + 2 * (q % 4) for c in cells for q in sorted(places.whole(c, 1) & always)]
		out.append(f'{name}_taken:\t.word ' + ', '.join(map(str, taken + [0xFFFF])))
		beside = [sum(1 << index[c] for c in homes if places.whole(c, 1) & h) for h in held]
		out.append(f'{name}_slots:\t.word ' + ', '.join(f'${b:04X}' for b in beside) if any(beside) else f'{name}_slots = 0')
		out.append(f'{name}:\t.word .loword({name}_cells), {2 * len(cells)}, {2 * len(homes)}, .loword({name}_keys), {2 * count}, .loword({name}_taken), .loword({name}_slots), ${0xC000 if lends else 0:04X}')
		self.turn_out += out
		self.turn_rooms[number] = name
		self.turn_cells[number] = cells
		return near_bits

	@lru_cache(None)
	def quick(self, number):
		"""{sprite: number of its slot} of those that all copies share and that lie in one place."""
		out = {}
		for k, (o, cells, p, every, sprites, line) in enumerate(self.slots(number)):
			if every == places.ALL and len(self.places[number]['slot'][line][3]) == 1 and o:
				out.update({s: k for s in sprites})
		others = {s for _, _, _, every, sprites, _ in self.slots(number) if every != places.ALL for s in sprites}
		return {s: k for s, k in out.items() if s not in others}

	def uses(self, number, thing, sprite):
		"""Slots in which an object may show this sprite, best first."""
		mine, slots, own = self.places[number], self.slots(number), SAME.get(thing, thing)
		def fits(line):		# of the slots made for others those that all copies share are not for it: they would show its picture, or it would show theirs
			return sprite in line[5] if line[0] == own else line[4] != places.ALL
		lines = [k for k in mine['uses'].get(thing, ()) if fits(mine['slot'][k])]
		return [k for line in lines for k, s in enumerate(slots) if s[5] == line]

	def room(self, number, sprites, bank, table_rows, rows_of):
		"""All tables of one room, LOADS_* in slots.inc. sprites: {number: Sprite}, those with + IN_SLOT too; bank: where its pictures are; table_rows: that of pictures.py;
		rows_of[number]: rows of its table."""
		mine, slots = self.places[number], self.slots(number)
		items, item = near_items(mine['near'], number)
		self.items[number] = item
		assert len(items) <= NEAR_MOST and len(slots) <= SLOTS_MOST, number
		turned = self.turn_keys(number)
		art_room = next(r for r in art.rooms() if r.number == number)
		for thing, lines in mine['uses'].items():		# nobody may be without one: the gaudis that fly and die in room 39 have those that were made for the sleeping one and give way
			assert any(n in turned or self.uses(number, thing, n) for k in lines for n in mine['slot'][k][5]), (number, thing, 'has slots in places.txt, and none is for it')
		colours, at_first = art.shared_places(number), art.first_colours(number)
		by_boss = art.sent_by_boss(number)
		shared = {place for wanted in colours.values() for place in wanted}

		def colours_of(some):
			out = {}
			for n in some:
				for place, colour in colours.get(n, {}).items():
					assert out.setdefault(place, colour) == colour, (number, some, 'two colours for one place')
			return out

		def colour_jobs(wanted):
			jobs = []
			for place, data in colour_runs(wanted, shared, at_first):
				at = self.tiles.put(data)
				jobs.append((len(data), f'\t.word .loword({at})\n\t.byte ^{at}, ${UP_CGRAM:02X}\n\t.word {place}, {len(data)}'))
			return jobs

		def clash(some, others):
			return any(colours[b].get(place, colour) != colour for a in some if a in colours for b in others if b in colours for place, colour in colours[a].items())
		near_shows = [[n for n in mine['near'] if item[n] == k] for k in range(len(items))]
		slot_shows = [sprites for _, _, _, _, sprites, _ in slots]
		where, held = self.near_where(number), self.slots_held(number)

		def mask(bits, words):
			value = sum(1 << b for b in bits)
			return ', '.join(f'${value >> 16 * w & 0xFFFF:04X}' for w in range(words))

		def beside(got, shows, me, own=()):		# what shares a tile with these, or a place in a palette for another colour: the near sprites, the slots
			return mask([k for k, w in enumerate(where) if k != me and (w & got or clash(shows, near_shows[k]))], 2) + ', ' + mask([k for k, w in enumerate(held)
				if k + NEAR_MOST != me and k not in own and (w & got or clash(shows, slot_shows[k]))], 3)

		def strange(thing, n, k):		# in a slot made for others, would its own sprite bring colours for a place where somebody has another one, and no list of the slot knows it?
			mine = any(n in shows and it == SAME.get(thing, thing) for shows, (it, *_) in zip(slot_shows, slots))
			return mine and n not in slot_shows[k] and any(clash([n], shows) and not clash(slot_shows[k], shows) and not got & held[k]
				for shows, got in [*zip(near_shows, where), *(pair for m, pair in enumerate(zip(slot_shows, held)) if m != k)])

		def own_slots(k):		# slots of objects that show this near sprite when there are many of them, or no boss beside them
			kinds = {thing for thing, (_, own) in mine['many'].items() if any(item[n] == k for n in own)}
			return {s for s, (thing, *_) in enumerate(slots) if (thing in kinds or any(item.get(n) == k for n in slot_shows[s])) and held[s] & where[k]}
		out = self.out
		# Who needs what
		lines, many = [], []
		for thing in sorted({*mine['needs'], *mine['many']}):
			index = '$FFFF'
			if thing in mine['many']:
				count, own = mine['many'][thing]
				index = 2 * len(many)
				many.append(f'\t.word {count}, {mask({item[n] for n in own}, 2)}')
			lines.append((thing, f'\t.word {mask({item[n] for n in mine["needs"].get(thing, ())}, 2)}, {index}, 0'))
		if len(many) > self.crowds:
			last = max(mine['many'])
			assert (number, len(many), last, mine['many'][last][0]) == CROWD_TOO_MANY, f'room {number}: {len(many)} kinds in "many" of places.txt, and many_count of slots.s has places for {self.crowds}'
		numbers = {thing: k + 1 for k, (thing, _) in enumerate(lines)}
		assert max(numbers, default=0) < TYPES
		self.needs += [f'needs_{number}:\t.byte ' + ', '.join(str(numbers.get(t, 0)) for t in range(TYPES))]
		out += [f'lines_{number} = * - 8'] + [text for _, text in lines]
		out += [f'many_{number}:'] + many + ['\t.word 0']
		# The near sprites: what is in their way, and their jobs
		jobs = []
		for n in items:
			cells, rest = mine['near'][n]
			words = list(next(s for s in art.rooms() if s.number == number).sprites[n][1])
			big, small = [[w] for w in words if w & art.BIG_CELL], [w for w in words if not w & art.BIG_CELL]
			whole = 4 * (len(cells) - len(big))
			halves = [self.tiles.halves(c) for c in big + [small[k:k + 4] for k in range(0, whole, 4)]]
			upper, lower = b''.join(h[0] for h in halves), b''.join(h[1] for h in halves)
			rest_at = self.tiles.put(b''.join(self.tiles.small[(w & 0xFFF) * 32:(w & 0xFFF) * 32 + 32] for w in small[whole:])) if rest else None
			mine_jobs, k = [], 0
			while k < len(cells):
				m = k + 1
				while m < len(cells) and cells[m] == cells[m - 1] + 1 and cells[m] % 8:
					m += 1
				place = VRAM + art.cell_tile(cells[k]) * TILE_WORDS
				mine_jobs += [job(self.tiles.put(half[64 * k:64 * m]), 0, row, 64 * (m - k)) for half, row in ((upper, place), (lower, place + 16 * TILE_WORDS))]
				k = m
			mine_jobs += [job(rest_at, 32 * k, VRAM + t * TILE_WORDS, 32) for k, t in enumerate(rest)]
			mine_jobs = [text for _, text in colour_jobs(colours_of(k for k in near_shows[item[n]] if k not in by_boss))] + mine_jobs
			jobs.append((f'j_{number}_{n}', mine_jobs))
		in_turns = self.turn_lines(art_room)
		out += [f'near_{number}:'] + [f'\t.word {beside(w, near_shows[k], k, own_slots(k))}, {label}, {label} + {8 * len(j)}, {mask(own_slots(k), 3)}, ${in_turns[k] & 0xFFFF:04X}, ${in_turns[k] >> 16:04X}\n\t.res 8'
			for k, (w, (label, j)) in enumerate(zip(where, jobs))]
		for label, j in jobs:
			out += [f'{label}:'] + j
		# The slots
		ways = {k for k, s in enumerate(slots) if s[3] == places.WAY}
		assert ways <= set(range(1, 14)), (number, 'bits of ways_served in slots.s')
		out += [f'slots_{number}:']
		for k, (thing, cells, p, every, _, _) in enumerate(slots):
			tile = art.cell_tile(p)
			out.append(f'\t.word {tile}, {VRAM + tile * TILE_WORDS}, {beside(held[k], slot_shows[k], k + NEAR_MOST)}, {int(every)}')
		quick = self.quick(number)
		out += [f'shared_{number}:\t.word ' + ', '.join([str(2 * k) for k in sorted(set(quick.values()))] + ['$FFFF'])]
		# The sprites
		lists = {}
		for n, (kind, cells) in next(r for r in art.rooms() if r.number == number).sprites.items():
			if kind == art.FIXED or n >= art.IN_SLOT or n in turned:
				continue
			slot_key = n if kind == art.SLOT else n + art.IN_SLOT if n + art.IN_SLOT in sprites else None
			sprite = sprites[n]
			left, right, up, down = reach(sprite, n)
			ahead = 48 if slot_key and any(sum(p.size == 16 for p in w.parts) * 128 > AT_ONCE for f in sprite.frames for w in f) else 0	# this one takes more than one frame
			box = right + ahead + 15, 255 + left + right + 2 * ahead, down + ahead - 16, 224 + up + down + 2 * ahead
			users = {t: [k for k in self.uses(number, t, n) if not strange(t, n, k)] for t in mine['uses']} if slot_key else {}
			users = {t: tuple(k) for t, k in users.items() if k}
			brings = slot_key and n in colours and n not in by_boss
			palette = next(iter(cells.values())) >> 9 & 7
			out.append(f'.export s_{number}_{n} : far')
			out.append(f's_{number}_{n}:\t.word {rows_of[n]}, ' + ', '.join(f'.loword({v})' for v in box) + f', {mask([item[n]] if n in item else [], 2)}, '
				+ (f'.loword(t{number}_{n})' if kind == art.NEAR else '0') + ', ' + (f'.loword(t{number}_{slot_key}), {self.sprite_rows(n, sprite, table_rows)}' if slot_key else '0, 0')
				+ f', ${palette << 9 | art.PRIORITY:04X}, .loword(d{number}_{n}), ' + (f'.loword(c_{number}_{n})' if brings else '0'))
			for t, k in users.items():
				label = lists.setdefault(k, f'w_{number}_{len(lists)}')
				out.append(f'\t.word {t}, {label}')
			anyone = [k for k, s in enumerate(slots) if slot_key and n in s[4]]		# the slots that were made for this sprite: another one may be too small
			assert anyone or not slot_key, (number, n)
			label = lists.setdefault(tuple(dict.fromkeys(anyone)), f'w_{number}_{len(lists)}') if anyone else '0'
			out.append(f'\t.word $FFFF, {label}')			# for a type that is not among them
			if brings:
				jobs = colour_jobs(colours[n])
				out += [f'c_{number}_{n}:\t.word {sum(size + JOB_COST for size, _ in jobs)}, {8 * len(jobs)}, 0'] + [text for _, text in jobs]
		out += [f'{label}:\t.word ' + ', '.join(str(2 * v) for v in k) + ', $FFFF' for k, label in lists.items()]
		self.imports += [f't{number}_{n}' for n in sprites if n >= art.IN_SLOT or self.kind(number, n) != art.FIXED] + [f'd{number}_{n}' for n in sprites if n < art.IN_SLOT and self.kind(number, n) != art.FIXED and n not in turned]
		out += [f'loads_{number}:\t.word needs_{number}, lines_{number}, many_{number}, near_{number}, slots_{number}, shared_{number}',
			f'\t.byte {bank}, 0', f'\t.word {mask({item[n] for n in mine["boss"]}, 2)}, .loword(turns_of_{number}_slots)']
		self.rooms.append(number)

	imports = []

	@staticmethod
	def kind(number, n):
		return next(r for r in art.rooms() if r.number == number).sprites[n][0]

	def write_turns(self):
		"""The rooms without a loader have rising words, too. And the colours of the words"""
		words = [t for t in self.turning(0)[:len(art.WORDS)]]
		for room in art.rooms():
			if room.number not in self.turn_rooms and any(n for n in room.sprites if room.sprites[n][0] == art.FIXED):
				self.turn_lines(room)
		names, lists = [], []
		for word in words[1:]:
			(place, colour), = art.changing_colours(word.sprite).items()
			assert place == COLOUR_OF_WORDS
			names.append(f'word_colour_{word.key}')
			at = self.tiles.put(colour.to_bytes(2, 'little'))
			lists += [f'{names[-1]}:\t.word {2 + JOB_COST}, 8, 0', f'\t.word .loword({at})\n\t.byte ^{at}, ${UP_CGRAM:02X}\n\t.word {place}, 2']
		assert not art.changing_colours(words[0].sprite)
		plain = [self.picture(parts, instead=(15, 1)) for parts in words[1].pictures]
		(number, (place, colour)), = [(room.number, one) for room in art.rooms() for one in art.dark_colours(room.number).items()]
		assert number == 68		# object 282 asks for it (src/engine), and there is one list
		at = self.tiles.put(colour.to_bytes(2, 'little'))
		lists += [f'dark_colour:\t.word {2 + JOB_COST}, 8, 0', f'\t.word .loword({at})\n\t.byte ^{at}, ${UP_CGRAM:02X}\n\t.word {place}, 2']
		self.out += lists
		self.turn_out += ['.export DARK_COLOUR : far', 'DARK_COLOUR:\t.word .loword(dark_colour)']
		self.turn_out += ['.export TURN_COLOURS : far', 'TURN_COLOURS:\t.word ' + ', '.join(f'.loword({n})' for n in names) + ', ' + ', '.join(plain)]
		most = max(self.turn_rooms) + 1
		self.turn_out += ['.export ROOM_TURNS : far', 'ROOM_TURNS:\t.word ' + ', '.join(f'.loword({self.turn_rooms[n]})' if n in self.turn_rooms else '0' for n in range(most))]
		print('turning pictures: ' + ', '.join(f'room {n}: {len(self.turning(n)) - len(words)} kinds, {len(self.turn_cells[n])} cells' for n in sorted(self.turn_rooms) if len(self.turning(n)) > len(words)))

	def write(self):
		self.write_turns()
		text = ['; What the loader knows of the rooms, and the tiles that it sends. Made by loads.py.', '.p816', '.segment "SPRITELOADS"', '.export ROOM_LOADS : far']
		named = sorted(self.named)
		text += ['.export ' + ', '.join(f'{n} : far' for n in named[k:k + 12]) for k in range(0, len(named), 12)]
		text += ['.import ' + ', '.join(f'{n} : far' for n in self.imports[k:k + 12]) for k in range(0, len(self.imports), 12)]
		text += ['ROOM_LOADS:\t.word ' + ', '.join(f'.loword(loads_{r.number})' if r.number in self.rooms else '0' for r in sorted(art.rooms(), key=lambda r: r.number))]
		text += [re.sub(r'(?<!\()\b(?:[jlsuw]|near|slots|needs|lines|many|shared|loads)_\d+(?:_\d+)*\b(?! ?[:=])', r'.loword(\g<0>)', line) if '.word' in line else line for line in self.out + ['.segment "TURNLOADS"'] + self.turn_out]
		text += ['.segment "SPRITETABLES1"', '.export ROOM_NEEDS : far', 'ROOM_NEEDS:'] + once(self.needs)
		self.tiles.lay()
		text += [f'{name} = tiles_{bank} + {at}\n.export {name} : far' for name, (bank, at) in self.tiles.at.items()]
		for old in art.OUT.glob('tiles_*.bin'):		# of a build that had more of them
			old.unlink()
		for k, data in enumerate(self.tiles.banks):
			(art.OUT / f'tiles_{k}.bin').write_bytes(data)
			text += [f'.segment "SPRITETILES{k}"', f'.export tiles_{k} : far', f'tiles_{k}:\t.incbin "tiles_{k}.bin"']
		(art.OUT / 'loads.s').write_text('\n'.join(text) + '\n')
		print(f'loader: {len(self.rooms)} rooms, {self.count["pictures"]} pictures for slots (the dearest costs {self.count["most"]}, {self.count["parts"]} in several frames), {sum(map(len, self.tiles.banks))} bytes of tiles')
