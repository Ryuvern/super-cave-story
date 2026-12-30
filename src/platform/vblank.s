; Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
;
; The main CPU's code while the game runs: the loop in which it waits, and the handler of the vertical blank, which shows a packet
; and releases the SA-1.
; Main CPU everywhere: A 8 bits, X, Y 16 bits, D = $4300 (DMAREGS), DB = 0, unless a line says otherwise. On the way through the handler X is the window
; address of the packet.
; Reading the ROM would slow the SA-1. Work RAM is full, so what runs once or seldom stays in the ROM: the beginning of main_loop, climb, look_first.
; Apart from these, from what a transfer sends and from the sound's own reading between the interrupts: the code is copied to work
; RAM ($00:1000) at start-up, and the SA-1 supplies the NMI vector, so the main CPU never touches ROM.
.include "platform.inc"
.include "snes.inc"
.include "fx.inc"
.import sa1_silent, sa1_stopped		; ramcheck.s
.import colour_none			; colour_main.s
.include "sound.inc"
.export main_loop, vblank_nmi
.import colour_start, colour_vblank, colour_prime
.export line_irq			; the interrupt on lines of the picture, below

LINES_PER_FRAME = 262
FIRST_ANSWER	= 240			; pictures that the SA-1 has for its first packet, 4 seconds. It needs 5

; End of the job list: a word that only HDMA uses, and channel 0 never does any. Read faster than work RAM. D = $4300
JOBS_END	= A2A0L

.segment "WRAMCODE"

shown_bright:	.byte $80	; PKT_BRIGHT of the packet on the screen: bit 7 = dark
frame_due:	.byte 0		; not 0: a vertical blank has begun since the loop looked last
look_made:	.byte 0		; sh_look for the next packet
line_at:	.word lines_none	; the line on which the next interrupt of this frame comes: its place in the lists behind line_irq

; main_loop: waits for the SA-1's first packet, turns the interrupts and the reading of the controllers on, then goes to main_sleeps for good.
; In: A8, X16, D = DMAREGS, DB = 0, the channels as boot.s sets them. Never returns. (Work RAM is full: what runs once stays in the ROM.)
.segment "CODE"
main_loop:
	.a8
	.i16
	jsl fade_begins			; the first scene comes up out of the dark
	jsr colour_start
	jsr sound_clear			; before the first interrupt: that one takes a packet already
	ldx #FIRST_ANSWER * 2
	ldy HVBJOY
@first:
	lda sh_packet_ready
	bne @answer
	lda sh_stopped
	bne @stopped
	tya				; the vertical blank's bit turns round twice for each picture
	eor HVBJOY
	bpl @first
	ldy HVBJOY
	dex
	bne @first
	jml sa1_silent
@stopped:
	jml sa1_stopped
@answer:
	ldx #CLOCK_LINE_1
	stx VTIME
	lda #$A1			; vertical blank, controllers, and an interrupt on the line in VTIME
	sta NMITIMEN
	cli
	jsr sound_boot
	jmp main_sleeps
.segment "WRAMCODE"
; main_sleeps: the time between two vertical blanks: nothing, until the handler has run; then a look whether
; the SA-1 still runs, and a turn for the sound (src/sound/own/main.s)
main_sleeps:
	lda frame_due			; in work RAM, without WAI: line_irq would wake it, too
	beq main_sleeps
	stz frame_due
	lda sh_stopped
	bne @stops			; it stands still, and no packet will come any more
	jsr sound_main			; may take longer than a frame: it loads songs
	bra main_sleeps
@stops:
	jml sa1_stopped

; READ_LINE target: store the current scanline in a word. A8.
.macro READ_LINE target
	lda SLHV
	lda STAT78
	lda OPVCT
	sta target
	lda OPVCT
	and #1
	sta target + 1
.endmacro

; SCROLL reg, field: write a 16-bit packet field to a scroll register. A8, X = packet.
.macro SCROLL reg, field
	lda a:field,x
	sta reg
	lda a:field + 1,x
	sta reg
.endmacro

; vblank_waited: a packet is taken that came after the vertical blank had begun. Counts it in sh_waited. Changes Y.
vblank_waited:
	ldy sh_waited
	iny
	sty sh_waited
	rts

