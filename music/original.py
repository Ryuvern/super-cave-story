# Cave Story for the SNES, by Ryuvern, 2027. Licence: GPLv3, see LICENCES.md
"""The original game's music: reads the Organya songs, waveforms and drums out of the program file and renders them.

	python3 original.py <Doukutsu.exe> <out folder> [<SONG> ...]

writes <SONG>.wav (48,000 Hz, 32-bit float, the intro and two passes of the loop) and <SONG>.32k.npy (the same at 32,000 Hz).

What each sound adds to what is heard is worked out from the same mix (faithful/stems.py). The program is only read, never run.

What is rendered is what the program asks DirectSound to play (found by disassembling its player):

- Each melody track has two buffers per octave. A buffer is one cycle of the track's waveform, thinned out by taking every
  n-th of the 256 samples: 256, 256, 128, 128, 64, 32, 16 and 8 samples for octaves 0 to 7. It is played in a loop at
  buffer size x note frequency x octave factor / 8 + tuning samples per second.
- A new note starts in the track's other buffer, at the start of the cycle. The old buffer stops looping and plays its
  cycle to the end. So there is no gap and no click between notes.
- The track's volume (0-255) is first multiplied by the global volume, 100, and divided by 127, rounded down. The level is
  (result - 255) x 0.08 dB. So a volume of 255 is 4.4 dB below full, and a step is 0.063 dB. Pan lowers only the far side,
  by up to 25.6 dB.
- Each buffer keeps its own volume and pan. The volume is set in every step in which the track still has an event to come,
  so a track's last note before the loop's end sounds with whatever its buffer had before. Pan is set only by an event.
- A drum is a one-shot at key x 800 + 100 samples per second. A new hit cuts the old one.

How DirectSound fills in between two samples is not in the program. Straight lines are drawn here,
which is what Windows is taken to do; NXEngine-evo's default holds each sample, which adds a harsh edge.
"""
import copy, os, struct, sys
import numpy as np
HERE = os.path.dirname(os.path.abspath(__file__))
sys.path.insert(0, os.path.join(HERE, '..', 'tools'))
import analyse_channels as program
import native

WAVE_SIZE = program.WAVE_SIZE
MIX_RATE = 192000	# the songs are mixed at this rate, then filtered down, so that mixing itself adds no aliasing
PAN = [0, 43, 86, 129, 172, 215, 256, 297, 340, 383, 426, 469, 512]
GLOBAL_VOLUME = 100	# the player's own volume, set when a song starts; at 0x4937A4 in the program
NEVER_SET = 324	# the volume that comes out as 0 dB, which is what a buffer has before the player first sets it


