; Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
;
; TYPES 7
; NAME basil
; BANK 1
; Basil (type 7): it races to and fro below Quote, and shots do it no harm. States: 1 to the left, until it is 192 pixels behind him; 2 to the right.
; There is one in the game, in the Egg Corridor. It moves across alone; its picture changes every second step. The original's 0x427C60.
BASIL_GAINS	= ACCEL($40)
BASIL_MOST	= SPEED($5FF)
BASIL_TURNS	= POS($18000)

	ROUTINE basil
	lda e_state
	beq @begins
	dec a
	bne @right

	lda e_xspeed			; to the left
	sec
	sbc #BASIL_GAINS
	sta e_xspeed
	lda e_x + 1			; is he more than that on its right?
	sec
	sbc p_x + 1
	bmi @left_turns
@left_wall:
	bit e_touch
	bvs :+
	jmp @runs
:	stz e_xspeed
	lda #2
	sta e_state
	jmp @runs
@left_turns:
	cmp #.loword(-(BASIL_TURNS / 256))
	bcc @far_enough
	bne @left_wall
	sep #$20			; just that distance in half pixels: the lowest bytes say
	.a8
	lda e_x
	cmp p_x
	rep #$20
	.a16
	bcs @left_wall
@far_enough:
	lda #2
	sta e_state
	bra @left_wall

@right:	jmp @to_right
@begins:
	jmp @first
@first:	lda p_x				; it begins below him
	sta e_x
	lda p_x + 2
	sta e_x + 2
	HOLD HOLD_ACROSS
	lda e_dir
	cmp #DIR_LEFT
	beq :+
	lda #2
:	sta e_state
	bra @runs

; State 2: the same as state 1 the other way round
@to_right:
	lda e_xspeed
	clc
	adc #BASIL_GAINS
	sta e_xspeed
	lda e_x + 1			; is he more than that on its left?
	sec
	sbc p_x + 1
	bpl @right_turns
@right_wall:
	lda e_touch
	lsr a				; TOUCH_RIGHT
	bcc @runs
	stz e_xspeed
	lda #1
	sta e_state
	bra @runs
@right_turns:
	cmp #BASIL_TURNS / 256
	bcc @right_wall
	bne @back
	sep #$20
	.a8
	lda p_x
	cmp e_x
	rep #$20
	.a16
	bcs @right_wall
@back:	lda #1
	sta e_state
	bra @right_wall

@runs:	lda e_xspeed			; it looks where it runs
	bmi @left
	ldx e_dir
	beq :+
	stz e_dir
	PICTURE_CHANGED
:	cmp #BASIL_MOST + 1
	bcc :+
	lda #BASIL_MOST
	sta e_xspeed
:	clc
	adc e_x
	sta e_x
	bcc @moved
	inc e_x + 2
	bra @moved
@left:	ldx e_dir
	bne :+
	inc e_dir			; DIR_LEFT
	PICTURE_CHANGED
:	cmp #.loword(-BASIL_MOST)
	bcs :+
	lda #.loword(-BASIL_MOST)
	sta e_xspeed
:	clc
	adc e_x
	sta e_x
	bcs @moved
	dec e_x + 2
@moved:	unless_tick @end
	lda e_animtimer			; three pictures, two steps each
	bne @picture
	inc a
	sta e_animtimer
@end:	NEXT_OBJECT
@picture:
	stz e_animtimer
	lda e_frame
	inc a
	cmp #3
	bcc :+
	lda #0
:	sta e_frame
	PICTURE_IS_A
	NEXT_OBJECT
