; Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
;
; TYPES 93
; NAME chaco
; BANK 1
; Chaco (type 93), the Mimiga girl of Grasstown: she blinks, looks at Quote when he is near, and walks and sleeps when a script says so. The
; original's 0x439DC0. Where: Chaco's House, and a scene of the ending.
; States: 0 new, 1 stands, 2 eyes shut, 3 begins to walk, 4 walks, 10 sleeps. e_timer = steps with her eyes shut, or since the last "z".
.include "shared_people.inc"
CHACO_SHUT	= TIME(8)
CHACO_WALKS	= SPEED($200)
CHACO_PACE	= TIME(4)
CHACO_BREATH	= TIME(200)

	ROUTINE chaco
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
; Here A = the state less 1, and one less behind each dec
@other:	bmi @first
	dec a
	bne @walks
	EYES_OPEN 1, CHACO_SHUT, @open
@open:	NEXT_OBJECT
@first:	inc e_state
	stz e_frame
	stz e_animtimer
	PICTURE_CHANGED
	HOLD 0				; a script may have stopped the walk
	jmp @stands

; States 3 and 4: she walks to the side that she looks to until a script stops her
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
	bne @sleeps
@steps:	unless_tick @moves
	ANIMATE CHACO_PACE, 2, 5
@moves:	WALKS_AHEAD CHACO_WALKS
	NEXT_OBJECT
@sleeps:
	cmp #6				; state 10
	bne @done
	lda e_frame
	cmp #6
	beq @breathes
	lda #6
	sta e_frame
	PICTURE_CHANGED
	HOLD 0
@breathes:
	unless_tick @done
	lda e_timer
	inc a
	sta e_timer
	cmp #CHACO_BREATH + 1
	bmi @done
	stz e_timer
	NEW_HERE
	EFFECT EFFECT_SLEEPS
@done:	NEXT_OBJECT
