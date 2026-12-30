# Cave Story for the SNES, by Ryuvern, 2027. Licence: GPLv3, see LICENCES.md
#
# Sprites that must not flash with somebody else.
#
# A boss's hit changes the colours of a whole palette for a moment (cut.py, TINTED), and whoever else has colours in it turns white with him. The solver of palettes.py does not look at that.
# Its answer takes minutes and is the same for all rooms together, so what has to stand apart is moved afterwards, here: into another palette of the room, onto entries that nobody has there.
import copy

import palettes as P

# {room: {sprite: palette}}
AWAY = {31: {'SPR_IRONH_SHOT': 1}}			# Ironhead's red shots would have his palette: the original's keep their red


# The solution of palettes.py with these sprites moved.
def moved(solution):
	index, out, special, scenes = copy.deepcopy(solution)
	for stage, sprites in AWAY.items():
		clashes, bins, *rest = out[stage]
		for name, palette in sprites.items():
			unit = next(u for b in bins for u in b if u[0] == name)
			if [s for s in out if s != stage and any(u[0] == name for b in out[s][1] for u in b)]:
				raise ValueError('%s is in other rooms, too: its entries are the same everywhere' % name)
			there = P.room_palettes((index, out, special, scenes), stage).get(palette, {})
			free = [i for i in range(1, P.SIZE + 1) if i not in there]
			for colour in sorted(unit[1]):
				if there.get(index[colour]) == colour & 0x7FFF:
					special.pop((name, colour), None)
				else:
					special[name, colour] = free.pop()
			for b in bins:
				if unit in b:
					b.remove(unit)
			bins[P.ROOM_PALETTES.index(palette)].append(unit)
	return index, out, special, scenes
