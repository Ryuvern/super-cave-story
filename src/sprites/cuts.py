# Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
"""What cuts.s has to know: for each room the pictures that the game shows only in part (who teleports, who dissolves, a block that opens), and for each
of them where its rows of tiles lie in sprite memory and in the cartridge. pictures.py calls this and writes build/sprites/cut_tables.s.

	CUT_ROOMS	for each room the place of its list, 0 = none
	a list		CL_LENGTH bytes for each sprite (CL_* in cuts.s), 0 = the end: the first word of its table, how many bytes that has, its pictures, where its slot is
			($FFFF = as r_tile says, 0 = the places in the pictures are whole ones), its bit among the near sprites
	a picture	how many rows the original's picture has, how many strips, then for each strip of 8 rows CS_LENGTH bytes (CS_*): its first row, bytes (32 a
			tile), where its tiles lie in VRAM, where in the cartridge (3 bytes), 1 when it is shown upside down. For a picture that loses
			columns (COLUMNS) that last byte says more: 2 = shown mirrored, so the strip's next tile stands left of its first one; * 4 the
			first tile's place in the picture, in tiles; * 32 the picture's width in tiles
"""
import art

VRAM, TILE_WORDS = 0x4000, 16
ALL = None
# The sprites of the types that are cut, and the pictures that they show meanwhile
SPRITES = {
	3: ALL, 4: ALL,				# Quote as a figure, in and out of the teleporter: 111 112 150
	131: (0, 1),				# Misery appears: 67
	132: (7,), 195: (7,),			# Balrog vanishes: 12
	135: ALL,				# the Doctor: 139
	136: (9,), 137: ALL,			# Sue: 280; Toroko: 144
	144: ALL,				# Professor Booster: 113
	295: ALL,				# Pooh Black dissolves: 162
	362: ALL,				# Misery's block opens: 279
	368: ALL, 371: ALL,			# the Doctor as a boss: 263 267
	79: ALL,				# the large door's halves slide into its frame: 138
}
COLUMNS = {79}				# these lose columns, not rows
FROM_TILE = 0xFFFF
ROOMS = 128


