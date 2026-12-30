# Cave Story for the SNES, by Ryuvern, 2027. Licence: GPLv3, see LICENCES.md
"""Builds play.cpp and plays register writes on the emulated sound chip.

	sound = chip.play(memory, log, 1.5)		memory: the 64 KB of the sound memory as bytes, log: LOG records in the order of their times, 1.5: seconds

Times are cycles of the sound processor, 1,024 per millisecond. Nothing is ever sent to a sound device."""
import fcntl, hashlib, os, shutil, subprocess, tempfile
for limit in ('OPENBLAS_NUM_THREADS', 'OMP_NUM_THREADS'):
	os.environ.setdefault(limit, '1')
import numpy as np

HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.realpath(os.path.join(HERE, '..', '..', '..'))
BUILD = os.path.join(ROOT, 'build', 'own', 'chip')
# The emulator is ares' (ISC licence)
EMULATOR = os.path.join(ROOT, 'tools', 'soundchip', 'src')

LOG = np.dtype([('cycle', '<u4'), ('register', 'u1'), ('value', 'u1'), ('none', '<u2')])

# The line that a copy of the emulator gets, so that play.cpp hears every sample: file, line as it stands there, what comes behind it
HOOK = 'dsp/dsp.cpp', '  sampleBuffer.write(left, right);\n', '  ::sampleMade(left, right);\n'


def prepare(work):
	"""Copies the emulator to the folder `work` and adds the hook."""
	shutil.rmtree(work, ignore_errors=True)
	shutil.copytree(EMULATOR, work)
	name, line, more = HOOK
	text = open(os.path.join(work, name)).read()
	if text.count(line) != 1: raise SystemExit(f'chip.py: {name} of the emulator has the line "{line.strip()}" {text.count(line)} times')
	open(os.path.join(work, name), 'w').write(text.replace(line, line + more))


def program():
	"""Builds play if play.cpp or this file is another one than it was built from, and returns its path. Several at once wait for each other.
	(By what stands in them, not by their times: a copy of the tree keeps the times of the place it came from, and an old program can look newer than the new source.)"""
	os.makedirs(BUILD, exist_ok=True)
	path, sources = os.path.join(BUILD, 'play'), [os.path.join(HERE, 'play.cpp'), os.path.abspath(__file__)]
	mark = hashlib.sha256(b'\0'.join(open(s, 'rb').read() for s in sources)).hexdigest()
	fresh = lambda: os.path.exists(path) and os.path.exists(path + '.of') and open(path + '.of').read() == mark
	if fresh():
		return path
	with open(path + '.lock', 'w') as lock:
		fcntl.flock(lock, fcntl.LOCK_EX)
		if fresh():
			return path
		work = os.path.join(BUILD, 'emulator')
		prepare(work)
		subprocess.run(['g++', '-std=c++17', '-O2', '-w', '-I' + work, '-I' + os.path.join(ROOT, 'music', 'native'), '-o', path + '.new', sources[0]], check=True)
		os.replace(path + '.new', path)
		with open(path + '.of.new', 'w') as f: f.write(mark)
		os.replace(path + '.of.new', path + '.of')
	return path


def play(memory, log, seconds):
	"""Lets the writes of a log go to the chip, with these 64 KB in its memory, and returns what comes out: [sample, left and right], 32,000 a second."""
	with tempfile.TemporaryDirectory(dir=os.environ.get('TMPDIR', None)) as work:
		names = [os.path.join(work, x) for x in ('memory', 'log', 'sound')]
		open(names[0], 'wb').write(memory)
		log.tofile(names[1])
		done = subprocess.run([program(), *names, str(seconds)], capture_output=True, text=True)
		if done.returncode: raise RuntimeError(done.stderr.strip() or f'play ended with {done.returncode}')
		return np.fromfile(names[2], '<i2').reshape(-1, 2)
