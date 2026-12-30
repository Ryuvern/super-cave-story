; Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
;
; The main program: its modes, and the numbers of other parts that it uses.
; The rule for all routines of src/main is the general one at the head of src/names.inc: SA-1, A and X 16
; bits, DB = 0, and A, X, Y are lost unless a line says otherwise.
; "Changes" at a routine therefore names variables only. What the parts that it calls change in their own variables stands at their names.
; Of other parts it includes only the table of the buttons and the names of sounds and songs (things.inc).
.ifndef MAIN_INC
MAIN_INC = 1
.p816
.smart -
.include "names.inc"
.include "clock.inc"
.include "../platform/buttons.inc"
.include "../engine/things.inc"

; ---------------------------------------------------------------- modes: what has the frame
MODE_PLAY	= 0		; the game: step, picture. Also with a script, a text box, a fade, death, credits
MODE_FILM	= 2		; the same in the opening: room 72 without Quote, until the interface says that it is over
MODE_OPENS	= 4		; the credits are asked for: one call of menu_frame opens their list, then the game goes on, and the list climbs meanwhile
MODE_STOPS	= 6		; from here on the game stands still
MODE_SCREEN	= 6		; a screen of src/ui
MODE_ROOM	= 8		; a room is loaded
MODE_RESTART	= 10		; power-on, or <ESC: everything from the beginning
MODE_SECOND	= 12		; the second step of a game: its script begins
MODE_WAITS	= 14		; a room is there, but its sprites are not yet: dark frames without a step
MODE_PAUSE	= 16		; START: nothing takes a step, the picture stands behind the pause (src/ui/pause.s)
MODE_SAVES	= 18		; the game is written into its own place: the same picture for some frames, no step
MODE_ENDS	= 20		; the credits stand at their very end: the game goes on, and a button leads to the opening
.global main_mode
.global other_mode, play, stands, shown_again, shown_paused, pause_asked, clock_noted
.global main_after : far, main_waits : far, main_first : far, main_loaded : far, main_page : far, main_begun : far, main_covers : far
.global enter_room : far, first_event : far, left_room : far, put_back : far, answered : far, where_is_quote : far, open_items : far, open_map : far
.global near_start : far, near_stars : far, song_in_room : far
.global play_time, main_front

; main_waits: who has to be told when the open screen goes
WAITS_NOBODY	= 0
WAITS_SCRIPT	= 1		; a script goes on
WAITS_JUMP	= 2		; ... with the event that was chosen, 0 too (<SLP)
WAITS_SAVED	= 3		; ... or ends, when nothing was saved

; ---------------------------------------------------------------- the original's numbers
FILM_ROOM	= 72		; 0x40F730
FILM_EVENT	= 100
FILM_COLUMN	= 3
FILM_ROW	= 3
NEW_ROOM	= 13		; 0x41D550
NEW_EVENT	= 200
NEW_COLUMN	= 10
NEW_ROW		= 8
CAMERA_USUAL	= 16
HOUSE_ROOM	= 22		; Cthulhu's Abode, the house in the Egg Corridor
ENDING_FLAG	= 2000		; for the credits

