; Cave Story for the SNES, by Ryuvern, 2027. Licence: GPLv3, see LICENCES.md
;
; The shooting star: our own sound under the screen at power-on, which comes before anything of the game runs (src/platform/start.s). It is a song
; of a kind, number SONG_STAR, that nobody else asks for (sound/own/start/star.py), and it is played by the driver and the code that play all
; others. When the screen is over the sound chip is sent back into the loader that it has in its ROM, as it is after power-on, and this side's
; variables are cleared by sound_clear anyway: so the game begins its sound as it would without this.
;
; Four far calls for the screen, on the main CPU while the SA-1 is held. A8, X16, D = 0, DB = 0, as they leave them. All change A, X, Y and nearly
; all variables of the sound.
;	start_sound_boot	once, in the dark: starts the sound chip and waits until what its first notes need lies there and its echo's
;				memory, if it has one, is clean. A quarter of a second, 0.8 s at the most
;	start_sound_play	once, when the star shall fall: right in front of the start_sound_frame of the same picture. The
;				first tone comes 4 ms behind that
;	start_sound_frame	in every picture from start_sound_boot on, right behind its vertical blank. A = how loud, 15 = full to
;				0 = silence: when the screen goes, it is told less and less, and the volume follows in steps too small to be
;				heard. It brings the rest of the star's sounds, too, so no picture may lack it
;	start_sound_end		once, when it is dark again. Two or three pictures
.export start_sound_boot : far, start_sound_play : far, start_sound_frame : far, start_sound_end : far
.import __WRAMCODE_LOAD__, __WRAMCODE_RUN__, __WRAMCODE_SIZE__
SONG_STAR	= 44			; NUMBER in sound/own/start/star.py
START_FULL	= 15			; how loud, for the screen
START_QUIET	= 60			; pictures behind the first tone in which nothing is loaded
START_AHEAD	= 128			; bytes of strokes that lie unpacked beyond that quarter of a second
START_LATER	= 1000			; steps: what is needed before that lies there when it begins. Behind them there is time for 11 KB in a second
START_PATIENCE	= 48			; pictures that start_sound_boot waits at the most: an echo of 240 ms goes round twice in 30
.assert SONG_STAR > SONG_HOUSE && SONG_STAR < SOUND_SONGS, error, "the star's number"

.segment "SNDRAM"
; Its own variables: sound_clear does not touch them, start_sound_end does
start_level:	.res 1			; how loud it shall be; START_FULL until something else is told
start_volume:	.res 1			; the volume now
start_ready:	.res 1			; not 0: it can begin
start_quiet:	.res 2			; pictures until it loads the rest of its sounds,
start_left:	.res 2			; ... and the bytes that are left of the piece on its way

.segment "CODE"
start_far:	rtl				; SOUND_CALL returns through this one
.segment "CODE0"			; bank 0 is full, and the screen lies in this one, too
.a8
.i16
.macro SOUND_PAGE			; the sound's own direct page
	pea sound_page
	pld
.endmacro
.macro MAIN_PAGE
	pea 0
	pld
.endmacro
; One of the sound's own routines, which lie in bank 0 and end with RTS: it returns to start_far, and that returns here. Every register arrives and
; comes back as with JSR
.macro SOUND_CALL routine
	phk
	pea .loword(* + 9)		; (the last byte of this macro)
	pea .loword(start_far - 1)
	jml routine
.endmacro

; The four far calls: see the head of this file. Out of start_sound_boot: start_ready = 0 if the chip does not answer or the star is not there in
; time
start_sound_boot:
	rep #$20			; Part of the sound's code runs in work RAM. main_reset lays it there again behind the screen
	.a16
	ldx #.loword(__WRAMCODE_LOAD__)
	ldy #.loword(__WRAMCODE_RUN__)
	lda #__WRAMCODE_SIZE__ - 1
	mvn #0, #0
	sep #$20
	.a8
	lda #$02			; ... and it counts pictures in the shared block, which the main CPU may not write yet
	sta SIWP
	ldx #0
	stx sh_vblanks
	SOUND_CALL sound_clear
	SOUND_CALL sound_boot
	stz start_ready
	SOUND_PAGE
	lda #STANDS_PAUSE		; the star is loaded, and its echo's memory gets clean, but it waits
	sta <s_stands
	ldx #SONG_STAR
	stx <r_music
	SOUND_CALL music_play
	lda #START_FULL
	sta start_level
	lda #127
	sta start_volume
	MAIN_PAGE
	ldx #START_PATIENCE
