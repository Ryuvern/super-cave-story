#!/usr/bin/env python3
# Cave Story for the SNES, by Ryuvern, 2027. Licence: GPLv3, see LICENCES.md
"""The letters that the console shows by itself at power-on when the cartridge has too little memory: small_font.py <text font> <font.chr>

The platform's 128 characters of 8 x 8 pixels from code $20, 2 bits per pixel (src/platform/ramcheck.s), cut from the game's own text font (font.txt: 12
rows of 6 pixels). Its rows 3 to 10 hold all of the capitals, which are the only letters used.
"""
import re
import sys
from pathlib import Path

TOP = 3				# The first of the 8 rows taken
CHARACTERS = 128
ROW = re.compile(r'[.#]{6}$')


def main():
	source, out = map(Path, sys.argv[1:])
	tiles = bytearray(CHARACTERS * 16)
	code = rows = None
	found = 0
	for line in source.read_text().splitlines():
		if head := re.match(r'char (\d+)', line):
			code, rows = int(head[1]) - 32, 0
			found += 1
		elif ROW.match(line) and rows is not None:
			if TOP <= rows < TOP + 8 and 0 <= code < CHARACTERS:
				bits = sum(0x40 >> x for x, dot in enumerate(line) if dot == '#')
				tiles[code * 16 + (rows - TOP) * 2] = tiles[code * 16 + (rows - TOP) * 2 + 1] = bits
			rows += 1
	assert found >= 90, f'{source}: only {found} characters'
	assert all(any(tiles[(ord(c) - 32) * 16:][:16]) for c in 'ABCDEFGHIJKLMNOPQRSTUVWXYZ0123456789.-'), 'a letter of the message is empty'
	out.parent.mkdir(parents=True, exist_ok=True)
	out.write_bytes(tiles)


if __name__ == '__main__':
	main()
