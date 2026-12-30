; Cave Story for the SNES, by Ryuvern, 2027. Licence: GPLv3, see LICENCES.md
;
; Sound on the main CPU: our own driver's other half. It takes the requests out of the frame packets, chooses voices for the effects, and brings the
; sound chip the songs, in strokes that say when which register gets what.
;
; The vertical blank interrupt only copies three words per packet (sound_take). All else is done in the main loop between interrupts, in every picture anew:
; read the chip's clock, effects, then as many strokes, loads and pieces as this picture may send. A message waits 20 ms at the most for the answer to its head,
; and once more 20 ms for those to all its bytes; after three in a row without an answer the chip is taken for dead until it shows itself again. Only the
; loader in the chip's own ROM gets more time (chip_start).
;
; What is done in every picture runs from work RAM, so that the SA-1 has the ROM for itself; what is done now and then stays in the ROM.
;
; This file has the variables of all parts, the way through one picture (sound_main), and the beginning and the end of the chip. The parts, all in
; one unit:
;	feed.s		the ports: one message, and what the chip shows
;	unpack.s	a song's strokes: out of the packed ROM into the chip's ring
;	songs.s		which song plays, its sounds, its echo, its volume
;	jingles.s	short songs over another one that stands meanwhile
;	long.s		sounds of the music that are too long for the sound memory
;	rooms.s		the pieces: which samples of the effects lie in the sound memory
;	effects.s	which effect is heard, on which voice, and the ring for recordings
;	start.s		the shooting star at power-on
; logic.s is a unit of its own and runs on the SA-1: there the game asks for its sounds.
;
; Rule for all routines of these parts: A8, X16, D = sound_page, data bank 0, on the way in and out. Where one wants something else its head says
; so. "Changes" in a head names registers and variables; "what send changes" means the list at the head of send.
;
; Time: a "step" is 2 ms, the chip's clock; a "picture" is one of the SNES, 1/60 s, however many steps a second the game takes. "Message"
; and "exchange" are explained in feed.s, "piece" in rooms.s and "load" in songs.s.
.include "platform.inc"
.include "snes.inc"
.include "sound.inc"
.include "own_tables.inc"
.include "driver.inc"
; The sound chip's ports

APUIO0	= $2140
APUIO1	= $2141
APUIO2	= $2142
APUIO3	= $2143

PICTURE_BYTES	= 600			; so many go to the chip in a picture while a song plays, two thirds of its time. While nothing plays there
					; is no limit
PACKET_BYTES	= 8
PACKETS		= 32			; more pictures than the sound ever stays away; if it does all the same: sound_take
E_LOG_BYTES	= 256
QUIETS		= 8			; strokes for the echo unit in one group (there are at most three that count)
SILENT_CHIP	= 3			; so many messages without an answer: it is dead
TRY_AGAIN	= 128			; pictures until it is tried again
SONG_FIRST	= $0B18			; what a song brings into the sound memory begins here. Below it is the list of samples 0 to 69

; Sizes and marks of the parts below: the variables need them before the parts come
STREAM_BYTES	= 58			; unpack.s: a packed stream, its U_xxx
TABLE_BYTES	= $0400			; ... the window for the voices' table
K_BYTES		= 7			; rooms.s: something on its way to the sound memory, its K_xxx
NO_PIECE	= $FF
SLOTS_BYTES	= 4 * 2 * 8		; effects.s: four slots, eight pairs of bytes each
NO_SLOT		= $FF
ASKED		= 4			; ... effects that are settled together at the most: three of the game and one that has waited
EFFECT_BYTES	= 16
HOLD_PICTURES	= 6			; ... an effect whose samples are on their way is dropped after so many pictures
FAR_LOOKS	= 4			; ... so many rows of the voices' table further on are looked at, 64 steps apart
COST_LEVELS	= 1 + 2 + FAR_LOOKS
RING_BYTES	= 32			; long.s: a ring, a part, and so many parts for each
PART_BYTES	= 32
PARTS		= 4
GAPS		= 16			; jingles.s: so many separate places can be missing when a song comes back,
GAP_BYTES	= 4
.assert SONG_FIRST > DRIVER_AT && EFFECTS_FROM > SONG_FIRST, error

