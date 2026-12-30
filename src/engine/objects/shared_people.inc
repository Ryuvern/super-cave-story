; Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
;
; Words that the people of the story share: eyes that shut now and then, the fall and the walk of who stands on a floor, what the drawing has to
; know of them. Two small routines stand between the words (hold_falls, hold_stands with the number of the half), so
; they are in the cartridge once for each group of files that is assembled together.
.if .not .definedmacro(CHANCE)
; jeq, jne, jcc, jcs, jmi, jpl: branches to anywhere: short when the label is behind it and near, else over a jmp (3 cycles when it does not go
; there, 5 when it does)
.if .not .definedmacro(jeq)
.macro jeq target
	.local @on
	.if .def(target)
		.if (* + 2) - (target) <= 128
	beq target
		.else
	bne @on
	jmp target
@on:
		.endif
	.else
	bne @on
	jmp target
@on:
	.endif
.endmacro
.macro jne target
	.local @on
	.if .def(target)
		.if (* + 2) - (target) <= 128
	bne target
		.else
	beq @on
	jmp target
@on:
		.endif
	.else
	beq @on
	jmp target
@on:
	.endif
.endmacro
.macro jcc target
	.local @on
	.if .def(target)
		.if (* + 2) - (target) <= 128
	bcc target
		.else
	bcs @on
	jmp target
@on:
		.endif
	.else
	bcs @on
	jmp target
@on:
	.endif
.endmacro
.macro jcs target
	.local @on
	.if .def(target)
		.if (* + 2) - (target) <= 128
	bcs target
		.else
	bcc @on
	jmp target
@on:
		.endif
	.else
	bcc @on
	jmp target
@on:
	.endif
.endmacro
.macro jmi target
	.local @on
	.if .def(target)
		.if (* + 2) - (target) <= 128
	bmi target
		.else
	bpl @on
	jmp target
@on:
		.endif
	.else
	bpl @on
	jmp target
@on:
	.endif
.endmacro
.macro jpl target
	.local @on
	.if .def(target)
		.if (* + 2) - (target) <= 128
	bpl target
		.else
	bmi @on
	jmp target
@on:
		.endif
	.else
	bmi @on
	jmp target
@on:
	.endif
.endmacro
.endif

; 1 / n modulo 65536, for CHANCE
INVERSE_61	= 38677
INVERSE_81	= 18609
INVERSE_121	= 27081
INVERSE_161	= 58209

; CHANCE: draws random(0, range), the original's, and goes to `hit` when it is `number`, with a short branch. For the ranges above; another one is
; one more line there. The generator's step is that of random.s, in line. The division is a product: with n = range + 1, odd, r % n = number exactly
; when the lower word of (r - number) * (1 / n modulo 65536) is at most 32767 / n. The same as RANDOM_IS of shared_chance.inc.
; Changes: A, X, Y, t_1.
; Cost:    119 cycles, 124 when `number` is not 0, counted, when it does not go to `hit`: some 35 less than random_below with its call and a test.
.macro CHANCE range, number, hit
	.assert (.ident(.sprintf("INVERSE_%d", (range) + 1)) * ((range) + 1)) & $FFFF = 1, error, "CHANCE: 1 / n is wrong"
	lda #$43FD			; seed = seed * 214013 + 2531011
	sta FACTOR_1
	lda seed
	sta FACTOR_2
	asl a
	sta t_1
	lda seed + 2
	adc #0
	tay
	lda PRODUCT
	ldx PRODUCT + 2
	sty FACTOR_2
	clc
	adc #.loword(2531011)
	tay
	txa
	adc #.hiword(2531011)
	clc
	adc PRODUCT
	clc
	adc t_1
	clc
	adc seed
	sta seed + 2
	sty seed
	and #$7FFF
	.if number
	sec
	sbc #number
	.endif
	ldx #.ident(.sprintf("INVERSE_%d", (range) + 1))
	stx FACTOR_1
	sta FACTOR_2
	nop
	lda #32767 / ((range) + 1)
	cmp PRODUCT
	bcs hit
.endmacro

; EYES_SHUT: from state 1, the usual one of those who stand, to `state`: now and then they shut their eyes. Picture 1 has them shut.
; Changes: A.
.macro EYES_SHUT state
	lda #state
	sta e_state
	stz e_timer
	lda #1
	sta e_frame
	PICTURE_CHANGED