; line_irq: comes on some lines of a frame, and never does more than a line's work. Any widths, D, DB.
; - The clock of a frame, three times: the SA-1 cannot read one that every emulator has, so the main CPU tells it when each of the limits has passed. About 70 of its cycles.
; - The original's looks at the fire button, 50 a second, in four of six frames: a look 52.4 lines after that of the last vertical blank, then 104.8, 157.2 and 209.6. The fifth
;   is the next automatic reading itself. By hand, with the automatic reading's own pauses, for controllers without a cable that are slower than a chip. The controller sends its
;   buttons in a fixed order, B first and R last, and the player's layout says which one shoots (sh_fire_at): 0.6 lines to B, 0.8 to Y, 3.1 to X, 3.3 to L.
;   Never while the automatic reading runs: it would shift the buttons
line_irq:
	rep #$10
	.i16
	sep #$20
	.a8
	pha
	phx
	phb
	phk
	plb
	lda TIMEUP
	ldx line_at
	lda a:0,x
	lsr
	bcs @look			; an odd line
	inc sh_clock
@next:
	inx
	stx line_at
	lda a:0,x
	sta VTIME
	cmp #NO_LINE
	lda #0
	rol
	sta VTIME + 1
	plb
	plx
	pla
	rti
@look:
	lda HVBJOY
	bmi @next			; a long upload into a dark picture has kept us waiting: the automatic reading has begun ...
	lda SLHV
	lda STAT78
	lda OPVCT
	cmp #LOOK_LAST + 1
	bcs @next			; ... or would, before the last button is here
	lda #1
	sta JOYWR
	jsr @wait
	stz JOYWR
	jsr @wait
	ldx sh_fire_at
	beq @its
:	lda JOYWR			; the buttons before it
	jsr @wait
	dex
	bne :-
@its:
	lda JOYWR
	and #$01
	ora #$80
	sta look_made
	ldx line_at
	bra @next
@wait:					; about 15 microseconds with the way here and back
	lda #5
:	dec
	bne :-
	rts

; The lines of a frame, in order: the clock's are even, and on an odd one is a look at the button. A list ends with NO_LINE: that and 256 is a line that no picture has
NO_LINE		= $FF
LOOK_LAST	= 218			; the last line on which a look may begin: the automatic reading comes on line 225
.export lines_none, lines_look_1, lines_look_2, lines_look_3, lines_look_4
lines_look_1:	.byte 15
lines_none:	.byte CLOCK_LINE_1, CLOCK_LINE_2, CLOCK_LINE_3, NO_LINE
lines_look_2:	.byte 67, CLOCK_LINE_1, CLOCK_LINE_2, CLOCK_LINE_3, NO_LINE
lines_look_3:	.byte CLOCK_LINE_1, CLOCK_LINE_2, 121, CLOCK_LINE_3, NO_LINE
lines_look_4:	.byte CLOCK_LINE_1, CLOCK_LINE_2, CLOCK_LINE_3, 173, NO_LINE
.assert (CLOCK_LINE_1 | CLOCK_LINE_2 | CLOCK_LINE_3) & 1 = 0 && CLOCK_LINE_2 < 120 && CLOCK_LINE_3 > 123 && CLOCK_LINE_3 < 172, error, "the clock's lines and the looks'"

; vblank_nmi: one per frame. When a packet is ready: show it whole and release the SA-1. When not: leave
; the picture as it is and, unless it is dark, count the lag. Saves every register.
; The order at @take: the sprites' table, the controllers, the SA-1's release, the packet's uploads, then the registers:
; scroll, layers and colour effects first, then brightness and HDMA. A dark packet turns the screen dark before all of that.
; The picture chip takes sprites and uploads only while it draws nothing, and the SA-1's release comes as early as the reading of the controllers allows.
vblank_nmi:
	rep #$38
	.a16
	.i16
	pha
	phx
	phy
	phd
	phb
	phk
	plb
	lda #DMAREGS
	tcd
	inc sh_vblanks
	sep #$20
	.a8
	lda RDNMI
	sta frame_due			; bit 7 is set
	lda STAT77
	and #$C0
	sta sh_over
	READ_LINE sh_vbl_start
	; Transfers must be over before HDMA starts at line 0. A handler that begins late leaves the packet for the next frame.
	ldy sh_vbl_start
	cpy #VBLANK_FIRST
	bcc @late
	cpy #VBLANK_LAST + 1
	bcs @old
