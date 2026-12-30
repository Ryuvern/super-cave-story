; Cave Story for the SNES, by Ryuvern, 2027. Licence: GPLv3, see LICENCES.md
;
; Long sounds: they are too long for the sound memory, so they come out of the ROM
; block by block, through a RING, while they sound. A song has at most two rings, each for one voice.
;
; A voice reads pitch / 1024 blocks in a step, exactly: where it is follows from the song's step alone. The sounds stand in the ring one behind the
; other, wherever the one before has ended, so that the next one lies ready while the last one still sounds. Where it begins is written into the
; list of samples as soon as the key before it is down for good.
;
; A PART is a long sound that lies in the ring or will at once. Places in the ring are counted on for ever (16 bits, only differences matter);
; RG_PUT is the real one. Everything here runs only for songs that have such sounds, a few hundred cycles at a time: it stays in the ROM. No song
; of the game has any; the shooting star at power-on has (start.s, sound/own/start/star.py), and the converter takes them.
;
; How it hangs together: a song's record has a list of entries in the order of their keys; long_next finds each ring's next one. ring_look forgets
; what is over, part_new makes parts of the keys that come near, ring_feed sends their blocks, ring_name tells the list of samples where the next
; one begins. Behind a pause ring_back begins each ring anew.
; Registers: A16, X16 inside this file, D = sound_page, data bank 0. longs_new, too, is called so; but the four that others call while a song is there,
; longs_go_on, longs_early, longs_fill and longs_come_back, have A8 on the way in and out, and so has longs_back.
; X = a ring, 0 or RING_BYTES; Y = a part, a ring's parts one behind the other from 4 x its X on, the oldest first. The n_xxx are for a moment; they
; share their bytes with the choice of the effects.

; An entry of the song's record
LS_STEP		= 0			; 3: when its key goes down
LS_WHO		= 3			; ring 1 or 2 + 16 x voice
LS_FROM		= 4			; 3: its first block
LS_BLOCKS	= 7			; 2
LS_LOOP		= 9			; 2: the block where it goes on behind the last one, $FFFF = it ends
LS_PITCH	= 11			; 2
LS_RING		= 13			; the ring's blocks
LS_TO		= 14			; 2: its address
LS_STEPS	= 16			; 3: until the key goes up, 0 = never

; A ring, all words
RG_NUMBER	= 0			; 1 or 2
RG_VOICE	= 2
RG_BLOCKS	= 4			; 0 = the song does not have it
RG_TO		= 6
RG_NEXT		= 8			; the entry that comes next, $FFFF = none
RG_LEFT		= 10			; 4: steps from long_place to its key
RG_PUT		= 14			; the block in the ring that is written next
RG_COUNT	= 16			; its parts x PART_BYTES
RG_AGAIN	= 18			; not 0: the odd number of the list leads into the ring, too: the song has just come back from a pause
RG_AT		= 20			; the place behind the last part that has been forgotten
RG_READ		= 22			; the place that its voice may still read
	.assert RG_READ + 2 <= RING_BYTES, error
