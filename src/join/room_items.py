# Cave Story for the SNES, by Ryuvern, 2027. Licence: GPLv3, see LICENCES.md
"""The three items that Momorin shows stand beside her rocket in the rocket's palette (src/ui/convert/convert.py): do they leave its colours alone in this
room art? room_items.py ART GEN. When tools/art has shared the colours out anew, the interface's pictures have to be made anew, too."""
import re
import struct
import sys
from pathlib import Path

art, gen = map(Path, sys.argv[1:])
BYTES, ITEMS, PALETTE = 416, (27, 28, 29), 6
first = int(re.search(r"PICTURE_ITEMS\s*=\s*(\d+)", "".join(path.read_text() for path in gen.glob("*.inc")))[1])
rocket = struct.unpack_from("<16H", (art / "rooms/58_Momo/obj.pal").read_bytes(), 32 * PALETTE)
data = (gen / "pictures.bin").read_bytes()
for item in ITEMS:
	mine = struct.unpack_from("<16H", data, BYTES * (first + item + 1) - 32)
	if not any(rocket) or any(colour and mine[k] != colour for k, colour in enumerate(rocket)):
		sys.exit(f"{gen}/pictures.bin was made for other room art than {art}: PYTHONPATH=src/ui/convert COLOUR_ART={art} python3 src/ui/convert/convert.py {gen}")
