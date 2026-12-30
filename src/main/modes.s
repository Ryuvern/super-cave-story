; Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
;
; What has the frame when the game does not: screens, loading, title, opening, and the ways from one to the other. All of it runs rarely.
; All: far unless a line says "near", A16, X16, D = $3000, DB = 0; A, X, Y are lost.
; A routine of the table `modes` has the whole frame: it draws the picture or leaves it dark, and says with main_mode who has the next one.
.include "main.inc"
.export game_init, host_opening : far
.import small_left			; frame.s
.import pause_screen : far	; src/ui/pause.s

.segment "BWREST2" : far		; what the pause gives back, all of it noted before the frame that it takes away. All but the first serve a save as well
pause_before:	.res 2			; the mode that had the frame: MODE_PLAY or MODE_SCREEN
pause_step50:	.res 2			; the clock of 50 in that frame
pause_steps:	.res 2
pause_pad:	.res 2			; buttons that were new in it
pause_fire:	.res 2			; the fire button in it: fire_new, fire_held / 2, that of pad_held / 4
pause_busy:	.res 2			; how long the frame before it took, and how many small things it had left: the next step's clouds go by it, and with them the random numbers
pause_small:	.res 2

.segment "BWREST" : far
main_after:	.res 2			; the mode behind a room that is loaded: MODE_PLAY, MODE_FILM or MODE_OPENS
main_waits:	.res 2			; WAITS_*
main_first:	.res 2			; not 0: the main program itself enters the room, and its script waits for the first step
main_loaded:	.res 2			; not 0: the room belongs to a saved game, and put_back has to follow
main_begun:	.res 2			; not 0: not the first beginning since power-on. The memory is cleared at power-on

.segment "BWREST1" : far
main_covers:	.res 2			; not 0: the screen is one dark blue, whatever the packets hold: from the title's choice, or <LDP, until all of the room is there
ends_pad:	.res 2			; MODE_ENDS: the controller in the frame before
ends_black:	.res 2			; ... and pictures until the screen is black, 0 = no button has been pressed yet

.segment "GAMECODE"
.a16
.i16

; game_init: once after power-on, while the first packet is open. The first frame does the rest.
; Called by the platform (sa1.s). Changes main_mode, which is MODE_RESTART, host_sets, and all that the parts set to their beginning
game_init:
	sep #$20
	.a8
	lda #$80			; the drawing writes bits of the sprite table through bank $60
	sta BITMAP_FORMAT
	rep #$20
	.a16
	lda #DARK
	jsl fscreen_set
	jsl near_start
	jsl colour_boot			; before the settings: they change what it sets
	jsl back_boot
	lda f:sound_there		; what the sound part has, so the menu offers no soundtrack that is missing
	sta host_sets
	jsl settings_load		; before the first song
	lda #MODE_RESTART
	sta main_mode
	rtl

; other_mode: a frame that is not the game's: the routine of main_mode has it. From game_frame, and from a step that a script has ended. In: main_mode, not 0.
; As long as main_covers is not 0 the finished packet then becomes one dark blue, whatever that routine has put in it.
other_mode:
	ldx main_mode
	phk
	pea .loword(@behind) - 1
	jmp (.loword(modes) - 2,x)
@behind:
	lda main_covers
	bne :+
	rtl
:	jml colour_cover

; host_covers: the title's choice is made. The loader then sends what it has to send behind the blue, in as many vertical blanks as that takes.
.export host_covers : far
; Changes main_covers, A. Keeps X, Y
host_covers:
	lda #1
	sta main_covers
	rtl

; From mode 2 on, in the order of the numbers: MODE_PLAY is not here
modes:	.addr film, opens, screen, room, restart, second, waits, pause, saves, ends

; ---------------------------------------------------------------- the opening
; restart: 0x40F730. A dark packet of its own: ui_init takes about 7 KB of it.
; script_init clears the skip flags, too, and the original does that at power-on only (0x40F5F0): who says No to another try goes <ESC and through
; the opening, and his boss still does not speak again.
; Behind a fade the screen stays dark blue until the opening's first picture, which is dark blue, too: black between them would be a blink.
; Out: main_mode = MODE_ROOM: the opening's room is loaded next. Changes main_covers, main_begun
restart:
	ldx #DARK
	lda fade_state
	cmp #FADE_DONE
	beq :+
	lda #0
	bra :++
