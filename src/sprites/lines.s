; Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
;
; The line manager for the drawing's sprite table: leaves sprites out until no line has more than 32 sprites or 34 pieces of 8 pixels. SA-1 only.
;
; 1. filter: how many sprites start in each band of 8 lines. In most frames that is all. When a band has many, the 8x8 ones are counted too.
; 2. lists: every line gets the list of the sprites that start on it, and 8x8 and 16x16 sprites are counted apart. That finds the crowded bands. After a
;    crowded frame the next ones begin with it.
; 3. walk: down the lines of the crowded bands, with a running count. A line that is too full calls make_room.
; 4. make_room: puts the sprites of the last 16 lines on one stack for each group and takes them from the lowest group first.
; A sprite that is taken gets the line HIDDEN_Y; nobody else's place changes.
;
; Whoever calls needs lines_table alone; all else here is reached from it, and goes back to the caller through `leave`. Much of the code is made by macros, once for
; each packet and each kind of walk, so that no address has to be worked out while it runs: a_ and b_ in a name stand for the packet, n_, t_, w_ and u_ for the
; walk (REGION). Between the parts D and the size of A change: every part says what it begins with.
.include "../../src/platform/lines.inc"
.include "../../src/platform/snes.inc"
.export lines_table

.p816
BANDS		= SCREEN_H / 8
STARTS		= BANDS + 2		; bins of 8 start lines: from y = -16 to 223
NO_BIN		= STARTS		; bin of the hidden entries
.assert (PACKET_A | PACKET_B) & $FF = 0, error, "draw_count in draw.inc needs that"
IN_WINDOW	= $6000 - PACKET_A	; from a packet's place in bank $40 to the one in the window, when that shows the packets

; A sprite's id is one byte: its entry, plus BIG for 16x16. 0 ends a list, so entry 0 always counts as 16x16: it is in use only when all 128 are.
BIG		= $80
LAST_ENTRY	= ENTRIES - 1
HALF_TABLE	= 64			; ids below are the entries whose bytes are in the first 256 of the table

; Two walks. The usual one counts pieces only, in one byte: 128 = too many. The wide one counts sprites as well, in the high byte of a word: only for
; frames in which more than 32 sprites could have no more than 34 pieces, or in which a byte is not enough for the pieces of one line.
COUNT_ZERO	= 127 - LINE_PIECES
WIDE_ZERO	= ((127 - LINE_SPRITES) << 8) | COUNT_ZERO
TOO_MANY	= $8080
WIDE_FROM	= 64			; 16x16 sprites in three bins in a row from which on the wide walk is taken: 2 * 63 + 31 + COUNT_ZERO < 256

; Groups: class + the word's bit 7 (which half of its class) + QUARTER from the entry's number. Which half and quarter gives way first changes with the frame:
; so the order in which the groups are asked does.
HALF		= $80
QUARTER		= 8

; Work memory: LINES_WORK is the direct page
tops		= WORK + $00		; last sprite of each group: 16 bytes, and 16 more from + HALF on
ring		= WORK + $10		; 16 bytes (wide: words): what leaves the count at the start of line n, by n mod 16
; The filters use the space of tops and ring
bins		= WORK + $00		; 31 bytes: sprites that start in each bin, + 37, 37, 36 in turn: 110 for any three in a row
twos		= WORK + $00		; 32 bytes: the 16x16 ones, from 0 on
small		= WORK + $20		; 32 bytes: the 8x8 ones, + SMALL_EVEN and SMALL_ODD in turn: a sum of two has bit 7 when a line can have too much
SMALL_EVEN	= (127 - LINE_PIECES) / 2
SMALL_ODD	= 127 - LINE_PIECES - SMALL_EVEN
MOST_CROWDED	= 6 * ENTRIES / (LINE_SPRITES + 1)	; a 16x16 sprite counts 2 in three bands, an 8x8 sprite 1 in two
crowded		= WORK + $40		; numbers of the crowded bands, then NONE
NONE		= $FF
WORK_AT		.set crowded + MOST_CROWDED + 1
; WORK_BYTES: the next bytes of the work memory get this name
.macro WORK_BYTES name, bytes
	name = WORK_AT
	WORK_AT .set WORK_AT + bytes
.endmacro
	WORK_BYTES count, 2		; running count
	WORK_BYTES before, 2		; the count before the sprites of a line
	WORK_BYTES base, 1		; first line of the block of 16 lines. Lines -16 to -1 are 240 to 255
	WORK_BYTES stop_mid, 1		; the block in which the walk ends after 8 lines,
	WORK_BYTES stop_end, 1		;   and the one in which it does after 16. One of the two is NEVER
	WORK_BYTES line, 1		; line that is too full
	WORK_BYTES sorted, 1		; last line whose sprites are on the stacks
	WORK_BYTES near, 1		; NEAR, but 0 as long as the stacks are those of another region
	WORK_BYTES leaves, 1		; place in ring
	WORK_BYTES until, 1		; last line on which only 16x16 sprites still count
	WORK_BYTES start, 1		; a sprite's first line
	WORK_BYTES group, 1		; place in tops
	WORK_BYTES room, 2		; make_room for this packet,
	WORK_BYTES scan, 2		;   and its second half, for this frame
	WORK_BYTES first_entry, 2	; 4 * first entry in use
	WORK_BYTES packet, 2
	WORK_BYTES turn, 2		; the drawing's number of the frame
	WORK_BYTES band_index, 1	; place in crowded
	WORK_BYTES first_eight, 1	; first_entry / 32
	WORK_BYTES all_big, 1		; $AA as long as only 16x16 sprites have been put on lists
	WORK_BYTES wide, 1		; not 0: the wide walk
.assert WORK_AT <= tops + HALF && tops + HALF + 16 <= $100, error, "the work memory is its page's"
NEVER		= $FF			; no block starts there
NEAR		= 9			; less than so many lines: no 8x8 sprite among them has ended

; The lists. HEAD is a page of on-chip RAM that belongs to the locals of the objects' and the weapons' routines: nobody has anything there while the
; picture is made. LINK is the lower half of the SA-1's stack behind the work memory: at draw_lines the stack holds a few return addresses and the SA-1
; takes no interrupts.
LISTS_PAGE	= $3300
HEAD		= LISTS_PAGE		; first sprite that starts on each line: 256 bytes
LINK		= LINES_WORK + $0100	; 128 bytes: next sprite of the same line, and once a sprite is on a stack, the one below it. For a 16x16 sprite X <NEXT_BIG,x
NEXT_BIG	= $80
.assert LINES_WORK + NEXT_BIG = LINK - BIG && LINK + ENTRIES <= SA1_STACK_TOP - 100, error, "LINK's place"

.segment "PLATDP"
table_exact:	.res 1			; so many more frames begin with the lists
EXACT_FRAMES	= 1			; one is best: the lists cost more than both filters when no line is too full

.segment "LINECODE"
; ---------------------------------------------------------------- 1. filter
.a16
.i16
; lines_table: leaves sprites of a finished table out until no line has more than the picture chip can show. The table is one that was filled from its last entry down.
; Only for more than LINE_PIECES / 2 sprites: fewer can never be too many, and the caller knows their number.
; In:      A16, X16, D = IRAM; A = 4 * the first entry in use, X = the packet's place in bank $40, Y = a number that goes up by one with every frame
;          that is shown; the window shows the packets. The class and turn of each entry are PKT_LINES behind it.
; Out:     the entries that are too many are hidden. A16, X16, D = IRAM.
; Changes: A, X, Y, pl_tmp (4 bytes), table_exact, LISTS_PAGE and LINES_WORK with the 128 bytes of LINK behind it. Keeps DB.
lines_table:
	cmp #(ENTRIES - LINE_SPRITES) * 4
	bcs few
