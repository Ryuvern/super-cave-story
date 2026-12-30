# Cave Story for the SNES, by Ryuvern, 2027. Licence: GPLv3, see LICENCES.md
"""Is it a song at all? Called by kit.look() before anything looks at the song as music.

The converter takes a song from anybody's tool. What has the wrong form must be told in words with its place: a misspelt word ("vibratto") would otherwise be passed over without a sound, a number that the chip has not
(an echo of 300) would be cut to one byte, and a missing word would end the program with a line of Python. The form itself is described in ../data/song.py."""
import strokes

Refused = strokes.Refused
LETTERS = 'ABCDEFGH'
SONG = {'format', 'name', 'title', 'tick_us', 'loop', 'end', 'echo', 'room', 'sounds', 'tracks'}
MAY = {'bar', 'from', 'fine', 'tempos', 'walk', 'bundle', 'begins', 'seats'}		# (`seats` is a plan of the song's maker, `bundle` and `begins` are bytes: all three for samples.py)
NOTE = {'at', 'end', 'sound', 'pitch', 'level', 'envelope', 'priority', 'echo'}
NOTE_MAY = {'tied', 'vibrato', 'sway', 'changes', 'fades'}
SOUND = {'name', 'loop'}
SOUND_MAY = {'file', 'bytes', 'brr', 'wave', 'stream', 'back', 'into'}		# (`into` is for samples.py: from some block on this sound is another sound's end)
ECHO = {'ms', 'feedback', 'volume', 'filter'}
PITCH_TOP = 0x3f


def whole(x, low, high): return type(x) is int and low <= x <= high


def row(x, count, low, high): return isinstance(x, (list, tuple)) and len(x) == count and all(whole(y, low, high) for y in x)


def check(song):
	"""Stops with a sentence if a song has not the form of one. Returns the song."""
	name = song.get('name') if isinstance(song, dict) else None
	def no(what): raise Refused(f"{name if isinstance(name, str) and name else 'the song'}: {what}")
	def words(what, has, must, may):
		if not isinstance(has, dict): no(f'{what} is {short(has)}, not a table of words and values')
		for k in sorted(must - set(has)): no(f'{what} says nothing about "{k}"')
		for k in sorted(set(has) - must - may, key=str): no(f'{what} says "{k}", and nobody knows what that is; the words are {", ".join(sorted(must | may))}')
	def list_(what, x):
		if not isinstance(x, (list, tuple)): no(f'{what} is {short(x)}, not a list')
		return x
	words('the song', song, SONG, MAY)
	if not isinstance(name, str) or not name: no(f'its name is {short(name)}')
	if not whole(song['format'], 1, 1): no(f"it has format {short(song['format'])}; this converter knows format 1")
	for k, low, high, what in ('tick_us', 1, 1 << 24, 'a tick'), ('loop', 0, 1 << 24, 'the place where it goes on'), ('end', 1, 1 << 24, 'its end'):
		if not whole(song[k], low, high): no(f'{what} ("{k}") is {short(song[k])}, not a whole number from {low} on')
	if song['tick_us'] < strokes.STEP: no(f"a tick of {song['tick_us'] / 1000} ms; the driver's clock knows steps of 2 ms")
	if not song['loop'] < song['end']: no(f"it goes back to tick {song['loop']}, but it ends at tick {song['end']}")
	if song.get('bar') is not None and not (type(song['bar']) in (int, float) and song['bar'] > 0): no(f"a bar of {short(song['bar'])} ticks")
	if song.get('seats') is not None and not (isinstance(song['seats'], dict) and all(isinstance(k, str) and whole(x, 0, 65535) for k, x in song['seats'].items())): no(f"\"seats\" is {short(song['seats'])}, not a table of the sounds' names with the byte at which each lies")
	last = -1
	for t in list_('"tempos"', song.get('tempos') or ()):
		if not row(t, 2, 0, 1 << 24) or not last < t[0] < song['end'] or t[1] < strokes.STEP: no(f"the change of the tempo {short(t)}: it is [tick, microseconds a tick], the ticks in order and before the end ({song['end']}), a tick 2,000 at least")
		last = t[0]
	if (tempos := song.get('tempos')) and song['loop'] and song['loop'] not in dict(tempos) and any(t > song['loop'] for t, _ in tempos):
		before = next((us for t, us in reversed(tempos) if t <= song['loop']), song['tick_us'])
		if tempos[-1][1] != before: no(f"the round begins with {before} microseconds a tick and ends with {tempos[-1][1]}: the tempo of the round must be said at its beginning, tick {song['loop']}")
	echo(song, no, words, list_)
	for i, s in enumerate(list_('"sounds"', song['sounds'])):
		words(f'sound {i}', s, SOUND, SOUND_MAY)
		if not isinstance(s['name'], str): no(f"the name of sound {i} is {short(s['name'])}")
		if s['loop'] is not None and not whole(s['loop'], 0, 1 << 24): no(f"the sound \"{s['name']}\" goes round from sample {short(s['loop'])}; it is a whole number, or null for a sound without a round")
		if s.get('back') is not None and (s['loop'] is None or not whole(s['back'], 0, s['loop']) or s['back'] % 16): no(f"the sound \"{s['name']}\" comes back at sample {short(s['back'])}; that is the first sample of a block at or before its round's first, {short(s['loop'])}")
		if not isinstance(s.get('brr', ''), str) or 'brr' not in s and 'wave' not in s and not isinstance(s.get('file'), str): no(f"the sound \"{s['name']}\" has nothing to play: \"brr\" is its blocks in hexadecimal digits, \"wave\" its samples from -1 to 1, \"file\" the name of a file with its blocks")
		if 'brr' not in s and 'wave' in s and not (isinstance(s['wave'], (list, tuple)) and s['wave'] and all(type(x) in (int, float) for x in s['wave'])): no(f"the \"wave\" of the sound \"{s['name']}\" is no list of numbers")
		if type(s.get('stream', False)) is not bool: no(f"the sound \"{s['name']}\": \"stream\" is {short(s['stream'])}, not true or false")
		if 'into' in s and not (row(s['into'], 2, 0, 1 << 24) and s['into'][0] < len(song['sounds']) and s['into'][0] != i): no(f"the sound \"{s['name']}\": \"into\" is {short(s['into'])}, not [the number of another sound, the block of that one from which on both are the same]")
	if len(list_('"tracks"', song['tracks'])) < 8: no(f"it has {len(song['tracks'])} voices; a song always has eight lists of notes, an unused voice has an empty one")
	for v, notes in enumerate(song['tracks']):
		for i, n in enumerate(list_(f'voice {v + 1}', notes)):
			note(song, no, words, f"channel {LETTERS[v] if v < 8 else v + 1}, note {i + 1}", n)
	fine(song, no, list_)
	return song


