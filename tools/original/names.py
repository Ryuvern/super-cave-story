# Cave Story for the SNES, by Ryuvern, 2027. Licence: GPLv3, see LICENCES.md
"""Names for the memory and the routines of the original program.

The original program has no names in it. Each one here stands on what the instructions do with the place.
A name that ends in a question mark in a listing is a register whose origin is unknown.
"""

import bisect

from program import OBJECT_TABLE, OBJECT_TYPES

BOSS_TABLE = 0x498AEC
BOSS_TYPES = 10
EFFECT_TABLE = 0x48F8C0
EFFECT_TYPES = 18
SHOT_ROUTINE = 0x408FC0		# calls the routine of each shot; the choice is a switch, not a table
SHOT_TYPES = 46
SHOT_DATA = 0x48F048		# 44 bytes for each shot type
BOSS_CODE = (0x472FF0, 0x480C00)	# the boss routines and their helpers

RECORDS = {
	"object": {"size": 0xAC, "pointers": {0xA8: "object"}, "fields": {
		0x00: ("alive", "flags"), 0x04: ("touch", "flags"),
		0x08: ("x", "position"), 0x0C: ("y", "position"),
		0x10: ("xspeed", "speed"), 0x14: ("yspeed", "speed"),
		0x18: ("xspeed2", "speed"), 0x1C: ("yspeed2", "speed"),
		0x20: ("count1", "count"), 0x24: ("count2", "count"),
		0x28: ("type", "count"), 0x2C: ("flag", "count"), 0x30: ("event", "count"),
		0x34: ("picture", "count"), 0x38: ("hurt_sound", "count"), 0x3C: ("death_sound", "count"),
		0x40: ("hp", "count"), 0x44: ("exp", "count"), 0x48: ("size", "count"),
		0x4C: ("direction", "count"), 0x50: ("bits", "flags"),
		0x54: ("rect.left", "count"), 0x58: ("rect.top", "count"), 0x5C: ("rect.right", "count"), 0x60: ("rect.bottom", "count"),
		0x64: ("frame_timer", "count"), 0x68: ("frame", "count"),
		0x6C: ("count3", "count"), 0x70: ("count4", "count"),
		0x74: ("state", "count"), 0x78: ("timer", "count"),
		0x7C: ("hit_front", "position"), 0x80: ("hit_top", "position"), 0x84: ("hit_back", "position"), 0x88: ("hit_bottom", "position"),
		0x8C: ("view_front", "position"), 0x90: ("view_top", "position"), 0x94: ("view_back", "position"), 0x98: ("view_bottom", "position"),
		0x9C: ("shaking", "count"), 0xA0: ("damage_shown", "count"), 0xA4: ("damage", "count"),
		0xA8: ("parent", None)}},
	"shot": {"size": 0x80, "pointers": {}, "fields": {
		0x00: ("touch", "flags"), 0x04: ("type", "count"), 0x08: ("bits", "flags"), 0x0C: ("alive", "flags"),
		0x10: ("x", "position"), 0x14: ("y", "position"), 0x18: ("xspeed", "speed"), 0x1C: ("yspeed", "speed"),
		0x20: ("xmark", "position"), 0x24: ("ymark", "position"),
		0x28: ("state", "count"), 0x2C: ("timer", "count"), 0x30: ("frame_timer", "count"), 0x34: ("frame", "count"),
		0x38: ("direction", "count"),
		0x3C: ("rect.left", "count"), 0x40: ("rect.top", "count"), 0x44: ("rect.right", "count"), 0x48: ("rect.bottom", "count"),
		0x4C: ("age", "count"), 0x50: ("count2", "count"), 0x54: ("lifetime", "count"), 0x58: ("damage", "count"), 0x5C: ("hits", "count"),
		0x60: ("enemy_x", "position"), 0x64: ("enemy_y", "position"), 0x68: ("block_x", "position"), 0x6C: ("block_y", "position"),
		0x70: ("view_front", "position"), 0x74: ("view_top", "position"), 0x78: ("view_back", "position"), 0x7C: ("view_bottom", "position")}},
	"effect": {"size": 0x44, "pointers": {}, "fields": {
		0x00: ("alive", "flags"), 0x04: ("type", "count"), 0x08: ("direction", "count"),
		0x0C: ("x", "position"), 0x10: ("y", "position"), 0x14: ("xspeed", "speed"), 0x18: ("yspeed", "speed"),
		0x1C: ("state", "count"), 0x20: ("timer", "count"), 0x24: ("frame", "count"), 0x28: ("frame_timer", "count"),
		0x2C: ("view_left", "position"), 0x30: ("view_top", "position"),
		0x34: ("rect.left", "count"), 0x38: ("rect.top", "count"), 0x3C: ("rect.right", "count"), 0x40: ("rect.bottom", "count")}},
	"weapon": {"size": 20, "pointers": {}, "fields": {
		0x00: ("number", "count"), 0x04: ("level", "count"), 0x08: ("exp", "count"), 0x0C: ("max_ammo", "count"), 0x10: ("ammo", "count")}},
}

