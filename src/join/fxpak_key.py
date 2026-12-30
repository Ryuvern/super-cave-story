#!/usr/bin/env python3
# Cave Story for the SNES, by Ryuvern, 2027. Licence: GPLv3, see LICENCES.md
"""Puts the FXPak key into a ROM: eight bytes that make the FXPak Pro watch only the saved games.

	fxpak_key.py <rom.sfc>			writes the key, after the checksum has been written

The FXPak Pro copies battery memory to its SD card when it changes. For games that also use this memory for their work
its firmware has a list (src/snes.c, SramOffsetTable): the CRC of the whole ROM, and the part of the memory to watch.
The CRC is a plain sum of bits, so eight free bytes can give a ROM any CRC. We take the entry of Super Mario RPG: watch
the first 8 KB of BW-RAM. Our saved games lie exactly there.

The firmware counts the CRC from 0 and does not invert the result. That is not the usual CRC-32, so no list of games
on a PC takes our ROM for Super Mario RPG.

Free place: label fxpak_key in the ROM, eight bytes 00 00 00 00 FF FF FF FF at KEY. Four bytes hold the key and four its
opposite, so the SNES checksum stays right.
"""
import struct
import sys
import zlib

KEY = 0x7FA8				# offset in the ROM: the last eight bytes before the header
EMPTY = bytes(4) + b'\xff' * 4
ENTRIES = {				# from src/snes.c: CRC, first byte, bytes
	'Super Mario RPG (US)': (0x0ACD464F, 0x0000, 0x2000),
	'Super Mario RPG (JP)': (0x44604774, 0x0000, 0x2000),
	'Kirby Super Star (US)': (0x9897B7B6, 0x1F00, 0x0100),
	"Kirby's Dream Land 3 (US)": (0xFDCD089C, 0x5E00, 0x0200),
	'Marvelous (JP)': (0xB7AD7461, 0x0100, 0x0C00),
}
CHOSEN = 'Super Mario RPG (US)'


def firmware_crc(data):
	"""CRC-32 as calc_sram_crc() counts it over the ROM: start value 0, result not inverted."""
	return zlib.crc32(data, 0xFFFFFFFF) ^ 0xFFFFFFFF


def key_for(rom, wanted):
	"""The four key bytes. Each of their 32 bits changes the CRC by a fixed pattern: solve 32 equations."""
	rom = bytearray(rom)
	rom[KEY:KEY + 8] = EMPTY
	open_bits = firmware_crc(rom) ^ wanted
	tail = bytes(len(rom) - KEY - 8)
	rows = []				# (pattern in the CRC, key bits that make it)
	for bit in range(32):
		half = struct.pack('<I', 1 << bit)
		rows.append((firmware_crc(half + half + tail), 1 << bit))
	key = 0
	for column in range(32):
		pivot = next((row for row in rows if row[0] >> column & 1), None)
		if pivot is None:
			raise SystemExit('no key exists for this place')	# can't happen: the CRC's polynomial is irreducible
		rows.remove(pivot)
		rows = [(p ^ pivot[0], k ^ pivot[1]) if p >> column & 1 else (p, k) for p, k in rows]
		if open_bits >> column & 1:
			open_bits ^= pivot[0]
			key ^= pivot[1]
	return struct.pack('<I', key)


def main():
	if len(sys.argv) != 2:
		raise SystemExit(__doc__)
	name = sys.argv[1]
	rom = bytearray(open(name, 'rb').read())
	if rom[KEY:KEY + 8] != EMPTY and rom[KEY:KEY + 4] != bytes(b ^ 0xFF for b in rom[KEY + 4:KEY + 8]):
		raise SystemExit(f'{name}: the eight bytes at ${KEY:X} are not free')
	total = sum(rom) & 0xFFFF
	key = key_for(rom, ENTRIES[CHOSEN][0])
	rom[KEY:KEY + 8] = key + bytes(b ^ 0xFF for b in key)
	assert firmware_crc(rom) == ENTRIES[CHOSEN][0] and sum(rom) & 0xFFFF == total
	open(name, 'wb').write(rom)
	print(f'{name}: FXPak key {key.hex()}, the firmware sees "{CHOSEN}"')


if __name__ == '__main__':
	main()
