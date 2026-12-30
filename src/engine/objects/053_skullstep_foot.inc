; Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
;
; TYPES 53
; NAME skullstep_foot
; BANK 2
; BETWEEN x=foot_rest_x y=foot_rest_y parent=54
; REST off
; Foot of the walking skull (type 53), in the Sand Zone: it turns around the skull (54),
; and where it treads on the floor it lifts the skull and pushes it on.
; The original's 0x4307D0. States: 0 new, 1 turns. It keeps its angle to the other foot; the original keeps that in the speed to the side.
; It writes into the skull's record: a skull with feet never rests.
; At 60 steps the skull and its feet keep the original's own steps and are shown between two of them (shared_between.inc). The feet go by the place
; where the original has the skull now. One foot acts before the skull: for it that is the place that is seen and the rest that the skull has kept from
; its last step (SKULL_REST_X, SKULL_REST_Y). The other acts behind the skull: the skull has noted where it was before its walls (SKULL_WAS), and has
; let itself be lifted by this foot already.
FOOT_LIFTS	= POS($400)		; the skull's place, and at once
FOOT_THROWS	= POS($100)
FOOT_PUSHES	= POS($80)
FOOT_CLOUDS	= 4
FOOT_BEGUN	= $8000
SKULL_ANGLE	= r_own			; e_step_angle of 054_skullstep.inc, step_rest_x, step_rest_y
SKULL_REST_X	= r_own + 2
SKULL_REST_Y	= r_own + 4
SKULL_LIFTED	= r_own + 6
SKULL_WAS	= r_xmark
.if HALF = 0			; src/join/agree.s holds them against those of 054_skullstep.inc
.export foot_says_skull : far = SKULL_ANGLE * 65536 + SKULL_REST_X * 256 + SKULL_REST_Y, foot_says_lifted : far = SKULL_LIFTED
.export foot_says_lifts : far = FOOT_LIFTS, foot_says_throws : far = FOOT_THROWS, foot_says_pushes : far = FOOT_PUSHES
.endif
FOOT_EARLY	= $80			; the foot with half a turn has the early place
.include "shared_between.inc"
.include "shared_long.inc"

OWN_FIELDS
OWN "foot_angle", 2			; of 256, and FOOT_BEGUN: the skull's angle never reaches that bit
OWN "foot_rest_x", 2
OWN "foot_rest_y", 2

	ROUTINE skullstep_foot
	FLIES_BEGINS e_foot_rest_x, e_foot_rest_y
	ldx e_parent
	beq @gone_far
	lda f:RECORDS + r_type,x
	bmi @gone_far
	cmp #TYPE_GONE			; dead
	beq @gone_far
	lda e_touch
	bne @touches_far
@rolls:	lda f:RECORDS + r_dir,x
	cmp e_dir
	bne @other_way
@way:	lda f:RECORDS + SKULL_ANGLE,x
	clc
	adc e_foot_angle
	bpl @first_far
@turns:	and #$00FF
	asl a				; the angle as a place in the table; carry is clear
	tax
	sbc #2 * 20 - 1			; the second picture outside of 20 to 108
	cmp #2 * (108 - 20 + 1)
	lda #0
	rol a
	cmp e_frame
	bne @other_picture
@shown:	lda f:@circle + 128,x		; 10 pixels from the skull's place: both ways first, then the skull's place is added to each
	tay				; (so no place is stored twice: 13 cycles less than a copy that is moved afterwards)
	lda f:@circle,x
	ldx e_parent
	.if STEPS <> 50
	sta o_1				; and how far the original's skull is from what is seen of it
	lda e_foot_angle
	and #FOOT_EARLY
	beq @late
	lda f:RECORDS + SKULL_REST_X,x
	sta o_2
	lda f:RECORDS + SKULL_REST_Y,x
	.endif
	bra @from_it
@gone_far:
	jmp @gone
@touches_far:
	jmp @touches
@first_far:
	jmp @first
@other_way:
	sta e_dir
	PICTURE_CHANGED
	jmp @way
@other_picture:
	sta e_frame
	PICTURE_CHANGED
	bra @shown
	.if STEPS <> 50
@late:	lda f:RECORDS + SKULL_WAS,x
	sta o_2
	lda f:RECORDS + SKULL_WAS + 2,x
	.endif
; X = the skull, Y = how far to its right the foot is. At 50 steps A = how far below it the foot is. At 60 that is o_1, and A and o_2 = how far
; below and to the right of the skull that is seen the original's skull is. All of them have signs
@from_it:
	.if STEPS <> 50
	clc
	adc o_1
	.endif
	cmp #$8000
	bcs @up
	adc f:RECORDS + r_y,x		; carry is clear
	sta e_y
	lda f:RECORDS + r_y + 2,x
	adc #0
	sta e_y + 2
@across:
	tya
	.if STEPS <> 50
	clc
	adc o_2
	.endif
	bmi @back
	clc
	adc f:RECORDS + r_x,x
	sta e_x
	lda f:RECORDS + r_x + 2,x
	adc #0
	sta e_x + 2
	jmp @ends
@back:	clc
	adc f:RECORDS + r_x,x
	sta e_x
	lda f:RECORDS + r_x + 2,x
	adc #$FFFF
	sta e_x + 2
	jmp @ends
@up:	clc
	adc f:RECORDS + r_y,x
	sta e_y
	lda f:RECORDS + r_y + 2,x
	adc #$FFFF
	sta e_y + 2
	bra @across

; Its first step: which foot it is, so its angle
@first:
	.if STEPS = 50
	lda #1
	sta e_state
	.endif
	lda e_xspeed			; 54 gives the second foot its angle as a speed, as the original does
	clc
	adc e_foot_angle
	ora #FOOT_BEGUN
	sta e_foot_angle
	stz e_xspeed
	HOLD HOLD_ACROSS | HOLD_DOWN
	ldx e_parent
	jmp @way

