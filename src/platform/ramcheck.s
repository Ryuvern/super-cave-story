; Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
;
; Start-up check of the cartridge: is each megabyte of the ROM where it belongs, and is there as much BW-RAM as the game needs? An emulator or a cartridge
; with less than the header asks for, or with an address line that is not connected, would run and show nonsense: so it gets a message instead.
; Then everything else that the cartridge says when it cannot go on, and which build it is: text on an empty screen, by the main CPU alone while the SA-1
; is held in reset.
;	rom_check, ram_check		from boot.s; both return only when all is well
;	stopped_brk, stopped_cop	either processor came to an instruction that the game does not have: it runs wild
;	sa1_silent, sa1_stopped		the main loop has waited too long for the SA-1's first packet, or found that it stands still
;	start_page			SELECT was held at power-on
; Main CPU: A 8 bits, X, Y 16 bits, direct page 0, data bank 0, where nothing else is said.
.include "platform.inc"
.include "snes.inc"
.import font_chr, main_reset, screen_clear, stamp_text
.export rom_check, ram_check
.export stopped_brk, stopped_cop, sa1_silent, sa1_stopped, start_page

mark_at		= $10			; work RAM, free at that moment

; The last byte of the first 32 KB, of 64 KB and of 128 KB. With less memory two of them are the same byte. All of them
; are outside the saved games, also in a cartridge with 32 KB.
PROBE_1		= BWRAM + $7FFF
PROBE_2		= BWRAM + $FFFF
PROBE_3		= BWRAM + $1FFFF

FONT_BYTES	= 128 * 16
MARGIN		= 2			; columns
MESSAGE_AT	= VRAM_BG3_MAP + 9 * 32 + MARGIN
STAMP_AT	= VRAM_BG3_MAP + 25 * 32 + MARGIN
MESSAGE_ATTR	= $20			; High byte of a map entry: in front, palette 0
WHITE		= $7FFF

STOPPED_BRK	= 'B'			; sh_stopped: the message takes them for its values
STOPPED_COP	= 'C'

; In a text: a value from message_values follows, as one character or as two digits
VALUE		= 1
VALUE_HEX	= 2

message_values	= $20			; what a text shows, one byte each. The game no longer runs, or not yet: all of work RAM is free
next_value	= $1C

.segment "CODE"
.a8
.i16

; rom_check: returns only when every megabyte has its mark at its end (header.s). Which one is seen in which place shows the message: two that changed places,
; one twice (an upper address line, or a ROM that is too small), "-" where there is none. Changes A, X, Y.
rom_check:
	ldx #(ROM_MB - 1) * 3
	ldy #ROM_MB - 1
	stz <mark_at + 3		; how many are wrong
@one:
	jsr mark_look
	bpl @one
	lda <mark_at + 3
	bne @wrong
	rts
@wrong:
	ldy #.loword(text_rom)
stop:
	jsr message_show
	bra *

; mark_look: In: Y = number of a megabyte, X = 3 * Y. Puts the number that is found there into message_values, and counts what is wrong. Out: X and Y for the
; megabyte before it, N = there is none. Changes A.
mark_look:
	phy
	lda f:mark_places + 2,x
	sta <mark_at + 2
	rep #$20
	.a16
	lda f:mark_places,x
	sta <mark_at
	ldy #MARK_TEXT - 2
@word:
	lda [mark_at],y
	cmp mark_text,y
	bne @none
	dey
	dey
	bpl @word
	sep #$20
	.a8
	ldy #MARK_TEXT + 1
	lda [mark_at],y
	bra @found
@none:
	sep #$20
	.a8
	lda #'-'
@found:
	ply
	sta a:message_values,y
	eor #'0'
	sta <mark_at + 2
	tya
	eor <mark_at + 2
	beq :+
	inc <mark_at + 3
:	dex
	dex
	dex
	dey
	rts

; ram_check: returns only when 128 KB of BW-RAM are there. The three bytes it writes are cleared later. It allows writing
; everywhere, because then nothing depends on how a cartridge handles the protection of a part. Changes A, X, Y.
ram_check:
	lda #$80			; Let the main CPU write
	sta SBWE
	stz BWPA
	lda #$11
	jsr probe
	bne @too_small
	lda #$E8			; Once more with other bits
	jsr probe
	bne @too_small
	stz SBWE
	rts

@too_small:
	stz SBWE
	ldy #.loword(text_ram)
	bra stop

