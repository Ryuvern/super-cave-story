; Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
;
; TYPES 31
; NAME bat_hang
; BANK 1
; BETWEEN x=hang_rest_x y=hang_rest_y
; The bat that hangs from the ceiling (type 31), in Grasstown and in the Waterway. When the player has been below it and goes on, or when it is hit, it
; lets itself fall, and flies after him up and down around the height that it has reached. Now and then it opens its eyes. The original's 0x42C4C0.
; States: 0 new, 1 hangs, 2 its eyes are open, 3 he is below it, or has been, 4 falls, 5 flies.
; e_ymark = that height, e_timer = steps with open eyes, or of its fall. While a wall stops it, HANG_WALLED stands in e_animtimer as well, so
; that its next count of pictures tells the drawing that it may move across again: free flight pays nothing for it.
; Its speeds are the original's own, and it is shown between two of its steps (shared_between.inc).
.include "shared_long.inc"
.include "shared_between.inc"
OWN_FIELDS
OWN "hang_rest_x", 2
OWN "hang_rest_y", 2
.include "shared_chance.inc"
.include "shared_hover.inc"
HANG_BELOW_X	= POS($1000)
HANG_ABOVE	= POS($1000)
HANG_BELOW	= POS($C000)
HANG_LEAVES	= POS($2800)
HANG_LOOKS	= TIME(8)
HANG_FALL	= POS($20)
HANG_FALLS	= POS($5FF)
HANG_FALLS_FOR	= TIME(20)
HANG_REACHES	= POS($2000)
HANG_FASTEST	= POS($200)
HANG_SWINGS	= POS($10)
HANG_MOST_Y	= POS($200)
HANG_PICTURE	= TIME(2)
HANG_WALLED	= $C000

; It flies after him: across towards him, up and down around its height. A wall below or above throws it back
.macro HANG_FLIES pull
	.local @left, @right, @same, @below, @turns_left, @turns_right, @down, @up, @store, @store_down, @height, @touches, @free, @floor, @moves
	lda p_x + 1
	cmp e_x + 1
	beq @same
	bmi @left
@right:	lda e_dir
	bne @turns_right
@up:	lda e_xspeed
	clc
	adc #pull
	bmi @store
	cmp #HANG_FASTEST + 1
	bcc @store_down
	lda #HANG_FASTEST
	clc
@store_down:
	sta e_xspeed
	adc e_x
	sta e_x
	bcc @height
	inc e_x + 2
	bra @height
@turns_right:
	stz e_dir			; DIR_RIGHT
	PICTURE_CHANGED
	bra @up
@turns_left:
	lda #DIR_LEFT
	sta e_dir
	PICTURE_CHANGED
	bra @down
@same:	sep #$20
	.a8
	lda p_x
	cmp e_x
	rep #$20
	.a16
	bcc @left
	bne @right
	stz e_dir			; just at his place: it looks to the right, and its speed stays
	PICTURE_CHANGED
	lda e_xspeed
	bmi @store
	clc
	bra @store_down
@left:	lda e_dir
	dec a
	bne @turns_left
@down:	lda e_xspeed
	sec
	sbc #pull
	bmi @below
	clc
	bra @store_down
@below:	cmp #.loword(-HANG_FASTEST)
	bcs @store
	lda #.loword(-HANG_FASTEST)
@store:	sta e_xspeed
	clc
	adc e_x
	sta e_x
	bcs @height
	dec e_x + 2
@height:
	lda e_touch
	bne @touches
@free:	HOVER e_y, e_yspeed, e_ymark, HANG_SWINGS, HANG_MOST_Y, OVER
	jmp @finish
@touches:
	bit #TOUCH_LEFT | TOUCH_RIGHT
	beq :+
	HOLD HOLD_DOWN
	lda e_animtimer
	ora #HANG_WALLED
	sta e_animtimer
	lda e_touch
:	bit #TOUCH_UP
	beq @floor
	lda #HANG_FASTEST
	bra @moves
