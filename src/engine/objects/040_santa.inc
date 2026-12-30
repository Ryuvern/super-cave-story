; Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
;
; TYPES 40
; NAME santa
; BANK 1
; Santa (type 40), in Grasstown, in his house and in the ending: he blinks, looks at Quote when he is near, and walks when a script says so.
; The original's 0x42D9F0.
; States: 0 new, 1 standing, 2 eyes shut, 3 begins to walk, 4 walks, 5 shows his back. e_timer = steps with his eyes shut.
.include "shared_people.inc"
SANTA_SHUT	= TIME(8)
SANTA_WALKS	= SPEED($200)
SANTA_PACE	= TIME(4)

	ROUTINE santa
	lda e_state
	dec a
	beq @stands
	jmp @other
@shuts:	EYES_SHUT 2
	jmp @looks
@stands:
	unless_tick @looks
	CHANCE 120, 10, @shuts
@looks:	LOOKS_WHEN_NEAR
@other:	bmi @first
	dec a
	bne @walks
	EYES_OPEN 1, SANTA_SHUT, @open
@open:	NEXT_OBJECT
@first:	inc e_state
	stz e_frame
	stz e_animtimer
	PICTURE_CHANGED
	HOLD 0				; a script may have stopped the walk
	jmp @stands

; A = e_state - 2, and each question takes 1 more from it: state 3 begins his walk, 4 is the walk, 5 shows his back
@walks:	dec a
	bne @walking
	lda #4
	sta e_state
	lda #2
	sta e_frame
	stz e_animtimer
	PICTURE_CHANGED
	HOLD HOLD_ACROSS
	bra @steps
@walking:
	dec a
	bne @turned
@steps:	unless_tick @moves
	ANIMATE SANTA_PACE, 2, 5
@moves:	WALKS_AHEAD SANTA_WALKS
	NEXT_OBJECT
@turned:
	dec a
	bne @done
	lda e_frame
	cmp #6
	beq @done
	lda #6				; his back
	sta e_frame
	PICTURE_CHANGED
	HOLD 0
@done:	NEXT_OBJECT
