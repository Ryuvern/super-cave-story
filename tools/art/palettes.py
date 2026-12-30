# Cave Story for the SNES, by Ryuvern, 2027. Licence: GPLv3, see LICENCES.md
#
# Sprite palettes: which of the eight palettes of a room holds the colours of which sprite.
#
# Palettes 0-3 are for sprites that colour math leaves alone, 4-7 for those that may glow. Three palettes are the same in
# every room (Quote, effects, weapons and what enemies leave behind); the others belong to the room.
import glob
import hashlib
import os
import pickle
import re
import random
from collections import defaultdict
from functools import lru_cache
from multiprocessing import get_context

import numpy as np

import cut
import fit
import rectangles
from common import CLEAR, OUT, SRC

SIZE = 15					# colours of a palette besides transparent

# A sprite of a room that flashes by the hand of its own picture: frames of cut.TINTED are drawn with the tiles of the plain ones and a second palette of the
# room, in which the colours of the flash stand at the same indices. All copies are free of each other, and no colour is ever sent. {room: its sprites}
SECOND = {68: ['SPR_UDMINI_PLATFORM']}
FLASHES = ' flashes'				# behind the name of such a sprite: the unit that holds those colours
# There a palette would need one colour more than it holds: this one of the flash is drawn as its neighbour, one of Misery's that has the same index
INSTEAD = {('SPR_UDMINI_PLATFORM', 0x3524): 0x4926}		# (33, 74, 107): (49, 74, 148)
# The indices that some colours of sprites of that room alone get, so that both palettes work out: {(sprite, colour): index}
OWN = {('SPR_UDMINI_PLATFORM', 0xACE3626D): 12, ('SPR_UDMINI_PLATFORM', 0x2082): 13,
	**{(n, 0x001B): 6 for n in ('SPR_UDMINI_PLATFORM', 'SPR_UD_FACES', 'SPR_UD_SMOKE')},
	**{(n, 0x023F): 14 for n in ('SPR_SUE_FRENZIED', 'SPR_MISERY_CRITTER', 'SPR_MISERY_MISSILE', 'SPR_ORANGE_BAT_FINAL')},
	**{(n, 0x4966): 10 for n in ('SPR_MISERY_FRENZIED', 'SPR_SUE_FRENZIED')}}		# these six make room for Misery's bubble
TWIN = 1 << 32				# a changed colour there: the colour of the flash, + TWIN * (the entry of the plain one + 1). It has the index of that one


def entry(c):				# what a colour's index hangs on
	return c // TWIN - 1 if c >= TWIN else c


def index_of(index, name, c, special=OWN):
	return special.get((name.removesuffix(FLASHES), entry(c)), index[entry(c)])


# The colours of the flash for each entry of a sprite that changes in it. It is not looked at whether the changed entries are used by other frames too.
@lru_cache(None)
def flash_pairs(name):
	pairs = {}
	for key in cut.cells_of(name):
		for c in np.unique(cut.CELLS[key]).tolist():
			if c & cut.HAS_SECOND and c != CLEAR:
				pairs[c if c in second_entries(name) else c & 0xFFFF] = int(cut.shown(np.array([c]), 1)[0])
	return pairs


def flash_unit(name):
	return frozenset(plain if plain == flash else INSTEAD.get((name, flash), flash + TWIN * (plain + 1)) for plain, flash in flash_pairs(name).items())


# Those of INSTEAD: {colour of the flash's palette: the entry of the plain one, which must have the same index}
def borrowed(name):
	return {INSTEAD[name, f]: p for p, f in flash_pairs(name).items() if (name, f) in INSTEAD}


# The colours a sprite needs entries for, those of its flash left out. Where one colour turns into two different ones in the
# flash, it needs two entries: the second one goes by the code of cut.py, which holds both colours.
@lru_cache(None)
def sprite_colours(name):
	return frozenset().union(*(labels(key, name) for key in cut.cells_of(name)))


