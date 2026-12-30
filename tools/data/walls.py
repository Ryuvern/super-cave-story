# Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
"""The maps for the walls, WALL_MAP and NEAR_MAP, as make_maps (src/engine/map.s) would make them when a room begins."""
import numpy as np

RIM = 2				# empty tiles: columns between the rows, rows above and below
NEAR_FREE, NEAR_FLOOR, NEAR_WATER, NEAR_BLOCKS, NEAR_CURRENT, NEAR_MOST, MIXED = 0, 64, 128, 192, 224, 4, 0
BLOCKS = {3, 5, 0x41, 0x43}
WATER = {2, 0x60, 0x62}
CURRENTS = [*range(0x80, 0x84), *range(0xA0, 0xA4)]
SPECIAL = {4, 0x44, 0x61, 0x64} | set(range(0x50, 0x58)) | set(range(0x70, 0x78)) | set(range(0x80, 0x84)) | set(range(0xA0, 0xA4))


def wall_map(blocks, kinds):
	"""blocks: rows of block numbers, kinds: 256 attributes. Rows of attributes with the rim: the tile x, y is at y + 2, x + 2."""
	h, w = blocks.shape
	out = np.zeros((h + 2 * RIM, w + RIM), np.uint8)
	out[RIM:RIM + h, RIM:] = np.asarray(kinds, np.uint8)[blocks]
	return out


def near_map(walls):
	"""What is around the 2 x 2 tiles that begin at each tile. The last row looks at nothing: 0, but for its first tile, as in make_maps."""
	h, pitch = walls.shape
	a = walls.ravel().tolist() + [0, 0]
	bits = [0] * 256
	for k in BLOCKS:
		bits[k] = 1
	for k in WATER:
		bits[k] = 16
	for k in SPECIAL:
		bits[k] = 256
	near = [0] * walls.size
	for i in range(walls.size - pitch + 1):
		b = bits[a[i]] + 2 * bits[a[i + 1]] + 4 * bits[a[i + pitch]] + 8 * bits[a[i + pitch + 1]]
		near[i] = MIXED if b >= 256 or 16 <= b != 240 else NEAR_WATER + 1 if b == 240 else NEAR_FREE + 1 if b == 0 else NEAR_FLOOR + 1 if b == 12 else NEAR_BLOCKS + b
		if a[i] in CURRENTS and a[i] == a[i + 1] == a[i + pitch] == a[i + pitch + 1]:
			near[i] = NEAR_CURRENT + 4 * CURRENTS.index(a[i])
	rows, columns = range(h - 2 * RIM), range(pitch - RIM)
	for back in (False, True):
		step = 1 if back else -1
		for y in (reversed(rows) if back else rows):
			for x in (reversed(columns) if back else columns):
				i = (y + RIM) * pitch + x + RIM
				e = near[i]
				if e == MIXED or NEAR_BLOCKS <= e < NEAR_CURRENT:
					continue
				kind = (e & ~3) - 1 if e >= NEAR_CURRENT else e & 0xC0		# what comes before distance 1
				least = e - kind - 1 if back else NEAR_MOST - 1
				for j in [i + step] + ([] if kind == NEAR_FLOOR else [i + step * pitch + k for k in (-1, 0, 1)]):
					d = near[j] - kind
					least = min(least, d if 0 < d <= NEAR_MOST else 0)
				near[i] = kind + least + 1
	return np.array(near, np.uint8).reshape(h, pitch)
