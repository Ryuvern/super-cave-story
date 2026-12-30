; Cave Story for the SNES, by Ryuvern, 2027. Licence: GPLv3, see LICENCES.md
;
; Which song plays, and how it comes into the sound chip.
; What a song has beside its strokes is done here as well: the voices' table, by which effects find a voice, the loads (its sounds, brought in time
; before their notes), the echo unit, the filter that walks, and the fade. The strokes themselves are unpacked in unpack.s.
; Almost all of it runs a few times in a picture at the most and stays in the ROM; only song_goes_on and table_ahead, whose loops run in every
; picture, lie in work RAM.
; Registers: A8, X16 on the way in and out, D = sound_page, data bank 0, unless a head says something else.

; A song's record; [<s_record],y reads it
R_FLAGS		= 0			; bit 0 echo, 1 long sounds, 2 a jingle: it plays while another song stands (jingles.s), 3 the echo's filter walks,
R_STROKES_ONCE	= 16			; ... its strokes are one stretch from the intro on: their second address is empty,
R_TABLE_ONCE	= 32			; ... its voices' table, too
R_ESA		= 1
R_EDL		= 2
R_EFB		= 3
R_EVOL		= 4			; left, right
R_FIR		= 6			; 8
R_END		= 14			; first address behind all that the song has in the sound memory
R_INTRO		= 16			; 3 each: its strokes, those of the round
R_ROUND		= 19
R_TABLE_INTRO	= 22
R_TABLE_ROUND	= 25
R_INTRO_STEPS	= 28
R_ROUND_STEPS	= 31
R_LOADS		= 34			; their number, how many must be there before the first note, the first that belongs to the round
R_LOADS_FIRST	= 35
R_LOADS_ROUND	= 36
R_LONGS		= 37			; how many long sounds, how many of them before the round
R_DRUMS		= 39
R_INTRO_BYTES	= 40			; of the unpacked strokes
R_ROUND_BYTES	= 43
R_FADE		= 46			; 1/16 step for each of the 50 steps of a fade, 0 = 20 ms
RECORD_BYTES	= 48
; A load: a sound of the song. The loads stand behind the record, behind them the long sounds, behind those the walk
L_FROM_STEP	= 0			; 3: not before this step
L_UNTIL_STEP	= 3			; 3: must be there now
L_ROM		= 6			; 3
L_TO		= 9			; 2
L_BYTES		= 11			; 2
LOAD_BYTES	= 13
LONG_BYTES	= 20			; a long sound
WALK_ROWS	= 16			; the walk: rows of 8 taps, one for each 16 steps

FADE_STEPS	= 50
FADE_USUAL	= 160
NO_REGISTER	= $1D			; of the sound chip: it does nothing

; s_state
S_NOTHING	= 0			; no song in the sound memory
S_LOADS		= 2			; what it needs before its first note is on its way
S_READY		= 3			; all there, but something keeps it standing
S_PLAYS		= 4
S_RETURNS	= 5			; a jingle is over: what it has written over is on its way again
; s_stands: why the music stands
STANDS_MUSIC	= 1			; silence was asked for, or a jingle plays
STANDS_PAUSE	= 2			; the game pauses

.segment "CODE"
.a8
.i16

; ---------------------------------------------------------------- what the game asks for. The rules are those of the original's ChangeMusic and
; ReCallMusic: every change, to silence as well, makes the song that played the "song before"; asking for the song that plays does nothing.

; music_request: does what the game asks for with the packet's second word. Weapons go to guns_wanted, all else through the table below.
; In:      r_music = number + 256 * MUSIC_xxx, or MUSIC_GUNS + the weapons' bits.
; Changes: A, X, Y, r_music, and whatever the routine of the request changes; with a new song that is nearly all variables of the sound but the
;          packets' and the choice's.
music_request:
	lda <r_music + 1
	bpl :+
	jmp guns_wanted
:	stz <r_music + 1		; now r_music is the number as a word
	cmp #(>MUSIC_ROOM) + 1
	bcs @unknown
	rep #$20
	.a16
	and #$00FF
	asl a
	tax
	sep #$20
	.a8
	jmp (@requests,x)
@unknown:
	rts
@requests:
	.addr @unknown, music_play, music_back, music_fade, music_set, effect_stop, effects_stop, room_wanted
	.assert MUSIC_PLAY = $100 && MUSIC_BACK = $200 && MUSIC_FADE = $300 && MUSIC_SET = $400 && MUSIC_STOP = $500 && MUSIC_STOP_ALL = $600 && MUSIC_ROOM = $700, error

; music_play: another song, or silence. In: r_music = its number, 0 = silence. The one that plays already goes on as it is.
; Changes as music_new or silence, m_now and m_old.
music_play:
	ldx <r_music
	beq music_silence
	cpx <m_now
	beq @same
	ldy <m_now
	sty <m_old
	stx <m_now
	bra music_new
@same:	rts

; music_silence: the song stays in the chip, standing: if it comes back it does so at once.
; silence: the same when m_now and m_old are right already. Changes A, X, Y, f_on and what music_stands changes.
music_silence:
	ldx <m_now
	stx <m_old
	ldx #0
	stx <m_now
silence:
	jsr fade_end
	lda #STANDS_MUSIC
	jmp music_stands

; music_back: the song before goes on. One that still stands in the chip goes on where it was; any other one begins (no script asks for that).
; At full volume, also if it is the one that plays.
; Changes: A, X, Y, m_now, f_on, and what song_back, volume_full, music_new, silence or music_goes_on change.
music_back:
	ldx <m_old			; (it stays the song before)
	stx <m_now
	beq silence
	jsr fade_end
	ldx <m_now
	cpx a_song			; does it stand below a jingle?
	bne :+
	jsr song_back
	bra @goes
