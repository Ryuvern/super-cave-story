; Cave Story for the SNES, by Ryuvern, 2027. Licence: GPLv3, see LICENCES.md
;
; Songs come packed out of the ROM: their strokes through a window of 48 KB in work RAM, the table that says
; which voice would be missed least through one of 16 KB. The same code unpacks both: the direct page register says which one it works on. It runs in the far
; half of work RAM: there is room for it, and it touches the ROM only for the packed bytes and their codes.
;
; A song whose intro and round fit into the window together is one stretch: it is unpacked once, and from then on its reader goes round in work RAM by itself.
; For any other one the window is a ring, and its round is unpacked anew each time.
;
; Two halves: the unpacker (from `unpacker` to `unpacker_bytes`) turns packed bytes into a window; behind it strokes and what it calls take the
; song's strokes out of theirs, group by group, and bring them into the sound chip's ring. The voices' table is taken out by table_ahead in songs.s.

STROKE_WINDOW	= $2000			; in bank $7E, 48 KB up to $DFFF. No linker file knows these places
STROKE_BYTES	= $C000
TABLE_PACKED	= $C000			; in bank $7F, 16 KB up to its end: the voices' table, each row less the one before it (table_ahead)
TABLE_ROOM	= $4000
; The same two for a jingle, beside those of the song that stands. Its strokes: in bank $7E, 3,840 bytes up to its end; the colour lines of the game
; end right in front of them (src/colour/colour.inc, LINES_AT). Not in bank $7F: the readers of the strokes want the low work RAM in the same bank
JINGLE_WINDOW	= $F100
JINGLE_BYTES	= $0F00
TABLE_JINGLE	= $A800			; ... and in bank $7F, 2 KB
TABLE_JINGLE_ROOM = $0800
UNPACK_AT	= $7FB000		; the unpacker itself
UNPACK_MOST	= 896			; bytes that it may have
HAVE_AT		= $7FBF80		; 128 bytes: what the registers of the voices got last
STROKE_MOST	= 12			; bytes of a stroke at the most, and one more
STROKES_MOST	= 100			; strokes of a group
RING_FULL	= 215			; bytes in the sound chip's ring: the 40 behind the reading place are its stack
READY_STEPS	= 125			; a quarter of a second lies ready in it,
FIRST_STEPS	= 35			; ... but only so much before a song begins: the rest follows right behind its START, and the first note
					; need not wait for it
FIRST_GROUP	= 5			; strokes_upto begins with these (the first group has nearly all registers of the chip),
PIECE_STEPS	= 15			; and goes on by so many: 5, 20, 35 (START), 50 ... 125
	.assert (FIRST_STEPS - FIRST_GROUP) .mod PIECE_STEPS = 0 && (READY_STEPS - FIRST_STEPS) .mod PIECE_STEPS = 0, error
COPY_MOST	= 32			; bytes of a copy that are done at once

; A stream: all that the unpacker knows of one packed song or table. Offsets from its place in work RAM (sk, tk; the direct page while it works).
; STREAM_BYTES in main.s is its size
U_FROM		= 0			; 3: its next packed byte
U_LEFT		= 3			; 2: bytes that this stretch still has when unpacked, and U_LEFT_MORE times 32 KB
U_BIT		= 5			; 2: twice the bits of that byte that are used up
U_PUT		= 7			; 2: where the next one goes in the window
U_GET		= 9			; 2: ... and where the reader is
U_AHEAD		= 11			; 2: bytes between the two
U_BEGIN		= 13			; 2: where both go on when they come to U_END: the window's beginning; the round's if the song stays there
U_END		= 15			; 2
U_FAR		= 17			; 2: how far back the last copy began, less one
U_ROUND		= 19			; 3: the round, packed, for a ring: it follows whatever is over
U_ROUND_LEFT	= 22			; 2: its bytes when unpacked
U_ONCE		= 24			; 1: bit 7: intro and round are one stretch
U_WHOLE		= 25			; 1: bit 7: ... and all of it is there
U_COPY		= 26			; 1: bytes that this copy still has
U_SOME		= 27			; 1: strokes: registers that this run still has
U_AT		= 28			; 2: ... the first byte of this one, then the register that comes next. The table: the byte before
U_BEFORE	= 30			; 2: ... twice the context of a stroke behind the one before
U_PLUS		= 32			; 2: what is added to the next byte
U_CODE		= 34			; 2: the code of this symbol,
U_WORD		= 36			; 2: ... and the symbol
U_ROW		= 38			; 4: the table's last row
U_WANT		= 42			; 2: so many bytes shall lie between the two
U_LEFT_MORE	= 44			; 2
U_ROUND_MORE	= 46			; 2: ... of the round
U_FACTS		= 48			; from here on as stream_facts has it
U_LOW		= U_FACTS		; 2: the window
U_SIZE		= U_FACTS + 2		; 2
U_CODES		= U_FACTS + 4		; 2: its codes, as a place in CODES: a word for each context, then those for the distances
U_FARS		= U_FACTS + 6		; 2: ... the first of those
U_HOW		= U_FACTS + 8		; 2: what the next byte is: how_xxx
FACTS_BYTES	= 10
	.assert STREAM_BYTES = U_FACTS + FACTS_BYTES, error
