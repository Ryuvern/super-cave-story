# Cave Story for the SNES, by Ryuvern, 2027. Licence: GPLv3, see LICENCES.md
#
# Fits the sprites of every stage into video memory: 512 tiles, shared by what is always there, what the stage's objects can
# show, and slots into which single large characters are streamed one frame at a time.
import json
import math
import os
import struct
from collections import Counter, defaultdict, namedtuple
from functools import lru_cache
from multiprocessing import get_context

import numpy as np

import cut
import rooms as R
import stages as S
import usage as U
from common import data_file, object_names

TILES = 512
VBLANK = 4608			# bytes per vertical blank, sprite table included; every upload counts JOB_COST more
SPRITE_TABLE = 544
JOB_COST = 88
MAP_UPLOADS = 2 * (68 + JOB_COST)			# one row and one column of the map
PLAYER_UPLOADS = 128 + 128 + 2 * JOB_COST	# Quote and his gun

# Sprites of the weapons: per weapon the sprites of each level. The weapon slot holds one level of one weapon.
WEAPONS = {
	'snake': (['SHOT_SNAKE_L1'], ['SHOT_FIREBALL23', 'FIREBALL_TRAIL2'], ['SHOT_FIREBALL23', 'FIREBALL_TRAIL3']),
	'polar star': (['SHOT_POLARSTAR', 'SHOT_POLARSTARV'],) * 2 + (['SHOT_POLARSTAR_L3', 'SHOT_POLARSTAR_L3V'],),
	'fireball': (['SHOT_FIREBALL1', 'FISHY'], ['SHOT_FIREBALL23', 'FIREBALL_TRAIL2'], ['SHOT_FIREBALL23', 'FIREBALL_TRAIL3']),
	'machine gun': (['SHOT_MGUN_L1', 'SHOT_MGUN_L1V'], ['SHOT_MGUN_L2', 'SHOT_MGUN_L2V', 'TRAIL_MGUN_L2'],
		['SHOT_MGUN_L3LEAD', 'SHOT_MGUN_L3LEADV', 'SHOT_MGUN_L3TAIL', 'SHOT_MGUN_L3TAILV']),
	'missiles': tuple(['SHOT_MISSILE%d' % n, 'SHOT_MISSILE%dV' % n, 'MISSILEHITSMOKE'] for n in (1, 2, 3)),
	'super missiles': tuple(['SHOT_SUPERMISSILE' + n, 'SHOT_SUPERMISSILE%s_V' % n, 'MISSILEHITSMOKE'] for n in ('13', '2', '13')),
	'bubbler': (['SHOT_BUBBLER_L1', 'BUBBLE_BURST', 'FISHY'], ['SHOT_BUBBLER_L2', 'BUBBLE_BURST', 'FISHY'],
		['SHOT_BUBBLER_L3', 'BUBBLER_SHARP', 'BUBBLE_BURST', 'FISHY']),
	'blade': (['SHOT_BLADE_L1', 'SHOT_BLADE_L1_VERT'], ['SHOT_BLADE_L2', 'SHOT_BLADE_L2_V'], ['SHOT_BLADE_L3', 'SHOT_BLADE_L3_V', 'BLADE_SLASH']),
	'nemesis': tuple(['SHOT_NEMESIS_L%d' % n, 'SHOT_NEMESIS_L%d_V' % n] for n in (1, 2, 3)),
	'spur': (['SHOT_POLARSTAR', 'SHOT_POLARSTARV', 'TRAIL_SPUR_L1', 'TRAIL_SPUR_L1_V', 'SPUR_HIT', 'FISHY'],
		['SHOT_POLARSTAR', 'SHOT_POLARSTARV', 'TRAIL_SPUR_L2', 'TRAIL_SPUR_L2_V', 'SPUR_HIT', 'FISHY'],
		['SHOT_POLARSTAR_L3', 'SHOT_POLARSTAR_L3V', 'TRAIL_SPUR_L3', 'SPUR_HIT', 'FISHY']),
}
# Always in memory while Quote can act.
ALWAYS = ['SMOKE_CLOUD', 'STAR_SOLID', 'STAR_POOF', 'BLOODHIT', 'BOOMFLASH', 'REDNUMBERS', 'WHITENUMBERS', 'BONKHEADPLUS', 'QMARK',
	'SMOKETRAIL', 'WHIMSICAL_STAR']
MESSAGES = ['LEVELUP', 'LEVELDOWN', 'EMPTY']		# rising words, one at a time: a slot
GUNS = ['SNAKEGUN', 'PSTAR', 'FIREBALLGUN', 'MGUN', 'MLAUNCHER', 'SUPER_MLAUNCHER', 'NEMESIS', 'BUBBLER', 'SPUR', 'WEAPONS_START', 'WEPSTART_VERT']
QUOTE_SLOT, GUN_SLOT = 4, 4
ICONS_SLOT = 20				# the status line's five weapon icons. While somebody talks they are gone, and his face takes the weapon's slot

# The credits' pictures: Quote is hidden there and nobody shoots. 79 is none of them: it is the ruined house on the way to Hell, where he walks about.
CREDITS = {74, 75, 76, 77, 78, 89, 93}
NO_PLAYER = CREDITS | {0, 72, 91}

# Sprites that the drawing code never shows as sprites, or that mark a position only.
NEVER = {'SPR_BBOX_PUPPET_1', 'SPR_BBOX_PUPPET_2', 'SPR_BBOX_PUPPET_3', 'SPR_BBOX_PUPPET_4', 'SPR_REDNUMBERS', 'SPR_WHITENUMBERS', 'SPR_MARKER',
	'SPR_UNIMPLEMENTED_OBJECT', 'SPR_HVTRIGGER', 'SPR_BALLOS_MAIN'}

# The film of the falling island is no object of the stage's list (endgame/island.cpp).
OF_THE_FILM = {91: {'SPR_ISLAND'}}
# Effects of a scene without Quote that no object of the room names: the original draws the disc of Malco's blast there.
OF_THE_SCENE = {76: {'SPR_BOOMFLASH'}}