; probe: writes A, A + 1 and A + 2 to the three places and reads them back. Out: zero flag clear = one is wrong.
; Changes A.
probe:
	sta f:PROBE_1
	inc
	sta f:PROBE_2
	inc
	sta f:PROBE_3
	cmp f:PROBE_3
	bne @done
	dec
	cmp f:PROBE_2
	bne @done
	dec
	cmp f:PROBE_1
@done:
	rts

; message_show: In: Y = a text in bank 0, message_values, the picture off, video memory and colours empty, D = 0, DB = 0, A8, X16.
; Shows it with the build's stamp below. Changes A, X, Y.
message_show:
	phy
	; The font, by DMA channel 7
	ldx #VRAM_BG3_CHR
	stx VMADDL
	ldx #$1801			; Words to VRAM
	stx $4370
	ldx #.loword(font_chr)
	stx $4372
	lda #^font_chr
	sta $4374
	ldx #FONT_BYTES
	stx $4375
	lda #$80
	sta MDMAEN
	; Colours 1 to 3
	lda #1
	sta CGADD
	ldx #3
@colour:
	lda #<WHITE
	sta CGDATA
	lda #>WHITE
	sta CGDATA
	dex
	bne @colour
	ldx #message_values
	stx <next_value
	plx
	ldy #MESSAGE_AT
	jsr text_lines
	ldx #.loword(stamp_text)
	ldy #STAMP_AT
	jsr text_lines
	lda #$04			; Only the text layer
	sta TM
	lda #$0F
	sta INIDISP
	rts

; text_lines: X = a text in bank 0, Y = where in video memory. A line ends with 0, the last one with a second 0. Changes A, X, Y.
text_lines:
	sty VMADDL
@char:
	lda a:0,x
	inx
	cmp #VALUE_HEX
	beq @hex
	bcs @plain
	cmp #VALUE
	bcc @line_end
	jsr value
@plain:
	jsr put_char
	bra @char
@hex:
	jsr value
	pha
	lsr
	lsr
	lsr
	lsr
	jsr put_digit
	pla
	and #$0F
	jsr put_digit
	bra @char
@line_end:
	rep #$21			; Clears carry
	.a16
	tya
	adc #2 * 32
	tay
	sep #$20
	.a8
	lda a:0,x
	bne text_lines
	rts

; put_digit: In: A = 0 to 15: one hexadecimal digit. put_char: In: A = a character of the font. It goes to the next place of the map in video memory. Change A
put_digit:
	cmp #10
	bcc :+
	adc #'A' - '9' - 2		; carry is set
:	adc #'0'
put_char:
	sec
	sbc #' '
	sta VMDATAL
	lda #MESSAGE_ATTR
	sta VMDATAH
	rts

; value: Out: A = the next of message_values. Changes next_value. Keeps X, Y
value:
	phx
	ldx <next_value
	lda a:0,x
	inx
	stx <next_value
	plx
	rts

; stopped_cop, stopped_brk: the vectors of both processors, in native mode. Any widths, D, DB and stack. Never return.
stopped_cop:
	rep #$38
	.a16
	ldy #STOPPED_COP
	bra stopped
stopped_brk:
	rep #$38
	.a16
	ldy #STOPPED_BRK
stopped:
	sep #$20
	.a8
	; Which of the two is this? The SA-1 has the on-chip RAM at $0000 too, the main CPU has its work RAM there
	lda #$55
	sta f:$000000
	cmp f:IRAM
	bne @main
	lda #$AA
	sta f:$000000
	cmp f:IRAM
	bne @main
	; The SA-1 cannot write to the screen: it leaves a note for main_loop and stands still
	tsx				; + 1 the flags, + 2 the address behind the instruction and its second byte, + 4 the bank
	lda f:$000004,x
	sta f:sh_stopped_bank
	rep #$20
	.a16
	lda f:$000002,x
	dec
	dec
	sta f:sh_stopped_at
	sep #$20
	.a8
	tya
	sta f:sh_stopped		; the last one: with it the note is whole
	stp

@main:
	lda #$80
	sta f:INIDISP
	lda #$20
	sta f:CCNT			; the other processor stops as well
	lda #0
	sta f:NMITIMEN
	sta f:HDMAEN
	tsx
	lda f:$000004,x
	sta f:message_values + 3
	rep #$20
	.a16
	lda f:$000002,x
	dec
	dec
	xba				; the upper byte is shown first
	sta f:message_values + 4
	sep #$20
	.a8
	tya
	ldx #.loword(text_main_stopped)
	bra kind_and_show

