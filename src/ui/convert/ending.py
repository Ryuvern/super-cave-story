#!/usr/bin/env python3
# Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
"""Data of the credits: the list of names, its figures and the big pictures. src/ui/credits.s reads it.

Usage: ending.py <output folder>	Writes credits_gen.inc, credits_data.s and their binary files.
"""
import os
import random
import re
import struct
import sys
from collections import defaultdict, namedtuple
from functools import lru_cache
from pathlib import Path

import numpy as np

from art import S, CAST, CLEAR, CREDIT_BITS, CREDIT_LEFT, CREDIT_NARROW, CREDIT_WIDTH, DARK_BLUE, GLYPH_H, NARROW_BLANK, NARROW_W, PROJECT, credit_commands, credit_lines, ending_picture, le16, sprite, sprite_table, with_edge
from places import CREDIT_EDGE
import points
import cut										# noqa: E402	tools/art, found by art.py

BANK = 0x10000
BOTTOM = 224						# a line begins to be seen when it is this far down
LEAD = 16						# ... and is ready this much earlier
FIGURES_AT = 96						# in the empty stage 0 the figures lie from this sprite cell on, and in front of it only when there is no place left
PICTURE_AT = 256					# ... and in front of this one: a big picture has the second half of sprite memory
PALETTES = 3, 4, 5, 6, 7					# ... and they have these palettes. In a room that needs them itself: room_of()
ART = Path(os.environ.get('ART', PROJECT / 'build/room/art'))	# the same as src/join/build.sh's
NEAR = 4
LUCK = 8
BIG_CELL = 0x2000					# sprites.bin: a part of 16 by 16
TRIES = 40
NO_MUSIC = 0x7FFF
SONG_REPRISED, SONG_REPRISE = 1, 42
SONGS = {SONG_REPRISED: SONG_REPRISE}			# the original's song in the list, and the one that the credits ask for in its place: the reprise of Mischievous Robot. A soundtrack without it has the original's under this number (sound/own/convert/kit.py, INSTEAD)
NARROW = 0x80						# a line whose letters have their own widths
PICTURE_LOW = 192					# cells of layer 2 in front of the maps; the others lie in the last quarter of sprite memory
PICTURE_HIGH = 768
COLUMNS, ROWS = 20, 28
ORDER = {0: (1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 17, 16), 1: (12, 18, 14, 2, 3, 4, 5, 7, 8, 9, 10, 11, 17, 15)}	# checked against the scripts

banks = [bytearray()]
tables = {}						# name: lines for ca65. They hold addresses, so the linker writes them: nobody has to know where a bank's data begin
constants = []


def constant(name, value, comment=''):
	constants.append(f'{name}\t= {value}' + (f'\t\t; {comment}' if comment else ''))


def store(data, first=0):
	"""Puts data into a bank as a whole, the first bank with room. Returns (bank, offset)."""
	while len(banks) <= first:
		banks.append(bytearray())
	for i, bank in enumerate(banks):
		if i >= first and len(bank) + len(data) <= BANK:
			break
	else:
		i, bank = len(banks), bytearray()
		banks.append(bank)
	at = len(bank)
	bank += data
	return i, at


def low(place):
	"""The address inside its bank of what store() has put away."""
	return f'.loword(credits_bank_{place[0]} + ${place[1]:04X})'


def planes(a):
	"""Cells of 16 colours: [y, x] of 0 to 15, a multiple of 8 both ways -> bytes, row by row."""
	out = bytearray()
	for y in range(0, a.shape[0], 8):
		for x in range(0, a.shape[1], 8):
			cell = a[y:y + 8, x:x + 8]
			bits = [np.packbits(cell >> p & 1, axis=1)[:, 0] for p in range(4)]
			for low, high in ((0, 1), (2, 3)):
				out += np.stack([bits[low], bits[high]], 1).tobytes()
	return bytes(out)


# ---------------------------------------------------------------- figures

def alive(line):
	"""The heights of the list at which this figure is needed: from ready to gone."""
	return line['cast_y'] - BOTTOM - LEAD, line['cast_y'] + CAST