:
	ldx #SLOW | BRIGHT
	lda #1
:
	sta main_covers
	txa
	jsl fscreen_set
	jsl ui_init
	lda main_begun
	bne :+
	inc
	sta main_begun
	jsl script_init
:
	lda set_language
	jsl script_language
	jsl menu_opening_open		; host_opening
	lda main_mode
	cmp #MODE_RESTART
	bne :+
	jml host_new_game		; no room was entered for an opening: straight into the game
:
	rtl

; host_opening: menu_opening_open calls it: the room of the opening is entered, and its event begins with the first step. Quote is not there.
; Changes main_after, main_first, main_mode, colour_black, p_flags, and what player_new and begin_game do
host_opening:
	jsl player_new
	stz p_flags			; there is no Quote: he takes no step, and nothing touches him
	jsl begin_game
	lda #1				; the original draws the opening on black, 0x40F84A
	sta colour_black
	lda #MODE_FILM
	sta main_after
	lda #FILM_ROOM
	jsl script_room
	lda #FILM_EVENT
	jsl first_event
	lda #FILM_ROOM
	ldx #FILM_COLUMN
	ldy #FILM_ROW
	jml enter_room

; a_step: a step of the game, or of the opening. There the interface counts the steps and looks at the button first: when it is over, the frame is
; the interface's already, and black and the title follow without the main program.
; In: main_mode, MODE_PLAY or MODE_FILM. Out: the frame is made, as by play (frame.s). Changes main_mode and main_waits when the opening ends
a_step:
	lda main_mode
	cmp #MODE_FILM
	beq film
	jml play
film:
	jsl menu_frame
	bcs :+
	jml play
:
	lda #WAITS_NOBODY
	sta main_waits
	lda #MODE_SCREEN
	sta main_mode
	rtl

; ---------------------------------------------------------------- screens
; open_items, open_map: the player's two buttons (`buttons` in frame.s). The screen opens in the next frame, and no script waits for it.
; Changes main_mode, main_waits, host_quote_x, host_quote_y
open_items:
	jsl where_is_quote
	jsl menu_items_open
	bra by_button
open_map:
	jsl where_is_quote
	jsl menu_map_open
by_button:
	lda #WAITS_NOBODY
	sta main_waits
	lda #MODE_SCREEN
	sta main_mode
	rtl

; screen: MODE_SCREEN. As long as one is open it has the frame; the frame in which none is open any more is the game's again
screen:
	jsl menu_frame
	bcc nobody
	rtl				; the screen has had this frame
; No screen is open any more. Whoever waits was told by host_answer and the like; when nobody told him, he gets the answer 0 here.
nobody:
	lda main_waits
	beq :+
	lda #0
	jml answered
:
	stz main_mode
	jml play

; opens: MODE_OPENS. The list of the credits opens, and the frame is the game's at once.
opens:
	jsl menu_frame
	stz main_mode
	jml play

; ---------------------------------------------------------------- the pause
; pause_asked: from game_frame, when START is new. The frame has done nothing yet, and it will do nothing but show its picture again: the same frame
; comes back when the pause ends, with its clock of 50 and its other buttons. So a game with a pause is the game without it, step for step.
; Out: the frame is over, whoever had it. Changes main_mode when the pause begins, and what clock_noted notes
pause_asked:
	lda script_dirparam		; an option that is changed now would be written through the same variables, and <LDP took the options for his game
	cmp #GAME_FOUND
	beq @not_now
	lda main_mode
	beq @may
	cmp #MODE_PAUSE
	beq @other			; START ends it, too
	cmp #MODE_SCREEN		; not in the opening: that belongs to the title, which has no pause either
	bne @not_now
	lda menu_on
	beq @not_now			; it opens in this frame
@may:
	lda screen_wanted		; the falling island's film has ended on black, and its room is not left yet: nobody would see the window
	cmp #DARK
	bcs @not_now
	jsl menu_pause_open
	bcs @begins
@not_now:	; a room is loaded, or it is dark: START counts as new again in the next frame, as long as it is held
	lda #BUTTON_PAUSE
	trb pad_pressed
	trb pad_last
	ldx main_mode
	bne @other
	jml play
