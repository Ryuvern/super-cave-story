# Cave Story for the SNES, by Ryuvern, 2027. Licence: GPLv3, see LICENCES.md
"""Which sound effects can be heard in which room, and which each weapon has: worked out from the original's program (tools/original reads it, and never runs it), its scripts, rooms and table of types.

	python3 sound/own/convert/wishes.py		writes build/own/effects/rooms.json, which rooms.py lays out the sound memory by. Nothing of it goes into Git
	wishes(game)					the same as a dictionary: game = the folder of Doukutsu.exe

rooms.json	{"rooms": {number: {"name", "songs": [...], "sounds": {effect: [who asks for it]}}}, "weapons": {number: [effects]}}. "script" among those who ask: the room's script does, so it can sound at once

A room's sounds are those of every object that can be there (placed, made by the script, made by another object or by the boss), what they sound like when they are hit and when they die, the boss,
the script, and the endless ones that come in through a door because no script on the way ends them."""
import collections, json, os, re, sys
HERE = os.path.dirname(os.path.abspath(__file__))
ROOT = os.path.realpath(os.path.join(HERE, '..', '..', '..'))
OUT = os.path.join(ROOT, 'build', 'own', 'effects', 'rooms.json')
RIVER, CORE, PROPELLER = 40, 41, 58			# the endless ones
FAST = 700						# <SSS with this speed or more is the Core's noise
FAN = 283						# Misery in her frenzy has the numbers of what she makes in a counter
# The routines that fire, by weapon (routine 0x41FE70 chooses by it), and the numbers of the weapons' shots
FIRES = {1: (0x41DBD0,), 2: (0x41DE60,), 3: (0x41E110,), 4: (0x41E3D0,), 5: (0x41E7B0,), 7: (0x41EFD0, 0x41F280), 9: (0x41F580,), 10: (0x41E7B0,), 12: (0x41F710,), 13: (0x41FA10,)}
SHOTS = {1: (1, 2, 3), 2: (4, 5, 6), 3: (7, 8, 9), 4: (10, 11, 12), 5: range(13, 19), 7: range(19, 23), 9: (23, 25, 26, 27), 10: range(28, 34), 12: (34, 35, 36), 13: range(37, 43)}


class Program:
	"""What the routines of objects, bosses, shots and weapons ask for."""
	def __init__(self, game, types):
		"""Reads all routines once, as text (tools/original). game: the folder of Doukutsu.exe; types: its table of objects, which has the
		sounds of being hit and of dying."""
		folder = os.path.join(ROOT, 'tools', 'original')
		if folder not in sys.path: sys.path.insert(0, folder)
		os.environ['CAVE_STORY'] = game
		import constants
		catalog = constants.Catalog()
		self.entries, self.types = {}, types
		for e in catalog.find(['all']):
			key = e.kind, e.routines[0] if e.kind == 'routine' else e.number
			self.entries[key] = constants.collect(catalog, e)

	def sounds(self, kind, number):
		"""{number of an effect}: what this routine starts, what the objects that it makes vanish sound like, and what it writes into the
		fields for being hit and for dying. kind: object, boss, shot or routine."""
		out = set()
		for t in self.entries[kind, number]:
			out |= {int(n) for n in re.findall(r'\bsound\((\d+), mode (?:1|-1)\b', t)}
			out |= {self.types[int(n)].dead_sound for n in re.findall(r'delete_objects_of_type\(type (\d+)[^)]*with smoke 1', t)}
			out |= {int(n) for n in re.findall(r'(?:hurt|death)_sound = (\d+)', t)}
			if 'start_noise(kind 1' in t and 'pitch 0x3E8' in t: out.add(CORE)
		return out

	def creates(self, kind, number):
		"""{type}: the objects that this routine makes, or turns itself into."""
		out = set()
		for t in self.entries[kind, number]:
			out |= {int(n) for n in re.findall(r'create_object\(type (\d+)', t)} | {int(n) for n in re.findall(r'\.type = (\d+)', t)}
			if (kind, number) == ('object', FAN): out |= {int(n) for n in re.findall(r'\.count4 = (\d+)', t)}
		return out

	def with_all_made(self, numbers):
		"""These types and everything that comes out of them, over any number of steps."""
		seen, todo = set(), set(numbers)
		while todo:
			t = todo.pop()
			seen.add(t)
			todo |= self.creates('object', t) - seen
		return seen