Room = namedtuple('Room', 'places palettes')		# first cells of the places that a figure may have; {palette: {index: a colour that something else shows}}


def figure_records(lines, room, known=None):
	"""Gives each figure a place in sprite memory and one of the palettes. A figure that is there already is used again.

	A try takes the palette that needs the fewest new colours; when that ends in a corner, others follow with some luck in the
	choice. A colour may be replaced by one that is there already and nearly the same when it must be: up to NEAR steps of 31 in
	red, green and blue. The try with the fewest such colours wins. known: {figure: [(its colours, their numbers)]}, forms that
	are in the ROM: one of them costs nothing."""
	tries = [one_try(lines, random.Random(luck) if luck else None, room, known or {}) for luck in range(TRIES)]
	if not any(tries):
		raise SystemExit('no palettes or no places for the figures')
	return min((t for t in tries if t), key=lambda t: (sum(n * n for n in t[2]), t[3]))


@lru_cache(None)
def colours_of(cast):
	a = sprite('CASTS', cast)
	need = sorted(set(a[a != CLEAR].tolist()))
	assert len(need) <= 15, cast
	return need


def apart(a, b):
	return max(abs((a >> k & 31) - (b >> k & 31)) for k in (0, 5, 10))


def replaced(need, used, near):
	"""The colours that a figure gets: its own, or a near one of the palette. Two of its colours never become one."""
	out = [c if c in used else None for c in need]
	for i, c in enumerate(need):
		if out[i] is None:
			free = [(apart(c, u), u) for u in used if u not in out and u not in need]
			out[i] = min(free)[1] if free and min(free)[0] <= near else c
	return out


def one_try(lines, luck, room, known):
	now, out = [], []
	fixed = {slot: set(some.values()) for slot, some in room.palettes.items()}
	contents = {slot: [some.get(i) for i in range(1, 16)] for slot, some in room.palettes.items()}
	most, moved, new = 0, [], set()
	for line in lines:
		if not line['cast']:
			continue
		start, end = alive(line)
		now = [n for n in now if n['end'] > start]
		same = next((n for n in now if n['cast'] == line['cast']), None)
		if same:
			same['end'] = max(same['end'], end)
			out.append(dict(line=line, place=same['place'], slot=same['slot'], numbers=same['numbers'], given=same['given'], palette=tuple(c or 0 for c in contents[same['slot']])))
			continue
		places = [place for place in room.places if place not in {n['place'] for n in now}]
		if not places:
			return None
		need = colours_of(line['cast'])
		best = None
		for slot in contents:
			used = {c for n in now if n['slot'] == slot for c in n['given']} | fixed[slot]
			kept = [c if c in used else None for c in contents[slot]]
			for given, numbers in known.get(line['cast'], ()):		# as it is in the ROM already?
				if all(kept[n - 1] in (None, c) for c, n in zip(given, numbers)):
					near = max(apart(c, g) for c, g in zip(need, given))
					cost = near * 4 + len(set(given) - used) / 16 + (luck.random() * LUCK if luck else 0), slot
					if best is None or cost < best[0]:
						best = cost, slot, given, [dict(zip(numbers, given)).get(i + 1, c) for i, c in enumerate(kept)], numbers
			for near in range(NEAR + 1):
				given = replaced(need, used, near)
				if len(used | set(given)) <= 15 and kept.count(None) >= len(set(given) - used):
					break
			else:
				continue
			cost = near * 4 + len(set(given) - used) + (luck.random() * LUCK if luck else 0), slot
			if best is None or cost < best[0]:
				palette = list(kept)
				for c in given:
					if c not in palette:
						palette[palette.index(None)] = c
				best = cost, slot, given, palette, tuple(palette.index(c) + 1 for c in given)
		if best is None:
			return None
		_, slot, given, palette, numbers = best
		contents[slot] = palette
		moved += [apart(c, g) for c, g in zip(need, given) if c != g]
		if tuple(numbers) not in {some for _, some in known.get(line['cast'], ())}:
			new.add((line['cast'], tuple(numbers)))
		n = dict(cast=line['cast'], given=given, slot=slot, place=places[0], end=end, numbers=tuple(numbers), palette=tuple(c or 0 for c in palette))
		now.append(n)
		most = max(most, len({m['slot'] for m in now}))
		out.append(dict(line=line, **{k: n[k] for k in ('place', 'slot', 'numbers', 'given', 'palette')}))
	return out, most, moved, len(new)


