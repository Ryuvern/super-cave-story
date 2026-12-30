; Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
;
; Unpacks the big pictures of the credits (convert/points.py packs them and says how), in the time that is left behind a finished frame.
;
; points_run is called behind the publishing of a packet (src/platform/sa1.s) in the frames whose credits_draw has asked for it (points_due), and goes on until the main CPU takes the packet:
; so it takes no time from any frame. It looks after each point, about 150 cycles, and after each cell, about 1,900. A picture takes 5 to 7 million cycles, 42 to 55 frames.
; It works in the empty stage 0 only, whose walls leave the ends of WALL_MAP and NEAR_MAP free. A door throws everything away: points_start begins anew.
;
; How a picture is packed: as answers of yes and no, each with the chance of a "yes" that its context has learned so far (ANSWER). For each point: is it
; the colour of the point before it? The one above? The one above right? Else its number, bit by bit. After eight lines of points the row of cells is
; made of them, and for each cell: is it a new one, the one before, the one above? Else its number and its flips.
.include "ui.inc"
.include "snes.inc"
.include "credits_gen.inc"
.include "points.inc"
.export points_again, points_ask, points_run : far
.import picture_want : far, picture_have : far, picture_in : far, picture_shown : far, picture_room : far	; credits.s

MCNT	= $2250
MA	= $2251			; the coder's range: 15 bits, because the multiplier has signs
MB	= $2253			; the chance of a "yes", in 1/256
MR	= $2306
RANGE	= 1 << 14			; ... it is kept from here up to twice as much

; What it needs besides the picture itself: a block of the window. Words, all of them
WORK_BLOCK	= 13
WORK		= BWRAM + WORK_BLOCK * $2000
.assert WORK >= NEAR_MAP + STAGE_WALLS && WORK + $2000 <= SHOTS, error, "the end of NEAR_MAP"
.assert PICTURE_CELLS >= WALL_MAP + STAGE_WALLS && PICTURE_MAP + PICTURE_ROWS * (PICTURE_COLS - 1) * 2 <= $418B00, error, "the end of WALL_MAP"
WINDOW		= $6000
STATES		= WINDOW		; the state of each context, as an offset in points_chance ...
BEFORE_LINES	= STATES + POINT_CONTEXTS * 2 ; ... the line of points above the ones that are made: colour * 2, ...
WIDE		= PICTURE_COLS * 8 * 2	; (bytes of a line)
LINES		= BEFORE_LINES + WIDE	; ... the eight lines of a row of cells ...
LINES_END	= LINES + 8 * WIDE
TOLD		= LINES_END		; ... and what the cells above were: number, flips, bit 15 = a new one
KEPT		= TOLD + PICTURE_COLS * 2	; the variables below, from one frame to the next
points_stands	= WORK + KEPT - WINDOW + POINTS_BYTES	; frames for which the picture that is there has been standing on the screen
.assert KEPT + POINTS_BYTES + 2 <= WINDOW + $2000, error, "too much for a block"

; Variables on the scratch page: all parts of the program have it one after the other
POINTS_DP	= $B8
pt_value	= POINTS_DP + 0		; what the bits say, below the range
pt_range	= POINTS_DP + 2
pt_bits		= POINTS_DP + 4		; the next ones, highest first, and a 1 behind the last
pt_from		= POINTS_DP + 6		; where the packed picture goes on, 4 bytes
pt_near		= POINTS_DP + 10	; context: the colour above, the one above right
pt_colour	= POINTS_DP + 12	; the point before: colour * 2
pt_at		= POINTS_DP + 14	; the next point, address in the window
pt_cell		= POINTS_DP + 16	; column of the next cell * 2; the points come first as long as pt_at < LINES_END
pt_row		= POINTS_DP + 18	; row of cells * 2
pt_new		= POINTS_DP + 20	; cells so far
pt_last		= POINTS_DP + 22	; what the cell before was
pt_out		= POINTS_DP + 24	; where the next new cell goes, 4 bytes
pt_plain	= POINTS_DP + 28	; bits of a colour's number, as the first value of pt_node
pt_begun	= POINTS_DP + 30	; words of STATES to TOLD that are still to be emptied
pt_made		= POINTS_DP + 32	; not 0: the next cell is a new one, that is known already, but its points are not in their planes yet
POINTS_BYTES	= 34
points_begun	= WORK + KEPT - WINDOW + pt_begun - POINTS_DP
pt_context	= POINTS_DP + 34	; from here on: of no use afterwards
pt_above	= POINTS_DP + 36
pt_right	= POINTS_DP + 38
pt_node		= POINTS_DP + 38
pt_first	= POINTS_DP + 42	; pt_at when the work began, for the count of time ...
pt_spent	= POINTS_DP + 44	; ... and passes of the waiting loop for all else
.assert pt_spent + 2 <= $100, error, "the scratch page"

