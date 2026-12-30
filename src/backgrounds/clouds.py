# Cave Story for the SNES, by Ryuvern, 2027. Licence: GPLv3, see LICENCES.md
"""The clouds of the two last flights: Fall (stage 71) and e_Sky (78).

Both rooms are shown in the console's mode 0, which has four layers of four colours: layer 1 is the text's there, layers 2, 3 and 4 are the three larger sizes of clouds, the smallest are
sprites behind everybody. So no line of the picture has more sprites than the console shows. This file has the lists and what lies on the layers.

A "field" is a layer's picture as the original's colours, O.CLEAR where nothing is. All places of clouds on layers are multiples of 8 in the direction in which they do not move by themselves.
"""
import re
from pathlib import Path

import numpy as np

import original as O

ROOT = Path(__file__).resolve().parents[2]
FALL, E_SKY = 71, 78
# Size of cloud: its place in the picture, pixels in a step of the original up (Fall) and left (both)
CLOUDS = [((0, 0, 208, 64), 8, 2), ((32, 64, 144, 96), 4, 1), ((32, 96, 104, 128), 2, 0.5), ((104, 96, 144, 128), 1, 0.25)]
LEFT = 104, 56, 32, 20				# how far its left edge lies before its place: for the third size the original does not take the half
LAYERS = 3					# so many sizes are layers
COLOURS = [0x5B12, 0x67F8, 0x4A2D], [0x5B12, 0x67F8, 0x4A2D], [0x45CA, 0x4A2D]		# of each layer: numbers 1, 2 and 3 of its palette 0
FIRST_COLOUR = 33, 65, 97			# where they lie: in mode 0 each layer has 32 colours of its own
FRONT = 0, 1, 1					# the maps' bit for "in front": with it the layers 2, 3 and 4 lie behind each other in this order, all behind the people (sprites of priority 2)
RISE_FRONT = 1, 1, 1				# ... of those that rise: the largest have the last places in the original's list of objects (384 on), so they are drawn over Quote, who falls through them. Nobody else is behind a cloud

# Places in video memory, words. The text layer keeps its own (TEXT_CHR and TEXT_MAP in convert.py)
TILES = 0x7000					# of all three layers, 2 bits a point, at most 512
RISE_MAPS = 0x0000, 0x0800, 0x1000		# Fall, 32 x 64 entries each
FLY_MAPS = 0x1800, 0x2000, 0x3400		# ... 64 x 32
LEFT_MAPS = 0x0000, 0x1000, 0x2000		# e_Sky, 64 x 64, 64 x 64, 64 x 32

# ---------------------------------------------------------------- e_Sky: one play of the original, which the engine's spawner has as a list
CLOUD_LIST = ROOT / 'src/engine/objects/296_cloud_spawner.inc'
SPAWNER_X, FIRST_ROW = 416, 112			# the spawner's place, and the original's highest row of clouds
LEFT_WAIT = 408, 78, 0				# a layer waits until its first cloud comes: so many pixels of its way are left out of its map (backgrounds.s, frame_clouds_left)
STANDS = {int(room): (int(x) - 8, int(y) - 8) for room, x, y in re.findall(r'SCENE (\d+), (\d+), (\d+)', (ROOT / 'src/player/scenes.inc').read_text())}		# rooms where the camera stands: where our picture begins in the original's
FLIGHT_X, FLIGHT_Y = STANDS[E_SKY]

