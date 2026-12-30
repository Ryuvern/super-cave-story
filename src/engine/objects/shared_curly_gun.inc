; Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
;
; What Curly's gun at Quote's side does, whichever it is: 181 her machine gun, 182 the Polar Star. It is in her hand, and shoots for 60 steps when
; she says so (CURLY_ORDER = 10 in her record). The text is the body of both routines. Before it stand: GUN_SHOT, the shot; GUN_EVERY, the steps
; between two; GUN_TIMES, its table (GUN_TABLE); gun_held, 2 bytes of its own. Its pictures: 0 ahead, 1 up.
; States: 0 in her hand; 10 a burst, e_timer its steps.
; Wherever it reads Curly's record (RECORDS + field,x), X = her handle, e_parent.
.include "shared_held.inc"			; FELL_BY
GUN_BESIDE	= POS($1000)
GUN_ABOVE	= POS($1400)
GUN_STEP	= POS($200)
GUN_MUZZLE	= POS($800)		; from the gun on
GUN_LOWER	= POS($600)
GUN_MUZZLE_UP	= POS($400)
GUN_HIGHER	= POS($800)
; For each step of a burst whether it shoots
.macro GUN_TABLE
	.repeat 60 + 1, N
	.byte (N .mod GUN_EVERY) = 1
	.endrepeat
	.byte 0				; it is read with 16 bits
.endmacro

	ldx e_parent
	jeq @end
	lda e_state
	jne @bursts
	lda f:RECORDS + CURLY_ORDER,x
	jne @ordered
; Its place beside her, for the way she looks. A bit of her picture's number says that she is one step higher
@places:
	lda f:RECORDS + r_frame,x	; from 4 on she looks up
	cmp #4
	jcs @up
	tay
	lda f:RECORDS + r_dir,x
	cmp e_dir
	jne @turns
@turned:
	lsr a
	bcs @left
	lda f:RECORDS + r_x,x
	clc
	adc #GUN_BESIDE
	sta e_x
	lda f:RECORDS + r_x + 2,x
	adc #0
	bra @beside
@left:	lda f:RECORDS + r_x,x
	sec
	sbc #GUN_BESIDE
	sta e_x
	lda f:RECORDS + r_x + 2,x
	sbc #0
@beside:
	sta e_x + 2
	tya
	lsr a				; it goes up with each of her steps
	bcc :+
	lda f:RECORDS + r_y,x
	sbc #GUN_STEP			; C = 1
	bra @high
:	lda f:RECORDS + r_y,x
	sec
@high:	sta e_y
	lda f:RECORDS + r_y + 2,x
	sbc #0
	sta e_y + 2
	lda #0
@shows:	cmp e_frame
	bne @other
@shown:	HOLDS_AS_OWNER e_gun_held
@end:	NEXT_OBJECT

@turns:	sta e_dir
	PICTURE_CHANGED			; keeps A
	jmp @turned
@other:	sta e_frame
	PICTURE_CHANGED
	bra @shown

@up:	cmp #8				; 15: she lies
	bcs @above
	lsr a
	bcc @above
	ldy #.loword(-GUN_ABOVE - GUN_STEP)
	bra :+
@above:	ldy #.loword(-GUN_ABOVE)
:	lda f:RECORDS + r_dir,x
	cmp e_dir
	beq :+
	sta e_dir
	PICTURE_CHANGED
:	lda f:RECORDS + r_x,x
	sta e_x
	lda f:RECORDS + r_x + 2,x
	sta e_x + 2
	tya
	clc
	adc f:RECORDS + r_y,x
	sta e_y
	lda f:RECORDS + r_y + 2,x
	adc #$FFFF
	sta e_y + 2
	lda #1
	jmp @shows

@ordered:
	cmp #10
	bne @to_places
	lda #0
	sta f:RECORDS + CURLY_ORDER,x
	lda #10
	sta e_state
	stz e_timer
@to_places:
	jmp @places

; A burst. Where the shot begins follows from her place, as the gun's does
@bursts:
	unless_tick @to_places
	lda e_timer
	inc a
	sta e_timer
	cmp #TIME(60)
	bne :+
	stz e_state
:	tax
	lda f:GUN_TIMES,x
	ldx e_parent
	lsr a
	bcc @to_places
	lda f:RECORDS + r_frame,x
	cmp #4
	bcs @shoots_up
	lsr a
	lda #GUN_LOWER
	bcc :+
	lda #GUN_LOWER - GUN_STEP
:	sta new_y
	ldy #DIR_RIGHT			; = 0
	lda #GUN_BESIDE + GUN_MUZZLE
	bra @from
@shoots_up:
	cmp #8
	bcs @level
	lsr a
	lda #.loword(-GUN_ABOVE - GUN_HIGHER - GUN_STEP)
	bcs @height
@level:	lda #.loword(-GUN_ABOVE - GUN_HIGHER)
@height: sta new_y
	ldy #DIR_UP
	lda #GUN_MUZZLE_UP
@from:	sta new_x			; as if she looked to the right; turned round now when she looks to the left
	lda f:RECORDS + r_dir,x
	beq @sides
	lda #0
	sec
	sbc new_x
	sta new_x
	cpy #DIR_RIGHT
	bne @sides
	ldy #DIR_LEFT
@sides:	stz new_x + 2
	lda new_x
	bpl :+
	dec new_x + 2
:	clc
	adc f:RECORDS + r_x,x
	sta new_x
	lda new_x + 2
	adc f:RECORDS + r_x + 2,x
	sta new_x + 2
	stz new_y + 2
	lda new_y
	bpl :+
	dec new_y + 2
:	clc
	adc f:RECORDS + r_y,x
	sta new_y
	lda new_y + 2
	adc f:RECORDS + r_y + 2,x
	sta new_y + 2
	FELL_BY				; a tenth of a pixel, and it decides: who stands on her floor is hit by the shot upwards in the step that makes it
	clc
	adc new_y
	sta new_y
	bcc :+
	inc new_y + 2
:	tyx
	lda #GUN_SHOT
	CALL_NEAR shot_make
	EFFECT EFFECT_END
	ldx e_parent
	jmp @places
