; Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
;
; DOCTOR_TRAIL: what the Doctor's shots (264, 266) leave behind in each place: a trail (265) here, at their middle.
; Changes: A, X, Y, t_*, new_*.
.if .not .definedmacro(DOCTOR_TRAIL)
.macro DOCTOR_TRAIL
	.local @made
	NEW_HERE
	NEW_PLAIN
	MAKE TYPE_DOCTOR_SHOT_TRAIL
	.ifndef POOLS			; in the game it is a small thing of the pool, which knows its first picture itself
	bcs @made
	lda #1				; picture 0 of its sprite is the shot
	sta f:RECORDS + r_frame,x
@made:
	.endif
.endmacro
.endif
