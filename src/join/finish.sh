#!/bin/bash
# Cave Story for the SNES, by Ryuvern, 2027. Licence: GPLv3, see LICENCES.md
#
# Finishes the cartridge: src/join/finish.sh, after src/join/build.sh. ./build.sh calls it at the end of its last step.
#
# It writes the "FXPak key" into build/join/cart/game.sfc, eight bytes, and puts the finished file at build/Super Cave Story (USA).sfc.
# With the key the FXPak Pro watches the 8 KB of the saved games and not all 128 KB, which change all the time (fxpak_key.py). Emulators do not look at it.
# The game itself lets the word "Saving" stand longer with it (src/ui/settings.s), until the device has written its card.
# The name is fixed for good. The FXPak keeps the saved games in /sd2snes/saves/<name of the cartridge file>.srm: under another name the game starts
# without them.
set -euo pipefail
here=$(cd "$(dirname "$0")" && pwd)
root=$(cd "$here/../.." && pwd)
game=$root/build/join/cart/game.sfc
finished="$root/build/Super Cave Story (USA).sfc"

look() {	# look before|after FILE: is it a cartridge of the game, whole, without the key or with it?
	python3 -B - "$here" "$@" <<'P'
import sys
sys.path.insert(0, sys.argv[1])
import fxpak_key as key
kind, name = sys.argv[2:]


def no(why):
	sys.exit(f'{name}: {why}')


try:
	rom = open(name, 'rb').read()
except OSError as error:
	no(error.strerror)
if len(rom) < 0x8000:
	no(f'{len(rom)} bytes are no cartridge')
head = rom[0x7FB0:0x7FE0]
if not head[0x10:].startswith(b'CAVE STORY') or head[0x25] != 0x23:
	no('not a cartridge of ours')
if head[0x26] != 0x35 or head[0x28] != 0x07:
	no(f'type ${head[0x26]:02X} with RAM ${head[0x28]:02X}: $35 with $07 was expected. Without the battery the FXPak keeps no saved game')
if len(rom) != 1024 << head[0x27]:
	no(f'{len(rom)} bytes, but its head says {1024 << head[0x27]}')
if int.from_bytes(head[0x2E:0x30], 'little') != sum(rom) & 0xFFFF or head[0x2C] ^ head[0x2E] != 0xFF or head[0x2D] ^ head[0x2F] != 0xFF:
	no('the checksum is wrong')
if b'USBA' in rom:
	no('it contains the letters USBA, with which commands to the FXPak begin: it could not be sent over the cable')
found = rom[key.KEY:key.KEY + 8]
if kind == 'before' and found != key.EMPTY:
	no('the place for the key is not free')
if kind == 'after' and (key.firmware_crc(rom) != key.ENTRIES[key.CHOSEN][0] or key.ENTRIES[key.CHOSEN][1:] != (0, 0x2000)):
	no('it has no key, or a wrong one: the FXPak would write its card all the time')
P
}

rm -f "$finished"			# a run that stops must not leave the last one
look before "$game"
work=$finished.new
trap 'rm -f "$work"' EXIT
cp "$game" "$work"
python3 -B "$here/fxpak_key.py" "$work" > /dev/null
look after "$work"
[ "$({ cmp -l "$game" "$work" || true; } | awk '$1 < 32681 || $1 > 32688 { wrong++ } END { print wrong + 0, (NR > 0) }')" = "0 1" ] || { echo "$work differs from $game outside of the key" >&2; exit 1; }
mv "$work" "$finished"
rm -f "$game"				# there is one cartridge file, the finished one
echo "$finished"
