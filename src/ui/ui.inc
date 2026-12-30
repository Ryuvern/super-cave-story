; Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
;
; Status display, text box, fade and stage name: what a game file needs, and what the files of the interface share.
;
; Order inside one frame:
;	1. the script engine, in a frame in which step50 is not 0; it calls box_..., fade_... and name_...
;	2. jsl ui_begin			moves everything one step, adds the sprites that must be in front of all others
;	3. the game: logic, camera, sprites
;	4. jsl ui_end			draws what has changed and queues it
;
; Rules for every routine of these files. A head does not repeat them, it says what differs:
;	SA-1, A and X/Y 16 bits wide, D = $3000, DB = 0. A, X and Y are lost.
;	The calls under "for the game" below end in RTL, but for the four that begin with credits_, and so do all routines that are declared
;	": far". The others end in RTS and are for the files of the interface only; where one does not, a remark says so.
;	u_ptr and u_a to u_k are scratch: nothing in them survives a call, unless the head of what is called names what it changes.
;	"Queues" means: asks for an upload in this frame's packet (upload, src/platform/upload.s). That writes up_src, up_bank, up_dest and
;	up_size and takes from up_left. A packet without room refuses it, and then what has not gone waits for the next frame.
;	"Changes" in a head names what is lost beyond that, with what the called routines change.
;	A "step" is one of the original's 50 in a second: step50 is not 0 in the frames that do one.
.ifndef UI_INC
UI_INC = 1
.include "platform.inc"
.include "ui_gen.inc"
.include "../platform/buttons.inc"	; BUTTON_*

; ---------------------------------------------------------------- BW-RAM, offsets in bank $40
UI_BASE		= UI_MEMORY & $FFFF	; everything from here to UI_MEMORY_END
UI_TEXT		= UI_BASE		; bitmaps of the text line that is written and of the one before it
UI_LINE_BYTES	= TEXT_COLS * 32	; a line: columns of 8x16 pixels, 32 bytes each, which are two tiles
UI_NAME		= UI_TEXT + 2 * UI_LINE_BYTES	; bitmap of the stage name, laid out in the same way
UI_NAME_BYTES	= NAME_COLS * 32
UI_NAME_OUT	= UI_NAME + UI_NAME_BYTES	; the stage name with the fade behind it
UI_NAME_FREE	= UI_NAME_OUT + UI_NAME_BYTES	; where the fade may show in it: bits of both planes set
UI_MAP		= UI_NAME_FREE + UI_NAME_BYTES	; copy of layer 3's map, UI_MAP_ROWS rows of 32 words
UI_MAP_ROW	= 64
UI_HEALTH	= UI_MAP + UI_MAP_ROWS * UI_MAP_ROW	; tiles of the health bar, experience bar, boss bar
UI_XP		= UI_HEALTH + $50
UI_BOSS		= UI_XP + $50
UI_BOSS_ROW	= UI_BOSS + $60		; the middle row of the boss bar's map entries, also while a fade covers them
UI_ICONS	= UI_BOSS_ROW + UI_MAP_ROW	; weapon icons, 2 rows of 10 tiles
UI_MEMORY_END	= UI_ICONS + 2 * 10 * 32
.assert UI_MEMORY_END <= SMALL_THINGS & $FFFF, error, "the interface's cartridge RAM"

; The bank of the interface's code, but for some parts that lie in CODE7 or PACKED and are called far. Small tables are in RODATA, bank 0; those
; of the menus are in menu.inc's MENU_DATA, which is CODE7
.define UI_CODE "CODE6"

; ---------------------------------------------------------------- rows of layer 3's map
PAUSE_SHOWN	= 4			; pause_state (pause.s, P_SHOWN and P_AWAY): the window stands there, 2 = it comes ...
PAUSE_AWAY	= 6			; ... and it goes. From here on the picture has none
.global words_there

