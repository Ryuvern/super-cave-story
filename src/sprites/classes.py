# Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
"""The class of every sprite for the line manager, from classes.txt. Quote, his gun and his shots are not asked here: pictures.py has their pictures apart,
with classes of their own."""
from pathlib import Path

import art

TABLE = Path(__file__).with_name('classes.txt')
NAMES = 'EFFECT', 'SCENE', 'ITEM', 'ACTOR', 'SHOT', 'DANGER', 'PLAYER'		# number = place in the order; the first ones give way first
EFFECT, SCENE, ITEM, ACTOR, SHOT, DANGER, PLAYER = range(7)
BEHIND = 7		# WHO_BEHIND of the platform: gives way right after the first one. Only the line manager knows it: objects never have it, the effects of shots and hits do (small.py)


def read():
	"""{sprite: class}, also for the numbers + IN_SLOT"""
	found = {int(r[0]): NAMES.index(r[1]) for r in (line.split() for line in TABLE.read_text().splitlines()) if r and not r[0].startswith('#')}
	return found | {n + art.IN_SLOT: c for n, c in found.items()}