STROKE_CONTEXTS	= 31			; (sound/own/convert/pack.py)
TABLE_CONTEXTS	= 2
COPY_KINDS	= 21

.segment "CODE"
; What is fixed for each of the four streams: window, its size, the place of its codes in CODES, that of its codes for distances, and what its first
; byte is
stream_facts:	.word STROKE_WINDOW, STROKE_BYTES, 0, 2 * STROKE_CONTEXTS, how_first
stream_facts_table:
		.word TABLE_PACKED, TABLE_ROOM, 2 * (STROKE_CONTEXTS + 2), 2 * (STROKE_CONTEXTS + 2 + TABLE_CONTEXTS), how_row

stream_facts_jingle:
		.word JINGLE_WINDOW, JINGLE_BYTES, 0, 2 * STROKE_CONTEXTS, how_first
stream_facts_table_jingle:
		.word TABLE_JINGLE, TABLE_JINGLE_ROOM, 2 * (STROKE_CONTEXTS + 2), 2 * (STROKE_CONTEXTS + 2 + TABLE_CONTEXTS), how_row

unpacker:				; sound_boot copies it to UNPACK_AT
.org UNPACK_AT & $FFFF
; unpack: goes on until U_WANT bytes lie ahead of the reader (a few more can come out), or all of the song is there.
; In:      D = a stream, data bank = that of its window. A8, X16. Called with jsl UNPACK_AT.
; Out:     U_AHEAD = the bytes that lie ready; bit 7 of U_WHOLE: there is nothing more to unpack.
; Changes: A, X, Y, the stream, its window; for strokes also HAVE_AT.
; Cost:    about 184 cycles a byte, measured over the beginnings of six songs. Of 100 bytes about 23 are a symbol of their own, the others come out
;          of copies, and most of the time goes into the loop that copies.
;
; The way of one byte that is its own symbol, from unpack_again round to it, is written out, with one call only: unpack_next asks what the byte is
; (U_HOW), one of the before_xxx says which code it has, unpack_code reads the symbol, and one of the is_xxx is told the byte. That is the call.
.a8
.i16
unpack:
	rep #$20
	.a16
	lda <U_COPY
	and #$00FF
	beq unpack_next
	jmp copy_16
unpack_over:	; the flags are those of U_LEFT: is this stretch over?
	bne unpack_again
	sep #$20
	.a8
	lda <U_ONCE			; is all of it there?
	sta <U_WHOLE
	rep #$20
	.a16
	bmi unpack_enough
unpack_again:
	lda <U_AHEAD
	cmp <U_WANT
	bcc unpack_next
unpack_enough:
	sep #$20
	rtl
	.a16
unpack_new:
	jsr more			; 32 KB more of it?
	bne :+
	jsr anew
	lda <U_LEFT
	bne :+
	jsr more			; (its bytes are twice 32 KB, or four times)
	bra :+
unpack_next:
	lda <U_LEFT
	beq unpack_new
:	ldx <U_HOW			; to the before_xxx of the next byte
	jmp (2,x)
; ... and comes back here, with twice the context: A16, carry clear. The next 8 bits are looked up in the code of this context: an entry has the
; symbol and how many of the bits it takes
unpack_code:
	adc <U_CODES
	tax
	lda f:CODES,x
	sta <U_CODE
	lda [<U_FROM]			; (look_8, written out)
	xba
	ldx <U_BIT
	jmp (@shift,x)
