; Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
;
; What an object's routine says to the drawing. The chain of all objects with a picture is there all the time, in the order
; of the list; only making, taking away and these macros change it. So an object that goes on as before costs nothing here.
.ifndef CHAIN_END			; as in src/sprites/draw.inc
CHAIN_END	= $8000
CHAIN_CLOSER	= $8000
HOLD_ACROSS	= $0001
HOLD_DOWN	= $0002
HIT_RIGHT	= $0004
HIT_LEFT	= $0008
HIT		= HIT_RIGHT | HIT_LEFT
IN_FRONT	= $0020
IS_BEHIND	= $0060
CHAIN_HANDLE	= $7F80
.endif

; e_frame or e_dir has changed. 6 cycles here, 55 in the drawing
.macro PICTURE_CHANGED
	stz e_pic
.endmacro
; The same with the picture worked out here, for what changes every few frames: A = e_frame. 1 = left, every other direction = right,
; as in the original. 28 cycles. Changes A, X
.macro PICTURE_IS_A
	.local @right
	asl a
	asl a
	adc e_pics			; carry is clear
	ldx e_dir
	dex
	bne @right
	inc a
	inc a
@right:	sta e_pic
.endmacro

; From now on the object moves across (HOLD_ACROSS), up or down (HOLD_DOWN) or both: it keeps its place on the screen until it is really
; elsewhere, so that it does not shake against the camera. Without them it keeps still against the level: right for all that stands.
; Only when it begins or ends to move, not in each step. 27 cycles, 24 for HOLD 0. Changes A, X
.macro HOLD flags
	ldx e_behind
	lda f:RECORDS + r_draw,x
	and #CHAIN_HANDLE
	.if flags
	ora #CHAIN_CLOSER | (flags)
	.endif
	sta f:RECORDS + r_draw,x
.endmacro
; The same by its speed: for what often begins or ends to move. 57 to 61 cycles, counted. Changes A, X, Y
.macro HOLD_BY_SPEED
	.local @across, @known
	lda #CHAIN_HANDLE
	pha
	ldx e_behind
	lda f:RECORDS + r_draw,x
	and 1,s
	ldy e_xspeed
	beq @across
	ora #CHAIN_CLOSER | HOLD_ACROSS
@across:
	ldy e_yspeed
	beq @known
	ora #CHAIN_CLOSER | HOLD_DOWN
@known:	sta f:RECORDS + r_draw,x
	pla
.endmacro
