; Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
;
; Contact of the player with something solid, his hurt, and the start of a script. One copy for all: after.s puts the numbers of the
; object into w_*, so nothing here reads a record. w_dx, w_dy = player - object.
;
; For all routines here: SA-1, A and X 16 bits, DB = 0, any D, and D stays: it is the object's page while the walk calls. A and the flags are lost.
; w_back = how far the object's box reaches to the side: its back counts for both sides, as in the original. w_upper, w_lower = how far up and down.
.include "engine.inc"
.include "walk.inc"
.segment "WALK"

PUSH		= SPEED($200)		; what a soft object adds to his speed in each step
HARD_LANDING	= SPEED($400)		; faster than this against a hard one makes a noise
HURT_JUMP	= SPEED($400)
SAFE_TIME	= FRAMES(128)		; the player's routine counts it down, in every frame

; Goes to `no` unless 0 < w_* - near < side: the player's side stands between the middle of the object and its edge.
.macro BETWEEN value, near, side, no
	lda value
	sec
	sbc #.loword(near)
	beq no
	cmp side
	bcs no
.endmacro

; solid_soft: 0x4187F0. An object that he can walk through slowly: it pushes his speed, and carries him when he falls on it.
; In:      w_dx, w_dy, w_back, w_upper, w_lower, w_xspeed, w_yspeed, w_bits
; Out:     A and w_touch = the sides of his that touch it, TOUCH_*; TOUCH_FLOOR when it carries him
; Changes: Y, w_1, his speed, and his place when it carries him (with what place_player and move_player_y change)
; Keeps:   X
solid_soft:
	stz w_touch
	; Side by side: how far he is above and below, less 3 pixels at both ends
	lda w_upper
	clc
	adc w_lower
	adc #.loword(PLAYER_TOP + PLAYER_BOTTOM - 2 * 3 * PIXEL)
	sta w_1
	lda w_dy
	clc
	adc w_upper
	clc
	adc #.loword(PLAYER_BOTTOM - 3 * PIXEL)
	beq @above_below
	cmp w_1
	bcs @above_below
	BETWEEN w_dx, PLAYER_SIDE, w_back, @not_left
	lda p_xspeed			; not when he is faster than a push to the right already
	bmi @push_right
	cmp #PUSH
	bcs @touches_left
@push_right:
	clc
	adc #PUSH
	sta p_xspeed
@touches_left:
	lda #TOUCH_LEFT
	tsb w_touch
@not_left:	; the right side counts from a pixel further in
	lda #.loword(1 * PIXEL - PLAYER_SIDE)
	sec
	sbc w_dx
	beq @above_below
	cmp w_back
	bcs @above_below
	lda p_xspeed			; the same to the left
	bpl @push_left
	cmp #.loword(1 - PUSH)
	bcc @touches_right
@push_left:
	sec
	sbc #PUSH
	sta p_xspeed
@touches_right:
	lda #TOUCH_RIGHT
	tsb w_touch
@above_below:
	; Above or below: how far he is to its sides, again less 3 pixels at both ends
	lda w_back
	asl a
	clc
	adc #.loword(2 * PLAYER_SIDE - 2 * 3 * PIXEL)
	sta w_1
	lda w_dx
	clc
	adc w_back
	clc
	adc #.loword(PLAYER_SIDE - 3 * PIXEL)
	beq @done
	cmp w_1
	bcs @done
	BETWEEN w_dy, PLAYER_TOP, w_lower, @not_up
	lda p_yspeed			; his head is at it: he does not go up any more
	bpl :+
	stz p_yspeed
:	lda #TOUCH_UP
	tsb w_touch
@not_up:
	jsr stand
@done:
	lda w_touch
	rts

; stand: his feet are between the top of the object and 3 pixels below its middle: does it carry him? Only while he does not stand on the ground
; himself and comes nearer to it: his speed down is greater than its own. BIT_BOUNCY throws him up instead. In: as solid_soft. Changes Y, w_1,
; w_touch (TOUCH_FLOOR), his place and speed. Keeps X
stand:
	lda w_dy
	clc
	adc w_upper
	clc
	adc #PLAYER_BOTTOM		; > 0
	beq @no
	pha				; less than from its top to 3 pixels below its middle?
	lda w_upper
	clc
	adc #3 * PIXEL
	sta w_1
	pla
	cmp w_1
	bcc @on
