# Cave Story for the SNES, by Ryuvern, 2027. Licence: GPLv3, see LICENCES.md
"""Colour profiles: what each of the 95 stages gets. The arithmetic is in gradient.py, the light in lights.py.

Restrained on purpose: a gradient changes only what lies behind the level; the level, sprites and text keep their colours.
The colours come from the original's own pictures: a light of the hue that the room's stone, plants, water or lamps have.
"""
from dataclasses import dataclass, replace
from functools import lru_cache

import art as A
import lights as L
import original as O
from gradient import PICTURE, SCREEN, SURFACE, Stop

# ---------------------------------------------------------------- how strong water and moonlight are: all of it is here
# Colours are 0..31 per channel, red, green, blue.
WATER = 0.4					# of the light that `below` is given: so much is added below the water level in Core and Drain
TINT = (0, 1, 1)				# added to every block of water. (0, 0, 2) turns violet over blue rock
# Added to the wall of the Waterway, where the whole room is water. With less, (0, 0, 1), the wall
# stays green and does not look like water
WATERWAY = (0, 0, 2)
# The glow around the moon: colour next to it, and how far it reaches, in pixels from the moon's middle. It ends before line 88,
# where the clouds begin to move.
# Then the power with which it falls off, and rows over which it fades out before the clouds: the moon stands high enough above them.
MOONLIGHT, MOON_REACH = (3, 3, 3), 40
MOON = MOONLIGHT, MOON_REACH, 2, 0
# The same around the pale sun over the island ('sun' in lights.py, MORE)
SUN = ((3, 2, 1), 40, 1.7, 12) if 'sun' in L.MORE else None

# The switches: bits of colour_on (colour.inc)
WATER_ON, GRADIENTS_ON, GLOW_ON = 1, 2, 4
ALL_ON = 7


@dataclass(frozen=True)
class Profile:
	name: str
	tie: str = PICTURE			# what the gradient is tied to
	middle: int = 128			# height of the middle stop, 1/256 of the whole
	top: Stop = Stop()
	mid: Stop = Stop()
	bottom: Stop = Stop()
	count: int = 15				# how many of the picture's colours take part, the most used first
	water: tuple = None			# colour added inside water blocks, 0..31 per channel
	surface: bool = False		# water level: the stops are the colour added below the surface; they belong to the switch for water
	wall: tuple = None			# colour added to the whole picture, because the room is full of water
	darkness: tuple = None		# colour taken away outside the light
	lamps: bool = True			# light of the room's fire or screen, where layer 2 is free
	moon: tuple = None			# a glow around the moon or the sun: its colour, how far it reaches, how it falls off, and the rows of its fade before the clouds
	why: str = ''

	@property
	def gradient(self):
		return not self.surface and (self.top, self.mid, self.bottom) != (Stop(), Stop(), Stop())

	@property
	def lines(self):
		"""Is there a table of lines?"""
		return self.gradient or self.surface

	@property
	def switches(self):
		"""The switches that change something here."""
		return (WATER_ON if self.water or self.surface or self.wall else 0) | (GRADIENTS_ON if self.gradient else 0) | \
			(GLOW_ON if self.lamps or self.darkness or self.moon else 0)


def lift(*add):
	"""Colour added, in eighths of one of the 32 steps."""
	return Stop(add=add)


def scale(*mul):
	"""Factor in 64ths."""
	return Stop(mul=mul)


def below(*add):
	"""Colour added below a water level."""
	return Stop(add=tuple(c * WATER for c in add))


