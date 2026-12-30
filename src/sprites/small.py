# Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
"""The pictures of the small things: shots, their trails, effects, rising numbers, the stars of the Whimsical Star. pictures.py calls this.

A shot or an effect has the number of a picture (src/weapons/make_tables.py), not a sprite and a frame. Here every number becomes a piece of code as for
objects. Those of shots are the same in all rooms: for each weapon and level once for each place that it may have in the shots' cells, the lower end, the upper one
and, when it is small enough, the middle. They have a bank of their own. Those of effects lie elsewhere in every room, so each room has its own.
What weapon.s has to know of a weapon is made here, too: WEAPON_OF.
"""
import os
import re
import sys
from collections import namedtuple
from functools import lru_cache
from pathlib import Path

import numpy as np

import art
import classes
import loads
import places

WEAPONS = Path(os.environ.get('WEAPONS_OUT', art.OUT / 'weapons'))	# what src/weapons/make_tables.py wrote
EFFECT_FIRST, TRAIL_FIRST, STAR_FIRST, NUMBERS = 183, 260, 304, 307	# numbers of pictures: shots from 1 on, effects, trails, stars
IS_LARGE = 0x20				# in a picture's count, small.inc
MOST = 7				# entries of a picture: LEVEL DOWN
PUFF = 90
DROWNED = 7				# he lies there in his own cell
STARS = loads.STARS
USES = range(1, 41)
GAMES_WEAPONS = (1, 2, 3, 4, 5, 10, 7, 9, 12, 13)	# the game's number of each weapon in the order of fit.WEAPONS (tools/art)
HERS, HERS_COUNT = EFFECT_FIRST - 8, 8	# the pictures of what Curly shoots while she hangs on Quote's back: right, left, up, down, two each
BURST_FIRST = 253			# the four pictures of a bubble that bursts
WEAPONS_MOST = 14			# numbers of weapons in the original
NO_GUN = 0, 6, 8, 9, 11			# nothing is on their place on the sheet
SHIELD = 8
LIFTED = 1, 3, 6, 8			# in these pictures of him his gun is one pixel higher, 0x41535B
FRAME_CELLS = 0, 1, 0, 2, 0, 3, 4, 3, 5, 3, 6, 7	# as in src/player/view.s: where his 12 pictures lie on the sheet
SHOT_TYPES = 44
O_PICTURES, P_BYTES = 76, 20		# as in weapon.s
PLACES = 3				# of a weapon in the slot: the lower end, the upper one, the middle
MISSILE_BURST = 'MISSILEHITSMOKE'	# smoke of the pool shows it, src/pools/make_rows.py
COLOURS = [(4, k) for k in range(11, 16)]	# (palette, entry): each weapon has its own ones there

Number = namedtuple('Number', 'sprite parts')		# parts from the middle on, the word as in frames.bin


@lru_cache(None)
def weapons():
	sys.path.append(str(art.PROJECT / 'src/weapons'))
	import make_pictures
	return make_pictures


@lru_cache(None)
def numbers():
	"""{number: {weapon and level, 0 = general: Number}} and the numbers that tools/art has no picture for"""
	m = weapons()
	cut = m.frames_of_art()
	lines = [line.split() for line in (WEAPONS / 'pictures.txt').read_text().splitlines()]
	places = {int(n): (m.SHEETS[s], tuple(map(int, r))) for n, s, *r in lines if r}
	places = {n: p for n, p in places.items() if p[1][2] > p[1][0] and p[1][3] > p[1][1] and (m.crop(*p) >= 0).any()}
	ids = {s.name: number for number, s in art.sprites().items()}
	views, uses = {}, {}
	for line in (WEAPONS / 'picture_uses.txt').read_text().splitlines():
		n, x, y, needs = line.split()
		views[int(n)], uses[int(n)] = (int(x), int(y)), tuple(map(int, needs.split(',')))
	found = {}
	for n, place in places.items():
		for use in uses[n]:
			parts, best = m.find(cut, *place, use)
			if not m.good(best) or best[3] not in (0, use):
				parts, best = m.find(cut, *place)
			if m.good(best):
				found.setdefault(n, {})[use] = best[3], ids[best[2].removeprefix('SPR_')], parts
	missing = []
	for n in [n for n in places if n not in found]:
		same = m.like(*places[n], {k: places[k] for k in found})
		if not same:
			missing.append(n)
			continue
		(_, (left, top, right, bottom)), (k, flips) = places[n], same
		found[n] = {use: (its, sprite, [(right - left - x - size if flips & m.FLIP_X else x, bottom - top - y - size if flips & m.FLIP_Y else y, size, cell, f ^ flips)
			for x, y, size, cell, f in parts]) for use, (its, sprite, parts) in found[k].items()}
	out = {}
	for n, of_use in found.items():
		vx, vy = views[n]
		for use, (its, sprite, parts) in of_use.items():
			parts = sorted((art.Part(x - vx, y - vy, size, cell | f) for x, y, size, cell, f in parts), key=lambda p: -p.size)
			out.setdefault(n, {})[use] = its, Number(sprite, parts)
	for k, frame in enumerate(art.sprites()[STARS].frames):		# tools/art made its blue white, so its pixels are not found
		out[STAR_FIRST + k] = {0: (0, Number(STARS, [p._replace(x=p.x - 4, y=p.y - 4) for p in frame[0].parts]))}
	return out, sorted(set(missing) - set(out))


