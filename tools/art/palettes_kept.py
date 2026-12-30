#!/usr/bin/env python3
# Cave Story for the SNES, by Ryuvern, 2027. Licence: GPLv3, see LICENCES.md
"""The answer to which palette holds which sprite, kept for builds that begin with nothing.
	palettes_kept.py lay			writes the answer of palettes_kept.json into the folder of the art ($ART_OUT), where tools/art/palettes.py looks for it
	palettes_kept.py keep [ART]		writes palettes_kept.json out of a folder of art that is there (build/room/art); needed when `check` asks for it
	palettes_kept.py check [ART]		is palettes_kept.json the answer of that art?

tools/art/palettes.py searches for palettes of all rooms, and mends the last answer it finds in build/ when one room changes. A search that begins with nothing does not come to the same answer: it finds none for
room 68, whose flashing parts have indices that were chosen beside that answer (OWN), and the colours of the Undead Core come out wrong. palettes_kept.json holds no colour, only which index each of the game's colours gets, in the order of
their numbers, and which sprites of a room share a palette. It belongs to one state of rooms and sprites (`state`); another state searches without it, and tools/art/check.py stops the build when that finds none."""
import hashlib
import json
import os
import pickle
import sys
from pathlib import Path

sys.dont_write_bytecode = True
ROOT = Path(__file__).resolve().parents[2]
TABLE = Path(__file__).with_suffix('.json')
MODE, ART = (sys.argv[1:] + [''] * 2)[:2]
if ART:
	os.environ['ART_OUT'] = str(Path(ART).resolve())
os.environ.setdefault('ART_OUT', str(ROOT / 'build/room/art'))
sys.path.insert(0, str(ROOT / 'tools/art'))

import fit  # noqa: E402
import palettes as P  # noqa: E402


def rooms():
	"""{room: (its units, its scenes)}, and the name that tools/art/palettes.py gives to the answer for them"""
	needs = {r.stage.id: (P.room_units(r), P.room_scenes(r, P.room_units(r))) for r in fit.rooms()}
	told = [(s, [(n, sorted(c), g) for n, c, g in units], [sorted(s) for s in scenes]) for s, (units, scenes) in needs.items()]
	told = [(s, units, sorted(scenes)) for s, units, scenes in told]
	return needs, hashlib.sha256((repr(told) + open(P.__file__).read()).encode()).hexdigest()[:16]


def colours(needs):
	return sorted({P.entry(c) for units, _ in needs.values() for _, cs, _ in units for c in cs})


def table_of(answer, needs, state):
	index, out, _, _ = answer
	return {'state': state, 'indices': ''.join('%x' % index[c] for c in colours(needs)),
		'rooms': {str(s): [[needs[s][0].index(u) for u in b] for b in out[s][1]] for s in needs}}


def answer_of(table, needs):
	names = colours(needs)
	assert len(names) == len(table['indices']) and {int(s) for s in table['rooms']} == set(needs), 'palettes_kept.json is of other rooms or colours'
	index = {c: int(i, 16) for c, i in zip(names, table['indices'])}
	out = {s: (0, [[units[n] for n in b] for b in table['rooms'][str(s)]]) for s, (units, _) in needs.items()}
	scenes = {s: found for s, (_, found) in needs.items()}
	left, special = P.clashes_of(index, out, scenes)
	return index, {s: (left[s], v[1]) for s, v in out.items()}, special, scenes


def wrong(table, needs, state, kept):
	"""What is wrong with the table beside the answer that an art was made with"""
	if table['state'] != state:
		return ['it is of another state of the rooms and sprites']
	index, out, special, scenes = answer_of(table, needs)
	found = [f'room {s}: colours that clash' for s, v in out.items() if v[0]]
	found += [f'another index for colour {n}' for n, c in enumerate(index) if index[c] != kept[0][c]]
	found += [f'room {s}: other sprites together' for s in out if out[s][1] != kept[1][s][1]]
	found += ['other indices of single sprites'] * (special != kept[2]) + ['other scenes'] * (scenes != kept[3])
	return found


def main():
	if MODE not in ('lay', 'keep', 'check'):
		print(__doc__)
		return 2
	needs, state = rooms()
	kept = Path(os.environ['ART_OUT']) / f'palettes_{state}.pickle'
	if MODE == 'lay':
		table = json.loads(TABLE.read_text())
		if table['state'] != state:
			print('palettes_kept.json belongs to another state of the rooms and sprites, or to other pictures: the palettes are searched for')
			return 0
		kept.parent.mkdir(parents=True, exist_ok=True)
		kept.write_bytes(pickle.dumps(answer_of(table, needs)))
		print(f'the palettes of {len(needs)} rooms are there')
		return 0
	if not kept.exists():
		print(f'{kept} is not there: this art is of another state of the rooms and sprites')
		return 1
	answer = pickle.loads(kept.read_bytes())
	if MODE == 'keep':
		table = table_of(answer, needs, state)
		TABLE.write_text('{"state": "%s",\n"indices": "%s",\n"rooms": {\n%s\n}}\n' % (state, table['indices'], ',\n'.join(f'"{s}": {json.dumps(b)}' for s, b in table['rooms'].items())))
	table = json.loads(TABLE.read_text())
	found = wrong(table, needs, state, answer)
	print(*[f'palettes_kept.json: {f}' for f in found] or [f'palettes_kept.json is the answer that this art has: {len(needs)} rooms, {len(table["indices"])} colours'], sep='\n')
	if found:
		print(f'python3 -B tools/art/palettes_kept.py keep {ART}	writes it anew; without it a build that begins with nothing gets other palettes or none')
	return 1 if found else 0


if __name__ == '__main__':
	sys.exit(main())
