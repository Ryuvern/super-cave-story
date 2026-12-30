; Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
;
; The frogs (types 104 and 110): the original has the routine twice, with another jump and sound. A frog sits, moves its mouth and jumps at
; the player, by chance when he is near or when it was hit. Balfrog's are made with the original's direction 4: they fall from above
; through the ceiling, for 40 steps through everything, and draw the side that they look at.
; States: 0 begins (again behind each landing), 1 sits, 2 its mouth moves, 3 falls from above, 10 and 11 jumps. e_timer = steps in the state.
; It asks the generator in each step, twice when he is near: both draws stand in line. Far from
; him one that sits rests by the table (rest.s): it draws nothing then, and its count stands still.
; Its speeds are the original's own, and it is shown between two of its steps (shared_between.inc).
; FROG, the whole routine but its first line: jump, across, sound, hides; it stands behind FLIES_BEGINS e_frog_rest_x, e_frog_rest_y: hides = 1:
; silent while a script hides the player.
.include "shared_chance.inc"
.include "shared_moves.inc"
.include "shared_between.inc"
OWN_FIELDS
OWN "frog_rest_x", 2
OWN "frog_rest_y", 2
FROG_FROM_ABOVE	= 4
FROG_FALL	= POS($80)
FROG_FASTEST	= POS($5FF)
FROG_SEES_X	= POS($14000)		; just as far still counts
FROG_SEES_Y	= POS($8000)
FROG_LOOKS	= TIME(10)
FROG_MOUTH	= TIME(18)
FROG_PICTURE	= TIME(2)
FROG_THROUGH	= TIME(40)
FROG_DRAWS	= 51			; random(0, 50)


; FROG_NEAR: is |pos - player| <= distance? C = 0: for sure. C = 1: see FROG_EDGE; A = the difference + distance - 1/2 pixel. Changes A
.macro FROG_NEAR pos, player, distance
	lda pos + 1
	sec
	sbc player + 1
	clc
	adc #(distance) / 256 - 1
	cmp #2 * ((distance) / 256) - 1
.endmacro
; FROG_EDGE: behind that: just the distance, where the lowest bytes decide: to `yes`, else to `no`
.macro FROG_EDGE pos, player, distance, yes, no
	.local @low, @known, @out
	cmp #2 * ((distance) / 256) - 1
	beq @low
	inc a
	bne @out
	sep #$20
	.a8
	lda pos
	cmp player
	bra @known
@low:	.a8
	sep #$20
	lda player
	cmp pos
@known:	rep #$20
	.a16
	bcc @out
	jmp yes
@out:	jmp no
.endmacro

; Here A = the state. What a script or a landing sets back to 0 begins anew at @begins
.macro FROG jump, across, sound, hides
	lda e_state
	dec a
	beq @sits
	jmp @other
@to_mouth:
	jmp @mouth
@to_edge_x:
	jmp @edge_x
@sits:	inc e_timer
	RANDOM_IS FROG_DRAWS, 1, @to_mouth
@counted:
	lda e_timer
	cmp #FROG_LOOKS + 1
	bcc @stands
	FROG_NEAR e_x, p_x, FROG_SEES_X
	bcs @to_edge_x
@near_x:
	FROG_NEAR e_y, p_y, FROG_SEES_Y
	jcs @edge_y
@near:	RANDOM_IS FROG_DRAWS, 2, @to_jump
@far:	lda e_shaking
	bne @to_jump
@stands:
	IF_RESTS @to_falls
	jmp @finish
@to_falls:
	jmp @falls
@to_jump:
	jmp @jump
@edge_x:
	FROG_EDGE e_x, p_x, FROG_SEES_X, @near_x, @far
@edge_y:
	FROG_EDGE e_y, p_y, FROG_SEES_Y, @near, @far

; Here A = the state less 1
@other:	dec a
	jeq @moves
	jmi @begins
	dec a
	jeq @drops
	cmp #10 - 3
	bne @flies
	inc e_state			; 10
@flies:	lda e_touch
	and #TOUCH_FLOOR | TOUCH_LEFT | TOUCH_RIGHT
	bne @touches
