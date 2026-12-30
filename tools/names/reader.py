# Cave Story for the SNES, by Ryuvern, 2027. Licence: GPLv3, see LICENCES.md
"""Reads the assembly files of the parts: which names each part defines, declares and uses.

It reads the text and expands the macros, so it also works while a part does not assemble. Every branch of an .if counts."""
import os, re, shutil
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
CC65 = Path(os.environ.get("CC65") or Path(shutil.which("ca65") or "ca65").parent)		# the folder of ca65

MNEMONICS = set("""adc and asl bcc bcs beq bge bit blt bmi bne bpl bra brk brl bvc bvs clc cld cli clv cmp cop cpx cpy dea dec dex dey eor
ina inc inx iny jml jmp jsl jsr lda ldx ldy lsr mvn mvp nop ora pea pei per pha phb phd phk php phx phy pla plb pld plp plx ply rep rol
ror rti rtl rts sbc sec sed sei sep sta stp stx sty stz tad tas tax tay tcd tcs tda tdc trb tsa tsb tsc tsx txa txs txy tya tyx wai wdm
xba xce swa""".split())
CALLS = {"jsr": "near", "jsl": "far", "jml": "far", "jmp": "near"}
DECLARE = re.compile(r"\.(global|globalzp|import|importzp|export|exportzp)\b\s*(.*)$", re.I)
IDENT = re.compile(r"(?<![\w.@$%])[A-Za-z_]\w*")
STRING = re.compile(r'"[^"]*"')


class Name:
	"""What one part does with one name."""
	def __init__(self):
		self.declared = {}	# directive -> set of sizes ("" or "far", "zeropage", ...)
		self.where = None	# first place of a definition
		self.kind = None	# "label", "number"
		self.shared = False	# defined in an include file
		self.used = []		# (where, how, in an include file, instruction). how: near, far, address, long, direct, read
		self.first = None	# first place of a declaration
		self.ends = None	# a routine: "rts" or "rtl", the first return behind its label. None = it jumps away before
		self.files = {}	# source file -> place, for each file (not an include file) that has a label with this name

	@property
	def exported(self):
		return self.kind and any(d in self.declared for d in ("global", "globalzp", "export", "exportzp"))

	@property
	def sizes(self):
		return set().union(*self.declared.values()) if self.declared else set()


def cut_comment(line):
	quote = None
	for i, c in enumerate(line):
		if quote:
			if c == quote:
				quote = None
		elif c == '"' or c == "'" and i + 2 < len(line) and line[i + 2] == "'":
			quote = c
		elif c == ";":
			return line[:i]
	return line


def split_list(text):
	"""At the commas that are not inside of brackets or strings."""
	out, depth, quote, now = [], 0, False, ""
	for c in text:
		if c == '"':
			quote = not quote
		if not quote:
			if c in "({[":
				depth += 1
			elif c in ")}]":
				depth -= 1
			elif c == "," and depth == 0:
				out.append(now.strip())
				now = ""
				continue
		now += c
	if now.strip() or out:
		out.append(now.strip())
	return out


def join_names(text):
	""".ident(.concat("e_", "x")) and .ident(.sprintf("KIND_%d", 4)) -> the name; None when a part of it is not known."""
	while True:
		before = text
		text = re.sub(r'\.string\s*\(\s*"?([\w]+)"?\s*\)', r'"\1"', text)
		text = re.sub(r'\.concat\s*\(((?:\s*"[^"]*"\s*,?)+)\)', lambda m: '"' + "".join(s.strip()[1:-1] for s in split_list(m.group(1))) + '"', text)
		text = re.sub(r'\.sprintf\s*\(\s*"([^"]*)"((?:\s*,\s*(?:"[^"]*"|\d+))*)\s*\)', format_one, text)
		text = re.sub(r'\.ident\s*\(\s*"(\w+)"\s*\)', r" \1 ", text)
		if text == before:
			return text


def format_one(m):
	values = [v[1:-1] if v.startswith('"') else int(v) for v in split_list(m.group(2).lstrip(" ,"))]
	try:
		return '"' + m.group(1) % tuple(values) + '"'
	except (TypeError, ValueError):
		return m.group(0)


