#!/usr/bin/env python3
# Cave Story for the SNES, by Ryuvern, 2027. Licence: GPLv3, see LICENCES.md
"""Write the checksum pair into an SNES ROM whose size is a power of two. Usage: fix_checksum.py rom.sfc"""
import struct
import sys

HEADER = 0x7FDC		# complement word, then checksum word

rom = bytearray(open(sys.argv[1], 'rb').read())
if len(rom) & (len(rom) - 1):
	raise SystemExit(f'ROM size {len(rom)} is not a power of two')
rom[HEADER:HEADER + 4] = b'\xff\xff\0\0'
total = sum(rom) & 0xFFFF
rom[HEADER:HEADER + 4] = struct.pack('<HH', total ^ 0xFFFF, total)
open(sys.argv[1], 'wb').write(rom)
print(f'{sys.argv[1]}: {len(rom) // 1024} KB, checksum ${total:04X}')
