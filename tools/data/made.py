#!/usr/bin/env python3
# Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
"""Is a folder of converted data what today's converter makes? It is not in Git, so it can stay behind the converter without a word.

	made.py FOLDER		compares its files with made.txt; ends with 1 and the command to be run when one is missing or another one
	made.py --keep FOLDER	writes made.txt: after a wanted change of the converter, together with that change
"""

import hashlib
import sys
from pathlib import Path

LIST = Path(__file__).with_name("made.txt")


def sums(folder):
	return {p.name: hashlib.sha1(p.read_bytes()).hexdigest() for p in sorted(Path(folder).iterdir()) if p.name == "data.inc" or p.suffix == ".bin"}


def different(folder, listed=LIST):
	"""Names of the files that are not as listed. No list, or an empty one, is a difference, too."""
	wanted = dict(line.split()[::-1] for line in Path(listed).read_text().splitlines()) if Path(listed).exists() else {}
	found = sums(folder) if Path(folder).is_dir() else {}
	return sorted(name for name in wanted.keys() | found.keys() if wanted.get(name) != found.get(name)) if wanted else ["made.txt"]


def main():
	if len(sys.argv) == 3 and sys.argv[1] == "--keep":
		text = "".join(f"{value}  {name}\n" for name, value in sums(sys.argv[2]).items())
		if not text:
			sys.exit(f"{sys.argv[2]}: no data")
		LIST.write_text(text)
	elif len(sys.argv) != 2:
		sys.exit(__doc__)
	elif wrong := different(sys.argv[1]):
		sys.exit(f"{sys.argv[1]} is not what today's converter makes ({', '.join(wrong)}). Make it again:\n"
			f"python3 tools/data/convert_data.py --game \"$GAME\" --nxengine \"$NXE\" --out {sys.argv[1]}")


if __name__ == "__main__":
	main()
