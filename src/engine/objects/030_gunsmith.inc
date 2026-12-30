; Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
;
; TYPES 30
; NAME gunsmith
; BANK 1
; The hermit, a gunsmith (type 30), in his room beside the First Cave. The room has two of him, and the game's flags say which one is there.
; Looking left he is awake and blinks; looking right he sleeps on the floor and breathes a "z" every 101 steps. He never
; moves. The original's 0x42C320.
; Awake: state 1 eyes open, 2 shut. e_timer = steps since they were shut, or since the last "z".
; Asleep the picture is 0 as well: his sprite has one to the right.
.include "shared_people.inc"
GUNSMITH_SHUT	= TIME(8)
GUNSMITH_BREATH	= TIME(100)
GUNSMITH_FLOOR	= POS($2000)
GUNSMITH_MOUTH	= -POS($400)

	ROUTINE gunsmith
	lda e_dir
	cmp #DIR_LEFT
	beq @to_awake
	lda e_state
	beq @lies_down
@breathes:
	unless_tick @end
	lda e_timer
	inc a
	cmp #GUNSMITH_BREATH + 1
	bpl @breath
	sta e_timer
@end:	NEXT_OBJECT
@to_awake:
	jmp @awake
@breath:
	stz e_timer
	NEW_BESIDE 0, GUNSMITH_MOUTH
	EFFECT EFFECT_SLEEPS
	NEXT_OBJECT
; The one who sleeps: the map has him a tile too high
@lies_down:
	inc e_state
	stz e_frame
	PICTURE_CHANGED
	lda e_y
	clc
	adc #GUNSMITH_FLOOR
	sta e_y
	bcc @breathes
	inc e_y + 2
	bra @breathes

@awake:	lda e_state
	dec a
	bne @other
@stands:
	unless_tick @closed
	CHANCE 120, 10, @shuts
@closed:
	NEXT_OBJECT
@shuts:	EYES_SHUT 2
	NEXT_OBJECT
@other:	bmi @first
	dec a
	bne @closed			; no state of its own
	EYES_OPEN 1, GUNSMITH_SHUT, @closed
	NEXT_OBJECT
@first:	inc e_state
	stz e_frame
	PICTURE_CHANGED
	jmp @stands