@picture:
	phx
	jsr start_blank
	jsr start_picture
	plx
	lda sound_page + m_dead
	bne @dead
	lda sound_page + s_state
	cmp #S_READY
	bne :+
	lda sound_page + e_left		; 0: its echo may be heard, or it has none
	beq @there
:	dex
	bne @picture
@dead:	rtl
@there:
	; The first quarter of a second lies ready before it begins: the strokes, the table of voices and the first blocks of the long sounds. This
	; takes five pictures, and the first letter comes with the first tone
	SOUND_PAGE
@load:	jsr start_later			; and so do the sounds that it needs in its first two seconds
	bcs :+
	SOUND_CALL song_load
	lda <m_lost
	beq @load
:	lda <o_read			; (from here on as in song_begins, songs.s)
	sta <g_written
	sta <g_named
	ldx #0
	stx <g_last
	ldx #$7FFF
	stx <m_budget
	SOUND_CALL table_ahead
	ldx #.loword(FIRST_GROUP - PIECE_STEPS)
	stx <g_ready
	ldx #READY_STEPS
	SOUND_CALL strokes_upto
	SOUND_CALL longs_fill
	phb				; ... and the next strokes are unpacked, or the first two pictures would have hardly any time for the letters
	lda #$7E
	pha
	plb
	phd
	pea sk
	pld
	ldx #START_AHEAD
	stx <U_WANT
	jsl UNPACK_AT
	pld
	plb
	inc start_ready
	MAIN_PAGE
	rtl

; start_later: Out: carry set = whatever the star still wants in the sound memory has time until START_LATER. D = sound_page. Changes A, X, Y,
; o_from, o_word
start_later:
	ldx <lk + K_LEFT
	bne @no
	lda <l_next
	ldy #R_LOADS
	cmp [<s_record],y
	bcs @yes			; (it wants nothing more)
	rep #$20
	.a16
	and #$00FF
	SOUND_CALL load_entry
	ldy #L_UNTIL_STEP
	lda [<o_from],y
	cmp #START_LATER
	sep #$20
	.a8
	rts
@no:	clc
@yes:	rts

; start_blank: waits for the next vertical blank; one that is there already does not count. Changes A
start_blank:
:	lda HVBJOY
	bmi :-
:	lda HVBJOY
	bpl :-
	rts

; start_picture: the sound's work of one picture: counts it in sh_vblanks and calls sound_main. D = 0. Changes A, X, Y and what sound_main changes
start_picture:
	ldx sh_vblanks
	inx
	stx sh_vblanks
	SOUND_CALL sound_main
	rts

start_sound_play:
	lda start_ready
	beq @done			; (the chip does not answer)
	SOUND_PAGE
	stz <s_stands
	lda <o_read
	sta <m_p0
	lda #2
	sta <m_p1
	lda #START
	sta <m_kind
	SOUND_CALL send_short
	SOUND_CALL look
	ldx #.loword(-2)
	stx <s_place
	lda #$80
	sta <s_runs
	lda #S_PLAYS
	sta <s_state
	ldx #START_QUIET
	stx start_quiet
	ldx <lk + K_LEFT		; (start_loads)
	stx start_left
	ldx #0
	stx <lk + K_LEFT
	ldx #$7FFF
	stx l_wait
	MAIN_PAGE
@done:	rtl

start_sound_frame:
	sta start_level
	jsr start_softer
	jsr start_picture
	jsr start_loads
	rtl

; start_loads: The rest of its sounds, one message in a picture, and none until the letters stand: a picture must have time for them. By themselves
; the sound's own loads would come two and three at a time, whatever else has to be done; so they never hear of the piece that is on its way. D = 0.
; Changes A, X, Y, start_quiet, start_left, l_wait, lk and what song_load changes
start_loads:
	lda sound_page + s_runs
	bpl @done
	ldx start_quiet
	beq :+
	dex
	stx start_quiet
	rts
:	SOUND_PAGE
	ldx start_left
	stx <lk + K_LEFT
	SOUND_CALL song_load
	ldx <lk + K_LEFT
	stx start_left
	ldx #0
	stx <lk + K_LEFT
	ldx #$7FFF
	stx l_wait
	MAIN_PAGE
@done:	rts