; ---------------------------------------------------------------- variables
; The sound has a direct page of its own, sound_page: sound_main puts D there and back.
; The first letter says whose they are: m the messages and the game's wishes for the music, o what the chip shows and scratch, s the song, f its
; fade, t the voices' table, l its loads, g its strokes, r the packet that is being done, p the packets and the pieces, q the choice of an effect's
; voice, n long sounds, e the echo unit and, from e_slot on, the ring for recordings; behind the page also a a jingle and the song below it, w the
; walk of the filter, b and held the effects that begin and wait. What the head of a routine names under "Changes" is here.
dp_at .set 0
.macro DP name, bytes
	name = dp_at
	dp_at .set dp_at + bytes
.endmacro

	; Messages: feed.s
	DP m_kind, 1
	DP m_p0, 1			; (m_p1 has to follow)
	DP m_p1, 1
	DP m_n, 1			; exchanges
	DP m_from, 3
	DP m_budget, 2			; bytes that this picture may still send; can get negative
	DP m_wait, 2			; patience: it counts up to 0
	DP m_turn, 1			; bit 6 of the last head
	DP m_lost, 1			; messages without an answer, in a row
	DP m_dead, 1			; not 0: nothing is sent; pictures until the chip is tried again
	DP m_rest, 1			; thirds (rooms.s) divides by three: what is left over,
	DP m_quarter, 1			; ... and the third itself
	; What the chip shows
	DP o_word, 2			; for anything short: nearly every routine may change it
	DP o_port0, 1			; port 0 at the last look: the low byte of the chip's clock,
	DP o_steps, 1			; ... the steps since the look before
	DP o_waited, 1			; ... and so many of them the song has waited for its strokes
	DP o_dry, 1			; port 1 at the last look: it counts such steps
	DP o_read, 1			; the last byte of the ring that it has read
	DP o_clock, 2			; steps of 2 ms
	DP o_from, 4			; for anything short
	DP o_left, 2			; ... and this one
	DP o_three, 3			; three bytes to send
	; The song: songs.s
	DP s_stands, 1			; STANDS_xxx
	DP s_loop, 1			; the endless sound, LOOP_xxx
	DP s_loop_wait, 1		; pictures until it is asked for again
	DP ak, K_BYTES			; what is on its way to the sound memory before and after a jingle
	DP e_dry, 2			; the echo unit: clock from which on it surely uses its new length, or has gone round with it once
song_begin	= dp_at			; from here on: what a jingle puts away and brings back (jingles.s)
	DP s_runs, 1			; bit 7: the chip plays it
	DP s_place, 2			; its step
	DP s_broken, 1			; not 0: these are no strokes
	DP s_state, 1			; S_xxx
	DP s_silent, 2			; clock at which its voices were told to fall silent
	DP s_song, 2			; its number, 0 = none is in the chip
	DP s_record, 3
	DP s_delta, 2			; steps that it has gone on since the last picture
	DP s_before, 2			; s_place in the last picture
	DP s_end, 2			; the first address behind all that it has in the sound memory
	DP f_on, 1			; the fade: not 0 = it goes on,
	DP f_step, 2			; ... its step, 0 = full volume, up to FADE_STEPS
	DP f_time, 2			; ... 1/16 steps since that,
	DP f_wide, 2			; ... and how many each of them takes
	DP e_left, 1			; the echo unit after a change: echo_goes_on in songs.s
	DP e_events, 2			; bytes in e_log
	DP t_row, 2			; the voices' table: steps left in this row,
	DP t_steps, 3			; ... in the stretch behind it, in a round
	DP t_round, 3
	DP l_first, 1			; loads: so many before the first note
	DP l_next, 1			; (has to follow)
	DP l_place, 4			; the song's step for them: in its first pass, or in the round's
	; Its strokes: unpack.s
	DP g_new, 1			; bytes in ring_picture that the chip has not got yet
	DP g_bytes, 1			; the next group: its bytes, 0 = not looked at yet
	DP g_step, 2			; ... its step
	DP g_steps, 2			; ... steps to the one behind it
	DP g_last, 2			; step of the last one that is in the ring
	DP g_written, 1			; last byte written in the ring
	DP g_named, 1			; last byte of the last whole group
	DP g_end, 1			; last byte of the message that is being sent
