# Cave Story for the SNES, by Ryuvern, 2027. Licence: GPLv3, see LICENCES.md
#
# Places on the original's sheets, from the listings of the original program (tools/original/listing.py): the sprites for which NXEngine's table
# names other rectangles, and the ones it does not have at all. The original counts.
#
# A rectangle is (x, y, w, h). A sprite has one list of frames, or one to the right and one to the left; a single list for a sprite that has two
# ways in the table stands for both.
SYM, GUEST = 'Npc/NpcSym.pbm', 'Npc/NpcGuest.pbm'
CARET, SHOTS = 'Caret.pbm', 'Bullet.pbm'


# Frames side by side.
def row(w, h, y, *left):
	return [(x, y, w, h) for x in left]


# Two rows that differ in their height on the sheet only: to the right, to the left.
def rows(w, h, right, left, *x):
	return row(w, h, right, *x), row(w, h, left, *x)


BALROG = 0, 40, 80, 120, 160, 200, 240, 280, 80, 0, 0, 40, 0, 160, 200, 80, 120, 120		# 16 and 17: the other picture of his shaking
STANDS = 0, 1, 2, 3, 4, 5, 6, 7, 10, 12														# these frames lie in the upper half of his sheet


def balrog(first, second):
	return [(x, first if f in STANDS else second, 40, 24) for f, x in enumerate(BALROG)]


# Sprites of NXEngine's table with the original's rectangles.
EXACT = {
	# effects and what lies around
	'SPR_MISSILEHITSMOKE': row(16, 16, 128, 16, 32, 48, 64, 80, 0) + [(80, 48, 16, 16)],		# frames 5 and 6: how the smoke of a missile begins
	'SPR_FISHY': row(16, 16, 32, 0, 16, 32, 48),
	'SPR_ZZZZ': [(32, 64, 8, 8), (32, 72, 8, 8)] + [(40, 64, 8, 8), (40, 72, 8, 8)] * 2 + [(40, 64, 8, 8)],
	'SPR_CHALKBOARD': (row(40, 32, 80, 168), row(40, 32, 80, 128)),
	'SPR_SIGNPOST': row(16, 16, 64, 192, 208),
	'SPR_LARGEDOOR': (row(16, 24, 112, 112), row(16, 24, 112, 96)),
	'SPR_LARGEDOOR_FRAME': row(32, 52, 136, 96),
	'SPR_FLOWERS_PENS1': rows(48, 16, 112, 96, 144),
	'SPR_LAVA_DRIP': [(85, 0, 9, 16)] + row(8, 16, 0, 104, 112, 120) + [(95, 0, 9, 16)],
	# Quote's shots
	'SPR_SHOT_FIREBALL1': rows(16, 16, 16, 0, 128, 144, 160, 176),
	'SPR_SHOT_FIREBALL23': row(16, 16, 16, 192, 208, 224),
	'SPR_SHOT_MGUN_L2': (row(16, 16, 16, 96), row(16, 16, 16, 64)),
	'SPR_SHOT_MGUN_L2V': (row(16, 16, 16, 80), row(16, 16, 16, 112)),							# upwards, downwards
	'SPR_SHOT_MGUN_L3TAILV': ([(x, y, 16, 8) for x in (176, 192) for y in (32, 40)], [(208, 32, 16, 8), (208, 40, 16, 8), (224, 32, 8, 8), (224, 40, 8, 8)]),
	'SPR_SHOT_NEMESIS_L1_V': (row(16, 32, 112, 32, 48), row(16, 32, 112, 96, 112)),
	# enemies and their shots
	'SPR_JELLY': rows(16, 16, 80, 64, 208, 224, 240, 256),
	'SPR_MANNAN_SHOT': rows(16, 24, 120, 96, 192, 208, 224),
	'SPR_FROG': rows(32, 32, 144, 112, 0, 32, 64),
	'SPR_CROW': rows(32, 32, 112, 80, 96, 128, 160, 192, 224),
	'SPR_SKULLSTEP_FOOT': (row(24, 16, 128, 48, 72), row(24, 16, 128, 0, 24)),
	'SPR_ARMADILLO': rows(32, 16, 16, 0, 224, 256, 288),
	'SPR_SKELETON': rows(32, 32, 64, 32, 256, 288),
	'SPR_SKELETON_SHOT': row(16, 16, 32, 48, 64, 80, 96),
	'SPR_GAUDI_ARMORED_SHOT': (row(16, 16, 80, 120, 136, 152), row(16, 16, 80, 152, 136, 120)),
	'SPR_BUTE_ARCHER': rows(24, 24, 56, 32, 0, 24, 48, 72, 96, 120, 144),
	'SPR_IKACHAN': row(16, 16, 16, 0, 16, 32),
	# bosses
	'SPR_BALROG': (balrog(24, 72), balrog(0, 48)),
	'SPR_OMG_BULLET_NORMAL': row(16, 16, 88, 288, 304),
	'SPR_OMG_BULLET_HARD': row(16, 16, 104, 288, 304),
	'SPR_IRONH_SHOT': row(16, 24, 48, 208, 224, 240),
	'SPR_IRONH_FISHY': row(16, 16, 0, 0, 16, 32, 48) + row(16, 16, 16, 0, 16),
	# people and animals
	'SPR_PUPPY_ASLEEP': rows(16, 16, 160, 144, 144),
	'SPR_NUMAHACHI': row(32, 40, 112, 256, 288),
	'SPR_MIMIGA_SLEEPING': row(16, 16, 32, 48),
	'SPR_CURLY_COLLAPSED': (row(16, 16, 96, 208, 192), row(16, 16, 96, 144, 144)),
	'SPR_DOCTOR': row(24, 32, 128, 0, 24, 48),
	'SPR_PROFESSOR_BOOSTER': tuple(row(16, 16, y, 224, 240, 256, 224, 272, 224, 288) + [(304, 16, 16, 16), (304, 0, 16, 16)] for y in (16, 0)),
	'SPR_SKY_DRAGON': row(40, 40, 152, 160, 200) + row(40, 40, 112, 240, 280) + row(40, 40, 152, 240, 280),		# 4 and 5: 2 and 3 with the mask
}
# Sprites whose pictures the original takes from another sheet than NXEngine's: (sheet, places).
ELSEWHERE = {
	'SPR_WHIMSICAL_STAR': ('MyChar.pbm', [(192, y, 8, 8) for y in (0, 8, 16)]),
	'SPR_BALROG_CAST': (GUEST, [(280, 152, 40, 24), (280, 128, 40, 24)]),
}
# Frames that come after the table's last one: (right, left). A fifth and a sixth number: the point at which it is drawn, when it does not stand
# with its middle on that of the first frame.
ADDED = {
	'SPR_MISERY': [((208, 80, 16, 16), (208, 64, 16, 16))],			# frame 8: type 82 in state 50, the scene in Ring3
	'SPR_CRITTER_SHOT': [((104, 96, 8, 8), (104, 96, 8, 8))],			# frame 1: type 148 changes between two pictures
	'SPR_SUE_FRENZIED': [((208, 48, 16, 16, -8, -13), (208, 32, 16, 16, -8, -13))],	# frame 12: type 284 shows her as she was, small
}
# Rectangles that lie a pixel beside the picture, or miss its last lines or columns: new places and new size.
MOVED = {
	'SPR_SMOKE_CLOUD': {(49, 0): (48, 0), (113, 0): (112, 0)}, 'SPR_SPIKE_SMALL': {(288, 199): (288, 200), (303, 200): (304, 200)},
	'SPR_MOTION_WALL': {(112, 79): (112, 80)}, 'SPR_GIANT_JELLY': {(272, 23): (272, 24), (272, 97): (272, 96)},
}
GROWN = {'SPR_GIANT_JELLY': (48, 24), 'SPR_MOTORBIKE_BROKEN': (64, 16), 'SPR_INTRO_DOCTOR': (16, 32), 'SPR_BALROG_MEDIC': (34, 25), 'SPR_CORE_GHOSTIE': (24, 16),
	'SPR_LIGHTNING': (16, 240), 'SPR_CORE_BACK': (82, 112)}

