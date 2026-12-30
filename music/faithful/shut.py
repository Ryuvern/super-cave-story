# Cave Story for the SNES, by Ryuvern, 2027. Licence: GPLv3, see LICENCES.md
"""Waves without the coarse block: a round that the chip decodes the same every time, although none of its blocks stands alone.

WHY. In the chip's format a block either predicts from the two samples before it (filters 1 to 3) or stands alone (filter 0), and a block that stands alone is about 8 times coarser. The first block of a sample
must stand alone: at key-on the chip's last two samples are those of the voice's old sound. A wave that goes round from its first block (loop 0, the plain form) so has one coarse block in every round, a
buzz at 5 to 12 kHz, 93 to 99 % of all its coding noise. No coding of the same size cures that.

HOW. The first block (or the first two) stands once more before the round, and the round begins behind it. Nothing in the round stands alone, and it is coded SHUT: from the state that it ends with, and its
last two samples are led exactly onto that state (native/shut.cpp looks for nibbles that hit them). So every round is decoded the same, sample for sample; a round that is only led NEAR its beginning settles
into a round of two or three passes with a tone below the note, or never settles.

	form	stored					costs		what is left
	None	x					0		the plain form: one coarse block in every round
	'held'	x[:16] | x[16:], x[:16]			9 bytes		the round ends exactly where the first block ends, on that block's coarse grid: two samples of every round are that coarse,
								the other 14 of the block are fine; no note begins otherwise than it goes on
	'led'	x[:16] | x[16:], x[:16]			9 bytes		the round ends on its own fine samples; the first block cannot hand over exactly that state, so the first rounds of every
								note run into the steady one (told['settles'] rounds, told['run_in_db'] beside the wave)
	'two'	x[:16], x[16:32] | x[32:], x[:32]	18 bytes	the second block predicts, and is led exactly onto the round's state: a note has its first block coarse, as every sample of
								the chip has, half of its second a little rougher, and is steady from there

	made = shut(x, form)		x: one round, -1 to 1, whole blocks, at least three. made.brr, made.loop (sample), made.back (sample at which a held note begins again: 0), made.told
	steady(brr, loop)		what the chip plays: (the first pass, one steady round, passes until it is steady or None)

A note that comes back after a sound effect is begun again by the driver; it must not begin at the loop then, where a block predicts: `back` says where (sound/own/convert/samples.py).
"""
import ctypes, math, os
import numpy as np
import native

FULL = 32768
VERSION = 4				# of the coding: what sounds.py has kept of another one is made anew
STEP = 4				# figures behind the point of the wanted samples. Without this the last bits of a sum, which differ from numpy to numpy, would decide between two codings that are equally good, and not everybody would get the same bytes (one wave of Cave Story)
FORMS = (None, 'held', 'led', 'two')
BEFORE = {None: 0, 'held': 16, 'led': 16, 'two': 32}		# samples that stand before the round
WIDTH, INNER, WIDE = 48, 6, 384
PASSES = 48				# so many rounds a 'led' wave may take to become steady
REACH = 16				# how far beside the wanted samples the state of a 'two' round is looked for (of 32,768)
SECOND_DB = -20				# ... and if the second block then lies further than this from the wave (a crack of half a ms at every note), the round is shut on one of the
ENDS, TRIED = 400, 40			# so many states in which that block ends by itself (looked at, tried), on the one that is best for both


def _library():
	native._make('shut.so')
	lib = ctypes.CDLL(os.path.join(native.NATIVE, 'shut.so'))
	lib.shut_encode.restype = ctypes.c_double
	return lib


_lib = _library()
_pointer = lambda a: a.ctypes.data_as(ctypes.c_void_p)


class Made:
	def __init__(self, brr, loop, told): self.brr, self.loop, self.back, self.told = bytes(brr), loop, 0, told


