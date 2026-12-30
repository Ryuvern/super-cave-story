; Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
;
; The fade between rooms, and the stage name that is shown over it.
; Both follow the original's routines (0x40DEC0 to 0x40E828, 0x414250).
; The rule for all routines (registers, D, DB, "Changes") stands at the head of ui.inc.
.include "ui.inc"
.include "snes.inc"
.include "../main/clock.inc"
.export fade_reset, name_visible, flat_upper, flat_lower
.import status_forget, cells_place
.import narrow_put

FADE_FULL	= 15			; picture of a cell that is covered completely; picture 0 is empty
LAST_COL	= SCREEN_W / 16 - 1	; cells of 16x16
LAST_ROW	= SCREEN_H / 16 - 1
ROWS		= LAST_ROW + 1
CENTRE_FAR	= 16			; a fade in from the centre reaches the first cells three steps late, as in the original
NAME_STEPS	= 161

.segment "UIRAM"
fade_state:	.res 2			; FADE_...
fade_busy:	.res 2			; for the script, which runs before ui_begin: it may go on in the fade's last step
fade_in_out:	.res 2			; 0 = out, 1 = in
fade_shape:	.res 2			; offset of this fade in fade_columns
fade_count:	.res 2			; steps since the start
fade_redraw:	.res 2			; not 0: the rows of the screen must be drawn again
fade_drawn:	.res 2			; ... and that has happened in this frame

name_left:	.res 2			; steps the name stays, and one more
name_dirty:	.res 2			; the tiles must be sent
name_visible:	.res 2			; what the map shows now

.segment "BWREST" : far		; what is needed only now and then
name_new:	.res 2			; 1 = the bitmap must be drawn
name_text:	.res 4
fade_kind:	.res 2			; offset of this fade in row_start
.segment "BWREST1" : far
name_narrow:	.res 2			; not 0: in the narrow letters. The option "Letters", asked when the name is called for

.segment "BWREST1" : far
name_edge:	.res 2			; the letter table that the name in UI_NAME was drawn with: 1 = with the dark edge (words_edge)

.segment "BWREST1" : far
name_from:	.res 2			; first of its NAME_COLS columns that has a letter; as many are free behind the last one

.segment UI_CODE
.a16
.i16

; fade_reset: no fade and no name of a stage, and nothing of them is still to be drawn. Changes A.
fade_reset:
	stz fade_state
	stz fade_busy
	stz fade_redraw
	stz fade_drawn
	stz name_left
	lda #0
	sta name_new
	stz name_dirty
	stz name_visible
	stz cells_place
	rts

; fade_full: faded out, at once: every cell is covered. Called far. Changes A.
.export fade_full : far, load_light : far, fname_gone : far
.import screen_wanted, main_covers : far, water_dark : far, water_place : far
WATER_NOWHERE	= $7FFF			; fade_water.s, NOWHERE
fade_full:
	lda #FADE_DONE
	sta fade_state
	stz fade_busy
	stz fade_in_out
	lda #FLAT
	sta fade_shape
	lda #2 * ROWS * 2		; up, out
	sta fade_kind
	lda #FADE_STEPS - 1
	sta fade_count
	inc fade_redraw
	rtl

; fname_gone: name_gone, called far: for load_light_first (behind.s). Changes A, X.
fname_gone:
	jsr name_gone
	rtl

; load_light: how a room is loaded. Out: A = for fscreen_set. When the fade covers all of the screen its picture stays on it, else the screen is dark.
; A screen that is dark already stays so: what lies in video memory is nobody's. Called far. Changes A.
load_light:
	lda screen_wanted
	cmp #$0080
	beq @dark
	lda main_covers			; the title's choice, or a saved game: the room comes out of the blue without a fade
	bne @slow
	lda menu_on
	beq :+
	cmp #SCREEN_CREDITS		; their words stay on the blue, too
	bne @dark
:
	lda fade_state
	beq @dark
	cmp #FADE_DONE
	beq @slow
	lda fade_in_out			; the fade in begins, and no cell is open yet
	beq @dark
	lda fade_count
	beq @slow
	bmi @slow
@dark:
	lda #$0080
	rtl
@slow:
	lda #SLOW | 15
	rtl

; fade_out, fade_in: start a fade. In: A = direction as in the scripts' <FAO and <FAI. The script waits while fade_busy is
; not 0. The first change is seen one step later.
; Called far, by the scripts' commands. Change A, X.
fade_out:
	stz fade_in_out
	asl				; two kinds for each direction
	bra start
