#!/usr/bin/env python3
# Cave Story for the SNES, by Ryuvern, 2027. Licence: GPLv3, see LICENCES.md
"""The shooting star: the short sound of our own at power-on, while the screen says whose port this is.

	python3 sound/own/start/star.py			says what is in star.json, the sound that the game has: a neutral song (sound/own/data/song.py) with its samples. The build takes that file as it is
	song()						the song as a dictionary, as the converter gets it

It is a song for our driver like any other, so it has all eight voices, and nothing of it stays anywhere when the screen is over. Its waves are sums of whole harmonics.

THE KIND OF SOUND: a glittering ribbon that falls and goes far away. A note every 50 ms, perfectly even; each is struck four times within 20 ms: a bell in the middle with an almost pure tone under it, then the same bell left, then
right, each a few hundredths of a semitone higher. The bell has the tone and, two octaves above it, a second small bell.
THE NOTES: only the five of F#, G#, A#, C#, D#, falling in fifths and climbing back in fourths, so nearly every step is the interval with which the title's song begins (G#-D#, Cave Story). No two of them rub, so all may ring into
each other. Behind the fall the ribbon goes to and fro between neighbours and sinks, one place in every seven notes, never up again.
THE WAY OUT: six seconds, straight down to silence, and more and more space instead of the star. The first second is struck live, on four voices. Everything further away is two waves in stereo, one behind the other."""
import json, os, sys
HERE = os.path.dirname(os.path.abspath(__file__))

CHOICE = os.environ.get('CSNES_STAR', os.path.join(HERE, 'star.json'))	# To hear another sound: CSNES_STAR=other.json python3 sound/own/convert/build.py. For good: put it in the place of star.json
NAME, NUMBER = 'STAR', 44		# the song's number in the cartridge's table: behind the original's 41, the reprise and Cthulhu's Abode. The game itself never asks for it
STEP = 2				# ms: a tick of the song is a step of the driver
LONG = 8192				# bytes: a sound without a loop that has more comes out of the cartridge while it sounds. The driver can do that on two voices; and nobody waits for it in the dark


def song():
	s = json.load(open(CHOICE)) | {'name': NAME}
	first = sorted((track[0]['at'], v, track[0]['sound']) for v, track in enumerate(s['tracks']) if len(track) == 1)
	for _, _, n in [x for x in first if s['sounds'][x[2]]['loop'] is None and len(s['sounds'][x[2]]['brr']) > 2 * LONG][:2]: s['sounds'][n]['stream'] = True
	return s


def write(path):
	"""The song as a file; returns its path."""
	os.makedirs(os.path.dirname(os.path.abspath(path)), exist_ok=True)
	with open(path, 'w') as f: f.write(json.dumps(song()) + '\n')
	return path


def main():
	if len(sys.argv) > 1: raise SystemExit(__doc__)
	s = song()
	last = max(n['at'] for t in s['tracks'] for n in t) * STEP
	print(f"{sum(map(len, s['tracks']))} strokes on {sum(map(bool, s['tracks']))} voices, the last at {last / 1000:.2f} s, {sum(len(x['brr']) // 2 for x in s['sounds']):,} bytes of waves")


if __name__ == '__main__': main()
