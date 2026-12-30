; Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
;
; Behind the screen at power-on the game's first scene comes up out of the dark. Its first picture stays dark; the second one, the first that has its words, stands still for START_LIT pictures
; while the light rises from 1 to 15. Then the scene goes on as ever, so many pictures later. The main CPU does it alone: it leaves the third packet lying meanwhile, and the SA-1 waits for
; that as it does in every frame. So no step, random number or sound of the scene knows of it.
;
; No other picture pays for it: in the handler's copy in work RAM three instructions of three bytes each become calls of the routines below, and themselves again when the light is there.
; The start screen leaves a word on the stack: the buttons that are still held. Without that word there is no fade.
; scene_rises, at the end, asks for the same behind the credits.
; vblank.s includes this file. Bank 0 has only the ways into another one, behind the lines' tables: in front of them 16 bytes are left.

START_LIT	= 16			; pictures in which the light rises
BRIGHT		= 15

; work RAM that the start screen had, and nobody else has later
lit		= $10			; which of these pictures stands: -2 = none has come, -1 = the first, dark one, 0 to START_LIT - 1 the light rises, START_LIT and more = it is there
held_since	= $12			; buttons that were held when the start screen went: they mean nothing until they are let go
tapped		= $14			; buttons that were down while the light rose

.segment "NEAR_DATA"
.a8
.i16
near_look:	jsl fade_look
		rts
near_pad:	jsl fade_pad
		rts
near_bright:	jsl fade_bright
		rts
		.byte 0			; what stands behind it keeps an even place

.segment "CODE0"
; the three instructions: their places are fade_places (vblank.s)
AT_LOOK		= 0
AT_PAD		= 2
AT_BRIGHT	= 4
near_ways:	.addr near_look, near_pad, near_bright

; hook: one of the three becomes a call; unhook: it is itself again. In: X = AT_..., A8, X16, DB = 0. Keep Y. Change A, X.
.a8
.i16
hook:
	phy
	rep #$20
	.a16
	lda f:near_ways,x
	tay
	lda f:fade_places,x
	tax
	tya
	sta a:1,x
	sep #$20
	.a8
	lda #$20			; jsr
	sta a:0,x
	ply
	rts
unhook:
	rep #$20
	.a16
	lda f:fade_places,x
	tax
	lda a:__WRAMCODE_LOAD__ - __WRAMCODE_RUN__,x
	sta a:0,x
	lda a:__WRAMCODE_LOAD__ - __WRAMCODE_RUN__ + 1,x
	sta a:1,x
	sep #$20
	.a8
	rts

; fade_begins: far; the first thing in main_loop, long before the first interrupt. Takes the start screen's word from the stack, if there is one. A8, X16, DB = 0. Changes A, X, Y.
fade_begins:
	tsx
	cpx #MAIN_STACK_TOP - 3		; the way back is all that is there
	beq @none
	plx
	pla
	ply
	sty a:held_since
	pha
	phx
	ldx #0
	stx a:tapped
	ldx #.loword(-2)
	stx a:lit
	ldx #AT_BRIGHT
	jsr hook
	ldx #AT_PAD
	jsr hook
@none:	rtl

; fade_bright: far, in place of `sta INIDISP` for a packet that is not dark. In: A = its brightness. Keeps X. Changes A, Y.
fade_bright:
	phx
	cmp #BRIGHT
	bne @other
	ldx a:lit
	inx
	stx a:lit
	bmi @done			; the first one: the picture unit is still off, and stays so
	lda f:fade_lights		; the second one
	sta INIDISP
	lda #$80			; for the handler it is a dark one as long as it stands, so no picture is late
	sta shown_bright
	ldx #AT_LOOK
	jsr hook
@over:	ldx #AT_BRIGHT
	jsr unhook
@done:	plx
	rtl
@other:	; Not the scene: a button was down in the dark already and has ended it. Then all is as without the fade
	sta INIDISP
	ldx #START_LIT
	stx a:lit
	bra @over

; fade_look: far, in place of `lda sh_packet_ready` at the beginning of the vertical blank. Out: A and Z as that has them; 0 = there is none, as long as the light rises. Keeps Y. Changes X.
fade_look:
	ldx a:lit
	inx
	stx a:lit
	cpx #START_LIT + 1
	beq @there
	lda f:fade_lights,x
	sta INIDISP
:	lda HVBJOY			; the automatic reading
	lsr
	bcs :-
	rep #$20
	.a16
	lda JOY1L
	and a:held_since
	sta a:held_since
	eor JOY1L
	ora a:tapped
	sta a:tapped
	sep #$20
	.a8
	lda #0
	rtl
@there:
	lda #BRIGHT
	sta shown_bright
	ldx #AT_LOOK
	jsr unhook
	lda sh_packet_ready
	rtl

; fade_pad: far, in place of `sty sh_pad`, with every packet. In: Y = controller 1. What was down while the light rose counts with the first packet behind that, as if it were held now: the
; scene asks for a button that is down. Keeps X. Changes A, Y.
fade_pad:
	rep #$20
	.a16
	tya
	and a:held_since
	sta a:held_since
	tya
	eor a:held_since
	ora a:tapped
	sta sh_pad
	stz a:tapped
	lda a:held_since
	sep #$20
	.a8
	bne @done			; (sep leaves Z alone)
	ldy a:lit
	bmi @done
	cpy #START_LIT
	bcc @done
	phx
	ldx #AT_PAD
	jsr unhook
	plx
@done:	rtl

fade_lights:	; evenly, to the nearest of the picture unit's steps. The last one again: from there on it is the scene's own picture
.repeat START_LIT, n
	.byte 1 + ((BRIGHT - 1) * n + (START_LIT - 1) / 2) / (START_LIT - 1)
.endrepeat
	.byte BRIGHT
.align 2

; scene_rises: far, and the only one in here for the SA-1: the opening comes behind the game's end (MODE_ENDS in src/main/modes.s), and its light rises in the same way. The packet, a dark one,
; takes with it what fade_begins does at power-on: the three words, and two of the calls. Between the pictures, and behind the places of both in the handler: they count from the next packet on.
; Every button that is held then means nothing until it is let go. D = $3000, A16, X16, DB = 0. Changes A, X, Y, up_src to up_size. Queues.
.export scene_rises : far
.a16
.i16
scene_rises:
	ldy #6				; bytes of the words
	lda #.loword(rises_words)
	ldx #lit
	jsr rises
	lda f:fade_places + AT_PAD
	tax
	lda #.loword(rises_pad)
	ldy #3				; ... of a call
	jsr rises
	lda f:fade_places + AT_BRIGHT
	tax
	lda #.loword(rises_bright)
	ldy #3
	jsr rises
	rtl
; rises: near. In: A = where the bytes are, X = where they go to in work RAM, Y = how many
rises:
	sta <up_src
	stx <up_dest
	sty <up_size
	lda #^rises_words
	sta <up_bank
	lda #UP_WRAM
	jsl fupload			; nobody asks whether there is room: the packet is dark
	rts
rises_words:	.word .loword(-2), $FFFF, 0	; lit, held_since, tapped
.assert held_since = lit + 2 && tapped = lit + 4, error, "the words as fade_begins sets them"
rises_pad:	.byte $20		; jsr
		.addr near_pad
rises_bright:	.byte $20
		.addr near_bright
.align 2
.a8
