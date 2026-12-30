; Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
;
; TYPES 236
; NAME gunfish
; BANK 4
; BETWEEN x=gunfish_rest_x y=gunfish_rest_y
; Gunfish (type 236, five in the Plantation, room 56): it floats on the water, looks at Quote and spits a row of shots (237) to his side. The
; original's 0x454310.
; States: 0 its first step, 1 waits, 2 looks out for Quote, 10 takes a breath, 20 spits, a shot in every tenth step.
; e_ymark = the height around which it swings. e_timer = the random wait before it does (state 1), steps that he was near (2), of its breath (10),
; of its shots (20).
; Its speeds are the original's own, and it is shown between two of its steps (shared_between.inc).
.include "shared_swing.inc"
.include "shared_between.inc"
.include "shared_long.inc"
OWN_FIELDS
OWN "gunfish_rest_x", 2
OWN "gunfish_rest_y", 2
GUNFISH_PULL	= POS($10)
GUNFISH_FASTEST	= POS($100)
GUNFISH_WAITS	= TIME(50)
GUNFISH_WATCHES	= TIME(80)
GUNFISH_BREATH	= TIME(20)
GUNFISH_SPITS	= TIME(60)
GUNFISH_SEES_X	= POS($10000)
GUNFISH_SEES_UP	= POS($14000)
GUNFISH_SEES_DOWN = POS($4000)
GUNFISH_SPIT	= POS($400)
GUNFISH_MOUTH	= POS($1000)

; The next picture every second step, from the one that shows up to `last`, then from `first` on
.macro GUNFISH_PICTURE first, last
	.local @next, @done
	lda e_animtimer
	bne @next
	inc e_animtimer
	.if first = 0
	lda e_frame			; one of its shots' pictures may be left
	cmp #last + 1
	bcc @done
	stz e_frame
	PICTURE_CHANGED
	.endif
	bra @done
@next:	stz e_animtimer
	lda e_frame
	inc a
	cmp #last + 1
	bcc :+
	lda #first
:	sta e_frame
	PICTURE_IS_A
@done:
.endmacro

; Before the routine, so that its short branches reach them
gunfish_other:
	jmp gunfish_others
gunfish_same_x:
	sep #$20
	.a8
	lda e_x
	cmp p_x
	rep #$20
	.a16
	lda #0
	jcs gunfish_left
	dec a				; he is less than half a pixel to its right
gunfish_right:
	ldx e_dir
	bne gunfish_turns_right
gunfish_looks_right:
	cmp #.loword(-(GUNFISH_SEES_X / 256)) + 1
	jcs gunfish_near
	inc a
	cmp #.loword(-(GUNFISH_SEES_X / 256)) + 1
	bne gunfish_too_far
	sep #$20			; just at the distance
	.a8
	lda p_x
	cmp e_x
	rep #$20
	.a16
	jcc gunfish_near
gunfish_too_far:
	jmp gunfish_far
gunfish_turns_right:
	stz e_dir			; DIR_RIGHT
	PICTURE_CHANGED
	bra gunfish_looks_right
gunfish_turns_left:
	ldx #DIR_LEFT
	stx e_dir
	PICTURE_CHANGED
	jmp gunfish_looks_left
gunfish_breathes:
	lda #10
	sta e_state
	stz e_timer
	jmp gunfish_far

	ROUTINE gunfish
	FLIES_BEGINS e_gunfish_rest_x, e_gunfish_rest_y
	lda e_state
	cmp #2
	jne gunfish_other
; State 2
	lda e_x + 1			; how far it is to his right
	sec
	sbc p_x + 1
	jmi gunfish_right
	jeq gunfish_same_x
gunfish_left:
	ldx e_dir
	dex				; DIR_LEFT
	jne gunfish_turns_left
gunfish_looks_left:
	cmp #GUNFISH_SEES_X / 256
	bcc gunfish_near
	bne gunfish_far
	sep #$20			; just at the distance
	.a8
	lda e_x
	cmp p_x
	rep #$20
	.a16
	bcs gunfish_far
; He is near enough across: is he in height, too? After 80 such steps it takes its breath
gunfish_near:
	lda e_y + 1
	sec
	sbc p_y + 1
	WITHIN_2 e_y, p_y, GUNFISH_SEES_DOWN, GUNFISH_SEES_UP, gunfish_far
	lda e_timer
	inc a
	cmp #GUNFISH_WATCHES + 1
	jcs gunfish_breathes
	sta e_timer
gunfish_far:
	GUNFISH_PICTURE 0, 1
gunfish_swings:
	SWING e_y, e_yspeed, e_ymark, GUNFISH_PULL, GUNFISH_FASTEST
	jmp gunfish_finish

gunfish_others:
	cmp #20
	bne :+
	jmp gunfish_spits
:
	cmp #10
	beq gunfish_breath
	dec a
	beq gunfish_waits
	bpl gunfish_no_state			; no state of its own
	inc e_state			; its first step
	lda e_y
	sta e_ymark
	lda e_y + 2
	sta e_ymark + 2
	stz e_yspeed
	HOLD HOLD_DOWN
	lda #GUNFISH_WAITS + 1
	jsr random_below
	sta e_timer
gunfish_waits:
	lda e_timer
	beq gunfish_starts
	dec e_timer
gunfish_no_state:
	jmp gunfish_swings
gunfish_starts:
	lda #2				; it starts upwards or down at its limit
	sta e_state
	lda #GUNFISH_FASTEST
	sta e_yspeed
	MOVE_BY_A e_y
	jmp gunfish_finish

; State 10
gunfish_breath:
	lda e_timer
	inc a
	cmp #GUNFISH_BREATH + 1
	bcc :+
	lda #20
	sta e_state
	lda #0
:	sta e_timer
	GUNFISH_PICTURE 2, 3
	jmp gunfish_swings

; State 20
gunfish_spits:
	lda e_timer
	inc a
	cmp #GUNFISH_SPITS + 1
	bcc :+
	lda #2
	sta e_state
	lda #0
:	sta e_timer
	tax
	lda f:gunfish_shots,x
	lsr a
	bcs gunfish_shot
gunfish_blinks:
	GUNFISH_PICTURE 4, 5
	jmp gunfish_swings
gunfish_shot:
	SOUND SOUND_ENERGY_SHOT
	NEW_PLAIN
	lda #.loword(-GUNFISH_SPIT)
	sta new_yspeed
	lda e_dir
	cmp #DIR_LEFT
	beq gunfish_left_side
	NEW_BESIDE GUNFISH_MOUTH, -GUNFISH_MOUTH
	lda #GUNFISH_SPIT
	bra gunfish_goes
gunfish_left_side:
	NEW_BESIDE -GUNFISH_MOUTH, -GUNFISH_MOUTH
	lda #.loword(-GUNFISH_SPIT)
gunfish_goes:
	sta new_xspeed
	MAKE TYPE_GUNFISH_SHOT
	jmp gunfish_blinks
gunfish_finish:
	FLIES_ENDS e_gunfish_rest_x, e_gunfish_rest_y, FREE
; Bit 0: a shot when its count is there: 3, 13 ... 53
gunfish_shots:
	.repeat GUNFISH_SPITS + 1, N
	.byte (N .mod 10) = 3
	.endrepeat
	.byte 0				; the byte that is read with the last one
