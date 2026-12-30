; Cave Story for the SNES, by Ryuvern, 2027. Licence: GPLv3, see LICENCES.md
;
; Jingles: short songs that play while the song before them stands, which then goes on where it was. A jingle is a
; song like any other. What is special is what becomes of the song below it:
;	aside		The song stands (PAUSE). The sound chip puts away what it knows of it, with a few bytes of its own program
;			(sound/own/driver/park.asm); the main CPU copies its variables, the strokes that lie in the chip's ring, and the rows of
;			its voices' table into the far half of work RAM.
;	the jingle	Its sounds lie behind those of the song, wherever that ends: most songs leave room enough, and nothing has to be loaded
;			again. Else they lie as high as they can, over the last sounds of the song. If its echo is as long as the song's, the
;			echo unit goes on as it is; else it has a piece of memory of its own.
;	back		As soon as the jingle is over, or the game wants the song before: what was written over is loaded again, the echo unit
;			gets the song's memory, then all else is put back. If the game asks later than that, the song goes on at once.
; A song that has only just begun (it still loads, or its echo is not heard yet) and one with long sounds are not put aside: they begin anew.

JINGLE_AT	= $0E00			; there a jingle's sounds begin if it plays by itself; so say its list and its loads (JINGLE in
					; sound/own/convert/samples.py)
R_OVER		= 37			; its record: the step at which it is over,
R_SOUNDS	= 46			; ... the bytes of its sounds
PARK_FAR	= UNPACK_AT + UNPACK_MOST	; what is put away: behind the unpacker, up to HAVE_AT
SONG_BYTES	= song_ends - song_begin	; its variables in the direct page,
REST_BYTES	= song_rest_end - song_rest	; ... and the others
ROWS_BYTES	= 4 * (ROWS_AHEAD + ROWS_MORE - 1)	; the voices' table as far as it can lie ready (table_ahead: t_ahead)
far_song	= PARK_FAR
far_rest	= far_song + SONG_BYTES
far_rows	= far_rest + REST_BYTES
far_ring	= far_rows + ROWS_BYTES
far_have	= far_ring + 256
far_list	= far_have + 128	; the jingle's list of samples as it holds over this song
FAR_LIST_MOST	= 184
	.assert far_list + FAR_LIST_MOST <= HAVE_AT, error, "songs that are put away need more room"
PARK_AWAY	= 0
PARK_BACK	= 1
ECHO_MARGIN	= 8			; steps more than the echo's old length until it uses its new one: an order may reach the chip most of a
					; picture after o_clock

; a_echo: what the echo unit still needs before the song may go on
A_READY		= 0
A_CLEARS	= 1			; it has the song's memory again, and has to go through it once: something else lies there
A_SWITCHES	= 2			; it still uses its old length

.macro FAR_COPY from, from_bank, to, to_bank, bytes
	ldx #.loword(from)
	ldy #.loword(to)
	lda #bytes - 1
	mvn #from_bank, #to_bank
.endmacro

; Registers: A8, X16 on the way in and out, D = sound_page, data bank 0, unless a head says something else.
.segment "CODE"
.a8
.i16
; song_aside: the song in the chip, which stands, makes room for a jingle: its variables go into the far half of work RAM, and the chip puts away
; its own.
; Out:     a_song = its number, 0 = there is none to come back to.
; Changes: A, X, Y, a_song, a_from, a_to, a_chip, a_page, a_edl, a_read, s_edl, ak, the bytes from far_song to far_list, and what some_bytes, park
;          and look change.
song_aside:
	ldx a_song
	bne @none			; a jingle after a jingle: it is away already
	lda <s_state
	cmp #S_RETURNS
	beq @again
	cmp #S_PLAYS
	bne @none
	lda <e_left
	bne @none
	ldx longs_at
	bne @none
	lda [<s_record]
	and #4
	bne @none			; a jingle by itself is no song to come back to
	ldx #$FFFF
	stx a_from
	stz a_to
	stz a_to + 1
	stz a_chip
	bra @copy
@none:	rts
@again:	; (what another jingle wrote over and has not been loaded yet stays on the list)
	lda a_echo
	beq @copy
	lda #$FF			; nobody knows where the echo unit is just now
	sta s_edl
