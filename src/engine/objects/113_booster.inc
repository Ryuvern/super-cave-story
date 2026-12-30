; Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
;
; TYPES 113
; NAME booster
; BANK 1
; Professor Booster (type 113): he blinks, walks when a script says so, and comes out of the teleporter. The original's 0x43D320. Sound: 29. Where:
; Arthur's House, Grasstown, the Shelter, and a scene of the ending.
; States: 0 new, 1 standing, 2 eyes shut, 3 begins to walk, 4 walks, 5 his back; 30 into the teleporter, 31 appears, 32 waits, 33 drops, 34 is there.
; e_timer = steps in this state.
; In the teleporter his hit box reaches 16 pixels below his middle, so the floor holds him 8 pixels higher.
; The original moves him in state 4 without a speed. Here the walk is his speed, so that FALL knows that he moves; no other state uses it.
.include "shared_people.inc"
.include "shared_teleport.inc"
BOOSTER_PULL	= ACCEL($40)		; without a limit
BOOSTER_WALKS	= SPEED($200)
BOOSTER_PACE	= TIME(4)
BOOSTER_SHUT	= TIME(8)
BOOSTER_COMES	= TIME(64)
BOOSTER_WAITS	= TIME(20)

; BOOSTER_REACHES: his hit box, so many pixels below his middle
; Changes: A, X, Y, t_*.
.macro BOOSTER_REACHES bottom
	lda #6
	sta t_1
	sta t_2
	lda #5
	sta t_3
	lda #bottom
	sta t_4
	THIS_HANDLE
	jsr object_hit_box
.endmacro

	ROUTINE booster
	lda e_state
	dec a
	bne @to_other
@stands:
	unless_tick @rests
	CHANCE 120, 10, @shuts
@rests:	IF_RESTS @falls
	NEXT_OBJECT
@to_other:
	jmp @other
@shuts:	EYES_SHUT 2
	bra @rests
@walks:	unless_tick @moves
	ANIMATE BOOSTER_PACE, 2, 5
@moves:	AHEAD BOOSTER_WALKS
	sta e_xspeed
@falls:	FALLS_ON BOOSTER_PULL
@slower:
	jmp @falls
@comes:	unless_tick @slower
	lda e_timer
	inc a
	sta e_timer
	cmp #BOOSTER_COMES
	beq @is_there
	CUT_IS_A 2
	jmp @falls
@is_there:
	lda #32
	sta e_state
	stz e_timer
	CUT_ENDS
	jmp @falls

; Here A = the state less 1, and one less behind each dec
@other:	jmi @first
	dec a
	beq @closed
	dec a
	beq @sets_out
	dec a
	jeq @walks
	dec a
	beq @back
	cmp #31 - 5
	jeq @comes
	cmp #32 - 5
	beq @waits
	cmp #33 - 5
	jeq @drops
	cmp #30 - 5
	jeq @teleports
	jmp @rests			; 34, and no state of its own
@closed:
	EYES_OPEN 1, BOOSTER_SHUT, @still
@still:	jmp @rests
@sets_out:
	inc e_state
	lda #2
	sta e_frame
	stz e_animtimer
	PICTURE_CHANGED
	HOLD_FALLING HOLD_ACROSS
	jmp @walks
@back:	lda e_frame
	cmp #6
	beq @still
	lda #6
	sta e_frame
	PICTURE_CHANGED
	stz e_xspeed
	HOLD_FALLING
	bra @still
@waits:	unless_tick @still
	lda e_timer
	inc a
	sta e_timer
	cmp #BOOSTER_WAITS + 1
	bmi @still
	inc e_state
	lda #1
	sta e_frame
	PICTURE_CHANGED
	BOOSTER_REACHES 8
	jmp @falls
; State 33: until he lands
@drops:	bit e_touch
	jpl @still
	inc e_state
	stz e_timer
	stz e_frame
	PICTURE_CHANGED
	jmp @falls
@teleports:
	inc e_state
	stz e_frame
	stz e_animtimer
	stz e_xspeed
	FALLS_NO_MORE
	BOOSTER_REACHES 16
	lda e_x				; into the middle of the teleporter
	sec
	sbc #16 * PIXEL
	sta e_x
	bcs :+
	dec e_x + 2
:	lda e_y
	clc
	adc #8 * PIXEL
	sta e_y
	bcc :+
	inc e_y + 2
:	HIDE
	SOUND SOUND_TELEPORT
	jmp @comes
@first:	inc e_state
	stz e_frame
	stz e_animtimer
	PICTURE_CHANGED
	stz e_xspeed
	HOLD_FALLING
	jmp @stands
