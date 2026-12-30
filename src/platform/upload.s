; Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
;
; Upload list of a frame packet: what the main CPU copies to VRAM and colour RAM in the next vertical blank.
; All routines: SA-1, A16, X16, D = $3000, DB = 0.
.include "platform.inc"
.export screen_bright, screen_wanted
.export upload_begin
.export up_left, up_next, up_end

.segment "PLATDP"
up_src:		.res 2			; arguments of upload: source address,
up_bank:	.res 1			;   its bank,
		.res 1			;   (kind, filled in from A)
up_dest:	.res 2			;   VRAM word address or colour number,
up_size:	.res 2			;   bytes
up_next:	.res 2			; list position, offset in bank $40
up_end:		.res 2			; the end of the list
up_left:	.res 2			; budget left
arena_next:	.res 2

.segment "PLATRAM"
screen_bright:	.res 2			; INIDISP value of this packet
screen_wanted:	.res 2			; ... and of the next one, see screen_set

.assert up_size = up_src + JOB_SIZE, error, "upload arguments must have the layout of a job"

.segment "CODE"
.a16
.i16

; upload_begin: empty the list and refill the budget. Changes A, X.
upload_begin:
	lda <pkt_base
	clc
	adc #PKT_ARENA
	sta <arena_next
	lda <pkt_base
	adc #PKT_JOBLIST
	sta <up_next
	adc #PKT_FX - PKT_JOBLIST
	sta <up_end
	ldx screen_wanted
	stx screen_bright
	lda #VBLANK_BYTES - OAM_BYTES - COLOUR_COST
	cpx #$0080
	bcc :+
	lda #BLANKED_BYTES
:
	sta <up_left
	rts

; screen_set: brightness 0-15, or $80 to keep the screen dark. A dark packet may carry BLANKED_BYTES:
; set $80 first, then load a room; set 15 again in a later frame.
; Takes effect with this packet, except that a dark packet which already carries more than a vertical blank
; can move stays dark, and the brightness follows with the next one.
; In: A. Changes A.
screen_set:
	sta screen_wanted
	cmp #$0080
	lda screen_bright
	bcs @dark
	cmp #$0080
	bcc @apply			; was not dark
	lda <up_left
	sbc #BLANKED_BYTES - (VBLANK_BYTES - OAM_BYTES - COLOUR_COST)		; carry is set
	bcc @later
	bra @budget
@dark:
	cmp #$0080
	bcs @apply			; was dark already
	lda <up_left
	adc #BLANKED_BYTES - (VBLANK_BYTES - OAM_BYTES - COLOUR_COST)		; carry is clear
@budget:
	sta <up_left
@apply:
	lda screen_wanted
	sta screen_bright
@later:
	rts

; upload: add one job. The source must stay unchanged until the packet has been shown: ROM, BW-RAM that
; nobody rewrites, or space from arena_take.
; In: up_src, up_bank, up_dest, up_size; A = kind (UP_...). Out: carry set = refused, nothing was added.
; An upload of no bytes does nothing, with carry clear: as a job it would send 65,536 bytes, which is what a transfer
; of length 0 means to the main CPU. Any size above the budget is refused, also one near 65,536.
; Changes A, X. Keeps the arguments, so a caller can add to them for the next job.
.macro UPLOAD back
	.local other, none, refuse
	ldx <up_next			; what is written there counts only when up_next has moved on
	cpx <up_end
	bcs refuse			; list full
	sep #$20
	.a8
	sta <up_bank + 1
	rep #$20
	.a16
	lda <up_bank
	sta f:BWRAM + JOB_BANK,x
	.assert JOB_KIND = JOB_BANK + 1, error
	bpl other			; bit 7 of the kind: to video memory
	UPLOAD_REST VRAM_COST, none, refuse
none:
	clc
	back
refuse:
	lda <up_size
	beq none			; no bytes need no place in a full list either
	inc sh_refused
	sec
	back
other:
	UPLOAD_REST JOB_COST, none, refuse
	clc
	back
.endmacro
; UPLOAD_REST: the job at X but for its bank and kind, when there is room for its bytes and for cost
.macro UPLOAD_REST cost, none, refuse
	lda <up_src
	sta f:BWRAM + JOB_SRC,x
	lda <up_dest
	sta f:BWRAM + JOB_DEST,x
	lda <up_size
	beq none
	sta f:BWRAM + JOB_SIZE,x
	lda <up_left			; less the size, then less the cost of a job: the sum of both could pass $FFFF
	sec
	sbc <up_size
	bcc refuse
	sbc #cost			; carry is set
	bcc refuse
	sta <up_left
	txa
	adc #JOB_BYTES - 1		; carry is set
	sta <up_next
.endmacro
upload:
	UPLOAD rts

; upload_end: write the list's length and the line before which it has to begin, and keep the statistics. Changes A, X.
.export upload_end
upload_end:
	lda <up_next
	sec
	sbc <pkt_base
	sbc #PKT_JOBLIST
	ldx <pkt_base
	sta f:BWRAM + PKT_JOBS,x
	lda screen_bright
	cmp #$0080
	bcs @dark
	lda #VBLANK_BYTES
	sbc <up_left			; carry is clear: one byte less, put back below
	inc
	sta sh_up_bytes
	cmp sh_up_max
	bcc :+
	sta sh_up_max
:	; What it leaves of the budget is time in which the main CPU may still wait for it: 170.5 bytes a line, here 170.7 and a line less
	lda <up_left
	xba
	and #$00FF
	sta <up_end			; the list is finished
	asl
	adc <up_end			; carry is clear
	lsr
	clc
	adc #VBLANK_LAST - 1
	cmp #VBLANK_LAST
	bcs @last
@dark:
	lda #VBLANK_LAST
@last:
	sta f:BWRAM + PKT_LAST,x
	rts

; arena_take: take space in the packet for data a job will send.
; In: A = bytes. Out: X = its offset in bank $40; carry set = no room, X unchanged. Changes A.
arena_take:
	clc
	adc <arena_next
	pha
	sec
	sbc <pkt_base
	cmp #PKT_LINES + 1
	pla
	bcs @full
	ldx <arena_next
	sta <arena_next
	clc
@full:
	rts

fupload:	UPLOAD rtl
farena_take:	jsr arena_take
		rtl
fscreen_set:	jsr screen_set
		rtl