# Objects that code creates, not the object list: how many different pictures of each can be on the screen together, by
# NXEngine's ai/ source. What is created and is not listed here can come
# in any number, so it never gets a slot: all its pictures are loaded.
COUNT = {
	'OBJ_X_TARGET': 4, 'OBJ_X_DOOR': 2, 'OBJ_X_BODY': 4, 'OBJ_X_TREAD': 4, 'OBJ_X_INTERNALS': 1, 'OBJ_X_DEFEATED': 1,
	'OBJ_X_FISHY_MISSILE': 8,												# four spawners, one each per 120 steps
	'OBJ_CORE_FRONT': 1, 'OBJ_CORE_BACK': 1, 'OBJ_CORE_CONTROLLER': 1, 'OBJ_MINICORE': 5,
	'OBJ_UDCORE_MAIN': 1, 'OBJ_UDCORE_FRONT': 1, 'OBJ_UDCORE_BACK': 1, 'OBJ_UDCORE_FACE': 1, 'OBJ_UDMINI_ROTATOR': 4, 'OBJ_UDMINI_PLATFORM': 10,
	'OBJ_UD_PELLET': 5,														# one every 60 steps
	'OBJ_BALLOS_BODY': 1, 'OBJ_BALLOS_MAIN': 1, 'OBJ_BALLOS_EYE': 2, 'OBJ_BALLOS_ROTATOR': 9, 'OBJ_BALLOS_PLATFORM': 8, 'OBJ_BALLOS_SPIKES': 19,
	'OBJ_BUTE_ARCHER_RED': 16,												# eight every 300 steps
	'OBJ_OMEGA_BODY': 1, 'OBJ_OMEGA_LEG': 2, 'OBJ_OMEGA_STRUT': 2, 'OBJ_BALFROG': 1, 'OBJ_IRONH': 1,
	'OBJ_BALFROG_SHOT': 11,													# eleven shots in a round
	'OBJ_SISTERS_HEAD': 2, 'OBJ_SISTERS_BODY': 2, 'OBJ_HEAVY_PRESS': 1, 'OBJ_HP_LIGHTNING': 1,
	'OBJ_MISERYS_BUBBLE': 1, 'OBJ_CAI_GUN': 1, 'OBJ_CCS_GUN': 1, 'OBJ_HELICOPTER_BLADE': 2, 'OBJ_LIGHTNING': 1,
	'OBJ_NEMESIS_SHOT_CURLY': 2, 'OBJ_CURLY_AI': 1, 'OBJ_BALROG_PASSENGER': 3, 'OBJ_TOROKO_FLOWER': 1, 'OBJ_TOROKO_SHACK': 1, 'OBJ_RED_CRYSTAL': 1,
	'OBJ_BALROG': 1,
}

# Objects that go after the player, or fly on, through the whole room: present at every place of it. Read in NXEngine's ai/ source.
FOLLOWS = {'OBJ_' + n for n in ('BASIL', 'BEETLE_FREEFLY', 'BEETLE_FREEFLY_2', 'CROW', 'CROWWITHSKULL', 'BAT_HANG', 'CRITTER_FLYING', 'POWER_CRITTER',
	'GAUDI_FLYING', 'GIANT_BEETLE', 'GIANT_BEETLE_2', 'CURLY_AI', 'FRENZIED_MIMIGA', 'RED_BAT', 'BUTE_FLYING', 'BUTE_SWORD',
	'ORANGEBELL', 'ORANGEBELL_BABY', 'STUMPY', 'CURLY_CARRIED', 'CURLY_CARRIED_SHOOTING')}
# How far the others get from their place in the map, in blocks: the most that was measured in the original's rooms.
RECORDED = json.load(open(os.path.join(os.path.dirname(os.path.abspath(__file__)), 'recorded.json')))
ANYWHERE_AT_ALL = 1000		# blocks
UNKNOWN_REACH = 4, 4		# for the few kinds without a measured value
# What stays with its maker, or appears where an enemy died: its own way is counted from there.
AT_ITS_MAKER = {'OBJ_' + n for n in ('SKULLSTEP_FOOT', 'SKULLHEAD_CARRIED', 'BUTE_DYING', 'GAUDI_DYING', 'MESA_DYING', 'CCS_GUN', 'CAI_GUN')}
BESIDE = 3, 3
# In the rooms of LEASH an enemy's shot disappears when it is more than AHEAD blocks outside the screen: it comes from an enemy
# that is that near.
SHOTS = {'OBJ_SKELETON_SHOT', 'OBJ_BUTE_ARROW', 'OBJ_MANNAN_SHOT', 'OBJ_CRITTER_SHOT'}


# Blocks around its place in the map in which an object can be, across and down or up. The measured value does not cover
# every way that it can take, so a mover gets a fifth and two blocks more.
def reach(kind, leashed=False):
	if kind in FOLLOWS:
		return ANYWHERE_AT_ALL, ANYWHERE_AT_ALL
	if kind in AT_ITS_MAKER or kind in SHOTS and leashed:
		return BESIDE
	return tuple(1 if far < 0.6 else math.ceil(far * 1.2) + 2 for far in RECORDED['reach'].get(kind[4:], UNKNOWN_REACH))


def farthest(ways):
	return tuple(max(w) for w in zip(*ways))


# Does the stage really show this sprite? What the source decides at run time from the stage's number or object sets.
def shows(stage, sprite):
	frog = 'Frog' in (stage.npc1, stage.npc2)
	return {
		'SPR_BALROG_GREEN': frog,								# ai/npc/balrog.cpp: only where the Frog set is loaded
		'SPR_BALROG': not frog,
		'SPR_HELL_BLOCK_LARGE': stage.id == 81, 'SPR_HELL_BLOCK_SMALL': stage.id == 81,		# final_battle/balcony.cpp
		'SPR_BALCONY_BLOCK_LARGE': stage.id != 81, 'SPR_BALCONY_BLOCK_SMALL': stage.id != 81,
	}.get(sprite, sprite not in NEVER and sprite not in {name for name, *_ in R.IN_LEVEL.get(stage.id, {}).values()})


@lru_cache(None)
def npc_table():
	b = open(data_file('npc.tbl'), 'rb').read()
	n = 361
	flags = struct.unpack_from('<%dH' % n, b)
	xp = struct.unpack_from('<%di' % n, b, n * 8)
	return flags, xp


OBJECT = U.type_names()


def full(names):
	return ['SPR_' + n for n in names]


def full_set(names):
	return set(full(names))


# Tiles of sprites that stay in memory. apart: every sprite is loaded and dropped by itself while the player walks, so only
# sprites with exactly the same pictures share them.
@lru_cache(None)
def resident_tiles(sprites, apart=False):
	cells = {frozenset(cut.cells_of(s)) for s in sprites}
	return sum(cut.tile_count(c) for c in cells) if apart else cut.tile_count(set().union(*cells))


