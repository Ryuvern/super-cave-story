# Cave Story for the SNES, by Ryuvern, 2027. Licence: GPLv3, see LICENCES.md
"""Reads the sound effects of the original program and plays them exactly as it does.

The original stores no recordings. It stores one record of 112 bytes per part of an effect and computes the samples when it
starts. The record and the arithmetic were read from the program itself: the table of effects is taken from the calls that build
them, the arithmetic from the routine they call. The program is only read, never run.

	python3 sfx/pixtone.py <Doukutsu.exe> <output folder>		writes every effect as an 8-bit 22,050 Hz WAV file
"""
import re, struct, sys, wave
from dataclasses import dataclass
from pathlib import Path

import numpy as np

RATE = 22050
RECORD_SIZE = 112
IMAGE_BASE = 0x400000			# file offsets and memory addresses differ by this in the original program
WAVES = ['sine', 'triangle', 'saw up', 'saw down', 'square', 'noise']
NOISE_WAVE = 5
FIRST_DRUM = 150				# effects from here on are the drums of the music


@dataclass
class Oscillator:
	wave: int			# index in WAVES
	cycles: float		# cycles of the 256-step wave over the whole part
	level: int			# 0 to 63, 64 would be full
	offset: int			# start position in the wave


@dataclass
class Part:
	samples: int		# length at 22,050 Hz
	main: Oscillator
	pitch: Oscillator
	volume: Oscillator
	envelope: list		# [(position 0 to 255, level 0 to 63)], the first position is 0

	@property
	def seconds(self): return self.samples / RATE

	@property
	def hertz(self): return self.main.cycles / self.seconds


def truncate(values): return np.trunc(values).astype(np.int64)


def make_waves():
	"""The six waves of 256 steps, each from -64 to 64."""
	n = np.arange(256)
	up = lambda count: n[:count]
	waves = np.zeros((6, 256), np.int64)
	waves[0] = truncate(np.sin(n * 3.1416 / 128.0) * 64.0)
	waves[1] = np.concatenate([up(64), 64 - up(128), up(64) - 64])
	waves[2] = n // 2 - 64
	waves[3] = 64 - n // 2
	waves[4] = np.where(n < 128, 64, -64)
	seed = 0			# srand(0), then the C library's rand()
	for i in range(256):
		seed = (seed * 214013 + 2531011) & 0xffffffff
		low = seed >> 16 & 0xff
		waves[5][i] = int((low - 256 if low > 127 else low) / 2)
	return waves


WAVE_TABLE = make_waves()


def envelope_steps(part):
	"""The 256 envelope levels of a part. A corner that is not later than the one before it is skipped, as in the original."""
	steps = np.zeros(256)
	position, value = 0, 0.0
	corners = part.envelope + [(256, 0)]
	for (x0, y0), (x1, y1) in zip(corners, corners[1:]):
		value = float(y0)
		while position < x1:
			steps[position] = int(value)
			value += (y1 - y0) / (x1 - x0)
			position += 1
	return steps


def phases(oscillator, samples):
	"""Positions of an oscillator that runs at a constant speed."""
	step = 256.0 * oscillator.cycles / samples
	return np.cumsum(np.concatenate([[float(oscillator.offset)], np.full(samples - 1, step)]))


def pitch_factor(part):
	"""The speed of the main wave at every sample, 1 = no change. Upward swings count four times as much as downward ones."""
	swing = WAVE_TABLE[part.pitch.wave][truncate(phases(part.pitch, part.samples)) & 255] * part.pitch.level
	return np.where(swing < 0, 1 + swing * .5 / 4096, 1 + swing * 2 / 4096)


def volume_factor(part):
	"""The tremolo at every sample, 1 = no change."""
	swing = WAVE_TABLE[part.volume.wave][truncate(phases(part.volume, part.samples)) & 255] * part.volume.level
	return (truncate(swing / 64) + 64) / 64


def envelope_factor(part):
	"""The envelope at every sample, 0 to 1 (63 / 64 at most)."""
	return envelope_steps(part)[np.arange(part.samples) * 256 // part.samples] / 64


def render_part(part):
	"""One part as the original computes it: whole numbers from -127 to 127 (about), rounded towards zero after every product."""
	step = 256.0 * part.main.cycles / part.samples
	position = np.cumsum(np.concatenate([[float(part.main.offset)], step * pitch_factor(part)[:-1]]))
	main = truncate(WAVE_TABLE[part.main.wave][truncate(position) & 255] * part.main.level / 64)
	loud = truncate(main * np.round(volume_factor(part) * 64) / 64)
	return truncate(loud * np.round(envelope_factor(part) * 64) / 64)


def render(parts):
	"""A whole effect: the parts added and limited to 8 bits."""
	mixed = np.zeros(max(p.samples for p in parts), np.int64)
	for part in parts:
		mixed[:part.samples] = np.clip(mixed[:part.samples] + render_part(part), -128, 127)
	return mixed


def read_record(program, offset):
	fields = struct.unpack_from('<iii4xdiii4xdiii4xdii7i', program, offset)
	used, samples = fields[:2]
	assert used == 1 and 0 < samples < 200000, f'no effect at {offset:#x}'
	main, pitch, volume = (Oscillator(*fields[i:i + 4]) for i in (2, 6, 10))
	initial, ax, ay, bx, by, cx, cy = fields[14:]
	return Part(samples, main, pitch, volume, [(0, initial), (ax, ay), (bx, by), (cx, cy)])


def load_effects(program_file):
	"""{effect number: [Part]}. The table is found by its machine code: push number, push parts, push address, call."""
	program = Path(program_file).read_bytes()
	calls = re.compile(rb'(?:\x6a(.)|\x68(.{4}))\x6a([\x01-\x04])\x68(...\x00)\xe8(....)', re.S)
	found, routine = [], {}
	for m in calls.finditer(program):
		number = m[1][0] if m[1] else struct.unpack('<I', m[2])[0]
		offset = struct.unpack('<I', m[4])[0] - IMAGE_BASE
		if not 0x8f000 <= offset < 0x9a000 or number > 255: continue
		target = m.end() + struct.unpack('<i', m[5])[0]
		found.append((target, number, m[3][0], offset))
		routine[target] = routine.get(target, 0) + 1
	maker = max(routine, key=routine.get)
	effects = {}
	for target, number, parts, offset in found:		# number 104 is built twice, the second one stays
		if target == maker:
			effects[number] = [read_record(program, offset + RECORD_SIZE * i) for i in range(parts)]
	return dict(sorted(effects.items()))


def write_wav(path, samples, rate):
	"""Mono WAV file of 8 bits. samples: whole numbers from -128 to 127."""
	with wave.open(str(path), 'wb') as f:
		f.setparams((1, 1, rate, 0, 'NONE', ''))
		f.writeframes((np.asarray(samples) + 128).astype(np.uint8).tobytes())


if __name__ == '__main__':
	if len(sys.argv) != 3: sys.exit(__doc__)
	out = Path(sys.argv[2])
	out.mkdir(parents=True, exist_ok=True)
	effects = load_effects(sys.argv[1])
	for number, parts in effects.items(): write_wav(out / f'{number:03}.wav', render(parts), RATE)
	print(f'{len(effects)} effects written, {sum(n < FIRST_DRUM for n in effects)} without the drums')