figures, palettes = {}, {}
forms = defaultdict(list)				# figure: [(its colours, their numbers)] that are in the ROM: figure_records(known)


def figure(cast, numbers, given):
	"""Nine cells of a figure whose colours have these numbers: (bank, offset), and a bit for each part that is not empty."""
	key = cast, numbers
	if key not in figures:
		a = sprite('CASTS', cast)
		b = np.zeros((CAST, CAST), np.uint8)
		for c, n in zip(sorted(set(a[a != CLEAR].tolist())), numbers):
			b[a == c] = n
		parts = [b[:16, :16], b[:8, 16:], b[8:16, 16:], b[16:, :8], b[16:, 8:16], b[16:, 16:]]
		figures[key] = store(planes(b), 1), sum(bool(p.any()) << i for i, p in enumerate(parts))
		forms[cast] += [(some, numbers) for some in sorted({tuple(given), tuple(colours_of(cast))})]
	return figures[key]


# ---------------------------------------------------------------- the rooms behind the list

# The room and the steps of the list in which it is seen, counted from the script's <CRE, as in the original. 0 is the empty stage between them; the last time the cast stands
# in it, until the list ends.
SCENES = {0: ((74, 5743, 6122), (75, 6599, 6977), (76, 7454, 7886), (77, 8363, 8740), (78, 9217, 9647), (89, 10124, 10601), (0, 10601, None)),
	1: ((74, 5855, 6234), (75, 6711, 7087), (76, 7564, 7996), (77, 8473, 8850), (78, 9327, 9753), (89, 10230, 10707), (93, 11184, 11562), (0, 11562, None))}
MARGIN = 60						# steps; a list begins and ends so much earlier and later
# What of a room's sprites is on the screen then, with its frames. The rest never comes, so its cells and colours are free: the other half of the cast, who is
# saved in one ending only, and the clouds of the last sky, which are layers here. A room that is not named shows everything.
ANY = None
# Quote stands in the empty stage all the time, on the right (type 150).
ON_STAGE = {(0, None): {'MYCHAR': ANY},
	(78, 0): dict.fromkeys(('HELICOPTER', 'HELICOPTER_BLADE_1', 'HELICOPTER_BLADE_2', 'SKY_DRAGON', 'SUE', 'MOMORIN', 'SANTA', 'CHACO')),
	(78, 1): dict.fromkeys(('BALROG_FLYING', 'MYCHAR', 'CURLY')),
	(0, 0): {'KING': (0, 6), 'KINGS_SWORD': ANY, 'TOROKO': (0, 2), 'KAZUMA': (0, 4), 'SUE': (0, 4), 'MOMORIN': (0, 2), 'PROFESSOR_BOOSTER': (0, 8), 'JENKA': (0,), 'MYCHAR': ANY, 'SMOKE_CLOUD': ANY,
		'THANK_YOU': ANY},		# type 352's list
	(0, 1): {'NURSE_HASUMI': (0, 1), 'DR_GERO': (0, 1), 'BALROG_CAST': (0, 1), 'CURLY': (0, 3), 'MISERY': (0, 2), 'MALCO_CAST': (0, 1), 'HERMIT_GUNSMITH': (0, 1), 'MYCHAR': ANY, 'SMOKE_CLOUD': ANY, 'THANK_YOU': ANY}}
ROW, SIDE = 16, 14					# sprite cells in a row; places in it at which three fit


def height(step):
	"""Row of the list at the top of the screen after so many steps."""
	return (step + 1) // 2 - BOTTOM - 16


