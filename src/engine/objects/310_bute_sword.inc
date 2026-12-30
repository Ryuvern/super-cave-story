; Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
;
; TYPES 310
; NAME bute_sword
; BANK 7
; BETWEEN x=sword_rest_x y=sword_rest_y
; SPRITES 439
; Bute with a sword (type 310) in Sacred Ground B3 (room 82): it waits behind its shield, runs at Quote, jumps when he is near, and strikes. The original's
; 0x463AC0. States: 0 new, 1 waits until he is near, 10 and 11 rests behind its shield, 20 and 21 runs, 30 jumps, 31 strikes, 32 has landed.
; Hit for 4 it is a dying bute (316) from the next step on. e_timer = steps in this state.
SWORD_RUNS	= POS($400)
SWORD_JUMPS	= POS($300)
SWORD_FALL	= POS($20)
SWORD_TOP	= POS($80)		; slower than this upwards the sword goes up: after 21 steps
SWORD_ANY	= $4000			; it falls without a limit: no room is so high
SWORD_RESTS	= TIME(30)
SWORD_RUN	= TIME(50)
SWORD_SEES	= POS($10000)
SWORD_BELOW	= POS($2000)
SWORD_NEAR	= POS($5000)
SWORD_BEATEN	= 996

	OWN_FIELDS
	OWN "sword_touch", 2		; the walls and the floor for which it said HOLD
OWN "sword_rest_x", 2
OWN "sword_rest_y", 2
SWORD_HOLDS	= TOUCH_FLOOR | TOUCH_LEFT | TOUCH_RIGHT | TOUCH_SLOPE_L | TOUCH_SLOPE_R

; Its speeds are the original's own, and it is shown between two of its steps (shared_between.inc).
.include "shared_turns.inc"
.include "shared_between.inc"
.include "shared_held.inc"
.include "shared_moves.inc"		; HOLD_ON

	ROUTINE bute_sword
	FLIES_BEGINS e_sword_rest_x, e_sword_rest_y
	lda e_state
	dec a
	beq @waits
	bpl :+
	jmp @first
:	jmp @busy
@waits:	FACE_PLAYER
	lda e_frame
	beq :+
	stz e_frame
	PICTURE_CHANGED
:	WITHIN e_x, p_x, SWORD_SEES, @stands
	lda e_y + 1
	sec
	sbc p_y + 1
	WITHIN_2 e_y, p_y, SWORD_BELOW, SWORD_SEES, @stands
	lda #10
	sta e_state
; The end of a step in which it stands
@stands:
	lda e_hp
	cmp #SWORD_BEATEN + 1
	bmi @beaten
	IF_RESTS @falls
	jmp @finish
@beaten:
	TURNS_INTO TYPE_BEATEN_BUTE
	stz e_state
	bra @falls
; The end of all other steps: is it beaten? In any case it falls, and goes on across by its speed
@ends:	lda e_hp
	cmp #SWORD_BEATEN + 1
	bmi @beaten
@falls:	FALL SWORD_FALL, SWORD_ANY
	lda e_xspeed
	beq :+
	MOVE_BY_A e_x
:	jmp @finish

; It runs over an edge, along a slope or against a wall: the drawing hears of its new way. A = the bits of e_touch that count for that
@held_anew:
	sta e_sword_touch
	ldy #CHAIN_CLOSER | HOLD_ACROSS
	bit #TOUCH_LEFT | TOUCH_RIGHT
	beq @held_down
	ldy #0
	and #TOUCH_FLOOR		; up the slope it cannot go either
@held_down:
	and #TOUCH_FLOOR | TOUCH_SLOPE_L | TOUCH_SLOPE_R
	cmp #TOUCH_FLOOR
	beq @says_so
	tya
	ora #CHAIN_CLOSER | HOLD_DOWN
	tay
@says_so:
	phy
	ldx e_behind
	lda f:RECORDS + r_draw,x
	and #CHAIN_HANDLE
	ora 1,s
	sta f:RECORDS + r_draw,x
	ply
	bra @holds
; State 21: for 50 steps to its side; when he is near before, it jumps
@runs:	lda e_touch
	and #SWORD_HOLDS
	cmp e_sword_touch
	bne @held_anew
@holds:	lda e_dir			; the walls take its speed, and it sets it anew
	dec a
	beq @left
	lda #SWORD_RUNS
	bra @speed
@left:	lda #.loword(-SWORD_RUNS)
@speed:	sta e_xspeed
	lda e_animtimer			; two pictures, four steps each
	inc a
	cmp #TIME(4)
	bcc @step_shown
	lda e_frame
	beq :+
	lda #.loword(-1)
:	inc a
	sta e_frame
	PICTURE_CHANGED
	lda #0
