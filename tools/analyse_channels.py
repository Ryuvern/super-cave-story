# Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
"""Reads the songs of the original program: its resources, the notes and drum hits of a song on each track, the sound of each drum.

The program file is only read, never run. Songs, waveforms and drum parameters all come from it.
A song is played through twice, so that notes and drum tails that ring across the loop point are there in the second pass.
"""
import collections, math, struct
import numpy as np

NOTE_NAMES_HZ = [262, 277, 294, 311, 330, 349, 370, 392, 415, 440, 466, 494]
WAVE_SIZE = [256, 256, 128, 128, 64, 32, 16, 8]
OCTAVE = [1, 2, 4, 8, 16, 32, 64, 128]
# Address in the program of each drum's sound parameters, and how many layers it has. Drum track n always plays drum n.
DRUMS = [('kick', 0x922D0, 2), ('snare', 0x923B0, 2), ('hat', 0x92490, 1), ('open hat', 0x92500, 1), ('tom', 0x92570, 2), ('perc', 0x929D0, 2)]

Note = collections.namedtuple('Note', 'track start length key wave tune volumes pans')
Hit = collections.namedtuple('Hit', 'drum start key volume pan')


class Song:
	"""One song: its timing and its melody notes and drum hits over two passes of the loop."""
	def __init__(self, name, wait, loop_start, loop_end, notes, hits):
		self.name, self.wait, self.loop_start, self.loop_end = name, wait, loop_start, loop_end
		self.notes, self.hits = notes, hits
		self.steps = 2 * loop_end - loop_start

def read_resources(data):
	"""Returns {(type, name): bytes} for every resource in a Windows program file."""
	pe = struct.unpack_from('<I', data, 0x3C)[0]
	count, optional = struct.unpack_from('<H', data, pe + 6)[0], struct.unpack_from('<H', data, pe + 20)[0]
	sections = [struct.unpack_from('<IIII', data, pe + 24 + optional + 40 * i + 8) for i in range(count)]
	offset = lambda rva: next(rva - va + raw for size, va, raw_size, raw in sections if va <= rva < va + max(size, raw_size))
	base = offset(struct.unpack_from('<I', data, pe + 24 + 96 + 16)[0])

	def entries(at):
		"""Yields (name or number, position of its data) for each entry of one resource directory."""
		named, numbered = struct.unpack_from('<HH', data, at + 12)
		for i in range(named + numbered):
			name, target = struct.unpack_from('<II', data, at + 16 + 8 * i)
			if name >> 31:
				text = base + (name & 0x7FFFFFFF)
				length = struct.unpack_from('<H', data, text)[0]
				name = data[text + 2:text + 2 + 2 * length].decode('utf-16le')
			yield name, base + (target & 0x7FFFFFFF)

	found = {}
	for kind, names in entries(base):
		for name, languages in entries(names):
			for _, leaf in entries(languages):
				rva, size = struct.unpack_from('<II', data, leaf)
				found[kind, name] = data[offset(rva):offset(rva) + size]
	return found