def panel_rows(saved):
	"""The rows of cells of the list that can be seen together with a room, the first and the one behind the last: they are dark in front of CREDIT_EDGE."""
	rooms = [(first, last) for number, first, last in SCENES[int(saved)] if number]
	return height(rooms[0][0] - MARGIN) // 8, (height(rooms[-1][1] + MARGIN) + BOTTOM + 7) // 8


def most_places(free):
	"""As many places of 3 by 3 free sprite cells as there can be, first cells. None begins in row 15: the console takes the lower half of a large sprite
	there out of row 0. Row by row; known: the best for each way to have filled the next two rows."""
	rows = [sum(1 << c for c in range(ROW) if row * ROW + c in free) for row in range(32)] + [0, 0]
	states = {(0, 0): ()}
	for row in range(32):
		after = {}

		def add(c, here, below, two, some):
			if len(after.get((below, two), ())) <= len(some):
				after[below, two] = some
			for at in range(c, SIDE):
				three = 7 << at
				if not (three & ~rows[row] or three & here or three & ~rows[row + 1] or three & below or three & ~rows[row + 2]):
					add(at + 3, here | three, below | three, two | three, some + (row * ROW + at,))
		for (here, below), some in states.items():
			add(SIDE if row == 15 else 0, here, below, 0, some)
		states = after
	return max(states.values(), key=len)


