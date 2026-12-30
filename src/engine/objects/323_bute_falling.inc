; Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
;
; TYPES 323
; NAME bute_falling
; BANK 7
; SPRITES 438
; Bute, falling (type 323), made by 324 and by the Heavy Press (src/bosses/8_heavy_press.inc): it shoots out of a wall or the ceiling and is a flying bute
; (309) from where it is 32 pixels before Quote, or at a wall. The original's 0x467C60. The flying bute begins in state 10 here, one before the original's,
; because there it takes its own picture.
; States: 0 new, 1 on its way. e_timer = steps on its way, e_animtimer = steps with this picture.
FALLING_SPEED	= SPEED($600)
FALLING_LEAVES	= TIME(16)		; so many steps until walls count
FALLING_LOOKS	= TIME(20)
FALLING_NEAR	= POS($4000) / 256	; half pixels
FALLING_TOUCH	= TOUCH_FLOOR | TOUCH_LEFT | TOUCH_RIGHT | TOUCH_UP | TOUCH_SLOPE_L | TOUCH_SLOPE_R

.include "shared_turns.inc"

	ROUTINE bute_falling
	lda e_state
	bne @flies
	jmp @first
@flies:
	lda e_xspeed
	beq :+
	MOVE_BY_A e_x
:	lda e_yspeed
	beq :+
	MOVE_BY_A e_y
:	unless_tick @looks
	lda e_animtimer			; four pictures, four steps each
	inc a
	cmp #TIME(4)
	bcc @turn_kept
	lda e_frame
	inc a
	and #3
	sta e_frame
	PICTURE_IS_A
	lda #0
@turn_kept:
	sta e_animtimer
	lda e_timer
	inc a
	sta e_timer
	cmp #FALLING_LEAVES
	bne @looks
	BITS_OFF BIT_NO_WALLS
@looks:	lda e_touch
	and #FALLING_TOUCH
	bne @wall
	lda e_timer
	cmp #FALLING_LOOKS + 1
	bcs @where
	NEXT_OBJECT
@wall:	jmp @near

; State 0: the speed by its direction
@first:	inc e_state
	lda e_dir
	cmp #DIR_UP
	bcs @upright
	dec a
	bne @flies_right
	lda #.loword(-FALLING_SPEED)
	bra @speed_across
@flies_right:
	lda #FALLING_SPEED
@speed_across:
	sta e_xspeed
	HOLD HOLD_ACROSS
	jmp @flies
@upright:
	beq @up
	cmp #DIR_DOWN
	beq @down
	jmp @flies			; no other direction has a speed
@up:	lda #.loword(-FALLING_SPEED)
	bra @speed_down
@down:	lda #FALLING_SPEED
@speed_down:
	sta e_yspeed
	HOLD HOLD_DOWN
	jmp @flies

@where:	lda e_dir			; where it is now: 32 pixels before him, or past him?
	cmp #DIR_UP
	bcs @upright_where
	lda e_x + 1
	sec
	sbc p_x + 1
	ldx e_dir
	beq @comes_right
	cmp #FALLING_NEAR		; from the right
	bmi @near
	bne @not_near
	sep #$20
	.a8
	lda p_x
	cmp e_x
	bra @border
@comes_right:
	.a16
	cmp #.loword(-FALLING_NEAR)
	bmi @not_near
	bne @near
	sep #$20
	.a8
	lda e_x
	cmp p_x
@border:
	rep #$20
	.a16
	bcs @near
@not_near:
	NEXT_OBJECT
; From now on it is a flying bute, which can be hit
@near:	stz e_frame
	lda #4				; its first picture once more, 4 pixels lower: in this step the original has the box of the flying one already (art.py, BESIDE)
	PICTURE_IS_A
	BITS_ON BIT_SHOOTABLE
	BITS_OFF BIT_NO_WALLS
	lda #5
	sta e_damage
	lda #10
	sta e_state
	TURNS_INTO TYPE_BUTE_FLYING
	NEXT_OBJECT
; The same for one that flies up or down
@upright_where:
	lda e_y + 1
	sec
	sbc p_y + 1
	ldx e_dir
	cpx #DIR_UP
	bne @comes_down
	cmp #FALLING_NEAR		; from below
	bmi @is_near
	bne @not_yet
	sep #$20
	.a8
	lda p_y
	cmp e_y
	bra @border_y
@comes_down:
	.a16
	cpx #DIR_DOWN
	bne @not_yet
	cmp #.loword(-FALLING_NEAR)
	bmi @not_yet
	bne @is_near
	sep #$20
	.a8
	lda e_y
	cmp p_y
@border_y:
	rep #$20
	.a16
	bcc @not_yet
@is_near:
	jmp @near
@not_yet:
	.a16
	NEXT_OBJECT
