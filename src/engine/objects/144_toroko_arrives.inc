; Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
;
; TYPES 144
; NAME toroko_arrives
; BANK 1
; BETWEEN x=arrives_rest_x y=arrives_rest_y
; Toroko comes out of the teleporter (type 144): she appears from above and trembles, runs in the air until she lands, and falls over. The
; original's 0x444230. Sounds: 29 at the start, 23 landing. The script of the Sand Zone Storehouse makes her.
; States: 0 new, 1 appears, 2 falls, 4 lies on the floor; 10 to 12: stands and blinks, which no script of the game asks for. e_timer = steps in this
; state, e_xmark = the x where she stands.
; Its speeds are the original's own, and it is shown between two of its steps (shared_between.inc).
.include "shared_people.inc"
.include "shared_between.inc"
OWN_FIELDS
OWN "arrives_rest_x", 2
OWN "arrives_rest_y", 2
.include "shared_teleport.inc"
TOROKO_ARRIVES_FALL = POS($20)
TOROKO_ARRIVES_FASTEST = POS($5FF)
TOROKO_ARRIVES_COMES = TIME(64)
TOROKO_ARRIVES_SHUT = TIME(8)

	ROUTINE toroko_arrives
	FLIES_BEGINS e_arrives_rest_x, e_arrives_rest_y
	lda e_state
	dec a
	jeq @comes
	dec a
	jne @other
	ANIMATE TIME(2), 2, 3
@lands:	bit e_touch
	bpl @falls
	lda #4
	sta e_state
	stz e_timer
	lda #6
	sta e_frame
	PICTURE_CHANGED
	SOUND SOUND_LANDS
@falls:	FALLS_ON TOROKO_ARRIVES_FALL, TOROKO_ARRIVES_FASTEST, @finish

@comes:
	lda e_timer
	inc a
	sta e_timer
	cmp #TOROKO_ARRIVES_COMES
	jeq @is_there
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
@is_there:
	inc e_state
	stz e_timer
	CUT_ENDS
	jmp @falls

; Here A = the state less 2
@other:	cmp #.loword(-2)
	jeq @first
	cmp #11 - 2
	beq @stands
	cmp #12 - 2
	beq @closed
	cmp #10 - 2
	bne @falls_on			; no state of its own
	inc e_state
	stz e_frame
	stz e_animtimer
	PICTURE_CHANGED
@stands:
	CHANCE 120, 10, @shuts
@falls_on:
	jmp @falls
@shuts:	EYES_SHUT 12
	jmp @falls
@closed:
	stz e_own_10			; nothing is cut in any state but 1
	EYES_OPEN 11, TOROKO_ARRIVES_SHUT, @falls_on
	jmp @falls
@first:	inc e_state
	stz e_frame
	stz e_animtimer
	lda e_x
	sta e_xmark
	lda e_x + 2
	sta e_xmark + 2
	HIDE
	SOUND SOUND_TELEPORT
	jmp @comes
@finish:	FLIES_ENDS e_arrives_rest_x, e_arrives_rest_y
