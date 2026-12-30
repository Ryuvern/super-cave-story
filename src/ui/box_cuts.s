; Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
;
; Beside the box. The fade is made of cells of layer 3, and on the box's lines layer 3 shows the box. The six points on each side of it that show the
; room get the fade's shape from the two windows instead: on each line one goes from the screen's edge to where the fade's cell is open, on the left and
; on the right (HDMA channel 7), and there the room and the sprites are cut out (channel 3, line_layers). Colour 0 stays, the fade's dark blue.
; The rule for all routines (registers, D, DB, "Changes") stands at the head of ui.inc.
.include "ui.inc"
.include "snes.inc"
.include "colour.inc"

LINES		= 64			; BOX_LOW_Y to its end
CUTS_BYTES	= (15 + 2) * 5 + 1 + LINES * 4 + 1	; the colour effects' own table can be in it: 15 rows, two of them in two parts
ZERO_BYTES	= 4 * 5 + 2
DARK_BLUE	= $1000
NO_WINDOW	= $0001			; left edge 1, right edge 0

.assert BOX_LOW_Y = BEHIND_FROM && LINES = BEHIND_LINES, error

.import colour_zero : abs
.import teeth_tiles, teeth_colours, up_left
.import water_here : far
.global rows_own, palettes_lost	; status.s

.segment "UIRAM"
teeth_on:	.res 2			; not 0: the lines of the box's teeth are rows of their own, with the fade between the teeth
.segment UI_CODE
.a16
.i16

; box_cuts: the table for this frame, while a fade moves behind the box in its low place (line_layers, ui.s): up to the box and below it the colour
; effects' own windows, on the box's lines ours. Out: carry set = no room for it. Changes A, X, Y, all of u_...
box_cuts:
	lda #CUTS_BYTES
	jsl farena_take
	bcc :+
	rts
:
	stx <u_ptr
	stx <u_k			; its beginning, for the packet
	ldx <pkt_base
	stz <u_j			; where the effects' table goes on, 0 = there is none
	lda f:BWRAM + PKT_HDMA,x
	bit #CH_WINDOW
	beq :+
	lda f:BWRAM + PKT_FX + FX_WINDOW,x
	sta <u_j
:
	stz <u_g
	stz <u_h
	lda #1
	sta <u_f
	lda #BOX_LOW_Y
	jsr lines_until
	ldx <u_ptr
	lda #$80 | LINES		; values for each line
	sta f:BWRAM,x
	inc <u_ptr
	lda #BOX_LOW_Y / 16
	ldy #(BOX_LOW_Y .mod 16) * 2
	ldx #(16 - BOX_LOW_Y .mod 16) / 4
@row:	; A = row of cells, Y = twice its first line, X = its lines / 4
	pha
	sty <u_d
	stx <u_e
	jsr fade_row
	; the first and the last cell of the row are the ones beside the box: where the lines of their pictures begin
	ldx fade_shape
	lda f:fade_columns,x
	jsr @picture
	sta <u_a
	lda f:fade_columns + 15 * 2,x
	jsr @picture
	clc
	adc #cut_right - cut_left
	sta <u_b
	phb
	phk
	plb
	ldx <u_ptr
	ldy <u_a
	jsr @copy
	ldx <u_ptr
	inx
	inx
	ldy <u_b
	jsr @copy
	plb
	dex
	dex
	stx <u_ptr
	; the box's three lines with gaps: the first ones of the first row, the last ones of the last
	lda 1,s
	cmp #BOX_LOW_Y / 16
	beq @ring_above
	cmp #(BOX_LOW_Y + LINES) / 16
	bne @sides
	txa				; the last three of these lines
	sec
	sbc #RING * 4
	bra @ring
@ring_above:
	txa
	sec
	sbc #(16 - BOX_LOW_Y .mod 16) * 4
@ring:
	jsr ring
