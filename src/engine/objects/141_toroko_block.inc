; Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
;
; TYPES 141
; NAME toroko_block
; BANK 4
; A block that Toroko (140, e_parent) holds up and throws at him (type 141): at a wall it breaks, and soon it is a flower (142). The original's
; 0x443AC0. She has made it, and the script of her defeat takes it away before she goes herself.
; States: 0 new, 1 over her head, 10 flies, 20 has hit something. e_timer = steps since then.
.include "shared_far.inc"
.include "shared_moves.inc"
.include "shared_turns.inc"
.include "shared_held.inc"		; FELL_BY
BLOCK_THROWN	= SPEED($800)
BLOCK_CRUMBS	= 4			; clouds

	ROUTINE toroko_block
	lda e_state
	cmp #10
	bne @held
	lda e_touch
	and #TOUCH_LEFT | TOUCH_RIGHT | TOUCH_UP | TOUCH_FLOOR
	FAR_BNE @hits
@flies:	MOVE_X
	MOVE_Y
@turns:	unless_tick @end
	lda e_frame
	eor #1
	sta e_frame
	PICTURE_IS_A
@end:	NEXT_OBJECT

@held:	cmp #20
	FAR_BEQ @breaks
	bcc :+
	jmp @turns			; no state of its own
@throws:
	jmp @thrown
:	ldx e_parent
	lda f:RECORDS + r_state,x
	cmp #24				; now she throws it
	beq @throws
	cmp #52
	beq @throws
	ldy e_state
	bne @follows
	inc e_state
	stz e_timer
	cmp #50				; made in a jump it moves with her; in the states from 50 on she stands
	bcs @follows
	HOLD HOLD_ACROSS | HOLD_DOWN
	ldx e_parent
@follows:
	FELL_BY				; a part of a pixel, but it can decide whether a shot hits the block
	clc
	adc f:RECORDS + r_y,x
	sta e_y
	lda f:RECORDS + r_y + 2,x
	adc #0
	sta e_y + 2
	lda e_y				; above her head, and behind it
	sec
	sbc #$1000
	sta e_y
	bcs :+
	dec e_y + 2
:
	lda f:RECORDS + r_dir,x
	cmp #DIR_LEFT
	beq @behind
	lda f:RECORDS + r_x,x
	sec
	sbc #$1400
	sta e_x
	lda f:RECORDS + r_x + 2,x
	sbc #0
	sta e_x + 2
	jmp @turns
@behind:
	lda f:RECORDS + r_x,x
	clc
	adc #$1400
	sta e_x
	lda f:RECORDS + r_x + 2,x
	adc #0
	sta e_x + 2
	jmp @turns

@thrown:				; from in front of her, and in this step it does not fly
	lda #10
	sta e_state
	FELL_BY
	clc
	adc f:RECORDS + r_y,x
	sta e_y
	sta new_y
	lda f:RECORDS + r_y + 2,x
	adc #0
	sta e_y + 2
	sta new_y + 2
	lda f:RECORDS + r_dir,x
	cmp #DIR_LEFT
	beq @to_left
	lda f:RECORDS + r_x,x
	clc
	adc #$2000
	tay
	lda f:RECORDS + r_x + 2,x
	adc #0
	bra @aims
@to_left:
	lda f:RECORDS + r_x,x
	sec
	sbc #$2000
	tay
	lda f:RECORDS + r_x + 2,x
	sbc #0
@aims:	sta e_x + 2
	sta new_x + 2
	sty e_x
	sty new_x
	jsr angle_to_player
	sta o_1
	ldx #BLOCK_THROWN
	stx w_1
	jsr cosine_times
	sta e_xspeed
	lda o_1
	jsr sine_times
	sta e_yspeed
	HOLD HOLD_ACROSS | HOLD_DOWN
	SOUND SOUND_ENERGY_SHOT
	jmp @turns

; It has touched something: it breaks, and flies on for a few steps more
@hits:	lda #20
	sta e_state
	stz e_timer
	NEW_HERE
	EFFECT EFFECT_STOP
	SOUND SOUND_BREAK
	jsr @crumbs
	jmp @turns

@breaks:				; it flies on for a moment, whatever is there
	MOVE_X
	MOVE_Y
	unless_tick @still
	lda e_timer
	inc a
	sta e_timer
	cmp #TIME(4) + 1
	bcs @blooms
@still:	jmp @turns
@blooms:
	NEW_HERE
	jsr @crumbs
	stz e_xspeed
	HOLD HOLD_DOWN
	BITS_OFF BIT_STOPS_SHOTS
	BITS_ON BIT_SHOOTABLE
	lda #1
	sta e_damage
	sta e_frame
	PICTURE_CHANGED
	TURNS_INTO TYPE_TOROKO_FLOWER	; that begins in state 20, too, and gives itself its sprite: in this step the block is still seen
	NEXT_OBJECT

; @crumbs: four clouds of dust, all from one point.
; In:      new_x, new_y = where.
; Changes: A, X, Y, t_*, new_*, o_1.
@crumbs:
	stz new_parent
	lda #DIR_LEFT
	sta new_dir
	lda #BLOCK_CRUMBS
	sta o_1
@one:	ldx #.loword(-512)
	ldy #512
	jsr random_between
	SPEED_IS_A
	sta new_yspeed
	ldx #.loword(-512)
	ldy #512
	jsr random_between
	SPEED_IS_A
	sta new_xspeed
	MAKE TYPE_CLOUD
	dec o_1
	bne @one
	rts
