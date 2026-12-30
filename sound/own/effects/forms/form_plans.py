# Cave Story for the SNES, by Ryuvern, 2027. Licence: GPLv3, see LICENCES.md
"""Which form each effect has that is played from the sound memory: how its samples and orders are made out of the original's own program. Chosen for the ear
beside the original; only settings stand here, nothing of the sounds.

FORMS {number of the effect: {'one': a form for one voice, 'two': a form for two, if it has one}}. A form: (which maker, its settings[, how it is written again in steps of 2 ms])
	waves		form_waves.py		rounds		form_rounds.py: (function, settings, how often it is corrected[, dB more for the tops])		pieces		form_pieces.py
	first		the form of sfx/convert.py
	exact		sfx/recipes.py's recipe with other settings, exact in every tick, then written in orders
The order of the table is that of how often the player hears them; the first sound of a name keeps the name."""
from recipes import Hiss, Loop, Wave

JOINED = {'tied': True}			# its sounds follow each other without a new start
P57, P70, P39, P51, P52, P71 = 0.22675736961451248, 0.05442176870748299, 0.12244897959183675, 0.07168000000000001, 0.022400000000000003, 0.08707482993197278


def one(kind, *how, **more): return {'one': (kind, *how), **more}


def pieces(*voice, tick=.002, level=1, second=None): return 'pieces', {'tick': tick, 'level': level, 'voices': [list(voice)] + ([list(second)] if second else [])}


def single(part, per, t1, t0=0, **more): return {'kind': 'single', 'part': part, 'per': per, 't0': t0, 't1': t1, **more}


def cutout(which, guide, rate, milliseconds, t1, t0=0, **more): return {'kind': 'cutout', 'which': which, 'guide': guide, 'rate': rate, 'milliseconds': milliseconds, 't0': t0, 't1': t1, **more}


def loop(which, guide, rate, steps, t1, t0=0, **more): return {'kind': 'loop', 'which': which, 'guide': guide, 'rate': rate, 'steps': steps, 't0': t0, 't1': t1, **more}


def grid(parts, rate, until=None, **more): return Loop(parts, 0, rate, {**more, 'grid': True}, until)


