#!/usr/bin/env python3
# Cave Story for the SNES, by Ryuvern, 2027. Licence: GPLv3, see LICENCES.md
"""Which build is this? Its id and its date, for the cartridge's header and for the page behind SELECT (src/platform/header.s).

	stamp.py		prints the options for ca65: -DSTAMP_COMMIT=0x4F3A2B1C -DSTAMP_DATE=0x20270305 -DSTAMP_CHANGED=0
	stamp.py --version FILE	writes the number that the options show ("SNES Version 1.0"), as text for ca65: src/ui/options.s
	stamp.py --agree FILE	a finished cartridge: the number that the options show, the one in src/VERSION and the header's stamp say the same, or it ends with 1

The file RELEASE names the build that was released: the name of the version, the id of that build (eight hexadecimal digits) and its date, and one sum over the sources
(MADE_OF). While the sources are the ones of that sum, the cartridge says exactly this, also inside a Git repository: it is that build, byte for byte.
With other sources the id is a commit: the newest one of this branch that changed something the cartridge is made of (MADE_OF), so that a change of the README leaves the
cartridge's bytes alone. STAMP_CHANGED = 1 ("+" instead of a space): something of that was changed since and is not committed. Without Git it is RELEASE's id with "+". STAMP=4f3a2b1c:2027-03-05 in the
environment goes before all of them.

The number of the version stands in src/VERSION and nowhere else. The options show it plain only in the version itself: RELEASE names it V and the number without its
point, and its sources are without a change, so there is no "+" in the header either. Every other build is one in between and shows it with "+" behind it. A name of that form with another
number stops the build, and so does the number of a version that has its tag already, from other sources than the tag's."""
import hashlib
import os
import re
import subprocess
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent.parent
MADE_OF = ("src", "music", "sound", "sfx", "tools/analyse_channels.py", "tools/art", "tools/colour", "tools/convert", "tools/data", "tools/names", "tools/original", "tools/resting", "tools/soundchip")
STAMP_BYTES = 32			# header.s
VERSION = "src/VERSION"
RELEASE = "RELEASE"			# the build that was released; "-" as its name: that build was no version
SHOWN, SHOWN_MOST = b"SNES Version ", 19	# what the options show in front of the number (the heading "= SNES Version =" in the credits has none behind it), and the bytes that all of it has in the cartridge (options.s: VERSION_BYTES)


def git(*words):
	try:
		return subprocess.run(["git", "-C", ROOT, *words], capture_output=True, text=True, check=True).stdout.strip()
	except (OSError, subprocess.CalledProcessError):
		return ""


def commit_of(which="HEAD"):
	"""(commit, date) of the newest commit up to that one that changed something of the cartridge, or None"""
	paths = [path for path in MADE_OF if (ROOT / path).exists()]
	found = re.fullmatch(r"([0-9a-f]{8})[0-9a-f]{32} (\d{4}-\d\d-\d\d)", git("log", "-1", "--first-parent", "-m", "--no-patch", "--format=%H %cs", which, "--", *paths))
	return found and (found[1], found[2])


def from_git():
	"""(commit, date, changed), or None without Git. A program that only stands in for it has no such answer."""
	found = commit_of()
	return found and (*found, bool(git("status", "--porcelain", "--", *[path for path in MADE_OF if (ROOT / path).exists()])))


def sources(root=ROOT):
	"""One sum over everything the cartridge is made of, for a machine that cannot ask Git whether something has changed."""
	total = hashlib.sha256()
	for path in MADE_OF:
		place = root / path
		for file in sorted(place.rglob("*")) if place.is_dir() else [place]:
			if file.is_file() and "__pycache__" not in file.parts and "build" not in file.relative_to(root).parts:
				total.update(f"{file.relative_to(root)} {file.stat().st_size}\n".encode() + file.read_bytes())
	return total.hexdigest()


def released():
	"""(name or "", id, date, changed) of the build that RELEASE names, or None"""
	file = ROOT / RELEASE
	if not file.exists():
		return None
	found = re.fullmatch(r"([A-Z0-9]{1,8}|-) ([0-9a-f]{8}) (\d{4}-\d\d-\d\d) ([0-9a-f]{64})", file.read_text().strip())
	if not found:
		raise SystemExit(f"{file} has another form than NAME ID DATE SUM")
	return found[1].strip("-"), found[2], found[3], found[4] != sources()


def stamp():
	given = os.environ.get("STAMP")
	if given:
		found = re.fullmatch(r"([0-9a-f]{8}):(\d{4}-\d\d-\d\d)(\+?)", given)
		if not found:
			raise SystemExit(f"STAMP={given}: it looks like 4f3a2b1c:2027-03-05, with + behind it when something was changed")
		return found[1], found[2], bool(found[3])
	copy = released()
	if copy and not copy[3]:		# also inside a Git repository: it is still this build, byte for byte
		return copy[1:]
	return from_git() or (copy[1:] if copy else None)


