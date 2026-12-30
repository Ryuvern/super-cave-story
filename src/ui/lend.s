; Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
;
; Sprite cells 12 to 18 belong to the shots, sprite palette 6 to the room. The item box and the faces borrow the cells while nobody shoots, and
; an item box beside a face the palette, too: what is there goes into work RAM first, and comes back in the frame in which the box or the screen
; is gone. An item box without a face has the palette of the weapon icons, which do not show while a script has the controls.
; The rule for all routines (registers, D, DB) stands at the head of menu.inc.
.include "ui.inc"
.include "menu.inc"
.import up_next, up_end

.segment "BWREST" : far

cells_lent:	.res 2			; LENT_...: these are saved, and the interface's pictures may stand there

.segment UI_CODE
.a16
.i16

; A job of a group: source in KEEP_BANK, destination, size, kinds of the job that saves and of the job that gives back. A group is three jobs.
.macro LENT_JOB from, dest, size, save, back
	.word from, dest, size, save | back << 8
.endmacro
LENT_JOB_BYTES	= 8			; the fourth word: the kind of the job that saves in the lower byte, of the one that gives back in the upper
LENT_JOBS	= 3
lent_jobs:
@picture:
	LENT_JOB KEEP_PICTURE, VRAM_OBJ_CHR + CELL_PICTURE * 16, 192, UP_SAVE_VRAM, UP_VRAM		; cells 12 to 14: two rows of tiles
	LENT_JOB KEEP_PICTURE + 192, VRAM_OBJ_CHR + (CELL_PICTURE + 16) * 16, 192, UP_SAVE_VRAM, UP_VRAM
	LENT_JOB KEEP_PICTURE + 384, 128 + PAL_BESIDE * 16, 32, UP_SAVE_CGRAM, UP_CGRAM
@face:
	LENT_JOB KEEP_FACE, VRAM_OBJ_CHR + CELL_FACE_LAST * 16, 64, UP_SAVE_VRAM, UP_VRAM		; cell 15, its upper half ...
	LENT_JOB KEEP_FACE + 64, VRAM_OBJ_CHR + (CELL_FACE_LAST + 16) * 16, 256, UP_SAVE_VRAM, UP_VRAM	; ... its lower half and cells 16 to 18
	LENT_JOB KEEP_FACE + 320, VRAM_OBJ_CHR + (CELL_FACE + 16) * 16, 192, UP_SAVE_VRAM, UP_VRAM
	.assert CELL_FACE_LAST + 18 = CELL_FACE, error, "cell 15 must end where cell 16 begins"
	.assert CELL_ICONS = CELL_FACE + 6, error, "the icons are sent again, so only the three cells before them are kept"

; The list of a packet has to take so many jobs more, else on to `full`. Bytes alone do not say it: a script that changes many blocks fills the list with
; small jobs, and what is refused never comes back (room 92, "Let's go!"). Changes A, the carry.
.macro ROOM_FOR_JOBS count, full
	lda <up_next
	clc
	adc #((count) - 1) * JOB_BYTES
	cmp <up_end
	bcs full
.endmacro

.define GROUP_COST(bytes) (LENT_JOBS * (JOB_COST + SAVE_COST) + (bytes))

; lend: before the interface writes into cells of the shots.
; In:      A = LENT_PICTURE or LENT_FACE.
; Out:     carry clear = write; carry set = they are only saved now, or the packet has no room for that: try again in the next frame. That is for the
;          text box: saving and the new pictures in one packet would keep letters waiting. A screen has none, and goes on at once when cells_lent
;          says that they are saved: the jobs of a packet run in their order. Behind the title and its screens stand no shots: always clear.
; Changes: u_a, u_b, cells_lent.
lend:
	sta <u_b
	and f:cells_lent
	bne @ours
	lda f:menu_alone
	bne @ours
	; which jobs save the cells, and what they cost: those of an item's picture or those of a face
	ldx #0
	ldy #GROUP_COST KEEP_PICTURE_BYTES
	lda <u_b
	lsr
	bcs :+
	ldx #LENT_JOBS * LENT_JOB_BYTES
	ldy #GROUP_COST KEEP_FACE_BYTES