# The same for one picture of a sprite.
@lru_cache(None)
def labels(key, name):
	twins = second_entries(name)
	return frozenset(c if c in twins else c & 0xFFFF for c in np.unique(cut.CELLS[key]).tolist() if c != CLEAR)


@lru_cache(None)
def second_entries(name):
	codes = sorted({c for key in cut.cells_of(name) for c in np.unique(cut.CELLS[key]).tolist() if c & cut.HAS_SECOND})
	seen, out = set(), set()
	for c in codes:
		(out if c & 0xFFFF in seen else seen).add(c if c & 0xFFFF in seen else c & 0xFFFF)
	return frozenset(out)


# A picture as indices, by the entries {colour or code: index}.
def indices(key, entries):
	a = cut.CELLS[key]
	values, where = np.unique(a, return_inverse=True)
	table = [0 if v == CLEAR else entries[v] if v in entries else entries[v & 0xFFFF] for v in values.tolist()]
	return np.array(table, np.uint8)[where].reshape(a.shape)


# The parts of a sprite that has more than 15 colours: groups of colours, each for one palette. Others have one group.
@lru_cache(None)
def colour_groups(name):
	if len(sprite_colours(name)) <= SIZE:
		return [sprite_colours(name)]
	sets = {labels(q, name) for q in cut.cells_of(name)}
	sets = sorted((k for k in sets if not any(k < o for o in sets)), key=lambda k: (-len(k), sorted(k)))
	groups = []
	for k in sets:
		for i, g in enumerate(groups):
			if len(g | k) <= SIZE:
				groups[i] = g | k
				break
		else:
			groups.append(k)
	if len(groups) > 2:
		raise ValueError('%s needs more than two palettes' % name)
	return groups


def group_of(key, name):
	return next(i for i, g in enumerate(colour_groups(name)) if labels(key, name) <= g)


# The sprites that may glow: those NXEngine-evo gives a light (Game::DrawObjects, drawSpotLight), and ours that stand for one of them.
@lru_cache(None)
def glowing():
	text = open(SRC + '/game.cpp').read()
	i = text.index('switch (o->sprite)')
	found = set(re.findall(r'^\s*case (SPR_\w+)', text[i:text.index('default:', i)], re.M))
	return frozenset(found | {name for name, (_, _, _, old) in rectangles.NEW.items() if old in found})


# How many entries a palette needs for some units. Units are (name, colours, group): of the units of one group only one is in
# video memory at a time, so they may use the same entries, which are written again when the unit changes.
def load(units, fixed=frozenset()):
	static = set(fixed).union(*(c for _, c, g in units if g is None))
	extra = defaultdict(int)
	for _, c, g in units:
		if g is not None:
			extra[g] = max(extra[g], len(c - static))
	return len(static) + sum(extra.values())


# Distribute units over palettes so that none needs more than SIZE entries. fixed: colours already in each palette;
# allowed(unit, palette) may forbid places and costs(unit, palette) make them less welcome. Returns (excess, list of palettes).
def pack(units, fixed, cost=lambda u, p: 0, seed=1, steps=60000):
	rng = random.Random(seed)
	bins = [[] for _ in fixed]
	for u in sorted(units, key=lambda u: -len(u[1])):
		k = min(range(len(bins)), key=lambda k: (max(0, load(bins[k] + [u], fixed[k]) - SIZE) * 100 + load(bins[k] + [u], fixed[k]) - load(bins[k], fixed[k]) + cost(u, k)))
		bins[k].append(u)
	def price(k):
		n = load(bins[k], fixed[k])
		return max(0, n - SIZE) * 20 + n * 0.2 + sum(cost(u, k) for u in bins[k])
	prices = [price(k) for k in range(len(bins))]
	best = sum(prices), [list(b) for b in bins]
	total = best[0]
	for step in range(steps if len(bins) > 1 and units else 0):
		heat = 12 * (1 - step / steps) ** 2 + 0.05
		a, b = rng.sample(range(len(bins)), 2)
		if not bins[a]:
			continue
		i = rng.randrange(len(bins[a]))
		j = rng.randrange(len(bins[b])) if bins[b] and rng.random() < 0.4 else None
		old = bins[a], bins[b]
		u = bins[a][i]
		bins[a] = old[0][:i] + old[0][i + 1:]
		bins[b] = old[1] + [u]
		if j is not None:
			v = old[1][j]
			bins[a].append(v)
			bins[b] = old[1][:j] + old[1][j + 1:] + [u]
		pa, pb = price(a), price(b)
		new = total - prices[a] - prices[b] + pa + pb
		if new <= total or rng.random() < 2.718 ** ((total - new) / heat):
			prices[a], prices[b], total = pa, pb, new
			if total < best[0] - 1e-9:
				best = total, [list(b) for b in bins]
				if not any(load(b, f) > SIZE for b, f in zip(bins, fixed)) and not any(cost(u, k) for k, b in enumerate(bins) for u in b):
					break
		else:
			bins[a], bins[b] = old
	return sum(max(0, load(b, f) - SIZE) for b, f in zip(best[1], fixed)), best[1]