def decibels(volume):
	"""Returns the level in dB of an Organya volume (0-255), in the whole numbers the program calculates with."""
	return (volume * GLOBAL_VOLUME // 127 - 255) * 0.08


def level(volume):
	"""Returns the gain of an Organya volume (0-255)."""
	return 10 ** (decibels(volume) / 20)


def sides(pan):
	"""Returns the gains (left, right) of an Organya pan (0-12, 6 is the middle)."""
	db = (PAN[min(pan, 12)] - 256) / 10
	return (10 ** (-max(db, 0) / 20), 10 ** (min(db, 0) / 20))


def buffer_rate(note):
	"""Returns the samples per second at which the program plays a melody note's buffer."""
	return program.pitch(note) * WAVE_SIZE[min(note.key // 12, 7)]


def drum_rate(key):
	"""Returns the samples per second at which the program plays a drum."""
	return key * 800 + 100


def as_played(song, data):
	"""Returns the song with the volumes and pans that the player's sound buffers really have.

	`song` comes from read_song(), which gives every note the volume and pan of its track. The player has two buffers per
	octave for a melody track and one for a drum. It writes the track's volume to the current buffer only while the track has
	another event to come, and a pan only when an event brings one. A track's volume before its first event is what the song before
	left; 200, the usual value, is assumed. `data` is the song's data in the program.
	"""
	heads = [struct.unpack_from('<HBBH', data, 18 + 6 * i) for i in range(16)]
	at, played, hits = 114, {}, {}
	for track, (*_, count) in enumerate(heads):
		starts = struct.unpack_from(f'<{count}I', data, at)
		keys, lengths, volumes, pans = (data[at + (4 + i) * count:at + (5 + i) * count] for i in range(4))
		at += 8 * count
		volume, coming, position, old, twin, left, note = 200, 0, 0, None, 0, 0, None
		buffer_volume, buffer_pan = {}, {}
		def current():
			"""Returns the name of the buffer in use, or None for a melody track that rests."""
			return 'drum' if track >= 8 else None if old is None else (old // 12, twin)
		for step in range(song.steps):
			if coming < count and starts[coming] == position:
				key = keys[coming]
				if key != 255:
					twin ^= track < 8 and old is not None
					old, left, note = key, lengths[coming], step
				if pans[coming] != 255 and current():
					buffer_pan[current()] = pans[coming]
				if volumes[coming] != 255:
					volume = volumes[coming]
				coming += 1
				if track >= 8 and key != 255:
					hits[track - 8, step] = None
			if track < 8 and left == 0:
				old = None
			left = max(0, left - 1)
			if current():
				if coming < count:
					buffer_volume[current()] = volume
				state = buffer_volume.get(current(), NEVER_SET), buffer_pan.get(current(), 6)
				if track < 8:
					played.setdefault((track, note), []).append(state)
				elif (track - 8, step) in hits:
					hits[track - 8, step] = state
			position += 1
			if position >= song.loop_end:
				position = song.loop_start
				coming = next((i for i, s in enumerate(starts) if s >= position), count)
	result = copy.copy(song)
	result.notes = [n._replace(volumes=[v for v, _ in played[n.track, n.start]], pans=[p for _, p in played[n.track, n.start]]) for n in song.notes]
	result.hits = [h._replace(volume=hits[h.drum, h.start][0], pan=hits[h.drum, h.start][1]) for h in song.hits]
	assert all(len(a.volumes) == b.length for a, b in zip(result.notes, song.notes)), song.name
	return result


class Original:
	"""Everything the program file holds about music."""

	def __init__(self, path):
		"""Reads the program file."""
		data = open(path, 'rb').read()
		resources = program.read_resources(data)
		self.waves = np.frombuffer(resources['WAVE', 'WAVE100'], np.int8).reshape(100, 256) / 128
		self.drums = [program.make_drum(data, address, layers) / 128 for _, address, layers in program.DRUMS]
		songs = {name: as_played(program.read_song(name, song), song) for (kind, name), song in resources.items() if kind == 'ORG'}
		self.songs = {name: song for name, song in sorted(songs.items()) if song.notes or song.hits}
		self.raw = {name: song for (kind, name), song in resources.items() if kind == 'ORG'}

	def buffer(self, wave, octave):
		"""Returns the buffer the program makes of a waveform for one octave."""
		return self.waves[wave][::256 // WAVE_SIZE[min(octave, 7)]].astype(np.float32)

	def mix(self, song, melody=None, drums=None):
		"""Mixes the intro and two passes of the loop at MIX_RATE. Returns a stereo float array; 1.0 is DirectSound's full scale.

		`melody` and `drums` limit it to some tracks (0-7) and drums (0-5).
		"""
		frames_per_step = song.wait * MIX_RATE // 1000
		total = song.steps * frames_per_step
		mix = np.zeros((total, 2), np.float32)
		by_track = {}
		for n in song.notes:
			by_track.setdefault(n.track, []).append(n)
		for track, notes in by_track.items():
			for n, following in zip(notes, notes[1:] + [None]) if melody is None or track in melody else ():
				buffer, step, at = self.buffer(n.wave, n.key // 12), buffer_rate(n) / MIX_RATE, 0.0
				for i, (volume, pan) in enumerate(zip(n.volumes, n.pans)):
					gain, (left, right) = level(volume), sides(pan)
					at = native.mix_voice(mix, (n.start + i) * frames_per_step, frames_per_step, buffer, True, at, step, gain * left, gain * right)
				# The buffer plays its last cycle to the end.
				rest = len(buffer) - at % len(buffer)
				native.mix_voice(mix, (n.start + n.length) * frames_per_step, int(np.ceil(rest / step)), buffer, False, len(buffer) - rest, step, gain * left, gain * right)
		following = {}
		for hit in reversed(song.hits):
			start, drum = hit.start * frames_per_step, self.drums[hit.drum].astype(np.float32)
			step = drum_rate(hit.key) / MIX_RATE
			count = min(int(np.ceil(len(drum) / step)), following.get(hit.drum, total) - start)
			following[hit.drum] = start
			if drums is None or hit.drum in drums:
				gain, (left, right) = level(hit.volume), sides(hit.pan)
				native.mix_voice(mix, start, count, drum, False, 0.0, step, gain * left, gain * right)
		return mix


def write_wav(path, audio, rate):
	"""Writes a stereo float array (1.0 = full scale) as 32-bit float WAV, so nothing can clip."""
	import struct
	data = np.asarray(audio, '<f4').tobytes()
	header = struct.pack('<4sI4s4sIHHIIHH4sI', b'RIFF', 36 + len(data), b'WAVE', b'fmt ', 16, 3, 2, rate, rate * 8, 8, 32, b'data', len(data))
	open(path, 'wb').write(header + data)


def render_song(job):
	"""Renders one song to the output folder (runs in a worker process). Returns a line about it."""
	path, out, name = job
	original = Original(path)
	mix = original.mix(original.songs[name])
	audio = native.decimate(mix, MIX_RATE // 48000)
	write_wav(os.path.join(out, name + '.wav'), audio, 48000)
	np.save(os.path.join(out, name + '.32k.npy'), native.decimate(mix, MIX_RATE // 32000))
	return f'{name:9} {len(audio) / 48000:6.1f} s, peak {np.abs(audio).max():.2f}, RMS {np.sqrt((audio ** 2).mean()):.3f}'


if __name__ == '__main__':
	from concurrent.futures import ProcessPoolExecutor
	os.makedirs(sys.argv[2], exist_ok=True)
	with ProcessPoolExecutor(6) as pool:
		for line in pool.map(render_song, [(sys.argv[1], sys.argv[2], name) for name in sys.argv[3:] or Original(sys.argv[1]).songs]):
			print(line, flush=True)