def read_song(name, data):
	"""Parses one Organya song and plays it through twice, as the program's own player does.

	Key 255 starts no note: the event only changes volume or pan. Volume or pan 255 means unchanged. A note sounds for
	`length` steps or until the next note on its track. Tracks 0-7 are melody, 8-15 drums. The end step is not played.
	"""
	wait, _, _, loop_start, loop_end = struct.unpack_from('<HBBII', data, 6)
	heads = [struct.unpack_from('<HBBH', data, 18 + 6 * i) for i in range(16)]
	at, tracks = 114, []
	for *_, count in heads:
		columns = [struct.unpack_from(f'<{count}I', data, at)] + [data[at + (4 + i) * count:at + (5 + i) * count] for i in range(4)]
		tracks.append([e for e in zip(*columns)])
		at += 8 * count
	assert at == len(data), f'{name}: {len(data) - at} bytes left over'
	notes, hits, total = [], [], 2 * loop_end - loop_start
	for track, events in enumerate(tracks):
		first = [e for e in events if e[0] < loop_end]
		again = [(e[0] + loop_end - loop_start, *e[1:]) for e in first if e[0] >= loop_start]
		volume, pan, current, left = 200, 6, None, 0
		at_step = {}
		for e in first + again:
			at_step.setdefault(e[0], e)
		for step in range(total):
			event = at_step.get(step)
			if event:
				_, key, length, new_volume, new_pan = event
				volume = new_volume if new_volume != 255 else volume
				pan = new_pan if new_pan != 255 else pan
				if key != 255 and track < 8:
					current, left = Note(track, step, 0, key, heads[track][1], heads[track][0] - 1000, [], []), length
					notes.append(current)
				elif key != 255:
					hits.append(Hit(track - 8, step, key, volume, pan))
			if left > 0 and current:
				current.volumes.append(volume)
				current.pans.append(pan)
				left -= 1
	notes = [n._replace(length=len(n.volumes)) for n in notes if n.volumes]
	return Song(name, wait, loop_start, loop_end, notes, hits)


def make_drum(data, address, layers):
	"""Synthesises one drum from the program's parameters. The method follows Pixtone.cpp in NXEngine-evo."""
	noise, seed = [], 0
	for i in range(256):
		seed = (seed * 214013 + 2531011) & 0xFFFFFFFF
		noise.append(int(((seed >> 16 & 0xFF) ^ 0x80) - 0x80) / 2)
	i = np.arange(256)
	triangle = np.where(i < 64, i, np.where(i < 192, 128 - i, i - 256))
	shapes = [np.trunc(64 * np.sin(i * math.pi / 128)), triangle, i // 2 - 64, 64 - i // 2, 64 - (i & 128), np.array(noise)]
	mixed = np.zeros(0)
	for layer in range(layers):
		v = struct.unpack_from('<iii4xdiii4xdiii4xdii7i', data, address + 112 * layer)
		size, start = v[1], v[14]
		wave, freq, amp = v[2:6], v[6:10], v[10:14]
		t = np.arange(size) * 256 / size
		sample = lambda osc: shapes[osc[0] % 6][(osc[3] + t * osc[1]).astype(int) & 255] * osc[2]
		bend = sample(freq)
		step = 256 * wave[1] / size * (1 + np.where(bend < 0, bend / 8192, bend / 2048))
		position = wave[3] + np.concatenate([[0], np.cumsum(step)[:-1]])
		main = shapes[wave[0] % 6][position.astype(int) & 255] * wave[2]
		points = sorted(zip(v[15::2], v[16::2]))
		times, values = np.array([0] + [p[0] for p in points] + [256]), np.array([start] + [p[1] for p in points] + [0])
		now = np.floor(t).astype(int)
		k = np.searchsorted(times, now, side='right') - 1
		envelope = values[k] + np.trunc((now - times[k]) * (values[k + 1] - values[k]) / np.maximum(times[k + 1] - times[k], 1))
		out = np.trunc(np.trunc(main * (sample(amp) + 4096) / 4096) * envelope / 4096)
		mixed = np.pad(mixed, (0, max(0, size - len(mixed))))
		mixed[:size] += out
	return np.clip(mixed, -127, 127)


def samples_until(drum, drop):
	"""Returns how many samples of a drum pass before it stays more than `drop` dB under its loudest 5 ms."""
	block = 110
	level = np.sqrt(np.add.reduceat(drum ** 2, np.arange(0, len(drum), block)) / block)
	return min(len(drum), (int(np.nonzero(level >= level.max() * 10 ** (-drop / 20))[0][-1]) + 1) * block)


def pitch(note):
	"""Returns the frequency in Hz that the original program plays a melody note at."""
	octave = min(note.key // 12, 7)
	return NOTE_NAMES_HZ[note.key % 12] * OCTAVE[octave] / 8 + note.tune / WAVE_SIZE[octave]
