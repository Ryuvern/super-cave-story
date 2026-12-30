; Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
;
; Small pictures of the screens are packed in the ROM (convert/lz.py) and copied out here in the frame that sends them.
; The packed bytes lie in the bank of this routine. Block moves do the work: 7 cycles a byte and about 90 for each command, so 1,728 bytes of SUPER take 35,000 cycles at most.
; The rule for registers, D and DB stands at the head of menu.inc.
.include "menu.inc"
.export unpack_free : far

BANK	= ^FREE_MEMORY

.segment "PACKED"
.a16
.i16

; unpack_free: into bank $41, where a screen without a room has the memory of the walls (FREE_MEMORY). Ends in RTL.
; In:      X = the packed picture, in the bank of this routine; Y = where to.
; Out:     Y = behind what was unpacked, so several pictures can follow one another.
; Changes: A, X, u_j, u_k.
;
; A packed picture is a row of commands: 1 to $7F = so many bytes follow as they are; $80 to $BF = copy (command - $80) + 3 bytes from 1 to 256 bytes
; further back in what is unpacked already (one byte tells the way); $C0 to $FF = (command - $C0) + 4 bytes with a way of two bytes; 0 = the end.
unpack_free:
	phb
@next:
	lda f:unpack_free & $FF0000,x
	inx
	and #$00FF
	beq @done
	cmp #$80
	bcs @back
	dec
	mvn #^unpack_free, #BANK	; as they are. It leaves DB at the second one
	bra @next
@back:
	cmp #$C0
	bcs @far_back
	sbc #$80 - 3			; length - 1; carry is clear, so one more is taken away
	sta <u_k
	lda f:unpack_free & $FF0000,x
	inx
	ora #$FF00			; the way less 1, turned round: Y - way
	eor #$00FF
	bra @copy
@far_back:
	sbc #$C0 - 3			; carry is set
	sta <u_k
	lda f:unpack_free & $FF0000,x
	inx
	inx
	eor #$FFFF
@copy:
	phx
	sty <u_j
	clc
	adc <u_j
	tax
	lda <u_k
	; A = length - 1, X = from, Y = to. When the two overlap the copied bytes repeat, as the packer wants it
	mvn #BANK, #BANK
	plx
	bra @next
@done:
	plb
	rtl
