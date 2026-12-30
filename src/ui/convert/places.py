# Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
"""Where everything stands on the 256x224 screen, for the converter. A place that a comment calls the original's is one of its 320x240."""

SCREEN_W, SCREEN_H = 256, 224

# Text box, original at (38, 174) for the lower one
BOX_W, BOX_H = 244, 64
BOX_X = (SCREEN_W - BOX_W) // 2		# 6
BOX_LOW_Y = SCREEN_H - BOX_H - 4	# 156; the original leaves 2 lines below, we leave 4
BOX_HIGH_Y = 22						# the same as in the original
TEXT_X = BOX_X + 14					# 20: the grid of the text tiles starts here
TEXT_COLS = 28						# width of the text in tiles: 224 pixels
FACE_STEP = 56						# the text starts this much further right beside a face
LINE_H = 16
WINDOW_Y = 8						# the part of the box where text shows, from its top ...
WINDOW_H = 48						# ... and its height: three lines, and exactly a face
GLYPH_Y = 2							# first row of a letter's cell in its line

# Prompts above the box
YESNO_X, YESNO_Y = 168, 126			# original (216, 144): 30 lines above the box, as there
HAND_Y = 12							# the hand as in the original, from the corner of the picture. Its own begins at
HAND_YES, HAND_NO = -4, 37			# (-5, 10) and (36, 10), with an empty column and two empty rows that ours has not
ITEM_X, ITEM_Y = 88, 110			# original (120, 128): 46 lines above the box
LIST_PROMPT_Y = 108				# over the list of items the question shares its rows of the map with the items, which stand 4 lines below the grid
ITEM_W, ITEM_H = 76, 32

# Status display: the same numbers as in the original
STATUS_X, STATUS_Y = 16, 16
WEAPONS_X = STATUS_X + 65
NAME_Y = 80							# stage name, centred, inside two whole rows of tiles; the same line as in the original

# Boss bar
BOSS_X, BOSS_Y = 8, SCREEN_H - 20	# original (32, 220); the bar starts on a tile edge
BOSS_W = 198

# Film of the falling island: a window in a black screen, the original's at (80, 80)
FILM_X, FILM_Y = 48, 72
FILM_W, FILM_H = 160, 80
FILM_TREES = 120					# original 128

# Credits: where the room behind the list begins. The original has it at 160 of 320 and leaves everything in front of it plain dark blue, but for the list. A multiple of 8; 96 keeps
# the 160 points of the room that the original shows
CREDIT_EDGE = 96
