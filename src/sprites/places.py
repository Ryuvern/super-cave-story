#!/usr/bin/env python3
# Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
"""Gives everything that comes and goes in sprite memory a place of its own, for each room that does not fit at once, and writes it to places.txt:
sprites that are loaded near the screen, and the slots of objects whose pictures are sent one by one. With fixed places
nothing has to be looked for while the game runs, and pictures of near sprites can be code.

	places.py [ROOM...]		find the places again, of all rooms or of these: tools/art/fit.py works out what can be near the screen together, and
					met.txt and met_story.txt add what is there in scenes and fights. Eight minutes with 40 processes (JOBS)
	places.py --check		only look whether places.txt still holds

What has to hold in every group of things that can be near the screen together: no two share a tile. A slot lies in one row of 8 cells or, when it is
longer, begins in the first column. A small slot may have several places: then one of them has to be free in every group.
"""
import os
import random
import struct
import sys
import time
from collections import Counter, defaultdict
from concurrent.futures import ProcessPoolExecutor
from pathlib import Path

os.environ['PYTHONDONTWRITEBYTECODE'] = sys.dont_write_bytecode = '1'
import art

sys.path.append(str(art.PROJECT / 'tools/art'))
OUT = Path(__file__).with_name('places.txt')
CELLS = 128
JOBS = int(os.environ.get('JOBS', 5))
SECONDS = int(os.environ.get('SECONDS', 60))	# for each way of trying
APART = 'OBJ_XP', 'OBJ_X_TREAD', 'OBJ_UD_PELLET'		# kinds whose sprites are seen at the same time: a slot for each sprite
ALL, WAY = 1, 2				# marks of a slot: all copies show its picture; it gives way
# Beside a boss there is not always room for all pictures of the enemies that he meets. They show themselves in a few slots then, and those give way to what is
# his. Room: (a sprite of his, objects with their sprites, number of slots, cells of each, what can be there at once instead of all that tools/art/fit.py says).
# Each of the last is (what is taken out of its group, what is put in): a kind, a sprite, or ('BESIDE', copy)
TARGETS = ('OBJ_X_TARGET', 0), ('OBJ_X_TARGET', 1), ('OBJ_X_TARGET', 2), ('OBJ_X_TARGET', 3)
FIELD, FISH, SHOTS = 'SPR_FORCEFIELD', 'SPR_X_FISHY_MISSILE', 'SPR_GAUDI_FLYING_SHOT'
A, B, C, D = (('BESIDE', copy) for copy in range(4))
BESIDE = {39: ('SPR_X_BODY', (153, 154, 155), ('SPR_GAUDI', 'SPR_GAUDI_DYING', 'SPR_GAUDI_FLYING'), 4, 2, (
	((FISH, FIELD), (SHOTS, A, B)),					# his targets, two gaudis
	((FISH,), (SHOTS, A)),						# ... at an end of the hall
	((*TARGETS, FIELD), (SHOTS, A)),				# the targets are gone, the fish come
	(TARGETS, (SHOTS,)),
	((*TARGETS, FISH, FIELD), (SHOTS, A, B, C, D)),			# he sleeps
))}
# What he shoots flies after Quote, further than he himself can be seen: there it is beside all pictures of those enemies. Without this line a fish of the fighting
# machine has no picture as long as gaudis are near and he is not.
# (it, what wants other colours in its palette: one of these two always stays away)
FLIES = {39: (FISH, 'SPR_MOVING_BLOCK')}
# What an object shoots or makes, when the sprite of that comes and goes too: it is there with its maker, so the first shot can be seen in its first frame. Without a
# line here it is asked for when the shot is there, and comes one or two frames later. Left out are four whose place somebody has who may stand beside the maker:
# 51 -> 49, 54 -> 53 (room 10), 274 -> 273 (room 56), 333 -> 146 (room 87). And two of Ballos the man's (340), who is there until his second body has come and the
# stones around it (342, 346) need the room: his smile 341, which waits 50 steps before the fight anyway, and 332. With them the stones would have no picture for 470 frames.
# His bones (331) are not named with him either: 332, which throws them, asks for them, and he stays above the room as long as the fight lasts, so they would have a place to the end
# A new line here changes what is needed together: places.py for the rooms concerned
MAKES = {35: (103,), 42: (257,), 44: (45,), 49: (50,), 82: (11,), 147: (148,), 155: (156,), 173: (174,), 176: (177,), 187: (188,), 200: (202,), 213: (214,), 232: (233,),
	236: (237,), 283: (301,), 285: (286,), 288: (287,), 311: (312,), 317: (319,), 320: (321,), 324: (323,), 332: (331,), 339: (338,), 340: (333,), 342: (345,), 350: (312,)}