class Cuts:
	def __init__(self, loader):
		self.loader, self.known, self.tables, self.out, self.lists, self.notes = loader, {}, {}, [], {}, []

	def picture(self, room, number, frame, parts, words):
		"""Label of one picture. words: for each part (its first tile in VRAM words, how its tiles are mirrored there against the art, how they are shown)"""
		strips = {}
		for p, (place, stored, shown) in zip(parts, words):
			tiles = art.tiles_of(p.word & ~art.FLIPS)
			turned, more = bool(shown & 0x8000), 0
			if number in COLUMNS:
				mirrored = bool(shown & 0x4000)
				assert p.x % 8 == 0 and frame.w % 8 == 0 and frame.w <= 56 and p.x < 64, (room, number, 'columns are counted in tiles')
				more = 2 * mirrored | (p.x // 8 + (mirrored and p.size == 16)) << 2 | frame.w // 8 << 5
			for row in range(p.size // 8):
				some = tiles[2 * row:2 * row + 2] if p.size == 16 else tiles
				assert not stored or p.size == 8, (room, number, 'a mirrored cell')
				key = place + 16 * TILE_WORDS * row
				strip = p.y + (p.size - 8 - 8 * row if turned else 8 * row), b''.join(art.flipped(t, stored) for t in some), turned | more
				if key in strips and strips[key] != strip:
					self.notes.append((room, number))		# two parts share a tile: the first one, a large one, counts
					continue
				strips.setdefault(key, strip)
		rows = [f'\t.byte {row & 0xFF}, {len(tiles)}\n\t.word {place}\n\t.faraddr {at}\n\t.byte {int(turned)}' for place, (row, tiles, turned) in strips.items() for at in [self.loader.tiles.put(tiles)]]
		text = f'\t.byte {frame.h}, {len(rows)}\n' + '\n'.join(rows)
		if text not in self.known:
			self.known[text] = f'cut_{len(self.known)}'
			self.out += [f'{self.known[text]}:', text]
		return self.known[text]

	def room(self, room, quick, slots, near_bits):
		"""quick, slots: as in pictures.room_pictures; near_bits: {sprite: its number among the near ones}"""
		for key, (kind, cells) in room.sprites.items():
			number = key % art.IN_SLOT
			if number not in SPRITES:
				continue
			sprite, base = art.in_room(key, cells), 0
			if kind == art.SLOT:
				base = VRAM + art.cell_tile(slots[quick[key]][2]) * TILE_WORDS if key in quick else FROM_TILE
			labels = []
			for f, ways in enumerate(sprite.frames):
				for d in range(2):
					way = ways[min(d, len(ways) - 1)]
					if SPRITES[number] is not ALL and f not in SPRITES[number] or not way.parts:
						labels.append('0')
						continue
					large_first = sorted(way.parts, key=lambda p: -p.size)
					if kind == art.SLOT:
						big = [p for p in way.parts if p.size == 16]
						where = art.in_slot(way.parts)[2]
						places = [(art.cell_tile(big.index(p)), 0) if p.size == 16 else where[p.word & ~art.FLIPS] for p in large_first]
						words = [(tile * TILE_WORDS, flip, p.word & art.FLIPS ^ flip) for (tile, flip), p in zip(places, large_first)]
					else:
						words = [(VRAM + (w & 0x1FF) * TILE_WORDS, 0, w & art.FLIPS) for p in large_first for w in [art.tile_word(cells, p)]]
						words = [(place, (w ^ p.word) & art.FLIPS, w) for (place, _, w), p in zip(words, large_first)]
					labels.append('.loword(%s)' % self.picture(room.number, number, way, large_first, words))
			bit = 1 << near_bits[key] if key in near_bits and kind == art.NEAR else 0
			numbers = '\t.word ' + ', '.join(labels)
			if numbers not in self.tables:		# a sprite looks the same in several rooms
				self.tables[numbers] = f'cuts_{room.number}_{key}'
				self.out += [f'{self.tables[numbers]}:{numbers}']
			table = self.tables[numbers]
			lines = self.lists.setdefault(room.number, [])
			lines.append((f't{room.number}_{key}', len(labels) * 2, table, base, bit))
			if key in quick:		# all copies share a slot: the object keeps the row of the doors
				lines.append((f'd{room.number}_{key}', len(labels) * 2, table, base, bit))

	def write(self):
		text = ['; The pictures that are cut row by row. Made by cuts.py.', '.p816', '.segment "SPRITECUTS"', '.export CUT_ROOMS : far']
		text += [f'.import {name} : far' for name in sorted({line.split()[1] for t in self.out for line in t.split('\n') if 'faraddr' in line})]
		text += [f'.import {first} : far' for lines in self.lists.values() for first, *_ in lines]
		text += ['CUT_ROOMS:\t.word ' + ', '.join(f'.loword(list_{n})' if n in self.lists else '0' for n in range(ROOMS))]
		for room, lines in self.lists.items():
			text += [f'list_{room}:'] + [f'\t.word .loword({first}), {size}, .loword({table}), ${base:04X}, ${bit & 0xFFFF:04X}, ${bit >> 16:04X}' for first, size, table, base, bit in lines] + ['\t.word 0']
		(art.OUT / 'cut_tables.s').write_text('\n'.join(text + self.out) + '\n')
		strips = sum(t.count('faraddr') for t in self.known)
		print(f'cut pictures: {len(self.lists)} rooms, {len(self.known)} pictures, {strips} strips, {sum(2 + 8 * t.count("faraddr") for t in self.known) + sum(2 * t.count(",") + 2 for t in self.out if t.startswith("cuts_"))} bytes; tiles used twice in one: {sorted(set(self.notes))}')