fade_in:
	ldx #1
	stx fade_in_out
	sec
	rol
start:
	asl
	tax
	lda f:@shapes,x
	sta fade_shape
	lda f:@kinds,x
	sta fade_kind
	lda #$FFFF			; the step of this frame is still to come, and does not count
	sta fade_count
	lda #0				; whatever the water had in the last fade: the text and the loader may have been there since. Not at the first steps: under a full packet none of them is drawn
	sta water_dark
	lda #WATER_NOWHERE
	sta water_place
	lda fade_state
	bne :+
	inc fade_redraw			; the room is not covered yet
:
	lda #FADE_MOVING
	sta fade_state
	sta fade_busy
	rtl
@shapes:	.word RISING, FALLING, FLAT, FLAT, FALLING, RISING, FLAT, FLAT, VALLEY, VALLEY	; left out, left in, up out, ...
@kinds:
	.repeat 10, i
	.word i * (LAST_ROW + 1) * 2
	.endrepeat

; fade_step: one step of the fade, and its end: FADE_NONE when it was a fade in, FADE_DONE when it was one out. Changes A.
fade_step:
	lda fade_state
	cmp #FADE_MOVING
	bne @done
	inc fade_count
	lda fade_count
	beq @done			; the step of the command itself
	cmp #FADE_STEPS - 1
	bcc @draw
	stz fade_busy
	beq @draw
	; Over. A faded-out screen is covered completely already.
	lda fade_in_out
	beq @out
	stz fade_state
@draw:
	inc fade_redraw
@done:
	rts
@out:
	lda #FADE_DONE
	sta fade_state
	rts

; The picture of a cell is what its row gives (fade_row) plus what its column gives (fade_columns), kept between 0 and 15.
; In the original a cell starts d steps after the fade, one picture per step, d being its distance from where the fade begins:
; picture = step - d, or 15 - (step - d) for a fade in. We measure d from the edges of our smaller screen.

; fade_row: In: A = row of cells. Out: u_c = picture of its first cell, before it is kept between 0 and 15. Changes A. Keeps X, Y.
fade_row:
	phx
	asl
	clc
	adc fade_kind
	tax
	lda f:row_start,x
	ldx fade_in_out
	bne @in
	clc
	adc fade_count
	bra @set
@in:
	sec
	sbc fade_count
@set:
	sta <u_c
	plx
	rts

; CENTRE_ROWS first: a row's value falls by one for each row between it and the nearer edge
.macro CENTRE_ROWS first
	.repeat ROWS, i
	.if i < ROWS / 2
	.word .loword(first - i)
	.else
	.word .loword(first - (LAST_ROW - i))
	.endif
	.endrepeat
.endmacro
row_start:
	.repeat ROWS, i
	.word .loword(-LAST_COL)		; left, out: its last column is first
	.endrepeat
	.repeat ROWS, i
	.word FADE_FULL + LAST_COL		; left, in
	.endrepeat
	.repeat ROWS, i
	.word .loword(i - LAST_ROW)		; up, out
	.endrepeat
	.repeat ROWS, i
	.word FADE_FULL + LAST_ROW - i		; up, in
	.endrepeat
	.repeat ROWS, i
	.word 0					; right, out
	.endrepeat
	.repeat ROWS, i
	.word FADE_FULL				; right, in
	.endrepeat
	.repeat ROWS, i
	.word .loword(-i)			; down, out
	.endrepeat
	.repeat ROWS, i
	.word FADE_FULL + i			; down, in
	.endrepeat
	CENTRE_ROWS 0				; centre, out: from the corners
	CENTRE_ROWS FADE_FULL + CENTRE_FAR	; centre, in

; fade_columns: what a column adds to its row's picture: four curves of 16 words, for each kind of fade the one that begins at fade_shape.
RISING	= 0
FALLING	= 32
FLAT	= 64
VALLEY	= 96
fade_columns:
	.repeat LAST_COL + 1, i
	.word i
	.endrepeat
	.repeat LAST_COL + 1, i
	.word .loword(-i)
	.endrepeat
	.res 32
	.repeat LAST_COL + 1, i
	.if i <= LAST_COL / 2
	.word .loword(-i)
	.else
	.word .loword(i - LAST_COL)
	.endif
	.endrepeat

