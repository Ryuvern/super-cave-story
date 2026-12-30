#!/usr/bin/env python3
# Cave Story for the SNES, by Ryuvern, 2027. Licence: GPLv3, see LICENCES.md
"""Was this folder of art made by today's converter? same.py [ART]		(build/room/art)

The art is not in Git and takes minutes, so it is easily older than tools/art: a cartridge then looks right and lacks the latest changes to rooms and sprites. build.py leaves sources.txt in what it makes: the sum
of all programs and tables of tools/art. Another sum here, or none: exit code 1. src/join/build.sh says so and goes on. A changed comment asks for new art, too: that is cheaper than a wrong one."""
import hashlib
import sys
from pathlib import Path

HERE = Path(__file__).resolve().parent
NOTHING = 'same.py', 'check.py'		# they look at the art or tell about it, and nothing of them is in it


def sources():
	total = hashlib.sha1()
	for path in sorted(HERE.rglob('*')):
		if path.is_file() and '__pycache__' not in path.parts and path.name not in NOTHING:
			total.update(path.relative_to(HERE).as_posix().encode() + b'\0' + path.read_bytes())
	return total.hexdigest()


def main():
	art = Path(sys.argv[1]) if len(sys.argv) > 1 else HERE.parents[1] / 'build/room/art'
	note = art / 'sources.txt'
	if note.exists() and note.read_text().strip() == sources():
		print(f'{art}: made by today\'s tools/art')
		return 0
	print(f'{art}: {"another state of tools/art made it" if note.exists() else "nobody knows which state of tools/art made it"}. Make it anew: ART_OUT={art} python3 -B tools/art/build.py', file=sys.stderr)
	return 1


if __name__ == '__main__':
	sys.exit(main())
