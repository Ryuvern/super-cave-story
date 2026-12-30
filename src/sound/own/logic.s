; Cave Story for the SNES, by Ryuvern, 2027. Licence: GPLv3, see LICENCES.md
;
; Sound requests of the game's logic: the far calls that sound.inc offers. They are collected during a frame and go to the main CPU with the frame's
; packet, so a sound starts when the picture it belongs to appears. Runs on the SA-1.
;
; Rule for all fsound_xxx: jsl, A16, X16, data bank 0, any direct page. They change A and X, nothing else but the variables below;
; fsound_step_events changes Y, too.
.include "platform.inc"
.include "sound.inc"
.include "own_tables.inc"
.smart				; REP and SEP tell the assembler the sizes as well

.segment "PLATRAM"
snd_fx:		.res 4			; The two most important effects of the frame: SFX_n ^ $FF, 0 = none, more important first
snd_state:	.res 2			; As PKT_SOUND + 4: the third effect lies in it
snd_queue:	.res 8			; Requests that need their order, 0 = none; one goes out per frame
song_now:	.res 2			; The number of the song that plays
song_old:	.res 2			; ... and of the one before it, + SONG_FADED when the one that plays has been told to fade,
					; + SONG_OWN when the one that plays is SONG_HOUSE. (The sound test tells the fade again)
SONG_FADED	= $8000
	.assert SONG_HOUSE_ROW = SONG_HOUSE, error, "sound/own/convert/kit.py has another number for the song of Cthulhu's Abode"

.segment "CODE"
.a16
.i16

; fsound_effect: one effect, by the original's number. Of all requests in a frame the three most important ones are kept, and the same one counts
; once.
; The first effect of a frame and the most important one again are the short ways, because that is what nearly every call is:
; the original asks for 1.05 effects in a step that has any, for three different ones in 55 of 106,391.
; In:      A = the original's number of a sound; one that has no effect is taken and does nothing.
; Changes: A, X, snd_fx, snd_state.
fsound_effect:
	and #$007F
	tax
	lda f:SFX_OF,x
	and #$00FF
; fsound_ranked: the same for a number that the code knows. In: A = SFX_n ^ $FF: the greater, the more important
fsound_ranked:
	cmp snd_fx
	beq @done			; The most important one again (or, in a frame without effects, a number that has no effect)
	bcs @first
	cmp snd_fx + 2
	beq @done
	bcs @second
	jsr third
@done:
	rtl
@first:
	ldx snd_fx + 2
	bne @both
@move:	ldx snd_fx
	stx snd_fx + 2
	sta snd_fx
	rtl
@second:
	ldx snd_fx + 2			; The second one becomes the third
	sta snd_fx + 2
	txa
	jsr third
	rtl
@both:	pha
	txa
	jsr third
	pla
	bra @move

; third: an effect gets the third place if it is more important than the one that has it. In: A = as in snd_fx, or 0. Changes A, snd_state. Keeps X,
; Y
third:
	and #$007F			; SFX_n ^ $7F
	xba
	pha
	lda snd_state
	and #SND_THIRD
	cmp 1,s
	bcs @drop			; (the same one again, too)
	lda snd_state
	and #.loword(~SND_THIRD)
	ora 1,s
	sta snd_state
@drop:	pla
	rts

; fsound_step_events: the sounds among the engine's events of a step. In: X = bytes in the list (event_end). Changes A, X, Y, snd_fx, snd_state.
fsound_step_events:
	txa
	beq step_end
	sec
step_next:
	sbc #STEP_EVENT_SIZE		; From the last one to the first: the order does not matter. Carry set
	tax
	lda f:STEP_EVENTS,x
	dec a				; One cycle less than a comparison, and the carry stays set
	.assert STEP_EVENT_SOUND = 1, error, "fsound_step_events: the kind of a sound"
	beq step_sound
	txa
	bne step_next
step_end:
	rtl
step_sound:
	lda f:STEP_EVENTS + 2,x
	txy
	tax
	lda f:SFX_OF,x
	and #$00FF
	cmp snd_fx
	beq step_done
	jsl fsound_ranked		; (it keeps Y)
step_done:
	tya
	sec
	bne step_next
	rtl

; Requests that need their order wait in a queue: a script may ask for several in one frame. When four wait already, the pieces for a room or for
; weapons give way, or an effect that shall stop: a change of the music must never be lost, for song_now has it already, and nobody would ask for it
; again. If four changes of the music wait, the last one is replaced. song_now is the song that was asked for last, as the original keeps it: a
; saved game gets it. The main CPU's side (m_now, m_old in songs.s) follows the same rules, some frames later. For SONG_HOUSE, which the original
; does not have, song_now is 8 and song_old has SONG_OWN: a saved game knows nothing of it, and here it is another song than 8.
; fsound_music: another song. In: A = its number, 0 = silence. Changes A, X, song_now, song_old, snd_queue
fsound_music:
	and #$00FF
	pha
	lda song_old
	and #SONG_OWN
	beq :+
	lda #SONG_HOUSE ^ SONG_FIRST_CAVE
:	eor song_now			; the song that plays, by the driver's number (8 with SONG_OWN is 43)
	cmp 1,s
	bne :+
	cmp #0
	bne @asked_already			; it plays already: the song before stays the song before
:
	sta song_old
	lda 1,s
	jsr song_is
@asked_already:
	pla
	ora #MUSIC_PLAY
	jmp push
; fsound_music_back: the song before goes on where it stopped. Changes A, X, song_now, song_old, snd_queue
fsound_music_back:
	lda song_old			; and it stays the song before
	and #.loword(~(SONG_FADED | SONG_OWN))
	sta song_old
	jsr song_is
	lda #MUSIC_BACK
	bra push
