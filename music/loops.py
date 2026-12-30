# Cave Story for the SNES, by Ryuvern, 2027. Licence: GPLv3, see LICENCES.md
"""Loops without a tick: the coder for samples that go round.

WHY. In the chip's 4-bit format a block of 16 samples either predicts from the two samples before it (filters 1 to 3) or stands alone (filter 0). A block that stands alone is about 8 times coarser. The plain coder
(native/fast.c) gives the first block of every loop filter 0, so that every pass decodes the same. So each time the loop comes round there is half a millisecond of noise: a faint steady ticking in held notes
where the loop is long, a buzz in the treble where it is short (basses). It is 10 to 35 dB above the rest of the loop's noise.

CURE. The chip keeps its last two samples when it jumps back, so the loop's first block may predict like any other: from the loop's own END. The loop is coded again and again from the state that it really
ends with, the end of the head is led to that state as well (else the first way into the loop ticks once a note), and the version is taken whose steady state is the best. Same number of bytes, same loop.

WHAT IT CANNOT CURE. The very first block of a sample must keep filter 0: at key-on the chip's last two samples are those of whatever the voice played before. So a sample that loops from its first block
(loop 0: every wave of the Original soundtrack) keeps one coarse block in each round. Only one block more, played once as a beginning before the round, cures that: 9 bytes a sample, and the loop moves to 16.

	closed(samples, loop)		-> (bytes, signal to noise dB)	the same call as native.brr_encode, which uses it for every loop that begins behind the first block
	steady(brr, wanted, loop)	-> noise of every block of the loop in the steady state, and of the first way in

`weight` is where a caller puts what the ear hears of an error (a short filter). None: plain.
"""
import ctypes, math, os
import numpy as np
import native

TAPS = 24				# of a weighting filter, at most (native/brrl.cpp keeps 32 errors)
ROUNDS = 4				# so often the loop is decoded to find its steady state
FULL = 32768
PLAIN = 'the plain way'			# the way of native/fast.c: the loop's first block with filter 0


def _library():
	native._make('brrl.so')
	lib = ctypes.CDLL(os.path.join(native.NATIVE, 'brrl.so'))
	lib.brrl_encode.restype = ctypes.c_double
	return lib


_lib = _library()
_pointer = lambda a: a.ctypes.data_as(ctypes.c_void_p)