@other:
	jmp other_mode
@begins:
	lda main_mode
	sta pause_before
	jsl clock_noted
	stz pad_pressed
	lda #MODE_PAUSE			; music and endless sounds go on, as behind the original's Esc
	sta main_mode
	; MODE_PAUSE: each of its frames, the first one too: the window's step, then the picture behind it
pause:
	jsr clock_waits
	lda pad_pressed
	jsl menu_pause_step
	cmp #PAUSE_OVER
	bcc @stays
	beq :+
	jmp @title
:	jmp @over
@stays:	stz pad_pressed			; the game does not hear of it
	lda pause_before
	cmp #MODE_SCREEN
	bne :+
	lda f:pause_screen		; 0: it has closed since (over_changes, src/ui/over.s)
	bne @screen
:
	lda #REST_ROOM			; no flash, and no tint on the sprites: the water would take the pause's hand with them
	sta colour_rest
	jsl pause_prompts
	jsr the_same
	stz colour_rest
	jml menu_pause_draw
@screen:
	jsl menu_picture
	jml menu_pause_draw

@over:
	jsr clock_back
	lda pause_before
	sta main_mode
	jml game_frame

@title:	; <ESC, but the opening is over at once
	jsr leaves
	jml menu_opening_over

; leaves: near. From a game that nobody goes on with to the opening, as <ESC does it, in this frame. Changes main_waits, main_mode, fade_state, and what restart changes
leaves:
	jsl fsound_effects_stop
	jsl host_event_stop
	lda #WAITS_NOBODY
	sta main_waits
	lda #MODE_RESTART
	sta main_mode
	stz fade_state			; FADE_NONE: behind a full fade, too, all of the way to the title is black
	jsl restart
	rts

; the_same: near. The room's picture as it was: nobody has taken a step, and nothing in it moves (step50 is 0, so a flash and the lamps stand still, too).
; Changes small_left, main_front, as every picture does. The counters that a picture moves on are put back
the_same:
	lda pool_noise			; sparks would flicker on, and the dots in the water run
	pha
	lda f:light_rises		; a teleporter's light goes up and down by the pictures
	pha
	lda current_px
	pha
.if STEPS = 60
	lda current_part
	pha
.endif
	jsl shown_paused
.if STEPS = 60
	pla
	sta current_part
.endif
	pla
	sta current_px
	pla
	sta f:light_rises
	pla
	sta pool_noise
	rts

; clock_noted, clock_back: the clock of 50 and the new buttons of a frame that is taken away from the game, and later the same for the one that it gets for it.
; clock_noted: far. Changes pause_step50 to pause_small, A. Keeps X, Y
; clock_back: near. Changes step50, steps_left, pad_pressed, fire_new, fire_held, sh_busy, small_left, A. Keeps X, Y
clock_noted:
	lda step50
	sta pause_step50
	lda steps_left
	sta pause_steps
	lda pad_pressed
	and #.loword(~BUTTON_PAUSE)
	sta pause_pad
	lda pad_held
	and #BUTTON_FIRE
	lsr
	ora fire_held
	lsr
	ora fire_new
	sta pause_fire
	lda sh_busy
	sta pause_busy
	lda small_left
	sta pause_small
	rtl
clock_back:
	lda pause_step50
	sta step50
	lda pause_steps
	sta steps_left
	lda pause_pad
	and pad_held			; what he does not hold any more does not count
	ora pad_pressed
	and #.loword(~BUTTON_PAUSE)
	sta pad_pressed
	lda pause_busy
	sta sh_busy
	lda pause_small
	sta small_left
	; The looks at the fire button. It is as it was when the pause began: so are they
	lda pad_held
	and #BUTTON_FIRE
	lsr
	lsr
	eor pause_fire
	bit #BUTTON_FIRE / 4
	bne @other_fire
	lda pause_fire
	and #BUTTON_FIRE
	sta fire_new
	lda pause_fire
	asl
	bra @fire
@other_fire:	; pressed or let go in between. A press of this very frame is still new to the 50 looks
	stz fire_new
	lda pad_pressed
	eor #BUTTON_FIRE
	and pad_held