; Time in passes of the loop at sa1_wait, 9 cycles each: what the platform's clock of the SA-1 must not take for work of the frame. Measured.
PASSES_POINT	= 18
PASSES_ASK	= 24			; more for each answer but the first of a point
PASSES_CELL	= 8
PASSES_NEW	= 304			; ... more for a new one
PASSES_ROW	= 316
PASSES_EMPTY	= 6

.segment "BWREST2" : far
points_due:	.res 2			; not 0: this frame's rest is for the picture. Whoever draws the credits sets it in each frame
points_number:	.res 2			; the picture that is unpacked or is there, 0 = none
points_ready:	.res 2			; not 0: it is there
.export points_due : far, points_number : far, points_ready : far

.segment "RODATA"
points_chance:	; three tables: the chance of a "yes" of each state, the state behind a "yes", behind a "no"
	POINT_STATES
points_yes	= points_chance + POINT_STATE_BYTES
points_no	= points_yes + POINT_STATE_BYTES
; by colour * 2
above_right:	.repeat 16, i
	.word (i & 7) << 7
	.endrepeat
planes_01:	.repeat 16, i
	.word (i & 1) | (i & 2) << 7
	.endrepeat
planes_23:	.repeat 16, i
	.word (i & 4) >> 2 | (i & 8) << 5
	.endrepeat

.segment UI_CODE
.a16
.i16

; points_again: a new room is there, or the credits begin: all memory is the room's. Behind the empty one the next picture is made ready again: the one that is wanted, or the last one when
; the list has come back from its rooms. In: picture_want, picture_room. Changes A.
points_none:
	rts
points_again:
	lda #0
	sta f:points_due
	sta f:points_number
	sta f:points_ready
	lda picture_room
	bne points_none
	lda picture_want
	cmp #CREDIT_BEFORE_LAST
	bne points_start
	; falls through
; last_one: the last picture of this version of the list is the next one. Changes A.
last_one:
	lda f:credits_list
	lsr
	lda #CREDIT_LAST_0
	bcc points_start
	lda #CREDIT_LAST_1
	; falls through

; points_start: In: A = number of a big picture. It is the next one that is unpacked, from its beginning. Changes A.
points_start:
	sta f:points_number
	lda #0
	sta f:points_ready
	sta f:points_stands
	lda #(TOLD - STATES) / 2 + PICTURE_COLS
	sta f:points_begun
	rts

; points_ask: in each frame of the credits: which picture is unpacked, and that this frame's rest is for it. Changes A, X, pt_context.
points_ask:
	lda picture_room
	bne @done
	lda f:points_number
	cmp picture_have
	bne @coming
	; In video memory, but its map is read from here while it slides in. Two frames later the packet with the last columns has been shown
	lda picture_shown
	cmp #PICTURE_STEPS
	bne @done
	lda f:points_stands
	inc
	sta f:points_stands
	cmp #3
	bcc @done
	lda f:credits_list
	and #1
	asl
	sta <pt_context
	lda f:points_number
	asl
	asl
	asl
	asl
	.assert PICTURE_RECORD = 16, error
	adc <pt_context
	tax
	lda f:credits_pictures + 12,x	; the next one of the story's order
	beq @rooms
	jsr points_start
@due:
	lda #1
	sta f:points_due
@done:
	rts
@rooms:					; behind the one before the last come rooms, which take this memory: points_again begins anew behind them
	lda f:points_number
	cmp #CREDIT_BEFORE_LAST
	bne @done
	jsr last_one
	bra @due
@coming:
	lda picture_in
	beq @due
	lda picture_want
	cmp picture_have
	beq @due
	cmp f:points_number
	beq @due
	jsr points_start		; called, and it is not the one that was expected
	bra @due

