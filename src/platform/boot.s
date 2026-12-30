; Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
;
; Main CPU start-up, run once from ROM: clear the machine, look whether the cartridge is whole, show whose port this is, copy the
; running code to work RAM, start the SA-1, go to main_loop.
; All of it: A8, X16, D = 0, DB = 0 unless a line says otherwise.
.include "platform.inc"
.include "snes.inc"
.import main_loop
.import __WRAMCODE_LOAD__, __WRAMCODE_RUN__, __WRAMCODE_SIZE__
.import sa1_reset, rom_check, ram_check, start_page
.import start_screen : far
.export main_reset, screen_clear, stub_rti, rom_seen

SELECT_PULSE = 3			; the buttons come out of the controller one after the other: B, Y, SELECT, START, ...
BUTTONS	= 16
MARK1_NUMBER	= $3FFFFF		; the last byte of megabyte 1: its number (header.s)
MARK4_NUMBER	= $DFFFFF

.segment "CODE"

; For interrupts that nobody wants: the vectors that the game does not use lead here
stub_rti:
	rti

; DMA from a fixed zero byte. In: X = value for DMAP/BBAD (mode, register), Y = bytes (0 = 65536).
.macro ZERO_FILL mode_reg, count
	ldx #mode_reg
	ldy #count
	jsr zero_fill
.endmacro

; main_reset: entered in emulation mode at power on and reset. Never returns.
main_reset:
	sei
	clc
	xce
	rep #$38
	.a16
	.i16
	ldx #MAIN_STACK_TOP
	txs
	lda #$0000
	tcd
	phk
	plb
	sep #$20
	.a8
	jsr screen_clear

	; ROM: megabytes 7, 4, 5 (the sound), 6 from $C0 on. With the highest bit clear, 0, 1, 2, 3 are always at $00, $20, $80, $A0.
	; Before this nothing may touch $C0-$FF: they show other megabytes until then
	ldx #3
@rom:
	lda a:rom_seen,x
	sta CXB,x
	dex
	bne @rom
	; $C0-$CF last. Whoever takes the highest bit as always set (Snes9x 1.53 and older) shows megabyte 4 at $20, too, and would now take this
	; bank away from under our feet: there the register stays as it is, and rom_check says what is wrong
	lda f:MARK4_NUMBER
	cmp f:MARK1_NUMBER
	beq :+
	lda a:rom_seen
	sta CXB
:
	; Is the cartridge as the game needs it? Both show a message when not, and do not come back
	jsr rom_check
	jsr ram_check
	; SELECT alone held: a page says which build this is. It comes back to main_reset when the button is let go
	lda #1
	sta JOYWR			; the controller keeps what is held now
	stz JOYWR
	ldy #BUTTONS
	ldx #0
@button:
	lda JOYWR
	lsr
	bcc :+
	inx				; how many are held
	cpy #BUTTONS + 1 - SELECT_PULSE
	beq :+
	ldx #BUTTONS			; another one than SELECT: too many
:	dey
	bne @button
	dex
	bne :+
	jmp start_page
:
	jsl start_screen		; whose port and whose game this is
	; Vertical blank handler and main loop to work RAM
	rep #$20
	.a16
	ldx #.loword(__WRAMCODE_LOAD__)
	ldy #.loword(__WRAMCODE_RUN__)
	lda #__WRAMCODE_SIZE__ - 1
	mvn #0, #0
	; (both banks are 0: work RAM $0000-$1FFF is also visible there)

	; Clear the shared block while the SA-1 is held. The main CPU may write only that I-RAM page.
	sep #$20
	.a8
	lda #$02
	sta SIWP
	ldx #$00FF
@shared:
	stz $3100,x
	dex
	bpl @shared

	; BW-RAM: the main CPU's window shows the frame packets.
	lda #PACKET_A >> 13
	sta BMAPS
	; The chip protects the saved games while both SBWE and the SA-1's CBWE are 0: only save.s changes that
	stz SBWE
	lda #SAVE_PROTECT
	sta BWPA
	stz SIE				; the SA-1 never interrupts the main CPU
	lda #$A0
	sta SIC

	; The settings with which the DMA channels begin. vblank.s relies on channel 0 and 2 having these: whoever sets them up otherwise puts them
	; back. Channel 1 it sets up itself before each use. The game's colour part gives channels 3 and 4 other ones where a room needs them (src/colour/colour_main.s)
	rep #$20
	.a16
	lda #DMAREGS
	tcd
	ldx #$1801			; channel 0: words to VRAM
	stx <DMAP0
	ldx #$0400			; channel 1: bytes to the sprite table, from the packet window
	stx <DMAP1
	ldx #$2200			; channel 2: bytes to the colours, for the colour effects
	stx <DMAP2
	ldx #$2C00			; HDMA channel 3: a byte to TM
	stx <DMAP3
	ldx #$1103			; HDMA channel 4: two bytes each to BG3HOFS and BG3VOFS
	stx <DMAP4
	sep #$20
	.a8
	ldx #0				; Whoever uses channel 2 (the colours) finds its size 0, as after a transfer
	stx <DAS2L
	stz <A1B1
	stz <A1B3			; Their tables come from the packet window, bank 0
	stz <A1B4
	stz WMADDH			; Work RAM jobs go to bank $7E: see run_jobs

	ldx #.loword(sa1_reset)
	stx CRV
	ldx #.loword(stub_rti)
	stx CNV
	stx CIV
	stz CCNT			; release the SA-1
	jml main_loop

; rom_seen: which megabyte is seen from $C0, $D0, $E0 and $F0 on. The build compares this with the header and the linker's map (src/join/rom.py)
rom_seen:
	.byte 7, 4, 5, 6

; screen_clear: everything off, the SA-1 too; the picture's registers and memories empty, the layers as the game has them. A8, X16, D = 0, DB = 0. Changes A, X, Y.
screen_clear:
	lda #$80
	sta INIDISP
	stz NMITIMEN
	stz HDMAEN
	stz $420D			; $80-$FF banks are slow on this cartridge anyway
	lda #$20
	sta CCNT			; hold the SA-1 in reset, also after the reset button

	; Picture registers $2101-$2133 to zero; the scroll registers take two writes
	ldx #$0032
@ppu:
	stz $2101,x
	stz $2101,x
	dex
	bpl @ppu

	; VRAM, colours and sprite table to zero
	lda #$80
	sta VMAIN
	ldx #$0000
	stx VMADDL
	ZERO_FILL $1809, $0000
	ZERO_FILL $2208, $0200
	ZERO_FILL $0408, $0220

	; Layers: mode 1, BG1 with 16x16 tiles, BG3 in front of everything
	lda #$19
	sta BGMODE
	lda #>VRAM_BG1_MAP
	sta BG1SC
	lda #>VRAM_BG2_MAP
	sta BG2SC
	lda #>VRAM_BG3_MAP | 2		; two screens high
	sta BG3SC
	lda #(VRAM_BG1_CHR >> 12) | (VRAM_BG2_CHR >> 12 << 4)
	sta BG12NBA
	lda #VRAM_BG3_CHR >> 12
	sta BG34NBA
	lda #VRAM_OBJ_CHR >> 13		; sprites are 8x8 and 16x16
	sta OBSEL
	lda #LAYERS_ALL
	sta TM
	rts

; zero_fill: near. In: X, Y as ZERO_FILL has them. Uses DMA channel 7; A8, X16. Changes A, X.
.a8
.i16
zero_fill:
	stx $4370
	ldx #.loword(@zero)
	stx $4372
	stz $4374
	sty $4375
	lda #$80
	sta MDMAEN
	rts
@zero:
	.word 0
