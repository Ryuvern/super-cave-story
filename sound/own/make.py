#!/usr/bin/env python3
# Cave Story for the SNES, by Ryuvern, 2027. Licence: GPLv3, see LICENCES.md
"""Builds our whole sound: the one command.

	python3 sound/own/make.py [--jobs 8]		the driver, the sound effects and all songs of the three soundtracks
		[--sets original]			only these soundtracks; the game's menu shows the ones that are there. The Original's songs: music/faithful/build.py, before this
	python3 sound/own/make.py song PATH [NAME]	only one song: does it go, and what does it need? PATH: a neutral song (.json)

What comes out:	build/own/core/driver.bin		the program of the sound chip
		build/own/effects/		the sound effects
		build/own/rom/			everything that goes into the cartridge (sound/own/convert/build.py says what lies there)
It stops at the first thing that is wrong.

The steps, one after the other (STEPS below). What one leaves, the next ones read as files, so each can also be called alone:
	driver/build.py		the sound chip's program out of driver/*.asm			-> build/own/core
	effects/effects.py	the 79 effects out of the original's program: scores with their samples, recordings, and what each is worth	-> build/own/effects
	convert/wishes.py	which room and which weapon asks for which effect, out of the original's rooms, scripts and program	-> build/own/effects/rooms.json
	convert/build.py	the songs of all soundtracks and what the three before it have left: everything for the cartridge	-> build/own/rom"""
import argparse, os, subprocess, sys, time
HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.realpath(os.path.join(HERE, '..', '..'))
CONVERT = 'sound/own/convert/build.py'
STEPS = (			# (what, program, takes --jobs)
	('the driver', 'sound/own/driver/build.py', False),
	('the sound effects', 'sound/own/effects/effects.py', True),
	('which room asks for which effect', 'sound/own/convert/wishes.py', False),
	('the songs and the cartridge\'s areas', CONVERT, True),
)


def run(program, *more): return subprocess.run([sys.executable, '-W', 'ignore', os.path.join(ROOT, program), *more], cwd=ROOT).returncode


def main():
	if sys.argv[1:2] == ['song']: return run(CONVERT, 'try', *sys.argv[2:])
	p = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
	p.add_argument('--jobs', default='8')
	p.add_argument('--sets')
	o = p.parse_args()
	for what, program, jobs in STEPS:
		print(f'--- {what}', flush=True)
		began = time.time()
		how = run(program, *(['--jobs', o.jobs] if jobs else []), *(['--sets', o.sets] if o.sets and program == CONVERT else []))
		if how:
			print(f'make.py: {what} could not be built ({program})')
			return 1
		print(f'    {time.time() - began:.0f} s', flush=True)
	print('Everything is built.')
	return 0


if __name__ == '__main__': sys.exit(main())
