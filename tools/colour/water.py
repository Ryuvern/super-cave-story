# Cave Story for the SNES, by Ryuvern, 2027. Licence: GPLv3, see LICENCES.md
"""Water blocks and the dark room: windows and light map."""
from functools import lru_cache

import numpy as np

DARKEST = 15
MOST_SPANS = 2


@lru_cache(None)
def map_spans(room):
	"""Water per map row: spans (left, right) in blocks, both ends included. The level itself is never tinted, so two
	bodies of water with only front blocks between them are one span. But not across lava: its waves leave points open."""
	out = []
	for water, front in zip(room.water, room.front & ~room.lava):
		row, x = [], 0
		while x < len(water):
			if water[x]:
				a = end = x
				while x < len(water) and (front[x] or water[x]):
					if water[x]:
						end = x
					x += 1
				row.append((a, end))
			else:
				x += 1
		out.append(row)
	return out


@lru_cache(None)
def dark_map(inner=44, outer=124):
	"""256 x 256 levels of darkness, 0 = lit ... DARKEST; the light stands in the middle. All further away is DARKEST."""
	y, x = np.mgrid[0:256, 0:256] - 127.5
	t = np.clip((np.hypot(x, y) - inner) / (outer - inner), 0, 1)
	return np.round((t * t * (3 - 2 * t)) * DARKEST).astype(int)


def shadow(p):
	"""Palette of the light map: 15 steps up to the colour that darkness takes away."""
	i = np.arange(16)
	return sum(((i * p.darkness[c] * 2 + 15) // 30) << 5 * c for c in range(3))