ARRAYS = [
	{"record": "object", "base": 0x4A6220, "count": 512, "name": "objects"},
	{"record": "object", "base": 0x4BBA58, "count": 20, "name": "boss"},
	{"record": "shot", "base": 0x499C98, "count": 64, "name": "shots"},
	{"record": "effect", "base": 0x49BCA8, "count": 64, "name": "effects"},
	{"record": "weapon", "base": 0x499BC8, "count": 8, "name": "weapons"},
]

GLOBALS = {
	0x49E638: ("player.flags", "flags"), 0x49E63C: ("player.touch", "flags"), 0x49E640: ("player.direction", "count"),
	0x49E644: ("player.looks_up", "count"), 0x49E648: ("player.looks_down", "count"),
	0x49E64C: ("player.unit", "count"), 0x49E650: ("player.equipment", "flags"),
	0x49E654: ("player.x", "position"), 0x49E658: ("player.y", "position"),
	0x49E65C: ("player.camera_x", "position"), 0x49E660: ("player.camera_y", "position"),
	0x49E664: ("player.look_x", "position"), 0x49E668: ("player.look_y", "position"),
	0x49E66C: ("player.xspeed", "speed"), 0x49E670: ("player.yspeed", "speed"),
	0x49E674: ("player.frame_timer", "count"), 0x49E678: ("player.frame", "count"),
	0x49E67C: ("player.hit_front", "position"), 0x49E680: ("player.hit_top", "position"),
	0x49E684: ("player.hit_back", "position"), 0x49E688: ("player.hit_bottom", "position"),
	0x49E68C: ("player.view_front", "position"), 0x49E690: ("player.view_top", "position"),
	0x49E694: ("player.view_back", "position"), 0x49E698: ("player.view_bottom", "position"),
	0x49E69C: ("player.rect.left", "count"), 0x49E6A0: ("player.rect.top", "count"),
	0x49E6A4: ("player.rect.right", "count"), 0x49E6A8: ("player.rect.bottom", "count"),
	0x49E6C0: ("player.exp_blink", "count"), 0x49E6C4: ("player.exp_shown", "count"),
	0x49E6C8: ("player.invincible", "count"), 0x49E6CC: ("player.hp", "count"), 0x49E6CE: ("player.stars", "count"),
	0x49E6D0: ("player.max_hp", "count"), 0x49E6D4: ("player.hp_bar", "count"),
	0x49E6DC: ("player.air", "count"), 0x49E6E0: ("player.air_shown", "count"),
	0x49E6E4: ("player.splashed", "count"), 0x49E6E5: ("player.question", "count"),
	0x49E6E6: ("player.boost_way", "count"), 0x49E6E8: ("player.boost_fuel", "count"),
	0x49E6EC: ("noise.kind", "count"), 0x49E6F0: ("noise.pitch", "count"),
	0x49E210: ("buttons.held", "flags"), 0x49E214: ("buttons.pressed", "flags"),
	0x493610: ("key.jump", "flags"), 0x493614: ("key.shoot", "flags"),
	0x493618: ("key.next_weapon", "flags"), 0x49361C: ("key.previous_weapon", "flags"),
	0x493620: ("key.inventory", "flags"), 0x493624: ("key.map", "flags"), 0x493628: ("key.ok", "flags"), 0x49362C: ("key.cancel", "flags"),
	0x493630: ("key.left", "flags"), 0x493634: ("key.up", "flags"), 0x493638: ("key.right", "flags"), 0x49363C: ("key.down", "flags"),
	0x49E1E8: ("game.flags", "flags"), 0x49E1EC: ("game.steps", "count"),
	0x49E480: ("map.tiles", None), 0x49E484: ("map.attributes", None),
	0x49E586: ("map.width", "count"), 0x49E588: ("map.height", "count"),
	0x499C88: ("background.kind", "count"), 0x499C68: ("weapon.selected", "count"), 0x499C90: ("water.y", "position"),
	0x49E1C8: ("camera.x", "position"), 0x49E1CC: ("camera.y", "position"),
	0x49E1D0: ("camera.follow_x", None), 0x49E1D4: ("camera.follow_y", None), 0x49E1D8: ("camera.divisor", "count"),
	0x49E1DC: ("quake.small", "count"), 0x49E1E0: ("quake.large", "count"),
	0x4BBA34: ("npc_table", None), 0x4A5AD8: ("script.text", None), 0x4A5ADC: ("script.mode", "count"), 0x4A5AE0: ("script.at", "count"),
	0x493660: ("weapon_exp_table", "count"), 0x48C69C: ("0.0", None),
}