many:
	phb
	pea 0
	plb
	plb
	sta a:LINES_WORK + first_entry
	stx a:LINES_WORK + packet
	sty a:LINES_WORK + turn
	lda #LINES_WORK
	tcd
	sep #$10
	.i8
	ldx a:table_exact
	beq @first_filter
	jmp table_lists
@first_filter:
	lda #$2525
	.repeat 6, i
	sta <bins + i * 6
	.endrepeat
	dec
	.repeat 5, i
	sta <bins + i * 6 + 2
	.endrepeat
	lda #$2425
	.repeat 5, i
	sta <bins + i * 6 + 4
	.endrepeat
	; Every entry in use is counted in its bin, 15 cycles for each: into the code for all, at the place of the first one
	lda <first_entry
	cmp #ENTRIES / 2 * 4
	bcs @high
	asl
	adc #.loword(count_low)
	sta <count
	lda <packet
	adc #IN_WINDOW
	bra @go
@high:
	asl				; carry is clear
	adc #.loword(count_high - ENTRIES / 2 * COUNT_SIZE)
	sta <count
	lda <packet
	clc
	adc #IN_WINDOW + ENTRIES / 2 * 4
@go:
	sep #$20
	.a8
	tcd				; the table is the direct page
	jmp (LINES_WORK + count)

; few: 18 to 32 sprites are too many for a line only when they have more than 34 pieces together. So their pieces are counted, wherever they lie: the high table's
; bytes say how many are 8x8. In: as lines_table. It goes back at once, or on to `many` with everything as it was
few:
.a16
.i16
	sta <pl_tmp
	stx <pl_tmp + 2
	phy
	lsr
	lsr
	tay				; the first entry's number, 96 to 110
	txa
	adc #IN_WINDOW + PKT_OAM_HIGH	; carry is clear
	tcd
	tya
	sep #$30
	.a8
	.i8
	lsr
	and #$FE
	tax				; 2 * its byte in the high table
	jmp (few_from - 24 * 2,x)
few_from:
	.repeat 4, i
	.addr .ident(.sprintf("few%d", i + 24))
	.endrepeat
	.repeat 4, i
.ident(.sprintf("few%d", i + 24)):
	lda <i + 24
	tyx
	ora f:unused - 96,x		; what is not in use counts as 16x16
	tax
	lda f:small_in,x
	clc
	bra .ident(.sprintf("few_rest%d", i + 25))
	.endrepeat
	.repeat 7, i
.ident(.sprintf("few_rest%d", i + 25)):
	ldx <i + 25
	adc f:small_in,x
	.endrepeat
	tyx
	adc f:twice - 96,x
	cmp #2 * ENTRIES - LINE_PIECES
	rep #$30
	.a16
	.i16
	lda #IRAM
	tcd
	ply
	bcs @never_too_many
	ldx <pl_tmp + 2
	lda <pl_tmp
	jmp many
@never_too_many:
	rtl

COUNT_SIZE	= 8
; COUNT_ENTRY: one more sprite in the bin in which this entry starts. D = the table's half in the window. In always COUNT_SIZE bytes, because lines_table jumps
; into the middle of the row
.macro COUNT_ENTRY entry
	ldy <((entry) & (ENTRIES / 2 - 1)) * 4 + 1
	ldx a:bin_of,y
	inc a:LINES_WORK + bins,x
.endmacro
	.a8
	.i8
count_low:
	.repeat ENTRIES / 2, i
	COUNT_ENTRY i
	.endrepeat
	rep #$20
	.a16
	tdc
	clc
	adc #ENTRIES / 2 * 4
	tcd
	sep #$20
	.a8
count_high:
	.repeat ENTRIES / 2, i
	COUNT_ENTRY i
	.endrepeat
	.assert * - count_high = ENTRIES / 2 * COUNT_SIZE, error
	rep #$21			; clears carry
	.a16
	lda #LINES_WORK
	tcd
	; 18 sprites or more in three bins in a row? Two bands at once
	.repeat BANDS / 2, i
	lda <bins + i * 2
	adc <bins + i * 2 + 1
	adc <bins + i * 2 + 2
	bit #$8080
	.if i < 5
	beq :+
	ldx #i * 2
	jmp too_many
:
	.else
	bne .ident(.sprintf("too_many%d", i))
	.endif
	.endrepeat

; leave: back to the caller of lines_table, with the state that he had. From any part: its D and the sizes do not matter, DB is the one that `many` has pushed
leave:
	rep #$30
	.a16
	.i16
	lda #IRAM
	tcd
	plb
	rtl
	.i8
	.repeat BANDS / 2 - 5, i
.ident(.sprintf("too_many%d", i + 5)):
	ldx #(i + 5) * 2
	bra too_many
	.endrepeat

; too_many: the bands X and X + 1 have 18 sprites or more in three bins. When 8x8 sprites are among them that may still be no more than 34 pieces: they are
; counted (13 cycles for eight entries, 2 to 5 for each of them when not all are 16x16, 14 more for an 8x8 one), and the bands from here down are looked at once more.
; A frame that is not crowded ends here, and the next one begins with the first filter again. With more than COUNTED sprites that hardly ever pays, and
; those are the dearest frames of all: they go straight to the lists.
COUNTED		= 100
too_many:
	.a16
	lda <first_entry
	cmp #(ENTRIES - COUNTED) * 4
	bcs @worth_a_look
	jmp crowded_table
@worth_a_look:
	stx <before
	.repeat STARTS / 2, i
	stz <small + i * 2
	.endrepeat
	and #7 * 4
	lsr
	tay				; 2 * how many of the first eight are not in use
	lda <first_entry
	.repeat 4
	lsr
	.endrepeat
	and #$00FE
	tax
	lda <packet
	cmp #PACKET_B
	bcs @packet_b
	lda a:PACKET_A + IN_WINDOW + PKT_OAM_HIGH,x
	ora a:unused_eight,y
	jmp (small_a,x)
@packet_b:
	lda a:PACKET_B + IN_WINDOW + PKT_OAM_HIGH,x
	ora a:unused_eight,y
	jmp (small_b,x)
; SMALL_EIGHT: count the 8x8 sprites of eight entries, then on to the eight behind them. It is entered at the label, with A = the two bytes of the high table: so the
; first eight can come with those that are not in use taken out
.macro SMALL_EIGHT name, packet, eight
	.local done
	lda a:packet + IN_WINDOW + PKT_OAM_HIGH + (eight) * 2
.ident(.sprintf("%s%d", name, eight)):
	and #$AAAA
	eor #$AAAA
	beq done
	.repeat 8, j
	asl
	bcc :+
	ldy a:packet + IN_WINDOW + ((eight) * 8 + 7 - j) * 4 + 1
	ldx a:bin_of,y
	inc <small,x			; 16 bits, but the upper byte never changes
:
	.if j < 7
	asl
	.endif
	.endrepeat
done:
.endmacro
	.repeat ENTRIES / 8, i
	SMALL_EIGHT "small_a", PACKET_A, i
	.endrepeat
	jmp small_counted
	.repeat ENTRIES / 8, i
	SMALL_EIGHT "small_b", PACKET_B, i
	.endrepeat
small_counted:
	clc
	ldx <before
	jmp (look_from,x)
