; Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
;
; TYPES 173
; NAME gaudi_armored
; BANK 4
; BETWEEN x=armor_rest_x y=armor_rest_y
; Armored gaudi (type 173): it hops to and fro around its place; every third time it jumps high and throws two shots (174) at Quote. The original's
; 0x449D70. Where: Labyrinth W and M.
; States: 0 new, 1 stands, 10 bends, 20 hops, 25 jumps high, 30 slides to a stop. e_xmark = its place, e_timer = steps in this state, e_timer2 = its
; hops since the last high jump.
; Its speeds are the original's own, and it is shown between two of its steps (shared_between.inc).
.include "shared_far.inc"
.include "shared_between.inc"
OWN_FIELDS
OWN "armor_rest_x", 2
OWN "armor_rest_y", 2
.include "shared_moves.inc"
.include "shared_gaudi.inc"
.include "shared_curly.inc"
.include "shared_held.inc"		; FELL_BY
ARMORED_FALL	= POS($33)
ARMORED_FASTEST	= POS($5FF)
ARMORED_HOPS	= POS($200)
ARMORED_DRIFTS	= POS($80)
ARMORED_THROWS	= SPEED($600)
ARMORED_SEES_X	= POS($18000)
ARMORED_SEES_Y	= POS($14000)
ARMORED_BEGINS	= TIME(5)

	ROUTINE gaudi_armored
	FLIES_BEGINS e_armor_rest_x, e_armor_rest_y
	GAUDI_SLEEPS LOOKS, walls_later	; the original tests them asleep, too: what touched it in its last step is not there any more when it wakes
	lda e_state
	dec a
	FAR_BNE @others
@stands:
	lda e_xspeed			; what is left of its sliding
	FAR_BNE @stops
@stopped:
	lda e_timer
	cmp #ARMORED_BEGINS
	bcc @waits
	WITHIN e_x, p_x, ARMORED_SEES_X, @falls
	WITHIN e_y, p_y, ARMORED_SEES_Y, @falls
	lda #10
	sta e_state
	stz e_timer
	lda #1
	sta e_frame
	PICTURE_CHANGED
	bra @falls
@waits:
	inc e_timer
@falls:	FALL_HOLDS ARMORED_FALL, ARMORED_FASTEST
	lda e_xspeed
	beq :+
	MOVE_BY_A e_x
:	lda e_hp
	cmp #GAUDI_LIFE
	bmi @beaten
	jmp @finish
@stops:	stz e_xspeed
	HOLD_BY_SPEED
	jmp @stopped
@beaten:
	GAUDI_BEATEN
	NEW_HERE
	THIS_HANDLE
	FELL_BY				; behind its fall, as in the original
	clc
	adc new_y
	sta new_y
	bcc :+
	inc new_y + 2
:	lda #0				; two clouds in one place
	ldx #2
	CALL_NEAR smoke_right
	FLIES_NO_MORE
	NEXT_OBJECT

@others:				; A = the state less 1
	cmp #20 - 1
	beq @hops
	cmp #30 - 1
	beq @slides
	cmp #10 - 1
	FAR_BEQ @bends
	cmp #25 - 1
	beq @flies
	cmp #0
	bpl @falls_on			; no state of its own
	lda e_x
	sta e_xmark
	lda e_x + 2
	sta e_xmark + 2
	stz e_frame
	PICTURE_CHANGED
	inc e_state
	jmp @stands

@hops:
	inc e_timer
:	bit e_touch
	bmi @lands
@falls_on:
	jmp @falls
@flies:	jmp @high

@slides:
	SLIDES SLIDES_7_LOSES_50, SLIDES_7_ROUNDS_50
	lda e_timer
	inc a
	sta e_timer
	cmp #TIME(3) + 1
	bmi @falls_on
	stz e_frame
	PICTURE_CHANGED
	stz e_timer
	lda #1
	sta e_state
	bra @falls_on

@lands:	lda #1
	sta e_frame
	PICTURE_CHANGED
	lda #30
	sta e_state
	stz e_timer
	SOUND SOUND_LANDS
	jmp @falls

@bends:
	lda e_timer
	inc a
	sta e_timer
	cmp #TIME(3) + 1
	FAR_BMI @falls
	SOUND SOUND_ENEMY_JUMPS
	lda #2
	sta e_frame
	PICTURE_CHANGED
	lda e_timer2
	inc a
	sta e_timer2
	cmp #3
	beq @jumps
	lda #20
	sta e_state
	lda #.loword(-POS($200))
	ldy #ARMORED_HOPS
	bra @up
@jumps:	stz e_timer2
	stz e_timer
	lda #25
	sta e_state
	lda #.loword(-POS($600))
	ldy #ARMORED_DRIFTS
@up:	sta e_yspeed			; always back towards its place
	lda e_x
	cmp e_xmark
	lda e_x + 2
	sbc e_xmark + 2
	bmi :+
	tya
	eor #$FFFF
	inc a
	tay
:	sty e_xspeed
	HOLD HOLD_ACROSS | HOLD_DOWN
	jmp @falls

; State 25: a shot in its steps 30 and 40
@high:
	lda e_timer
	inc a
	sta e_timer
	cmp #TIME(30)
	bmi @comes_down
	beq @throws
	cmp #TIME(40)
	beq @throws
	cmp #TIME(35)
	beq @lowers
	cmp #TIME(45)
	bne @comes_down
@lowers:
	lda #2
	sta e_frame
	PICTURE_CHANGED
@comes_down:
	bit e_touch
	FAR_BMI @lands
	jmp @falls

; A shot at him, up to 6 parts of 256 beside the way to his middle
@throws:
	NEW_HERE
	jsr angle_to_player
	sta o_1
	lda #13				; random(-6, 6)
	jsr random_below
	sec
	sbc #6
	clc
	adc o_1
	sta o_1
	ldx #ARMORED_THROWS
	stx w_1
	jsr cosine_times
	sta new_xspeed
	lda o_1
	jsr sine_times
	sta new_yspeed
	stz new_parent
	lda #DIR_LEFT
	sta new_dir
	MAKE TYPE_GAUDI_ARMORED_SHOT
	bcs :+
	lda #2				; the first of its pictures, backwards
	sta f:RECORDS + r_frame,x
:	SOUND SOUND_ENERGY_SHOT
	lda #3
	sta e_frame
	PICTURE_CHANGED
	CURLY_AIMS_HERE curly_time, curly_x, curly_y	; Curly shoots at it for a while
	jmp @comes_down
@finish:	FLIES_ENDS e_armor_rest_x, e_armor_rest_y
