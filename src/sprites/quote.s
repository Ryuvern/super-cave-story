; Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
;
; Quote, what he holds and the bubble around him under water: 0x415250. No object and no part of a chain: he keeps his place on the screen by himself
; (src/player/view.s). His cells and his gun's: cells.s.
; SA-1, A16, X16, D = DRAW_D, any DB, called with jsl between draw_begin and draw_end. A, X, Y are lost unless a line says otherwise.
.include "draw.inc"
.p816
.import draw_sprite
.import QUOTE_ROWS : far, GUN_ROWS : far
.import quote_row : far, gun_row : far, quote_shown : far, small_shield : far, small_usual : far
.import step50, p_flags, p_shown, p_equipment, p_touch, p_unit, hud_hurt, draw_x, draw_y, view_x, view_y
.export draw_player, bubble_counts : far, bubble_time : far

LOADS		= ^QUOTE_ROWS << 16	; bank of small_rooms.s
.define GUN_ROW LOADS + .loword(GUN_ROWS)
.define QUOTE_ROW LOADS + .loword(QUOTE_ROWS)
PLAYER		= 6			; his class
ASKED		= draw_asked + 2 * PLAYER + 16	; what the better half of his class wanted in this frame
PLAYER_HIDDEN	= $02			; p_flags
PLAYER_ALIVE	= $80
EQUIP_AIR	= $10			; p_equipment
IN_WATER	= $0100			; p_touch
FLIES		= 1			; p_unit
; All places count from 12 pixels left of the corner of his 16x16 pixels and 5 above it (AROUND in small.py). Nothing reaches further to the right than
; REACH_X from there, or further down than 30, which may lie below the screen:
AROUND_X	= 12
AROUND_Y	= 5
REACH_X		= 40
MOST		= 3 + 1 + 6		; entries: his gun, he, the bubble
; draw_sprite is told class and size in draw_corner_x and _y, so at an edge his corner is in two others:
edge_x		= draw_corner
edge_y		= draw_before

.segment "SPRITEKEPT" : far
bubble_time:	.res 2			; in how many steps of the clock of 50 he was drawn since the game began: bubble_counts

.segment "DRAWCODE"
.a16
.i16

; PART: one more part from X + at on: tile word, y << 8 | x. 21 cycles. Carry is clear and stays so
.macro PART at, corner
	lda f:LOADS + at,x
	pha
	lda f:LOADS + at + 2,x
	adc <corner
	pha
.endmacro
; BITS_OF: X = for f:BITS + k,x, k = 0: the entry filled last
.macro BITS_OF
	tsc
	lsr
	lsr				; carry is set
	adc <draw_bits
	tax
.endmacro

nothing:
	rtl
; draw_player: Quote, behind his shots: his gun, then he in front of it, then the bubble. Nothing when he is dead or hidden; while he blinks he is away and his gun stays.
; The shots come before him, and a crowd of them (Ballos) can take all that the objects have left, and he would be gone for a moment. So the caller has left QUOTE_KEPT
; entries more until now (draw_leave), and they are his. What he does not need is anybody's. Only the bubble may be left out.
; In:      quote_row, gun_row (cells_begin), draw_x, draw_y, view_x, view_y: his place and the camera's in whole pixels.
; Changes: A, X, Y; draw_p, draw_stack, draw_corner_x and draw_corner_y, which are draw_who and draw_size, too; draw_at goes on. draw_last is 4 * QUOTE_KEPT less, and
;          so is draw_real_floor when the places are not shared out.
; Cost:    with the call 327 cycles without a gun, 447 with the Polar Star, 338 more for the bubble, 999 at an edge; and 26 for his places.
draw_player:
	lda <draw_last
	sec
	sbc #4 * QUOTE_KEPT
	sta <draw_last
	lda <draw_real_floor
	bmi @his_places				; the places are shared out: every picture looks at draw_last
	sbc #4 * QUOTE_KEPT		; carry is set
	sta <draw_real_floor
@his_places:
	lda f:p_flags
	and #PLAYER_ALIVE | PLAYER_HIDDEN
	cmp #PLAYER_ALIVE
	bne nothing
	lda f:draw_y
	sec
	sbc f:view_y
	sec
	sbc #AROUND_Y
	sta <draw_corner_y
	lda f:draw_x
	sec
	sbc f:view_x
	sec
	sbc #AROUND_X
	sta <draw_corner_x
	cmp #SCREEN_W - REACH_X + 1
	bcs @edge
	lda <draw_corner_y
	beq @edge			; what he holds may be one pixel higher
	cmp #SCREEN_H
	bcs @edge
	xba
	ora <draw_corner_x
	sta <draw_p
	lda <draw_at
	sbc #4 * MOST - 1		; carry is clear
	cmp <draw_last
	bcs :+
@edge:
	jmp at_edge
:
	tsc
	sta <draw_stack
	lda <draw_at
	tcs
	clc
	; His gun: behind him. While he blinks it is still there
	lda f:p_shown
	ora f:hud_hurt
	bne :+
	jmp done			; he is not there at all
:
	lda f:quote_row
	tax
	lda <draw_p
	sec
	sbc f:QUOTE_ROW + 6,x
	sta <draw_scratch
	lda f:gun_row
	tax
	lda f:GUN_ROW + 2,x
	bne :+
	jmp himself
:
	cmp #8
	bcc gun_1
	bne :+
	jmp gun_2
:
	jmp gun_3
