#!/usr/bin/env python3
# Cave Story for the SNES, by Ryuvern, 2027. Licence: GPLv3, see LICENCES.md
#
# Converts all art of the original game to SNES data under build/room/art and checks it by drawing every picture back from the
# written files. Run: python3 tools/art/build.py
import json
import os
import struct
import sys

if os.environ.get('PYTHONHASHSEED') != '0':			# sets of names must come in the same order in every run
	os.execve(sys.executable, [sys.executable] + sys.argv, dict(os.environ, PYTHONHASHSEED='0'))

import numpy as np

import apart
import cut
import fit
import level as L
import palettes as P
import screens as C
import weapons
from common import OUT, palette_bytes, snes, sprite_table, tile_bytes

BIG_CELL, HFLIP, VFLIP = 0x2000, 0x4000, 0x8000		# bits of a part's word in frames.bin
SECOND_PALETTE = 0x80								# bit of a frame's count byte: draw with the colours of the flash
SECOND_GROUP = 0x1000								# bit of a part's word: its colours are the sprite's second group (one sprite: the sky dragon)
GUN = 'gun', 0										# stands for a weapon where Quote's own gun is meant
GUN_NUMBER = 255
TAKES_TURNS, IN_STEP = 0x80, 0x40					# bits of a count in slots.bin
FADE = snes((0, 0, 0x21))							# the fade's dark blue


def write(name, data):
	path = os.path.join(OUT, name)
	os.makedirs(os.path.dirname(path), exist_ok=True)
	with open(path, 'wb') as f:
		f.write(data)
	return len(data)


# ---------------------------------------------------------------- sprites of all rooms

# {colour: index} of a sprite, and the common palette that holds it (None = the room decides).
class Colours:
	def __init__(self, solution):
		self.index, _, self.special, _ = solution
		self.layout = P.common_layout()
		self.named, guns = {}, {}
		for number, (_, at) in zip((0, 4, 5), self.layout):
			for name, entries in at.items():
				(guns if name in fit.GUNS else self.named)[name] = entries, number
		for name in fit.GUNS:						# a gun held upright has the colours of the same gun held level
			for form in (name, name + '_VERT', name + 'VERT'):
				if name in guns:
					self.named[(form,) + GUN] = guns[name]
		for w, levels in fit.WEAPONS.items():
			for i, names in enumerate(levels):
				for n in names:
					if n in self.named:				# an effect that is there without the weapon too
						continue
					self.named.setdefault((n, w, i), self.named['%s %d' % (w, i + 1)])

	# weapon = (name, level) for the sprites of shots: another weapon may keep the same sprite in another palette
	def of(self, sprite, weapon=None):
		short = sprite[4:]
		if weapon and (short,) + weapon in self.named:
			return self.named[(short,) + weapon]
		if short in self.named:
			return self.named[short]
		colours = P.sprite_colours(sprite)
		home = P.common_home(sprite)
		if home is not None:
			layout = dict(zip((0, 4, 5), self.layout))[home][0]
			return {c: layout[c] for c in colours}, home
		return {c: self.special.get((sprite, c), self.index.get(c)) for c in colours}, None


# All pictures of parts, stored once for every different set of pixels, and the frames of all sprites.
class Store:
	def __init__(self, colours):
		self.colours = colours
		self.big, self.small = [], []
		self.number = {}

	# Number of a part's picture with a sprite's indices.
	def cell(self, key, entries):
		a = P.indices(key, entries)
		k = key[0], a.tobytes()
		if k not in self.number:
			pool = self.big if key[0] == 16 else self.small
			self.number[k] = len(pool)
			pool.append(b''.join(tile_bytes(a[y:y + 8, x:x + 8]) for y in range(0, key[0], 8) for x in range(0, key[0], 8)))
		return self.number[k]

	def frame(self, name, f, entries):
		big = [q for q in f.pieces if q.size == 16]
		small = [q for q in f.pieces if q.size == 8]
		out = struct.pack('<4B', len(big) | (SECOND_PALETTE if f.tint else 0), len(small), f.w, min(f.h, 255))
		for q in big + small:
			word = self.cell(q.cell, entries) | (BIG_CELL if q.size == 16 else 0) | P.group_of(q.cell, name) * SECOND_GROUP | (HFLIP if q.flip & 1 else 0) | (VFLIP if q.flip & 2 else 0)
			out += struct.pack('<hhH', q.x, q.y, word)
		return out