def _code(wanted, weight, loop, width, inner, free, state=(0, 0), past=None, aim=None):
	"""Blocks for `wanted` (16-bit scale). loop: its first block or -1; free: that block may predict; state: the chip's last two samples before the first block; past: the last errors before it, newest first
	(given: the first block may predict too); aim: (last sample, the one before, weight) where the blocks should end."""
	wanted = np.ascontiguousarray(wanted, np.float64)
	out = np.zeros(len(wanted) // 16 * 9, np.uint8)
	_lib.brrl_encode(_pointer(wanted), len(wanted) // 16, loop, _pointer(weight), len(weight), width, inner, _pointer(out), free, int(state[0]), int(state[1]),
		None if past is None else _pointer(np.ascontiguousarray(past, np.float64)), None if aim is None else _pointer(np.array(aim, np.float64)))
	return bytearray(out.tobytes())


def rounds(brr, loop, count=ROUNDS):
	"""What the chip decodes: the sample once and its loop `count` - 1 times more, in the 16-bit scale."""
	first = loop // 16 * 9
	return native.brr_decode(bytes(brr) + bytes(brr[first:]) * (count - 1)) * FULL


def _blocks(error, weight):
	return (np.convolve(error, weight)[:len(error)].reshape(-1, 16) ** 2).mean(1)


def steady(brr, wanted, loop, weight=None, count=ROUNDS):
	"""(noise of each block of the loop in the steady state, noise of each block the first time through the whole sample), as mean squares in the 16-bit scale. wanted: in the 16-bit scale."""
	weight = np.ones(1) if weight is None else weight
	n, first = len(wanted) // 16, loop // 16
	error = _blocks(rounds(brr, loop, count) - np.concatenate([wanted, np.tile(wanted[loop:], count - 1)]), weight)
	return error[n:].reshape(count - 1, n - first).mean(0), error[:n]


def _judged(brr, wanted, loop, weight):
	"""(dB by which the loop's first two blocks, in the steady state and on the first way in, are rougher than the loop's own roughest others; mean noise dB; worst block of the steady state dB)."""
	again, once = steady(brr, wanted, loop, weight)
	first = loop // 16
	rest = np.sort(again[2:]) if len(again) > 4 else again
	edge = max(again[:2].max(), once[first:first + 2].max())
	db = lambda x: 10 * math.log10(max(x, 1e-9))
	return db(edge) - db(rest[int(.95 * (len(rest) - 1))]), db(np.concatenate([once, again]).mean()), db(again.max())


def _flags(brr):
	brr = bytearray(brr)
	for i in range(0, len(brr), 9): brr[i] &= 0xfc
	brr[-9] |= 3
	return bytes(brr)


def versions(samples, loop, weight=None, width=48, inner=6, turns=6, ends=(0, 2, 30, 300), leads=(30, 1000)):
	"""Many ways to code the same sample: [(score, bytes, told)], the best first. The plain way (the loop's first block with filter 0) is always among them, so the best is never rougher than that.
	ends: how hard the loop's last two samples are held where its first block expects them; leads: how hard the head's end is led to the loop's end."""
	wanted = np.asarray(samples, np.float64) * FULL
	assert len(wanted) % 16 == 0 and loop % 16 == 0 and 0 < loop < len(wanted)
	weight = np.ascontiguousarray(np.ones(1) if weight is None else weight, np.float64)
	assert len(weight) <= TAPS
	first, seen = loop // 16 * 9, {}

	def see(brr, how):
		brr = _flags(brr)
		if brr not in seen:
			edge, mean, worst = _judged(brr, wanted, loop, weight)
			seen[brr] = (mean + max(0, edge) + .5 * worst, brr, {'way': how, 'edge_db': round(edge, 1), 'mean_db': round(mean, 1), 'worst_db': round(worst, 1)})

	whole = np.concatenate([wanted, np.tile(wanted[loop:], ROUNDS - 1)])
	see(native.brr_encode(samples, loop, closed=False)[0], PLAIN)
	for free in (0, 1):
		begun = _code(wanted, weight, loop // 16, width, inner, free)
		see(begun, 'the loop begins with filter 0' if not free else 'the loop predicts from the head')
		for held in ends:
			brr = bytearray(begun)
			for turn in range(turns):
				decoded = rounds(brr, loop)
				past = np.zeros(32)
				past[:TAPS] = (decoded - whole)[::-1][:TAPS]
				before = bytes(brr)
				brr = bytearray(brr[:first]) + _code(wanted[loop:], weight, -1, width, inner, 1, (decoded[-1], decoded[-2]), past, (decoded[-1], decoded[-2], held) if held else None)
				see(brr, f'round {turn + 1}, end held {held}')
				for lead in leads:			# the head again, so that it hands over the state from which the loop was coded
					end = rounds(brr, loop)
					see(_code(wanted[:loop], weight, -1, width, inner, 0, aim=(end[-1], end[-2], lead)) + brr[first:], f'round {turn + 1}, end held {held}, head led {lead}')
				if bytes(brr) == before: break
	return sorted(seen.values(), key=lambda v: v[0])


def closed(samples, loop, weight=None, **more):
	"""Encodes float samples (full scale 1.0, whole blocks) whose loop begins at sample `loop` (behind the first block). Returns (brr bytes, signal-to-noise ratio in dB over the sample and one steady round).
	Never worse than the plain coder: of all versions only those count whose noise (the sample once and the steady loop, plain) is not above its noise and whose first way into the loop is not rougher
	than its loop's beginning; the best of them by versions()'s score is taken."""
	wanted = np.asarray(samples, np.float64) * FULL
	found = versions(samples, loop, weight, **more)
	first = loop // 16

	def heard(brr):
		again, once = steady(brr, wanted, loop)
		return once.sum() + again.sum(), max(once[first:first + 2].max(), again[:2].max())

	most = heard(next(brr for _, brr, told in found if told['way'] == PLAIN))
	noise, brr = next((now[0], brr) for now, brr in ((heard(brr), brr) for _, brr, _ in found) if now[0] <= most[0] and now[1] <= most[1])
	return brr, 10 * math.log10(max((wanted ** 2).sum() + (wanted[loop:] ** 2).sum(), 1e-9) / max(noise * 16, 1e-9))
