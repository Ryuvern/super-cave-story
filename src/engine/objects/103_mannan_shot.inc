; Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
;
; TYPES 103
; NAME mannan_shot
; BANK 1
; BETWEEN x=mannan_shot_rest_x
; What a mannan (35) throws (type 103): it flies faster and faster straight on, through walls, for 100 steps. The original's 0x43B5F0.
; Sound: 46 every fourth step. e_timer = steps it has lived.
; Its speed is the original's own, and it is shown between two of its steps (shared_between.inc).
.include "shared_long.inc"
.include "shared_between.inc"
OWN_FIELDS
OWN "mannan_shot_rest_x", 2
MANNAN_SHOT_LIVES = TIME(100)
.assert MANNAN_SHOT_LIVES .mod 4 = 0, error, "it ends in a step that sounds"
MANNAN_SHOT_PUSH = POS($20)

; MANNAN_SHOT_LEFT, MANNAN_SHOT_RIGHT: faster to the left by `push`, and on
; Both end the routine.
.macro MANNAN_SHOT_LEFT push
	lda e_xspeed
	sec
	sbc #push
	sta e_xspeed
	clc
	adc e_x
	sta e_x
	bcs :+
	dec e_x + 2
:	BETWEEN_ENDS e_mannan_shot_rest_x
.endmacro
.macro MANNAN_SHOT_RIGHT push
	lda e_xspeed
	clc
	adc #push
	sta e_xspeed
	clc
	adc e_x
	sta e_x
	bcc :+
	inc e_x + 2
:	BETWEEN_ENDS e_mannan_shot_rest_x
.endmacro

	ROUTINE mannan_shot
	BETWEEN_BEGINS e_mannan_shot_rest_x
	lda e_state
	jeq @first
@flies:
	lda e_timer
	inc a
	sta e_timer
	and #3
	dec a
	jeq @sounds
@turns:	lda e_frame			; three pictures, a new one in each step
	inc a
	cmp #3
	bcc :+
	lda #0
:	sta e_frame
	asl a				; PICTURE_IS_A, but it asks for the direction only once for the picture and the flight
	asl a
	adc e_pics
	ldx e_dir
	dex				; DIR_LEFT
	jne @right
	inc a
	inc a
	sta e_pic
	MANNAN_SHOT_LEFT MANNAN_SHOT_PUSH
@right:	sta e_pic
	MANNAN_SHOT_RIGHT MANNAN_SHOT_PUSH
@first:	inc e_state
	HOLD HOLD_ACROSS
	jmp @flies
@sounds:
	SOUND SOUND_FLYING_SHOT
	lda e_timer			; its last step is one that sounds: 100 can be divided by four
	cmp #MANNAN_SHOT_LIVES + 1
	jmi @turns
	OBJECT_ENDS