g_count	= g_end			; (never needed at the same time)
	DP g_part, 2			; bytes of that message
	DP g_first, 1			; the first byte of the stroke that is being looked at
	DP g_seen, 2			; its bytes up to the stroke that is being looked at
	DP g_ready, 2			; steps that shall lie ready in the ring
	; The voices' table in TABLE_WINDOW: songs.s
	DP t_get, 2			; the row that holds now,
	DP t_put, 2			; ... the next one that comes
	DP t_ahead, 2			; ... bytes that shall lie between the two
	DP t_rows, 2			; rows of this stretch that are still to come,
	DP t_round_rows, 2		; ... of a round
	DP lk, K_BYTES			; the load that is on its way
song_ends	= dp_at
	; What the game wants
	DP r_fx, 2			; the packet that is being done: its three words (sound.inc)
	DP r_music, 2
	DP r_state, 2
	DP m_now, 2			; song that plays for the game, and the one before it
	DP m_old, 2
	DP m_set, 1			; soundtrack
	DP m_set_at, 2			; ... and where its songs begin in SONG_TABLE
	DP m_house, 2			; SOUND_HOUSE_OLD, or 0. (its second byte stays 0)
	DP m_record, 3			; the record that record_find has found
	DP p_get, 2			; place in the packets
	DP p_picture, 2			; the picture in which sound_main works: sh_vblanks when it began
	DP p_paused, 1			; bit 7: the game pauses
	; Pieces: rooms.s
	DP pk, K_BYTES			; the piece that is on its way
	DP p_piece, 1			; ... its number
	DP p_done, 1			; not 0: all that is wanted is there
	DP p_again, 1			; not 0: a piece has to wait for an effect
	DP p_guns, 2			; a bit for each weapon
	DP p_room, 2			; the room's list, 0 = none
	DP p_list, 3			; the list that is being looked through (its bank never changes)
	; Effects: effects.s. The choice
	DP q_ask, 4			; what is asked for in this picture, SFX_n, the most important one first, 0 = no more
	DP q_e, 16			; a row of EFFECT_TABLE
	DP q_key, 8			; what each voice costs: keys
	; What rooms.s needs for a moment: before the costs of an effect are looked up
; ... and long.s, which never runs in the middle of a choice
n_ring	= q_e				; the ring,
n_part	= q_e + 2			; ... the part that is being worked on
n_place	= q_e + 4			; the song's step
n_upto	= q_e + 6			; so many steps shall lie ready
n_steps	= q_e + 8			; blocks_in
n_some	= q_e + 10			; blocks of one message; for anything short
n_limit	= q_e + 12			; the end of a search; for anything short
n_add	= q_key				; 4: blocks_in
n_sum	= q_key + 4			; 4
p_mine	= q_key				; pieces_there: the list of the new effect,
p_other	= q_key + 2			; piece_begin: that of one that sounds
p_at	= q_key + 4			; piece_place: first address of a piece,
p_to	= q_key + 6			; ... the first one behind it
	DP q_fx, 2			; the effect that is being settled
	DP q_i, 1			; which request, or which order, it is
	DP q_begins, 1			; so many effects begin in this picture
	DP q_begun, 1			; the slots in which one has begun, a bit for each
	DP q_gone, 1			; the slots whose second voice has ended, a bit for each
	DP q_orders, 1			; so many TAKEs are to be sent
	DP q_levels, 1			; so many rows of the voices' table have been looked at
	DP q_want, 1			; ... and so many are needed
	DP q_lent, 1			; the voices that effects have, a bit for each
	DP q_firsts, 1			; slots with an effect, second voices not counted
	DP q_rivals, 1			; slots with the ring or the noise that the new one needs, too
	DP q_same, 1			; the slot that has the same effect, or NO_SLOT. In seconds: that of its second voice
p_sent	= q_lent			; pieces_there: not 0 = something was sent
p_new	= q_firsts			; piece_begin: the piece
p_count	= q_rivals			; entries of p_list that are left
p_others = q_same			; ... of p_other
	DP q_free, 1			; a slot that is free, or NO_SLOT
	DP q_second, 1			; the slot of a second voice, or NO_SLOT
	DP q_slot, 1			; the slot that is worth least; then the one that is being told to the chip
	DP q_least, 1			; ... what it is worth
	DP q_low, 1			; best: the lowest key so far,
	DP q_voice, 1			; ... its voice, NO_SLOT = none
	DP q_most, 1			; ... the most that a voice may cost now
	DP q_bound, 1			; ... keys from here on are too much
	DP q_mask, 1			; ... what counts of a key
	DP q_soft, 1			; takes: slot + 16 x voice, + 8 = it begins without a cut
