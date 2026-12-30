; Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
;
; TYPES 64
; NAME critter
; BANK 0
; BETWEEN x=critter_rest_x y=critter_rest_y
; Critter, blue (type 64), in the First Cave: it looks at the player, gets up when he comes near, and jumps at him. The original's 0x433C00.
; States: 0 new, 1 waits, 2 bends its knees, 3 jumps.
; Sounds: 30 jump, 23 landing. e_timer = steps in this state, e_timer2 = steps until it may jump for the first time, e_own = a wall stops it.
; Its speeds are the original's own, and it is shown between two of its steps (shared_between.inc).
.include "shared_wall.inc"
.include "shared_between.inc"
OWN_FIELDS
OWN "held_by_wall", 2			; e_own: shared_wall.inc
OWN "critter_rest_x", 2
OWN "critter_rest_y", 2

CRITTER_FALL	= POS($40)
CRITTER_FASTEST	= POS($5FF)
CRITTER_SIDEWAYS = POS($100)
CRITTER_LOOKS	= TIME(8)
CRITTER_WAITS	= TIME(100)
CRITTER_SINKS	= POS($600)
CRITTER_SEES_X	= POS($E000)
CRITTER_SEES_Y	= POS($A000)
CRITTER_JUMPS_X	= POS($8000)
CRITTER_JUMPS_UP = POS($A000)
CRITTER_JUMPS_DOWN = POS($6000)

; It shows this frame from now on; most of the time it does so already. Changes A
.macro CRITTER_PICTURE number
	.local @same
	lda e_frame
	.if number
	cmp #number
	.endif
	beq @same
	.if number
	lda #number
	sta e_frame
	.else
	stz e_frame
	.endif
	PICTURE_CHANGED
@same:
.endmacro

; The end of every state but the jump: gravity, and to the next object
.macro CRITTER_FALLS
	FALL_HOLDS CRITTER_FALL, CRITTER_FASTEST
	lda e_xspeed
	beq :+
	MOVE_X
:	jmp @finish
.endmacro

	ROUTINE critter
	FLIES_BEGINS e_critter_rest_x, e_critter_rest_y
	lda e_state
	dec a
	beq @waits
	bmi @first
	jmp @busy
@first:
	lda e_y				; the map holds it 3 pixels too high
	clc
	adc #CRITTER_SINKS
	sta e_y
	PUT_Y
	bcc :+
	inc e_y + 2
:	inc e_state
@waits:
	lda e_timer2
	cmp #CRITTER_WAITS
	bcs @where
	inc a
	sta e_timer2
@where:	lda e_x + 1			; w_1 = x from him, from the second byte on
	sec
	sbc p_x + 1
	sta w_1
	bmi @right			; he is on the right; the same half pixel: look closer
	bne @left
	sep #$20
	.a8
	lda p_x
	cmp e_x
	rep #$20
	.a16
	bcs @right
@left:	lda e_dir
	cmp #DIR_LEFT
	beq @looks
	lda #DIR_LEFT
	bra @turns
@right:	lda e_dir
	beq @looks
	lda #DIR_RIGHT
@turns:	sta e_dir
	PICTURE_CHANGED
@looks:	lda e_shaking
	beq :+
	jmp @jumps_soon
:
	lda e_timer
	cmp #CRITTER_LOOKS
	bcs @ready
	jmp @looking
@rests:	CRITTER_PICTURE 0		; he is far away: most of them, most of the time
	IF_RESTS @to_fall
	jmp @finish
@to_fall:
	jmp @stays
@ready:
	lda w_1
	WITHIN_2 e_x, p_x, CRITTER_SEES_X, CRITTER_SEES_X, @rests
	WITHIN e_y, p_y, CRITTER_SEES_Y, @rests
	CRITTER_PICTURE 1		; at attention
; It jumps when he is within 64 pixels to each side, and at most 80 above it or 48 below; and at once when it is hit
@may_jump:
	lda e_timer2
	cmp #CRITTER_WAITS
	bcc @stays
	lda w_1
	WITHIN_2 e_x, p_x, CRITTER_JUMPS_X, CRITTER_JUMPS_X, @stays
	lda e_y + 1
	sec
	sbc p_y + 1
	WITHIN_2 e_y, p_y, CRITTER_JUMPS_DOWN, CRITTER_JUMPS_UP, @stays
@jumps_soon:
	lda #2
	sta e_state
	stz e_timer
	CRITTER_PICTURE 0
@stays:
	CRITTER_FALLS

@busy:
	dec a
	bne :+
	jmp @bends
:	dec a
	beq :+
	jmp @falls			; no state of its own
:	lda e_touch			; it jumps
	ora e_own
	beq @flies
	jmp @touches
@flies:	FALL CRITTER_FALL, CRITTER_FASTEST
	MOVE_X
	jmp @finish
@touches:
	bmi @lands
	WALL_HOLDS
	jmp @flies
@lands:	stz e_xspeed
	stz e_timer
	stz e_own
	CRITTER_PICTURE 0
	HOLD 0
	lda #1
	sta e_state
	lda #SOUND_LANDS
	jsr sound_new
@falls:
	CRITTER_FALLS
@bends:
	inc e_timer			; it bends its knees
	lda e_timer
	cmp #CRITTER_LOOKS + 1
	bcs @up
@bent:	jmp @falls
@up:	lda #3
	sta e_state
	CRITTER_PICTURE 2
	HOLD HOLD_ACROSS | HOLD_DOWN
	lda #.loword(-POS($5FF))
	sta e_yspeed
	lda e_dir
	beq :+
	lda #.loword(-CRITTER_SIDEWAYS)
	bra @jump_speed_known
:	lda #CRITTER_SIDEWAYS
@jump_speed_known:
	sta e_xspeed
	lda #SOUND_ENEMY_JUMPS
	jsr sound_new
	jmp @falls

@looking:
	CRITTER_PICTURE 0
	lda e_timer
	inc a
	sta e_timer
	cmp #CRITTER_LOOKS
	bcc @down
	jmp @may_jump			; its first look after a jump
@down:	CRITTER_FALLS
@finish:	FLIES_ENDS e_critter_rest_x, e_critter_rest_y
