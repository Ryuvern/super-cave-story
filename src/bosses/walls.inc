; Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
;
; The parts of a boss against the map: what each step asks of a part (0x473080). The rest is in walls.s. Needs D = 0, DB = 0 and
; BMAP = BOSS_BLOCK. make_list.py writes for each boss which of its parts the walls stop at all.
.ifndef BOSS_WALLS_INC
BOSS_WALLS_INC = 1

; What a part remembers, in fields that only the lists and the walls of objects use.
;	r_mode = 0	a box in which all tiles around the part are empty, whatever its hit box is: x and y from their second byte on, as an
;			object's (r_box_y is one less). r_box_w = 0: nothing is known
;	else		the last test, for exactly the same place and the same hit box: what came of it
MODE_NOTHING	= $8000		; it is not moved. (r_touch, which nobody else writes, still says what it touches)
MODE_X		= 1		; it is put to r_out_x; without this bit x stays
MODE_STOPS	= 2		; it is put to r_out_y and moves up or down no longer
MODE_STILL	= 4		; it is put there, and yspeed was 0: slopes, and walls at its sides
r_from_x	= r_link	; low word; over r_page
r_from_y	= r_page	; low word
r_from_high	= r_go		; the high words of both, x in the low byte. Bit 15 is never set: a place above the room or left of it is not kept
r_from_box	= r_act		; back + bottom
r_out_x		= r_box_x	; low words: a move into another 128 pixels is not kept
r_out_y		= r_box_y
.assert r_page = r_link + 2 && r_act = r_go + 2, error, "Fields that the walls of a part take"

; What is so special about a part that its walls have to ask for it in each step (make_list.py, WALLED)
WALLS_BIT	= 1		; it has BIT_NO_WALLS at times. A part without this never gets the bit while it lives
WALLS_BOX	= 2		; it has more than one hit box. No two of them have the same back + bottom
WALLS_DIES	= 4		; it is dead for a good part of the fight

; Part number `part` after its boss has moved it; asks = the sum of WALLS_*. Changes A, X, Y. Cycles: 58 with nothing near, 103 when it
; stands as in the step before; 25 more then for WALLS_BOX, 12 for WALLS_BIT, 9 for WALLS_DIES.
; A routine that changes BIT_PASS_44 or r_size, and nothing else, says PART_VOID part; so does one that gives a part without WALLS_BOX
; another hit box.
; 1. Is there anything to test? 2. If r_mode is 0: is the part still in the box without tiles? 3. Else: the same place and hit box as in the last test
; give the same answer.
.macro PART_WALLS part, asks
	.local P, memo, test, done, stops
P	= PARTS + (part) * RECORD_SIZE
	.if (asks) & WALLS_BIT
	lda a:P + r_bits
	and #BIT_NO_WALLS
	bne done
	.endif
	.if (asks) & WALLS_DIES
	lda a:P + r_type
	beq done
	.endif
	ldy a:P + r_mode
	bne memo
	lda a:P + r_x + 1
	sec
	sbc a:P + r_box_x
	cmp a:P + r_box_w
	bcs test
	lda a:P + r_y + 1
	sbc a:P + r_box_y		; C = 0: r_box_y is one less
	cmp a:P + r_box_h
	bcc done
test:	ldx #(part) * RECORD_SIZE
	jsl part_walls
	bra done
memo:	lda a:P + r_x
	cmp a:P + r_from_x
	bne test
	lda a:P + r_y
	cmp a:P + r_from_y
	bne test
	lda a:P + r_y + 2
	xba
	ora a:P + r_x + 2
	cmp a:P + r_from_high
	bne test
	.if (asks) & WALLS_BOX
	lda a:P + r_hit_back
	clc
	adc a:P + r_hit_bottom
	cmp a:P + r_from_box
	bne test
	.endif
	tya
	bmi done			; MODE_NOTHING
	lsr a				; C = MODE_X
	dec a
	beq stops
	lda a:P + r_yspeed
	bne test
stops:	stz a:P + r_yspeed
	lda a:P + r_out_y
	sta a:P + r_y
	bcc done
	lda a:P + r_out_x
	sta a:P + r_x
done:
.endmacro

; What part number `part` knows of the walls holds no longer: the next test looks at the tiles. Changes nothing else, not even A
.macro PART_VOID part
	stz a:PARTS + (part) * RECORD_SIZE + r_mode
	stz a:PARTS + (part) * RECORD_SIZE + r_box_w
.endmacro

.global part_walls : far
.endif
