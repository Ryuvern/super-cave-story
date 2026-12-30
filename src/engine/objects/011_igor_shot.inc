; Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
;
; TYPES 11
; NAME igor_shot
; BANK 1
; What Igor (88, 268), Balrog (10, 36) and Misery (82) throw (type 11): three pictures of two steps, 150 steps at most. The original's 0x4289B0.
.include "shared_plain_shot.inc"
	ROUTINE igor_shot
	; a picture stays for 1 + 1 steps, 3 pictures, 150 steps
	PLAIN_SHOT 1, 3, 150
