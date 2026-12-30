; Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
;
; TYPES 278
; NAME little_family
; BANK 1
; Father, mother and child of the Little House outside the island (type 278, room 69; the father also stands in the Graveyard, room 16): they stand, blink
; and walk a little. The original's 0x45D930. The event says who it is: 200 has the pictures 0 and 1, 210 the next two, everybody else the last two.
; States: 0 begins to stand, 1 stands, 2 blinks, 10 sets out, 11 walks. e_timer = steps with shut eyes, or of the walk; e_animtimer = steps with this
; picture of the walk.
.include "shared_far.inc"
.include "shared_chance.inc"
.include "shared_people.inc"
.include "shared_moves.inc"
OWN_FIELDS
OWN "family_who", 2			; its first picture + 1; 0: not known yet
FAMILY_FALL	= ACCEL($20)
FAMILY_FASTEST	= SPEED($5FF)
FAMILY_WALK	= SPEED($100)
FAMILY_BLINKS	= TIME(8)
FAMILY_STEP	= TIME(4)
FAMILY_WALKS	= TIME(32)

; It shows the first picture of its two, with the open eyes; with `other` the second one: the eyes shut, a foot ahead. Changes A
.macro FAMILY_SHOWS other
	lda e_family_who
	.ifblank other
	dec a
	.endif
	sta e_frame
	PICTURE_CHANGED
.endmacro

	ROUTINE little_family
	ldx e_family_who
	jeq @who
@known:	lda e_state
	dec a
	jne @other
@stands:
	UNLESS_TICK_FAR @falls
	RANDOM_IS 61, 1, @blinks
@draws:	RANDOM_IS 61, 1, @sets_out	; drawn in any case, and it wins
	bra @falls
; 2 follows: it shuts its eyes
@blinks:
	lda #2
	sta e_state
	stz e_timer
	FAMILY_SHOWS other
	jmp @draws
; 10 follows: it will walk
@sets_out:
	lda #10
	sta e_state
	stz e_timer
	FAMILY_SHOWS other
@falls:	FALLS_ON FAMILY_FALL, FAMILY_FASTEST

; Its very first step, in any state: who it is, by the number of its event. The picture that it has keeps its place among the two
@who:	ldx #0 + 1
	lda e_event
	cmp #200
	beq :+
	ldx #2 + 1
	cmp #210
	beq :+
	ldx #4 + 1
:	stx e_family_who
	lda e_frame
	and #1
	clc
	adc e_family_who
	dec a
	sta e_frame
	PICTURE_CHANGED
	jmp @known

; A = e_state - 1, any but 0
@other:	bmi @first
	cmp #11 - 1
	beq @walks
	cmp #10 - 1
	beq @will_walk
	dec a
	bne @to_falls
	unless_tick @to_falls		; 2: its eyes are shut
	lda e_timer
	inc a
	sta e_timer
	cmp #FAMILY_BLINKS + 1
	bcc @to_falls
	dec e_state
	FAMILY_SHOWS
@to_falls:
	jmp @falls
@first:	inc e_state
	FAMILY_SHOWS
	stz e_animtimer
	stz e_xspeed
	HOLD_FALLING
	jmp @stands

; State 10: which way, and how long. The counter begins somewhere up to 16, so the walk takes 17 to 33 steps
@will_walk:
	inc e_state
	lda #16 + 1
	jsr random_below
	sta e_timer
	stz e_animtimer
	FAMILY_SHOWS
	HOLD_FALLING HOLD_ACROSS
	lda #9 + 1
	jsr random_below
	and #1				; odd: to the left
	sta e_dir
; State 11: a wall turns it round
@walks:	lda e_dir
	cmp #DIR_LEFT
	bne @right
	bit e_touch			; bit 14: a wall on the left
	bvc @goes_on
	stz e_dir
	bra @turned
@right:	lda e_touch
	lsr a				; bit 0: a wall on the right
	bcc @goes_on
	lda #DIR_LEFT
	sta e_dir
@turned:
	PICTURE_CHANGED
@goes_on:
	AHEAD FAMILY_WALK
	sta e_xspeed
	unless_tick @falls_too
	lda e_animtimer
	inc a
	cmp #FAMILY_STEP + 1
	bcc @same
	lda e_frame			; the other one of its two
	eor #1
	sta e_frame
	PICTURE_CHANGED
	lda #0
@same:	sta e_animtimer
	lda e_timer
	inc a
	sta e_timer
	cmp #FAMILY_WALKS + 1
	bcc @falls_too
	stz e_state
@falls_too:
	jmp @falls
