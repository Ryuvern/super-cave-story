; Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
;
; The controller's word becomes a word of meanings (buttons.inc) here and nowhere else. sa1.s includes this file.

.pushseg
.segment "BWREST" : far
pad_words:	.res 8 * 2		; what each button means, by its bit: R, L, X, A; START, SELECT, Y, B. Who changes it calls fpad_layout
pad_deaf:	.res 2			; buttons that were held when their meanings changed: they mean nothing until they are let go
.popseg
.export pad_words : far, pad_deaf : far, fpad_layout

PAD_CROSS	= PAD_UP | PAD_DOWN | PAD_LEFT | PAD_RIGHT
PAD_WAS_DEAF	= 1			; in pad_deaf, a bit without a button: at the reading before this one it had one. So a look by hand that was made between the two does not count (sa1.s)
PAD_CHOSEN	= PAD_A | PAD_B | PAD_X | PAD_Y | PAD_L | PAD_R | PAD_SELECT	; the buttons whose meaning can change

; pad_meaning: In: A = controller 1, as the main CPU has read it. Out: A = what its held buttons mean. D = $3000, A16, X16. Changes X, pl_tmp.
; 37 cycles with the cross alone, 107 with one button, 126 with two, 240 with all of them.
.a16
.i16
pad_meaning:
	sta <pl_tmp
	lda pad_deaf
	beq @none_deaf
	and #PAD_CHOSEN
	beq :+				; the last one went up at the reading before this one
	and <pl_tmp			; those that are still held
	ora #PAD_WAS_DEAF
:
	sta pad_deaf
	eor <pl_tmp
	sta <pl_tmp
@none_deaf:
	lda <pl_tmp
	and #PAD_CROSS
	sta <pl_tmp + 2
	eor <pl_tmp
	beq @done			; no button
.macro MEANS button			; the highest bit of A is this one
	asl
	bcc :+
	tax
	lda pad_words + (button) * 2
	ora <pl_tmp + 2
	sta <pl_tmp + 2
	txa
:
.endmacro
	MEANS 7
	MEANS 6
	MEANS 5
	MEANS 4
	lda <pl_tmp
	xba
	MEANS 3
	MEANS 2
	MEANS 1
	MEANS 0
@done:
	lda <pl_tmp + 2
	rts

; pad_plain: once after power-on: each button means itself, until the options say what it means (layout_tell, src/ui/controls.s).
; D = $3000, A16, X16. Changes A, X, pl_tmp, pad_words, and what pad_layout changes.
pad_plain:
	ldx #14
:
	lda f:@itself,x
	sta pad_words,x
	dex
	dex
	bpl :-
	lda #0
	bra pad_layout
@itself:	.word PAD_R, PAD_L, PAD_X, PAD_A, PAD_START, PAD_SELECT, PAD_Y, PAD_B

; fpad_layout: pad_words has changed. In: A = PAD_CHOSEN: a button that is held now counts again when it has been let go, so the press that changed the
; layout does not act a second time under the new one. A = 0: it counts with its new meaning, as held, not as pressed. D = $3000, A16, X16.
; Changes A, X, pl_tmp, pad_deaf, pad_last, sh_fire_at. pad_layout: the same, near
fpad_layout:
	jsr pad_layout
	rtl
pad_layout:
	pha
	ldx #16				; which button shoots? The main CPU looks at that one by hand as well (line_irq). 0: none does
:
	lda pad_words - 2,x
	and #BUTTON_FIRE
	bne :+
	dex
	dex
	bne :-
:
	lda f:@sent,x
	sta sh_fire_at
	pla
	and sh_pad			; it stands still during a frame: the main CPU writes it only when it has taken the packet
	sta pad_deaf
	lda sh_pad
	jsr pad_meaning
	sta <pad_last
	rts
@sent:	.word 12, 11, 10, 9, 8, 3, 2, 1, 0	; places in the controller's order: none, R, L, X, A, START, SELECT, Y, B