; fade_covers: carry set = the fade hides at least half of what lies in row A of the cells, seen over the whole width.
; Changes A, u_c; keeps X, Y.
fade_covers:
	jsr fade_row
	phx
	lda fade_shape
	lsr
	lsr
	lsr
	lsr
	tax
	lda f:@ends,x			; the pictures at the two ends of the row, or of its half
	clc
	adc <u_c
	clc
	adc <u_c
	plx
	eor #$8000			; compare with the sign
	cmp #$8000 + FADE_FULL + 1	; twice a half
	rts
@ends:	.word LAST_COL, .loword(-LAST_COL), 0, .loword(-LAST_COL / 2)

; fade_draw: write the rows of the screen into the map, when the step has changed. In a late frame, or without room for the Core's water, the step
; waits.
; Out:     fade_drawn = 1 when the rows have been written: all that stands in the same rows must be drawn again.
; Changes: A, X, Y, all of u_...; name_visible, name_dirty.
fade_draw:
	stz fade_drawn
	lda fade_redraw
	bne @ask
	rts
@late:	; the map keeps the last picture; fade_redraw stays, so the next frame tries again
	jsr put_off
	bcs @now
	rts
@now:	; it has waited long enough
	jsr water_tiles
	bra @draw
@ask:
	UNLESS_LATE CLOCK_FADE, @late
	jsr water_tiles
	bcs @late
@draw:
	IN_TIME
	stz fade_redraw
	inc fade_drawn
	jsr map_touch_screen
	inc name_dirty			; the name has the fade behind it
	stz name_visible		; the name's cells are written over
	ldx #UI_MAP
	lda fade_state
	bne @cells
	; Over: empty rows; the status display then draws itself again
@empty:
	ldy #.loword(flat_upper)	; picture 0
	lda #UI_MAP_ROW
	jsr copy_cells
	cpx #UI_MAP + SCREEN_MAP_ROWS * UI_MAP_ROW
	bne @empty
	jmp status_forget

@cells:
	; The picture grows or falls by one per cell, or is the same everywhere, so a row of the screen is a piece of a ready-made
	; ramp of cells, or two pieces that meet in the middle. Only where they start has to be found.
	stz <u_e			; row of cells
@row:
	lda <u_e
	jsr fade_row
	phx
	lda fade_shape
	lsr
	lsr
	lsr
	lsr
	tax
	lda <u_c
	jmp (@shapes,x)
@next:
	inc <u_e
	lda <u_e
	cmp #ROWS
	bne @row
	jmp water_cells
@shapes:	.addr @rising, @falling, @flat, @valley

@rising:	; the picture grows by one from column to column
	asl
	asl
	clc
	adc #.loword(ramp_up + RAMP_LOW * 4)
	bra @ramp
@falling:	; ... or falls by one
	asl
	asl
	eor #$FFFF
	sec
	adc #.loword(ramp_down + (RAMP_HIGH - 1) * 4)
@ramp:
	plx
	pha
	tay
	lda #UI_MAP_ROW
	jsr copy_cells			; the upper half of the cells
	pla
	clc
	adc #RAMP_BYTES
	tay
	lda #UI_MAP_ROW
	jsr copy_cells
	bra @next

@flat:
	bpl :+
	lda #0
:
	cmp #FADE_FULL
	bcc :+
	lda #FADE_FULL
:
	xba				; a row of the map for each picture
	lsr
	lsr
	clc
	adc #.loword(flat_upper)
	plx
	pha
	tay
	lda #UI_MAP_ROW
	jsr copy_cells
	pla
	clc
	adc #flat_lower - flat_upper
	tay
	lda #UI_MAP_ROW
	jsr copy_cells
	bra @next

@valley: ; falling to the middle, then rising
	asl
	asl
	sta <u_d
	eor #$FFFF
	sec
	adc #.loword(ramp_down + (RAMP_HIGH - 1) * 4)
	plx
	pha
	tay
	lda #UI_MAP_ROW / 2
	jsr copy_cells
	lda <u_d
	clc
	adc #.loword(ramp_up + (RAMP_LOW - LAST_COL / 2) * 4)
	sta <u_d
	tay
	lda #UI_MAP_ROW / 2
	jsr copy_cells
	pla
	clc
	adc #RAMP_BYTES
	tay
	lda #UI_MAP_ROW / 2
	jsr copy_cells
	lda <u_d
	clc
	adc #RAMP_BYTES
	tay
	lda #UI_MAP_ROW / 2
	jsr copy_cells
	jmp @next