; UNLESS_TAKEN away: goes there when the main CPU has taken the packet. A8 or A16, 12 cycles. Changes A
.macro UNLESS_TAKEN away
	sep #$20
	.a8
	lda sh_packet_ready
	rep #$20
	.a16
	beq away
.endmacro
.macro UNLESS_TAKEN_FAR away
	sep #$20
	.a8
	lda sh_packet_ready
	rep #$20
	.a16
	bne :+
	jmp away
:
.endmacro

; ANSWER no: the next answer, of the context (number * 2) in X: "yes" goes on behind it, "no" at the label. Changes A, Y. In: MA = pt_range
.macro ANSWER no
	ldy STATES,x
	lda points_chance,y
	sta MB
	lda <pt_value
	cmp MR + 1			; the part of the range that is "yes"
	bcc :+
	jmp no
:
	lda MR + 1
	cmp #RANGE
	bcs :+
	jsr widen_range
:	sta <pt_range
	sta MA
	lda points_yes,y
	sta STATES,x
.endmacro
; ANSWER_NO: the first thing at that label: the rest of the range, and the chance of a "yes" falls. In: carry set, X, Y as ANSWER has left them. Changes
; A.
.macro ANSWER_NO			; at that label: carry is set
	sbc MR + 1
	sta <pt_value
	lda <pt_range
	sbc MR + 1			; carry is set: the value was not below
	cmp #RANGE
	bcs :+
	jsr widen_range
:	sta <pt_range
	sta MA
	lda points_no,y
	sta STATES,x
.endmacro

; points_run: behind a frame: goes on where the last one stopped, until the main CPU has taken the packet. All it needs to go on lies in KEPT, and is
; put back there at `leave`. Called far. Out: X = passes of the waiting loop that it stands for. Changes A, Y, BMAP and the scratch page from
; POINTS_DP on.
points_run:
	lda #0
	sta f:points_due
	lda f:points_number
	beq @nothing
	lda f:points_ready
	beq @work
@nothing:
	ldx #0
	rtl
@work:
	; the window shows the block with the work, and the variables come back
	sep #$20
	.a8
	lda #WORK_BLOCK
	sta BMAP
	stz MCNT
	rep #$20
	.a16
	ldx #POINTS_BYTES - 2
:	lda KEPT,x
	sta <POINTS_DP,x
	dex
	dex
	bpl :-
	stz <pt_spent
	lda <pt_at
	sta <pt_first
	lda <pt_range
	sta MA
	lda <pt_begun
	beq :+
	jsr empty
	bcs leave
:	lda <pt_at
	cmp #LINES_END
	bcc next_point
	jmp next_cell

leave:
	ldx #POINTS_BYTES - 2
:	lda <POINTS_DP,x
	sta KEPT,x
	dex
	dex
	bpl :-
	jsr count_points
	tax
	rtl
; count_points: the time for the points since pt_first, and what was counted. Out: A, carry clear. Changes pt_node.
count_points:
	lda <pt_at
	sec
	sbc <pt_first			; 2 for each point
	sta <pt_node
	asl
	asl
	asl
	adc <pt_node
	.assert PASSES_POINT = 18, error
	adc <pt_spent
	rts

; ---------------------------------------------------------------- the points of eight lines
; next_point: one point: its context is the colour before it, the one above and the one above right, three bits of each.
; What stood above right of the last point stands above this one: pt_near is moved on by three bits and gets the new one above right.
next_point:
	UNLESS_TAKEN leave
	ldx <pt_at
	ldy a:.loword(2 - WIDE),x	; the point above and one further right
	sty <pt_right
	lda <pt_near
	lsr
	lsr
	lsr
	and #7 << 4
	ora above_right,y
	sta <pt_near
	lda <pt_colour
	and #7 << 1
	ora <pt_near
	tax
	ANSWER @other
	lda <pt_colour			; the colour before, as most are
@store:
	ldx <pt_at
	sta a:0,x
	inx
	inx
	stx <pt_at
	cpx #LINES_END
	bcc next_point
	stz <pt_cell
	jmp next_cell

