; Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
;
; TYPES 260 261 262 307
; NAME caged
; BANK 5
; SPRITES 365 500 501 502 503
; A Mimiga (type 260, six of them), Chie (261), Chaco (262) and Santa (307) in a cage of the Doctor's hall (room 65): they blink and look at Quote.
; The script lets the Mimiga blush, with a heart above it (state 10). In the original four routines, 0x458810, 0x458A70, 0x458C30 and 0x4630F0, that
; differ only in the place of the first step.
; States: 0 the first step, 1 eyes open, 2 shut, 11 has blushed. e_timer = steps with the eyes shut.
.include "shared_people.inc"
CAGED_WAITS	= TIME(12)		; eyes shut
SPR_CHIE	= 500			; the bars are blocks of the level, behind all sprites: each has holes where they are (tools/art/cut.py, BEHIND_BARS)
SPR_CHACO	= 501
SPR_SANTA	= 502
SPR_RIGHT_END	= 503			; the Mimiga whose place is the right end of its cage, where the bars are others: only one, 32 blocks from the left
RIGHT_END	= 32 * $2000		; POS(16 points) = $2000

	ROUTINE caged
	lda e_state
	dec a
	beq @looks
	jmp @other
@looks:	unless_tick @face
	CHANCE 160, 1, @shut
@face:	FACE_PLAYER
	NEXT_OBJECT
@shut:	EYES_SHUT 2
	bra @face
@other:	cmp #$FFFF
	bne :+
	jmp @first
:	dec a
	beq :+
	jmp @blushes
:	EYES_OPEN 1, CAGED_WAITS, @seen
@seen:	jmp @face

; State 0: each has its own sprite
@first:	inc e_state
	lda e_type
	cmp #TYPE_CAGED_CHIE
	beq @chie
	cmp #TYPE_CAGED_CHACO
	beq @chaco
	cmp #TYPE_CAGED_SANTA
	beq @santa
	lda e_x
	cmp #.loword(RIGHT_END)
	bne @dressed
	lda e_x + 2
	cmp #.hiword(RIGHT_END)
	bne @dressed
	SPRITE SPR_RIGHT_END
	bra @dressed
@chie:	SPRITE SPR_CHIE
	bra @dressed
@chaco:	SPRITE SPR_CHACO
	bra @dressed
@santa:	SPRITE SPR_SANTA
@dressed:
	ldx #.loword(-POS($200))	; the map holds it a pixel beside its place, and two too low
	ldy #.loword(-1)
	lda e_type
	cmp #TYPE_CAGED_CHIE
	beq :+
	cmp #TYPE_CAGED_CHACO
	beq :+
	ldx #POS($200)
	ldy #0
:	txa
	clc
	adc e_x
	sta e_x
	tya
	adc e_x + 2
	sta e_x + 2
	lda e_y
	sec
	sbc #POS($400)
	sta e_y
	bcs :+
	dec e_y + 2
:	stz e_animtimer
	lda e_frame
	beq :+
	stz e_frame
	PICTURE_CHANGED
:	jmp @looks

; State 10
@blushes:
	cmp #10 - 2
	bne @to_face
	lda e_type
	cmp #TYPE_CAGED
	bne @to_face
	lda #11
	sta e_state
	lda #2
	sta e_frame
	PICTURE_CHANGED
	NEW_BESIDE 0, -POS($2000)
	NEW_PLAIN
	MAKE TYPE_HEART
@to_face:
	jmp @face