; copy_cells: map entries from Y (in this bank) to X, by the SA-1's DMA. In: A = bytes. Out: X = behind them. Changes A, Y, u_ptr.
copy_cells:
	sta <u_ptr
	sep #$20
	.a8
	lda #$84			; on, ROM to BW-RAM. First of all: it clears the parameters
	sta DCNT
	sty SDA
	lda #^ramp_up
	sta SDA + 2
	ldy <u_ptr
	sty DTC
	stx DDA
	lda #^BWRAM
	sta DDA + 2			; starts it
@wait:
	lda CFR
	and #$20
	beq @wait
	sta CIC
	stz DCNT
	rep #$21			; clears carry
	.a16
	stx <u_ptr
	tya
	adc <u_ptr
	tax
	rts

.align 2				; the SA-1's DMA out of the ROM begins at an even address
.include "fade_ramps.inc"

; ---------------------------------------------------------------- stage name

; name_show: show the name of the stage for NAME_STEPS steps, this one included. In: X = address, A = bank of the text. Called far. Changes A.
name_show:
	sta name_text + 2
	txa
	sta name_text
	lda set_narrow			; as the option "Letters" has it now
	sta name_narrow
	lda #NAME_STEPS + 1
	sta name_left
	lda #1
	sta name_new
	rtl

; name_gone: another room comes, and the name of the last one goes with it (0x4140F0). Now, before the fade is drawn, so that the next picture has it no
; more. Changes A, X.
name_gone:
	lda name_left
	beq :+
	stz name_left
	lda #0
	sta name_new
	jmp name_hide
:
	rts

; name_again: map and tiles do not hold it any more: name_draw makes it anew, if it still stands. Changes A.
.export name_again
name_again:
	stz name_visible
	lda name_left
	beq :+
	lda #1
	sta name_new
:
	rts

; name_step: count the time. Changes A.
name_step:
	lda name_left
	beq :+
	dec name_left
:
	rts

; name_draw: letters, map entries and tiles, each only when it has changed. When its time is over it goes. Changes A, X, Y, u_a to u_d, u_f, u_ptr.
name_draw:
	lda name_new
	beq @map
	lda fade_state			; a step of the fade was put off in this frame: the name comes with it. Else its letters come mixed with a fade that does not cover the
	cmp #FADE_MOVING		; room yet, on a dark strip, in the cells of the name before it
	bne :+
	lda fade_drawn
	bne :+
	lda fade_redraw
	bne @wait
:
	UNLESS_LATE CLOCK_LINE, @late	; 15,000 cycles for a long name
@draw:
	IN_TIME
	lda #0
	sta name_new
	inc name_dirty
	jsr words_edge			; with the option "Outline" on, a name has the dark edge that all words on the bare picture have; with it off
	sta name_edge			; it has the original's shadow
	tay
	lda #UI_NAME - GLYPH_Y * 2	; here a letter begins in the first row
	ldx #NAME_COLS * 4
	jsr name_letters
	; The text stands in the middle: as many columns are free on its left as on its right
	lda <u_f			; only the columns with letters are sent and shown: a step of the fade sends them anew
	clc
	adc #7 + 1			; the dark edge begins one point left of the first letter
	lsr
	lsr
	lsr
	eor #$FFFF
	sec
	adc #NAME_COLS
	bmi @wide
	cmp #NAME_COLS / 2
	bcc :+
	lda #NAME_COLS / 2 - 1
	bra :+
@wide:
	lda #0
:
	ldx name_visible
	beq :+
	cmp name_from			; another name stands there: its columns go on being ours
	bcs @its
	stz name_visible		; the map wants the new ones, too
	bra :+
@its:
	lda name_from
:
	sta name_from
	bra @map
@late:
	jsr put_off
	bcs @draw
@wait:	rts				; what the map shows stays until then
@map:
	lda name_left
	beq name_hide
	lda name_visible
	bne @tiles
	inc name_dirty			; the letters first: the map must not show tiles that have not arrived
	jsr name_tiles
	lda name_dirty
	beq :+
	rts				; no room for them: in the next frame
:
	inc name_visible
	lda name_from
	asl
	tax
	adc #TILE_NAME | 6 << 10 | FRONT
	pha
	txa
	eor #$FFFF
	sec
	adc #NAME_COLS * 2
	sta <u_a			; behind its last column
	pla