FORMS = {
	2: one('rounds', 'two_tones', dict(at=80, q1=.95, q2=.4, size=64, tick=2, wv=3, wp=20), 2, 6),
	45: one('waves', dict(steps=[grid([0], 44100, .0544, seconds=.0056689, window=(0, .15)), grid([0], 44100, .1134, seconds=.0056689, window=(.0720, .5)), grid([0], 44100, seconds=.0056689, window=(.6250, 1))], cents=12, db=1, coarse=True, fit=1), JOINED),
	32: one('waves', dict(steps=[Wave(0)], cents=140, db=2, coarse=True, finer=2, start=44, start_rate=16000), two=('waves', dict(steps=[Wave(0, size=512)], cents=120, db=2, **{'with': dict(steps=[Wave(1)], coarse=False, finer=1)}))),
	28: one('waves', dict(steps=[grid([0, 1], 18880, steps=38, fresh=False)], cents=60, db=1.5, coarse=True, finer=1.25, start=16, fit=3)),
	34: one('waves', dict(steps=[grid([0], 16048, steps=22)], cents=60, db=3, finer=1.5, start=24, start_rate=22050, top=24, fit=1)),
	24: one('waves', dict(steps=[grid([0], 7966, longest=.0023)], cents=90, db=1, finer=.75, start=44, start_rate=22050, tick=4, top=24, fit=2)),
	113: one('waves', dict(steps=[Wave(0)], cents=12, db=.5, coarse=True, finer=2, fit=3)),
	37: one('waves', dict(steps=[grid([0, 1], 22050, steps=211, fresh=True)], cents=60, db=1, tick=4, top=18, fit=2)),
	49: one('waves', dict(steps=[grid([0, 1], 22050, 1, steps=109, fresh=False), Hiss(0)], cents=140, db=3, coarse=True, start=14, start_rate=11025, fit=2),
		two=('waves', dict(steps=[Wave(0, size=1024)], cents=140, db=2, tick=4, fit=1, **{'with': dict(steps=[Wave(1)], cents=140, db=3, finer=1, top=12, coarse=False)}))),
	15: one('waves', dict(steps=[Wave(0)], db=2, finer=2)),
	109: one(*pieces(single(0, 1, .18140589569160998, cents=80, gain=.94), level=.5)),
	23: one('waves', dict(steps=[grid([0], 22050, longest=.008, window=(0, .8))], db=2, coarse=True, fit=2)),
	112: one(*pieces(single(0, 256, .1360544217687075, coarse=True, top=18, gain=.94, cents=25))),
	46: one(*pieces(single(0, 4, .09070294784580499, cents=140, gain=.8))),
	111: one(*pieces(single(0, 512, .1360544217687075, coarse=True, top=18, gain=.8))),
	117: one('exact', dict(tick=2, coarse=True, finer=1.5), {'tied': None}),
	52: one(*pieces(single(0, 256, P52, gain=1.35, front=5, cents=45, coarse=True), loop([0, 1], {0: .5, 1: .5}, 26000, 24, .9070294784580499, P52, decibels=1.8, colour=.8, top=15, gain=1.13, cents=25), level=.5)),
	54: one(*pieces(loop([0, 1], {0: .3, 1: .7}, 40000, 64, .36281179138321995, top=15, decibels=1.2, part=[0, .35], cents=80, gain=.94), tick=.004),
		two=pieces(single(0, 16, .36281179138321995, cents=80), second=[single(1, 4, .36281179138321995, decibels=1.8, cents=140)], tick=.003, level=.5)),
	39: one(*pieces(cutout([0, 1, 2], {0: 0, 1: 0, 2: 1}, 14000, 20, P39, colour=.4, cents=80, top=18, front=8, gain=.88), single(1, 64, .22675736961451248, P39, decibels=.8, gain=.88, cents=80), tick=.008)),
	12: one('rounds', 'blend_then_table', dict(steps=48, rate=14000, tick=4, coarse=True, wv=8, wp=10, limit=18), 1, 10),
	1: one('rounds', 'with_round', dict(of=1, typical=.55, tick=2), 1),
	31: one('waves', dict(steps=[grid([0], 44100, longest=.003)], cents=140, db=2, finer=2, fit=3)),
	110: one(*pieces(single(0, 4, .18140589569160998, decibels=1.2), tick=.003)),
	26: one('rounds', 'chain_tone', dict(ms=20, rate=8000, size=128, qs=((130, .6), (None, .4)), tick=4, wp=30, wv=3), 0),
	107: one('rounds', 'piece', dict(size=1152, turns=64, begin=.03, tick=4, fade=48, wv=3, limit=18, roll=9), 2, 6),
	70: one(*pieces(cutout([0, 1], {0: 0, 1: 1}, 19000, 8, P70, cents=25, place=.2, top=15, gain=.88, decibels=1.2), single(0, 4, .45351473922902497, P70, gain=1.06, decibels=1.8), tick=.004)),
	30: one(*pieces(cutout([0], {0: 1}, 22000, 8, .45351473922902497, cents=25, colour=.8, decibels=.5, top=4, place=.3, gain=.8), tick=.003, level=.5)),
	106: one('waves', dict(steps=[Wave(1, size=1024)], cents=140, db=3, coarse=True, tick=4, fit=2), two=('waves', dict(steps=[Wave(1)], db=3, coarse=True, finer=2, tick=4, fit=1, **{'with': dict(steps=[Wave(0)], coarse=False, finer=1)}))),
	14: one('waves', dict(steps=[grid([0], 32000, .0680, longest=.003, window=(0, .12)), grid([0], 32000, longest=.003, window=(.15, 1))], cents=60, db=2, fit=3), JOINED),
	114: one(*pieces(cutout([0, 1], {0: 0, 1: 1}, 19000, 27, .54421768707483, gain=.88, front=8, place=.05, decibels=1.8, cents=140), tick=.008)),
	3: one('waves', dict(steps=[Wave(0)], finer=.75, top=15, fit=3)),
	51: one(*pieces(single(0, 64, P51, decibels=1.2, gain=1.06), cutout([0, 1], {0: 1, 1: 0}, 19000, 15, .45351473922902497, P51, place=.6, decibels=.8, top=18), level=.5)),
	71: one(*pieces(loop([0, 1], {0: 0, 1: 1}, 10000, 64, P71, cents=25, top=22, decibels=1.8, colour=.4), single(0, 4, .6802721088435374, P71, cents=80, gain=.94, decibels=.5), tick=.008, level=.5)),
	4: one('rounds', 'noise', dict(size=1024, tick=8, wv=3, wp=5), 2),
	57: one(*pieces(cutout([0, 1], {0: 1, 1: 0}, 22000, 11, P57, gain=1.22, decibels=.8, colour=.4, place=0, cents=45, top=18), level=0)),
	16: one('waves', dict(steps=[grid([0, 1], 22050, .0709, steps=128, window=(0, .25)), grid([0, 1], 16000, steps=128, window=(.25, 1))], db=1.5, finer=1.25, top=24, fit=3)),
	5: one('rounds', 'tone', dict(size=64, tick=2, wv=8, wp=8), 2),
	18: one('rounds', 'tone', dict(size=16, tick=2, limit=12, wv=20, wp=8), 0),
	50: one('exact', dict(tick=2, coarse=True, finer=1.5), {'tied': None}),
	55: one('exact', dict(tick=2, coarse=True, finer=1.5), {'tied': None}),
	22: one('rounds', 'noise', dict(size=1024, tick=8, wv=3, wp=5), 1),
	47: one(*pieces(single(0, 4, .09070294784580499, decibels=1.2, cents=80))),
	# The two rivers never end: two noises beside each other in the original, which meet again after minutes. Here one short round goes on for ever; its course of pitches is long and its key goes down once, so that
	# the ear does not hear it come back. A longer round at a lower rate is farther by every measure, and with over 420 bytes more a song in the river's rooms would lose its place
	40: one('rounds', 'stream', dict(seconds=1504 / 17000, rate=17000, pattern=5, begin=.8193, depth=.6, wp=80, lead=2), 0),
	41: one('rounds', 'stream', dict(seconds=1504 / 19000, rate=19000, pattern=2.5, begin=.6991, depth=.5, wp=80, base=41, turn=.45, loud=1.1), 0),
	58: one('rounds', 'propeller', dict(lead=1, rate=16000, ms=20, begin=.03, tick=2, wv=3, limit=18, fade=16), 2, 10),
	100: one('first'),
}