; LOOK_AT: the first filter's question for the bands n and n + 1. LOOK: they have many sprites, so now with the 8x8 ones counted apart; it goes to the lists, or back
; to go_on. LOOKS: so many pairs of them, close enough for the branches.
; Two bands at once. A 16x16 sprite reaches a band from three bins with 2 pieces, an 8x8 sprite from two with 1. 32 sprites of 8x8 are left to the lists too.
.macro LOOK n
	.local crowd
.ident(.sprintf("look%d", n)):
	sbc #110 << 8 | 109		; the sprites of three bins, without what the bins began with: carry was clear
	sbc <small + n
	bit #$C0C0
	bne crowd
	asl
	sta <count
	lda <small + n + 1
	adc <small + n + 2
	bit #$E0E0
	bne crowd
	eor #$7F7F
	adc <count
	sec
	sbc #LINE_PIECES * $0101
	bit #$8080
	bne crowd
	clc
	bra .ident(.sprintf("go_on%d", n))
crowd:
	jmp crowded_table
.endmacro
.macro LOOK_AT n
.ident(.sprintf("look_at%d", n)):
	lda <bins + n
	adc <bins + n + 1
	adc <bins + n + 2
	bit #$8080
	bne .ident(.sprintf("look%d", n))
.ident(.sprintf("go_on%d", n)):
.endmacro
.macro LOOKS first, pairs, then
	.repeat pairs, i
	LOOK (first) + i * 2
	.endrepeat
	.repeat pairs, i
	LOOK_AT (first) + i * 2
	.endrepeat
	jmp then
.endmacro
	.assert BANDS = 28, error
	LOOKS 0, 2, look_at4
	LOOKS 4, 2, look_at8
	LOOKS 8, 2, look_at12
	LOOKS 12, 2, look_at16
	LOOKS 16, 2, look_at20
	LOOKS 20, 2, look_at24
	LOOKS 24, 2, leave
look_from:
	.repeat BANDS / 2, i
	.addr .ident(.sprintf("look_at%d", i * 2))
	.endrepeat
small_a:
	.repeat ENTRIES / 8, i
	.addr .ident(.sprintf("small_a%d", i))
	.endrepeat
small_b:
	.repeat ENTRIES / 8, i
	.addr .ident(.sprintf("small_b%d", i))
	.endrepeat
crowded_table:	; the next frames begin with the lists
	ldx #EXACT_FRAMES
	stx a:table_exact
	; falls into table_lists

; ---------------------------------------------------------------- 2. lists
; Every line gets its list, and the 8x8 and 16x16 sprites are counted in bins of their own: 34 cycles for each sprite when four in a row have one size,
; else 38, and 640 for all lists and bins to be emptied. From the last entry up to the first one in use, so that each list has the table's order.
.a16
.i8
; In: A16, X8, D = LINES_WORK, DB = 0; first_entry, packet and turn. It goes on to the walk, or to `leave` when no band is crowded
table_lists:
	lda #SMALL_ODD << 8 | SMALL_EVEN
	.repeat STARTS / 2, i
	stz <twos + i * 2
	sta <small + i * 2
	.endrepeat
	lda <first_entry
	.repeat 5
	lsr
	.endrepeat
	tax
	stx <first_eight
	ldx #0
	stx <wide
	ldx #$AA
	stx <all_big
	; HEAD is emptied: 512 cycles. The SA-1's DMA would do it in 314, but the FXPak Pro writes only every second byte of one that goes from the ROM to
	; on-chip RAM: the heads of the last frame stay, a list becomes a ring, and the game stands still
	.assert <HEAD = 0, error, "HEAD is a page"
	lda #HEAD
	tcd
	.repeat 128, i
	stz <i * 2
	.endrepeat
	sep #$20
	.a8
	ldx a:LINES_WORK + packet + 1
	cpx #>PACKET_B
	bcs @lists_b
	jmp a_eight15
@lists_b:
	jmp b_eight15

; LIST_ONE: one sprite is put in front of the list of the line on which it starts, and counted in its bin. D = HEAD, A8, X8. Changes X, Y. Entry 0 counts as
; 16x16 in the lists, whatever its size
.macro LIST_ONE packet, entry, bins_of
	ldy a:packet + IN_WINDOW + (entry) * 4 + 1
	ldx <0,y
	stx a:LINK + (entry)
	.if bins_of = twos || (entry) = 0
	ldx #BIG | (entry)
	.else
	ldx #(entry)
	.endif
	stx <0,y
	ldx a:bin_of,y
	inc a:LINES_WORK + bins_of,x
.endmacro
; LIST_MIXED: four of them that are not all 16x16, from `last` down, then on to `then`, or to what follows when `falls`. The same twice, so that nothing has to
; be jumped over: it goes from one to the other where the size changes.
.macro LIST_MIXED packet, last, then, falls
	.local big1, big2, big3, small0, small1, small2, small3
	lda a:packet + IN_WINDOW + PKT_OAM_HIGH + (last) / 4
	bpl small0
	LIST_ONE packet, (last) - 0, twos
	bit #$20
	beq small1
big1:
	LIST_ONE packet, (last) - 1, twos
	bit #$08
	beq small2
big2:
	LIST_ONE packet, (last) - 2, twos
	bit #$02
	beq small3
big3:
	LIST_ONE packet, (last) - 3, twos
	jmp then
small0:
	LIST_ONE packet, (last) - 0, small
	bit #$20
	bne big1
small1:
	LIST_ONE packet, (last) - 1, small
	bit #$08
	bne big2
small2:
	LIST_ONE packet, (last) - 2, small
	bit #$02
	bne big3
small3:
	LIST_ONE packet, (last) - 3, small
	.if !(falls)
	jmp then
	.endif
.endmacro
; LIST_EIGHT: eight of them, in the order from 15 down to 0. In most tables nearly all sprites are 16x16. No look at the first 32: `few` sends tables with 18
; sprites and more here, and what is not in use is hidden. But what lies below those is not this table's: behind an open screen the interface's sprites of two
; pictures ago still stand there and must not be counted (sprites_end hides them after this). So it ends there also when the first one in use is among the 32.
.macro LIST_EIGHT name, packet, eight
	.local go
.ident(.sprintf("%s_eight%d", name, eight)):
	.if (eight) < ENTRIES / 8 - LINE_SPRITES / 8
	ldy a:LINES_WORK + first_eight	; were the last eight the first ones in use, or did they begin before them?
	cpy #(eight) + 1
	bcc go
	jmp listed
	.align 2
go:
	.endif
	lda a:packet + IN_WINDOW + PKT_OAM_HIGH + (eight) * 2 + 1
	and a:packet + IN_WINDOW + PKT_OAM_HIGH + (eight) * 2
	and #$AA
	cmp #$AA
	beq @eight_big
	jmp .ident(.sprintf("%s_mixed%d", name, eight))
	.align 2
@eight_big:
	.repeat 8, j
	LIST_ONE packet, (eight) * 8 + 7 - j, twos
	.endrepeat
.endmacro
; LIST_ALL: the whole table of one packet. It ends at `listed`, as soon as the eight with the first entry in use are done
.macro LIST_ALL name, packet
	.repeat ENTRIES / 8, i
	LIST_EIGHT name, packet, ENTRIES / 8 - 1 - i
	.endrepeat
.ident(.sprintf("%s_eight255", name)):
	jmp listed
	.repeat ENTRIES / 8, i
