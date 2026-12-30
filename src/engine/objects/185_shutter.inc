; Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
;
; TYPES 185
; NAME shutter
; BANK 2
; Small shutter before the Core (type 185, room 47): scripts let it move (state 10), stop it (1) and lift it at once (20). The original's 0x44CA60.
; States: 0 puts it in its place, 1 rests, 10 begins to move, 11 moves in its direction, 20 is 24 pixels higher at once, and it rests again.
.include "shared_shutter.inc"
OWN_FIELDS
OWN "shutter_held", 2

	ROUTINE shutter
	lda e_state
	dec a
	bne @other
	SHUTTER_RESTS
@end:	NEXT_OBJECT
@first:	SHUTTER_TO e_y, 8		; the map holds it half a tile too high
	inc e_state
	NEXT_OBJECT
@other:	bmi @first
	cmp #11 - 1
	beq @moves
	cmp #20 - 1
	bne :+
	jmp @jumps
:	cmp #10 - 1
	beq @begins
@end_2:	NEXT_OBJECT
@begins:
	SHUTTER_BEGINS
@moves:	unless_tick @end_2
	SHUTTER_MOVES
	NEXT_OBJECT
@jumps:	lda e_y
	sec
	sbc #POS(24 * PIXEL)
	sta e_y
	bcs :+
	dec e_y + 2
:	lda #1
	sta e_state
	NEXT_OBJECT
