; Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
;
; TYPES 282
; NAME udmini_platform
; BANK 6
; BETWEEN x=udmini_rest_x y=udmini_rest_y
; The small cores that fly past in the fight with the Undead Core (type 282; src/bosses/7_undead_core.inc makes them), to the left and in waves; Quote can
; ride on them. The original's 0x45E4C0. States: 0 new, 20 it flies.
; Pictures: 0 lit, 1 dark, 2 open. When he stands on one it opens and flies to the height of the Core. When he is between it and a wall, the ceiling or
; the floor it goes dark instead of crushing him, and he can pass through it from then on. e_ymark = the height that it swings around. e_udmini_beside = 3, 6 or 9:
; the picture shown is so many further on.
UDMINI_FAST	= POS($200)
UDMINI_PULL	= POS($10)
UDMINI_FASTEST	= POS($100)
UDMINI_HEIGHT	= POS($12000)		; the Core's height
UDMINI_GONE	= $8000 / 256		; 64 pixels left of the room, in half pixels
UDMINI_WIDE	= 32			; from its middle to the left edge of its picture ...
UDMINI_HIGH	= 20			; ... and to the upper one
UDMINI_NEAR	= 57 * MID		; further away nothing here concerns him: the largest distance below is 28 pixels
; Its speeds are the original's own, and it is shown between two of its steps (shared_between.inc).
.include "shared_swing.inc"
.include "shared_between.inc"
OWN_FIELDS
OWN "udmini_rest_x", 2
OWN "udmini_rest_y", 2
OWN "udmini_beside", 2

; Goes on when A is between the two numbers, neither of them included, else to `no`. Changes A
.macro IS_BETWEEN least, most, no
	sec
	sbc #(least) + 1
	cmp #(most) - (least) - 1
	bcs no
.endmacro
; Goes on when he is less than `most` to its side (o_1), else to `no`. Changes A
.macro BESIDE_BY most, no
	lda o_1
	clc
	adc #(most) - 1
	cmp #2 * (most) - 1
	bcs no
.endmacro

	ROUTINE udmini_platform
	BETWEEN_BEGINS e_udmini_rest_x, e_udmini_rest_y
	lda e_state
	beq @to_first
@begun:	lda e_x + 2
	bmi @left
@flies:	lda e_x + 1
	sec
	sbc p_x + 1
	clc
	adc #UDMINI_NEAR
	cmp #2 * UDMINI_NEAR + 1
	bcc @to_near
@calm:	lda e_frame
	cmp #2
	beq @shuts
	bra @swings
@to_first:
	jmp @first
@to_near:
	jmp @near
@left:	jmp @leaves
; He does not ride on it: an open one shuts again, and it swings
@shuts:	stz e_frame
	PICTURE_CHANGED
@swings:
	SWING e_y, e_yspeed, e_ymark, UDMINI_PULL, UDMINI_FASTEST, NONE
@moves:	lda e_x
	sec
	sbc #UDMINI_FAST
	sta e_x
	bcs :+
	dec e_x + 2
:	; The corner of its picture is above the room or left of it: there the original draws it a pixel further down or to the right (art.py, BESIDE)
	ldy #0
	lda e_x + 1			; in half pixels
	sec
	sbc #2 * UDMINI_WIDE
	bpl :+
	ldy #6
:	lda e_y + 1
	sec
	sbc #2 * UDMINI_HIGH
	bpl :+
	iny
	iny
	iny
:	tya
	bne @beside
	lda e_udmini_beside
	bne @again
	jmp @end
; Its corner is in the room again: the usual picture
@again:	stz e_udmini_beside
	PICTURE_CHANGED
	jmp @end
@beside:
	sta e_udmini_beside
	clc
	adc e_frame
	PICTURE_IS_A
	jmp @end

