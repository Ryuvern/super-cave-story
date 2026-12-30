# Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
"""The pictures of shots, effects and damage numbers: which cells of tools/art make each of them. For src/sprites/small.py, which turns them into code.

all_parts(FOLDER) reads FOLDER/pictures.txt and pictures.inc (make_tables.py) and what tools/art made.
A picture of the original is a rectangle on a sheet; the pictures of tools/art are cut from the same sheets, some with less empty space around
them. The one is taken that shows all pixels of the rectangle; parts of one that lie outside of it are left out.
"""
import os
import struct
import sys
from pathlib import Path

import numpy as np

ROOT = Path(__file__).resolve().parent.parent.parent
sys.path[:0] = [str(ROOT / "tools/art"), str(ROOT / "tools/original")]
sys.dont_write_bytecode = True
ART = Path(os.environ.get("ART", ROOT / "build/room/art")) / "sprites"		# the art that the game has
SHEETS = {"shot": "Bullet.pbm", "effect": "Caret.pbm", "player": "MyChar.pbm", "number": "TextBox.pbm"}
FLIP_X, FLIP_Y = 0x4000, 0x8000
GENERAL, STAR = 0, "SPR_STAR_SOLID"
DIGITS = {"MINUS": ((40, 48), 64), "PLUS": ((32, 48), 56)}		# the sign's place on the sheet, the line of its ten digits
NEVER = {"SPR_MARKER"}


def frames_of_art():
	"""[(sprite, sheet, x, y, w, h, use, parts)], parts: (x, y, size, cell, flips)"""
	from common import sprite_table
	table = {sprite.id: sprite for sprite in sprite_table()}
	data, pointers = (ART / "frames.bin").read_bytes(), (ART / "pointers.bin").read_bytes()
	index = (ART / "sprites.idx").read_bytes()
	found = []
	for number, first, _, frames, ways, _palette, use in struct.iter_unpack("<HHHBBBB", index):
		sprite = table[number]
		if sprite.sheet not in SHEETS.values():
			continue
		for frame in range(min(frames, len(sprite.frames))):
			for way in range(min(ways, len(sprite.frames[frame]))):
				at, = struct.unpack_from("<I", pointers, 4 * (first + frame * ways + way))
				large, small, w, h = struct.unpack_from("<4B", data, at)
				large &= 127
				parts = []
				for part in range(large + small):
					x, y, word = struct.unpack_from("<hhH", data, at + 4 + 6 * part)
					parts.append((x, y, 16 if part < large else 8, word & 0x3FFF, word & 0xC000))
				place = sprite.frames[frame][way]
				found.append((sprite.name, sprite.sheet, place.x, place.y, w, h, use, parts))
	return found


