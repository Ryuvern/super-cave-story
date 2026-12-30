; Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
;
; TYPES 27 34 39 52 78 116 119 137 143 195 201 216 227 258 328
; NAME still
; BANK 0
; A still picture for each direction, and nothing to do: big spike (27; the contact and its damage are the engine's), bed (34), save sign (39), blue
; robot, sitting (52), pot (78), red petals (116), table and chairs (119), frame of the large door (137), Jenka, collapsed (143), grating (195), dead
; dragon zombie (201), Pixel cat (216), bucket (227), sleeping Mimiga (258), transmogrifier (328).
; The original's 0x42BA90, 0x42CC20, 0x42D960, 0x430780, 0x4367E0, 0x43E190, 0x43F230, 0x442540, 0x444190, 0x44DF10, 0x44EC40, 0x4517F0, 0x452D10,
; 0x4585A0 and 0x468990, in the order of the types: each of them only chooses a picture by the direction.

	ROUTINE still
	NEXT_OBJECT