q_count	= q_soft			; level_next (never needed at the same time)
	DP q_volume, 1			; its volume
	DP q_loud, 3			; the address of a loudness (its bank never changes)
	; ... the ring for recordings
	DP e_slot, 1			; whose it is, NO_SLOT = nobody's
	DP e_from, 3			; the recording's next block in the ROM
	DP e_blocks, 2			; how many it has
	DP e_next, 2			; block that comes next
	DP e_goal, 2			; blocks_to: up to this block; also for ring_place
	DP e_count, 2			; ... blocks of one message
	DP e_at, 2			; where the next one goes in the sound memory
.assert dp_at <= 256, error, "the sound's direct page is full"

.segment "SNDRAM"			; $0200 on, main CPU only
sound_page:	.res 256		; the variables above
ring_picture:	.res 256		; what lies in the chip's ring for strokes
packets:	.res PACKETS * PACKET_BYTES	; the packets' sound parts, a ring: ring_put, p_get
TABLE_WINDOW:	.res TABLE_BYTES	; the voices' table: unpack.s
have:		.res PIECES_COUNT	; 1 = this piece is in the sound memory
.if PIECES_COUNT < 128
		.res 128 - PIECES_COUNT
.endif
e_log:		.res E_LOG_BYTES	; strokes for the echo unit while it is off
e_told:		.res 2			; so many bytes of it have been told to the chip
e_quiet:	.res QUIETS		; where such strokes stand in the next group
e_quiets:	.res 2			; how many
e_place:	.res 2			; the ring's place of the group that is being taken
a_song:		.res 2			; jingles.s: the song that is put away, 0 = none
a_off:		.res 2			; what is added to the addresses of the jingle's sounds
a_from:		.res 2			; the bytes that jingles have written over (beside those below GUEST_END)
a_to:		.res 2
a_edl:		.res 1			; the song's echo: its length,
a_page:		.res 1			; ... its memory
a_own:		.res 1			; the song that plays has an echo memory of its own
a_chip:		.res 1			; the sound chip has put away its half
a_echo:		.res 1			; A_xxx
a_high:		.res 1			; what comes back: first what lies between a_from and a_to
a_next:		.res 1			; ... the load that is looked at
a_round:	.res 1			; ... 0 = none yet, 1 = it is one of a round, 2 = one of the first pass
a_many:		.res 2			; ... the bytes in use of
a_gaps:		.res GAP_BYTES * GAPS			; ... what is still missing: from there, up to there
a_soft:		.res 1			; the song was turned down
a_read:		.res 1			; the last byte of its strokes that the chip had read
s_edl:		.res 1			; the length that the echo unit was told last,
s_page:		.res 1			; ... and the page of its memory
w_page:		.res 2			; the page of its memory, for a moment
song_rest:				; from here on: as song_begin
sk:		.res STREAM_BYTES	; the stream of strokes,
tk:		.res STREAM_BYTES	; ... that of the voices' table
l_rounds:	.res 1			; not 0: the loads of the round have begun anew
l_wait:		.res 2			; steps until song_load has to look again, negative = now
w_at:		.res 2			; the walk of the echo's filter: songs.s. Its first row, 0 = the song has none
w_row:		.res 1			; the row that holds, $FF = none yet
w_first:	.res 2			; the song's step = this + the steps of its stretch - what is left of it
w_step:		.res 2			; that sum: the song's step at the end of its stretch
w_have:		.res 8			; the taps that the chip has
l_beside:	.res 2			; not 0: it has had the loads that a song gets beside a recording before its first note
song_rest_end:
slots:		.res SLOTS_BYTES
q_costs:	.res 8 * COST_LEVELS	; the choice: level_next
q_now:		.res 8
q_loaded:	.res 2			; the effect of which q_e has the row; 0 = none
q_was:		.res 1			; the voices that effects had when the requests of this picture came, a bit for each
b_slot:		.res ASKED		; the effects that begin in this picture: slot,
b_sounds:	.res ASKED		; ... 1 = something has to fall silent there first
o_slot:		.res 2 * ASKED		; the TAKEs in their order: slot,
o_part:		.res 2 * ASKED		; ... 0 = it plays alone, 1 and 2 = first and second of two voices
o_waits:	.res 2 * ASKED		; ... steps that it waits beyond the first
longs_at:	.res 2			; the song's list of long sounds, 0 = it has none: long.s
long_back:	.res 2			; not 0: it stands, and all lies ready for going on
long_place:	.res 2			; the song's place for which RG_LEFT holds
long_rings:	.res 2 * RING_BYTES	; RG_xxx in long.s
long_parts:	.res 2 * PARTS * PART_BYTES	; T_xxx
long_block:	.res 10			; a block, or two entries of the list of samples, on the way to the chip
long_since:	.res 2			; ring_back: steps since a voice's key,
long_late:	.res 2			; ... until it comes back,
long_gone:	.res 2			; ... and from its key to there
p_asked:	.res 1			; 1 = an effect waits for the piece that is on its way
held_fx:	.res ASKED		; effects that wait for their samples, 0 = none,
held_left:	.res ASKED		; ... and the pictures that they still wait
p_ended:	.res 2			; clock of the picture in which an effect was last told to end
m_given_up:	.res 2			; messages without an answer since power-on
sound_rest_end:
.assert <sound_page = 0, lderror, "the sound's direct page has to begin a page"
.assert sound_rest_end <= $0E00, lderror, "the sound's variables end at $0DFF"

