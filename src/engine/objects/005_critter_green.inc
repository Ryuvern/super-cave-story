; Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
;
; TYPES 5
; NAME critter_green
; BANK 1
; BETWEEN x=green_rest_x y=green_rest_y
; Critter, green (type 5), of the first Egg Corridor: it looks at the player, gets up when he comes near, and jumps at him. The
; original's 0x427480. States: 0 new, 1 on the ground, asleep or watching, 2 it crouches before the jump, 3 it jumps.
; Sounds: 30 jump, 23 landing. e_timer = steps in this state; it stops at 8 while the critter waits.
; Its cousins are 203 (silent while the player is hidden) and 241 (sees farther, jumps wider); each has its own routine in the original.
; Its speeds are the original's own, and it is shown between two of its steps (shared_between.inc).
.include "shared_wall.inc"
.include "shared_between.inc"
OWN_FIELDS
OWN "held_by_wall", 2			; e_own: shared_wall.inc
OWN "green_rest_x", 2
OWN "green_rest_y", 2
GREEN_FALL	= POS($40)
GREEN_FASTEST	= POS($5FF)
GREEN_SIDEWAYS	= POS($100)
GREEN_LAUNCH	= POS($5FF)
GREEN_LOOKS	= TIME(8)
GREEN_SINKS	= POS($600)
GREEN_SEES_X	= POS($E000)
GREEN_SEES_Y	= POS($A000)
GREEN_JUMPS_X	= POS($6000)
GREEN_JUMPS_UP	= POS($A000)		; he is above it
GREEN_JUMPS_DOWN = POS($6000)		; he is below it

	ROUTINE critter_green
	FLIES_BEGINS e_green_rest_x, e_green_rest_y
	lda e_state
	dec a
	bne @to_other
@waits:	lda e_x + 1			; how far it is to his right, from the second byte on
	sec
	sbc p_x + 1
	bmi @right
	beq @same_x
@left:	ldx e_dir
	dex				; DIR_LEFT
	bne @turns_left
@looks_left:
	cmp #.loword(GREEN_SEES_X / 256)
	bcc @to_near
	beq @edge_left
@far:	ldx e_timer			; most of them, most of the time: he is far away, it stands and rests (IF_RESTS by hand)
	cpx #GREEN_LOOKS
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
	cmp #.loword(-(GREEN_SEES_X / 256))
	bcc @far
	beq @edge_right
; Ways that are too long for a branch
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
	lda #.loword(-(GREEN_SEES_X / 256))
	bra @near
@edge_left:
	sep #$20
	.a8
	lda e_x
	cmp p_x
	rep #$20
	.a16
	bcs @far
	lda #GREEN_SEES_X / 256

; A = how far it is to his right, within what it sees. It watches him; near enough, it jumps
@near:	ldx e_timer
	cpx #GREEN_LOOKS
	bcc @to_early
	tax				; A = X = x from him
	lda e_y + 1
	sec
	sbc p_y + 1
	WITHIN_2 e_y, p_y, GREEN_SEES_Y, GREEN_SEES_Y, @unseen
	ldy e_frame			; at attention
	dey
	beq @attends
	ldy #1
	sty e_frame
	PICTURE_CHANGED
@attends:
	txa
	WITHIN_2 e_x, p_x, GREEN_JUMPS_X, GREEN_JUMPS_X, @hit
	bra @height
@unseen:
	lda e_frame
	beq @hit
	stz e_frame
	PICTURE_CHANGED
@hit:	lda e_shaking
	beq @stands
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

@height:
	lda e_y + 1
	sec
	sbc p_y + 1
	WITHIN_2 e_y, p_y, GREEN_JUMPS_DOWN, GREEN_JUMPS_UP, @hit
	bra @crouches

@early:	lda e_frame			; its first look, 8 steps after it began or landed
	beq :+
	stz e_frame
	PICTURE_CHANGED
:	lda e_shaking
	bne @crouches			; its count begins anew anyway
	inc e_timer
	lda e_timer
	cmp #GREEN_LOOKS
	bcc @looks
	WITHIN e_x, p_x, GREEN_JUMPS_X, @looks
	bra @height
@looks:	jmp @stands

; A = e_state - 1
@other:	cmp #2
	beq @to_flies			; state 3
	dec a
	beq @bends			; state 2
	bpl @bends_not			; no state of its own
	lda e_y				; its first step: the map holds it 3 pixels too high
	clc
	adc #GREEN_SINKS
	sta e_y
	PUT_Y
	bcc @low_enough
	inc e_y + 2
@low_enough:	inc e_state
	jmp @waits
@bent:	IF_RESTS @bends_not
	jmp @finish
@bends_not:
	jmp @falls
@to_flies:
	jmp @flies
; It crouches for 8 steps, then it jumps to the side that it looks to
@bends:
	inc e_timer
	lda e_timer
	cmp #GREEN_LOOKS + 1
	bcc @bent
	lda #3
	sta e_state
	lda #2
	sta e_frame
	PICTURE_CHANGED
	HOLD HOLD_ACROSS | HOLD_DOWN
	lda #.loword(-GREEN_LAUNCH)
	sta e_yspeed
	lda #GREEN_SIDEWAYS
	ldx e_dir
	beq :+
	lda #.loword(-GREEN_SIDEWAYS)
:	sta e_xspeed
	SOUND SOUND_ENEMY_JUMPS
@falls:	FALL_HOLDS GREEN_FALL, GREEN_FASTEST
	lda e_xspeed
	beq :+
	MOVE_X
:	jmp @finish

; In the air, and it touches something, or did in the last step (e_own): N is set by the floor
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
	adc #GREEN_FALL
	bmi @rises
	cmp #GREEN_FASTEST + 1
	bcc :+
	lda #GREEN_FASTEST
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
@finish:	FLIES_ENDS e_green_rest_x, e_green_rest_y