ROW_SCREEN	= 0			; rows 0-27 stand where the screen's rows are: status display, fade, boss bar
ROW_BOX		= 28			; top of the frame, 8 rows of text, bottom of the frame
ROW_TEXT	= ROW_BOX + 1
ROW_BOX_END	= ROW_TEXT + 8
ROW_PROMPT	= ROW_BOX_END + 2	; item box and Yes/No, PROMPT_Y on the screen; the row above stays empty
PROMPT_ROWS	= 6
ROW_LEVEL_RIM	= ROW_PROMPT		; without them: lines of the display's bars and of the boss's that need palettes of their own (status.s)
ROW_HEALTH_RIM	= ROW_PROMPT + 1
ROW_BOSS_LINE	= ROW_PROMPT + 2
ROW_TEETH	= ROW_PROMPT		; ... or the text box's first and last lines while a fade runs (box_cuts.s)
TEETH_LINES	= 3
.global teeth_draw
.global teeth_on
UI_MAP_ROWS	= ROW_PROMPT + PROMPT_ROWS
SCREEN_MAP_ROWS	= 28
; The pause's window (pause.s, behind.s): so many rows, in the map and on the screen
PAUSE_ROWS	= 8
PAUSE_MAP_ROW	= 64 - PAUSE_ROWS
PAUSE_ROW	= 10
ROW_EMPTY	= UI_MAP_ROWS		; from here on the map in video memory is empty, but in some rooms eight rows of it have the room's picture or water
ROW_FREE	= ROW_EMPTY + 8		; ... and from here to the pause's window it is, but for the rooms with the Core's water, which has all of it

ROW_CLOCK	= 1
ROW_AMMO	= 2
ROW_LEVEL	= 4
ROW_HEALTH	= 5
ROW_AIR		= 12

NOTHING		= FRONT			; map entry of an empty cell

; ---------------------------------------------------------------- sprites: cells and palettes
.define CELL_TILE(c) (((c) >> 3) * 32 + ((c) & 7) * 2)
CELL_ICONS	= CELL_TILE 19		; five weapon icons
CELL_FACE	= CELL_TILE 16		; eight parts of a face; they lie over the icons
CELL_FACE_LAST	= CELL_TILE 15		; ... and the ninth
CELL_PICTURE	= CELL_TILE 12		; two cells for the item box. They belong to the shots, and nobody shoots then
CELL_FILL	= CELL_TILE 14		; a cell in the colour of the box, behind it
PAL_ICONS	= 7			; weapon icons, or the face
PAL_FACE	= 7
PAL_BESIDE	= 6			; the item in its box while a face has 7. The room's, but nothing with its colours is on the screen at the
					; nine moments with both; the three pictures for Momo leave the colours of her rocket alone
FACE_ATTR	= PAL_FACE << 9 | 3 << 12
; Values of picture_on: the palette of the item box, as sprites want it. Alone it has the one of icons and face: 60 rooms use 6 for their own
PICTURE_ALONE	= PAL_ICONS << 9 | 3 << 12
PICTURE_BESIDE	= PAL_BESIDE << 9 | 3 << 12
.assert (CELL_FACE & $F) = 0 && (CELL_PICTURE & $F) <= 10, error, "these must be side by side in video memory"

; A text: letters, and these codes. The box stops at every code but CR and leaves box_text on it
CR		= 1			; new line
CODES		= 5			; all below are codes

; ---------------------------------------------------------------- the interface's variables
.global u_ptr, u_a, u_b, u_c, u_d, u_e, u_f, u_g, u_h, u_i, u_j, u_k	; scratch
.global ui_pressed, ui_sound				; ui.s
.global menu_on, menu_next		; menu.s: the open screen, 0 = none; the one that opens in the next frame
.global regions_end, region, region_screen, region_y, status_regions, bars_show
; What of the room is on our layer (water_here, ui.s): the Core's water, or the room's picture behind a boss who has layer 2
HERE_WATER	= 1
HERE_BEHIND	= 2
; Its record at behind_colours (src/bosses/behind.py): $FFFF, or 0 when the gradient hangs on the screen and not on the picture; then
BEHIND_TABLES	= 2			; for each mode (behind.s) address and bank of the tables of its colours, with a gradient and without: in work RAM for the first mode, in ROM for the others;
BEHIND_MAP	= 34			; and for each mode 8 x 8 entries of its map
.global map_dirty, map_touch, map_touch_screen, map_send, copy_rom