# The palettes that every room has: 0 Quote and solid things, 4 and 5 what can glow. A gun, one level of one weapon and one
# rising word are in memory at a time, so each of those groups shares entries.
@lru_cache(None)
def common_palettes():
	names = fit.ALWAYS + ['WATER_DROPLET', 'XP_SMALL', 'XP_MED', 'XP_LARGE', 'HEART', 'HEART3', 'MISSILE', 'MISSILE3', 'WATER_SHIELD', 'FISHY', 'BUBBLE_BURST', 'MYCHAR', 'MYCHAR_MIMIGA']
	units = [(n, sprite_colours('SPR_' + n), None) for n in names]
	units += [(n, sprite_colours('SPR_' + n), 'gun') for n in fit.GUNS if sprite_colours('SPR_' + n)]
	units += [(n, sprite_colours('SPR_' + n), 'word') for n in fit.MESSAGES]
	for w, levels in fit.WEAPONS.items():
		for i, l in enumerate(levels):
			units.append(('%s %d' % (w, i + 1), frozenset().union(*(sprite_colours('SPR_' + s) for s in l if s not in names)), 'weapon'))
	solid = {'MYCHAR', 'MYCHAR_MIMIGA'} | set(fit.GUNS)
	glow = {n[4:] for n in glowing()}
	def cost(u, k):
		if u[0].startswith('MYCHAR') and k:
			return 1000
		return 0.5 if (u[0] in solid) == (k > 0) or u[2] == 'weapon' and k == 0 else 0
	tries = [pack(units, [frozenset()] * 3, cost, seed) for seed in range(12)]
	over, bins = min(tries, key=lambda t: t[0])
	return over, bins[:1] + sorted(bins[1:], key=lambda b: -sum(g == 'weapon' for _, _, g in b))		# 4 is the one with nearly all weapons


LEVEL_CHANGE = 30			# a change of level happens in the middle of a fight, so it counts as much as this many changes of weapon


# Entries (0 to size - 1) for the colours that change with the weapon, so that few pairs of weapons want one entry for two
# colours: such a pair cannot be on the screen together (weapons.py). users: {weapon and level: its colours}. A search by chance
# with a fixed seed. Returns {weapon and level: {colour: entry}}.
def weapon_entries(users, size, steps=60000):
	names = sorted(users)
	colours = {n: sorted(users[n]) for n in names}
	rng = random.Random(1)
	def clash(n, at, m, bt):
		return any(e == f and c != d for c, e in zip(colours[n], at) for d, f in zip(colours[m], bt)) * (LEVEL_CHANGE if n.rsplit(' ', 1)[0] == m.rsplit(' ', 1)[0] else 1)
	places = {n: list(range(size)) for n in names}		# the entry of the k-th colour; what is left over stands at the end
	now = sum(clash(n, places[n], m, places[m]) for i, n in enumerate(names) for m in names[:i])
	best = now, {n: list(p) for n, p in places.items()}
	for step in range(steps):
		n = names[rng.randrange(len(names))]
		if not colours[n]:
			continue
		i, j = rng.randrange(len(colours[n])), rng.randrange(size)
		new = list(places[n])
		new[i], new[j] = new[j], new[i]
		change = sum(clash(n, new, m, places[m]) - clash(n, places[n], m, places[m]) for m in names if m != n)
		if change <= 0 or rng.random() < 2.718 ** (-change / (4 * (1 - step / steps) + 0.05)):
			places[n] = new
			now += change
			if now < best[0]:
				best = now, {n: list(p) for n, p in places.items()}
	return {n: dict(zip(colours[n], best[1][n])) for n in names}


