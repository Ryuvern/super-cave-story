# Cave Story for the SNES, by Ryuvern, 2027. Licence: GPLv3, see LICENCES.md
#
# Which sprites every kind of object can show, read from NXEngine's source: the routines an object is given, the routines
# those call, the sprites they set, and the objects and effects they create.
import glob
import re
from collections import defaultdict
from functools import lru_cache

from common import MORE_OBJECTS, SRC, object_names

# Helpers that only handle objects given to them, or that every object can reach. Their contents say nothing about the caller.
NOT_FOLLOWED = {'main', 'RunAI', 'OnTick', 'Run', 'Kill', 'SpawnPowerups', 'SpawnXP', 'effect', 'hurtplayer', 'Load', 'Delete',
	'DealDamage', 'SetState', 'OnMapEntry', 'OnMapExit', 'RunAftermove', 'CreateObject', 'CreateBullet', 'SetType', 'ChangeType', 'Draw', 'Reset', 'ResetState'}
# Calls that name an object type without creating one.
NOT_CREATING = r'\b(?:Count\w*|Kill\w*|Delete\w*|Find\w*|PushBehind|DrawObjects\w*|IsObject\w*)\s*\([^;{}]*?\)'


# Numbered names of an enum in a header, counting from 0.
def enum(path, prefix):
	return {n: i for i, n in enumerate(dict.fromkeys(re.findall(r'^\s*(%s\w+)' % prefix, open(path).read(), re.M)))}



def _strip(text):
	text = re.sub(r'/\*.*?\*/', ' ', text, flags=re.S)
	text = re.sub(r'//[^\n]*', ' ', text)
	return re.sub(r'#ifdef DEBUG.*?#endif', ' ', text, flags=re.S)


# Every function of the source: name -> (file, body). Methods get their plain name and Class::name.
@lru_cache(None)
def functions():
	out = {}
	for path in sorted(glob.glob(SRC + '/**/*.cpp', recursive=True)):
		text = _strip(open(path, errors='replace').read())
		for m in re.finditer(r'^(?:static\s+|inline\s+)*[\w:<>]+[\s*&]+((?:\w+::)?~?\w+)\s*\(([^;{}]*)\)\s*(?:const\s*)?\{', text, re.M):
			depth, i = 1, m.end()
			while depth and i < len(text):
				depth += {'{': 1, '}': -1}.get(text[i], 0)
				i += 1
			name = m[1]
			body = text[m.end():i]
			if name == 'c':
				continue
			if name in out:			# two files may have a helper of the same name: keep both, by file
				out[path + '|' + name] = path, body
			else:
				out[name] = path, body
	return out


# Object type -> the routines it is given with ONTICK and its relatives.
@lru_cache(None)
def routines():
	out = defaultdict(set)
	for path in sorted(glob.glob(SRC + '/**/*.cpp', recursive=True)):
		text = _strip(open(path, errors='replace').read())
		for m in re.finditer(r'\b(ONTICK|ONDEATH|ONSPAWN|AFTERMOVE)\s*\(\s*(OBJ_\w+)\s*,\s*(\w+)\s*\)', text):
			out[m[2]].add((path, m[3]))
		for m in re.finditer(r'\bGENERIC_NPC\w*\s*\(\s*(OBJ_\w+)', text):
			out[m[1]].add((path, 'ai_generic_npc'))
	for name, (_, like) in MORE_OBJECTS.items():
		out[name] = out[like]
	return out


# Number -> name of the object types. Of two names for a number the first; for the map's own types (up to 360) the one that has a routine.
@lru_cache(None)
def type_names():
	out = {}
	for name, number in object_names().items():
		if number not in out or number <= 360 and routines().get(name) and not routines().get(out[number]):
			out[number] = name
	return out