@lru_cache(None)
def weapon_slot():
	return max(cut.tile_count(set().union(*(cut.cells_of(s) for s in full(l)))) for w in WEAPONS.values() for l in w)


# Objects that are never there at the same time: they take turns in one slot.
TURNS = [
	{'OBJ_BALLOS_PRIEST', 'OBJ_BALLOS_BODY'},								# the man, then the head he turns into
]
# Moments of a room that exclude each other: per moment the objects that are not there. Read in the scripts and the bosses' code.
PRIEST = {'OBJ_BALLOS_PRIEST', 'OBJ_BALLOS_SMILE', 'OBJ_LIGHTNING'}
HEAD = {'OBJ_BALLOS_BODY', 'OBJ_BALLOS_MAIN', 'OBJ_BALLOS_EYE', 'OBJ_BALLOS_ROTATOR', 'OBJ_BALLOS_PLATFORM', 'OBJ_BALLOS_SPIKES', 'OBJ_BALLOS_SKULL',
	'OBJ_BUTE_ARCHER_RED', 'OBJ_BUTE_SWORD_RED', 'OBJ_BUTE_ARROW'}
ARMY = {'OBJ_BUTE_ARCHER_RED', 'OBJ_BUTE_SWORD_RED', 'OBJ_BUTE_ARROW'}
UD_FIGHT = {'OBJ_UDMINI_PLATFORM', 'OBJ_UDCORE_FACE', 'OBJ_UD_PELLET', 'OBJ_UD_SMOKE', 'OBJ_UD_SPINNER', 'OBJ_UD_SPINNER_TRAIL',
	'OBJ_UD_BLAST'}
UD_TALK = {'OBJ_NPC_PLAYER', 'OBJ_SUE', 'OBJ_MISERY_FLOAT', 'OBJ_MISERY_STAND', 'OBJ_MISERYS_BUBBLE', 'OBJ_UD_MINICORE_IDLE', 'OBJ_DOCTOR_CROWNED',
	'OBJ_DOCTOR_GHOST', 'OBJ_RED_CRYSTAL'}
OMEGA = {'OBJ_OMEGA_BODY', 'OBJ_OMEGA_LEG', 'OBJ_OMEGA_SHOT', 'OBJ_OMEGA_STRUT'}
MISERY_TALKS = {'OBJ_MISERY_FLOAT', 'OBJ_MISERY_STAND', 'OBJ_MISERYS_BUBBLE', 'OBJ_IGOR_SHOT'}		# the shots with which she strikes somebody down
FROG_FIGHT = {'OBJ_BALFROG_SHOT', 'OBJ_FROG', 'OBJ_MINIFROG'}
X_PARTS = {'OBJ_X_' + n for n in ('BODY', 'TREAD', 'TARGET', 'DOOR', 'INTERNALS', 'FISHY_MISSILE')}
LABYRINTH = {'OBJ_' + n for n in ('GAUDI', 'GAUDI_FLYING', 'GAUDI_FLYING_SHOT', 'GAUDI_ARMORED', 'GAUDI_ARMORED_SHOT', 'GAUDI_DYING', 'CRITTER_SHOOTING_PURPLE',
	'CRITTER_SHOT')}