# start -> (name, how to show each argument)
ROUTINES = {
	0x40F350: ("random", [None, None]),
	0x420640: ("sound", [":sound", "mode"]),
	0x4207E0: ("load_sound", []),
	0x46EFD0: ("create_object", [":object type", "x:position", "y:position", "xspeed:speed", "yspeed:speed", "direction", "parent:pointer", "from place:count"]),
	0x46EE50: ("load_object_data", [":pointer"]),
	0x46F150: ("smoke_right", ["x:position", "y:position", "spread:position", "count:count"]),
	0x46F200: ("smoke_up", ["x:position", "y:position", "spread:position", "count:count"]),
	0x46F2B0: ("drop_exp", ["x:position", "y:position", "exp:count"]),
	0x46F430: ("drop_missiles", ["x:position", "y:position", "amount:count"]),
	0x46F630: ("drop_heart", ["x:position", "y:position", "amount:count"]),
	0x46F760: ("become_vanishing_object", [":pointer"]),
	0x471B80: ("object_dies", [":pointer", "becomes type 3:count"]),
	0x4702D0: ("delete_objects_of_type", [":object type", "with smoke"]),
	0x40AC90: ("create_effect", ["x:position", "y:position", "effect", "direction"]),
	0x403F80: ("create_shot", ["shot", "x:position", "y:position", "direction"]),
	0x403C40: ("count_shots_of_weapon", ["weapon"]),
	0x403CB0: ("count_shots_of_type", ["shot"]),
	0x4095C0: ("missile_or_blade_flying", []),
	0x4258B0: ("sin", [":byte"]), 0x4258C0: ("cos", [":byte"]), 0x4258E0: ("angle", ["dx:position", "dy:position"]),
	0x40F310: ("quake_small", ["steps:count"]), 0x40F320: ("quake_large", ["steps:count"]),
	0x40F220: ("camera_follows_player", ["divisor"]),
	0x40EA70: ("start_flash", ["x:position", "y:position", "kind"]),
	0x419910: ("hurt_player", ["damage:count"]), 0x4196F0: ("add_exp", ["exp:count"]), 0x419BA0: ("add_ammo", ["super:count", "amount:count"]),
	0x419C60: ("heal_player", ["hp"]),
	0x421990: ("start_script", ["event:count"]), 0x421900: ("read_script_number", ["at"]),
	0x421AF0: ("jump_to_event", ["event:count"]), 0x40E970: ("set_skip_flag", ["flag:count"]), 0x40E9C0: ("clear_skip_flag", ["flag:count"]),
	0x40EA10: ("skip_flag_is_set", ["flag:count"]), 0x420BE0: ("load_stage", ["stage:count", "event:count", "column:count", "row:count"]),
	0x416AC0: ("place_player", ["x:position", "y:position"]), 0x420EE0: ("play_song", ["song:count"]), 0x472940: ("set_boss_state", ["state:count"]),
	0x472740: ("start_boss", ["boss:count"]), 0x470250: ("delete_objects_by_event", ["event:count"]),
	0x46FAB0: ("change_object_type", ["event:count", "type:object type", "direction:count"]),
	0x46FD10: ("change_object_type_and_talk", ["event:count", "type:object type", "direction:count"]),
	0x46FF90: ("set_object_state", ["event:count", "state:count", "direction:count"]),
	0x470060: ("move_object", ["event:count", "x:position", "y:position", "direction:count"]),
	0x4704F0: ("event_object_exists", ["event:count"]), 0x470490: ("type_object_exists", [":object type"]),
	0x40E890: ("set_flag", ["flag:count"]), 0x40E8E0: ("clear_flag", ["flag:count"]), 0x40E930: ("flag_is_set", ["flag:count"]),
	0x4139A0: ("tile_attribute", ["column", "row"]), 0x413A20: ("break_tile", ["column", "row"]),
	0x413A60: ("change_tile", ["column", "row", "tile:count"]), 0x413A00: ("clear_tile", ["column", "row"]),
	0x40C3C0: ("draw", ["area:pointer", "at x", "at y", "from:pointer", "picture"]),
	0x425BF0: ("show_number", ["x:pointer", "y:pointer", "value"]),
	0x416CC0: ("start_noise", ["kind", "pitch"]), 0x416D40: ("stop_noise", []), 0x420720: ("sound_pitch", [":sound", "pitch"]),
	0x4705C0: ("object_block", [":pointer", "column", "row"]), 0x4710B0: ("object_water", [":pointer", "column", "row"]),
	0x4029B0: ("shot_breakable_block", ["column", "row", ":pointer"]), 0x402B30: ("shot_blocks", ["column", "row", "attributes", ":pointer"]),
	0x402F50: ("shot_hits_wall", [":pointer"]),
	0x416E30: ("player_block", ["column", "row"]), 0x417A50: ("player_water", ["column", "row"]),
	0x417AE0: ("player_spikes", ["column", "row"]), 0x417B70: ("player_wet_spikes", ["column", "row"]),
	0x4187F0: ("touch_soft_solid", [":pointer"]), 0x418C20: ("touch_hard_solid", [":pointer"]), 0x418B10: ("touch_centre", [":pointer"]),
	0x480D30: ("memset", [":pointer", "value", "bytes"]),
	0x401FA0: ("use_ammo", ["amount"]), 0x402240: ("select_first_weapon", []),
}