@copy:
	ldx <s_song
	stx a_song
	ldy #R_ESA
	lda [<s_record],y
	sta a_page
	iny
	lda [<s_record],y
	sta a_edl
	phb
	rep #$20
	.a16
	FAR_COPY sound_page + song_begin, 0, far_song, ^PARK_FAR, SONG_BYTES
	FAR_COPY song_rest, 0, far_rest, ^PARK_FAR, REST_BYTES
	FAR_COPY ring_picture, 0, far_ring, ^PARK_FAR, 256
	FAR_COPY HAVE_AT, ^HAVE_AT, far_have, ^PARK_FAR, 128
	ldx <t_get			; the rows of the table that lie ready, wherever they are in their window
	ldy #.loword(far_rows)
	lda #TABLE_WINDOW + TABLE_BYTES
	sec
	sbc <t_get
	cmp #ROWS_BYTES
	bcs @one
	pha
	dec a
	mvn #0, #^PARK_FAR
	pla
	eor #$FFFF			; (bytes that are left, less one)
	clc
	adc #ROWS_BYTES
	ldx #TABLE_WINDOW
	bra :+
@one:	lda #ROWS_BYTES - 1
:	mvn #0, #^PARK_FAR
	sep #$20
	.a8
	plb
	lda a_chip
	bne @done
	; The chip's half
	ldx #GUEST_AT
	stx <ak + K_TO
	ldx #.loword(GUEST)
	stx <ak + K_FROM
	lda #^GUEST
	sta <ak + K_FROM + 2
	ldx #GUEST_BYTES
	stx <ak + K_LEFT
:	ldx #ak
	jsr some_bytes
	bcs @done			; (the chip is silent: chip_watch begins anew)
	ldx <ak + K_LEFT
	bne :-
	inc a_chip
	lda #PARK_AWAY
	jsr park
	jsr look
	lda <o_read
	sta a_read
	rts
@done:
	rts

; park: the chip's half: the little program at GUEST_AT puts away what the driver knows of the song, or brings it back. In three messages, so that none
; keeps the chip from its clock for long: the records of four voices, those of the other four, the rest.
; In:      A = PARK_AWAY, PARK_BACK.
; Changes: A, X, Y, m_p0, m_p1, m_kind, m_n and what send changes.
park:
	sta <m_p1
	lda #$70
	jsr @part
	lda #$30
	jsr @part
	lda #$80
@part:	sta <m_p0
	lda #PARK
	sta <m_kind
	lda <m_p1
	pha
	jsr send_short
	pla
	sta <m_p1
	rts

