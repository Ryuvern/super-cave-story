#!/usr/bin/env python3
# Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
"""What is near the screen together, for places.py. tools/art/fit.py counts what can be near from the map and the scripts. But objects walk, jump, ride and are made in a
script, so other groups come together too: met.txt has those of scenes, events and fights, met_story.txt those of the original's own story that neither
fit.py nor met.txt has."""
import sys
from collections import defaultdict
from pathlib import Path

sys.dont_write_bytecode = True
import places

MET = Path(__file__).with_name('met.txt')
STORY = Path(__file__).with_name('met_story.txt')
# Pairs that still share a place in a palette, and nobody sees it (neither is late): (room, one, the other)
NOT_SEEN = {(87, 464, 'slot 340.0 (colours)')}				# Ballos' first body and the stones around him, as he turns into the second one


def read():
	"""{room: [(near sprites, {object: copies})]}"""
	out = defaultdict(list)
	for path in (MET, STORY):
		for line in path.read_text().splitlines():
			if line and line[0] != '#':
				room, sprites, slots = line.split('\t')
				out[int(room)].append((frozenset(map(int, sprites.split())), {int(o): int(n) for o, n in (s.split('*') for s in slots.split())}))
	return out


def clashes(known, sprites, slots, colours):
	"""The pairs of a group that lie on each other in a room's lines, and those that want one place of a palette for two colours (art.shared_places)."""
	def whole(first, count):
		return {q for c in range(first, first + count) for q in range(4 * c, 4 * c + 4)}
	near = {}
	for n in sprites:
		cells, tiles = known['near'][n]
		near.setdefault(frozenset({q for c in cells for q in whole(c, 1)} | {places.quarter(t) for t in tiles}), n)
	mine = []
	for o, copies in slots:
		mine += [(f'slot {o}.{s[1]}', [whole(c, s[2]) for c in s[3]]) for s in known['slot'] if s[0] == o and s[1] < copies]
	fixed = [(n, set(tiles)) for tiles, n in near.items()] + [(name, at[0]) for name, at in mine if len(at) == 1]
	out = [(a, b) for i, (a, p) in enumerate(fixed) for b, q in fixed[i + 1:] if p & q]
	taken = set().union(*(q for _, q in fixed))
	shown = [(n, colours[n]) for n in sprites if n in colours]
	for o, copies in slots:
		shown += [(f'slot {o}.{s[1]}', colours[n]) for s in known['slot'] if s[0] == o and s[1] < copies for n in s[5] if n in colours]
	out += [(a, f'{b} (colours)') for i, (a, p) in enumerate(shown) for b, q in shown[i + 1:] if any(q.get(place, colour) != colour for place, colour in p.items())]
	return out + [(name, 'all others') for name, at in mine if len(at) > 1 and all(p & taken for p in at)]
