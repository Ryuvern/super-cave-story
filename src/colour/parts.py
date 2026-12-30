# Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
"""The converters of tools/colour and src/backgrounds as Python modules, and where the game differs from what they make by themselves. For convert.py.

  tools/colour		the colours: profiles, gradients, lamps, water (A, G, L, O, P, Q, T, C = its convert.py)
  src/backgrounds	the pictures behind the rooms and how they move (B = its convert.py)

What differs, and why:
  - Rooms 68 and 85: a boss has layer 2, so the plain wall can't be a pattern of two colours there. Its gradient is on colour 0, one colour a line,
    as in the rooms with a light on it.
  - Rooms 71 and 78 (the ending's sky): both layers have clouds, and smaller ones are sprites behind them, which a filled layer would hide: colour 0 alone.
  - Mapi (83): its picture bk0 is one colour, (0, 0, 16), darker than the (0, 0, 33) that the original has behind rooms without a picture.
    tools/colour takes it for such a room. The gradient stays as tools/colour makes it; without it the room has the original's colour.
  - Some lamps shine on lit copies of the level's blocks: lit.py. The lava of Last Cave has a shine in empty blocks: lava.py.
  - Skies: up to 16 rows of the picture are above the screen, as in the original's high rooms. The table of lines goes on for as many lines.
"""
import importlib.util
import sys
from dataclasses import replace
from functools import lru_cache
from pathlib import Path

HERE = Path(__file__).resolve().parent
ROOT = HERE.parents[1]
sys.dont_write_bytecode = True
sys.path.insert(0, str(ROOT / 'tools/colour'))

import art as A				# noqa: E402
import gradient as G			# noqa: E402
import lights as L			# noqa: E402
import original as O			# noqa: E402
import picture as Q			# noqa: E402
import profiles as P			# noqa: E402
import water as T			# noqa: E402


def module(name, path):
	"""A file whose own name another module has already."""
	spec = importlib.util.spec_from_file_location(name, path)
	out = importlib.util.module_from_spec(spec)
	sys.modules[name] = out
	spec.loader.exec_module(out)
	return out


C = module('colour_convert', ROOT / 'tools/colour/convert.py')
B = module('backgrounds_convert', ROOT / 'src/backgrounds/convert.py')
B.ART = A.ART

FALL, E_SKY = B.FALL, B.E_SKY
CLOUD_ROOMS = FALL, E_SKY
MAPI = 83
PLAIN = {MAPI: 0x0800}			# the colour behind the room without a gradient, where it is not Room.backdrop
LINE_BYTES = 4				# in the table of lines
SKY_ROWS = B.SKY_H - B.SCREEN_H		# rows of a sky that can be above the screen
plain_of = Q.of


@lru_cache(None)
def painted(room, p):
	"""picture.py's `of`, with the changes above. In a room with lit blocks (lit.py) a look loads their palettes too, without light: palettes 3 to 7 in one run."""
	import lava
	import lit
	was, blocks, dots = plain_painted(room, p), lit.of(room.stage.id), lava.of(room.stage.id)
	if not blocks and not dots:
		return was
	assert was.first == Q.FIRST and was.bytes == 32 and not was.fixed and lit.FIRST == A.PAL_SHARED + 1
	between = room.palettes[A.PAL_SHARED].astype(int).tolist()
	if dots:				# above the lava: nobody sees them with Glow off
		return replace(was, bytes=32 * (2 + lit.COUNT), colours=lambda gradient, glow: was.colours(gradient, glow) + between + dots.colours(gradient))
	dark = blocks.colours(shines=False)
	return replace(was, bytes=32 * (2 + lit.COUNT), colours=lambda gradient, glow: was.colours(gradient, glow) + between + dark)


def plain_painted(room, p):
	number, was = room.stage.id, plain_of(room, p)
	if was.kind != 'chequered' or room.picture is not None:
		return was
	if number in B.BOSS_ROOMS or number in CLOUD_ROOMS:
		return Q.Painted(None, 'line', ((0, room.backdrop),))
	if number == MAPI:
		return replace(was, colours=lambda gradient, glow: [0] + [room.backdrop if gradient else PLAIN[MAPI]] * 2 + [0] * 13)
	return was


Q.of = painted			# gradient.py and the converters ask for Q.of


def table_of(p, room):
	"""gradient.py's `table_of`; a sky's goes on for SKY_ROWS lines: its last eight again and again, so that the turns of its colours stay in step."""
	data, turns, shift = G.table_of(p, room)
	if data and room.bands:
		data += data[-8 * LINE_BYTES:] * (SKY_ROWS // 8)
	return data, turns, shift
