; Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
;
; TYPES 347
; NAME hoppy
; BANK 2
; BETWEEN x=hoppy_rest_x y=hoppy_rest_y
; Hoppy (type 347), seventeen of them on the Outer Wall (room 53): it sits on the right side of a wall, and when Quote is at its height it hops away from
; the wall and back. The original's 0x46C710.
; States: 0 new, 1 sits, 10 crouches, 12 in the air, 13 is back. e_timer = steps in 10 and 13.
; Its speeds are the original's own, and it is shown between two of its steps (shared_between.inc).
.include "shared_between.inc"
HOPPY_SEES	= POS(128 * PIXEL)
HOPPY_LEAVES	= POS($700)
HOPPY_PULL	= POS($2A)
HOPPY_FASTEST	= POS($5FF)
HOPPY_FOLLOWS	= POS($AA)

	OWN_FIELDS
	OWN "hoppy_pressed", 2		; it slides along a level floor or ceiling: HOLD_DOWN is off
	OWN "hoppy_height", 2		; where the walls left it in the last step
OWN "hoppy_rest_x", 2
OWN "hoppy_rest_y", 2

	ROUTINE hoppy
	FLIES_BEGINS e_hoppy_rest_x, e_hoppy_rest_y
	lda e_state
	dec a
	bne @other
@rests:	lda e_frame
	bne @sits
@looks:	WITHIN e_y, p_y, HOPPY_SEES, @end
	lda #10
	sta e_state
	stz e_timer
	lda #1
	sta e_frame
	PICTURE_CHANGED
@end:	jmp hoppy_finish
@sits:	stz e_frame
	PICTURE_CHANGED
	bra @looks
@first:	inc e_state
	bra @rests
@other:	bmi @first
	cmp #10 - 1
	beq @crouches
	cmp #12 - 1
	bne :+
	jmp @flies
:	jmp @lands

; State 10
@crouches:
	lda e_timer
	inc a
	sta e_timer
	cmp #TIME(4)
	beq @low
	cmp #TIME(12) + 1
	bcc @end
	lda #12				; it moves from the next step on
	sta e_state
	lda #HOPPY_LEAVES
	sta e_xspeed
	lda #3
	sta e_frame
	PICTURE_CHANGED
	stz e_hoppy_pressed
	stz e_hoppy_height
	HOLD HOLD_ACROSS | HOLD_DOWN
	SOUND SOUND_HOP
	jmp hoppy_finish
@low:	lda #2
	sta e_frame
	PICTURE_CHANGED
	jmp hoppy_finish

; It flies, and a floor or a ceiling has put it back to its height
@pressed:
	lda e_hoppy_pressed
	bne @hops
	inc e_hoppy_pressed
	HOLD HOLD_ACROSS
	bra @hops
; It is at the wall again
@back:	inc e_state
	stz e_timer
	stz e_xspeed
	stz e_yspeed
	HOLD 0
	lda #2
@shows:	sta e_frame
	PICTURE_CHANGED
	jmp hoppy_finish

; State 12
@flies:	bit e_touch
	bvs @back			; TOUCH_LEFT
	lda e_y				; it goes up or down in each step; still at the same height: a floor or a ceiling has put it back. Along a slope it is not
	cmp e_hoppy_height
	beq @pressed
	sta e_hoppy_height
	lda e_hoppy_pressed		; that has ended
	beq @hops
	stz e_hoppy_pressed
	HOLD HOLD_ACROSS | HOLD_DOWN
@hops:	lda e_xspeed
	sec
	sbc #HOPPY_PULL
	cmp #.loword(-HOPPY_FASTEST)
	bpl :+
	lda #.loword(-HOPPY_FASTEST)
:	sta e_xspeed
	MOVE_BY_A e_x
	lda e_y				; and to his height
	cmp p_y
	lda e_y + 2
	sbc p_y + 2
	bmi @down
	lda e_y
	cmp p_y
	beq @just
@up:	lda #.loword(-HOPPY_FOLLOWS)
	bra @follows
@just:	lda e_y + 2
	cmp p_y + 2
	bne @up
@down:	lda #HOPPY_FOLLOWS
@follows:
	sta e_yspeed
	MOVE_BY_A e_y
	jmp hoppy_finish

; State 13: two pictures more, then it sits. A state that is none of its own does nothing
@lands:
	lda e_state
	cmp #13
	bne @end_2
	lda e_timer
	inc a
	sta e_timer
	cmp #TIME(2)
	beq @up_1
	cmp #TIME(6)
	beq @second
	cmp #TIME(16) + 1
	bcc @end_2
	lda #1
	sta e_state
@end_2:	jmp hoppy_finish
@up_1:	lda #1
	jmp @shows
@second:
	lda #0
	jmp @shows
hoppy_finish:	FLIES_ENDS e_hoppy_rest_x, e_hoppy_rest_y, FREE
