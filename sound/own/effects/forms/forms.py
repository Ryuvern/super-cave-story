# Cave Story for the SNES, by Ryuvern, 2027. Licence: GPLv3, see LICENCES.md
"""The sound effects that are played from the sound memory, made out of the original's own program: samples, and every voice as plain steps (form_steps.py says what a voice is).

	python3 sound/own/effects/forms/forms.py [--jobs 4]	writes build/own/effects/forms: forms.json, samples/NAME.brr. Nothing of it goes into Git
	made(jobs)						the same as a dictionary: {"samples": {name: {bytes, round, round_at, brr}}, "effects": {number: {"one": [voice], "two": [voice, voice]}}}

form_plans.py says how each effect is made. Nothing is searched for here: the plans are fixed, and a plan always gives the same bytes."""
import argparse, hashlib, json, os, re, sys
HERE = os.path.dirname(os.path.abspath(__file__))
if HERE not in sys.path: sys.path.insert(0, HERE)
import form_base
from form_base import Settings, convert, effects, sheet_from, sources
import sequence
import form_pieces, form_plans, form_rounds, form_steps, form_waves
PLAIN = re.compile(r'(noise|sine|tri|saw|square)[0-9]+(steps)?')		# the common waves keep their names


def first(n):
	"""As sfx/convert.py makes it."""
	pieces = convert.make_sources(n, effects()[n])
	samples = {}
	for s, *_ in pieces: samples[s.name] = {'brr': form_base.brr(form_base.sixteen(s.data), 0)['brr'], 'round': s.name, 'loop': 0}
	return form_steps.Form([form_steps.of_orders(sequence.bytecode(pieces))], samples)


def exact(n, plan):
	"""sfx/recipes.py's recipe, every tick exact."""
	with Settings(plan['tick'], 12, plan['finer'], plan['coarse']): return form_steps.from_sheet(sheet_from(convert.make_sources(n, effects()[n]), sources.TICK))


def form(n, kind, *how):
	"""One form of effect n. A last {'tied': ...}: it is written once more, in steps of 2 ms."""
	again = how[-1] if how and isinstance(how[-1], dict) and 'tied' in how[-1] else None
	if again: how = how[:-1]
	made = {'first': first, 'exact': exact, 'waves': form_waves.make, 'pieces': form_pieces.make, 'rounds': form_rounds.make}[kind](n, *how)
	return form_steps.again(made, 2, 25, .7, again['tied']) if again else made


def job(work):
	n, voices = work
	return n, voices, form(n, *form_plans.FORMS[n][voices])


def made(jobs=4):
	"""Every effect in the form that form_plans.py names, with equal samples only once: the dictionary of the head of this file."""
	from multiprocessing import get_context
	form_base.chip.program()			# (built once, before several want it)
	work = [(n, v) for n, x in form_plans.FORMS.items() for v in x]
	if jobs == 1: done = {(n, v): f for n, v, f in map(job, work)}
	else:
		with get_context('fork').Pool(jobs) as pool: done = {(n, v): f for n, v, f in pool.imap_unordered(job, work, 1)}
	names, samples, out = {}, {}, {}

	def store(f, s):
		"""Equal samples are there once; the name of all others is told by their bytes."""
		x = f.samples[s]
		then = None if x['round'] is None else x['round'] if x['round'] == s else store(f, x['round'])
		key = x['brr'], x.get('loop', 0) if then == s else then
		if key not in names:
			name = names[key] = s if PLAIN.fullmatch(s) and s not in samples else 'fx' + hashlib.md5(repr(key).encode()).hexdigest()[:6]
			samples[name] = {'bytes': len(x['brr']) // 2, 'round': name if then == s else then, 'round_at': x.get('loop', 0) if then == s else 0, 'brr': x['brr']}
		return names[key]

	for n, v in work:
		f = done[n, v]
		for voice in f.voices: voice['sounds'] = [store(f, s) for s in voice['sounds'] if s != 'quiet']		# ("quiet" lies behind the chip's noise; no note plays it)
		out.setdefault(n, {})[v] = [{k: voice[k] for k in ('tick_us', 'end', 'loop', 'sounds', 'notes', 'volume')} for voice in f.voices]
	return {'samples': samples, 'effects': out}


def write(facts, out=form_base.BUILT):
	"""Writes forms.json and the samples, and takes away the samples of an earlier run that no form has any more."""
	os.makedirs(os.path.join(out, 'samples'), exist_ok=True)
	for f in os.listdir(os.path.join(out, 'samples')):
		if f[:-4] not in facts['samples']: os.remove(os.path.join(out, 'samples', f))
	for name, s in facts['samples'].items():
		with open(os.path.join(out, 'samples', name + '.brr'), 'wb') as f: f.write(bytes.fromhex(s['brr']))
	with open(os.path.join(out, 'forms.json.new'), 'w') as f: json.dump(facts, f, indent=1)
	os.replace(os.path.join(out, 'forms.json.new'), os.path.join(out, 'forms.json'))


def main():
	p = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
	p.add_argument('--jobs', type=int, default=4)
	o = p.parse_args()
	r = made(o.jobs)
	write(r)
	print(f"{len(r['effects'])} effects, {sum(len(x) for x in r['effects'].values())} forms, {len(r['samples'])} samples with {sum(s['bytes'] for s in r['samples'].values()):,} bytes")


if __name__ == '__main__': main()
