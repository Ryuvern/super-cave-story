; Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
;
; TYPES 54
; NAME skullstep
; BANK 2
; BETWEEN x=step_rest_x y=step_rest_y
; Skull that walks (type 54), in the Sand Zone: two feet (53) turn around it, lift it and push it on. When it lies on the floor for too long it shakes
; and explodes. The original's 0x430B00; its one picture there is 1. States: 0 new, 1 walks, 2 shakes.
; e_timer = steps on the floor, e_timer2 = steps against a wall.
; At 60 steps it keeps the original's own steps and is shown between two of them (shared_between.inc), and so do its feet. In a step one foot acts
; before it and one behind it, for the first has a late place in the original's list, and the walls of all three come after that. So the skull lets
; the late foot lift it, before its own walls, and tells it where it was then: e_xmark, e_xmark + 2 = how far to the right and down of what is seen.
; What the early foot has lifted it by belongs to its way in this step.
STEP_FALL	= POS($80)
STEP_FASTEST	= POS($2FF)
STEP_TURNS	= 6			; of 256
STEP_LIES	= TIME(60)
STEP_PUSHES	= TIME(8)
STEP_SHAKES	= TIME(50)
STEP_CLOUDS	= 8
STEP_LIFTED	= POS($400)			; FOOT_LIFTS, FOOT_THROWS, FOOT_PUSHES
STEP_THROWN	= POS($100)
STEP_PUSHED	= POS($80)
STEP_OPPOSITE	= $80				; half a turn between its feet, given as a speed
STEP_SLOWS	= 24576				; * 3 / 4 in each step on the floor, of 32768
.include "shared_between.inc"

OWN_FIELDS
OWN "step_angle", 2			; the feet read it: SKULL_ANGLE of 053_skullstep_foot.inc,
OWN "step_rest_x", 2			;   and these: SKULL_REST_X, SKULL_REST_Y
OWN "step_rest_y", 2
.if STEPS <> 50
OWN "step_lifted", 2			;   SKULL_LIFTED
OWN "step_late_foot", 2
.endif
.if HALF = 0			; src/join/agree.s holds them against those of 053_skullstep_foot.inc
.export skull_says_skull : far = r_step_angle * 65536 + r_step_rest_x * 256 + r_step_rest_y
.export skull_says_lifts : far = STEP_LIFTED, skull_says_throws : far = STEP_THROWN, skull_says_pushes : far = STEP_PUSHED
.if STEPS <> 50
.export skull_says_lifted : far = r_step_lifted
.endif
.endif

; e_xspeed * STEP_SLOWS / 32768, rounded towards 0 as the original's division. Changes A
.macro SLOWS_DOWN
	.local @below, @done
	lda #STEP_SLOWS
	sta FACTOR_1
	lda e_xspeed
	bmi @below
	asl a
	sta FACTOR_2
	nop
	nop
	lda PRODUCT + 2
	bra @done
@below:	eor #$FFFF
	inc a
	asl a
	sta FACTOR_2
	nop
	nop
	lda PRODUCT + 2
	eor #$FFFF
	inc a
@done:	sta e_xspeed
.endmacro

	ROUTINE skullstep
	FLIES_BEGINS e_step_rest_x, e_step_rest_y
	.if STEPS <> 50
	lda way_from_y
	clc
	adc e_step_lifted
	sta way_from_y
	stz e_step_lifted
	.endif
	lda e_state
	dec a
	bne @other_far
@walks:	lda e_dir
	dec a
	beq @left
	lda e_step_angle
	clc
	adc #STEP_TURNS
	bra @angle
@other_far:
	jmp @other
@left:	lda e_step_angle
	sec
	sbc #STEP_TURNS
@angle:	and #$00FF
	sta e_step_angle
	lda e_touch
	bne @touches_far
	stz e_timer
	stz e_timer2
@falls:	LIMIT e_xspeed, STEP_FASTEST
	MOVE_BY_A e_x
@down:	PUSH e_yspeed, STEP_FALL, STEP_FASTEST
	MOVE_BY_A e_y
	jmp @ends

@other:	bmi :+
	jmp @shakes
:	jmp @first
@touches_far:
	jmp @touches

@touches:
	bmi @floor			; its feet do not carry it
	stz e_timer
	bra @walls
