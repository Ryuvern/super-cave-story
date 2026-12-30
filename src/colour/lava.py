# Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
"""The dim red shine on the dark air above the lava of Last Cave.

Both rooms are larger than the layer of light, and layer 2 has the pattern of the gradient there. So the shine is in the level: the empty blocks above the lava get single points of palette 5, behind
everything that moves. Each point has the colour that the dark has at its height, with the light's red added: the dark's colour hangs on the camera, so the one is taken that the row has when it
stands on line VIEW of the screen. No point lies on stone, and none in front of anything.

With Glow off these blocks have the empty block's picture again (colour.s, dots_words): the points could not take the lines' colours, so the picture would not be the one without them.
convert.py makes the list of them and tools/data/pack.py the blocks (lit.json), as for lit.py.
"""
from dataclasses import dataclass
from functools import lru_cache

import numpy as np

import lit as LIT
from parts import A, G, L, O, P

ROOMS = 63, 67			# Priso1, Priso2: the only lava behind which the dark is seen
LIGHT = (4, 0, 0)		# at the lava itself; with SOFT it comes to 3 at most
REACH = 28			# points
FAINTEST = .12			# blocks whose lightest point has less than this part of it stay empty
WAVES = 4			# rows of the lava's own block above its waves. They stay dark: lava is drawn in front of Quote, so points in its blocks would lie over his feet
SOFT = 4			# rows over which the shine fades out before them: else it ended in a straight line above a dark strip
VIEW = 150
AIR = 0				# number of the empty block


@dataclass
class Lava(LIT.Lit):
	"""shades: one palette of (red added, the dark's colour). room; first: place of the blocks' pictures in video memory."""
	room: object = None
	first: int = 0

	def colours(self, gradient=True):
		"""The 48 colours of palettes 5 to 7. Without the gradient the dark is the same everywhere."""
		out = [0]
		for red, dark in self.shades[0]:
			r, g, b = dark if gradient else LIT.channels(self.room.backdrop)
			out.append(O.word([min(31, r + red), g, b]))
		return out + [0] * (16 * LIT.COUNT - len(out))

	def words(self):
		"""[(number of a block, its entry in the map)], as tools/data/pack.py makes them."""
		cells = {n: self.first + picture for n, (_, picture, _) in self.numbers.items()}
		return [(n, cell // 8 * 32 + cell % 8 * 2 | LIT.FIRST << 10) for n, cell in cells.items()]


def dark_above(room, p, y):
	"""The gradient's colour just above row y of blocks, when that row stands on line VIEW of the screen."""
	cam = min(max(y * 16 - VIEW, 8), room.camera_limits()[1])
	lines = G.table_lines(p, room)
	line = min(max(y * 16 - 8 - cam + G.start_line(p, room, cam), 0), lines - 1)
	return tuple(int(c) for c in np.floor(G.exact(p, room.backdrop, lines)[line] + .5))


def shine(room):
	"""(steps of red for each point of the room, row of the lava that it belongs to)."""
	top = [(y, x) for y, x in np.argwhere(room.lava).tolist() if y and not room.lava[y - 1, x] and not room.solid[y - 1, x]]
	h, w = room.h * 16, room.w * 16
	far, row = np.full((h, w), 99.), np.zeros((h, w), int)
	for y, x in top:
		waves = y * 16 + WAVES
		ys, xs = slice(max(0, waves - REACH), waves), slice(max(0, x * 16 - REACH), min(w, x * 16 + 16 + REACH))
		yy, xx = np.mgrid[ys, xs]
		d = np.hypot(waves - yy, np.maximum(np.maximum(x * 16 - xx, xx - (x * 16 + 15)), 0))
		nearer = d < far[ys, xs]
		far[ys, xs], row[ys, xs] = np.where(nearer, d, far[ys, xs]), np.where(nearer, y, row[ys, xs])
	light = np.clip(1 - far / REACH, 0, 1) ** 1.6 * np.clip((row * 16 - np.arange(h)[:, None]) / (SOFT + 1), 0, 1)
	air = (room.numbers == AIR) & ~LIT.scripted(room)
	# Beside a block that has a picture of its own and is no stone the shine would end like cut off: it fades out in the last block before it
	aside = np.full((h, w), 99.)
	for y, x in np.argwhere(~air & ~room.solid & ~room.lava).tolist():
		row_of, columns = np.s_[y * 16:y * 16 + 16], np.arange(max(0, x * 16 - 16), min(w, x * 16 + 32))
		aside[row_of, columns] = np.minimum(aside[row_of, columns], np.maximum(np.maximum(x * 16 - columns, columns - (x * 16 + 15)), 0) - .5)
	light *= np.clip(aside / 16, 0, 1)
	air &= (light.reshape(room.h, 16, room.w, 16).max((1, 3)) >= FAINTEST)
	steps = np.floor(light * LIGHT[0] + np.tile(L.BAYER, (h // 4, w // 4)) / 16 + 1 / 32).astype(int)
	return np.where(air.repeat(16, 0).repeat(16, 1), steps, 0), row


@lru_cache(None)
def of(number):
	"""The lava's shine of a stage, or None."""
	if number not in ROOMS or 'lava' not in L.MORE:
		return None
	room, p = A.room(number), P.of_stage(number)
	if room.palettes[LIT.FIRST:LIT.FIRST + LIT.COUNT].any():
		raise SystemExit(f'{room.stage.file}: palettes {LIT.FIRST} to {LIT.FIRST + LIT.COUNT - 1} are not free')
	steps, row = shine(room)
	shades, blocks = [], {}
	for y, x in np.argwhere(steps.reshape(room.h, 16, room.w, 16).any((1, 3))).tolist():
		inside, picture = np.s_[y * 16:y * 16 + 16, x * 16:x * 16 + 16], np.zeros((16, 16), np.uint8)
		for i, j in np.argwhere(steps[inside]).tolist():
			shade = int(steps[inside][i, j]), dark_above(room, p, int(row[inside][i, j]))
			if shade not in shades:
				shades.append(shade)
			picture[i, j] = 1 + shades.index(shade)
		blocks.setdefault(picture.tobytes(), (picture, []))[1].append((x, y))
	free = LIT.free_numbers(room)
	if len(shades) > LIT.SHADES or len(room.entries) + len(blocks) > LIT.MOST_BLOCKS or len(blocks) > len(free):
		raise SystemExit(f'{room.stage.file}: {len(shades)} shades and {len(blocks)} blocks of light above the lava are too many')
	numbers = {new: (AIR, n, 0) for n, new in zip(range(len(blocks)), free)}
	places = {at: new for new, (_, own) in zip(numbers, blocks.values()) for at in own}
	xs = [x for x, _ in places]
	return Lava(None, numbers, places, [picture for picture, _ in blocks.values()], [shades], (min(xs), max(xs)), (0., 0), room, len(room.entries))


def main():
	for number in filter(of, ROOMS):
		lava = of(number)
		print(f'{number} {lava.room.stage.file}: {len(lava.places)} blocks, {len(lava.pictures)} pictures beside {len(lava.room.entries)} of the level; shades {lava.shades[0]}')


if __name__ == '__main__':
	main()
