#!/usr/bin/env python3
# Cave Story for the SNES, by Ryuvern, 2027. Licence: GPLv3, see LICENCES.md
"""Do the size of the ROM, the chip's registers and the linker's map agree? And how full is each part? rom.py FOLDER, a folder of src/join/build.sh

A start that sets the registers in another way, or a part in another megabyte than the one its address shows, is a cartridge that starts and then shows
nonsense or nothing. So this reads from the finished file what the start writes to the registers (rom_seen, src/platform/boot.s), works out with them which place of
the file each address of the linker's map (link.cfg) is, and stops with exit 1 when another area lies there. The size in the header has to be the file's, and
each megabyte has to end with its own mark (src/platform/header.s). How much of the 8 MB the game may fill, budget.py says. Then it prints how full the megabytes, the areas and the parts of the game are."""
import importlib.util
import re
import sys
from fnmatch import fnmatch
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent.parent
MB = 1 << 20
SEEN = 7, 4, 5, 6	# which megabytes are at $C0, $D0, $E0, $F0
HEADER = 0x7FB0


def place(address, registers):
	"""Where in the file the processors find this address, or None where they find no ROM. registers: CXB, DXB, EXB, FXB."""
	bank, low = address >> 16, address & 0xFFFF
	if 0xC0 <= bank <= 0xFF:
		return (registers[bank - 0xC0 >> 4] & 7) * MB + (address & MB - 1)
	if bank & 0x40 or bank > 0xFF or low < 0x8000:
		return None
	number = (bank >> 6 & 2) + (bank >> 5 & 1)	# $00, $20, $80, $A0
	megabyte = registers[number] & 7 if registers[number] & 0x80 else number
	return megabyte * MB + (bank & 0x1F) * 0x8000 + (low & 0x7FFF)


def areas(text):
	"""(name, address, size, place in the file) of the areas that the linker writes into the file, in their order."""
	at, found = 0, []
	for name, start, size in re.findall(r"^\s*(\w+):\s+start = \$(\w+), size = \$(\w+), fill = yes, file = %O;", text[:text.index("SEGMENTS")], re.M):
		found.append((name, int(start, 16), int(size, 16), at))
		at += int(size, 16)
	return found


