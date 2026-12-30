; Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
;
; TYPES 105
; NAME hey
; BANK 1
; BETWEEN y=hey_rest_y
; Its speed is the original's own, and it is shown between two of its steps (shared_between.inc).
; The word "Hey" over a sleeper's head (type 105): it rises four pixels and is gone after 30 steps. e_timer = its steps. The original's 0x43BD00.
; Made by 106.
.include "shared_long.inc"
.include "shared_between.inc"
OWN_FIELDS
OWN "hey_rest_y", 2
HEY_STAYS	= TIME(30)
HEY_RISES	= TIME(5)
HEY_SPEED	= POS($200)

	ROUTINE hey
	BETWEEN_BEGINS , e_hey_rest_y
	lda e_timer
	cmp #HEY_STAYS
	jcs @gone
	inc a
	sta e_timer
	cmp #HEY_RISES
	bcc @rises
	.if STEPS <> 50
	stz e_hey_rest_y
	cmp #HEY_RISES + 1		; its last part has been seen in the step before
	.else
	cmp #HEY_RISES
	.endif
	bne @end
	HOLD 0
@end:	NEXT_OBJECT
@rises:	cmp #2
	bcs :+
	HOLD HOLD_DOWN
:	lda e_y
	sec
	sbc #HEY_SPEED
	sta e_y
	bcs :+
	dec e_y + 2
:	BETWEEN_PART
	.if STEPS <> 50
	lda #.loword(-HEY_SPEED)
	SHOWN_WAY e_y, e_hey_rest_y
	.endif
	NEXT_OBJECT
@gone:	OBJECT_ENDS