@other:	; is it the colour above, when that is another one?
	ANSWER_NO
	stx <pt_context
	ldx <pt_at
	lda a:.loword(-WIDE),x
	sta <pt_above
	cmp <pt_colour
	beq @right
	lda <pt_context
	clc
	adc #POINT_NEIGHBOURS * 2
	tax
	jsr ask_point
	bcc @right
	lda <pt_above
	bra @new
@right:	; or the one above right, when that is another than both?
	lda <pt_right
	cmp <pt_colour
	beq @number
	cmp <pt_above
	beq @number
	lda <pt_context
	clc
	adc #POINT_NEIGHBOURS * 4
	tax
	jsr ask_point
	bcc @number
	lda <pt_right
	bra @new
@number:	; none of them: its number, bit by bit, highest first, behind a 1 that says when it is complete
	lda <pt_colour
	asl
	asl
	asl
	asl
	adc #POINT_TREE * 2
	sta <pt_context
	lda <pt_plain
@bit:
	sta <pt_node
	asl
	adc <pt_context
	tax
	jsr ask_point
	lda <pt_node
	rol
	cmp #16
	bcc @bit
	and #15
	asl
@new:
	sta <pt_colour
	jmp @store

; ask_point: the next answer, of the context (number * 2) in X. Out: carry set = yes.
; Changes A, Y, the coder's place (pt_value, pt_range, pt_bits, pt_from), pt_spent.
ask_point:
	lda <pt_spent
	clc
	adc #PASSES_ASK
	sta <pt_spent
	ANSWER @no
	sec
	rts
@no:
	ANSWER_NO
	clc
	rts

; widen_range: the range in A becomes at least RANGE again, and bits follow into the value. Keeps X, Y.
widen_range:
	asl <pt_bits
	bne :+
	jsr next_bits
:	rol <pt_value
	asl
	cmp #RANGE
	bcc widen_range
	rts
next_bits:	; pt_bits is empty. Out: carry = the first of 16 more. Keeps A
	pha
	lda [<pt_from]
	inc <pt_from
	inc <pt_from
	xba
	sec
	rol
	sta <pt_bits
	pla
	rts

; ---------------------------------------------------------------- the cells of these lines
CELL_FLIPS	= 3 << 9		; of what is told: the number has the bits below
CELL_NEW	= $8000
away:	jmp leave
; next_cell: one cell of the row: which picture does it show? A new one is made of its points. Then its entry goes into the map.
next_cell:
	UNLESS_TAKEN away
	ldx <pt_cell
	cpx #PICTURE_COLS * 2
	bcc :+
	jmp row_done
:
	lda <pt_spent
	adc #PASSES_CELL
	sta <pt_spent
	lda <pt_made
	bne @new
	; A new one?
	; the context: were the cell above and the one before new ones?
	lda TOLD,x
	sta <pt_above
	asl
	lda #0
	rol
	asl
	asl <pt_last			; (its bit 15 is asked for here only)
	adc #0
	lsr <pt_last
	asl
	adc #POINT_NEW * 2
	tax
	jsr ask_point
	bcs @new
	ldx #POINT_BEFORE * 2
	jsr ask_point
	lda <pt_last
	bcs @told
	ldx #POINT_ABOVE * 2
	jsr ask_point
	lda <pt_above
	bcs @told
	ldx #(POINT_NUMBER + POINT_NUMBER_BITS - 1) * 2
@bit:
	jsr ask_point
	rol <pt_node
	dex
	dex
	cpx #POINT_NUMBER * 2
	bcs @bit
	lda <pt_node
@told:
	and #CELL_FLIPS | 511
	bra @write
@new:
	lda #1
	sta <pt_made
	jsr new_cell
	bcs :+				; not to its end: all of it again in the next frame
	jmp leave
:	stz <pt_made
	inc <pt_new
	lda <pt_new
	ora #CELL_NEW
@write:
	sta <pt_last
	ldx <pt_cell
	sta TOLD,x
	; Into the map, which has the columns one after the other, without the first
	txy
	beq @no_map
	and #511
	cmp #PICTURE_LOW
	bcc :+
	adc #PICTURE_HIGH - PICTURE_LOW - 1
:	ora #PICTURE_WORD
	sta <pt_node
	lda <pt_last
	and #CELL_FLIPS
	asl
	asl
	asl
	asl
	asl
	tsb <pt_node
	lda f:map_columns - 2,x
	clc
	adc <pt_row
	tax
	lda <pt_node
	sta f:PICTURE_MAP,x