def version():
	"""The number in src/VERSION"""
	file = ROOT / VERSION
	number = file.read_text().strip() if file.exists() else ""
	if not re.fullmatch(r"(0|[1-9]\d?)\.(0|[1-9]\d?)", number):
		raise SystemExit(f"{VERSION} says {number!r}: it has to be a number like 1.1 or 1.10")
	return number


def name_of(number):
	"""1.1 -> V11, 1.10 -> V110"""
	return "V" + number.replace(".", "")


def since_the_tag(number):
	"""The files of the cartridge that are others in this commit than where the number's tag stands: [] without such a tag, and without Git"""
	if os.environ.get("STAMP"):
		return []
	return git("diff", "--name-only", f"refs/tags/v{number}", "HEAD", "--", *[path for path in MADE_OF if (ROOT / path).exists()]).splitlines()


def given_name():
	"""The name of this version, or nothing. It never says another number than src/VERSION."""
	copy = released()
	given = copy[0] if copy and not copy[3] else ""
	if re.fullmatch(r"V\d+", given) and given != name_of(version()):
		raise SystemExit(f"{RELEASE} names the version {given}, but {VERSION} says {version()}, and that is {name_of(version())}")
	if re.fullmatch(r"V\d+", given) and (others := since_the_tag(version())):
		raise SystemExit(f"{RELEASE} names the version {given}, but the tag v{version()} is on other sources ({others[0]}{f' and {len(others) - 1} more' if others[1:] else ''}). Two cartridges must not have one number: raise the one in {VERSION}, or build the commit that has the tag")
	return given


def version_shown():
	"""(number, "" or "+"): what the options show"""
	number, found = version(), stamp()
	named = given_name() == name_of(number)
	if named and not (found and not found[2]):
		print(f"stamp.py: this is not quite version {number}: " + ("something is changed" if found else "nobody knows which build it is") + f". It shows {number}+", file=sys.stderr)
	return number, "" if named and found and not found[2] else "+"


def version_name():
	"""The options for the name of a version, or nothing"""
	given = given_name()
	letters = given.ljust(8).encode().hex()
	return f" -DSTAMP_NAME_A=0x{letters[:8]} -DSTAMP_NAME_B=0x{letters[8:]}" if given else ""


def place_of_number(content):
	"""Where the text of the options stands in a cartridge: "SNES Version " with a digit behind it. -1: nowhere"""
	places = [found.start() for found in re.finditer(re.escape(SHOWN) + rb"(?=\d)", content)]
	if len(places) > 1:
		raise SystemExit("the number of the version is there twice")
	return places[0] if places else -1


def shown_in(content):
	"""(the stamp's text without the spaces at its end, what the options show behind "SNES Version ") of a cartridge"""
	places = [content.find(b"BUILD ", 0, 0x8000), place_of_number(content)]
	if min(places) < 0:
		raise SystemExit("the cartridge has not one stamp and one number of a version")
	built, shown = (content[at:at + most].split(b"\0")[0].decode("ascii") for at, most in zip(places, (STAMP_BYTES, SHOWN_MOST)))
	return built[6:].rstrip(), shown[len(SHOWN):]


def agree(content):
	"""What the cartridge says of itself against src/VERSION: nothing, or what is wrong"""
	number = version()
	built, shown = shown_in(content)
	title_plus = content[0x7FC0 + 15:0x7FC0 + 16] == b"+"		# CAVE STORY 0305+4F3A2
	words = built.split()
	is_version = words[1:] == [name_of(number)] and not words[0].endswith("+") and not title_plus
	wanted = number if is_version else number + "+"
	if shown != wanted:
		return f"the options show {shown}, but {VERSION} says {number} and the stamp {built}: it has to be {wanted}"
	if words and words[0].endswith("+") != title_plus:
		return f"the header's title and its text {built} do not say the same about changes"
	return ""


def main():
	if sys.argv[1:2] == ["--agree"] and len(sys.argv) == 3:
		if wrong := agree(Path(sys.argv[2]).read_bytes()):
			raise SystemExit(f"stamp.py: {wrong}")
	elif sys.argv[1:2] == ["--version"] and len(sys.argv) == 3:
		number, plus = version_shown()
		file = Path(sys.argv[2])
		text = f'; Made by src/join/stamp.py from {VERSION}\n\t.define VERSION_NUMBER "{number}"\n\t.define VERSION_PLUS "{plus}"\n'
		if not file.exists() or file.read_text() != text:
			file.write_text(text)
	elif not sys.argv[1:]:
		found = stamp()
		if found:
			print(f"-DSTAMP_COMMIT=0x{found[0].upper()} -DSTAMP_DATE=0x{found[1].replace('-', '')} -DSTAMP_CHANGED={int(found[2])}" + version_name())
		else:
			print("stamp.py: no Git and no RELEASE: this cartridge does not say which build it is", file=sys.stderr)
	else:
		raise SystemExit(__doc__)


if __name__ == "__main__":
	main()