:	jsr volume_full
	ldx <m_now
	cpx <s_song			; is it the one in the chip?
	bne music_new
@goes:	lda #STANDS_MUSIC
	jmp music_goes_on

; music_new: the song m_now begins, or a jingle over the song that stands meanwhile. This picture only prepares it: song_works brings its sounds and
; starts it.
; Changes: A, X, Y, f_on, m_record, a_song, s_stands, and what song_change changes, with a jingle also what song_aside changes.
music_new:
	jsr fade_end
	jsr record_find			; m_record
	bcs @none
	lda [<m_record]
	and #4
	bne @jingle
	ldx #0
	stx a_song
@comes:	lda #STANDS_MUSIC
	trb <s_stands
	bra song_change_
@none:	; a number without a song is silence
	lda #STANDS_MUSIC
	jmp music_stands
@jingle:
	lda #STANDS_MUSIC
	jsr music_stands
	jsr ring_kept			; (putting the song away takes most of a picture beside the whole game)
	jsr song_aside
	bra @comes
; (out of the reach of a branch)
song_change_:
	jmp song_change

; record_find: where the song m_now lies in the soundtrack m_set, or in the Original one if that lacks it.
; Out:     m_record = its record; carry set = there is none.
; Changes: A, X, o_word.
record_find:
	rep #$20
	.a16
	lda <m_now
	cmp #SONG_HOUSE
	bne :+
	ldx <m_house			; the option: this room has the original's song
	beq :+
	lda #SONG_FIRST_CAVE
:	cmp #64
	bcs @none
	sta <o_word
	asl a
	adc <o_word			; 3 bytes each
	sta <o_word
	adc <m_set_at
	tax
	lda f:SONG_TABLE,x
	ora f:SONG_TABLE + 1,x
	bne @found
	ldx <o_word
	lda f:SONG_TABLE,x
	ora f:SONG_TABLE + 1,x
	beq @none
@found:
	lda f:SONG_TABLE,x
	sta <m_record
	lda f:SONG_TABLE + 1,x
	sta <m_record + 1
	sep #$20
	.a8
	clc
	rts
@none:
	sep #$20
	sec
	rts

; music_set: the soundtrack of the options, and SOUND_HOUSE_OLD. In another one the song starts again, unless it is the same one in both; and so it
; is with the choice for Cthulhu's Abode.
; In:      r_music = the soundtrack, with SOUND_INTROS and SOUND_HOUSE_OLD.
; Changes: A, X, Y, m_set, m_set_at, m_house, m_record, a_song, and what song_change or song_stop change.
music_set:
	lda <r_music
	and #.lobyte(~(SOUND_INTROS | SOUND_HOUSE_OLD))
	cmp #SOUND_SETS			; one that the table lacks (damaged settings) is the Original one
	bcc :+
	lda #0
:	xba
	lda <r_music
	and #SOUND_HOUSE_OLD
	cmp <m_house
	beq :+
	sta <m_house
	xba
	bra @other
:	xba
	cmp <m_set
	beq @done
@other:	sta <m_set
	rep #$20
	.a16
	and #$00FF
	tax
	; m_set_at = 3 bytes for each of the 64 songs of the soundtracks before it
	lda #0
:	dex
	bmi :+
	clc
	adc #3 * 64
	bra :-
:	sta <m_set_at
	sep #$20
	.a8
	ldx <m_now
	beq @before
	cpx <s_song
	bne @before
	lda [<s_record]
	and #4
	bne @below			; (a jingle that plays is left alone)
	jsr record_find
	bcs @before
	jsr record_same
	beq @done
	jmp song_change
@before:	; silence, or a jingle that is over: the song that waits begins anew when it comes back
	ldx <s_song
	beq @done
	jsr @find
	bcs @done
	jsr record_same
	beq @below
	jsr song_stop
	jsr echo_silent			; its echo would go on writing where the pieces of effects may lie from now on
@below:	; ... and so does one that stands below a jingle
	ldx a_song
	beq @done
	jsr @find
	bcs @done
	lda f:far_song + s_record - song_begin
	cmp <m_record
	bne @new
	lda f:far_song + s_record - song_begin + 1
	cmp <m_record + 1
	bne @new
	lda f:far_song + s_record - song_begin + 2
	cmp <m_record + 2
	beq @done
@new:	ldx #0
	stx a_song
@done:
	rts
@find:	; In: X = a song. Out: as record_find
	ldy <m_now
	phy
	stx <m_now
	jsr record_find
	ply
	sty <m_now
	rts

; record_same: Out: zero flag set = m_record is the one that the chip has. Changes A, X. Keeps Y
record_same:
	ldx <m_record
	cpx <s_record
	bne :+
	lda <m_record + 2
	cmp <s_record + 2
:	rts

; ---------------------------------------------------------------- standing and going on

; music_stands: there is one more reason for the music to stand; if the song runs the chip stops it, and its voices fall silent. It keeps its place.
; In:      A = why, STANDS_xxx.
; Changes: A, X, Y, s_stands, s_runs, s_silent, m_kind, m_n and what look and send change.
music_stands:
	ora <s_stands
	sta <s_stands
	lda <s_runs
	bpl @done
	lda #PAUSE
	sta <m_kind
	jsr send_short
	jsr look			; (the song has run until now)
	stz <s_runs
	ldx <o_clock			; its voices fall silent just now
	stx <s_silent
@done:
	rts

