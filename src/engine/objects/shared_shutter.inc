; Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
;
; The way of the shutters and of the lift of the Core's room, for 184, 185 and 186: a quarter of a pixel with every tick of the clock of 50, in its
; direction. A script stops them by counting steps, and only so they end just where the original's do; at a quarter of a pixel nobody sees the
; frame in six that stands still.
SHUTTER_STEP	= POS($80)

; SHUTTER_MOVES: behind unless_tick. Changes A
.macro SHUTTER_MOVES
	.local @left, @up, @down, @y, @x, @done
	lda e_dir
	beq @right
	dec a				; DIR_LEFT
	beq @left
	dec a				; DIR_UP
	beq @up
	dec a
	bne @done
@down:	lda #SHUTTER_STEP
	bra @y
@up:	lda #.loword(-SHUTTER_STEP)
@y:	MOVE_BY_A e_y
	bra @done
@left:	lda #.loword(-SHUTTER_STEP)
	bra @x
@right:	lda #SHUTTER_STEP
@x:	MOVE_BY_A e_x
@done:
.endmacro

; SHUTTER_BEGINS: it begins: state 11 from now on, with its picture held against the camera along its way, and only there: on the other axis it
; stands and has to keep still against the walls. e_own = it is held. Changes A, X
.macro SHUTTER_BEGINS
	.local @across, @held
	inc e_state
	stz e_timer
	lda #1
	sta e_own
	BITS_ON BIT_NO_WALLS
	lda e_dir
	beq @across			; DIR_RIGHT
	dec a				; DIR_LEFT
	beq @across
	HOLD HOLD_DOWN
	bra @held
@across:
	HOLD HOLD_ACROSS
@held:
.endmacro

; SHUTTER_RESTS: every state in which it rests asks for this one: a script has stopped it. 5 cycles. Changes A, X
.macro SHUTTER_RESTS
	.local @free
	lda e_own
	beq @free
	stz e_own
	HOLD 0
@free:
.endmacro

; SHUTTER_TO: pos goes on by so many pixels. Changes A
.macro SHUTTER_TO pos, pixels
	lda pos
	clc
	adc #POS((pixels) * PIXEL)
	sta pos
	bcc :+
	inc pos + 2
:
.endmacro