@no:	rts
@on:
	lda w_bits
	and #BIT_BOUNCY
	beq @carry
	lda w_yspeed			; it throws him up, faster than it goes itself
	sec
	sbc #PUSH
	sta p_yspeed
	bra @touch
@carry:
	lda p_touch
	bmi @no				; TOUCH_FLOOR: he stands on the ground
	lda w_yspeed
	sec
	sbc p_yspeed			; both far below 32 K
	bpl @no
	jsr on_top
	lda w_yspeed
	sta p_yspeed
	lda w_xspeed			; and rides along
	jsr move_player_x
@touch:
	lda #TOUCH_FLOOR
	tsb w_touch
	rts

; on_top: he stands on the object, one pixel into it: p_y moves by what is missing. In: w_upper, w_dy. Changes as move_player_y
on_top:
	lda #.loword(1 * PIXEL - PLAYER_BOTTOM)
	sec
	sbc w_upper
	sec
	sbc w_dy
	jmp move_player_y

; move_player_y: he moves by A (signed, in units): p_y, and the bounds of the contact that hang on it, p_low_y and p_point_y, so that the objects
; behind this one in the walk meet him where he is now. Keeps X. Changes Y = 0 or -1
move_player_y:
	ldy #0
	cmp #$8000
	bcc :+
	dey
:	clc
	adc p_y
	sta p_y
	tya
	adc p_y + 2
	sta p_y + 2
	lda p_y + 1
	sec
	sbc reach_y
	sta p_low_y
	lda p_y
	clc
	adc #PLAYER_POINT
	sta p_point_y
	rts
; move_player_x: the same across: p_x, and what place_player makes of it. Keeps X. Changes Y = 0 or -1
move_player_x:
	ldy #0
	cmp #$8000
	bcc :+
	dey
:	clc
	adc p_x
	sta p_x
	tya
	adc p_x + 2
	sta p_x + 2
	jmp place_player

; solid_hard: 0x418C20. Whether he is beside it or above and below follows from the slope of the line between the two middles against
; that of the hit box: top / back < |dy| / |dx|. As products, so that nothing is rounded. Beside it he is put out
; at once and goes no further into it.
; In:      as solid_soft, but for w_bits, which only stand reads
; Out:     A and w_touch = the sides of his that touch it, TOUCH_*
; Changes: X, Y, w_1, w_2, his place and speed, the arithmetic unit's words
solid_hard:
	stz w_touch
	; w_1, w_2 = |dy| * back, and against it |dx| * top
	lda w_dy
	bpl :+
	eor #$FFFF
	inc a
:	sta FACTOR_1
	lda w_back
	bne :+
	lda #1				; as in the original
:	sta FACTOR_2
	nop
	nop
	lda PRODUCT
	sta w_1
	lda PRODUCT + 2
	sta w_2
	lda w_dx			; the same for |dx|, which is at least 1
	bpl @right_of_it
	eor #$FFFF
	inc a
	bra @dx_known
@right_of_it:
	bne @dx_known
	lda #1
@dx_known:
	sta FACTOR_1
	lda w_upper
	sta FACTOR_2
	nop
	nop
	lda PRODUCT
	cmp w_1
	lda PRODUCT + 2
	sbc w_2
	bcc @over_or_under
	jmp beside
@over_or_under:
; Above or below
	lda w_back
	clc
	adc #PLAYER_SIDE
	asl a
	sta w_1				; |dx| < back + his side: 0 < dx + both < 2 * both
	lsr a
	clc
	adc w_dx
	beq @done
	cmp w_1
	bcs @done
	BETWEEN w_dy, PLAYER_TOP, w_lower, @not_up
	lda p_yspeed			; does it come down faster than he does?
	sec
	sbc w_yspeed
	bpl @no_push
	lda w_lower			; it comes down on him: p_y = its bottom + his top + 1 pixel
	clc
	adc #PLAYER_TOP + 1 * PIXEL
	sec
	sbc w_dy
	jsr move_player_y
	lda w_yspeed
	sta p_yspeed
	bra @up
@no_push:
	lda p_yspeed			; no: when he jumps against it, that ends his jump
	bpl @up
	stz p_yspeed
@up:	lda #TOUCH_UP
	tsb w_touch
@done:	lda w_touch
	rts