@shift:	.addr @0, @1, @2, @3, @4, @5, @6, @7
@7:	asl a
@6:	asl a
@5:	asl a
@4:	asl a
@3:	asl a
@2:	asl a
@1:	asl a
@0:	xba
	and #$00FF
	asl a
	adc <U_CODE
	tax
	lda f:CODES & $FF0000,x
	sta <U_WORD
	xba				; (done, written out)
	and #$001E
	adc <U_BIT
	cmp #16
	bcc :+
	sbc #16
	inc <U_FROM
:	sta <U_BIT
	lda <U_WORD
	; Bit 15: the byte itself follows, 8 bits; bit 14: a copy; else the symbol is the byte
	bmi @plain
	bit #$4000
	bne copies
@byte:
	sep #$20
	.a8
	clc
	adc <U_PLUS
	ldx <U_PUT
	sta a:0,x
	inx
	cpx <U_END
	bne :+
	ldx <U_BEGIN
:	stx <U_PUT
	ldx <U_HOW
	jsr (0,x)
	rep #$20
	.a16
	inc <U_AHEAD
	dec <U_LEFT
	beq :+
	jmp unpack_again
:	jmp unpack_over
@plain:
	jsr eight
	bra @byte

; A = the symbol: 0 to 20 = a copy from as far back as the last one, 21 to 41 = from a new distance. The number says how long it is (copy_base, and
; copy_extra bits more)
copies:
	and #$00FF
	cmp #COPY_KINDS
	bcc :+
	sbc #COPY_KINDS
:	tax
	php				; (carry set: a new distance)
	lda f:$7F0000 + copy_base,x
	and #$00FF
	sta <U_WORD
	lda f:$7F0000 + copy_extra,x
	and #$00FF
	beq :+
	jsr raw_bits
:	clc
	adc <U_WORD
	sep #$20
	.a8
	sta <U_COPY
	plp				; (A16 again)
	.a16
	bcc copy_16
	ldy <U_FARS
	jsr value
	bne @long
	iny
	iny
	jsr value			; a near one: its other byte is a symbol, too
	bra :+
@long:	xba
	sta <U_FAR
	jsr eight
	ora <U_FAR
:	sta <U_FAR
copy_16:	; as much of the copy as is done at once; U_COPY keeps the rest
	sep #$20
	.a8
	lda <U_COPY
	cmp #COPY_MOST
	bcc :+
	lda #COPY_MOST
:	sta <U_WORD
	stz <U_WORD + 1
	eor #$FF
	sec
	adc <U_COPY
	sta <U_COPY
	rep #$21
	.a16
	lda <U_WORD
	adc <U_AHEAD
	sta <U_AHEAD
	lda <U_LEFT
	sec
	sbc <U_WORD
	bcs :+
	dec <U_LEFT_MORE
	and #$7FFF			; (a few less than nothing, and 32 KB more)
:	pha
	lda <U_PUT
	clc
	sbc <U_FAR
	bcc @round			; below nothing,
	cmp <U_LOW			; ... or before the window
	bcs :+
@round:	clc
	adc <U_SIZE
:	tay
	sep #$20
	.a8
	; From Y to X, byte by byte, for the two may lie over each other; and each byte is told as if it had been a symbol, for the next contexts
	ldx <U_PUT
@byte:	lda a:0,y
	sta a:0,x
	iny
	cpy <U_END
	bne :+
	ldy <U_BEGIN
:	inx
	cpx <U_END
	bne :+
	ldx <U_BEGIN
:	stx <U_PUT
	ldx <U_HOW
	jsr (0,x)
	ldx <U_PUT
	dec <U_WORD
	bne @byte
	rep #$20
	.a16
	pla
	sta <U_LEFT
	jmp unpack_over

; more: 32 KB of this stretch go into U_LEFT, which is empty. Out: Z = there were no more. A16. Changes A. Keeps X, Y
more:
	lda <U_LEFT_MORE
	beq :+
	dec <U_LEFT_MORE
	lda #$8000
	sta <U_LEFT
:	rts