# The entries of the three common palettes: per palette {colour: index} for each of its units, and the colours that never change.
@lru_cache(None)
def common_layout():
	over, bins = common_palettes()
	if over:
		raise ValueError('the common palettes do not fit')
	out = []
	for units in bins:
		static = sorted(set().union(*(c for _, c, g in units if g is None)))
		index = {c: i + 1 for i, c in enumerate(static)}
		at, start = {}, len(static) + 1
		for name, colours, group in units:
			if group is None:
				at[name] = {c: index[c] for c in colours}
		for g in sorted({g for _, _, g in units if g}):
			size = max(len(colours - set(static)) for _, colours, group in units if group == g)
			if g == 'weapon' and size:
				entry = weapon_entries({name: colours - set(static) for name, colours, group in units if group == g}, size)
				at.update({name: {c: index.get(c) or start + entry[name][c] for c in colours} for name, colours, group in units if group == g})
				start += size
				continue
			size = 0
			for name, colours, group in units:
				if group == g:
					extra = sorted(colours - set(static))
					at[name] = {c: index.get(c) or start + extra.index(c) for c in colours}
					size = max(size, len(extra))
			start += size
		out.append((index, at))
	return out


# ---------------------------------------------------------------- the palettes of the rooms

ROOM_PALETTES = 1, 2, 3, 6, 7			# 1-3 solid, 6 may glow; 7 is the room's only where there is no status line


# The palettes that a room may fill. The status line, faces and items keep 7; the rooms of the credits have none of them.
def open_palettes(stage):
	return ROOM_PALETTES if stage in fit.CREDITS else ROOM_PALETTES[:4]


# The common palette (0, 4 or 5) that already holds all colours of a sprite, or None.
@lru_cache(None)
def common_home(name):
	c = sprite_colours(name)
	order = (1, 2, 0) if name in glowing() else (0, 1, 2)
	for k in order:
		if c <= set(common_layout()[k][0]):
			return (0, 4, 5)[k]
	return None


# Sprites of a room that need palettes of its own, as units for pack(). A sprite of more than 15 colours is taken in groups.
def room_units(room):
	layer = fit.ON_LAYER_2.get(room.stage.id, set())
	common = set(fit.full(fit.ALWAYS + fit.MESSAGES + ['WATER_DROPLET', 'MYCHAR', 'MYCHAR_MIMIGA', 'BUBBLE_BURST']))
	names = (room.sprites | room.common()) - layer - common
	units = []
	for n in sorted(names):
		c = sprite_colours(n)
		if not c or common_home(n) is not None:
			continue
		units += [(n, g, None) for g in colour_groups(n)]
	return units + [(n + FLASHES, flash_unit(n), None) for n in SECOND.get(room.stage.id, ())]


# Which units can be on the screen together: one set of all, or, in a room where sprites come and go with the place, one for
# each group of places and each moment. There a palette may hold different colours at different times.
def room_scenes(room, units):
	names = {n for n, _, _ in units}
	always = {n for n in names if n.endswith(FLASHES)}
	if not room.zoned and len(room.moments()) == 1:
		return [frozenset(names)]
	found = set()
	for w in room.windows():
		for gone in room.moments():
			resident, slots = room.need(w, gone, False)
			found.add(frozenset((resident | room.beside_boss(gone) | set().union(*(room.by_object[o] for o in slots))) & names | always))
	found |= {frozenset(some & names | always) for some in fit.TOGETHER.get(room.stage.id, ())}
	return sorted((a for a in found if not any(a < b for b in found)), key=sorted)