@at_look:				; start_fade.inc writes here, and at the next two of these
	lda sh_packet_ready
	bne @take
	; It is late. Most packets carry far less than the vertical blank holds: so it is waited for as long as there is time for what it carries. The SA-1
	; then begins the next frame so much later, and has to save that there
	lda shown_bright
	bmi @old			; the room is loaded in the dark: that takes frames
@wait:
	READ_LINE sh_vbl_start
	ldy sh_vbl_start
	lda sh_packet_ready
	bne @came
	cpy #VBLANK_WAITS + 1
	bcc @wait
	bra @old
@came:
	xba
	lda #0
	tax
	lda sh_vbl_start		; it is below 256
	cmp a:PKT_LAST,x
	bcs @old
	jsr vblank_waited
	lda sh_packet_ready
	bra @take
@old:
	cpy #VBLANK_PRIME + 1
	bcs @late
	jsr colour_prime		; the old picture again: its first lines need their colours back
@late:
	lda shown_bright		; A dark picture can not stutter: a room load is not lag
	bmi :+
	ldx sh_lag
	inx
	stx sh_lag
:
	jsr climb
	jmp @done

@take:	; X = window address of the packet
	xba
	lda #0
	tax
	lda a:PKT_BRIGHT,x		; a dark packet goes dark before its long transfers
	sta shown_bright
	cmp #SLOW
	bcc @at_once
	jsr slow_part
	bcc :+
	jsr climb
	jmp @done			; the rest in the next one
@at_once:
	ora #0
	bpl :+
	sta INIDISP
	stz HDMAEN			; ... and they run into the picture, where HDMA would disturb them
:
	; Sprite table first: when it is done the controllers have been read too
	stx <A1T1L
	ldy #$0400		; the picture before may have had it for layer 2's places
	sty <DMAP1
	ldy #OAM_BYTES
	sty <DAS1L
	ldy #0
	sty OAMADDL
	lda #$02
	sta MDMAEN
@pads:
	lda HVBJOY
	lsr
	bcs @pads
	ldy JOY1L
@at_pad:
	sty sh_pad
	ldy JOY2L
	sty sh_pad2

	; Release the SA-1: from here on it fills the other packet
	lda look_made
	sta sh_look
	stz look_made
	ldy a:PKT_LOOKS,x
	sty line_at
	lda a:0,y
	sta VTIME
	stz VTIME + 1
	stz sh_clock
	stz sh_packet_ready
	inc sh_frame_go

	lda a:PKT_BRIGHT,x
	cmp #SLOW
	bcs @scroll			; they are through
	ldy a:PKT_JOBS,x
	beq @scroll
	phx
	rep #$21			; clears carry
	.a16
	txa
	adc #PKT_JOBLIST
	tax
	adc a:PKT_JOBS - PKT_JOBLIST,x	; the packet ends below $8000
	dec
	sta <JOBS_END
	sep #$20
	.a8
	jsr run_jobs
	plx

@scroll:
	SCROLL BG1HOFS, PKT_SCROLL
	SCROLL BG1VOFS, PKT_SCROLL + 2
	SCROLL BG2HOFS, PKT_SCROLL + 4
	SCROLL BG2VOFS, PKT_SCROLL + 6
	SCROLL BG3HOFS, PKT_SCROLL + 8
	SCROLL BG3VOFS, PKT_SCROLL + 10
	ldy a:PKT_HDMA_TABLES,x
	sty <A1T3L
	ldy a:PKT_HDMA_TABLES + 2,x
	sty <A1T4L
	lda a:PKT_HDMA,x
	and #HDMA_PLACES_BIT
	beq :+
	ldy a:PKT_PLACES,x
	sty <A1T1L
	ldy #<BG2SC << 8		; one register
	sty <DMAP1
:
	lda a:PKT_LAYERS,x
	sta TM
	jsr colour_vblank		; registers, colours and tables of the effects, when the packet has some
	lda a:PKT_BRIGHT,x
	bmi @shown			; dark: this may be the middle of a picture, too late to start HDMA. And INIDISP is dark
					; since @take: a console is said to take the byte before the value for a moment, here
					; $21, which would light the screen up in the middle of the picture