; anew: the round of a ring once more: the packed bytes from its beginning, and all contexts as at the beginning of a song. A16. Changes A, the
; stream, for strokes also HAVE_AT. Keeps X, Y
anew:
	lda <U_ROUND
	sta <U_FROM
	lda <U_ROUND + 1
	sta <U_FROM + 1
	lda <U_ROUND_LEFT
	sta <U_LEFT
	lda <U_ROUND_MORE
	sta <U_LEFT_MORE
	stz <U_BIT
	stz <U_AT
	stz <U_BEFORE
	lda <U_CODES
	bne :+				; (the table has no registers)
.repeat 8, v
	sta f:HAVE_AT + 16 * v
.endrepeat
:	rts

; ---- Symbols of copies, and what stands beside a symbol. A16, X16. All of them but look_8 move U_FROM and U_BIT on, behind what they have read
; symbol: reads one symbol. In: U_CODE. Out: A = its entry, the flags after it. Changes X
symbol:
	jsr look_8
	asl a
	adc <U_CODE
	tax
	lda f:CODES & $FF0000,x
	pha
	xba
	and #$001E
	jsr done
	pla
	rts
; value: a symbol that is a number. In: Y = its code, as a place in CODES. Out: A = 0 to 255, the flags after it. Changes X. Keeps Y
value:
	tyx
	lda f:CODES,x
	sta <U_CODE
	jsr symbol
	bmi eight
	and #$00FF
	rts
; eight: Out: A = the next 8 bits, the flags after it. Changes X
eight:
	jsr look_8
	inc <U_FROM			; (a piece never crosses a border of 64 KB)
	and #$00FF
	rts
; raw_bits: In: A = 1 to 7. Out: A = so many bits. Changes X, Y
raw_bits:
	pha
	eor #$FFFF
	sec
	adc #8
	tay
	jsr look_8
:	lsr a
	dey
	bne :-
	ply
	pha
	tya
	asl a
	jsr done
	pla
	rts
; done: so many bits are used up. In: A = twice their number, 16 at the most. Changes A, U_BIT, U_FROM. Keeps X, Y
done:
	clc
	adc <U_BIT
	cmp #16
	bcc :+
	sbc #16
	inc <U_FROM
:	sta <U_BIT
	rts
; look_8: Out: A = the next 8 bits, which stay the next. Changes X
look_8:
	lda [<U_FROM]
	xba
	ldx <U_BIT
	jmp (@shift,x)
@shift:	.addr @0, @1, @2, @3, @4, @5, @6, @7
@7:	asl a
@6:	asl a
@5:	asl a
@4:	asl a
@3:	asl a
@2:	asl a
@1:	asl a
@0:	xba
	and #$00FF
	rts

; A copy's length by its number: from here on, and so many bits more that say how much is added. (There are COPY_KINDS numbers: the last byte of
; copy_extra belongs to none)
copy_base:	.byte 1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 12, 14, 18, 22, 30, 38, 54, 70, 102, 134, 198
copy_extra:	.byte 0, 0, 0, 0, 0, 0, 0, 0, 0, 1, 1, 2, 2, 3, 3, 4, 4, 5, 5, 6, 6, 0

; ---- What a byte is
; Two routines each. The first one, is_xxx, is told the byte that has just come out: A8, it keeps Y. The second one, before_xxx, says twice the
; context of the byte that comes and sets U_PLUS: A16, it goes on in unpack_code.
; A stroke: a first byte (address, voices, steps), its order, then as many values as the order says, or one more byte behind ON and ROOM. The table:
; rows of four bytes, all alike.
how_first:	.addr is_first, before_first
how_order:	.addr is_order, before_order
how_value:	.addr is_value, before_value
how_more:	.addr is_more, before_more
how_row:	.addr is_row, before_row

.a8
; The first byte of a stroke. For a run this byte is the first register's address
is_first:
	sta <U_AT
	ldx #how_order
	stx <U_HOW
	rts
; Its order: under 16 a run of registers, else one of WAIT, OFF, ON, EON, ROOM
is_order:
	cmp #16
	bcs @other
	lsr a
	inc a
	sta <U_SOME
	ldx #how_value
	stx <U_HOW
	rts
@other:	rep #$20
	.a16
	and #$000F
	tax
	lda f:$7F0000 + order_context,x
	sta <U_BEFORE
	lda f:$7F0000 + order_how,x
	sta <U_HOW
	sep #$20
	.a8
	rts
