#!/usr/bin/env python3
# Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
"""The colours of the sky behind the title, as the colour effects want them. Usage: sky.py <output folder>. COLOUR = the folder tools/colour.

The effects load the colours that a switch can change; the others are part of the stage's palette, which a room brings along. The title has no room.
"""
import os
import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[3]
sys.path.insert(0, os.environ.get('COLOUR', str(ROOT / 'tools/colour')))
import art as A				# noqa: E402
import picture as Q			# noqa: E402
import profiles as P			# noqa: E402

STAGE = int(re.search(r'^SKY_STAGE\s*= (\d+)', (ROOT / 'src/ui/sky.s').read_text(), re.M)[1])
ROWS = range(A.PAL_PICTURE, 8)		# palettes 0 and 1 are the text's, 2 the level's

room = A.room(STAGE)
rows = {n: room.palettes[n] for n in ROWS} | Q.of(room, P.of_stage(STAGE)).fixed
data = b''.join(int(v).to_bytes(2, 'little') for n in ROWS for v in rows[n])
OUT = Path(sys.argv[1])
(OUT / 'sky_colours.bin').write_bytes(data)
(OUT / 'sky_colours.s').write_text('; Written by convert/sky.py. Do not edit.\n.p816\n.segment "CODE7"\n.export sky_colours : far\nsky_colours: .incbin "sky_colours.bin"\n')
(OUT / 'sky_gen.inc').write_text(f'; Written by convert/sky.py. Do not edit.\nSKY_FIRST_COLOUR = {ROWS[0] * 16}\nSKY_COLOURS = {len(data) // 2}\n.global sky_colours : far\n')
