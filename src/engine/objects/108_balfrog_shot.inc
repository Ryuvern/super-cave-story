; Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
;
; TYPES 108
; NAME balfrog_shot
; BANK 3
; What Balfrog spits (type 108): three pictures of two steps, 300 steps at most. The original's 0x43C4B0.
.include "shared_plain_shot.inc"
	ROUTINE balfrog_shot
	PLAIN_SHOT 1, 3, 300
