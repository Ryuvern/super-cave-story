# Cave Story for the SNES, by Ryuvern, 2027. Licence: GPLv3, see LICENCES.md
"""The light of lamps, worked out on the PC: one picture per room that the screen adds to the level.

Fires, the screens of computers and the things of MORE shine. A lamp's light falls off with the distance and does not pass through walls. Every kind of
lamp of a room has a few of the 15 colours of the light layer for itself, so that it can flicker, or go out, by a change of colours alone.
"""
from dataclasses import dataclass, replace
from functools import lru_cache

import numpy as np

import original as O

COLOURS = 15
RINGS = 5					# of a lamp's light; its brightness falls in so many steps, whose edges are mixed point by point
SIZE = 512					# the layer's map: 64 x 64 tiles
SOLID_FADE = 7.0			# pixels of wall after which a third of the light is left
BAYER = np.array([[0, 8, 2, 10], [12, 4, 14, 6], [3, 11, 1, 9], [15, 7, 13, 5]])
FLICKER = 5			# ticks of a fire's step, the original's 50 per second
FADE = 3			# a light that comes and goes has so many steps from dark to its full light (src/colour/world.s)

# Further lights, one word each: without its word a light leaves no trace in the tables.
MORE = (
	'door',			# the white doorway of the Deserted House (34)
	'power',		# the big computer of the Power Room (25, 76), and the screen above it while its wave runs
	'field',		# a teleporter's field, while somebody is on the way
	'sun',			# a warm ring around the pale sun over the island (62, 64, 65, 70, 88, 93; profiles.py, SUN)
	'lava',			# a dim red shine on the dark air above the lava of Last Cave (63, 67; src/colour/lava.py)
	'computers',		# the computers of Arthur's house (1, 24) and of the cabin in the Waterway (73), on lit blocks (src/colour/lit.py)
)


@dataclass(frozen=True)
class Lamp:
	"""colour: added next to the lamp, 0..31 per channel. dx, dy: from the sprite's middle. flicker: brightness per step, in
	sixteenths; () = it stands still. goes: it can go out while the player is in the room. comes: it is dark until something happens, and
	comes and goes in FADE steps. idea: its word in MORE."""
	name: str
	colour: tuple
	radius: int
	dx: int = 0
	dy: int = 0
	flicker: tuple = ()
	goes: bool = False
	comes: bool = False
	idea: str = None
	wall: tuple = None		# the colour where the light lies on lit blocks (src/colour/lit.py)

	@property
	def levels(self):
		"""How bright it can be, from 0 = dark to this."""
		return FADE if self.comes else 1 if self.goes else 0


# The colours are those of the pictures themselves: the computer's screen blue, the fire orange.
LAMPS = {
	'SPR_COMPUTER': Lamp('screen', (1, 3, 8), 38, dx=6, dy=-4, wall=(1, 2, 5)),
	'SPR_FIREPLACE': Lamp('fire', (9, 5, 1), 68, dy=2, flicker=(16, 14, 15, 13, 16, 15, 12, 14, 16, 15, 13, 15, 14, 16, 13, 14), goes=True),
	'SPR_POWERCOMP': Lamp('power', (1, 3, 8), 40, idea='power'),
	'SPR_TELEPORTER': Lamp('field', (1, 3, 8), 48, comes=True, idea='field', wall=(1, 2, 5)),
}
# What no object of a room's list stands for: {stage: (lamp, x, y, floor)}. floor: row of blocks where the wall begins that takes its light; None = as with the
# others, every solid block does. The door's light lies on the house itself, whose blocks are solid, down to the ground that the door stands on.
WAVE = Lamp('wave', (1, 2, 4), 40, comes=True, idea='power')
PLACED = {
	25: (WAVE, 104, 90, None),
	34: (Lamp('door', (2, 3, 3), 38, idea='door'), 88, 195, 13),
	76: (WAVE, 184, 106, None),
}
ENDS = 76,		# here the level ends beside a lamp: no light on the nothing behind it
NAMES = [l.name for l in LAMPS.values()] + ['wave', 'door']


@dataclass
class Light:
	"""numbers: colour numbers 0-15 of the layer, [height, width] of the room in pixels. groups: (lamp, first colour, count of rings). rings: for each colour from 1 on
	the ring of every group that it stands for, 0 = none; where two lamps meet a point is in a ring of both."""
	numbers: np.ndarray
	groups: list
	rings: list


def fits(room):
	"""The layer's map holds 512 x 512 pixels. In a larger room every light would appear a second time."""
	return max(room.w, room.h) * 16 <= SIZE