# Where NXEngine gives an object another picture, or makes another object, than the original: {type: {what NXEngine names: what the original has}}.
# The sprites are those of rectangles.py. (Curly's guns: PART_SPRITES in fit.py.)
INSTEAD = {
	'OBJ_CURLYBOSS_SHOT': {'SPR_SHOT_MGUN_L1': 'SPR_CURLYBOSS_SHOT', 'SPR_SHOT_MGUN_L1V': 'SPR_CURLYBOSS_SHOT'},
	'OBJ_CAI_GUN': {'SPR_PSTAR': 'SPR_CURLYS_PSTAR', 'SPR_PSTAR_VERT': 'SPR_CURLYS_PSTAR', 'SPR_MGUN': 'SPR_CURLYS_MGUN', 'SPR_MGUN_VERT': 'SPR_CURLYS_MGUN'},
	'OBJ_PUPPY_ITEMS': {'SPR_PUPPY': 'SPR_PUPPY_ITEMS'},
	'OBJ_THE_CAST': {'SPR_MALCO_BROKEN': 'SPR_MALCO_CAST'},
	'OBJ_SUE_FRENZIED': {'SPR_SUE': 'SPR_SUE_FRENZIED'},							# her frame 12
	'OBJ_GIANT_BEETLE_2': {'OBJ_GIANT_BEETLE_SHOT': 'OBJ_GIANT_BEETLE_2_SHOT'},
	'OBJ_GIANT_BEETLE_2_SHOT': {'SPR_GIANT_BEETLE_SHOT': 'SPR_GIANT_BEETLE_2_SHOT'},
	'OBJ_CHIE_CAGED': {'SPR_CHIE': 'SPR_CHIE_CAGED'}, 'OBJ_CHACO_CAGED': {'SPR_CHACO': 'SPR_CHACO_CAGED'}, 'OBJ_SANTA_CAGED': {'SPR_SANTA': 'SPR_SANTA_CAGED'},
}


def _find(path, name):
	f = functions()
	return f.get(path + '|' + name) or (f.get(name) if f.get(name, ('',))[0] == path or path + '|' + name not in f else None)


# All code reachable from some routines, joined.
def reachable(roots):
	seen, todo, code = set(), list(roots), {}
	while todo:
		path, name = todo.pop()
		hit = _find(path, name)
		if not hit or (hit[0], name) in seen:
			continue
		seen.add((hit[0], name))
		code[(hit[0], name)] = hit[1]
		for call in set(re.findall(r'\b(\w+)\s*\(', hit[1])) - NOT_FOLLOWED:
			if _find(hit[0], call):
				todo.append((hit[0], call))
	return code


# Object type -> its sprite when it is created.
@lru_cache(None)
def first_sprites():
	out = {}
	text = _strip(open(SRC + '/autogen/AssignSprites.cpp').read()) + _strip(open(SRC + '/game.cpp').read())
	for m in re.finditer(r'ASSIGN_SPRITE\((OBJ_\w+),\s*(SPR_\w+)\)|objprop\[(OBJ_\w+)\]\.sprite\s*=\s*(SPR_\w+)', text):
		out[m[1] or m[3]] = m[2] or m[4]
	for name, (_, like) in MORE_OBJECTS.items():
		out[name] = out[like]
	return out


def _read(code):
	made, sprites, effects = set(), set(), set()
	for body in code.values():
		body = re.sub(NOT_CREATING, ' ', body)
		body = re.sub(r'case\s+(?:OBJ|SPR)_\w+', ' ', body)
		body = re.sub(r'[!=]=\s*(?:OBJ|SPR)_\w+', ' ', body)
		made |= set(re.findall(r'\bOBJ_\w+', body))
		sprites |= set(re.findall(r'\bSPR_\w+', body))
		effects |= set(re.findall(r'\bEFFECT_\w+', body))
	return made, sprites, effects


