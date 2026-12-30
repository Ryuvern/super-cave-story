; Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
;
; TYPES 226
; NAME kanpachi
; BANK 1
; Kanpachi (type 226, room 59): he stands and blinks, walks to the right, and goes through the door. The original's 0x452A50. Scripts give him the
; states 10 and 20.
; States: 0 the first step, 1 standing, 2 eyes shut, 10 begins to walk, 11 walks, 20 in the door, seen from behind. e_timer = steps with his eyes
; shut.
.include "shared_people.inc"
KANPACHI_FALL	= ACCEL($20)
KANPACHI_FASTEST = SPEED($5FF)
KANPACHI_WALKS	= SPEED($200)
KANPACHI_PACE	= TIME(4)
KANPACHI_SHUT	= TIME(8)

	ROUTINE kanpachi
	lda e_state
	dec a
	bne @to_other
@stands:
	unless_tick @rests
	CHANCE 60, 1, @shuts
@rests:	IF_RESTS @falls
	NEXT_OBJECT
@to_other:
	jmp @other
@shuts:	EYES_SHUT 2
	bra @rests
; State 10 and 11
@sets_out:
	inc e_state
	lda #2
	sta e_frame
	stz e_animtimer
	PICTURE_CHANGED
	HOLD_FALLING HOLD_ACROSS
@walks:	lda #KANPACHI_WALKS
	sta e_xspeed
	unless_tick @falls
	ANIMATE KANPACHI_PACE, 2, 5
@falls:	FALLS_ON KANPACHI_FALL, KANPACHI_FASTEST

@other:	bmi @first
	dec a
	beq @closed
	cmp #11 - 2
	beq @walking
	cmp #10 - 2
	beq @setting_out
	cmp #20 - 2
	bne @none			; no state of its own
; State 20
	lda e_frame
	cmp #6
	beq @still
	lda #6
	sta e_frame
	PICTURE_CHANGED
	stz e_xspeed
	HOLD_FALLING
	bra @still
@walking:
	jmp @walks
@setting_out:
	jmp @sets_out
@none:	jmp @falls
@closed:
	EYES_OPEN 1, KANPACHI_SHUT, @still
@still:	jmp @rests
@first:	inc e_state
	stz e_frame
	stz e_animtimer
	PICTURE_CHANGED
	stz e_xspeed
	HOLD_FALLING
	jmp @stands