# Made without end while somebody stays there: more of them than the walks and the map show together, so their pictures are loaded whole (`many`), beside these others.
# Room: (the kind, objects that can be in sight then). The wild Toroko throws a block every three seconds, each becomes a flower that lives until it is shot, and King
# lies in the hut's door, in sight of most of the fight
CROWDS = {35: (142, (61, 140))}
# Whom Quote carries through a room: Curly, asleep or awake. She is with him everywhere, so beside all that the room has: her place may not lie on anybody's. Without this line a
# beaten mesa of the Heavy Press' room has no picture as long as he carries her (one of its cells is hers).
CARRIED = 259, 320
HEAD = '''# Cave Story for the SNES, by Ryuvern, 2027. Licence: GPLv3, see LICENCES.md
# Places in sprite memory of what comes and goes, made by places.py. Fields are separated by tabs, lists by blanks.
#	near	room, sprite, its whole cells (first the 16x16 ones in the order of sprites.bin, then one for four of 8x8), tiles for what is left of the 8x8 ones
#	slot	room, object (0 = the puff of a star block), its number among the copies, cells, first cells of the places it may have, "all" when all copies
#		of the object show its picture, "way" when it gives way to a boss, its sprites
#	uses	room, object, numbers of the "slot" lines of this room (from 0 on) in which it may show its picture, best first
#	needs	room, object, sprites that have to be there when it is near the screen
#	boss	room, near sprites that do not come while its boss is near the screen
#	many	room, object, so many of them near the screen: then its sprites are loaded whole, these ones
'''


def quarter(tile):		# a tile's number -> 4 * its cell + its place there
	return ((tile >> 5) * 8 + (tile >> 1 & 7)) * 4 + (tile >> 4 & 1) * 2 + (tile & 1)