; A value of a run: it is noted in HAVE_AT, for volumes are told as the difference to what the register had
is_value:
	ldx <U_AT
	sta f:HAVE_AT,x
	inc <U_AT
	dec <U_SOME
	bne :+
	ldx #2 * 1
	stx <U_BEFORE
; The byte behind ON or ROOM
is_more:
	ldx #how_first
	stx <U_HOW
:	rts
; A byte of the voices' table
is_row:
	sta <U_AT
	rts
order_context:	.word 0, 2 * 2, 2 * 3, 2 * 4, 2 * 4, 0, 0, 0		; behind WAIT, OFF, ON, EON, ROOM
order_how:	.addr how_first, how_first, how_more, how_first, how_more, how_first, how_first, how_first

.a16
; Contexts 0 to 4: the first byte, by what the stroke before it was
before_first:
	lda <U_BEFORE
	stz <U_PLUS
	clc
	jmp unpack_code
; Contexts 5 to 20: the order, by the lower half of the first byte
before_order:
	lda <U_AT
	and #$000F
	asl a				; (carry clear)
	adc #2 * 5
	stz <U_PLUS
	jmp unpack_code
; Contexts 21 to 28: a value, by its register. 21 and 22 are the two volumes: their old value is added
before_value:
	lda <U_AT
	and #$0007
	cmp #2
	bcc @volume
	stz <U_PLUS
	asl a
	adc #2 * 21
	jmp unpack_code
@volume:
	asl a
	adc #2 * 21
	tay
	ldx <U_AT			; from what stands there
	lda f:HAVE_AT,x
	sta <U_PLUS
	tya
	jmp unpack_code
; Contexts 29 and 30: the byte behind ON or ROOM
before_more:
	lda <U_BEFORE			; that of ON or ROOM
	clc
	adc #2 * 26
	stz <U_PLUS
	jmp unpack_code
; The table's two contexts: is the byte before it 0 or not?
before_row:
	stz <U_PLUS
	lda <U_AT
	and #$00FF
	beq :+
	lda #2 * 1
:	clc
	jmp unpack_code
unpacker_bytes = * - (UNPACK_AT & $FFFF)
	.assert unpacker_bytes <= UNPACK_MOST, error, "the unpacker does not fit into its place"
.reloc
.a8

; stream_new: a stream begins with a song. Nothing is unpacked yet.
; In:      Y = the stream, sk or tk; X = its facts, counted from stream_facts on; o_from = where the record has its two addresses; o_left, o_word =
;          the bytes of intro and round when unpacked, the lowest 16 bits of them; carry set = the two are one stretch. A16, X16, data bank 0.
; Changes: A, X, Y, the stream, o_three.
.a16
stream_new:
	php
	phy
	lda #FACTS_BYTES / 2
	sta <o_three
:	lda f:stream_facts,x
	sta a:U_FACTS,y
	iny
	iny
	inx
	inx
	dec <o_three
	bne :-
	plx
	ldy <o_from
	lda [<s_record],y
	sta a:U_FROM,x
	iny
	lda [<s_record],y
	sta a:U_FROM + 1,x
	iny
	iny
	stz a:U_ONCE,x			; (and U_WHOLE)
	stz a:U_COPY,x			; (and U_SOME)
	lda [<s_record],y
	sta a:U_ROUND,x
	iny
	lda [<s_record],y
	sta a:U_ROUND + 1,x
	stz a:U_BIT,x
	stz a:U_AHEAD,x
	stz a:U_FAR,x
	stz a:U_AT,x
	stz a:U_BEFORE,x
	stz a:U_LEFT_MORE,x		; (whoever has more than 64 KB says so afterwards)
	stz a:U_ROUND_MORE,x
	stz a:U_ROW,x
	stz a:U_ROW + 2,x
	lda #4				; (a row of the table. The strokes say themselves how many: group_look)
	sta a:U_WANT,x
	lda <o_word
	sta a:U_ROUND_LEFT,x
	lda a:U_LOW,x
	sta a:U_PUT,x
	sta a:U_GET,x
	sta a:U_BEGIN,x
	clc
	adc a:U_SIZE,x
	sta a:U_END,x
	lda <o_left
	sta a:U_LEFT,x
	plp				; (A16 again)
	; One stretch: its reader goes round in the window from the end of the round to its beginning
	bcc @ring
	adc a:U_LOW,x			; (one too many)
	dec a
	sta a:U_BEGIN,x
	clc
	adc <o_word
	sta a:U_END,x
	lda <o_left
	clc
	adc <o_word
	sta a:U_LEFT,x
	lda #$0080
	sta a:U_ONCE,x