# The colours each palette of a room has to hold at the same time.
def held(bins, scenes):
	return [frozenset().union(*(c for n, c, _ in b if n in s)) for s in scenes for b in bins]


# How unwelcome a sprite is in a palette: one that glows in 1-3, a solid one in 6.
def welcome(unit, k):
	p = ROOM_PALETTES[k]
	return 1.0 * ((unit[0] in glowing()) != (p >= 4))


# Every colour gets one index (1-15) for all rooms, so that a sprite's tiles are stored once. Rooms are done from the fullest
# to the emptiest: the colours of one palette must have different indices, so sprites whose colours clash go to different
# palettes. Returns ({colour: index}, {stage: (excess, [units per palette])}).
def assign(rooms, seed=1):
	index, out = {}, {}
	work = [(r, u, room_scenes(r, u)) for r, u in ((r, room_units(r)) for r in rooms)]
	work.sort(key=lambda w: -len(set().union(*(c for _, c, _ in w[1]))))
	for r, units, scenes in work:
		def cost(u, k):
			return welcome(u, k)
		best = None
		for t in range(4):
			got = pack_indexed(units, scenes, index, cost, seed * 10 + t, len(open_palettes(r.stage.id)))
			if best is None or got[0] < best[0]:
				best = got
			if not best[0]:
				break
		out[r.stage.id] = best
		for colours in held(best[1], scenes):
			colours = {entry(c) for c in colours}
			taken = {index[c] for c in colours if c in index}
			free = [i for i in range(1, SIZE + 1) if i not in taken]
			for c in sorted(colours - set(index)):
				if free:
					index[c] = free.pop(0)
	return index, out


# Colours that are in one palette somewhere need different indices: a graph to be coloured with 15 colours. Tabu search from
# the indices found so far. rooms = per room the palettes it holds; a pair counts as often as it has rooms, so what is left
# over ends up in few of them. Returns the new indices and what is left.
def recolour(rooms, index, seed=1, steps=30000):
	rng = np.random.default_rng(seed)
	rooms = [{frozenset(map(entry, p)) for p in r} for r in rooms]
	names = sorted(set().union(*(p for r in rooms for p in r)))
	number = {c: n for n, c in enumerate(names)}
	near = np.zeros((len(names), len(names)), int)
	for palettes in rooms:
		pair = np.zeros(near.shape, bool)
		for p in palettes:
			ids = [number[c] for c in p]
			pair[np.ix_(ids, ids)] = True
		near += pair
	np.fill_diagonal(near, 0)
	now = np.array([index.get(c) or rng.integers(1, SIZE + 1) for c in names]) - 1
	count = np.stack([near[:, now == i].sum(1) for i in range(SIZE)], 1)		# neighbours of each colour with each index
	rows = np.arange(len(names))
	tabu = np.zeros((len(names), SIZE), int)
	total = int(count[rows, now].sum()) // 2
	best, kept = total, now.copy()
	for step in range(steps):
		wrong = np.flatnonzero(count[rows, now])
		if not len(wrong):
			break
		gain = (count[wrong] - count[wrong, now[wrong]][:, None]).astype(float)
		gain[np.arange(len(wrong)), now[wrong]] = 1e9
		gain[(tabu[wrong] > step) & (total + gain >= best)] = 1e6
		gain += rng.random(gain.shape) * 0.5
		k, i = divmod(int(gain.argmin()), SIZE)
		c = wrong[k]
		old = now[c]
		tabu[c, old] = step + 8 + rng.integers(10) + len(wrong) // 2
		total += int(count[c, i] - count[c, old])
		count[:, old] -= near[c]
		count[:, i] += near[c]
		now[c] = i
		if total < best:
			best, kept = total, now.copy()
	return {c: int(kept[n]) + 1 for n, c in enumerate(names)}, best


