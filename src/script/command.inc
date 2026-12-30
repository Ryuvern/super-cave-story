; Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
;
; For the files that hold commands. A command begins with Y = its own address in the script bank, whose first byte is its number.
; It ends the turn with RTL, or goes on with NEXT or NEXT_BY.
.include "../engine/things.inc"
PAGE_HEAD	= 95			; the page of the scripts that all rooms share

; NUMBER at: the word at that place of the command. BYTE_NUMBER: the byte. Out: A, X = the command's address. Keep Y.
.macro NUMBER at
	tyx
	lda f:DATA_SCRIPTS + at,x
.endmacro
.macro BYTE_NUMBER at
	NUMBER at
	and #$00FF
.endmacro

; ADVANCE bytes: script_at behind this command. Changes A. Before anything that changes Y.
.macro ADVANCE bytes
	tya
	clc
	adc #bytes
	sta script_at
.endmacro
; INY_AT: the same for a command of one byte. Keeps A.
.macro INY_AT
	iny
	sty script_at
.endmacro

; NEXT: the turn goes on with the command at script_at
.macro NEXT
	jmp script_next
.endmacro
; NEXT_BY bytes: ADVANCE and NEXT, faster. Y must still be the command's address
.macro NEXT_BY bytes
	tya
	clc
	adc #bytes
	sta script_at
	tax
	jmp script_command
.endmacro

s_a		= u_a			; scratch of the interface, which nobody needs from one call to the next
; FLAG_PLACE: a bit in a list of flags. In: A = number. Out: X = byte, s_a = bit. Changes A. Keeps Y.
.macro FLAG_PLACE
	pha
	and #7
	asl
	tax
	lda f:flag_bits,x
	sta <s_a
	pla
	lsr
	lsr
	lsr
	tax
.endmacro
