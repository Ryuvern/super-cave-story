; Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
;
; TYPES 6
; NAME beetle
; BANK 1
; The green beetle (type 6) of the Egg Corridor: it flies from wall to wall and rests on each for a moment. States: 1 to the left, 2 on the left wall,
; 3 to the right, 4 on the right wall. e_timer = steps on the wall. It never moves up or down. The original's 0x427820.
BEETLE_GAINS	= ACCEL($10)
BEETLE_MOST	= SPEED($400)
BEETLE_RESTS	= TIME(60)

; BEETLE_WINGS: pictures 1 and 2 in flight, two steps each; then on at `after`. Changes: A, X, e_animtimer, e_frame, the picture
.macro BEETLE_WINGS after
	stz e_animtimer
	lda e_frame
	inc a
	cmp #3
	bcc :+
	lda #1
:	sta e_frame
	PICTURE_IS_A
	bra after
.endmacro

; State 1 stands before the routine, so that both ways are near its first lines
beetle_left:
	lda e_xspeed
	clc
	adc #.loword(-BEETLE_GAINS)
	cmp #.loword(-BEETLE_MOST)
	bcs :+
	lda #.loword(-BEETLE_MOST)
:	sta e_xspeed
	ldx e_shaking
	bne @half
@on:	clc
	adc e_x
	sta e_x
	bcs :+
	dec e_x + 2
:	unless_tick @ends
	lda e_animtimer
	bne @wings
	inc a
	sta e_animtimer
@ends:	bit e_touch
	bvs @at_wall
	NEXT_OBJECT
@half:	inc a				; half its way while it shakes from a hit
	beq @on
	sec
	ror a
	bra @on
@wings:	BEETLE_WINGS @ends
@at_wall:
	stz e_dir			; DIR_RIGHT
	jmp beetle_lands

	ROUTINE beetle
	lda e_state
	cmp #3
	beq @right
	bcs @to_wall
	dec a
	beq beetle_left
	bpl @to_wall
	lda e_dir			; the first step only chooses the way
	cmp #DIR_LEFT
	beq :+
	lda #3
:	sta e_state
	HOLD HOLD_ACROSS
	NEXT_OBJECT

@right:	lda e_xspeed
	clc
	adc #BEETLE_GAINS
	cmp #BEETLE_MOST + 1
	bcc :+
	lda #BEETLE_MOST
:	sta e_xspeed
	ldx e_shaking
	bne @half
@on:	clc
	adc e_x
	sta e_x
	bcc :+
	inc e_x + 2
:	unless_tick @ends
	lda e_animtimer
	bne @wings
	inc a
	sta e_animtimer
@ends:	lda e_touch
	lsr a				; TOUCH_RIGHT
	bcs @at_wall
	NEXT_OBJECT
@to_wall:
	jmp @wall
@half:	lsr a
	bra @on
@wings:	BEETLE_WINGS @ends

; On a wall, in either of the states 2 and 4: it rests, then goes on to the state behind it, 4 back to 1
@wall:	unless_tick @stays
	lda e_timer
	inc a
	sta e_timer
	cmp #BEETLE_RESTS + 1
	bcs @leaves
@stays:	NEXT_OBJECT
@leaves:
	stz e_animtimer
	lda #1
	sta e_frame
	PICTURE_CHANGED
	ldx e_state
	cpx #2
	bne @its_state
	lda #3
@its_state:
	sta e_state
	HOLD HOLD_ACROSS
	NEXT_OBJECT

; It has reached the wall on its right (here) or on its left (beetle_lands): the state behind the one of its flight is the rest on that wall
@at_wall:
	lda #DIR_LEFT
	sta e_dir
; The same for the wall on its left, with its direction set already
beetle_lands:
	inc e_state
	stz e_timer
	stz e_frame
	stz e_xspeed
	PICTURE_CHANGED
	HOLD 0
	NEXT_OBJECT