; ---------------------------------------------------------------- numbers of others
IRAM		= $3000
sh_pad		= $3104		; the controller as the main CPU has read it, whatever the player has made of its buttons
DRAW_D		= $3600		; the sprites' page (src/sprites/draw.inc)
DARK		= $80		; fscreen_set
BRIGHT		= $0F
SLOW		= $C0		; ... with a brightness: the picture before stays until the packet is through
LOOK_FIRST	= $20
FADE_NONE	= 0
FADE_DONE	= 2
SHOTS_BLOCK	= 15
SHOTS_FAR	= $400000 + SHOTS_BLOCK * $2000 - $6000	; + a name of the weapons that lies in the window (p_stars): its place whatever the window shows (FAR_OF in src/weapons/shot.inc)
REST_NONE	= 0
REST_FADE	= 1
REST_MENU	= 2
REST_ROOM	= 4
SONG_FADES	= $FFFF
SOUND_INTROS	= $0080		; fsound_set: has no effect (src/sound/own/sound.inc)
SOUND_HOUSE_OLD	= $0040		; ... Cthulhu's Abode has "Gestation", as in the original
SONG_OWN	= $4000		; in song_old: SONG_HOUSE plays, and song_now is 8
LOOP_NONE	= 0
GAME_FOUND	= $4C44		; script_dirparam: <LDP is between the look for the saved game and the loading
PAUSE_OVER	= 1		; menu_pause_step: the game goes on. More = to the title
SMALL_MOST	= 96			; small things on the screen: smoke, drops, sparks, trails and effects
SMALL_LEAST	= 28			; ... so many however full the frames are
POOL_LEAVES	= 8			; ... of them for trails and effects, as in src/pools/pool.inc
FRAME_AIM	= 138000 / 16		; a frame that ends here leaves the number as it is. Chance adds up to 30,000 (many deaths, another weapon, the pool's bursts), and 175,622 is the end
GREAT_AIM	= 150000 / 16		; ... while a boss's great burst comes (smoke_first), as in src/pools/pool.inc
SMOKE_KEEPS	= 40			; entries that the objects leave for the smoke of a boss's great burst: the same number as in src/pools/pool.inc
SMALL_COSTS	= 5			; 2 ^ 5 times 16 cycles for one more. It takes about 300: drawing, step, the line manager
BITMAP_FORMAT	= $223F
EVENTS		= $40E800
EVENT_SIZE	= 16
EVENT_TILE	= 9
EVENT_QUAKE	= 10
EVENT_SHAKEN	= 11
PAGE_ROOM	= 0		; host_page
PAGE_ITEMS	= 1
PAGE_PLACES	= 2
PAGE_SCRIPTS_ITEMS = 96		; ... in the directory of the scripts
PAGE_SCRIPTS_PLACES = 97
STAGES_BANK	= $C80000
STAGE_CAPTION	= 22
SAVE_IMAGE	= $40F000
SAVE_STAGE	= $00A
SAVE_SONG	= $00C
SAVE_X		= $00E
SAVE_Y		= $012
SAVE_DIRECTION	= $016		; the original's: 0 left, 2 right
SAVE_MAX_HEALTH	= $018
SAVE_WHIMSTARS	= $01A
SAVE_HEALTH	= $01C
SAVE_WEAPON	= $01E
SAVE_EQUIPMENT	= $020
SAVE_TIME	= $022		; in steps of 50
SAVE_ITEM	= $026
SAVE_JARS_MORE	= $027
SAVE_MOVEMENT	= $028
SAVE_WEAPON_TYPE = $02A
SAVE_WEAPON_LEVEL = $03A
SAVE_WEAPON_XP	= $04A
SAVE_WEAPON_MAX_AMMO = $05A
SAVE_WEAPON_AMMO = $06A
SAVE_INVENTORY	= $07A
SAVE_TELEPORTER	= $0BA
SAVE_SEEN_MAPS	= $0DA
SAVE_FLAGS	= $0EA
JARS_MOST	= 4		; jars of Jellyfish Juice that he may have (src/script/script.inc)

; ---------------------------------------------------------------- shares of the sprite table
DRAW_LATER	= 40		; entries that the objects leave for what is drawn in front of them: shots, Quote, stars, small things
QUOTE_KEPT	= 4		; ... and those that the shots leave for Quote and his gun, as in src/sprites/draw.inc

; D of the parts: NEAR wants 0, FAR wants $3000. TO_*: 5 cycles, changes A; D_*: 10 cycles, changes nothing
.macro TO_NEAR
	lda #0
	tcd
.endmacro
.macro TO_FAR
	lda #IRAM
	tcd
.endmacro
.macro TO_DRAWING
	lda #DRAW_D
	tcd
.endmacro
.macro D_NEAR
	pea 0
	pld
.endmacro
.macro D_FAR
	pea IRAM
	pld
.endmacro
.endif