def short(x):
	text = repr(x)
	return text if len(text) <= 60 else text[:57] + '...'


def echo(song, no, words, list_):
	"""What the echo unit gets: signed bytes. A feedback of 127 comes back almost as loud as it went; there is no more."""
	def unit(what, has):
		for k in 'feedback',:
			if k in has and not whole(has[k], -128, 127): no(f'{what}: "{k}" is {short(has[k])}; the chip knows -128 to 127')
		for k, count in ('volume', 2), ('filter', 8):
			if k in has and not row(has[k], count, -128, 127): no(f'{what}: "{k}" is {short(has[k])}; it is {count} numbers from -128 to 127')
	if song['echo'] is not None:
		words('the echo', song['echo'], ECHO, set())
		if not whole(song['echo']['ms'], 0, 240) or song['echo']['ms'] % 16: no(f"an echo of {short(song['echo']['ms'])} ms; the chip knows 16, 32, 48 ... 240")
		unit('the echo', song['echo'])
	last = 0
	for change in list_('"room"', song['room']):
		if not isinstance(change, (list, tuple)) or len(change) != 2 or not whole(change[0], 0, song['end'] - 1) or change[0] < last: no(f"the change of the echo {short(change)}: it is [tick, what changes], the ticks in order and before the end ({song['end']})")
		what = f'the change of the echo in tick {change[0]}'
		words(what, change[1], set(), ECHO - {'ms'})
		unit(what, change[1])
		last = change[0]
	if song['room'] and not (song['echo'] and song['echo']['ms']): no('its echo shall change, but it has none')
	walk = song.get('walk')
	if walk is not None and not (isinstance(walk, (list, tuple)) and len(walk) == 16 and all(row(x, 8, -128, 127) for x in walk)): no('its walk of the echo is not 16 rows of eight numbers from -128 to 127')