@sides:
	pla
	inc
	ldy #0
	ldx #16 / 4
	cmp #(BOX_LOW_Y + LINES) / 16
	bcc @row
	bne @below
	ldx #((BOX_LOW_Y + LINES) .mod 16) / 4
	bra @row
@below:
	; below the box the effects' table goes on; what it has for the box's own lines is passed over
	lda #BOX_LOW_Y + LINES
	stz <u_f
	jsr lines_until
	inc <u_f
	lda #SCREEN_H + 1
	jsr lines_until
	; the end of the table, and the packet hands it to the channel
	ldx <u_ptr
	lda #0
	sta f:BWRAM,x
	ldx <pkt_base
	lda <u_k
	sta f:BWRAM + PKT_FX + FX_WINDOW,x
	lda f:BWRAM + PKT_HDMA,x
	ora #CH_WINDOW
	sta f:BWRAM + PKT_HDMA,x
	; What the windows leave is colour 0: dark blue, but where there is water it is the water's tint. On these lines it is
	; dark blue for the time of the fade: by channel 5, or by the gradient's own table when that is what changes colour 0. Then the look has dark blue
	; there, or black, and any other look with a gradient has one that changes a colour of layer 2
	ldy colour_zero
	beq @gradient
	cpy #DARK_BLUE
	bne @other
	bit #CH_LINES
	beq @blue
	bra @gradient
@other:
	bit #CH_BANDS
	beq @zero
@blue:
	clc
	rts
@gradient:				; it goes on from the look's own colour 0: dark blue, or black where the picture behind it adds the dark blue (room 47)
	lda colour_zero
	and #DARK_BLUE
	ora #$8000
	ora f:BWRAM + PKT_FX + FX_BEHIND - 1,x	; the byte before it is FX_STATE
	sta f:BWRAM + PKT_FX + FX_BEHIND - 1,x
	clc
	rts
@zero:	; a table of its own for channel 5: colour 0 is the water's tint above and below the box, and dark blue on its lines
	lda #ZERO_BYTES
	jsl farena_take
	bcs @blue
	lda #127			; the first two of four values are the number of the colour, 0
	sta f:BWRAM,x
	lda #BOX_LOW_Y - 127
	sta f:BWRAM + 5,x
	lda #LINES
	sta f:BWRAM + 10,x
	lda #1
	sta f:BWRAM + 15,x
	lda #0
	sta f:BWRAM + 1,x
	sta f:BWRAM + 6,x
	sta f:BWRAM + 11,x
	sta f:BWRAM + 16,x
	sta f:BWRAM + 20,x
	lda colour_zero
	sta f:BWRAM + 3,x
	sta f:BWRAM + 8,x
	sta f:BWRAM + 18,x
	lda #DARK_BLUE
	sta f:BWRAM + 13,x
	txa
	ldx <pkt_base
	sta f:BWRAM + PKT_FX + FX_BANDS,x
	lda f:BWRAM + PKT_HDMA,x
	ora #CH_BANDS
	sta f:BWRAM + PKT_HDMA,x
	sep #$20
	.a8
	lda #<CGADD
	sta f:BWRAM + PKT_FX + FX_BEHIND,x
	rep #$20
	.a16
	clc
	rts

@picture:	; the cell's picture -> where its lines begin
	clc
	adc <u_c
	bpl :+
	lda #0
:
	cmp #15
	bcc :+
	lda #15
:
	xba				; * 32
	lsr
	lsr
	lsr
	adc <u_d
	adc #.loword(cut_left)
	rts

@copy:
	lda <u_e
	sta <u_i
@four:
	.repeat 4, n
	lda a:2 * n,y
	sta f:BWRAM + 4 * n,x
	.endrepeat
	txa
	clc
	adc #16
	tax
	tya
	adc #8
	tay
	dec <u_i
	bne @four
	rts

; ring: above and below its frame the box has three lines with gaps over its whole width. There a window covers whole cells, from the edge of the screen
; to the first one that is open: more than two edges a line has not. In: A = place of the first line in the table, u_c as fade_row has left it.
; Changes A, X, Y, u_a, u_i.
RING		= 3
HALF		= 8			; from this picture on a cell counts as covered
ring:
	sta <u_i
	lda teeth_on
	beq :+
	lda #NO_WINDOW			; the fade's cells are there themselves
	sta <u_a
	jmp @right_set