# Every place of the source where a sprite's number is worked out instead of named: a reader of names alone misses the sprites that such a place
# chooses. For each the object that gets the sprites and the sprites, or where they are taken care of.
COMPUTED = {
	'ai/sand/curly_boss.cpp: shot->sprite++': ('OBJ_CURLYBOSS_SHOT', {'SPR_SHOT_MGUN_L1V'}),
	'ai/boss/sisters.cpp: head[i]->sprite = SPR_SISTERS_HEAD_1 + i': ('OBJ_SISTERS_HEAD', {'SPR_SISTERS_HEAD_1', 'SPR_SISTERS_HEAD_2'}),
	'ai/boss/sisters.cpp: SIFSprite *sprite = &Renderer::getInstance()->sprites.sprites[SPR_SISTERS_HEAD_1 + index]': ('OBJ_SISTERS_HEAD', {'SPR_SISTERS_HEAD_1', 'SPR_SISTERS_HEAD_2'}),
	'ai/boss/x.cpp: tread->sprite = sprite': ('OBJ_X_TREAD', {'SPR_X_TREAD_UPPER', 'SPR_X_TREAD_LOWER'}),
	'ai/boss/omega.cpp: pieces[LEFTLEG]->sprite = pieces[RIGHTLEG]->sprite = SPR_OMG_LEG_INAIR': ('OBJ_OMEGA_LEG', {'SPR_OMG_LEG_INAIR'}),
	'ai/boss/omega.cpp: pieces[LEFTLEG]->sprite = pieces[RIGHTLEG]->sprite = SPR_OMG_LEG_ONGROUND': ('OBJ_OMEGA_LEG', {'SPR_OMG_LEG_ONGROUND'}),
	'endgame/misc.cpp: cloud->sprite = cloud_sprites[type]': ('OBJ_CLOUD_SPAWNER', {'SPR_CLOUD_%d' % n for n in (1, 2, 3, 4)}),
	'endgame/misc.cpp: o->sprite = cast_data[o->dirparam].sprite': 'the cast: PART_SPRITES in fit.py',
	'endgame/misc.cpp: o->sprite = player->sprite': "a copy of Quote: MYCHAR is named beside it",
	'ai/npc/curly_ai.cpp: o->sprite = (curly->curly.gunsprite + 1)': "Curly's gun held up or down: goes with the gun she has, PART_SPRITES in fit.py",
	'ai/npc/curly_ai.cpp: o->sprite = curly->curly.gunsprite': "Curly's gun: goes with the gun she has, PART_SPRITES in fit.py",
	'ai/weapons/spur.cpp: trail->sprite = trail_sprites[o->shot.level]': 'a weapon: WEAPONS in fit.py',
	'ai/weapons/spur.cpp: trail->sprite++': 'a weapon: WEAPONS in fit.py',
	'p_arms.cpp: shot->sprite = info->sprite': 'a weapon: WEAPONS in fit.py',
	'p_arms.cpp: shot->sprite++': 'a weapon, shot upwards or downwards: WEAPONS in fit.py',
	'player.cpp: default: s = SPR_WEAPONS_START + (wpn * 2)': "Quote's gun: GUNS in fit.py, the slot of the gun",
	'object.cpp: o->sprite = objprop[type].sprite': 'the first sprite of a type: first_sprites()',
	'caret.cpp: c->sprite = sprite': 'effects: ALWAYS and Room.effect_sprites in fit.py',
	'floattext.cpp: this->sprite = sprite': 'numbers: ALWAYS in fit.py',
	'screeneffect.cpp: fade.sprite = spr': 'the fade: colour math and a window, no sprite',
	'intro/title.cpp: title.sprite = titlescreens[t].sprite': 'the title: screens.py',
	'ai/IrregularBBox.cpp: bbox[i]->sprite = SPR_BBOX_PUPPET_1 + i': 'invisible boxes',
	'ai/boss/undead_core.cpp: bbox[i]->sprite = SPR_BBOX_PUPPET_1 + i': 'invisible boxes',
	'TextBox/TextBox.cpp: Renderer::getInstance()->sprites.drawSprite((fCoords.x + 14) + fFaceXOffset, fCoords.y + CONTENT_Y - 3, SPR_FACES_0 + faceFrame, fFace)': 'faces: screens.py',
	'TextBox/TextBox.cpp: Renderer::getInstance()->sprites.drawSpriteMirrored(fCoords.x + fCoords.w - FACE_W + fFaceXOffset - 14, fCoords.y + CONTENT_Y - 3, SPR_FACES_0 + faceFrame, fFace)': 'faces: screens.py',
}