; music_goes_on: a reason to stand has gone. The song goes on if there is no other one, and only if it had begun: else it begins when it is ready.
; In:      A = the reason that has gone, STANDS_xxx.
; Changes: A, X, Y, s_stands and what song_resumes changes.
music_goes_on:
	trb <s_stands
	lda <s_stands
	bne @done
	lda <s_state
	cmp #S_PLAYS
	bne @done			; (it begins when it is ready)
	lda <s_runs
	bpl song_resumes
@done:
	rts
; song_resumes: the chip plays the song on from where it stands; its long sounds are made ready before that. Changes A, X, Y, s_runs, m_kind, m_n
; and what longs_come_back, look and send change.
song_resumes:
	jsr longs_come_back
	lda #RESUME
	sta <m_kind
	jsr send_short
	jsr look
	lda #$80
	sta <s_runs
	rts

; ---------------------------------------------------------------- volume. Of the whole song; effects do not fade

; fade_end: every change of the music ends a fade. The music is loud again with the next START, or with volume_full. Changes f_on only
fade_end:
	stz <f_on
	rts

; volume_full: the music is loud again after a fade, at once. Changes A, X, Y, f_step, f_time and what volume_say changes.
volume_full:
	lda <f_step
	beq :+
	stz <f_step
	ldx #0
	stx <f_time
	lda #0				; full
	bra volume_say
:	rts

; music_fade: the music begins to get softer, from the volume that it has now, as in the original: FMU twice in one song makes no difference.
; Changes A, X, f_on.
music_fade:
	ldx <m_now
	beq :+
	lda <f_step
	cmp #FADE_STEPS
	bcs :+				; it is as soft as it gets
	lda #1
	sta <f_on
:	rts

; fade_step: once in a picture: the volume goes down with the steps that the song has gone on.
; In:      s_delta = those steps; f_wide = 1/16 steps for each of the 50 steps of the fade.
; Changes: A, X, Y, f_on, f_step, f_time and what volume_say changes.
fade_step:
	lda <f_on
	bne :+
@done:	rts
:	rep #$20
	.a16
	lda <s_delta
	asl a
	asl a
	asl a
	asl a
	adc <f_time
	ldx <f_step			; (and the byte behind it, 0)
@one:	cmp <f_wide
	bcc @end
	sbc <f_wide
	inx
	cpx #FADE_STEPS
	bcc @one
@end:	sta <f_time
	sep #$20
	.a8
	cpx <f_step
	beq @done
	stx <f_step
	cpx #FADE_STEPS
	bcc :+
	stz <f_on			; it stays as soft as it is now
:	lda f:fade_volumes - 1,x
; volume_say: In: A = the song's volume, 0 = full, else 256ths of it. Only a song that has begun is told. Changes A, X, Y, m_p0, m_kind, m_n and
; what send changes
volume_say:
	sta <m_p0
	lda <s_state
	cmp #S_PLAYS
	bne @done
	lda #LOUD
	sta <m_kind
	jmp send_short
@done:
	rts
; The volume V of the original goes from 100 to 0 in steps of 2, and a voice of volume v plays at -8 * (255 - v * V / 127) / 100 dB. This is
; 256 * 10 ^ (-8 * 200 * (100 - V) / 127 / 100 / 20), for a typical voice of 200
fade_volumes:
	.byte 249, 242, 235, 228, 221, 215, 209, 203, 197, 192, 186, 181, 176, 171, 166, 161, 156, 152, 148, 143, 139, 135, 131, 128, 124
	.byte 120, 117, 114, 110, 107, 104, 101, 98, 95, 93, 90, 88, 85, 83, 80, 78, 76, 74, 71, 69, 67, 65, 64, 62, 60
	.assert * - fade_volumes = FADE_STEPS, error

; ---------------------------------------------------------------- a new song

; song_stop: no song is in the chip any more; why the music stands stays as it was. Changes A, X, Y, s_state, s_song, e_left and what music_stands
; changes.
song_stop:
	lda <s_stands
	pha
	lda #STANDS_MUSIC
	jsr music_stands		; the chip stops playing it
	pla
	sta <s_stands
	stz <s_state
	ldx #0
	stx <s_song
	stz <e_left
	rts

