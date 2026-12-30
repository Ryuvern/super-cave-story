; Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
;
; TYPES 248
; NAME misery_shot
; BANK 5
; Misery's black shot (type 248, made by 247): three pictures of two steps, 300 steps at most. The original's 0x456F50. What it does is in
; shared_plain_shot.inc.
.if .not .definedmacro(PLAIN_SHOT)
.include "shared_plain_shot.inc"
.endif
	ROUTINE misery_shot
	PLAIN_SHOT 1, 3, 300
