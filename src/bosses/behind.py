# Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
"""The room's picture for layer 3, behind a boss who has layer 2: its tiles, 2 bits a point, and its map; wall.py finds the colours."""
import numpy as np

from wall import LEAD, PLACES

UP_VRAM, UP_CGRAM = 0x80, 0x00
TEXT_MAP, HIS_CHR = 0x2C00, 0x7000
ROW, ROWS = 45, 8			# backgrounds.inc: WATER_ROW, BEHIND_ROWS
# Colour 0 of the rooms with his layer: one of the picture's own, so that layer 3 has it beside its six others. Its darkest one: the gradient's light can't change colour 0 from line to line (a flash
# has it), and a dark shade gets the least of that. tools/colour/art.py gives it to the room
BACKDROPS = {39: (0, 0, 3), 82: (3, 0, 0)}


def picture(folder):
	"""Colours (red, green, blue of 31), 64 x 64 points."""
	chars = np.frombuffer((folder / "bg2.chr").read_bytes(), np.uint8).reshape(-1, 32)
	words = np.frombuffer((folder / "bg2.map").read_bytes(), "<u2")[:1024].reshape(32, 32)
	palette = np.frombuffer((folder / "bg.pal").read_bytes(), "<u2").reshape(8, 16)
	bits = np.unpackbits(chars.reshape(-1, 32, 1), axis=2)
	tiles = bits[:, 0:16:2] + 2 * bits[:, 1:16:2] + 4 * bits[:, 16:32:2] + 8 * bits[:, 17:32:2]
	out = np.zeros((64, 64), int)
	for y in range(8):
		for x in range(8):
			w = int(words[y, x])
			t = tiles[w & 0x3FF]
			t = t[::-1] if w & 0x8000 else t
			t = t[:, ::-1] if w & 0x4000 else t
			out[y * 8:y * 8 + 8, x * 8:x * 8 + 8] = palette[w >> 10 & 7][t]
	return np.stack([out & 31, out >> 5 & 31, out >> 10 & 31], -1)


def words_of(wall):
	"""wall: what wall.py's `of_room` has made. (the tiles of the picture, row by row, as entries of a map: their numbers in a list, and the bits for tiles that are turned; the same for one palette
	alone, whose tiles are others; that list)"""
	data, at = [], {}
	return grid_of(wall["index"], data, at), grid_of(wall["index_alone"], data, at), data


def grid_of(index, data, at):
	grid = np.zeros((ROWS, ROWS), int)
	for y in range(ROWS):
		for x in range(ROWS):
			tile = index[y * 8:y * 8 + 8, x * 8:x * 8 + 8]
			raw = lambda t: np.stack([np.packbits(t & 1, axis=1), np.packbits(t >> 1, axis=1)], -1).astype(np.uint8).tobytes()
			turned = next((bits for bits, t in ((0, tile), (0x4000, tile[:, ::-1]), (0x8000, tile[::-1]), (0xC000, tile[::-1, ::-1])) if raw(t) in at), None)
			if turned is None:
				at[raw(tile)], turned = len(data), 0
				data.append(raw(tile))
			grid[y, x] = at[raw({0: tile, 0x4000: tile[:, ::-1], 0x8000: tile[::-1], 0xC000: tile[::-1, ::-1]}[turned])] | turned
	return grid


def his_tiles(back, room):
	"""How many of the boss's own tiles (4 bits a point) the picture takes: the last ones of those at $7000, which layer 3 reaches with its numbers 512 to 1023. No screen of the interface writes there."""
	return -(-len(words_of(wall_of(back, room))[2]) // 2)


def wall_of(back, room):
	"""back: the folder that src/colour/convert.py has made"""
	return np.load(back / f"wall_{room:02d}.npz")


def jobs(back, room):
	"""([(bytes, kind, dest)] for the tiles and the map; the lines of the record for behind.s: see ui.inc, BEHIND_...). The tables of its colours are in work RAM and in the colours' banks (convert.py)"""
	wall = wall_of(back, room)
	grid, grid_alone, data = words_of(wall)
	first = 256 - his_tiles(back, room)		# of layer 2's numbers
	maps = []
	for places in PLACES:
		palettes = np.where(wall["palettes"] == 0, places[0], places[0] if places[1] is None else places[1])
		maps.append(((grid if places[1] else grid_alone) + 512 + 2 * first | palettes << 10).astype("<u2"))
	size = len(wall["table_0_0"])
	places = [str(wall[f"place_{mode}_{off}"]) for mode in range(1, len(PLACES)) for off in (0, 1)]
	where = [f"{int(wall['at']) + size * off}, $7E" for off in (0, 1)] + [f".loword({place}), ^({place})" for place in places]
	record = [f".import {name} : far" for name in sorted({place.split()[0] for place in places})] + [f"shades_{room}:", f"\t.word ${0 if wall['still'] else 0xFFFF:04X}, " + ", ".join(where)]
	record += ["\t.word " + ", ".join(f"${entry:04X}" for entry in row) for m in maps for row in m]
	print(f"behind {room}: {len(data)} tiles of layer 3")
	return [(b"".join(data), UP_VRAM, HIS_CHR + 16 * first), (np.tile(maps[0], (1, 32 // ROWS)).tobytes(), UP_VRAM, TEXT_MAP + 32 * ROW)], record
