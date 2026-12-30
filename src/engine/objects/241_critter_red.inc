; Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
;
; TYPES 241
; NAME critter_red
; BANK 1
; BETWEEN x=red_rest_x y=red_rest_y
; Critter, red (type 241), of the Last Cave (rooms 63 and 67): it looks at the player, gets up when he comes near, and jumps at him. It sees farther
; than the green one (5), jumps wider and falls faster, and it jumps at somebody far below without getting up. The original's 0x455370.
; States: 0 its first step, 1 waits, 2 bends its knees, 3 jumps. Pictures: 0 sits, 1 at attention, 2 in the air.
; 005_critter_green.inc and 203_critter_aqua.inc are built the same way.
; Sounds: 30 jump, 23 landing. e_timer = steps in this state; it stops at 8 while the critter waits.
; Its speeds are the original's own, and it is shown between two of its steps (shared_between.inc).
.include "shared_wall.inc"
.include "shared_between.inc"
OWN_FIELDS
OWN "held_by_wall", 2			; e_own: shared_wall.inc
OWN "red_rest_x", 2
OWN "red_rest_y", 2
RED_CRITTER_FALL	= POS($55)
RED_CRITTER_FASTEST	= POS($5FF)
RED_CRITTER_SIDEWAYS	= POS($200)
RED_CRITTER_LAUNCH	= POS($5FF)
RED_CRITTER_LOOKS	= TIME(8)
RED_CRITTER_SINKS	= POS($600)
RED_CRITTER_SEES_X	= POS($12000)
RED_CRITTER_SEES_Y	= POS($A000)
RED_CRITTER_JUMPS_X	= POS($C000)
RED_CRITTER_JUMPS_UP	= POS($A000)		; he is above it
RED_CRITTER_JUMPS_DOWN = POS($C000)		; he is below it

	ROUTINE critter_red
	FLIES_BEGINS e_red_rest_x, e_red_rest_y
	lda e_state
	dec a
	bne @to_other
; State 1. It looks at him and asks how far away he is across
@waits:	lda e_x + 1			; how far it is to his right, from the second byte on
	sec
	sbc p_x + 1
	bmi @right
	beq @same_x
@left:	ldx e_dir
	dex				; DIR_LEFT
	bne @turns_left
@looks_left:
	cmp #.loword(RED_CRITTER_SEES_X / 256)
	bcc @to_near
	beq @edge_left
@far:	ldx e_timer			; most of them, most of the time: he is far away, it stands and rests
	cpx #RED_CRITTER_LOOKS
	bcc @to_early
	lda e_frame
	ora e_shaking
	ora e_mode
	ora e_yspeed
	ora e_xspeed
	bne @to_unseen
	lda e_touch
	bpl @to_unseen
	ldx e_floor
	beq @to_unseen
	jmp @finish

@right:	ldx e_dir
	bne @turns_right
@looks_right:
	cmp #.loword(-(RED_CRITTER_SEES_X / 256))
	bcc @far
	beq @edge_right
@to_near:
	jmp @near
@to_unseen:
	jmp @unseen
@to_early:
	jmp @early
@to_other:
	jmp @other
@turns_left:
	ldx #DIR_LEFT
	stx e_dir
	PICTURE_CHANGED
	bra @looks_left
@turns_right:
	stz e_dir			; DIR_RIGHT
	PICTURE_CHANGED
	bra @looks_right
@same_x:				; the same half pixel: the lowest bytes decide
	sep #$20
	.a8
	lda p_x
	cmp e_x
	rep #$20
	.a16
	lda #0
	bcc @left
	dec a				; less than half a pixel, but he is on the right
	bra @right
@edge_right:				; just at the distance
	sep #$20
	.a8
	lda p_x
	cmp e_x
	rep #$20
	.a16
	bcs @far
	lda #.loword(-(RED_CRITTER_SEES_X / 256))
	bra @near
@edge_left:
	sep #$20
	.a8
	lda e_x
	cmp p_x
	rep #$20
	.a16
	bcs @far
	lda #RED_CRITTER_SEES_X / 256

; He is near enough across to be looked for
@near:	ldx e_timer
	cpx #RED_CRITTER_LOOKS
	bcc @to_early
	tax				; A = X = x from him
	lda e_y + 1
	sec
	sbc p_y + 1
	WITHIN_2 e_y, p_y, RED_CRITTER_SEES_Y, RED_CRITTER_SEES_Y, @beside
	ldy e_frame			; at attention
	dey
	beq @attends
	ldy #1
	sty e_frame
	PICTURE_CHANGED