; song_change: the song m_now with the record m_record comes: its first picture. It tells the chip what holds for the whole song, opens its packed
; strokes and the voices' table, and begins the lists of its loads and long sounds. song_works does the rest, in this picture and those behind it. The
; effects go on.
; In:      m_now, m_record; for a jingle a_song = the song below it, which song_aside has put away.
; Out:     s_state = S_LOADS.
; Changes: A, X, Y; nearly all variables from song_begin to song_ends and from song_rest to song_rest_end; e_quiets; eight words of HAVE_AT; what
;          song_stop, ring_kept, jingle_place, echo_silent, echo_length and filter_tell change; at last what pieces_lost changes, or for a jingle over
;          a song jingle_list.
song_change:
	jsr song_stop
	jsr ring_kept
	stz <s_broken
	ldx <m_now
	stx <s_song
	ldx <m_record
	stx <s_record
	lda <m_record + 2
	sta <s_record + 2
	rep #$20
	.a16
	jsr jingle_place
	sep #$20
	.a8
	; The first of its sounds that has no loop
	lda #MEMORY
	sta <m_kind
	lda #<DRUMS
	sta <m_p0
	lda #>DRUMS
	sta <m_p1
	ldy #R_DRUMS
	lda [<s_record],y
	sta <o_three
	stz <o_three + 1
	stz <o_three + 2
	jsr send_three
	; The echo falls silent and writes nothing until it uses its new length; then it goes round once until it may be heard. (A jingle with an
	; echo like that of the song below it goes on with that one's)
	stz <e_events
	stz <e_events + 1
	lda a_own
	beq @streams
	jsr echo_silent
	ldy #R_EDL
	lda [<s_record],y
	jsr echo_length
	jsr filter_tell
	lda [<s_record]
	and #1
	beq @streams			; (without echo nothing is written ever)
	lda #2
	sta <e_left
@streams:
	; Its strokes. (Those of a jingle have a window of their own: the song below it needs the other one again)
	rep #$20
	.a16
	lda #R_INTRO
	sta <o_from
	ldy #R_INTRO_BYTES
	lda [<s_record],y
	sta <o_left
	ldy #R_ROUND_BYTES
	lda [<s_record],y
	sta <o_word
	lda #0
.repeat 8, v
	sta f:HAVE_AT + 16 * v		; its volumes are told from 0 on
.endrepeat
	lda [<s_record]
	and #4				; (a jingle)
	beq :+
	lda #stream_facts_jingle - stream_facts
:	tax
	lda [<s_record]
	and #R_STROKES_ONCE
	cmp #R_STROKES_ONCE		; (carry)
	ldy #sk
	jsr stream_new
	ldy #R_INTRO_BYTES + 2		; (more than 64 KB)
	lda [<s_record],y
	and #$00FF
	asl a
	sta sk + U_LEFT_MORE
	ldy #R_ROUND_BYTES + 2
	lda [<s_record],y
	and #$00FF
	asl a
	sta sk + U_ROUND_MORE
	jsr table_new
	; Its place: two steps before its first one
	lda #.loword(-2)
	sta <s_place
	stz <s_before
	stz <l_place
	stz <l_place + 2
	stz l_rounds			; (and a byte that l_wait begins with)
	stz l_beside
	stz <g_step
	stz <f_time
	ldy #R_FADE
	lda [<s_record],y
	bne :+
	lda #FADE_USUAL
:	sta <f_wide
	; Its long sounds: behind its loads
	stz w_at
	ldy #R_LOADS
	lda [<s_record],y
	and #$00FF
	ldy #LOAD_BYTES
	jsr times
	clc
	adc #RECORD_BYTES
	adc <s_record
	pha
	tay
	lda [<s_record]
	and #2
	beq :+
	tya
:	jsr longs_new
	pla
	sta <o_left
	; The walk of its filter: behind them
	lda [<s_record]
	and #8
	beq @loads
	ldy #R_LONGS
	lda [<s_record],y
	and #$00FF
	ldy #LONG_BYTES
	jsr times
	clc
	adc <o_left
	sta w_at
	ldx #0
	ldy #R_FIR
:	lda [<s_record],y
	sta w_have,x
	iny
	iny
	inx
	inx
	cpx #8
	bcc :-
@loads:
	ldy #R_LOADS_FIRST
	lda [<s_record],y
	sta <l_first			; (and the byte behind it, which is written next)
	stz <lk + K_LEFT
	sep #$20
	.a8
	stz <l_next
	lda #$FF
	sta w_row
	stz <g_bytes
	stz e_quiets
	stz e_quiets + 1
	stz <f_step
	lda #S_LOADS
	sta <s_state
	rep #$20
	.a16
	lda a_song
	beq :+
	jsr jingle_list
	sep #$20
	.a8
	rts
	.a16
:	ldy #R_END
	lda [<s_record],y
	sta <s_end
	sep #$20
	.a8
	jmp pieces_lost			; what the song will write over is not there any more: rooms.s

; echo_silent: the echo unit is not heard, writes nothing, and the main volume is full. Changes A, X, Y, m_p0, m_p1, m_kind, m_n and what send
; changes.
echo_silent:
	ldx #0
@register:	lda f:echo_off,x
	sta <m_p0
	lda f:echo_off + 1,x
	sta <m_p1
	phx
	jsr chip_set
	plx
	inx
	inx
	cpx #echo_off_end - echo_off
	bcc @register
	rts
echo_off:
	.byte $6C, $20, $2C, 0, $3C, 0, $0D, 0, $0C, 127, $1C, 127	; no writing; EVOL, EFB; the main volume
echo_off_end:

; echo_length: the echo unit gets another memory and another length. It uses the new length only when it comes to the end of the old one, or of one
; from before that.
; In:      w_page = the page where its memory lies, A = its length, 0 to 15, 16 ms each.
; Out:     e_dry = clock from which on it surely uses it; until then it must write nothing.
; Changes: A, X, Y, s_page, s_edl, m_p0, m_p1, m_kind, m_n and what look and send change.
echo_length:
	pha
	lda w_page
	sta s_page
	sta <m_p1
	lda #$6D
	sta <m_p0
	jsr chip_set
	pla
	pha
	sta <m_p1
	lda #$7D
	sta <m_p0
	jsr chip_set
	jsr look
	ldx <e_dry
	phx
	lda s_edl			; 8 steps for each 16 ms
	jsr echo_after
	rep #$20
	.a16
	pla
	sec
	sbc <o_clock
	cmp #8 * 15 + ECHO_MARGIN + 1
	bcs :+				; (that clock is over, long ago perhaps)
	adc <o_clock
	cmp <e_dry
	bmi :+
	sta <e_dry
:	sep #$20
	.a8
	pla
	sta s_edl
	rts
; echo_after: when has an echo gone round once from now on? In: A = its length. Out: e_dry = that clock. Changes A. Keeps X, Y
echo_after:
	rep #$20
	.a16
	and #$000F
	asl a
	asl a
	asl a				; (carry is clear)
	adc <o_clock
	adc #ECHO_MARGIN
	sta <e_dry
	sep #$20
	.a8
	rts

; echo_writes: the echo unit writes from now on. Out: e_dry = the clock when it has gone round once. Changes A, X, Y, m_p0, m_p1, m_kind, m_n and
; what look and send change.
echo_writes:
	lda #$6C
	sta <m_p0
	stz <m_p1
	jsr chip_set
	jsr look			; (o_clock was from before all that this pass has sent: nearly the whole margin)
	ldy #R_EDL
	lda [<s_record],y
	bra echo_after

; filter_tell: the echo's filter, as the record has it, eight taps in the registers $0F to $7F. Changes A, X, Y and what chip_record changes.
filter_tell:
	ldy #R_FIR
	lda #$0F
:	phy
	pha
	jsr chip_record
	pla
	ply
	iny
	clc
	adc #$10
	bpl :-
	rts

; chip_record: a register of the chip gets a byte of the record. In: A = register, Y = place in the record. Changes A, X, Y, m_p0, m_p1, m_kind, m_n
; and what send changes.
chip_record:
	sta <m_p0
	lda [<s_record],y
	sta <m_p1
; chip_set: a register of the chip gets a value. In: m_p0 = register, m_p1 = value. Out: carry set = the chip did not answer. Changes A, X, Y,
; m_kind, m_n and what send changes
chip_set:
	lda #CHIP
	sta <m_kind
	jmp send_short

; send_three: the three bytes o_three go to where m_kind, m_p0 and m_p1 say. Out: carry set = the chip did not answer. Changes A, X, Y, m_n, m_from
; and what send changes
send_three:
	lda #1
	sta <m_n
	ldx #sound_page + o_three
	stx <m_from
	stz <m_from + 2
	jmp send

; table_new: opens the voices' table of a song, which says for every voice how much it would be missed: 4 bytes for each 16 steps of intro and
; round. Only its first row is wanted at once.
; A16, X16. Changes A, X, Y, all t_xxx, w_first, w_step, tk, o_from, o_left, o_word and what stream_new changes.
.a16
table_new:
	lda #R_TABLE_INTRO
	sta <o_from
	ldy #R_INTRO_STEPS + 1
	lda [<s_record],y
	sta <t_steps + 1
	dey
	lda [<s_record],y
	sta <t_steps
	sta w_first
	sta w_step
	ldy <t_steps + 2
	jsr rows_of
	sta <o_left
	lsr a
	lsr a
	sta <t_rows
	ldy #R_ROUND_STEPS + 1
	lda [<s_record],y
	sta <t_round + 1
	dey
	lda [<s_record],y
	sta <t_round
	ldy <t_round + 2
	jsr rows_of
	pha
	lsr a
	lsr a
	sta <t_round_rows
	lda #TABLE_WINDOW
	sta <t_get
	sta <t_put
	lda #4 * ROWS_FIRST
	sta <t_ahead
	pla
	sta <o_word
	ldx #stream_facts_table - stream_facts
	lda [<s_record]
	and #4
	beq :+
	ldx #stream_facts_table_jingle - stream_facts
:	lda [<s_record]
	and #R_TABLE_ONCE
	cmp #R_TABLE_ONCE		; (carry)
	ldy #tk
	jsr stream_new
	jmp row_new
; rows_of: how many bytes of the table so many steps have. In: A and the two lowest bits of Y = steps, 18 bits. A16. Out: A = bytes. Changes o_word
rows_of:
	clc
	adc #15
	sta <o_word
	tya
	adc #0
	lsr a
	ror <o_word
	lsr a
	ror <o_word
	lda <o_word
	and #.loword(~3)
	rts
.a8

; ---------------------------------------------------------------- while it plays

.segment "WRAMCODE"
; song_goes_on: once in a picture: the song's place has gone on (look): s_delta = steps since the last picture, and what counts them goes on as
; well: the row of the voices' table that holds now, the loads' place and their patience.
; Changes: A, s_delta, s_before, l_place, l_wait, t_get, t_row, t_steps, w_step.
; Keeps:   X, Y.
song_goes_on:
	rep #$20
	.a16
	lda <s_place
	sec
	sbc <s_before
	bpl :+				; (a step too many was counted, or the song is not at its first step yet)
	lda #0
:	sta <s_delta
	beq @done
	clc
	adc <s_before
	sta <s_before
	lda <s_delta
	clc
	adc <l_place
	sta <l_place
	bcc :+
	inc <l_place + 2
:	lda l_wait			; (once below zero it stays there)
	bmi :+
	sec
	sbc <s_delta
	sta l_wait
:	lda <s_delta
@row:	; the table: a row for each 16 steps
	cmp <t_row
	bcc @here
	sbc <t_row
	pha
	lda <t_get
	jsr row_behind
	sta <t_get
	jsr row_new
	pla
	bra @row
@here:	eor #$FFFF
	sec
	adc <t_row
	sta <t_row
@done:	sep #$20
	.a8
	rts

; row_new: the voices' table goes on by a row. The last row of a stretch may be shorter: the round begins with a row of its own.
; Out:     t_row = the steps of the row that holds from now on, t_steps = what the stretch has behind it. A16.
; Changes: A, w_step at the beginning of a round.
; Keeps:   X, Y.
.a16
row_new:
	lda <t_steps
	ora <t_steps + 1
	bne :+
	lda <t_round
	sta <t_steps
	clc
	adc w_first
	sta w_step
	lda <t_round + 1
	sta <t_steps + 1
:	lda <t_steps + 1
	and #$FF00			; (its third byte)
	bne @whole
	lda <t_steps
	cmp #16
	bcc @some
@whole:	lda <t_steps
	sec
	sbc #16
	sta <t_steps
	bcs :+
	dec <t_steps + 2		; (a word, but the byte behind it only changes if this one is 0: never here)
:	lda #16
	sta <t_row
	rts
@some:	sta <t_row
	stz <t_steps
	rts
.a8

.segment "CODE"
; walk_goes_on: the echo's filter walks from row to row of its table, a new row for each 16 steps: the taps that differ are told to the chip. The
; song's step begins again with the round, as for the voices' table.
; In:      w_at = its first row, not 0.
; Changes: A, X, Y, w_row, w_have, o_from, m_p0, m_p1, m_kind, m_n and what send changes.
walk_goes_on:
	lda w_step
	sec
	sbc <t_steps			; (of all these numbers the low byte is enough)
	sec
	sbc <t_row
	lsr a
	lsr a
	lsr a
	lsr a
	cmp w_row
	beq @done
	sta w_row
	rep #$20
	.a16
	and #WALK_ROWS - 1
	asl a
	asl a
	asl a
	adc w_at
	sta <o_from
	sep #$20
	.a8
	lda <s_record + 2
	sta <o_from + 2
	ldx #0
@tap:
	txy
	lda [<o_from],y
	cmp w_have,x
	beq @next
	sta w_have,x
	sta <m_p1
	txa
	asl a
	asl a
	asl a
	asl a
	ora #$0F
	sta <m_p0
	phx
	jsr chip_set
	plx
@next:
	inx
	cpx #8
	bcc @tap
@done:
	rts

; times: Out: A = A x Y, for a small A: it adds. A16, X16. Changes X, o_word. Keeps Y
.a16
times:
	tax
	beq @done
	lda #0
	sty <o_word
	clc
:	adc <o_word
	dex
	bne :-
@done:	rts
.a8

.segment "WRAMCODE"
; table_ahead: t_ahead bytes of the voices' table lie ready in TABLE_WINDOW as whole rows, so that the choice of a voice can look ahead. In the ROM
; each row says only what is another than in the one before it (EOR); the first one of a stretch stands there as it is.
; Changes: A, X, Y, t_put, t_rows, t_ahead (more for the next picture, up to ROWS_AHEAD rows), tk and what unpack changes.
ROWS_AHEAD	= 40			; 1.3 s
ROWS_FIRST	= 1			; ... when a song begins: its first note need not wait for them. The others follow, ROWS_MORE in each picture
ROWS_MORE	= 4
ROWS_SEEN	= 4 * FAR_LOOKS + 4	; ... as far as the choice of a voice looks
table_ahead:
	rep #$20
	.a16
	lda <t_put
	sec
	sbc <t_get
	and #TABLE_BYTES - 1
	cmp <t_ahead
	bcs @done
	lda <t_rows
	bne :+
	lda <t_round_rows
	sta <t_rows
	stz tk + U_ROW
	stz tk + U_ROW + 2
:	dec <t_rows
	sep #$20
	.a8
	phd
	pea tk
	pld
	phb
	lda #$7F
	pha
	plb
	; Until a whole row lies in the window, or the stream has no more: unpack. Then the row is taken out
@some:	lda <U_WHOLE
	bmi @row
	ldx <U_AHEAD
	cpx #4
	bcs @row
	jsl UNPACK_AT
	bra @some
@row:	rep #$21
	.a16
	ldx <U_GET
	lda a:0,x
	eor <U_ROW
	sta <U_ROW
	lda a:2,x
	eor <U_ROW + 2
	sta <U_ROW + 2
	txa
	adc #4
	cmp <U_END
	bne :+
	lda <U_BEGIN
:	sta <U_GET
	lda <U_AHEAD
	sec
	sbc #4
	sta <U_AHEAD
	plb
	pld
	ldx <t_put
	lda tk + U_ROW
	sta a:0,x
	lda tk + U_ROW + 2
	sta a:2,x
	txa
	jsr row_behind
	sta <t_put
	bra table_ahead
	.a16
@done:	lda <t_ahead
	cmp #4 * ROWS_AHEAD
	bcs :+
	adc #4 * ROWS_MORE
	sta <t_ahead
:	sep #$20
	.a8
	rts
; row_behind: In: A = a row in TABLE_WINDOW. Out: A = the next one. A16. Keeps X, Y
	.a16
row_behind:
	clc
	adc #4
	cmp #TABLE_WINDOW + TABLE_BYTES
	bcc :+
	lda #TABLE_WINDOW
:	rts
.a8

.segment "CODE"
; song_load: the next message of what the song wants in the sound memory: the rest of the load that is on its way, or the next one whose time has
; come. Behind the last one those of the round begin again.
; Out:     carry set = nothing is due now, and l_wait says for how many steps.
; Changes: A, X, Y, lk, l_next, l_place, l_rounds, l_wait, o_from and what some_bytes changes.
song_load:
	ldx <lk + K_LEFT
	beq @next
@send:
	ldx #lk
	jsr some_bytes
	clc
	rts
@next:
	lda <l_next
	ldy #R_LOADS
	cmp [<s_record],y
	bcc @look
	ldy #R_LOADS_ROUND		; all are there: the round wants its own ones again
	lda [<s_record],y
	cmp <l_next
	bcc :+
	ldx #$7FFF			; none ever comes (after a minute it is looked at again)
	stx l_wait
	sec
	rts
:	sta <l_next
	lda #1
	sta l_rounds
	ldy #R_ROUND_STEPS
	rep #$20
	.a16
	lda <l_place
	sec
	sbc [<s_record],y
	sta <l_place
	iny
	iny
	lda [<s_record],y
	and #$00FF
	eor #$FFFF
	adc <l_place + 2		; (the carry is that of the subtraction)
	sta <l_place + 2
	sep #$20
	.a8
@look:
	rep #$20
	.a16
	lda <l_next
	and #$00FF
	jsr load_entry
	sep #$20
	.a8
	lda <s_state
	cmp #S_PLAYS
	bne @now			; before the first note there is no "not before"
	rep #$20
	.a16
	ldy #L_FROM_STEP
	lda <l_place
	sec
	sbc [<o_from],y
	sta l_wait			; (its sign is not known yet)
	ldy #L_FROM_STEP + 2
	lda [<o_from],y
	and #$00FF
	eor #$FFFF
	adc <l_place + 2
	bpl @now
	inc a				; -1: less than 65,536 steps are left
	bne @far
	clc
	sbc l_wait			; (A was 0; one less: below zero it is time)
	bpl :+
@far:	lda #$7FFF
:	sta l_wait
	sep #$21			; sets carry
	.a8
	rts
@now:
	sep #$20
	.a8
	ldx #$FFFF			; look again right behind this one
	stx l_wait
	inc <l_next
	rep #$20
	.a16
	ldy #L_ROM
	lda [<o_from],y
	sta <lk + K_FROM
	iny
	lda [<o_from],y
	sta <lk + K_FROM + 1
	ldy #L_TO
	lda [<o_from],y
	cmp #JINGLE_AT
	bcc :+
	clc
	adc a_off			; (0 but for a jingle)
:	sta <lk + K_TO
	ldy #L_BYTES
	lda [<o_from],y
	sta <lk + K_LEFT
	sep #$20
	.a8
	jmp @send

; load_entry: In: A = number of a load. Out: o_from = its entry in the record. A16. Changes A, o_word. Keeps X, Y
	.a16
load_entry:
	sta <o_word
	asl a
	adc <o_word
	asl a
	asl a
	adc <o_word			; 13 bytes each
	adc #RECORD_BYTES
	adc <s_record
	sta <o_from
	sep #$20
	.a8
	lda <s_record + 2
	sta <o_from + 2
	rep #$20
	.a16
	rts
	.a8

; song_loads: before the first note: brings what must be there until this picture is over.
; Out:     carry set = there is more to do, but a new picture has begun or the chip is silent; carry clear = s_state is S_READY.
; Changes: A, X, Y, l_first, l_beside and what song_load changes.
song_loads:
@more:
	ldx <lk + K_LEFT
	bne @go
	lda <l_next
	cmp <l_first
	bcc @go
	lda sl_fx
	ora sl_fx + 2
	ora sl_fx + 4
	ora sl_fx + 6
	beq @ready
	jsr song_beside
	bcs @ready
@go:	jsr song_load
	bcs @ready			; (the record says more than there are)
	lda <m_lost
	cmp #SILENT_CHIP
	bcs @over
	jsr picture_over
	bcc @more
@over:	rts
@ready:
	lda #S_READY
	sta <s_state
	clc
	rts

; song_beside: an effect sounds while the song is about to begin. A recording takes a third of what a picture sends, and each new one a whole
; picture for its first 80 blocks: the sounds of the song's first second would come up to 0.1 s behind their notes, which would play what lies
; there from before. And a held note that such an effect takes away comes back in its sound's loop, maybe right behind its key
; (sound/own/convert/samples.py, BACK). So BESIDE_BYTES more of the sounds come before the first note, three or four pictures, but none that has
; to wait for another sound's end.
; In:      all of the first loads are there.
; Out:     carry clear = there is more to come, and l_first says how far.
; Changes: A, Y, l_beside, l_first, o_from, o_word.
; Keeps:   X.
BESIDE_BYTES	= 3072			; (2 KB are too few in River: the bell of MARINE in Retro comes back behind an effect 1 ms before the end
					; of its loop lies there. 2,817 bytes come up to there)
song_beside:
	lda l_beside
	beq :+
	sec				; it has had them
	rts
:	inc l_beside
	rep #$20
	.a16
	lda #0
@one:	pha				; bytes
	lda <l_first
	and #$00FF
	sta <o_word
	ldy #R_LOADS
	lda [<s_record],y
	and #$00FF
	cmp <o_word
	beq @all
	lda <o_word
	jsr load_entry
	lda [<o_from]
	ldy #L_FROM_STEP + 1
	ora [<o_from],y
	bne @all
	sep #$20
	.a8
	inc <l_first
	rep #$21
	.a16
	pla
	ldy #L_BYTES
	adc [<o_from],y
	cmp #BESIDE_BYTES
	bcc @one
	pha
@all:	pla
	sep #$20
	.a8
	lda <l_next
	cmp <l_first
	rts

; song_begins: everything is there and nothing keeps the song standing: its first strokes go into the chip's ring, then START. If they turn out to
; be no strokes (s_broken) it does not begin.
; Changes: A, X, Y, s_runs, s_state, l_wait, g_ready, m_budget and what table_ahead, strokes, longs_fill, jingle_echo and ring_meanwhile change.
song_begins:
	jsr ring_meanwhile		; (this and what follows takes a recording's time, too)
	lda <o_read			; the ring begins right behind the place where the last song was read
	sta <g_written
	sta <g_named
	; (the last song's step would let `strokes` think that this one is far along, and fill the whole ring)
	ldx #0
	stx <g_last			; (nothing of it lies there yet)
	ldx #$7FFF
	; (no limit for these bytes)
	stx <m_budget
	lda a_own
	bne :+
	jsr jingle_echo
:
	jsr table_ahead
	jsr ring_meanwhile		; (each of the two can take more than a picture beside the whole game)
	ldx #.loword(FIRST_GROUP - PIECE_STEPS)
	stx <g_ready
	ldx #FIRST_STEPS		; (the song's place is still 2 steps before the first one)
	jsr strokes_upto
	jsr longs_fill
	lda <s_broken
	bne song_broken
	lda <o_read
	sta <m_p0
	lda #2
	sta <m_p1
	lda #START
	sta <m_kind
	jsr send_short
song_starts:
	jsr look
	ldx #.loword(-2)
	stx <s_place
	stx l_wait
	lda #$80
	sta <s_runs
	lda #S_PLAYS
	sta <s_state
	ldx #READY_STEPS		; now the rest of the quarter of a second: whoever began the song may well be about to load a room
	jsr strokes_upto
song_broken:
	ldx #PICTURE_BYTES
	stx <m_budget
	rts

; strokes_upto: strokes for the first X steps, a few more at a time: beside the whole game a quarter of a second of them can take three pictures,
; and a recording has blocks for two and a half.
; In:      X = steps, a multiple of PIECE_STEPS away from g_ready = those that are there.
; Changes: A, Y, g_ready and what strokes and ring_meanwhile change.
strokes_upto:
	phx
@more:	rep #$21
	.a16
	lda <g_ready
	adc #PIECE_STEPS
	sta <g_ready
	sep #$20
	.a8
	jsr strokes
	jsr ring_meanwhile
	rep #$20
	.a16
	lda <g_ready
	cmp 1,s
	sep #$20
	.a8
	bne @more
	plx
	rts

; ---------------------------------------------------------------- the echo unit after a change

; echo_goes_on: once in a picture as long as e_left is not 0. When the echo unit surely uses its new length it writes again; when it has gone round
; once more it may be heard. Until then the song's own strokes for the echo (room_seen) are kept back: its memory still holds something else. Those
; that were kept back although their step comes later are told here, up to 4 steps beside it.
; e_left: 2 = it waits for the new length, 1 = for the round, bit 7 = it is heard, but strokes may still have to be told, 0 = nothing to do.
; Changes: A, X, Y, e_left, e_dry, e_told, o_three, o_word, m_p0, m_p1, m_kind, m_n and what look and send change.
echo_goes_on:
	lda <e_left
	beq @done
	bmi @late
	rep #$20
	.a16
	lda <o_clock
	sec
	sbc <e_dry
	sep #$20
	.a8
	bmi @done
	dec <e_left
	beq @heard
	jmp echo_writes
@done:
	rts
@late:
	ldx e_told
	jsr event_due
	bcs @over
	lda e_log + 2,x
	sta <m_p0
	lda e_log + 3,x
	sta <m_p1
	inx
	inx
	inx
	inx
	stx e_told
	jsr chip_set
	bra @late
@over:	cpx <e_events
	bcc :+
	stz <e_left
:	rts
@heard:	; the settings that hold at the song's place by now, not those of its beginning
	ldy #R_EFB
	lda [<s_record],y
	sta <o_three
	iny
	lda [<s_record],y
	sta <o_three + 1
	iny
	lda [<s_record],y
	sta <o_three + 2
	ldx #0
	lda <s_state
	cmp #S_PLAYS
	bne @set
	; Every stroke in e_log whose step is over: its value takes the place of the record's
@event:
	jsr event_due
	bcs @set
	ldy #0
	lda e_log + 2,x
	cmp #$0D
	beq :+
	iny
	cmp #$2C
	beq :+
	iny
:	lda e_log + 3,x
	sta sound_page + o_three,y
	inx
	inx
	inx
	inx
	bra @event
@set:
	stx e_told
	lda #$80			; (not 0: some may still have to be told. The song's next strokes may speak for themselves)
	sta <e_left
	lda #$0D
	ldx <o_three
	jsr @one
	lda #$2C
	ldx <o_three + 1
	jsr @one
	lda #$3C
	ldx <o_three + 2
@one:	sta <m_p0			; A = register, X = its value in the low byte
	stx <o_word
	lda <o_word
	sta <m_p1
	jmp chip_set

; event_due: has the step of a stroke in e_log come? In: X = its place there. Out: carry set = there is none, or its step lies ahead. Changes A.
; Keeps X, Y
event_due:
	cpx <e_events
	bcs @no
	rep #$20
	.a16
	lda e_log,x
	sec
	sbc <s_place
	sec
	sbc #7				; (3 steps until it arrives, and the half of a picture)
	sep #$20
	.a8
	bpl @no				; (bit 15: SEP does not touch it)
	clc
	rts
@no:	sec
	rts

; room_seen: a stroke for the echo unit goes by, in a group that is not in the ring yet. As long as the echo may not be heard, it is noted, and
; group_take sends the stroke itself to a register that does nothing. (Rare: it need not be in the work RAM, which is full)
; In:      g_first = register, A = value, g_step = its step, g_seen = its place in the group; data bank $7E.
; Changes: A, Y, e_log, e_events, e_quiet, e_quiets.
; Keeps:   X.
room_seen:
	pha
	lda <e_left
	beq @drop
	bmi @drop
	lda <g_first
	and #$0F
	cmp #$0F
	beq @drop			; the filter is there already
	ldy <e_events
	cpy #E_LOG_BYTES
	bcs @drop
	lda e_quiets
	cmp #QUIETS
	bcs @drop
	lda <g_first
	sta a:e_log + 2,y
	pla
	sta a:e_log + 3,y
	rep #$20
	.a16
	lda <g_step
	sta a:e_log,y
	tya
	clc
	adc #4
	sta <e_events
	ldy e_quiets
	sep #$20
	.a8
	; The register is the stroke's first byte: so far behind the group's beginning. (The window itself must stay as it is, later bytes are
	; copied from it)
	lda <g_seen
	sta a:e_quiet,y
	iny
	sty e_quiets
	rts
@drop:	pla
	rts