def cell_pixels(word, flips, size):
	"""Which pixels of a cell are not empty."""
	name, length = ("cells16.chr", 128) if size == 16 else ("cells8.chr", 32)
	data = (ART / name).read_bytes()
	at = (word & 0xFFF) * length
	tiles = [np.frombuffer(data[at + 32 * tile:at + 32 * tile + 32], np.uint8) for tile in range(length // 32)]
	bits = [np.unpackbits(tile[0:16].reshape(8, 2) | tile[16:32].reshape(8, 2), axis=1).reshape(8, 2, 8).any(1) for tile in tiles]
	picture = bits[0] if size == 8 else np.block([[bits[0], bits[1]], [bits[2], bits[3]]])
	return picture[::-1 if flips & FLIP_Y else 1, ::-1 if flips & FLIP_X else 1]


def shown(parts, width, height):
	"""The pixels that parts at these places fill in a rectangle, and how many lie outside."""
	area = np.zeros((height + 128, width + 128), bool)
	for x, y, size, word, flips in parts:
		area[y + 64:y + 64 + size, x + 64:x + 64 + size] |= cell_pixels(word, flips, size)
	inside = area[64:64 + height, 64:64 + width].copy()
	return inside, int(area.sum() - inside.sum())


def find(art, sheet, rectangle, use=None):
	"""The parts for a rectangle of the original, from its corner on, and the art's picture they come from."""
	from common import CLEAR, image
	left, top, right, bottom = rectangle
	picture = image(sheet)
	wanted = (picture[top:bottom, left:right] & CLEAR) == 0
	wanted = np.pad(wanted, ((0, bottom - top - wanted.shape[0]), (0, right - left - wanted.shape[1])))
	if not wanted.any():
		return [], None
	best = None
	for name, its_sheet, x, y, w, h, its_use, parts in art:
		if its_sheet != sheet or name in NEVER or use is not None and its_use not in (GENERAL, use) or x + w <= left or x >= right or y + h <= top or y >= bottom:
			continue
		moved = [(px + x - left, py + y - top, size, word, flips) for px, py, size, word, flips in parts]
		inside, outside = shown(moved, right - left, bottom - top)
		if outside:		# only what belongs to this rectangle
			moved = [part for part in moved if shown([part], right - left, bottom - top)[0].any()]
			inside, outside = shown(moved, right - left, bottom - top)
		wrong = int((inside != wanted).sum()) + outside
		if best is None or (wrong, len(moved)) < best[0]:
			best = (wrong, len(moved)), moved, name, its_use
	return (best[1], best) if best else ([], None)


def crop(sheet, rectangle):
	from common import CLEAR, image
	left, top, right, bottom = rectangle
	picture = image(sheet)[max(top, 0):bottom, max(left, 0):right].astype(int)
	return np.where(picture & CLEAR, -1, picture)


def like(sheet, rectangle, known):
	"""Another picture that looks the same, perhaps turned over: (its number, flips)"""
	wanted = crop(sheet, rectangle)
	for number, (other_sheet, other) in known.items():
		picture = crop(other_sheet, other)
		if picture.shape == wanted.shape:
			for flips in (0, FLIP_X, FLIP_Y, FLIP_X | FLIP_Y):
				if (picture[::-1 if flips & FLIP_Y else 1, ::-1 if flips & FLIP_X else 1] == wanted).all():
					return number, flips
	return None


def good(best):
	return best and best[0][0] <= 3		# up to 3 pixels: tools/art cut an empty line away


def all_parts(folder):
	"""{picture: (view, {use: [(x, y, size, cell, flips), ...]})} from the corner of its rectangle on, and those that tools/art does not have."""
	art = frames_of_art()
	lines = [line.split() for line in (folder / "pictures.txt").read_text().splitlines()]
	places = {int(number): (SHEETS[sheet], tuple(map(int, rectangle))) for number, sheet, *rectangle in lines if rectangle}
	places = {number: place for number, place in places.items() if place[1][2] > place[1][0] and place[1][3] > place[1][1] and (crop(*place) >= 0).any()}
	views, uses = {}, {}
	for line in (folder / "picture_uses.txt").read_text().splitlines():
		number, x, y, needs = line.split()
		views[int(number)], uses[int(number)] = (int(x), int(y)), tuple(map(int, needs.split(",")))
	found, missing = {}, []
	for number, place in places.items():
		of_use = {}
		for use in uses[number]:
			parts, best = find(art, *place, use)
			if not good(best):
				parts, best = find(art, *place)		# another weapon's, which has the same colours
			if good(best):
				of_use[use] = parts
		if of_use:
			found[number] = of_use
	for number, place in places.items():
		if number in found:
			continue
		same = like(*place, {other: places[other] for other in found})
		if not same:
			missing.append(number)
			continue
		width, height = place[1][2] - place[1][0], place[1][3] - place[1][1]
		found[number] = {use: [(width - x - size if same[1] & FLIP_X else x, height - y - size if same[1] & FLIP_Y else y, size, cell, flips ^ same[1])
			for x, y, size, cell, flips in parts] for use, parts in found[same[0]].items()}
	return found, missing, places, views, art
