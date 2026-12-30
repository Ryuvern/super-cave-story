; Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
;
; A line of numbers on the text layer. It stands in the cartridge, but nothing in the game calls it.
.include "platform.inc"

.segment "PLATRAM"
show_text:	.res 2

.segment "CODE"
.a16
.i16

; numbers_update: Select switches the line on or off. It shows, hexadecimal: sh_busy, sprites, lines of the last
; vertical blank handler, sh_lag. Costs one upload of 64 bytes per frame while it is on.
; fnumbers_update is the far one. In: pad_pressed. A, X, Y 16 bits, D = $3000, DB = 0. Changes A, X, Y.
fnumbers_update:
	jsr numbers_update
	rtl

TEXT_LINE	= 1
TEXT_ATTR	= $2000			; in front of everything, palette 0
TEXT_CHARS	= 32
numbers_update:
	lda <pad_pressed
	bit #PAD_SELECT
	beq :+
	lda show_text
	eor #1
	sta show_text
	bne @draw
	; Clear: a job that sends blanks
	jsr take_line
	bcs @done
	ldy #TEXT_CHARS
	lda #TEXT_ATTR
@blank:
	sta f:BWRAM,x
	inx
	inx
	dey
	bne @blank
	bra @send
:
	lda show_text
	beq @done
@draw:
	jsr take_line
	bcs @done
	ldy #0
@char:
	lda text_line,y
	and #$00FF
	sec
	sbc #' '
	ora #TEXT_ATTR
	sta f:BWRAM,x
	inx
	inx
	iny
	cpy #TEXT_CHARS
	bne @char
	; Numbers over the gaps in the text
	ldx <up_src
	lda sh_busy
	ldy #5
	jsr put_hex
	lda sh_sprites
	ldy #14
	jsr put_hex
	lda sh_vbl_lines
	ldy #21
	jsr put_hex
	lda sh_lag
	ldy #28
	jsr put_hex
@send:
	lda #UP_VRAM
	jsl fupload
@done:
	rts

; take_line: space for one text line, and the upload arguments for it. Out: X = up_src = its offset in bank $40, carry set = full. Changes A.
take_line:
	lda #TEXT_CHARS * 2
	sta <up_size
	jsl farena_take
	stx <up_src
	lda #^BWRAM
	sta <up_bank
	lda #VRAM_BG3_MAP + TEXT_LINE * 32
	sta <up_dest
	rts

; put_hex: write a word as four digits. In: A = value, Y = column, X = start of the line. Keeps X. Changes A, Y, pl_tmp.
put_hex:
	phx
	pha
	tya
	asl
	sta <pl_tmp
	txa
	clc
	adc <pl_tmp
	tax
	pla
	ldy #4
@digit:
	asl
	rol <pl_tmp
	asl
	rol <pl_tmp
	asl
	rol <pl_tmp
	asl
	rol <pl_tmp
	pha
	lda <pl_tmp
	and #$000F
	phx
	tax
	lda f:hex_digits,x
	plx
	and #$00FF
	sec
	sbc #' '
	ora #TEXT_ATTR
	sta f:BWRAM,x
	inx
	inx
	pla
	dey
	bne @digit
	plx
	rts

.segment "RODATA"
hex_digits:	.byte "0123456789ABCDEF", 0
; columns:            0         10        20        30
text_line:	.byte "BUSY      SPR      V      L     "
.assert * - text_line = TEXT_CHARS, error, "text line length"