CORE_FIGHT = {'OBJ_MINICORE_SHOT', 'OBJ_CORE_BLAST', 'OBJ_CORE_GHOSTIE'}
CURLYS_GUN = {'Curly has the Polar Star': {'OBJ_MGUN_LEADER'}, 'Curly has the Machine Gun': {'OBJ_POLAR_SHOT'}}
MOMENTS = {
	10: {'Misery comes': OMEGA | {'OBJ_PTELIN', 'OBJ_PTELOUT', 'OBJ_IGOR_SHOT'}, 'before and after Omega': OMEGA | MISERY_TALKS, 'Omega': (MISERY_TALKS - {'OBJ_MISERY_FLOAT'}) | {'OBJ_PTELIN', 'OBJ_PTELOUT'}},		# she flies off while he rises
	28: {'the talk': FROG_FIGHT | {'OBJ_BALFROG', 'OBJ_BALROG_PASSENGER'}, 'he changes': FROG_FIGHT | {'OBJ_BALROG_PASSENGER', 'OBJ_MISERY_FLOAT', 'OBJ_MISERYS_BUBBLE', 'OBJ_IGOR_SHOT'},
		'the fight': MISERY_TALKS | {'OBJ_BALROG_PASSENGER', 'OBJ_BALROG', 'OBJ_BALROG_DROP_IN'},
		'he changes back': MISERY_TALKS | {'OBJ_BALROG_PASSENGER', 'OBJ_BALFROG_SHOT', 'OBJ_BALROG_DROP_IN'}},
	# asleep and as a wreck the machine is one still picture on layer 2; when it wakes, the enemies near it vanish. When it bursts all its parts are gone
	# in one step, and the cat (type 159) falls out
	39: {'the machine sleeps, or is a wreck': X_PARTS | {'OBJ_X_DEFEATED'}, 'the fight': LABYRINTH | {'OBJ_X_DEFEATED'}, 'the cat falls out': X_PARTS},
	45: CURLYS_GUN,
	47: {'%s, %s' % (when, who): gone | gun for who, gun in CURLYS_GUN.items()
		for when, gone in {'before and in the fight': MISERY_TALKS | {'OBJ_DOCTOR'}, 'after it': CORE_FIGHT}.items()},
	68: {'the cores hang idle, the talk': UD_FIGHT, 'the fight': UD_TALK | {'OBJ_IGOR_SHOT'}},
	# the lightning belongs to the priest and to the moment when the head comes down; later targets call none
	87: {'the priest': HEAD, 'the head comes down': (PRIEST - {'OBJ_LIGHTNING'}) | ARMY | {'OBJ_BALLOS_PLATFORM', 'OBJ_BALLOS_ROTATOR'},
		'the head jumps': PRIEST | ARMY | {'OBJ_BALLOS_PLATFORM', 'OBJ_BALLOS_ROTATOR'},
		'the eyes circle': PRIEST | ARMY | {'OBJ_BALLOS_PLATFORM'},
		'the last form': PRIEST | {'OBJ_GREEN_DEVIL_SPAWNER', 'OBJ_BALLOS_BONE_SPAWNER', 'OBJ_BALLOS_BONE'}},			# the last devils still cross the screen
}
# What a boss meets in the original although there is no room for all its pictures beside him: room -> the moment, the kinds. A few of them show themselves
# in slots there (src/sprites/places.py, BESIDE), so their colours have to go with his.
BESIDE_BOSS = {39: ('the fight', {'OBJ_GAUDI', 'OBJ_GAUDI_FLYING', 'OBJ_GAUDI_FLYING_SHOT', 'OBJ_GAUDI_DYING'})}
# Sprites that the boss's own code puts on its parts.
PART_SPRITES = {
	'OBJ_MIMIGA_CAGED': {'SPR_MIMIGA_CAGED_2'},				# at the right end of its cage (src/engine/objects/260_caged.inc)
	'OBJ_X_TREAD': {'SPR_X_TREAD_UPPER', 'SPR_X_TREAD_LOWER'}, 'OBJ_X_TARGET': {'SPR_X_TARGETS'},
	'OBJ_OMEGA_BODY': {'SPR_OMG_CLOSED', 'SPR_OMG_OPENED'}, 'OBJ_OMEGA_LEG': {'SPR_OMG_LEG_INAIR', 'SPR_OMG_LEG_ONGROUND'},
	'OBJ_OMEGA_SHOT': {'SPR_OMG_BULLET_NORMAL', 'SPR_OMG_BULLET_HARD'},
	'OBJ_CLOUD_SPAWNER': {'SPR_CLOUD_%d' % n for n in (1, 2, 3, 4)},			# endgame/misc.cpp takes them from a list
	'OBJ_THE_CAST': set(full(['KING', 'TOROKO', 'KAZUMA', 'SUE', 'MOMORIN', 'PROFESSOR_BOOSTER', 'JENKA', 'NURSE_HASUMI', 'DR_GERO', 'BALROG_CAST',
		'CURLY', 'MISERY', 'MALCO_CAST', 'HERMIT_GUNSMITH', 'KINGS_SWORD'])),
	# what Curly's guns fire (ai/npc/curly_ai.cpp, curly.cpp)
	'OBJ_POLAR_SHOT': set(full(['CURLYS_PSTAR', 'SHOT_POLARSTAR_L3', 'SHOT_POLARSTAR_L3V'])),
	'OBJ_MGUN_LEADER': set(full(['CURLYS_MGUN', 'SHOT_MGUN_L3LEAD', 'SHOT_MGUN_L3LEADV', 'SHOT_MGUN_L3TAIL', 'SHOT_MGUN_L3TAILV'])),
	'OBJ_NEMESIS_SHOT_CURLY': set(full(['SHOT_NEMESIS_L1', 'SHOT_NEMESIS_L1_V'])),
	'OBJ_UDCORE_FACE': {'SPR_UD_FACES'}, 'OBJ_UDMINI_ROTATOR': {'SPR_UD_ROTATOR'},
	'OBJ_BALLOS_TARGET': {'SPR_BALLOS_TARGET'},
	'OBJ_UD_MINICORE_IDLE': {'SPR_UDMINI_PLATFORM', 'SPR_UD_MINICORE'},		# in the original they show the pictures of the flying ones; ours has cells of its own for the dark one
}
# Sprites that belong to one of the moments above rather than to the object whose code names them.
NOT_ITS_OWN = {'OBJ_CURLY_AI': set(full(['PSTAR', 'MGUN'])), 'OBJ_BALLOS_TARGET': {'SPR_LIGHTNING'}}
# Objects whose copies all show the same picture at the same time (in the original, or by our choice for what enemies leave):
# one slot serves them all.
SHARED = {'OBJ_X_TREAD', 'OBJ_UDMINI_ROTATOR', 'OBJ_XP', 'OBJ_FISHY', 'OBJ_HEART', 'OBJ_HEART3', 'OBJ_MISSILE3'}
# The same, only in one room.
IN_STEP = {68: {'OBJ_UD_PELLET', 'OBJ_UD_BLAST'}, 82: {'OBJ_ROLLING'}}
# How far some enemies may go from their place in one room, in blocks across and down or up. Without it they come together from all over the room and
# need more pictures than fit. A change of behaviour; the build's report lists them.
LEASH = {
	6: {'OBJ_POWER_CRITTER': (64, 64)},
	10: {'OBJ_CROW': (24, 12), 'OBJ_CROWWITHSKULL': (24, 12), 'OBJ_SKELETON': (24, 8), 'OBJ_SKULLSTEP': (24, 6), 'OBJ_POLISH': (16, 6)},
	82: {'OBJ_BUTE_FLYING': (32, 16), 'OBJ_BUTE_SWORD': (24, 16)},
}
# What the room can show anywhere, taken as objects of our own: what enemies leave behind, and the puff where a shot breaks a star block.
ANYWHERE = {'OBJ_XP', 'OBJ_FISHY', 'OBJ_HEART', 'OBJ_HEART3', 'OBJ_MISSILE3'}
# Shots make that puff only where there are such blocks.
PLAIN_SHOTS = {'OBJ_POLAR_SHOT', 'OBJ_MGUN_LEADER', 'OBJ_NEMESIS_SHOT_CURLY'}
# Effects that an object makes where it stands.
AT_PLACE = {'ZZZZ', 'HEY', 'GUNFISH_BUBBLE', 'GHOST_SPARKLE', 'LAVA_DRIP_SPLASH'}
# An object that turns into another one stays one actor.
BECOMES = {'OBJ_CROWWITHSKULL': 'OBJ_CROW', 'OBJ_GAUDI': 'OBJ_GAUDI_DYING', 'OBJ_GAUDI_ARMORED': 'OBJ_GAUDI_DYING', 'OBJ_GAUDI_FLYING': 'OBJ_GAUDI_DYING', 'OBJ_MESA': 'OBJ_MESA_DYING',
	'OBJ_BUTE_FALLING': 'OBJ_BUTE_FLYING', 'OBJ_BUTE_FLYING': 'OBJ_BUTE_DYING', 'OBJ_BUTE_SWORD': 'OBJ_BUTE_DYING', 'OBJ_BUTE_ARCHER': 'OBJ_BUTE_DYING',
	'OBJ_TOROKO_FRENZIED': 'OBJ_TOROKO_FLOWER'}