def small_number(text, known, depth=0):
	"""The value of a simple calculation with the numbers in `known` (name -> text), or None."""
	if depth > 8:
		return None
	def one(m):
		v = small_number(known[m.group(0)], known, depth + 1) if m.group(0) in known else None
		return "?" if v is None else str(v)
	text = re.sub(r"[A-Za-z_]\w*", one, re.sub(r"\$([0-9A-Fa-f]+)", lambda m: str(int(m.group(1), 16)), text)).replace("/", "//")
	if not re.fullmatch(r"[\d\s+*/()-]+", text):
		return None
	try:
		return eval(text)
	except (SyntaxError, ZeroDivisionError):
		return None


def fill_numbers(line, known):
	"""Calculations that .sprintf gets -> their values."""
	if ".sprintf" not in line:
		return line
	def one(m):
		out = []
		for v in split_list(m.group(2).lstrip(" ,")):
			n = None if v.startswith(('"', ".")) else small_number(v, known)
			out.append(v if n is None else str(n))
		return '.sprintf("%s", %s)' % (m.group(1), ", ".join(out))
	return re.sub(r'\.sprintf\s*\(\s*"([^"]*)"\s*,((?:[^()"]|"[^"]*"|\([^()]*\))*)\)', one, line)


def unroll(lines):
	""".repeat with a small number written out: (number of the line, text)."""
	out, i = [], 0
	while i < len(lines):
		number, text = lines[i]
		m = re.match(r"\s*\.repeat\s+(\d+)\s*(?:,\s*(\w+))?\s*$", text, re.I)
		if not m or int(m.group(1)) > 16:
			out.append(lines[i])
			i += 1
			continue
		depth, end = 1, i + 1
		while end < len(lines):
			if re.match(r"\s*\.repeat\b", lines[end][1], re.I):
				depth += 1
			elif re.match(r"\s*\.endrep(eat)?\b", lines[end][1], re.I):
				depth -= 1
				if depth == 0:
					break
			end += 1
		for n in range(int(m.group(1))):
			body = lines[i + 1:end]
			if m.group(2):
				body = [(k, re.sub(r"(?<![\w.@])%s(?!\w)" % m.group(2), str(n), t)) for k, t in body]
			out += unroll(body)
		i = end + 1
	return out