@ring:	rts
.a8

.segment "WRAMCODE"
; strokes: strokes for the sound chip's ring, until a quarter of a second lies ready or the ring is full. They do not ask whether this picture may
; still send: they are few, and the song must never wait for them.
; In:      g_ready = steps that shall lie ready; s_place, o_read as look has left them. A8, X16, data bank 0.
; Changes: A, X, Y, ring_picture, all g_xxx but g_ready, s_broken, s_place if the ports have gone round, sk, e_log, e_events, e_quiet, e_quiets,
;          e_place, and what unpack, thirds and send change.
strokes:
	; Is the ring empty, and the song said to be before the group that was read last? Then this program was away for so long that the ports have
	; counted once round, 256 steps: they are added
	lda <g_written
	cmp <o_read
	bne @ready
	rep #$20
	.a16
@round:	lda <g_last
	sec
	sbc <s_place
	bmi @ready
	cmp #4
	bcc @ready
	lda <s_place
	clc
	adc #256
	sta <s_place
	bra @round
@ready:	sep #$20
	.a8
	phb
	lda #$7E
	pha
	plb
	stz <g_new
@group:
	lda <g_bytes
	bne @known
	jsr group_look
	bcs @no_more			; nonsense: see there
@known:
	rep #$20
	.a16
	lda <g_step
	sec
	sbc <s_place
	bmi :+				; (it is too late already)
	cmp <g_ready
	bcs @no_more
:	sep #$20
	.a8
	lda <g_written			; bytes that lie in the ring and are not read yet
	sec
	sbc <o_read
	clc
	adc <g_new
	bcs @no_more
	adc <g_bytes
	bcs @no_more
	cmp #RING_FULL + 1
	bcs @no_more
	jsr group_take
	bra @group
@no_more:
	sep #$20
	.a8
	plb
	lda <g_new
	beq :+
	jmp strokes_send
:	rts

; group_look: the next group of strokes, in the window: how long it is. A group is all that happens in one step; its last stroke is WAIT, which says
; when the next one comes. As much is unpacked as that takes.
; In:      sk. A8, X16, data bank $7E.
; Out:     g_bytes = its bytes, g_steps = steps from it to the one behind it. Carry set = these are no strokes (that would be a damaged ROM, and
;          must not hold up the game): s_broken.
; Changes: A, X, Y, g_bytes, g_steps, g_seen, g_count, g_part, g_first, s_broken, what unpack changes, and what room_seen changes.
.macro STROKE_NEXT
	inx
	cpx a:sk + U_END
	bne :+
	ldx a:sk + U_BEGIN
:
.endmacro
group_look:
	ldx a:sk + U_GET
	stz <g_seen
	stz <g_seen + 1
	lda #STROKES_MOST + 1
	sta <g_count
@stroke:
	dec <g_count
	beq @nonsense
	lda a:sk + U_WHOLE		; Do enough bytes lie ready for the longest stroke? If not: unpack
	bmi @there
	rep #$20
	.a16
	lda a:sk + U_AHEAD
	sec
	sbc <g_seen
	cmp #STROKE_MOST
	bcs :+
	lda <g_seen
	adc #STROKE_MOST
	sta a:sk + U_WANT
	sep #$20
	phx
	phd
	pea sk
	pld
	jsl UNPACK_AT
	pld
	plx
	bra @there
:	sep #$20
	.a8
@there:
	lda a:0,x			; address, voices, steps
	sta <g_first
	STROKE_NEXT
	lda a:0,x			; order
	STROKE_NEXT
	cmp #16
	bcc @run
	beq @wait
	cmp #20
	beq @one_more			; ON
	cmp #24
	beq @room
	bcs @nonsense
	lda #2				; OFF, EON
@seen:	clc
	adc <g_seen
	sta <g_seen
	bcc @stroke
@nonsense:
	inc <s_broken
	sec
	rts
@room:
	lda a:0,x
	jsr room_seen
@one_more:
	STROKE_NEXT
	lda #3
	bra @seen