:
	.assert LENT_PICTURE = 1, error
	cpy <up_left
	beq :+
	bcs @full
:
	ROOM_FOR_JOBS LENT_JOBS, @full
	stz <u_a
	jsr lent_send
	lda f:cells_lent
	ora <u_b
	sta f:cells_lent
@full:
	sec
	rts
; they are the interface's already, or nobody's
@ours:
	clc
	rts

; cells_back: in each frame without a box: when no screen is open, the cells get their pictures back. What finds no room in this packet stays lent, and
; the next frame tries again.
; Changes: u_a, u_b, cells_lent, picture_load; with the weapons' icons also icons_look, icons_ready (icons_colours, status.s).
cells_back:
	lda f:cells_lent
	bne :+
@done:
	rts
:
	ldx menu_on
	bne @done
	ldx <up_left
	cpx #GROUP_COST KEEP_FACE_BYTES
	bcc @done
	ROOM_FOR_JOBS LENT_JOBS + 1, @done	; (and the icons' colours)
	lda f:cells_lent
	lsr
	bcc @face
	lda picture_on			; a box that opens again sends its picture again. A face it sends always
	sta picture_load
	lda f:cells_lent
	and #LENT_ICONS
	beq :+
	ldx icons_built			; he has got other weapons meanwhile: load_icons sends all of it
	beq :+
	ldx icons_look			; the pictures stay as they are
	stx <u_b
	jsr icons_colours		; room for it: a face is 96 bytes more, and nothing is saved
	.assert KEEP_FACE_BYTES + 3 * SAVE_COST >= KEEP_PICTURE_BYTES + 32 + JOB_COST, error
:
	ldx #0
	lda #.loword(~(LENT_PICTURE | LENT_ICONS))
	bra @send
@face:
	ldx #LENT_JOBS * LENT_JOB_BYTES
	lda #.loword(~LENT_FACE)
@send:
	and f:cells_lent
	sta f:cells_lent
	lda #1
	sta <u_a
	jsr lent_send
	bra cells_back			; both groups, if there is room

; cells_forget: somebody has written new pictures into all of the cells: nothing is to come back. Ends in RTL. Keeps X, Y.
cells_forget:
	lda #0
	sta f:cells_lent
	rtl

; cells_new_room: in the dark frame in which a new room's colours are sent, behind them. The picture of an item that a script gave right before its <TRA
; is still lent then, and the palette that was kept for it is the old room's: it would come back over the new one. So the new one is kept in its place.
; Ends in RTL. Changes u_a.
.export cells_new_room : far
cells_new_room:
	lda f:cells_lent
	lsr
	.assert LENT_PICTURE = 1, error
	bcc :+
	stz <u_a
	ldx #2 * LENT_JOB_BYTES		; the third job of @picture
	lda #1
	jsr lent_some
:
	rtl

; lent_send: the jobs of a group. In: X = its first (offset in lent_jobs), u_a = 0 save, 1 give back. The caller has looked for room.
; lent_some: only A of them.
lent_send:
	lda #LENT_JOBS
lent_some:
@job:
	pha
	lda f:lent_jobs,x
	sta <up_src
	lda #KEEP_BANK
	sta <up_bank
	lda f:lent_jobs + 2,x
	sta <up_dest
	lda f:lent_jobs + 4,x
	sta <up_size
	lda f:lent_jobs + 6,x
	ldy <u_a
	beq :+
	xba
:
	and #$00FF
	phx
	jsl fupload
	lda <u_a
	bne :+
	lda <up_left			; saving takes the main CPU longer
	sec
	sbc #SAVE_COST
	sta <up_left
:
	pla
	clc
	adc #LENT_JOB_BYTES
	tax
	pla
	dec
	bne @job
	rts