@no_map:
	iny
	iny
	sty <pt_cell
	jmp next_cell
row_done:	; the row's cells are there. Its last line stands above the next ones
	ldx #WIDE - 16
@words:
	UNLESS_TAKEN_FAR leave		; then from the beginning again
	.repeat 8, i
	lda LINES_END - WIDE + i * 2,x
	sta BEFORE_LINES + i * 2,x
	.endrepeat
	txa
	sec
	sbc #16
	tax
	bpl @words
	jsr count_points
	adc #PASSES_ROW
	sta <pt_spent
	lda #LINES
	sta <pt_at
	sta <pt_first
	inc <pt_row
	inc <pt_row
	lda <pt_row
	cmp #PICTURE_ROWS * 2
	bcs :+
	jmp next_point
:	lda #1
	sta f:points_ready
	jmp leave
map_columns:	.repeat PICTURE_COLS - 1, i
	.word i * PICTURE_ROWS * 2
	.endrepeat

; new_cell: the points of the cell pt_cell become a new one: eight lines of planes 0 and 1, then 2 and 3. Out: carry clear = the time was over before its end.
; Changes A, X, Y, pt_node, pt_out, pt_spent.
new_cell:
	lda <pt_cell			; * 8: 16 bytes for each
	asl
	asl
	asl
	adc #LINES
	tax
	stz <pt_node
	lda <pt_spent
	clc
	adc #PASSES_NEW
	sta <pt_spent
@line:
	UNLESS_TAKEN_FAR @late
	.repeat 2, half
	lda #0
	.repeat 8, i
	ldy a:i * 2,x
	.if i
	asl
	.endif
	.if half
	ora planes_23,y
	.else
	ora planes_01,y
	.endif
	.endrepeat
	ldy <pt_node
	.if half
	pha
	tya
	ora #16
	tay
	pla
	.endif
	sta [<pt_out],y
	.endrepeat
	txa
	clc
	adc #WIDE
	tax
	inc <pt_node
	inc <pt_node
	lda <pt_node
	cmp #16
	beq :+
	jmp @line
:
	lda <pt_out
	clc
	adc #32
	sta <pt_out
	sec
	rts
@late:
	clc
	rts

; ---------------------------------------------------------------- the beginning
; empty: all contexts and the line above are 0, then the first bits. Out: carry set = the time is over. Changes A, X, the variables pt_...
empty:
@words:
	UNLESS_TAKEN @late
	lda <pt_spent
	clc
	adc #PASSES_EMPTY
	sta <pt_spent
	dec <pt_begun
	lda <pt_begun
	asl
	tax
	stz STATES,x
	bne @words			; (the Z of tax)
	bra @begin
@late:
	sec
	rts
@begin:
	; Where the picture lies
	lda f:points_number
	asl
	asl
	asl
	asl
	.assert PICTURE_RECORD = 16, error
	tax
	lda f:credits_pictures,x
	sta <pt_from
	lda f:credits_pictures + 2,x
	sta <pt_from + 2		; its bank; the byte behind it is not used
	lda f:credits_pictures + 6,x
	sta <pt_plain
	; The first 15 bits are the value
	lda [<pt_from]
	inc <pt_from
	inc <pt_from
	xba
	lsr
	sta <pt_value
	lda #$8000			; one bit is left, and the 1 behind it
	ror
	sta <pt_bits
	lda #2 * RANGE - 1
	sta <pt_range
	sta MA
	stz <pt_near
	stz <pt_colour
	stz <pt_row
	stz <pt_made
	stz <pt_new
	lda #CELL_NEW
	sta <pt_last
	ldx #PICTURE_COLS * 2 - 2
:	sta TOLD,x
	dex
	dex
	bpl :-
	lda #LINES
	sta <pt_at
	sta <pt_first
	; The first cell is the empty one
	ldx #30
	lda #0
:	sta f:PICTURE_CELLS,x
	dex
	dex
	bpl :-
	lda #.loword(PICTURE_CELLS + 32)
	sta <pt_out
	lda #^PICTURE_CELLS
	sta <pt_out + 2
	clc
	rts
