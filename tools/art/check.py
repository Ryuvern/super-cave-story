# Cave Story for the SNES, by Ryuvern, 2027. Licence: GPLv3, see LICENCES.md
#
# Draws every picture back from the files under build/room/art, the way the console does it (tiles, map entries, sprite parts,
# palettes), and compares it with the original image at 5 bits per channel. Every difference is counted and listed.
import json
import os
import struct
from collections import defaultdict

import numpy as np

import cut
import fit
import level as L
import palettes as P
import rooms as R
import screens as C
from common import CLEAR, OUT, sprite_table

BIG_CELL, SECOND_GROUP, NUMBER = 0x2000, 0x1000, 0x0FFF


def read(name):
	return open(os.path.join(OUT, name), 'rb').read()


def words(b):
	return np.frombuffer(b, '<u2').astype(int)


# All tiles of a file as [tile, y, x] colour indices.
def tiles(b, bits=4):
	a = np.frombuffer(b, np.uint8).reshape(-1, bits // 2, 8, 2)
	out = np.zeros((len(a), 8, 8), np.uint8)
	for pair in range(bits // 2):
		for k in (0, 1):
			out |= np.unpackbits(a[:, pair, :, k, None], axis=2) << (pair * 2 + k)
	return out


def turn(t, flip):
	return cut.flipped(t, flip)


# Colours of a tile: index 0 is transparent.
def coloured(t, palette):
	out = np.asarray(palette, np.uint16)[t]
	out[t == 0] = CLEAR
	return out


# A map of 8x8 tiles as colours. per = entries of one palette.
def draw_map(m, chars, palette, per=16):
	out = np.full((m.shape[0] * 8, m.shape[1] * 8), CLEAR, np.uint16)
	for y in range(m.shape[0]):
		for x in range(m.shape[1]):
			e = int(m[y, x])
			p = (e >> 10 & 7) * per
			out[y * 8:y * 8 + 8, x * 8:x * 8 + 8] = coloured(turn(chars[e & 0x3FF], e >> 14), palette[p:p + per])
	return out


class Report:
	def __init__(self):
		self.checked, self.wrong = defaultdict(int), []

	def same(self, group, name, a, b):
		self.checked[group] += 1
		if a.shape != b.shape or (a != b).any():
			self.wrong.append((group, name, 'shape' if a.shape != b.shape else int((a != b).sum())))


# ---------------------------------------------------------------- sprites

class Sprites:
	def __init__(self):
		self.big, self.small = tiles(read('sprites/cells16.chr')).reshape(-1, 4, 8, 8), tiles(read('sprites/cells8.chr'))
		self.frames, self.pointers = read('sprites/frames.bin'), struct.unpack('<%dI' % (len(read('sprites/pointers.bin')) // 4), read('sprites/pointers.bin'))
		self.colours = read('sprites/colours.bin')
		self.index = {}
		b = read('sprites/sprites.idx')
		for i in range(0, len(b), struct.calcsize('<HHHBBBB')):
			number, first, colours, n, d, home, weapon = struct.unpack_from('<HHHBBBB', b, i)
			self.index[(number, weapon)] = first, colours, n, d, home

	# {(group, index): (colour, colour of the flash)}
	def entries(self, at):
		n, = struct.unpack_from('<H', self.colours, at)
		return {(i >> 8, i & 255): (c, t) for i, c, t in (struct.unpack_from('<3H', self.colours, at + 2 + k * 6) for k in range(n))}

	# (second palette, width, height, [(x, y, size, picture's word without its flip, flip)])
	def frame(self, pointer):
		big, small, w, h = struct.unpack_from('<4B', self.frames, pointer)
		tint, big = big >> 7, big & 127
		parts = []
		for k in range(big + small):
			x, y, word = struct.unpack_from('<hhH', self.frames, pointer + 4 + k * 6)
			parts.append((x, y, 16 if word & BIG_CELL else 8, word & 0x3FFF, word >> 14))
		return tint, w, h, parts

	def cell(self, size, word):
		number = word & NUMBER
		if size == 8:
			return self.small[number]
		q = self.big[number]
		return np.vstack([np.hstack([q[0], q[1]]), np.hstack([q[2], q[3]])])


# Draw a list of (x, y, array of colours) into a frame with 32 pixels around it; the first part is in front.
def draw_parts(parts, w, h):
	out = np.full((h + 64, w + 64), CLEAR, np.uint16)
	for x, y, a in reversed(parts):
		spot = out[y + 32:y + 32 + a.shape[0], x + 32:x + 32 + a.shape[1]]
		spot[a != CLEAR] = a[a != CLEAR]
	return out


def framed(a):
	out = np.full((a.shape[0] + 64, a.shape[1] + 64), CLEAR, np.uint16)
	out[32:-32, 32:-32] = a
	return out


def expected(s, f, d, merged=False):
	f = cut.NEVER_DRAWN.get(s.name, {}).get(f, f)
	a = cut.original(s.name, f, 1 - d if cut.UNUSED.get(s.name) == d else d).copy()
	for old, new in cut.MERGED.get(s.name, {}).items() if merged else ():		# listed once by check_sprites, not again for every room
		a[a == old] = new
	return framed(a)


def check_sprites(report, sprites):
	table = {s.id: s for s in sprite_table()}
	for (number, weapon), (first, colours, n, dirs, _) in sprites.index.items():
		s = table[number]
		entries = sprites.entries(colours)
		for k in range(n * dirs):
			tint, w, h, parts = sprites.frame(sprites.pointers[first + k])
			palettes = [[entries.get((g, i), (0, 0))[tint] for i in range(16)] for g in (0, 1)]
			a = draw_parts([(x, y, turn(coloured(sprites.cell(size, c), palettes[c // SECOND_GROUP & 1]), flip)) for x, y, size, c, flip in parts], w, h)
			report.same('sprite frames', '%s %d %d' % (s.name, k // dirs, k % dirs), a, expected(s, k // dirs, k % dirs))


# ---------------------------------------------------------------- rooms

# The whole level layer of a room as colours, and where its pixels are in front of the sprites.
def draw_level(folder, map_blocks=None):
	chars = tiles(read(folder + 'bg1.chr'))
	entries, palette = words(read(folder + 'entry.bin')), words(read(folder + 'bg.pal'))
	b = read(folder + 'map.bin')
	w, h = struct.unpack_from('<HH', b)
	m = np.frombuffer(b, np.uint8, offset=4).reshape(h, w) if map_blocks is None else map_blocks
	blocks = np.zeros((len(entries), 16, 16), np.uint16)
	for i, e in enumerate(entries):
		n = e & 0x3FF
		q = np.vstack([np.hstack([chars[n], chars[n + 1]]), np.hstack([chars[n + 16], chars[n + 17]])])
		p = (e >> 10 & 7) * 16
		blocks[i] = coloured(turn(q, e >> 14), palette[p:p + 16])
	return blocks[m].transpose(0, 2, 1, 3).reshape(m.shape[0] * 16, m.shape[1] * 16), m, blocks, entries


# The original's level with the picture drawn behind it, locked to the level, in some columns.
def with_picture(stage, a, first, last):
	back = R.image(stage.background + '.pbm', False)
	out = a.copy()
	ys, xs = (np.arange(a.shape[0]) - 8) % back.shape[0], (np.arange(a.shape[1]) - 8) % back.shape[1]		# it begins in the middle of block 0
	full = back[np.ix_(ys, xs)]
	part = np.zeros(a.shape, bool)
	part[:, first * 16:last * 16] = True
	out[(a == CLEAR) & part] = full[(a == CLEAR) & part]
	return out


def check_level(report, stage, folder):
	a, m, blocks, entries = draw_level(folder)
	if stage.file != '0':
		want = R.level(stage)
		if stage.id == 87:
			want = with_picture(stage, want, 0, 40)
		report.same('levels', stage.file, a, want)
		pictures, front = R.stage_blocks(stage)
		kinds = L.S.attributes(stage.tileset)
		remap = read(folder + 'remap.bin')
		for n in L.used_blocks(stage):
			if stage.id not in L.COMPOSED:
				report.same('blocks that have a picture', '%s %d' % (stage.file, n), np.array([remap[n] != 255]), np.array([True]))
			if remap[n] != 255:
				report.same('blocks', '%s %d' % (stage.file, n), blocks[remap[n]], pictures[n])
				report.same('blocks in front', '%s %d' % (stage.file, n), np.array([entries[remap[n]] >> 13 & 1]), np.array([int(front[n] or kinds[n] in R.CURRENTS)]))		# moving water: level.py
	if os.path.exists(os.path.join(OUT, folder + 'picture_blocks.bin')):
		m = m.copy()
		b = read(folder + 'picture_blocks.bin')
		for i in range(0, len(b), 3):
			m[b[i + 1], b[i]] = b[i + 2]
		want = R.level(stage, True) if stage.id in R.IN_LEVEL else with_picture(stage, R.level(stage), *L.COMPOSED[stage.id])
		report.same('levels', stage.file + ' with what is drawn into it', draw_level(folder, m)[0], want)


# Layer 2 at every scroll position from 0 to the picture's width, against the picture repeated.
def check_picture(report, stage, folder):
	p = L.picture(stage)
	if not p:
		return
	chars, palette = tiles(read(folder + 'bg2.chr')), words(read(folder + 'bg.pal'))
	original = R.image(stage.background + '.pbm', False)
	h, w = original.shape
	drawn = []
	for name in ('bg2.map', 'bg2_far.map')[:len(p.maps)]:
		m = words(read(folder + name)).reshape(-1, 32, 32)
		drawn.append(np.hstack([draw_map(part, chars, palette) for part in m]))
	for o in range(w):
		far = o >= 256 and len(drawn) == 2
		xs = (np.arange(256) + o - (256 if far else 0)) % drawn[0].shape[1]
		report.same('picture positions', '%s %d' % (stage.file, o), drawn[far][:min(h, 256), xs], original[:, (np.arange(256) + o) % w])


def check_room_sprites(report, room, plan, sprites, folder):
	vram = np.zeros((512, 8, 8), np.uint8)
	loaded = tiles(read(folder + 'obj.chr')) if len(read(folder + 'obj.chr')) else np.zeros((0, 8, 8), np.uint8)
	vram[:len(loaded)] = loaded
	start = words(read(folder + 'obj.pal'))
	table = {s.id: s for s in sprite_table()}
	b = read(folder + 'sprites.bin')
	count, at = struct.unpack_from('<H', b)[0], 2
	have = {}
	for _ in range(count):
		number, kind, pal, n = struct.unpack_from('<HBBH', b, at)
		at += 6
		place = dict(struct.unpack_from('<HH', b, at + k * 4) for k in range(n))
		at += n * 4
		have[table[number].name] = kind, number, place
	slot_cells = {}
	b = read(folder + 'slots.bin')
	n, used = struct.unpack_from('<HH', b)
	for k in range(n):
		o, c, size = struct.unpack_from('<HBB', b, 4 + k * 4)
		slot_cells[o] = c, size
	flashes = dict(struct.iter_unpack('<HH', read(folder + 'flashes.bin')))
	names = fit.object_names()
	most = 0

	# every group of things that can be there together: do they fit, and do their palettes agree?
	for w in room.windows():
		for gone in room.moments():
			resident, objects = room.need(w, gone)
			cells = used
			memory = None
			present = room.beside_boss(gone).union(resident, *(room.by_object[o] for o in objects + room.need(w, gone, False)[1]))
			near = {frozenset(cut.cells_of(s)) for s in present if s in have and have[s][0] == 1 and s in resident}
			cells += sum(cut.tile_count(c) // 4 for c in near)
			cells += sum(room.stream[o] // 4 for o in objects)
			most = max(most, cells)
			written = {}
			for s in sorted(present):
				if s not in have:
					if P.sprite_colours(s):
						report.wrong.append(('sprite is not written', room.stage.file, s))
					continue
				entries = sprites.entries(sprites.index[(have[s][1], 0)][1])
				for key, word in have[s][2].items():
					q, group = sprites.cell(16 if key & BIG_CELL else 8, key), key // SECOND_GROUP & 1
					for i in np.unique(q[q > 0]).tolist():
						spot = (word >> 9 & 7), i
						if written.setdefault(spot, entries[(group, i)][0]) != entries[(group, i)][0]:
							report.wrong.append(('palettes', '%s %s' % (room.stage.file, s), spot))
			report.checked['groups on screen'] += 1
	if most > 128:
		report.wrong.append(('sprite memory', room.stage.file, most))

	# every frame of every sprite, from video memory where it is loaded with the room, from its cells where it is sent later
	for name, (kind, number, place) in have.items():
		s = table[number]
		first, colours, nf, nd, _ = sprites.index[(number, 0)]
		entries = sprites.entries(colours)
		for k in range(nf * nd):
			tint, w, h, parts = sprites.frame(sprites.pointers[first + k])
			out = []
			for x, y, size, c, flip in parts:
				word = place[c]
				palette = start.copy()
				if tint and number in flashes:		# those colours are always there
					word = word & ~0x0E00 | flashes[number] << 9
				for (group, i), pair in entries.items() if not (tint and number in flashes) else ():
					if group == c // SECOND_GROUP & 1:
						palette[(word >> 9 & 7) * 16 + i] = pair[tint]
				if kind == 0:
					t = word & 0x1FF
					q = vram[t] if size == 8 else np.vstack([np.hstack([vram[t], vram[t + 1]]), np.hstack([vram[t + 16], vram[t + 17]])])
					flip ^= word >> 14
				else:
					q = sprites.cell(size, c)
				p = (word >> 9 & 7) * 16
				out.append((x, y, turn(coloured(q, palette[p:p + 16]), flip)))
			want = expected(s, k // nd, k % nd, True)
			for (sprite, colour), neighbour in P.INSTEAD.items():
				if tint and number in flashes and sprite == name:
					want = np.where(want == colour, neighbour, want)
			report.same('sprite frames in rooms', '%s %s %d' % (room.stage.file, name, k), draw_parts(out, w, h), want)
	return most


# Monster X drawn from the original's rectangles (left, top, right, bottom on its sheet) at the original's places, both as
# they stand in its boss 3; screens.py has them from NXEngine's table.
def machine(parts, left, top, w, h):
	from common import image
	sheet, out = image(next(s.sheet for s in sprite_table() if s.name == 'SPR_X_BODY')), np.full((h, w), CLEAR, np.uint16)
	for (l, t, r, b), x, y in parts:
		a, spot = sheet[t:b, l:r], out[y - top:y - top + b - t, x - left:x - left + r - l]
		spot[a != CLEAR] = a[a != CLEAR]
	return out


def machine_asleep():
	middle_x, middle_y, upper_x, lower_x, upper_y, lower_y = 2048, 200, 1984, 2112, 144, 256
	body = lambda rect, tread_x, tread_y, front: (rect, (middle_x + tread_x) // 2 - front, (middle_y + tread_y) // 2 - 16)
	return machine([body((72, 160, 144, 192), lower_x, lower_y, 42), body((0, 160, 72, 192), upper_x, lower_y, 30), body((72, 128, 144, 160), lower_x, upper_y, 42),
		body((0, 128, 72, 160), upper_x, upper_y, 30), ((0, 64, 72, 96), lower_x - 36, lower_y - 24), ((0, 64, 72, 96), upper_x - 36, lower_y - 24), ((0, 0, 72, 32), lower_x - 36, upper_y - 8),
		((0, 0, 72, 32), upper_x - 36, upper_y - 8), ((216, 144, 320, 192), middle_x - 52, middle_y - 24), ((264, 96, 312, 144), middle_x, middle_y - 24), ((216, 96, 264, 144), middle_x - 48, middle_y - 24)],
		middle_x - 100, middle_y - 64, 200, 128)


def check_doors(report, folder):
	chars, pal, b = tiles(read(folder + 'doors.chr')), words(read(folder + 'boss.pal'))[:16], read(folder + 'doors.map')
	for at in range(0, len(b), 482):
		k, hurt = b[at], b[at + 1]
		numbers, attributes = words(b[at + 2:at + 482]).reshape(6, 20, 2).transpose(2, 0, 1)
		a = np.vstack([np.hstack([coloured(turn(chars[numbers[y, x]], attributes[y, x] >> 14), pal) for x in range(20)]) for y in range(6)])
		want = machine([((216, 48 * hurt, 320, 48 * hurt + 48), -52, 0), ((264, 96, 312, 144), k, 0), ((216, 96, 264, 144), -48 - k, 0)], -80, 0, 160, 48)
		report.same('doors of Monster X', 'opening %d %d' % (k, hurt), a, want)


def check_boss(report, stage, folder):
	if stage.id not in fit.ON_LAYER_2:
		return
	if stage.id == C.MACHINE:
		check_doors(report, folder)
	chars, pal = tiles(read(folder + 'boss.chr')), words(read(folder + 'boss.pal'))
	n = len(C.layer_boss(stage.id).palettes) * 16
	table = {s.id: s for s in sprite_table()}
	b, at = read(folder + 'boss.map'), 0
	while at < len(b):
		number, f, d, w, h = struct.unpack_from('<H4B', b, at)
		tint, h = h >> 7, h & 127
		m = words(b[at + 6:at + 6 + w * h * 2]).reshape(h, w)
		at += 6 + w * h * 2
		palette = np.concatenate([np.zeros(C.boss_palette(stage.id) * 16, int), pal[n:] if tint else pal[:n], np.zeros(64, int)])
		level = np.append(words(read(folder + 'entry.bin')) >> 10 & 7, 4)		# 4: also the water that a script lets in
		report.same('palettes of layer 2 beside those of the level', '%s %d %d' % (stage.file, number, f), np.setdiff1d(np.intersect1d(m >> 10 & 7, level), 0), np.zeros(0, int))
		a = draw_map(m, chars, palette)
		s = table[number]
		want = np.full(a.shape, CLEAR, np.uint16)
		if s.name == 'SPR_X_INTERNALS':
			want = machine_asleep()
		else:
			o = cut.original(s.name, f, 1 - d if cut.UNUSED.get(s.name) == d else d)
			want[:o.shape[0], :o.shape[1]] = o
		report.same('bosses on layer 2', '%s %s %d' % (stage.file, s.name, f), a, want)


# ---------------------------------------------------------------- screens

def check_screens(report):
	for name, cards in (('faces', C.faces()), ('items', C.items()), ('icons', C.icons()), ('places', C.places()), ('casts', C.casts())):
		chars, pal = tiles(read('screens/%s.chr' % name)), words(read('screens/%s.pal' % name)).reshape(-1, 16)
		originals = {'faces': lambda n: R.image('Face.pbm')[n // 6 * 48:n // 6 * 48 + 48, n % 6 * 48:n % 6 * 48 + 48],
			'items': lambda n: R.image('ItemImage.pbm')[n // 8 * 16:n // 8 * 16 + 16, n % 8 * 32:n % 8 * 32 + 32],
			'icons': lambda n: R.image('ArmsImage.pbm')[:, n * 16:n * 16 + 16],
			'places': lambda n: R.image('StageImage.pbm')[:16, n * 32:n * 32 + 32], 'casts': lambda n: cut.original('SPR_CASTS', n, 0)}
		at = 0
		for n, c in enumerate(cards):
			want = originals[name](n)
			h, w = want.shape
			rows, cols = (h + 15) // 16, (w + 15) // 16
			a = np.full((rows * 16, cols * 16), CLEAR, np.uint16)
			for y in range(rows):
				for x in range(cols):
					for i in range(4):
						a[y * 16 + (i >> 1) * 8:, x * 16 + (i & 1) * 8:][:8, :8] = coloured(chars[at], pal[n if len(pal) > 1 else 0])
						at += 1
			report.same(name, c.name, a[:h, :w], want)
	for name in C.SETS:
		chars, pal = tiles(read('screens/%s.chr' % name), 2), words(read('screens/%s.pal' % name))
		b, at = read('screens/%s.map' % name), 0
		table = {s.id: s for s in sprite_table()}
		offset = {n: (x, y) for n, x, y in C.SETS[name]}
		while at < len(b):
			number, f, d, w, h = struct.unpack_from('<H4B', b, at)
			m = words(b[at + 6:at + 6 + w * h * 2]).reshape(h, w)
			at += 6 + w * h * 2
			s = table[number]
			o = cut.original(s.name, f, d)
			want = np.full((h * 8, w * 8), CLEAR, np.uint16)
			x, y = offset[s.name[4:]]
			want[y:y + o.shape[0], x:x + o.shape[1]] = o
			report.same('layer 3 pictures', '%s %s %d' % (name, s.name, f), draw_map(m, chars, pal, 4), want)
	for name in C.ENDING:
		path = 'screens/ending/' + name.split('/')[-1].lower().replace('spr_', '').replace(' ', '_')
		b = read(path + '.map')
		w, h = struct.unpack_from('<HH', b)
		want = C.ending_original(name)
		a = draw_map(words(b[4:]).reshape(h, w), tiles(read(path + '.chr')), words(read(path + '.pal')))
		report.same('ending', name, a[:want.shape[0], :want.shape[1]], want)
	chars = tiles(read('screens/currents.chr'))
	pal = np.array(L.palette_of(L.shared_index()))
	for n in range(32):
		q = [coloured(chars[n * 4 + i], pal) for i in range(4)]
		report.same('moving water', str(n), np.vstack([np.hstack(q[:2]), np.hstack(q[2:])]), R.current(0xA0 + n // 8, n % 8))


def main(rooms, plans, colours=None, solution=None):
	report = Report()
	sprites = Sprites()
	check_sprites(report, sprites)
	most = {}
	for room in rooms:
		folder = 'rooms/%02d_%s/' % (room.stage.id, room.stage.file)
		check_level(report, room.stage, folder)
		check_picture(report, room.stage, folder)
		check_boss(report, room.stage, folder)
		most[room.stage.file] = check_room_sprites(report, room, plans[room.stage.id], sprites, folder)
	check_screens(report)
	print('checked against the originals:', dict(report.checked))
	report.wrong = list(dict.fromkeys(report.wrong))
	print('different:', len(report.wrong))
	for w in report.wrong[:40]:
		print('  ', *w)
	print('fullest sprite memory:', sorted(((n, r) for r, n in most.items()), reverse=True)[:8], 'of 128 cells')
	with open(os.path.join(OUT, 'check.json'), 'w') as f:
		json.dump(dict(checked=report.checked, wrong=[list(map(str, w)) for w in report.wrong], cells=most), f, indent='\t')
	return 0 if all(w[0] in ('faces', 'layer 3 pictures') or 'WHIMSICAL_STAR' in w[1] for w in report.wrong) else 1		# known: pictures of more than 15 colours, tiles of layer 3 with more than three (screens.py), and the Whimsical Star's light (cut.py, MERGED)