# Routines that change nothing in memory except the random generator: values read before the call are still right after it.
PURE_ROUTINES = {0x40F350, 0x4258B0, 0x4258C0, 0x4258E0, 0x40E930, 0x4139A0, 0x403C40, 0x403CB0, 0x4095C0}

ROUTINE_ARGUMENTS = {
	0x4187F0: [("obj", "object")], 0x418B10: [("obj", "object")], 0x418C20: [("obj", "object")],
	0x471B80: [("obj", "object"), ("becomes_type_3", None)], 0x46F760: [("obj", "object")], 0x46EE50: [("obj", "object")],
	0x46F2B0: [("x", None), ("y", None), ("exp", None)],
	0x402F50: [("shot", "shot")], 0x4029B0: [("column", None), ("row", None), ("shot", "shot")],
	0x402B30: [("column", None), ("row", None), ("attributes", None), ("shot", "shot")],
	0x4168C0: [("in_control", None)], 0x4156C0: [("in_control", None)], 0x416470: [("in_control", None)], 0x414BF0: [("in_control", None)],
}
for start in (0x4705C0, 0x470870, 0x470970, 0x470A70, 0x470B70, 0x470C70, 0x470D80, 0x470E90, 0x470FA0, 0x4710B0):
	ROUTINE_ARGUMENTS[start] = [("obj", "object"), ("column", None), ("row", None)]
