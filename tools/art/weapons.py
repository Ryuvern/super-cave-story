#!/usr/bin/env python3
# Cave Story for the SNES, by Ryuvern, 2027. Licence: GPLv3, see LICENCES.md
#
# The slot of the weapon when the weapon or its level changes while older shots still fly. In the original every shot flies on
# (it is an object of its own and draws its own picture). Here the slot holds 14 cells and the shots share eight changing colours.
# This works out which two weapons can be in memory together. The rule for the others is in src/sprites/weapon.s.
# Run: python3 tools/art/weapons.py
import cut
import fit
import palettes as P

# (weapon, level from 0) in the order of the numbers in sprites.idx.
ALL = [(w, i) for w, levels in fit.WEAPONS.items() for i in range(len(levels))]
FACE_CELLS, ITEM_CELLS = 9, 4			# a face, and an item with its background, while somebody talks


# {(palette, index): colour} of one weapon at one level.
def colours_of(weapon, level):
	for number, (_, at) in zip((0, 4, 5), P.common_layout()):
		if '%s %d' % (weapon, level + 1) in at:
			return {(number, i): c for c, i in at['%s %d' % (weapon, level + 1)].items()}
	raise KeyError(weapon)


def cells_of(weapon, level):
	return set().union(*(cut.cells_of(s) for s in fit.full(fit.WEAPONS[weapon][level])))


# Tiles that some weapons need together. Two that show the same picture share its tiles only when their colours have the same entries.
def tiles(*some):
	big, small, inside = set(), set(), set()
	for weapon, level in some:
		entries = {c: i for (_, i), c in colours_of(weapon, level).items()}
		for key in cells_of(weapon, level):
			known = all(c in entries or c & 0xFFFF in entries for c in P.np.unique(cut.CELLS[key]).tolist() if c != cut.CLEAR)
			a = P.indices(key, entries) if known else cut.CELLS[key]		# else an effect that is there without the weapon too: its entries never change
			(big if key[0] == 16 else small).add(a.tobytes())
			if key[0] == 16:
				inside |= {a[y:y + 8, x:x + 8].tobytes() for y in (0, 8) for x in (0, 8)}
	return len(big) * 4 + (len(small - inside) + 3) // 4 * 4


# Can shots of the old weapon keep their pictures and colours when the new one is loaded? (tiles fit, colours agree)
def together(old, new):
	a, b = colours_of(*old), colours_of(*new)
	return tiles(old, new) <= fit.weapon_slot(), all(b.get(k, c) == c for k, c in a.items())


# sprites/weapon_pairs.bin: for each old weapon and level (30) a byte for each new one: 1 = both stay.
def table():
	return bytes(all(together(old, new)) for old in ALL for new in ALL)


# Cells that shots in flight can keep while a face is up, without and with an item: the face takes the icons' cells first.
def cells_left():
	free = fit.weapon_slot() // 4 + fit.ICONS_SLOT // 4 - FACE_CELLS
	return free, free - ITEM_CELLS


if __name__ == '__main__':
	pairs = [(a, b) for a in ALL for b in ALL if a != b]
	fine = [p for p in pairs if all(together(*p))]
	print(len(fine), 'of', len(pairs), 'changes keep the old shots as they are; tiles too many in', sum(not together(*p)[0] for p in pairs), ', colours differ in', sum(not together(*p)[1] for p in pairs))
	print('level changes of one weapon that do not:', [(a[0], a[1] + 1, b[1] + 1) for a, b in pairs if a[0] == b[0] and (a, b) not in fine])
	print('cells left for shots beside a face, and beside a face and an item:', cells_left())