# Sprites that rooms, weapons and the player use. The rest of NXEngine's table belongs to screens.py or is never drawn.
def sprites_to_store(rooms):
	names = set(fit.full(fit.ALWAYS + fit.MESSAGES + fit.GUNS + ['MYCHAR', 'MYCHAR_MIMIGA', 'BUBBLE_BURST']))
	names |= {g + 'VERT' for g in ('SPR_SNAKEGUN', 'SPR_FIREBALLGUN')}
	names |= {'SPR_%s_VERT' % g for g in ('PSTAR', 'MGUN', 'MLAUNCHER', 'SUPER_MLAUNCHER', 'NEMESIS', 'BUBBLER', 'SPUR')}
	names |= set(fit.full(n for w in fit.WEAPONS.values() for l in w for n in l)) | {'SPR_PDROWNED', 'SPR_ISLAND'}
	for r in rooms:
		names |= (r.sprites | r.common()) - fit.ON_LAYER_2.get(r.stage.id, set())
	return sorted(n for n in names if n in {s.name for s in sprite_table()})


# frames.bin: all frames; sprites.idx: per sprite number the word offset of its first frame's pointer, frames, directions.
def write_sprites(rooms, colours):
	store = Store(colours)
	wanted = sprites_to_store(rooms)
	shots = {'SPR_' + n: (w, i) for w, v in fit.WEAPONS.items() for i, l in enumerate(v) for n in l}
	table, frames, pointers, entries_out, where = [], b'', [], b'', {}
	entry_at = []
	offsets = {}

	def add(sprite, entries):
		nonlocal frames
		s = next(s for s in sprite_table() if s.name == sprite)
		first = len(pointers)
		pictures = cut.cut_sprite(s.id)
		for f in range(s.nframes):
			for d in range(s.ndirs):
				b = store.frame(sprite, pictures[(f, d)], entries)
				if b not in offsets:
					offsets[b] = len(frames)
					frames += b
				pointers.append(offsets[b])
		return first, s.nframes, s.ndirs

	records = {}
	in_rooms = set().union(*(r.sprites | r.common() for r in rooms))
	for name in wanted:
		weapons = [(w, i) for w, v in fit.WEAPONS.items() for i, l in enumerate(v) if name[4:] in l]
		if colours.of(name, GUN)[1] is not None and (name[4:],) + GUN in colours.named:
			weapons.append(GUN)
		if not weapons or name in in_rooms:				# also shown without a weapon, so with the room's or the common colours
			weapons.append(None)
		for weapon in weapons:
			entries, home = colours.of(name, weapon)
			first, n, d = add(name, entries)
			records[(name, weapon)] = dict(first=first, frames=n, dirs=d, home=home, entries=entries)
	big = write('sprites/cells16.chr', b''.join(store.big))
	small = write('sprites/cells8.chr', b''.join(store.small))
	write('sprites/frames.bin', frames)
	write('sprites/pointers.bin', struct.pack('<%dI' % len(pointers), *pointers))
	ids = {s.name: s.id for s in sprite_table()}
	index = b''
	for (name, weapon), r in sorted(records.items(), key=lambda k: (ids[k[0][0]], str(k[0][1]))):
		r['colours'] = len(entries_out)
		pairs = {}
		for key in cut.cells_of(name):
			for c in np.unique(cut.CELLS[key]).tolist():
				if c != cut.CLEAR:
					pairs[c if c in r['entries'] else c & 0xFFFF] = int(cut.shown(np.array([c]), 1)[0])
		lines = []
		for c, i in sorted(r['entries'].items(), key=lambda e: e[1]):
			# a weapon's entries may hold colours of its other shots, which are in none of this sprite's groups
			for group in [g for g, cs in enumerate(P.colour_groups(name)) if c in cs] or [0]:
				lines.append(struct.pack('<3H', i | group << 8, c & 0x7FFF, pairs.get(c, c & 0x7FFF)))
		entries_out += struct.pack('<H', len(lines)) + b''.join(lines)
		number = 0 if not weapon else GUN_NUMBER if weapon == GUN else list(fit.WEAPONS).index(weapon[0]) * 4 + weapon[1] + 1
		index += struct.pack('<HHHBBBB', ids[name], r['first'], r['colours'], r['frames'], r['dirs'], 255 if r['home'] is None else r['home'], number)
	write('sprites/colours.bin', entries_out)
	write('sprites/sprites.idx', index)
	return store, records, dict(cells16=len(store.big), cells8=len(store.small), bytes=big + small + len(frames) + 4 * len(pointers) + len(entries_out) + len(index))