; He is over it: when he was fast he lands with a noise. In the flying battery he always stands on it, otherwise stand asks
@not_up:
	lda w_dy			; his feet on it?
	clc
	adc w_upper
	clc
	adc #PLAYER_BOTTOM
	beq @done
	pha
	lda w_upper
	clc
	adc #3 * PIXEL
	sta w_1
	pla
	cmp w_1
	bcs @done
	lda p_yspeed			; how fast does he meet it?
	sec
	sbc w_yspeed
	bmi :+
	cmp #HARD_LANDING + 1
	bcc :+
	lda #23
	ENGINE_CALL sound_new
:	lda p_unit
	cmp #1
	bne :+
	jsr on_top
	lda #TOUCH_FLOOR
	tsb w_touch
	bra @done
:	jsr stand
	bra @done

; beside: the second half of solid_hard: he is to the left or right of it, and is put out to that side
beside:
	lda w_upper			; |dy|: 0 < dy + top + his bottom < both boxes
	clc
	adc w_lower
	adc #PLAYER_TOP + PLAYER_BOTTOM
	sta w_1
	lda w_dy
	clc
	adc w_upper
	clc
	adc #PLAYER_BOTTOM
	beq @done
	cmp w_1
	bcs @done
	BETWEEN w_dx, PLAYER_SIDE, w_back, @not_left
	lda p_xspeed			; he does not go to the left faster than it does
	sec
	sbc w_xspeed
	bpl :+
	lda w_xspeed
	sta p_xspeed
:	lda w_back			; out to its right side
	clc
	adc #PLAYER_SIDE
	sec
	sbc w_dx
	jsr move_player_x
	lda #TOUCH_LEFT
	tsb w_touch
	bra @done			; both sides at once cannot be
@not_left:
	lda #.loword(-PLAYER_SIDE)
	sec
	sbc w_dx
	beq @done
	cmp w_back
	bcs @done
	lda w_xspeed			; nor to the right
	sec
	sbc p_xspeed
	bpl :+
	lda w_xspeed
	sta p_xspeed
:	lda #.loword(-PLAYER_SIDE)	; out to its left side
	sec
	sbc w_back
	sec
	sbc w_dx
	jsr move_player_x
	lda #TOUCH_RIGHT
	tsb w_touch
@done:	lda w_touch
	rts

; player_hurt: he loses A life, unless he is safe from the last time. 0x419910. What it does to his weapon, his stars and the picture follows from the
; event. With the last life he is dead: event 40 of the scripts. Changes X, Y, w_1.
player_hurt:
	ldx p_invincible
	bne @done
	sta w_1
	lda #PLAYER_ASKS
	trb p_flags
	lda #SAFE_TIME
	sta p_invincible
	lda p_unit			; the hit throws him up, but not in the flying battery
	cmp #1
	beq :+
	lda #.loword(-HURT_JUMP)
	sta p_yspeed
:	lda p_hp
	sec
	sbc w_1
	sta p_hp
	lda #SOUND_HURT
	ENGINE_CALL sound_new
	; This event has a place of its own, so it is never lost
	lda #EVENT_HURT
	ldy w_1
	jsr event_kept
	lda p_hp			; 0 or less: dead
	beq @dead
	bpl @done
@dead:
	stz p_flags
	lda #EVENT_DEATH
	sta f:EVENTS + 14,x		; in the same event: he died of it
	lda #40
	jsr script_start
@done:
	rts

; event_kept: like event_new for kind A and number Y, but it may use the last place of all, and it writes his place, and a 0 into its
; last word. Out: X = its place; without one, nothing is written. Changes A. Keeps Y
event_kept:
	ldx event_end
	cpx #EVENT_SPACE
	bcs @done			; twice in one step: only after his death
	sta f:EVENTS,x
	tya
	sta f:EVENTS + 2,x
	lda #0
	sta f:EVENTS + 14,x
	lda p_x
	sta f:EVENTS + 4,x
	lda p_x + 2
	sta f:EVENTS + 6,x
	lda p_y
	sta f:EVENTS + 8,x
	lda p_y + 2
	sta f:EVENTS + 10,x
	txa
	clc
	adc #EVENT_SIZE
	sta event_end
@done:
	rts

; script_start: script A runs from the next step on; everybody who asks sees at once that one runs. 0x421990. He is no longer safe. Keeps X, Y.
script_start:
	sta script_wanted
	lda #GAME_SCRIPT | 1
	tsb game_flags
	stz p_invincible
	rts
