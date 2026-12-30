; Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
;
; TYPES 231
; NAME rocket
; BANK 4
; BETWEEN x=rocket_rest_x y=rocket_rest_y
; The rocket of the Plantation (type 231, rooms 56 and 58): Quote rides on it to the top. A script sends it off (state 10). It climbs until
; something is above it or above him, wherever he is, or for 450 steps, and falls back. The original's 0x453260.
; States: 0 its first step, 1 waits, 10 is sent off, 11 settles on the floor, 12 starts, 13 climbs, 15 comes down. e_timer = steps since it began to
; settle (11), to climb (13). At 60 steps e_rocket_head = whether something is above his head, now or in the frame just before that did not count.
; Its speeds are the original's own, and it is shown between two of its steps (shared_between.inc).
.include "shared_between.inc"
OWN_FIELDS
OWN "rocket_rest_x", 2
OWN "rocket_rest_y", 2
OWN "rocket_head", 2
ROCKET_PULL	= POS(8)
ROCKET_FASTEST	= POS($5FF)
ROCKET_SETTLES	= TIME(10)		; only when the floor comes sooner does it start
ROCKET_CLIMBS	= TIME(450)
ROCKET_MOTOR	= POS($1400)		; so far beside the middle are its two motors, and
ROCKET_BELOW	= POS($1000)		; so far below it

; The flame of one motor, `across` from its middle. Changes A, X, new_x, new_y
.macro ROCKET_BURN across
	NEW_BESIDE across, ROCKET_BELOW
	EFFECT EFFECT_SMOKE, 3
.endmacro

	ROUTINE rocket
	.if STEPS <> 50
	lda p_touch			; his head may touch something in the frame that does not count: the first one that counts again has to know it
	and #TOUCH_UP
	ldx steps_left
	cpx #4
	bne :+
	ora e_rocket_head
:	sta e_rocket_head
	.endif
	FLIES_BEGINS e_rocket_rest_x, e_rocket_rest_y
	lda e_state
	dec a
	beq :+
	jmp rocket_others
:	lda e_yspeed			; it waits, with picture 0: whatever leads here has set it
	bne rocket_moves
	jmp rocket_finish

; Up or down by its speed, which has a limit
rocket_moves:
	lda e_yspeed
	bmi @up
	cmp #ROCKET_FASTEST + 1
	bcc :+
	lda #ROCKET_FASTEST
	sta e_yspeed
	clc
:	adc e_y
	sta e_y
	bcc :+
	inc e_y + 2
:	jmp rocket_finish
@up:	cmp #.loword(-ROCKET_FASTEST)
	bcs :+
	lda #.loword(-ROCKET_FASTEST)
	sta e_yspeed
:	clc
	adc e_y
	sta e_y
	bcs :+
	dec e_y + 2
:	jmp rocket_finish

rocket_starts:				; state 12, with the clock: its fire and its sounds begin with it
	lda #BIT_TALK_EVENT
	trb e_bits
	lda #13
	sta e_state
	stz e_timer
	lda #1
	sta e_frame
	PICTURE_CHANGED
	lda #10
	jsr rocket_clouds
; State 13
rocket_climbs:
	lda e_yspeed
	sec
	sbc #ROCKET_PULL
	sta e_yspeed
	inc e_timer
	lda e_timer			; the motors in turn
	lsr a
	bcs @right
	ROCKET_BURN -ROCKET_MOTOR
	bra @above
@right:	lsr a
	bcs :+
	SOUND SOUND_FIREBALL		; every fourth step
:	ROCKET_BURN ROCKET_MOTOR
@above:	lda e_touch
	.if STEPS <> 50
	ora e_rocket_head
	.else
	ora p_touch
	.endif
	and #TOUCH_UP
	bne rocket_stops
	lda e_timer
	cmp #ROCKET_CLIMBS + 1
	bcs rocket_ends
	jmp rocket_moves
; Something is above it or him, or its time is over: from now on it is only pulled down
rocket_stops:
	stz e_yspeed
rocket_ends:
	lda #15
	sta e_state
	lda #6
	jsr rocket_clouds
	jmp rocket_moves

rocket_to_down:
	jmp rocket_comes_down
; A = state - 1, not 0
rocket_others:
	cmp #13 - 1
	bne :+
	jmp rocket_climbs
:	cmp #15 - 1
	beq rocket_to_down
	cmp #11 - 1
	beq rocket_settles
	cmp #12 - 1
	bne :+
	jmp rocket_starts
:
	cmp #10 - 1
	beq rocket_begins
	inc a
	bne @moves
	inc e_state			; its first step
	stz e_frame
	PICTURE_CHANGED
@moves:	jmp rocket_moves
; State 10 and 11: down to the floor. When that takes less than 10 steps it starts, else it waits again
rocket_begins:
	lda #11
	sta e_state
	stz e_timer
	HOLD HOLD_DOWN
rocket_settles:
	inc e_timer
	lda #ROCKET_PULL
@pulls:	clc
	adc e_yspeed
	sta e_yspeed
	bit e_touch
	bpl @down			; no TOUCH_FLOOR
	lda e_timer
	cmp #ROCKET_SETTLES
	lda #12
	bcc :+
	HOLD 0
	lda #1
:	sta e_state
@down:	jmp rocket_moves

; State 15
rocket_comes_down:
	inc e_timer
	lda e_yspeed
	clc
	adc #ROCKET_PULL
	sta e_yspeed
	bmi :+
	jmp rocket_down
:	lda e_timer			; it still climbs, after 450 steps
	and #15
	cmp #1
	beq @sounds
	and #7
	beq @left
	cmp #4
	bne rocket_down
	ROCKET_BURN ROCKET_MOTOR
	bra rocket_down
@left:	ROCKET_BURN -ROCKET_MOTOR
	bra rocket_down
@sounds:
	SOUND SOUND_FIREBALL
rocket_down:
	bit e_touch
	bpl @moves
	lda #BIT_TALK_EVENT		; it stands on the floor again
	tsb e_bits
	lda #1
	sta e_state
	stz e_frame
	PICTURE_CHANGED
	HOLD 0
@moves:	jmp rocket_moves

rocket_clouds:				; A = how many: so many clouds around it, and the bang once for each. Changes A, X, Y, t_*, h_*, new_*
	pha
	NEW_HERE
	lda 1,s
	tax
	ldy #8
	lda #16
	jsr smoke_around
@bang:	SOUND SOUND_BREAK
	lda 1,s
	dec a
	sta 1,s
	bne @bang
	pla
	rts
rocket_finish:	FLIES_ENDS e_rocket_rest_x, e_rocket_rest_y, , , , RIDDEN
