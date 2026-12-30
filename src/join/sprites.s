; Cave Story for the SNES, by Ryuvern, 2027. Licence: GPLv3, see LICENCES.md
;
; The end of a packet's sprite table when two fill it: the interface (and whoever else uses the platform's sprite16 and sprite8) from entry 0
; up, in front of everything, and the drawing from entry 127 down. The platform's own (sprites_end_alone, src/platform/sprites.s) knows only the
; first way, and nothing calls it.
;	- the drawing's line manager counts the upper end only. So draw_end brings the interface's sprites there, unless all sprites together are too few
;	  for a line
;	- entries at the lower end that an earlier use of this packet filled and this frame did not are hidden, up to the drawing's first
;	- in a frame without the drawing (a screen of the interface) the drawing's entries are hidden: an open screen draws what it wants
;	  to keep of the room's sprites itself, from the lower end. Then the drawing's line manager counts the whole table: nobody else does, and on a line with
;	  too much the picture chip leaves out what comes first, which is the screen's own (the map of room 39 would lose its right edge)
;	- the two bits of each entry of the lower end (size, ninth bit of x) go from the platform's copy into the packet's table, which
;	  the drawing fills for all 128 at draw_begin. front_bits does that; draw_begin in src/join/draw.s also calls it, so that draw_end finds
;	  their real size
; All: SA-1, A16, X16, D = $3000, DB = 0.
.include "lines.inc"
.import draw_front, draw_end_table, lines_table
.import KEPT_FRAME : far
.export sprites_end, ffront_bits : far, drawn : far, draw_end

HIGH_TABLE	= ENTRIES * 4		; the packet's table of bits, behind the 128 entries
PACKETS_BLOCK	= 1			; both packets in the window (draw.inc, main.inc)

.segment "BWREST" : far
front_end:	.res 4			; for each packet: where the lower end's entries ended at its last use
drawn:		.res 2			; not 0: the drawing has filled the upper end in this frame (src/join/draw.s, draw_begin)

.segment "CODE"
.a16
.i16
; Nothing calls this: the drawing has its own line manager (src/sprites/lines.s).
lines_manage:
	rtl
; draw_end: far. What the main program calls behind the last sprite of the game: the interface's go to the end of the drawing's, then the drawing's own draw_end
; (build.sh names it draw_end_table). Any D, for src/sprites has its own; DB = 0. Changes A, X, Y.
draw_end:
	lda a:oam_next
	sec
	sbc a:pkt_base
	lsr a
	lsr a
	jsl draw_front
	tay
	bne :+
	lda a:pkt_base			; nothing is at the lower end any more: for sprites_end
	sta a:oam_next
:	jml draw_end_table

; sprites_end: near, D = $3000. The platform calls it when the packet is finished (sa1.s): of the table's 128
; entries nothing is seen but what this frame has filled.
; Changes A, X, Y, pl_tmp, front_end, drawn, sh_sprites; in a screen's frame KEPT_FRAME and the window, too
sprites_end:
	ldx <pkt_base
	lda f:drawn
	bne @drawn
	jsr drawing_away		; a screen had this frame: what it wants to see of the room's sprites it has drawn itself (freeze)
	jsr table_ready
	lda <oam_next
	sec
	sbc <pkt_base
	cmp #(LINE_PIECES / 2 + 1) * 4
	bcc @few			; so few can never be too many for a line
	lda #PACKETS_BLOCK
	sta WINDOW_BLOCK
	lda f:KEPT_FRAME		; goes up by one for each picture; draw_begin does it in the game's frames
	inc a
	sta f:KEPT_FRAME
	tay
	ldx <pkt_base
	lda #0				; from the first entry on
	jsl lines_table
@few:
	rts
@drawn:
	lda #0
	sta f:drawn
; table_ready: near. The entries between the two ends are hidden, as far as this packet's last use had filled them, and the lower end's bits are written.
; In: D = $3000. Changes A, X, Y, pl_tmp, front_end, sh_sprites
table_ready:
	ldx <pkt_base
	lda f:BWRAM + PKT_OAM_USED,x	; the drawing's bytes, at the upper end
	eor #$FFFF
	sec
	adc #HIGH_TABLE
	clc
	adc <pkt_base
	sta <pl_tmp			; its first entry
	txa
	xba
	lsr a
	lsr a
	lsr a
	and #2
	tax				; 0 or 2: the packet
	lda f:front_end,x
	cmp <pl_tmp
	bcc :+
	lda <pl_tmp
:	sta <pl_tmp			; hide below this
	lda <oam_next
	sta f:front_end,x
	tax
	sec
	sbc <pkt_base
	lsr a
	lsr a
	sta sh_sprites			; those of the lower end only: the numbers on the screen
	lda #HIDDEN_Y << 8
	bra @test
@hide:
	sta f:BWRAM,x
	inx
	inx
	inx
	inx
@test:
	cpx <pl_tmp
	bcc @hide
	; ... and their bits

; front_bits: near; ffront_bits: far. The bits of the entries below oam_next go into the packet's table. Any D:
; draw_begin calls it with the sprites' page. Changes A, X, Y.
front_bits:
	lda a:oam_next
	sec
	sbc a:pkt_base
	beq @none
	lsr a
	lsr a				; entries
	pha
	lsr a
	lsr a
	and #$FFFE			; 2 * whole words of eight
	sta a:pl_tmp
	lda a:pkt_base
	clc
	adc #HIGH_TABLE
	tax
	ldy #0
	bra @whole_test
@whole:
	lda a:oam_high,y
	sta f:BWRAM,x
	inx
	inx
	iny
	iny
@whole_test:
	cpy a:pl_tmp
	bcc @whole
	pla
	and #7
	beq @none
	asl a
	phx
	tax
	lda f:low_bits,x
	plx
	sta a:pl_tmp			; the bits of the entries that are ours in this word
	eor #$FFFF
	and f:BWRAM,x
	sta f:BWRAM,x
	lda a:oam_high,y
	and a:pl_tmp
	ora f:BWRAM,x
	sta f:BWRAM,x
@none:
	rts
; drawing_away: near, D = $3000. Hide the drawing's entries of this packet, but none that the screen has filled now. In: X = pkt_base. Changes A, X, pl_tmp.
drawing_away:
	lda f:BWRAM + PKT_OAM_USED,x
	beq @none
	eor #$FFFF
	sec
	adc #HIGH_TABLE
	clc
	adc <pkt_base
	cmp <oam_next
	bcs :+
	lda <oam_next
:	sta <pl_tmp			; its first entry
	lda #0
	sta f:BWRAM + PKT_OAM_USED,x
	txa
	clc
	adc #HIGH_TABLE
	tax
	bra @test
@hide:
	dex
	dex
	dex
	dex
	lda #HIDDEN_Y << 8
	sta f:BWRAM,x
@test:
	cpx <pl_tmp
	bne @hide
@none:
	rts

low_bits:	.word $0000, $0003, $000F, $003F, $00FF, $03FF, $0FFF, $3FFF

ffront_bits:
	jsr front_bits
	rtl