@show:
	sta f:BWRAM + UI_MAP + NAME_ROW * UI_MAP_ROW + NAME_COL * 2,x
	inc
	sta f:BWRAM + UI_MAP + (NAME_ROW + 1) * UI_MAP_ROW + NAME_COL * 2,x
	inc
	inx
	inx
	cpx <u_a
	bne @show
	lda #NAME_ROW
	jsr map_touch
	inc
	jmp map_touch
@tiles:
	lda name_dirty
	bne name_tiles
	rts

; name_hide: the name's cells on the map are empty again, if it shows them. While there is a fade, fade_draw writes them in the next frame. Changes A, X.
name_hide:
	lda name_visible
	beq @done
	stz name_visible
	lda fade_state
	beq :+
	inc fade_redraw			; the fade fills the gap in the next frame
	rts
:
	ldx #NAME_COLS * 2 - 2
	lda #NOTHING
@clear:
	sta f:BWRAM + UI_MAP + NAME_ROW * UI_MAP_ROW + NAME_COL * 2,x
	sta f:BWRAM + UI_MAP + (NAME_ROW + 1) * UI_MAP_ROW + NAME_COL * 2,x
	dex
	dex
	bpl @clear
	lda #NAME_ROW
	jsr map_touch
	inc
	jmp map_touch
@done:
	rts

; name_differ: for the pause, when the options have closed over the room. Out: carry set = a stage's name stands there, and its edge is not what
; the setting says: name_draw draws it again in the next frame, and name_waits says when it has been sent. Changes A.
.export name_differ, name_waits, name_edge : far
name_differ:
	lda menu_on			; a screen lies over it: the name is drawn again when that closes
	bne @no
	lda name_left
	beq @no
	lda name_new
	bne @no
	jsr words_edge
	cmp name_edge
	beq @no
	lda #1
	sta name_new
	sec
	rts
@no:
	clc
	rts

; name_waits: Out: carry set = a name that stands there has still to be drawn or sent. Changes A.
name_waits:
	lda menu_on
	bne @no
	lda name_left
	beq @no
	lda name_new
	ora name_dirty
	cmp #1
	rts
@no:
	clc
	rts

; name_tiles: send the bitmap, with the fade behind the letters while there is one: the columns from name_from on.
; Out:     name_dirty = 0 when the packet had room. Changes A, X, Y, u_a, u_c.
name_tiles:
	lda fade_state
	beq @plain
	jsr name_mix
	lda #UI_NAME_OUT
	bra @send
@plain:
	lda #UI_NAME
@send:
	sta <up_src
	lda #^BWRAM
	sta <up_bank
	lda name_from			; 32 bytes for each column
	asl
	asl
	asl
	asl
	pha
	adc #VRAM_BG3_CHR + TILE_NAME * 8
	sta <up_dest
	pla
	asl
	pha
	adc <up_src
	sta <up_src
	pla
	asl
	eor #$FFFF
	sec
	adc #UI_NAME_BYTES
	sta <up_size
	lda #UP_VRAM
	jsl fupload
	bcs :+
	stz name_dirty
:
	rts

; name_letters: draw the text name_text into its bitmap UI_NAME. In: A = where a letter's cell begins, X = middle of the text in points,
; Y = letter table: 0 = white, colour 2, with the original's shadow below it, colour 3; 1 = white with the dark edge all round, colour 1, which is
; the fade's. The white stands in the same points with both.
; Out: u_f = where the next letter would stand. With name_narrow not 0 the letters are the narrow ones, and u_f is one point more.
; Changes A, X, Y, u_a to u_d, u_f, u_ptr, letter_base, letter_table.
.export name_letters, name_text, name_narrow
name_letters:
	sta letter_base
	stx <u_d
	sty letter_table
	ldx #UI_NAME_BYTES - 64
	lda #0
@clear:
	.repeat 32, N
	sta f:BWRAM + UI_NAME + 2 * N,x
	.endrepeat
	txa
	sec
	sbc #64
	tax
	bmi @cleared
	lda #0
	jmp @clear
@cleared:
	lda name_text
	sta <u_ptr
	lda name_text + 2
	sta <u_ptr + 2
	ldy #0
@length:
	lda [<u_ptr],y
	and #$00FF
	beq @found
	iny
	bra @length
@found:
	; the text's middle comes to u_d
	lda name_narrow
	beq :+
	jmp @narrow
:
	sty <u_a			; x = middle - 3 * letters
	tya
	asl
	adc <u_a
	eor #$FFFF
	sec
	adc <u_d
	sta <u_f
	ldy #0
