#!/usr/bin/env python3
# Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
"""The colours of all rooms for the game: convert.py FOLDER [--rooms 53,...]

Out of the converters of tools/colour and src/backgrounds (parts.py) it writes
  back_data.s, *.bin	what src/backgrounds/convert.py writes, with every picture in the colour numbers of the gradients and of the moon's glow
  colour_data.s		segment COLOURDATA: a scene for each room, its looks, the tables of its water, all in one bank with colour_scenes
  colour_banks.s	segments LIGHT0, LIGHT1, ...: tables of lines, light layers and palettes of the fires in banks of 32 KB from $8000 on
  lit.json		for tools/data/pack.py: copies of blocks in the light of a fire (lit.py)
  wall_NN.npz		the room's picture for layer 3, behind a boss who has layer 2 (src/bosses/wall.py), for src/bosses/make_looks.py
  made			what all this was made from. When nothing of that has changed since, the program ends at once
--rooms: the scenes of these rooms only, all others get the first one's.
Everything comes from the original game, so FOLDER lies below build/, which Git leaves out."""
import argparse
import fcntl
import hashlib
import os
import re
import shutil
import sys
from collections import Counter
from multiprocessing import Pool
from pathlib import Path

import numpy as np

import lava as LAVA
import lit as LIT
import parts
from parts import A, B, C, G, L, O, P, Q, T
import behind as BEHIND			# src/bosses: parts has made its folder known
import wall as WALL

ROOMS = 95
SMALL_BANK = 0x8000			# bytes of a bank that shows ROM from $8000 on
LINES_AT = 0xE000			# colour.inc
CLOUDS = B.CLOUDS_UP, B.CLOUDS_LEFT
OBJ, TEXT, LEVEL, PICTURE, BACKDROP = C.OBJ, C.TEXT, C.LEVEL, C.PICTURE, C.BACKDROP
WORLD_NOTHING, WORLD_DARK, WORLD_WATER = 0, 2, 4
WORLD_OF = dict(fire=6, field=8, wave=10)		# the lamps that come and go
# The light layer: tiles where a picture's would be, a map of its own in place of a sky's tiles
LIGHT_CHR, LIGHT_MAP = 0x2000, 0x7000
LIT_TIES = 'NONE', 'SCREEN', 'HALF', 'FULL'
WORKS = {**C.WORKS, 'LIT': LIT_TIES, 'LIT_WATER': LIT_TIES}
ON_SUB, SUBTRACT, CH_LINES, CH_WINDOW = C.ON_SUB, C.SUBTRACT, C.CH_LINES, C.CH_WINDOW


# ---------------------------------------------------------------- the pictures, for the backgrounds' converter

class Sky(B.Repainted):
	"""A sky whose first rows stand once more in the lower half of its map, without the glow. Nobody else looks there: the lower half is for the clouds, and those begin further down."""
	plain = None

	def map(self, wide):
		out = np.frombuffer(super().map(wide), '<u2').reshape(4, 32, 32).copy()		# four screens: two above, two below
		rows, w = self.plain.shape
		whole = self.plain[:, np.arange(64) % w]
		out[2, :rows], out[3, :rows] = whole[:, :32], whole[:, 32:]
		return out.tobytes()


def tile_art(painted):
	"""(tiles, grid, grid of the rows without the glow) of a picture in colour numbers of the whole palette memory. Tiles with one palette each."""
	numbers = painted.numbers
	sky = numbers.shape == (240, 320)
	tiles = C.Tiles(numbers=[*range(256), *range(576, 1024)] if sky else [*range(384)])		# a sky counts from $7000 on: from 576 on it is at $1400 to $1BFF
	grid = tiles.painted(numbers)
	plain = None if painted.plain is None else tiles.painted(painted.plain)
	out = []
	for n, tile in zip(tiles.numbers, tiles.list):
		if not out or n != out[-1][1] + len(out[-1][0]) // 32:
			out.append((bytearray(), n))
		out[-1][0].extend(C.planar(tile, 4))
	return [(bytes(data), n) for data, n in out], grid, plain