@lru_cache(None)
def tiles():
	"""{(weapon and level, place, sprite): {cell word: tile word}}: of what is always there"""
	out = {}
	for use, place, sprite, words in art.common(True):
		mine = out.setdefault((use, place, sprite.id), {})
		for frame, w in zip(sprite.frames, words):
			for way, v in zip(frame, w):
				mine.update({p.word & ~art.FLIPS: word & ~art.FLIPS for p, word in zip(way.parts, v)})
	return out


def empty_shots():
	"""The numbers of pictures of shots whose place on the sheet has no height: such a shot is not seen in that step. (The Snake's first level: one of its four)"""
	lines = [line.split() for line in (WEAPONS / 'pictures.txt').read_text().splitlines()]
	return [int(n) for n, s, *r in lines if int(n) < HERS and r and not (int(r[0]) < int(r[2]) and int(r[1]) < int(r[3]))]


def words(parts, cells):
	return [cells[p.word & ~art.FLIPS] | p.word & art.FLIPS for p in parts]


def is_large(parts):
	import pictures
	return any(pictures.limits(parts)[0])


def reach(all_parts):
	"""How far they reach from the middle: across, down"""
	x = max((max(-p.x, p.x + p.size) for parts in all_parts for p in parts), default=16)
	y = max((max(-p.y, p.y + p.size) for parts in all_parts for p in parts), default=16)
	return max(x, 24), max(y, 24)


class Scope:
	"""Pictures of one loop. They are known by their numbers: p0, p1..."""

	def __init__(self, name, kind, cls, usual):
		self.name, self.kind, self.cls, self.usual = name, kind, cls, usual
		self.code, self.parts, self.bytes = {}, [], 0

	def lines(self, parts, tile_words, before=()):
		"""tile_words None: `before` loads the only one into X. A dict: it loads the first tile, and {'from it': ...} are the words less that"""
		import pictures
		large = is_large(parts)
		by_x = not tile_words or isinstance(tile_words, dict)
		out = pictures.code(parts, tile_words['from it'] if isinstance(tile_words, dict) else tile_words or [0], by_x, large, self.usual, self.cls)
		if by_x:
			out[1:2] = []
		assert len(parts) <= MOST
		if out[-1] == f'DONE_SMALL {self.cls}':		# these loops have no place that writes the bits (small.inc)
			out[-1:] = ['MARKS 0', 'MARK 0', 'MARKED', f'DONE {self.cls}, 1']
		assert out[-1] == f'DONE {self.cls}, {len(parts)}'
		out[-1] = f'SMALL_DONE ::{self.kind}, {self.cls}, {len(parts)}'
		if large:
			head = out[0].split(', ')
			head[2] = str(int(head[2]) + IS_LARGE)
			out[0] = ', '.join(head)
		return tuple([out[0], *before, *out[1:]])

	def known(self, parts, tile_words, before=()):
		return self.lines(parts, tile_words, before) in self.code

	def add(self, parts, tile_words, before=()):
		lines = self.lines(parts, tile_words, before)
		if lines not in self.code:
			self.code[lines] = f'p{len(self.code)}'
			self.parts.append(parts)
			import pictures
			ends = 3 if len(parts) == 1 else 9 + (self.kind == 'OF_EFFECTS') + 3 * bool(self.cls)
			self.bytes += pictures.size([line for line in lines if not line.startswith(('TURN_EFFECT', 'NEAR_PICTURE', 'RING_PICTURE', 'QUOTE_PICTURE', 'ldx a:', 'SMALL_DONE'))]) + ends + sum(dict(T=23, N=13, R=14, Q=25).get(b[0], 3) for b in before)
		return self.code[lines]

	def write(self, number):
		across, down = reach(self.parts)
		number = number if isinstance(number, str) else f'${number:02X}0000'
		out = [f'.scope {self.name}', f'SMALL_LOOP {number}, ::{self.kind}, {self.cls}, {across}, {down}']
		for lines, label in self.code.items():
			out += [lines[0].replace('NAME', label)] + ['\t' + line for line in lines[1:]]
		return out + ['.endscope']


