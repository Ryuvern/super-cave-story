; Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
;
; TYPES 252
; NAME misery_ring
; BANK 5
; SPRITES 353 358
; A ring of Misery's (type 252, up to four of them): it circles around her (247) and stops shots; the circle grows to 48 pixels. When she leaves
; (her state 151) it becomes a bat that flies at Quote until it touches something. She says the place on the circle as its direction: 0 ($40, $80, $C0)
; of 256; the first one looks left for it. e_timer = 4 * the pixels of the circle, at 60 steps with its fraction in the upper byte. The original's 0x457570.
; States: 0 its first step, 1 circles, 10 and 11 it is a bat.
OWN_FIELDS
OWN "ring_angle", 2			; the place on the circle; at 60 steps its fraction in the upper byte
RING_WIDEST	= 192
RING_GROWS	= 213			; 5/6 in a frame, in 1/256
RING_TURNS	= 2
RING_FINE	= (RING_TURNS * 256 * 5 + 3) / 6	; ... in a frame, in 1/256
RING_LEAVES	= 151			; her state
RING_BAT	= SPEED($200)
RING_PICTURE	= TIME(4)

; e_x or e_y = hers and the wave in A, a signed number. X = her record. Keeps X. Changes A
.macro RING_BESIDE own, hers
	.local @back, @done
	cmp #$8000
	bcs @back
	adc f:RECORDS + hers,x
	sta own
	lda f:RECORDS + hers + 2,x
	adc #0
	bra @done
@back:	clc
	adc f:RECORDS + hers,x
	sta own
	lda f:RECORDS + hers + 2,x
	adc #$FFFF
@done:	sta own + 2
.endmacro

	ROUTINE misery_ring
	lda e_state
	cmp #1
	beq @circles
	bcc @first
	cmp #11
	bne :+
	jmp @flies
:	cmp #10
	bne @end
	jmp @bat
@end:	NEXT_OBJECT

@first:	inc e_state
	stz e_timer
	lda e_dir			; the original's 0, 1, 2 are 1, 2, 0 here
	cmp #3
	bcs :+
	dec a
	bpl :+
	lda #2
:	sta e_ring_angle
	HOLD HOLD_ACROSS | HOLD_DOWN
; State 1. The circle grows, and its angle goes on
@circles:
	.if STEPS = 50
	lda e_timer
	cmp #RING_WIDEST
	bcs :+
	inc a
	sta e_timer
:	xba				; / 4 behind the sine / 512
	lsr a
	sta w_1
	lda e_ring_angle
	inc a
	inc a
	and #$00FF
	sta e_ring_angle
	jsr cosine_times
	.else
	lda e_timer
	xba
	cmp #RING_WIDEST * 256
	bcs :+
	adc #RING_GROWS
	xba
	sta e_timer
	xba
:	lsr a
	lsr a
	sta o_3
	lda e_ring_angle
	xba
	clc
	adc #RING_FINE
	pha
	xba
	sta e_ring_angle
	pla
	clc
	adc #$4000
	jsr @wave
	.endif
	ldx e_parent
	RING_BESIDE e_x, r_x
	.if STEPS = 50
	lda e_ring_angle
	jsr sine_times
	.else
	lda e_ring_angle
	xba
	jsr @wave
	.endif
	ldx e_parent
	RING_BESIDE e_y, r_y
; Has she left?
	lda f:RECORDS + r_state,x
	cmp #RING_LEAVES
	bne :+
	lda #10
	sta e_state
:	NEXT_OBJECT

	.if STEPS <> 50
; @wave: A = the circle's size * the sine of A / 256: between two numbers of the table by its fraction, or a ring would move by one pixel and two in
; turns. In: o_3 = the size. Changes X, o_1, o_2
@wave:	sta o_1
	xba
	and #$00FF
	asl a
	tax
	lda f:sine,x
	sta o_2
	txa
	inc a
	inc a
	and #$01FE
	tax
	lda f:sine,x
	sec
	sbc o_2
	sta FACTOR_1
	lda o_1
	and #$00FF
	sta FACTOR_2
	nop
	nop
	lda PRODUCT + 1
	clc
	adc o_2
	sta FACTOR_1
	lda o_3
	sta FACTOR_2
	nop
	nop
	lda PRODUCT + 1
	rts
	.endif

; State 11
@flies:	MOVE_X				; a bat, straight on
	MOVE_Y
	lda e_touch
	and #TOUCH_LEFT | TOUCH_RIGHT | TOUCH_UP | TOUCH_FLOOR
	bne @hits
	unless_tick @on
	lda e_animtimer
	inc a
	cmp #RING_PICTURE + 1
	bcc @same
	lda e_frame
	inc a
	cmp #3
	bcc :+
	lda #0
:	sta e_frame
	PICTURE_IS_A
	lda #0
@same:	sta e_animtimer
@on:	NEXT_OBJECT
@hits:	NEW_HERE
	NEW_PLAIN
	.repeat 3
	MAKE TYPE_CLOUD
	.endrepeat
	OBJECT_ENDS

; State 10: from now on it can be shot, and walls stop it. It flies at Quote, up to 3 of 256 beside him
@bat:	inc e_state
	BITS_ON BIT_SHOOTABLE
	BITS_OFF BIT_STOPS_SHOTS | BIT_NO_WALLS
	SPRITE 358
	NEW_HERE
	jsr angle_to_player
	pha
	ldx #.loword(-3)
	ldy #3
	jsr random_between
	clc
	adc 1,s
	plx
	THROW RING_BAT
	HOLD HOLD_ACROSS | HOLD_DOWN
	stz e_frame
	stz e_animtimer
	FACE_PLAYER
	jmp @flies
