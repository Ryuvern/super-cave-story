; Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
;
; TYPES 287
; NAME ud_smoke
; BANK 6
; SMALL
; The smoke that a pellet of the Undead Core (288) leaves on the floor or the ceiling (type 287): it slows down and is gone after 14 steps. In the game it
; is a small thing of the pool (src/pools); this file is the comparison build's. States: 0 new, 1 it moves. The original's 0x460BB0.
UD_SMOKE_FAST	= SPEED($200)		; -4 to 4 of these to a side
.if STEPS = 50
UD_SMOKE_LOSES	= 3121			; 65536 / 21
UD_SMOKE_ROUNDS	= 20
.else
UD_SMOKE_LOSES	= 2612			; 65536 * (1 - (20 / 21) ^ (5 / 6))
UD_SMOKE_ROUNDS	= 24
.endif

; speed = speed * 20 / 21, rounded towards 0, and pos moves by it. Changes A
.macro UD_SMOKE_MOVES pos, speed
	.local @falls, @moves
	lda speed
	bmi @falls
	clc
	adc #UD_SMOKE_ROUNDS
	sta FACTOR_1
	lda #UD_SMOKE_LOSES
	sta FACTOR_2
	lda speed
	sec
	sbc PRODUCT + 2
	bra @moves
@falls:	eor #$FFFF
	clc
	adc #UD_SMOKE_ROUNDS + 1
	sta FACTOR_1
	lda #UD_SMOKE_LOSES
	sta FACTOR_2
	lda speed
	clc
	adc PRODUCT + 2
@moves:	sta speed
	MOVE_BY_A pos
.endmacro

	ROUTINE ud_smoke
	lda e_state
	bne :+
	jmp @first
:	UD_SMOKE_MOVES e_x, e_xspeed
	UD_SMOKE_MOVES e_y, e_yspeed
@picture:
	unless_tick @end
	lda e_animtimer
	eor #1				; two steps for each picture
	sta e_animtimer
	bne @end
	lda e_frame
	inc a
	cmp #7
	bcs @gone
	sta e_frame
	PICTURE_IS_A
@end:	NEXT_OBJECT
@gone:	OBJECT_ENDS
; State 0: its speed to a side, by chance; whoever made it gave it the one up or down
@first:	inc e_state
	ldx #.loword(-4)
	ldy #4
	jsr random_between
	asl a				; * UD_SMOKE_FAST, by the signed multiplier
	sta FACTOR_1
	lda #UD_SMOKE_FAST / 2
	sta FACTOR_2
	nop
	nop
	lda PRODUCT
	sta e_xspeed
	HOLD_BY_SPEED
	jmp @picture