# ---------------------------------------------------------------- shots and trails
def general_shots():
	"""Numbers of shots whose picture belongs to no weapon: none, or the loader would have to know where they lie in each room"""
	return [n for n, of_use in numbers()[0].items() if (n < HERS or TRAIL_FIRST <= n < STAR_FIRST) and any(its == 0 for its, _ in of_use.values())]


def cell_of(tile):
	return (tile & 0x1FF) >> 5 << 3 | (tile & 0xF) >> 1


def shot_scopes(usual):
	"""The two loops for one usual size: (Scope of the shots, Scope of the trails, {(weapon and level, place): {number: label}})"""
	assert not general_shots(), general_shots()
	shots = Scope(f'shots_{usual}', 'OF_SHOTS', classes.SHOT, usual)
	trails = Scope(f'trails_{usual}', 'OF_TRAILS', classes.EFFECT, usual)
	labels = {}
	for use in USES:
		mine = {n: of_use[use] for n, of_use in numbers()[0].items() if use in of_use and not EFFECT_FIRST <= n < TRAIL_FIRST}
		for place in range(PLACES) if mine else ():
			if place == PLACES - 1 and not art.middle_of(weapon_block(use)[0]):
				continue
			for n, (its, (sprite, parts)) in sorted(mine.items()):
				assert its == use, (n, use)
				scope = shots if n < EFFECT_FIRST else trails
				labels.setdefault((use, place), {})[n] = f'{scope.name}::{scope.add(parts, words(parts, tiles()[use, place, sprite]))}'
	return shots, trails, labels


def hers(room, loader):
	"""What Curly shoots, in a room where she does: the weapon's cells belong to Quote. None, or [(parts, tile words, what stands in front)] of her pictures. In a room that has no
	cells for all of them their tiles come when a shot shows them (turns.s)"""
	found = []
	turned = {t.sprite: t for t in loader.turning(room.number) if t.thing == loads.HERS}
	for n in range(HERS, HERS + HERS_COUNT):
		((use, (its, (sprite, parts))),) = numbers()[0][n].items()
		assert use == 41, (n, 'not one of hers: src/weapons/make_tables.py')
		if sprite not in room.sprites:
			return None
		kind, cells = room.sprites[sprite]
		same = {}
		for f, g in zip(next(s for s in art.all_sprites()[sprite] if s.use == its).frames, art.in_room(sprite, cells).frames):
			for w, v in zip(f, g):
				for p, q in zip(w.parts, v.parts, strict=True):
					assert (p.x, p.y, p.size) == (q.x, q.y, q.size), (room.number, n)
					same[p.word & ~art.FLIPS] = q.word & ~art.FLIPS, (p.word ^ q.word) & art.FLIPS
		of = lambda word: same[word & ~art.FLIPS][0] | (word ^ same[word & ~art.FLIPS][1]) & art.FLIPS		# noqa: E731
		parts = [p._replace(word=of(p.word)) for p in parts]
		if kind == art.FIXED:
			found.append((parts, [art.tile_word(cells, p) for p in parts], ()))
		else:
			found.append((parts, *turn_words(turned[sprite], parts)))
	return found


def turn_words(turn, parts):
	"""The tile words of a picture whose tiles come and go, less those of its first tile, and what stands in front of it"""
	big, small, where = art.in_slot(parts)
	where.update({w: (2 * k, 0) for k, w in enumerate(big)})
	key = turn.key + next(k for k, p in enumerate(turn.pictures) if art.in_slot(p)[:2] == (big, small))
	return {'from it': [where[p.word & ~art.FLIPS][0] | p.word & art.FLIPS ^ where[p.word & ~art.FLIPS][1] for p in parts]}, (f'TURN_EFFECT {key}',)


def burst_tiles(use, place):
	"""The tile words of BURST_FIRST and the three after it, when this weapon has them"""
	out = []
	for n in range(BURST_FIRST, BURST_FIRST + 4):
		(its, (sprite, parts)), = numbers()[0][n].values()
		if its // 4 != use // 4:
			return []
		part, = parts
		cells = tiles()[use, place, sprite]
		out.append(cells[part.word & ~art.FLIPS] | part.word & art.FLIPS)
	return out


def ring_tiles(use, place):
	"""The tile words of the PUFF's four pictures, when this weapon has them: the ring of a popped bubble"""
	cells = tiles().get((use, place, PUFF)) or ()
	assert not cells or len(ring_words()) == len(set(ring_words())) == 4
	return words([way[0].parts[0] for way in art.sprites()[PUFF].frames], cells) if cells else []


def ring_words():
	assert all(len(way.parts) == 1 and way.parts[0].size == 16 for frame in art.sprites()[PUFF].frames for way in frame)
	return [frame[0].parts[0].word for frame in art.sprites()[PUFF].frames]