@step_shown:
	sta e_animtimer
	lda e_timer
	inc a
	sta e_timer
	cmp #SWORD_RUN + 1
	bcc @is_near
	lda #10				; he got away
	sta e_state
@is_near:
	WITHIN e_x, p_x, SWORD_NEAR, @to_ends
	lda #.loword(-SWORD_JUMPS)
	sta e_yspeed
	lda e_xspeed
	bmi @leap_slower
	lsr a
	bra @leap_known
@leap_slower:
	sec
	ror a
	adc #0				; towards 0, as the original divides
@leap_known:
	sta e_xspeed
	lda #SOUND_ENEMY_JUMPS
	sta e_state
	jsr sound_new
	lda #2
	sta e_frame
	PICTURE_CHANGED
	HOLD_UNLESS_STOPPED
@to_ends:
	jmp @ends
@to_runs:
	jmp @runs
@to_jumps:
	jmp @jumps
@to_rests:
	jmp @rests

@busy:	; A = state - 1
	cmp #21 - 1
	beq @to_runs
	bcs @to_jumps
	cmp #11 - 1
	bcc @stops
	beq @to_rests
	cmp #20 - 1
	bne @to_ends
	inc a				; it starts to run, always in the direction in which it begins
	inc a
	sta e_state
	stz e_timer
	stz e_damage
	BITS_OFF BIT_STOPS_SHOTS
	BITS_ON BIT_SHOOTABLE
	FACE_PLAYER
	lda #$FFFF			; no touch is that: it says HOLD at once
	sta e_sword_touch
	jmp @runs
; State 10: behind its shield again, for 30 steps (11)
@stops:	cmp #10 - 1
	bne @to_ends
	lda #11
	sta e_state
	stz e_xspeed
	stz e_timer
	stz e_damage
	stz e_frame
	PICTURE_CHANGED
	BITS_OFF BIT_SHOOTABLE
	BITS_ON BIT_STOPS_SHOTS
	HOLD_BY_SPEED			; it may have run over an edge, and falls yet
@rests:
	lda e_timer
	inc a
	sta e_timer
	cmp #SWORD_RESTS + 1
	bcc :+
	lda #20
	sta e_state
@to_ends_1:
	jmp @ends
:	and #7				; every 8th step: has it landed?
	bne @to_ends_1
	HOLD_BY_SPEED
	jmp @ends

; In the air, and a wall stops it, or stops it no more. X = state - 1
@wall_anew:
	cpx #32 - 1
	bcs @jumps_on
	sta e_sword_touch
	phx
	HOLD_UNLESS_STOPPED
	plx
	bra @jumps_on
; States 30 to 32, A = state - 1
@jumps:	tax
	lda e_touch
	and #TOUCH_LEFT | TOUCH_RIGHT
	cmp e_sword_touch
	bne @wall_anew
@jumps_on:
	txa
	cmp #31 - 1
	bcc @rises
	beq @strikes
	cmp #32 - 1
	bne @on
	lda e_timer
	inc a
	sta e_timer
	cmp #SWORD_RESTS + 1
	bcc @on
	lda #10
	sta e_state
	stz e_damage
@on:	jmp @ends
; State 30: near the top of its jump it lifts the sword, and hurts with 9
@rises:	cmp #30 - 1
	bne @on
	lda e_yspeed
	cmp #.loword(-SWORD_TOP + 1)
	bmi @on
	lda #31
	sta e_state
	stz e_animtimer
	lda #9
	sta e_damage
	lda #3
	sta e_frame
	PICTURE_CHANGED
	HOLD_UNLESS_STOPPED
	HOLD_ON HOLD_DOWN		; its speed is 0 just now when it has hit the ceiling, and it falls from here on
	jmp @ends
; State 31: it strikes until it is on the floor, where 32 waits for 30 steps
@strikes:
	lda e_animtimer
	inc a
	cmp #TIME(3)
	bcc :+
	lda #4
	sta e_frame
	PICTURE_CHANGED
	lda #0
:	sta e_animtimer
@lands:	bit e_touch
	bmi :+
	jmp @ends
:	lda #32
	sta e_state
	stz e_timer
	stz e_xspeed
	lda #3
	sta e_damage
	HOLD 0
	jmp @ends

; State 0
@first:	lda #1
	sta e_state
	stz e_damage
	BITS_OFF BIT_SHOOTABLE
	BITS_ON BIT_STOPS_SHOTS
	jmp @waits
@finish:
	.if STEPS <> 50
	lda e_type
	cmp #TYPE_BUTE_SWORD
	beq :+
	FLIES_NO_MORE
	NEXT_OBJECT
:	.endif
	FLIES_ENDS e_sword_rest_x, e_sword_rest_y