LIST = [
	Profile('still', why='As the original. A fire or a screen shines.'),
	Profile('cave', PICTURE, 128, lift(6, 14, 44), lift(0, 2, 12), lift(0, 0, -16), water=TINT,
		why='The blue of the rock as a cold light from above, black at the bottom: the cave gets a depth.'),
	Profile('hut', SCREEN, 128, lift(4, 8, 28), lift(0, 0, 6), lift(0, 0, -16), water=TINT,
		why='The same, weaker, for one-screen rooms in the rock.'),
	Profile('village', PICTURE, 112, scale(94, 92, 88), scale(60, 62, 64), scale(26, 30, 42), water=TINT,
		why='Blue rock wall: light under the roof of the cavern, deep blue at the ground.'),
	Profile('pool', SCREEN, 128, scale(80, 86, 86), scale(60, 62, 64), scale(36, 46, 60), water=TINT,
		why='As the village, and the still water gets a blue of its own, over everything that is in it.'),
	Profile('river', PICTURE, 128, scale(60, 72, 64), scale(50, 60, 64), scale(34, 44, 64), wall=WATERWAY,
		why='The whole room is water: the green wall turns blue with depth.'),
	Profile('core', SURFACE, 96, below(0, 6, 24), below(0, 7, 30), below(0, 0, 22), surface=True, lamps=False,
		why='The water level rises and falls: everything below it is tinted, most just under the surface.'),
	Profile('well', SURFACE, 96, below(0, 3, 12), below(0, 4, 16), below(0, 0, 10), surface=True, lamps=False,
		why='The same at half strength: the place is called dark, and below the floor there is only rock.'),
	Profile('moon', SCREEN, 150, lift(0, 0, 8), lift(6, 16, 56), lift(8, 20, 64), count=1, moon=MOON,
		why='Night sky: black above, the blue of the clouds at the horizon.'),
	Profile('fog', SCREEN, 128, lift(-46, -38, -10), lift(0, 0, 0), lift(16, 6, -4), count=1, moon=SUN,
		why='Evening sky above the island: violet above, warmer at the horizon.'),
	Profile('sky', SCREEN, 128, lift(-18, -36, -48), lift(0, 0, 0), lift(26, 44, 40),
		why='A plain blue sky: deep above, light at the horizon.'),
	Profile('grave', PICTURE, 128, lift(4, 8, 24), lift(0, 0, 0), lift(0, 0, -12), darkness=(7, 7, 4),
		why='The level gets darker away from Quote. Sprites stay bright, so no enemy is hidden.'),
	Profile('green', PICTURE, 112, scale(92, 88, 76), scale(62, 62, 62), scale(34, 40, 56), water=TINT,
		why='Green rock wall: lighter above, darker and colder below.'),
	Profile('ruin', PICTURE, 112, scale(66, 66, 76), scale(56, 54, 60), scale(44, 30, 34), water=TINT,
		why='The same corridor after the fire: greyer above, a dull red below.'),
	Profile('sand', PICTURE, 128, scale(100, 84, 64), scale(72, 62, 56), scale(54, 38, 36),
		why='The green wall in a hot, dry place: the light has the yellow of the sand.'),
	Profile('grass', PICTURE, 112, scale(80, 96, 84), scale(56, 64, 64), scale(28, 34, 46), water=TINT,
		why='Blue wall behind the plants: as the village, with their green in the light.'),
	Profile('artery', SCREEN, 128, scale(38, 46, 60), scale(64, 66, 68), scale(34, 44, 58),
		why='A pipe full of water: darker at both walls, lightest in the middle where the boat is.'),
	Profile('maze', PICTURE, 128, lift(8, 4, 18), lift(2, 0, 4), lift(-2, 0, -20), water=TINT,
		why='High shafts: a weak light at the top, black at the bottom.'),
	Profile('machine', PICTURE, 128, scale(80, 80, 76), scale(62, 62, 62), scale(36, 42, 48), water=TINT,
		why='A wall full of detail (pipes, blocks): only a slight fall of light, or the pattern gets restless.'),
	Profile('furnace', PICTURE, 128, scale(38, 40, 54), scale(60, 60, 64), scale(88, 78, 64), water=TINT,
		why='Red rock: the light comes from below.'),
	Profile('hell', SCREEN, 128, scale(38, 26, 44), scale(60, 58, 62), scale(92, 84, 64),
		why='Red rock above a hot depth: darker at the top, brighter at the bottom.'),
	Profile('ember', SCREEN, 144, lift(0, 0, -8), lift(4, 0, 0), lift(40, 6, -12),
		why='The passage has a dark blue wall: a red from below, so it belongs to the rooms around it.'),
	Profile('seal', SCREEN, 128, scale(36, 38, 50), scale(60, 60, 64), scale(72, 68, 64),
		why='Last fights: the top goes darker, the part where shots fly stays as it is.'),
	Profile('plantation', PICTURE, 110, scale(98, 90, 68), scale(62, 62, 62), scale(32, 40, 56), water=TINT,
		why='A very high room: warm light under the roof, cold at the ground, and a tint for the ponds.'),
	Profile('jail', SCREEN, 128, lift(0, 8, 26), lift(0, 2, 6), lift(0, 0, -14), water=TINT,
		why='The blue-green of the stones as a weak light from above.'),
	Profile('prison', PICTURE, 128, lift(2, 6, 24), lift(4, 0, 6), lift(26, 0, 4), water=TINT,
		why='The last cave: cold above, and the red of the spikes from the depth.'),
	Profile('store', SCREEN, 128, scale(42, 42, 54), scale(66, 66, 64), scale(44, 40, 52),
		why='Brown wall of a store room: darker at the ceiling and at the floor.'),
	Profile('void', SCREEN, 150, lift(0, 0, -16), lift(0, 0, 0), lift(18, 0, 30),
		why='Black Space: the dark has no light of its own. A trace of violet at the bottom, nothing else.'),
	Profile('desert', SCREEN, 128, lift(2, 2, 10), lift(4, 2, 4), lift(18, 10, 0),
		why='A room in the sand: its yellow on the lowest part of the dark wall.'),
]