# Objects that stay where they are, also when a script changes one into another.
STILL = {'OBJ_CHEST_CLOSED', 'OBJ_CHEST_OPEN', 'OBJ_DOOR', 'OBJ_SAVE_POINT', 'OBJ_FORCEFIELD', 'OBJ_TERMINAL', 'OBJ_HIDDEN_SPARKLE', 'OBJ_PRESS'}
# Events whose objects a script changes and never moves (read in the scripts).
STAYS = {10: {206, 300, 301, 401, 402, 412}}
# Objects that a script of the room makes walk or fly, and how far, in blocks across and down or up.
# None: through the whole room.
WALKS = {6: {'OBJ_SANTA': (14, 2), 'OBJ_MOTORBIKE': None}, 10: {'OBJ_CURLY': (12, 2)}, 53: {'OBJ_KAZUMA': None, 'OBJ_SKY_DRAGON': None}}
# Sprites that are on the screen together all the same, because something flies past them: palettes.py keeps their colours apart. The rocket goes from its
# place past the presses up to where a game is saved. `python3 src/sprites/places.py --check` finds those that are missing.
TOGETHER = {56: [{'SPR_ROCKET', 'SPR_PROXIMITY_PRESS_HOZ', 'SPR_SAVE_POINT', 'SPR_ORANGEBELL', 'SPR_ORANGEBELL_BABY', 'SPR_PUPPY_ITEMS', 'SPR_DOOR', 'SPR_DROLL'}]}
# Quote carries one puppy at a time, so one stands for all that a script can hand to him.
CARRIED = 'OBJ_PUPPY_CARRY'
# Objects that have more pictures but show only their first one in this room: no script there touches the parked helicopter.
PARKED = {62: {'OBJ_HELICOPTER', 'OBJ_HELICOPTER_BLADE'}}
# There is one Curly, wherever the map and the scripts put her.
ONLY_ONE = {'OBJ_CURLY_CARRIED', 'OBJ_CURLY_CARRIED_SHOOTING'}
# Objects made once by each of their makers.
ONE_EACH = {'OBJ_COUNTER_BOMB_NUMBER': {'OBJ_DELEET', 'OBJ_COUNTER_BOMB'}}
# Stages whose boss number is set but whose script never starts the boss.
NO_BOSS = {74, 92, 93}
# Bosses drawn on background layer 2 instead of with sprites, in rooms where that layer is free or can be freed.
ON_LAYER_2 = {
	39: {'SPR_X_INTERNALS', 'SPR_X_DOOR'},									# the wall of the corridor hides the picture where X is
	47: {'SPR_CORE_FRONT', 'SPR_CORE_BACK'},
	68: {'SPR_UD_FRONT', 'SPR_UD_BACK'},
	82: {'SPR_HEAVY_PRESS'}, 85: {'SPR_HEAVY_PRESS'},
	87: {'SPR_BALLOS_BODY'},
	71: {'SPR_CLOUD_1'}, 78: {'SPR_CLOUD_1'},									# the largest clouds; the sky itself is one colour
}
# Where in a wide map the stage boss can be, in blocks from the left (its starting place in ai/boss/*.cpp and the way it goes).
BOSS_AREA = {10: (204, 232), 39: (130, 174), 47: (60, 80), 82: (0, 20)}

# Objects without a certain place that only come in the boss's part of the room (the press breaks them out of its wall).
WITH_BOSS = {82: {'OBJ_ROLLING'}}

BREAKABLE = 0x43			# attribute of a star block
SCREEN = 16, 14				# blocks
AHEAD = 8					# blocks around the screen for which whole sprites are kept, so that they are there in time
NARROW = 6, 4, 3			# the same in the few rooms that need it
CAMERA_SPEED = 0x5FF / 512 * 50 / 60		# pixels per frame: the most that Quote moves in a step, 50 steps being 60 frames
SLOT_AHEAD = 1				# the same for objects that own a slot, which is loaded when the object comes into view


# One object of the room, or one kind of object that can come out of it (then actor is empty).
Item = namedtuple('Item', 'x y kinds actor flag reach')	# x, y None = anywhere; actor = types that take turns; flag = (number, set); reach = blocks across, blocks down


