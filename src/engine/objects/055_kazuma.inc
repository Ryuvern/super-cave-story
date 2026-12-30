; Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
;
; TYPES 55
; NAME kazuma
; BANK 1
; Kazuma, Sue's brother (type 55): he stands and walks. In the Shelter, in Grasstown, on the Outer Wall, in Arthur's House,
; in Egg No. 00 and in the ending.
; The original's 0x430EB0.
; States: 0 new, 1 standing (he does not blink), 3 begins to walk, 4 walks, 5 shows his back; in every other one he only falls.
; NXEngine's pictures 1 to 6 are the original's 0 to 5.
; The original moves him in state 4 without a speed. Here the walk is his speed, so that FALL knows that he moves; no other state uses it.
.include "shared_people.inc"
KAZUMA_FALL	= ACCEL($20)
KAZUMA_FASTEST	= SPEED($5FF)
KAZUMA_WALKS	= SPEED($200)
KAZUMA_PACE	= TIME(4)

	ROUTINE kazuma
	lda e_state
	dec a
	beq @stands
	jmp @other
@stands:
	IF_RESTS @falls
	NEXT_OBJECT
@walks:	unless_tick @moves
	ANIMATE KAZUMA_PACE, 2, 5
@moves:	AHEAD KAZUMA_WALKS
	sta e_xspeed
@falls:	FALLS_ON KAZUMA_FALL, KAZUMA_FASTEST

@other:	bmi @first
	dec a
	dec a
	beq @sets_out
	dec a
	beq @walking
	dec a
	bne @none			; no state of its own
	lda e_frame
	cmp #6
	beq @back
	lda #6				; his back
	bra @stops
@walking:
	jmp @walks
@none:	jmp @falls
@back:	jmp @stands
@sets_out:
	inc e_state
	lda #2
	sta e_frame
	stz e_animtimer
	PICTURE_CHANGED
	HOLD_FALLING HOLD_ACROSS
	jmp @walks
@first:	lda #1
	sta e_state
	stz e_animtimer
@stops:	sta e_frame
	PICTURE_CHANGED
	stz e_xspeed
	HOLD_FALLING
	jmp @stands
