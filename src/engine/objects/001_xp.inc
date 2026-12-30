; Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
;
; TYPES 1
; NAME xp
; BANK 1
; BETWEEN x=xp_rest_x y=xp_rest_y
; SPRITES 99 100 101
; Experience (type 1): a triangle that a beaten enemy leaves. It hops about, blinks after 400 steps and is gone after 500. The original's 0x46F2B0
; makes it (exp_drop, helpers.s), 0x4265B0 moves it. States: 0 new, 1 it moves.
; e_exp = 1, 5 or 20: how large it looks. e_timer = steps it has lived, e_timer2 = steps in a row in which it touches a wall or the floor.
; Picking it up is Quote's contact (after.s). Its picture n is the original's n - 1, and 0 the original's last one.
; Where the background rushes to the left (Ironhead's stream, the Outer Wall) it is blown to the left instead, bounces from floor and ceiling and is
; gone as soon as it is less than 80 pixels from the left edge of the room.
; Its speeds are the original's own, and it is shown between two of its steps (shared_between.inc).
.include "shared_moves.inc"		; HOLD_ON
.include "shared_between.inc"
OWN_FIELDS
OWN "xp_rest_x", 2
OWN "xp_rest_y", 2

XP_FALLS	= POS($2A)
XP_SINKS	= POS($15)
XP_FASTEST	= POS($5FF)
XP_HOPS		= POS($280)		; up from the floor, in each step in which it touches it
XP_CLIMBS	= POS($200)		; one pixel: a way and no speed
XP_ACROSS	= POS($200)		; its first speeds
XP_UP		= POS($400)
XP_BLOWN	= POS(8)		; where the background rushes to the left
XP_BLOWN_DOWN	= POS($80)
XP_BLOWN_FROM	= POS($7F)
XP_BLOWN_TO	= POS($100)
XP_BLOWN_BACK	= POS($40)
XP_TWO_THIRDS	= 21846			; of 65536 for the double: exact for every speed that it can have
XP_BLINKS	= 400
XP_ENDS		= 500
XP_WAIT		= 2			; a picture stays for 3 steps
XP_PICTURES	= 6

; A = -A. Changes nothing else
.macro XP_NEGATE
	eor #$FFFF
	inc a
.endmacro
	ROUTINE xp
	FLIES_BEGINS e_xp_rest_x, e_xp_rest_y, SPEEDS
	lda a:back_kind
	cmp #2 * 5			; the backgrounds' kinds 5 and 6
	bcs @windy
@here:	lda e_state
	bne @is_flying
	jmp @first
@windy:	cmp #2 * 6 + 1
	bcs @here
	jmp @blown
; It touches nothing: it falls
@is_flying:
	lda e_touch
	bit #TOUCH_LEFT | TOUCH_RIGHT | TOUCH_UP | TOUCH_FLOOR | TOUCH_WATER
	beq @falls_freely
	jmp @touches
@falls_freely:	stz e_timer2
	lda e_yspeed
	clc
	adc #XP_FALLS
	cmp #XP_FASTEST + 1
	bmi @keeps_speed
	lda #XP_FASTEST
@keeps_speed:
	sta e_yspeed
; Falling, touching something or blown by the wind, it comes here with its speeds: it moves, turns its picture and gets older
@moves:	MOVE_X
	MOVE_Y
	lda e_animtimer			; it turns forwards or backwards
	inc a
	cmp #XP_WAIT + 1
	bcc @same
	lda e_dir
	dec a
	bne @back
	lda e_frame
	inc a
	cmp #XP_PICTURES
	bcc @picture
	lda #0
	bra @picture
@back:	lda e_frame
	dec a
	bpl @picture
	lda #XP_PICTURES - 1
@picture:
	sta e_frame
	PICTURE_IS_A
	lda #0
@same:	sta e_animtimer
	lda e_timer
	inc a
	sta e_timer
	cmp #XP_BLINKS + 1
	bcs @old
@end:	jmp @finish

; A = e_timer, more than 400 steps
@old:	cmp #XP_ENDS + 1
	bcc @blinks
	ldx e_frame			; it goes when its last picture has been seen
	bne @blinks
	ldx e_animtimer
	cpx #XP_WAIT
	beq @gone
@blinks:
	and #2				; two steps seen, two not
	bne @hides
	lda e_behind
	cmp #NOT_DRAWN
	bne @end
	SHOW
	HOLD_BY_SPEED
	jmp @finish
@hides:	lda e_behind
	cmp #NOT_DRAWN
	beq @end_2
	HIDE
@end_2:	jmp @finish
@gone:	OBJECT_ENDS

; It touches something. Water halves its fall, a wall or the ceiling that it flies towards turns its speed round, the floor throws it up again and
; slows it
@touches:
	ldx #XP_FALLS
	bit #TOUCH_WATER
	beq :+
	ldx #XP_SINKS
:	txa
	clc
	adc e_yspeed
	sta e_yspeed
	bit e_touch
	bvc @no_left
	lda e_xspeed
	bpl @no_left
	XP_NEGATE
	sta e_xspeed
@no_left:
	lda e_touch
	lsr a				; TOUCH_RIGHT
	bcc @no_right
	lda e_xspeed
	beq @no_right
	bmi @no_right
	XP_NEGATE
	sta e_xspeed
@no_right:
	lda e_touch
	and #TOUCH_UP
	beq @no_up
	lda e_yspeed
	bpl @no_up
	XP_NEGATE
	sta e_yspeed
@no_up:	lda e_touch
	bpl @in_the_air
	SOUND SOUND_CRYSTAL		; and once more below, as the original
	lda #.loword(-XP_HOPS)
	sta e_yspeed
	lda e_xspeed			; two thirds of it, rounded towards 0
	beq @bangs
	bmi @to_the_left
	asl a
	sta FACTOR_1
	lda #XP_TWO_THIRDS
	sta FACTOR_2
	nop
	lda PRODUCT + 2
	bra @slower
@to_the_left:
	XP_NEGATE
	asl a
	sta FACTOR_1
	lda #XP_TWO_THIRDS
	sta FACTOR_2
	lda #0
	sec
	sbc PRODUCT + 2
@slower:
	sta e_xspeed
	bne @bangs
	HOLD HOLD_DOWN			; only up and down from now on
	bra @bangs
@in_the_air:
	and #TOUCH_LEFT | TOUCH_RIGHT
	bne @bangs
	stz e_timer2
	bra @limits
@bangs:	SOUND SOUND_CRYSTAL
	inc e_timer2
@climbs:
	lda e_timer2			; in a block for the third step: it works its way up out of it
	cmp #2 + 1
	bcc @limits
	lda e_y
	sec
	sbc #XP_CLIMBS
	sta e_y
	bcs @limits
	dec e_y + 2
@limits:
	LIMIT e_xspeed, XP_FASTEST
	LIMIT e_yspeed, XP_FASTEST
	jmp @moves

; Its first step in a room without wind: picture, speeds and the way it turns by chance, in the order of the original's draws
@first:	jsr looks_and_begins
	lda #XP_PICTURES - 1
	jsr random_below
	inc a
	sta e_frame
	ldx #.loword(-XP_ACROSS)
	ldy #XP_ACROSS
	jsr random_between
	sta e_xspeed
	ldx #.loword(-XP_UP)
	ldy #0
	jsr random_between
	sta e_yspeed
	lda #2
	jsr random_below
	sta e_dir			; 0 or 1: DIR_RIGHT or DIR_LEFT
	PICTURE_CHANGED
	HOLD_BY_SPEED
	HOLD_ON HOLD_DOWN		; it falls from here on, also the one in 1,025 that begins with a speed of 0
	jmp @here

; In the wind: it starts to the right and is pulled to the left in each step; a wall on its left throws it off to the right
@blown:	lda e_state
	bne @rushes
	jsr looks_and_begins
	lda e_frame
	bne :+
	inc e_frame			; the original's first picture
:	PICTURE_CHANGED
	ldx #.loword(-XP_BLOWN_DOWN)
	ldy #XP_BLOWN_DOWN
	jsr random_between
	sta e_yspeed
	ldx #XP_BLOWN_FROM
	ldy #XP_BLOWN_TO
	jsr random_between
	sta e_xspeed
	HOLD HOLD_ACROSS | HOLD_DOWN
@rushes:
	lda e_xspeed
	sec
	sbc #XP_BLOWN
	bit e_touch
	bvc :+
	lda #XP_BLOWN_TO
:	sta e_xspeed
	lda e_touch
	and #TOUCH_UP
	beq :+
	lda #XP_BLOWN_BACK
	sta e_yspeed
:	lda e_touch
	bpl :+
	lda #.loword(-XP_BLOWN_BACK)
	sta e_yspeed
:	lda e_x + 1
	cmp #80 * MID			; 80 pixels from the left edge of the room
	bmi :+
	jmp @moves
:	OBJECT_ENDS

@finish:	FLIES_ENDS e_xp_rest_x, e_xp_rest_y, FREE, , SPEEDS

; looks_and_begins: the sprite for what it is worth, small (1), middle (5) or large (20), and state 1: it is new no longer.
; Changes: A, X, Y, t_1, e_state, the sprite (e_pics) and its place in the drawing's chain.
looks_and_begins:
	inc e_state
	lda e_exp
	cmp #5
	beq @middle
	cmp #20
	bne @small
	SPRITE 101
@small:	rts
@middle:
	SPRITE 100
	rts
