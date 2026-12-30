; Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
;
; TYPES 312
; NAME bute_arrow
; BANK 7
; SPRITES 441 442
; Arrow of a bute (type 312), made by 311 and 350: it flies straight for a moment, then falls; where it hits something it sticks, blinks and is
; gone. The original's 0x464740. Its two sprites are the two sides. States: 0 new, 1 straight on, 10 it gets slower, 11 falls, 20 and 21 sticks, 30 and 31
; blinks. e_timer = steps in this state, e_animtimer = steps with this picture.
ARROW_FALL	= ACCEL($20)
ARROW_FASTEST	= SPEED($5FF)
ARROW_LEAVES	= TIME(4)		; so many steps until walls count: its archer may stand in one
ARROW_STRAIGHT	= TIME(10)
ARROW_PICTURE	= TIME(10)
ARROW_STICKS	= TIME(30)
ARROW_WALLS	= TOUCH_FLOOR | TOUCH_LEFT | TOUCH_RIGHT | TOUCH_UP

; A speed becomes three quarters, towards 0 as the original divides. Changes A
.macro ARROW_SLOWER speed
	.local @back, @done
	lda speed
	bmi @back
	asl a
	adc speed			; carry is clear
	lsr a
	lsr a
	bra @done
@back:	eor #$FFFF
	inc a
	sta speed
	asl a
	adc speed
	lsr a
	lsr a
	eor #$FFFF
	inc a
@done:	sta speed
.endmacro

	ROUTINE bute_arrow
	lda e_state
	cmp #11
	bne @other
@falls:	lda e_touch
	and #ARROW_WALLS
	bne @to_hits
	lda e_yspeed
	clc
	adc #ARROW_FALL
	cmp #ARROW_FASTEST + 1
	bmi :+
	lda #ARROW_FASTEST
:	sta e_yspeed
	MOVE_BY_A e_y
	MOVE_X
	unless_tick @on
	lda e_animtimer
	inc a
	cmp #ARROW_PICTURE + 1
	bcc @next_arrow_pic
	lda e_frame
	cmp #4
	bcs :+
	inc a
	sta e_frame
	PICTURE_CHANGED
:	lda #0
@next_arrow_pic:
	sta e_animtimer
@on:	NEXT_OBJECT
@to_hits:
	jmp @hits
@to_stuck:
	jmp @stuck
@to_flies:
	jmp @flies
@to_flies_on:
	jmp @flies_on

; Not state 11, and the comparison's flags: carry set for all above it
@other:	bcs @to_stuck
	dec a
	beq @to_flies
	bmi @first
	cmp #10 - 1
	bne @to_flies_on
	lda e_touch
	and #ARROW_WALLS
	bne @to_hits
	lda #11				; slower from now on, and falling
	sta e_state
	stz e_animtimer
	ARROW_SLOWER e_xspeed
	ARROW_SLOWER e_yspeed
	HOLD HOLD_ACROSS | HOLD_DOWN
	jmp @falls

; State 0: which side, and its picture: 0 when it rises, else 2
@first:	lda #1
	sta e_state
	stz e_timer
	PICTURE_CHANGED
	lda e_xspeed
	bmi @left
	stz e_dir
	bra :+
@left:	lda #DIR_LEFT
	sta e_dir
	SPRITE 442
:	lda #2
	ldx e_yspeed
	bpl :+
	lda #0
:	sta e_frame
	txa
	beq @level
	HOLD HOLD_ACROSS | HOLD_DOWN
	jmp @counts
@level:	HOLD HOLD_ACROSS
	jmp @counts
@to_hits_1:
	jmp @to_hits
; State 1
@flies:	lda e_touch
	and #ARROW_WALLS
	bne @to_hits_1
@counts:
	unless_tick @flies_on
	lda e_timer
	inc a
	sta e_timer
	cmp #ARROW_LEAVES
	beq @leaves
	cmp #ARROW_STRAIGHT + 1
	bcc @flies_on
	lda #10
	sta e_state
@flies_on:
	MOVE_X
	lda e_yspeed
	beq :+
	MOVE_BY_A e_y
:	NEXT_OBJECT
@leaves:
	BITS_OFF BIT_NO_WALLS
	bra @flies_on
@to_sticks:
	jmp @sticks

; States from 12 on
@stuck:	cmp #21
	beq @to_sticks
	bcc @hits
	cmp #31
	beq @blinks
	cmp #30
	bne @flies_on
	inc a
	sta e_state
	stz e_timer
@blinks:
	unless_tick @stays
	lda e_timer
	inc a
	sta e_timer
	cmp #ARROW_STICKS + 1
	bcs @ends
	lsr a				; two steps there, two steps gone: where the second bit changes
	bcs @stays
	lsr a
	bcs @hides
	SHOW
@stays:	NEXT_OBJECT
@hides:	HIDE
	NEXT_OBJECT
@ends:	OBJECT_ENDS

@hits:	lda #21				; it has hit something
	sta e_state
	stz e_timer
	stz e_xspeed
	stz e_yspeed
	stz e_damage
	HOLD 0
@sticks:
	unless_tick @stays
	lda e_timer
	inc a
	sta e_timer
	cmp #ARROW_STICKS + 1
	bcc @stays
	lda #30
	sta e_state
	NEXT_OBJECT