for start in range(0x4171D0, 0x417E40, 0x10):
	ROUTINE_ARGUMENTS[start] = [("column", None), ("row", None)]
for start in (0x416E30,):
	ROUTINE_ARGUMENTS[start] = [("column", None), ("row", None)]
# One routine for each kind of slope tile; attribute 0x50-0x57 (in water 0x70-0x77).
for number, (one, two, three) in enumerate(zip(
		(0x470870, 0x470970, 0x470A70, 0x470B70, 0x470C70, 0x470D80, 0x470E90, 0x470FA0),
		(0x4171D0, 0x4172E0, 0x4173F0, 0x417500, 0x417610, 0x417720, 0x417830, 0x417940),
		(0x402FC0, 0x4030B0, 0x4031A0, 0x403290, 0x403380, 0x403470, 0x403560, 0x403650))):
	ROUTINES[one] = ("object_slope_%x" % (0x50 + number), [":pointer", "column", "row"])
	ROUTINES[two] = ("player_slope_%x" % (0x50 + number), ["column", "row"])
	ROUTINES[three] = ("shot_slope_%x" % (0x50 + number), ["column", "row", ":pointer"])
	ROUTINE_ARGUMENTS[three] = [("column", None), ("row", None), ("shot", "shot")]
for number, start in enumerate((0x417C00, 0x417C90, 0x417D20, 0x417DB0)):
	ROUTINES[start] = ("player_current_%x" % (0x80 + number), ["column", "row"])

TOUCH = {0x1: "wall left", 0x2: "ceiling", 0x4: "wall right", 0x8: "floor", 0x10: "slope down to the left", 0x20: "slope down to the right",
	0x40: "ceiling slope, lower right", 0x80: "ceiling slope, lower left", 0x100: "water", 0x200: "block", 0x400: "spikes", 0x800: "wet spikes",
	0x1000: "current left", 0x2000: "current up", 0x4000: "current right", 0x8000: "current down",
	0x10000: "slope tile 0x54", 0x20000: "slope tile 0x55", 0x40000: "slope tile 0x56", 0x80000: "slope tile 0x57"}
FLAGS = {
	"object touch": TOUCH, "shot touch": TOUCH, "player.touch": TOUCH,
	"object bits": {0x1: "soft solid", 0x2: "passes tile 0x44", 0x4: "stops shots", 0x8: "ignores walls", 0x10: "throws player up",
		0x20: "can be shot", 0x40: "hard solid", 0x80: "hurts only where it moves", 0x100: "script when touched", 0x200: "script when killed",
		0x800: "appears when flag set", 0x1000: "faces right", 0x2000: "script when talked to", 0x4000: "gone when flag set",
		0x8000: "shows damage"},
	"object alive": {0x80: "alive", 0x8: "killed"}, "shot alive": {0x80: "alive"},
	"shot bits": {0x4: "ignores walls", 0x8: "stopped at walls", 0x10: "keeps going at a shield", 0x20: "ends at a block it breaks", 0x40: "goes on through blocks it breaks"},
	"player.flags": {0x1: "looking down to talk", 0x2: "hidden", 0x4: "walking", 0x20: "in wind", 0x80: "alive"},
	"player.equipment": {0x1: "Booster 0.8", 0x2: "Map System", 0x4: "Arms Barrier", 0x8: "Turbocharge", 0x10: "Air Tank",
		0x20: "Booster 2.0", 0x40: "Mimiga Mask", 0x80: "Whimsical Star", 0x100: "Nemesis"},
	"game.flags": {0x1: "world moves", 0x2: "player has control", 0x4: "script runs", 0x8: "credits"},
}

