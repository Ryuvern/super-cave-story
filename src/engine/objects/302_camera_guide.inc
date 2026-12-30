; Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
;
; TYPES 302
; NAME camera_guide
; BANK 2
; A thing that nobody sees; scripts let the camera follow it (type 302). The original's 0x462890.
; It stands in ten rooms, from Grasstown (6) to the Seal Chamber (87). States: 0 nothing; 10: 32 pixels above Quote; 20: it flies over the room and takes
; the hidden Quote along, so that things wake up; 30: 80 pixels below him; 100 and 101: half way between him and another object, whose event number the
; script gives as a direction; 0 = the boss.
GUIDE_SPEED	= SPEED($400)
GUIDE_BOSS	= $F000			; the boss's first part as a handle: BOSS_HANDLE of src/bosses

; e_x or e_y = (Quote's + the other's) / 2, rounded towards 0. X = the other's handle. Changes A, o_1
.macro HALF_WAY pos, player, field
	lda player
	clc
	adc f:RECORDS + field,x
	sta o_1
	lda player + 2
	adc f:RECORDS + field + 2,x
	bpl :+
	inc o_1				; a sum below 0
	bne :+
	inc a
:	cmp #$8000
	ror a
	sta pos + 2
	lda o_1
	ror a
	sta pos
.endmacro

	ROUTINE camera_guide
	lda e_state
	beq @end
	cmp #101
	bne @other
@between:
	ldx e_parent
	HALF_WAY e_x, p_x, r_x
	HALF_WAY e_y, p_y, r_y
@end:	NEXT_OBJECT

@other:	cmp #20
	beq @flies
	cmp #10
	beq @above
	cmp #30
	beq @below
	cmp #100
	bne @end
	inc e_state			; 100: who is the other one? His handle is e_parent from now on
	ldx #GUIDE_BOSS
	lda e_dir			; the original's number: 0, 1, 2 = left, up, right are ours of 1, 2, 0
	cmp #DIR_LEFT
	beq @found
	bcc @right_2
	cmp #DIR_UP
	bne @known
	dec a				; up: 1
	bra @known
@right_2:
	lda #2
@known:
	jsr object_of_event
	bcs @gone
@found:	stx e_parent
	jmp @between
@gone:	OBJECT_ENDS

@above:	lda #.loword(-POS(32 * PIXEL))
	ldy #$FFFF
	bra @beside
@below:	lda #POS(80 * PIXEL)
	ldy #0
; Y:A = how far below him
@beside:
	clc
	adc p_y
	sta e_y
	tya
	adc p_y + 2
	sta e_y + 2
	lda p_x
	sta e_x
	lda p_x + 2
	sta e_x + 2
	NEXT_OBJECT

; State 20: by its direction; with none of the four it stands still
@flies:	lda e_dir
	beq @right
	dec a
	beq @left
	dec a
	beq @up
	dec a
	bne @takes
	lda #GUIDE_SPEED
	bra @y
@up:	lda #.loword(-GUIDE_SPEED)
@y:	MOVE_BY_A e_y
	bra @takes
@left:	lda #.loword(-GUIDE_SPEED)
	bra @x
@right:	lda #GUIDE_SPEED
@x:	MOVE_BY_A e_x
; Quote is where it is
@takes:	lda e_x
	sta p_x
	lda e_x + 2
	sta p_x + 2
	lda e_y
	sta p_y
	lda e_y + 2
	sta p_y + 2
	NEXT_OBJECT