# Sprites that NXEngine's table does not have: name -> (number, sheet, places, the sprite that NXEngine shows instead). The numbers go on after its last one.
NEW = {
	'SPR_CURLYBOSS_SHOT': (493, 'Npc/NpcCurly.pbm', row(16, 16, 0, 192, 208, 224, 240), 'SPR_SHOT_MGUN_L1'),								# type 123; the frame is the direction
	'SPR_CURLYS_MGUN': (494, SYM, rows(16, 16, 168, 152, 216, 232), 'SPR_MGUN'),													# types 181 and 303: frame 0 ahead, 1 up or down
	'SPR_CURLYS_PSTAR': (495, SYM, rows(16, 16, 168, 152, 184, 200), 'SPR_PSTAR'),													# type 182, the same
	'SPR_GIANT_BEETLE_2_SHOT': (496, 'Npc/NpcEggs2.pbm', row(16, 16, 96, 232) + row(16, 16, 112, 200, 216, 232), 'SPR_GIANT_BEETLE_SHOT'),		# type 209
	'SPR_PUPPY_ITEMS': (497, GUEST, row(16, 16, 80, 272, 288, 272, 304), 'SPR_PUPPY'),												# type 275
	'SPR_MALCO_CAST': (498, GUEST, row(16, 24, 152, 0, 16), 'SPR_MALCO_BROKEN'),															# type 352: he stands, he falls
	'SPR_TRAIL_MGUN_L2': (499, CARET, ([(112, y, 16, 16) for y in (48, 64, 80)], row(16, 16, 80, 64, 80, 96)), 'SPR_SHOT_MGUN_L2'),		# type 127: upwards or downwards, sideways
	# who sits in the Doctor's cages, with holes for the bars (cut.py, BEHIND_BARS)
	'SPR_CHIE_CAGED': (500, GUEST, (row(16, 16, 48, 112, 128), row(16, 16, 32, 112, 128)), 'SPR_CHIE'),							# type 261
	'SPR_CHACO_CAGED': (501, GUEST, (row(16, 16, 16, 128, 144), row(16, 16, 0, 128, 144)), 'SPR_CHACO'),							# type 262
	'SPR_SANTA_CAGED': (502, 'Npc/NpcRegu.pbm', (row(16, 16, 48, 0, 16), row(16, 16, 32, 0, 16)), 'SPR_SANTA'),						# type 307
	'SPR_MIMIGA_CAGED_2': (503, GUEST, (row(16, 16, 80, 128, 144, 224), row(16, 16, 64, 128, 144, 224)), 'SPR_MIMIGA_CAGED'),				# type 260 at the right end of a cage
}