:
	ldx fade_shape
	ldy #0				; its right edge + 1
@left:
	lda f:fade_columns,x
	clc
	adc <u_c
	cmp #$8000			; with its sign
	bcs @left_end
	cmp #HALF
	bcc @left_end
	inx
	inx
	tya
	adc #15				; carry is set
	tay
	cpy #SCREEN_W
	bne @left
@left_end:
	tya
	bne :+
	lda #NO_WINDOW
	bra @left_set
:
	dec
	xba				; from 0 to there
@left_set:
	sta <u_a
	lda fade_shape
	clc
	adc #15 * 2
	tax
	ldy #SCREEN_W			; the other one's left edge
@right:
	lda f:fade_columns,x
	clc
	adc <u_c
	cmp #$8000
	bcs @right_end
	cmp #HALF
	bcc @right_end
	dex
	dex
	tya
	sbc #16				; carry is set
	tay
	bne @right
@right_end:
	tya
	cmp #SCREEN_W
	bcc :+
	lda #NO_WINDOW
	bra @right_set
:
	ora #$FF00
@right_set:
	ldx <u_i
	.repeat RING, n
	sta f:BWRAM + 4 * n + 2,x
	.endrepeat
	lda <u_a
	.repeat RING, n
	sta f:BWRAM + 4 * n,x
	.endrepeat
	rts

; teeth_draw: once per frame without a screen. While a fade runs, the three lines above and below the box's frame, where its teeth are, come from two rows of the
; map in which each cell has the teeth and the fade behind them. With a question or an item's picture their rows are taken, and in the rooms with the Core's water the
; tiles are: there the windows cover whole cells (ring).
; Out:     teeth_on. The two rows are drawn anew when fade_draw has drawn in this frame; the bars' own rows are lost with them (rows_own).
; Changes: A, X, u_a to u_e.
TEETH_ROOM	= 32 * 16 + VRAM_COST + 7 * 2 + JOB_COST + 2 * UI_MAP_ROW + VRAM_COST
teeth_draw:
	; is there a fade, the box with its frame in its low place, and nothing else in these rows and tiles?
	lda fade_state
	cmp #FADE_MOVING
	bne @off
	lda box_on
	beq @off
	lda box_border
	beq @off
	lda box_high
	ora prompt_on
	ora picture_on
	ora f:water_here
	bne @off
	jsr words_there
	bcs @off
	; they are there already, or tiles and colours go into the same packet
	lda teeth_on
	bne @there
	lda <up_left
	cmp #TEETH_ROOM
	bcs @send
@off:
	stz teeth_on
	rts
@send:
	lda #.loword(teeth_tiles)
	sta <up_src
	lda #^teeth_tiles
	sta <up_bank
	lda #32 * 16
	sta <up_size
	lda #VRAM_BG3_CHR + TILE_TEETH * 8
	sta <up_dest
	lda #UP_VRAM
	jsl fupload
	bcs @off
	lda #.loword(teeth_colours)
	sta <up_src
	lda #3 * 4 + 1			; two palettes of the health bar, for the lower teeth and the upper: the display is away, and nobody asks
	sta <up_dest
	lda #7 * 2
	sta <up_size
	lda #UP_CGRAM
	jsl fupload
	bcs @off
	inc teeth_on
	lda #QUESTION_COLOURS
	tsb palettes_lost
	bra @draw
@there:
	lda fade_drawn
	bne @draw
	rts