def star():
	"""Parts of the picture for a shot whose own ones are gone"""
	number, sprite = next((n, s) for n, s in art.sprites().items() if s.name == 'STAR_SOLID')
	return number, art.from_middle(number, 0, 0, sprite)


def turns(number):
	"""The numbers of the pictures that a type of shot shows in turns while it flies one way: [(number, ...)] of all its ways (src/weapons/act.s, what each does)"""
	make, others = tables(), (9, 37, 38, 39)		# these have the pictures of another type
	if number in others:
		return []
	first = 1 + sum(len(make.shot_pictures(n)) for n in range(1, number) if n not in others)
	count = len(make.shot_pictures(number))
	each = {1: 4, 7: 4, 22: 2, 23: 5, 8: 3, 19: 4, 20: 4, 21: 4, 25: 4, 26: 4, 27: 4, 34: 2, 35: 2, 36: 2, 43: 2}.get(number, 1)
	return [tuple(range(at, at + each)) for at in range(first, first + count, each)] if count % each == 0 else []


def weapon_lines(loader, labels):
	"""What weapon.s has to know of each weapon and level: its cells, their tiles, and for every picture its cells and where its code is"""
	together = {n: ns for number in range(1, SHOT_TYPES) for ns in turns(number) for n in ns}
	out, where = [], {}
	for use in USES:
		mine = labels[16].get((use, 0))
		if not mine:
			continue
		cells, data = weapon_block(use)
		at = loader.tiles.put(data)
		first = art.SHOTS_CELL
		def bits(tile_words):
			return sum(1 << c for c in {cell_of(w) - first for w in tile_words})
		its = {n: bits(words(parts, tiles()[use, 0, sprite])) for n in mine for _, (sprite, parts) in [numbers()[0][n][use]]}
		order = sorted(mine)
		places = range(PLACES if art.middle_of(cells) else PLACES - 1)
		bursts = [(tiles_of(use, place) if place in places else 0) or [0] * 4 for tiles_of in (burst_tiles, ring_tiles) for place in range(PLACES)]
		where[use] = f'weapon_{use}'
		out += [f'weapon_{use}:\t.word .loword(weapon_{use}) + {O_PICTURES + P_BYTES * len(order)}, {cells}, ${(1 << cells) - 1:04X}, {art.SHOTS_CELLS - cells}, {art.middle_of(cells)}, .loword({at})',
			f'\t.byte ^{at}, ${loads.UP_VRAM:02X}', f'\t.word {64 * cells}, ${bits(burst_tiles(use, 0) + ring_tiles(use, 0)):04X}, ' + ', '.join(f'${w | art.IN_FRONT if w else 0:04X}' for them in bursts for w in them)]
		shown = [n for n in order if n < EFFECT_FIRST]
		low, behind, line = 2 * shown[0], 2 * shown[-1] + 2, lambda n: f'.loword(weapon_{use}) + {O_PICTURES + P_BYTES * order.index(n)}'
		smoke = bits(w for (u, place, sprite), known in tiles().items() if (u, place) == (use, 0) and art.sprites()[sprite].name == MISSILE_BURST for w in known.values())
		out.append(f'\t.word {low}, {behind}, (.loword(weapon_{use}) + {O_PICTURES + P_BYTES * len(order) - low}) & $FFFF, ${smoke:04X}, ${union(its[n] for n in order if n >= EFFECT_FIRST):04X}')
		assert not smoke or len(places) < PLACES, (use, 'smoke_rows knows two places')
		for n in order:
			turn = [k for k in together.get(n, (n,)) if k in its]
			following = turn[(turn.index(n) + 1) % len(turn)]
			codes = ', '.join(f'.loword({labels[usual][use, place][n]})' if place in places else '0' for usual in (16, 8) for place in range(PLACES))
			at = n if n < EFFECT_FIRST else n - TRAIL_FIRST + EFFECT_FIRST
			out.append(f'\t.word {2 * at}, ${its[n]:04X}, ${union(its[k] for k in turn):04X}, {line(following)}, {codes}')
		out.append('\t.word ' + ', '.join(line(n) if n in its else '0' for n in range(shown[0], shown[-1] + 1)))
	assert out
	return out, where


def union(bits):
	out = 0
	for b in bits:
		out |= b
	return out


