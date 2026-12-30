#!/usr/bin/env python3
# Cave Story for the SNES, by Ryuvern, 2027. Licence: GPLv3, see LICENCES.md
"""Does a file call a routine near (jsr, jmp, a macro that does it) that lies in another bank? near_calls.py MAP [LISTINGS]

The assembler cuts the bank off such a call and the linker says nothing: the program jumps into the wrong place of its own bank. This reads the
linker's map (ld65 -m) and the listings beside the object files (ca65 -l), and stops with 1 when it finds one, with 2 when there was nothing to read.
A name that stands in no line of the listing is used by a macro, and counts as near when the assembler was not told that it is far. A file with code in two banks is
looked at line by line, also for its own routines: the segment that a line stands in says where it lies."""
import re
import sys
from pathlib import Path

NEAR = r"\b(jsr|jmp|brl|bra|bcc|bcs|beq|bne|bmi|bpl|bvc|bvs|per|CALL_NEAR)\s+\(?"
SAYS = re.compile(r"^\s*\.(global|globalzp|import|importzp|export|exportzp|proc|define|ifdef|ifndef|assert|undefine)\b|^\s*(NAME_OF|INSTEAD_OF)\b|^\s*;")
CODE = re.compile(r"^(ENGINE|ENGINE_DATA|WALK|BOSSES|BOSSDRAW|SPRITECODE|TYPES\d*|QUOTE|CODE\d*|DRAWCODE|DRAWLINES|LINECODE|GAMECODE|WEAPON\w*|POOL\w*|ACTS\d*|SCRIPT(?!BW$)\w*|UI\w*)$")


def main():
	if len(sys.argv) < 2:
		sys.exit(__doc__)
	text = Path(sys.argv[1]).read_text()
	folder = Path(sys.argv[2]) if len(sys.argv) > 2 else Path(sys.argv[1]).parent
	part = {name: body for name, body in re.findall(r"^(Modules list|Segment list|Exports list by name|Imports list):\n-+\n(.*?)(?=\n\n\n|\Z)", text, re.M | re.S)}
	start = {name: int(first, 16) for name, first in re.findall(r"^(\w+)\s+([0-9A-F]{6})\s+[0-9A-F]{6}\s+[0-9A-F]{6}", part["Segment list"], re.M)}
	banks, parts, module = {}, {}, None	# of each object file: the banks that its code lies in, and the bank of each segment
	for line in part["Modules list"].splitlines():
		if line and line[0] != " ":
			module = re.sub(r".*[(/]|[):]*$", "", line.rstrip(":"))
			banks.setdefault(module, set())
			parts.setdefault(module, {})
		elif found := re.match(r"\s+(\w+)\s+Offs=(\w+)\s+Size=(\w+)", line):
			if found[1] in start and int(found[3], 16) and CODE.match(found[1]):
				parts[module][found[1]] = (start[found[1]] + int(found[2], 16)) >> 16
				banks[module].add(parts[module][found[1]])
	where = [(int(first, 16), int(last, 16)) for name, first, last in re.findall(r"^(\w+)\s+([0-9A-F]{6})\s+([0-9A-F]{6})", part["Segment list"], re.M) if CODE.match(name)]
	value = {name: int(at, 16) for name, at, _ in re.findall(r"(\S+)\s+([0-9A-F]{6}) (R\w*)", part["Exports list by name"])}		# R: relative to a segment
	listings = {path.stem: path for path in sorted(folder.rglob("*.lst"))}
	lines, asked, wrong, name = {}, 0, [], None

	def rows_of(user):
		"""[(bank of the line's segment, or None when the map has no such segment of this file; text)], and {label: bank}"""
		stem = Path(user).stem
		if stem not in listings:
			sys.exit(f"no listing of {user} in {folder}")
		if user not in lines:
			rows, labels, segment = [], {}, "CODE"
			for row in listings[stem].read_text(errors="replace").splitlines():
				text = row[24:].partition(";")[0]
				if found := re.match(r'\s*\.segment\s+"(\w+)"', text):
					segment = found[1]
				bank = parts[user].get(segment)
				rows.append((bank, text))
				if (found := re.match(r"\s*([A-Za-z_]\w*):(?!=)", text)) and bank:
					labels[found[1]] = bank
			lines[user] = rows, labels
		return lines[user]

	for user, here in banks.items():	# its own routines
		if len(here) < 2 or Path(user).stem not in listings:
			continue
		rows, labels = rows_of(user)
		for bank, row in rows:
			if bank and (found := re.search(NEAR + r"([A-Za-z_]\w*)\b", row)) and labels.get(found[2], bank) != bank and not SAYS.match(row):
				wrong.append(f"{user} (bank ${bank:02X}): its own {found[2]} lies in bank ${labels[found[2]]:02X}: {row.strip()}")
	for line in part["Imports list"].splitlines():
		if found := re.match(r"^(\S+) \((\S+)\):$", line):
			name = found[1]
			continue
		user = line.split()[0] if line.strip() else None
		if not user or name not in value or name.startswith(("far_", "out_")):
			continue
		user = re.sub(r".*[(/]|\)$", "", user)
		at, here = value[name], banks.get(user, set())
		if not here or at < 0x200000 or not any(first <= at <= last for first, last in where):		# data
			continue
		asked += 1
		if here == {at >> 16}:
			continue
		every, _ = rows_of(user)
		rows = [(bank, row) for bank, row in every if re.search(rf"(?<![\w@]){re.escape(name)}\b", row) and not SAYS.match(row)]
		told = any(re.search(rf"^\s*\.(import|global)\b.*\b{re.escape(name)}\b[^,]*: *far|^\s*NAME_OF {re.escape(name)}, *FAR", row) for _, row in every)
		near = [row.strip() for bank, row in rows if re.search(NEAR + re.escape(name) + r"\b", row) and at >> 16 not in ({bank} if bank else here)]
		if near or not rows and not told and at >> 16 not in here:
			wrong.append(f"{user} (bank {'/'.join(f'${bank:02X}' for bank in sorted(here))}): {name} lies at ${at:06X}: {near[0] if near else 'used by a macro'}")
	for one in sorted(set(wrong)):
		print(one)
	print(f"near calls: {asked} names looked at, {len(set(wrong))} wrong")
	return 2 if not asked else 1 if wrong else 0


if __name__ == "__main__":
	sys.exit(main())
