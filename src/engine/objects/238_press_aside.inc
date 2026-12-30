; Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
;
; TYPES 238
; NAME press_aside
; BANK 5
; Press in a wall of the Plantation (type 238, 36 in room 56): it shoots out sideways when Quote passes in front of it, and goes back slowly. The
; original's 0x454A00. Those that look up are only walls.
; States: 0 its first step, 1 waits, 10 shoots out, 20 stays out, 30 goes back. e_xmark = its x at home; e_timer = steps in this state. Its hit box
; reaches 8 pixels further back while he is on the side to which it looks. Sound: 12.
.if .not .definedmacro(jeq)
.macpack longbranch
.endif
PRESS_ASIDE_OUT	= SPEED($C00)
PRESS_ASIDE_BACK = SPEED($800)
PRESS_ASIDE_WAY	= POS($6000)		; 8 steps out, 12 back
PRESS_ASIDE_OUT_FOR = TIME(8)
PRESS_ASIDE_STAYS = TIME(50)
PRESS_ASIDE_BACK_FOR = TIME(12)
PRESS_ASIDE_SEES = POS($18000)
PRESS_ASIDE_UP	= POS($800)
PRESS_ASIDE_DOWN = POS($1000)

	ROUTINE press_aside
	lda e_state
	cmp #1
	jne	@other
@waits:	lda e_y + 1			; more than 32 pixels above or below him there is nothing to do
	sec
	sbc p_y + 1
	clc
	adc #32 * MID
	cmp #64 * MID
	bcs @far
	ldx e_dir
	beq @right
	dex
	bne @behind			; those that look up are only walls
	lda p_x				; it looks to the left
	cmp e_x
	lda p_x + 2
	sbc e_x + 2
	bmi @ahead
@behind:
	lda e_hit_back
	cmp #8 * PIXEL
	beq @far
	lda #8
	jsr @box
@far:	NEXT_OBJECT
@right:	lda e_x
	cmp p_x
	lda e_x + 2
	sbc p_x + 2
	bpl @behind
; He is on the side to which it looks
@ahead:	lda e_hit_back
	cmp #16 * PIXEL
	beq @sees
	lda #16
	jsr @box
@sees:	lda e_y + 1
	sec
	sbc p_y + 1
	WITHIN_2 e_y, p_y, PRESS_ASIDE_DOWN, PRESS_ASIDE_UP, @end
	WITHIN e_x, p_x, PRESS_ASIDE_SEES, @end
	lda #10
	sta e_state
	stz e_timer
	lda #2
	sta e_frame
	PICTURE_CHANGED
	HOLD HOLD_ACROSS
@end:	NEXT_OBJECT
@other:	jcc	@first
	cmp #20
	jeq	@stays
	jcs	@back
	cmp #10
	bne @side
; State 10: 8 steps ahead, deadly
	lda #127
	sta e_damage
	lda #PRESS_ASIDE_OUT
	jsr @moves
	unless_tick @side
	lda e_timer
	inc a
	sta e_timer
	cmp #PRESS_ASIDE_OUT_FOR
	bne @side
	stz e_timer
	lda #20
	sta e_state
	.if STEPS <> 50
	lda #PRESS_ASIDE_WAY		; just as far as the original
	jsr @from_home
	.endif
	HOLD 0
	NEW_HERE
	lda #16
	ldy #8
	ldx #4
	jsr smoke_around
	SOUND SOUND_BREAK
@side:	ldx e_dir			; the box, with the place that it has now
	beq @asks_right
	dex
	bne @no
	lda p_x
	cmp e_x
	lda p_x + 2
	sbc e_x + 2
	bra @asked
@asks_right:
	lda e_x
	cmp p_x
	lda e_x + 2
	sbc p_x + 2
@asked:	bmi @in_front
@no:	lda e_hit_back
	cmp #8 * PIXEL
	beq @end_2
	lda #8
	bra @new
@in_front:
	lda e_hit_back
	cmp #16 * PIXEL
	beq @end_2
	lda #16
@new:	jsr @box			; and no more: one that has just come home sees him in the next step
@end_2:	NEXT_OBJECT
; @box: its hit box reaches A pixels behind it, and 8 to every other side. Changes A, X, Y, t_*
@box:	sta t_3
	lda #8
	sta t_1
	sta t_2
	sta t_4
	THIS_HANDLE
	jmp object_hit_box
; State 0
@first:	inc e_state
	lda e_x
	sta e_xmark
	lda e_x + 2
	sta e_xmark + 2
	jmp @waits
; State 20: 50 steps
@stays:	stz e_damage
	unless_tick @side
	lda e_timer
	inc a
	sta e_timer
	cmp #PRESS_ASIDE_STAYS + 1
	bcc @side
	stz e_timer
	lda #30
	sta e_state
	HOLD HOLD_ACROSS
	jmp @side
; State 30: 12 steps
@back:	cmp #30
	jne	@side
	stz e_damage
	lda e_frame
	dec a
	beq :+
	lda #1
	sta e_frame
	PICTURE_CHANGED
:	lda #.loword(-PRESS_ASIDE_BACK)
	jsr @moves
	unless_tick @side_2
	lda e_timer
	inc a
	sta e_timer
	cmp #PRESS_ASIDE_BACK_FOR
	bne @side_2
	stz e_timer
	stz e_frame
	PICTURE_CHANGED
	.if STEPS <> 50
	lda #0
	jsr @from_home
	.endif
	HOLD 0
	lda #1
	sta e_state
@side_2:
	jmp @side
; @moves: it goes on by the speed A ahead, or back when that is below 0. Changes A, X
@moves:	ldx e_dir
	dex
	bne :+
	eor #$FFFF
	inc a
:	MOVE_BY_A e_x
	rts
	.if STEPS <> 50
; @from_home: x = home, and A ahead of it. Changes A, X, Y
@from_home:
	ldx e_dir
	dex
	bne :+
	eor #$FFFF
	inc a
:	ldy #0
	cmp #$8000
	bcc :+
	dey
:	clc
	adc e_xmark
	sta e_x
	tya
	adc e_xmark + 2
	sta e_x + 2
	rts
	.endif