def repainted(number):
	"""What the backgrounds' converter gets for a room: None = nothing changes."""
	room, p = A.room(number), P.of_stage(number)
	if p.lamps or p.darkness:
		return B.Repainted(kind=B.NONE)				# layer 2 is the light's
	painted = Q.of(room, p)
	if number in parts.CLOUD_ROOMS or painted.numbers is None or not (p.gradient or p.moon or p.water):
		return None
	tiles, grid, plain = tile_art(painted)
	if room.picture is None:
		assert len(tiles) == 1 and len(tiles[0][0]) == 32 and grid.shape == (1, 1), room.stage.file
	out = (B.Repainted if plain is None else Sky)(tiles, grid, [(C.words(row), n * 16) for n, row in painted.fixed.items()])
	if plain is not None:
		out.plain = plain
	return out


# ---------------------------------------------------------------- the scenes

class Banks:
	"""Data in banks of 32 KB; equal pieces once. A place is a name and an offset: the linker knows the rest."""

	def __init__(self):
		self.banks, self.at, self.kinds = [], {}, Counter()

	def add(self, kind, data):
		data = bytes(data)
		if data not in self.at:
			bank = next((n for n, b in enumerate(self.banks) if len(b) + len(data) <= SMALL_BANK), len(self.banks))
			if bank == len(self.banks):
				self.banks.append(bytearray())
			self.at[data] = f'light_{bank}', len(self.banks[bank])
			self.banks[bank] += data
			self.kinds[kind] += len(data)
		return self.at[data]


def far(place):
	"""Address and bank as two words' operands."""
	name, offset = place
	return f'.loword({name} + {offset})', f'^{name}'


def light_layer(room, p):
	"""[(data, place)] of a room's light or darkness, and BG2SC."""
	uploads, bg2sc = C.layer_2(room, p)
	assert bg2sc >> 2 << 10 == LIGHT_MAP and min(at for _, at in uploads) == LIGHT_CHR, room.stage.file
	return uploads, bg2sc


def tie_of(room, p, painted):
	if p.surface:
		return 'SURFACE'
	if room.bands:
		return 'SKY'
	if p.tie == G.SCREEN:
		return 'SCREEN'
	if painted.kind == 'chequered' and room.picture is None:
		return 'PLAIN'
	return 'HALF' if room.picture is None or room.scroll == O.SCROLL_HALF else 'FULL' if room.scroll == O.SCROLL_FULL else 'SCREEN'


def world_of(p, light):
	return WORLD_WATER if p.surface else WORLD_DARK if p.darkness else next((WORLD_OF[lamp.name] for lamp, *_ in light.groups if lamp.levels), WORLD_NOTHING) if light else WORLD_NOTHING


def fire(banks, kind, light, size, colours):
	"""LOOK_LIGHT and LOOK_ROUND of a light that changes: its palettes of `size` bytes, colours(step, level)."""
	at, bank = far(banks.add(kind, C.light_palettes(light, colours)))
	return [f'\t.word {at}', f'\t.byte {bank}, {size}', f'\t.word {L.steps_of(light) * size}']


