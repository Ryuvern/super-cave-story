; Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
;
; TYPES 186
; NAME almond_lift
; BANK 2
; Lift before the Core (type 186, room 47): scripts let it move (state 10). The original's 0x44CBE0. Its fourth picture is its second one again.
; States: 0 and 1 it rests, 10 begins to move, 11 moves in its direction.
.include "shared_shutter.inc"
ALMOND_LIFT_PICTURE = TIME(10)
OWN_FIELDS
OWN "almond_lift_held", 2
OWN "almond_lift_picture", 2	; the original's number, 0 to 3; e_frame = what it shows

	ROUTINE almond_lift
	unless_tick @end
	lda e_state
	dec a
	bne @other
	SHUTTER_RESTS
; Its pictures 0, 1, 2, 1 in turn, in every state
@animates:
	lda e_animtimer
	inc a
	cmp #ALMOND_LIFT_PICTURE + 1
	bcc @same
	lda e_almond_lift_picture
	inc a
	cmp #4
	bcc :+
	lda #0
:	sta e_almond_lift_picture
	cmp #3
	bne :+
	lda #1
:	sta e_frame
	PICTURE_IS_A
	lda #0
@same:	sta e_animtimer
@end:	NEXT_OBJECT
@first:	inc e_state
	bra @animates
@other:	bmi @first
	cmp #10 - 1
	beq @begins
	cmp #11 - 1
	bne @animates
@moves:	SHUTTER_MOVES
	jmp @animates
@begins:
	SHUTTER_BEGINS
	lda #1
	sta e_almond_lift_picture
	sta e_frame
	PICTURE_CHANGED
	jmp @moves