@run:	; 1 to 8 registers
	rep #$21
	.a16
	and #$00FF
	lsr a				; the number of registers, less one
	pha
	stx <g_part
	; X goes over the values, round the window's end if need be
	sec
	adc <g_part
	cmp a:sk + U_END
	bcc :+
	sbc a:sk + U_END
	clc
	adc a:sk + U_BEGIN
:	tax
	pla
	sep #$20
	.a8
	clc
	adc #3
	bra @seen
@wait:
	lda <g_first
	beq @nonsense
	sta <g_steps
	lda <g_seen
	clc
	adc #2
	sta <g_bytes
	clc
	rts

; group_take: the group that has been looked at goes into the picture of the ring, behind the last one. strokes_send brings it to the chip.
; In:      what group_look has left. A8, X16, data bank $7E.
; Changes: A, X, Y, ring_picture, g_step, g_last, g_new, g_bytes (0), sk, e_place, e_quiets.
group_take:
	rep #$20
	.a16
	lda <g_step
	sta <g_last
	clc
	adc <g_steps
	sta <g_step
	lda <g_written
	and #$00FF
	sec
	adc <g_new
	and #$00FF
	clc
	adc #ring_picture
	tay
	sty e_place
	lda <g_bytes
	and #$00FF
	eor #$FFFF
	sec
	adc a:sk + U_AHEAD		; (once the whole song is there nobody asks for this)
	sta a:sk + U_AHEAD
	ldx a:sk + U_GET
	sep #$20
	.a8
	lda <g_new
	clc
	adc <g_bytes
	sta <g_new
@byte:	lda a:0,x
	sta a:0,y
	inx
	cpx a:sk + U_END
	bne :+
	ldx a:sk + U_BEGIN
:	iny
	cpy #ring_picture + 256
	bcc :+
	ldy #ring_picture
:	dec <g_bytes			; (0 at the end: the next group has not been looked at)
	bne @byte
	stx a:sk + U_GET
	ldx e_quiets
	bne @quiet
	rts
@quiet:	; strokes that open the echo too early: room_seen
	dex
	lda e_quiet,x
	clc
	adc e_place			; (the picture of the ring fills a page)
	rep #$20
	.a16
	and #$00FF
	tay
	sep #$20
	.a8
	lda #NO_REGISTER
	sta ring_picture,y
	cpx #0
	bne @quiet
	stx e_quiets
	rts

; strokes_send: the new bytes in the picture of the ring go to the chip, in messages that end with its page and carry a multiple of three.
; In:      g_new = how many, not 0; g_written = the last one that the chip has. A8, X16, data bank 0.
; Changes: A, X, Y, g_new, g_written, g_named, g_end, g_part, m_kind, m_p0, m_p1, m_n, m_from and what thirds and send change.
strokes_send:
	lda #SONG
	sta <m_kind
@message:
	lda <g_written
	inc a
	sta <m_p0
	eor #$FF			; bytes to the end of the page, less one
	cmp <g_new
	bcs @rest
	inc a
	bne @some			; (never 0 here: g_new is at least 1 and the page has 256)
@rest:	lda <g_new
@some:	cmp #MOST
	bcc :+
	lda #MOST
:	sta <g_part
	clc
	adc <g_written
	sta <g_end
	lda <g_new
	sec
	sbc <g_part
	sta <g_new
	beq @all_named
	lda <g_named			; More comes: these groups are not named yet
	bra @names_come
@all_named:	lda <g_end
	sta <g_named
@names_come:	sta <m_p1
	lda <g_part
	jsr thirds			; A = third of it, m_rest = 0 to 2 over
	sta <m_n
	lda <m_rest
	beq @whole
	inc <m_n
	eor #3				; so many bytes more: 1 over wants 2, 2 over want 1
	cmp <m_p0
	beq @back
	bcs @whole			; at the page's beginning: they come from behind, nobody reads them before they are written over
@back:	eor #$FF
	sec
	adc <m_p0			; from a little earlier: these bytes lie there already
	sta <m_p0
@whole:
	rep #$20
	.a16
	lda <m_p0
	and #$00FF
	clc
	adc #ring_picture
	sta <m_from
	sep #$20
	.a8
	stz <m_from + 2
	jsr send
	lda <g_end
	sta <g_written
	lda <g_new
	bne @message
	rts
