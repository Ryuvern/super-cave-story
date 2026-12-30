# Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
"""Which objects may stand still while the player is far away.

A type that is not listed never sleeps: it moves, or does something at fixed times, wherever the player is.
The lists come from measurements with NXEngine, the wake ranges from its behaviour code.
"""

SLEEP_NEVER = 0
SLEEP_STILL = 1				# nothing in its record changes: timer included in the test for sleep
SLEEP_WAITS = 2				# its timer runs on, but only matters up to a small limit that it has passed
SLEEP_ANIMATED = 3			# only the animation runs on
SLEEP_IDLE = 4				# blinks or fidgets at random moments: after waking the moments differ
SLEEP_COUNTDOWN = 5			# may sleep once its timer is below 0; then only the animation runs on

ANY = 0xFFFF				# this distance never keeps it asleep
LOOK_DISTANCE = 24			# the ROM holds this much more: the player moves 3 pixels per step, and resting objects are looked at every 8 steps

# Types and wake range: awake while the player is within x AND y pixels, wherever the picture is. (0, 0) = he does not matter to it,
# the picture alone decides. The ranges are the distances in the behaviour code plus up to 16 pixels, because the code measures
# from the middle and the game's records hold the left upper corner. Where the original
# program and NXEngine differ, the larger distance stands here.
#
# These stay out although nothing in their records changes: the object that shakes the picture all the time (292), and those who
# run timers while they stand still: Misery (247), Igor (268), the red demon (276), the priest (340) and Curly as a companion (180).
RANGES = {
	SLEEP_STILL: {
		(0, 0): (
			0, 18, 21, 22, 27, 34, 35, 37, 39, 52, 76, 78, 91, 94, 100,
			114, 124, 125, 137, 138, 139, 150, 152, 167, 175, 185, 190, 192, 193, 194, 201,
			211, 216, 227, 229, 230, 231, 234, 239, 254, 256, 291, 302, 322, 324, 336,
			354,
		),
		(24, 144): (246,),	# proximity press vert
		(28, ANY): (204, 205,),	# falling spike small, falling spike large
		(32, 32): (86, 87,),	# missile, heart: the player can take them
		(32, ANY): (8, 58, 208, 210, 215,),	# beetle freefly and giant beetle, two types each; sandcroc in Outer Wall
		(41, 416): (157,),	# block movev
		(48, 32): (165,),	# curly collapsed
		(48, 48): (79,),	# mahin: turns to a player who is near, in the original
		(64, 64): (29,),	# chthulu: opens its eye
		(80, 32): (132,),	# puppy bark
		(80, 80): (59, 75,),	# door enemy, kanpachi fishing
		(112, 112): (147,),	# critter shooting purple
		(144, 144): (310,),	# bute sword
		(176, 176): (176,),	# buyobuyo base
		(224, 32): (238,),	# proximity press hoz
		(304, ANY): (309,),	# bute flying
		(336, 256): (153, 155, 173,),	# gaudi, gaudi flying, gaudi armored: 320x240, the original's screen
		(336, 336): (359,),	# droplet spawner: 320 below it in the original
		(368, 176): (135,),	# skeleton
		(368, 256): (311,),	# bute archer
		(416, 41): (149,),	# block moveh
		(ANY, 24): (213,),	# night spirit
		(ANY, 28): (56,),	# beetle brown
		(ANY, 144): (347,),	# hoppy
	},
	SLEEP_WAITS: {
		(112, 144): (5, 64, 203,),	# critter hopping green, critter hopping blue, critter hopping aqua
		(144, 144): (24, 28,),	# power critter, critter flying
		(160, 144): (241,),	# critter hopping red
		(160, 160): (115,),	# frenzied mimiga
	},
	SLEEP_ANIMATED: {
		(0, 0): (
			13, 14, 15, 16, 23, 32, 38, 70, 83, 131, 184, 186, 212, 253, 274,
		),
		(24, 32): (85,),	# terminal
		(40, ANY): (117,),	# curly: walks until she is beside the player
		(144, 64): (80,),	# gravekeeper
		(336, 176): (317,),	# mesa
		(336, 256): (72, 96, 97, 98, 308,),	# sprinkler, fan left, fan up, fan right, stumpy
	},
	SLEEP_IDLE: {
		(0, 0): (
			17, 42, 55, 61, 74, 77, 82, 113, 151, 166, 217, 220, 225, 260,
			261, 307,
		),
		(32, 32): (60,),	# toroko: turns to a player who is near, in the original
		(32, 112): (31,),	# bat hang: 96 below it in the original, 72 in NXEngine
		(48, 48): (40,),	# santa: turns to a player who is near
		(80, ANY): (275,),	# puppy items: wags its tail
		(ANY, 32): (223,),	# momorin: turns to a player at her height, in the original
		(112, 48): (126,),	# puppy run
		(176, 80): (104,),	# frog
	},
	SLEEP_COUNTDOWN: {
		(128, ANY): (200,),	# dragon zombie
	},
}


def in_rom(distance):
	"""A wake range as the type table holds it: with the way the player can go between two looks at a resting object."""
	return distance if distance in (0, ANY) else distance + LOOK_DISTANCE


# Type -> class and wake range as in the ROM
CLASSES = {number: (kind, *map(in_rom, reach)) for kind, ranges in RANGES.items() for reach, types in ranges.items() for number in types}