# ---------------------------------------------------------------- the sprite memory of one room

# Gives cells of 16x16 (0-127) to pictures. An 8x8 picture that is a quarter of a 16x16 one in memory uses that quarter; the
# others share cells, four in each.
class Memory:
	def __init__(self, first=0):
		self.first = self.next = first
		self.at = {}				# key -> (tile number, flip)
		self.data = {}				# tile number -> 32 bytes

	@staticmethod
	def tile(c):
		return (c >> 3) * 32 + (c & 7) * 2

	def take(self, count=1):
		c = self.next
		self.next += count
		if self.next > 128:
			raise ValueError('more than 128 cells')
		return c

	# keys: {(key, sprite's entries as a tuple)}
	def load(self, keys):
		pictures = {}
		for key, entries in keys:
			pictures[(key, entries)] = P.indices(key, dict(entries))
		quarters = {}
		for k in sorted((k for k in pictures if k[0][0] == 16), key=lambda k: pictures[k].tobytes()):
			a = pictures[k]
			same = quarters.get(('all', a.tobytes()))
			if same is not None:
				self.at[k] = same, 0
				continue
			n = self.tile(self.take())
			quarters[('all', a.tobytes())] = n
			self.at[k] = n, 0
			for i, (y, x) in enumerate(((0, 0), (0, 8), (8, 0), (8, 8))):
				q = a[y:y + 8, x:x + 8]
				t = n + (i & 1) + (i >> 1) * 16
				self.data[t] = tile_bytes(q)
				for f in range(4):
					quarters.setdefault(cut.flipped(q, f).tobytes(), (t, f))
		free = []
		for k in sorted((k for k in pictures if k[0][0] == 8), key=lambda k: pictures[k].tobytes()):
			a = pictures[k]
			if a.tobytes() not in quarters:
				if not free:
					n = self.tile(self.take())
					free = [n, n + 1, n + 16, n + 17]
				t = free.pop(0)
				self.data[t] = tile_bytes(a)
				for f in range(4):
					quarters.setdefault(cut.flipped(a, f).tobytes(), (t, f))
			self.at[k] = quarters[a.tobytes()]

	def bytes(self):
		rows = max(self.data, default=-1) // 32 + 1
		return b''.join(self.data.get(t, bytes(32)) for t in range(rows * 32))


def frozen(entries):
	return tuple(sorted(entries.items()))


def cells_with(sprite, entries):
	return {(k, frozen({c: i for c, i in entries.items()})) for k in cut.cells_of(sprite)}


# Slots at the start of sprite memory, the same in every room where Quote can act.
def fixed_cells(play):
	sizes = [('quote', fit.QUOTE_SLOT), ('gun', fit.GUN_SLOT), ('word', max(cut.slot_of(s) for s in fit.full(fit.MESSAGES))), ('weapon', fit.weapon_slot()), ('icons', fit.ICONS_SLOT)]
	out, c = {}, 0
	for name, tiles in sizes if play else ():
		out[name] = c, tiles // 4
		c += tiles // 4
	return out, c