class Room:
	def __init__(self, stage):
		self.stage = stage
		self.play = stage.id not in NO_PLAYER
		self.things = S.things(stage)
		text = S.script_text(S.stage_script(stage))
		changes = defaultdict(set)						# event number -> types the script turns that object into
		for event, kind, _ in S.commands(text, 'CNP', 3):
			changes[event].add(kind)
		moves = {event for event, *_ in S.commands(text, 'MNP', 4)}
		self.boss_sprites, made, _ = U.describe_boss(0 if stage.id in NO_BOSS else stage.boss)
		self.items = []
		name = lambda n: OBJECT.get(n, 'OBJ_NULL')
		leash, walks = LEASH.get(stage.id, {}), WALKS.get(stage.id, {})
		def add(x, y, types, flag=None):
			types = {name(t) if isinstance(t, int) else t for t in types} - {'OBJ_NULL'}
			for t in sorted(types):
				while t in BECOMES:
					t = BECOMES[t]
					types.add(t)
			if x is None and types & WITH_BOSS.get(stage.id, set()):
				x = 'boss'
			if not types:
				return
			far = farthest(tuple(map(min, walks.get(o) or reach(o, bool(leash)), leash.get(o, (ANYWHERE_AT_ALL,) * 2))) for o in types)
			self.items.append(Item(x, y, frozenset(types), frozenset(types), flag, far))
			made, todo = {}, [(o, far) for o in sorted(types)]		# what comes out of it starts where its maker is
			while todo:
				maker, start = todo.pop()
				for o in U.describe(maker)[1] - types:
					way = tuple(min(a + b, ANYWHERE_AT_ALL) for a, b in zip(start, reach(o, bool(leash))))
					if o not in made or farthest((way, made[o])) != made[o]:
						made[o] = farthest((way, made.get(o, way)))
						todo.append((o, made[o]))
			self.items += [Item(x, y, frozenset([o]), frozenset(), flag, r) for o, r in sorted(made.items())]
		used = set()
		for t in self.things:
			flag = None
			if t.flag and t.flags & (S.APPEAR_ON_FLAG | S.DISAPPEAR_ON_FLAG):
				flag = t.flag, bool(t.flags & S.APPEAR_ON_FLAG)
			# a script may move an object it has changed, so its place is not certain any more
			types = {k for k in {t.type} | changes.get(t.event, set()) if name(k) != CARRIED}
			sure = t.event not in changes and t.event not in moves and not {name(k) for k in types} & {k for k, far in walks.items() if not far} or t.event in STAYS.get(stage.id, ()) or {name(k) for k in types} <= STILL | {'OBJ_NULL'} and t.event not in moves
			add(t.x if sure else None, t.y, types, flag)
			used.add(t.event)
		if CARRIED in {name(k) for kinds in changes.values() for k in kinds} | {name(t.type) for t in self.things}:
			add(None, None, {CARRIED})
		for event, kinds in changes.items():
			if event not in used:
				add(None, None, kinds)
		for kind, x, y, _ in S.commands(text, 'SNP', 4):
			add(x, y, {kind})
		for o in sorted(made):
			for _ in range(COUNT.get(o, 1)):
				add('boss', None, {o})
		self.objects = set().union(*(i.kinds for i in self.items)) if self.items else set()
		_, sprites, self.effects = U.closure(self.objects)
		self.by_object = {o: {s for s in U.describe(o)[0] - NOT_ITS_OWN.get(o, set()) | PART_SPRITES.get(o, set()) if shows(stage, s)} - ON_LAYER_2.get(stage.id, set()) for o in self.objects}
		self.loose = {s for s in self.boss_sprites | OF_THE_FILM.get(stage.id, set()) if shows(stage, s)} - set().union(*self.by_object.values(), ON_LAYER_2.get(stage.id, set()))
		self.sprites = set().union(self.loose, ON_LAYER_2.get(stage.id, set()), *self.by_object.values())
		flags, xp = npc_table()
		num = object_names()
		can_die = [o for o in self.objects if num[o] < 361 and (flags[num[o]] & S.SHOOTABLE or U.rewards(o)[0])]
		self.prizes = [n for n in [xp[num[o]] for o in can_die] + sum((U.rewards(o)[1] for o in self.objects), []) if n]
		self.capsules = [t.flag for t in self.things if t.type == 253]		# the energy in them is the thing's flag; they give nothing else
		if self.drops():
			self.by_object['OBJ_XP'] = {s for s in self.drops() if s.startswith('SPR_XP')}
			for s in ('HEART', 'HEART3', 'MISSILE3'):
				if 'SPR_' + s in self.drops():
					self.by_object['OBJ_' + s] = {'SPR_' + s}
		if 'SPR_FISHY' in self.effect_sprites():
			self.by_object['OBJ_FISHY'] = {'SPR_FISHY'}
		self.sprites |= set(self.effect_sprites()) & full_set(AT_PLACE) | set().union(*(self.by_object.get(o, set()) for o in ANYWHERE))
		self.sprites |= {name for name, *_ in R.IN_LEVEL.get(stage.id, {}).values()}		# no cells for them, but the colours stay counted: without them the palettes of all rooms would be others
		self.stream = {}
		self.zoned = False
		self.listed = Counter(k for i in self.items for k in i.actor)
		self.child = {o for i in self.items for o in i.kinds - i.actor} | made			# made by code, not placed in the room

	# What enemies and energy capsules leave behind: triangles by their worth; from enemies hearts and missiles (three at once from the stronger enemies).
	def drops(self):
		if not self.play or not self.prizes + self.capsules:
			return []
		most, energy = max(self.prizes, default=0), max(self.prizes + self.capsules)
		out = ['XP_SMALL'] + ['XP_MED'] * (energy >= 5) + ['XP_LARGE'] * (energy >= 20) + ['HEART', 'MISSILE'] * (most > 0)
		return full(out + ['HEART3', 'MISSILE3'] * (most > 6))

	# Sprites of the effects that objects make. One that an object makes at its own place is only needed near it.
	@lru_cache(None)
	def effect_sprites(self, objects=None):
		names = {'EFFECT_FISHY': 'FISHY', 'EFFECT_ZZZZ': 'ZZZZ', 'EFFECT_HEY': 'HEY', 'EFFECT_GUNFISH_BUBBLE': 'GUNFISH_BUBBLE',
			'EFFECT_LAVA_SPLASH': 'LAVA_DRIP_SPLASH', 'EFFECT_GHOST_SPARKLE': 'GHOST_SPARKLE', 'EFFECT_STARPOOF': 'STAR_POOF',
			'EFFECT_STARSOLID': 'STAR_SOLID', 'EFFECT_BLOODSPLATTER': 'BLOODHIT', 'EFFECT_BOOMFLASH': 'BOOMFLASH',
			'EFFECT_SMOKETRAIL': 'SMOKETRAIL', 'EFFECT_SMOKETRAIL_SLOW': 'SMOKETRAIL', 'EFFECT_BUBBLE_BURST': 'BUBBLE_BURST'}
		if objects:
			return {'SPR_' + names[e] for o in objects for e in U.describe(o)[2] if e in names} & full_set(AT_PLACE)
		found = set().union(*(U.describe(o)[2] for o in self.objects - PLAIN_SHOTS)) | self.effects - {'EFFECT_FISHY'}
		return full(names[e] for e in sorted(found | ({'EFFECT_FISHY'} if self.breaks() else set())) if e in names)

	# Is there water that hurts? It splashes in another colour.
	@lru_cache(None)
	def lava(self):
		a = S.attributes(self.stage.tileset)
		return any(a[b] == 0x62 for b in np.unique(S.blocks(self.stage)))

	# Are there blocks that Quote's shots break?
	@lru_cache(None)
	def breaks(self):
		placed = {n & 255 for _, _, n in S.commands(S.script_text(S.stage_script(self.stage)), 'CMP', 3)}
		kinds = S.attributes(self.stage.tileset)
		return self.play and any(kinds[b] == BREAKABLE for b in set(np.unique(S.blocks(self.stage)).tolist()) | placed)

	@lru_cache(None)
	def wet(self):
		a = S.attributes(self.stage.tileset)
		used = np.unique(S.blocks(self.stage))
		return any(a[b] == 0x02 or 0x60 <= a[b] < 0x80 or 0xA0 <= a[b] < 0xA4 for b in used) or 'OBJ_WATERLEVEL' in self.objects

	# Does the script let Quote fly (<UNI0001)? Then the bubble is around him all the time, without water and without the tank.
	@lru_cache(None)
	def flies(self):
		return any(mode for mode, in S.commands(S.script_text(S.stage_script(self.stage)), 'UNI', 1))

	# Sprites that every place in the room needs.
	def common(self):
		out = set(self.effect_sprites()) - full_set(AT_PLACE) | set(self.drops()) | OF_THE_SCENE.get(self.stage.id, set())
		for o in ANYWHERE & set(self.stream):
			out -= self.by_object[o]
		if self.play:
			out |= set(full(ALWAYS))
			if self.wet():
				out |= {'SPR_WATER_SHIELD', 'SPR_WATER_DROPLET'}
			if self.flies():
				out.add('SPR_WATER_SHIELD')
			if self.lava():
				out.add('SPR_LAVA_DROPLET')
		return out

	# Tiles of fixed slots: Quote, his gun, one rising word, one level of one weapon, the weapon icons.
	def fixed(self):
		return (QUOTE_SLOT + GUN_SLOT + max(cut.slot_of(s) for s in full(MESSAGES)) + weapon_slot() + ICONS_SLOT) if self.play else 0

	# The groups of objects that can be near the screen together, each as {(kinds, actor, flag, is it the boss): (how many are
	# near the screen, how many of them can be in view)}. A group that another one holds is left out.
	@lru_cache(None)
	def windows(self):
		signs = [(i.kinds, i.actor, i.flag, i.x == 'boss') for i in self.items]
		order = sorted(set(signs), key=lambda s: (sorted(s[0]), sorted(s[1]), str(s[2]), s[3]))
		if not order:
			return []
		column = np.array([order.index(s) for s in signs])
		def group(near, seen):
			counts = lambda which: np.bincount(column, which, len(order)).astype(np.int16)
			return np.concatenate([counts(near), counts(seen)])
		everywhere = np.array([i.x is None for i in self.items])
		boss = np.array([i.x == 'boss' for i in self.items])
		if not self.zoned:
			found = [group(np.ones(len(signs)), np.ones(len(signs)))]
		else:
			h, w = S.blocks(self.stage).shape
			area = BOSS_AREA.get(self.stage.id, (0, w))
			x, y = (np.array([v if isinstance(v, int) else 0 for v in side]) for side in ([i.x for i in self.items], [i.y for i in self.items]))
			across, down = np.array([i.reach for i in self.items]).T
			found = {}
			for cy in range(0, max(h - SCREEN[1], 0) + 1, 2):
				for cx in range(0, max(w - SCREEN[0], 0) + 1, 2):
					def within(m):
						there = (cx - m - across <= x) & (x < cx + SCREEN[0] + m + across) & (cy - m - down <= y) & (y < cy + SCREEN[1] + m + down)
						return np.where(boss, area[0] < cx + SCREEN[0] and area[1] > cx, everywhere | there)
					g = group(within(self.ahead), within(SLOT_AHEAD))
					found[g.tobytes()] = g
			found = list(found.values())
		found.sort(key=lambda g: (-int(g.sum()), g.tobytes()))
		largest = np.zeros((0, len(order) * 2), np.int16)
		for g in found:
			if not (largest >= g).all(1).any():
				largest = np.vstack([largest, g])
		n = len(order)
		return [{order[k]: (int(g[k]), int(g[k + n])) for k in range(n) if g[k]} for g in largest]

	# Objects whose copies all show the picture of one slot.
	def shared(self):
		return SHARED | IN_STEP.get(self.stage.id, set())

	# Sprites kept whole and slots needed for one group of objects. turns=False: all kinds that the slots can hold, also what an
	# object may turn into and those that wait for another's slot.
	def need(self, items, gone=frozenset(), turns=True):
		sprites = self.common()
		slots, groups = [], defaultdict(lambda: ([], []))
		if not self.zoned or any(boss for _, _, _, boss in items):
			sprites |= self.loose
		children = Counter()
		for (kinds, actor, flag, _), (near, seen) in items.items():
			sprites |= self.effect_sprites(kinds - gone) if kinds - gone else set()
			for o in kinds - gone:
				if o not in self.stream:
					sprites |= self.by_object[o]
				elif o not in actor:
					children[o] = sum(n for (_, other, _, _), (n, _) in items.items() if ONE_EACH[o] & other) if o in ONE_EACH else COUNT.get(o, 1)
			streamed = [o for o in actor - gone if o in self.stream]
			if streamed and seen:
				entry = [max(streamed, key=lambda o: (self.stream[o], o))] if turns else streamed
				(slots if flag is None else groups[flag[0]][flag[1]]).extend(entry * seen)
		for before, after in groups.values():
			slots += max(before, after, key=lambda g: sum(self.stream[e] for e in g))
		for o, n in children.items():
			slots += [o] * max(0, n - slots.count(o))
		slots = [o for k, o in enumerate(slots) if o not in ONLY_ONE or o not in slots[:k]]
		for group in TURNS if turns else ():
			both = [o for o in slots if o in group]
			if len(set(both)) > 1:
				keep = max(both, key=lambda o: self.stream[o])
				slots = [o for o in slots if o not in group or o == keep]
		shared = self.shared() & (set(slots) | ANYWHERE & set(self.stream))
		slots = [o for o in slots if o not in shared] + sorted(shared)
		# where many of a kind are together, keeping all its frames is cheaper than a slot for each
		for o, n in Counter(slots).items():
			own = self.by_object[o] - sprites
			if n > 1 and n * self.stream[o] >= resident_tiles(frozenset(own), self.apart()):
				sprites |= own
				slots = [s for s in slots if s != o]
		return sprites, slots

	# The moments of the room, each as the objects that are not there.
	def moments(self):
		return [frozenset(g) for g in MOMENTS.get(self.stage.id, {'always': ()}).values()]

	# Sprites that show themselves in slots beside the boss in this moment.
	def beside_boss(self, gone):
		moment, kinds = BESIDE_BOSS.get(self.stage.id, (None, ()))
		return set().union(*(self.by_object[o] for o in kinds)) if moment and gone == MOMENTS[self.stage.id][moment] else set()

	# Are sprites loaded and dropped while the room is played?
	def apart(self):
		return self.zoned or self.stage.id in MOMENTS

	# Tiles of the sprites that stay: what every place needs is loaded with the room, the rest one by one in a room with zones.
	def resident(self, sprites):
		if not self.apart():
			return resident_tiles(frozenset(sprites))
		common = frozenset(self.common() & sprites)
		return resident_tiles(common) + resident_tiles(frozenset(sprites) - common, True)

	def tiles_at(self, items, gone=frozenset()):
		sprites, slots = self.need(items, gone)
		return self.resident(sprites) + sum(self.stream[o] for o in slots) + self.fixed()

	# The same for the worst moment.
	def tiles_of(self, items):
		return max(self.tiles_at(items, g) for g in self.moments())

	# (most tiles any place and moment of the room needs, tiles missing in all of them together). A place is counted again only
	# when something that is there changed; those that fit with everything loaded always fit.
	def measure(self, limit=TILES):
		most, missing = 0 if self.windows() else self.fixed(), 0
		for n, w in enumerate(self.windows()):
			for g in self.moments():
				if (n, g) in self.easy:
					most = max(most, self.easy[(n, g)])
					continue
				key = n, g, frozenset(o for o in self.stream if o in ANYWHERE or o in self.present(n))
				if key not in self.counted:
					self.counted[key] = self.tiles_at(w, g)
					if not self.stream and self.counted[key] <= limit:
						self.easy[(n, g)] = self.counted[key]
				most = max(most, self.counted[key])
				missing += max(0, self.counted[key] - limit)
		return most, missing

	def tiles(self):
		return self.measure()[0]

	@lru_cache(None)
	def present(self, n):
		return frozenset().union(*(kinds for kinds, _, _, _ in self.windows()[n]))

	# Does this object ever change its picture? A door or a chest is sent once and stays.
	@lru_cache(None)
	def moving(self, o):
		return o not in PARKED.get(self.stage.id, ()) and len({frozenset(q[:4] for q in f.pieces) for s in self.by_object[o] for f in cut.cut_sprite(cut.number_of(s)).values()}) > 1

	# Bytes per frame that moving water takes: its four tiles in each direction that the room has.
	@lru_cache(None)
	def water(self):
		kinds = S.attributes(self.stage.tileset)
		return len({kinds[b] & 3 for b in np.unique(S.blocks(self.stage)).tolist() if kinds[b] in R.CURRENTS}) * (4 * 32 + JOB_COST)

	# Bytes that a frame of this room has left for objects.
	def budget(self):
		return UPLOAD_LIMIT - self.water()

	# Uploads of all slots at a place and moment, largest first, if every object there changes its picture in the same frame. A
	# picture lies in at most two pieces of video memory.
	def jobs(self, items, gone):
		return sorted((self.stream[o] * 32 + 2 * JOB_COST for o in self.need(items, gone)[1] if self.moving(o)), reverse=True)

	# (most bytes of all slots together, frames until all are sent). A picture is sent whole or not at all in one frame.
	def upload(self):
		most, frames = 0, 0
		for w in self.windows():
			for g in self.moments():
				left = []
				jobs = self.jobs(w, g)
				for job in jobs:
					k = next((k for k, room in enumerate(left) if room >= job), None)
					if k is None:
						left.append(self.budget())
						k = -1
					left[k] -= job
				most, frames = max(most, sum(jobs)), max(frames, len(left))
		return most, frames

	# Bytes of the sprites that come and go with the place, if all of them came at once: they have to be sent while the camera
	# moves the distance `ahead`.
	def arriving(self):
		if not self.zoned:
			return 0
		common = self.common()
		return max(resident_tiles(frozenset(self.need(w, g)[0] - common), True) * 32 + len(self.need(w, g)[0] - common) * 2 * JOB_COST for w in self.windows() for g in self.moments())

	# Frames that the camera needs for that distance when Quote moves as fast as he can.
	def frames_to_come(self):
		return int(self.ahead * 16 / CAMERA_SPEED)

	# Tiles of the slot of one object: its largest picture. The four treads of Monster X show the
	# same frame, the upper and the lower half.
	def slot(self, o):
		sprites = self.by_object[o]
		if o == 'OBJ_X_TREAD':
			return max(cut.tile_count(cut.cells_at(sprites, (f,), d)) for f in range(4) for d in (0, 1))
		if o == 'OBJ_XP':
			return sum(cut.slot_of(s) for s in sprites)
		return max(cut.slot_of(s) for s in sprites)

	def single(self, kind):
		return bool(self.listed[kind]) and kind not in self.child or kind in COUNT or kind in ONE_EACH or kind in ANYWHERE or kind in IN_STEP.get(self.stage.id, ())

	# Stream the objects that save the most tiles until the room fits. Objects that share a sprite are taken together.
	def solve(self, limit=TILES, zoned=False, ahead=AHEAD):
		self.zoned, self.ahead = zoned, ahead
		self.windows.cache_clear()
		self.present.cache_clear()
		self.counted, self.easy = {}, {}
		self.stream = {}
		self.everything = self.tiles()
		by_sprite = defaultdict(set)
		for o, sprites in self.by_object.items():
			for s in sprites:
				by_sprite[s].add(o)
		choices = {frozenset(v) for v in by_sprite.values()} | {frozenset([o]) for o, s in self.by_object.items() if s}
		def goes(o):										# a picture has to go into one frame, or it would be seen half changed
			return self.single(o) and (self.slot(o) * 32 + 2 * JOB_COST <= self.budget() or not self.moving(o))
		choices = sorted((g for g in choices if all(goes(o) for o in g)), key=sorted)
		while self.tiles() > limit:
			missing, best, before = self.measure(limit)[1], None, self.upload()[0]
			for g in choices:
				new = [o for o in g if o not in self.stream]
				for o in new:
					self.stream[o] = self.slot(o)
				gain = missing - self.measure(limit)[1]
				if new and gain > 0:			# most tiles for the fewest bytes
					worth = gain / (200 + self.upload()[0] - before)
					if best is None or worth > best[0]:
						best = worth, None, sorted(new)
				for o in new:
					del self.stream[o]
			if not best:
				break
			for o in best[2]:
				self.stream[o] = self.slot(o)
		return self.tiles()