.include "feed.s"
.include "unpack.s"
.include "effects.s"
.include "rooms.s"
.include "songs.s"
.include "jingles.s"
.include "long.s"
.include "start.s"

; ---------------------------------------------------------------- interrupt
.segment "WRAMCODE"
ring_put:	.word 0				; the next place in packets, 0 to 248. (With code that comes into work RAM: so it is 0 from the beginning)

; sound_take: keeps the sound part of the packet that is being shown, for the main loop. Called by vblank_nmi, for each packet once.
; When the main loop has stayed away for so long that there is no room, the last place takes along what must not get lost: the newest request for
; the music, and the state. (Effects would be too old to be played anyway.)
; In:      X = window address of the packet. A8, X16, data bank 0, any direct page.
; Changes: A, Y, ring_put, packets.
; Keeps:   X.
.a8
.i16
sound_take:
	ldy ring_put
	rep #$20
	.a16
	tya
	clc
	adc #PACKET_BYTES
	and #PACKETS * PACKET_BYTES - 1
	cmp sound_page + p_get
	beq @full
	sta ring_put
	lda a:PKT_SOUND,x
	sta packets,y
	lda a:PKT_SOUND + 2,x
	sta packets + 2,y
@state:	lda a:PKT_SOUND + 4,x
	sta packets + 4,y
	sep #$20
	.a8
	rts
@full:	.a16
	tya
	sec
	sbc #PACKET_BYTES
	and #PACKETS * PACKET_BYTES - 1
	tay
	lda a:PKT_SOUND + 2,x
	beq @state
	sta packets + 2,y
	bra @state
.a8

; ---------------------------------------------------------------- the main loop
; sound_main: the work of one picture, and of the next one if that has begun meanwhile.
; The main loop calls it once for each vertical blank that it has seen. When a pass runs into the next picture, that picture's pass follows at once,
; and the loop, which has seen that blank too, calls for the same picture again: it must not get its bytes twice, the chip needs the rest of its
; time for the song.
; In:      A8, X16, D = 0, data bank 0; so it comes back.
; Changes: A, X, Y, and any variable of the sound.
sound_main:
	rep #$20
	.a16
	lda #sound_page
	tcd
	sep #$20
	.a8
	ldx sh_vblanks
	cpx <p_picture
	bne sound_again
	jmp sound_done
; One picture: first the clock, for all else counts from it
sound_again:
	ldx sh_vblanks
	stx <p_picture
	ldx #PICTURE_BYTES
	stx <m_budget
	jsr look
	ldx longs_at
	beq :+
	jsr longs_early
:	jsr song_goes_on		; What has nothing to do is not called: in most pictures nothing is read from the ROM but the song itself
	lda sl_fx			; does any slot have an effect?
	ora sl_fx + 2
	ora sl_fx + 4
	ora sl_fx + 6
	beq :+
	jsr slots_over