; jingle_place: where the sounds of a new song lie. Only for a jingle over a song (s_end is that song's) is it another place than its record says.
; In:      s_record, a_song, for a jingle also s_end, s_edl, s_page, a_page, a_edl. A16, X16.
; Out:     a_off = what is added to all addresses of its sounds, a_own = it has an echo of its own length, w_page = the page of its echo's memory.
; Changes: A, X, Y, a_from, a_to, o_left, o_word.
.a16
jingle_place:
	stz a_off
	lda a_song
	bne :+
	ldy #R_ESA			; by itself, as all other songs: what its record says
	lda [<s_record],y
	sta w_page
	lda #1
	sta a_own
	rts
:	ldy #R_EDL
	lda [<s_record],y
	and #$00FF
	sta <o_word
	sep #$20
	.a8				; Has its echo the length that the unit has, and is that the song's memory? Then it goes on in it
	cmp s_edl
	bne :+
	lda s_page			; (still that of the song, or already that of another jingle)
	cmp a_page
:	rep #$20
	.a16
	beq @shares
	jsr @own_echo
	bra @place
@shares:
	lda #EFFECTS_FROM
	sta <o_left
	sep #$20
	stz a_own
	rep #$20
@place:
	ldy #R_SOUNDS
	lda [<s_record],y
	sta <o_word
	clc
	adc <s_end			; Is there room behind the song?
	bcs @over
	adc #255			; (its echo begins with a page)
	bcs @over
	cmp <o_left
	bcs @over
	lda <s_end
	bra @there
@over:	; no: over its last sounds. Its echo's memory must stay as it is only if the echo goes on in it
	lda a_own
	and #$00FF
	bne @high
	lda a_edl			; (neither of them has an echo: nothing is in the way)
	and #$00FF
	beq @high
	lda a_page - 1
	and #$FF00
	sec
	sbc <o_word
	bcc @other
	cmp #JINGLE_AT
	bcs :+
@other:	jsr @own_echo			; so low that there is no room below it: then it gets an echo of its own all the same
@high:	lda <o_left
	sec
	sbc <o_word
:	cmp a_from
	bcs :+
	sta a_from
:	ldx <s_end			; (whatever lies between there and its end: only its sounds count)
	stx a_to
@there:	; A = where its sounds begin
	pha
	sec
	sbc #JINGLE_AT
	sta a_off
	pla
	clc
	adc <o_word
	clc
	adc #255
	xba
	sta w_page			; (the byte behind it does no harm)
	rts
@own_echo:	; Out: a_own = 1, o_left = as high as its echo's memory can begin
	ldy #R_EDL
	lda [<s_record],y
	and #$00FF			; 2 KB for each 16 ms
	xba
	asl a
	asl a
	asl a
	sta <o_left
	lda #EFFECTS_FROM
	sec
	sbc <o_left
	and #$FF00
	sta <o_left
	sep #$20
	.a8
	lda #1
	sta a_own
	rep #$20
	.a16
	rts

; jingle_list: the first load of a jingle over a song: its list, with the addresses of its sounds as they are now. Behind the list lie the blocks
; for the way back (bridge in sound/own/convert/samples.py): they are samples, no addresses, and stay as they are, also where they lie. The list
; ends at the first block that it names.
; In:      s_record, a_off. A16, X16.
; Out:     lk = the load, out of far_list; l_next is one more.
; Changes: A, X, Y, far_list, o_from, o_left.
jingle_list:
	ldy #RECORD_BYTES + L_ROM
	lda [<s_record],y
	sta <o_from
	iny
	lda [<s_record],y
	sta <o_from + 1
	ldy #RECORD_BYTES + L_BYTES
	lda [<s_record],y
	sta <lk + K_LEFT
	sta <o_left			; the end of the list, until a block is named
	ldy #0
@word:	tyx
	lda [<o_from],y
	cpy <o_left
	bcs @put
	cmp #JINGLE_AT			; (below it are the driver's silence and the blocks)
	bcc @low
	clc
	adc a_off
	bra @put
@low:	cmp #SONG_FIRST
	bcc @put			; the driver's silence
	pha
	sec
	sbc #SONG_FIRST
	cmp <o_left
	bcs :+
	sta <o_left
:	pla
@put:	sta f:far_list,x
	iny
	iny
	cpy <lk + K_LEFT
	bcc @word
	lda #.loword(far_list)
	sta <lk + K_FROM
	lda #SONG_FIRST
	sta <lk + K_TO
	sep #$20
	.a8
	lda #^far_list
	sta <lk + K_FROM + 2
	inc <l_next
	rep #$20
	.a16
	rts
.a8

; jingle_echo: a jingle that shares the song's echo begins: only what is told to the filter and the volumes changes. Changes A, X, Y and what
; chip_record changes.
jingle_echo:
	ldy #R_EFB
	lda #$0D
	jsr chip_record
	ldy #R_EVOL
	lda #$2C
	jsr chip_record
	ldy #R_EVOL + 1
	lda #$3C
	jsr chip_record
	jmp filter_tell

; jingle_goes_on: the jingle plays, over a song. Is it over? Then song_back. Changes A, X, Y, and then what song_back changes.
jingle_goes_on:
	ldy #R_OVER
	rep #$20
	.a16
	lda <s_place
	bmi :+				; (before its first step)
	cmp [<s_record],y
:	sep #$20
	.a8
	bmi @no				; (a jingle has less than 32,768 steps)
	jmp song_back
@no:	rts

; song_back: the song that was put aside is the one in the chip again: what it still needs is brought by song_returns. It stands.
; Out:     s_state = S_RETURNS.
; Changes: A, X, Y, all that song_aside had put away (the variables from song_begin to song_ends and from song_rest to song_rest_end, ring_picture,
;          HAVE_AT, the rows in TABLE_WINDOW), s_stands, s_silent, a_song, a_off, ak, a_soft, a_next, a_round, a_high, a_echo, w_page, and what look
;          and send change.
song_back:
	lda #STANDS_MUSIC
	jsr music_stands
	phb
	rep #$20
	.a16
	FAR_COPY far_song, ^PARK_FAR, sound_page + song_begin, 0, SONG_BYTES
	FAR_COPY far_rest, ^PARK_FAR, song_rest, 0, REST_BYTES
	FAR_COPY far_ring, ^PARK_FAR, ring_picture, 0, 256
	FAR_COPY far_have, ^PARK_FAR, HAVE_AT, ^HAVE_AT, 128
	FAR_COPY far_rows, ^PARK_FAR, TABLE_WINDOW, 0, ROWS_BYTES
	lda <t_put
	sec
	sbc <t_get
	and #TABLE_BYTES - 1
	clc
	adc #TABLE_WINDOW
	sta <t_put
	lda #TABLE_WINDOW
	sta <t_get
	lda <o_clock
	sta <s_silent
	stz a_song
	stz a_off
	stz <ak + K_LEFT
	stz <f_time			; it comes back at full volume, as in the original
	sep #$20
	.a8
	plb
	lda <f_step
	sta a_soft
	stz <f_step
	lda #S_RETURNS
	sta <s_state
	stz a_next
	stz a_round
	lda #1				; first what lies high,
	sta a_high
	stz a_echo
	lda s_edl
	cmp a_edl
	bne :+
	lda s_page
	cmp a_page
	beq @done
:
	; ... and the echo unit gets the song's memory and length
	jsr echo_silent
	lda a_page
	sta w_page
	lda a_edl
	jsr echo_length
	lda #A_SWITCHES
	sta a_echo
@done:
	rts

; echo_returns: the echo unit on its way back to the song: first it has to use the song's length, then it goes once through its memory. Asked again
; and again.
; Out:     carry set = the echo unit is not ready for the song yet.
; Changes: A, X, Y, a_echo and what echo_writes changes.
echo_returns:
	lda a_echo
	beq @ready
	rep #$20
	.a16
	lda <o_clock
	sec
	sbc <e_dry
	sep #$20
	.a8
	bmi @no
	lda [<s_record]
	and #1
	beq @there			; a song without echo: nothing is ever written
	dec a_echo
	beq @ready
	jsr echo_writes
@no:	sec
	rts
@there:	stz a_echo
@ready:	clc
	rts

; song_returns: a song on its way back gets what the jingle has written over, as much as this picture has time for: first what lies high (a_high =
; 1), meanwhile the echo gets ready; then the chip its own variables; then what lay below GUEST_END. At last it plays on, unless something keeps it
; standing (s_stands).
; Out:     carry clear = it is there again, s_state is S_PLAYS; carry set = there is more to do, but a new picture has begun, the echo still needs
;          time or the chip is silent.
; Changes: A, X, Y, ak, the a_xxx of the way back, s_state, o_read, g_new, g_written, and what some_bytes, park, strokes_send, song_resumes and look
;          change.
song_returns:
	lda a_high			; the echo unit gets ready meanwhile
	beq :+
	jsr echo_returns
:	ldx <ak + K_LEFT
	bne @go
	jsr back_next
	ldx <ak + K_LEFT
	bne @go
	bcc @skips
	lda a_high
	beq @over
	jsr echo_returns
	bcs @later
	; Now the chip gets back all that it knew, and with it the bytes that it has to know again: they lie where the jingle's list was
	lda #PARK_BACK
	jsr park
	stz a_chip
	lda a_read			; where it reads its strokes. (Its port may still show where it was in those of the jingle: it answers before it does the work)
	sta <o_read
	lda <g_written
	sec
	sbc <o_read
	sta <g_new
	beq :+
	lda <o_read
	sta <g_written
	jsr strokes_send
:	lda a_soft
	beq :+
	stz <m_p0			; full volume
	lda #LOUD
	sta <m_kind
	jsr send_short
:	stz a_high
	stz a_next
	stz a_round
	bra song_returns
@go:
	ldx #ak
	jsr some_bytes
	lda <m_lost
	cmp #SILENT_CHIP
	bcs @later
@skips:	jsr picture_over
	bcc song_returns
@later:	sec
	rts
@over:	; it is there again
	lda #S_PLAYS
	sta <s_state
	lda <s_stands
	bne :+
	jsr song_resumes
:	clc
	rts

; back_next: the next piece of what jingles have written over. The loads of the song are looked through from the last one that it had to its first,
; and each brings only what no later one has brought: some of them take turns in one place, and Plantation of Modern has had 60 KB after a
; minute, 128 KB after its round, in a place of 21 KB. a_gaps holds what is still missing. Nothing of it hangs on the order, for the song stands.
; In:      a_round = 0: a new search, in the bytes that a_high says.
; Out:     ak = the piece. Carry set = that was all; clear and K_LEFT = 0: only looked so far, once more, please.
; Changes: A, X, Y, a_next, a_round, a_many, a_gaps, o_from, o_left, o_word.
back_next:
	lda a_round
	bne @look
	; It begins: one gap, from what lies high or from what lies below GUEST_END
	ldx a_from
	ldy a_to
	lda a_high
	bne :+
	ldx #SONG_FIRST
	ldy #GUEST_END
:	stx a_gaps
	sty a_gaps + 2
	ldx #0
	cpy a_gaps			; (a jingle behind the end of its song has written over nothing)
	bcc :+
	beq :+
	ldx #GAP_BYTES
:	stx a_many
	lda <l_next			; first those of a round, if the song has begun one, then all of its first pass
	sta a_next
	inc a_round
	lda l_rounds
	bne @look
@pass:	lda #2
	sta a_round
@look:
	ldx a_many
	beq @none			; everything is there
	lda a_round
	lsr a
	bcc @first
	ldy #R_LOADS_ROUND
	lda [<s_record],y
	cmp a_next
	bcc @load
	ldy #R_LOADS
	lda [<s_record],y
	sta a_next
	bra @pass
@none:	sec
	rts
@first:	lda a_next
	beq @none
@load:	lda a_next
	dec a
	rep #$20
	.a16
	and #$00FF
	jsr load_entry			; o_from = the load
	ldy #L_TO
	lda [<o_from],y
	sta <ak + K_TO
	ldy #L_BYTES
	clc
	adc [<o_from],y
	sta <o_left			; its end
	ldx #0
@gap:	lda a_gaps,x
	cmp <o_left
	bcs :+
	lda <ak + K_TO
	cmp a_gaps + 2,x
	bcc @found
:	inx
	inx
	inx
	inx
	cpx a_many
	bcc @gap
	sep #$20
	.a8
	dec a_next			; nothing of it is missing
	lda a_next
	and #31
	bne @look
	clc
	rts
@found:	; the part of the load that lies in this gap: from A to o_left. What is left of the gap: something in front, something behind, both or nothing
	.a16
	lda <o_left
	cmp a_gaps + 2,x
	bcc @behind
	lda a_gaps + 2,x		; nothing behind
	sta <o_left
	lda <ak + K_TO
	cmp a_gaps,x
	beq @full
	bcs @front
@full:	; nothing at all: the last gap takes its place
	lda a_gaps,x
	pha
	ldy a_many
	lda a_gaps - GAP_BYTES,y
	sta a_gaps,x
	lda a_gaps - GAP_BYTES + 2,y
	sta a_gaps + 2,x
	tya
	sec
	sbc #GAP_BYTES
	sta a_many
	pla
	bra @part
@behind:
	lda <ak + K_TO
	cmp a_gaps,x
	beq :+
	bcs @both
:	ldy a_gaps,x
	lda <o_left
	sta a_gaps,x
	tya
	bra @part
@both:	ldy a_many			; (GAPS in main.s: there have to be enough of them for every song)
	lda <o_left
	sta a_gaps,y
	lda a_gaps + 2,x
	sta a_gaps + 2,y
	tya
	clc
	adc #GAP_BYTES
	sta a_many
	lda <ak + K_TO
@front:	sta a_gaps + 2,x
@part:	pha
	sec
	sbc <ak + K_TO			; so far inside the load
	ldy #L_ROM
	clc
	adc [<o_from],y
	sta <ak + K_FROM
	iny
	iny
	lda [<o_from],y
	sep #$20
	.a8
	sta <ak + K_FROM + 2
	rep #$20
	.a16
	pla
	tax
	eor <ak + K_TO
	sta <o_word			; 0 = from its beginning on
	stx <ak + K_TO
	lda <o_left
	sec
	sbc <ak + K_TO
	cmp #3				; some_bytes sends three at least, and of one or two bytes also what lies in front of them: there has to be something
	bcs :+
	ldx <o_word
	bne :+
	lda #3
:	sta <ak + K_LEFT
	sep #$21
	.a8
	clc
	rts
