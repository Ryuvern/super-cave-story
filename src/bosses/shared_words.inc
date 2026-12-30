; Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
;
; Words for the routines of several bosses (the Core, Ironhead, the Sisters, the Undead Core, Ballos): parts that go to a mark or hang on another part,
; clouds of smoke, and the lists from which a boss's parts begin.
; A file N_name.inc includes it; nothing here takes a byte by itself. D = the part and DB = 0 as in a boss's routine, unless a line says otherwise.
.ifndef BOSS_WORDS
BOSS_WORDS	= 1

.include "shared_asks.inc"

; A far routine of another part of the game (the camera, the sound), called with its A; BOSS_FAR of shared_asks.inc is for one without. Leaves D = the
; parts.
.macro BOSS_FAR_A routine
	pea $3000
	pld
	jsl routine
	pea PARTS
	pld
.endmacro

; The part in D comes nearer to its mark: one n-th of the way that is left, in each of the original's steps. PULL_FACTOR first, then PULL_NEARER for each
; axis (pos = e_x, mark = e_xmark). At 50 steps exactly the original's division, rounded towards 0. At 60: 1 - (1 - 1/n) ^ (5/6) of the way,
; which is taken in half pixels, so it ends within half a pixel of the mark: 45 cycles, 17 when it is there.
; Changes A; at 50 steps Y, w_1 and w_2, too
PULL_16		= 3431		; of 65536
PULL_8TH	= 6901
.macro PULL_FACTOR factor
	.if STEPS <> 50
	lda #factor
	sta FACTOR_1			; the multiplier keeps this one
	.endif
.endmacro
.macro PULL_NEARER pos, mark, shifts
	.local @there, @back, @all
	.if STEPS = 50
	lda mark
	sec
	sbc pos
	tay
	lda mark + 2
	sbc pos + 2
	bmi @back
	sty w_1
	sta w_2
	.repeat shifts
	lsr w_2
	ror w_1
	.endrepeat
	lda pos
	clc
	adc w_1
	sta pos
	lda pos + 2
	adc w_2
	sta pos + 2
	bra @all
@back:	eor #$FFFF
	sta w_2
	tya
	eor #$FFFF
	inc a
	sta w_1
	bne :+
	inc w_2
:	.repeat shifts
	lsr w_2
	ror w_1
	.endrepeat
	lda pos
	sec
	sbc w_1
	sta pos
	lda pos + 2
	sbc w_2
	sta pos + 2
@all:
	.else
	lda mark + 1
	sec
	sbc pos + 1
	beq @there
	sta FACTOR_2
	bmi @back
	clc
	lda PRODUCT + 1
	adc pos
	sta pos
	bcc @there
	inc pos + 2
	bra @there
@back:	clc
	lda PRODUCT + 1
	adc pos
	sta pos
	bcs @there
	dec pos + 2
@there:
	.endif
.endmacro

; A = a field of this part + a constant, kept in the same field of the part `there` (the parts that hang on the body). 34 cycles. Changes A
.macro HANG_AT there, field, offset
	lda field
	clc
	adc #.loword(offset)
	sta a:there + field
	lda field + 2
	adc #.hiword(offset)
	sta a:there + field + 2
.endmacro

; A new cloud of smoke at new_x, new_y, looking left with no speed: it draws one in its first step. The original gives each a speed by chance here,
; which nobody ever sees; the comparison build draws those two numbers as well (CLOUD_SPEEDS, before the place is drawn). Both change A, X, Y.
.macro CLOUD_SPEEDS
	.if STEPS = 50
	jsr random_next
	jsr random_next
	.endif
.endmacro
.macro CLOUD
	stz new_xspeed
	stz new_yspeed
	stz new_parent
	lda #DIR_LEFT
	sta new_dir
	lda #TYPE_CLOUD
	BOSS_MAKES
.endmacro

; IS_STATE: A = the state. When it is `number`, on to `there`, which may be further away than a branch reaches. Keeps A
.macro IS_STATE number, there
	.local @not
	cmp #number
	bne @not
	jmp there
@not:
.endmacro

; What the parts have from the beginning: a list of pairs of words, the offset of a field and its number, from `list` to `ends`. BEGIN_FIELDS writes them;
; the frame has cleared all parts (boss_start). Changes A, X, Y
.macro BEGIN_FIELDS list, ends
	.local @field
	ldx #ends - list - 4
@field:	lda f:list,x
	tay
	lda f:list + 2,x
	sta a:PARTS,y
	dex
	dex
	dex
	dex
	bpl @field
.endmacro
; One pair of such a list: the field of the part `there` begins with this number. The macros behind it are its place, its hit box and its view box
.macro BEGINS there, field, number
	.word there - PARTS + field, number
.endmacro
.macro BEGINS_AT there, right, down	; its place
	BEGINS there, r_x, .loword(right)
	BEGINS there, r_x + 2, .hiword(right)
	BEGINS there, r_y, .loword(down)
	BEGINS there, r_y + 2, .hiword(down)
.endmacro
.macro BEGINS_BOX there, front, back, high, low
	BEGINS there, r_hit_front, front
	BEGINS there, r_hit_back, back
	BEGINS there, r_hit_top, high
	BEGINS there, r_hit_bottom, low
.endmacro
.macro BEGINS_VIEW there, front, back, high, low	; in pixels
	BEGINS there, r_view_front, front
	BEGINS there, r_view_back, back
	BEGINS there, r_view_top, high
	BEGINS there, r_view_bottom, low
.endmacro
.endif
