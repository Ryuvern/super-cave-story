# Cave Story for the SNES, by Ryuvern, 2027. Licence: GPLv3, see LICENCES.md
"""The way in: from a song as it is stored to the neutral song (../data/song.py) that this folder turns into bytes.

	song = kit.load(path)			path: a neutral song (.json, or packed .json.gz)
	kit.sources(set_) {name: path}		the finished songs of a soundtrack: original | snes (Retro) | final (Modern)
	kit.look(song)				stops with a Refused in plain words if the song cannot be played: a voice too many, two notes at once, a sound that is not there ...
	python3 sound/own/convert/kit.py PATH [--json FILE]	reads a song, looks at it, and says what is in it

A loaded song has its samples in it ("brr", hex), "from" (its path), and if it is known "bar" (ticks of a bar): only for the messages."""
import collections, functools, glob, gzip, json, os, sys
HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.realpath(os.path.join(HERE, '..', '..', '..'))
if HERE not in sys.path: sys.path.insert(0, HERE)
import shape, strokes

FINISHED = os.path.join(ROOT, 'music', 'finished')		# the songs of Retro and Modern, each a neutral song with its sounds, packed (music/finished.sha256 lists them)
FINAL = os.environ.get('CSNES_FINAL') or os.path.join(FINISHED, 'modern')		# Modern (the set `final`), all 42 songs
SETS = 'original', 'snes', 'final'
JINGLES = 'FANFALE1', 'FANFALE2'		# played while the song before them stands
SNES = os.environ.get('CSNES_SNES') or os.path.join(FINISHED, 'retro')		# Retro (the set `snes`), all 42 songs
ORIGINAL = os.path.join(ROOT, 'build', 'music', 'faithful')		# the Original as music/faithful/build.py writes it, a neutral song each
LETTERS = 'ABCDEFGH'


class Refused(strokes.Refused): pass


# ---- Where the songs are -----------------------------------------------------------------------------------------

def in_folder(folder):
	"""{name: path} of a set's folder. A song in it is one file: NAME.json or NAME.json.gz. Anything else there is passed over."""
	out = {}
	for path in sorted(glob.glob(os.path.join(folder, '*'))):
		name, dot, kind = os.path.basename(path).partition('.')
		if os.path.isdir(path) or kind not in ('json', 'json.gz') or name not in numbers(): continue
		if name in out: raise SystemExit(f'kit.py: {folder} has {name} twice: {out[name]} and {path}')
		out[name] = path
	return out


def sources(set_):
	"""{name: path} of the finished songs of a soundtrack; what each set is: the head of this file. The songs themselves are not read here."""
	if set_ == 'original' and not os.path.exists(os.path.join(ORIGINAL, 'report.json')): raise SystemExit('kit.py: the Original is not there: python3 music/faithful/build.py')
	if set_ == 'original': return {n: os.path.join(ORIGINAL, 'songs', n + '.json') for n in original()}
	if set_ == 'snes': return in_folder(SNES)
	if set_ == 'final': return in_folder(FINAL)
	raise SystemExit(f'kit.py: there is no set "{set_}"; there are {", ".join(SETS)}')


@functools.lru_cache(None)
def original(): return json.load(open(os.path.join(ORIGINAL, 'report.json')))


@functools.lru_cache(None)
def numbers(): return {n: x['number'] for n, x in json.load(open(os.path.join(ROOT, 'music', 'songs.json'))).items()} | {'REPRISE': 42}


INSTEAD = {'REPRISE': 'WANPAKU'}		# songs that the original does not have, and what a soundtrack without one plays under its number. Who asks for them: SONGS in src/ui/convert/ending.py
HOUSE = 43, 22, 'REPRISE', 'VIVI'		# a number of its own for the song of one room, Cthulhu's Abode: the reprise, and where a soundtrack has none what the original plays there (and not WANPAKU). Who asks for it: room_song in src/main/host.s


# ---- Reading -----------------------------------------------------------------------------------------------------