QUESTION_COLOURS = 1			; in palettes_lost (status.s)
FRAME_COLOURS	= 2
AIR_COLOURS	= 4
AIR_LENT	= 8			; ... and while the options stand over the pause the mark goes without them
.global palettes_lost, air_gives
.global frame_map, frame_colours, sides_map, box_on, box_high, box_border, box_edge, words_edge, words_differ, words_again, box_scroll, box_ring, box_face	; box.s
.global prompt_on, prompt_rise, picture_on, picture_load
; lend.s: cells and palette of the shots, while a box or a screen uses them
LENT_PICTURE	= 1			; cells 12 to 14 and palette 6: item box, list of items. Palette 6 is the room's
LENT_FACE	= 2			; cells 15 to 18: a face
LENT_ICONS	= 4			; only with LENT_PICTURE: the weapon icons are there, but the item box has their palette
LENT_WORD	= 8			; cells 8 to 23: SUPER on the options' page over a room (super.s, which saves them itself)
.global cells_lent : far		; not 0: whoever sends the shots' pictures waits, else the old ones come back over his
.global cells_forget			; (ends in RTL) call it when all of these cells got new pictures, as with a saved game: nothing comes back
.global lend, cells_back
.global text_step, text_begin, text_draw, text_send, text_waits, letter_put, letter_table, letter_base

.global map_first, map_last					; ui.s
.global put_off, late_frames : far
; IN_TIME: what has waited comes now. Changes A.
.macro IN_TIME
	lda #0
	sta f:late_frames
.endmacro
.global fade_state, fade_count, fade_in_out, fade_redraw, fade_drawn		; fade.s
.global fade_step, fade_draw, fade_covers, fade_row, fade_shape, fade_columns, name_step, name_draw, name_left, box_cuts
.global water_tiles, water_cells, water_light_back, water_dark_again	; fade_water.s (water_light_back is far)
.global name_from : far

.global status_slide, status_shown			; status.s
ICON_Y		= STATUS_Y + 1		; first line of the weapon icons
.global status_step, status_begin, icons_early, status_draw, status_forget, icons_ready, icons_built, icons_colours, icons_look
.global number_places

; Fade states
FADE_NONE	= 0
FADE_MOVING	= 1
FADE_DONE	= 2			; faded out: nothing but the interface is visible
FADE_STEPS	= 37			; from the script's command to the end, out and in

; Sounds the interface asks for: bits of ui_sound, complete after ui_begin, cleared by ui_end
SOUND_LETTER	= 1
SOUND_PROMPT	= 2
SOUND_MOVE	= 4
SOUND_SELECT	= 8
SOUND_CURSOR	= $10			; the original's sound 1: the next item, the title
SOUND_WEAPON	= $20			; 4: the next weapon in the list
SOUND_START	= $40			; 18: the title's choice is made

; ---------------------------------------------------------------- for the game
.global ui_init, ui_begin, ui_end
; The screens around the game
.global menu_frame : far		; the first thing in each frame while menu_on or menu_next is not 0. Carry set = an open screen has had the whole frame
.global menu_items_open : far		; the menu button