UPLOAD_LIMIT = VBLANK - SPRITE_TABLE - MAP_UPLOADS - PLAYER_UPLOADS


# One room, fitted: first with everything loaded, then with only what is near the screen, if that is needed.
def fitted(stage):
	r = Room(stage)
	if r.solve() > TILES:
		r.whole = r.tiles()
		for ahead in (AHEAD,) + NARROW:
			if r.solve(zoned=True, ahead=ahead) <= TILES:
				break
	return r


@lru_cache(None)
def rooms():
	with get_context('fork').Pool(6) as pool:
		return pool.map(fitted, S.stages(), 1)


if __name__ == '__main__':
	print('weapon slot', weapon_slot(), {w: [cut.tile_count(set().union(*(cut.cells_of(s) for s in full(l)))) for l in v] for w, v in WEAPONS.items()})
	print('always', cut.tile_count(set().union(*(cut.cells_of(s) for s in full(ALWAYS)))), 'upload limit', UPLOAD_LIMIT)
	for r in sorted(rooms(), key=lambda r: -r.everything):
		if r.everything > 400:
			print(r.stage.id, r.stage.file, r.everything, '->', r.tiles(), 'OVER' if r.tiles() > TILES else '', 'upload %d bytes in %d frames of %d' % (*r.upload(), r.budget()), 'arriving %d in %d' % (r.arriving(), r.frames_to_come() if r.zoned else 0),
				{k[4:]: v for k, v in r.stream.items()})