# Where everything of a room is: {'resident': sprites loaded with the room, 'near': sprites that come and go, 'slots': ...}
def room_plan(room, colours, solution):
	_, out, _, _ = solution
	fixed, first = fixed_cells(room.play)
	bins = out[room.stage.id][1]
	home = {}
	for k, units in zip(P.ROOM_PALETTES, bins):
		for name, cs, _ in units:
			home.setdefault(name, []).append((k, cs))
	layer = fit.ON_LAYER_2.get(room.stage.id, set())
	resident, near = set(), set()
	slots = {}
	for w in room.windows():
		for gone in room.moments():
			sprites, objects = room.need(w, gone, False)
			(near if room.apart() else resident).update(sprites - layer)
			for o in set(objects):
				slots[o] = max(slots.get(o, 0), objects.count(o))
		# where the fullest place keeps all pictures of a kind, a place with fewer of them still uses slots
		for o in set(room.stream) - room.shared():
			cheaper = (fit.resident_tiles(frozenset(room.by_object[o] - room.common()), room.apart()) - 1) // room.stream[o]
			slots[o] = max(slots.get(o, 0), min(cheaper, sum(near for (kinds, _, _, _), (near, _) in w.items() if o in kinds)))
	common = room.common()
	resident |= common & near
	near -= resident
	memory = Memory(first)
	drawn = lambda names: sorted(n for n in names if P.sprite_colours(n))
	memory.load({k for n in drawn(resident) for k in cells_with(n, colours.of(n)[0])})
	return dict(fixed=fixed, resident=drawn(resident), near=drawn(near), slots=slots, memory=memory, home=home)


# The palette of one part of a sprite in a room.
def palette_for(plan, colours, sprite, key):
	home = colours.of(sprite)[1]
	if home is not None:
		return home
	want = P.labels(key, sprite)
	return next(k for k, cs in plan['home'][sprite] if want <= cs)