@fire:	and #BUTTON_FIRE
	sta fire_held
	rts

; clock_waits: in each frame that is taken away. The last one's packet asks for the look at the fire button that belongs to the second frame behind it (packet_end): so each
; one asks as the frame before the pause's would
; near. In: pause_steps. Changes step50, which is 0, steps_left, A. Keeps X, Y
clock_waits:
	stz step50
.if STEPS = 60
	lda pause_steps
	inc
	cmp #6
	bcc :+
	lda #0
:	sta steps_left
.endif
	rts

; ---------------------------------------------------------------- the end of the credits
; The original stands there until it is closed. Here A, B, X, Y or START makes the picture dark, softly, and the opening begins as behind the screen at power-on.
ENDS_BUTTONS	= $D0C0			; B, Y, START, A, X in sh_pad: the buttons themselves, whatever they mean in the player's layout
ENDS_STEP	= 3			; pictures for each of the 15 steps of the light: 45, as long as a fade of the game and the letters' way out at power-on
ENDS_FADE	= ENDS_STEP * BRIGHT

; host_ended: the interface calls it in each step in which nothing in the credits moves any more: the list stands, and the last script waits for ever. A button counts from
; the next frame on; one that is held now does not until it is let go. Nobody else asks for that moment, so no other frame pays for it.
; Changes main_mode, ends_pad, A. Keeps X, Y
.export host_ended : far
host_ended:
	lda sh_pad
	sta ends_pad
	lda #MODE_ENDS
	sta main_mode
	rtl

; ends: MODE_ENDS. The frame is the game's, as before, but START opens no pause. No button counts in the fade.
; Behind it the packet is dark, and it is the first one of the opening.
ends:
	lda ends_black
	bne @fades
	lda ends_pad
	eor #$FFFF
	and sh_pad			; new ones
	and #ENDS_BUTTONS
	tax
	lda sh_pad
	sta ends_pad
	txa
	beq @stands
	lda #ENDS_FADE
@fades:
	dec
	sta ends_black
	beq @black
	ldx #$FFFF			; the light: / ENDS_STEP
	sec
:	inx
	sbc #ENDS_STEP
	bcs :-
	txa
	jsl fscreen_set
@stands:
	stz main_mode			; for the frame it is the game: its step would end otherwise (step_scripts)
	jsl play
	lda #MODE_ENDS
	sta main_mode
	rtl
@black:
	jsr leaves
	jml scene_rises			; its light comes up softly, too

; ---------------------------------------------------------------- saving at a save disk
; saves: MODE_SAVES, from game_save. The script has stopped in the middle of its step, and the frame has done nothing else. The world stands still until the
; game is written; then the step goes on with the clock that it had: so a game that saves is the game without it, step for step.
saves:
	jsl menu_save_done
	dec
	beq @written
	bpl @failed
	jsr clock_waits
	jsr the_same
	jml menu_save_write
@written:
	jsr clock_back
	stz main_mode
	lda #1
	jsl host_saved
	jml play
@failed:
	lda #WAITS_SAVED
	sta main_waits
	lda #MODE_SCREEN
	sta main_mode
	jmp screen

; ---------------------------------------------------------------- rooms
; left_room: a script has entered a room, so the loader has the frames from here on. Changes main_after, which is the mode until now, main_mode, A. Keeps X, Y
left_room:
	lda main_mode
	sta main_after
	lda #MODE_ROOM			; no sound stops here: the original's go on in the next room
	sta main_mode
	rtl

; first_event: the script A of a game that begins. The flags are the original's: the world moves, and he has the controls.
; In: A = event. Out: it has its first turn in the room's first step or behind it (main_first). Changes game_flags, and what script_start_event does
first_event:
	pha
	lda #GAME_MOVES | GAME_CONTROL
	sta game_flags
	pla
	jml script_start_event

; enter_room: the main program itself enters one: A = room, X, Y = column, row; main_after is set.
; Out: carry clear. Changes main_mode, main_first, and what room_enter does
enter_room:
	pha
	lda #MODE_ROOM
	sta main_mode
	sta main_first
	pla
	jsl room_enter
	rtl

