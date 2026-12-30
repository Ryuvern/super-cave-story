; Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
;
; TYPES 202
; NAME dragon_shot
; BANK 1
; The shot of the zombie dragon (200) and of the Sisters (src/bosses): three pictures of two steps, 300 steps at most. The original's 0x44ECE0. What
; it does is in shared_plain_shot.inc.
.include "shared_plain_shot.inc"
	ROUTINE dragon_shot
	PLAIN_SHOT 1, 3, 300
