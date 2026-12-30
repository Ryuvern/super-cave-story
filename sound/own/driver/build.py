# Cave Story for the SNES, by Ryuvern, 2027. Licence: GPLv3, see LICENCES.md
"""Joins the four parts of our sound driver into one program for the sound chip.

	python3 sound/own/driver/build.py		writes build/own/core/driver.bin, driver.json, driver.inc and says how big it is
	driver()					(bytes from $0200 on, {name: address}). What stays ends before $0A00; from there on lies the beginning, which the list of samples writes over later

driver.json	{"bytes" (what stays), "at_power_on", "names": {name: address}, "parts": {"core", "lend", "score", "tables": bytes}, "free"}
driver.inc	the names that the main processor's side needs (ca65): DRIVER_AT, DRIVER_BYTES, DRIVER_START, SCORE_RING, SCORE_HUSH, SILENCE, PARK (the message that calls park.asm), GUEST_AT, GUEST_BYTES, GUEST_END, DRUMS
"""
import functools, json, os, re, sys
HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.realpath(os.path.join(HERE, '..', '..', '..'))
OUT = os.path.join(ROOT, 'build', 'own', 'core')
if os.path.join(HERE, '..', 'chip') not in sys.path: sys.path.append(os.path.join(HERE, '..', 'chip'))
import asm

PARTS = 'core', 'lend', 'score', 'tables'
AT, END = 0x0200, 0x0a00		# behind it begins the list of samples


@functools.lru_cache(None)
def program():
	"""Assembles the driver."""
	text = ''
	for part in PARTS: text += f'begin_{part}:\n' + open(os.path.join(HERE, part + '.asm')).read() + '\n'
	return asm.build(re.sub(r';.*', '', text.replace('begin_core:\n', '', 1)))		# (the assembler takes an apostrophe in a comment for a text)


def driver():
	"""(the bytes from AT on, {label: address}) of the driver as it goes into the cartridge. Stops if the part that stays is longer than END
	allows, or if the parts do not lie where the start of the driver wants them."""
	p = program()
	stays, end = p.names['behind'], p.names['the_end']
	if stays > END: raise SystemExit(f'build.py: the driver is {stays - END} bytes too long')
	assert p.names['start'] == END and end < 0x0b18 and p.used[0][0] == AT and p.used[-1][1] == end
	return bytes(p.memory[AT:end]), p.names


@functools.lru_cache(None)
def guest():
	"""What a jingle brings along for the song that stands meanwhile (park.asm): (its address, its bytes, the first address behind the place that it needs)."""
	text = ''.join(open(os.path.join(HERE, part + '.asm')).read() + '\n' for part in (*PARTS, 'park'))
	p = asm.build(re.sub(r';.*', '', text))
	begin, end = p.names['park'], p.names['guest_end']
	return begin, bytes(p.memory[begin:p.names['known_was']]), end


def facts():
	data, names = driver()
	begins = [AT, *(names['begin_' + part] for part in PARTS[1:]), names['behind']]
	return {'bytes': names['behind'] - AT, 'at_power_on': names['the_end'] - names['start'], 'parts': {part: b - a for part, a, b in zip(PARTS, begins, begins[1:])}, 'free': END - names['behind'], 'names': dict(sorted(((k, v) for k, v in names.items()), key=lambda x: x[1]))}


def include(data, names):
	"""driver.inc."""
	wanted = {'DRIVER_AT': AT, 'DRIVER_BYTES': len(data), 'DRIVER_START': names['start'], 'SCORE_RING': names['score_ring'], 'SCORE_HUSH': names['score_hush'], 'SILENCE': names['silence'], 'PARK': names['guest'] - names['kinds'], 'GUEST_AT': guest()[0], 'GUEST_BYTES': len(guest()[1]), 'GUEST_END': guest()[2], 'DRUMS': names['drums']}
	return '; Made by sound/own/driver/build.py\n' + ''.join(f'{k}\t= ${v:04x}\n' for k, v in wanted.items())


def main():
	os.makedirs(OUT, exist_ok=True)
	data, names = driver()
	f = facts()
	open(os.path.join(OUT, 'driver.bin'), 'wb').write(data)
	json.dump(f, open(os.path.join(OUT, 'driver.json'), 'w'), indent='\t')
	open(os.path.join(OUT, 'driver.inc'), 'w').write(include(data, names))
	print(f"{f['bytes']} bytes and {f['at_power_on']} that are only needed at power-on ({', '.join(f'{k} {v}' for k, v in f['parts'].items())}), {f['free']} free")


if __name__ == '__main__': main()