@at_bright:
	sta INIDISP
	lda a:PKT_HDMA,x
	sta HDMAEN
@shown:
	ldy a:PKT_HDMA_TABLES + 2,x	; behind the registers: a room's first packet may have put the text on another layer
	cpy #PKT_WINDOW
	bcs :+
	jsr climb_begins
:
	sty climb_at			; (a table's address: there is nothing to climb)
	READ_LINE sh_vbl_end

	lda a:PKT_BRIGHT,x
	cmp #SLOW
	bcc @is_on
	and #$0F
	sta INIDISP
	lda a:PKT_HDMA,x
	sta HDMAEN
@is_on:
	jsr sound_take
	; Statistics
	lda a:PKT_BRIGHT,x
	asl				; carry = dark packet
	php
	rep #$20
	.a16
	inc sh_shown
	lda sh_vbl_end
	sec
	sbc sh_vbl_start
	bcs :+
	adc #LINES_PER_FRAME
:
	sta sh_vbl_lines
	plp				; back to A8, carry = dark
	.a8
	bcs @done
	ldy sh_vbl_lines
	cpy sh_vbl_max
	bcc :+
	sty sh_vbl_max
:	rep #$21			; clears carry
	.a16
	lda sh_vbl_lines
	adc sh_vbl_start
	cmp sh_end_max
	bcc :+
	sta sh_end_max
:	sep #$20
	.a8

@done:
	rep #$20
	.a16
	plb
	pld
	ply
	plx
	pla
.pushseg
.segment "CODE0"
	.addr @at_look, @at_pad, @at_bright
fade_places_end:			; (a label in front would end the scope of these)
fade_places	= fade_places_end - 3 * 2
.popseg
	rti

; slow_part: the next part of a slow packet's jobs, as much as the vertical blank holds. The picture before stands meanwhile, with all that belongs
; to it. The line it is on says how much a transfer may carry, so it does not matter when the handler began. A slow packet is one with SLOW in its brightness.
; In: X = window address of the packet, A8, X16, D = $4300. Out: carry clear = all is through, and there is time for the rest
; of the packet. Keeps X. Changes A, Y, slow_job to slow_bytes; before the first job of a packet with LOOK_FIRST also what look_first changes.
SLOW_END	= 258			; a transfer is over before line 261: 160 bytes a line where a line holds 165, one line for the code around it and one because
					;	the line that was read may be over already
SLOW_LEAST	= 2			; lines: no transfer for less
SLOW_TAKE	= 247			; the packet's own picture begins on this line at the latest: sprites, registers and tables, 8 lines
slow_job:	.word 0			; address of the job it is at, 0 = none is under way
slow_end:	.word 0
slow_done:	.word 0			; bytes of that job that are through
slow_line:	.word 0
slow_bytes:	.word 0			; of this transfer
.a8
.i16
slow_part:
	phx
	ldy slow_job
	bne :+
	lda a:PKT_BRIGHT,x
	and #LOOK_FIRST
	beq :+
	jsr look_first
:
	jsr colour_prime
	rep #$21
	.a16
	ldx slow_job
	bne @job
	lda 1,s
	tax
	adc a:PKT_JOBS,x		; the packet ends below $8000
	adc #PKT_JOBLIST
	sta slow_end
	txa
	adc #PKT_JOBLIST
	tax
	stz slow_done
	bra @job
@all:
	jsr @line
	cpy #SLOW_TAKE + 1
	bcs @more
	stz slow_job
	bra @more
@later:
	sec
@more:
	sep #$20
	.a8
	plx
	rts
@line:	; out: Y = the line. Keeps X
	sep #$20
	.a8
	READ_LINE slow_line
	ldy slow_line
	rep #$20
	.a16
	rts
@job:	; X = the job
	stx slow_job
	cpx slow_end
	bcs @all
@piece:
	jsr @line
	lda #SLOW_END
	sec
	sbc slow_line			; lines that are left ...
	cmp #SLOW_LEAST
	bcc @later
	cmp #SLOW_END - VBLANK_FIRST + 1
	bcs @more			; (it has run into the next picture)
	xba				; ... * 160
	lsr
	sta slow_bytes
	lsr
	lsr
	adc slow_bytes			; (carry is clear: 32 and 128 divide it)
	sta slow_bytes
	lda a:JOB_SIZE,x
	sec
	sbc slow_done
	cmp slow_bytes
	bcs :+
	sta slow_bytes
:
	lda slow_bytes
	sta <DAS0L
	lda slow_done
	clc
	adc a:JOB_SRC,x
	sta <A1T0L
	lda slow_done
	lsr				; whole words
	adc a:JOB_DEST,x
	sta VMADDL
	ldy #$1801
	lda a:JOB_BANK,x		; and the kind
	sep #$20
	.a8
	sta <A1B0
	xba
	bmi @video
	bne @work_ram
	.assert UP_CGRAM = 0, error
	rep #$21
	.a16
	lda slow_done
	lsr
	adc a:JOB_DEST,x
	sep #$20
	.a8
	sta CGADD
	ldy #<CGDATA << 8
	bra @send
@work_ram:
	rep #$21
	.a16
	lda slow_done
	adc a:JOB_DEST,x
	sta WMADDL
	sep #$20
	.a8
	ldy #<WMDATA << 8
	bra @send
@video:
	sta VMAIN
@send:
	sty <DMAP0
	lda #$01
	sta MDMAEN
	ldy #$1801			; as boot.s has set it
	sty <DMAP0
	rep #$21
	.a16
	lda slow_done
	adc slow_bytes
	sta slow_done
	cmp a:JOB_SIZE,x
	bcs :+
	jmp @piece
:
	stz slow_done
	txa
	adc #JOB_BYTES - 1		; carry is set
	tax
	jmp @job
.a8

; The list of the credits climbs on while a room is loaded behind it: no packet comes for some pictures, or a slow one is on its way, and the SA-1 waits. Such a
; packet has the list's height in half points where the address of channel 4's table is else, and a step of 50 raises it by one, in five of six pictures.
; The SA-1 reads sh_climbed and goes on from there (src/ui/credits.s, credits_caught).
; climb_begins: the picture of a packet that has a height. In: Y = height, X = the packet. Keeps X, Y. Changes A, climb_at, climb_known.
; climb: this picture has no packet of its own. Keeps X. Changes A, Y, climb_phase, sh_climbed.
; Both near: A8, X16, D = $4300. In the ROM, for work RAM is full: they are only for the credits, and the first pictures of a room.
climb_at:	.word PKT_WINDOW	; the height of the picture that stands, or not below PKT_WINDOW
climb_known:	.byte 0			; ... and sh_climbed that belongs to it
climb_phase:	.byte 5
.segment "CODE"
climb_begins:
	sty climb_at
	lda a:PKT_CLIMBED,x
	sta climb_known
	bra climb_shows
climb:
	ldy climb_at
	cpy #PKT_WINDOW
	bcs climb_none
	dec climb_phase
	bpl :+
	lda #5
	sta climb_phase
	rts
:
	inc sh_climbed
climb_shows:				; the height now = that of the packet + the steps since it was made
	lda sh_climbed
	sec
	sbc climb_known
	rep #$20
	.a16
	and #$00FF
	sec				; half points, rounded up
	adc climb_at
	lsr
	sec
	sbc #CLIMB_START
	sep #$20
	.a8
	xba
	pha
	lda <DMAP4 + 1			; what channel 4 writes to: the scroll of the layer that has the text. In the rooms with the ending's clouds that is layer 1 (colour_main.s, new_room)
	cmp #<BG1HOFS
	bne @layer3
	xba
	sta BG1VOFS
	pla
	sta BG1VOFS
	rts
@layer3:
	xba
	sta BG3VOFS
	pla
	sta BG3VOFS
climb_none:
	rts

; look_first: near. The picture of a slow packet before its uploads are through, with nothing but the text layer and the
; interface's sprites. The room's layers and effects are not in it.
; In: X = window address of the packet, A8, X16, D = $4300. Keeps X. Changes A, Y, climb_at, climb_known, and channel 1's settings.
look_first:
	stx <A1T1L
	ldy #$0400			; as in the handler: the picture before may have had it for layer 2's places
	sty <DMAP1
	ldy #OAM_BYTES
	sty <DAS1L
	ldy #0
	sty OAMADDL
	lda #$02
	sta MDMAEN
	SCROLL BG1HOFS, PKT_SCROLL	; the text layer's in the rooms with the ending's clouds; in all others nobody sees this layer now
	SCROLL BG1VOFS, PKT_SCROLL + 2
	SCROLL BG3HOFS, PKT_SCROLL + 8
	SCROLL BG3VOFS, PKT_SCROLL + 10
	ldy a:PKT_HDMA_TABLES,x
	sty <A1T3L
	ldy a:PKT_HDMA_TABLES + 2,x
	sty <A1T4L
	cpy #PKT_WINDOW
	bcs :+
	jsr climb_begins
:
	sty climb_at
	jsr colour_none
	lda a:PKT_LAYERS,x
	sta TM
	lda a:PKT_HDMA,x		; not the effects': their tables are still the last room's, and its gradient would write over
	and #$FF ^ (HDMA_PLACES_BIT | CH_BANDS | CH_LINES | CH_WINDOW)	; the colours that the jobs have just sent. Layer 2 is not in it
	sta HDMAEN
	rts
.segment "WRAMCODE"

; run_jobs: near. Do the upload jobs from X up to JOBS_END. The source of a job may be any cartridge address.
; The stack pointer goes through the list: that takes 160 master clocks less for a job to video memory than reading it with an index. The list is in the
; packet's window in bank 0. An interrupt would write over jobs that are done. None comes: the handler runs with the lines'
; interrupt (line_irq) held back, and the next vertical blank is a frame away.
; Colours go through channel 2, all others through channel 0; those that do not send words to video memory set it up and put it back.
; In: X = first job (bank 0), JOBS_END = the end of the last one - 1, A8, X16, D = $4300. Changes A, X, Y.
.a8
.i16
run_jobs:
	rep #$20
	.a16
	tsc
	tay				; Y keeps the stack pointer: nothing below may change it
	sep #$20
	.a8
	dex
	txs
@job:
	.assert JOB_SRC = 0 && JOB_BANK = 2 && JOB_KIND = 3 && JOB_DEST = 4 && JOB_SIZE = 6 && JOB_BYTES = 8, error, "the order in which they are pulled"
	plx
	stx <A1T0L
	pla
	sta <A1B0
	pla
	bpl @other
	sta VMAIN
	plx
	stx VMADDL
	plx
	stx <DAS0L
	lda #$01
	sta MDMAEN
@next:
	tsx
	cpx <JOBS_END
	bne @job
	tyx
	txs
	rts

@other:
	bne @work_ram
	.assert UP_CGRAM = 0, error
	stx <A1T2L			; channel 2 always leads to the colours
	lda <A1B0
	sta <A1B2
	plx
	txa
	sta CGADD
	plx
	stx <DAS2L
	lda #$04
	sta MDMAEN
	bra @next
@work_ram:
	lsr
	bne @save
	.assert UP_WRAM = 1, error
	; The port's bank bit is 0 since boot.s and stays so, because no job reaches the end of bank $7E
	plx
	stx WMADDL
	ldx #<WMDATA << 8		; bytes to work RAM
	bra @send
@save:	; the other way, from the picture chip to work RAM. In: carry = bit 0 of the kind
	plx				; where in the picture chip
	bcs @colours_back
	.assert UP_SAVE_VRAM = 2 && UP_SAVE_CGRAM = 3, error
	lda #$80
	sta VMAIN
	stx VMADDL
	ldx RDVRAML			; the first word comes twice
	ldx #<RDVRAML << 8 | $81	; words from video memory
	bra @send
@colours_back:
	txa
	sta CGADD
	ldx #<RDCGRAM << 8 | $80	; bytes from the colours
@send:	; X = the kind of transfer and the port
	stx <DMAP0
	plx
	stx <DAS0L
	lda #$01
	sta MDMAEN
	ldx #$1801			; as boot.s has set it
	stx <DMAP0
	bra @next

.import __WRAMCODE_LOAD__, __WRAMCODE_RUN__
.include "start_fade.inc"