.ident(.sprintf("%s_mixed%d", name, ENTRIES / 8 - 1 - i)):
	sta a:LINES_WORK + all_big
	LIST_MIXED packet, LAST_ENTRY - 8 * i, .ident(.sprintf("%s_half%d", name, ENTRIES / 8 - 1 - i)), 1
.ident(.sprintf("%s_half%d", name, ENTRIES / 8 - 1 - i)):
	LIST_MIXED packet, LAST_ENTRY - 8 * i - 4, .ident(.sprintf("%s_eight%d", name, (ENTRIES / 8 - 2 - i) & 255)), 0
	.endrepeat
.endmacro
	LIST_ALL "a", PACKET_A
	LIST_ALL "b", PACKET_B
	.align 2
listed:	; all lists are there. Now the bands: which bytes and which limit have to be looked at depends on how many sprites there are, and of which sizes
	rep #$21			; clears carry
	.a16
	lda #LINES_WORK
	tcd
	ldy #0				; crowded bands found
	ldx <all_big
	cpx #$AA
	bne @not_all_big
	clc
	jmp bigs0
@not_all_big:
	ldx <first_eight
	cpx #(ENTRIES - LINE_SPRITES) / 8
	bcs to_pieces			; no more than 32 sprites in all
	; Only with 32 sprites of 8x8 or more can the limit of 32 sprites be the first one passed. The sum of the bytes modulo 255, by the carries
	lda <small
	.repeat STARTS / 2 - 1, i
	adc <small + i * 2 + 2
	.endrepeat
	sta <count
	sep #$20
	.a8
	adc <count + 1
	adc #0
	cmp #(STARTS / 2 * (SMALL_EVEN + SMALL_ODD)) .mod 255 + LINE_SPRITES
	.assert (STARTS / 2 * (SMALL_EVEN + SMALL_ODD)) .mod 255 + ENTRIES < 255, error
	rep #$20
	.a16
	bcs to_both
	cpx #(ENTRIES - FEW_PIECES / 2 + 7) / 8
	bcc to_many
to_pieces:
	clc
	jmp pieces0
to_many:
	jmp many0
to_both:
	clc
	jmp both0
FEW_PIECES	= 255 - (127 - LINE_SPRITES)	; when no more are in the table, the sums below stay in their bytes

; CHECK: are the bands n and n + 1 crowded? Both at once, one in each half of A. 16x16 sprites reach a band from three bins, 8x8 sprites from two.
; Carry clear in and out. name: bigs without 8x8 sprites; pieces; many with more sprites than the bytes can count; both when the limit of 32 sprites
; counts too.
.macro CHECK name, n, most, sure
	lda <twos + n
	adc <twos + n + 1
	adc <twos + n + 2
	.if (most) = 0
	adc #(127 - LINE_PIECES / 2) * $0101
	.else
	.if !(sure)
	bit #$E0E0
	bne .ident(.sprintf("%s_full%d", name, n))	; more than the bytes hold
	.endif
	asl
	adc <small + n + 1
	adc <small + n + 2
	.if (most) <> LINE_PIECES
	adc #(LINE_PIECES - (most)) * $0101
	.endif
	.endif
	bit #$8080
	bne .ident(.sprintf("%s_crowd%d", name, n))
.ident(.sprintf("%s_calm%d", name, n)):
.endmacro
; CROWD: note which of the two it is. In a place that the branches above can reach.
.macro CROWD name, n, most, sure
	.if !(sure)
.ident(.sprintf("%s_full%d", name, n)):
	ldx #n
	jmp .ident(.sprintf("%s_full", name))
	.endif
.ident(.sprintf("%s_crowd%d", name, n)):
	tax
	bpl @second_of_two				; bit 7
	.if (most) = 0
	cpx #$C0			; 82 sprites or more: too many pieces for a byte
	bcc @byte_holds
	inc <wide
	.endif
@byte_holds:
	ldx #n
	stx <crowded,y
	iny
@second_of_two:
	asl
	bcc @both_noted
	.if (most) = 0
	bpl :+
	inc <wide
	.endif
:
	ldx #n + 1
	stx <crowded,y
	iny
	clc
@both_noted:
	.if (most) = LINE_SPRITES
	lda <small + n + 1		; 32 sprites of 8x8 on a line of one of them?
	adc <small + n + 2
	adc #(128 - LINE_SPRITES - (127 - LINE_PIECES)) * $0101
	bit #$8080
	beq @few_small
	inc <wide
@few_small:
	.endif
	jmp .ident(.sprintf("%s_calm%d", name, n))
.endmacro
; CHECKS: so many pairs of bands, first what they branch to and then the questions: CHECK and CROWD only reach each other when they stand close together
.macro CHECKS name, first, pairs, most, sure
	.align 2			; behind a jump: jumps and branches to odd addresses cost a cycle more
	.repeat pairs, i
	CROWD name, (first) + 2 * i, most, sure
	.endrepeat
	.align 2
.ident(.sprintf("%s%d", name, first)):
	.repeat pairs, i
	CHECK name, (first) + 2 * i, most, sure
	.endrepeat
.endmacro
; FULL_PAIR: the bands X and X + 1 one after the other: one has 32 sprites of 16x16 or more, so the sums of CHECK would not fit into their bytes
.macro FULL_PAIR name, most
.ident(.sprintf("%s_full", name)):
	sep #$20
	.a8
	.repeat 2, i
	lda <twos + i,x
	clc
	adc <twos + i + 1,x
	adc <twos + i + 2,x
	cmp #WIDE_FROM
	bcc :+
	inc <wide
	bra :++
:
	cmp #LINE_PIECES / 2 + 1
	bcs :+
	asl
	adc <small + i + 1,x
	adc <small + i + 2,x
	.if (most) <> LINE_PIECES
	adc #LINE_PIECES - (most)
	.endif
	bpl :+++
:
	.if (most) = LINE_SPRITES
	lda <small + i + 1,x
	clc
	adc <small + i + 2,x
	cmp #127 - LINE_PIECES + LINE_SPRITES
	bcc :+
	inc <wide
	.endif
:
	txa
	.if i
	inc
	.endif
	sta a:LINES_WORK + crowded,y
	iny
:
	.endrepeat
	rep #$21			; clears carry
	.a16
	jmp (.ident(.sprintf("%s_calm_from", name)),x)
.ident(.sprintf("%s_calm_from", name)):
	.repeat BANDS / 2, i
	.addr .ident(.sprintf("%s_calm%d", name, i * 2))
	.endrepeat
.endmacro
	.assert BANDS = 28, error
	CHECKS "bigs", 0, 3, 0, 1
	jmp bigs6
	CHECKS "bigs", 6, 3, 0, 1
	jmp bigs12
	CHECKS "bigs", 12, 3, 0, 1
	jmp bigs18
	CHECKS "bigs", 18, 3, 0, 1
	jmp bigs24
	CHECKS "bigs", 24, 2, 0, 1
	jmp checked
	CHECKS "pieces", 0, 4, LINE_PIECES, 1
	jmp pieces8
	CHECKS "pieces", 8, 4, LINE_PIECES, 1
	jmp pieces16
	CHECKS "pieces", 16, 4, LINE_PIECES, 1
	jmp pieces24
	CHECKS "pieces", 24, 2, LINE_PIECES, 1
	jmp checked
	CHECKS "many", 0, 3, LINE_PIECES, 0
	jmp many6
	CHECKS "many", 6, 3, LINE_PIECES, 0
	jmp many12
	CHECKS "many", 12, 3, LINE_PIECES, 0
	jmp many18
	CHECKS "many", 18, 3, LINE_PIECES, 0
	jmp many24
	CHECKS "many", 24, 2, LINE_PIECES, 0
	jmp checked
	FULL_PAIR "many", LINE_PIECES
	CHECKS "both", 0, 2, LINE_SPRITES, 0
	jmp both4
	CHECKS "both", 4, 2, LINE_SPRITES, 0
	jmp both8
	CHECKS "both", 8, 2, LINE_SPRITES, 0
	jmp both12
	CHECKS "both", 12, 2, LINE_SPRITES, 0
	jmp both16
	CHECKS "both", 16, 2, LINE_SPRITES, 0
	jmp both20
	CHECKS "both", 20, 2, LINE_SPRITES, 0
	jmp both24
	CHECKS "both", 24, 2, LINE_SPRITES, 0
	jmp checked
	FULL_PAIR "both", LINE_SPRITES
	.align 2
