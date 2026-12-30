; Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
;
; What lies there to be picked up: missiles (86) and hearts (87). An enemy leaves one that looks left: it turns, blinks after 500 steps, is a flash
; for the last three and gone after 550. The map has put the others there, and they wait for ever. It hangs still, but where the background rushes
; to the left it is blown away. Picking it up is Quote's contact (after.s).
; e_state: 1 = it is blown away. e_timer = steps it has lived. pickup_seen: it has had its first step; the types' files give it its place.
.if .not .definedmacro(PICKUP)
PICKUP_WAIT	= 2
PICKUP_BLINKS	= 500
PICKUP_FLASHES	= 547
PICKUP_ENDS	= 550
PICKUP_PULL	= ACCEL(8)
PICKUP_DOWN	= SPEED($20)
PICKUP_FROM	= SPEED($7F)
PICKUP_TO	= SPEED($100)
PICKUP_BACK	= SPEED($40)

; PICKUP: the whole routine. With e_exp = large it shows the sprite large_sprite; flash_sprite = the sprite of the smoke.
.macro PICKUP large, large_sprite, flash_sprite
	.local @on, @begun, @turns, @here, @windy, @stays, @same, @old, @hides, @flash, @gone, @first, @blown, @rushes
	lda e_pickup_seen
	beq @first
	lda a:back_kind
	cmp #2 * 5			; the backgrounds' kinds 5 and 6
	bcs @windy
@here:	lda e_dir
	dec a
	bne @stays			; the map's
	unless_tick @stays
	lda e_timer
	inc a
	sta e_timer
	cmp #PICKUP_BLINKS + 1
	bcs @old
@turns:	lda e_animtimer
	inc a
	cmp #PICKUP_WAIT + 1
	bcc @same
	lda e_frame
	eor #1
	sta e_frame
	PICTURE_IS_A
	lda #0
@same:	sta e_animtimer
@stays:	NEXT_OBJECT

@windy:	cmp #2 * 6 + 1
	bcs @here
	jmp @blown

; Its first step
@first:	inc e_pickup_seen
	lda e_exp
	cmp #large
	bne @begun
	SPRITE large_sprite
@begun:	lda a:back_kind
	cmp #2 * 5
	bcc @here
	bra @windy

; It has lived for more than 500 steps
@old:	cmp #PICKUP_FLASHES + 1
	bcs @flash
	and #2				; two steps seen, two not
	bne @hides
	lda e_behind
	cmp #NOT_DRAWN
	bne @on
	SHOW
	HOLD_BY_SPEED			; hide and show lose the flags of the link: a blown one says it again (as 001_xp.inc)
@on:	jmp @turns
@hides:	lda e_behind
	cmp #NOT_DRAWN
	beq @on
	HIDE
	jmp @turns
@flash:	cmp #PICKUP_ENDS + 1
	bcs @gone
	stz e_frame			; the first picture of the smoke
	PICTURE_CHANGED
	cmp #PICKUP_FLASHES + 1
	beq :+
	NEXT_OBJECT			; @stays is too far for a branch now
:	SPRITE flash_sprite
	SHOW
	HOLD_BY_SPEED
	NEXT_OBJECT
@gone:	OBJECT_ENDS

; The background rushes to the left: it goes with it, back from walls, until it is out of the picture
@blown:	lda e_state
	bne @rushes
	inc e_state
	ldx #.loword(-PICKUP_DOWN)
	ldy #PICKUP_DOWN
	jsr random_between
	sta e_yspeed
	ldx #PICKUP_FROM
	ldy #PICKUP_TO
	jsr random_between
	sta e_xspeed
	HOLD HOLD_ACROSS | HOLD_DOWN
@rushes:
	lda e_xspeed
	sec
	sbc #PICKUP_PULL
	bit e_touch
	bvc :+
	lda #PICKUP_TO
:	sta e_xspeed
	lda e_touch
	and #TOUCH_UP
	beq :+
	lda #PICKUP_BACK
	sta e_yspeed
:	lda e_touch
	bpl :+
	lda #.loword(-PICKUP_BACK)
	sta e_yspeed
:	lda e_x + 1
	cmp #80 * MID			; past the left edge of the picture
	bmi @gone
	MOVE_X
	MOVE_Y
	jmp @here
.endmacro
.endif
