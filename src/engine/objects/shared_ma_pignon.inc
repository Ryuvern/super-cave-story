; Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
;
; What Ma Pignon (313) and his clones (315) have in common: the jump, and what stops shots. Both keep the original's own steps (shared_between.inc).
.if .not .definedmacro(MA_SHOTS)
MA_FALL		= POS($80)
MA_FASTEST	= POS($5FF)
MA_JUMPS	= POS($800)
MA_SIDEWAYS	= $200			; twice a random number up to this
MA_RISES	= POS($200 + $80)	; its picture goes by the speed behind the pull: these two are for the one before it
MA_SINKS	= POS($200 - $80)
MA_WAITS	= TIME(4)
MA_INSIDE	= POS($10000)		; below this the walls count for it

; MA_SHOTS: missiles and the Blade cannot hurt it: while one of them is in the air it stops every shot. Changes everything
.macro MA_SHOTS
	.local @flies, @known
	CALL_NEAR blade_or_missile
	lda e_bits
	bcs @flies
	and #.loword(~BIT_STOPS_SHOTS)
	ora #BIT_SHOOTABLE
	bra @known
@flies:	and #.loword(~BIT_SHOOTABLE)
	ora #BIT_STOPS_SHOTS
@known:	sta e_bits
.endmacro

; MA_IS_INSIDE: goes to `no` while y is not below MA_INSIDE, to 1/512 pixel. Changes A
.macro MA_IS_INSIDE no
	.local @yes
	lda #MA_INSIDE / 256
	cmp e_y + 1
	bmi @yes
	bne no
	lda e_y - 1			; just so far: its lowest byte
	and #$FF00
	beq no
@yes:
.endmacro

; MA_TURNS_BACK: it is turned back by a wall. A = e_touch, which has TOUCH_LEFT or TOUCH_RIGHT
; Changes: A.
.macro MA_TURNS_BACK
	.local @right, @back, @set, @done
	lsr a				; carry: a wall on its right
	lda e_xspeed
	bpl @right
	bit e_touch
	bvc @done
	eor #$FFFF			; the carry stays
	inc a
	bcs @back			; one on each side: to and fro, as the original
	bra @set
@right:	beq @done
	bcc @done
@back:	eor #$FFFF
	inc a
@set:	sta e_xspeed
@done:
.endmacro

; MA_TAKES_OFF: it jumps: speeds and sound
; Changes: A, X, Y, t_1, t_3.
.macro MA_TAKES_OFF
	lda #2 * MA_SIDEWAYS + 1
	jsr random_below
	sec
	sbc #MA_SIDEWAYS
	asl a
	sta e_xspeed
	lda #.loword(-MA_JUMPS)
	sta e_yspeed
	SOUND SOUND_ENEMY_JUMPS
	HOLD HOLD_ACROSS | HOLD_DOWN
.endmacro
.endif
