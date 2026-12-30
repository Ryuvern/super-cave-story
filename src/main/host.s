; Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
;
; What the interface asks from the game. src/ui/host.inc has the list of the names and says when each one is called.
; All: far, A16, X16, D = $3000, DB = 0; A, X, Y are lost unless a line says otherwise.
.include "main.inc"
.export host_event : far, host_event_stop : far, host_page : far, host_stage_name : far, host_sounds : far, host_song : far, host_sets : far
.export host_soundtrack : far, host_answer : far, host_settings : far, host_saved : far, host_room : far
.export host_quote_x : far, host_quote_y : far
; For the sound test: calls of the sound driver, under the interface's names
.export host_effect : far := fsound_effect
.export host_reprises : far := sound_reprises
.export host_loop : far := fsound_loop
.export host_song_back : far := fsound_music_back
.export host_song_waits : far := fsound_pause
.export host_song_state : far, host_loop_state : far, host_song_set : far, room_song : far
; The scripts and the rooms have these already, in the same form
.export host_inventory : far := inventory
.export host_places : far := teleporter
.export host_jars : far := jars_more
.export host_stage : far := room_number

.segment "BWREST" : far
host_page:	.res 2
host_quote_x:	.res 2
host_quote_y:	.res 2
host_sets:	.res 2
main_page:	.res 2			; the room's place in the directory of the scripts, while a screen uses scripts of its own. 0 = none kept
main_sound:	.res 2			; what fsound_set got last: soundtrack, SOUND_INTROS and SOUND_HOUSE_OLD

.segment "GAMEDP"
main_ptr:	.res 4

.segment "GAMECODE"
.a16
.i16

; ---------------------------------------------------------------- scripts of the screens
; host_event: script A of the page in host_page. The items and the places have a page of their own.
; In: A = event. Its first turn comes with the next script_step. Changes script_page, main_page, and what script_start_event changes
host_event:
	pha
	lda host_page
	beq @begin
	lda main_page
	bne :+
	lda script_page
	ora #1				; bit 0 is not used: so page 0 is kept, too
	sta main_page
:
	lda host_page
	dec
	asl
	adc #PAGE_SCRIPTS_ITEMS * 2	; carry is clear
	sta script_page
@begin:
	pla
	jml script_start_event
.assert PAGE_SCRIPTS_PLACES = PAGE_SCRIPTS_ITEMS + 1, error

; host_event_stop: that script is over, and the room's own page of scripts counts again. Changes script_page, main_page, and what script_over does
host_event_stop:
	jsl script_over
	lda main_page
	beq :+
	and #$FFFE
	sta script_page
	lda #0
	sta main_page
:
	rtl

; host_answer: map or teleporter is closed. In: A = event of the chosen place, 0 = none. Whoever waits (main_waits) goes on; when nobody does, nothing happens.
; Changes main_waits; for a <SLP game_flags and hud_locked too
host_answer:
answered:	; ... or no screen has opened (`nobody` in modes.s), A = 0
	pha
	lda main_waits
	tax
	lda #WAITS_NOBODY
	sta main_waits
	pla
	cpx #WAITS_SCRIPT
	beq @script
	cpx #WAITS_JUMP
	beq @jumps
	cpx #WAITS_SAVED
	beq host_saved
	rtl
@script:
	tax
	beq @on
	jml script_answer
; 0x424505: the event of the place runs with the world frozen and without the controls, whatever stood before. A screen with scripts of its own has
; ended them with script_over, which gives all that back: here it is taken again, or the player could walk off or open the list during the jump.
@jumps:
	pha
	lda game_flags
	and #.loword(~(GAME_MOVES | GAME_CONTROL))
	ora #GAME_SCRIPT
	sta game_flags
	lda #1
	sta hud_locked
	pla
	jml script_answer
@on:
	jml script_go_on

; host_saved: the saving screen is closed. In: A = 1 saved, 0 not. Changes main_waits. If not, the script ends: its next words are "Game saved."
host_saved:
	tax
	lda #WAITS_NOBODY
	sta main_waits
	txa
	bne :+
	jml script_over
:
	jml script_go_on

; ---------------------------------------------------------------- the room behind a screen
; host_room: a frame of an open screen: what keeps the room's picture as it was behind it: the sky's rows, the colours without a flash, a boss's body
; on layer 2. Changes nothing of the game: colour_rest is 0 again
host_room:
	jsl back_frame			; a sky's parts have a place each, in the packet
	lda #REST_ROOM
	sta colour_rest
	jsl colour_frame
	stz colour_rest
	jml boss_waits			; the room's packet as it was, with a boss's body on layer 2

; where_is_quote: for the map: the block in which his middle is, half a block added.
.macro BLOCK_OF from, to
	lda from + 1			; bits 8 to 23. A block has 8,192 parts
	clc
	adc #4096 >> 8
	.repeat 13 - 8
	lsr
	.endrepeat
	sta to
.endmacro
; In: p_x, p_y. Changes host_quote_x, host_quote_y, A. Keeps X, Y
where_is_quote:
	BLOCK_OF p_x, host_quote_x
	BLOCK_OF p_y, host_quote_y
	rtl

