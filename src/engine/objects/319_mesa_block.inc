; Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
;
; TYPES 319
; NAME mesa_block
; BANK 7
; SPRITES 444
; Block of a mesa (type 319): it goes with the hand of its mesa (e_parent), flies off when that one's picture changes, turns all the time, and
; bursts on the floor, or when its mesa is beaten. The original's 0x466E50. States: 0 in the hand, 2 it flies. e_timer2 = the original's picture, 0 to 2,
; one a step; the first two are the same.
MESA_BLOCK_SIDE	= POS($E00)
MESA_BLOCK_LOWER	= POS($1400)
MESA_BLOCK_HIGHER	= POS($800)		; where it leaves the hand
MESA_BLOCK_ACROSS	= SPEED($400)
MESA_BLOCK_UP	= LAUNCH_400_2A
MESA_BLOCK_FALL	= ACCEL($2A)
MESA_BLOCK_FASTEST	= SPEED($5FF)
MESA_BLOCK_LEAVES	= TIME(4)		; so many steps until walls count

.include "shared_held.inc"

	ROUTINE mesa_block
	lda e_state
	beq @to_held
	cmp #2
	bne @turns
	lda e_yspeed			; it flies
	clc
	adc #MESA_BLOCK_FALL
	cmp #MESA_BLOCK_FASTEST + 1
	bmi :+
	lda #MESA_BLOCK_FASTEST
:	sta e_yspeed
	MOVE_BY_A e_y
	MOVE_X
	bit e_touch
	bmi @bursts
	unless_tick @end
	lda e_timer
	inc a
	sta e_timer
	cmp #MESA_BLOCK_LEAVES
	bne @picture
	BITS_OFF BIT_NO_WALLS
	bra @picture
@to_held:
	jmp @held
@turns:	unless_tick @end
@picture:
	lda e_timer2
	inc a
	cmp #2
	beq @last
	bcc :+
	stz e_frame
	PICTURE_CHANGED
	lda #0
:	sta e_timer2
@end:	NEXT_OBJECT
@last:	sta e_timer2
	lda #1
	sta e_frame
	PICTURE_CHANGED
	HOLD_UNLESS_STOPPED		; it may fall down along a wall
	NEXT_OBJECT
; The floor: it bursts, with a sound and three clouds; without the sound when its mesa is beaten
@bursts:
	SOUND SOUND_BREAK
@smokes:
	NEW_HERE
	lda #0
	ldx #3
	CALL_NEAR smoke_right
	OBJECT_ENDS

; State 0: its place is the hand of its mesa, X = its handle
@held:	ldx e_parent
	lda f:RECORDS + r_type,x
	bmi @to_turns			; a script has taken it away: the block stays where it is
	cmp #TYPE_GONE
	beq @to_turns
	FELL_BY				; a sixth of a pixel, but it decides whether a shot hits the block
	clc
	adc #MESA_BLOCK_LOWER
	adc f:RECORDS + r_y,x		; C = 0
	sta e_y
	lda f:RECORDS + r_y + 2,x
	adc #0
	sta e_y + 2
	lda f:RECORDS + r_dir,x
	cmp #DIR_LEFT
	bne @right_hand
	lda f:RECORDS + r_x,x
	clc
	adc #MESA_BLOCK_SIDE
	sta e_x
	lda f:RECORDS + r_x + 2,x
	adc #0
	bra @in_hand_x
@to_turns:
	jmp @turns
@to_smokes:
	jmp @smokes
@right_hand:
	lda f:RECORDS + r_x,x
	sec
	sbc #MESA_BLOCK_SIDE
	sta e_x
	lda f:RECORDS + r_x + 2,x
	sbc #0
@in_hand_x:
	sta e_x + 2
	lda f:RECORDS + r_type,x
	cmp #TYPE_BEATEN_MESA
	beq @to_smokes
	lda f:RECORDS + r_frame,x
	cmp #2
	beq @to_turns
	lda #2				; thrown. It moves from the next step on
	sta e_state
	stz e_timer
	lda #.loword(-MESA_BLOCK_UP)
	sta e_yspeed
	lda e_y				; from the hand up
	sec
	sbc #MESA_BLOCK_LOWER + MESA_BLOCK_HIGHER
	sta e_y
	bcs :+
	dec e_y + 2
:	lda f:RECORDS + r_dir,x
	cmp #DIR_LEFT
	beq @flies_left
	lda #MESA_BLOCK_ACROSS
	bra @flies_so
@flies_left:
	lda #.loword(-MESA_BLOCK_ACROSS)
@flies_so:
	sta e_xspeed
	HOLD HOLD_ACROSS | HOLD_DOWN
	jmp @turns
