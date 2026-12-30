; Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
;
; TYPES 74
; NAME jack
; BANK 1
; Jack, a Mimiga (type 74): he stands and blinks, and walks when a script says so. In Mimiga Village, in Arthur's House, in the Assembly Hall and in
; Jail No. 1. The original's 0x436180.
; States: 0 new, 1 standing, 2 eyes shut, 8 begins to walk, 9 walks. e_timer = steps with his eyes shut.
.include "shared_people.inc"
JACK_FALL	= ACCEL($40)
JACK_FASTEST	= SPEED($5FF)
JACK_LIMIT	= SPEED($400)
JACK_WALKS	= SPEED($200)
JACK_PACE	= TIME(4)
JACK_SHUT	= TIME(8)

	ROUTINE jack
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
@sets_out:
	inc e_state
	lda #2
	sta e_frame
	stz e_animtimer
	PICTURE_CHANGED
	HOLD_FALLING HOLD_ACROSS
@walks:	unless_tick @moves
	ANIMATE JACK_PACE, 2, 5
@moves:	AHEAD JACK_WALKS
	sta e_xspeed
@falls:	LIMIT e_xspeed, JACK_LIMIT
	FALLS_ON JACK_FALL, JACK_FASTEST

@other:	bmi @first
	dec a
	beq @closed
	cmp #9 - 2
	beq @walking
	cmp #8 - 2
	beq @setting_out
	jmp @falls			; no state of its own
@walking:
	jmp @walks
@setting_out:
	jmp @sets_out
@closed:
	EYES_OPEN 1, JACK_SHUT, @still
@still:	jmp @rests
@first:	inc e_state
	stz e_frame
	stz e_animtimer
	PICTURE_CHANGED
	stz e_xspeed
	HOLD_FALLING
	jmp @stands
