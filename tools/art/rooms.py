# Cave Story for the SNES, by Ryuvern, 2027. Licence: GPLv3, see LICENCES.md
#
# Draws the rooms of the game from the original images: the reference that converted rooms are compared with, and pictures for
# looking at a place.
import numpy as np

import stages as S
from common import CLEAR, image
import cut

BLOCK = 16
BREAKABLE = 0x43					# drawn with the star block of NpcSym instead of the tileset's picture
CURRENTS = {0x80, 0x81, 0x82, 0x83, 0xA0, 0xA1, 0xA2, 0xA3}		# moving water or wind: eight frames from Caret, turned by its direction

# Objects that never move and are drawn into the blocks of the level behind them, because a line there wants more sprites than the console shows: room -> type of
# object -> its sprite, the picture (sheet, x, y, width, height), and how far its left and upper edge lie before the object's place. The object goes on
# without a picture. What stands before it stays a sprite; nothing may stand between it and the level
IN_LEVEL = {
	31: {196: ('SPR_MOTION_WALL', ('Stage/PrtRiver.pbm', 112, 64, 32, 16), 16, 8)},		# the rock below Ironhead's stream: ROWS
	65: {230: ('SPR_RED_FLOWERS_BLOOMING', ('Npc/NpcGuest.pbm', 96, 96, 48, 32), 40, 40), 239: ('SPR_MIMIGA_CAGE_FINAL', cut.CAGE, 24, 8)},	# the Doctor's flowers and cages
}
# Of these, objects that rush past all together: the row of blocks shows them from end to end, and layer 1, on which this room has nothing else, runs
# (src/backgrounds/backgrounds.s, frame_left). The row above it is never on our screen. room -> (type, row)
ROWS = {31: (196, 15)}
# Objects of IN_LEVEL that are there only until a flag is set: then the room begins without them (src/room/load.s, load_pictures)
UNTIL = {65: (239, 1273)}


# Blocks that the game never draws: they mark walls in the Main Artery and in the falling ending.
def hidden(stage, kind):
	return stage.id == 31 or stage.id == 71 and kind == 0x41


# One of the eight pictures of moving water. Kinds end in 0-3: left, up, right, down; the last two run backwards.
def current(kind, frame):
	turn = kind & 3
	return cut.original('SPR_WATER_CURRENT', 7 - frame if turn > 1 else frame, turn & 1)


# Is there no picture behind the level, and which colour is there instead?
def plain(stage):
	return stage.scroll in (3, 4, 8) or stage.background.lower() in ('bk0', '')


# A tileset as an array of 256 blocks of 16x16 colours. Blocks beyond the sheet are clear.
def tileset(name):
	src = image('Stage/Prt%s.pbm' % name)
	out = np.full((256, BLOCK, BLOCK), CLEAR, np.uint16)
	for n in range(256):
		y, x = n // 16 * BLOCK, n % 16 * BLOCK
		part = src[y:y + BLOCK, x:x + BLOCK]
		out[n, :part.shape[0], :part.shape[1]] = part
	return out


# The blocks of a stage as the game shows them, [block number, y, x], and which of them are drawn in front of the sprites.
def stage_blocks(stage, frame=0):
	out = tileset(stage.tileset)
	kinds = S.attributes(stage.tileset)
	for n in range(256):
		if hidden(stage, kinds[n]):
			out[n] = CLEAR
		elif kinds[n] in CURRENTS:
			out[n] = current(kinds[n], frame)
		elif kinds[n] == BREAKABLE:
			out[n] = cut.original('SPR_DESTROYABLE', 0, 0)
	return out, np.array([bool(k & 0x40) for k in kinds])


# The whole level layer of a stage. drawn_in: with the objects of IN_LEVEL, but not those types in `without`.
def level(stage, drawn_in=False, without=()):
	b = S.blocks(stage)
	pictures, front = stage_blocks(stage)
	h, w = b.shape
	before = np.repeat(np.repeat(front[b], BLOCK, 0), BLOCK, 1)		# what these blocks show lies over the objects
	out = pictures[b].transpose(0, 2, 1, 3).reshape(h * BLOCK, w * BLOCK)
	for thing in S.things(stage) if drawn_in else ():
		if thing.type in IN_LEVEL.get(stage.id, ()) and thing.type not in without:
			_, rectangle, left, up = IN_LEVEL[stage.id][thing.type]
			part = cut.frame_pixels(*rectangle)
			ys, xs = thing.y * BLOCK + 8 - up, [thing.x * BLOCK + 8 - left]		# the level's first pixel is 8 before the original's place 0
			if stage.id in ROWS:
				if thing.y != ROWS[stage.id][1]:
					continue
				xs = range(0, w * BLOCK, part.shape[1])
			for x in xs:
				here = out[ys:ys + part.shape[0], x:x + part.shape[1]]
				seen = (part != CLEAR) & ~(before[ys:ys + part.shape[0], x:x + part.shape[1]] & (here != CLEAR))
				here[seen] = part[seen]
	return out