; GUN: his gun of so many parts from line X of GUN_ROWS on, all with his class, and 8x8 where the room's usual size is 16x16
.macro GUN count
	clc
	.repeat count, k
	PART .loword(GUN_ROWS) + 4 + 4 * k, draw_scratch
	.endrepeat
	tsx
	lda #PLAYER
	.repeat count, k
	sta f:INFO + 4 * k,x
	.endrepeat
	lda f:small_usual
	bne :+
	BITS_OF
	sep #$20
	.a8
	lda #0
	.repeat count, k		; one entry with each store: see MARKS in draw.inc
	sta f:BITS + k,x
	.endrepeat
	rep #$20
	.a16
:
.endmacro
gun_1:
	GUN 1
	jmp himself
gun_3:
	GUN 3
	jmp himself
gun_2:
	GUN 2
himself:
	lda f:p_shown
	beq to_done
	lda f:quote_shown
	beq to_done			; no picture of his has been sent yet
	lda f:quote_row
	tax
	clc
	PART .loword(QUOTE_ROWS) + 2, draw_p
	tsx
	lda #PLAYER
	sta f:INFO,x
	lda f:small_usual
	beq @large_is_usual
	BITS_OF
	sep #$20
	.a8
	lda #2
	sta f:BITS,x
	rep #$20
	.a16
@large_is_usual:
	; The bubble around him
	tsc
	sta <draw_at
	lda <draw_stack
	tcs
	jsr bubble
	lda <draw_at
	tcs
	bcc :+
to_done:
	jmp done
:
	.repeat 6, k
	PART 4 * k, draw_p
	.endrepeat
	tsx
	lda #PLAYER
	.repeat 6, k
	sta f:INFO + 4 * k,x
	.endrepeat
	lda f:small_usual
	bne @large_usual
	BITS_OF
	sep #$20
	.a8
	lda #0				; the five small parts; the large one was the first
	.repeat 5, k
	sta f:BITS + k,x
	.endrepeat
	rep #$20
	.a16
	bra done
@large_usual:
	BITS_OF
	sep #$20
	.a8
	lda #2
	sta f:BITS + 5,x
	rep #$20
	.a16
done:
	tsc
	tax
	lda <draw_stack
	tcs
count_his:	; X = the place in the table now, draw_at = where the counting begins: behind the bubble when he is whole on the screen, as his own
			; entries were taken off draw_at for the bubble's test; at an edge in front of all of them. When the places are shared out, so many are added to
			; what his class wanted
	lda <draw_half
	lsr
	bcc @not_shared
	txa				; the places are shared out: so many are his
	eor #$FFFF
	sec
	adc <draw_at
	clc
	adc <ASKED
	sta <ASKED
@not_shared:
	stx <draw_at
	rtl

; ---------------------------------------------------------------- at an edge, or hardly any place left in the table: every part for itself
at_edge:
	lda <draw_at
	pha
	lda <draw_corner_x
	sta <edge_x
	lda <draw_corner_y
	sta <edge_y
	lda #PLAYER
	sta <draw_who
	stz <draw_size
	lda f:p_shown
	ora f:hud_hurt
	beq @himself
	lda <edge_y
	pha
	lda f:quote_row
	tax
	lda f:QUOTE_ROW + 6,x
	beq :+				; in some pictures he is lifted: his gun is a pixel higher
	dec <edge_y
:
	lda f:gun_row
	tax
	lda f:GUN_ROW + 2,x
	beq @no_gun
	tay
	txa
	clc
	adc #.loword(GUN_ROWS) + 4
	tax
	jsr parts
@no_gun:
	pla
	sta <edge_y
@himself:
	lda f:p_shown
	beq @none
	lda f:quote_shown
	beq @none
	lda #2
	sta <draw_size
	lda f:quote_row
	clc
	adc #.loword(QUOTE_ROWS) + 2
	tax
	ldy #4
	jsr parts
	jsr bubble
	bcs @none
	phx
	ldy #4
	jsr parts
	stz <draw_size
	pla
	clc
	adc #4
	tax
	ldy #5 * 4
	jsr parts
@none:
	ldx <draw_at
	pla
	sta <draw_at
	jmp count_his

; bubble: is there one around him? In the water with the air tank, and always when he flies. Out: carry clear: X = its six parts in the bank LOADS. Set: there is none.
; Keeps Y. Changes A
bubble:
	lda f:p_unit
	cmp #FLIES
	beq @has_one
	lda f:p_equipment
	and #EQUIP_AIR
	beq @no
	lda f:p_touch
	and #IN_WATER
	beq @no
@has_one:
	lda f:small_shield
	beq @no				; the room has no picture of it
	pha
	lda f:bubble_time
	and #2
	tax
	pla
	clc
	adc f:bubble_frames,x
	tax
	clc
	rts
@no:
	sec
	rts

; parts: some parts of him one after the other, each only when it is on the screen (draw_sprite). In: Y = 4 * how many, X = where their lines begin in the bank LOADS;
; edge_x, edge_y = the place that they count from; draw_size, draw_who. Changes A, X, Y
parts:
	phy
	phx
	lda f:LOADS,x
	tay
	lda f:LOADS + 2,x
	and #$00FF
	clc
	adc <edge_x
	pha
	lda f:LOADS + 3,x
	and #$00FF
	clc
	adc <edge_y
	tax
	pla
	jsl draw_sprite
	pla
	clc
	adc #4
	tax
	pla
	sec
	sbc #4
	tay
	bne parts
	rts

; Its two pictures, each for two steps of the original
bubble_frames:	.word 0, 24

; bubble_counts: a picture of the game has begun (src/main/frame.s): the clock of the bubble goes on. The original counts every drawing in which he is seen, in the water
; or not, in a frozen game too (0x415575: not while he blinks away), and never begins anew in a room. Any D, DB = 0. Changes A
bubble_counts:
	lda a:step50
	beq @not_counted
	lda a:p_shown
	beq @not_counted
	lda f:bubble_time
	inc
	sta f:bubble_time
@not_counted:	rtl
