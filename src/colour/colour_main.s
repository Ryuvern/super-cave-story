; Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
;
; Colour effects, main CPU side. Everything runs from work RAM inside the vertical blank handler; the SA-1 has worked
; out all values. Nothing here runs during the picture: HDMA alone does the work there.
; All routines: main CPU, A8, X16, D = $4300 (the registers of the DMA channels), DB = 0, and they end in RTS. Those in WRAMCODE run from work RAM, so
; that they never slow the SA-1, which reads the ROM; what stands in CODE has few steps, or runs in frames that have time.
.include "platform.inc"
.include "snes.inc"
.include "colour.inc"
.include "backgrounds.inc"		; LARGE_TILES_1, LARGE_TILES_2

WRAM_BANK	= $7E
TSW		= $212F			; layers of the sub screen that the windows cut
MODE_LINES	= $43			; from here on through addresses; CGADD twice, CGDATA twice

MODE_WINDOW	= <WH0 << 8 | $04		; channel 7: both edges of both windows,
MODE_CLOUDS	= <BG4HOFS << 8 | $03		;	or, in the two rooms with nothing but clouds, layer 4's scroll
MODE_BEHIND	= <BG2HOFS << 8 | $03		; channel 5: the scroll of the layer behind the room, x twice, y twice,
MODE_UNDER	= <BG1HOFS << 8 | $03		;	or, where the room is layer 2, that of the boss under it,
MODE_LINES_TM	= <TM << 8			;	or, in the rooms with clouds, the layers that are shown
MODE_TEXT	= <BG3HOFS << 8 | $03		; channel 4: the text layer's scroll, as in the platform's boot.s
MODE_TEXT_1	= <BG1HOFS << 8 | $03		;	... in the rooms with clouds, where the text is on layer 1

; Channel registers with D = $4300
CH3		= $30
CH4		= $40
CH5		= $50
CH6		= $60
CH7		= $70
DMAP		= 0
A1T		= 2
A1B		= 4
DAS		= 5
DASB		= 7

.export colour_none
.segment "WRAMCODE"

; The gradient's HDMA table: two runs of lines, each with the address of its data
fx_lines:	.byte $80 | HALF_LINES
fx_first:	.word LINES_AT
		.byte $80 | HALF_LINES
fx_second:	.word LINES_AT
		.byte 0

; The same with one colour on the lines of a text box (FX_BEHIND)
fx_box:		.byte $80 | HALF_LINES
fx_box_first:	.word LINES_AT
		.byte $80 | (BEHIND_FROM - HALF_LINES)	; the brackets are needed: ca65 has | and - on one level
fx_box_second:	.word LINES_AT
		.byte BEHIND_LINES	; one transfer on the first of them
		.word .loword(fx_box_dark)
		.byte $80 | (2 * HALF_LINES - BEHIND_FROM - BEHIND_LINES)
fx_box_rest:	.word LINES_AT
		.byte 0
fx_box_dark:	.word 0, 0		; colour 0

fx_shown:	.word 0			; window address of the packet on the screen, 0 = it has no effects
; The same for the wall on layer 3 (FX_WALL)
fx_wall:	.byte 0			; not 0: channel 3 has it now, and not the layers
fx_wall_lines:	.byte $80 | HALF_LINES
fx_wall_first:	.word 0
		.byte $80 | HALF_LINES
fx_wall_second:	.word 0
		.byte 0

; colour_start: channel settings. Those of channels 5 and 7 are a room's: colour_vblank. Called once by main_loop. Changes A, X.
.a8
.i16
colour_start:
	lda #$04			; four registers: TM, TS, TMW, TSW
	sta <CH3 + DMAP
	ldx #MODE_BEHIND
	stx <CH5 + DMAP
	ldx #<CGADD << 8 | MODE_LINES
	stx <CH6 + DMAP
	ldx #MODE_WINDOW
	stx <CH7 + DMAP
	lda #^BWRAM
	sta <CH5 + A1B
	sta <CH7 + A1B
	lda #WRAM_BANK
	sta <CH6 + A1B
	sta <CH6 + DASB
	; Both windows may cut every layer; TMW and CGWSEL decide whether they do
	lda #$AA
	sta W12SEL
	sta WOBJSEL
	sta W34SEL
	rts