def looks(number, room, p, painted, record, banks, labels, light, bg2sc, tie, lit):
	"""Addresses of the looks for the eight states of the switches, with the registers of the room's record. States that look the same share one."""
	name = f'stage_{number:02d}'
	mode, bg1sc, own_bg2sc, nba = record['screen']
	if light or p.darkness:
		own_bg2sc, nba = bg2sc, LIGHT_CHR >> 12 << 4 | nba & 15
	clouds = record['kind'] in CLOUDS
	free = bool(light or p.darkness)			# layer 2 is ours, and never seen by itself
	shown = LEVEL | TEXT | OBJ | (0 if free else PICTURE)
	water_rows = C.water_table(room, labels, name) if p.water else None
	out = []
	for on in range(P.ALL_ON + 1):
		water, gradient, glow = on & P.WATER_ON, bool(on & P.GRADIENTS_ON and p.gradient), on & P.GLOW_ON
		layers, channels, zero, effect, more = shown, 0, room.backdrop if gradient else parts.PLAIN.get(number, room.backdrop), 'NONE', []
		fixed = C.channels_of(zero)			# a soft flash has everything on the sub screen, and this is behind it then
		ts = tmw = select = math = 0
		palette = painted.colours(gradient, bool(glow)) if painted.colours else None
		if gradient:
			channels |= CH_LINES
		if p.darkness and glow:
			ts, select, math, fixed, palette = PICTURE, ON_SUB, SUBTRACT | LEVEL | BACKDROP, (0, 0, 0), T.shadow(p)
		elif p.lamps and glow:			# added to the level and to what lies behind it, never to sprites
			ts, select, math, fixed = PICTURE, ON_SUB, LEVEL | BACKDROP, (0, 0, 0)
			if L.levels_of(light):
				effect, more = 'LIGHT', fire(banks, 'palettes of the fires', light, C.LIGHT_PALETTE, lambda *now: L.colours_at(light, *now))
			else:			# a screen's light stands still: these colours are all
				palette = L.colours_at(light, 0)
		elif p.surface and water:			# in the window everything comes from the sub screen, and colour 0, the water's light, is added to it
			channels |= CH_LINES | CH_WINDOW
			ts = tmw = LEVEL | PICTURE | OBJ
			select, math, fixed, zero, effect = ON_SUB, BACKDROP, C.channels_of(room.backdrop), 0, 'SURFACE'
		elif p.wall and water:			# a colour added to the whole picture
			math, fixed = PICTURE, p.wall
		elif water_rows and water:			# as with the surface, for picture and sprites
			channels |= CH_WINDOW
			ts, tmw, select, math, fixed, zero, effect = LEVEL | PICTURE | OBJ, PICTURE | OBJ, ON_SUB, BACKDROP, (0, 0, 0), O.word(p.water), 'WATER'
			more = [f'\t.addr {water_rows}']
		if lit and glow and not L.levels_of(lit.light):		# it stands still: these colours are all
			palette = [*palette[:-16 * LIT.COUNT], *lit.colours(0, None)]
		elif lit and glow:
			before, (first, last) = palette[:-16 * LIT.COUNT], lit.columns		# the colours in front of theirs, which every palette of the fire has too
			effect, more = 'LIT_WATER' if effect == 'WATER' else 'LIT', [*fire(banks, 'palettes of lit blocks', lit.light, painted.bytes, lambda *now: [*before, *lit.colours(*now)]),
				f'\t.word {first * 16 - 255 & 0xFFFF}, {(last - first + 1) * 16 + 255}', *more]
		tsw = 0
		if number in B.UNDER_ROOMS:		# the room is layer 2, a boss is under it, and the windows cut its decoration where he shows (src/bosses/body.s, cut_table), on both screens
			if ts or tmw or select or math or channels & CH_WINDOW:
				raise SystemExit(f'{name}: a boss under the room has the windows and layer 2, and an effect of this room wants them, too')
			tmw = tsw = PICTURE
		hangs = tie if channels & CH_LINES else 'NONE'
		if hangs == 'SKY' and not glow and painted.plain is not None:
			effect = 'PLAIN'
		if hangs != 'SKY' and hangs not in WORKS[effect] or hangs == 'SKY' and effect not in ('NONE', 'PLAIN'):
			raise SystemExit(f'{name}: colour.s has no routine for {effect} with {hangs}')
		place = labels.add(f'{name}_colours_{on}', [C.word_line(palette)]) if palette is not None else '0'
		moves = 'NONE' if not free or not ts else 'DARK' if p.darkness else 'FULL'
		registers = [layers, channels, mode, nba, bg1sc, own_bg2sc, ts, tmw, tsw, select, math, 0x20 | fixed[0], 0x40 | fixed[1], 0x80 | fixed[2]]
		assert not clouds or not ts
		out.append(labels.add(f'{name}_look_{on}', ['\t.byte ' + ', '.join(f'${b:02X}' for b in registers), f'\t.word ${zero:04X}', f'\t.addr {place}',
			f'\t.byte COLOUR_BANK, {painted.bytes}', f'\t.word MOVE_{moves}, TIE_{hangs} + EFFECT_{effect}', *more]))
	return out


def dots_of(number, name, labels):
	"""Address of the list of the blocks above the lava: how many, then for each its number * 2 and its entry in the map. Or 0."""
	lava = LAVA.of(number)
	if not lava:
		return 0
	at = labels.add(f'{name}_dots', [f'\t.word {len(lava.numbers)}', *(f'\t.word {n * 2}, ${word:04X}' for n, word in lava.words())])
	return f'.loword({at})'