; A part, all words
T_ON		= 0			; the song's step of block T_BASE. It moves on with the voice, 1024 steps at a time
T_PITCH		= 2
T_STEPS		= 4			; 4: from there until the key goes up
T_AT		= 8			; its first place
T_TOTAL		= 10			; so many blocks are wanted, with the one that says "end"
T_SENT		= 12
T_FROM		= 14			; the next block in the ROM
T_BANK		= 16
T_LEFT		= 18			; blocks from there to the last one
T_BASE		= 20
T_FLAGS		= 22
T_BEGIN		= 24			; the first block in the ROM, how many there are, where it goes on
T_BLOCKS	= 26
T_LOOP		= 28
T_START		= 30			; its first block in the ring
	.assert T_START + 2 <= PART_BYTES, error
	.assert PARTS = 4, error			; three keys fit into the steps that are looked ahead, and the one that sounds
	.assert RING_BYTES = PART_BYTES, error		; (a ring's parts begin at its own place x 4)
IS_NAMED	= 1			; the list of samples says where it begins
HAS_END		= 2			; behind its last block comes one that says "end"
HAS_LOOP	= 4
IS_BACK		= 8			; its voice has come back behind a pause: it plays the ring's odd number, whose loop has to stay in the ring as long

LONG_HURRY	= 10			; steps that have to lie in front of a voice before the other ring gets more,
LONG_USUAL	= 20			; ... that are brought whatever else this picture has sent (two pictures and a half),
LONG_MOST	= 36			; ... and the most: a voice may be a few steps behind its place
LONG_FADES	= 5			; steps for which a sound is heard behind its key
LONG_YOUNG	= 8			; younger than this: the driver begins the note anew behind a pause
LONG_SEARCH	= 12			; blocks: a sound that goes on in its middle begins with one that needs nothing of the block before it
LONG_FAR	= $4000			; more blocks than anything here has
LONG_APART	= 13			; steps: a sound does not come back behind a pause if the next one begins so soon behind it, or the list
					; could not say in time where that is
LIST_AT		= $0A00			; the list of samples in the sound memory

.segment "CODE"
.a16
.i16
; longs_new: a new song: both rings are empty, and each knows its first key.
; In:      A = address of its first long sound, 0 = it has none; s_record. A16, X16.
; Changes: A, X, Y, longs_at, long_back, long_place, long_rings, n_some, n_limit, o_from, o_word.
longs_new:
	sta longs_at
	stz long_back
	stz long_place
	cmp #0
	beq @done
	ldx #2 * RING_BYTES - 2
:	stz long_rings,x
	dex
	dex
	bpl :-
	inc long_rings + RG_NUMBER
	inc long_rings + RING_BYTES + RG_NUMBER
	inc long_rings + RING_BYTES + RG_NUMBER
	ldx #0
@ring:
	lda #$FFFF
	sta long_rings + RG_NEXT,x
	jsr long_next
	lda long_rings + RG_NEXT,x
	bmi @next
	ldy #LS_WHO
	lda [<o_from],y
	lsr a
	lsr a
	lsr a
	lsr a
	and #7
	sta long_rings + RG_VOICE,x
	ldy #LS_RING
	lda [<o_from],y
	and #$00FF
	sta long_rings + RG_BLOCKS,x
	ldy #LS_TO
	lda [<o_from],y
	sta long_rings + RG_TO,x
@next:
	txa
	clc
	adc #RING_BYTES
	tax
	cpx #2 * RING_BYTES
	bcc @ring
@done:
	rts

; long_entry: In: A = number of a long sound of the song. Out: o_from = its entry. Changes A, o_word. Keeps X, Y
long_entry:
	sta <o_word
	asl a
	asl a
	adc <o_word
	asl a
	asl a
	.assert LONG_BYTES = 20, error
	adc longs_at
	sta <o_from
	lda <s_record + 2		; (and the byte behind it, which nobody looks at)
	sta <o_from + 2
	rts

; long_next: the ring's next key. Those of the round come again in every round.
; In:      X = ring, RG_NEXT and RG_LEFT = the key before it.
; Out:     RG_NEXT = its entry, $FFFF = none comes any more; RG_LEFT; o_from = its entry.
; Changes: A, Y, n_some, n_limit, o_word.
; Keeps:   X.
long_next:
	stz <n_some			; the round has begun anew
	lda long_rings + RG_NEXT,x
	bmi @first
	pha
	jsr long_entry
	lda long_rings + RG_LEFT,x
	sec
	sbc [<o_from]
	sta long_rings + RG_LEFT,x
	ldy #LS_STEP + 2
	lda [<o_from],y
	and #$00FF
	eor #$FFFF
	adc long_rings + RG_LEFT + 2,x
	sta long_rings + RG_LEFT + 2,x
	pla
@first:
	inc a
@look:
	sta <n_limit
	ldy #R_LONGS
	lda [<s_record],y
	and #$00FF
	dec a
	cmp <n_limit
	bmi @over
	lda <n_limit
	jsr long_entry
	ldy #LS_WHO
	lda [<o_from],y
	and #$000F
	cmp long_rings + RG_NUMBER,x
	beq @found
	lda <n_limit
	bra @first
; The list is over: the round's steps are added once, and the search goes on with its first entry. If there is none in the round either, none comes
; any more
@over:
	lda <n_some
	bne @none
	inc <n_some
	ldy #R_ROUND_STEPS
	jsr @more_steps
	ldy #R_LONGS + 1
	lda [<s_record],y
	and #$00FF
	bra @look
@none:
	lda #$FFFF
	sta long_rings + RG_NEXT,x
	rts
@found:
	lda <n_limit
	sta long_rings + RG_NEXT,x
	lda long_rings + RG_LEFT,x
	clc
	adc [<o_from]
	sta long_rings + RG_LEFT,x
	ldy #LS_STEP + 2
	lda [<o_from],y
	and #$00FF
	adc long_rings + RG_LEFT + 2,x
	sta long_rings + RG_LEFT + 2,x
	rts
@more_steps:	; RG_LEFT + the three bytes at Y of the record
	lda long_rings + RG_LEFT,x
	clc
	adc [<s_record],y
	sta long_rings + RG_LEFT,x
	iny
	iny
	lda [<s_record],y
	and #$00FF
	adc long_rings + RG_LEFT + 2,x
	sta long_rings + RG_LEFT + 2,x
	rts

; ---------------------------------------------------------------- once in a picture

; longs_go_on: once in a picture: the blocks of the next 40 to 72 ms, and where the next long sounds begin. While the song stands, its voices silent: what
; it needs to go on. A8, X16.
; Changes: A, X, Y, long_back, all rings and parts, the n_xxx, long_block, o_from, o_word, m_kind, m_p0, m_p1, m_n, m_from and what send changes.
.a8
longs_go_on:
	ldx longs_at
	beq @done
	lda <s_runs
	bmi longs_fill
	lda long_back
	bne longs_fill
	rep #$20
	.a16
	lda <o_clock
	sec
	sbc <s_silent
	cmp #3
	sep #$20
	.a8
	bcc @done
	jsr longs_back
	bra longs_fill
@done:	rts

; longs_early: only where the next sounds begin. In front of the effects: a recording that begins takes a picture and more, and the next key may be
; 24 ms behind the last one. A8, X16. Changes A, X, Y, the rings and parts, and what ring_name changes.
longs_early:
	lda <s_runs
	bpl @done
	rep #$20
	.a16
	jsr longs_look
	jsr rings_name
	sep #$20
	.a8
@done:	rts

; longs_fill: blocks for both rings, as many as this picture sends: first LONG_HURRY steps for each, then LONG_USUAL, then, if there are bytes left,
; LONG_MOST. song_begins calls it before the song's first note. A8, X16. Changes as longs_go_on, but not long_back.
longs_fill:
	ldx longs_at
	beq @done
	rep #$20
	.a16
	jsr longs_look
	ldx #0
	jsr ring_look
	ldx #RING_BYTES
	jsr ring_look
	jsr rings_name			; first of all: the key may be about to go down
	lda #LONG_HURRY
	jsr rings_feed
	lda #LONG_USUAL
	jsr rings_feed
	lda <m_budget
	bmi @name
	lda #LONG_MOST
	jsr rings_feed
@name:
	jsr rings_name
	sep #$20
	.a8
@done:	rts

; longs_come_back: right before the song goes on behind a pause: the first blocks of the voices that go on in their middle. A8, X16. Changes as
; longs_go_on.
longs_come_back:
	ldx longs_at
	beq @done
	lda long_back
	bne :+
	jsr longs_back
:	rep #$20
	.a16
	jsr longs_look
	lda #LONG_HURRY
	jsr rings_feed
	jsr rings_name
	sep #$20
	.a8
	stz long_back
@done:	rts

; longs_back: the song stands, and its voices are silent: both rings begin anew with what each voice needs to come back. Out: long_back not 0. A8,
; X16. Changes as longs_go_on.
longs_back:
	rep #$20
	.a16
	jsr longs_look
	ldx #0
	jsr ring_back
	ldx #RING_BYTES
	jsr ring_back
	sep #$20
	.a8
	inc long_back
	rts

; longs_look: how far has the song gone on since the last time? The next keys are so much nearer. Out: n_place = its step now, long_place, RG_LEFT.
; A16. Changes A, X, Y, n_some, n_add.
.a16
longs_look:
	ldy #0
	lda <s_place
	sta <n_place
	sec
	sbc long_place
	bpl :+
	dey
:	sta <n_some
	sty <n_add
	ldx #0
	jsr :+
	ldx #RING_BYTES
	jsr :+
	lda <n_place
	sta long_place
	rts
:	lda long_rings + RG_LEFT,x
	sec
	sbc <n_some
	sta long_rings + RG_LEFT,x
	lda long_rings + RG_LEFT + 2,x
	sbc <n_add
	sta long_rings + RG_LEFT + 2,x
	rts

; rings_feed: ring_feed for both rings. In: A = steps that shall lie ready. A16. Changes as ring_feed, and n_upto.
rings_feed:
	sta <n_upto
	ldx #0
	jsr @one
	ldx #RING_BYTES
@one:	jmp ring_feed

; ---------------------------------------------------------------- arithmetic

; blocks_in: Out: A = the blocks that a part's voice reads in A steps, blocks_up: ... and the one it has begun. In: A = steps, less than 2100, Y =
; part. A16. Changes n_steps, n_add, n_sum. Keeps X, Y.
blocks_up:
	sta <n_steps
	lda #1023
	bra blocks_
blocks_in:
	sta <n_steps
	lda #0
blocks_:
	sta <n_sum
	stz <n_sum + 2
	lda long_parts + T_PITCH,y
	sta <n_add
	stz <n_add + 2
	bra @bit
@double:
	asl <n_add
	rol <n_add + 2
@bit:
	lsr <n_steps
	bcc :+
	clc
	lda <n_sum
	adc <n_add
	sta <n_sum
	lda <n_sum + 2
	adc <n_add + 2
	sta <n_sum + 2
:	lda <n_steps
	bne @double
	lda <n_sum + 1			; / 1024 (the product has 24 bits)
	lsr a
	lsr a
	rts

; times_9: Out: A = A x 9, the bytes of so many blocks. A16. Changes o_word. Keeps X, Y
times_9:
	sta <o_word
	asl a
	asl a
	asl a
	adc <o_word
	rts

; ---------------------------------------------------------------- parts

; part_new: the ring's next long sound gets a part, if its key is near enough. Then the ring looks for the key behind it.
; In:      X = ring, n_upto = steps, n_place.
; Out:     carry set = it gets none: there is no next one, it is too far away, or the ring has all its parts.
; Changes: A, Y, the ring, the part, n_add, n_limit, n_some, n_steps, n_sum, o_from, o_word.
; Keeps:   X.
part_new:
	lda long_rings + RG_NEXT,x
	bmi @no
	lda long_rings + RG_COUNT,x
	cmp #PARTS * PART_BYTES
	bcs @no
	lda long_rings + RG_LEFT,x
	sec
	sbc <n_upto
	sta <o_word
	lda long_rings + RG_LEFT + 2,x
	sbc #0
	bmi @near
	ora <o_word
	beq @near
@no:	sec
	rts
@near:
	txa
	asl a
	asl a
	adc long_rings + RG_COUNT,x
	tay
	lda long_rings + RG_COUNT,x	; its place: behind the last part, or where the ring stands
	bne @behind_last
	lda long_rings + RG_AT,x
	bra @its_place
@behind_last:	lda long_parts - PART_BYTES + T_AT,y
	clc
	adc long_parts - PART_BYTES + T_TOTAL,y
@its_place:	sta long_parts + T_AT,y
	lda <n_place
	clc
	adc long_rings + RG_LEFT,x
	sta long_parts + T_ON,y
	lda long_rings + RG_NEXT,x
	jsr long_entry
	phx
	tyx
	ldy #LS_FROM
	lda [<o_from],y
	sta long_parts + T_BEGIN,x
	ldy #LS_FROM + 2
	lda [<o_from],y
	and #$00FF
	sta long_parts + T_BANK,x
	ldy #LS_BLOCKS
	lda [<o_from],y
	sta long_parts + T_BLOCKS,x
	ldy #LS_PITCH
	lda [<o_from],y
	sta long_parts + T_PITCH,x
	stz long_parts + T_FLAGS,x
	ldy #LS_LOOP
	lda [<o_from],y
	sta long_parts + T_LOOP,x
	bmi :+
	lda #HAS_LOOP
	sta long_parts + T_FLAGS,x
:	ldy #LS_STEPS
	lda [<o_from],y
	sta long_parts + T_STEPS,x
	ldy #LS_STEPS + 2
	lda [<o_from],y
	and #$00FF
	sta long_parts + T_STEPS + 2,x
	ora long_parts + T_STEPS,x
	bne :+
	lda #$7FFF			; for ever
	sta long_parts + T_STEPS + 2,x
:	stz long_parts + T_BASE,x
	txy
	plx
	lda long_rings + RG_COUNT,x
	clc
	adc #PART_BYTES
	sta long_rings + RG_COUNT,x
	jsr part_begins
	phy
	jsr long_next
	ply
	clc
	rts

; part_begins: nothing of it has been sent: it begins with block T_BASE. In: Y = part, T_BASE, T_BEGIN, T_BLOCKS. Out: T_SENT, T_LEFT, T_FROM,
; T_TOTAL. Changes A, n_steps, n_add, n_sum, o_word. Keeps X, Y
part_begins:
	lda #0
	sta long_parts + T_SENT,y
	lda long_parts + T_BLOCKS,y
	sec
	sbc long_parts + T_BASE,y
	sta long_parts + T_LEFT,y
	lda long_parts + T_BASE,y
	jsr times_9
	adc long_parts + T_BEGIN,y
	sta long_parts + T_FROM,y
	; (goes on here)

; part_total: how many blocks are wanted from T_BASE on: those that are heard, or all up to its end and one that says so. In: Y = part. Out:
; T_TOTAL, HAS_END. Changes A, n_steps, n_add, n_sum. Keeps X, Y
part_total:
	lda long_parts + T_STEPS + 2,y
	bne @far
	lda long_parts + T_STEPS,y
	cmp #2048
	bcs @far
	adc #LONG_FADES
	jsr blocks_up
	inc a
	bra :+
@far:	lda #LONG_FAR
:	sta long_parts + T_TOTAL,y
	lda long_parts + T_FLAGS,y
	and #.loword(~HAS_END)
	sta long_parts + T_FLAGS,y
	and #HAS_LOOP
	bne @done
	lda long_parts + T_BLOCKS,y
	sec
	sbc long_parts + T_BASE,y
	cmp long_parts + T_TOTAL,y
	beq :+
	bcs @done
:	inc a
	sta long_parts + T_TOTAL,y
	lda long_parts + T_FLAGS,y
	ora #HAS_END
	sta long_parts + T_FLAGS,y
@done:
	rts

; part_moves_on: the voice has read 1024 steps, that is as many blocks as its pitch says: all is counted from there on. In: Y = part. Changes A, the
; part, n_steps, n_add, n_sum. Keeps X, Y
part_moves_on:
	lda long_parts + T_ON,y
	clc
	adc #1024
	sta long_parts + T_ON,y
	lda long_parts + T_STEPS,y
	sec
	sbc #1024
	sta long_parts + T_STEPS,y
	lda long_parts + T_STEPS + 2,y
	sbc #0
	sta long_parts + T_STEPS + 2,y
	lda long_parts + T_AT,y
	clc
	adc long_parts + T_PITCH,y
	sta long_parts + T_AT,y
	lda long_parts + T_SENT,y
	sec
	sbc long_parts + T_PITCH,y
	sta long_parts + T_SENT,y
	lda long_parts + T_BASE,y
	clc
	adc long_parts + T_PITCH,y
	jsr block_in_loop
	sta long_parts + T_BASE,y
	jmp part_total

; block_in_loop: behind the last block it goes on at its loop. In: A = block, Y = part. Out: A = the one that is heard. Keeps X, Y
block_in_loop:
	pha
	lda long_parts + T_FLAGS,y
	and #HAS_LOOP
	beq @ends
	pla
@again:
	cmp long_parts + T_BLOCKS,y
	bcc @done
	sbc long_parts + T_BLOCKS,y
	clc
	adc long_parts + T_LOOP,y
	bra @again
@ends:	pla
@done:	rts

; part_away: the ring's first part is over; the others move up. In: X = ring, Y = that part. Out: RG_AT = the place behind it. Changes A, n_some.
; Keeps X, Y
part_away:
	lda long_parts + T_AT,y
	clc
	adc long_parts + T_TOTAL,y
	sta long_rings + RG_AT,x
	lda long_rings + RG_COUNT,x
	sec
	sbc #PART_BYTES
	sta long_rings + RG_COUNT,x
	beq @done
	sta <n_some
	phx
	tyx
:	lda long_parts + PART_BYTES,x
	sta long_parts,x
	inx
	inx
	dec <n_some
	dec <n_some
	bne :-
	plx
@done:
	rts

; ---------------------------------------------------------------- a ring

; ring_look: forgets what nobody hears any more, and finds the place that the voice may still read. In: X = ring, n_place. Out: RG_READ. Changes A,
; Y, the ring and its parts, n_some, n_steps, n_add, n_sum. Keeps X
ring_look:
	lda long_rings + RG_BLOCKS,x
	bne @first
	rts
@first:
	txa
	asl a
	asl a
	tay
	lda long_rings + RG_COUNT,x
	beq @empty
	cmp #PART_BYTES + 1
	bcc @one
	lda long_parts + PART_BYTES + T_ON,y	; the key behind it is down
	sec
	sbc <n_place
	bmi @away
@one:
	lda <n_place
	sec
	sbc long_parts + T_ON,y
	bmi @waits
	beq @waits
	sta <n_some			; steps since then
	lda long_parts + T_STEPS + 2,y
	bne @sounds
	lda long_parts + T_STEPS,y
	clc
	adc #LONG_FADES
	bcs @sounds
	cmp <n_some
	bcc @away
@sounds:
	lda <n_some
	cmp #1024
	bcc :+
	jsr part_moves_on
	bra @first
:	pha
	jsr blocks_in
	plx				; (the steps)
	cmp long_parts + T_TOTAL,y
	bcs @end
	adc long_parts + T_AT,y
	bra @read
@end:	cpx #LONG_YOUNG
	bcs @gone
	lda long_parts + T_AT,y
	adc long_parts + T_TOTAL,y
@read:	pha
	tya
	lsr a
	lsr a
	and #RING_BYTES			; back from its part to the ring: its first part stands at 4 x its place
	tax
	pla
	sta long_rings + RG_READ,x
	rts
@gone:	tya
	lsr a
	lsr a
	and #RING_BYTES
	tax
@away:	jsr part_away
	bra @first
@waits:	lda long_parts + T_AT,y
	sta long_rings + RG_READ,x
	rts
@empty:	lda long_rings + RG_AT,x
	sta long_rings + RG_READ,x
@done:	rts

; ring_feed: blocks for the ring, until those of n_upto more steps lie there or this picture has sent enough (beyond LONG_USUAL steps only).
; In:      X = ring, n_upto = steps, n_place, RG_READ.
; Changes: A, X, Y, the ring, its parts, long_block, n_ring, n_part, n_limit, n_some, n_steps, n_add, n_sum, o_from, o_word, m_kind, m_p0, m_p1,
;          m_n, m_from and what send changes.
ring_feed:
	lda long_rings + RG_BLOCKS,x
	bne :+
	rts
:	stx <n_ring
@again:
	ldx <n_ring
	txa				; the first part that wants more
	asl a
	asl a
	tay
	adc long_rings + RG_COUNT,x
	sta <n_limit
@find:
	cpy <n_limit
	bcs @none
	lda long_parts + T_SENT,y
	sec
	sbc long_parts + T_TOTAL,y
	bmi @this
	tya
	clc
	adc #PART_BYTES
	tay
	bra @find
@none:
	jsr part_new
	bcc @again
@done:	rts
@this:
	sty <n_part
	lda <n_place			; how many: up to the step that is wanted,
	clc
	adc <n_upto
	sec
	sbc long_parts + T_ON,y
	bmi @done
	jsr blocks_up
	cmp long_parts + T_TOTAL,y
	bcc :+
	lda long_parts + T_TOTAL,y
:	sec
	sbc long_parts + T_SENT,y
	beq @done
	bmi @done
	sta <n_some
	lda long_rings + RG_READ,x	; ... not what the voice may still read, with some blocks between,
	clc
	adc long_rings + RG_BLOCKS,x
	sec
	sbc #6
	sec
	sbc long_parts + T_AT,y
	sec
	sbc long_parts + T_SENT,y
	beq @done
	bmi @done
	jsr at_most
	lda long_rings + RG_BLOCKS,x	; ... not over the ring's end,
	sec
	sbc long_rings + RG_PUT,x
	jsr at_most
	lda #MOST / BLOCK_BYTES		; ... and what a message carries
	jsr at_most
	lda long_parts + T_SENT,y
	bne :+
	lda long_rings + RG_PUT,x
	sta long_parts + T_START,y
:	lda long_parts + T_LEFT,y
	beq @end
	jsr at_most
	lda long_rings + RG_PUT,x	; The ring's last block says that it goes round there
	clc
	adc <n_some
	cmp long_rings + RG_BLOCKS,x
	bcc @blocks
	dec <n_some
	beq @last
@blocks:
	lda long_parts + T_FROM,y
	sta <m_from
	lda long_parts + T_BANK,y
	jsr ring_send
	ldy <n_part
	bcc @sent
	rts
@end:	; behind the last block: one that says "end"
	ldx #BLOCK_BYTES - 1
:	stz long_block,x		; (a byte too far: nobody has it)
	dex
	bne :-
	lda #1
	sta long_block
	sta <n_some
	jsr ring_send_block
	ldy <n_part
	ldx <n_ring
	bcc @count
	rts
; The ring's last place: this block goes there by itself, with the marks "end" and "loop" in its head: the voice goes round
@last:
	inc <n_some
	lda long_parts + T_FROM,y
	sta <o_from
	lda long_parts + T_BANK,y
	sta <o_from + 2
	ldy #BLOCK_BYTES - 1
:	lda [<o_from],y
	sta long_block,y		; (the same)
	dey
	bpl :-
	lda long_block
	ora #3
	sta long_block
	jsr ring_send_block
	bcs @lost
	ldy <n_part
@sent:
	lda <n_some
	jsr times_9
	adc long_parts + T_FROM,y
	sta long_parts + T_FROM,y
	lda long_parts + T_LEFT,y
	sec
	sbc <n_some
	sta long_parts + T_LEFT,y
	bne @part_goes_on		; That was its last one: with a loop it goes on there
	lda long_parts + T_FLAGS,y
	and #HAS_LOOP
	beq @part_goes_on
	lda long_parts + T_LOOP,y
	jsr times_9
	adc long_parts + T_BEGIN,y
	sta long_parts + T_FROM,y
	lda long_parts + T_BLOCKS,y
	sec
	sbc long_parts + T_LOOP,y
	sta long_parts + T_LEFT,y
@part_goes_on:	ldx <n_ring
@count:
	lda long_parts + T_SENT,y
	clc
	adc <n_some
	sta long_parts + T_SENT,y
	lda long_rings + RG_PUT,x
	clc
	adc <n_some
	cmp long_rings + RG_BLOCKS,x
	bcc :+
	lda #0
:	sta long_rings + RG_PUT,x
	lda long_parts + T_SENT,y	; Its first blocks: where it begins is known now, and its key may go down before all others are sent
	cmp <n_some
	bne :+
	jsr ring_name
:	lda <m_budget			; Does this picture still send?
	bpl @more
	lda <n_upto
	cmp #LONG_USUAL + 1
	bcs @lost
@more:	jmp @again
@lost:	rts

; at_most: Out: n_some = the smaller one of A and n_some. Keeps A, X, Y
at_most:
	cmp <n_some
	bcs :+
	sta <n_some
:	rts

; ring_send: blocks from the ROM to the ring's next place. ring_send_block: the one in long_block.
; In:      n_some = how many, n_ring, m_from = the first one, in the bank A. A16.
; Out:     carry set = no answer.
; Changes: A, X, Y, m_from, m_kind, m_p0, m_p1, m_n, o_word and what send changes.
ring_send_block:
	lda #long_block
	sta <m_from
	lda #0
ring_send:
	sep #$20
	.a8
	sta <m_from + 2
	lda <n_some
	asl a
	adc <n_some
	sta <m_n
	lda #MEMORY
	sta <m_kind
	rep #$20
	.a16
	ldx <n_ring
	lda long_rings + RG_PUT,x
	jsr times_9
	adc long_rings + RG_TO,x
	sta <m_p0			; (and m_p1)
	sep #$20
	.a8
	jsr send
	rep #$20
	.a16
	rts

; rings_name: ring_name for both rings
rings_name:
	ldx #0
	jsr ring_name
	ldx #RING_BYTES
; ring_name: the list of samples says where the next sound begins, as soon as no key can come that wants the old place.
; In:      X = ring, n_place.
; Changes: A, X, Y, IS_NAMED in the part, RG_AGAIN, long_block, n_ring, n_part, n_limit, o_word, m_kind, m_p0, m_p1, m_n, m_from and what send
;          changes.
ring_name:
	lda long_rings + RG_BLOCKS,x
	beq @done
	stx <n_ring
	txa
	asl a
	asl a
	tay
	sty <n_part
	adc long_rings + RG_COUNT,x
	sta <n_limit
@part:
	cpy <n_limit
	bcs @done
	lda long_parts + T_FLAGS,y
	and #IS_NAMED
	beq @this
	tya
	clc
	adc #PART_BYTES
	tay
	bra @part
@this:
	cpy <n_part
	beq :+
	lda <n_place
	sec
	sbc long_parts - PART_BYTES + T_ON,y
	bmi @done
	cmp #3
	bcc @done
:	lda long_parts + T_SENT,y
	beq @done
	lda long_parts + T_START,y
	jsr times_9
	adc long_rings + RG_TO,x
	phy
	pha
	cpy <n_part
	beq @silence
	lda long_parts - PART_BYTES + T_FLAGS,y
	and #IS_BACK
	beq @silence
	ldy long_rings + RG_TO,x
	bra :+
@silence:
	stz long_rings + RG_AGAIN,x
	ldy #SILENCE
:	pla
	jsr ring_list
	ply
	bcs @done
	lda long_parts + T_FLAGS,y
	ora #IS_NAMED
	sta long_parts + T_FLAGS,y
	ldx <n_ring
@done:
	rts

; ring_list: both numbers of the ring in the list of samples: with the even one a note begins, with the odd one a voice comes back that an effect or
; a pause has silenced.
; In:      X = ring, A = where its even number begins, Y = where the odd one leads to: SILENCE, or the ring's beginning when the voice goes on
;          behind a pause.
; Out:     carry set = no answer.
; Changes: A, X, Y, long_block, m_kind, m_p0, m_p1, m_n, m_from and what send changes.
ring_list:
	sta long_block + 1
	sty long_block + 5
	sty long_block + 7
	lda long_rings + RG_TO,x
	sta long_block + 3
	; Nine bytes are three times three: the one in front of them is the high byte of the loop of the number before, that is always the same
	ldy #>RING_E
	cpx #0
	beq :+
	ldy #>SILENCE
	lda long_rings + RG_AGAIN
	beq :+
	lda long_rings + RG_TO
	xba
	and #$00FF
	tay
:	sep #$20
	.a8
	tya
	sta long_block
	stz <m_from + 2
	lda #3
	sta <m_n
	lda #MEMORY
	sta <m_kind
	rep #$20
	.a16
	lda #long_block
	sta <m_from
	lda long_rings + RG_NUMBER,x
	asl a
	asl a
	asl a
	adc #LIST_AT - 1
	sta <m_p0
	sep #$20
	.a8
	jsr send
	rep #$20
	.a16
	rts

; ---------------------------------------------------------------- behind a pause

; ring_back: the song has fallen silent and will go on later: the ring begins anew, from its first block, with what belongs to the step in which the
; voice comes back.
; In:      X = ring, n_place, t_get.
; Changes: A, X, Y, the ring, its parts, long_block, long_since, long_late, long_gone, n_ring, n_part, n_limit, n_some, n_steps, n_add, n_sum,
;          o_from, o_word, m_kind, m_p0, m_p1, m_n, m_from and what send changes.
ring_back:
	lda long_rings + RG_BLOCKS,x
	bne :+
	rts
:	stx <n_ring
@first:
	txa
	asl a
	asl a
	tay
	sty <n_part
	lda long_rings + RG_COUNT,x
	beq @nobody
	cmp #PART_BYTES + 1
	bcc @one
	lda <n_place			; the key behind it is down, too
	sec
	sbc long_parts + PART_BYTES + T_ON,y
	bmi @one
	jsr part_away
	bra @first
@one:
	lda <n_place
	sec
	sbc long_parts + T_ON,y
	sta long_gone
	bpl :+
	lda long_parts + T_FLAGS,y	; its key lies ahead: it waits for it,
	and #IS_BACK
	beq @nobody
	lda #0				; or it was coming back from a pause when this one began
:	sta long_since
	lda long_parts + T_STEPS + 2,y
	bne :+
	lda long_since
	cmp long_parts + T_STEPS,y
	bcs @over
:	jsr voices_before
	sta long_late
	clc
	adc long_gone
	bpl :+
	lda #0
:	sta long_gone			; steps from its key until it comes back
	jsr blocks_in
	pha
	jsr next_key
	pla
	bcs @over
	sta <n_some
	lda long_parts + T_FLAGS,y
	and #HAS_END
	lsr a				; 1
	clc
	adc <n_some
	cmp long_parts + T_TOTAL,y
	bcc @goes_on
@over:
	jsr part_away
@nobody:
	lda long_rings + RG_AGAIN,x
	beq :+
	stz long_rings + RG_AGAIN,x
	lda long_rings + RG_TO,x
	ldy #SILENCE
	jsr ring_list
:	lda #0				; the place of the next part
	ldy <n_part
	bra @rest
@goes_on:
	lda long_since
	cmp #LONG_YOUNG
	bcs @middle
	lda long_parts + T_BASE,y
	beq @block
@middle:
	lda long_parts + T_BASE,y
	clc
	adc <n_some
	jsr block_in_loop
	jsr block_near
@block:
	sta long_parts + T_BASE,y
	lda long_parts + T_STEPS,y
	sec
	sbc long_gone
	sta long_parts + T_STEPS,y
	lda long_parts + T_STEPS + 2,y
	sbc #0
	sta long_parts + T_STEPS + 2,y
	bpl :+
	lda #0
	sta long_parts + T_STEPS,y
	sta long_parts + T_STEPS + 2,y
:	lda <n_place
	clc
	adc long_late
	sta long_parts + T_ON,y
	lda #0
	sta long_parts + T_AT,y
	lda long_parts + T_FLAGS,y
	ora #IS_NAMED | IS_BACK
	sta long_parts + T_FLAGS,y
	jsr part_begins
	lda #1
	sta long_rings + RG_AGAIN,x
	lda long_rings + RG_TO,x
	tay
	jsr ring_list
	ldy <n_part
	lda long_parts + T_TOTAL,y
	pha
	tya
	clc
	adc #PART_BYTES
	tay
	pla
@rest:	; those whose keys come later begin behind it. In: A = place, Y = the first one of them
	ldx <n_ring
	sta <n_some
	stz long_rings + RG_PUT,x
	stz long_rings + RG_READ,x
	stz long_rings + RG_AT,x
	lda <n_part
	clc
	adc long_rings + RG_COUNT,x
	sta <n_limit
@later:
	cpy <n_limit
	bcs @done
	lda <n_some
	sta long_parts + T_AT,y
	lda #0
	sta long_parts + T_BASE,y
	lda long_parts + T_FLAGS,y
	and #HAS_LOOP
	sta long_parts + T_FLAGS,y
	jsr part_begins
	lda long_parts + T_TOTAL,y
	clc
	adc <n_some
	sta <n_some
	tya
	clc
	adc #PART_BYTES
	tay
	bra @later
@done:
	rts

; next_key: does the ring's next key go down before this voice has come back for good? In: X = ring, Y = its first part, long_late, n_place. Out:
; carry set = yes. Changes A. Keeps X, Y
next_key:
	lda long_rings + RG_COUNT,x
	cmp #PART_BYTES + 1
	bcs @there
	lda long_rings + RG_NEXT,x
	bmi @no
	lda long_rings + RG_LEFT + 2,x
	bne @no
	lda long_rings + RG_LEFT,x
	bra :+
@there:	lda long_parts + PART_BYTES + T_ON,y
	sec
	sbc <n_place
:	sec
	sbc long_late
	bmi @yes
	cmp #LONG_APART
	bcs @no
@yes:	sec
	rts
@no:	clc
	rts

; voices_before: the voices come back one in a step, the highest one first, and the first one two steps after the message. In: X = ring. Out: A =
; steps until its own comes. Changes o_from, o_word. Keeps X, Y
voices_before:
	phy
	lda <t_get			; the costs of the voices now: more than 5 = it sounds
	sta <o_from
	lda #$007E
	sta <o_from + 2
	lda #2
	sta <o_word
	ldy #7
@voice:
	tya
	cmp long_rings + RG_VOICE,x
	beq @done
	phy
	lsr a
	tay
	lda [<o_from],y
	bcc :+				; (odd voices have the upper four bits)
	lsr a
	lsr a
	lsr a
	lsr a
:	and #$000F
	cmp #6
	bcc :+
	inc <o_word
:	ply
	dey
	bpl @voice
@done:
	lda <o_word
	ply
	rts

; block_near: a sound can only begin well with a block that needs nothing of the one before it (its filter is 0). Out: A = such a block at most
; LONG_SEARCH away from A, or A itself if there is none. In: A = block, Y = part. Changes long_since, n_steps, n_limit, o_from, o_word. Keeps X, Y
block_near:
	sta long_since
	stz <n_steps			; how far away
@look:
	lda long_since
	sec
	sbc <n_steps
	bmi :+
	jsr @alone
	beq @this
:	lda <n_steps
	cmp #LONG_SEARCH
	bcs @none
	adc long_since
	cmp long_parts + T_BLOCKS,y
	bcs :+
	jsr @alone
	beq @this
:	inc <n_steps
	lda <n_steps
	cmp #LONG_SEARCH + 1
	bcc @look
@none:
	lda long_since
	rts
@this:	lda <n_limit
	rts
@alone:	; In: A = block. Out: zero flag = its filter is 0; n_limit = A
	sta <n_limit
	jsr times_9
	adc long_parts + T_BEGIN,y
	sta <o_from
	lda long_parts + T_BANK,y
	sta <o_from + 2
	lda [<o_from]
	and #$000C
	rts
.a8