; room: MODE_ROOM, a frame of the loader, or the first frame of the new room when room_step says that it is there
room:
	lda screen_wanted		; how the loader goes on
	pha
	jsl room_step
	bcs :+
	pla
	jml cells_new_room		; a dark frame of the loader: the colours are on their way
:
	pla				; behind the blue this packet, too, may carry all that it has to, and its own picture comes behind all of that: or the box would
	and #.loword(~LOOK_FIRST)	;	be seen with the words of the room before
	cmp #SLOW
	bcs :+
	lda #BRIGHT			; the loader has done so already. As long as it is empty, nobody else would
:
	jsl fscreen_set
	jsr scripts_step
	lda main_after
	sta main_mode
	lda main_loaded
	beq :+
	jsl put_back
:
	lda main_first
	bne :+
	jsl play			; behind a door the new room's script comes first, then its first step
	jmp pictures_there
:	; When a game begins it is the other way round: every object has acted once before the script may stop the world
	lda #0
	sta main_first
	lda script_mode
	pha
	stz script_mode
	jsl a_step
	plx
	lda main_mode
	cmp #MODE_STOPS
	bcs pictures_there		; the opening was over before it began, or the list has opened: a loaded game has no script yet that would keep the button away
	stx script_mode
	lda #MODE_SECOND
	sta main_mode
	rtl
; second: MODE_SECOND: the script of a game that has just begun has its first turn, then the world its second step
second:
	jsr scripts_step
	lda main_after
	sta main_mode
	jsl a_step
	; falls into pictures_there

; pictures_there: the first frame of a room is made. When sprites that it shows are not in memory yet (sprites_busy) it is not shown, and
; frames without a step follow until they are. Most rooms need none. Meanwhile the screen stays as it was while the room was loaded: dark blue, or black
; without a fade before. The same when this step has opened a screen (the items button is new in it) or begun to save: the screen opens in the frame behind the first picture. Without
; that the packets would stay slow ones of BLANKED_BYTES until the next door, and a pause over such a list would keep rubbish.
pictures_there:
	lda main_mode
	cmp #MODE_ROOM
	beq elsewhere
	cmp #MODE_RESTART
	beq elsewhere
	cmp #MODE_SCREEN
	bne :+
	lda menu_on
	bne elsewhere			; the title: it raises the picture itself
:
	jsr things_come
	bcc there
	lda main_mode
	sta main_after
	lda #MODE_WAITS
	sta main_mode
	jsl load_light
	pha
	jsl fscreen_set
	pla
	cmp #SLOW
	bcc :+
	lda menu_on
	cmp #SCREEN_CREDITS		; their words stay on the blue
	beq :+
	lda #1
	sta main_covers
:
	rtl
elsewhere:	; the script has left the room already: then the next one is waited for. Or everything begins again
	cmp #MODE_ROOM
	beq :+
	lda #0
	sta main_covers
:
	rtl
; waits: MODE_WAITS: the picture once more, dark, without a step, until all of its sprites are in video memory
waits:
	lda step50
	beq :+
	jsl menu_credits_climb		; the credits' list goes on
	stz step50			; neither the fade nor the script knows of this frame
:
	lda current_px			; ... nor the dots in moving water: the original's counter goes on with its steps only (0x413E40), and no step goes by here
	pha
.if STEPS = 60
	lda current_part
	pha
.endif
	jsl shown_again
.if STEPS = 60
	pla
	sta current_part
.endif
	pla
	sta current_px
	jsr things_come
	bcs :+
	lda main_after
	sta main_mode
there:	; this frame's picture is the first of the room that is seen. A packet that carries more than a vertical blank holds stays a slow one
	lda #0
	sta main_covers
	lda #BRIGHT
	jsl fscreen_set
:
	rtl

; things_come: near. Out: carry set = a sprite of the room or a figure of the credits is not in video memory yet. Changes A, X.
things_come:
	jsl sprites_busy
	bcs :+
	jsl menu_credits_busy
:
	rts

; scripts_step: this frame is one with a step of the scripts, whatever the clock of 50 says. So no step of the world comes between a room and its script.
; It happens once after a door, and the clock is then 1/60 second ahead.
; near. Changes step50, A
scripts_step:
	lda #1
	sta step50
	rts