class Part:
	def __init__(self, name, files, search, variants=None):
		self.variants = variants or {}	# source file -> list of (ending, options)
		self.name, self.names, self.segments, self.macros_in, self.includes = name, {}, {}, {}, set()	# segments: name -> {size: first place}
		self.files, self.search, self.lines, self.numbers = files, search, 0, {}
		self.texts = {f: f.read_text(errors="replace") for f in files}
		self.macro_cache, self.number_cache = {}, {}
		self.includers = {}
		self.defines = {}	# .define name -> its string
		for f in files:			# a file that is included sees the macros of the file around it
			for m in re.finditer(r'^\s*\.include\s+"([^"]+)"', self.texts[f], re.M):
				p = self.find(m.group(1), f.parent)
				if p in self.texts and p != f:
					self.includers.setdefault(p, f)
		for f in sorted(files, key=lambda f: f.suffix != ".inc"):
			self.read(f)

	def name_of(self, n):
		return self.names.setdefault(n, Name())

	def find(self, name, beside):
		for folder in [beside] + self.search:
			p = Path(folder) / name
			if p.exists():
				return p
		return None

	def macros_of(self, path, seen=None):
		"""All macros that a file sees: its own and those of what it includes."""
		seen = seen if seen is not None else set()
		if path in seen:
			return {}
		seen.add(path)
		if path in self.macro_cache:
			return self.macro_cache[path]
		text = self.texts.get(path) or path.read_text(errors="replace")
		out, name = {}, None
		for raw in text.splitlines():
			line = cut_comment(raw).strip()
			if name:
				if re.match(r"\.endmac(ro)?\b", line, re.I):
					out[name] = (params, body)
					name = None
				else:
					body.append(line)
				continue
			m = re.match(r"\.mac(?:ro)?\s+(\w+)\s*(.*)$", line, re.I)
			if m:
				name, params, body = m.group(1), split_list(m.group(2)), []
				continue
			m = re.match(r"\.define\s+(\w+)\s*\(([^)]*)\)\s*(.*)$", line, re.I)
			if m:
				out[m.group(1)] = (split_list(m.group(2)), [m.group(3)])
				continue
			m = re.match(r'\.include\s+"([^"]+)"', line)
			if m:
				p = self.find(m.group(1), path.parent)
				if p:
					for k, v in self.macros_of(p, seen).items():
						out.setdefault(k, v)
		self.macro_cache[path] = out
		return out

	def numbers_of(self, path, seen=None):
		"""name -> text of every number that a file sees."""
		seen = seen if seen is not None else set()
		if path in seen:
			return {}
		seen.add(path)
		if path not in self.number_cache:
			out = {}
			for raw in (self.texts.get(path) or path.read_text(errors="replace")).splitlines():
				line = cut_comment(raw)
				m = re.match(r"([A-Za-z_]\w*)\s*=\s*(.+)$", line)
				if m:
					out.setdefault(m.group(1), m.group(2))
				m = re.match(r'\s*\.include\s+"([^"]+)"', line)
				p = m and self.find(m.group(1), path.parent)
				if p:
					for k, v in self.numbers_of(p, seen).items():
						out.setdefault(k, v)
			self.number_cache[path] = out
		return self.number_cache[path]

	def read(self, path):
		around = self.includers.get(path)
		numbers = dict(self.numbers_of(around) if around else {}, **self.numbers_of(path))
		for ending, options in self.variants.get(path.name) or (around and self.variants.get(around.name)) or [("", ())]:
			self.read_once(path, dict(numbers, **dict(o[2:].split("=") for o in options if o.startswith("-D"))))

	def read_once(self, path, known):
		self.known, self.members = known, 0
		macros = dict(self.macros_of(self.includers[path]), **self.macros_of(path)) if path in self.includers else self.macros_of(path)
		shared = path.suffix == ".inc"
		inside, self.open_labels = False, []
		short = path.name if path.parent.name in ("src", "part") else path.parent.name + "/" + path.name
		lines = [(n, cut_comment(raw).rstrip()) for n, raw in enumerate(self.texts[path].splitlines(), 1)]
		for number, line in unroll(lines):
			if not line.strip():
				continue
			self.lines += 1
			where = "%s:%d" % (short, number)
			m = re.match(r"\s*\.mac(?:ro)?\s+(\w+)", line, re.I)
			if m:
				inside = True
				if shared:
					self.macros_in[m.group(1)] = where
			elif re.match(r"\s*\.endmac(ro)?\b", line, re.I):
				inside = False
			elif not inside:
				self.line(line, where, shared, macros, 0)

	def line(self, line, where, shared, macros, depth):
		line = join_names(fill_numbers(line, self.known)).strip()
		if re.match(r"\.(enum|struct|union|scope)\b", line, re.I):
			self.members += 1
			m = re.match(r"\.\w+\s+(\w+)", line)
			if m:
				self.define(m.group(1), "number", where, shared)
			return
		if re.match(r"\.end(enum|struct|union|scope)\b", line, re.I):
			self.members -= 1
			return
		m = re.match(r"([A-Za-z_]\w*)\b(?!\s*:)", line) if self.members else None
		if m and m.group(1) not in macros and m.group(1).lower() not in MNEMONICS:
			self.define(m.group(1), "number", where, shared)
			return
		# Definitions
		m = re.match(r"([A-Za-z_]\w*)\s*(:=|=|\.set\b|:(?!:))\s*(.*)$", line)
		if m and not (m.group(2) == ":" and m.group(1).lower() in ("f", "a", "z")):
			self.define(m.group(1), "label" if m.group(2) == ":" else "number", where, shared)
			line = m.group(3)
			if m.group(2) == ":" and not shared:
				self.open_labels.append(m.group(1))
			if m.group(2) != ":":
				self.uses(line, where, "number", shared)
				return
			if not line:
				return
		m = re.match(r"@\w+\s*:\s*(.*)$", line) or re.match(r":\s*(.*)$", line)
		if m:
			line = m.group(1)
			if not line:
				return
		m = DECLARE.match(line)
		if m:
			self.declare(m.group(1).lower(), m.group(2), where, shared)
			return
		if line.startswith("."):
			word = re.match(r"\.\w+", line).group(0).lower()
			if word in (".include", ".incbin"):
				m = re.search(r'"([^"]+)"', line)
				if m and word == ".include":
					self.includes.add(m.group(1))
				return
			if word == ".segment":
				m = re.search(r'\.segment\s+"?(\w+)"?\s*(?::\s*(\w+))?', line, re.I)
				if m:
					self.segments.setdefault(self.defines.get(m.group(1), m.group(1)), {}).setdefault((m.group(2) or "").lower(), where)
				return
			if word == ".define":
				m = re.match(r'\.define\s+(\w+)\s*(?:"([^"]*)")?', line, re.I)
				if m:
					self.defines[m.group(1)] = m.group(2)
				return
			if word in (".macro", ".mac", ".undefine", ".local", ".out", ".ifdef", ".ifndef", ".ifref", ".ifnref", ".feature", ".error", ".warning"):
				return
			if word in (".repeat", ".if", ".elseif"):
				return
			if word == ".assert":
				self.uses(re.sub(r",\s*(ld)?(error|warning)\b.*$", "", line[7:], flags=re.I), where, "number", shared)
				return
			self.uses(line, where, "address", shared)
			return
		m = re.match(r"([A-Za-z_]\w*)\b\s*(.*)$", line)
		if not m:
			return
		word, rest = m.groups()
		if word in macros and depth < 6:
			params, body = macros[word]
			arguments = split_list(rest)
			local = {}
			for text in body:
				l = re.match(r"\.local\s+(.*)$", text, re.I)
				if l:
					for n in split_list(l.group(1)):
						local[n] = "@" + n.lstrip("@")
			table = dict(local)
			for i, p in enumerate(params):
				table[p] = arguments[i].strip() if i < len(arguments) else ""
				if table[p].startswith("{") and table[p].endswith("}"):
					table[p] = table[p][1:-1]
			filled = []
			for text in body:
				if re.match(r"\.local\b", text, re.I):
					continue
				# Not inside of strings; a parameter alone in .string() is one
				pieces = re.split(r'("[^"]*")', text)
				for i in range(0, len(pieces), 2):
					pieces[i] = re.sub(r"(?<![\w$%])[A-Za-z_@]\w*", lambda m: table.get(m.group(0), m.group(0)), pieces[i])
				filled.append((0, "".join(pieces)))
			for _, text in unroll(filled):
				self.line(text, where, shared, macros, depth + 1)
			return
		low = word.lower()
		if low in MNEMONICS:
			if low in ("rts", "rtl", "rti", "jmp", "jml", "bra", "brl"):
				for n in self.open_labels:
					if low in ("rts", "rtl"):
						self.name_of(n).ends = low
				self.open_labels = []
			self.operand(low, rest, where, shared)
			return
		if word not in macros:		# a macro that is not known, or a .define
			self.uses(rest, where, "read", shared)

	def operand(self, op, rest, where, shared):
		how = "read"
		if op in CALLS and not rest.startswith(("(", "[")):
			how = CALLS[op]
			if op in ("jmp", "jml"):
				how = "jump " + how
		elif rest.startswith("#"):
			how = "address"
		elif rest.startswith("f:"):
			how = "long"
		elif rest.startswith("<"):
			how = "direct"
		elif op in ("pea", "per") or rest.startswith(("(", "[")):
			how = "address"
		self.uses(rest, where, how, shared, op)

	def uses(self, text, where, how, shared, op=""):
		text = STRING.sub("", text)
		for i, m in enumerate(IDENT.finditer(text)):
			n = m.group(0)
			if len(n) == 1 and n.lower() in "xysafz":
				continue
			self.name_of(n).used.append((where, how, shared, op))

	def define(self, n, kind, where, shared):
		x = self.name_of(n)
		if x.kind is None or (kind == "label" and x.kind == "number") or (shared and not x.shared):
			x.kind, x.where = kind, where
		x.shared |= shared
		if kind == "label" and not shared:
			x.files.setdefault(where.rsplit(":", 1)[0], where)

	def declare(self, directive, text, where, shared):
		for item in split_list(text):
			m = re.match(r"(\w+)\s*(?::\s*(\w+))?\s*(:?=.*)?$", item.strip())
			if not m:
				continue
			x = self.name_of(m.group(1))
			size = {"far": "far", "zp": "zeropage", "zeropage": "zeropage", "direct": "zeropage"}.get((m.group(2) or "").lower(), "")
			if directive.endswith("zp"):
				size = "zeropage"
			x.declared.setdefault(directive, set()).add(size)
			x.first = x.first or where
			if m.group(3):
				self.define(m.group(1), "label", where, shared)
