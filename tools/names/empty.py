#!/usr/bin/env python3
# Cave Story for the SNES, by Ryuvern, 2027. Licence: GPLv3, see LICENCES.md
"""Makes the empty routines and variables out of src/names.inc: empty.py [folder, default build/names]

	empty.s		one block for each name of the table, for reading
	names.lib	the same, assembled, one module for each name

Put names.lib LAST in the linker's line. The linker takes a module out of it only when nothing else gives the name: as soon as a
file that has it is linked, that one is used, and no line changes. check.py --map FILE.map says which ones a program took from here.

An empty routine gives the answer that the table names (carry, A) and returns with the right RTS or RTL. A variable is a few bytes of
its own. For a name that its part has only as a number in an include file (p_hp, view_x) the module hands over this address, so there is
no second place. An old name that means the same as a new one (INSTEAD_OF ..., same) is handed over too."""
import argparse, subprocess, sys
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path
from check import TABLE, Check
from parts import PARTS, folder_of, search_of
from reader import CC65, ROOT

ANSWERS = {"": "", "C0": "\tclc\n", "C1": "\tsec\n", "A0": "\tlda #0\n"}


def block(row, number, there, segments):
	"""The lines for one name."""
	size = " : far" if row.size else ""
	head = ".if WHICH = %d\t\t; %s, of %s%s\n" % (number, row.how, row.owner, ". " + row.note if row.note else "")
	if there == "number":
		return head + "".join('.include "%s"\n' % i for i in PARTS[row.owner].probe) + ".export %s%s\n.endif\n" % (row.name, size)
	body = '.export %s%s\n.segment "%s"%s\n%s:' % (row.name, size, segments[row.how], " : far" if row.how == "CART" else "", row.name)
	if row.how in ("FAR", "NEAR"):
		body += "\n" + ANSWERS[row.more] + ("\trtl\n" if row.how == "FAR" else "\trts\n")
	else:
		body += "\t.res %d\n" % row.bytes
	return head + body + ".endif\n"


def make(out, folders, table=TABLE, segments=None):
	"""(number of modules, complaints)"""
	segments = dict({"FAR": "CODE1", "NEAR": "ENGINE", "CHIP": "GAMEIRAM", "CART": "BWREST", "ROM": "CODE1"}, **(segments or {}))
	c = Check(folders, table)
	rows = list(c.names.values())
	if not rows:
		return 0, ["The table is empty"]
	out.mkdir(parents=True, exist_ok=True)
	source, library, modules = out / "empty.s", out / "names.lib", out / "modules"
	aliases = [r for r in c.instead.values() if r.same]
	there = {r.name: c.owner_there(r) if r.owner in PARTS else None for r in rows}
	source.write_text("; Made by tools/names/empty.py out of src/names.inc. WHICH = the number of the name\n.p816\n.a16\n.i16\n.smart -\n\n"
		+ "\n".join(block(r, n, there[r.name], segments) for n, r in enumerate(rows, 1))
		+ "\n" + "\n".join(".if WHICH = %d\t\t; the old name of %s\n.import %s\n.export %s := %s\n.endif\n" % (n, r.new, r.new, r.name, r.new)
			for n, r in enumerate(aliases, len(rows) + 1)))
	modules.mkdir(exist_ok=True)
	for old in modules.glob("*.o"):
		old.unlink()
	def one(numbered):
		n, r = numbered
		command = [str(CC65 / "ca65"), "-W", "0", "-DWHICH=%d" % n, "-o", str(modules / (r.name + ".o"))]
		if there.get(r.name) == "number":
			command += PARTS[r.owner].options
			for f in search_of(r.owner, folders):
				command += ["-I", str(f), "--bin-include-dir", str(f)]
		done = subprocess.run(command + [str(source)], capture_output=True, text=True)
		return [] if done.returncode == 0 else ["%s: %s" % (r.name, l) for l in (done.stdout + done.stderr).splitlines() if "Error" in l][:2] or [r.name + ": ca65 failed"]
	with ThreadPoolExecutor(3) as pool:
		complaints = [l for said in pool.map(one, enumerate(rows + aliases, 1)) for l in said]
	library.unlink(missing_ok=True)
	made = sorted(modules.glob("*.o"))
	if made:
		subprocess.run([str(CC65 / "ar65"), "r", str(library)] + [str(m) for m in made], check=True)
	return len(made), complaints


def main():
	a = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
	a.add_argument("out", nargs="?", type=Path, default=ROOT / "build/names")
	a.add_argument("--part", action="append", default=[], help="NAME=FOLDER")
	a.add_argument("--names", type=Path, default=TABLE)
	a.add_argument("--segment", action="append", default=[], help="FAR=CODE2, NEAR=, CHIP=, CART=, ROM=: where the empty ones go")
	o = a.parse_args()
	given = dict(p.split("=", 1) for p in o.part)
	number, complaints = make(o.out, {n: folder_of(n, given) for n in PARTS}, o.names, dict(s.split("=", 1) for s in o.segment))
	for l in complaints:
		print(l)
	print("%d names in %s" % (number, o.out / "names.lib"))
	return 1 if complaints or not number else 0


if __name__ == "__main__":
	sys.exit(main())