def scene(number, record, lines, wall, banks, labels):
	"""The scene of a room. Returns its label."""
	room, p = A.room(number), P.of_stage(number)
	painted, light, lit = Q.of(room, p), L.light_of(room) if p.lamps else None, LIT.of(number)
	name = f'stage_{number:02d}'
	data, turns, shift = lines
	if wall:			# behind the gradient's table stand those of the wall on layer 3 for the usual case; the others are read from ROM (src/ui/behind.s, behind_light)
		wall['at'] = np.array(LINES_AT + len(data))
		data += wall['table_0_0'].tobytes() + wall['table_0_1'].tobytes()
		for what in [one for one in wall if one.startswith('table_') and not one.startswith('table_0')]:
			wall[what.replace('table', 'place')] = np.array('%s + %d' % banks.add('the walls behind bosses', wall[what].tobytes()))
	if len(data) > C.LINES_BYTES:
		raise SystemExit(f'{name}: {len(data)} bytes in the table of lines')
	if turns > G.MOST_TURNS:
		raise SystemExit(f'{name}: {turns} colours take turns; the vertical blank has time for {G.MOST_TURNS} (COLOUR_COST)')
	uploads, bg2sc = light_layer(room, p) if light or p.darkness else ([], 0)
	tie = tie_of(room, p, painted)
	states = looks(number, room, p, painted, record, banks, labels, light, bg2sc, tie, lit)
	# The star takes windows and colour math, a soft flash colour 0 as well. What needs none of them goes on meanwhile
	calm = P.GRADIENTS_ON | (P.GLOW_ON if p.moon or lit else 0)
	calm_soft = calm if painted.kind != 'line' else 0
	# With a boss on layer 2 the picture is gone, and what the water's look has in colour 0, the tint, would be seen instead of the original's
	calm_boss = P.ALL_ON ^ (P.WATER_ON if p.water and room.picture is not None else 0)
	jobs = [f'\t.word {len(uploads)}']
	for part, at in uploads:
		place, bank = far(banks.add('light layers', part))
		jobs += [f'\t.word {place}', f'\t.byte {bank}, UP_VRAM', f'\t.word ${at:04X}, {len(part)}']
	place, bank = far(banks.add('tables of lines', data)) if data else ('0', '0')
	label = labels.add(name, ['\t.addr ' + ', '.join(states), f'\t.word {calm}, {calm_soft}, {turns * 4}, {shift * 4}', f'\t.word {place}, {bank}',
		f'\t.word {len(data)}, {painted.first}', '\t.addr ' + labels.add(f'{name}_jobs', jobs),
		f'\t.word {world_of(p, lit.light if lit else light)}, {calm_boss}, {dots_of(number, name, labels)}'])
	return label


# ---------------------------------------------------------------- all of it

RECORD = re.compile(r'^back_(\d\d):\t\.word (\d+) \* 2\n\t\.byte \$(\w\w), \$(\w\w), \$(\w\w), \$(\w\w)\n', re.M)


def records_of(folder):
	"""{room: kind and the four registers of its record} out of back_data.s."""
	out = {int(m[1]): dict(kind=int(m[2]), screen=[int(m[k], 16) for k in range(3, 7)]) for m in RECORD.finditer((folder / 'back_data.s').read_text())}
	if sorted(out) != list(range(ROOMS)):
		raise SystemExit(f'{folder}/back_data.s: not the records of {ROOMS} rooms')
	return out


def one_room(number):
	"""What takes the time: the picture's colour numbers and the table of lines."""
	room, p = A.room(number), P.of_stage(number)
	return repainted(number), parts.table_of(p, room), wall_of(number, room, p)


def wall_of(number, room, p):
	"""The room's picture for layer 3, behind a boss who has layer 2; the gradient's own table has as many lines"""
	if number not in BEHIND.BACKDROPS:
		return None
	zero, lines = BEHIND.BACKDROPS[number], G.table_lines(p, room) + G.spare_lines(p, room)
	return WALL.of_room(number, BEHIND.picture(room.folder), zero, lambda c: G.exact(p, O.word(c), G.table_lines(p, room)), lines, p.tie == G.SCREEN)