.endmacro
; EYES_OPEN: they were shut for `wait` steps: open again, and goes on behind this. `no`: not yet, a short branch
; Changes: A.
.macro EYES_OPEN state, wait, no
	unless_tick no
	lda e_timer
	inc a
	sta e_timer
	cmp #(wait) + 1
	bmi no
	.if state = 1
	lda #1
	sta e_state
	.else
	lda #state
	sta e_state
	.endif
	stz e_frame
	PICTURE_CHANGED
.endmacro

; SHOWS_PICTURE: it shows this picture from now on; most of the time it does so already
; Changes: A.
.macro SHOWS_PICTURE number
	.local @same
	lda e_frame
	.if number
	cmp #number
	beq @same
	lda #number
	sta e_frame
	.else
	beq @same
	stz e_frame
	.endif
	PICTURE_CHANGED
@same:
.endmacro

; LOOKS_WHEN_NEAR: it looks at Quote when he is near: up to 32 pixels to the sides, 32 above it and 16 below. And on to the next object
; Changes: A.
.macro LOOKS_WHEN_NEAR
	.local @near, @no
	WITHIN e_x, p_x, POS($4000), @no
	bra @near
@no:	NEXT_OBJECT
@near:	lda e_y + 1
	sec
	sbc p_y + 1
	WITHIN_2 e_y, p_y, POS($2000), POS($4000), @no
	FACE_PLAYER
	NEXT_OBJECT
.endmacro

; hold_falls, hold_stands: HOLD by the speeds, for FALL_AND_HOLD. hold_falls: it begins to fall. hold_stands: a new test of the walls says that it
; stands, it may have come down in the last step; along a slope it goes up or down without a speed.
; Changes: A, X, Y.
.ident(.sprintf("hold_falls_%d", HALF / RECORD_SIZE)):
	HOLD_BY_SPEED
	rts
.ident(.sprintf("hold_stands_%d", HALF / RECORD_SIZE)):
	ldx e_behind
	lda f:RECORDS + r_draw,x
	and #CHAIN_HANDLE
	ldy e_xspeed
	beq @known
	ora #CHAIN_CLOSER | HOLD_ACROSS
	tay
	lda e_touch
	and #TOUCH_SLOPE_L | TOUCH_SLOPE_R
	beq :+
	tya
	ora #HOLD_DOWN
	bra @known
:	tya
@known:	sta f:RECORDS + r_draw,x
	rts

; FALL_AND_HOLD: the end of a step for who stands on the floor and may be somewhere in the air: gravity, up or down by the speed, and what the
; drawing has to know of it (HOLD): that it begins to fall, goes over an edge, has landed, goes up or down a slope. FALL alone says nothing of that.
; On a flat floor as fast as FALL, in the air 5 cycles more, on a slope about 60. Whoever sets a speed by hand says HOLD there. Without `fastest`
; there is no limit. Changes A, X, Y
.macro FALL_AND_HOLD gravity, fastest
	.local @floor, @leaves, @ends, @falls, @first, @flat, @done, @begins, @tries
	ldx e_touch
	bmi @floor			; TOUCH_FLOOR
	lda e_yspeed
	cmp #gravity
	beq @begins			; from rest or over an edge, in the last step
@falls:	clc
	adc #gravity
	.ifnblank fastest
	cmp #(fastest) + 1
	bmi :+
	lda #fastest
:
	.endif
	sta e_yspeed
	MOVE_Y
	bra @done
@begins:
	jsr .ident(.sprintf("hold_falls_%d", HALF / RECORD_SIZE))
	lda #gravity
	bra @falls
@leaves:
	ldx e_mode
	bne @falls
	ldx e_floor
	beq @falls			; no walls count for it
@ends:	REST_ENDS
	lda e_yspeed
	bra @falls
@floor:	lda e_yspeed
	bne @leaves
	ldx e_mode
	bne @first
	ldx e_floor
	beq @first			; no walls count for it
	bpl @done
	ldx e_xspeed
	bne @ends
	bra @done