# ---------------------------------------------------------------- Fall
# The clouds that rise, as the original made them in the scene of the normal ending: (how far the layer has gone when the cloud's upper edge is at the top of the room, x of the cloud). It makes
# them for 720 steps, always, and the first 420 are dark (RISE_DARK: a few less): who is gone by then is left out. Should it ever take longer, the play begins again.
RISES = [[
	(568, 240), (944, 448), (1408, 368), (1664, 400), (2384, 352), (2464, 176), (3368, 272), (3416, 176), (3672, 416), (3888, 416), (4000, 448), (4224, 352), (4392, 272),
	(4648, 368), (4928, 288), (5824, 384), (6232, 416), (6304, 400),
], [
	(416, 336), (560, 368), (620, 304), (736, 224), (1032, 176), (1136, 464), (1524, 208), (1596, 176), (1624, 272), (2236, 208), (2324, 320), (2376, 240), (2460, 368),
	(2664, 464), (2804, 432), (2992, 352), (3144, 224), (3284, 320),
], [
	(372, 368), (422, 288), (466, 304), (506, 272), (570, 384), (682, 240), (780, 208), (814, 464), (830, 336), (918, 368), (938, 320), (960, 304), (1038, 288), (1070, 224),
	(1138, 256), (1220, 208), (1372, 304), (1470, 448), (1534, 320), (1632, 320), (1660, 384), (1754, 464),
]]
RISE_X, RISE_DARK = 175, 400			# where our picture begins when it gets light: the camera has come to its place by then
RISE_FIRST = 28					# the first row of the maps that is not on the screen when the room begins: the list begins with it
# The clouds that fly, as the original made them in the scene of the best ending: (step in which it is made, y in the room), those of the rows that our picture shows. That scene is
# over after 2,945 steps when nobody waits at a text; behind its end it begins again.
FLIES = [[
	(71, 304), (89, 288), (96, 320), (136, 336), (141, 288), (253, 320), (262, 336), (286, 336), (358, 288), (379, 304), (466, 352), (490, 336), (588, 304), (661, 304),
	(761, 304), (822, 336), (849, 384), (943, 304), (1091, 304), (1138, 368), (1185, 368), (1328, 336), (1485, 368), (1502, 304), (1563, 304), (1663, 368), (1669, 336),
	(1721, 384), (1747, 336), (1909, 288), (1926, 384), (1949, 304), (2129, 288), (2200, 384), (2313, 320), (2420, 352), (2422, 288), (2476, 304), (2490, 320), (2573, 288),
	(2680, 288), (2738, 352), (2834, 304), (2871, 352),
], [
	(121, 368), (140, 320), (263, 352), (395, 288), (412, 352), (506, 368), (543, 352), (577, 368), (581, 368), (669, 288), (684, 352), (750, 288), (777, 320), (1027, 336),
	(1076, 384), (1163, 320), (1179, 288), (1218, 336), (1231, 288), (1516, 368), (1542, 368), (1573, 304), (1585, 320), (1618, 288), (1635, 384), (1678, 352), (1737, 368),
	(1779, 336), (1941, 320), (2111, 336), (2140, 368), (2229, 368), (2381, 320), (2546, 304), (2580, 304), (2615, 384), (2649, 352), (2751, 304), (2805, 304), (2875, 288),
], [
	(43, 352), (48, 304), (205, 384), (216, 368), (603, 320), (737, 304), (785, 320), (871, 368), (1019, 336), (1024, 336), (1036, 320), (1168, 288), (1255, 288),
	(1286, 368), (1374, 384), (1499, 320), (1616, 368), (1644, 288), (1653, 304), (1683, 368), (1860, 368), (2046, 320), (2059, 368), (2074, 336), (2103, 304), (2288, 352),
	(2300, 368), (2494, 288), (2544, 336), (2731, 304), (2780, 304), (2811, 336), (2823, 288),
]]
FLY_SPAWNER, FLY_X, FLY_Y = 608, 175, 288	# the second spawner's column; where our picture begins then; the highest place of a cloud
FLY_STEPS = 2945
FLY_ROWS, FLY_ROW = 14, 4			# rows of a map that have clouds, 112 lines: nobody sees more; and the first one (backgrounds.s, FLY_ROW)
FLY_AHEAD = 0, 213, 213				# so many pixels the way of a size begins ahead: its next screen is due when none of another size is, 43 steps apart at least (backgrounds.s, the same)