:	lda held_fx
	ora held_fx + 1
	ora held_fx + 2
	ora held_fx + 3
	.assert ASKED = 4, error
	beq sound_packets
	jsr held_ask
; The packets that have come since the last time, one after the other
sound_packets:
	ldx <p_get
	cpx ring_put
	beq sound_asked
	rep #$20
	.a16
	lda packets,x			; Does it want nothing new? Then only the place goes on
	ora packets + 2,x
	bne sound_packet_new
	lda packets + 4,x
	cmp <r_state
	bne sound_packet_new
	and #SND_THIRD
	bne sound_packet_new
	txa
	clc
	adc #PACKET_BYTES
	and #PACKETS * PACKET_BYTES - 1
	sta <p_get
	sep #$20
	.a8
	bra sound_packets
sound_packet_new:	sep #$20
	jsr packet
	ldx <p_get
	cpx ring_put
	beq sound_asked
	; (each of them can have three effects, and a recording that has just begun must not run dry behind them)
	jsr ring_packet			; (several packets can have waited)
	bra sound_packets
; What goes on by itself. The song's strokes come last, but they are never left out (strokes)
sound_asked:
	lda <q_ask
	beq :+
	jsr effects_settle		; (those that have waited, if no packet took them along)
:	lda <r_state
	and #$0F
	ora <s_loop
	beq :+
	jsr loop_goes_on
:	lda <f_on
	beq :+
	jsr fade_step
:	lda <e_slot
	bmi :+
	jsr ring_goes_on
:	jsr tails
	lda <e_left
	beq :+
	jsr echo_goes_on
:	jsr song_works
	lda <m_dead
	ora <m_lost
	beq :+
	jsr chip_watch
:	lda <e_slot
	bmi :+
	jsr ring_topped
:	ldx sh_vblanks
	cpx <p_picture
	beq sound_done
	jmp sound_again
sound_done:
	rep #$20
	.a16
	lda #0
	tcd
	sep #$20
	.a8
	rts

.segment "CODE"				; (work RAM is full: once in a picture this is short)
.a8
.i16
; song_works: what the song needs, then what the effects still want, until this picture's bytes are sent; without a limit while nothing plays.
; In:      s_state. m_budget = the bytes that are left.
; Changes: A, X, Y, m_budget, and the variables of the song, the jingle, the long sounds, the pieces and the ring for recordings, by what it calls.
song_works:
	lda a_song
	beq :+
	lda <s_state
	cmp #S_PLAYS
	bne :+
	jsr jingle_goes_on
	; What it does depends on how far the song is: s_state
:	lda <s_state
	cmp #S_PLAYS
	beq @plays
	cmp #S_RETURNS
	beq @returns
	cmp #S_NOTHING
	beq @free
	cmp #S_READY
	beq @ready
	jsr song_loads
	bcs @done
@ready:
	lda <s_stands
	bne @free
	jsr song_begins
	bra @plays
@returns:
	jsr song_returns
	bcs @done
@plays:
	ldx longs_at
	beq :+
	jsr longs_go_on
:	lda <s_runs
	bpl @load			; it stands: its ring stays as it is
	jsr table_ahead
	jsr strokes
	ldx w_at
	beq @load
	jsr walk_goes_on
@load:	jsr ring_between		; (the strokes of a dense song can take two pictures beside the whole game, and its loads come behind them)
	lda <m_budget + 1
	bmi @done
	ldx <lk + K_LEFT
	bne @due
	lda l_wait + 1
	bpl @piece
@due:	jsr song_pressed
	bcs @loads
	; A song in good time sends two messages in a picture (189 bytes: a full one, feed.s): each costs a fifth of it, and with four of them a new
	; effect waits.
	ldx #2 * 189 - 1
	lda <p_done			; One of the two is for what the effects still want, or a room would lack its sounds as long as the song loads
	bne :+
	jsr piece_goes_on
	ldx #2 * 189 - 1
	bcs :+
	ldx #189 - 1
:	cpx <m_budget
	bcs @loads
	stx <m_budget
@loads:
	lda <m_budget + 1
	bmi @done
	jsr ring_between		; (... and up to four of them follow each other)
	jsr song_load
	bcc @loads