@touches:				; X = the skull
	.if STEPS <> 50
	lda e_foot_angle
	and #FOOT_EARLY
	bne :+
	jmp @rolls
:	.endif
	ldy #TOUCH_SLOPE_R		; uphill it lifts twice
	lda e_dir
	bne :+
	ldy #TOUCH_SLOPE_L
:	tya
	and e_touch
	beq :+
	jsr @lifts
:	bit e_touch
	bmi :+
	jmp @rolls
:	jsr @lifts
	lda f:RECORDS + r_dir,x
	beq @pushes_right
	lda f:RECORDS + r_xspeed,x
	sec
	sbc #FOOT_PUSHES
	bra @foot_pushed
@pushes_right:
	lda f:RECORDS + r_xspeed,x
	clc
	adc #FOOT_PUSHES
@foot_pushed:
	sta f:RECORDS + r_xspeed,x
	jmp @rolls
; It lifts the skull and throws it up a little. X = the skull's record, and stays. Changes A
@lifts:	lda f:RECORDS + r_y,x
	sec
	sbc #FOOT_LIFTS
	sta f:RECORDS + r_y,x
	bcs :+
	lda f:RECORDS + r_y + 2,x
	dec a
	sta f:RECORDS + r_y + 2,x
:	lda f:RECORDS + r_yspeed,x
	sec
	sbc #FOOT_THROWS
	sta f:RECORDS + r_yspeed,x
	.if STEPS <> 50
	lda f:RECORDS + SKULL_LIFTED,x
	clc
	adc #FOOT_LIFTS
	sta f:RECORDS + SKULL_LIFTED,x
	.endif
	rts

; The skull is dead or gone: so is the foot
@gone:	NEW_HERE
	lda #0				; all from one point: the original empties the record first, and with it the width that it gives to the smoke
	ldx #FOOT_CLOUDS
	CALL_NEAR smoke_right
	OBJECT_VANISHES

@ends:
	.if STEPS <> 50
	lda e_state			; new: it comes from no place
	bne :+
	inc e_state
	WALLS_HERE
	NEXT_OBJECT
:	.endif
	FLIES_ENDS e_foot_rest_x, e_foot_rest_y, FREE

@circle:				; 10 times the original's table of 512 * sine, and its first quarter once more for the cosine
	.word	0, 120, 250, 370, 500, 620, 750, 870, 990, 1120, 1240, 1360, 1480, 1600, 1720, 1840
	.word	1950, 2070, 2180, 2300, 2410, 2520, 2630, 2730, 2840, 2940, 3040, 3140, 3240, 3340, 3430, 3530
	.word	3620, 3700, 3790, 3870, 3950, 4030, 4110, 4180, 4250, 4320, 4390, 4450, 4510, 4570, 4620, 4680
	.word	4730, 4770, 4820, 4860, 4890, 4930, 4960, 4990, 5020, 5040, 5060, 5080, 5090, 5100, 5110, 5110
	.word	5110, 5110, 5110, 5100, 5090, 5080, 5060, 5040, 5020, 4990, 4960, 4930, 4890, 4860, 4820, 4770
	.word	4730, 4680, 4620, 4570, 4510, 4450, 4390, 4320, 4250, 4180, 4110, 4030, 3950, 3870, 3790, 3700
	.word	3620, 3530, 3430, 3340, 3240, 3140, 3040, 2940, 2840, 2730, 2630, 2520, 2410, 2300, 2180, 2070
	.word	1950, 1840, 1720, 1600, 1480, 1360, 1240, 1120, 990, 870, 750, 620, 500, 370, 250, 120
	.word	0, 65416, 65286, 65166, 65036, 64916, 64786, 64666, 64546, 64416, 64296, 64176, 64056, 63936, 63816, 63696
	.word	63586, 63466, 63356, 63236, 63126, 63016, 62906, 62806, 62696, 62596, 62486, 62386, 62296, 62196, 62106, 62006
	.word	61916, 61836, 61746, 61666, 61586, 61506, 61426, 61356, 61286, 61216, 61146, 61086, 61026, 60966, 60916, 60856
	.word	60806, 60766, 60716, 60676, 60646, 60606, 60576, 60546, 60516, 60496, 60476, 60456, 60446, 60436, 60426, 60426
	.word	60426, 60426, 60426, 60436, 60446, 60456, 60476, 60496, 60516, 60546, 60576, 60606, 60646, 60676, 60716, 60766
	.word	60806, 60856, 60916, 60966, 61026, 61086, 61146, 61216, 61286, 61356, 61426, 61506, 61586, 61666, 61746, 61836
	.word	61916, 62006, 62106, 62196, 62296, 62396, 62496, 62596, 62696, 62806, 62906, 63016, 63126, 63236, 63356, 63466
	.word	63586, 63696, 63816, 63936, 64056, 64176, 64296, 64416, 64546, 64666, 64786, 64916, 65036, 65166, 65286, 65416
	.word	0, 120, 250, 370, 500, 620, 750, 870, 990, 1120, 1240, 1360, 1480, 1600, 1720, 1840
	.word	1950, 2070, 2180, 2300, 2410, 2520, 2630, 2730, 2840, 2940, 3040, 3140, 3240, 3340, 3430, 3530
	.word	3620, 3700, 3790, 3870, 3950, 4030, 4110, 4180, 4250, 4320, 4390, 4450, 4510, 4570, 4620, 4680
	.word	4730, 4770, 4820, 4860, 4890, 4930, 4960, 4990, 5020, 5040, 5060, 5080, 5090, 5100, 5110, 5110
