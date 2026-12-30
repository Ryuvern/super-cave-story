; Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
;
; The one place that names what the interface needs from the rest of the game.
.global script_step		; src/script: once per frame, before ui_begin
.global host_event : far		; A = number: start this event of the item file (host_page = PAGE_ITEMS) or the stage select file
.global host_event_stop : far		; stop the script that runs, box closed
.global host_page : far			; word: which scripts host_event means, PAGE_...
PAGE_ROOM	= 0
PAGE_ITEMS	= 1
PAGE_PLACES	= 2

.global host_inventory : far		; 32 words, numbers of the items, 0 = the end
.global host_jars : far			; word: jars of Jellyfish Juice besides the one that the list has, 0 to 3
.global host_places : far		; 8 pairs of words: teleporter place, event; 0 = the end

.global host_room : far			; once in each frame of an open screen, before it draws: what keeps the picture of the room behind it, as the
					; colour effects. Nothing that moves. A = 0. Not called when the title
					; stands behind the screen: that picture is sky.s's

.global host_stage : far		; word: number of the stage
.global host_quote_x : far, host_quote_y : far	; words: block of the map in which the player stands, with half a block added
.global host_stage_name : far		; In: A = stage. Out: X = address, A = bank of its name; 0 ends it

.global host_answer : far		; the map or the teleporter is closed. A = event of the place that the player chose, 0 = none. A script
					; that opened it goes on, or jumps there; without a script nothing happens

.global host_sounds : far		; A = sounds that the open screen asks for in this frame: bits as in ui_sound. Not called without one. Without
					; a screen the game reads ui_sound itself
.global host_song : far			; A = number of a song, 0 = silence, SONG_FADES = the song that plays fades out
SONG_FADES	= $FFFF
; For the sound test (soundtest.s) alone
.global host_effect : far		; A = the original's number of an effect: it is heard
.global host_loop : far			; A = this endless effect is heard: 1 river, 2 Core, 3 helicopter; 0 = none
.global host_song_state : far		; Out: A = number of the song that plays, X = of the one before it, + $8000 when the one that plays has been told to fade.
					; Y = the number under which the list of the sound test has the one that plays (A may be one that only host_song knows)
.global host_loop_state : far		; Out: A = the endless effect that sounds, 0 = none
.global host_song_back : far		; as <RMU: the song before goes on
.global host_song_set : far		; A = soundtrack from now on, whatever the setting says; $FFFF = the one of the setting again
.global host_reprises : far		; word, bits as in host_sets: the soundtracks in which song 42 is a song of its own, and not Mischievous Robot again
.global host_song_waits : far		; A = 1: all music stands still, and a song that is asked for begins when it goes on; 0 = it goes on
.global host_sets : far			; word: soundtracks in the ROM, bit 0 Original, bit 1 Retro, bit 2 Modern
.global host_soundtrack : far		; A = 0 Original, 1 Retro, 2 Modern. A song that plays starts again in the new set
.global host_settings : far		; the settings were read, or one has changed: take over what set_... says

.global host_gather : far		; fill SAVE_IMAGE from SAVE_STAGE on
.global host_saved : far		; the saving screen is closed. A = 1 saved, 0 the player left without: then the script that opened it must end, because
					; its next words are "Game saved."
.global host_covers : far		; the title's choice is made: from this frame on until the room is there the screen is one dark blue
.global main_covers : far		; ... and not 0 as long as it is
.global host_ended : far		; the credits stand at their very end: from the next frame on a button leads to the opening. Called again in each step
.global host_enter : far		; take over SAVE_IMAGE and enter its stage. The screen is black, no menu is open any more. SAVE_IMAGE holds
					; the game until the next save, so it may be read in later frames too
.global host_new_game : far		; ... or start a new game. It has no saved game of its own: the first save looks for an empty place

.global host_opening : far		; the opening film: load stage 72 and start its event 100 with the player at column 3, row 3. Its figures are
					; objects like any others. The film's time counts from the next frame in which menu_frame is called
