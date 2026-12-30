; Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
;
; TYPES 270
; NAME red_energy
; BANK 4
; SMALL
; Red energy (type 270), a spark. Direction down: a drop that falls from the frenzied Doctor (267) and from Ballos in his last form
; (src/bosses/9_ballos.inc), and is gone after 50 steps or when it touches anything; up: the same, but it rises. Direction right: one of the swarm around
; the Doctor's ghost (281), its parent, through all walls, until the ghost takes them all away (type_delete). Any other direction: it only flickers.
; States, only for the swarm: 0 new, 1 pulled to its parent. In the game it lives in the pool (src/pools); this file is the
; comparison build's. The original's 0x45BF10.
ENERGY_FASTEST	= SPEED($5FF)
OWN_FIELDS
OWN "energy_slowness", 2		; 16 to 51: a high number makes a wide swarm
OWN "energy_limit", 2			; half of its highest speed sideways, a third of the highest up and down, as the original's
	.include "shared_moves.inc"

; One direction of the swarm: the speed grows by o_1 towards the parent's place, up to `limit` (o_2 or o_3) to either side, and it moves by that speed.
; pos, speed = its own fields; goal = r_x or r_y of the parent's record. Changes A, X, w_2
.macro ENERGY_SWINGS pos, speed, goal, limit
	.local @less, @push, @above, @known
	ldx e_parent
	lda pos
	cmp f:RECORDS + goal,x
	bne :+
	lda pos + 2
	eor f:RECORDS + goal + 2,x
	beq @push			; just there it is not pulled at all
	lda pos
	cmp f:RECORDS + goal,x
:	lda pos + 2
	sbc f:RECORDS + goal + 2,x
	bmi @less
	lda #0
	sec
	sbc o_1
	bra @push
@less:	lda o_1
@push:	clc
	adc speed
	bmi @above
	cmp limit
	bcc @known
	lda limit
	bra @known
@above:	sta w_2
	clc
	adc limit
	bpl :+
	lda #0
	sec
	sbc limit
	bra @known
:	lda w_2
@known:	sta speed
	MOVE_BY_A pos
.endmacro

; e_timer = steps that a drop has lived
	ROUTINE red_energy
	lda e_dir
	cmp #DIR_DOWN
	beq @down
	cmp #DIR_UP
	beq @up
	cmp #DIR_RIGHT
	jeq @swarms
@looks:	unless_tick @end
	jsr random_next
	and #1
	sta e_frame
	PICTURE_CHANGED
@end:	NEXT_OBJECT

; A drop, up or down: it gets faster until it touches something
@up:	lda e_yspeed
	sec
	sbc #ACCEL($40)
	bra @speed_limits
@down:	lda e_yspeed
	clc
	adc #ACCEL($40)
@speed_limits:
	cmp #ENERGY_FASTEST + 1
	bmi :+
	lda #ENERGY_FASTEST
:	sta e_yspeed
	MOVE_BY_A e_y
	lda e_xspeed
	MOVE_BY_A e_x
	HOLD_BY_SPEED
	lda e_touch
	and #TOUCH_FLOOR | TOUCH_LEFT | TOUCH_RIGHT | TOUCH_UP | TOUCH_SLOPE_L | TOUCH_SLOPE_R
	bne @gone
	unless_tick @end
	lda e_timer
	inc a
	sta e_timer
	cmp #TIME(50) + 1
	jcc @looks
@gone:	jsr random_next			; the original draws in its last step, too
	OBJECT_ENDS

; One of the swarm
@swarms:
	lda e_parent
	beq @gone
	lda e_state
	jne @swings			; in its first step it draws a speed, and how it swings, for good
	inc e_state
	BITS_ON BIT_NO_WALLS
	jsr @any
	sta e_xspeed
	jsr @any
	sta e_yspeed
	ldx #16
	ldy #51
	jsr random_between
	sta e_energy_slowness
	ldx #128
	ldy #256
	jsr random_between
	sta e_energy_limit
	HOLD HOLD_ACROSS | HOLD_DOWN
; Its pull is 512 / energy_slowness (o_1); its limits are 2 and 3 times energy_limit (o_2 across, o_3 up and down)
@swings:
	lda #512
	ldx e_energy_slowness
	jsr divide
	.if STEPS <> 50			; 25 / 36 of the original's whole number, rounded: the numbers are small
	asl a
	sta FACTOR_1
	lda #22756
	sta FACTOR_2
	nop
	nop
	lda PRODUCT
	asl a
	lda PRODUCT + 2
	adc #0
	.endif
	sta o_1
	lda e_energy_limit
	asl a
	SPEED_IS_A
	sta o_2
	lsr a
	clc
	adc o_2
	sta o_3
	ENERGY_SWINGS e_x, e_xspeed, r_x, o_2
	ENERGY_SWINGS e_y, e_yspeed, r_y, o_3
	jmp @looks
; @any: a speed to begin with. Out: A = random(-512, 512) * 3, a speed of this step rate. Changes: X, Y, w_2, t_*
@any:
	ldx #.loword(-512)
	ldy #512
	jsr random_between
	sta w_2
	asl a
	clc
	adc w_2
	SPEED_IS_A
	rts