def tile(quarter_):
	return art.cell_tile(quarter_ // 4) + (0, 1, 16, 17)[quarter_ % 4]


def whole(first, count):
	return {q for c in range(first, first + count) for q in range(4 * c, 4 * c + 4)}


class Room:
	"""What tools/art says of a room. An item is a near sprite (its number) or a slot ((object, copy) or (object, copy, sprite))."""

	def __init__(self, number):
		import cut
		import fit
		import met
		self.number = number
		room = fit.fitted(next(s for s in fit.S.stages() if s.id == number))
		known = {t.name: t.id for t in cut.sprite_table()}
		numbers = fit.object_names()
		mine = next(r for r in art.written() if r.number == number)
		met_there = met.read()[number]
		self.near = {n for n, (kind, _) in mine.sprites.items() if kind == art.NEAR} | {n for sprites, _ in met_there for n in sprites}
		cells = {n: list(mine.sprites[n][1]) for n in self.near}
		self.twin = {n: min(m for m in self.near if set(cells[m]) == set(cells[n])) for n in self.near}
		self.big = {n: sum(bool(w & art.BIG_CELL) for w in cells[n]) for n in self.near}
		self.small = {n: len(cells[n]) - self.big[n] for n in self.near}
		folder = next((art.ART / 'rooms').glob(f'{number:02d}_*'))
		self.first = struct.unpack_from('<H', (folder / 'slots.bin').read_bytes(), 2)[0]
		used = set()
		for kind, words in mine.sprites.values():
			for w, word in words.items() if kind == art.FIXED else ():
				q = quarter(word & 0x1FF)
				used |= set(range(q, q + 4)) if w & art.BIG_CELL else {q}
		self.spare = sorted({q for u in used if u // 4 < self.first for q in range(u // 4 * 4, u // 4 * 4 + 4)} - used)
		shared, pictures = room.shared(), art.sprites()

		def largest(sprite):
			return max(len(big) + (len(small) + 3) // 4 for f in pictures[sprite].frames for big, small, _ in (art.in_slot(w.parts) for w in f))
		# the slots of a kind, copy after copy
		self.slots, self.size, sprites_of = {}, {}, {}
		groups = [room.need(w, gone) for w in room.windows() for gone in room.moments()]
		for o in sorted(room.stream):
			own = sorted(known[s] for s in room.by_object[o] if known[s] in mine.sprites and mine.sprites[known[s]][0] != art.FIXED)
			sprites_of[o] = own
			for copy in range(max([slots.count(o) for _, slots in groups] + [slots.get(numbers.get(o, 0), 0) for _, slots in met_there])):
				for part in ([s] for s in own) if o in APART else (own,):
					item = (o, copy, *part) if o in APART else (o, copy)
					self.slots[item] = numbers.get(o, 0), o in shared, tuple(part)
					self.size[item] = largest(part[0]) if o in APART else room.stream[o] // 4
					assert self.size[item] >= max(map(largest, part)), (number, item, 'a picture larger than its slot')
		self.groups = set()
		for sprites, slots in groups:
			many = Counter(slots)
			self.groups.add(frozenset({self.twin[known[s]] for s in sprites if known.get(s) in self.near} | {i for i in self.slots if i[1] < many[i[0]]}))
		for sprites, slots in met_there:
			self.groups.add(frozenset({self.twin[n] for n in sprites} | {i for i in self.slots if i[1] < slots.get(numbers.get(i[0], 0), 0)}))
		self.boss, beside = [], ()
		if number in BESIDE:
			his, beside, shown, copies, cells_each, ways = BESIDE[number]
			for copy in range(copies):
				item = 'BESIDE', copy
				self.slots[item] = beside[0], WAY, tuple(sorted(known[s] for s in shown))
				self.size[item] = cells_each
				assert cells_each >= max(largest(known[s]) for s in shown), (number, 'a picture larger than its slot')
			things = lambda names: {self.twin[known[s]] if isinstance(s, str) else s for s in names}
			with_him = [g for g in self.groups if self.twin[known[his]] in g]
			alone, (flies, others) = self.groups - set(with_him), map(lambda s: things([s]), FLIES[number])
			self.groups = alone | {g - others | flies for g in alone if g & things(shown)} | {frozenset(g - things(out) | things(come)) for g in with_him for out, come in ways}
			with_him = set().union(*(g for g in self.groups if self.twin[known[his]] in g))
			self.boss = sorted(n for n in self.near if self.twin[n] not in with_him)
		for one in CARRIED:
			hers = {i for i, (o, _, _) in self.slots.items() if o == one}
			self.groups = set(self.groups) | {g - {i for i, (o, _, _) in self.slots.items() if o in CARRIED} | hers for g in self.groups if hers}
		self.groups = sorted((g for g in self.groups if not any(g < h for h in self.groups)), key=lambda g: sorted(map(str, g)))
		# where an object may show itself: in its own slots, else in those of what it can turn into, when they are large enough
		order = {i: k for k, i in enumerate(self.slots)}
		self.uses = {}
		for o in sorted(room.stream):
			other = {p for i in room.items if o in i.actor for p in i.actor if p in room.stream and room.stream[p] >= room.stream[o]} - {o}
			self.uses[numbers.get(o, 0)] = [order[i] for i in self.slots if i[0] == o] + [order[i] for i in sorted(self.slots, key=lambda i: (self.size[i], str(i))) if i[0] in other]
		self.uses.update({o: [order[i] for i in self.slots if i[0] == 'BESIDE'] for o in beside})
		# near sprites: what has to be there for whom
		common = room.common()
		boss = {o for i in room.items if i.x == 'boss' for o in i.kinds}
		self.needs, self.many = {}, {}
		for o in sorted(room.objects):
			want = room.by_object.get(o, set()) if o not in room.stream else set()
			want = want | room.effect_sprites(frozenset([o])) | (room.loose if o in boss else set())
			for p in room.stream:			# what it makes has a slot, but its other sprites may not
				if o == p:
					want = want - room.by_object[o]
			want = {known[s] for s in want - common if s in known} & self.near
			if want:
				self.needs[numbers.get(o, 0)] = sorted(want)
			if o in room.stream and o not in shared:
				own = room.by_object[o] - common
				threshold = next((n for n in range(2, 40) if n * room.stream[o] >= fit.resident_tiles(frozenset(own), room.apart())), 0)
				own = sorted(known[s] for s in own)
				if threshold and set(own) <= self.near:
					self.many[numbers.get(o, 0)] = threshold, own
		self.with_makers({numbers.get(o) for o in room.objects})
		if number in CROWDS:			# as many as have slots, and all their pictures
			kind, others = CROWDS[number]
			beside = {i for i, (o, _, _) in self.slots.items() if o in others}
			assert kind in self.many and {self.slots[i][0] for i in beside} == set(others), (number, 'CROWDS')
			more = [frozenset(beside | {i for i, (o, _, _) in self.slots.items() if o == kind}), frozenset(beside | {self.twin[n] for n in self.many[kind][1]})]
			self.groups = sorted((g for g in [*self.groups, *more] if not any(g < h for h in more)), key=lambda g: sorted(map(str, g)))

	def with_makers(self, objects):
		"""MAKES: the maker needs these sprites too, and they are in every group that it is in"""
		alone = dict(self.needs)
		for maker in sorted(objects & set(MAKES)):
			more = {n for made in MAKES[maker] for n in alone.get(made, ())} - set(alone.get(maker, ()))
			if not more:
				continue
			own = {self.twin[n] for n in alone.get(maker, ())} | {i for i, (number, _, _) in self.slots.items() if number == maker}
			self.needs[maker] = sorted(more | set(alone.get(maker, ())))
			self.groups = [g | {self.twin[n] for n in more} if not own or g & own else g for g in self.groups]


def beside(room):
	out = defaultdict(set)
	for g in room.groups:
		for a in g:
			out[a] |= g - {a}
	return out


def starts(room, size):
	return [c for c in range(room.first, CELLS + 1 - size) if (c % 8 == 0 if size > 8 else c // 8 == (c + size - 1) // 8)]


def solve(job):
	"""Places for all items but `loose`, as {item: quarters}, or None. The one that costs least goes where it disturbs those that are easy to move."""
	room, loose, seed, seconds = job
	near = beside(room)
	items = [i for i in sorted({*room.twin.values(), *room.slots}, key=str) if i != loose]
	size = {i: 4 * room.size[i] if i in room.slots else 4 * room.big[i] + room.small[i] for i in items}
	dice, begun = random.Random(seed), time.time()
	todo = sorted(items, key=lambda a: -size[a] - 0.01 * sum(size.get(b, 0) for b in near[a]))
	where, moved, steps = {}, Counter(), 0
	while todo and time.time() - begun < seconds:
		steps += 1
		a = todo.pop(0)
		there = defaultdict(list)
		for b in near[a]:
			for q in where.get(b, ()):
				there[q].append(b)

		def price(q):
			return sum((1 + moved[b]) * size[b] ** .5 for b in there.get(q, ()))
		cell = [sum(price(q) for q in range(4 * c, 4 * c + 4)) for c in range(CELLS)]
		if a in room.slots:
			n = room.size[a]
			place = min(starts(room, n), key=lambda c: (sum(cell[c:c + n]), sum(room.first <= e < CELLS and not cell[e] for e in (c - 1, c + n)), dice.random()))
			got = whole(place, n)
		else:
			count = room.big[a] + room.small[a] // 4
			order = sorted(range(room.first, CELLS), key=lambda c: (cell[c], dice.random()))
			got = {q for c in order[:count] for q in range(4 * c, 4 * c + 4)}
			free = {c for c in order[count:] if not cell[c]}		# better a quarter of a cell that is not whole any more
			rest = [q for q in room.spare + list(range(4 * room.first, 4 * CELLS)) if q not in got]
			rest.sort(key=lambda q: (price(q), q // 4 in free, dice.random()))
			got |= set(rest[:room.small[a] % 4])
		for b in {b for q in got for b in there.get(q, ())}:
			del where[b]
			todo.append(b)
			moved[b] += 1
		where[a] = got
		if len(todo) > 1 and dice.random() < .3:
			dice.shuffle(todo)
		if steps % 4000 == 0:
			moved = Counter({b: n * .3 for b, n in moved.items()})
	return None if todo else where


def runs(cells):
	return sum(c - 1 not in cells or c % 8 == 0 for c in cells)


def tidy(room, where, loose_places):
	"""Near sprites in as few pieces as possible: each piece is two uploads."""
	near = beside(room)
	for _ in range(4):
		for a in sorted(set(room.twin.values()), key=lambda a: -room.big[a]):
			taken = set().union(*(where[b] for b in near[a] if b in where))
			for item, places in loose_places.items():
				if a in near[item]:		# in each group the place that this one has there stays free
					for g in room.groups:
						if item in g and a in g:
							others = set().union(*(where[b] for b in g if b not in (a, item)))
							taken |= whole(next(p for p in places if not whole(p, room.size[item]) & (others | where[a])), room.size[item])
			count = room.big[a] + room.small[a] // 4
			cells = [c for c in range(room.first, CELLS) if not whole(c, 1) & taken]
			rest = {q for q in where[a] if not whole(q // 4, 1) <= where[a]}
			cells = [c for c in cells if not whole(c, 1) & rest]
			pieces, pick = [], []
			for c in cells:
				if pieces and pieces[-1][-1] == c - 1 and c % 8:
					pieces[-1].append(c)
				else:
					pieces.append([c])
			while len(pick) < count:
				left = count - len(pick)
				best = min(pieces, key=lambda p: (len(p) < left, len(p) if len(p) >= left else -len(p)))
				pieces.remove(best)
				pick += best[:left]
			if runs(pick) < runs([c for c in range(CELLS) if whole(c, 1) <= where[a]]):
				where[a] = {q for c in pick for q in range(4 * c, 4 * c + 4)} | rest
	return where


def places_for(room, where, loose):
	"""First cells for the item that has no fixed place, so that in every group one of them is free; None when there are none."""
	size, sets = room.size[loose], []
	for g in room.groups:
		if loose in g:
			taken = set().union(*(where[b] for b in g if b != loose))
			sets.append({c for c in starts(room, size) if not whole(c, size) & taken})
	out = []
	while any(sets):
		counts = Counter(c for s in sets for c in s)
		best = max(sorted(counts), key=lambda c: counts[c])
		out.append(best)
		sets = [s for s in sets if best not in s]
	return None if sets else out


def one_way(job):
	"""One attempt: (room, its lines or None). loose: the number of a small slot that may have several places, or None"""
	number, loose, seed = job
	room = Room(number)
	if loose is None:
		where, places = solve((room, None, seed, SECONDS)), {}
	else:
		small = sorted((i for i in room.slots if room.size[i] == 1), key=lambda i: (room.slots[i][1], str(i)))
		if loose >= len(small):
			return number, None
		where = solve((room, small[loose], seed, SECONDS))
		several = where and places_for(room, where, small[loose])
		if not several:
			return number, None
		places = {small[loose]: several}
	return number, where and lines(room, tidy(room, where, places), places)


def solved(rooms):
	"""{room: lines}: every room is tried in several ways side by side, the hard ones in more."""
	out = {}
	with ProcessPoolExecutor(JOBS) as pool:
		for ways in [(None, seed) for seed in range(2)], [(None, seed) for seed in range(2, 10)], [(loose, seed) for loose in range(24) for seed in range(2)]:
			jobs = [(n, *way) for n in rooms if n not in out for way in ways]
			for number, found in pool.map(one_way, jobs):
				if found:
					out.setdefault(number, found)
	missing = [n for n in rooms if n not in out]
	if missing:
		print(f'rooms {missing}: found no places', file=sys.stderr)
	return out


def lines(room, where, loose):
	out = []
	for n in sorted(room.twin):
		got = where[room.twin[n]]
		cells = [c for c in range(CELLS) if whole(c, 1) <= got]
		rest = sorted(q for q in got if q // 4 not in cells)
		out.append(('near', room.number, n, ' '.join(map(str, cells)), ' '.join(str(tile(q)) for q in rest)))
	for item, (number, shared, sprites) in room.slots.items():
		places = loose.get(item) or [min(where[item]) // 4]
		out.append(('slot', room.number, number, item[1], room.size[item], ' '.join(map(str, places)), ('-', 'all', 'way')[shared], ' '.join(map(str, sprites))))
	out += [('uses', room.number, o, ' '.join(map(str, slots))) for o, slots in sorted(room.uses.items())]
	out += [('needs', room.number, o, ' '.join(map(str, sprites))) for o, sprites in sorted(room.needs.items())]
	out += [('boss', room.number, ' '.join(map(str, room.boss)))] if room.boss else []
	out += [('many', room.number, o, n, ' '.join(map(str, sprites))) for o, (n, sprites) in sorted(room.many.items())]
	return ['\t'.join(map(str, row)) for row in out]


def read(path=OUT):
	"""{room: {'near': {sprite: (cells, tiles)}, 'slot': [(object, copy, cells, places, all, sprites)], 'uses': {object: [slot]}, 'needs': {object: [sprite]},
	'boss': [sprite], 'many': {object: (count, [sprite])}}}"""
	def numbers(text):
		return [int(v) for v in text.split()]
	out = {}
	for line in path.read_text().splitlines() if path.exists() else ():
		if not line or line[0] == '#':
			continue
		what, room, *rest = line.split('\t')
		mine = out.setdefault(int(room), dict(near={}, slot=[], uses={}, needs={}, boss=[], many={}))
		if what == 'near':
			mine[what][int(rest[0])] = numbers(rest[1]), numbers(rest[2])
		elif what == 'slot':
			mine[what].append((int(rest[0]), int(rest[1]), int(rest[2]), numbers(rest[3]), ('-', 'all', 'way').index(rest[4]), numbers(rest[5])))
		elif what == 'boss':
			mine[what] = numbers(rest[0])
		elif what == 'many':
			mine[what][int(rest[0])] = int(rest[1]), numbers(rest[2])
		else:
			mine[what][int(rest[0])] = numbers(rest[1])
	return out


def faults(room, known):
	"""What is wrong with the lines of a room."""
	import met
	out, where = [], {}
	for n in sorted(room.twin):
		cells, tiles = known['near'].get(n, ((), ()))
		got = {q for c in cells for q in range(4 * c, 4 * c + 4)} | {quarter(t) for t in tiles}
		if len(cells) != room.big[n] + room.small[n] // 4 or len(tiles) != room.small[n] % 4 or len(got) != 4 * len(cells) + len(tiles):
			out.append(f'sprite {n} has not the tiles that it needs')
		if not all(q >= 4 * room.first or q in room.spare for q in got):
			out.append(f'sprite {n} lies in what is always there')
		if where.setdefault(room.twin[n], got) != got:
			out.append(f'sprite {n} has not the tiles of {room.twin[n]}')
	if len(known['slot']) != len(room.slots):
		return out + ['other slots than the art has']
	for (item, (number, shared, sprites)), have in zip(room.slots.items(), known['slot']):
		if have[:3] != (number, item[1], room.size[item]) or have[4:] != (shared, list(sprites)) or not set(have[3]) <= set(starts(room, room.size[item])) or not have[3]:
			out.append(f'slot {item} is another one')
		where[item] = [whole(p, room.size[item]) for p in have[3]]
	for g in room.groups:
		taken = Counter(q for a in g for q in (where[a] if a in room.twin else where[a][0] if len(where[a]) == 1 else ()))
		if max(taken.values(), default=0) > 1:
			out.append(f'in the group {sorted(map(str, g))} two things share a tile')
		for a in g:
			if a in room.slots and len(where[a]) > 1 and not any(not p & set(taken) for p in where[a]):
				out.append(f'slot {a} has no free place in the group {sorted(map(str, g))}')
		if sum(a in room.slots and len(where[a]) > 1 for a in g) > 1:
			out.append('two slots of one group have several places: that needs another check')
	colours = art.shared_places(room.number)		# two of them on the screen would show each other's colours: the loader never has both, so one stays away
	shows = {a: [n for n in ([a] if a in room.twin else room.slots[a][2]) if n in colours] for g in room.groups for a in g}
	named = {a: a if a in room.twin else f'slot {room.slots[a][0]}.{a[1]} (colours)' for a in shows}
	unseen = [{one, other} for number, one, other in met.NOT_SEEN if number == room.number]
	for g in room.groups:
		mine = [a for a in g if shows[a]]
		for k, a in enumerate(mine):
			for b in mine[:k]:
				if {named[a], named[b]} not in unseen and any(colours[m].get(place, colour) != colour for n in shows[a] for m in shows[b] for place, colour in colours[n].items()):
					out.append(f'in the group {sorted(map(str, g))} {a} and {b} want two colours for one place: tools/art/fit.py, TOGETHER')
	for what in 'uses', 'needs', 'boss', 'many':
		if known[what] != getattr(room, what):
			out.append(f'other lines "{what}" than the art has')
	return out


def looked_at(job):
	number, known = job
	room = Room(number)
	return number, faults(room, known), len(room.twin), len(room.slots), len(room.groups), sum(len(s[3]) > 1 for s in known['slot']), sum(runs(c) for c, _ in known['near'].values())


def main():
	rooms = [r.number for r in art.written() if any(kind != art.FIXED for kind, _ in r.sprites.values())]
	if '--check' not in sys.argv:
		wanted = [int(a) for a in sys.argv[1:] if a.isdigit()]
		found = defaultdict(list)
		for line in OUT.read_text().splitlines() if wanted else ():
			if line[0] != '#':
				found[int(line.split('\t')[1])].append(line)
		found.update(solved(wanted or rooms))
		OUT.write_text(HEAD + '\n'.join(sum((found[n] for n in rooms), [])) + '\n')
	known = read()
	if set(known) != set(rooms):
		sys.exit('other rooms than the art has')
	bad = groups = 0
	with ProcessPoolExecutor(JOBS) as pool:
		for number, wrong, sprites, slots, count, several, pieces in pool.map(looked_at, [(n, known[n]) for n in rooms]):
			bad += len(wrong)
			groups += count
			print(f'room {number}: {sprites} near sprites in {pieces} pieces, {slots} slots, {several} with several places, {count} groups' + (f': {len(wrong)} faults, {wrong[0]}' if wrong else ''))
	print(f'{len(rooms)} rooms, {groups} groups, {bad} faults')
	if bad or not groups:
		sys.exit(1)


if __name__ == '__main__':
	main()
