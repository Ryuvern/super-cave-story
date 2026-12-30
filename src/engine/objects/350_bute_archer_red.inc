; Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
;
; TYPES 350
; NAME bute_archer_red
; BANK 7
; BETWEEN x=bow_rest_x y=bow_rest_y
; SPRITES 471
; Bute with a bow, red (type 350), in the fight with the boss Ballos (src/bosses/9_ballos.inc): it flies in from the side to a place 128 pixels on, hovers
; around it, shoots one arrow (312) and flies off again, out of the room. The original's 0x46CB50. States: 0 new, 1 it comes, 20 and 21 aims, 30 and 31 its
; bow flashes, 40 and 41 it has shot, 50 it leaves. e_timer = steps in this state, e_xmark, e_ymark = the place around which it hovers.
RED_BOW_ON		= POS($10000)
RED_BOW_PULL	= POS($2A)
RED_BOW_FASTEST	= POS($400)
RED_BOW_LEAVES	= POS($20)
RED_BOW_ARROW	= SPEED($800)
RED_BOW_SEES_X	= POS($E000)
RED_BOW_SEES_Y	= POS($2000)
RED_BOW_AIMS	= TIME(300)
RED_BOW_FLASHES	= TIME(30)
RED_BOW_RESTS	= TIME(40)

; Its speeds are the original's own, and it is shown between two of its steps (shared_between.inc).
.include "shared_hover.inc"
.include "shared_between.inc"
OWN_FIELDS
OWN "bow_rest_x", 2
OWN "bow_rest_y", 2
.include "shared_outside.inc"

; The next of two pictures, `last` and the one before it, each so many steps; goes to `on` when it is not time. Changes A, X
.macro RED_BOW_FLAPS steps, last, on
	lda e_animtimer
	inc a
	cmp #steps
	bcs :+
	sta e_animtimer
	bra on
:	stz e_animtimer
	lda e_frame
	inc a
	cmp #last + 1
	bcc :+
	lda #last - 1
:	sta e_frame
	PICTURE_IS_A
.endmacro

; A = a start speed: twice a random number from -$200 to $200, the original's draw. Changes X, Y, t_*
.macro RED_BOW_START
	ldx #.loword(-$200)
	ldy #$200
	jsr random_between
	asl a
.endmacro

	ROUTINE bute_archer_red
	BETWEEN_BEGINS e_bow_rest_x, e_bow_rest_y
	lda e_state
	dec a
	bne @to_others
@comes:
	RED_BOW_FLAPS TIME(2), 1, @is_there
@is_there:
	lda e_dir
	dec a
	bne @comes_right
	lda e_x + 1
	cmp e_xmark + 1
	bmi @has_come
	bne @hovers
	sep #$20
	.a8
	lda e_x
	cmp e_xmark
	rep #$20
	.a16
	bcs @hovers
@has_come:
	lda #20
	sta e_state
	bra @hovers
@to_others:
	jmp @others
@comes_right:
	lda e_xmark + 1
	cmp e_x + 1
	bmi @has_come
	bne @hovers
	sep #$20
	.a8
	lda e_xmark
	cmp e_x
	rep #$20
	.a16
	bcc @has_come
; The end of nearly every state: it hovers around its place
@hovers:
	HOVER e_x, e_xspeed, e_xmark, RED_BOW_PULL, RED_BOW_FASTEST
	HOVER e_y, e_yspeed, e_ymark, RED_BOW_PULL, RED_BOW_FASTEST
	jmp @end

; State 50: it flies off to the side that it looks to, faster and faster, until it is out of the room
@leaves:
	RED_BOW_FLAPS TIME(2), 1, @on_leaves
@on_leaves:
	lda e_xspeed
	bne :+
	HOLD HOLD_ACROSS
:	lda e_dir
	dec a
	bne @goes_right_on
	lda e_xspeed
	sec
	sbc #RED_BOW_LEAVES
	bra @away_speed
@goes_right_on:
	lda e_xspeed
	clc
	adc #RED_BOW_LEAVES
@away_speed:
	sta e_xspeed
	IF_OUTSIDE e_x, map_right, @gone
	MOVE_X
	jmp @end
@gone:	OBJECT_VANISHES

