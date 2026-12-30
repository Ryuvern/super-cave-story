#!/usr/bin/env python3
# Cave Story for the SNES, by Ryuvern, 2027. Licence: GPLv3, see LICENCES.md
"""The original's table of object types, row by row: type_rows.py <data/npc.tbl of the original> <build/engine/npc.tbl>

The file holds one column after the other, 361 values each. The original keeps it in memory with 24 bytes a type, and src/engine/make_kinds.py reads it so.
"""
import sys
from pathlib import Path

TYPES = 361
COLUMNS = 2, 2, 1, 1, 1, 1, 4, 4, 4, 4		# bits, life, picture, sound of death, sound of being hurt, size, experience, damage, hit box, picture box
IN_MEMORY = 0, 1, 2, 4, 3, 5, 6, 7, 8, 9	# There the two sounds stand the other way round


def main():
	source, out = map(Path, sys.argv[1:])
	data = source.read_bytes()
	assert len(data) == TYPES * sum(COLUMNS), f'{source}: {len(data)} bytes, not {TYPES * sum(COLUMNS)}'
	columns, at = [], 0
	for size in COLUMNS:
		columns.append([data[at + size * kind:][:size] for kind in range(TYPES)])
		at += size * TYPES
	out.parent.mkdir(parents=True, exist_ok=True)
	out.write_bytes(b''.join(b''.join(columns[column][kind] for column in IN_MEMORY) for kind in range(TYPES)))


if __name__ == '__main__':
	main()
