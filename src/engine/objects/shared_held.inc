; Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
;
; Words for what the drawing has to know of one that a wall may have stopped (HOLD_UNLESS_STOPPED), and for what an object holds in its hand
; (FELL_BY).
.if .not .definedmacro(HOLD_UNLESS_STOPPED)

; FELL_BY: for what an object holds and whose place counts: how much lower the original has the holder (X = its handle) while its child acts. It
; lets one that stands fall by its gravity in each step and puts it back on the floor behind all objects; here it rests (FALL in engine.inc) and
; e_floor keeps that gravity, negative on a slope. A = 0 when it moves by itself, and when it acts behind its child, whose place in the list is
; before its own: then it has not fallen yet (Toroko's block at place 0). 41 cycles. Changes A
.macro FELL_BY
	.local @not, @is, @acted
	lda f:RECORDS + r_touch,x
	bpl @not			; TOUCH_FLOOR
	lda f:RECORDS + r_mode,x	; MODE_RESTS
	ora f:RECORDS + r_yspeed,x
	bne @not
	lda f:RECORDS + r_place,x
	and #.loword(~OBJECT_RESTS)
	cmp e_place
	bcc @acted
	bne @not			; the same: an object asks for itself
@acted:	lda f:RECORDS + r_floor,x
	bpl @is
	eor #$FFFF
	inc a
	bra @is
@not:	lda #0
@is:
.endmacro

; HOLD_UNLESS_STOPPED: HOLD by the speeds as HOLD_BY_SPEED, but not across while a wall beside it stops it: the walls leave it its speed, and with
; HOLD it would shake against the wall. Not for each step: about 55 cycles. Changes A, X, Y
.macro HOLD_UNLESS_STOPPED
	.local @stopped, @slope, @level
	ldy #0
	lda e_touch
	and #TOUCH_LEFT | TOUCH_RIGHT
	bne @stopped
	lda e_xspeed
	beq @stopped
	ldy #CHAIN_CLOSER | HOLD_ACROSS
	lda e_touch			; along a slope it goes up or down without a speed
	and #TOUCH_SLOPE_L | TOUCH_SLOPE_R
	bne @slope
@stopped:
	lda e_yspeed
	beq @level
@slope:	tya
	ora #CHAIN_CLOSER | HOLD_DOWN
	tay
@level:	phy
	ldx e_behind
	lda f:RECORDS + r_draw,x
	and #CHAIN_HANDLE
	ora 1,s
	sta f:RECORDS + r_draw,x
	ply
.endmacro
.endif
