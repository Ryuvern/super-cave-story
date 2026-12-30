; Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
;
; TYPES 280
; NAME sue_arrives
; BANK 1
; BETWEEN x=arrives_rest_x y=arrives_rest_y
; Sue comes out of the teleporter (type 280), made by the script of the Black Space (room 68), before the fight with the Undead Core: she appears from above
; and trembles, falls, and lies on the floor. The original's 0x45E110. Pictures: 9 falls, 11 lies.
; Sounds: 29 at the start, 23 landing. States: 0 new, 1 appears, 2 falls, 4 lies there. e_timer = steps in this state, e_xmark = the x where she stands.
; Its speeds are the original's own, and it is shown between two of its steps (shared_between.inc).
.include "shared_people.inc"
.include "shared_between.inc"
OWN_FIELDS
OWN "arrives_rest_x", 2
OWN "arrives_rest_y", 2
.include "shared_teleport.inc"
SUE_ARRIVES_FALL = POS($20)
SUE_ARRIVES_FASTEST = POS($5FF)
SUE_ARRIVES_COMES = TIME(64)
SUE_ARRIVES_BESIDE = POS($C00)

	ROUTINE sue_arrives
	FLIES_BEGINS e_arrives_rest_x, e_arrives_rest_y
	lda e_state
	dec a
	jeq @comes
	jmi @first
	dec a
	bne @falls			; 4: she lies there
	SHOWS_PICTURE 9
	bit e_touch
	bpl @falls
	lda #4
	sta e_state
	stz e_timer
	lda #11
	sta e_frame
	PICTURE_CHANGED
	SOUND SOUND_LANDS
@falls:	FALLS_ON SUE_ARRIVES_FALL, SUE_ARRIVES_FASTEST, @finish

; State 1: a row more of her picture in each fourth step, and in two of four steps she stands a pixel further right
@comes:
	lda e_timer
	inc a
	sta e_timer
	cmp #SUE_ARRIVES_COMES
	beq @is_there
	CUT_IS_A 2, still
	lda e_timer			; two steps here, two a pixel further right
	and #2
	eor #2
	xba
	clc
	adc e_xmark
	sta e_x
	lda e_xmark + 2
	adc #0
	sta e_x + 2
@on:	.if STEPS = 50
	NEXT_OBJECT
	.else
	jmp walls_later			; what is beside it pushes it in each step, as in the original
	.endif
; All of her is seen: she falls
@is_there:
	inc e_state
	stz e_timer
	CUT_ENDS
	jmp @falls

; State 0: 6 pixels further right, and nothing of her is seen
@first:	inc e_state
	lda #9
	sta e_frame
	stz e_animtimer
	lda e_x
	clc
	adc #SUE_ARRIVES_BESIDE
	sta e_x
	sta e_xmark
	lda e_x + 2
	adc #0
	sta e_x + 2
	sta e_xmark + 2
	HIDE
	SOUND SOUND_TELEPORT
	jmp @comes
@finish:	FLIES_ENDS e_arrives_rest_x, e_arrives_rest_y
