# Cave Story for the SNES, by Ryuvern, 2027. Licence: GPLv3, see LICENCES.md
"""The parts of the game: where their files are, and how they are assembled. A new part gets an entry here."""
import os
from pathlib import Path
from reader import ROOT


class P:
	def __init__(self, folders, probe=(), look=(), gen=(), options=("-DSTEPS=60",), variants=None):
		self.folders = folders		# the first one that exists
		self.probe = probe		# include files that give all shared numbers of the part
		self.look = look		# parts whose include files it needs, in this order
		self.gen = gen			# folders with files made by programs
		self.options = options
		self.variants = variants or {}	# source -> list of (ending, options): files that are assembled more than once


HALVES = [("_0", ["-DHALF=0"]), ("_1", ["-DHALF=128"])]
# The parts as the joined game has them: src/join/build.sh copies them there, changes the copies and makes the files that programs make
CART = os.environ.get("NAMES_CART") or "build/join/cart"		# src/join/build.sh names its own folder
GAME = ("-DSTEPS=60", "-DPOOLS=1", "-DRESTING=1", "-DACTS_APART=1")		# the engine's switches in build.sh
INTERFACE = ("build/menus/gen",)
# The part of an object file of that game (src/join/build.sh), the first pattern that fits. A file of src/join belongs to the part whose names it gives
OBJECT_PARTS = [("save", "platform"), ("a_*", "sound"), ("e_pool*", "pools"), ("e_*", "engine"), ("x_*", "bosses"), ("q_*", "player"), ("w_*", "weapons"), ("m_*", "main"), ("r_*", "room"),
	("b_*", "backgrounds"), ("d_*", "draw"), ("u_*", "ui"), ("g_*", "ui"), ("c_*", "colour"), ("s_*", "script"), ("j_sprites", "draw"), ("j_draw*", "draw"), ("j_shot*", "weapons"),
	("j_engine*", "engine"), ("j_*", "main"), ("*", "platform")]

PARTS = {
	"platform": P([CART + "/src/platform"], probe=("platform.inc", "fx.inc", "lines.inc"), gen=("build/assets", CART + "/src/colour"), options=()),
	"sound": P([CART + "/src/sound"], probe=("platform.inc", "sound.inc"), look=("platform",), gen=("build/own/rom",), options=()),
	"engine": P([CART + "/src/engine"], probe=("engine.inc",), look=("pools",), options=GAME, variants={"after.s": HALVES, "objects.s": HALVES}),
	"pools": P([CART + "/src/pools"], probe=("pool.inc",), look=("engine", "draw"), gen=(CART + "/made",), options=GAME),
	"player": P([CART + "/src/player"], probe=("engine.inc", "player.inc"), look=("engine", "pools"), options=GAME,
		variants={"act.s": [("_dry", ["-DWET=0"]), ("_wet", ["-DWET=1"])]}),
	"weapons": P(["src/weapons"], probe=("shot.inc",), look=("engine", "pools"), gen=(CART + "/weapons",), options=GAME,
		variants={"act.s": [("_%d" % q, ["-DQUARTER=%d" % (64 * q)]) for q in range(4)]}),
	"script": P([CART + "/src/script"], probe=("script.inc",), look=("ui", "platform"), gen=INTERFACE + ("build/room/data",), options=()),
	"ui": P([CART + "/src/ui"], probe=("menu.inc",), look=("platform", "colour", "backgrounds"), gen=INTERFACE, options=()),
	"colour": P([CART + "/src/colour"], probe=("platform.inc", "colour.inc"), look=("platform",)),
	"backgrounds": P([CART + "/back"], probe=("platform.inc", "fx.inc", "backgrounds.inc"), look=("platform", "colour"), gen=("src/backgrounds",)),	# backgrounds.inc takes its channels from fx.inc
	"bosses": P([CART + "/src/bosses"], probe=("bosses.inc",), look=("engine", "pools", "platform", "ui"), gen=(CART + "/bosses",), options=GAME),
	"draw": P([CART + "/src/drawing"], probe=("draw.inc",), look=("platform",)),
	"room": P([CART + "/src/room"], look=("engine", "platform"), gen=(CART + "/pack", "build/room/data")),
	"main": P([CART + "/src/main"], look=("engine", "platform")),
	"join": P(["src/join"], look=("engine", "pools", "platform", "draw", "ui"), gen=(CART + "/made", CART + "/bosses")),
}


def folder_of(name, given=None):
	if given and name in given:
		return Path(given[name]).resolve()
	found = [(ROOT / f).resolve() for f in PARTS[name].folders if (ROOT / f).is_dir()]
	return found[0] if found else None


def files_of(folder):
	return sorted(f for f in folder.rglob("*") if f.suffix in (".s", ".inc"))


def search_of(name, folders):
	"""Folders for .include: its own, those of the parts it stands on, what programs made."""
	p = PARTS[name]
	those = [n for n in (name,) + tuple(p.look) if folders.get(n)]
	out = [folders[n] for n in those]		# before what programs made: there may be older copies of a part's files among it
	for n in those:
		home = (ROOT / PARTS[n].folders[0]).resolve().parents[1]
		for g in PARTS[n].gen:
			out += [f for f in dict.fromkeys((home / g, ROOT / g)) if f.is_dir()]
	return out + [ROOT / "src"]			# names.inc
