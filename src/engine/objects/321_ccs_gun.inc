; Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
;
; TYPES 321
; NAME ccs_gun
; BANK 3
; Gun of Curly on Quote's back (type 321): it fires when he does, the way she looks. The original's 0x4673F0. e_parent = Curly (320). She has moved
; already: she stands before it in the list. It has no states.
.include "shared_follow.inc"
.include "marks.inc"			; FAR_SHOTS_OF
OWN_FIELDS
OWN "gun_early", 2			; 60 steps: not 0: she has fired already for a press that this frame's look will show
CARRIED_GUN_BESIDE	= POS($1000)
CARRIED_GUN_ABOVE	= POS($1400)
NEMESIS_SHOT	= 43			; Curly's
NEMESIS_WEAPON	= 15			; the original's count of weapons: (type + 2) / 3
NEMESIS_MOST	= 2			; so many of her shots at once
FAR_SHOTS	= FAR_SHOT_HEAD & $FF0000
.ifndef pad_pressed
	.global pad_pressed		; the platform's
.endif
.if STEPS <> 50
.ifndef fire_new
	.global pad_held, fire_held, fire_new
.endif
.endif
.include "../../platform/buttons.inc"

; She looks up or down, A = her picture, X = her handle: the gun is above or below her
carried_gun_up:
	cmp #2
	beq @down
	lda f:RECORDS + r_y,x
	sec
	sbc #CARRIED_GUN_ABOVE
	sta e_y
	lda f:RECORDS + r_y + 2,x
	sbc #0
	bra @here
@down:	lda f:RECORDS + r_y,x
	clc
	adc #CARRIED_GUN_ABOVE
	sta e_y
	lda f:RECORDS + r_y + 2,x
	adc #0
@here:	sta e_y + 2
	lda f:RECORDS + r_x,x
	sta e_x
	lda f:RECORDS + r_x + 2,x
	jmp carried_gun_across
carried_gun_ends:
	NEXT_OBJECT

	ROUTINE ccs_gun
	ldx e_parent			; X = Curly's handle until it has its place
	beq carried_gun_ends
	lda p_dir			; 0 or 1: she looks the other way than he does
	eor #1
	cmp e_dir
	beq :+
	sta e_dir
	PICTURE_CHANGED
:	lda f:RECORDS + r_frame,x
	cmp e_frame
	beq :+
	sta e_frame
	PICTURE_CHANGED
:	tay
	bne carried_gun_up
	lda f:RECORDS + r_y,x
	sta e_y
	lda f:RECORDS + r_y + 2,x
	sta e_y + 2
	lda e_dir
	bne @left
	lda f:RECORDS + r_x,x
	clc
	adc #CARRIED_GUN_BESIDE
	sta e_x
	lda f:RECORDS + r_x + 2,x
	adc #0
	bra carried_gun_across
@left:	lda f:RECORDS + r_x,x
	sec
	sbc #CARRIED_GUN_BESIDE
	sta e_x
	lda f:RECORDS + r_x + 2,x
	sbc #0
; A = the upper word of its x. It has its place: now, does it fire?
carried_gun_across:
	sta e_x + 2
	lda f:RECORDS + r_own_6,x	; drawn beside his picture as she is: e_hung_x, e_hung_y
	sta e_hung_x
	lda f:RECORDS + r_own_8,x
	sta e_hung_y
	lda e_own_10
	bne :+
	HANGS_ON_QUOTE
:
	.if STEPS = 50
	lda pad_pressed
	bit #BUTTON_FIRE
	bne @fires
@end:	NEXT_OBJECT

@fires:
	.else
	; Presses count as for the guns of his own (src/weapons/fire.s): at the original's 50 looks, and in advance when the 60 looks a second see one first
	lda step50
	beq @ahead
	ldx e_gun_early
	stz e_gun_early
	lda fire_new
	beq @ahead
	txa
	beq @fires
@end:	NEXT_OBJECT
@ahead:	lda pad_held
	bit #BUTTON_FIRE
	beq @end
	lda fire_held
	bne @end
	lda f:FAR_GUN_WARY
	bne @end
	inc e_gun_early
@fires:
	.endif
	lda game_flags
	and #GAME_CONTROL
	beq @refused
	lda f:FAR_SHOTS_OF + 2 * NEMESIS_WEAPON
	.if STEPS <> 50
	tay
	lda f:FAR_HELD_WEAPON
	cmp #2 * NEMESIS_WEAPON
	bne :+
	tya
	sec
	adc f:FAR_HELD_MORE		; ended, but not yet by the clock of 50
	tay
:	tya
	.endif
	cmp #NEMESIS_MOST
	bcc @free
	; The Whimsical Star's shots (45) are among these
	ldy #NEMESIS_MOST
	.if STEPS <> 50
	lda f:FAR_HELD_WEAPON
	cmp #2 * NEMESIS_WEAPON
	bne :+
	dey				; held for the clock of 50: those are hers, a star's shot has no gun that waits for it
	lda f:FAR_HELD_MORE
	bne @refused
:
	.endif
	ldx #.loword(FAR_SHOT_HEAD)
@one:	lda f:FAR_SHOTS + SHOT_HAS_NEXT,x
	and #$1FFF
	ora #.loword(FAR_SHOT_HEAD) & $E000
	tax
	cpx #.loword(FAR_SHOT_HEAD)
	beq @free
	lda f:FAR_SHOTS + SHOT_HAS_TYPE,x
	cmp #NEMESIS_SHOT
	bne @one
	dey
	bne @one
@refused:
	.if STEPS <> 50
	stz e_gun_early			; perhaps with the look itself
	.endif
	NEXT_OBJECT
; There are fewer than two of her shots: one more, from her place, the way she looks
@free:
	.if STEPS <> 50
	lda f:FAR_SHOTS_BORN
	pha
	lda e_gun_early
	beq @on_time
	lda f:FAR_SHOTS_STILL		; in advance: it stands still in the next frame, two behind the one of this clock
	.repeat 2
	asl a
	bit #CLOCKS_END
	beq :+
	lda #CLOCKS_FIRST
:
	.endrepeat
	sta f:FAR_SHOTS_BORN
@on_time:
	.endif
	ldx e_parent
	lda f:RECORDS + r_x,x
	sta new_x
	lda f:RECORDS + r_x + 2,x
	sta new_x + 2
	lda f:RECORDS + r_y,x
	sta new_y
	lda f:RECORDS + r_y + 2,x
	sta new_y + 2
	ldx e_dir
	lda e_frame
	beq :+
	ldx #DIR_UP
	dec a
	beq :+
	ldx #DIR_DOWN
:	lda #NEMESIS_SHOT
	CALL_NEAR shot_make
	.if STEPS <> 50
	pla
	sta f:FAR_SHOTS_BORN
	.endif
	EFFECT EFFECT_END		; a star
	SOUND SOUND_NEMESIS
	NEXT_OBJECT
