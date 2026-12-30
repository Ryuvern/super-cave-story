; Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
;
; TYPES 353
; NAME bute_sword_red
; BANK 7
; BETWEEN x=bute_rest_x y=bute_rest_y
; SPRITES 469 470
; Bute with a sword, red (type 353), in the fight with the boss Ballos (src/bosses/9_ballos.inc): it shoots out of a wall or the ceiling for 16 steps, then
; it flies at Quote, or away from him to the side while he is more than 24 pixels below it. The original's 0x46DBE0. States: 0 new, 1 it comes out, 10 and
; 11 it flies at him. e_timer = steps in state 1.
RED_SWORD_FALLS	= POS($600)
RED_SWORD_LEAVES	= TIME(8)		; so many steps until walls count
RED_SWORD_FLIES	= TIME(16)
RED_SWORD_BELOW	= POS($3000) / 256	; half pixels

; Its speeds are the original's own, and it is shown between two of its steps (shared_between.inc).
.include "shared_bute.inc"
OWN "sword_walls", 2			; not 0: walls count for it
.include "shared_long.inc"
.include "shared_between.inc"

	ROUTINE bute_sword_red
	FLIES_BEGINS e_bute_rest_x, e_bute_rest_y
	lda e_state
	cmp #11
	beq @flies
	jmp @falls
@to_same_y:
	jmp @same_y
@flies:	lda e_touch
	and #BUTE_WALLS
	beq @free
	jmp @walls
@free:
	lda p_y + 1			; to him
	sec
	sbc e_y + 1
	jeq @same_y
	bmi @to_up
	cmp #RED_SWORD_BELOW
	bcc @to_down
	beq @to_just_below
; He is more than 24 pixels below it: down, and away from him to the side
@flees:	BUTE_MORE e_bute_yspeed, :+
:	sta e_bute_yspeed
	MOVE_BY_A e_y
	RIGHT_OF_PLAYER
	bcs @flees_right
	lda e_dir			; he is to the right: it looks at him and flies to the left
	beq :+
	stz e_dir
	PICTURE_CHANGED
:	BUTE_LESS e_bute_xspeed, @to_x
	jmp @x
@to_just_below:
	jmp @just_below
@to_up:	jmp @up
@to_down:
	jmp @down
@flees_right:
	lda e_dir
	dec a
	beq :+
	lda #DIR_LEFT
	sta e_dir
	PICTURE_CHANGED
:	BUTE_MORE e_bute_xspeed, @to_x
@to_x:	jmp @x
@to_falls:
	jmp @falls
@to_walls:
	jmp @walls
@same_y:
	sep #$20
	.a8
	lda p_y
	cmp e_y
	rep #$20
	.a16
	bcc @up
	bra @down
@just_below:
	sep #$20
	.a8
	lda e_y
	cmp p_y
	rep #$20
	.a16
	bcc @to_flees
@down:	BUTE_MORE e_bute_yspeed, @y
	bra @y
@to_flees:
	jmp @flees
@up:	BUTE_LESS e_bute_yspeed, @y
@y:	sta e_bute_yspeed
	MOVE_BY_A e_y
	RIGHT_OF_PLAYER
	bcs @left
	lda e_dir
	beq :+
	stz e_dir
	PICTURE_CHANGED
:	BUTE_MORE e_bute_xspeed, @x
	bra @x
@left:	lda e_dir
	dec a
	beq :+
	lda #DIR_LEFT
	sta e_dir
	PICTURE_CHANGED
:	BUTE_LESS e_bute_xspeed, @x
@x:	sta e_bute_xspeed
	MOVE_BY_A e_x
@picture:
	lda e_animtimer			; two pictures, two steps each
	inc a
	cmp #TIME(2)
	bcs @next
	sta e_animtimer
@end:	jmp @finish
@next:	stz e_animtimer
	lda e_frame
	eor #1
	sta e_frame
	PICTURE_IS_A
	jmp @finish