; sa1_silent, sa1_stopped: main_loop jumps here: the picture says what has happened. In: A8, X16, DB = 0; for sa1_stopped also the SA-1's note in
; sh_stopped, sh_stopped_bank, sh_stopped_at. Never return.
sa1_silent:
	ldy #.loword(text_sa1_silent)
	bra stand_still

sa1_stopped:
	lda sh_stopped_bank
	sta f:message_values + 3
	lda sh_stopped_at + 1
	sta f:message_values + 4
	lda sh_stopped_at
	sta f:message_values + 5
	lda sh_stopped
	ldx #.loword(text_sa1_stopped)
; kind_and_show: A = STOPPED_BRK or STOPPED_COP, X = the text that begins with that word
kind_and_show:
	txy
	ldx #0
	cmp #STOPPED_BRK
	beq :+
	ldx #kind_cop - kind_brk
:	lda f:kind_brk,x
	sta f:message_values
	lda f:kind_brk + 1,x
	sta f:message_values + 1
	lda f:kind_brk + 2,x
	sta f:message_values + 2
; stand_still: shows the text Y and never returns
stand_still:
	sei
	rep #$20
	.a16
	ldx #MAIN_STACK_TOP		; the text's address is in Y: nothing is on the old stack any more
	txs
	lda #0
	tcd
	sep #$20
	.a8
	pha
	plb
	phy
	jsr screen_clear
	ply
	jsr message_show
	bra *

; start_page: which build this is, as long as a button is held. Then the console starts again. In: A8, X16, D = 0, DB = 0, the picture off. Never returns.
start_page:
	ldy #.loword(text_start)
	jsr message_show
@held:
	lda HVBJOY			; one look for each picture
	bmi @held
:	lda HVBJOY
	bpl :-
	lda #1
	sta JOYWR
	stz JOYWR
	ldy #16
	ldx #0
@button:
	lda JOYWR
	lsr
	bcc :+
	inx
:	dey
	bne @button
	txa
	bne @held
	jmp main_reset

.segment "RODATA"
; The last 16 bytes of each megabyte as the main CPU sees them: MARK0 to MARK7 in platform.cfg
mark_places:
	.faraddr $1FFFF0, $3FFFF0, $9FFFF0, $BFFFF0, $DFFFF0, $EFFFF0, $FFFFF0, $CFFFF0
mark_text:
	.byte "CAVE STORY ROM"		; in words. A space and the number follow
MARK_TEXT	= * - mark_text
	.assert MARK_TEXT = 14, error, "the mark as header.s has it"
text_rom:
	.byte "THIS CARTRIDGE'S ROM IS", 0
	.byte "NOT CONNECTED AS IT MUST BE", 0
	.byte "OR TOO SMALL.", 0
	.byte " ", 0
	.byte "MEGABYTE  "
	.repeat ROM_MB, n
	.byte '0' + n, ' '
	.endrepeat
	.byte 0
	.byte "IS THERE  "
	.repeat ROM_MB
	.byte 1, ' '			; the next value
	.endrepeat
	.byte 0
	.byte 0
text_ram:
	.byte "THIS GAME NEEDS A CARTRIDGE", 0
	.byte "WITH AN SA-1 AND 128 KB OF", 0
	.byte "BW-RAM.", 0
	.byte 0
kind_brk:	.byte "BRK"
kind_cop:	.byte "COP"
text_start:
	.byte "CAVE STORY", 0
	.byte " ", 0
	.byte .sprintf("%d MB ROM, 128 KB RAM: RIGHT", ROM_MB), 0
	.byte 0
text_main_stopped:
	.byte "THE GAME HAS STOPPED.", 0
	.byte " ", 0
	.byte "MAIN CPU: ", VALUE, VALUE, VALUE, " AT ", VALUE_HEX, "-", VALUE_HEX, VALUE_HEX, 0
	.byte 0
text_sa1_stopped:
	.byte "THE GAME HAS STOPPED.", 0
	.byte " ", 0
	.byte "SA-1: ", VALUE, VALUE, VALUE, " AT ", VALUE_HEX, "-", VALUE_HEX, VALUE_HEX, 0
	.byte 0
text_sa1_silent:
	.byte "THE CARTRIDGE'S SA-1 CHIP", 0
	.byte "DOES NOT ANSWER.", 0
	.byte 0