.global menu_title_open : far		; the title screen. The screen must be dark, or show nothing of a room
.global menu_load_open : far		; the saved games: load one
.global menu_save_open : far		; ... or save
.global menu_options_open : far
.global menu_map_open : far
.global menu_warp_open : far
.global menu_credits_open : far		; the credits run behind the game, so the frame stays the game's. A = 1 when flag 2000 is set
.global menu_credits_picture : far	; A = big picture that slides in, 0 = it slides out
.global menu_credits_again : far	; after a room was loaded
.global menu_opening_open : far		; at power-on: the opening film, then the title
.global menu_island_open : far		; <XX1: A = its number. host_answer when the film is over
SCREEN_ITEMS	= 2			; in menu_on
SCREEN_CREDITS	= 14			; in menu_on
.global menu_counter_save : far	; <STC: the counter's time becomes the record when it is shorter
.global menu_load_used : far		; <LDP: load and enter the game that was used last, without a screen. Carry clear = there is none
.global menu_load_seen : far		; the same, right after fsave_look has found it (main's game_load)
.global credits_step, credits_climbed, credits_sprites, credits_draw
; The settings. settings_load comes once after power-on, before the first song; the options screen saves by itself
.global settings_load : far
.global settings_save : far		; after a change from outside, for example of set_best_time
.global set_last_slot : far		; the slot that was used last, 0-2
.global set_soundtrack : far		; what the player chose: 0 Original, 1 Retro, 2 Modern
.global set_water : far			; 1 = the tint of water. All three 0 = the original's picture
.global set_gradients : far		; 1 = the shading of backgrounds and skies
.global set_glow : far			; 1 = the light of fires and screens, the dark Graveyard, the moon's glow
.global set_title_plain : far		; 1 = the title on the original's flat grey, 0 = in front of the moonlit sky
.global set_super : far			; the word SUPER over the name on the title: SUPER_..., and three boxes, 1 = ticked
.global set_super_gradient : far, set_super_shadow : far, set_super_outline : far
SUPER_WHITE	= 0			; the default
SUPER_RED	= 1
SUPER_OFF	= 2
.global set_language : far	; always 0: one language. The main program gives it to the scripts
.global set_layout : far, set_jobs : far	; which button does what: controls.s. Everybody else asks for BUTTON_...
.global set_best_time : far		; two words: steps of the counter's record, 0 = none
.global set_soft_flashes : far		; 1 = one brightening instead of the original's flicker. The default
.global set_text_speed : far		; 0 = the original's, 1 = twice as fast, 2 = whole lines
.global set_numbers_off : far		; 1 = no damage numbers
.global set_jars : far			; 1 = several jars of Jellyfish Juice at a time (src/script/items.s)
.global set_edge_off : far		; 1 = no dark edge around words without a box: the talk of <MS2 and the credits
.global set_narrow : far		; 1 = the narrow letters, where the original has its own: its texts, the rooms' names, the credits
.global set_credits_song : far		; the second song of the credits: 0 = the reprise, in a soundtrack that has one, 1 = the original's

; Text box. A text is a string in ROM that ends with 0; CR starts a new line. A script does its commands in turns: a letter, a
; whole line, or everything up to the next command that stops it. box_turn is the clock for that.
.global box_turn		; once per step while the script runs: carry set = go on with the next command
.global box_open		; A = BOX_... flags. Opens the box, or empties it when it is open
.global box_close		; hides the box with everything in it
.global box_reset		; start and end of a script: closed, no face, letter by letter
.global box_jump		; <EVE and every other jump: no text, and the next turn comes at once
.global box_clear		; removes the text
.global box_text		; where the text stands, long pointer
.global box_say			; X = address, A = bank of the text. Carry set = go on with the next command in this turn
.global box_number		; <NUM: writes the number A; go on with the next command
.global box_set_face		; A = face number, 0 = none
.global box_whole		; from now on: whole lines, until the next box_open
.global box_ask			; opens Yes/No
.global box_asked		; once per step after that: A = $FFFF not answered yet, 0 No, 1 Yes
.global box_picture		; A = item picture as <GIT gives it: below 1000 a weapon, above an item, 0 = none
.global box_cursor		; A = 1 while the script waits for a button, 0 when it goes on
.global box_next_whole : far	; not 0: later boxes start with whole lines (<SAT, <CAT)
.global turn_clock		; steps since the last turn. A <WAI counts it up to its number, then the script runs on
TURN_STEPS	= 4		; from one turn of a script to the next. A turn is a letter, a whole line, or commands. For box.s and the scripts' files
.global cursor_time		; ... and sets this to 0, as a fade does when it ends
BOX_LOW		= 0
BOX_HIGH	= 1
BOX_BARE	= 2			; without the frame

.global fade_out, fade_in	; A = direction as in the scripts: 0 left, 1 up, 2 right, 3 down, 4 centre
.global fade_busy		; not 0: the script has to wait
.global name_show		; X = address, A = bank of the stage name

; Status display: the game has these four ...
.global p_hp, p_hp_most		; health
.global p_air, p_air_shown	; air left (1200 = full), frames it is still shown: both count 60 times a second
; ... and keeps those up to date
.global hud_hurt		; not 0 in the frames in which the player is drawn blank after a hit
.global hud_locked		; not 0 while a script holds the controls: hides the display, and buttons make the text faster
.global hud_weapons		; how many
.global hud_icon, hud_level, hud_ammo, hud_max_ammo	; a word per weapon; max_ammo 0 = needs none
.global hud_weapon		; the current one, 0 to hud_weapons - 1; change it with hud_slide
.global hud_xp, hud_max_xp	; of the current weapon
.global hud_xp_flash		; steps the bar still flashes
.global hud_boss, hud_boss_max	; 0 = no boss bar
.global boss_life : far		; the bosses': writes hud_boss, the life that the bar shows now
.global hud_clock_on		; not 0: the player has the Nikumaru counter
.global hud_minutes, hud_seconds, hud_tenths, hud_clock_part	; its time; a part is a step, five of them are a tenth
.global hud_slide		; X = new weapon, A = 0 next or 1 previous
.global hud_icons_changed	; call it when a weapon was added, removed or replaced, and only then: the icons are away for a frame. Keeps A, X, Y
HUD_WEAPONS_MAX	= 5

.endif
