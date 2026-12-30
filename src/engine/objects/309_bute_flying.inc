; Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
;
; TYPES 309
; NAME bute_flying
; BANK 7
; BETWEEN x=bute_rest_x y=bute_rest_y
; SPRITES 0 436
; Bute, flying (type 309), in Sacred Ground B2 and B3 (rooms 81 and 82): unseen until Quote is 272 to 288 pixels in front of it, then
; it chases him through the air. The original's 0x463710. States: 0 new, 1 unseen, 10 and 11 it chases him.
; It flies by speeds of its own, which no wall stops: at a wall it turns them round. A falling bute (323) becomes one, in state 10.
; Hit for 4 it is a dying bute (316) from the next step on.
BUTE_BEATEN	= 996			; so much life or less
BUTE_NEAREST	= POS($22000) / 256	; in half pixels
BUTE_FARTHEST	= POS($24000) / 256

; Its speeds are the original's own, and it is shown between two of its steps (shared_between.inc).
.include "shared_turns.inc"
.include "shared_between.inc"
.include "shared_bute.inc"

	ROUTINE bute_flying
	FLIES_BEGINS e_bute_rest_x, e_bute_rest_y
	lda e_state
	cmp #11
	bne @to_unseen
; State 11: faster to his side and to his height, in each step
@flies:
	lda e_touch
	and #BUTE_WALLS
	bne @to_walls
	lda p_x + 1			; to him, left when he is at a smaller x
	cmp e_x + 1
	beq @same_x
	bmi @left
@right:	lda e_dir
	bne @turns_right
@to_right:
	BUTE_MORE e_bute_xspeed, @x
	bra @x
@turns_right:
	stz e_dir
	PICTURE_CHANGED
	bra @to_right
@same_x:
	sep #$20
	.a8
	lda p_x
	cmp e_x
	rep #$20
	.a16
	bcs @right
	bra @left
@turns_left:
	lda #DIR_LEFT
	sta e_dir
	PICTURE_CHANGED
	bra @to_left
@to_unseen:
	jmp @unseen
@to_walls:
	jmp @walls
@same_y:
	sep #$20
	.a8
	lda p_y
	cmp e_y
	rep #$20
	.a16
	bcs @down
	bra @up
@left:	lda e_dir
	cmp #DIR_LEFT
	bne @turns_left
@to_left:
	BUTE_LESS e_bute_xspeed, @x
@x:	sta e_bute_xspeed
	MOVE_BY_A e_x
	lda p_y + 1
	cmp e_y + 1
	beq @same_y
	bmi @up
@down:	BUTE_MORE e_bute_yspeed, @y
	bra @y
@up:	BUTE_LESS e_bute_yspeed, @y
@y:	sta e_bute_yspeed
	MOVE_BY_A e_y
; The end of the step: its picture, and whether it is beaten
@picture:
	lda e_animtimer			; two pictures, two steps each
	inc a
	cmp #TIME(2)
	bcs @next
	sta e_animtimer
@hit:	lda e_hp
	cmp #BUTE_BEATEN + 1
	bmi @beaten
	jmp @finish
@next:	stz e_animtimer
	lda e_frame
	eor #1
	sta e_frame
	PICTURE_IS_A
	bra @hit
@beaten:
	TURNS_INTO TYPE_BEATEN_BUTE
	stz e_state
	FLIES_NO_MORE
	NEXT_OBJECT

@walls:	; The same, and what a wall does to the new speeds before it moves by them
	lda p_x
	cmp e_x
	lda p_x + 2
	sbc e_x + 2
	bmi @wall_left
	lda e_dir
	beq :+
	stz e_dir
	PICTURE_CHANGED
:	BUTE_MORE e_bute_xspeed, @wall_x
	bra @wall_x
@wall_left:
	lda e_dir
	cmp #DIR_LEFT
	beq :+
	lda #DIR_LEFT
	sta e_dir
	PICTURE_CHANGED
:	BUTE_LESS e_bute_xspeed, @wall_x
@wall_x:
	BUTE_TURNS_X
	sta e_bute_xspeed
	MOVE_BY_A e_x
	lda p_y
	cmp e_y
	lda p_y + 2
	sbc e_y + 2
	bmi @wall_up
	BUTE_MORE e_bute_yspeed, @wall_y
	bra @wall_y
@wall_up:
	BUTE_LESS e_bute_yspeed, @wall_y
@wall_y:
	BUTE_TURNS_Y
	sta e_bute_yspeed
	MOVE_BY_A e_y
	jmp @picture

; A = e_state, any but 11
@unseen:
	cmp #1
	beq @waits
	bcc @first
	cmp #10
	beq @begins
	jmp @hit
@begins:
	inc a
	sta e_state
	BITS_ON BIT_SHOOTABLE
	lda #5
	sta e_damage
	SPRITE 436			; it may have been a falling one
	HOLD HOLD_ACROSS | HOLD_DOWN
	jmp @flies
@first:	inc a
	sta e_state
@waits:	lda e_dir			; is he 272 to 288 pixels in front of it?
	cmp #DIR_LEFT
	bne @looks_right
	lda e_x + 1
	sec
	sbc p_x + 1
	sec
	sbc #BUTE_NEAREST
	beq @nearest_left
	cmp #BUTE_FARTHEST - BUTE_NEAREST
	bcc @shows
	beq @farthest_left
	jmp @finish
@looks_right:
	lda p_x + 1
	sec
	sbc e_x + 1
	sec
	sbc #BUTE_NEAREST
	beq @nearest_right
	cmp #BUTE_FARTHEST - BUTE_NEAREST
	bcc @shows
	beq @farthest_right
@waits_on:
	jmp @finish
@nearest_left:
@farthest_right:			; just at a border: the lowest bytes decide
	sep #$20
	.a8
	lda p_x
	cmp e_x
	bra @border
@farthest_left:
@nearest_right:
	sep #$20
	.a8
	lda e_x
	cmp p_x
@border:
	rep #$20
	.a16
	bcs @waits_on
@shows:	lda #10
	sta e_state
	SPRITE 436
	jmp @hit
@finish:	FLIES_ENDS e_bute_rest_x, e_bute_rest_y, FREE