@letter:
	lda name_text
	sta <u_ptr
	lda name_text + 2
	sta <u_ptr + 2
	lda [<u_ptr],y
	and #$00FF
	beq @done
	phy
	ldx <u_f			; it stays the text's own place: the map screen reads where it ends
	ldy letter_table
	beq :+
	dex				; the edge comes first, a point left of the white. The longest name, 21 letters, begins at point 1
:
	jsr letter_put
	lda <u_f
	clc
	adc #6
	sta <u_f
	ply
	iny
	bra @letter
@narrow:	; letters 5 points apart, as the original has them in a name: x = middle - 5 * letters / 2
	tya
	bne :+
	lda <u_d
	sta <u_f
	bra @done
:
	sty <u_f
	asl
	asl
	adc <u_f
	lsr
	eor #$FFFF
	sec
	adc <u_d
	sta <u_f
	ldy #0
@thin:
	lda name_text
	sta <u_ptr
	lda name_text + 2
	sta <u_ptr + 2
	lda [<u_ptr],y
	and #$00FF
	beq @thin_done
	phy
	ldx <u_f
	jsr narrow_put
	lda <u_f
	clc
	adc #NARROW_STEP
	sta <u_f
	ply
	iny
	bra @thin
@thin_done:
	inc <u_f			; some narrow letters fill their cell: the last one's points may reach to the next one's place
@done:
	ldy letter_table
	phb
	pea .loword(^BWRAM * $0101)
	plb
	plb
	tya
	bne :+
	jsr name_shadow
:
	; Where neither a letter nor its shadow or edge is, the fade may show. 25 cycles for a word
	ldx #UI_NAME_BYTES - 16
@free:
	.repeat 8, N
	lda a:UI_NAME + 2 * N,x		; low byte and high byte: the two bit planes
	sta <u_a
	xba
	ora <u_a
	eor #$FFFF
	sta a:UI_NAME_FREE + 2 * N,x
	.endrepeat
	txa
	sec
	sbc #16
	tax
	bpl @free
	plb
	rts

; name_shadow: the original's name, which has no edge: white, colour 2, and one point below it a shadow, colour 3. DB = the bitmap's bank. Changes A, X, u_a.
name_shadow:
	ldx #UI_NAME_BYTES - 2
@row:
	txa
	and #31				; a column of 16 rows
	beq :+
	lda a:UI_NAME - 2,x
:
	ora a:UI_NAME,x
	sta <u_a
	lda a:UI_NAME,x
	and #$00FF
	eor <u_a
	sta a:UI_NAME,x
	dex
	dex
	bpl @row
	rts

; name_mix: UI_NAME_OUT = the letters over the fade. The name fills whole cells of the fade, all in one row. Changes A, X, Y, u_a, u_c.
name_mix:
	.assert NAME_ROW .mod 2 = 0 .and NAME_COL .mod 2 = 0 .and NAME_COLS .mod 2 = 0, error
	lda #NAME_ROW / 2
	jsr fade_row
	lda fade_shape
	clc
	adc #NAME_COL / 2 * 2
	sta <u_a			; column of the cells in fade_columns
	phb
	phk
	plb				; fade_words are in this bank; from here on variables only through the direct page
	ldx #0				; offset in the bitmaps
@cell:
	phx
	ldx <u_a
	; the picture of this cell of the fade: 64 bytes in fade_words
	lda fade_columns,x
	inx
	inx
	stx <u_a
	plx
	clc
	adc <u_c
	bpl :+
	lda #0
:
	cmp #FADE_FULL
	bcc :+
	lda #FADE_FULL
:
	xba				; 64 bytes for each picture: four quarters of 8 words
	lsr
	lsr
	adc #.loword(fade_words)
	tay
	; The bitmap has the two left quarters first, then the two right ones
	.repeat 4, quarter
	.repeat 8, i
	lda a:i * 2 + ((quarter & 1) * 2 + quarter / 2) * 16,y	; colour 1: only the first plane
	and f:BWRAM + UI_NAME_FREE + quarter * 16 + i * 2,x
	ora f:BWRAM + UI_NAME + quarter * 16 + i * 2,x
	sta f:BWRAM + UI_NAME_OUT + quarter * 16 + i * 2,x
	.endrepeat
	.endrepeat
	txa
	clc
	adc #64
	tax
	cpx #UI_NAME_BYTES
	beq :+
	jmp @cell
:
	plb
	rts
