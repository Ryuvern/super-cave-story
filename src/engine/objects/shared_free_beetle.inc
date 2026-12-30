; Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
;
; The beetles that fly in from the side (types 8, 210), and the flight of the giant ones (58, 208: shared_giant_beetle.inc). Its place in the room
; is where Quote has to come: until then it waits there, unseen (state 0). Then it comes from 256 pixels beside him and flies at him, up and down
; around the height of that place (state 1).
; e_ymark = that height, beetle_waits = 1: it waits already and is out of sight. Their speeds are the original's own, and they are shown between two
; of its steps (shared_between.inc); beetle_rest_x and beetle_rest_y are what is left of the last one.
.if .not .definedmacro(FREE_BEETLE)
.include "shared_between.inc"
OWN_FIELDS
OWN "beetle_waits", 2
OWN "beetle_side", 2			; the giant one's
OWN "beetle_rest_x", 2
OWN "beetle_rest_y", 2
BEETLE_COMES	= POS($2000)		; Quote is so near to its place
BEETLE_BESIDE	= POS($20000)
FREE_BEETLE_PULL	= POS($10)
FREE_BEETLE_FASTEST	= POS($2FF)
BEETLE_WAVE	= POS(8)		; the pull up and down

; BEETLE_ON, BEETLE_BACK: its way of this step in one direction; BEETLE_ON for a speed that is not below 0, BEETLE_BACK for one that is.
; In:      A = the speed; half = 1: it goes only half of it, rounded towards 0, because it shakes from a hit; `done` = where to go on, or the next
;          line.
; Changes: A.
.macro BEETLE_ON pos, half, done
	.if half
	lsr a
	.endif
	clc
	adc pos
	sta pos
	bcc done
	inc pos + 2
.endmacro
.macro BEETLE_BACK pos, half, done
	.if half
	inc a
	beq done
	sec
	ror a
	.endif
	clc
	adc pos
	sta pos
	bcs done
	dec pos + 2
.endmacro

; BEETLE_FLIES: one step of its flight: pulled towards Quote across, and towards the height of its place down and up.
; In:      highest = the highest speed of its wave; half = 1: it shakes from a hit; `done` = where it ends. waits, shaken, touches: ways out of the
;          routine's first lines that are too long for a branch; they stand here where nothing runs through, and jump to @waiting, @shakes and
;          @touching of the routine.
; Changes: A.
.macro BEETLE_FLIES highest, half, done, waits, shaken, touches
	.local @same_x, @left, @right, @turn_left, @turn_right, @left_on, @right_back, @same_y, @above, @below, @above_back, @below_on, @y, @to_right, @to_left
	lda p_x + 1			; the second bytes decide, except within half a pixel
	cmp e_x + 1
	beq @same_x
	bmi @left
@right:	lda e_dir
	bne @turn_right
@to_right:
	lda e_xspeed
	clc
	adc #FREE_BEETLE_PULL
	bmi @right_back
	cmp #FREE_BEETLE_FASTEST + 1
	bcc :+
	lda #FREE_BEETLE_FASTEST
:	sta e_xspeed
	BEETLE_ON e_x, half, @y
	bra @y
	.ifnblank waits
waits:	jmp @waiting
shaken:	jmp @shakes
	.endif
	.ifnblank touches
touches:
	jmp @touching
	.endif
@same_x:
	sep #$20
	.a8
	lda p_x
	cmp e_x
	rep #$20
	.a16
	bcs @right
@left:	lda e_dir
	beq @turn_left
@to_left:
	lda e_xspeed
	clc
	adc #.loword(-FREE_BEETLE_PULL)
	bpl @left_on
	cmp #.loword(-FREE_BEETLE_FASTEST)
	bcs :+
	lda #.loword(-FREE_BEETLE_FASTEST)
:	sta e_xspeed
	BEETLE_BACK e_x, half, @y
	bra @y
@turn_right:
	stz e_dir
	PICTURE_CHANGED
	bra @to_right
@right_back:				; it still flies the other way
	sta e_xspeed
	BEETLE_BACK e_x, half, @y
	bra @y
@turn_left:
	lda #DIR_LEFT
	sta e_dir
	PICTURE_CHANGED
	bra @to_left