@air:	lda e_yspeed			; FALL without its floors
	clc
	adc #FROG_FALL
	bmi @rises
	cmp #FROG_FASTEST + 1
	bcc :+
	lda #FROG_FASTEST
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
	lda e_xspeed
	beq :+
	MOVE_BY_N e_x
:	jmp @finish

; It turns round at walls; the floor ends its jump
@touches:
	bit #TOUCH_LEFT
	beq @no_left
	ldx e_xspeed
	bpl @no_left
	ldy #DIR_RIGHT
	jsr @turns
@no_left:
	lda e_touch
	lsr a				; TOUCH_RIGHT
	bcc @no_right
	ldx e_xspeed
	beq @no_right
	bmi @no_right
	ldy #DIR_LEFT
	jsr @turns
@no_right:
	bit e_touch
	jpl @air
@lands:	stz e_state
	stz e_timer
	stz e_frame
	PICTURE_CHANGED
@falls:	FALL_HOLDS FROG_FALL, FROG_FASTEST
	lda e_xspeed
	beq :+
	MOVE_BY_N e_x
:	jmp @finish
; @turns: Y = the direction from now on, X = its speed across, which is turned round. Changes A
@turns:	sty e_dir
	PICTURE_CHANGED
	txa
	eor #$FFFF
	inc a
	sta e_xspeed
	rts

; Behind a landing, and when it is new
@begins:
	HOLD 0
	lda #1
	sta e_state
	stz e_timer
	stz e_xspeed
	stz e_yspeed
	lda e_dir
	cmp #FROG_FROM_ABOVE
	beq @from_above
	lda e_bits
	bit #BIT_NO_WALLS
	beq :+
	BITS_OFF BIT_NO_WALLS
:	jmp @sits
@from_above:
	lda #2
	jsr random_below
	sta e_dir			; 0 = the right, 1 = the left, as the original's draw
	BITS_ON BIT_NO_WALLS
	lda #2
	sta e_frame
	PICTURE_CHANGED
	lda #3
	sta e_state
	HOLD HOLD_DOWN
	jmp @air

; It falls from above: 40 steps through everything
@drops:	lda e_timer
	inc a
	sta e_timer
	cmp #FROG_THROUGH + 1
	bcc @dropping
	bne @dropping			; from now on walls count
	BITS_OFF BIT_NO_WALLS
@dropping:
	bit e_touch
	jmi @lands
	jmp @air

; Its mouth moves
@mouth:	inc e_state
	stz e_timer
	stz e_frame
	stz e_animtimer
	PICTURE_CHANGED
	jmp @stands
@moves:	inc e_timer
	lda e_animtimer
	inc a
	cmp #FROG_PICTURE + 1
	bcs @picture
	sta e_animtimer
@pictured:
	lda e_timer
	cmp #FROG_MOUTH + 1
	bcc :+
	lda #1				; the count goes on
	sta e_state
:	jmp @counted
@picture:
	stz e_animtimer
	lda e_frame
	bne @to_first
	inc a
	bra @set
@to_first: lda #0
@set:	sta e_frame
	PICTURE_IS_A
	bra @pictured

@jump:	lda #10
	sta e_state
	lda #2
	sta e_frame
	PICTURE_CHANGED
	FACE_QUOTE DIR_LEFT
	lda #across
	ldx e_dir
	beq :+
	lda #.loword(-(across))
:	sta e_xspeed
	lda #.loword(-(jump))
	sta e_yspeed
	HOLD HOLD_ACROSS | HOLD_DOWN
	.if hides
	lda p_flags
	bit #PLAYER_HIDDEN
	bne :+
	.endif
	SOUND sound
:	jmp @falls			; it may have rested until now
; The end of every step. While it falls through everything no walls are tested for it
@finish:
	.if STEPS <> 50
	lda e_state
	cmp #3
	bne :+
	lda e_timer
	cmp #FROG_THROUGH + 1
	bcc @shown
:	.endif
	FLIES_ENDS e_frog_rest_x, e_frog_rest_y, , @shown
.endmacro