def note(song, no, words, where, n):
	"""Looks at one note and says what is wrong with it. no(text) refuses the song in these words, words(where, note, must, may) looks at the
	names of its fields, `where` names the note in the message."""
	words(where, n, NOTE, NOTE_MAY)
	if not whole(n['at'], 0, 1 << 24): no(f"{where} begins in tick {short(n['at'])}")
	where += f" ({strokes.moment(song, min(n['at'], song['end']))})"
	far = 2 * song['end'] - song['loop']
	if n['end'] is not None and (not whole(n['end'], 0, 1 << 24) or n['end'] >= far): no(f"{where} ends in tick {short(n['end'])}; it is a whole number before {far} (the end of the second round), or null")
	if n['sound'] is not None and not whole(n['sound'], 0, 1 << 16): no(f"{where} plays sound {short(n['sound'])}; it is the number of a sound")
	if not whole(n['pitch'], 1 if n['sound'] is not None else 0, 1 << 24): no(f"{where} has the pitch {short(n['pitch'])}; it is a whole number, 4096 plays a sample as fast as it was recorded, and with 0 it would stand still")
	if not isinstance(n['level'], (list, tuple)) or len(n['level']) != 2 or not all(type(x) is int for x in n['level']): no(f"{where} has the volume {short(n['level'])}; it is [left, right] in whole numbers")
	if not whole(n['priority'], 1, 15): no(f"{where} has the priority {short(n['priority'])}; it goes from 1 to 15")
	if not isinstance(n['envelope'], (list, tuple)) or not all(type(x) is int for x in n['envelope']): no(f"{where} has the envelope {short(n['envelope'])}; it is [attack to 15, decay to 7, hold to 7, fall to 31] or [one byte]")
	for k in 'echo', 'tied':
		if type(n.get(k, False)) is not bool: no(f'{where}: "{k}" is {short(n[k])}, not true or false')
	v = n.get('vibrato')
	if v is not None and not (row(v, 3, 0, 0x3fff) and v[1]): no(f'{where} has the vibrato {short(v)}; it is [steps of the pitch a tick, ticks of a quarter wave (1 at least), ticks before it begins]')
	if v is not None and n['sound'] is not None and not (v[0] * v[1] < n['pitch'] and n['pitch'] + v[0] * v[1] < 0x4000): no(f"{where} has a vibrato of {v[0] * v[1]} around the pitch {n['pitch']}: it would leave what the chip can play (1 to 16383)")
	s = n.get('sway')
	if s is not None and not (row(s, 5, 0, 1 << 16) and s[1] and s[3] <= 255 and s[4] <= 128): no(f'{where} sways {short(s)}; it is [steps, ticks of a quarter wave (1 at least), ticks that it has swayed already, volume to 255, place to 128]')
	last = n['at']
	for k, count, what in ('changes', 4, '[tick, over how many ticks, left, right]'), ('fades', 2, '[tick, gain byte]'):
		last = n['at']
		if not isinstance(n.get(k, ()), (list, tuple)): no(f'{where}: "{k}" is {short(n[k])}, not a list')
		for c in n.get(k, ()):
			if not isinstance(c, (list, tuple)) or len(c) != count or not whole(c[0], last, far) or k == 'fades' and not whole(c[1], 0, 255) or k == 'changes' and not (whole(c[1], 0, 1 << 16) and row(c[2:], 2, -127, 127)):
				no(f"{where}: {short(c)} in its \"{k}\"; it is {what}, in order, none before the note itself")
			last = c[0]


def fine(song, no, list_):
	"""Changes of single registers between the ticks, by their time in microseconds."""
	least, most = [-128, -128, 0, 0, 0, 0, 0, 0, 0], [127, 127, 255, PITCH_TOP, len(song['sounds']) - 1, 255, 255, 255, 1]
	for c in list_('"fine"', song.get('fine') or ()):
		if not isinstance(c, (list, tuple)) or len(c) != 4 or not whole(c[0], 0, 1 << 34) or not whole(c[1], 0, 7) or not whole(c[2], 0, strokes.SWITCH): no(f'the change between the ticks {short(c)}: it is [microseconds from the start, voice 0 to 7, register 0 to 7 or 8 for "into the echo", value]')
		if not whole(c[3], least[c[2]], most[c[2]]): no(f'the change between the ticks {short(c)}, {c[0] / 1e6:.2f} s: register {c[2]} takes {least[c[2]]} to {most[c[2]]}')