checked:	; Y = how many bands are crowded. With none the next frame may begin with the filter again
	sep #$20
	.a8
	cpy #0
	bne @some_crowded
	dec a:table_exact
	jmp leave
@some_crowded:
	ldx #NONE
	stx <crowded,y
	ldx #EXACT_FRAMES
	stx a:table_exact

; ---------------------------------------------------------------- 3. walk
; Y = how many crowded bands there are, their numbers and NONE in crowded. A8, X8, D = LINES_WORK.
table_walk:
	stz a:HEAD + HIDDEN_Y		; the hidden entries went there
	rep #$20
	.a16
	lda <turn			; the parts of make_room for this packet and this frame
	and #3
	ldx <packet + 1
	cpx #>PACKET_B
	bcc @packet_known
	ora #4
@packet_known:
	ldx <wide
	beq @walk_known
	ora #8
@walk_known:
	asl
	tax
	lda f:scans,x
	sta <scan
	lda f:rooms,x
	sta <room
	sep #$20
	.a8
	ldx #0
	lda <wide
	beq n_region
	jmp w_region

; The walk goes down in blocks of 16 lines, with Y and base = the first line of the block. A = the running count, in two chains of code that go from
; one to the other: s behind a line on which something starts, with the carry clear, and e behind an empty one, with a count that is one less and
; the carry set. So no line has to set the carry. Four walks:
;	n	the usual one
;	t	the same for the lines -16 to -1, which may have too much
;	w, u	both for sprites and pieces
; REGION: crowded bands less than four bands apart. Further on nothing that was counted so far reaches the next one, and the walk begins again.
; X = the place of its first band in crowded.
.macro REGION v, vt, w
	.local more, odd, go, begin_odd, top, top_odd
	.a8
.ident(.sprintf("%s_region", v)):
	ldy <crowded,x
	cpy #NONE
	bne @another_region
	jmp leave
@another_region:
	clc
more:
	inx
	lda <crowded,x
	sbc <crowded - 1,x		; less one: carry is clear
	cmp #3
	bcc more
	stx <band_index
	lda <crowded - 1,x		; the last band: where the walk ends
	asl
	asl
	asl
	ldx #NEVER
	bit #8
	bne odd
	sta <stop_mid
	stx <stop_end
	bra go
odd:
	eor #8
	sta <stop_end
	stx <stop_mid
go:
	rep #$20
	.a16
	.repeat 8 + 8 * (w), i
	stz <ring + i * 2
	.endrepeat
	sep #$20
	.a8
	tya
	asl
	asl
	asl
	sec
	sbc #16				; sprites that start 15 lines above reach into the band
	tay
	dey
	sty <sorted
	stz <near
	bit #8
	bne begin_odd
	tay
	sty <base
	cpy #240			; Y is never more: carry clear, or equal and set
	beq top
	ONE_LESS w
	jmp .ident(.sprintf("%s_e0", v))
top:
	ONE_LESS w
	jmp .ident(.sprintf("%s_e0", vt))
	.a8
begin_odd:
	and #$F0
	tay
	sty <base
	cpy #240
	beq top_odd
	ONE_LESS w
	jmp .ident(.sprintf("%s_e8go", v))
top_odd:
	ONE_LESS w
	jmp .ident(.sprintf("%s_e8go", vt))
.endmacro
; ONE_LESS: the count with which a region begins, one less, and carry set: as the walk e wants it
.macro ONE_LESS w
	sec
	.if w
	rep #$20
	.a16
	lda #WIDE_ZERO - 1
	.else
	lda #COUNT_ZERO - 1
	.endif
.endmacro
; SET_RING: r = so many pieces and half as many sprites. Changes Y
.macro SET_RING w, r, pieces
	ldy #pieces
	sty <r
	.if w
	ldy #(pieces) / 2
	sty <r + 1
	.endif
.endmacro
; IF_FULL: to target when the count in A says that the line has too much
.macro IF_FULL w, target		; the flags are those of A
	.if w
	bit #TOO_MANY
	bne target
	.else
	bmi target
	.endif
.endmacro
.macro ONE_BIG w, less			; carry clear, or set with less = 1. Clear afterwards
	.if w
	adc #$0102 - (less)
	.else
	adc #2 - (less)
	.endif
.endmacro
.macro ONE_SMALL w, r			; the same for an 8x8 sprite; r = where it leaves the count
	.if w
	adc #$0101
	inc <r
	inc <r + 1
	.else
	adc #1
	inc <r
	.endif
.endmacro

; S_LINE, E_LINE: line n of the block in the two chains. The most usual lines are here, those on which nothing or one 16x16 sprite starts: 14 and 33 cycles.
.macro S_LINE v, w, top, n
	.if (n) = 8
.ident(.sprintf("%s_s%dgo", v, n)):
	.else
.ident(.sprintf("%s_s%d", v, n)):
	.endif
	sbc <ring + (n) * (1 + (w))	; those that ended with the line above; never borrows
	ldx a:HEAD + (n),y
	.if (n) .mod 8 = 7
	beq .ident(.sprintf("%s_last_none%d", v, n))
	.else
	beq .ident(.sprintf("%s_none%d", v, n))
	.endif
.ident(.sprintf("%s_some%d", v, n)):
	bpl .ident(.sprintf("%s_to_list%d", v, n))
	ldy <NEXT_BIG,x
	bne .ident(.sprintf("%s_to_several%d", v, n))
	ONE_BIG w, 0			; the carry adds the one that is missing
	.if !(top)
	IF_FULL w, .ident(.sprintf("%s_to_full%d", v, n))
	.endif
	SET_RING w, ring + (n) * (1 + (w)), 2
	ldy <base
.endmacro
.macro E_LINE v, w, n
	.if (n) = 8
.ident(.sprintf("%s_e%dgo", v, n)):
	.else
.ident(.sprintf("%s_e%d", v, n)):
	.endif
	sbc <ring + (n) * (1 + (w))
	ldx a:HEAD + (n),y
	.if (n) .mod 8 = 7
	bne .ident(.sprintf("%s_last_some%d", v, n))
	.else
	bne .ident(.sprintf("%s_some%d", v, n))
	.endif
.ident(.sprintf("%s_none%d", v, n)):
	stz <ring + (n) * (1 + (w))
.endmacro
; What the branches of a line reach
.macro TO_LISTS v, top, n
.ident(.sprintf("%s_to_list%d", v, n)):
	jmp .ident(.sprintf("%s_list%d", v, n))
.ident(.sprintf("%s_to_several%d", v, n)):
	jmp .ident(.sprintf("%s_several%d", v, n))
	.if !(top)
.ident(.sprintf("%s_to_full%d", v, n)):
	jmp .ident(.sprintf("%s_one_full%d", v, n))
	.endif