@first:	jsr .ident(.sprintf("hold_stands_%d", HALF / RECORD_SIZE))
	ldx e_mode			; may it rest from now on?
	cpx #MODE_ON_FLOOR
	beq @flat
	cpx #MODE_SAME_STANDS
	bne @tries
	lda #gravity
	jsr .ident(.sprintf("rest_begins_%d", HALF / RECORD_SIZE))
	bcs @done
@tries:	lda #0
	bra @falls
@flat:	stz e_mode
	lda #FALLS_INTO
	sta e_box_h
	lda #gravity
	sta e_floor
@done:
.endmacro
; FALLS_ON: FALL_AND_HOLD, then to the sides by e_xspeed, and on to the next object, or to `ends`. Changes A, X, Y.
.macro FALLS_ON gravity, fastest, ends
	.local @end
	FALL_AND_HOLD gravity, fastest
	lda e_xspeed
	beq @end
	MOVE_BY_A e_x
@end:	.ifnblank ends
	jmp ends
	.else
	NEXT_OBJECT
	.endif
.endmacro

; WALKS_AHEAD: its place changes by `speed` to the side that it looks to: who walks in a scene has no speed in the original
; Changes: A.
.macro WALKS_AHEAD speed
	.local @right, @done
	lda e_dir
	cmp #DIR_LEFT
	bne @right
	lda e_x
	sec
	sbc #speed
	sta e_x
	bcs @done
	dec e_x + 2
	bra @done
@right:	lda e_x
	clc
	adc #speed
	sta e_x
	bcc @done
	inc e_x + 2
@done:
.endmacro

; HOLD_FALLING: HOLD for a state that a script may begin in the air: across or not, as said, and down as long as it falls. HOLD alone would forget
; the fall, and it would shake until it landed. 6 cycles more than HOLD, once. Changes A, X, Y
.macro HOLD_FALLING across
	.local @stands
	ldx e_behind
	lda f:RECORDS + r_draw,x
	and #CHAIN_HANDLE
	.ifnblank across
	ora #CHAIN_CLOSER | (across)
	.endif
	ldy e_yspeed
	beq @stands
	ora #CHAIN_CLOSER | HOLD_DOWN
@stands:
	sta f:RECORDS + r_draw,x
.endmacro

; AHEAD: A = the speed to the side that it looks to. Changes A.
.macro AHEAD speed
	.local @right, @known
	lda e_dir
	cmp #DIR_LEFT
	bne @right
	lda #.loword(-(speed))
	bra @known
@right:	lda #.loword(speed)
@known:
.endmacro

; FALLS_NO_MORE: before a state that moves by hand or not at all, for one that may stand on the floor: it rests there no longer (FALL)
; Changes: A, X.
.macro FALLS_NO_MORE
	.local @done
	bit e_touch
	bpl @done
	lda e_mode
	bne @done
	lda e_floor
	beq @done			; no walls count for it
	REST_ENDS
@done:
.endmacro

; CAME_DOWN: a step more in e_timer (it waits for the clock), and on to `yes` when that was not the first one and it is on the floor: who has jumped
; has come down
; Changes: A, X.
.macro CAME_DOWN yes
	.local @no
	lda e_timer
	tax
	.if STEPS = 50
	inc a
	.else
	clc
	adc step50
	.endif
	sta e_timer
	txa
	beq @no
	bit e_touch
	bmi yes
@no:
.endmacro

; HOLDS_AS_X: it hangs on the object X (its handle), and the drawing holds both or neither: held alone one would shake against the other. 41 cycles,
; 55 when that changes. Keeps X. held: 2 bytes of its own, what it was told last
; Changes: A.
.macro HOLDS_AS_X held
	.local @same
	phx
	lda f:RECORDS + r_behind,x
	tax
	lda f:RECORDS + r_draw,x
	and #CHAIN_CLOSER | HOLD_ACROSS | HOLD_DOWN
	cmp held
	beq @same
	sta held
	ldx e_behind
	lda f:RECORDS + r_draw,x
	and #CHAIN_HANDLE
	ora held
	sta f:RECORDS + r_draw,x
@same:	plx
.endmacro

; CUT_ENDS: the whole picture is there from now on (shared_teleport.inc), also when not a row of it was seen so far
; Changes: A, X, Y.
.macro CUT_ENDS
	.local @seen
	CUT_WHOLE
	lda e_behind
	cmp #NOT_DRAWN
	bne @seen
	SHOW
@seen:
.endmacro

.endif