@attends:
	txa
	WITHIN_2 e_x, p_x, RED_CRITTER_JUMPS_X, RED_CRITTER_JUMPS_X, @hit
	bra @crouches			; it sees him, so he is not too far below
@beside:				; it does not see him, but may jump at him
	lda e_frame
	beq :+
	stz e_frame
	PICTURE_CHANGED
:	txa
	WITHIN_2 e_x, p_x, RED_CRITTER_JUMPS_X, RED_CRITTER_JUMPS_X, @hit
	bra @height
@unseen:
	lda e_frame
	beq @hit
	stz e_frame
	PICTURE_CHANGED
@hit:	lda e_shaking
	beq @stands
; It bends its knees: state 2
@crouches:
	lda #2
	sta e_state
	stz e_timer
	stz e_frame
	PICTURE_CHANGED
@stands:
	IF_RESTS @to_falls
	jmp @finish
@to_falls:
	jmp @falls

; He is near enough across for a jump: is he in height, too?
@height:
	lda e_y + 1
	sec
	sbc p_y + 1
	WITHIN_2 e_y, p_y, RED_CRITTER_JUMPS_DOWN, RED_CRITTER_JUMPS_UP, @hit
	bra @crouches

@early:	lda e_frame			; its first look, 8 steps after it began or landed
	beq :+
	stz e_frame
	PICTURE_CHANGED
:	lda e_shaking
	bne @crouches			; its count begins anew anyway
	inc e_timer
	lda e_timer
	cmp #RED_CRITTER_LOOKS
	bcc @looks
	WITHIN e_x, p_x, RED_CRITTER_JUMPS_X, @looks
	bra @height
@looks:	jmp @stands

@other:	cmp #2
	beq @to_flies
	dec a
	beq @bends
	bpl @bends_not			; no state of its own
	lda e_y				; its first step: the map holds it 3 pixels too high
	clc
	adc #RED_CRITTER_SINKS
	sta e_y
	PUT_Y
	bcc :+
	inc e_y + 2
:	inc e_state
	jmp @waits
@bent:	IF_RESTS @bends_not
	jmp @finish
@bends_not:
	jmp @falls
@to_flies:
	jmp @flies
; State 2: after 8 steps it jumps
@bends:
	inc e_timer
	lda e_timer
	cmp #RED_CRITTER_LOOKS + 1
	bcc @bent
	lda #3
	sta e_state
	lda #2
	sta e_frame
	PICTURE_CHANGED
	HOLD HOLD_ACROSS | HOLD_DOWN
	lda #.loword(-RED_CRITTER_LAUNCH)
	sta e_yspeed
	lda #RED_CRITTER_SIDEWAYS
	ldx e_dir
	beq :+
	lda #.loword(-RED_CRITTER_SIDEWAYS)
:	sta e_xspeed
	SOUND SOUND_ENEMY_JUMPS
@falls:	FALL_HOLDS RED_CRITTER_FALL, RED_CRITTER_FASTEST
	lda e_xspeed
	beq :+
	MOVE_X
:	jmp @finish

; State 3, in the air: a wall holds it, a floor ends the jump
@touches:
	bpl :+
	jmp @lands
:	WALL_HOLDS
	bra @free
@flies:	lda e_touch
	ora e_own
	bne @touches
@free:	lda e_yspeed			; FALL without its floors
	clc
	adc #RED_CRITTER_FALL
	bmi @rises
	cmp #RED_CRITTER_FASTEST + 1
	bcc :+
	lda #RED_CRITTER_FASTEST
	clc
:	sta e_yspeed
	adc e_y
	sta e_y
	bcc @across
	inc e_y + 2
	bra @across
@rises:	sta e_yspeed
	clc
	adc e_y
	sta e_y
	bcs @across
	dec e_y + 2
@across:
	MOVE_X
	jmp @finish
@lands:	stz e_xspeed
	stz e_timer
	stz e_frame
	PICTURE_CHANGED
	HOLD 0
	stz e_own
	lda #1
	sta e_state
	SOUND SOUND_LANDS
	jmp @falls
@finish:	FLIES_ENDS e_red_rest_x, e_red_rest_y