def shot_lines(number, loader, usual_of, segment):
	"""For the last bank of pictures: loops and pictures. Elsewhere: what weapon.s wants to know of them"""
	out, labels, always, exports = [], {}, [], []
	for usual in (16, 8):
		shots, trails, labels[usual] = shot_scopes(usual)
		its_star = shots.add(star()[1], None, ('ldx a:.loword(star_tile)',))
		for room in art.rooms():
			if usual_of[room.number] == usual and (found := hers(room, loader)):
				exports += [f'hers_{room.number}_{k} := shots_{usual}::{shots.add(parts, w, before)}' for k, (parts, w, before) in enumerate(found)]
		out += shots.write(number) + trails.write(number)
		out += [f'.export small_begin_{usual}, trails_begin_{usual}', f'small_begin_{usual} := shots_{usual}::begin', f'trails_begin_{usual} := trails_{usual}::begin']
		always.append(f'\t.word .loword(shots_{usual}::{its_star}), .loword(shots_{usual}::nothing), .loword(trails_{usual}::nothing), 0')
	lines, where = weapon_lines(loader, labels)
	banks = sorted(set(re.findall(r'\bsent_\d+', '\n'.join(lines))))
	return ['.import ' + ', '.join(f'{b} : far' for b in banks), f'.segment "{segment}"', *out, *(line for e in exports for line in (f'.export {e.split()[0]} : far', e)), '.segment "SPRITETABLES0"',
		'.export WEAPON_OF : far, SHOT_CODES : far, SHOTS_EMPTY : far', '; For each usual size, 16 and 8: the star, nothing for a shot, nothing for a trail', 'SHOT_CODES:', *always,
		'; 2 * the number of each picture of a shot that is empty in the original, and 0', 'SHOTS_EMPTY:\t.word ' + ', '.join(str(2 * n) for n in [*empty_shots(), 0]),
		'; For each weapon and level: O_* and P_* of weapon.s, 0 = it has no pictures', 'WEAPON_OF:\t.word ' + ', '.join(f'.loword({where[use]})' if use in where else '0' for use in range(41)), *lines]


# ---------------------------------------------------------------- effects, numbers and stars: other tiles in each room
def fixed_cells(room):
	return {(n, w): word for n, (kind, cells) in room.sprites.items() if kind == art.FIXED for w, word in cells.items()}


def is_played(room):
	return any(art.sprites()[STARS].id == n for n in room.sprites)


def effects(room, turned, list_of, item=()):
	"""{number: (parts, tile words, what stands in front)} of a room. turned: {sprite: loads.Turn} of the words, and of the puff where it comes and goes. item: {near sprite: its number for the loader}: an effect that an object makes at its own place may have such cells"""
	out, cells, played = {}, fixed_cells(room), is_played(room)
	near = {(n, w): word for n in item for w, word in room.sprites[n][1].items()}
	for n in range(EFFECT_FIRST, TRAIL_FIRST):
		if n not in numbers()[0]:
			continue
		(its, (sprite, parts)), = numbers()[0][n].values()
		name = art.sprites()[sprite].name
		plain = [p.word & ~art.FLIPS for p in parts]
		if not played and (its or name in art.WORDS or sprite in (PUFF, DROWNED)):
			continue		# a scene of the ending: only what has cells in the room, as the sleeping dogs' Zzz
		if sprite in turned:		# each picture comes when somebody shows it (turns.s)
			out[n] = parts, *turn_words(turned[sprite], parts)
		elif sprite == DROWNED:
			assert len(parts) == 1
			out[n] = parts, [art.cell_tile(art.QUOTE_CELL) | art.sprites()[sprite].palette << 9 | art.IN_FRONT | parts[0].word & art.FLIPS], (f'QUOTE_PICTURE {list_of(parts)}',)
		elif its:			# a bubble that bursts: its weapon's cells, wherever they are
			assert len(parts) == 1 and parts[0].size == 8
			out[n] = parts, None, (f'ldx a:.loword(burst_tiles) + {2 * (n - BURST_FIRST)}',)
		elif all((sprite, w) in cells for w in plain):
			out[n] = parts, words(parts, {w: cells[sprite, w] | art.IN_FRONT for w in plain}), ()
		elif sprite == PUFF:		# the ring of a popped bubble: it is in its weapon's cells, too
			assert len(parts) == 1
			out[n] = parts, None, (f'RING_PICTURE {ring_words().index(parts[0].word)}',)
		elif all((sprite, w) in near for w in plain):
			out[n] = parts, words(parts, {w: near[sprite, w] | art.IN_FRONT for w in plain}), (f'NEAR_PICTURE {item[sprite] // 16 * 2}, ${1 << item[sprite] % 16:04X}',)
	return out