@draw:
	stz rows_own
	lda #TILE_TEETH | 4 << 10 | FRONT
	sta <u_e
	lda #BOX_LOW_Y / 16
	ldx #UI_MAP + ROW_TEETH * UI_MAP_ROW
	jsr @row
	lda #TILE_TEETH | 3 << 10 | FRONT
	sta <u_e
	lda #(BOX_LOW_Y + BOX_H) / 16
	ldx #UI_MAP + (ROW_TEETH + 1) * UI_MAP_ROW
	jsr @row
	; Beside the first and the last tooth there are none: the fade alone
	lda f:BWRAM + UI_MAP + (BOX_LOW_Y / 8) * UI_MAP_ROW
	sta f:BWRAM + UI_MAP + ROW_TEETH * UI_MAP_ROW
	lda f:BWRAM + UI_MAP + (BOX_LOW_Y / 8) * UI_MAP_ROW + 31 * 2
	sta f:BWRAM + UI_MAP + ROW_TEETH * UI_MAP_ROW + 31 * 2
	lda f:BWRAM + UI_MAP + ((BOX_LOW_Y + BOX_H) / 8) * UI_MAP_ROW
	sta f:BWRAM + UI_MAP + (ROW_TEETH + 1) * UI_MAP_ROW
	lda f:BWRAM + UI_MAP + ((BOX_LOW_Y + BOX_H) / 8) * UI_MAP_ROW + 31 * 2
	sta f:BWRAM + UI_MAP + (ROW_TEETH + 1) * UI_MAP_ROW + 31 * 2
	lda #ROW_TEETH
	jsr map_touch
	inc
	jmp map_touch
@row:	; A = the fade's row, X = where the 32 cells go
	jsr fade_row
	stx <u_a
	txa
	clc
	adc #UI_MAP_ROW
	sta <u_b
	lda fade_shape
	sta <u_d
@cell:
	ldx <u_d
	lda f:fade_columns,x
	inx
	inx
	stx <u_d
	clc
	adc <u_c
	bpl :+
	lda #0
:	cmp #16
	bcc :+
	lda #15
:	asl				; clears carry
	adc <u_e
	ldx <u_a
	sta f:BWRAM,x
	inc
	sta f:BWRAM + 2,x
	inx
	inx
	inx
	inx
	stx <u_a
	cpx <u_b
	bne @cell
	rts
.assert .bankbyte(teeth_tiles) = .bankbyte(teeth_colours), lderror, "teeth_draw"

; lines_until: the effects' own windows go on up to line A; u_f = 0: over these lines ours stand, and their entries are only passed over.
; From one call to the next it keeps u_g = the line that is reached, u_h = lines that are left of the effects' entry, u_a and u_b = its two windows,
; u_j = where their table goes on (0 = it has no more), u_ptr = where ours goes on. Changes A, X, these and u_c, u_e.
lines_until:
	sta <u_e
@next:
	lda <u_e
	sec
	sbc <u_g
	beq @done
	ldx <u_h
	bne @have
	pha
	ldx <u_j
	beq @none
	lda f:BWRAM,x
	and #$00FF
	beq @none
	sta <u_h
	lda f:BWRAM + 1,x
	sta <u_a
	lda f:BWRAM + 3,x
	sta <u_b
	txa
	clc
	adc #5
	sta <u_j
	bra @got
@none:
	stz <u_j
	; no table, or its end: no window over all that follows
	lda #127
	sta <u_h
	lda #NO_WINDOW
	sta <u_a
	sta <u_b
@got:
	pla
@have:
	; as many lines as the entry still has, at most those up to A
	cmp <u_h
	bcc :+
	lda <u_h
:
	sta <u_c
	clc
	adc <u_g
	sta <u_g
	lda <u_h
	sec
	sbc <u_c
	sta <u_h
	lda <u_f
	beq @next
	; above and below the box: the lines with the two windows as an entry of ours
	ldx <u_ptr
	lda <u_c
	sta f:BWRAM,x
	lda <u_a
	sta f:BWRAM + 1,x
	lda <u_b
	sta f:BWRAM + 3,x
	txa
	clc
	adc #5
	sta <u_ptr
	bra @next
@done:
	rts

.include "box_cuts.inc"
.assert cut_right - cut_left = 512, error