; colour_none: a packet without effects: no colour math, no windows. In: X = window address of the packet. Changes A, Y.
colour_none:
	ldy fx_shown
	beq :+
	ldy #0
	sty fx_shown
	sty TS
	sty CGWSEL
:
	jmp primed

; colour_vblank: put the packet's effects on the screen: registers and colours when they change, the HDMA tables, and the colours
; that the first lines need. TM and HDMAEN come from the platform's own part of the packet; colour_frame has filled them.
; In: X = window address of the packet, A8, X16, D = $4300, DB = 0. Changes A, Y.
colour_vblank:
	lda a:PKT_FX + FX_STATE,x
	beq colour_none
	bpl same_registers
	asl				; FX_ROOM
	bpl registers
	jmp new_room
registers:
	lda a:PKT_FX + FX_BGMODE,x
	sta BGMODE
	bne :+
	ldy a:PKT_FX + FX_TABLES,x	; mode 0, clouds: BG3SC and BG4SC, too
	sty BG3SC
:	lda a:PKT_FX + FX_BG12NBA,x
	sta BG12NBA
	ldy a:PKT_FX + FX_BG1SC,x	; two registers with each word
	sty BG1SC
	ldy a:PKT_FX + FX_TS,x
	sty TS
	ldy a:PKT_FX + FX_TSW,x		; and CGWSEL
	sty TSW
	ldy a:PKT_FX + FX_CGADSUB,x	; and COLDATA's first
	sty CGADSUB
	lda a:PKT_FX + FX_COLDATA + 1,x
	sta COLDATA
	lda a:PKT_FX + FX_COLDATA + 2,x
	sta COLDATA
	stz CGADD
	lda a:PKT_FX + FX_ZERO,x
	sta CGDATA
	lda a:PKT_FX + FX_ZERO + 1,x
	sta CGDATA
same_registers:
	ldy a:PKT_FX + FX_PALETTE,x
	beq :+
	sty <A1T2L			; channel 2 always leads to the colours
	ldy a:PKT_FX + FX_PALETTE + 2,x
	sty <A1B2			; and the low byte of DAS2; the high one is 0 since the transfer before, as always
	lda a:PKT_FX + FX_COLOUR,x
	sta CGADD
	lda #$04
	sta MDMAEN
:
	stx fx_shown
	ldy a:PKT_FX + FX_BANDS,x
	sty <CH5 + A1T
	lda a:PKT_FX + FX_BEHIND,x
	beq :+
	bit #$C0
	bne :+				; it is about the gradient: prime. Or about the wall: primed
	sta <CH5 + DMAP + 1
:
	ldy a:PKT_FX + FX_WINDOW,x
	sty <CH7 + A1T
	lda a:PKT_HDMA,x
	and #CH_LINES
	beq primed
	ldy a:PKT_FX + FX_SECOND,x
	sty fx_second

	; The colours that the lines above line 0 would have set. Channel 6 does this too: its transfer is over long before line 0,
	; where HDMA begins, and it needs no other mode for it.
prime:
	ldy a:PKT_FX + FX_PRIME_AT,x
	sty <CH6 + A1T
	ldy a:PKT_FX + FX_PRIME,x
	sty <CH6 + DAS
	lda #CH_LINES
	sta MDMAEN
	ldy <CH6 + A1T			; line 0 follows them
	sty fx_first
	lda a:PKT_FX + FX_BEHIND,x
	bmi behind_box
whole_lines:
	ldy #.loword(fx_lines)
	sty <CH6 + A1T
primed:
	lda a:PKT_FX + FX_BEHIND,x
	ora fx_wall
	and #FX_WALL
	beq :+
	jmp wall_lines
:
	rts
