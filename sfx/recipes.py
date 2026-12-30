# Cave Story for the SNES, by Ryuvern, 2027. Licence: GPLv3, see LICENCES.md
"""How each effect is played on one voice. The numbers of the original effects are not in here.

The names are those of NXEngine's list of sounds (SoundManager.h). A recipe balances its error against the original
with the bytes it costs.
"""
from dataclasses import dataclass, field


@dataclass
class Wave:
	"""One part of the effect on a shared single-period sample."""
	part: int = 0
	until: int | float = None	# ends with this part, or after this many seconds (a float), or at the end of the effect
	tolerance: float = None		# allowed pitch error in cents
	size: int = None			# samples in the round


@dataclass
class Loop:
	"""Several parts in one loop of their own, see sources.mix()."""
	parts: list
	lead: int
	rate: int
	options: dict = field(default_factory=dict)
	until: int | float = None
	tolerance: float = None


@dataclass
class Hiss:
	"""The noise generator of the S-DSP, see sources.hiss()."""
	lead: int = None
	until: int | float = None
	tolerance: float = None
	decibels: float = 1.0


def noisy(parts, lead, rate, steps, fresh=False): return Loop(parts, lead, rate, dict(steps=steps, fresh=fresh))


def tonal(parts, lead, rate, longest=.012): return Loop(parts, lead, rate, dict(longest=longest))


ONE_PART = [Wave()]

RECIPES = {
	50: [tonal([0, 1], 0, 16000)],
	55: [tonal([0, 1], 0, 44000)],
	117: [noisy([1, 0], 1, 22000, 128, fresh=True)],
}

# The game never plays these as they are stored. 40 and 41 are one sound: the scripts and the Core start both together, endlessly, at
# (10 * speed + 100) samples per second with speed 400 (rivers) or 1000 (the Core), the second one 100 faster. Here each of the two
# speeds is one effect with both sounds in it. 58, the helicopter, is repeated endlessly.
STREAM_SPEEDS = {40: (400, 500), 41: (1000, 1100)}
STREAM_SECONDS = 2.0
HEARD_PERIODS = {58: 12}		# repetitions in the comparison with the original

NAMES = {
	1: 'menu_move', 2: 'msg', 3: 'bonk_head', 4: 'switch_weapon', 5: 'menu_prompt', 6: 'hoppy_jump', 11: 'door', 12: 'block_destroy',
	14: 'get_xp', 15: 'player_jump', 16: 'player_hurt', 17: 'player_die', 18: 'menu_select', 20: 'health_refill', 21: 'bubble',
	22: 'chest_open', 23: 'thud', 24: 'player_walk', 25: 'funny_explode', 26: 'quake', 27: 'level_up', 28: 'shot_hit', 29: 'teleport',
	30: 'enemy_jump', 31: 'tink', 32: 'polar_star_l1_2', 33: 'snake_fire', 34: 'fireball', 35: 'explosion1', 37: 'gun_click',
	38: 'get_item', 39: 'em_fire', 40: 'stream_river', 41: 'stream_core', 42: 'get_missile', 43: 'computer_beep', 44: 'missile_hit',
	45: 'xp_bounce', 46: 'ironh_shot_fly', 47: 'explosion2', 48: 'bubbler_fire', 49: 'polar_star_l3', 50: 'enemy_squeak',
	51: 'enemy_hurt', 52: 'enemy_hurt_big', 53: 'enemy_hurt_small', 54: 'enemy_hurt_cool', 55: 'enemy_squeak2', 56: 'splash',
	57: 'enemy_damage', 58: 'propellor', 59: 'spur_charge_1', 60: 'spur_charge_2', 61: 'spur_charge_3', 62: 'spur_fire_1',
	63: 'spur_fire_2', 64: 'spur_fire_3', 65: 'spur_maxed', 70: 'expl_small', 71: 'little_crash', 72: 'big_crash',
	100: 'bubbler_launch', 101: 'lightning_strike', 102: 'jaws', 103: 'charge_gun', 104: 'sound_104', 105: 'puppy_bark', 106: 'slash',
	107: 'block_move', 108: 'igor_jump', 109: 'critter_fly', 110: 'droll_shot_fly', 111: 'motor_run', 112: 'motor_skip', 113: 'booster',
	114: 'core_hurt', 115: 'core_thrust', 116: 'core_charge', 117: 'nemesis_fire',
}