@floor:	asl a				; TOUCH_FLOOR
	jcc @free
	lda #.loword(-HANG_FASTEST)
@moves:	sta e_yspeed
	MOVE_BY_A e_y
	jmp @finish
.endmacro

	ROUTINE bat_hang
	FLIES_BEGINS e_hang_rest_x, e_hang_rest_y
	lda e_state
	dec a
	jne @other
@hangs:
	RANDOM_IS 121, 10, @opens
@watches:
	WITHIN e_x, p_x, HANG_BELOW_X, @far
	bra @near
@far:	jmp @finish
@opens:	lda #2
	sta e_state
	stz e_timer
	lda #1
	sta e_frame
	PICTURE_CHANGED
	bra @watches
; Near enough across: is he below it, too, or a little above?
@near:	lda e_y + 1
	sec
	sbc p_y + 1
	WITHIN_2 e_y, p_y, HANG_BELOW, HANG_ABOVE, @far
	lda #3				; he is below it
	sta e_state
	stz e_frame
	PICTURE_CHANGED
	jmp @finish

; A = e_state - 1
@other:	cmp #4
	beq @to_flies
	dec a
	beq @looks
	dec a
	beq @waits
	dec a
	jeq @falls
	inc e_state			; its first step
	jmp @hangs
@to_flies:
	jmp @flies
@looks:
	lda e_timer
	inc a
	sta e_timer
	cmp #HANG_LOOKS + 1
	bcc @still
	lda #1
	sta e_state
	stz e_frame
	PICTURE_CHANGED
@still:	jmp @finish

; 3: it waits until he is 20 pixels away to one side, or until it is hit
@waits:	lda e_shaking			; until he goes on
	bne @lets_go
	WITHIN_ANY e_x, p_x, HANG_LEAVES + 1, HANG_LEAVES + 1, @lets_go
	jmp @finish
@lets_go:
	lda #1
	sta e_frame
	PICTURE_CHANGED
	stz e_animtimer
	stz e_timer
	lda #4
	sta e_state
	HOLD HOLD_DOWN
	jmp @finish

; 4: it falls for 20 steps at least, unless the floor comes first; then it spreads its wings as soon as it is not far above him
@falls:	lda e_yspeed
	clc
	adc #HANG_FALL
	cmp #HANG_FALLS + 1
	bcc :+
	lda #HANG_FALLS
:	sta e_yspeed
	inc e_timer
@reaches:
	bit e_touch			; the floor, or 16 pixels above him
	bmi @lands
	lda e_timer
	cmp #HANG_FALLS_FOR
	bcc @sinks
	lda p_y
	sec
	sbc e_y
	tax
	lda p_y + 2
	sbc e_y + 2
	bmi @spreads
	bne @sinks
	cpx #HANG_REACHES
	bcs @sinks
	bra @spreads
@lands:	lda #.loword(-HANG_FASTEST)
	sta e_yspeed
@spreads:
	stz e_animtimer
	lda #2
	sta e_frame
	PICTURE_CHANGED
	lda #5
	sta e_state
	lda e_y
	sta e_ymark
	lda e_y + 2
	sta e_ymark + 2
	HOLD HOLD_ACROSS | HOLD_DOWN
@sinks:	MOVE_Y
	jmp @finish

; 5. e_animtimer is below 0 while HANG_WALLED stands in it
@flies:	lda e_animtimer			; three pictures, two steps each
	inc a
	cmp #HANG_PICTURE
	bcc @same
	bmi @walled
@next:	lda e_frame
	inc a
	cmp #5
	bcc :+
	lda #2
:	sta e_frame
	PICTURE_IS_A
	lda #0
	bra @same
@walled:				; it was at a wall: if it still is, HANG_FLIES says so again
	and #.loword(~HANG_WALLED)
	tay
	HOLD HOLD_ACROSS | HOLD_DOWN
	tya
	cmp #HANG_PICTURE
	bcs @next
@same:	sta e_animtimer
	HANG_FLIES POS($10)
@finish:	FLIES_ENDS e_hang_rest_x, e_hang_rest_y