@lru_cache(None)
def room_of(number, saved):
	"""What the things of a room leave for the figures, out of the room's sprite memory as tools/art has filled it: Room, and the cells that they have."""
	folder = next((ART / 'rooms').glob(f'{number:02}_*'))
	colours = np.frombuffer((folder / 'obj.pal').read_bytes(), '<u2').reshape(8, 16)
	cells = np.frombuffer((folder / 'obj.chr').read_bytes(), np.uint8).reshape(-1, 32)
	data, names = (folder / 'sprites.bin').read_bytes(), {s.id: s.name[4:] for s in sprite_table()}
	stage, taken, palettes, at = ON_STAGE.get((number, saved)), set(), {q: {} for q in range(8)}, 2
	seen = set()
	for _ in range(int.from_bytes(data[:2], 'little')):
		sprite_number, kind, _, count = struct.unpack_from('<HBBH', data, at)
		words = np.frombuffer(data, '<u2', 2 * count, at + 6).reshape(-1, 2).tolist()
		at += 6 + 4 * count
		name = names[sprite_number]
		if stage is not None and name not in stage:
			continue
		seen.add(name)
		keys = sorted(cut.cells_of('SPR_' + name))
		assert len(keys) == count, name
		some = cut.cells_of('SPR_' + name, stage and stage[name])
		for key, (word, tile) in zip(keys, words):
			q = tile >> 9 & 7
			if kind:			# it comes and goes: all colours of its palette, and the cells of its slot below
				palettes[q] |= {i: int(c) for i, c in enumerate(colours[q]) if i and c}
			elif key in some:
				four = [(tile & 511) + n for n in ((0, 1, 16, 17) if word & BIG_CELL else (0,))]
				taken |= set(four)
				for cell in cells[four]:
					bits = np.unpackbits(cell.reshape(2, 8, 2).transpose(0, 2, 1).reshape(4, 8, 1), axis=2)
					palettes[q] |= {int(i): int(colours[q][i]) for i in np.unique((bits * np.array([1, 2, 4, 8])[:, None, None]).sum(0)) if i}
	assert stage is None or seen == set(stage), f'room {number}: {set(stage) - seen} are not in its sprite memory'
	for line in (PROJECT / 'src/sprites/places.txt').read_text().split('\n'):		# cells of 16 by 16 there
		word, *fields = line.split('\t')
		if word not in ('near', 'slot') or int(fields[0]) != number:
			continue
		assert word == 'slot', f'room {number}: a sprite that comes when it is near'
		_, _, _, many, firsts, _, sprites = fields
		if stage is None or any(names[int(one)] in stage for one in sprites.split()):
			taken |= {(n // 8 * 32 + n % 8 * 2) + k for first in firsts.split() for n in range(int(first), int(first) + int(many)) for k in (0, 1, 16, 17)}
	return Room(most_places(set(range(512)) - taken), {q: some for q, some in palettes.items() if len(some) < 15}), taken


@lru_cache(None)
def empty_stage():
	"""Room for the figures in the stage 0 between the rooms."""
	_, taken = room_of(0, None)
	places = most_places(set(range(PICTURE_AT)) - taken)
	return Room(tuple(sorted(places, key=lambda place: (place < FIGURES_AT, place))), {q: {} for q in PALETTES})


# ---------------------------------------------------------------- the list

texts = {}


def text(string):
	string = string.rstrip()
	if string not in texts:
		texts[string] = store(bytes(ord(c) for c in string))
	return texts[string]


def lists(saved, narrow=False):
	"""The three lists of one version: lines, figures, music. narrow: laid out for the narrow letters; its lines have their fixed step, never widths of their own."""
	lines = [line for line in credit_lines(bool(saved), bool(narrow))]
	version = saved + 2 * narrow
	out = []
	for line in sorted((l for l in lines if l['text'].strip()), key=lambda l: l['y']):
		place = text(line['text'])
		assert place[0] == 0
		letters_at = line['x'] | (len(line['text'].rstrip()) | NARROW * (line['beside'] and not narrow)) << 8
		out.append(f".word {line['y']}, {letters_at}, {low(place)}")
	out.append('.word $7FFF, 0, 0')
	records, most, moved, _ = figure_records(lines, empty_stage(), forms)
	shown = figure_list(records)
	rooms, told = [], []
	for number, first, last in SCENES[saved]:
		room, taken = room_of(number, saved)
		if not taken & {place + row * ROW + n for place in empty_stage().places for row in range(3) for n in range(3)} and not any(room.palettes.get(q, True) for q in PALETTES):
			continue				# the usual list does nobody any harm there
		top, bottom = height(max(first - MARGIN, 0)), height(last + MARGIN) if last else 0x7FFF
		mine = [line for line in lines if line['cast'] and alive(line)[0] <= bottom and alive(line)[1] > top]
		own, _, away, new = figure_records(mine, room, forms)
		name = f'credits_room_{number}_{version}'
		tables[name] = figure_list(own)
		name = next(other for other in tables if other.startswith('credits_room_') and tables[other] == tables[name])		# often the same as with the other end
		if name != f'credits_room_{number}_{version}':
			del tables[f'credits_room_{number}_{version}']
		rooms.append(f'.word {number}, {max(first - 2 * MARGIN, 0) if number == 0 else 0}, .loword({name})')
		told.append(f'{number}: {len(own)} figures, {len(room.places)} places, palettes {sorted({r["slot"] for r in own})}, {new} new forms, colours {sorted(away)}')
	rooms.append('.word $FFFF, 0, 0')
	tables[f'credits_rooms_{version}'] = rooms
	print(f'credits, version {version}, rooms with a list of their own: ' + '; '.join(told))
	music, stop = bytearray(), 0
	for step, name, value in credit_commands(bool(saved)):
		if name == 'MUSIC':
			music += le16(step, SONGS.get(value[0], value[0]))
		elif name == 'FADE':
			music += le16(step, 0xFFFF)
		elif name == 'END':
			stop = step
	music += le16(NO_MUSIC, 0)
	print(f'credits, version {version}: {len(lines)} lines, {len(records)} figures, at most {most} palettes together, colours replaced by one that is so many steps away: {sorted(moved)}; {stop} steps')
	return out, shown, bytes(music), stop


def figure_list(records):
	"""Lines for ca65 of a list of figures, in the order in which they come."""
	heights = [r['line']['cast_y'] for r in records]
	assert heights == sorted(heights) and records
	shown = []
	for r in records:
		place, parts = figure(r['line']['cast'], r['numbers'], r['given'])
		if r['palette'] not in palettes:
			palettes[r['palette']] = len(palettes)
		x = r['line']['cast_x']
		assert x % 8 == (4 if r['line']['beside'] else 0) and (r['line']['beside'] or x + CAST <= CREDIT_EDGE)
		shown += [f".word {r['line']['cast_y'] & 0xFFFF}, {x | parts << 8}, {r['place'] | r['slot'] << 9 | 3 << 12}, {low(place)}", f".byte ^credits_bank_{place[0]}, {palettes[r['palette']]}"]
	return shown + ['.word $7FFF, 0, 0, 0, 0']


# ---------------------------------------------------------------- the big pictures

LAST = 15, 16						# the pictures that stay at the end, with the signature "PiXEL 2004.12"
SIGNED_FROM = 226					# ... which stands below this row, in the picture's lightest colour on its plain darkest one


def shown_picture(number):
	"""What we show of a big picture: 224 of its 240 rows, and of its 160 columns all but the first 8, which lie outside of our screen. Of most pictures 8 rows are left out at the top and 8 at the
	bottom. The last two have the signature in the lowest rows: of these the 16 rows of sky at the top are left out, and the signature stands 5 rows higher, 8 lines away from our lower edge, which many
	televisions hide, and 8 columns further right, so that it has the original's place on the screen again."""
	a = ending_picture(number)
	if number not in LAST:
		return a[8:8 + ROWS * 8]
	light = lambda c: (c & 31) + (c >> 5 & 31) + (c >> 10 & 31)
	ink = a == max(np.unique(a[SIGNED_FROM:]).tolist(), key=light)
	ink[:SIGNED_FROM] = False
	out = np.where(ink, a[-1, 0], a)
	out[np.roll(ink, (-5, 8), (0, 1))] = a[ink][0]
	return out[-ROWS * 8:]


def big_picture(number):
	"""Points (colour numbers), cells, map (rows of columns) and colours of one picture."""
	a = shown_picture(number)
	colours = sorted(set(a.ravel().tolist()))
	assert len(colours) <= 15
	b = np.zeros(a.shape, np.uint8)
	for i, c in enumerate(colours):
		b[a == c] = i + 1
	known, cells, table = {}, [np.zeros((8, 8), np.uint8)], np.zeros((ROWS, COLUMNS), int)
	for r in range(ROWS):
		for c in range(COLUMNS):
			cell = b[r * 8:r * 8 + 8, c * 8:c * 8 + 8]
			for flip, f in ((0, cell), (0x4000, cell[:, ::-1]), (0x8000, cell[::-1]), (0xC000, cell[::-1, ::-1])):
				if f.tobytes() in known:
					table[r, c] = known[f.tobytes()] | flip
					break
			else:
				n = len(cells)
				cells.append(cell)
				table[r, c] = known[cell.tobytes()] = n if n < PICTURE_LOW else n - PICTURE_LOW + PICTURE_HIGH
	assert len(cells) <= PICTURE_LOW + 256, number
	return b, cells, table, le16(DARK_BLUE, *colours, *[0] * (15 - len(colours)))


def packed_picture(b, cells, table):
	"""The points with what is told of each cell: None for a new one, or an earlier one's number, with 512 and 1024 for its flips (points.py). Returns the packed bytes, bits of a colour, questions."""
	numbers = np.where(table & 1023 >= PICTURE_HIGH, (table & 1023) - PICTURE_HIGH + PICTURE_LOW, table & 1023) | (table >> 14 & 3) << 9
	told, new = [], 0
	for n in numbers.ravel().tolist():
		told.append(None if n == new + 1 else n)
		new += n == new + 1
	assert new + 1 == len(cells)
	bits = int(b.max()).bit_length()
	return *points.pack(b.ravel().tolist(), COLUMNS * 8, bits, told), bits


def scripts_order(saved):
	"""The pictures in the order in which the scripts of stage 0 show them."""
	body = {e.strip()[1:5]: e for e in re.split(r'\n(?=#\d{4})', '\n' + S.script_text('Stage/0.tsc')) if e.strip()}
	out, event = [], '0100'
	for start in ('0100', '1090'):
		event = start
		while event in body:
			then = None
			for code, a, b in re.findall(r'<(SIL|EVE|FLJ)(\d{4})(?::(\d{4}))?', body[event]):
				if code == 'SIL':
					out.append(int(a))
				elif code == 'EVE' or int(a) == 2000 and saved:
					then = a if code == 'EVE' else b
					break
			event = then if then != '0200' else None
	return tuple(out)


def letter(c, edge, narrow=False):
	"""Letter c for credits.s: its rows 1 to 12 with two bytes each, the letter's points and those with its edge (without: the letter's again). Bit 7 is the edge at its left.
	narrow: the narrow letter."""
	bits = np.zeros((GLYPH_H + 1, 8), bool)
	if narrow:
		bits[:GLYPH_H, 1:1 + NARROW_W] = CREDIT_NARROW.get(c, NARROW_BLANK)
	elif c in CREDIT_BITS:
		bits[:GLYPH_H, 1:7] = CREDIT_BITS[c]
	assert not bits[:2].any() or c not in used_letters(), f'{chr(c)!r}: its edge begins above row 1'
	return np.packbits(np.stack([bits, with_edge(bits) if edge else bits], 1)[1:], axis=2).tobytes()


@lru_cache(None)
def used_letters():
	return {ord(c) for saved in (False, True) for narrow in (False, True) for line in credit_lines(saved, narrow) for c in line['text']}


def main():
	folder = Path(sys.argv[1])
	font, plain, narrow, narrow_plain = (b''.join(letter(c, edge, slim) for c in range(32, 127)) for slim in (False, True) for edge in (True, False))
	widths = bytes(CREDIT_WIDTH.get(c, 0) + 1 | CREDIT_LEFT.get(c, 0) << 4 for c in range(32, 127))	# way to the next letter, empty columns
	fade = bytearray()				# 16 pictures of the fade, 16 rows of 16 points: a bit is set where the fade covers
	for f in range(16):
		fade += np.packbits(sprite('FADE_DIAMOND', f) != CLEAR, axis=1).tobytes()
	places = {name: store(data) for name, data in (('credits_zero', bytes(64)), ('credits_full', bytes((255, 0)) * 8), ('credits_font', font), ('credits_font_plain', plain), ('credits_font_narrow', narrow), ('credits_font_narrow_plain', narrow_plain), ('credits_widths', widths), ('credits_fade', fade))}
	stops = []
	for saved in (0, 1):
		lines, shown, music, stop = lists(saved)
		stops.append(stop)
		tables[f'credits_lines_{saved}'], tables[f'credits_figures_{saved}'] = lines, shown
		places[f'credits_music_{saved}'] = store(music)
		assert ORDER[saved] == scripts_order(saved), scripts_order(saved)
	for saved in (0, 1):			# the same lists for the narrow letters: tables 2 and 3
		tables[f'credits_lines_{saved + 2}'], tables[f'credits_figures_{saved + 2}'], _, stop = lists(saved, 1)
		assert stop == stops[saved]
	places['credits_palettes'] = store(b''.join(le16(0, *p) for p in palettes))
	assert all(bank == 0 for bank, _ in places.values())
	numbers = sorted({n for order in ORDER.values() for n in order})
	table, sizes, packed, asked = [], [], [], []
	for n in range(max(numbers) + 1):
		if n not in numbers:
			table.append('.res 16, 0')
			continue
		b, cells, cell_map, colours = big_picture(n)
		data, questions, bits = packed_picture(b, cells, cell_map)
		of_points, of_colours = store(data, 1), store(colours)
		after = [order[order.index(n) + 1] if n in order[:-2] else 0 for order in (ORDER[0], ORDER[1])]	# rooms come before the last one
		table += [f'.word {low(of_points)}, ^credits_bank_{of_points[0]}', f'.word {len(cells)}, {1 << 4 - bits}, {low(of_colours)}, ^credits_bank_{of_colours[0]}, {after[0]}, {after[1]}']
		sizes.append(len(cells))
		packed.append(len(data))
		asked.append(questions)
	tables['credits_pictures'] = table
	assert ORDER[0][-2] == ORDER[1][-2]	# the rooms come behind it
	for name, value, comment in (('CREDIT_BEFORE_LAST', ORDER[0][-2], 'the rooms come behind it, and then ...'), ('CREDIT_LAST_0', ORDER[0][-1], '... the last one'), ('CREDIT_LAST_1', ORDER[1][-1], ''),
			('PICTURE_RECORD', 16, 'bytes of credits_pictures'), ('PICTURE_COLS', COLUMNS, 'cells of a big picture'), ('PICTURE_ROWS', ROWS, ''), ('PICTURE_CELLS_MOST', max(sizes), 'different ones'),
			('PICTURE_WORD', '2 << 10', 'its map: palette 2'), ('POINT_NEIGHBOURS', points.NEIGHBOURS, 'contexts of points.py'), ('POINT_TREE', points.TREE, ''), ('POINT_NEW', points.NEW, ''),
			('POINT_BEFORE', points.BEFORE, ''), ('POINT_ABOVE', points.ABOVE, ''), ('POINT_NUMBER', points.NUMBER, ''), ('POINT_NUMBER_BITS', points.NUMBER_BITS, ''), ('POINT_CONTEXTS', points.CONTEXTS, ''),
			('POINT_STATE_BYTES', 2 * len(points.states()), 'one of the three tables POINT_STATES'),
			('CREDIT_BANKS', len(banks), ''), ('CREDIT_STOP_0', stops[0], 'step in which the list stops'), ('CREDIT_STOP_1', stops[1], ''),
			('CREDIT_FIRST_0', ORDER[0][0], 'the first big picture'), ('CREDIT_FIRST_1', ORDER[1][0], ''), ('PICTURE_LOW', PICTURE_LOW, 'cells of a big picture at the start of layer 2'),
			('CREDIT_EDGE', CREDIT_EDGE, 'the rooms behind the list begin here'), *((f'PANEL_{word}_{saved}', panel_rows(saved)[i], '') for saved in (0, 1) for i, word in enumerate(('FIRST', 'END'))),
			('PICTURE_HIGH', PICTURE_HIGH, 'number of the cell behind them'), ('CREDIT_LEAD', LEAD, ''),
			('SONG_REPRISE', SONG_REPRISE, 'the reprise in the list, and ...'), ('SONG_REPRISED', SONG_REPRISED, '... the song of the original that stands there, for the option "Credits Song"')):
		constant(name, value, comment)
	asm = ['; Written by convert/ending.py. Do not edit.', '.p816']
	for i, bank in enumerate(banks):
		(folder / f'credits_{i}.bin').write_bytes(bank)
		asm += [f'.segment "CREDITS{i}"', f'.export credits_bank_{i} : far', f'credits_bank_{i}: .incbin "credits_{i}.bin"']
		if i == 0:
			asm += [line for name, lines in tables.items() for line in (f'.export {name} : far', f'{name}:', *lines)]
	(folder / 'credits_data.s').write_text('\n'.join(asm) + '\n')
	lines = constants + ['.macro POINT_STATES'] + [f".word {', '.join(str(row[k] * (2 if k else 1)) for row in points.states())}" for k in range(3)] + ['.endmacro']
	lines += [f'.global credits_bank_{i} : far' for i in range(len(banks))] + [f'.global {name} : far' for name in tables] + [f'{name}\t= credits_bank_0 + ${at:04X}' for name, (_, at) in places.items()]
	(folder / 'credits_gen.inc').write_text('; Written by convert/ending.py. Do not edit.\n' + '\n'.join(lines) + '\n')
	print(f'credits: {len(figures)} forms of figures, {len(palettes)} palettes, pictures of {min(sizes)} to {max(sizes)} cells, {sum(sizes)} together, packed {sum(packed)} bytes in {min(asked)} to {max(asked)} questions; banks: {[len(b) for b in banks]}')


if __name__ == '__main__':
	main()