def load(path):
	"""The neutral song in a file, plain or packed. `look` then says whether it can be played."""
	path = os.path.abspath(path)
	if path.endswith('.json'): song = json.load(open(path))
	elif path.endswith('.json.gz'): song = json.load(gzip.open(path))
	else: raise Refused(f'{path}: a song is a file NAME.json or NAME.json.gz')
	song['from'] = path
	return song


# ---- Looking -----------------------------------------------------------------------------------------------------

clock = strokes.moment


def look(song):
	"""Every way in which a song can be impossible, in the words of its maker."""
	shape.check(song)
	name = song['name']
	def no(what): raise Refused(f'{name}: {what}')
	if len(song['tracks']) > 8:
		extra = [k for k in range(8, len(song['tracks'])) if song['tracks'][k]]
		if extra: no(f"it needs {8 + len(extra)} voices, the chip has 8: the notes of voice {', '.join(str(k + 1) for k in extra)} would be missing ({sum(len(song['tracks'][k]) for k in extra)} notes, the first in {clock(song, song['tracks'][extra[0]][0]['at'])})")
	if not any(song['tracks']): no('it has no notes')
	if song.get('walk') and not (song['echo'] and song['echo']['ms']): no('its echo shall walk, but it has none')
	for v, notes in enumerate(song['tracks'][:8]):
		before = None
		for n in notes:
			at = lambda: f"channel {LETTERS[v]}, {clock(song, n['at'])}: "
			if not 0 <= n['at'] < song['end']: no(at() + 'a note outside of the song')
			if n['end'] is not None and n['end'] <= n['at']: no(at() + 'a note that ends before it begins')
			if before and (n['at'] <= before['at'] or before['end'] is not None and before['end'] > n['at']): no(at() + 'two notes at the same time in one voice; one of them would be missing')
			if n['sound'] is None: no(at() + "the chip's noise belongs to the sound effects; take a sample of noise")
			if not 0 <= n['sound'] < len(song['sounds']): no(at() + f"a note plays sound {n['sound']}, but there are only {len(song['sounds'])}")
			if not 0 <= n['pitch'] < 0x4000: no(at() + f"\"{song['sounds'][n['sound']]['name']}\" is played {n['pitch'] / 4096:.1f} times as fast as it was recorded; the chip does less than 4 times. A sample of a higher note is needed")
			if not all(-128 <= x <= 127 for x in n['level']): no(at() + f"a volume of {max(n['level'], key=abs)}; the chip has 127 at most")
			if n.get('tied') and not before: no(at() + 'a tied note without one before it')
			e, most = n['envelope'], (15, 7, 7, 31)
			if len(e) not in (1, 4) or any(not 0 <= x <= m for x, m in zip(e, most if len(e) == 4 else (255,))): no(at() + f'an envelope {e}: it is [attack to 15, decay to 7, hold to 7, fall to 31] or [one byte]')
			before = n
	return song


def told(song):
	used = collections.Counter(n['sound'] for notes in song['tracks'] for n in notes)
	seconds = song['end'] * song['tick_us'] / 1e6
	return (f"{song['name']} ({song['title']}): {seconds:.1f} s, goes back to {clock(song, song['loop'])}, {sum(map(len, song['tracks']))} notes on {sum(map(bool, song['tracks']))} voices, "
		f"{len(used)} of {len(song['sounds'])} sounds used, {sum(len(s['brr']) // 2 for i, s in enumerate(song['sounds']) if i in used):,} bytes, echo {song['echo']['ms'] if song['echo'] else 0} ms")


def main():
	path = sys.argv[1] if len(sys.argv) > 1 else ''
	if not os.path.exists(path): raise SystemExit(__doc__)
	try: song = look(load(path))
	except strokes.Refused as no: raise SystemExit(f'kit.py: {no}')
	print(told(song))
	if '--json' in sys.argv: json.dump(song, open(sys.argv[sys.argv.index('--json') + 1], 'w'))


if __name__ == '__main__': main()
