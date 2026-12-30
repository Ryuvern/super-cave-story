; Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
;
; TYPES 182
; NAME cai_mgun
; BANK 3
; SPRITES 495
; Curly's Polar Star at Quote's side (type 182), when he has her machine gun: five shots for each enemy that was hit. The original's 0x44C220.
; e_parent = Curly (180). What it does is in shared_curly_gun.inc. NXEngine has the names of 181 and 182 the wrong way round.
; States: 0 it is held, 10 it shoots for 60 steps, a shot in every twelfth. It is made and moves with her in the Labyrinth and in the Core.
OWN_FIELDS
OWN "gun_held", 2			; as the drawing holds her (HOLDS_AS_OWNER)
GUN_SHOT	= 6			; Polar Star, level 3
GUN_EVERY	= 12
.if HALF = 0
	.export gun_times_182 : far
.else
	.import gun_times_182 : far
.endif
GUN_TIMES	= gun_times_182
.include "shared_curly.inc"		; CURLY_ORDER
.include "shared_follow.inc"

	ROUTINE cai_mgun
	.include "shared_curly_gun.inc"

.if HALF = 0
gun_times_182:
	GUN_TABLE
.endif
