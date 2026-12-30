; Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
;
; TYPES 259
; NAME curly_carried
; BANK 3
; Curly, asleep, tied to Quote's back with the Tow Rope (type 259). After Ironhead she floats away. The original's 0x4585F0.
; States: 0 the first step, 1 on his back, 10 and 11 she floats away, 20 she is gone in smoke.
; In the pictures of his with an odd number she lies one pixel higher. The original takes its picture from one row further down for that and leaves the
; place alone; here the place is a pixel higher, and nobody else reads it. She is drawn as he is.
.include "shared_follow.inc"
CARRIED_BESIDE	= POS($600)
CARRIED_ABOVE	= POS($800)
CARRIED_STEP	= POS($200)
CARRIED_ASLEEP	= 17			; her picture
FLOATS_ACROSS	= SPEED($40)
FLOATS_UP	= SPEED($20)
FLOATS_TOP	= POS($8000) / 256	; there she turns round

	ROUTINE curly_carried
	lda e_state
	dec a
	jne @other
; State 1: her place is his, 3 pixels behind him and 4 above
@carried:
	lda p_dir
	cmp e_dir
	beq :+
	sta e_dir
	PICTURE_CHANGED
:	lsr a				; C: he looks to the left
	bcs @left
	lda p_x
	sta e_hung_x
	sec
	sbc #CARRIED_BESIDE
	sta e_x
	lda p_x + 2
	sbc #0
	bra @across
@left:	lda p_x
	sta e_hung_x
	clc
	adc #CARRIED_BESIDE
	sta e_x
	lda p_x + 2
	adc #0
@across:
	sta e_x + 2
	lda p_frame
	lsr a
	lda #.loword(-CARRIED_ABOVE)
	bcc :+
	lda #.loword(-CARRIED_ABOVE - CARRIED_STEP)
	clc
:	adc p_y
	sta e_y
	lda p_y + 2
	adc #$FFFF
	sta e_y + 2
	lda p_y
	sta e_hung_y
	NEXT_OBJECT

@other:	bpl @floats
	inc e_state
	BITS_OFF BIT_TALK_EVENT
	lda #CARRIED_ASLEEP
	sta e_frame
	PICTURE_CHANGED
	HANGS_ON_QUOTE
	jmp @carried
@floats:				; A = state - 1
	cmp #11 - 1
	beq @on
	cmp #10 - 1
	beq :+
	jmp @ends
:	inc e_state
	lda #FLOATS_ACROSS
	sta e_xspeed
	lda #.loword(-FLOATS_UP)
	sta e_yspeed
	lda #DIR_LEFT
	sta e_dir
	lda #CARRIED_ASLEEP
	sta e_frame
	PICTURE_CHANGED
	lda e_y				; it floats from the original's place: down again by the pixel, if it lay that much higher on his back
	clc
	adc #CARRIED_ABOVE + CARRIED_STEP
	cmp e_hung_y
	bne @in_place
	lda e_y
	clc
	adc #CARRIED_STEP
	sta e_y
	bcc @in_place
	inc e_y + 2
@in_place:
	OFF_QUOTE
	HOLD HOLD_ACROSS | HOLD_DOWN
	NEXT_OBJECT
@on:	lda e_y + 1
	cmp #FLOATS_TOP
	bpl :+
	lda #FLOATS_UP
	sta e_yspeed
:	MOVE_X
	MOVE_Y
	NEXT_OBJECT
@ends:	cmp #20 - 1			; no script says that
	bne @end
	NEW_HERE
	lda #16
	ldx #64
	CALL_NEAR smoke_up
	OBJECT_VANISHES
@end:	NEXT_OBJECT