def glyphs(room):
	"""Signs, digits and the three stars: [(tile word, y << 8 | x of its corner from one pixel left of its 8x8 pixels on)], None = the room has none"""
	cells, out = fixed_cells(room), []
	m = weapons()
	cut = m.frames_of_art()
	ids = {s.name: number for number, s in art.sprites().items()}
	places = []
	for (sign_x, sign_y), digits in m.DIGITS.values():
		places += [(sign_x, sign_y)] + [(8 * k, digits) for k in range(10)]
	for x, y in places:
		found, best = m.find(cut, m.SHEETS['number'], (x, y, x + 8, y + 8))
		assert m.good(best) and len(found) == 1, (x, y)
		(px, py, size, w, flips), sprite = found[0], ids[best[2].removeprefix('SPR_')]
		out.append((sprite, w, px, py, size, flips))
	for k in range(3):
		p, = art.sprites()[STARS].frames[k][0].parts
		out.append((STARS, p.word & ~art.FLIPS, p.x, p.y, p.size, p.word & art.FLIPS))
	assert all(-1 <= px < 8 and 0 <= py < 8 and size == 8 for _, _, px, py, size, _ in out)
	if any((sprite, w) not in cells for sprite, w, *_ in out):
		return None
	return [(cells[sprite, w] | (art.PRIORITY if sprite == STARS else art.IN_FRONT) | flips, py << 8 | px + 1) for sprite, w, px, py, _, flips in out]	# the original draws the stars before its blocks in front


# ---------------------------------------------------------------- Quote, his gun, the bubble around him (0x415250)
def own_words(parts, cell, palette):
	"""Tile words of parts that are sent to a cell of their own, the large ones first"""
	big, small, where = art.in_slot(parts)
	where.update({w: (2 * k, 0) for k, w in enumerate(big)})
	return [art.cell_tile(cell) + where[p.word & ~art.FLIPS][0] | palette << 9 | art.PRIORITY | p.word & art.FLIPS ^ where[p.word & ~art.FLIPS][1] for p in parts]


AROUND = 12, 5			# quote.s has the same numbers, and that nothing reaches further than 40 x 30 pixels from there


def his_place(x, y):
	"""y << 8 | x of a part, x and y from the corner of his 16x16 pixels: no part may be left of AROUND, or above it when it is one pixel higher"""
	x, y = x + AROUND[0], y + AROUND[1]
	assert 0 <= x <= 40 - 8 and 1 <= y <= 30 - 8, (x, y)
	return y << 8 | x


