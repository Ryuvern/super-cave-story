# Cave Story for the SNES, by Ryuvern, 2027. Licence: GPLv3, see LICENCES.md
"""Turns a song's plain facts (../data/song.py says what stands in them) into STROKES: which registers of the sound chip get which value in which step of 2 ms.
This is all that the driver ever sees of a song. Pitch, level, vibrato, swaying, fades and the short fall before a note that cuts another one are settled here.

	made = strokes.of(song)			made.intro, made.round: Stretch (intro may be empty); made.numbers: the chip's number of each sound (the even one)
						made.drums: the first number of a sound without a loop (255 = there is none)
						made.room {register: value}: the echo unit as it is before the first note; the main processor sets it before START
	stretch.length				steps
	stretch.groups				[(step in the stretch, [event, ...]), ...]; the first one in step 0
	stretch.data, .ends, .steps		its bytes, the place behind each group, the step in which each group plays

Events in the order in which they stand in a group: ('off', voices) keys go up | ('set', address, [values]) registers of one voice | ('eon', voices) who goes into the echo |
('room', register, value) the echo unit | ('on', voices, all keys that go up in this group) keys go down.

The round is worked out twice, as it is after the intro and as it is after itself. If the two are not the same (a note is held over its beginning), the first one becomes a part of the intro.
Its first group says again whatever does not stand in the registers already, both after the intro and after the round itself.

NO STEP IS LONG (`early`): where many notes begin together, voices that are silent before get their registers some steps ahead, so that only their keys are left for the step itself; if they sound until then, some of them end 2 ms sooner. The song's first tick lies LEAD steps
behind its beginning, so that its first notes have such steps too.
"""
import bisect, sys

STEP = 2000						# microseconds
FALL = 0x9f						# GAIN: silent after 2 ms, without a click
FIRST = 70						# the first number of a song's own sounds
WAIT, OFF, ON, EON, ROOM = 16, 18, 20, 22, 24		# the orders; 0 to 14 are runs of 1 to 8 registers
MOST_BYTES, MOST_CYCLES = 200, 1100			# of one group
LEAD = 2						# steps before the song's tick 0
SILENT = 5						# steps from a key that goes up until the voice is silent: the chip's own release takes 4 (8 ms), and it may begin late in its step
LEAST = 130						# ms that 215 bytes, a full ring, must last: the game may stay away for 100, and a picture has 17
CALM, AHEAD, FALLS = 440, 100, 52				# cycles: a group with more than that gives registers away, to groups at most so many steps before it; what the short fall of a note costs
CLIMB = [2048, 1280, 768, 512, 320, 192, 128, 80, 48, 32, 20, 12, 8, 5, 3]	# steps until the envelope is up, for the attacks 0 to 14 (64 times the chip's period at the rate 2 x attack + 1)
SWITCH = 8						# the "register" in a song's `fine` that says whether the voice goes into the echo unit
EFB, EVOL, FIR = 0x0d, (0x2c, 0x3c), [i << 4 | 15 for i in range(8)]


class Refused(Exception):
	"""A song that the driver cannot play as it is written."""


def moment(song, tick):
	"""Where a tick lies, for people: "bar 12 (34.50 s)". "bar" = ticks of a bar, if the song says it."""
	now, last, per = 0, 0, song['tick_us']
	for t, us in song.get('tempos') or ():
		if t >= tick: break
		now, last, per = now + (t - last) * per, t, us
	seconds = f'{(now + (tick - last) * per) / 1e6:.2f} s'
	return f"bar {int(tick // song['bar']) + 1} ({seconds})" if song.get('bar') else seconds


class Stretch: pass


class Made: pass


# ---- What every voice does in every tick -------------------------------------------------------------------------

def sides(volume, place):
	"""A volume (0 to 255) at a place (0 left, 128 right) as the chip's two levels."""
	return volume * (128 - place) // 256, volume * place // 256