.endmacro
; Two groups of g lines, in an order in which each chain has to be jumped over once
.macro TWO_GROUPS v, w, top, first, g
	.repeat g, i
	S_LINE v, w, top, (first) + i
	.endrepeat
	jmp .ident(.sprintf("%s_s%d", v, (first) + (g)))
	.repeat (g) - 1, i
	TO_LISTS v, top, (first) + i
	.endrepeat
	.align 2
	.repeat 2 * (g), i
	E_LINE v, w, (first) + i
	.endrepeat
	jmp .ident(.sprintf("%s_e%d", v, (first) + 2 * (g)))
	.repeat (g) + 1, i
	TO_LISTS v, top, (first) + (g) - 1 + i
	.endrepeat
	.if ((first) + 2 * (g)) .mod 8 = 0
.ident(.sprintf("%s_last_some%d", v, (first) + 2 * (g) - 1)):		; what is out of reach
	jmp .ident(.sprintf("%s_some%d", v, (first) + 2 * (g) - 1))
.ident(.sprintf("%s_last_none%d", v, (first) + 2 * (g) - 1)):
	stz <ring + ((first) + 2 * (g) - 1) * (1 + (w))
	jmp .ident(.sprintf("%s_e%d", v, (first) + 2 * (g)))
	.if !(top)
.ident(.sprintf("%s_to_stop%d", v, (first) + 2 * (g))):
	jmp .ident(.sprintf("%s_stop", v))
	.endif
	.endif
	.align 2
	.repeat g, i
	S_LINE v, w, top, (first) + (g) + i
	.endrepeat
.endmacro
; WALK: a whole block of 16 lines for one kind of walk: 8 lines, the question whether it ends there, 8 more, the question again, and on to the next block.
; g: how many lines stand in one piece, so that the branches reach
.macro WALK v, w, top, g
	.if w
	.a16
	.else
	.a8
	.endif
	.repeat 8 / (2 * (g)), k
	TWO_GROUPS v, w, top, k * 2 * (g), g
	.endrepeat
.ident(.sprintf("%s_s8", v)):
	.if !(top)
	cpy <stop_mid			; leaves the carry clear
	beq .ident(.sprintf("%s_to_stop8", v))
	.endif
	.repeat 8 / (2 * (g)), k
	TWO_GROUPS v, w, top, 8 + k * 2 * (g), g
	.endrepeat
	.if top
	jmp .ident(.sprintf("%s_s16", v))
	.ident(.sprintf("%s_e8", v)) = .ident(.sprintf("%s_e8go", v))
	.else
.ident(.sprintf("%s_s16", v)):
	cpy <stop_end
	beq .ident(.sprintf("%s_to_stop16", v))
	tyx
	ldy a:next_block,x
	sty <base
	jmp .ident(.sprintf("%s_s0", v))
	.align 2
.ident(.sprintf("%s_e8", v)):
	cpy <stop_mid
	beq .ident(.sprintf("%s_stop", v))
	sec
	jmp .ident(.sprintf("%s_e8go", v))
	.align 2
.ident(.sprintf("%s_e16", v)):
	cpy <stop_end
	beq .ident(.sprintf("%s_stop", v))
	tyx
	ldy a:next_block,x
	sty <base
	sec
	jmp .ident(.sprintf("%s_e0", v))
	.align 2
.ident(.sprintf("%s_stop", v)):
	.if w
	sep #$20
	.a8
	.endif
	ldx <band_index
	jmp .ident(.sprintf("%s_region", v))
	.endif
	.repeat 16, i
	LISTS v, w, top, i, ring + i * (1 + (w)), ring + ((i + 8) & 15) * (1 + (w))
	.endrepeat
.endmacro
; LISTS: line n when an 8x8 sprite or several sprites start on it. r and r8 = where the 16x16 and the 8x8 sprites leave the count.
.macro LISTS v, w, top, n, r, r8
	.local lists, small_more, big_more, mixed_end, two_full, big_small, three, bigs, settle, settle_end, small_full, full, next
	next = .ident(.sprintf("%s_s%d", v, (n) + 1))
	.if w
	.a16
	.else
	.a8
	.endif
	.align 2
.ident(.sprintf("%s_list%d", v, n)):		; X = 8x8 sprite, the count one less and carry set
	ldy a:LINK,x
	bne lists
	.if w
	adc #$0101
	.else
	adc #1
	.endif
	stz <r
	.if !(top)
	IF_FULL w, small_full
	.endif
	inc <r8
	.if w
	inc <r8 + 1
	.endif
	ldy <base
	jmp next
	.if !(top)
small_full:
	inc <r8
	.if w
	inc <r8 + 1
	.endif
	bra full
	.endif
lists:
	ONE_SMALL w, r8
	stz <r
	tyx
	bmi big_more
small_more:	; X = 8x8 sprite, carry clear
	ONE_SMALL w, r8
	ldy a:LINK,x
	tyx
	beq mixed_end
	bpl small_more
big_more:	; X = 16x16 sprite, carry clear
	ONE_BIG w, 0
	inc <r
	inc <r
	.if w
	inc <r + 1
	.endif
	ldy <NEXT_BIG,x
	tyx
	bmi big_more
	bne small_more
mixed_end:
	.if !(top)
	.if !(w)
	tay				; its flags
	.endif
	IF_FULL w, full
	.endif
	ldy <base
	jmp next
	.align 2
.ident(.sprintf("%s_several%d", v, n)):	; X = the first one, 16x16, Y = the second, the count one less and carry set
	ONE_BIG w, 0
	cpy #BIG
	bcc big_small
	ldx a:LINK - BIG,y
	bne three
	ONE_BIG w, 1			; carry is set
	.if !(top)
	IF_FULL w, two_full
	.endif
	SET_RING w, r, 4
	ldy <base
	jmp next
	.if !(top)
two_full:
	SET_RING w, r, 4
	bra full
	.align 2
.ident(.sprintf("%s_one_full%d", v, n)):
	SET_RING w, r, 2
full:		; the line has too much
	ldx #n
	.if w
	jsr w_make_room
	.else
	jsr n_make_room
	.endif
	jmp next
	.endif
	.align 2
big_small:
	ldx #2
	stx <r
	.if w
	dex
	stx <r + 1
	.endif
	tyx
	bra small_more
	.align 2
three:		; 16x16 sprites alone, as far as they go: r gets the difference of the count. X = the third
	sta <before
	ONE_BIG w, 1
	txy				; its flags
	bpl settle
bigs:
	ONE_BIG w, 0
	ldy <NEXT_BIG,x
	tyx
	bmi bigs
	beq settle_end
settle:
	SETTLE w, r
	jmp small_more
	.align 2
settle_end:
	SETTLE w, r
	.if !(top)
	IF_FULL w, full
	.endif
	ldy <base
	jmp next
.endmacro
; SETTLE: r = what the 16x16 sprites of this line have added to the count, so what they take from it 16 lines further down
.macro SETTLE w, r			; carry clear. before was taken behind the first one
	sta <count
	sbc <before
	ONE_BIG w, 0
	sta <r
	lda <count
.endmacro

	REGION "n", "t", 0
	WALK "n", 0, 0, 4
	.align 2
n_make_room:	; from the usual walk, with a call: `scan` comes back with rts
	sta <count
	jmp (LINES_WORK + room)
	WALK "t", 0, 1, 4
t_s16:		; line -1 is done. Only now a count above the limit matters
	bra t_edge
