#!/usr/bin/env python3
# Cave Story for the SNES, by Ryuvern, 2027. Licence: GPLv3, see LICENCES.md
"""What the game needs besides the parts' own data: make.py FOLDER

Written into FOLDER (under build/: all of it is made from the original's files):
	doors.s			the room changes of the rooms' scripts that lead from one of ROOMS to another. Nothing reads the list,
				but it lies in the cartridge
Environment: GAME = the folder of the original game, without it build/original/game
"""
import argparse
import os
import sys
from pathlib import Path

sys.dont_write_bytecode = True
HERE = Path(__file__).resolve().parent
ROOT = HERE.parents[1]
ROOMS = 13, 12, 90, 11		# of the list in doors.s, which nothing reads


def doors(folder, game, rooms):
	"""Every <TRA of the rooms' scripts that leads to another of them: room, event, to room, column, row."""
	sys.path.insert(0, str(ROOT / "tools/data"))
	import sources
	import tsc
	game = sources.Game(game)
	stages = game.stages()
	rows = []
	for room in rooms:
		events, _ = tsc.compile_nx(tsc.decrypt(game.read_stage(stages[room].file + ".tsc")))
		for number, script in events.items():
			for name, numbers in script:
				if name == "TRA" and numbers[0] in rooms:
					rows.append((room, number, numbers[0], numbers[2], numbers[3]))
					break
	out = ["; Written by src/join/make.py. The room changes between the rooms of the list, and those rooms.",
		".export join_doors, join_rooms, JOIN_ROOMS : abs", f"JOIN_ROOMS = {len(rooms)}", '.segment "GAMEDATA"',
		"join_doors:\t; room, event, to room, column, row"]
	out += ["\t.word " + ", ".join(map(str, row)) for row in rows] + ["\t.word $FFFF", "join_rooms:", "\t.word " + ", ".join(map(str, rooms))]
	(folder / "doors.s").write_text("\n".join(out) + "\n")
	return rows


def main():
	p = argparse.ArgumentParser()
	p.add_argument("folder", type=Path)
	args = p.parse_args()
	args.folder.mkdir(parents=True, exist_ok=True)
	made = doors(args.folder, os.environ.get("GAME", str(ROOT / "build/original/game")), ROOMS)
	if not made:
		sys.exit("nothing made")
	print(f"{len(made)} doors between the rooms {list(ROOMS)}: " + ", ".join(f"{a}#{e}>{b}" for a, e, b, _, _ in made))


if __name__ == "__main__":
	main()