; A = e_state, any but 11
@falls:	cmp #1
	beq @out
	cmp #0
	beq @first
	cmp #10
	bne @end
	jmp @begins
@first:	inc e_state
	lda e_dir
	cmp #DIR_UP
	bcs @upright
	dec a
	bne @out_right
	lda #.loword(-RED_SWORD_FALLS)
	bra @out_across
@out_right:
	lda #RED_SWORD_FALLS
@out_across:
	sta e_xspeed
	HOLD HOLD_ACROSS
	bra @out
@upright:
	beq @above
	cmp #DIR_DOWN
	bne @out			; no other direction has a speed
	lda #RED_SWORD_FALLS
	bra @out_upright
@above:	lda #.loword(-RED_SWORD_FALLS)
@out_upright:
	sta e_yspeed
	HOLD HOLD_DOWN
@out:	lda e_xspeed			; out of the wall. Behind the walls' step 8 they stop it, as in the original
	beq :+
	MOVE_BY_A e_x
:	lda e_yspeed
	beq :+
	MOVE_BY_A e_y
:
	lda e_timer
	inc a
	sta e_timer
	cmp #RED_SWORD_LEAVES
	bne @not_yet_free
	BITS_OFF BIT_NO_WALLS
	inc e_sword_walls
	bra @falling
@to_end:
	jmp @finish
@not_yet_free:
	cmp #RED_SWORD_FLIES
	bne @falling
	lda #10
	sta e_state
@falling:
	lda e_animtimer			; four pictures, three steps each
	inc a
	cmp #TIME(3)
	bcc @fall_shown
	lda e_frame
	inc a
	and #3
	sta e_frame
	PICTURE_IS_A
	lda #0
@fall_shown:
	sta e_animtimer
	jmp @finish

; State 10: another sprite, and it hurts and can be hit
@begins:
	inc a
	sta e_state
	stz e_frame
	lda e_animtimer			; it goes on from the fall. The picture changes at once then, with or without a tick
	beq :+
	inc e_frame
	stz e_animtimer
	dec e_animtimer
:	lda #5
	sta e_damage
	BITS_ON BIT_SHOOTABLE
	BITS_OFF BIT_NO_WALLS
	inc e_sword_walls
	SPRITE 470
	HOLD HOLD_ACROSS | HOLD_DOWN
	jmp @flies

@walls:	; The same, and what a wall does to the new speeds before it moves by them
	lda p_y				; o_1 = 0 when he is more than 24 pixels below it, else not 0
	sec
	sbc e_y
	sta o_1
	lda p_y + 2
	sbc e_y + 2
	bmi @wall_up
	sta o_2
	lda #.loword(POS($3000))
	cmp o_1
	lda #.hiword(POS($3000))
	sbc o_2
	lda #0
	rol a
	sta o_1
	BUTE_MORE e_bute_yspeed, @wall_y
	bra @wall_y
@wall_up:
	sta o_1				; not 0
	BUTE_LESS e_bute_yspeed, @wall_y
@wall_y:
	BUTE_TURNS_Y
	sta e_bute_yspeed
	MOVE_BY_A e_y
	RIGHT_OF_PLAYER
	bcs @wall_left
	lda e_dir
	beq :+
	stz e_dir
	PICTURE_CHANGED
:	lda o_1
	beq @wall_less
@wall_more:
	BUTE_MORE e_bute_xspeed, @wall_x
	bra @wall_x
@wall_left:
	lda e_dir
	dec a
	beq :+
	lda #DIR_LEFT
	sta e_dir
	PICTURE_CHANGED
:	lda o_1
	beq @wall_more
@wall_less:
	BUTE_LESS e_bute_xspeed, @wall_x
@wall_x:
	BUTE_TURNS_X
	sta e_bute_xspeed
	MOVE_BY_A e_x
	jmp @picture
@finish:
	.if STEPS <> 50
	lda e_sword_walls
	jeq @shown
	.endif
	FLIES_ENDS e_bute_rest_x, e_bute_rest_y, FREE, @shown
