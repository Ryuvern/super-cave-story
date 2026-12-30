; Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
;
; TYPES 94
; NAME giant_jelly
; BANK 1
; BETWEEN x=giant_rest_x y=giant_rest_y
; The giant jellyfish (type 94): it hangs still until it is hit, then it swims after the player in thrusts; when it has been hit for 12 steps on end
; it hardens until it has stopped shaking, and no shot does anything to it. The original's 0x43A220. Where: Grasstown, one of them.
; States: 0 sleeps, 10 sinks, 11 draws itself together, 12 thrusts itself up, 20 is hard.
; e_timer = steps in this state, e_timer2 = steps until it looks for the player again, e_giant_struck = steps of being hit on end.
; Its speeds are the original's own, and it is shown between two of its steps (shared_between.inc).
.include "shared_long.inc"
.include "shared_between.inc"
OWN_FIELDS
OWN "giant_struck", 2
OWN "giant_rest_x", 2
OWN "giant_rest_y", 2
GIANT_SINKS	= TIME(40)
GIANT_DRAWS	= TIME(6)		; steps for each picture while it draws itself together
GIANT_THRUSTS	= TIME(20)
GIANT_STANDS	= TIME(12)		; so long it can be hit
GIANT_SOFTENS	= TIME(30)		; what it has already sunk when it is soft again
GIANT_KEEPS_ON	= TIME(50)
GIANT_PUSH	= POS($80)
GIANT_FALL	= POS($10)
GIANT_FALL_HARD	= POS($20)
GIANT_RISES	= POS($145)		; the thrust, $155, less one step's fall
GIANT_MOST_X	= POS($100)
GIANT_MOST_Y	= POS($300)
GIANT_HARD	= BIT_STOPS_SHOTS

	ROUTINE giant_jelly
	FLIES_BEGINS e_giant_rest_x, e_giant_rest_y
	lda e_state
	bne @awake
	ldx e_shaking
	bne @wakes
	lda e_frame			; it sleeps
	cmp #4
	bne @first
	jmp @finish
@first:	lda #4
	sta e_frame
	PICTURE_CHANGED
	jmp @finish
@wakes:	lda #10
	sta e_state
	stz e_frame
	PICTURE_CHANGED
	stz e_timer
	HOLD HOLD_ACROSS | HOLD_DOWN	; from now on it moves all the time
	jmp @struck

@awake:	cmp #11
	beq @to_draws
	bcs @high
	lda e_bits			; 10: it sinks, and shots hurt it
	bit #GIANT_HARD
	bne @softens
@sinks:
	lda e_timer
	inc a
	sta e_timer
	cmp #GIANT_SINKS + 1
	bcc @lives
	stz e_timer
	stz e_animtimer
	lda #11
	sta e_state
	bra @lives
@softens:
	BITS_ON BIT_SHOOTABLE
	BITS_OFF GIANT_HARD
	bra @sinks
@to_draws:
	bra @draws
@high:	cmp #12
	beq @thrusts
	jmp @hard

@thrusts:				; upwards, always equally fast
	lda #.loword(-(GIANT_RISES + GIANT_FALL))
	sta e_yspeed
	lda e_timer
	inc a
	sta e_timer
	cmp #GIANT_THRUSTS + 1
	bcc @lives
	stz e_timer
	stz e_frame
	PICTURE_CHANGED
	lda #10
	sta e_state
	bra @lives
; State 11: three pictures, then the thrust
@draws:
	lda e_animtimer
	inc a
	cmp #GIANT_DRAWS
	bcc @drawn
	inc e_frame
	PICTURE_CHANGED
	lda e_frame
	cmp #3
	bcc :+
	lda #12
	sta e_state
:	lda #0
@drawn:	sta e_animtimer

; In every state but the hard one: is it being hit, does it touch anything, then its way
@lives:	lda e_shaking
	jne @struck
	stz e_giant_struck
@swims:	lda e_touch
	jne @touches
@free:	lda e_timer2			; 50 steps one way, then it looks for the player again
	beq @seeks
	dec e_timer2
	lda e_dir
	beq @right
	lda e_xspeed
	sec
	sbc #GIANT_PUSH
	bpl @pushed
	cmp #.loword(-GIANT_MOST_X)
	bcs @pushed
	lda #.loword(-GIANT_MOST_X)
	bra @pushed
@right:	lda e_xspeed
	clc
	adc #GIANT_PUSH
	bmi @pushed
	cmp #GIANT_MOST_X + 1
	bcc @pushed
	lda #GIANT_MOST_X
@pushed:
	sta e_xspeed
@across:
	MOVE_BY_A e_x
	lda e_yspeed
	clc
	adc #GIANT_FALL
	bmi @rises
	cmp #GIANT_MOST_Y + 1
	bcc :+
	lda #GIANT_MOST_Y
	clc
:	sta e_yspeed
	adc e_y
	sta e_y
	bcc :+
	inc e_y + 2
:	jmp @finish
@rises:	sta e_yspeed
	clc
	adc e_y
	sta e_y
	bcs :+
	dec e_y + 2
:	jmp @finish
@seeks:
	lda #GIANT_KEEPS_ON
	sta e_timer2
	FACE_PLAYER
	lda e_xspeed
	jmp @across

@touches:
	tax
	bpl :+				; TOUCH_FLOOR
	ldy #.loword(-(GIANT_MOST_Y + GIANT_FALL))	; the floor throws it up
	sty e_yspeed
:	ldy #DIR_LEFT
	bit #TOUCH_RIGHT
	bne @turns
	bit #TOUCH_LEFT
	jeq @free
	ldy #DIR_RIGHT
@turns:	sty e_dir
	PICTURE_CHANGED
	lda #GIANT_KEEPS_ON
	sta e_timer2
	jmp @free

; It shakes from a hit: the hits without a pause are counted
@struck:
	lda e_giant_struck
	inc a
	sta e_giant_struck
	cmp #GIANT_STANDS + 1
	bcc @to_swims
	lda #20
	sta e_state
	lda #4
	sta e_frame
	PICTURE_CHANGED
	BITS_OFF BIT_SHOOTABLE
	BITS_ON GIANT_HARD
@to_swims:
	jmp @swims

; State 20: hard, it only falls, faster than else, until the shaking is over
@hard:
	lda e_xspeed			; half of it, rounded towards 0
	bpl :+
	inc a
:	cmp #$8000
	ror a
	clc
	sta e_xspeed
	lda e_yspeed
	clc
	adc #GIANT_FALL_HARD
	sta e_yspeed
	lda e_shaking
	bne @struck
	lda #GIANT_SOFTENS
	sta e_timer
	lda #10
	sta e_state
	stz e_frame
	PICTURE_CHANGED
	jmp @lives
@finish:	FLIES_ENDS e_giant_rest_x, e_giant_rest_y
