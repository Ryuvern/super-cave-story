; Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
;
; Words of Misery (283) and Sue (284) beside the Undead Core, of the Doctor's second form (267) and of Ballos (340).
.if .not .definedmacro(SLOWS)
.if .not .definedmacro(jeq)
.macpack longbranch			; jeq, jne, jcc, jcs, jmi, jpl: 3 cycles when it does not go there
.endif

CORE_RECORD	= $413000		; part 0 of the room's boss, a record like those of the objects (src/bosses/bosses.inc). r_type 0 = it is gone
FIGHT_FLOOR	= $1B000		; 216 pixels: where the beaten ones come to lie

; SLOWS, friction: speed = speed * 7 / 8, rounded towards 0: it loses (|speed| + 7) / 8. Right up to $2000. 34 to 40 cycles. Changes A
; loses, rounds: other numbers, 8192 and 7 for who keeps the original's own steps (267: shared_between.inc)
.if STEPS = 50
SLOWS_LOSES	= 8192			; 65536 / 8
SLOWS_ROUNDS	= 7
.else
SLOWS_LOSES	= 6901			; 65536 * (1 - (7 / 8) ^ (5 / 6))
SLOWS_ROUNDS	= 9
.endif
.macro SLOWS speed, loses, rounds
	.local @back, @known, @done
	lda speed
	beq @done
	bmi @back
	clc
	.ifnblank rounds
	adc #rounds
	.else
	adc #SLOWS_ROUNDS
	.endif
	sta FACTOR_1
	.ifnblank loses
	lda #loses
	.else
	lda #SLOWS_LOSES
	.endif
	sta FACTOR_2
	lda speed
	sec
	sbc PRODUCT + 2
	bra @known
@back:	eor #$FFFF
	clc
	.ifnblank rounds
	adc #rounds + 1
	.else
	adc #SLOWS_ROUNDS + 1
	.endif
	sta FACTOR_1
	.ifnblank loses
	lda #loses
	.else
	lda #SLOWS_LOSES
	.endif
	sta FACTOR_2
	lda speed
	clc
	adc PRODUCT + 2
@known:	sta speed
@done:
.endmacro

; SHOWS: it shows this picture. 7 to 9 cycles when it does already. Changes A
.macro SHOWS number
	.local @same
	lda e_frame
	.if number
	cmp #number
	beq @same
	lda #number
	sta e_frame
	.else
	beq @same
	stz e_frame
	.endif
	PICTURE_CHANGED
@same:
.endmacro

; SHOWS_IN_TURN: it shows `odd` and `even`, two steps each, by its count. Changes A
.macro SHOWS_IN_TURN odd, even
	.local @even, @set, @same
	lda e_timer
	and #2
	beq @even
	lda #odd
	bra @set
@even:	lda #even
@set:	cmp e_frame
	beq @same
	sta e_frame
	PICTURE_CHANGED
@same:
.endmacro

; SHOWS_ROUND: the next of the pictures `first` to `last` every steps + 1 steps. Behind unless_tick. Changes A
.macro SHOWS_ROUND steps, first, last
	.local @same, @set
	lda e_animtimer
	inc a
	sta e_animtimer
	cmp #(steps) + 1
	bcc @same
	stz e_animtimer
	lda e_frame
	inc a
	cmp #(last) + 1
	bcc @set
	lda #first
@set:	sta e_frame
	PICTURE_CHANGED
@same:
.endmacro

; FIGHT_MOVES: the end of a step of both: it moves, only half as far to the sides while it shakes from a hit, and tells the drawing
; Changes: A, X, Y.
.macro FIGHT_MOVES
	.local @whole, @held
	HOLD_BY_SPEED
	lda e_yspeed			; along a slope she goes up or down without a speed
	bne @held
	lda e_touch
	and #TOUCH_SLOPE_L | TOUCH_SLOPE_R | TOUCH_UP
	beq @held
	lda e_xspeed
	beq @held
	HOLD HOLD_ACROSS | HOLD_DOWN
@held:
	lda e_yspeed
	MOVE_BY_A e_y
	lda e_shaking
	beq @whole
	lda e_xspeed			; half of it, rounded towards 0
	bpl :+
	inc a
:	cmp #$8000
	ror a
	bra :+
@whole:	lda e_xspeed
:	MOVE_BY_A e_x
	NEXT_OBJECT
.endmacro

; FIGHT_BEATEN: one of the two is beaten (state 100, then 101): a hop, and it falls through everything to the floor. The Core counts them in its
; record.
; Changes: A, X, Y, t_1.
.macro FIGHT_BEATEN
	lda #101
	sta e_state
	SHOWS 9
	stz e_damage
	BITS_OFF BIT_SHOOTABLE
	BITS_ON BIT_NO_WALLS
	lda #.loword(-LAUNCH_200_20)
	sta e_yspeed
	THIS_HANDLE
	lda e_shaking
	clc
	adc #TIME(50)
	and #$00FF
	jsr object_shake
	lda f:CORE_RECORD + r_frame	; the Core counts them
	inc a
	sta f:CORE_RECORD + r_frame
.endmacro
; FIGHT_FALLS: state 101: it falls until it lies on the floor of the Core's room, then state 102. below = pixels from its middle to its feet; moves
; = where the step ends.
; Changes: A, X.
.macro FIGHT_FALLS below, moves
	lda e_yspeed
	clc
	adc #ACCEL($20)
	sta e_yspeed
	lda e_y + 1
	cmp #(FIGHT_FLOOR - (below) * 512) / 256
	jmi moves
	bne :+
	lda e_y
	and #$00FF
	jeq moves
:	lda #.loword(FIGHT_FLOOR - (below) * 512)
	sta e_y
	lda #.hiword(FIGHT_FLOOR - (below) * 512)
	sta e_y + 2
	lda #102
	sta e_state
	SHOWS 10
	stz e_xspeed
	stz e_yspeed
	jmp moves
.endmacro
.endif