t_e16:
	adc #0				; the one that is missing
t_edge:
	cmp #$80
	bcc @had_room
	sta <count
	ldx #15
	jsr edge_make_room
@had_room:
	ldy #0				; carry is clear
	sty <base
	jmp n_s0
edge_make_room:	; from the walks above the screen: X = 15, line -1
	lda <packet + 1
	cmp #>PACKET_B
	bcs @edge_b
	jmp a_room_edge
@edge_b:
	jmp b_room_edge

	REGION "w", "u", 1
	WALK "w", 1, 0, 2
	.align 2
; w_make_room: the same as n_make_room, from the walk that counts pieces and sprites at once: that one has A at 16 bits, `room` wants 8, and `scan` ends with 16 again
w_make_room:
	sta <count
	sep #$20
	jmp (LINES_WORK + room)
	WALK "u", 1, 1, 2
	.a16
u_s16:
	bra u_edge
u_e16:
	adc #0
u_edge:
	bit #TOO_MANY
	beq @had_room
	sta <count
	ldx #15
	sep #$20
	jsr edge_make_room
@had_room:
	ldy #0
	sty <base
	jmp w_s0

; ---------------------------------------------------------------- 4. make_room
; A line has too much. In: X = its number in the block, base, count. Out: A = the new count, Y = base, carry clear.
; First the sprites that started since the last call go on the stacks, at most those of the last 16 lines: 47 cycles for each. The group is what the
; drawing left for the entry, with QUARTER from the entry's number; which half and quarter are the better ones in this frame, the scan knows.
; PUSH: sprite X on the stack of its group. Then its next one of the same line, at `big`, `small` or `end`.
.macro PUSH packet, is_big, big, small_one, end
	.local low
	cpx #HALF_TABLE + (is_big) * BIG	; entry 63 or before?
	bcc low
	PUSH_HALF packet + IN_WINDOW + PKT_LINES + $0100, (is_big) * BIG
	beq end
	.if is_big
	bmi big
	jmp small_one
	.else
	bpl small_one
	jmp big
	.endif
	.align 2
low:
	PUSH_HALF packet + IN_WINDOW + PKT_LINES, (is_big) * BIG
	.if is_big
	bmi big
	beq end
	.else
	beq end
	bmi big
	.endif
	jmp small_one
.endmacro
; PUSH_HALF: the same for an entry of one half of the table. Out: X = the next one of the line, with its flags: 0 = none, negative = 16x16. Changes A, Y
.macro PUSH_HALF info, id
	ldy a:entry_of,x
	tya
	and #QUARTER			; bit 1 of the entry's number
	eor a:info,y
	tay				; the group
	lda a:LINES_WORK + tops,y
	stx <tops,y
	.if id
	ldy <NEXT_BIG,x
	sta <NEXT_BIG,x
	.else
	ldy a:LINK,x
	sta a:LINK,x
	.endif
	tyx
.endmacro
; PUT: all sprites that started since the last call go on the stacks; then `scan`. In: X = the number of the line in the block, A8, X8.
; edge: 0 or 1. In the usual one the walk stands on a line on which something starts, so nothing has to ask for the last line. The line above the screen may be empty.
.macro PUT packet, edge
	.local far, older, to_newer, fresh, old_next, old_big, old_small, old_end, old_done, newer, new_big, new_small, new_end, done
	.a8
	.i8
	txa
	ora <base
	sta <line
	sec
	sbc <sorted
	ldy <sorted
	cmp <near
	bcc newer
	jmp far
	.align 2
new_small:
	PUSH packet, 0, new_big, new_small, new_end
new_end:
	ldy <start
	cpy <line
	beq done
newer:
	.if edge
	cpy <line
	beq done
	.endif
	iny
	ldx a:HEAD,y
	beq newer
	sty <start
	bpl new_small
new_big:
	PUSH packet, 1, new_big, new_small, new_end
	.align 2
done:
	sty <sorted
	jmp (LINES_WORK + scan)
	.align 2
far:
	cmp #17
	bcs fresh
	ldx <near
	bne older
	pha				; so soon in a region only when entry 0 is an 8x8 sprite that counts as 16x16, or for the line above the screen
	clc
fresh:		; all on the stacks have ended
	rep #$20
	.a16
	.repeat 8, i			; the player's, which never gives way, lies beside WHO_BEHIND
	stz <tops + i * 2
	stz <tops + HALF + i * 2
	.endrepeat
	sep #$20
	.a8
	lda #NEAR
	sta <near
	bcs :+
	pla				; what started before the region is not in the count
	cmp #NEAR
	bcs older
to_newer:
	jmp newer
:
	lda <line
	sbc #16				; carry is set
	tay
older:		; first those that started 8 lines ago or earlier: the 8x8 ones among them have ended
	lda <line
	sec
	sbc #8
	sta <until
	bra old_next
	.align 2
old_small:
	ldy a:LINK,x
	tyx
	bmi old_big
	bne old_small
old_end:
	ldy <start
old_next:
	cpy <until
	beq old_done
	iny
	ldx a:HEAD,y
	beq old_next
	sty <start
	bpl old_small
old_big:
	PUSH packet, 1, old_big, old_small, old_end
old_done:
	jmp newer
.endmacro
	.align 2
a_room:
	PUT PACKET_A, 0
	.align 2
b_room:
	PUT PACKET_B, 0
a_room_edge:
	PUT PACKET_A, 1
b_room_edge:
	PUT PACKET_B, 1

; TAKE: X = the last sprite of a group, Y = the group's place in tops: takes sprites from its stack until the line has room (N clear) or the stack is
; empty (N set). Each is hidden unless it has ended above this line, 75 cycles.
.macro TAKE packet, w
	.local big, big_low, small_one, small_low, small_ended, empty, room, low_room, low_ended
	sty <group
	txy				; its flags
	bmi big
	jmp small_one
big_low:
	TAKE_ONE packet + IN_WINDOW + 1, 1, w, empty, room		; when a 16x16 sprite has ended, all below it have
	beq empty
	bmi big
	jmp small_one
	.align 2
big:
	cpx #BIG + HALF_TABLE		; entry 63 or before?
	bcc big_low
	TAKE_ONE packet + IN_WINDOW + $0101, 1, w, empty, room
	bmi big
	bne small_one
empty:
	ldx <group
	stz <0,x
	lda #$80
	rts
	.align 2
room:
	ldx <group
	sty <0,x
	lda #0
	rts
	.align 2
small_ended:
	ldy a:LINK,x
	tyx
	beq empty
	bpl small_one
	jmp big
	.align 2
small_one:
	cpx #HALF_TABLE
	bcc small_low
	TAKE_ONE packet + IN_WINDOW + $0101, 0, w, small_ended, room
	beq empty
	bpl small_one
	jmp big
	.if w
low_room:				; what is out of reach
	jmp room
low_ended:
	jmp small_ended
small_low:
	TAKE_ONE packet + IN_WINDOW + 1, 0, w, low_ended, low_room
	.else
	.align 2
small_low:
	TAKE_ONE packet + IN_WINDOW + 1, 0, w, small_ended, room
	.endif
	bne @some_left
	jmp empty
@some_left:
	bmi @big_left
	jmp small_one
@big_left:
	jmp big
