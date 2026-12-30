; Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
;
; TYPES 228
; NAME droll_guard
; BANK 1
; The Droll that guards (type 228, room 60): he breathes, looks at Quote, and jumps at him when a script says so. The original's 0x452D60.
; States: 0 the first step, 1 on his feet, 2 breathes, 10 bends his knees, 11 until he jumps, 12 in the air, 13 landed. e_timer = steps in this state.
.include "shared_people.inc"
GUARD_FALL	= ACCEL($40)
GUARD_FASTEST	= SPEED($5FF)
GUARD_BREATH	= TIME(50)
GUARD_BENDS	= TIME(10)
GUARD_STAYS	= TIME(10)
GUARD_UP	= LAUNCH_600_40
GUARD_ACROSS	= SPEED($200)

; A = A / 2, rounded to 0. The flags are those of A. At 60 steps (1/2)^(5/6) of it, 0.561: 9/16, and w_1 changes
.macro GUARD_BRAKES
	.local @left, @done
	bmi @left
	.if STEPS = 50
	lsr a
	bra @done
@left:	inc a
	beq @done			; -1
	sec
	ror a
	.else
	sta w_1
	asl a
	asl a
	asl a
	adc w_1				; carry is clear
	lsr a
	lsr a
	lsr a
	lsr a
	bra @done
@left:	eor #$FFFF
	inc a
	sta w_1
	asl a
	asl a
	asl a
	adc w_1
	lsr a
	lsr a
	lsr a
	lsr a
	eor #$FFFF
	inc a
	.endif
@done:
.endmacro

	ROUTINE droll_guard
	lda e_state
	cmp #2
	jne @other
; State 2: two pictures in turn
@breathes:
	unless_tick @looks
	lda e_animtimer
	inc a
	cmp #GUARD_BREATH + 1
	bcs @breath
	sta e_animtimer
	lda e_frame
	cmp #2
	bcs @first_picture
@looks:	FACE_PLAYER
	IF_RESTS @falls
	NEXT_OBJECT
@breath:
	stz e_animtimer
	lda e_frame
	inc a
	cmp #2
	bcc @shows
@first_picture:
	lda #0
@shows:	sta e_frame
	PICTURE_CHANGED
	bra @looks
@falls:	FALLS_ON GUARD_FALL, GUARD_FASTEST

@other:	jcc @first
	cmp #12
	beq @in_air
	cmp #11
	beq @bends
	cmp #13
	beq @landed
	cmp #10
	jne @falls			; no state of its own
; State 10 and 11: he bends his knees, and after 10 steps he jumps to where he looks
	inc e_state
	stz e_timer
	lda #2
	sta e_frame
	PICTURE_CHANGED
@bends:	unless_tick @on
	lda e_timer
	inc a
	sta e_timer
	cmp #GUARD_BENDS + 1
	bmi @on
	inc e_state
	lda #3
	sta e_frame
	PICTURE_CHANGED
	lda #.loword(-GUARD_UP)
	sta e_yspeed
	AHEAD GUARD_ACROSS
	sta e_xspeed
	HOLD HOLD_ACROSS | HOLD_DOWN
@on:	jmp @falls
; State 12
@in_air:
	bit e_touch
	bpl @on
	inc e_state
	stz e_timer
	lda #2
	sta e_frame
	PICTURE_CHANGED
	bra @on
@landed:
	lda e_xspeed			; half of it is left in each step of 50
	beq @slid
	GUARD_BRAKES
	sta e_xspeed
@slid:	unless_tick @on
	lda e_timer
	inc a
	sta e_timer
	cmp #GUARD_STAYS + 1
	bmi @on
	lda #1
	sta e_state
	bra @on

; State 0: the map holds him 8 pixels too low. State 1 lasts one step
@first:	lda e_state
	beq @new
	dec a
	bne @on				; no state of its own
	bra @stands
@new:	inc e_state
	lda e_y
	sec
	sbc #8 * PIXEL
	sta e_y
	bcs @stands
	dec e_y + 2
@stands:
	inc e_state			; on his feet again
	stz e_frame
	PICTURE_CHANGED
	stz e_xspeed
	HOLD 0
	jmp @breathes