@floor:	SLOWS_DOWN
	lda e_timer
	inc a
	sta e_timer
	cmp #STEP_LIES + 1
	bcc @walls
	jsr @lies
@walls:	lda e_dir			; it turns round when it has pushed against a wall for some steps
	dec a
	beq :+
	lda e_touch
	lsr a				; TOUCH_RIGHT
	bcs @pushes
	bra @free
:	bit e_touch			; TOUCH_LEFT
	bvs @pushes
@free:	stz e_timer2
	bra @falls_near
@pushes:
	lda e_timer2
	inc a
	sta e_timer2
	cmp #STEP_PUSHES + 1
	bcc @falls_near
	lda e_dir
	eor #DIR_LEFT
	sta e_dir
	lda e_xspeed
	eor #$FFFF
	inc a
	sta e_xspeed
	PICTURE_CHANGED
@falls_near:
	jmp @falls

; It has lain on the floor for too long: it begins to shake. Changes A, X
@lies:	inc e_state
	stz e_timer
	HOLD 0				; it stands now
	rts

; It shakes for 50 steps, then it explodes
@shakes:
	lda e_timer
	inc a
	sta e_timer
	cmp #STEP_SHAKES + 1
	bcs @explodes
	adc e_shaking
	and #$00FF
	sta o_1
	THIS_HANDLE			; by the engine's word: a number in e_shaking alone is neither seen nor counted down
	lda o_1
	jsr object_shake
	bra @falls_near
@explodes:
	NEW_HERE
	lda #0				; all from one point, as with its feet
	ldx #STEP_CLOUDS
	CALL_NEAR smoke_right
	SOUND SOUND_POP
	OBJECT_VANISHES

; New: it makes its two feet, half a turn apart. The first one has the late place in the order of the steps
@first:	inc e_state
	HOLD HOLD_ACROSS | HOLD_DOWN
	stz new_x			; the feet find their places by themselves
	stz new_x + 2
	stz new_y
	stz new_y + 2
	stz new_xspeed
	stz new_yspeed
	lda e_dir
	sta new_dir
	THIS_HANDLE
	stx new_parent
	MAKE TYPE_SKULLSTEP_FOOT
	.if STEPS <> 50
	bcc :+
	ldx #0
:	stx e_step_late_foot
	.endif
	lda #STEP_OPPOSITE
	sta new_xspeed
	MAKE TYPE_SKULLSTEP_FOOT, 0
	jmp @walks
; What the late foot will do to it in this step is done here already, by what that foot touches (r_touch). Then the walls, and the note for that foot
@ends:
	.if STEPS <> 50
	ldx e_step_late_foot
	beq @no_foot
	ldy #TOUCH_SLOPE_R		; uphill it lifts twice
	lda f:RECORDS + r_dir,x
	bne :+
	ldy #TOUCH_SLOPE_L
:	tya
	and f:RECORDS + r_touch,x
	beq :+
	jsr @lifts
:	lda f:RECORDS + r_touch,x
	bpl @no_foot
	jsr @lifts
	lda e_dir
	beq @pushed_right
	lda e_xspeed
	sec
	sbc #STEP_PUSHED
	bra @pushed_on
@pushed_right:
	lda e_xspeed
	clc
	adc #STEP_PUSHED
@pushed_on:
	sta e_xspeed
@no_foot:
	lda e_x
	sta e_xmark
	lda e_y
	sta e_xmark + 2
	OUT_OF_SIGHT @unseen
	WALLS_HERE
	WAY_SHOWN e_step_rest_x, e_step_rest_y
	lda e_xmark
	sec
	sbc e_x
	sta e_xmark
	lda e_xmark + 2
	sec
	sbc e_y
	sta e_xmark + 2
	.endif
	NEXT_OBJECT
	.if STEPS <> 50
@unseen:
	stz e_xmark			; its place is the original's
	stz e_xmark + 2
	jmp walls_later
	.endif
	.if STEPS <> 50
; The foot lifts it and throws it up a little. Changes A
@lifts:	lda e_y
	sec
	sbc #STEP_LIFTED
	sta e_y
	bcs :+
	dec e_y + 2
:	lda e_yspeed
	sec
	sbc #STEP_THROWN
	sta e_yspeed
	rts
	.endif