; State 21: until Quote is near and about at its height, or the time is over
@aims:
	lda e_timer
	inc a
	sta e_timer
	cmp #RED_BOW_AIMS + 1
	bcc :+
	lda #30
	sta e_state
:	RED_BOW_FLAPS TIME(3), 3, @sees
@sees:	WITHIN e_y, p_y, RED_BOW_SEES_Y, @to_hovers
	WITHIN e_x, p_x, RED_BOW_SEES_X, @to_hovers
	lda #30
	sta e_state
@to_hovers:
	jmp @hovers
@to_leaves:
	jmp @leaves

; Any state but 1
@others:
	lda e_state
	cmp #50
	beq @to_leaves
	cmp #21
	beq @to_aims
	bcs @later
	cmp #20
	beq @to_begins
	cmp #0
	bne @to_hovers
	jmp @first
@to_begins:
	jmp @begins
@to_aims:
	jmp @aims
@to_flashes:
	jmp @flashes
@to_begins_flash:
	jmp @begins_flash
@later:	cmp #41
	beq @rests
	cmp #31
	beq @to_flashes
	cmp #30
	beq @to_begins_flash
	cmp #40
	bne @to_hovers
	inc a				; after the shot
	sta e_state
	stz e_timer
	stz e_animtimer
@rests:
	lda e_timer
	inc a
	sta e_timer
	cmp #RED_BOW_RESTS + 1
	bcs @turns_away
	RED_BOW_FLAPS TIME(3), 6, @to_hovers
	jmp @hovers
@turns_away:
	lda #50
	sta e_state
	stz e_xspeed
	stz e_yspeed
	stz e_frame
	lda #TIME(2)
	sta e_animtimer
	PICTURE_CHANGED
	HOLD 0				; it stands for a step
	jmp @end

; State 20: its count begins at a number by chance
@begins:
	inc a
	sta e_state
	lda #TIME(151)
	jsr random_below
	sta e_timer
	lda #2
	sta e_frame
	stz e_animtimer
	PICTURE_CHANGED
	jmp @aims

@begins_flash:
	inc a
	sta e_state
	stz e_timer
	stz e_animtimer
	lda #4
	sta e_frame
	PICTURE_CHANGED
@flashes:
	lda e_timer
	inc a
	sta e_timer
	cmp #RED_BOW_FLASHES + 1
	bcs @shoots
	lda e_animtimer
	inc a
	sta e_animtimer
	lsr a
	bcs @to_hovers_2		; they change with every even number
	lsr a
	lda #4
	bcc :+
	dec a
:	cmp e_frame
	beq @to_hovers_2
	sta e_frame
	PICTURE_CHANGED
@to_hovers_2:
	jmp @hovers
; The arrow, straight to its side
@shoots:
	inc e_animtimer
	lda #40
	sta e_state
	lda #5
	sta e_frame
	PICTURE_CHANGED
	NEW_HERE
	stz new_parent
	stz new_yspeed
	lda e_dir
	cmp #DIR_LEFT
	bne @shoots_right
	sta new_dir
	lda #.loword(-RED_BOW_ARROW)
	bra @arrow_flies
@shoots_right:
	stz new_dir
	lda #RED_BOW_ARROW
@arrow_flies:
	sta new_xspeed
	MAKE TYPE_BUTE_ARROW, 409
	jmp @hovers

; State 0: its place is 128 pixels further on, and it swings into it by two speeds by chance
@first:	inc e_state
	lda e_y
	sta e_ymark
	lda e_y + 2
	sta e_ymark + 2
	lda e_dir
	cmp #DIR_LEFT
	bne @place_right
	lda e_x
	sec
	sbc #.loword(RED_BOW_ON)
	sta e_xmark
	lda e_x + 2
	sbc #.hiword(RED_BOW_ON)
	bra @place_known
@place_right:
	lda e_x
	clc
	adc #.loword(RED_BOW_ON)
	sta e_xmark
	lda e_x + 2
	adc #.hiword(RED_BOW_ON)
@place_known:
	sta e_xmark + 2
	HOLD HOLD_ACROSS | HOLD_DOWN
	RED_BOW_START
	sta e_yspeed
	RED_BOW_START
	sta e_xspeed
	jmp @comes
@end:	BETWEEN_ENDS e_bow_rest_x, e_bow_rest_y