; start_softer: the chip's main volume goes to start_level, at most an eighth of itself in a picture (1.2 dB), so no step can be heard. D = 0.
; Out:     zero flag set = it is there.
; Changes: A, X, Y, start_volume, m_p0, m_p1, o_word and what chip_set changes.
start_softer:
	SOUND_PAGE
	lda <s_state			; (it does not play yet, or the chip is silent: the volume stays full)
	cmp #S_PLAYS
	bne @there
	lda <m_dead
	bne @there
	lda #0
	xba
	lda start_level
	tax
	lda f:start_volumes,x
	cmp start_volume
	bcs @there			; (it never gets louder again)
	sta <o_word
	lda start_volume
	lsr a
	lsr a
	lsr a
	bne :+
	inc a				; (under 8 there is no smaller step than 1)
:	eor #$FF
	sec
	adc start_volume
	cmp <o_word
	bcs :+
	lda <o_word
:	sta start_volume
	sta <m_p1
	lda #$0C			; left and right
	sta <m_p0
	SOUND_CALL chip_set
	lda #$1C
	sta <m_p0
	SOUND_CALL chip_set
	MAIN_PAGE
	lda #1
	rts
@there:	MAIN_PAGE
	lda #0
	rts
start_volumes:				; for each start_level from 0 to 15: 2.8 dB between two of them, so it falls evenly for the ear
	.byte 0, 1, 2, 3, 4, 5, 7, 10, 13, 18, 25, 35, 48, 67, 92, 127

start_sound_end:
	stz start_level			; what is still to be heard goes away as softly as the rest: nothing if the screen has waited for it
:	jsr start_softer
	beq :+
	jsr start_blank
	jsr start_picture
	bra :-
:	SOUND_PAGE
	lda #$6C			; nothing sounds and the echo writes nothing: now its memory may be written
	sta <m_p0
	lda #$60
	sta <m_p1
	SOUND_CALL chip_set
	lda #MEMORY
	sta <m_kind
	ldx #GUEST_AT
	stx <m_p0
	lda #(home_end - home) / 3
	sta <m_n
	ldx #.loword(home)
	stx <m_from
	lda #^home
	sta <m_from + 2
	SOUND_CALL send
	ldx #0
	stx <m_p0
	lda #PARK			; the driver goes to what lies at GUEST_AT, and does not come back
	sta <m_kind
	SOUND_CALL send_short
	ldx #$BBAA			; the loader shows that it is there
	ldy #BOOT_PATIENCE
:	cpx APUIO0
	beq :+
	dey
	bne :-
:	MAIN_PAGE
	stz SIWP
	; The work RAM as it was, too: what the sound has used is empty, so the game begins exactly as without the star
	ldx #0
@clear:
	lda f:start_used,x
	sta WMADDL
	lda f:start_used + 1,x
	sta WMADDL + 1
	lda f:start_used + 2,x
	sta WMADDH
	lda f:start_used + 3,x
	sta $4375
	lda f:start_used + 4,x
	sta $4376
	ldy #<WMDATA << 8 | $08		; the same byte again and again
	sty $4370
	ldy #.loword(start_nothing)
	sty $4372
	lda #^start_nothing
	sta $4374
	lda #$80
	sta MDMAEN
	inx
	inx
	inx
	inx
	inx
	cpx #start_used_end - start_used
	bcc @clear
	rtl
; What the sound has used of the work RAM: first and last byte, all of it cleared by start_sound_end
.macro USED first, last
	.faraddr first
	.word last + 1 - first
.endmacro
start_used:
	USED $7E0200, $7E0FDF		; the variables, and of the stack what lies deeper than anybody is now
	USED $7E2000, $7EDFFF
	USED $7EF100, $7EFFFF
	USED $7FA800, $7FFFFF
start_used_end:
start_nothing:	.byte 0

; For the sound chip, at GUEST_AT: back into the loader in its ROM
home:
	.byte $8F, $6C, $F2		; mov 0xf2, #0x6c
	.byte $8F, $E0, $F3		; mov 0xf3, #0xe0	; its voices are reset, it is mute, no echo: as at power-on
	.byte $8F, $B0, $F1		; mov 0xf1, #0xb0	; no timer, empty ports, and its ROM can be seen
	.byte $5F, $C0, $FF		; jmp !0xffc0
home_end:
.assert (home_end - home) .mod 3 = 0, error, "a message has whole exchanges"