EFFECTS = {2: "shot stops", 3: "shot ends", 5: "sleeping", 7: "booster smoke", 8: "drowned player", 9: "question mark", 10: "level up or down", 11: "hit",
	12: "flash", 13: "head bump"}

ROUTINE_TITLES = {
	0x410400: "one step of the game, in order",
	0x4156C0: "player: walking, jumping, booster, water", 0x416470: "player: floating (unit 1)", 0x4168C0: "player: one step",
	0x416990: "player: air and drowning", 0x414BF0: "player: picture", 0x417E40: "player against the map",
	0x416E30: "player against a block", 0x4187F0: "player against a soft solid object", 0x418C20: "player against a hard solid object",
	0x418B10: "player's centre against an object's box", 0x419030: "player against objects: pick-ups, scripts, damage",
	0x419450: "player against boss parts", 0x419910: "player is hurt",
	0x4196F0: "experience, level up", 0x471160: "objects against the map", 0x473080: "boss parts against the map",
	0x471D50: "shots against objects", 0x472950: "shots against boss parts", 0x471B80: "object dies: smoke, drops",
	0x46FA00: "objects: one step", 0x473000: "boss: one step", 0x408FC0: "shots: one step", 0x40AB50: "effects: one step",
	0x421040: "the three stars that circle the player", 0x402370: "background: one step", 0x426360: "rising numbers: one step",
	0x40EDE0: "flash: one step", 0x46FAB0: "script command <CNP: change an object's type", 0x46FD10: "script command <INP",
	0x46FF90: "script command <ANP: set an object's state", 0x470060: "script command <MNP: move an object",
	0x470250: "script command <DNP: delete objects by event",
	0x41DBD0: "fires the Snake", 0x41DE60: "fires the Polar Star", 0x41E110: "fires the Fireball", 0x41E3D0: "fires the Machine Gun",
	0x41E7B0: "fires missiles", 0x41EFD0: "fires the Bubbler, level 1", 0x41F280: "fires the Bubbler, levels 2 and 3", 0x41F580: "throws the Blade",
	0x41F710: "fires the Nemesis", 0x41FA10: "charges and fires the Spur", 0x420BE0: "loads a stage",
	0x46F2B0: "drops experience", 0x46F430: "drops missiles", 0x46F630: "drops a heart", 0x419BA0: "picks up missiles", 0x419C60: "heals",
	0x40EE70: "camera", 0x403740: "shots against the map", 0x422510: "scripts", 0x41FE70: "firing", 0x46EB50: "objects of a map",
}

_object_names = None


def set_object_names(names):
	global _object_names
	_object_names = names


def object_name(number):
	return _object_names.get(number, "") if _object_names else ""


def object_routines(program):
	return [program.u32(OBJECT_TABLE + number * 4) for number in range(OBJECT_TYPES)]


def boss_routines(program):
	return [program.u32(BOSS_TABLE + number * 4) for number in range(BOSS_TYPES)]


def effect_routines(program):
	return [program.u32(EFFECT_TABLE + number * 4) for number in range(EFFECT_TYPES)]


def arguments_of(program, start):
	"""position -> (name, record it points to or None)"""
	if not hasattr(program, "known_arguments"):
		known = {address: list(arguments) for address, arguments in ROUTINE_ARGUMENTS.items()}
		for address in object_routines(program) + boss_routines(program):
			known[address] = [("obj", "object")]
		for address in effect_routines(program):
			known[address] = [("effect", "effect")]
		first = bisect.bisect_left(program.sorted_starts, BOSS_CODE[0])
		last = bisect.bisect_left(program.sorted_starts, BOSS_CODE[1])
		for address in program.sorted_starts[first:last]:
			known.setdefault(address, [("obj", "object")])
		first = bisect.bisect_left(program.sorted_starts, 0x404160)
		last = bisect.bisect_left(program.sorted_starts, SHOT_ROUTINE)
		for address in program.sorted_starts[first:last]:
			known.setdefault(address, [("shot", "shot"), ("level", None)])
		program.known_arguments = known
	return dict(enumerate(program.known_arguments.get(start, [])))
