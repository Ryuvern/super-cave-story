# Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
"""The rooms that are layer 2, with their boss on layer 1 behind them: where looks.txt says `under`. The only place that says so: the
backgrounds' converter, the data's packer and make_looks.py ask here or read the same line."""
from pathlib import Path


def under_rooms(looks=Path(__file__).with_name("looks.txt")):
	out, rooms = set(), []
	for line in looks.read_text().splitlines():
		words = line.split(";")[0].split()
		if words[:1] == ["boss"]:
			rooms = [int(n) for n in words[words.index("room") + 1].split(",")]
		elif words[:1] == ["layer"] and "under" in words:
			out.update(rooms)
	return out