; State 0: its height, its speed to the left, and by chance whether it swings up or down first
@first:	lda #20
	sta e_state
	PICTURE_CHANGED			; it comes from beside the screen: with the picture of the unborn, which is a small one, it would be looked for only when its middle is there
	lda e_y
	sta e_ymark
	lda e_y + 2
	sta e_ymark + 2
	lda #.loword(-UDMINI_FAST)
	sta e_xspeed			; for good: he is carried by it
	HOLD HOLD_ACROSS | HOLD_DOWN
	lda #101
	jsr random_below
	lsr a
	lda #UDMINI_FASTEST
	bcc :+
	lda #.loword(-UDMINI_FASTEST)
:	sta e_yspeed
	jmp @begun

; ---- He is near and touches something
@near:	lda p_touch
	and #TOUCH_LEFT | TOUCH_RIGHT | TOUCH_UP | TOUCH_FLOOR
	bne :+
	jmp @calm
:	lda e_x				; its place before this step less his: across it fits in 16 bits here, down it stops at their ends
	sec
	sbc p_x
	sta o_1
	lda e_y
	sec
	sbc p_y
	tax
	lda e_y + 2
	sbc p_y + 2
	beq @below_him
	inc a
	bne @far_down
	txa
	bmi @known
	lda #$FFFF			; 64 to 128 pixels above him
@far_down:
	asl a				; the carry is the sign
	lda #$8000
	bcs @known
@too_far:
	lda #$7FFF
	bra @known
@below_him:
	txa
	bmi @too_far
@known:	sta o_2
	SWING e_y, e_yspeed, e_ymark, UDMINI_PULL, UDMINI_FASTEST, NONE
	lda p_touch
	bmi :+				; TOUCH_FLOOR
	jmp @not_on_it
:	lda o_2
	bmi @off_it
	cmp #POS($800) + 1
	bcc @off_it
	BESIDE_BY POS($3000), @off_it
	lda e_frame			; he rides on it
	cmp #2
	beq @rides
	lda #2
	sta e_frame
	PICTURE_CHANGED
	lda #.loword(UDMINI_HEIGHT)
	sta e_ymark
	lda #.hiword(UDMINI_HEIGHT)
	sta e_ymark + 2
@rides:	lda p_touch
	and #TOUCH_LEFT | TOUCH_RIGHT | TOUCH_UP
	bne @asks
	jmp @moves
@off_it:
@not_on_it:
	lda e_frame
	beq @asks
	dec a
	bne :+				; dark for good
	jmp @moves
:	stz e_frame
	PICTURE_CHANGED

; Is he between it and what he touches? He is there when it reaches up to 8 pixels into him, or 12 from above
@asks:	lda o_2
	clc
	adc #POS($2E00) - 1
	cmp #2 * POS($2E00) - 1
	bcs @to_level
	lda p_touch
	asl a
	bpl :+				; TOUCH_LEFT
	lda o_1
	IS_BETWEEN POS($2600), POS($3600), :+
	jmp @dark
:	lda p_touch
	lsr a				; TOUCH_RIGHT
	bcc @to_level
	lda p_x
	sec
	sbc e_x
	IS_BETWEEN POS($2600), POS($3600), @level
	bra @dark
@to_level:
@level:	lda p_touch
	bit #TOUCH_UP
	beq @below
	lda o_2
	IS_BETWEEN POS($1E00), POS($2E00), @below
	BESIDE_BY POS($3000), @below
	bra @dark
@below:	lda p_touch
	bpl @no				; TOUCH_FLOOR
	lda #0
	sec
	sbc o_2
	IS_BETWEEN POS($1600), POS($3600), @no
	BESIDE_BY POS($3800), @no
; It goes dark, and is not hard any more
@dark:	lda #BIT_HARD
	trb e_bits
	lda #1
	sta e_frame
	sta f:DARK_ASKED		; one of its colours has the place of one of Misery's: it comes now
	PICTURE_CHANGED
@no:	jmp @moves

@leaves:
	lda e_x + 1			; it is left of the room's edge
	cmp #.loword(-UDMINI_GONE)
	bmi :+
	jmp @flies
:	OBJECT_ENDS
@end:	BETWEEN_SHOWS e_udmini_rest_x, e_udmini_rest_y	; Quote stands on it: also in full frames