behind_box:	; the fade beside a text box
	lda f:WRAM_BANK << 16 | LINES_AT	; a gradient that changes another colour is not seen there
	bne whole_lines
	lda a:PKT_FX + FX_BEHIND,x
	and #$7F
	sta fx_box_dark + 3
	sty fx_box_first
	rep #$21
	.a16
	lda fx_second
	sta fx_box_second
	adc #(BEHIND_FROM + BEHIND_LINES - HALF_LINES) * LINE_BYTES
	sta fx_box_rest
	sep #$20
	.a8
	ldy #.loword(fx_box)
	sty <CH6 + A1T
	bra primed

; colour_prime: the old picture stays for another frame: its last lines have left other colours behind, so those of the first lines are set again.
; In: A8, X16, D = $4300, DB = 0. Changes A, X, Y.
colour_prime:
	ldx fx_shown
	beq :+
	lda a:PKT_BRIGHT,x
	bmi :+
	lda a:PKT_HDMA,x
	and #CH_LINES
	bne prime
	bra primed
:
	rts

.segment "CODE"
; wall_lines: the wall on layer 3 (FX_WALL): the colours that the lines above line 0 would have set, by channel 6 as at `prime`, then channel 3 for all
; others. Or it has gone, and channel 3 has the layers again. A few steps in vertical blank: this may run from ROM. Changes A, Y.
wall_lines:
	lda a:PKT_FX + FX_BEHIND,x
	and #FX_WALL
	sta fx_wall
	beq @gone
	ldy <CH6 + A1T
	phy
	lda a:PKT_FX + FX_WALL_BANK,x
	sta <CH3 + DASB
	sta <CH6 + A1B
	ldy a:PKT_HDMA_TABLES + (HDMA_LAYERS - HDMA_FIRST) * 2,x
	sty <CH6 + A1T
	ldy #WALL_LEAD * LINE_BYTES
	sty <CH6 + DAS
	lda #CH_LINES
	sta MDMAEN
	rep #$21
	.a16
	lda <CH6 + A1T
	sta fx_wall_first
	adc #HALF_LINES * LINE_BYTES
	sta fx_wall_second
	pla
	sta <CH6 + A1T
	sep #$20
	.a8
	lda #WRAM_BANK
	sta <CH6 + A1B
	ldy #<CGADD << 8 | MODE_LINES
	sty <CH3 + DMAP
	ldy #.loword(fx_wall_lines)
	sty <CH3 + A1T
	rts
@gone:
	ldy #<TM << 8 | $04		; colour_start
	sty <CH3 + DMAP
	rts

; new_room: colour_vblank's first packet of a room, which is dark: there is time, and so this part runs from ROM. What channels 4, 5 and 7 write to,
; and where layers 3 and 4 are: in the rooms with clouds, which are in mode 0, the text is on layer 1, and layer 3 has clouds.
; In: X = window address of the packet. Goes on in colour_vblank (registers). Changes A, Y.
new_room:
	lda a:PKT_FX + FX_BGMODE,x
	beq @clouds
	ldy #MODE_TEXT
	sty <CH4 + DMAP
	ldy #MODE_WINDOW
	sty <CH7 + DMAP
	lda #VRAM_BG3_MAP >> 8 | 2	; as in the platform's boot.s
	sta BG3SC
	lda #VRAM_BG3_CHR >> 12
	sta BG34NBA
	ldy #MODE_BEHIND
	lda a:PKT_FX + FX_BGMODE,x
	bit #LARGE_TILES_2
	beq :+
	ldy #$0001			; a boss is under the room, and the windows cut the decoration (src/bosses/body.s, cut_table). None until a table says so:
	sty WH0				; left edge behind the right one. Every table there ends with none, too
	sty WH0 + 2
	ldy #MODE_UNDER
:
	sty <CH5 + DMAP
	jmp registers
@clouds:
	ldy #MODE_TEXT_1
	sty <CH4 + DMAP
	ldy #MODE_CLOUDS
	sty <CH7 + DMAP
	lda #WIDE_CHR >> 12 | WIDE_CHR >> 12 << 4
	sta BG34NBA
	ldy #MODE_LINES_TM
	sty <CH5 + DMAP
	jmp registers
