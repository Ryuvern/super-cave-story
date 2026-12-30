; Cave Story for the SNES, by Ryuvern, 2027. Licence: GPLv3, see LICENCES.md
;
; The game's side of our own sound driver: what logic.s offers, and what main.s and logic.s share.
.ifndef SOUND_INC
SOUND_INC = 1

; ---------------------------------------------------------------- for the game's logic, called with jsl
; A, X, Y 16 bits, data bank 0, any direct page. All change A and X, nothing else.
.global song_now		; the number of the song that plays: a saved game gets it. Near on-chip RAM
.global song_old		; ... and of the one before it, + $8000 when song_now has been told to fade, + SONG_OWN when it is SONG_HOUSE. Near
				; on-chip RAM
.global snd_state		; its low byte is the endless sound, LOOP_xxx: the game's pause gives it back. Near on-chip RAM
.global fsound_effect		; A = the original's number of a sound (SOU)
.global fsound_step_events	; plays the sounds among the engine's events; X = bytes in the list. Also changes Y
.global fsound_music		; A = song number, 0 = silence (CMU)
.global fsound_music_back	; the song before goes on where it stopped (RMU)
.global fsound_music_fade	; the music gets softer and stays soft until the next song (FMU)
.global fsound_set		; A = soundtrack, 0 = Original. Another soundtrack starts the song again. (+ SOUND_INTROS, SOUND_HOUSE_OLD: see below)
.global fsound_loop		; A = LOOP_xxx: this endless sound from now on (SSS, SPS), LOOP_NONE = none (CSS, CPS)
.global fsound_stop		; A = the original's number: this effect stops (its PlaySoundObject with mode 0)
.global fsound_effects_stop	; every effect stops. The original has nothing like it: a change of rooms stops no sound
.global fsound_pause		; A = 1: music and endless sound wait, effects can still be heard; A = 0: they go on
.global sound_there		; ROM, a word: the soundtracks that are in this ROM, bit 0 = Original. The menu offers these
.global sound_reprises		; ROM, a word: those of them in which song 42 is a song of its own, and not song 1 again
; The game may leave these two out: then a sound of this room or weapon comes some pictures late when it is first asked for
.global fsound_room		; A = the original's number of the room whose loading begins
.global fsound_weapon		; A = the original's number of a weapon that he gets; after loading a game once for each weapon that he has

LOOP_NONE	= 0
LOOP_RIVER	= 1			; SSS with 0400
LOOP_CORE	= 2			; SSS with another number
LOOP_PROPELLER	= 3			; SPS

SOUND_INTROS	= $0080			; has no effect: whether a song has an intro is settled when the songs are built
SOUND_HOUSE_OLD	= $0040			; SONG_HOUSE is "Gestation" in every soundtrack

; Songs that the engine itself asks for
SONG_FIRST_CAVE	= 8			; "Gestation"
SONG_REPRISE	= 42			; not the original's: the reprise of Mischievous Robot, in the soundtracks of sound_reprises
; Another number that the original does not have, for its room 22, Cthulhu's Abode, alone: the soundtrack's reprise of Mischievous Robot, and
; "Gestation", as in the original, where a soundtrack has none.
; Who asks for it: room_song in src/main/host.s. The table: HOUSE in sound/own/convert/kit.py
SONG_HOUSE	= 43
SONG_OWN	= $4000			; in song_old

.global fsound_ranked			; logic.s

; What fsound_step_events reads: EVENTS in src/engine/engine.inc
STEP_EVENT_SIZE	= 16
STEP_EVENT_SOUND = 1			; the first word; the second one is the number
.ifdef EVENTS
STEP_EVENTS	= EVENTS
.else
STEP_EVENTS	= $40E800
.endif

; ---------------------------------------------------------------- the packet, three words: written by sound_packet, read by sound_take and packet
; PKT_SOUND: two effects, SFX_n ^ $FF, 0 = none, the more important one in the low byte
; + 2: a request that needs its order, number + 256 * MUSIC_xxx, 0 = none
; + 4: bits 0 to 3 LOOP_xxx; bits 8 to 14 a third effect, SFX_n ^ $7F, 0 = none; bit 15 SND_PAUSED
MUSIC_PLAY	= $0100
MUSIC_BACK	= $0200
MUSIC_FADE	= $0300
MUSIC_SET	= $0400
MUSIC_STOP	= $0500			; an effect
MUSIC_STOP_ALL	= $0600
MUSIC_ROOM	= $0700
MUSIC_GUNS	= $8000			; and a bit for each weapon that he gets, bit n = the original's number n
SND_PAUSED	= $8000			; as long as the game pauses
SND_THIRD	= $7F00

; The sound never changes a window of the ROM: all that it reads lies where it can be seen at any time (rom_seen in src/platform/boot.s):
; $E0-$EF show megabyte 5.

; ---------------------------------------------------------------- between vblank.s, sa1.s and this folder
.global sound_clear, sound_boot, sound_take, sound_main	; main.s, main CPU
.global sound_packet				; logic.s, the processor that runs the game
.endif