# Rooms and indices in turns until nothing clashes.
def solve(rooms, rounds=16, seed=1):
	index, out = assign(rooms, seed)
	units = {r.stage.id: room_units(r) for r in rooms}
	scenes = {r.stage.id: room_scenes(r, units[r.stage.id]) for r in rooms}
	cost, best = welcome, None
	for turn in range(rounds):
		index, clashes = recolour([{p for p in held(v[1], scenes[s]) if p} for s, v in out.items()], index, seed * 1000 + turn)
		wrong = [s for s, v in out.items() if any(len({index[entry(c)] for c in p}) < len(p) for p in held(v[1], scenes[s]))]
		print('round', flush=True, *[turn, 'pairs that clash', clashes, 'rooms', wrong])
		if best is None or clashes < best[0]:
			best = clashes, dict(index), dict(out)
		if not clashes:
			break
		for s in wrong:
			# every second round forgets the indices: another arrangement for which new ones may be found
			out[s] = min((pack_indexed(units[s], scenes[s], {} if turn % 2 else index, cost, seed * 10000 + turn * 100 + t, len(open_palettes(s)), 20000 if turn % 2 else 50000) for t in range(3 if turn % 2 else 6)), key=lambda g: g[0])
	_, index, out = best
	clashes, special = clashes_of(index, out, scenes)
	return index, {s: (clashes[s], v[1]) for s, v in out.items()}, special, scenes


# What is left when some sprites get an index of their own for a colour: {room: palettes with a clash}, and these exceptions
def clashes_of(index, out, scenes):
	special = exceptions(index, out, scenes)
	clashes = {s: sum(len(used) != len(set(used.values())) for used in entries_held(index, special, v[1], scenes[s])) for s, v in out.items()}
	for s, names in SECOND.items():
		clashes[s] += sum(index[c] != index_of(index, n, p) for n in names for c, p in borrowed(n).items())
	return clashes, special


# The entries of every palette of a room in every scene: {colour: index}, a colour that has two indices under a second key.
def entries_held(index, special, bins, scenes):
	out = []
	for s in scenes:
		for b in bins:
			used = {}
			for n, cs, _ in b:
				if n in s:
					for c in cs:
						i = index_of(index, n, c, special)
						used[c if i == index[entry(c)] else (c, i)] = i
			out.append(used)
	return out


# What still clashes gets an index of its own in the sprites concerned: {(sprite, colour): index}. Their palettes must have
# that index free wherever they appear.
def exceptions(index, out, scenes):
	special, second = dict(OWN), {n for names in SECOND.values() for n in names}
	for s, v in out.items():
		for b in v[1]:
			for scene in scenes[s]:
				at = defaultdict(set)
				for n, cs, _ in b:
					if n in scene:
						for c in cs:
							at[index_of(index, n, c, special)].add(c)
				for i, cs in at.items():
					for c in sorted(cs) if len(cs) > 1 else ():
						if len({d for n, k, _ in b if n in scene for d in k if index_of(index, n, d, special) == i}) < 2:
							break							# one of them has moved away: the others may stay
						names = [n for n, k, _ in b if c in k]
						if any(n.removesuffix(FLASHES) in second for n in names):		# an index of its own would leave the colours of the flash behind
							continue
						taken = set()
						for t, w in out.items():
							for used, group in zip(entries_held(index, special, w[1], scenes[t]), [g for _ in scenes[t] for g in w[1]]):
								if any(n in names for n, _, _ in group):
									taken |= set(used.values())
						free = [i for i in range(1, SIZE + 1) if i not in taken]
						if free:
							special.update({(n, c): free[0] for n in names})
	return special


# Sprites of a room that flash: their second colours stand at the indices of the first ones in a palette of its own, or,
# where none is free, in the palette they are in, for as long as the flash lasts.
def flashing(room):
	layer = fit.ON_LAYER_2.get(room.stage.id, set())
	return sorted(s for s in room.sprites - layer if s in cut.TINTED or s == 'SPR_IRONH_HURT')