; host_stage_name: the name of a room in the player's language. In: A = room. Out: X = address, A = bank of its name. Changes Y
host_stage_name:
	jsl stage_record
	lda f:STAGES_BANK + STAGE_CAPTION,x
	pei (<main_ptr)			; the scratch belongs to others
	pei (<(main_ptr + 2))
	tay
	lda script_strings
	sta <main_ptr
	lda script_strings + 2
	sta <(main_ptr + 2)
	lda [<main_ptr],y
	tax
	iny
	iny
	lda [<main_ptr],y
	and #$00FF
	tay
	pla
	sta <(main_ptr + 2)
	pla
	sta <main_ptr
	tya
	rtl

; ---------------------------------------------------------------- sound
; host_sounds: the effects that the interface has asked for in this frame are heard. In: A = bits of ui_sound, bit 0 = the first of `sounds`
host_sounds:
	ldx #0
@one:
	lsr
	bcc @next
	pha
	phx
	lda f:sounds,x
	jsl fsound_effect
	plx
	pla
@next:
	inx
	inx
	cmp #0
	bne @one
	rtl
sounds:	.word SOUND_TALK, SOUND_QUESTION, SOUND_MENU_MOVES, SOUND_CHOICE, SOUND_MENU_MOVES, SOUND_WEAPON_CHANGE, SOUND_CHOICE	; letter, question, choice, answer, cursor, weapon, start

; host_song: In: A = the original's number of a song, 0 = silence, SONG_FADES = the one that plays fades out
host_song:
	cmp #SONG_FADES
	beq :+
	jml fsound_music
:
	jml fsound_music_fade

; room_song: <CMU. A = the original's number. Cthulhu's Abode in the Egg Corridor (room 22) has the reprise of Mischievous Robot in place of "Gestation", in a soundtrack that has one.
; Every other room plays what the original plays there, the same house in the destroyed corridor (50) too.
; song_in_room: the same for a game that begins in a room. In: A = song, X = room.
room_song:
	pha
	lda room_number
	tax
	pla
song_in_room:
	cpx #HOUSE_ROOM
	bne :+
	cmp #SONG_FIRST_CAVE
	bne :+
	lda f:sound_reprises
	beq @original			; no soundtrack of this ROM has a reprise
	lda #SONG_HOUSE
:
	jml fsound_music
@original:
	lda #SONG_FIRST_CAVE
	jml fsound_music

; host_soundtrack: the option "Credits Song" is for Cthulhu's Abode, too: with "Original" that room has "Gestation". What the options
; say about it goes with the soundtrack, so a change is heard at once, as with another soundtrack
; In: A = 0 Original, 1 Retro, 2 Modern. Changes main_sound. When that comes out as it was, nothing happens
host_soundtrack:
	ora #SOUND_INTROS		; every song as its soundtrack has it: ours have no intros, and there is no option
	tax
	lda set_credits_song
	beq :+
	lda f:sound_reprises
	beq :+				; no soundtrack of this ROM has a reprise
	txa
	ora #SOUND_HOUSE_OLD
	tax
:
	txa
	cmp main_sound
	beq :+				; the song would begin again
	sta main_sound
	jml fsound_set
:
	rtl

; For the sound test. main_sound stays: the setting did not change.
; host_song_set: In: A = soundtrack from now on, $FFFF = the one of the setting again.
; host_loop_state: Out: A = the endless effect that sounds, LOOP_*, 0 = none. Keeps X, Y
; host_song_state: Out: A = the song that plays, X = the one before it (song_old, with its bits), Y = the number under which the sound test lists the one that
; plays: SONG_HOUSE is not in that list, so for it Y is the reprise, or "Gestation" when that is what is heard.
host_song_set:
	cmp #$FFFF
	bne :+
	lda main_sound
:
	ora #SOUND_INTROS
	jml fsound_set
host_loop_state:				; ... and which endless effect sounds, 0 = none
	lda snd_state
	and #$00FF
	rtl
host_song_state:
	ldy song_now
	ldx song_old
	lda #SONG_OWN
	bit song_old
	bne @house
	tya
	rtl
@house:	; the reprise, or "Gestation" where the option or the soundtrack has none. sound_reprises has a bit for each soundtrack: the one that plays comes into the carry
	lda main_sound
	bit #SOUND_HOUSE_OLD
	bne @listed
	and #.loword(~SOUND_INTROS)
	tax
	lda f:sound_reprises
:
	lsr
	dex
	bpl :-
	bcc @listed
	ldy #SONG_REPRISE
@listed:
	ldx song_old
	lda #SONG_HOUSE
	rtl

; ---------------------------------------------------------------- settings
; host_settings: the settings were read, or one has changed: the colours' two words are made of them, and the soundtrack is told, because "Credits Song"
; counts for Cthulhu's Abode. In: set_*. Changes colour_on (bit 0 water, 1 gradients, 2 glow), colour_soft, main_sound
host_settings:
	lda set_glow
	asl
	ora set_gradients
	asl
	ora set_water
	sta colour_on
	lda set_soft_flashes
	sta colour_soft
	lda main_sound
	and #.loword(~(SOUND_INTROS | SOUND_HOUSE_OLD))
	jmp host_soundtrack		; "Credits Song" may have changed