def quote_lines(list_of):
	"""QUOTE_ROWS: 8 bytes for each of his 12 pictures to the right and to the left, then the same with the mask: list, tile word, y << 8 | x, and
	$0100 when what he holds is one pixel higher in this picture. GUN_ROWS: 16 bytes for each weapon (as in the original's table), looking ahead, down, up, up, each to the right and to the left: list, 4 * parts, then each
	part: tile word, y << 8 | x. All places count from his corner less AROUND"""
	m = weapons()
	m.SHEETS.setdefault('gun', 'Arms.pbm')
	cut = m.frames_of_art()
	ids = {s.name: number for number, s in art.sprites().items()}

	def picture(sheet, rectangle):
		found, best = m.find(cut, sheet, rectangle)
		if best is None:
			return None, ()
		assert m.good(best), (sheet, rectangle, best)
		return art.sprites()[ids[best[2].removeprefix('SPR_')]], [art.Part(x, y, size, cell | f) for x, y, size, cell, f in sorted(found, key=lambda p: -p[2])]
	out = ['.export QUOTE_ROWS : far, GUN_ROWS : far', 'QUOTE_ROWS:']
	for mask in range(2):
		for number, frame in enumerate(FRAME_CELLS):
			for left in range(2):
				sprite, (part,) = picture(m.SHEETS['player'], (16 * frame, 32 * mask + 16 * (1 - left), 16 * frame + 16, 32 * mask + 16 * (1 - left) + 16))
				tile, = own_words([part], art.QUOTE_CELL, sprite.palette)
				assert part.size == 16
				out.append(f'\t.word {list_of([part])}, ${tile:04X}, ${his_place(part.x, part.y):04X}, ${0x100 * (number in LIFTED):04X}')
	out.append('GUN_ROWS:')
	for code in range(WEAPONS_MOST):
		for look in range(4):		# 1: down, 2: up, 3: both, which is up in the original
			for left in range(2):
				way = (0, 2, 1, 1)[look]		# as on the sheet
				x, y = 24 * (code % 13), 96 * (code // 13) + 32 * way + 16 * (1 - left)
				sprite, parts = picture('Arms.pbm', (x, y, x + 24, y + 16)) if code not in NO_GUN else (None, ())
				# drawn 8 pixels left of his corner when he looks to the left, 4 higher or lower when he looks up or down
				placed = [his_place(p.x - 8 * left, p.y + (0, -4, 4)[way]) for p in parts]
				assert len(parts) <= 3 and all(p.size == 8 for p in parts), (code, way, left, parts)
				out.append('\t.word ' + ', '.join([list_of(parts, sprite.id, art.GUN_CELL) if parts else '0', str(4 * len(parts))]
					+ [f'${v:04X}' for t, at in zip(own_words(parts, art.GUN_CELL, sprite.palette) if parts else (), placed) for v in (t, at)] + ['0'] * (6 - 2 * len(parts))))
	return out


def shield_lines(room):
	"""The two pictures of the bubble: six parts each, tile word, places as in his_place. None = the room has none"""
	cells = fixed_cells(room)
	sprite = art.sprites()[SHIELD]
	if room.sprites.get(SHIELD, [None])[0] != art.FIXED:
		return None
	out = []
	for f in range(2):
		parts = sprite.frames[f][0].parts
		assert [p.size for p in parts] == [16] + [8] * 5
		out.append('\t.word ' + ', '.join(f'${cells[SHIELD, p.word & ~art.FLIPS] | art.PRIORITY | p.word & art.FLIPS:04X}, ${his_place(p.x - 4, p.y - 4):04X}' for p in parts))
	return out


# ---------------------------------------------------------------- the cells of a weapon
def weapon_block(use):
	"""(number of cells, tiles) of a weapon: the upper halves of all its cells one after the other, 64 bytes each, then the lower halves. So any cells side by side are
	two pieces, wherever they go"""
	content = {}			# tile -> 32 bytes
	for (u, p, sprite), known in tiles().items():
		if (u, p) == (use, 0):
			for w, word in known.items():
				for q, tile in zip(art.QUARTERS, art.tiles_of(w)):
					assert content.setdefault((word & 0x1FF) + q, tile) == tile
	cells = sorted({cell_of(t) for t in content})
	assert cells == list(range(art.SHOTS_CELL, art.SHOTS_CELL + len(cells))) and len(cells) <= art.SHOTS_CELLS, use
	return len(cells), b''.join(content.get(art.cell_tile(c) + half + t, bytes(32)) for half in (0, 16) for c in cells for t in range(2))


# ---------------------------------------------------------------- the files
def write(loader, usual, bank, segment):
	"""small_shots.s: the pictures of shots and trails, for the last bank of pictures. small_effects.s: those of all rooms, a bank. small_rooms.s: tables
	for the loader (cells.s) and the numbers. bank: number of that one, and its segment. Call it before the loader writes its own files."""
	def list_of(parts, sprite=None, cell=0):		# with the colours of a gun or a word, which go to a cell of their own
		label = loader.picture(parts, sprite and art.changing_colours(sprite), loads.VRAM + art.cell_tile(cell) * loads.TILE_WORDS)
		loader.named.add(label)
		return f'.loword({label})'
	head = ['.include "small.inc"', '.import draw_objects_done']
	(art.OUT / 'small_shots.s').write_text('\n'.join(['; The pictures of shots and trails. Made by small.py.', *head, *shot_lines(bank, loader, usual, segment)]) + '\n')
	scope = Scope('effects', 'OF_EFFECTS', classes.BEHIND, 16)		# on a full line smoke goes first, then rings, blasts and words
	tables, rows, extra, with_effects, hers_names = [], [], [], [], []
	for room in sorted(art.rooms(), key=lambda r: r.number):
		while len(rows) < room.number:
			rows.append('\t.word 0, 0, 0, 0, 0, 0, 0, 0')
		turned = {t.sprite: t for t in loader.turning(room.number) if not t.thing}
		scope.usual = usual[room.number]
		found = effects(room, turned, list_of, loader.items.get(room.number, {}))
		if not found:
			rows.append('\t.word 0, 0, 0, 0, 0, 0, 0, 0')
			continue
		at = {n: 'effects::' + scope.add(*what) for n, what in found.items()}
		tables += [f'fx_{room.number}:'] + ['\t.word ' + ', '.join(f'.loword({at.get(n, "effects::nothing")})' for n in range(first, min(first + 16, TRAIL_FIRST))) for first in range(EFFECT_FIRST, TRAIL_FIRST, 16)]
		with_effects.append(room.number)
		if not is_played(room):
			rows.append(f'\t.word .loword(fx_{room.number} - {2 * EFFECT_FIRST}), {int(scope.usual == 8)}, 0, 0, 0, 0, 0, 0')
			continue
		signs, shield = glyphs(room), shield_lines(room)
		number, (part,) = star()
		cells = fixed_cells(room)
		assert signs and (number, part.word & ~art.FLIPS) in cells, room.number
		extra += [f'glyphs_{room.number}:'] + ['\t.word ' + ', '.join(f'${t:04X}, ${v:04X}' for t, v in signs)]
		if shield:
			extra += [f'shield_{room.number}:'] + shield
		rows.append(f'\t.word .loword(fx_{room.number} - {2 * EFFECT_FIRST}), {int(scope.usual == 8)}, .loword(glyphs_{room.number}), ${cells[number, part.word & ~art.FLIPS] | art.PRIORITY | part.word & art.FLIPS:04X}, '
			+ (f'.loword(shield_{room.number}), ' if shield else '0, ') + (f'.loword(hers_{room.number})' if (its := hers(room, loader)) else '0') + ', 0, 0')
		if its:
			label = [f'.loword(hers_{room.number}_{k})' for k in range(HERS_COUNT)]
			hers_names += [f'hers_{room.number}_{k}' for k in range(HERS_COUNT)]
			extra += [f'hers_{room.number}:\t.word ' + ', '.join(label)]
	names = sorted(loader.named, key=lambda n: int(n[2:]))
	lists = ['.import ' + ', '.join(f'{n} : far' for n in names[k:k + 16]) for k in range(0, len(names), 16)]
	effect_names = [n for n in names if any(f'({n})' in line for lines in scope.code for line in lines)]
	(art.OUT / 'small_effects.s').write_text('\n'.join(['; The pictures of the effects in all rooms. Made by small.py.', *head, *['.import ' + ', '.join(f'{n} : far' for n in effect_names)] * bool(effect_names), '.segment "SMALLPICTURES"',
		*scope.write('^effects_here << 16'), 'effects_here:', '.export small_effects', 'small_effects := effects::begin'] + tables + [f'.export fx_{n} : far' for n in with_effects]) + '\n')
	jobs = weapon_colours()
	uses = shot_uses()
	jobs += ['.export SHOT_USES : far', '; For each type of shot: weapon * 4 + level + 1 of the pictures that it needs', 'SHOT_USES:\t.byte ' + ', '.join(str(uses.get(t, 0)) for t in range(SHOT_TYPES))]
	jobs += ['.export WEAPON_USES : far', "; For each weapon's number in the game: weapon * 4 + 1, 0 = none", 'WEAPON_USES:\t.byte ' + ', '.join(str(4 * GAMES_WEAPONS.index(n) + 1 if n in GAMES_WEAPONS else 0) for n in range(16))]
	quote = quote_lines(list_of)
	names = sorted((n for n in loader.named if n.startswith('l_')), key=lambda n: int(n[2:]))
	lists = ['.import ' + ', '.join(f'{n} : far' for n in names[k:k + 16]) for k in range(0, len(names), 16)]
	(art.OUT / 'small_rooms.s').write_text('\n'.join(['; What the loader has to know of the fixed cells and the small things. Made by small.py.', '.p816', *lists, *['.import ' + ', '.join(f'{n} : far' for n in hers_names[k:k + 16]) for k in range(0, len(hers_names), 16)], '.import ' + ', '.join(f'fx_{n} : far' for n in with_effects),
		'.segment "SMALLPICTURES"', '.export ROOM_SMALL : far', '; 16 bytes for each room: its effects, as if number 0 were the first one, 1 = its usual size is 8x8, its signs and digits (0 = nobody plays there), tile word of the star, the bubble around Quote, what Curly shoots', 'ROOM_SMALL:', *rows, *extra, *jobs, *quote]) + '\n')
	return dict(effects=(len(scope.code), scope.bytes + 154 * len(with_effects)), numbers=numbers()[1])


def weapon_colours():
	"""Each weapon and level has some of the colours behind COLOUR_FIRST for itself: 5 words for each, $8000 = it does not use this one."""
	sys.path.append(str(art.PROJECT / 'tools/art'))
	import weapons as of_art
	wanted = {4 * (k // 3) + level + 1: of_art.colours_of(weapon, level) for k, (weapon, level) in enumerate(of_art.ALL)}
	of_rooms = {tuple(np.fromfile(path, '<u2')) for path in (art.ART / 'rooms').glob('*/obj.pal')}
	assert of_rooms
	changing = {key for colours in wanted.values() for key, colour in colours.items() if any(pal[16 * key[0] + key[1]] != colour for pal in of_rooms)}
	assert changing <= set(COLOURS), changing		# all others are in every room's palettes
	return ['.export WEAPON_COLOURS : far', '; For each weapon and level: its colours, from WEAPON_COLOUR on. $8000 = not one of its', f'WEAPON_COLOUR = {128 + 16 * COLOURS[0][0] + COLOURS[0][1]}',
		'.export WEAPON_COLOUR : abs', 'WEAPON_COLOURS:'] + ['\t.word ' + ', '.join(f'${wanted.get(use, {}).get(key, 0x8000):04X}' for key in COLOURS) for use in range(41)]


@lru_cache(None)
def tables():
	sys.path.append(str(art.PROJECT / 'src/weapons'))
	import make_tables
	return make_tables


def shot_uses():
	return {t: use for t, use in tables().USE.items() if t < SHOT_TYPES}