; fsound_music_fade: the music gets softer. Changes A, X, song_old, snd_queue
fsound_music_fade:
	lda #SONG_FADED
	tsb song_old
	lda #MUSIC_FADE
	bra push
; fsound_set: the soundtrack. In: A = its number + SOUND_INTROS, SOUND_HOUSE_OLD. Changes A, X, snd_queue
fsound_set:
	and #$00FF
	ora #MUSIC_SET
	bra push

sound_there:	.word SOUND_THERE		; the converter found them
sound_reprises:	.word SOUND_REPRISES

; fsound_effects_stop: every effect stops. Changes A, X, snd_queue
fsound_effects_stop:
	lda #MUSIC_STOP_ALL
	bra push
; fsound_room: a room is about to be loaded: the sounds of its effects can come meanwhile. In: A = its number, the original's. Changes A, X,
; snd_queue
fsound_room:				; Only the last room counts
	and #$007F
	ora #MUSIC_ROOM
	pha
	ldx #6
@look:	lda snd_queue,x
	and #$FF00
	cmp #MUSIC_ROOM
	beq @again
	dex
	dex
	bpl @look
	pla
	bra push
@again:	pla
	sta snd_queue,x
	rtl
; fsound_weapon: he gets a weapon. In: A = its number, the original's. Changes A, X, snd_queue
fsound_weapon:				; All weapons of a frame go in one request, a bit for each
	and #$000F
	tax
	lda #1
	bra @bit
@shift:	asl a
@bit:	dex
	bpl @shift
	ora #MUSIC_GUNS
	pha
	ldx #6
@look:	lda snd_queue,x
	bmi @join
	dex
	dex
	bpl @look
	pla
	bra push
@join:	ora 1,s
	sta snd_queue,x
	pla
	rtl
; fsound_stop: one effect stops. In: A = the original's number of its sound. Changes A, X, snd_queue
fsound_stop:
	and #$007F
	tax
	lda f:SFX_OF,x
	eor #$00FF
	and #$00FF
	ora #MUSIC_STOP
; push: a request goes to the end of snd_queue; the rules are at the beginning of this part. In: A = MUSIC_xxx + number. It returns to the game,
; with rtl. Changes A, X, snd_queue
push:
	ldx snd_queue
	bne :+
	sta snd_queue
	rtl
:	ldx snd_queue + 2
	bne :+
	sta snd_queue + 2
	rtl
:	ldx snd_queue + 4
	bne :+
	sta snd_queue + 4
	rtl
:	ldx snd_queue + 6
	bne :+
	sta snd_queue + 6
	rtl
:	pha				; Four wait. Who gives way?
	.assert MUSIC_FADE < MUSIC_STOP && MUSIC_SET < MUSIC_STOP && MUSIC_STOP_ALL > MUSIC_STOP && MUSIC_ROOM > MUSIC_STOP_ALL && MUSIC_GUNS > MUSIC_ROOM, error, "push: the order of the requests"
	ldx #6
@pieces:
	lda snd_queue,x
	cmp #MUSIC_ROOM
	bcs @out
	dex
	dex
	bpl @pieces
	ldx #6
@stops:	lda snd_queue,x
	cmp #MUSIC_STOP
	bcs @out
	dex
	dex
	bpl @stops
	pla
	cmp #MUSIC_STOP
	bcs :+				; (four changes of the music, and this is none)
	sta snd_queue + 6
:	rtl
@next:	lda snd_queue + 2,x
	sta snd_queue,x
	inx
	inx
@out:	cpx #6				; X = the one that goes; those behind it move up
	bcc @next
	pla
	sta snd_queue + 6
	rtl

; song_is: In: A = the number for the driver of the song that plays from now on; song_old is ready. Out: song_now, SONG_OWN in song_old. Changes A.
; Keeps X, Y
song_is:
	cmp #SONG_HOUSE
	bne :+
	lda #SONG_OWN
	tsb song_old
	lda #SONG_FIRST_CAVE
:	sta song_now
	rts

; fsound_loop: the endless sound from now on. In: A = LOOP_xxx. Keeps A, X, Y
fsound_loop:
	sep #$20
	sta snd_state
	rep #$20
	rtl

; fsound_pause: In: A = 1: music and endless sound wait; A = 0: they go on. Changes A, snd_state. Keeps X, Y
fsound_pause:
	cmp #0
	beq :+
	lda #SND_PAUSED
	tsb snd_state
	rtl
:	lda #SND_PAUSED
	trb snd_state
	rtl

; sound_packet: writes the requests of this frame into the packet: effects and the state, and one of the requests that wait. Called by packet_end.
; In:      A16, X16, D = $3000, data bank 0.
; Changes: A, X, snd_fx, snd_state, snd_queue.
; Keeps:   Y.
; Cost:    48 cycles if nothing is asked for.
sound_packet:
	ldx <pkt_base
	lda snd_state
	sta f:BWRAM + PKT_SOUND + 4,x
	lda snd_fx
	beq @write
	lda snd_state
	and #.loword(~SND_THIRD)
	sta snd_state
	lda snd_fx + 2
	xba
	ora snd_fx
	stz snd_fx
	stz snd_fx + 2
@write:
	sta f:BWRAM + PKT_SOUND,x
	lda snd_queue
	sta f:BWRAM + PKT_SOUND + 2,x
	bne packet_music
	rts
; The queue moves up
packet_music:
	lda snd_queue + 2
	sta snd_queue
	lda snd_queue + 4
	sta snd_queue + 2
	lda snd_queue + 6
	sta snd_queue + 4
	stz snd_queue + 6
	rts