def lamps_of(room):
	"""(lamp, x, y, floor) for every lamp of the room's list of objects, and that of PLACED."""
	names, first, table = O.object_names(), O.first_sprites(), O.sprites()
	out = []
	for t in O.things(room.stage):
		sprite = first.get(names.get(t.type))
		if sprite in LAMPS and t.x < room.w and t.y < room.h:
			s, lamp = table[sprite], LAMPS[sprite]
			x, y = t.x * 16 - s.spawn[0], t.y * 16 - s.spawn[1]
			out.append((lamp, x + s.w // 2 + lamp.dx, y + s.h // 2 + lamp.dy, None))
	if room.stage.id in PLACED:
		out.append(PLACED[room.stage.id])
	return [one for one in out if one[0].idea is None or one[0].idea in MORE]


def nothing(room):
	"""A mask of the points of blocks in one plain colour: there the level ends."""
	blocks = room.block_pixels[room.cells]
	return (blocks == blocks[:, :, :1, :1]).all((2, 3)).repeat(16, 0).repeat(16, 1)


def shine(room, x, y, radius, floor=None, samples=24):
	"""Light of one lamp over the whole room, 0..1."""
	h, w = room.h * 16, room.w * 16
	solid = room.solid if floor is None else np.arange(room.h)[:, None].repeat(room.w, 1) >= floor
	out = np.zeros((h, w))
	x0, x1, y0, y1 = max(0, x - radius), min(w, x + radius), max(0, y - radius), min(h, y + radius)
	py, px = np.mgrid[y0:y1, x0:x1]
	d = np.hypot(px + 0.5 - x, py + 0.5 - y)
	wall = np.zeros(d.shape)
	for k in range(samples):		# how much of the way to the lamp lies in walls
		t = (k + 0.5) / samples
		wall += solid[((py - y) * t + y).astype(int) // 16, ((px - x) * t + x).astype(int) // 16]
	fall = np.clip(1 - d / radius, 0, 1)
	out[y0:y1, x0:x1] = fall ** 1.5 * np.exp(-wall / samples * d / SOLID_FADE)
	return out


@lru_cache(None)
def light_of(room, only=None, few=()):
	"""The room's light layer, or None when it has no lamp. only: names of the lamps that shine on lit blocks instead. few: (name, rings, colour) of those that have less
	rings than others there."""
	lamps = lamps_of(room) if only is None else [(replace(lamp, colour=lamp.wall or lamp.colour), *at) for lamp, *at in lamps_of(room) if lamp.name in only]
	own = {name: (rings, colour) for name, rings, colour in few}
	lamps = [(replace(lamp, colour=own[lamp.name][1]) if lamp.name in own else lamp, *at) for lamp, *at in lamps]
	if not lamps:
		return None
	h, w = room.h * 16, room.w * 16
	kinds = sorted({one[0].name for one in lamps}, key=NAMES.index)
	bayer = np.tile(BAYER, (h // 4, w // 4)) / 16 - 15 / 32
	levels, groups, at = [], [], 1
	for kind in kinds:
		mine, count = [one for one in lamps if one[0].name == kind], own[kind][0] if kind in own else RINGS
		light = np.max([shine(room, x, y, lamp.radius, floor) for lamp, x, y, floor in mine], axis=0)
		if room.stage.id in ENDS:
			light = light * ~nothing(room)
		levels.append(np.clip(np.floor(light * (count + 0.4) + 0.5 + bayer * 0.9), 0, count).astype(int))
		groups.append((mine[0][0], at, count))
		at += count
	if len(kinds) == 1:
		return Light(levels[0].astype(np.uint8), groups, [(ring + 1,) for ring in range(groups[0][2])])
	return Light(*meeting(levels, groups))


def meeting(levels, groups):
	"""Two lamps whose lights meet. The colours: every ring of the first alone, every ring of the second alone, and with the rest the pairs that the most points need. The first lamp always
	has its own ring, for it shines while the second is dark; where a pair has no colour, the second one's ring is the nearest of those that there are."""
	if len(levels) > 2:
		raise SystemExit('more than two kinds of lamps in one room')
	(one, two), (first, second) = levels, [range(1, count + 1) for *_, count in groups]
	rings = [(ring, 0) for ring in first] + [(0, ring) for ring in second]
	pairs = {(a, b): int(((one == a) & (two == b)).sum()) for a in first for b in second}
	wrong = lambda there: sum(n * min((b - d) ** 2 for c, d in there if c == a) for (a, b), n in pairs.items())
	while len(rings) < COLOURS and wrong(rings):
		rings.append(min((pair for pair in pairs if pair not in rings), key=lambda pair: (wrong([*rings, pair]), pair)))
	numbers = np.zeros(one.shape, np.uint8)
	for a in (0, *first):
		for b in (0, *second):
			if a or b:
				near = min((ring for ring in rings if ring[0] == a and (a or ring[1] == b)), key=lambda ring: abs(ring[1] - b))
				numbers[(one == a) & (two == b)] = rings.index(near) + 1
	return numbers, groups, rings


def levels_of(light):
	"""The highest level of the room's light: 0 = it never changes. At most one kind of lamp comes and goes in a room; the others stand still beside it."""
	out = [lamp.levels for lamp, *_ in light.groups if lamp.levels]
	if len(out) > 1:
		raise SystemExit('two kinds of lamps that come and go in one room')
	return out[0] if out else 0


def steps_of(light):
	"""Steps of FLICKER ticks after which the room's light begins again; 1 = it stands still."""
	return max(len(lamp.flicker) or 1 for lamp, *_ in light.groups)


def colours_at(light, step, level=None):
	"""The 16 colours of the light layer in one of its steps. level: of the lamp that comes and goes, None = its full light."""
	out = [0] * 16
	for n, rings in enumerate(light.rings):
		colour = 0, 0, 0
		for (lamp, _, count), ring in zip(light.groups, rings):
			most = lamp.levels or 1
			bright = (lamp.flicker[step] if lamp.flicker else 16) * (level if lamp.levels and level is not None else most)
			colour = [max(was, (c * ring * bright * 2 + count * 16 * most) // (count * 32 * most)) for was, c in zip(colour, lamp.colour)]
		out[n + 1] = O.word(colour)
	return out