@piece:
	lda <m_budget + 1
	bmi @done
	ldx <pk + K_LEFT
	bne :+
	lda <p_done
	bne @done
:	jsr piece_goes_on
	bcs @done
	bra @piece
@done:
	rts
@free:
	jsr piece_goes_on
	bcs @done
	jsr picture_over
	bcc @free
	rts

; picture_over: Out: carry set = the next picture has begun. Changes X
picture_over:
	ldx sh_vblanks
	cpx <p_picture
	clc
	beq :+
	sec
:	rts

; packet: the requests of one picture: a pause first, then the music, then its three effects.
; In:      X = its place in the ring packets.
; Changes: A, X, Y, p_get, r_fx, r_music, r_state, p_paused, and what pause_change, music_request, ask and effects_settle change.
packet:
	rep #$20
	.a16
	lda packets,x
	sta <r_fx
	lda packets + 2,x
	sta <r_music
	lda packets + 4,x
	sta <r_state
	txa
	clc
	adc #PACKET_BYTES
	and #PACKETS * PACKET_BYTES - 1
	sta <p_get
	lda ring_put			; pictures that came after this one
	sec
	sbc <p_get
	and #PACKETS * PACKET_BYTES - 1
	cmp #HOLD_PICTURES * PACKET_BYTES
	sep #$20
	.a8
	bcc :+
	ldx #0				; it is old: its effects are not worth playing any more
	stx <r_fx
	stz <r_state + 1
	; (a pause is asked for again in each picture)
:	lda <r_state + 1
	pha				; the third effect
	and #>SND_PAUSED
	cmp <p_paused
	beq :+
	jsr pause_change
:	lda <r_music + 1
	beq :+
	jsr music_request
:	pla
	and #>SND_THIRD
	beq :+
	eor #>SND_THIRD
	jsr ask
:	lda <r_fx + 1
	beq :+
	eor #$FF
	jsr ask
:	lda <r_fx
	beq :+
	eor #$FF
	jsr ask
:	jmp effects_settle

; pause_change: the game begins to pause, or goes on: the music stands or goes on. In: A = new state, bit 7. Changes A, X, Y, p_paused and what
; music_stands or music_goes_on change
pause_change:
	sta <p_paused
	cmp #0
	beq @on
	lda #STANDS_PAUSE
	jmp music_stands
@on:
	lda #STANDS_PAUSE
	jmp music_goes_on

; ---------------------------------------------------------------- the chip's beginning, and its end

; sound_clear: the variables' beginning, before the first interrupt: sound_take keeps the packets from the first one on, and the game asks for the
; saved soundtrack only once.
; In:      A8, X16, data bank 0, any direct page.
; Changes: X, all variables from sound_page to sound_rest_end.
; Keeps:   A, Y.
.a8
.i16
sound_clear:
	ldx #sound_rest_end - sound_page - 1
:	stz sound_page,x		; (p_get, too, and ring_put is 0 as well)
	dex
	bpl :-
	rts

; sound_boot: starts the sound chip with the driver and what the effects always need, and no song. About 4 pictures. Interrupts are on, and what the
; game asks for meanwhile waits in the packets.
; In:      A8, X16, data bank 0; sound_clear has been called.
; Out:     D = 0. (If the chip does not answer the game goes on without sound, and chip_watch tries again.)
; Changes: A, X, Y, the unpacker's place in work RAM and what chip_new changes.
sound_boot:
	rep #$20
	.a16
	lda #sound_page
	tcd
	sep #$20
	.a8
	ldx #unpacker_bytes - 1
:	lda f:unpacker,x
	sta f:UNPACK_AT,x
	dex
	bpl :-
	lda #NO_SLOT
	sta <e_slot
	jsr chip_new
	rep #$20
	.a16
	lda #0
	tcd
	sep #$20
	.a8
	rts

; chip_new: the chip's own loader takes the driver; then all that is always wanted.
; Out:     m_dead not 0 = it did not answer.
; Changes: A, X, Y, m_dead, m_lost, m_turn, s_edl, a_chip, the pieces' variables with have, q_loud, o_port0, o_dry, o_read, g_written and what
;          echo_silent and send change.
chip_new:
	stz <m_dead
	stz <m_lost
	stz <m_turn
	stz s_edl
	stz a_chip
	lda #NO_PIECE
	sta <p_piece
	stz <p_done
	ldx #PIECES_COUNT - 1