# Sprites that an object's routine (not a weapon's, not the engine's) puts on an object it has just created: {(the file's text of the routine, sprite): type of the new object}.
@lru_cache(None)
def gifts():
	out = {}
	for path, body in functions().values():
		if not path.startswith(SRC + '/ai/') or path.startswith(SRC + '/ai/weapons/'):
			continue
		new = {m[1]: m[2] for m in re.finditer(r'\b(\w+)\s*=\s*(?:CreateObject|SpawnObject\w*)\s*\([^;]*?\b(OBJ_\w+)[^;]*;', body)}
		for m in re.finditer(r'\b(\w+)->sprite\s*=\s*(SPR_\w+)\s*;', body):
			if m[1] in new and m[1] != 'o':
				out[(body, m[2])] = new[m[1]]
	return out


# What an object type can show and create: (sprites, objects, effects).
@lru_cache(None)
def describe(obj):
	code = reachable(routines().get(obj, ()))
	made, sprites, effects = _read(code)
	for body in code.values():						# a sprite that only goes to a new object is that object's
		for sprite in {s for (b, s), o in gifts().items() if b == body and o != obj}:
			if not re.search(r'\bo->sprite\s*=[^;]*\b%s\b' % sprite, '\n'.join(code.values())):
				sprites = sprites - {sprite}
	sprites = sprites | {s for (_, s), o in gifts().items() if o == obj}
	if obj in first_sprites():
		sprites = sprites | {first_sprites()[obj]}
	sprites = sprites.union(*(how[1] for how in COMPUTED.values() if how[0] == obj))
	ours = lambda names: {INSTEAD.get(obj, {}).get(n, n) for n in names}
	return ours(sprites - {'SPR_NULL'}), ours(made - {obj, 'OBJ_NULL'}), effects


# The same for a stage boss: everything in the file of its class.
@lru_cache(None)
def describe_boss(number):
	names = {v: k for k, v in enum(SRC + '/stageboss.h', 'BOSS_').items()}
	text = _strip(open(SRC + '/stageboss.cpp').read())
	m = re.search(r'case %s:\s*fBoss = new (\w+)' % names.get(number, '?'), text)
	if not m:
		return set(), set(), set()
	roots = [(v[0], k.split('|')[-1]) for k, v in functions().items() if k.split('|')[-1].startswith(m[1] + '::')]
	made, sprites, effects = _read(reachable(roots))
	return sprites - {'SPR_NULL'}, made - {'OBJ_NULL'}, effects


# Everything that can follow from some objects: closes over what they create. Returns (objects, sprites, effects).
def closure(objects):
	done, todo, sprites, effects = set(), set(objects), set(), set()
	while todo:
		o = todo.pop()
		done.add(o)
		s, made, e = describe(o)
		sprites |= s
		effects |= e
		todo |= made - done
	return done, sprites, effects


# Can shots hurt it at some moment although its flags in npc.tbl do not say so? And the experience that its code hands out by
# itself, apart from what the table gives when it dies: (may be shot, [amounts]).
@lru_cache(None)
def rewards(obj):
	code = '\n'.join(reachable(routines().get(obj, ())).values())
	return bool(re.search(r'\bo->flags\s*\|=[^;]*FLAG_SHOOTABLE', code)), [int(n) for n in re.findall(r'SpawnXP\(\s*(\d+)\s*\)', code)]