def write_room(room, colours, solution, records):
	s = room.stage
	folder = 'rooms/%02d_%s/' % (s.id, s.file)
	l, p = L.convert(s), L.picture(s)
	sizes = dict(bg1=write(folder + 'bg1.chr', l.chr))
	write(folder + 'entry.bin', struct.pack('<%dH' % len(l.entries), *l.entries))
	write(folder + 'map.bin', struct.pack('<HH', l.map.shape[1], l.map.shape[0]) + bytes(l.map.astype(np.uint8).flatten().tolist()))
	write(folder + 'remap.bin', bytes(l.remap.get(n, 255) for n in range(256)))
	if l.placed:
		write(folder + 'picture_blocks.bin', b''.join(struct.pack('<3B', x, y, n) for (y, x), n in sorted(l.placed.items())))
	if s.id in L.R.UNTIL:			# the flag with which some of these things go, and the blocks that show them
		kind, flag = L.R.UNTIL[s.id]
		changes = L.changed(L.R.level(s, True), L.R.level(s, True, (kind,)))
		write(folder + 'until.bin', struct.pack('<H', flag) + b''.join(struct.pack('<2B', x, y) for y, x in changes))
	if p:
		sizes['bg2'] = write(folder + 'bg2.chr', p.chr)
		for i, m in enumerate(p.maps):
			write(folder + 'bg2%s.map' % ('' if i == 0 else '_far'), L.map_bytes(m))
	back = L.background_palettes(s)
	if s.id in fit.ON_LAYER_2:
		boss = C.layer_boss(s.id)
		sizes['boss'] = write(folder + 'boss.chr', boss.chr)
		out = b''
		for (name, f, d), (m, tint) in sorted(boss.maps.items()):
			out += struct.pack('<H4B', next(t.id for t in sprite_table() if t.name == name), f, d, m.shape[1], m.shape[0] | (SECOND_PALETTE if tint else 0))
			out += struct.pack('<%dH' % m.size, *(m + 0).flatten().tolist())
		write(folder + 'boss.map', out)
		if s.id == C.MACHINE:			# doors.map: opening, hurt, then for each tile its number (up to 4095) and its map word without it
			d = C.machine_doors()
			sizes['doors'] = write(folder + 'doors.chr', d.chr)
			write(folder + 'doors.map', b''.join(struct.pack('<BB%dH' % (2 * d.words[k].size), *k, *np.stack([d.numbers[k], d.words[k]], -1).flatten().tolist()) for k in d.words))
		write(folder + 'boss.pal', b''.join(palette_bytes(q) for q in boss.palettes + boss.flash))
	write(folder + 'bg.pal', b''.join(palette_bytes(back.get(k, [])) for k in range(8)))
	plan = room_plan(room, colours, solution)
	sizes['obj'] = write(folder + 'obj.chr', plan['memory'].bytes())
	pal = P.room_palettes(solution, s.id)
	icon = C.icons()[1].palette
	if s.id not in fit.CREDITS:
		pal[7] = {i: c for i, c in enumerate(icon) if i and c}
		assert max(pal[7]) < 15, 'the icons take the last colour, which is what stands behind them under a fade'
		pal[7][15] = FADE			# as src/ui/convert has it (icon_palette): behind a door nobody sends the icons' colours again when their pictures are still there
	write(folder + 'obj.pal', b''.join(palette_bytes([0] + [pal.get(k, {}).get(i, 0) for i in range(1, 16)]) for k in range(8)))
	# sprites.bin: count, then per sprite: number, kind (0 loaded with the room, 1 near the screen, 2 in a slot), palette, and
	# for the first kind the tile of each of its parts, in the order of cells_of
	ids = {t.name: t.id for t in sprite_table()}
	streamed = {n for o in plan['slots'] for n in room.by_object[o]} - set(plan['resident']) - set(plan['near'])
	out, count = b'', 0
	for kind, names in enumerate((plan['resident'], plan['near'], sorted(n for n in streamed if P.sprite_colours(n)))):
		for n in names:
			keys = sorted(cut.cells_of(n))
			pals = [palette_for(plan, colours, n, k) for k in keys]
			out += struct.pack('<HBBH', ids[n], kind, pals[0], len(keys))
			entries = frozen(colours.of(n)[0])
			for k, q in zip(keys, pals):
				tile, flip = plan['memory'].at.get((k, entries), (0, 0)) if kind == 0 else (0, 0)
				number = STORE.cell(k, dict(entries))
				out += struct.pack('<HH', number | P.group_of(k, n) * SECOND_GROUP | (BIG_CELL if k[0] == 16 else 0), tile | q << 9 | (flip & 1) << 14 | (flip >> 1) << 15)
			count += 1
	write(folder + 'sprites.bin', struct.pack('<H', count) + out)
	# flashes.bin: per sprite whose frames of the flash are drawn with another palette of the room: number, that palette
	write(folder + 'flashes.bin', b''.join(struct.pack('<HH', ids[n], k) for n, k in sorted(P.second_palettes(solution, s.id).items())))
	# slots.bin: object, how many slots (bit 7: it takes turns with another object in one slot; bit 6: all copies show the picture
	# of this one slot), cells of each
	turns = {o for group in fit.TURNS if len(group & set(plan['slots'])) > 1 for o in group}
	flags = lambda o: (TAKES_TURNS if o in turns else 0) | (IN_STEP if o in room.shared() else 0)
	if max(plan['slots'].values(), default=0) >= IN_STEP:
		raise ValueError('too many slots of one kind in ' + s.file)
	slots = b''.join(struct.pack('<HBB', fit.object_names().get(o, 0), n | flags(o), room.stream[o] // 4) for o, n in sorted(plan['slots'].items()))
	write(folder + 'slots.bin', struct.pack('<HH', len(plan['slots']), plan['memory'].next) + slots)
	return plan, sizes


def write_screens():
	total = 0
	for name, cards in (('faces', C.faces()), ('items', C.items()), ('icons', C.icons()), ('places', C.places()), ('casts', C.casts())):
		total += write('screens/%s.chr' % name, b''.join(C.card_bytes(c) for c in cards))
		own = name in ('faces', 'casts')
		total += write('screens/%s.pal' % name, b''.join(palette_bytes(c.palette) for c in (cards if own else cards[:1])))
	for name in C.SETS:
		s = C.sheet(name)
		total += write('screens/%s.chr' % name, s.chr)
		total += write('screens/%s.pal' % name, b''.join(palette_bytes([0] + q, 4) for q in s.palettes))
		out = b''
		ids = {t.name: t.id for t in sprite_table()}
		for (sprite, f, d), m in s.maps.items():
			out += struct.pack('<H4B', ids['SPR_' + sprite], f, d, m.shape[1], m.shape[0]) + struct.pack('<%dH' % m.size, *m.flatten().tolist())
		total += write('screens/%s.map' % name, out)
	for name in C.ENDING:
		chars, m, palette = C.ending(name)
		path = 'screens/ending/' + name.split('/')[-1].lower().replace('spr_', '').replace(' ', '_')
		total += write(path + '.chr', chars) + write(path + '.pal', palette_bytes(palette))
		total += write(path + '.map', struct.pack('<HH%dH' % m.size, m.shape[1], m.shape[0], *m.flatten().tolist()))
	currents = b''
	for kind in (0xA0, 0xA1, 0xA2, 0xA3):
		for f in range(8):
			a = L.indexed(L.R.current(kind, f), L.shared_index())
			currents += b''.join(tile_bytes(a[y:y + 8, x:x + 8]) for y in (0, 8) for x in (0, 8))
	total += write('screens/currents.chr', currents)
	return total


def main():
	global STORE
	rooms = fit.rooms()
	over = [r.stage.file for r in rooms if r.tiles() > fit.TILES]
	solution = apart.moved(P.solution())
	colours = Colours(solution)
	STORE, records, sprite_sizes = write_sprites(rooms, colours)
	report = []
	plans = {}
	for r in rooms:
		plan, sizes = write_room(r, colours, solution, records)
		plans[r.stage.id] = plan
		pal = P.room_palettes(solution, r.stage.id)
		flash = P.flashing(r)
		report.append(dict(id=r.stage.id, name=r.stage.file, title=r.stage.title, before=r.everything, tiles=r.tiles(), zoned=r.zoned, ahead=r.ahead if r.zoned else 0,
			layer2=sorted(n[4:] for n in fit.ON_LAYER_2.get(r.stage.id, ())), stream={o[4:]: n for o, n in r.stream.items() if o in plan['slots']}, upload=r.upload()[0], upload_frames=r.upload()[1], budget=r.budget(), arriving=r.arriving(),
			palettes=len(set(pal) | ({7} if r.play else set())), clashes=solution[1][r.stage.id][0], other_half=sorted({n[4:] for k, b in zip(P.ROOM_PALETTES, solution[1][r.stage.id][1]) for n, _, _ in b if (n in P.glowing()) != (k >= 4)}),
			flash=[f[4:] for f in flash], blocks=len(L.convert(r.stage).blocks), background_palettes=len(L.background_palettes(r.stage)) + 1,
			picture_tiles=len(L.picture(r.stage).chr) // 32 if L.picture(r.stage) else 0, bytes=sizes))
	write('sprites/weapon_pairs.bin', weapons.table())
	screens = write_screens()
	write('report.json', json.dumps(dict(replaced_directions=cut.UNUSED, replaced_frames=cut.NEVER_DRAWN, leashes=fit.LEASH, rooms=report, sprites=sprite_sizes, screens=screens), indent='\t').encode())
	print('rooms over 512 sprite tiles:', over or 'none')
	print('rooms with palette clashes:', [r['name'] for r in report if r['clashes']] or 'none', '- most palettes', max(r['palettes'] for r in report))
	print('sprites', sprite_sizes, 'rooms', sum(sum(r['bytes'].values()) for r in report), 'bytes, screens', screens, 'bytes')
	import same
	write('sources.txt', same.sources().encode())			# same.py: is this art today's?
	import check
	return check.main(rooms, plans, colours, solution)


if __name__ == '__main__':
	sys.exit(main())
