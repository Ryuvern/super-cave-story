; Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
;
; Words of the gaudis (153, 155, 173 and what they become, 154) and of others that slide to a stop (2, 118, 140, 276).
.if .not .definedmacro(SLIDES)

; SLIDES, friction: xspeed = xspeed * n / (n + 1), rounded towards 0: it loses (speed + rounds) * loses / 65536, a product in place of the
; division. Right up to a speed of $2000. When it comes to a stop the drawing hears of it. 40 cycles, 7 when it stands. Changes A, X, Y
.if STEPS = 50
SLIDES_8_LOSES	= 7282			; 8 / 9: 65536 / 9
SLIDES_8_ROUNDS	= 8
SLIDES_7_LOSES	= 8192			; 7 / 8
SLIDES_7_ROUNDS	= 7
.else
SLIDES_8_LOSES	= 6127			; 65536 * (1 - (8 / 9) ^ (5 / 6))
SLIDES_8_ROUNDS	= 10
SLIDES_7_LOSES	= 6901			; 65536 * (1 - (7 / 8) ^ (5 / 6))
SLIDES_7_ROUNDS	= 9
.endif
SLIDES_7_LOSES_50 = 8192		; 7 / 8 for who keeps the original's own steps (173: shared_between.inc)
SLIDES_7_ROUNDS_50 = 7
SLIDES_8_LOSES_50 = 7282		; 8 / 9 (140)
SLIDES_8_ROUNDS_50 = 8
.macro SLIDES loses, rounds
	.local @back, @known, @done
	lda e_xspeed
	beq @done
	bmi @back
	clc
	adc #rounds
	sta FACTOR_1
	lda #loses
	sta FACTOR_2
	lda e_xspeed
	sec
	sbc PRODUCT + 2
	bra @known
@back:	eor #$FFFF
	clc
	adc #(rounds) + 1
	sta FACTOR_1
	lda #loses
	sta FACTOR_2
	lda e_xspeed
	clc
	adc PRODUCT + 2
@known:	sta e_xspeed
	bne @done
	HOLD_BY_SPEED
@done:
.endmacro

; GAUDI_SLEEPS: a gaudi more than 320 pixels beside Quote or 240 above or below him does nothing at all: it does not even fall. LOOKS: it looks at
; him, too, with the difference that is known by then. asleep: at 60 steps on from there, for one that tests its walls itself while it is awake
; Changes: A, and X with LOOKS.
GAUDI_FAR_X	= $28000 / 256
GAUDI_FAR_Y	= $1E000 / 256
LOOKS		= 1
.macro GAUDI_SLEEPS looks, asleep
	.local @x, @y, @edge_x, @edge_y, @right, @below, @far, @same, @left, @to_right, @turns, @awake
	lda e_x + 1
	sec
	sbc p_x + 1
	clc
	adc #GAUDI_FAR_X - 1
	cmp #2 * GAUDI_FAR_X - 1
	bcs @edge_x
@x:
	.ifnblank looks
	tax
	.endif
	lda e_y + 1
	sec
	sbc p_y + 1
	clc
	adc #GAUDI_FAR_Y - 1
	cmp #2 * GAUDI_FAR_Y - 1
	bcs @edge_y
@y:
	.ifnblank looks
	cpx #GAUDI_FAR_X - 1
	beq @same
	bcs @left
@to_right:
	lda e_dir
	beq @awake
	lda #DIR_RIGHT
	bra @turns
@left:	lda e_dir
	cmp #DIR_LEFT
	beq @awake
	lda #DIR_LEFT
@turns:	sta e_dir
	PICTURE_CHANGED
	.endif
	bra @awake
@edge_x:				; @edge_x, @edge_y: just at the distance: the lowest bytes decide. Carry and zero are those of the comparison
	beq @right
	inc a
	beq :+
@far:	.if STEPS = 50 .or .blank({asleep})
	NEXT_OBJECT
	.else
	jmp asleep
	.endif
:	sep #$20
	.a8
	lda e_x
	cmp p_x
	rep #$20
	.a16
	lda #0
	bcs @x
	bra @far
@right:	sep #$20
	.a8
	lda p_x
	cmp e_x
	rep #$20
	.a16
	lda #2 * GAUDI_FAR_X - 1
	bcs @x
	bra @far
@edge_y:
	beq @below
	inc a
	bne @far
	sep #$20
	.a8
	lda e_y
	cmp p_y
	rep #$20
	.a16
	bcs @y
	bra @far
@below:	sep #$20
	.a8
	lda p_y
	cmp e_y
	rep #$20
	.a16
	bcs @y
	bra @far
	.ifnblank looks
@same:	sep #$20
	.a8
	lda p_x
	cmp e_x
	rep #$20
	.a16
	bcc @left
	bra @to_right
	.endif
@awake:
.endmacro

; GAUDI_BEATEN: it has been hit for 15 of its 1,000: from the next step on it is a dying gaudi (154), with the life, bits and experience of what it
; was
; Changes: A, X, Y, t_1, t_2.
GAUDI_LIFE	= 986
.macro GAUDI_BEATEN
	lda #TYPE_GAUDI_DYING
	sta e_type
	.if HALF
	lda #2 * TYPE_GAUDI_DYING + ACT_HALF
	.else
	lda #2 * TYPE_GAUDI_DYING
	.endif
	sta e_act
	stz e_state
	THIS_HANDLE
	jsr relink
.endmacro
.endif