# {sprite: the palette that holds the colours of its flash} in one room: SECOND
def second_palettes(solution, stage):
	return {n[:-len(FLASHES)]: k for k, units in zip(ROOM_PALETTES, solution[1][stage][1]) for n, _, _ in units if n.endswith(FLASHES)}


# {palette number: {index: colour}} of one room, the common ones with their colours that never change.
def room_palettes(solution, stage):
	index, out, special, scenes = solution
	pal = {k: {i: c for c, i in layout.items()} for k, (layout, _) in zip((0, 4, 5), common_layout())}
	for k, units in zip(ROOM_PALETTES, out[stage][1]):
		if units:
			pal[k] = {index_of(index, n, c, special): c & 0x7FFF for n, cs, _ in units for c in cs}
	return pal


# An answer that was found before (kept), for rooms that have changed in part: the others keep their palettes and every colour its index, so their tiles and
# everything made from them stay as they are. None when the changed rooms find no answer beside the others.
def mend(rooms, kept, tries=60):
	old_index, old, _, old_scenes = kept
	units = {r.stage.id: room_units(r) for r in rooms}
	scenes = {r.stage.id: room_scenes(r, units[r.stage.id]) for r in rooms}
	if units.keys() != old.keys():
		return None
	def same(s):
		return sorted(u[:1] + (sorted(u[1]),) for u in units[s]) == sorted(u[:1] + (sorted(u[1]),) for b in old[s][1] for u in b) and scenes[s] == old_scenes[s]
	changed = [s for s in old if not same(s)]
	index, out = dict(old_index), dict(old)
	for turn, s in enumerate(changed):
		for t in range(tries):
			over, bins = pack_indexed(units[s], scenes[s], index, welcome, 77000 + t, len(open_palettes(s)), 50000)
			mine, together = dict(index), [{entry(c) for c in p} for p in held(bins, scenes[s])]
			if any(len(p) > SIZE for p in held(bins, scenes[s])):
				continue
			for c in sorted(set().union(*together) - set(index)):		# colours that no room had
				free = set(range(1, SIZE + 1)) - {mine[d] for p in together if c in p for d in p if d in mine}
				if not free:
					break
				mine[c] = min(free)
			if set().union(*together) - set(mine):
				continue
			trial = {**out, s: (0, bins)}
			left, special = clashes_of(mine, trial, scenes)
			if not any(clashes for room, clashes in left.items() if room not in changed[turn + 1:]):
				index, out = mine, trial
				break
		else:
			print('no palettes for room', s, 'beside those of the others', flush=True)
			return None
	left, special = clashes_of(index, out, scenes)
	print('kept the palettes of all rooms but', changed, flush=True)
	return index, {s: (left[s], v[1]) for s, v in out.items()}, special, scenes


SEEDS = range(1, 13)


def solve_with(seed):
	return solve(fit.rooms(), seed=seed)


# The answer for all rooms: the first seed that leaves no clash, or the best. Four are tried at the same time. That takes many
# minutes, so the answer is kept in build/room/art until the colours, the rooms or this file change. Then the newest one that is there is mended first.
@lru_cache(None)
def solution():
	needs = [(r.stage.id, room_units(r), [sorted(s) for s in room_scenes(r, room_units(r))]) for r in fit.rooms()]
	key = hashlib.sha256((repr([(s, [(n, sorted(c), g) for n, c, g in units], sorted(scenes)) for s, units, scenes in needs]) + open(__file__).read()).encode()).hexdigest()
	kept = os.path.join(OUT, 'palettes_%s.pickle' % key[:16])
	if os.path.exists(kept):
		return pickle.load(open(kept, 'rb'))
	for old in sorted(glob.glob(os.path.join(OUT, 'palettes_*.pickle')), key=os.path.getmtime, reverse=True):
		mended = mend(fit.rooms(), pickle.load(open(old, 'rb')))
		if mended:
			pickle.dump(mended, open(kept, 'wb'))
			return mended
	best = None
	with get_context('fork').Pool(int(os.environ.get("JOBS", 4))) as pool:
		for seed, got in zip(SEEDS, pool.imap(solve_with, SEEDS)):
			left = sum(v[0] for v in got[1].values())
			print('seed', seed, 'clashes', left, flush=True)
			if best is None or left < best[0]:
				best = left, got
			if not left:
				break
		pool.terminate()
	os.makedirs(OUT, exist_ok=True)
	pickle.dump(best[1], open(kept, 'wb'))
	return best[1]


