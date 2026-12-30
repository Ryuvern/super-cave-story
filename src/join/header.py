#!/usr/bin/env python3
# Cave Story for the SNES, by Ryuvern, 2027. Licence: GPLv3, see LICENCES.md
"""Where three programs look for the header of an image, and which place each of them picks.

	header.py image ...	For each image the scores of all places. Exit status 1 when a program
				picks another place than $7FB0, when the checksum is wrong, or when the size in the header is not the file's

The rules are those of the sources: Mesen Core/SNES/BaseCartridge.cpp, bsnes-mercury ananke/heuristics/super-famicom.hpp, sd2snes (FXPak
Pro) src/smc.c. They are written down again here, so a change there does not show."""
import struct
import sys
from pathlib import Path

import numpy as np

HEADER = 0x7FB0
PLACES = (0x7FB0, 0x81B0, 0xFFB0, 0x101B0, 0x40FFB0, 0x4101B0)		# +$200: behind the header of an old copier


def fields(data, place):
	h = data[place:place + 80].ljust(80, b'\xff')
	complement, checksum = struct.unpack_from('<2H', h, 0x2C)
	return {'maker': h[0x2A], 'mapper': h[0x25] & 0xEF, 'type': h[0x26], 'rom': h[0x27], 'ram': h[0x28], 'region': h[0x29], 'code': h[2:6],
		'pair': (complement + checksum) & 0xFFFF == 0xFFFF, 'zero': not checksum or not complement, 'reset': struct.unpack_from('<H', h, 0x4C)[0]}


def first_byte(data, place, reset):
	bank = (place - 0x200 & ~0x7FFF) + 0x200 if place & 0xFFF == 0x1B0 else place & ~0x7FFF
	at = bank | reset & 0x7FFF if not bank & 0x200 else bank - 0x200 + (reset & 0x7FFF) + 0x200
	return data[at] if at < len(data) else 0xFF


LIKELY, POSSIBLE = b'\x78\x18\x38\x9c\x4c\x5c', b'\xc2\xe2\xad\xae\xac\xaf\xa9\xa2\xa0\x20\x22'
UNLIKELY, IMPOSSIBLE = b'\x40\x60\x6b\xcd\xec\xcc', b'\x00\x02\xdb\x42\xff'


def mesen(data):
	best, picked, scores = 0, None, {}
	for place in PLACES:
		f, big = fields(data, place), place >= 0xFFB0
		score = -1
		if len(data) >= place - 0x7FB0 + 0x7FFF and f['reset'] >= 0x8000:
			score = (f['mapper'] in (0x21, 0x25) if big else f['mapper'] in (0x20, 0x22)) + (f['type'] < 8) + (f['rom'] < 16) + (f['ram'] < 8)
			score += 8 * (f['pair'] and not f['zero'])
			op = first_byte(data, place, f['reset'])
			score += 8 if op in b'\x18\x78\x4c\x5c\x20\x22\x9c' else 4 if op in b'\xc2\xe2\xa9\xa2\xa0' else -8 if op in b'\x00\xff\xcc' else 0
			score = max(0, score)
		scores[place] = score
		if score >= 0 and score >= best:		# of equal ones the last
			best, picked = score, place
	return picked, scores


def common_score(data, place, f):
	op = first_byte(data, place, f['reset'])
	score = 8 * (op in LIKELY) + 4 * (op in POSSIBLE) - 4 * (op in UNLIKELY) - 8 * (op in IMPOSSIBLE)
	where = place - 0x200 if place & 0xFFF == 0x1B0 else place
	return score + 2 * ((where & 0xFFFFF0, f['mapper']) in ((0x7FB0, 0x20), (0xFFB0, 0x21), (0x7FB0, 0x22), (0x40FFB0, 0x25)))


def bsnes(data):
	scores = {}
	for place in PLACES[::2]:			# it takes 512 bytes away before, by the size of the file
		f = fields(data, place)
		score = 0
		if len(data) >= place + 80 and f['reset'] >= 0x8000:
			score = common_score(data, place, f) + 4 * (f['pair'] and not f['zero']) + 2 * (f['maker'] == 0x33) + (f['type'] < 8) + (f['rom'] < 16) \
				+ (f['ram'] < 8) + (f['region'] < 14)
			score = max(0, score)
		scores[place] = score + 4 * (place == 0x40FFB0 and score > 0)
	low, high, ex = scores.values()
	return (0x7FB0 if low >= high and low >= ex else 0xFFB0 if high >= ex else 0x40FFB0), scores


def sd2snes(data):
	best, picked, scores = 0, None, {}
	for place in (0xFFB0, 0x101B0, 0x7FB0, 0x81B0, 0x40FFB0, 0x4101B0):
		f, score = fields(data, place), 0
		satellaview = f['code'] == b'\0\1\0\0'
		if len(data) >= place + 80 and (f['reset'] >= 0x8000 or satellaview):
			score = common_score(data, place, f) + 4 * f['pair'] + 2 * (f['maker'] == 0x33) + (f['type'] < 8) + (f['rom'] < 16) + (f['ram'] < 8) \
				+ (f['region'] < 14) + (not f['region'] & 0x4F) + satellaview
			# The RAM's size counts as a map mode too, for games out of the Satellaview
			where = place - 0x200 if place & 0xFFF == 0x1B0 else place
			score += 2 * ((where, f['ram'] & 0xEF) in ((0x7FB0, 0x20), (0xFFB0, 0x21)) and f['mapper'] != f['ram'] & 0xEF and (where, f['mapper']) != (0x7FB0, 0x22))
			score = max(0, score + 4 * (score != 0 and place > 0x400000))
		scores[place] = score
		if score >= best:
			best, picked = score, place
	return picked, scores


PROGRAMS = {'Mesen': mesen, 'bsnes': bsnes, 'sd2snes': sd2snes}


def check(data):
	"""What is wrong with an image, as a list of sentences."""
	problems = []
	if len(data) != 1024 << data[HEADER + 0x27]:
		problems.append(f'the header says {1 << data[HEADER + 0x27]} KB, the file has {len(data) // 1024}')
	complement, checksum = struct.unpack_from('<2H', data, HEADER + 0x2C)
	total = int(np.frombuffer(data, np.uint8).sum(dtype=np.uint64)) - sum(data[HEADER + 0x2C:HEADER + 0x30]) + 2 * 0xFF & 0xFFFF
	if checksum != total or complement != total ^ 0xFFFF:
		problems.append(f'the checksum is ${checksum:04X}, it must be ${total:04X}')
	for name, program in PROGRAMS.items():
		picked, scores = program(data)
		if picked != HEADER:
			problems.append(f'{name} takes the header at ${picked:X}: ' + ', '.join(f'${p:X}: {s}' for p, s in scores.items()))
	return problems


if __name__ == '__main__':
	files = [Path(a) for a in sys.argv[1:]]
	if not files:
		raise SystemExit(__doc__)
	bad = False
	for file in files:
		data = file.read_bytes()
		problems = check(data)
		bad = bad or bool(problems)
		print(f'{file.name}: ' + ('; '.join(problems) or 'all three take the header at $7FB0, size and checksum are right'))
		for name, program in PROGRAMS.items():
			print(f'	{name}: ' + ', '.join(f'${p:X} {s}' for p, s in program(data)[1].items()))
	raise SystemExit(bad)