.endmacro
; TAKE_ONE: sprite X is hidden, and what it had is taken from the count and from the place in ring where it would have left it. To `ended` when it does not reach this
; line any more, to `room` with Y = the next one of the stack when the line has room now; else on, with X = the next one and its flags. Changes A, Y
.macro TAKE_ONE places, is_big, w, ended, room
	ldy a:entry_of,x
	lda a:places,y
	clc
	sbc <line			; its first line less this one, less one: -16 to -1 while it is there
	cmp #<-(8 + 8 * (is_big))
	bcc ended
	adc <line			; carry is set: the first line again
	.if !(is_big)
	eor #8
	.endif
	and #15				; the line on which it would leave the count
	.if w
	asl
	.endif
	sta <leaves
	lda #HIDDEN_Y
	sta a:places,y
	.if is_big
	ldy <NEXT_BIG,x
	.else
	ldy a:LINK,x
	.endif
	ldx <leaves
	sec
	.if w
	rep #$20
	.a16
	lda <ring,x
	sbc #$0101 + (is_big)
	sta <ring,x
	lda <count
	sbc #$0101 + (is_big)
	sta <count
	sep #$20
	.a8
	ora <count + 1
	.else
	lda <ring,x
	sbc #1 + (is_big)
	sta <ring,x
	lda <count
	sbc #1 + (is_big)
	sta <count
	.endif
	bpl room
	tyx
.endmacro
	.align 2
a_take:
	TAKE PACKET_A, 0
	.align 2
b_take:
	TAKE PACKET_B, 0
	.align 2
a_wide_take:
	TAKE PACKET_A, 1
	.align 2
b_wide_take:
	TAKE PACKET_B, 1

; SCAN: the groups in the order in which they give way; the player's never do. First all effects and then what is behind a body on a layer (WHO_BEHIND): so no
; hole comes into something that matters while a spark is beside it. Then the worse half of scenery, items and actors before the better one, and shots and
; danger last. (GIVE_WAY_ORDER of lines.inc, by which src/platform/sprites.s shares out a full table, takes turns with the effects, too.)
; turned: what has to be changed in a group's number, so that in this frame the other half or quarter comes first
.macro IN_FOURS each, take, turned, room
	.repeat 2, half
	SCAN_TWO take, turned, room, half * HALF + WHO_EFFECT, half * HALF + WHO_EFFECT + QUARTER
	.endrepeat
	.repeat 2, half
	SCAN_TWO take, turned, room, half * HALF + WHO_BEHIND, half * HALF + WHO_BEHIND + QUARTER
	.endrepeat
	.repeat 2, half
	SCAN_TWO take, turned, room, half * HALF + WHO_SCENE, half * HALF + WHO_SCENE + QUARTER
	each take, turned, room, half * HALF + WHO_ITEM, half * HALF + WHO_ITEM + QUARTER, half * HALF + WHO_ACTOR, half * HALF + WHO_ACTOR + QUARTER
	.endrepeat
	.repeat 2, half
	each take, turned, room, half * HALF + WHO_SHOT, half * HALF + WHO_DANGER, half * HALF + WHO_SHOT + QUARTER, half * HALF + WHO_DANGER + QUARTER
	.endrepeat
.endmacro
; SCAN_TWO: one class of one half. It looks at two bytes at once, so a neighbour that is there costs two looks
.macro SCAN_TWO take, turned, room, g1, g2
	.local empty
	.a16
	lda <tops + (((g1) ^ (turned)) & ~(QUARTER | 1))
	ora <tops + (((g1) ^ (turned)) & ~1 | QUARTER)
	beq empty
	sep #$20
	.a8
	SCAN_ONE take, room, (g1) ^ (turned)
	SCAN_ONE take, room, (g2) ^ (turned)
	rep #$20
	.a16
empty:
.endmacro
; SCAN_FOUR: two classes of one half that are neighbours in the table
.macro SCAN_FOUR take, turned, room, g1, g2, g3, g4
	.local empty
	.a16
	lda <tops + (((g1) ^ (turned)) & ~QUARTER)	; two of them are neighbours of the other two
	ora <tops + (((g1) ^ (turned)) | QUARTER)
	beq empty
	sep #$20
	.a8
	SCAN_ONE take, room, (g1) ^ (turned)
	SCAN_ONE take, room, (g2) ^ (turned)
	SCAN_ONE take, room, (g3) ^ (turned)
	SCAN_ONE take, room, (g4) ^ (turned)
	rep #$20
	.a16
empty:
.endmacro
; SCAN_ONE: one group: nothing to do when its stack is empty; to `room` when the line has room after it
.macro SCAN_ONE take, room, g
	.local next
	ldx <tops + (g)
	beq next
	ldy #tops + (g)
	jsr take
	bmi next
	jmp room
next:
.endmacro
; SCAN: the routine that make_room ends with, and that goes back to the walk. Out: as make_room
.macro SCAN take, turned, w
	.local room
	rep #$20
	IN_FOURS SCAN_FOUR, take, turned, room
	; Nothing here may give way
	.if !(w)
	sep #$20
	.a8
	.endif
room:
	.if w
	rep #$20
	.a16
	.endif
	lda <count
	ldy <base
	clc
	rts
.endmacro
	.repeat 4, i
	.align 2
.ident(.sprintf("a_scan%d", i)):
	SCAN a_take, (i & 1) * HALF + (i >> 1) * QUARTER, 0
	.align 2
.ident(.sprintf("b_scan%d", i)):
	SCAN b_take, (i & 1) * HALF + (i >> 1) * QUARTER, 0
.ident(.sprintf("a_wide_scan%d", i)):
	SCAN a_wide_take, (i & 1) * HALF + (i >> 1) * QUARTER, 1
.ident(.sprintf("b_wide_scan%d", i)):
	SCAN b_wide_take, (i & 1) * HALF + (i >> 1) * QUARTER, 1
	.endrepeat
; By packet, walk and the frame's number modulo 4 (table_walk). The usual walk and the wide one push alike, so `rooms` has the same ones twice
scans:
	.addr a_scan0, a_scan1, a_scan2, a_scan3
	.addr b_scan0, b_scan1, b_scan2, b_scan3
	.addr a_wide_scan0, a_wide_scan1, a_wide_scan2, a_wide_scan3
	.addr b_wide_scan0, b_wide_scan1, b_wide_scan2, b_wide_scan3
rooms:
	.repeat 2
	.addr a_room, a_room, a_room, a_room, b_room, b_room, b_room, b_room
	.endrepeat

.segment "LINEDATA"
.align 256
bin_of:		; bin for the y byte of a sprite table entry
	.repeat 256, i
	.if i = HIDDEN_Y
	.byte NO_BIN
	.else
	.byte ((i + 16) & $FF) / 8
	.endif
	.endrepeat
entry_of:	; 4 * the entry with this id, without bit 8
	.repeat 256, i
	.byte ((i & LAST_ENTRY) * 4) & $FF
	.endrepeat
next_block:	; the first line of the next 16. Only every 16th is read
	.repeat 256, i
	.byte (i + 16) & $FF
	.endrepeat
small_in:	; 8x8 sprites among the four of a byte of the high table
	.repeat 256, i
	.byte 4 - (i >> 1 & 1) - (i >> 3 & 1) - (i >> 5 & 1) - (i >> 7 & 1)
	.endrepeat
unused:		; by the first entry in use: the size bits of those before it in its byte
	.repeat 32, i
	.byte $AA & ((1 << ((i & 3) * 2)) - 1)
	.endrepeat
unused_eight:	; the same for eight entries
	.repeat 8, i
	.word $AAAA & ((1 << (i * 2)) - 1)
	.endrepeat
twice:		; 2 * the first entry in use
	.repeat 32, i
	.byte 2 * (i + 96)
	.endrepeat