:	stz have,x
	dex
	bpl :-
	lda #^EFFECT_TABLE
	sta <p_list + 2
	sta <q_loud + 2
	jsr chip_start
	bcs chip_dead
	lda APUIO0
	sta <o_port0
	lda APUIO1
	sta <o_dry
	lda APUIO2
	sta <o_read
	sta <g_written
	jsr echo_silent			; and the main volume: the first effect may come before the first song, and it is to be heard
:	jsr piece_goes_on		; at power-on nothing else is wanted yet
	bcc :-
	lda <m_lost
	beq :+
chip_dead:
	lda #TRY_AGAIN
	sta <m_dead
:	rts

; chip_watch: once in a picture as long as a message has remained without an answer. After three of them nothing more is sent. Now and then it is
; looked at: if its own loader runs (somebody has pressed a reset button that main CPU did not feel), or if it answers again, all begins anew, with
; the song that the game wants.
; Changes: A, X, Y, m_dead, m_lost, m_p0, m_p1; and when all begins anew the slots, a_song, a_chip, s_stands and what chip_new, song_stop,
;          echo_silent and music_new change.
chip_watch:
	lda <m_dead
	bne @dead
	lda <m_lost
	cmp #SILENT_CHIP
	bcs chip_dead
	rts
@dead:
	dec <m_dead
	bne @wait
	stz <m_dead
	ldx APUIO0
	cpx #$BBAA
	beq @new
	jsr @ask			; one more try
	bcs chip_dead
	; A chip that stands still for good may show just the answer to the first one, but not that to the next as well
	jsr @ask			; and another
	bcs chip_dead
	jsr look
	bra @song
@ask:	lda #SILENT_CHIP - 1
	sta <m_lost
	lda #$0C			; the main volume: does no harm
	sta <m_p0
	lda #127
	sta <m_p1
	jmp chip_set
@new:
	jsr chip_new
	lda <m_dead
	bne @wait
@song:	; nobody knows what it still plays
	ldx #6
@each_slot:	lda sl_fx,x
	beq :+
	jsr slot_give
:	dex
	dex
	bpl @each_slot
	ldx #0
	stx a_song
	stz a_chip
	lda #STANDS_MUSIC
	trb <s_stands
	jsr song_stop
	jsr echo_silent			; (the echo of the song from before writes where pieces may lie from now on)
	ldx <m_now
	beq @wait
	jmp music_new
@wait:	rts

; chip_start: the driver goes to the sound chip through the loader that the chip has in its ROM, whose protocol is public: a head with the address
; and $CC, then each byte with its number, then the address where to begin. At last the driver says READY.
; Out:     carry set = no answer.
; Changes: A, X, Y.
BOOT_PATIENCE	= $4000			; loops of 11 or 12 cycles: about 65 ms (counted)
.macro WAIT_FOR port, what
	.local again, there
	ldy #BOOT_PATIENCE
again:	what port
	beq there
	dey
	bne again
	jmp boot_lost
there:
.endmacro
chip_start:
	ldx #$BBAA
	WAIT_FOR APUIO0, cpx
	lda #<DRIVER_AT
	sta APUIO2
	lda #>DRIVER_AT
	sta APUIO3
	lda #1
	sta APUIO1
	lda #$CC
	sta APUIO0
	WAIT_FOR APUIO0, cmp
	ldx #0
; Each byte of the driver
chip_byte:
	lda f:DRIVER,x
	sta APUIO1
	txa
	sta APUIO0
	WAIT_FOR APUIO0, cmp
	inx
	cpx #DRIVER_BYTES
	bcc chip_byte
	lda #<DRIVER_START
	sta APUIO2
	lda #>DRIVER_START
	sta APUIO3
	stz APUIO1
	lda #<(DRIVER_BYTES + 1)	; two more than the last number, and not 0
	.assert <(DRIVER_BYTES + 1) <> 0, error
	sta APUIO0
	WAIT_FOR APUIO0, cmp
	lda #READY
	WAIT_FOR APUIO3, cmp
	stz APUIO3
	clc
	rts
; boot_lost: nobody answers
boot_lost:
	stz APUIO3
	sec
	rts