def numbers(text, command, at=0, count=1):
	"""Number `at` of the `count` numbers behind every <command."""
	return {int(m[at * 5:at * 5 + 4]) for m in re.findall(rf'<{command}((?:\d{{4}}.?){{{count}}})', text)}


def of_script(text):
	out = numbers(text, 'SOU') | {CORE if speed >= FAST else RIVER for speed in numbers(text, 'SSS')}
	return out | {PROPELLER} if '<SPS' in text else out


def through_doors(scripts):
	"""{room: endless sounds that go on when he comes in}: neither the script of the door nor the one behind it ends them."""
	out, ends = collections.defaultdict(set), re.compile('<CSS|<CPS')
	for text in scripts:
		mine = of_script(text) & {RIVER, CORE, PROPELLER}
		for event in re.split(r'^#\d{4}', text, flags=re.M) if mine else ():
			for door in re.finditer(r'<TRA(\d{4}).(\d{4})', event):
				room = int(door[1])
				behind = re.search(rf'^#{door[2]}(.*?)(?=^#|\Z)', scripts[room], flags=re.M | re.S)
				if not ends.search(event[:door.start()]) and not (behind and ends.search(behind[1])): out[room] |= mine
	return out


def wishes(game):
	"""{"rooms", "weapons"} as in rooms.json, from the original's own files: its objects' table, its rooms, their scripts and its program."""
	folder = os.path.join(ROOT, 'tools', 'data')
	if folder not in sys.path: sys.path.append(folder)
	import sources, tsc
	files = sources.Game(game)
	types = files.npc_table()
	program = Program(game, types)
	stages = files.stages()
	scripts = [tsc.decrypt(files.read_stage(s.file + '.tsc')) for s in stages]
	scripts = [(x.decode('latin1') if isinstance(x, bytes) else x).replace('\r', '') for x in scripts]
	carried, rooms = through_doors(scripts), {}
	for number, (stage, text) in enumerate(zip(stages, scripts)):
		start = {e.type for e in files.entities(stage.file)} | numbers(text, 'CNP', 1, 3) | numbers(text, 'INP', 1, 3) | numbers(text, 'SNP', 0, 4)
		if stage.boss: start |= program.creates('boss', stage.boss)
		who = collections.defaultdict(set)
		for t in program.with_all_made(start) - {0}:
			for n in program.sounds('object', t) | {types[t].hit_sound, types[t].dead_sound}: who[n].add(f'object {t}')
		if stage.boss:
			for n in program.sounds('boss', stage.boss): who[n].add(f'boss {stage.boss}')
		for n in of_script(text): who[n].add('script')
		for n in carried.get(number, ()): who[n].add('goes on from the room before')
		who.pop(0, None)
		rooms[number] = {'name': stage.file, 'songs': sorted(numbers(text, 'CMU')), 'sounds': {n: sorted(w) for n, w in sorted(who.items())}}
	weapons = {w: sorted(set().union(*(program.sounds('routine', r) for r in FIRES[w]), *(program.sounds('shot', s) for s in SHOTS[w]))) for w in SHOTS}
	return {'rooms': rooms, 'weapons': weapons}


def game():
	"""The folder of the original: with its rooms, not only its program."""
	for folder in (os.environ.get('CAVE_GAME'), os.path.join(ROOT, 'build', 'original', 'game')):
		if folder and os.path.isdir(os.path.join(folder, 'data', 'Stage')): return folder
	raise SystemExit('wishes.py: the original game is missing: CAVE_GAME=its folder, or unpack it into build/original/game (build.sh does)')


def main():
	made = wishes(game())
	os.makedirs(os.path.dirname(OUT), exist_ok=True)
	with open(f'{OUT}.{os.getpid()}', 'w') as f: json.dump(made, f, indent=1)
	os.replace(f'{OUT}.{os.getpid()}', OUT)
	print(f"{len(made['rooms'])} rooms, {len(made['weapons'])} weapons, {len({n for r in made['rooms'].values() for n in r['sounds']} | {n for w in made['weapons'].values() for n in w})} effects that they ask for")


if __name__ == '__main__': main()