def swayed(sway, age):
	"""The place goes to and fro between left and right in a straight line, first to the right."""
	width, quarter, gone, volume, place = sway
	part = (gone + age + 1) % (4 * quarter)
	way = part if part <= quarter else 2 * quarter - part if part <= 3 * quarter else part - 4 * quarter
	return sides(volume, min(max(place + (128 + -(-width * 256 // quarter) * way) // 256, 0), 128))


def follow(song, notes, ticks):
	"""Yields what one voice does in each of the ticks 0, 1, 2 ... (the song goes round): None if its key is up, else (does it begin here, note, pitch, (left, right), envelope)."""
	starts, loop, end = {n['at']: n for n in notes}, song['loop'], song['end']
	note, down, fading = None, False, False
	for t in range(ticks):
		here = t if t < end else loop + (t - loop) % (end - loop)
		new = False
		if here in starts:
			before, note = note, starts[here]
			new = not (note.get('tied') and down)		# a tied note goes on in the sound of the one before it
			down, age, bend, slide, level = True, 0, 0, None, tuple(note['level'])
			if new or not fading: envelope, fading = tuple(note['envelope']), False
			changes, fades = list(note.get('changes', ())), list(note.get('fades', ()))
			sway, vibrato, stop = note.get('sway'), note.get('vibrato'), note['end']
		elif down: age += 1
		if not down:
			yield None
			continue
		now = note['at'] + age					# (a note that is held over the song's end is counted on)
		if stop is not None and now >= stop:
			down = False
			yield None
			continue
		if vibrato:
			step, quarter, delay = vibrato
			if age > delay: bend += -step if quarter <= (age - delay - 1) % (4 * quarter) < 3 * quarter else step
		if sway: level = swayed(sway, age)
		while changes and changes[0][0] == now:
			_, over, left, right = changes.pop(0)
			if over: slide = level, (left, right), over, 0
			else: level, slide = (left, right), None
		if slide:						# the same step in every tick, rounded down
			begin, goal, over, gone = slide
			gone += 1
			level = tuple(begin[s] + (goal[s] - begin[s]) * gone // over for s in (0, 1))
			slide = (begin, goal, over, gone) if gone < over else None
		while fades and fades[0][0] == now: envelope, fading = (fades.pop(0)[1],), True
		yield new, note, note['pitch'] + bend, level, envelope


# ---- Steps -------------------------------------------------------------------------------------------------------

def nearest(us):
	"""The step that lies nearest to a time; right between two the later one (not `round`: that takes the even one, and a round would be a step longer than it is)."""
	return (2 * us + STEP) // (2 * STEP)


def clock(song, ticks):
	"""The step in which each tick lies. The round is a whole number of steps, so it can go round for ever."""
	changes, times, now, per = dict(song.get('tempos') or ()), [], 0, song['tick_us']
	loop, end = song['loop'], song['end']
	for t in range(end + 1):
		times.append(now)
		per = changes.get(t, per)
		now += per
	if changes:							# the round may begin with another tempo than the intro ends with
		per_, now = per, times[loop]
		round_ = [now]
		for t in range(loop, end): per_ = changes.get(t, per_); now += per_; round_.append(now)
		assert round_[1:] == times[loop + 1:end + 1] or loop in changes, 'the tempo of the round must be said at its beginning'
	at = [LEAD + nearest(x) for x in times]
	wide = at[end] - at[loop]
	return [at[t] if t < end else at[loop + (t - loop) % (end - loop)] + (t - loop) // (end - loop) * wide for t in range(ticks)], at[loop], wide, times


def between(song, times):
	"""The changes of single registers between the ticks: {(voice, tick): [(steps behind that tick, register, value), ...]}."""
	out, t = {}, 0
	for us, v, r, x in sorted(song.get('fine') or (), key=lambda x: x[0]):
		while t < song['end'] and times[t + 1] <= us: t += 1
		if t >= song['end']: raise Refused(f"{song['name']}: a change at {us / 1e6:.2f} s, behind the end of the song")
		out.setdefault((v, t), []).append((nearest(us) - nearest(times[t]), r, x & 255 if r < 2 else x))		# (a volume below zero turns the wave over: the chip gets its byte, as at a note's beginning)
	return out


def registers(note, pitch, level, envelope, number):
	"""The eight registers of a voice."""
	if len(envelope) == 4: a, d, s, r = envelope; shape = [0x80 | d << 4 | a, s << 5 | r, FALL]
	else: shape = [0, None, envelope[0]]
	return [level[0] & 255, level[1] & 255, pitch & 255, pitch >> 8, number[note['sound']], *shape]


class Wish:
	"""What shall be true from one step on: registers by address, not yet compared with what stands there."""
	def __init__(self): self.off = self.on = 0; self.regs, self.echo, self.room, self.fall = {}, {}, {}, []

	def says(self):
		"""{register: value}, the short fall of a note that will be cut among them."""
		change = dict(self.regs)
		for v in self.fall: change |= {v << 4 | 7: FALL, v << 4 | 5: 0}
		return change


def room_of(change):
	"""{register: value} of a change of the echo unit's settings."""
	out = {}
	for k, x in change.items():
		if k == 'feedback': out[EFB] = x & 255
		elif k == 'volume': out[EVOL[0]], out[EVOL[1]] = x[0] & 255, x[1] & 255
		elif k == 'filter': out |= {r: t & 255 for r, t in zip(FIR, x)}
	return out


def number_of(song):
	"""The chip's number of each sound. A long sound that comes from the ROM block by block lies in the song's first or second ring (numbers 2 and 4)."""
	streams = sorted({(v, n['sound']) for v, notes in enumerate(song['tracks']) for n in notes if n['sound'] is not None and song['sounds'][n['sound']].get('stream')})
	voices = sorted({v for v, _ in streams})
	if len(voices) > 2: raise Refused(f"{song['name']}: long sounds from the ROM on {len(voices)} voices; two can have them")
	out, k = [0] * len(song['sounds']), FIRST
	for i, s in sorted(enumerate(song['sounds']), key=lambda x: x[1]['loop'] is None):	# those without a loop last: so the driver knows them by their number
		if s.get('stream'):
			mine = {v for v, sound in streams if sound == i}
			if len(mine) > 1: raise Refused(f"{song['name']}: the long sound \"{s['name']}\" is played by two voices; each needs a sound of its own")
			out[i] = 2 + 2 * voices.index(min(mine)) if mine else 2
		else: out[i] = k; k += 2
	if k > 256: raise Refused(f"{song['name']}: {len(song['sounds'])} sounds; there are numbers for {(256 - FIRST) // 2}")
	return out


class Plan:
	"""wishes {step: Wish}; voices[v] = [(step, its registers or None: its key is up, echo?), ...], echo [(step, {register: value})]: what is true from each step on; moving: registers of the echo unit that
	change in the song; room: the echo unit before the first note; first, wide: the step in which the round begins, its steps."""


def lines(song, number, passes):
	"""The Plan for the intro and so many rounds, and the first notes of the next one."""
	if song['tick_us'] < STEP: raise Refused(f"{song['name']}: a tick of {song['tick_us'] / 1000} ms; the driver's clock knows steps of 2 ms")
	loop, end = song['loop'], song['end']
	ticks = end + (passes - 1) * (end - loop) + 1
	p = Plan()
	at, p.first, p.wide, times = clock(song, ticks)
	fine = between(song, times)
	p.wishes, p.voices, p.echo, p.moving, p.room = {}, [[] for _ in range(8)], [], set(), {}
	p.song, p.at = song, at
	sizes = [len(s['brr']) // 18 * 16 if 'brr' in s else None for s in song['sounds']]
	wish = lambda s: p.wishes.setdefault(s, Wish())
	for v, notes in enumerate(song['tracks']):
		if not notes: continue
		b, have, was, began, over, echo, own, cover, up, of, gate = v << 4, None, False, -2, 0, False, [], {}, None, None, None
		for t, state in enumerate(follow(song, notes, ticks)):
			s = at[t]
			if state is None:
				if was: wish(s).off |= 1 << v; p.voices[v].append((s, None, False))
				was, have = False, None
				continue
			new, note, pitch, level, envelope = state
			if note['sound'] is None: raise Refused(f"{song['name']}, channel {'ABCDEFGH'[v]}, {moment(song, note['at'])}: the chip's noise belongs to the sound effects; take a sample of noise")
			own, before = registers(note, pitch, level, envelope, number), own
			cover = {} if new else {r: x for r, x in cover.items() if own[r] == before[r]}		# a change between the ticks holds until the tick itself wants another value there
			if new:						# As long as it rises its sustain rate says 0: the chip does not look at it yet, and the driver, when it takes the voice away, sees by it that the note rises
				up, sound = None, song['sounds'][note['sound']]
				if len(envelope) == 4 and envelope[0] < len(CLIMB) and (sound['loop'] is not None or sound.get('stream')):
					climb = CLIMB[envelope[0]]		# The driver sees it by a level under the hold. So a low hold says 7 while the note rises; but not to the end: a note that has come back may be up an eighth of its way earlier, and with a hold of 7 the chip leaves out its decay
					if envelope[2] < 7 and climb >= 5: up, cover[6] = s + climb * 54 // 64, 0xe0
					elif envelope[3]: up, cover[6] = s + (climb * 63 - 1) // 64, own[6] & 0xe0
			regs = [cover.get(r, x) for r, x in enumerate(own)]
			if new:
				if was and s - 1 > began and over > 0: wish(s - 1).fall.append(v)		# it cuts a sound: that one falls in the step before
				wish(s).on |= 1 << v
				began, over = s, 1 << 40
				size = sizes[note['sound']]
				if song['sounds'][note['sound']]['loop'] is None and size: over = size * 4096	# so long does it sound, as samples x pitch
			if new or note is not of: of, gate = note, None		# (what `fine` has said about the echo holds until the next note)
			goes = bool(note['echo'] and song['echo']) if gate is None else gate
			if new or goes != echo: wish(s).echo[v] = echo = goes
			if new or regs != have:
				for r, x in enumerate(regs):
					if x is not None and (new or have is None or x != have[r]): wish(s).regs[b + r] = x
				p.voices[v].append((s, regs, goes))
			for after, r, x in fine.get((v, t if t < end else loop + (t - loop) % (end - loop)), ()):
				if r == SWITCH:					# into the echo unit or out of it
					goes = echo = gate = bool(x and song['echo'])
					wish(s + after).echo[v] = goes
					p.voices[v].append((s + after, regs, goes))
					continue
				cover[r] = x = number[x] if r == 4 else x
				if r == 6: up = None
				if x != regs[r]:
					regs = regs[:r] + [x] + regs[r + 1:]
					wish(s + after).regs[b + r] = x
					p.voices[v].append((s + after, regs, goes))
			if up is not None and t + 1 < ticks and s <= up < at[t + 1]:
				if regs[6] != own[6]:
					regs = regs[:6] + [own[6]] + regs[7:]
					wish(up).regs[b + 6] = own[6]
					p.voices[v].append((up, regs, goes))
				cover.pop(6, None)
				up = None
			was, have = True, regs
			if t + 1 < ticks:
				steps, wide = -(-over // (64 * pitch)) + 1 if pitch else 1 << 40, at[t + 1] - s		# (a ring has a block of silence behind the last one)
				if 1 <= steps <= wide and song['sounds'][note['sound']].get('stream'):		# A long sound is over: its key goes up, or behind a pause the driver would bring its voice back, and the voice find the ring's next sound
					wish(s + steps).off |= 1 << v
					p.voices[v].append((s + steps, None, False))
					over = -1 << 40
				over -= wide * 64 * pitch
	if song['echo']:
		walks = song.get('walk')					# (the filter walks: the main processor sees to that by itself, so nothing of it stands in the strokes)
		now, table = room_of(song['echo']), {t: {r: x for r, x in room_of(change).items() if r not in FIR or not walks} for t, change in song['room']}
		p.room = now
		p.echo.append((0, now))
		p.moving = {r for change in table.values() for r in change}
		for t in range(ticks if table else 0):
			change = table.get(t if t < end else loop + (t - loop) % (end - loop))
			if change: now = {**now, **change}; say(wish, at[t], change); p.echo.append((at[t], now))
	return p


def say(wish, step, room):
	"""Settings of the echo unit. The filter comes in the first later step without notes: with eight new notes beside it the group would be too dear."""
	wish(step).room |= {r: x for r, x in room.items() if r not in FIR}
	if set(room) & set(FIR): wish(quiet(wish, step)).room |= {r: x for r, x in room.items() if r in FIR}


def quiet(wish, step):
	"""The first step behind this one in which no key goes down."""
	step += 1
	while wish(step).on: step += 1
	return step


def filed(p, upto):
	"""What stands in the registers, and which voices go into the echo, right before the step `upto`."""
	regs, echo = {}, {}
	for s in sorted(s for s in p.wishes if s < upto):
		regs |= p.wishes[s].says()
		echo |= p.wishes[s].echo
	return regs, sum(1 << v for v, x in echo.items() if x)


def pieces(change, keyed, known=None):
	"""The runs in which the new registers {address: value} of one voice go out. keyed: its key goes down in this group; known: registers whose value is known (None = all)."""
	left, out = sorted(change), []
	gain, envelope = (left[0] & 0x70 | 7, left[0] & 0x70 | 5) if left else (0, 0)
	if gain in change and change.get(envelope) == 0 and not keyed: out.append([gain]); left.remove(gain)		# GAIN before the envelope goes off
	while left:						# a gap of one register is written again: that costs 12 cycles, another run 18
		run = [left.pop(0)]
		while left and left[0] - run[-1] <= 2 and (known is None or all(r in known for r in range(run[-1], left[0]))): run += range(run[-1] + 1, left.pop(0) + 1)
		out.append(run)
	return out


def early(p, begin):
	"""No step is dear. What can come sooner or later than its step does, until the step costs no more than CALM:
		- a voice that is silent before its note gets its registers ahead, in a group that is there anyway and has room, or if there is none in a step of its own
		- the fades of other voices begin one step (2 ms) later
		- a note that is cut by the next one falls one step sooner, and the pitch, the sample and the volume of the new one come in the step between

	Never ahead: another sample's number or the envelope while the old note is heard; the echo's switch, because the tail of the old note may still go through it.
	begin: the step in which the round begins; what is done to one of its steps is done in every round, so that the round goes on repeating itself."""
	state, new, ups, downs = {}, {}, [[] for _ in range(8)], [[] for _ in range(8)]
	place = lambda s: s if s < begin else begin + (s - begin) % p.wide
	for s in sorted(p.wishes):
		w = p.wishes[s]
		new.setdefault(place(s), set()).update(r for r, x in w.says().items() if state.get(r) != x)		# (what is new in one of the rounds counts for all of them)
		state |= w.says()
		for v in range(8):
			if w.off >> v & 1: ups[v].append(s)
			if w.on >> v & 1: downs[v].append(s)
	new = {s: set(new[place(s)]) for s in p.wishes}
	def at(s): return p.wishes.get(s) or Wish()
	def price(w, v, regs):
		"""Cycles of these registers of voice v, if they stand in this group."""
		return sum(14 + 12 * len(run) for run in pieces({r: x for r, x in regs.items() if r >> 4 == v}, w.on >> v & 1))
	def dear(s):
		w = at(s)
		says = {r: x for r, x in w.says().items() if r in new.get(s, ())}
		return 40 + sum(price(w, v, says) for v in range(8)) + 38 * bool(w.off) + 35 * bool(w.echo) + 26 * len(w.room) + 58 * bool(w.on)
	def fits(to, v, regs): return dear(to) + price(at(to), v, regs) <= CALM
	def fresh(s, v): return {r: x for r, x in p.wishes[s].regs.items() if r >> 4 == v and r in new[s]}
	def move(s, to, regs):
		w = p.wishes.setdefault(to, Wish())
		new.setdefault(to, set()).update(r for r in regs if r in new[s])
		new[s] -= set(regs)
		for r in regs: w.regs[r] = p.wishes[s].regs.pop(r)
	def since(v, s):
		"""The step from which on voice v is silent up to its note in step s, or None."""
		down, up = bisect.bisect_left(downs[v], s) - 1, bisect.bisect_left(ups[v], s) - 1
		if down < 0: return 0
		return ups[v][up] + SILENT if up >= 0 and ups[v][up] > downs[v][down] else None		# (None: its key is still down)
	idle = lambda v, s: not (at(s).on | at(s).off) >> v & 1 and v not in at(s).fall and not any(r >> 4 == v for r in at(s).regs)
	def waits(v, s):
		"""Voice v only begins to fade in step s, and has nothing to do in the one behind it. (A new volume may not wait: it would be heard as a jump in the wrong place.)"""
		return not (at(s).on | at(s).off) >> v & 1 and v not in at(s).fall and {r & 7 for r in at(s).regs if r >> 4 == v} <= {5, 6, 7} and at(s).regs.get(v << 4 | 7, 0) >= 0x80 and idle(v, s + 1)
	def cuts(v, s):
		"""The note of step s cuts one on voice v that is old enough to end one step sooner, and that has nothing else to do by then."""
		down = bisect.bisect_left(downs[v], s) - 1
		return v in at(s - 1).fall and down >= 0 and downs[v][down] < s - 4 and not any(r >> 4 == v for r in at(s - 1).regs) and v not in at(s - 1).echo and idle(v, s - 2) and v not in at(s - 2).echo
	steps = sorted(p.wishes)			# all three are looked up before anything is moved: so the answer is the same in every round
	silent = {(v, s): since(v, s) for v in range(8) for s in downs[v] if v not in at(s).fall}
	later = {(v, s) for s in steps for v in {r >> 4 for r in at(s).regs} if waits(v, s)}
	sooner = {(v, s) for v in range(8) for s in downs[v] if cuts(v, s)}
	for s in steps:
		w = p.wishes[s]
		if dear(s) <= CALM or not w.on: continue
		rounds = range(begin + (s - begin) % p.wide, p.first + 3 * p.wide, p.wide) if s >= begin else [s]		# this step in every round
		ready = []
		for v in range(8):
			since_ = [silent.get((v, x)) for x in rounds]
			if None not in since_ and fresh(s, v): ready.append((-len(fresh(s, v)), v, max(s - AHEAD, *(q + s - x for q, x in zip(since_, rounds)))))
		for _, v, free in sorted(ready):
			if dear(s) <= CALM: break
			room = [d for d in range(s - 1, free - 1, -1) if d in p.wishes and fits(d, v, fresh(s, v))]
			if not room: room = [d for d in range(s - 1, max(free, s - 8) - 1, -1) if d not in p.wishes]
			if room: move(s, room[0], [r for r in w.regs if r >> 4 == v])
		if s > begin and (s - begin) % p.wide not in (0, p.wide - 1) or s < begin - 1:
			for _, v in sorted((-price(w, v, fresh(s, v)), v) for v in range(8) if fresh(s, v) and all((v, x) in later for x in rounds)):
				if dear(s) <= CALM: break
				if fits(s + 1, v, fresh(s, v)): move(s, s + 1, [r for r in w.regs if r >> 4 == v])
		if s >= 2 and not 0 <= s - begin < 2:
			ahead = lambda v: {r: x for r, x in fresh(s, v).items() if r & 7 not in (5, 7)}		# (not the envelope: that would let the old note go on)
			for _, v in sorted((-len(ahead(v)), v) for v in range(8) if ahead(v) and all((v, x) in sooner for x in rounds)):
				if dear(s) <= CALM or dear(s - 2) + FALLS > CALM or dear(s - 1) + price(at(s - 1), v, ahead(v)) - FALLS > CALM: break
				p.wishes[s - 1].fall.remove(v)
				p.wishes.setdefault(s - 2, Wish()).fall.append(v)
				fall = {v << 4 | 5, v << 4 | 7}
				new[s - 1] -= fall; new.setdefault(s - 2, set()).update(fall)
				move(s, s - 1, [r for r in w.regs if r >> 4 == v and r & 7 not in (5, 7)])
				k = bisect.bisect_left(p.voices[v], s, key=lambda x: x[0])			# (should the round begin in between: the new note's registers, the envelope still off)
				p.voices[v].insert(k, (s - 1, [*p.voices[v][k][1][:5], 0, p.voices[v][k][1][6], FALL], p.voices[v][k - 1][2]))


def anew(p, begin):
	"""The Plan's wishes with everything said again in the step `begin`, whatever has been before."""
	wishes = dict(p.wishes)
	def wish(s):
		w, old = Wish(), wishes.get(s) or Wish()
		w.off, w.on, w.regs, w.echo, w.room, w.fall = old.off, old.on, dict(old.regs), dict(old.echo), dict(old.room), old.fall
		wishes[s] = w
		return w
	last = lambda row: next((x for x in reversed(row) if x[0] <= begin), None)
	w = wish(begin)
	for v, row in enumerate(p.voices):
		found = last(row)
		if found and found[1]:
			w.regs |= {v << 4 | r: x for r, x in enumerate(found[1]) if x is not None}
			w.echo[v] = found[2]
	found = last(p.echo)
	if found:
		after = range(begin + 1, quiet(wish, begin) + 1)
		say(wish, begin, {r: found[1][r] for r in p.moving if r not in FIR or not any(r in wishes[s].room for s in after)})
	return wishes


def stretch(p, begin, length, known=None):
	"""The groups and bytes of the steps from `begin` on: every register compared with what it holds. known: for a round, ({register: value}, voices in the echo or None) that stand there at its beginning, as far as one can know."""
	out = Stretch()
	out.length, out.groups, out.data, out.ends, out.steps = length, [], b'', [], []
	if not length: return out
	wishes, (state, echo) = p.wishes if known is None else anew(p, begin), ({}, 0) if known is None else (dict(known[0]), known[1])
	for s in sorted({x for x in wishes if begin <= x < begin + length} | {begin}):
		w, events = wishes.get(s) or Wish(), []
		if w.off: events.append(('off', w.off))
		change = {r: x for r, x in w.says().items() if state.get(r) != x}
		state |= change
		for v in range(8):
			for run in pieces({r: x for r, x in change.items() if r >> 4 == v}, w.on >> v & 1, state): events.append(('set', run[0], [state[r] for r in run]))
		mask = echo or 0
		for v, x in w.echo.items(): mask = mask & ~(1 << v) | x << v
		if mask != echo: events.append(('eon', mask)); echo = mask
		events += [('room', r, x) for r, x in sorted(w.room.items()) if state.get(r) != x]
		state |= w.room
		if w.on: events.append(('on', w.on, w.off))
		if events or s == begin: out.groups.append((s - begin, events))
	data = bytearray()
	for (at, events), following in zip(out.groups, [g[0] for g in out.groups[1:]] + [length]):
		dear, first = cost(events), len(data)
		for e in events: data += bytes(write(e))
		if dear > MOST_CYCLES or len(data) - first > MOST_BYTES: raise Refused(f"{p.song['name']}, {when(p, begin + at)}: too much at once: the notes and changes of this moment take the sound chip {dear} cycles and {len(data) - first} bytes, {MOST_CYCLES} and {MOST_BYTES} are the most. Let some of them begin a little earlier or later")
		rest = following - at
		while rest:
			n = min(rest, 255)
			data += bytes([n, WAIT])
			out.ends.append(len(data)); out.steps.append(at)
			at, rest = at + n, rest - n
	out.data = bytes(data)
	return out


def when(p, step):
	"""The moment of a step in the words of the song."""
	tick = max(bisect.bisect_right(p.at, step) - 1, 0)
	return moment(p.song, tick if tick < p.song['end'] else p.song['loop'] + (tick - p.song['loop']) % (p.song['end'] - p.song['loop']))


def write(event):
	what, *x = event
	if what == 'set': return [x[0], 2 * (len(x[1]) - 1), *x[1]]
	if what == 'on': return [x[0], ON, x[1]]
	return [x[0], {'off': OFF, 'eon': EON, 'room': ROOM}[what], *x[1:]]


def cost(events):
	"""Cycles of a group, counted from the code of ../driver/core.asm (the short way)."""
	return 7 + 18 + 15 + sum({'set': lambda e: 14 + 12 * len(e[2]), 'off': lambda e: 18 + 20, 'eon': lambda e: 18 + 17, 'room': lambda e: 18 + 8, 'on': lambda e: 18 + 40}[e[0]](e) for e in events)


def of(song, least=LEAST):
	"""least: refuse a song if there are places where 215 bytes, the most that the ring holds, last for fewer milliseconds."""
	number, made = number_of(song), Made()
	made.drums = min((n for n, s in zip(number, song['sounds']) if s['loop'] is None and not s.get('stream')), default=255)
	guess, good = 0, None
	for tries in range(4):
		p = lines(song, number, 3)
		if tries < 3: early(p, p.first + guess)
		moved, one = goes_round(p)
		if one: good = p, moved, one
		if one and moved <= guess: break
		if good and tries == 2: break
		guess = moved if one else 0		# (now it is known which steps come only once: what is done to them need not be right for the round)
	if not good: raise Refused(f"{song['name']}: the round is not the same the second time: something of the first time goes on sounding in it for ever")
	p, moved, one = good
	made.numbers, made.round, made.intro, made.moved, made.rings, made.room = number, one, stretch(p, 0, p.first + moved), moved, 0, p.room
	made.least, thick = lasts(made)
	times = clock(song, 1)[3]
	beside = made.round.length * STEP - times[song['end']] + times[song['loop']]		# (a round without a note is only the end of a song that is over: no matter how long it is)
	if abs(beside) * 5000 > made.round.length * STEP and any(n['at'] >= song['loop'] for t in song['tracks'] for n in t): raise Refused(f"{song['name']}: its round lasts {(made.round.length * STEP - beside) / 1000:g} ms, no multiple of 2 ms, and it is so short that the song would run {'behind' if beside > 0 else 'ahead'} by {abs(beside) / 1000:g} ms in each round. Make the round twice as long")
	if made.least < least: raise Refused(f"{song['name']}, {when(p, thick)}: too many notes and changes in a row: the 215 bytes of notes that lie ready for the sound chip last for {made.least} ms here, {least} are needed. Fewer steps in a slide, a fade or a vibrato help most")
	return made


def goes_round(p):
	"""(steps by which the round begins later than the song's facts say, its Stretch, or None): it begins when nothing is left of what sounded before it for the first time."""
	moved = 0
	for tries in range(60):
		begin = p.first + moved
		(before, into), (behind, still) = filed(p, begin), filed(p, begin + p.wide)
		known = {r: x for r, x in before.items() if behind.get(r) == x}, into if into == still and begin else None
		one, two = stretch(p, begin, p.wide, known), stretch(p, begin + p.wide, p.wide, known)
		if one.groups == two.groups: return moved, one
		other = [a[0] for a, b in zip(one.groups, two.groups) if a != b] or [0]
		here = [a[0] for a in one.groups if a[0] > (other[-1] if len(one.groups) == len(two.groups) else other[0])]
		if tries >= 40:					# (something moves in it all the time: behind the last place that is different)
			there = dict(two.groups)
			last = max([at for at, e in one.groups if there.get(at) != e] + [at for at in there if at not in dict(one.groups)], default=0)
			here = [at for at, _ in one.groups if at > last] or [last + 1]
		moved += here[0] if here else other[-1] + 1
		if moved >= p.wide: break
	return 0, None


def lasts(made, room=215):
	"""(For how many milliseconds a full ring lasts where the song is thickest, the step where that is)."""
	ends, steps, base, begin = [0], [], 0, 0
	for part in (made.intro, made.round, made.round):
		ends += [base + e for e in part.ends]; steps += [begin + s for s in part.steps]
		base, begin = base + len(part.data), begin + part.length
	least, j, where = 1 << 30, 0, 0
	for i in range(len(steps)):
		while j < len(steps) and ends[j + 1] - ends[i] <= room: j += 1
		if j < len(steps) and steps[j] - steps[i] < least: least, where = steps[j] - steps[i], steps[i]
	return 2 * least, where


if __name__ == '__main__':
	import collections, json
	total = collections.Counter()
	for path in sys.argv[1:]:
		song = json.load(open(path))
		m = of(song, 0)
		total.update(songs=1, bytes=len(m.intro.data) + len(m.round.data), steps=m.intro.length + m.round.length, moved=m.moved > 0)
		print(f"{song['name']:10} intro {m.intro.length:6} steps {len(m.intro.data):6} bytes, round {m.round.length:6} {len(m.round.data):6}{f', begins {m.moved} steps later' if m.moved else ''}; dearest group {max(cost(e) for s in (m.intro, m.round) for _, e in s.groups)} cycles, 215 bytes last {m.least} ms at least")
	print(dict(total))