def art():
	sheet = O.image('Stage/PrtFall.pbm')
	return [sheet[t:b, l:r] for (l, t, r, b), _, _ in CLOUDS]


def put(field, picture, x, y):
	"""Later ones lie in front, as in the original."""
	h, w = picture.shape
	x0, y0, x1, y1 = max(x, 0), max(y, 0), min(x + w, field.shape[1]), min(y + h, field.shape[0])
	if x0 < x1 and y0 < y1:
		part, here = picture[y0 - y:y1 - y, x0 - x:x1 - x], field[y0:y1, x0:x1]
		here[part != O.CLEAR] = part[part != O.CLEAR]


def flight():
	"""[(step in which it is made, size, y)] of the engine's list for e_Sky."""
	lines = CLOUD_LIST.read_text().split('@flight:\n')[1].split(';')[0]
	numbers = [int(n) for n in re.findall(r'\d+', lines)]
	assert numbers.pop() == 0 and len(numbers) % 3 == 0, CLOUD_LIST
	steps = np.cumsum(numbers[::3]).tolist()
	return [(step, size, FIRST_ROW + 16 * row) for step, size, row in zip(steps, numbers[1::3], numbers[2::3])]


def left_field(size, picture):
	"""e_Sky: 256 lines, three screens of 256 pixels, the first one empty; for the third size two."""
	field = np.full((256, 768 if size < 2 else 512), O.CLEAR, np.uint16)
	for step, one, y in flight():
		x = SPAWNER_X - LEFT[size] - FLIGHT_X + int(CLOUDS[size][2] * (step + 1)) - LEFT_WAIT[size]		# it moves from the second step on
		if one != size or x >= field.shape[1]:
			continue				# never on the screen before the flight ends
		assert x >= 256, f'size {size}: LEFT_WAIT is too much'
		put(field[:224], picture, x, y - FLIGHT_Y)	# nobody sees the last 32 lines
	return field


def rise_field(size, picture):
	"""Fall: 256 pixels wide, line 0 = the room's top when no step is done; all rows, and (those rows at which no cloud goes on from the row above, the first row with a cloud)."""
	h, w = picture.shape
	places = [(round(way / 8) * 8, round((x - LEFT[size] - RISE_X) / 8) * 8) for way, x in RISES[size] if way + h > RISE_DARK * CLOUDS[size][1]]
	field = np.full((max(y for y, _ in places) + h, 256), O.CLEAR, np.uint16)
	for y, x in places:
		put(field, picture, x, y)
	cut = {row for y, _ in places for row in range(y // 8 + 1, (y + h) // 8)}
	return field, ({row for row in range(len(field) // 8)} - cut, min(y for y, _ in places) // 8)


def fly_field(size, picture):
	"""Fall: 112 lines and as many screens of 256 pixels as the scene shows. The first one is empty."""
	speed, w = CLOUDS[size][2], picture.shape[1]
	places = [(round((FLY_SPAWNER - LEFT[size] - FLY_X + speed * (step + 1) + FLY_AHEAD[size]) / 8) * 8, y - FLY_Y) for step, y in FLIES[size]]
	places = [(x, y) for x, y in places if x - speed * FLY_STEPS - FLY_AHEAD[size] < 256]
	field = np.full((FLY_ROWS * 8, -(-max(x + w for x, _ in places) // 256) * 256), O.CLEAR, np.uint16)
	assert min(x for x, _ in places) >= 256 and field.shape[1] >= 1024, f'size {size}'
	for x, y in places:
		put(field, picture, x, y)
	return field


def empty(screen):
	return bool((screen == O.CLEAR).all())


def fly_order(field):
	"""(numbers of the screens in the order in which they come from the third on, that at which the play begins again)"""
	screens = [field[:, x:x + 256] for x in range(0, field.shape[1], 256)]
	return range(2, len(screens)), next(n for n, one in enumerate(screens) if not empty(one))