# Like pack() for n palettes, where a palette also must not hold two colours of the same index. Colours and indices are bits of integers.
def pack_indexed(units, scenes, index, cost, seed, n, steps=20000):
	rng = random.Random(seed)
	if not units:
		return 0, [[] for _ in range(n)]
	number = {c: 1 << k for k, c in enumerate(sorted(set().union(*(c for _, c, _ in units))))}
	known = sum(b for c, b in number.items() if entry(c) in index)
	what = [(sum(number[c] for c in u[1]), sum({1 << index_of(index, u[0], c) for c in u[1] if entry(c) in index}), [cost(u, k) for k in range(n)]) for u in units]
	there = [sum(1 << s for s, names in enumerate(scenes) if u[0] in names) for u in units]
	def price(b, k):
		extra = 0.0
		for u in b:
			extra += what[u][2][k]
		size = excess = 0
		for s in range(len(scenes)):
			colours = indices = 0
			for u in b:
				if there[u] >> s & 1:
					c, i, _ = what[u]
					colours |= c
					indices |= i
			held_now = colours.bit_count()
			size = max(size, held_now)
			excess = max(excess, max(0, held_now - SIZE) + (colours & known).bit_count() - indices.bit_count())
		return excess, excess * 20 + 0.03 * size * size + extra		# small palettes: fewer colours that need different indices
	bins = [[] for _ in range(n)]
	for u in sorted(range(len(units)), key=lambda u: -len(units[u][1])):
		k = min(range(n), key=lambda k: price(bins[k] + [u], k)[1] - price(bins[k], k)[1] + rng.random() * 0.1)
		bins[k].append(u)
	prices = [price(b, k) for k, b in enumerate(bins)]
	total = sum(p[1] for p in prices)
	best = total, sum(p[0] for p in prices), [list(b) for b in bins]
	for step in range(steps):
		if not best[1] and step > 3000:
			break
		heat = 10 * (1 - step / steps) ** 2 + 0.05
		a = rng.randrange(n)
		b = (a + rng.randrange(1, n)) % n
		if not bins[a]:
			continue
		i = rng.randrange(len(bins[a]))
		new_a, new_b = bins[a][:i] + bins[a][i + 1:], bins[b] + [bins[a][i]]
		if bins[b] and rng.random() < 0.4:
			new_a.append(new_b.pop(rng.randrange(len(bins[b]))))
		pa, pb = price(new_a, a), price(new_b, b)
		new = total - prices[a][1] - prices[b][1] + pa[1] + pb[1]
		if new <= total or rng.random() < 2.718 ** ((total - new) / heat):
			bins[a], bins[b], prices[a], prices[b], total = new_a, new_b, pa, pb, new
			if total < best[0] - 1e-9:
				best = total, sum(p[0] for p in prices), [list(x) for x in bins]
	return best[1], [[units[u] for u in b] for b in best[2]]


if __name__ == '__main__':
	answer = solution()
	print(len(answer[0]), 'colours have an index; rooms with clashes:', [s for s, v in answer[1].items() if v[0]])
	for r in fit.rooms():
		units = answer[1][r.stage.id][1]
		used = [k for k, b in zip(ROOM_PALETTES, units) if b]
		wrong = sorted({n for k, b in zip(ROOM_PALETTES, units) for n, _, _ in b if (n in glowing()) != (k >= 4)})
		print(r.stage.id, r.stage.file, 'palettes', 3 + len(used), 'free', [k for k in open_palettes(r.stage.id) if k not in used], 'in the other half', [w[4:] for w in wrong], 'flash', flashing(r))