def source_files():
	"""Every file that the output depends on. One that is missing here would leave old data in the cartridge."""
	yield from sorted(parts.HERE.glob('*.py'))
	yield from sorted((parts.ROOT / 'tools/colour').glob('*.py'))
	yield parts.ROOT / 'src/colour/colour.inc'		# SWAP
	yield parts.ROOT / 'src/backgrounds/convert.py'
	yield B.K.CLOUD_LIST
	yield parts.ROOT / 'src/backgrounds/clouds.py'
	yield parts.ROOT / 'src/player/scenes.inc'
	yield from (parts.ROOT / 'src/bosses' / name for name in ('looks.txt', 'under_rooms.py', 'behind.py', 'wall.py'))		# B.UNDER_ROOMS, A.BACKDROPS
	yield from sorted((parts.ROOT / 'tools/art').glob('*.py'))
	for name in ('bg1.chr', 'bg.pal', 'bg2.chr', 'bg2.map', 'bg2_far.map', 'entry.bin', 'map.bin', 'remap.bin'):
		yield from sorted((A.ART / 'rooms').glob(f'*/{name}'))


def made_from(rooms):
	"""What `made` says: one number for all source files and the rooms asked for."""
	out = hashlib.sha256(repr(rooms).encode())
	for path in source_files():
		data = path.read_bytes()
		out.update(f'{path.name} {len(data)} '.encode() + data)
	return out.hexdigest() + '\n'


def write(out, rooms, workers):
	"""All files into the folder `out`, which is new. The backgrounds' converter writes its own first, with the pictures of `repainted`; then come the scenes."""
	numbers = range(ROOMS)
	with Pool(workers) as pool:
		found = dict(zip(numbers, pool.map(one_room, numbers, chunksize=1)))
	log = open(out / 'fit.log', 'w')
	keep, sys.stdout = sys.stdout, log
	try:
		B.write(out, lambda stage: found[stage.id][0])
	finally:
		sys.stdout = keep
		log.close()
	data = (out / 'back_data.s').read_text()
	(out / 'back_data.s').write_text(data.replace('.export back_records\n', '.export back_records, jobs_53\t; the sky behind the title is stage 53\'s\n', 1))
	records, banks, labels = records_of(out), Banks(), C.Labels()
	scenes = {}
	for n in rooms:
		scenes[n] = scene(n, records[n], *found[n][1:], banks, labels)
		if found[n][2]:
			np.savez(out / f'wall_{n:02d}.npz', **found[n][2])
	lines = ['; Made by src/colour/convert.py from the original game. Not for Git.', '.include "platform.inc"', '.include "colour.inc"',
		*(f'.import light_{n} : far' for n in range(len(banks.banks))),
		'.segment "COLOURDATA"', 'COLOUR_BANK = ^colour_scenes', 'colour_scenes:', *(f'\t.addr {scenes.get(n, scenes[rooms[0]])}' for n in numbers), *labels.text,
		'\t.assert ^* = COLOUR_BANK, error, "the tables of the effects do not fit one bank"']
	(out / 'colour_data.s').write_text('\n'.join(lines) + '\n')
	text = ['; Made by src/colour/convert.py from the original game. Not for Git.', '.p816']
	for n, bank in enumerate(banks.banks):
		(out / f'light_{n}.bin').write_bytes(bank)
		text += [f'.segment "LIGHT{n}"', f'.export light_{n} : far', f'light_{n}:\t.incbin "light_{n}.bin"']
	(out / 'colour_banks.s').write_text('\n'.join(text) + '\n')
	LIT.write(out / 'lit.json')
	return dict(banks.kinds)


def main():
	p = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
	p.add_argument('out', type=Path)
	p.add_argument('--rooms', type=lambda s: [int(n) for n in s.split(',')], default=list(range(ROOMS)))
	o = p.parse_args()
	o.out.parent.mkdir(parents=True, exist_ok=True)
	with open(o.out.parent / f'.{o.out.name}.lock', 'w') as lock:		# builds side by side share the folder
		fcntl.flock(lock, fcntl.LOCK_EX)
		made, stamp = made_from(o.rooms), o.out / 'made'
		if stamp.exists() and stamp.read_text() == made:
			return
		new = o.out.parent / f'.{o.out.name}.new'
		if new.exists():
			shutil.rmtree(new)
		new.mkdir()
		sizes = write(new, o.rooms, int(os.environ.get('JOBS', 5)))
		(new / 'made').write_text(made)
		if o.out.exists():
			shutil.rmtree(o.out)
		new.rename(o.out)
	print(f'{o.out}: {sizes}')


if __name__ == '__main__':
	main()