def problems(rom, config, labels):
	"""Sentences. labels: the linker's .lbl."""
	wrong, listed = [], areas(config)
	size, said = len(rom), 1024 << rom[HEADER + 0x27]
	if size != 8 * MB:
		return [f"the file has {size} bytes and not 8 MB"]
	if said != size:
		wrong.append(f"the header says {said // MB} MB, and the file has {size // MB}")
	total = sum(length for *_, length, _ in listed)
	if total != size:
		wrong.append(f"the areas of the linker's map have {total} bytes, and the file has {size}")
	found = list(set(re.findall(r"^al ([0-9A-F]{6}) \.rom_seen$", labels, re.M)))
	if len(found) != 1 or not 0x8000 <= int(found[0], 16) < 0xFFB0:
		return wrong + ["the linker's labels do not say where rom_seen is (src/platform/boot.s)"]
	at = int(found[0], 16) & 0x7FFF
	registers = tuple(rom[at:at + 4])
	if registers != SEEN:
		wrong.append(f"the start sets the registers to {', '.join(map(str, registers))}, and this ROM wants {', '.join(map(str, SEEN))}")
	other = {}
	for name, address, length, real in listed:
		seen = place(address, registers)
		if seen != real or place(address + length - 1, registers) != real + length - 1:
			other.setdefault((address >> 20, real // MB, None if seen is None else seen // MB), []).append((name, address, seen, real))
	for (_, lies, looked), names in other.items():
		name, address, seen, real = names[0]
		more = f" (and {len(names) - 1} more areas)" if len(names) > 1 else ""
		wrong.append(f"{name}{more} lies in megabyte {lies}, and at its address ${address:06X} the processors see " + ("no ROM" if looked is None else f"megabyte {looked}"
			+ (f", ${seen:06X} of the file instead of ${real:06X}" if looked == lies else "")))
	for n in range(size // MB):
		if rom[(n + 1) * MB - 16:(n + 1) * MB] != b"CAVE STORY ROM %d" % n:
			wrong.append(f"megabyte {n} does not end with its mark, \"CAVE STORY ROM {n}\"")
	return wrong


def used(link_map, config):
	"""{area: bytes in it}"""
	sizes = {name: int(size, 16) for name, size in re.findall(r"^(\w+)\s+[0-9A-F]{6}\s+[0-9A-F]{6}\s+([0-9A-F]{6})\s+[0-9A-F]{5}$", link_map, re.M)}
	loads = re.findall(r"^\s*(\w+):\s+load = (\w+)", config, re.M)
	return {name: sum(sizes.get(segment, 0) for segment, area in loads if area == name) for name, *_ in areas(config)}


def by_part(link_map, config):
	"""{part of the game: its bytes in the ROM}, by the object files (tools/names/parts.py says whose each is)."""
	spec = importlib.util.spec_from_file_location("parts", ROOT / "tools/names/parts.py")
	parts = importlib.util.module_from_spec(spec)
	sys.path.insert(0, str(ROOT / "tools/names"))		# it wants its neighbour
	spec.loader.exec_module(parts)
	in_rom = {name for name, *_ in areas(config)}
	in_rom = {segment for segment, area in re.findall(r"^\s*(\w+):\s+load = (\w+)", config, re.M) if area in in_rom}
	sums, owner = {}, None
	for line in link_map[:link_map.index("Segment list")].splitlines():
		if line and line[0] != " " and line.endswith(":"):
			name = line[:-1].split("(")[-1].rstrip(")").removesuffix(".o")
			owner = next(part for pattern, part in parts.OBJECT_PARTS if fnmatch(name, pattern))
		else:
			piece = re.match(r"    (\w+) +Offs=\w+ +Size=(\w+)", line)
			if piece and piece[1] in in_rom:
				sums[owner] = sums.get(owner, 0) + int(piece[2], 16)
	return sums


def table(rom, link_map, config):
	fill, listed = used(link_map, config), areas(config)
	kb = lambda n: f"{n / 1024:7,.1f}"
	print("megabyte   used KB  free KB  at        the areas with a free kilobyte and more, with how many of them are free")
	for n in range(len(rom) // MB):
		inside = [(name, size, address) for name, address, size, at in listed if at // MB == n and not name.startswith("MARK")]
		taken = sum(fill[name] for name, *_ in inside)
		says = f"${inside[0][2] >> 16:02X}-${inside[-1][2] + inside[-1][1] - 1 >> 16:02X}" if inside[0][2] < 1 << 24 else "not seen"
		rest = " ".join(f"{name} {(size - fill[name]) / 1024:.0f}" for name, size, _ in inside if size - fill[name] >= 1024)
		print(f"{n:5}     {kb(taken)}  {kb(sum(size for _, size, _ in inside) - taken)}  {says:8}  {rest}")
	sums = by_part(link_map, config)
	print(f"part       KB in the ROM, of {kb(sum(sums.values())).strip()}")
	for part, size in sorted(sums.items(), key=lambda pair: -pair[1]):
		print(f"{part:11}{kb(size)}")


def main():
	folder = Path(sys.argv[1])
	rom, link_map, config, labels = (folder / "game.sfc").read_bytes(), *((folder / name).read_text() for name in ("game.map", "link.cfg", "game.lbl"))
	wrong = problems(rom, config, labels)
	if wrong:
		print("THIS CARTRIDGE CANNOT RUN: size, registers and places of the ROM do not agree\n\t" + "\n\t".join(wrong))
		raise SystemExit(1)
	table(rom, link_map, config)


if __name__ == "__main__":
	if len(sys.argv) != 2:
		raise SystemExit(__doc__)
	main()