def _code(want, state=(0, 0), first=False, end=None, only=-1, wide=WIDE):
	"""Blocks for `want` (16-bit scale) from the chip's state (last sample, the one before). first: the first block may predict; end: (last, the one before) where they must end exactly. None: no way ends there."""
	want = np.ascontiguousarray(want, np.float64)
	out = np.zeros(len(want) // 16 * 9, np.uint8)
	e = end or (0, 0)
	cost = _lib.shut_encode(_pointer(want), len(want) // 16, WIDTH, INNER, wide, int(state[0]), int(state[1]), int(first), int(e[0]), int(e[1]), int(end is not None), only, _pointer(out))
	return None if cost < 0 else (bytearray(out.tobytes()), cost)


def _flags(brr, looped=True):
	brr = bytearray(brr)
	for i in range(0, len(brr), 9): brr[i] &= 0xfc
	brr[-9] |= 3 if looped else 1
	return bytes(brr)


def _decoded(brr, state=(0, 0)):
	"""The samples of blocks (16-bit scale) from a state, and the state behind them."""
	brr = np.frombuffer(bytes(brr), np.uint8)
	p1, p2 = ctypes.c_int(int(state[0])), ctypes.c_int(int(state[1]))
	out = np.zeros(len(brr) // 9 * 16, np.int16)
	native._lib.brr_decode(_pointer(brr), len(brr) // 9, ctypes.byref(p1), ctypes.byref(p2), _pointer(out))
	return out.astype(np.int64), (int(out[-1]), int(out[-2]))


def _even(v): return int(np.clip(2 * round(float(v) / 2), -30000, 30000))


def _ends(want, state, most=ENDS, inner=64):
	"""The states in which one block for `want` ends well, begun from `state`: [((last, the one before), squared error)], the best first."""
	want = np.ascontiguousarray(want, np.float64)
	ends, costs = np.zeros((most, 2), np.int32), np.zeros(most)
	n = _lib.shut_ends(_pointer(want), inner, int(state[0]), int(state[1]), most, _pointer(ends), _pointer(costs))
	return [((int(a), int(b)), float(c)) for (a, b), c in zip(ends[:n], costs[:n])]


def _round(want, pins):
	"""The round `want` shut on the state `pins`: (bytes, squared error) or None."""
	return _code(want, pins, True, pins)


def _best_round(want, near=((0, 0), (2, 0), (-2, 0), (0, 2), (0, -2), (2, 2), (-2, -2), (4, 0), (-4, 0), (0, 4), (0, -4))):
	"""The round shut on its own end: the wanted last two samples, or a step beside them where that codes better. (squared error, bytes, pins)"""
	found = []
	for a, b in near:
		pins = _even(want[-1]) + a, _even(want[-2]) + b
		made = _round(want, pins)
		if made: found.append((made[1], made[0], pins))
		if len(found) >= 5: break
	return min(found, key=lambda f: f[0]) if found else None


def _alone(want):
	"""The first block, which stands alone: (bytes, its samples)."""
	brr, _ = _code(want[:16])
	return brr, _decoded(brr)[0]


def steady(brr, loop, passes=PASSES):
	"""(the first pass through the whole sample, one steady round, the pass from which on every round is that one or None if it never is), in the 16-bit scale."""
	first = loop // 16 * 9
	once, state = _decoded(brr)
	seen, round_ = [once[loop:]], None
	for k in range(1, passes + 1):
		round_, state = _decoded(brr[first:], state)
		if np.array_equal(round_, seen[-1]): return once, round_, k - 1
		seen.append(round_)
	return once, round_, None


def shut(x, form):
	"""One round x (-1 to 1) in a form of FORMS (not None). Returns a Made, or None if no round of this form is exact."""
	wanted = np.round(np.asarray(x, np.float64) * FULL, STEP)
	n = len(wanted)
	assert n % 16 == 0 and n >= 48 and form in FORMS[1:]
	before = BEFORE[form]
	order = np.concatenate([wanted[before:], wanted[:before]])		# the round as it is stored
	head, got = _alone(wanted)
	if form == 'held':
		best = None
		for a in (0, 1, -1):				# the first block's last two samples, also a step of its grid beside: the round must end on them
			for b in (0, 1, -1):
				block = bytearray(head)
				low = (block[8] & 15 ^ 8) - 8 + a
				high = (block[8] >> 4 ^ 8) - 8 + b
				if not (-8 <= low <= 7 and -8 <= high <= 7): continue
				block[8] = (high & 15) << 4 | low & 15
				mine = _decoded(block)[0]
				made = _round(order, (int(mine[15]), int(mine[14])))
				if made and (best is None or made[1] < best[0]): best = made[1], bytes(block) + bytes(made[0])
		if best is None: return None
		brr = best[1]
	elif form == 'led':
		found = _best_round(order)
		if found is None: return None
		brr = bytes(head) + bytes(found[1])
	else:				# the round's state must be one that the second block can hand over exactly: the wanted one, or the nearest beside it that both reach
		state, best, hits = (int(got[15]), int(got[14])), None, 0
		for a, b in sorted(((a, b) for a in range(-REACH, REACH + 1, 2) for b in range(-REACH, REACH + 1, 2)), key=lambda p: (abs(p[0]) + abs(p[1]), p)):
			pins = _even(order[-1]) + a, _even(order[-2]) + b
			second = _code(wanted[16:32], state, True, pins, wide=4 * WIDE)
			if second is None: continue
			made = _round(order, pins)
			if made is None: continue
			hits += 1
			if best is None or second[1] + made[1] < best[0]: best = second[1] + made[1], bytes(head) + bytes(second[0]) + bytes(made[0]), second[1]
			if hits >= 5: break
		if best is None or best[2] / 16 > 10 ** (SECOND_DB / 10) * (wanted ** 2).mean():		# (forced onto that state the block may be as wrong as the wave is loud)
			beside = lambda e: e[1] + (e[0][0] - order[-1]) ** 2 + (e[0][1] - order[-2]) ** 2
			best = None
			for pins, _ in sorted(_ends(wanted[16:32], state), key=beside)[:TRIED]:
				second, made = _code(wanted[16:32], state, True, pins, wide=4 * WIDE), _round(order, pins)
				if second is None or made is None: continue
				cost = second[1] / 32 + made[1] / n		# (the block is heard once in a note, the round all the time)
				if best is None or cost < best[0]: best = cost, bytes(head) + bytes(second[0]) + bytes(made[0])
		if best is None: return None
		brr = best[1]
	brr = _flags(brr)
	once, round_, settles = steady(brr, before)
	if settles is None: return None
	if form != 'led' and settles: return None		# (cannot be: these are exact)
	want = np.concatenate([wanted[before:], wanted[:before]])
	power = max(float((wanted ** 2).mean()), 1e-9)
	db = lambda e: round(10 * math.log10(max(float((e ** 2).mean()), 1e-9) / power), 1)
	told = {'form': form, 'steady_db': db(round_ - want), 'first_db': db(once[:n] - wanted), 'settles': settles, 'second_db': db(once[16:32] - wanted[16:32]), 'worst_block_db': max(db(e) for e in (round_ - want).reshape(-1, 16))}
	if settles:
		passes, state = [once[before:]], (int(once[-1]), int(once[-2]))
		for _ in range(settles - 1):
			r, state = _decoded(brr[before // 16 * 9:], state)
			passes.append(r)
		told['run_in_db'] = [db(p - round_) for p in passes]
	return Made(brr, before, told)
