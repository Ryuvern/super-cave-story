; Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
;
; Cartridge header and vectors, at $00:FFB0 (ROM offset $7FB0), and the eight bytes before it.
.include "platform.inc"
.import main_reset, stub_rti, stopped_brk, stopped_cop

.export fxpak_key, stamp_text

STAMP_BYTES	= 32			; stamp.py knows it, too

; Which build this is: src/join/build.sh gives the id of the build and its date as hexadecimal numbers that read like them (src/join/stamp.py). STAMP_CHANGED = 1:
; the sources were changed since that build. STAMP_NAME_A and _B: the name of a version, up to eight letters that stand in the message in place of the date.
.ifdef STAMP_COMMIT
	.if STAMP_CHANGED
	.define STAMP_SIGN "+"
	.define STAMP_PLUS "+"
	.else
	.define STAMP_SIGN " "
	.define STAMP_PLUS ""
	.endif
	.define STAMP_TITLE .sprintf("%04X%s%05X", STAMP_DATE & $FFFF, STAMP_SIGN, STAMP_COMMIT >> 12)
	.ifdef STAMP_NAME_A
	.define STAMP_TEXT .sprintf("%08X%s %c%c%c%c%c%c%c%c", STAMP_COMMIT, STAMP_PLUS, STAMP_NAME_A >> 24, (STAMP_NAME_A >> 16) & $FF, (STAMP_NAME_A >> 8) & $FF, STAMP_NAME_A & $FF, STAMP_NAME_B >> 24, (STAMP_NAME_B >> 16) & $FF, (STAMP_NAME_B >> 8) & $FF, STAMP_NAME_B & $FF)
	.else
	.define STAMP_TEXT .sprintf("%08X%s OF %04X-%02X-%02X", STAMP_COMMIT, STAMP_PLUS, STAMP_DATE >> 16, (STAMP_DATE >> 8) & $FF, STAMP_DATE & $FF)
	.endif
.else
	.define STAMP_TITLE "NO NUMBER "
	.define STAMP_TEXT "WITHOUT A NUMBER"
.endif

; Free for a key: four bytes and their opposites, so that the checksum stays right. src/join/finish.sh writes one, the
; FXPak key.
.segment "KEY"
fxpak_key:
	.byte $00, $00, $00, $00, $FF, $FF, $FF, $FF

.segment "HEADER"
	.byte "00"			; maker
	.byte "CSNE"			; game code
	.res 7, 0
	.byte 0				; expansion RAM
	.byte 0, 0
	.byte "CAVE STORY ", STAMP_TITLE	; 21 characters: month and day, and the first five digits of the id
	.assert * = $FFD5, error, "the header's title has 21 characters"
	.byte $23			; map mode: SA-1
	.byte $35			; ROM + SA-1 + RAM + battery
	.byte $0D			; 8 MB ROM
	.byte $07			; 128 KB BW-RAM
	.byte $01			; North America, NTSC
	.byte $33			; the extended header above is valid
	.byte $00			; version
	.word $FFFF, $0000		; checksum pair, filled in by tools/convert/fix_checksum.py

	; Native vectors: COP, BRK, ABORT, NMI, none, IRQ. The main CPU's NMI and IRQ vectors are replaced by SNV and SIV while the SA-1 runs, and the SA-1 has
	; its own three; COP and BRK are the same two for both processors. The game has neither: they are what a processor finds that runs wild.
	.res 4, 0
	.addr stopped_cop, stopped_brk, stub_rti, stub_rti, stub_rti, stub_rti
	; Emulation vectors
	.res 4, 0
	.addr stub_rti, stub_rti, stub_rti, stub_rti, main_reset, stub_rti

; The mark at the end of each megabyte: rom_check (ramcheck.s) looks for it at the start. All of the lower address lines are 1 there, so that one
; that is not connected is noticed too.
.macro MARK number
	.segment .sprintf("MARK%d", number)
	.byte "CAVE STORY ROM ", '0' + number
.endmacro
.repeat ROM_MB, n
	MARK n
.endrepeat

.segment "RODATA"
stamp_text:				; at the bottom of every message (ramcheck.s). Always so many bytes: which build it is moves nothing else
	.byte "BUILD ", STAMP_TEXT, 0, 0
	.res STAMP_BYTES - (* - stamp_text), 0