# Which stage uses which profile. Stages that are not named here use "still".
STAGES = {
	'cave': 'Cave Start', 'hut': 'Pole Mapi Barr e_Ceme',
	'village': 'Mimi Pens1 Pens2 Chako Itoh MazeB',
	'pool': 'Pool', 'river': 'River', 'core': 'Almond', 'well': 'Drain',
	'moon': 'Oside Clock', 'fog': 'Blcny1 Blcny2 Ring1 Ring2 Ostep e_Blcn', 'sky': 'Fall e_Sky',
	'grave': 'Cemet',
	'green': 'Eggs Plant Frog', 'ruin': 'Eggs2', 'sand': 'Sand SandE', 'grass': 'Weed', 'artery': 'Stream',
	'maze': 'MazeI MazeH MazeO MazeD', 'machine': 'MazeW e_Maze MazeS', 'furnace': 'MazeM',
	'hell': 'Hell1 Hell2 Hell3', 'ember': 'Hell4 Hell42', 'seal': 'Statue Ballo2',
	'plantation': 'Cent', 'jail': 'Jail1 Momo lounge', 'prison': 'Priso1 Priso2', 'store': 'Gard', 'void': 'Ring3',
	'desert': 'Curly',
}


def profile_name(file):
	return next((p for p, files in STAGES.items() if file in files.split()), 'still')


@lru_cache(None)
def of_stage(number):
	"""What a stage gets. The screen has one colour math unit, so a room with a lamp could have no tint; none of them has water."""
	room = A.room(number)
	p = next(p for p in LIST if p.name == profile_name(room.stage.file))
	math = p.surface or p.darkness
	lamps = bool(p.lamps and not math and room.layer_2_free() and L.fits(room) and L.lamps_of(room))
	return replace(p, lamps=lamps, water=p.water if room.water.any() else None)


def main():
	"""Prints the profiles as a table."""
	rooms = {}
	for number in range(O.STAGES):
		stage, p = A.room(number).stage, of_stage(number)
		extra = [w for w, there in (('water', p.water), ('light', p.lamps)) if there]
		rooms.setdefault(p.name, []).append(f'{number} {stage.file}' + (f' ({", ".join(extra)})' if extra else ''))

	def stop(s):
		parts = [f'×{s.mul}'] if s.mul != Stop().mul else []
		parts += [f'+({", ".join(f"{c:g}" for c in s.add)})'] if s.add != Stop().add else []
		return ' '.join(parts) or 'as it is'
	print('| Profile | Stages | Top; middle; bottom | Hangs on, middle at | Also | Why |\n| --- | --- | --- | --- | --- | --- |')
	for p in LIST:
		also = [t for t, there in ((f'water {p.water}', p.water), (f'darkness {p.darkness}', p.darkness), ('water level', p.surface),
			(f'water {p.wall} on the wall', p.wall), (f'glow {p.moon[0]}' if p.moon else '', p.moon), (f'{p.count} colour' + 's' * (p.count > 1), p.gradient and p.count < 15)) if there]
		light = '; '.join(map(stop, (p.top, p.mid, p.bottom))) if p.lines else 'none'
		print(f'| `{p.name}` | {", ".join(rooms.get(p.name, []))} | {light} | {f"{p.tie}, {p.middle}" if p.lines else ""} | {", ".join(also)} | {p.why} |')


if __name__ == '__main__':
	main()