@left_on:
	sta e_xspeed
	BEETLE_ON e_x, half, @y

; Up and down
@y:	lda e_y + 1
	cmp e_ymark + 1
	beq @same_y
	bmi @above
@below:	lda e_yspeed
	sec
	sbc #BEETLE_WAVE
	bpl @below_on
	cmp #.loword(-POS(highest))
	bcs :+
	lda #.loword(-POS(highest))
:	sta e_yspeed
	BEETLE_BACK e_y, half, done
	bra done
@same_y:
	sep #$20
	.a8
	lda e_y
	cmp e_ymark
	rep #$20
	.a16
	bcs @below
@above:	lda e_yspeed
	clc
	adc #BEETLE_WAVE
	bmi @above_back
	cmp #POS(highest) + 1
	bcc :+
	lda #POS(highest)
:	sta e_yspeed
	BEETLE_ON e_y, half, done
	bra done
@above_back:
	sta e_yspeed
	BEETLE_BACK e_y, half, done
	bra done
@below_on:
	sta e_yspeed
	BEETLE_ON e_y, half, done
.endmacro

; BEETLE_BETWEEN: behind its step: it is shown between two of them, by its speed or half of it. Changes A, X.
.macro BEETLE_BETWEEN
	BETWEEN_PART
	SHOWN_HALF e_x, e_xspeed, e_beetle_rest_x
	SHOWN_HALF e_y, e_yspeed, e_beetle_rest_y
.endmacro

; FREE_BEETLE: the whole routine of 8 and 210. highest: the highest speed of its wave, the original's number, $100 or $200. It begins with that,
; upwards.
.macro FREE_BEETLE highest
	.local @to_wait, @to_shake, @hides, @near, @right, @comes, @moved, @shaken_moved, @picture, @between, @end
	BETWEEN_BEGINS e_beetle_rest_x, e_beetle_rest_y
	lda e_state
	beq @to_wait
	lda e_shaking
	bne @to_shake
	BEETLE_FLIES highest, 0, @moved, @to_wait, @to_shake
@moved:	lda e_animtimer			; two pictures, two steps each
	bne @picture
	inc a
	sta e_animtimer
	bra @between
@picture:
	stz e_animtimer
	lda e_frame
	eor #1
	sta e_frame
	PICTURE_IS_A
@between:
	BEETLE_BETWEEN
@end:	NEXT_OBJECT
; State 0: it waits for Quote
@waiting:
	WITHIN e_x, p_x, BEETLE_COMES, @hides
	bra @near
@hides:	lda e_beetle_waits		; most of them, most of the time
	bne @end
	inc e_beetle_waits
	stz e_damage
	stz e_xspeed
	stz e_yspeed
	BITS_OFF BIT_SHOOTABLE
	HIDE
	NEXT_OBJECT
; Quote is there: it comes from the side that it does not look to
@near:	inc e_state
	BITS_ON BIT_SHOOTABLE
	lda #2
	sta e_damage
	lda e_y
	sta e_ymark
	lda e_y + 2
	sta e_ymark + 2
	lda #.loword(-POS(highest))
	sta e_yspeed
	lda e_dir
	cmp #DIR_LEFT
	bne @right
	ldx #.loword(BEETLE_BESIDE)	; it comes from his right
	ldy #.hiword(BEETLE_BESIDE)
	lda #.loword(-FREE_BEETLE_FASTEST)
	bra @comes
@right:	ldx #.loword(-BEETLE_BESIDE)
	ldy #.hiword(-BEETLE_BESIDE)
	lda #FREE_BEETLE_FASTEST
@comes:	sta e_xspeed
	txa
	clc
	adc p_x
	sta e_x
	tya
	adc p_x + 2
	sta e_x + 2
	SHOW
	HOLD HOLD_ACROSS | HOLD_DOWN
	lda e_animtimer			; it does not move in this step
	inc a
	cmp #2
	bcc :+
	lda e_frame
	eor #1
	sta e_frame
	PICTURE_CHANGED
	lda #0
:	sta e_animtimer
	NEXT_OBJECT

@shakes:
	BEETLE_FLIES highest, 1, @shaken_moved
@shaken_moved:
	jmp @moved
.endmacro
.endif
