; Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
;
; Status display: health, weapon, level and experience, ammunition, air, boss bar, Nikumaru counter.
; Timing and arithmetic are the original's (0x419D10 to 0x41A5CA, boss bar 0x47B540). The weapon icons are sprites, all the rest lies on layer 3.
; How it hangs together:
;	status_step moves what moves by itself: lost health that falls, the flash of the experience, the sliding weapons, the counter.
;	status_draw draws, once per frame. Each part (draw_...) compares what it has to show with seen_..., what the map was made from, and does
;	nothing when both are the same. So the game only writes hud_..., p_hp and p_air, and need not say that something has changed; it is
;	told only of other weapons (hud_icons_changed). status_forget makes every part draw again.
;	What a full packet has refused is tried again: tiles of the bars through health_send, xp_send and boss_send, colours through palettes_lost,
;	icons through icons_ready.
;	Three rows of the map are the display's only while no question and no item box needs them: rows_own.
; Rules for all routines: ui.inc.
.include "ui.inc"
.include "../main/clock.inc"
.import ui_tiles, digit_tiles, level_tiles, no_ammo_tiles, heart_tiles, heart_rim, health_digit_tiles, health_rim, xp_rim, xp_max_tiles, xp_max_rim, air_tiles_0, air_tiles_1
.import clock_open, clock_filled, boss_rows, icons, icons_filled, icon_covers : far, icon_palette, ui_palettes, bar_colours
.import up_left, up_next, up_end
.import pause_state : far, pause_screen : far
.import water_here : far		; ui.s: the room has the Core's water in the colours of palette 4
.export status_reset

HEALTH_W	= 40			; the whole bar is this wide ...
HEALTH_CUT	= 1			; ... but the original leaves out the last pixel, whatever the health is
XP_W		= 40
BAR_TILES	= 5
FALL_WAIT	= 30			; steps before lost health starts to fall
SLIDE_START	= 16			; changing weapons: the new one comes from so many pixels away
SLIDE_STEP	= 2
LEVEL_MAX	= 3
BOSS_TILES_BUILT = 4			; three that are red, orange and empty, and one for the red's first line
ICONS_ALL	= (1 << HUD_WEAPONS_MAX) - 1	; in icons_look
ICONS_TILES	= $4000
AIR_OWN		= $100			; in seen_air: the mark has a palette of its own
; Places in bar_colours, * 2
COLOUR_RED	= 0
COLOUR_ORANGE	= 2
COLOUR_WHITE	= 4
SLASH		= 11 * 2		; in digit_tiles
FADE_HALF	= 8			; a picture of the fade that covers half of its cell
ICON_X		= STATUS_X + 1
; Where the icons of the other weapons stand, counted from the place of the current one
ICON_STEP	= 16
COVERED		= $4000			; in seen_ammo + 4: an icon stands on the last two digits ...
COVERED_FROM	= 8			; ... while the display is still so far to the right
AMMO_GAP	= 48			; ammunition stands between the current weapon and the others

; SA-1 arithmetic unit
MCNT	= $2250				; 0 = multiply, 1 = divide
MA	= $2251
MB	= $2253				; writing its high byte starts the calculation
MR	= $2306				; product, or quotient ...
MR_HIGH	= $2308				; ... and remainder

CLOCK_COL	= 2
CLOCK_COLS	= 8
CLOCK_FIXED	= 3			; so many of them stand on the grid of tiles: picture, hundreds and tens of the minutes. The others are tiles of their own, TILE_CLOCK
CLOCK_PICTURE	= 10			; places in clock_open: the digits, two pictures, nothing
CLOCK_NOTHING	= 12
CLOCK_FILLED	= 96 * 16		; clock_tiles: the same tiles again, on the colour of the fade
CLOCK_PERIOD	= 30			; steps
CLOCK_FIRST	= 11			; the second picture shows in so many of them
CLOCK_MINUTES	= 100			; the original stops at 300,000 steps

.segment "UIRAM"
hud_hurt:	.res 2
hud_locked:	.res 2
hud_weapons:	.res 2
hud_icon:	.res HUD_WEAPONS_MAX * 2
hud_level:	.res HUD_WEAPONS_MAX * 2
hud_ammo:	.res HUD_WEAPONS_MAX * 2
hud_max_ammo:	.res HUD_WEAPONS_MAX * 2
hud_weapon:	.res 2
hud_xp:		.res 2
hud_max_xp:	.res 2
hud_xp_flash:	.res 2
hud_boss:	.res 2
hud_boss_max:	.res 2
hud_clock_on:	.res 2
hud_minutes:	.res 2			; up to CLOCK_MINUTES, then the counter stands
hud_seconds:	.res 2
hud_tenths:	.res 2
hud_clock_part:	.res 2			; steps of the current tenth

status_shown:	.res 2
status_slide:	.res 2			; pixels to the right of their place: all that belongs to the current weapon
icons_ready:	.res 2			; the weapon icons are in VRAM
icons_built:	.res 2			; ... and in UI_ICONS
health_shown:	.res 2			; falls slowly after a hit
health_wait:	.res 2
boss_shown:	.res 2
boss_wait:	.res 2
xp_white:	.res 2
clock_blink:	.res 2			; the counter's steps modulo CLOCK_PERIOD
health_send:	.res 2			; bar tiles that still have to be sent
xp_send:	.res 2
boss_send:	.res 2
status_end:

.segment "UIRAM"
; What the map was made from, to see what has changed without working it out again. $FFFF never occurs in the first word of a part, so filling
; it with that forces everything.
seen:
seen_health:	.res 6			; most health, health, shown health
seen_xp:	.res 6			; level and flash, experience, most experience
seen_ammo:	.res 6
seen_air:	.res 4
.export seen_boss
seen_boss:	.res 6			; most health, health, shown health
.export seen_clock
seen_clock:	.res 8
seen_end:
.assert (* - seen) & 1 = 0, error
.export health_shown, boss_shown

.segment "BWREST" : far
drawn_health:	.res 4			; what that gave, in pixels: health and shown health ...
drawn_xp:	.res 2
drawn_boss:	.res 4			; ... of the boss, too: as big a step often gives the same bar
xp_steps:	.res 2			; steps in which the bar has flashed since the start of the game

.segment "UIRAM"
rows_own:	.res 2			; not 0: the bars' outer lines and the first line of the boss's stand in the map's rows ROW_LEVEL_RIM to
					; ROW_BOSS_LINE. 1: they have not been sent yet, 2: they have (ui.s, rims_there)
colour_last:	.res 2			; places in bar_colours: what palette 4's first colour is, that of the health bar's last tile
colour_lost:	.res 2			; ... and palette 5's second
palettes_lost:	.res 2			; QUESTION_COLOURS: a question or a fade beside the box has had palettes 3 to 5; FRAME_COLOURS: the text box has 2; AIR_COLOURS: the mark of AIR has 7
icons_look:	.res 2			; a bit for each icon that has the fade's colour behind it; ICONS_TILES: the tiles of the display's cells under a fade are there
boss_edge:	.res 2			; not 0: the first tile that the boss's bar has built is red and orange and nothing else
.export rows_own, palettes_lost
.import teeth_on : abs
.segment "UIDP"
clock_cells:	.res CLOCK_COLS * 2	; what stands in each cell of the counter: 2 * place in clock_open; of the tiles of its own: 0, or CLOCK_FILLED

.segment UI_CODE
.a16
.i16

; status_reset: the display as a new game has it: no weapon, no boss, no counter, nothing known, the first weapon slides in. From ui_init.
; Changes: A, X, all hud_... and the variables down to status_end, and what status_forget changes.
status_reset:
	ldx #status_end - hud_hurt - 2
:
	stz hud_hurt,x
	dex
	dex
	bpl :-
	jsr colours_default
	lda #SLIDE_START		; a new game begins with it
	sta status_slide
	; fall through

; status_forget: the map no longer shows the status display (a fade, a film, the title has written over it): every part is drawn again.
; Changes: A, X, seen_..., drawn_boss, rows_own.
status_forget:
	ldx #seen_end - seen - 2
	lda #$FFFF
:
	sta seen,x
	dex
	dex
	bpl :-
	sta drawn_boss
	stz rows_own
	rts

; colours_default: the palettes are as the data has them: nobody has borrowed one.
; Changes: A, palettes_lost, colour_last, colour_lost.
colours_default:
	stz palettes_lost
	stz colour_last
	lda #COLOUR_ORANGE
	sta colour_lost
	rts

; status_forget_all: something else has used the map, the tiles of the bars and of the name, and the icons' cells, and the palettes are as the data has them again.
; status_new_place: the same, but the palettes are as they were, all but the fourth: the room on our layer comes or goes. What is lent stays lent (palettes_lost), or the boss's bar
; would have the colours of AIR's mark that was there before it.
; Both change A, X, icons_ready and what status_forget and name_again change (the room's name is drawn again, too).
.export status_new_place, draw_clock
.import name_again
status_forget_all:
	jsr colours_default
status_new_place:
	stz icons_ready
	stz colour_last
	jsr name_again
	bra status_forget

; status_again: ... and the display is drawn at once, not in the next frame: a screen closes (menu.s, menu_close), and the picture that shows the room
; again has to have it.
; Changes: A, X, Y, u_a to u_g, u_ptr, status_shown, and what status_forget_all, load_icons and status_draw change. Queues.
.export status_again
status_again:
	jsr status_forget_all
	stz status_shown
	jsr shown
	bcc :+
	inc status_shown
	jsr load_icons
:
	jmp status_draw

; hud_icons_changed: a weapon was added, removed or replaced: its icon has to be built and sent. Called far.
; Keeps:   A, X, Y.
hud_icons_changed:
	stz icons_built
	stz icons_ready
	rtl

; hud_slide: change the weapon; the display slides. Called far.
; In:      X = new weapon, 0 to hud_weapons - 1. A = 0 next (it comes from the right) or 1 previous (from the left).
; Changes: A, hud_weapon, status_slide.
hud_slide:
	stx hud_weapon
	cmp #0
	bne @previous
	lda #SLIDE_START
	bra @start
@previous:
	lda #.loword(-SLIDE_START)
@start:
	sta status_slide
	rtl

; status_step: one step of what moves by itself. Most of it stands still while the display is hidden; the boss's bar goes on in any case.
; Changes: A, X, Y, xp_white, xp_steps, hud_xp_flash, health_shown, health_wait, boss_shown, boss_wait, status_slide, the counter's numbers, hud_boss,
;          hud_boss_max; the scratch while a script is wanted (shown).
status_step:
	stz xp_white
	ldx hud_xp_flash		; its value before this step counts
	beq :+
	dec hud_xp_flash
:
	; (shown keeps X, the steps that the flash still had)
	jsr shown
	bcc @clock
	lda hud_hurt
	bne @slide
	cpx #0
	beq @health
	; white and back every two steps, counted since the start of the game, not since the flash began
	lda xp_steps
	inc
	sta xp_steps
	dec
	and #2
	sta xp_white
@health:
	ldx #health_shown
	jsr health_now
	jsr fall
@slide:
	lda status_slide
	beq @clock
	bmi :+
	sec
	sbc #SLIDE_STEP * 2
:
	clc
	adc #SLIDE_STEP
	sta status_slide
@clock:
	jsr clock_step
	; the boss bar goes on in any case
	jsr has_boss
	bcs :+
	stz boss_shown
	stz boss_wait
	rts
:
	ldx #boss_shown
	; fall through

; fall: health that was lost stays visible for a while: after FALL_WAIT steps the shown value goes down by one in each step. New health shows at once.
; In:      A = health now, X = address of the shown value, its timer behind it.
; Changes: A and the two words. Keeps X, Y.
fall:
	cmp a:0,x
	beq @same
	bcs @up
	inc a:2,x
	lda a:2,x
	cmp #FALL_WAIT + 1
	bcc :+
	dec a:0,x
:
	rts
@up:
	sta a:0,x
@same:
	stz a:2,x
	rts

; has_boss: is there a boss with a bar? The bar goes as soon as he has no life left, and for good, as the original's: whoever stands in
; the beaten one's place later has a life of his own.
; Out:     carry set = yes, A = his life.
; Changes: A, X, hud_boss (boss_life asks the boss for it), hud_boss_max (0 when he is beaten).
has_boss:
	lda hud_boss_max
	beq @no
	jsl boss_life
	lda hud_boss
	beq @beaten
	bmi @beaten
	sec
	rts
@beaten:
	stz hud_boss_max
@no:
	clc
	rts

; clock_step: the Nikumaru counter runs only while the player has the controls. Separate counters for each of its numbers need
; no division, and no more than 16 bits. Without the counter (hud_clock_on = 0) all of them are 0.
; Changes: A, hud_clock_part, hud_tenths, hud_seconds, hud_minutes, clock_blink.
clock_step:
	lda hud_clock_on
	beq @reset
	lda hud_locked
	bne @done
	lda hud_minutes
	cmp #CLOCK_MINUTES
	bcs @done
	lda clock_blink
	inc
	cmp #CLOCK_PERIOD
	bcc :+
	lda #0
:
	sta clock_blink
	; five steps are a tenth
	inc hud_clock_part
	lda hud_clock_part
	cmp #5
	bcc @done
	stz hud_clock_part
	inc hud_tenths
	lda hud_tenths
	cmp #10
	bcc @done
	stz hud_tenths
	inc hud_seconds
	lda hud_seconds
	cmp #60
	bcc @done
	stz hud_seconds
	inc hud_minutes
@done:
	rts
@reset:
	stz hud_minutes
	stz hud_seconds
	stz hud_tenths
	stz hud_clock_part
	stz clock_blink
	rts

; shown: carry set = the status display is visible, as in the original whenever the player has the controls: two rooms fade without taking them away, and
; there the fade goes over it. (Not in the rooms with the Core's water, whose fade has tiles of its own; no fade leaves him the controls there.)
; Not in the step either in which an event is asked for that takes the controls away: the original's runs behind the world of the same step, and in front of the display.
; Changes: A; when an event is asked for (script_wanted) also Y and the scratch.
; Keeps:   X.
.import script_wanted : abs, script_locks : far
shown:
	lda hud_locked
	bne @no
	lda script_wanted
	beq :+
	phx
	jsl script_locks		; (our scratch is lost)
	plx
	bcs @no
:
	lda fade_state
	beq @yes
	cmp #FADE_DONE
	beq @no
	lda water_here
	bne @no
@yes:
	sec
	rts
@no:
	clc
	rts

; ---------------------------------------------------------------- weapon icons: sprites

; status_begin: add the icons: the current weapon, then the others in their order. While the display slides they pass through
; the current one's place; the original's rules for that are in four steps. Their pictures go in the packet in which they are needed at the latest, before
; those of the room's sprites, and earlier, with what everybody else leaves, when nobody sees them (icons_early).
; Out:     status_shown = 1 when the display is on this picture, else 0: status_draw goes by it.
; Changes: A, X, Y, u_a to u_d, icons_ready, icons_built, icons_look, the list of sprites. Queues.
status_begin:
	stz status_shown
	jsr shown
	bcc @none
	inc status_shown
	lda hud_weapons
	beq @none
	lda icons_ready
	bne :+
	jsr load_icons
	lda icons_ready
	bne :+
@none:	rts				; no room in this packet
:
	lda icons_look
	beq :+
	lda fade_state
	bne :+
	jsr icons_open			; the fade that had them on its colour is over
:
	lda hud_weapons
	.assert ICON_STEP = 16, error
	asl
	asl
	asl
	asl
	sta <u_a			; width of all icons
	lda hud_weapon
	asl
	asl
	asl
	asl
	eor #$FFFF
	inc
	ldx fade_state			; under a fade they do not slide: its cells are open where they stand at rest (display_faded), and the ammunition's rows stand still there, too (status_regions)
	bne :+
	clc
	adc status_slide
:
	sta <u_b			; place of the first one, counted from that of the current one
	stz <u_c			; weapon
@icon:
	lda <u_b
	clc
	adc #ICON_STEP / 2		; so that the comparisons need no sign
	bpl :+
	adc #AMMO_GAP			; left of the current one: behind the last
	clc
	adc <u_a
	bra @behind
:
	cmp #ICON_STEP
	bcc @behind
	adc #AMMO_GAP - 1		; carry is set
@behind:
	sta <u_d
	sec
	sbc <u_a
	cmp #AMMO_GAP			; behind the last place: back to the left
	bmi :+
	sbc #AMMO_GAP
	sta <u_d
:
	lda <u_d
	cmp #ICON_STEP			; among the ammunition: to the left of the current one
	bmi :+
	cmp #ICON_STEP + AMMO_GAP
	bpl :+
	sbc #AMMO_GAP - 1		; carry is clear
	sta <u_d
:
	lda <u_d
	clc
	adc #ICON_X - ICON_STEP / 2
	tax
	lda <u_c
	asl				; carry is clear
	adc #CELL_ICONS | PAL_ICONS << 9 | 3 << 12
	ldy #ICON_Y
	jsl fsprite16
	lda <u_b
	clc
	adc #ICON_STEP
	sta <u_b
	inc <u_c
	lda <u_c
	cmp hud_weapons
	bne @icon
	rts

; icons_early: last of all in the packet, when nobody sees the display, behind a door while it is still dark, or just behind a text box, and the icons are not there.
; Before the room's sprites they would keep some doors dark for a frame more.
; Changes: as load_icons, which it falls into.
icons_early:
	lda status_shown
	ora icons_ready
	ora box_on			; the cells are the face's and the item box's
	bne no_icons
	; fall through
; load_icons: the icons side by side in cartridge RAM (UI_ICONS), then into the cells of the sprites. The first part is needed only when the weapons
; change, the second whenever a face had their cells.
; Out:     icons_ready = 1 when all of it is in the packet; else everything comes again in the next frame.
; Changes: A, X, Y, u_a, u_b, u_c, icons_built, icons_look. Queues.
load_icons:
	ldx #.loword(icons)
	stz <u_b
	lda status_shown
	beq @chosen
	lda fade_state			; under a fade that begins they need its colour behind them (display_faded)
	cmp #FADE_MOVING
	bne @chosen
	lda fade_in_out
	beq @chosen
	ldx #.loword(icons_filled)
	lda #ICONS_ALL
	sta <u_b
	stz icons_built
@chosen:
	stx <u_c
	lda icons_built
	bne @send
:	lda sh_frames			; the last packet's transfers may still read the old ones
	cmp sh_shown
	bne :-
	lda <u_b
	bne :+				; what is built for a fade is not kept
	inc icons_built
:
	; An icon is 128 bytes in the ROM, four tiles, the upper two first. In UI_ICONS the lower halves of all icons lie behind the upper halves
	stz <u_a			; weapon * 2
	phb
	ldy #UI_ICONS
@icon:
	ldx <u_a
	lda f:hud_icon,x
	xba				; * 128: the upper row of an icon, then the lower
	lsr				; carry is clear
	adc <u_c
	tax
	lda #64 - 1
	mvn #^icons, #^BWRAM
	tya
	clc
	adc #(HUD_WEAPONS_MAX - 1) * 64
	tay
	lda #64 - 1
	mvn #^icons, #^BWRAM
	tya
	sbc #HUD_WEAPONS_MAX * 64 - 1	; carry is clear
	tay
	inc <u_a
	inc <u_a
	lda <u_a
	cmp #2 * HUD_WEAPONS_MAX
	bne @icon
	plb
@send:
	lda <up_left
	cmp #3 * JOB_COST + 2 * HUD_WEAPONS_MAX * 64 + 32
	bcs :+
no_icons:
	rts
:	; the upper halves, the lower halves (a row of the sprites' tiles further down: 256 words), the palette
	lda #UI_ICONS
	sta <up_src
	lda #^BWRAM
	sta <up_bank
	lda #HUD_WEAPONS_MAX * 64
	sta <up_size
	lda #VRAM_OBJ_CHR + CELL_ICONS * 16
	sta <up_dest
	lda #UP_VRAM
	jsl fupload
	lda #UI_ICONS + HUD_WEAPONS_MAX * 64
	sta <up_src
	lda #VRAM_OBJ_CHR + CELL_ICONS * 16 + 256
	sta <up_dest
	lda #UP_VRAM
	jsl fupload
; icons_colours: their palette alone: an item box has had it (lend.s, cells_back).
; In:      u_b = what icons_look becomes: a bit for each icon that has the fade's colour behind it.
; Changes: A, X, icons_ready, icons_look. Queues.
icons_colours:
	lda #.loword(icon_palette)
	sta <up_src
	lda #^icon_palette
	sta <up_bank
	lda #32
	sta <up_size
	lda #128 + PAL_ICONS * 16
	sta <up_dest
	lda #UP_CGRAM
	jsl fupload
	bcs :+				; a dark packet has room for bytes, but its list of jobs may be full: then all of it once more
	inc icons_ready
	lda <u_b
	sta icons_look
:	rts

; icon_send: the picture of one weapon straight out of the ROM: open, or on the fade's colour. Here for the display alone:
; menu.s has a routine of the same name for the cells of the screens.
; In:      X = weapon * 2, A = address of icons or icons_filled.
; Out:     carry set = refused, or only the upper half has gone: ask for both again.
; Changes: A, X. Queues.
icon_send:
	sta <up_src
	lda hud_icon,x
	xba
	lsr				; * 128; clears carry
	adc <up_src
	sta <up_src
	lda #^icons
	sta <up_bank
	lda #64
	sta <up_size
	txa				; * 16: two tiles for each
	asl
	asl
	asl
	asl
	adc #VRAM_OBJ_CHR + CELL_ICONS * 16
	sta <up_dest
	lda <up_left			; both halves or none
	cmp #2 * JOB_COST + 2 * 64
	bcc @no
	lda #UP_VRAM
	jsl fupload
	lda <up_src
	clc
	adc #64
	sta <up_src
	lda <up_dest
	adc #256
	sta <up_dest
	lda #UP_VRAM
	jsl fupload			; carry set: no room, or the packet's list of jobs is full
	rts
@no:	sec
	rts
.assert .bankbyte(icons) = .bankbyte(icons_filled), lderror, "icon_send"

; icons_open: a fade is over: every icon that is still on the fade's colour gets its open picture. What finds no room comes in the next frame.
; Changes: A, X, u_a, icons_look. Queues.
icons_open:
	ldx #(HUD_WEAPONS_MAX - 1) * 2
@icon:
	lda icon_bits,x
	and icons_look
	beq @next
	lda hud_weapons
	asl
	dec
	dec
	; a place without a weapon has nothing to send
	stx <u_a
	cmp <u_a
	bcc @gone
	phx
	lda #.loword(icons)
	jsr icon_send
	plx
	bcs @next
@gone:	lda icon_bits,x
	trb icons_look
@next:
	dex
	dex
	bpl @icon
	lda icons_look
	cmp #ICONS_TILES
	bne :+
	stz icons_look
:	rts
.segment "RODATA"
icon_bits:
	.repeat HUD_WEAPONS_MAX, i
	.word 1 << i
	.endrepeat
.segment UI_CODE

; status_needs: how many bytes of the packet status_draw will take in this frame: what it shows now against what the map has. ui_begin keeps them
; free, because the display is sent last.
; Out:     A = bytes. (A change of the ammunition alone is not counted.)
; Changes: A, X, u_a, hud_boss.
; Cost:    155 to 170 cycles when nothing has changed, 75 while the display is away.
ROW_NEEDS	= UI_MAP_ROW + VRAM_COST
COLOUR_NEEDS	= JOB_COST + 2
BAR_NEEDS	= BAR_TILES * 16 + VRAM_COST
.export status_needs
status_needs:
	stz <u_a
	lda fade_state
	bne @to_boss			; the display is away, or goes in one step with a fade's rows
	lda status_shown
	bne @there
	lda seen_ammo
	inc
	beq @to_boss			; $FFFF: never drawn
	inc
	beq @to_boss			; already empty
	lda #4 * UI_MAP_ROW + VRAM_COST
	sta <u_a
@to_boss:
	jmp @boss
@there:
	lda seen_ammo
	cmp #$FFFE
	bcc @bars
	lda #4 * UI_MAP_ROW + VRAM_COST + 2 * BAR_NEEDS + COLOUR_NEEDS + 6 + JOB_COST	; the text box has had a palette of theirs
	ldx rows_own
	bne :+
	adc #2 * (3 * UI_MAP_ROW + VRAM_COST) - 1	; carry is set. An item box or a question has had their outer lines and the boss's rows: own_rows sends three rows of each
:
	sta <u_a
	bra @air
@bars:	; both bars go and come while he blinks
	lda hud_hurt
	beq :+
	lda seen_health
	cmp #$FFFE
	beq @air
	bra @both
:	ldx p_hp_most
	cpx seen_health
	bne @both
	lda health_shown
	cmp seen_health + 4
	bne @health
	jsr health_now
	cmp seen_health + 2
	beq @xp
@health:
	lda #2 * ROW_NEEDS + BAR_NEEDS + COLOUR_NEEDS	; the number stands in the bar's outer lines, too
	sta <u_a
@xp:
	lda hud_xp
	cmp seen_xp + 2
	bne @level
	lda xp_white
	xba
	eor seen_xp
	and #$FF00
	beq @air
@level:
	lda <u_a
	clc
	adc #ROW_NEEDS + BAR_NEEDS
	sta <u_a
	bra @air
@both:
	lda #4 * UI_MAP_ROW + VRAM_COST + 2 * BAR_NEEDS + COLOUR_NEEDS	; all four rows: the ammunition's slash blinks, too
	sta <u_a
@air:
	lda p_air_shown
	bne :+
	lda seen_air
	beq @boss
:	lda <u_a
	clc
	adc #ROW_NEEDS
	sta <u_a
@boss:
	; the boss's bar, and then the counter: they show with and without the display
	lda hud_boss_max
	bne :+
	lda seen_boss
	cmp #$FFFE
	bcs @clock			; there was none
	bra @frame
:	jsl boss_life			; a frame without a step of ours has a step of the boss's all the same
	lda hud_boss
	cmp seen_boss + 2
	bne :+
	lda boss_shown
	cmp seen_boss + 4
	beq @clock
:	lda seen_boss
	cmp #$FFFE
	lda #2 * ROW_NEEDS + BOSS_TILES_BUILT * 16 + VRAM_COST
	bcc @add
@frame:
	lda #3 * UI_MAP_ROW + VRAM_COST + ROW_NEEDS + BOSS_TILES_BUILT * 16 + VRAM_COST
@add:
	clc
	adc <u_a
	sta <u_a
@clock:
	lda hud_clock_on
	beq :+
	lda hud_tenths
	cmp seen_clock + 2
	beq :+
	lda #ROW_NEEDS + 4 * (16 + VRAM_COST)
	clc
	adc <u_a
	sta <u_a
:	lda <u_a
	rts

; ---------------------------------------------------------------- drawing

; SEEN place: A is what a part has to show; keep it in `place`, and count in u_f when it is not what was there. Keeps A.
.macro SEEN place
	cmp place
	beq :+
	sta place
	inc <u_f
:
.endmacro

; status_draw: every part, if it changed. The original draws the boss's bar first, then the fade, and the display and the counter in front of it. Our fade owns
; the rows of the screen, so with each of its steps they are drawn into it anew.
; In:      status_shown (status_begin, status_again). Everything else is in the game's variables.
; Changes: A, X, Y, u_a to u_g, u_ptr, seen_..., drawn_..., rows_own, palettes_lost, the map's rows of the display, and what the parts change:
;          colour_last, colour_lost, health_send, xp_send, boss_..., clock_cells, icons_look, hud_boss, hud_boss_max, fade_redraw. Queues.
status_draw:
	jsr own_colours
	lda fade_state
	beq @all
	cmp #FADE_MOVING
	bne :+
	jsr draw_boss
	jsr display_faded
	jsr send_bars
:
	jmp draw_clock
@late:	; 65 % of the frame are used: one of the three in each frame, in turns. All of them new at once are 7,000 cycles.
	; The boss's bar comes with their last turn when it is new: its first picture alone is another 7,000, in the frame in which a fight begins and its script has much to do
	lda sh_frames
	and #3
	beq @health
	dec
	beq @xp
	dec
	bne @rest
	jsr draw_ammo
	bra @no_boss
@xp:	jsr draw_xp
	bra @no_boss
@health:
	jsr draw_health
@no_boss:
	jsr draw_air
	lda seen_boss
	cmp #$FFFE			; there was none in the picture before
	beq @clock
	bra @boss
@all:
	jsr own_rows
	lda status_shown
	beq :+				; it goes at once
	UNLESS_LATE CLOCK_SAVE, @late
:	jsr draw_health
	jsr draw_xp
	jsr draw_ammo
@rest:
	jsr draw_air
@boss:	jsr draw_boss
@clock:	jsr draw_clock
	; fall through

; send_bars: the tiles of the two bars, when they are new or were refused earlier.
; Changes: A, X, Y, health_send, xp_send. Queues.
send_bars:
	lda health_send
	beq :+
	ldx #UI_HEALTH
	ldy #TILE_HEALTH
	jsr send_bar
	bcs :+
	stz health_send
:
	lda xp_send
	beq :+
	ldx #UI_XP
	ldy #TILE_XP
	jsr send_bar
	bcs :+
	stz xp_send
:
	rts

; display_faded: the display under a fade that does not take the controls away: two rooms begin so. The original draws the display over the fade. The fade has
; just written all rows; the display's cells go over them, those that are not opaque with the fade's colour behind them where it covers half of a cell or
; more, and where the display has nothing the fade shows. The weapons' icons are sprites behind this layer: they get a hole, and that colour themselves.
; Changes: A, X, Y, u_a to u_f, u_ptr, icons_look, and what the draw_... change. Queues.
DISPLAY_COL	= 2
DISPLAY_END	= 10			; behind the last column of its four rows
.import fade_open, fade_filled, fade_filled_tiles
display_faded:
	lda fade_drawn
	bne @draw
	lda f:pause_state
	bne @pause
@done:	rts
@pause:	; the window's words take the tiles of these cells. So they show the room instead of the fade behind the letters until it goes
	jsr words_there
	lda icons_look
	and #ICONS_TILES
	bcc :+
	beq @done
	trb icons_look
	lda status_shown
	beq @done
	bra @cells
:
	bne @done
@draw:
	lda status_shown
	beq @done
	lda icons_look			; the cells' tiles, where a question has its own
	.assert ICONS_TILES = $4000, error
	bit #ICONS_TILES
	bne :+
	lda #.loword(fade_filled_tiles)
	sta <up_src
	lda #^fade_filled_tiles
	sta <up_bank
	lda #FADE_FILLED_BYTES
	sta <up_size
	lda #VRAM_BG3_CHR + TILE_QUESTION * 8
	sta <up_dest
	lda #UP_VRAM
	jsl fupload
	bcs :+
	lda #ICONS_TILES
	tsb icons_look
:
@cells:
	lda rows_own			; the bars' outer lines (own_rows). When they are there already and find no room in this packet, those of the fade's last step stay on the screen: with "not sent yet" the
	bne :+				; bars would be without them for a picture (room 80: the icons' pictures fill it)
	inc rows_own
:
	; the fade has written over all of the display: each part is drawn anew
	lda #$FFFF
	sta seen_health
	sta seen_xp
	sta seen_ammo
	jsr draw_health
	jsr draw_xp
	jsr draw_ammo
	jsr draw_air
	.repeat 4, i
	lda #ROW_AMMO + i
	jsr fade_behind
	.endrepeat
	; The outer lines of the bars: beside the display they are as the rows whose place they take
	ldx #UI_MAP_ROW - 2
@column:
	cpx #DISPLAY_COL * 2
	bcc @copy
	cpx #DISPLAY_END * 2
	bcc @next
@copy:	lda f:MAP_LEVEL,x
	sta f:MAP_LEVEL_RIM,x
	lda f:MAP_HEALTH,x
	sta f:MAP_HEALTH_RIM,x
@next:	dex
	dex
	bpl @column
	lda f:MAP_LEVEL + 2 * 2
	sta f:MAP_LEVEL_RIM + 2 * 2
	lda f:MAP_LEVEL + 3 * 2
	sta f:MAP_LEVEL_RIM + 3 * 2
	lda f:MAP_LEVEL + 4 * 2
	sta f:MAP_LEVEL_RIM + 4 * 2
	lda #ROW_LEVEL_RIM
	jsr map_touch
	inc
	jsr map_touch

	; The icons: for each one its column at rest, the current weapon first. Where the fade covers less than half of it, it is open, else on the fade's
	; colour; and the cells in front of it are emptied: for an icon on the fade's colour not before that picture of it is there
	stz <u_f			; weapon * 2
@icon:
	lda <u_f
	lsr
	cmp hud_weapons
	bcs @icons_done
	sec
	sbc hud_weapon
	bpl :+
	adc hud_weapons			; carry is clear
:
	asl
	asl
	beq :+
	adc #(ICON_STEP + AMMO_GAP) / 4 - 4	; carry is clear
:
	adc #DISPLAY_COL * 2
	sta <u_a			; its column * 2
	lda #ROW_AMMO / 2
	jsr fade_row
	jsr fade_picture
	ldx <u_f
	cmp #FADE_HALF
	bcs @filled
	lda icon_bits,x
	bit icons_look
	beq @hole
	lda #.loword(icons)
	jsr icon_send
	bcs @hole			; no room: with the fade's next step
	ldx <u_f
	lda icon_bits,x
	trb icons_look
	bra @hole
@filled:
	lda icon_bits,x
	bit icons_look
	bne @hole
	lda #.loword(icons_filled)
	jsr icon_send
	bcs @same			; no room: the fade stays over it until its next step
	ldx <u_f
	lda icon_bits,x
	tsb icons_look
@hole:
	ldx <u_a
	lda #NOTHING
	sta f:MAP_AMMO,x
	sta f:MAP_AMMO + 2,x
	sta f:MAP_AMMO + UI_MAP_ROW,x
	sta f:MAP_AMMO + UI_MAP_ROW + 2,x
@same:
	inc <u_f
	inc <u_f
	bra @icon
@icons_done:
	rts

; fade_picture: which of its pictures the fade has in a column of the row that fade_row (fade.s) has worked out.
; In:      u_a = column of the map * 2, u_c = what the row gives.
; Out:     A = 0 (open) to 15 (closed).
; Changes: A, X.
fade_picture:
	lda <u_a
	and #.loword(~3)
	lsr				; two columns of the map are a cell of the fade
	clc
	adc fade_shape
	tax
	lda f:fade_columns,x
	clc
	adc <u_c
	bpl :+
	lda #0
:	cmp #16
	bcc :+
	lda #15
:	rts

; fade_behind: the fade behind the display's cells in a row of the map: its own cells where the display has nothing, and its colour in those that
; are not opaque.
; In:      A = row.
; Changes: A, X, Y, u_a, u_c, u_d, u_e, the row of the map (map_touch is the caller's).
.import flat_upper, flat_lower
.assert flat_lower - flat_upper = 16 * UI_MAP_ROW, lderror, "fade_behind"
fade_behind:
	pha
	lsr
	jsr fade_row			; u_c
	pla
	pha
	and #1				; the lower half of its cells
	beq :+
	lda #16 * UI_MAP_ROW
:
	sta <u_d
	pla
	xba
	lsr
	lsr
	sta <u_e			; the row's place in the map
	lda #DISPLAY_COL * 2
	sta <u_a
@cell:
	jsr fade_picture
	tay
	lda <u_a
	clc
	adc <u_e
	tax
	lda f:BWRAM + UI_MAP,x
	; Y = the fade's picture here, X = the place in the map
	cmp #NOTHING
	beq @fade
	cpy #FADE_HALF
	bcc @next
	ldy #FADED_CELLS * 2 - 2
:	cmp fade_open,y
	beq @fill
	dey
	dey
	bpl :-
	bra @next			; opaque
@fill:	lda icons_look			; their tiles have found no room, or the pause's words stand there
	and #ICONS_TILES
	beq @next
	lda fade_filled,y
	bra @put
@fade:
	tya
	xba				; * 64: a row of cells for each picture
	lsr
	lsr
	clc
	adc <u_d
	phx
	pha
	lda <u_a
	and #2
	clc
	adc 1,s
	tax
	pla
	lda f:flat_upper,x
	plx
@put:	sta f:BWRAM + UI_MAP,x
@next:
	inc <u_a
	inc <u_a
	lda <u_a
	cmp #DISPLAY_END * 2
	bne @cell
	rts

; send_bar: the five tiles of a bar.
; In:      X = where they are in bank $40, Y = tile number.
; Out:     carry set = refused.
; Changes: A, X. Queues.
send_bar:
	stx <up_src
	lda #^BWRAM
	sta <up_bank
	lda #BAR_TILES * 16
	sta <up_size
	tya
	asl
	asl
	asl
	adc #VRAM_BG3_CHR
	sta <up_dest
	lda #UP_VRAM
	jsl fupload
	rts

; Rows of the map, as long addresses. A column takes two bytes.
MAP_CLOCK	= BWRAM + UI_MAP + ROW_CLOCK * UI_MAP_ROW
MAP_AMMO	= BWRAM + UI_MAP + ROW_AMMO * UI_MAP_ROW
MAP_LEVEL	= BWRAM + UI_MAP + ROW_LEVEL * UI_MAP_ROW
MAP_HEALTH	= BWRAM + UI_MAP + ROW_HEALTH * UI_MAP_ROW
MAP_AIR		= BWRAM + UI_MAP + ROW_AIR * UI_MAP_ROW
MAP_BOSS	= BWRAM + UI_MAP + BOSS_ROW * UI_MAP_ROW

; draw_health: heart, number, bar. It and the level are away while the player blinks. The number is the shown health, which falls slowly.
; Changes: A, X, Y, u_a to u_f, u_ptr, seen_health, drawn_health, health_send, colour_last, colour_lost. Queues.
draw_health:
	lda status_shown
	beq :+
	lda hud_hurt			; the player blinks
	beq @there
:
	jmp @hide
@there:
	ldx p_hp_most
	lda p_hp
	ldy health_shown
	cpx seen_health
	bne @new
	cmp seen_health + 2
	bne @new
	cpy seen_health + 4
	bne @new
	rts
@new:
	stx seen_health
	sta seen_health + 2
	sty seen_health + 4
	jsr health_now
	jsr health_pixels
	sta drawn_health
	sta <u_c
	lda health_shown
	jsr health_pixels
	sta drawn_health + 2
	sta <u_d
	lda heart_tiles
	sta f:MAP_HEALTH + 2 * 2
	lda health_digit_tiles + 10 * 2
	sta f:MAP_HEALTH + 3 * 2
	; The number, two digits at most
	lda health_shown
	cmp #100
	bcc :+
	lda #99
:
	ldy #0
@tens:
	cmp #10
	bcc @ones
	sbc #10
	iny
	iny
	bra @tens
@ones:
	asl
	tax
	lda health_digit_tiles,x
	sta f:MAP_HEALTH + 4 * 2
	tya
	beq :+
	lda health_digit_tiles,y
	sta f:MAP_HEALTH + 3 * 2
:
	jsr health_bar
	inc health_send
	jsr lost_colour
	jsr health_outer
	lda #ROW_HEALTH
	jmp map_touch
@hide:
	lda #ROW_HEALTH
	ldx #seen_health

; hide_row: empty the status display's part of a row of the map, unless it is empty already.
; In:      A = row, X = address of its first word in seen: it becomes $FFFE, "empty".
; Changes: A, X, Y.
hide_row:
	tay
	lda #$FFFE			; what "empty" looks like there
	cmp a:0,x
	bne :+
	rts
:
	sta a:0,x
	phy
	tya
	xba
	lsr
	lsr
	tax
	lda #NOTHING
	.repeat 8, i
	sta f:BWRAM + UI_MAP + (2 + i) * 2,x
	.endrepeat
	pla
	jmp map_touch

; health_now: Out: A = his health; in the step of his death it is below 0, and the display shows 0 then. Changes nothing else.
health_now:
	lda p_hp
	bpl :+
	lda #0
:
	rts

; health_pixels: length of the health bar.
; In:      A = health. p_hp_most = what fills the bar.
; Out:     A = pixels, 0 to HEALTH_W - HEALTH_CUT.
; Changes: A, X, Y.
health_pixels:
	ldx p_hp_most
	ldy #HEALTH_W
	jsr fraction
	sec
	sbc #HEALTH_CUT
	bcs :+
	lda #0
:
	rts

; fraction: A * Y / X, rounded down. The divider takes 15 bits, so A * Y must be below 32768.
; Out:     as divide. Keeps X.
fraction:
	stz MCNT
	sta MA
	sty MB
	nop
	bra :+				; the product takes five cycles
:
	lda MR
	; fall through

; divide: A / X with the SA-1's divider.
; In:      A below 32768, X not 0.
; Out:     A = quotient, Y = remainder. The arithmetic unit is left on "multiply".
; Keeps:   X.
divide:
	ldy #1
	sty MCNT
	sta MA
	stx MB
	nop				; five cycles until it is there
	nop
	ldy MR_HIGH			; before the unit changes: the remainder may not outlast that
	lda MR
	stz MCNT			; the engine and Quote multiply without setting the unit: it is always left at 0 (src/engine/memory.inc)
	rts

; health_bar: build the five tiles, and their map entries, because the colours a tile may use depend on what is in it.
; In:      u_c = pixels of health, u_d = pixels of health still shown (not less).
; Changes: A, X, Y, u_a, u_b, u_e, u_ptr, UI_HEALTH, the row of the map, colour_last. Queues (palette 4's colour).
; The colours:
;   The first four are red, orange (lost health) and dark red (empty, and the upper line of the health). The last one has the shadow beside the bar, too, which
; makes four colours: empty it stands in the number's palette, and with only health or only lost health in palette 4, whose first colour changes with it. With
; both, and in the rooms where that palette is the water's, it goes without the shadow's five points.
health_bar:
	ldy #0				; tile * 2
@tile:
	lda <u_c
	jsr left_part
	sta <u_a			; health
	lda <u_d
	jsr left_part
	sta <u_b			; health and lost health
	eor <u_a
	sta <u_e			; lost health
	tyx
	cpx #(BAR_TILES - 1) * 2
	beq @last
@three:
	lda <u_b			; plane 0 = health and empty
	eor f:bar_width,x
	ora <u_a
	sta <u_b
	ora <u_a
	pha
	lda f:bar_width,x		; plane 1 = all but health
	eor <u_a
	xba
	ora <u_b
	sta <u_a
	lda f:bar_width,x		; the upper line: all but lost health is dark
	xba
	ora 1,s
	sta <u_b
	pla
	lda #(TILE_HEALTH | 5 << 10 | FRONT)
@rows:
	jsr bar_entry
	phy
	tya				; * 8
	asl
	asl
	asl
	tax
	lda #UI_HEALTH
	jsr bar_rows
	ply
	iny
	iny
	cpy #BAR_TILES * 2
	bne @tile
	rts
@last:
	lda <u_b
	beq @health			; empty: nobody has the orange any more, and the heart's lowest point gets its red back (heart_rim). In water colour_last is that already
	lda water_here
	bne @three
	lda <u_e
	beq @health
	lda <u_a
	bne @three
	lda #COLOUR_ORANGE
	bra :+
@health:
	lda #COLOUR_RED
:
	cmp colour_last
	beq :+
	sta colour_last
	jsr last_colour
	ldy #(BAR_TILES - 1) * 2
	tyx
:
	lda <u_b			; colour 1 = health, or lost health; 2 dark red, 3 the shadow
	beq @empty
	eor f:bar_width,x
	ora #1
	xba
	ora <u_b
	ora #1
	sta <u_a
	ldx <u_e
	bne :+
	lda #$FF01			; the upper line of health is dark
:
	sta <u_b
	ldx #(BAR_TILES - 1) * 2
	lda #(TILE_HEALTH | 4 << 10 | FRONT)
	bra @rows
@empty:
	lda #$FFFE			; dark red with its shadow
	sta <u_a
	sta <u_b
	lda #(TILE_HEALTH | 3 << 10 | FRONT)
	jmp @rows

; bar_entry: map entry of a tile of the health bar.
; In:      A = the entry of the bar's first tile, X = tile * 2.
; Keeps:   A, X, Y.
bar_entry:
	phx
	pha
	txa
	lsr
	clc
	adc 1,s
	sta f:MAP_HEALTH + 5 * 2,x
	pla
	plx
	rts

; bar_rows: the five inner rows of a bar tile. Rows 0, 6 and 7 are empty: other rows of the map stand there (ui.s, status_regions and lines_bars).
; In:      A = UI_HEALTH or UI_XP, X = offset in the bar, u_b = both planes of row 1, u_a = of rows 2 to 5.
; Changes: A, X, u_ptr.
bar_rows:
	stx <u_ptr
	clc
	adc <u_ptr
	tax
	lda #0
	sta f:BWRAM,x
	sta f:BWRAM + 12,x
	sta f:BWRAM + 14,x
	lda <u_b
	sta f:BWRAM + 2,x
	lda <u_a
	sta f:BWRAM + 4,x
	sta f:BWRAM + 6,x
	sta f:BWRAM + 8,x
	sta f:BWRAM + 10,x
	rts

; left_part: which pixels of a bar tile are filled, when the bar is filled from the left.
; In:      A = pixels of the whole bar, Y = tile * 2.
; Out:     A = byte, the leftmost pixel in bit 7.
; Changes: X, u_ptr. Keeps Y.
left_part:
	sty <u_ptr
	asl <u_ptr
	asl <u_ptr
	sec
	sbc <u_ptr
	bpl :+
	lda #0
:
	cmp #8
	bcc :+
	lda #8
:
	asl
	tax
	lda f:left_pixels,x
	tyx
	and f:bar_width,x
	rts
left_pixels:	.word $00, $80, $C0, $E0, $F0, $F8, $FC, $FE, $FF
bar_width:	.word $FF, $FF, $FF, $FF, $FE	; the last pixel is outside the bar

; ---------------------------------------------------------------- the bars' outer lines and colours
; A cell of this layer has three colours. The original's bars have more: a white edge and a brown shadow around red, orange and dark red. But their edges and
; shadows are whole lines, and which row of the map a line of the screen shows is ours to choose (ui.s, status_regions and lines_bars): the
; lines 0, 6 and 7 of the display's two bars, and the first line of the boss's red, come from three rows of their own, with other palettes. They
; are the prompts' rows: with a question or an item box the display is away.
MAP_LEVEL_RIM	= BWRAM + UI_MAP + ROW_LEVEL_RIM * UI_MAP_ROW
MAP_HEALTH_RIM	= BWRAM + UI_MAP + ROW_HEALTH_RIM * UI_MAP_ROW
MAP_BOSS_LINE	= BWRAM + UI_MAP + ROW_BOSS_LINE * UI_MAP_ROW

; own_rows: the display takes those rows when it, or a boss's bar, shows and no question and no item box has them; then all of it is drawn anew.
; Changes: A, X, rows_own (1 = not sent yet), seen_health, seen_xp, seen_boss, drawn_boss, the three rows of the map.
own_rows:
	lda rows_own
	bne @done
	lda prompt_on
	ora picture_on
	bne @done
	lda status_shown
	ora hud_boss_max
	beq @done
	jsl own_rows_again
	jsr map_touch
	inc
	jsr map_touch
	inc
	jmp map_touch
@done:	rts

.assert ROW_HEALTH_RIM = ROW_LEVEL_RIM + 1 .and ROW_BOSS_LINE = ROW_LEVEL_RIM + 2, error

; OUTER from, to: a cell of an outer row; u_f counts those that change. Changes A.
.macro OUTER from, to
	lda from
	cmp f:to
	beq :+
	sta f:to
	inc <u_f
:
.endmacro
; health_outer, level_outer: the outer lines of a bar, when the bar has been drawn.
; In:      level_outer: Y = the bar's cells: address of xp_rim or xp_max_rim.
; Changes: A, u_f; health_outer also Y. Both keep X.
health_outer:
	stz <u_f
	ldy #heart_rim			; its lowest red point needs palette 4 with the red in it
	lda colour_last
	ora water_here
	beq :+
	iny
	iny
:
	OUTER {a:0,y}, MAP_HEALTH_RIM + 2 * 2
	OUTER f:MAP_HEALTH + 3 * 2, MAP_HEALTH_RIM + 3 * 2
	OUTER f:MAP_HEALTH + 4 * 2, MAP_HEALTH_RIM + 4 * 2
	.repeat BAR_TILES, i
	OUTER a:health_rim + i * 2, MAP_HEALTH_RIM + (5 + i) * 2
	.endrepeat
	lda <u_f
	beq :+
	lda #ROW_HEALTH_RIM
	jmp map_touch
:	rts
level_outer:
	stz <u_f
	.repeat 3, i
	OUTER f:MAP_LEVEL + (2 + i) * 2, MAP_LEVEL_RIM + (2 + i) * 2
	.endrepeat
	.repeat BAR_TILES, i
	OUTER {a:i * 2,y}, MAP_LEVEL_RIM + (5 + i) * 2
	.endrepeat
	lda <u_f
	beq :+
	lda #ROW_LEVEL_RIM
	jmp map_touch
:	rts

; boss_line: the first line of the red is dark red. Every cell is that of the bar's middle row, but where it is red.
; In:      the middle row in the map, boss_edge.
; Changes: A, X. Keeps Y.
BOSS_FIRST	= TILE_BOSS | 7 << 10 | FRONT		; the first tile that boss_build makes
BOSS_FIRST_LINE	= TILE_BOSS + 3 | 5 << 10 | FRONT
boss_line:
	lda rows_own
	bne :+
	rts
:
	.repeat UI_MAP_ROW / 2, i
	lda f:MAP_BOSS + UI_MAP_ROW + i * 2
	sta f:MAP_BOSS_LINE + i * 2
	.endrepeat
	; from the left: red cells, then at most one that ends in it. There the red is over, but under a fade, which may have written over some
	ldx #BOSS_COL * 2
@cell:
	lda f:MAP_BOSS_LINE,x
	cmp #BOSS_RED
	bne @other
	lda #BOSS_DARK
@put:	sta f:MAP_BOSS_LINE,x
@next:	inx
	inx
	cpx #(BOSS_COL + BOSS_COLS) * 2
	bcc @cell
@done:	lda #ROW_BOSS_LINE
	jmp map_touch
@other:
	cmp #BOSS_FIRST
	bne :+
	lda boss_edge
	beq @done
	lda #BOSS_FIRST_LINE
	bra @put
:	lda fade_state			; under a fade there may be more red behind its cells
	bne @next
	bra @done

; lost_colour: with a boss's bar the red mark of AIR has the bars' palette and white in it, and the bars never need their orange at the same time, unless health is being lost: then he
; sees that. So palette 5's second colour is white or orange.
; Changes: A, X, Y, colour_lost. Queues when it is another one than before.
lost_colour:
	lda seen_air
	beq @orange
	bit #AIR_OWN
	bne @orange
	lda health_shown
	cmp p_hp
	bne @orange
	lda hud_boss_max
	beq @white
	lda boss_shown
	cmp hud_boss
	bne @orange
@white:
	lda #COLOUR_WHITE
	bra :+
@orange:
	lda #COLOUR_ORANGE
:
	cmp colour_lost
	bne :+
	rts
:
	sta colour_lost
	ldx #5 * 4 + 2
	bra bar_colour
; last_colour: palette 4's first colour, that of the health bar's last tile. In: A = COLOUR_.... Out, changes: as bar_colour.
last_colour:
	ldx #4 * 4 + 1
; bar_colour: colour X of layer 3 becomes the one at A in bar_colours.
; colours_send: the same with any colours of that bank. In: A = address, X = number of the first colour, Y = bytes.
; When there is no room for them, palettes_lost asks for all palettes of question and frame, and own_colours sends them in a later frame.
; Out:     carry set = refused.
; Changes: A, X, Y (bar_colour only), palettes_lost. Queues.
bar_colour:
	clc
	adc #.loword(bar_colours)
	ldy #2
colours_send:	; In: A = where, X = number, Y = bytes
	sta <up_src
	stx <up_dest
	sty <up_size
	lda #^bar_colours
	sta <up_bank
	.assert .bankbyte(bar_colours) = .bankbyte(ui_palettes), lderror, "colours_send"
	lda #UP_CGRAM
	jsl fupload
	bcc :+
	lda #QUESTION_COLOURS | FRAME_COLOURS
	tsb palettes_lost		; carry stays: refused
:	rts

; air_palette: does the red mark of AIR have a palette of its own? Without a boss's bar palette 7 is free, and the mark's colours are sent into it.
; Out:     A = AIR_OWN, or 0: it shares the bars' palette (also when the packet has had no room).
; Changes: A, Y, palettes_lost. Keeps X. Queues.
.import air_colours
air_palette:
	lda hud_boss_max
	bne @shared
	lda palettes_lost
	bit #AIR_COLOURS
	bne @own
	phx
	lda #.loword(air_colours)
	ldx #7 * 4 + 1
	ldy #6
	jsr colours_send
	plx
	bcs @shared
	lda #AIR_COLOURS
	tsb palettes_lost
@own:
	lda #AIR_OWN
	rts
@shared:
	lda #0
	rts

; air_gives: palette 7 has the colours of the boss's bar again.
; Out:     carry set = refused: palettes_lost still says that the mark has it.
; Changes: A, X, Y, palettes_lost. Queues.
.export air_gives
air_gives:
	lda #AIR_COLOURS
	trb palettes_lost
	lda #.loword(ui_palettes) + (7 * 4 + 1) * 2
	ldx #7 * 4 + 1
	ldy #6
	jsr colours_send
	bcc :+
	lda #AIR_COLOURS
	tsb palettes_lost
:	rts

; own_colours: a question has had palettes 3 and 5 for its edge and its hand, the teeth in a fade 3 and 4, the text box 2 for its darker teeth: they come back when the display or
; the boss's bar shows and nobody has them any more.
; Changes: A, X, Y, palettes_lost, colour_lost. Queues.
own_colours:
	lda palettes_lost
	bne :+
@none:	rts
:
	bit #AIR_COLOURS
	beq :+
	lda #AIR_LENT			; the pause's options have gone
	trb palettes_lost
	lda hud_boss_max
	ora box_on
	beq :+
	jsr air_gives
:
	lda palettes_lost
	bit #QUESTION_COLOURS | FRAME_COLOURS
	beq @none
	lda prompt_on
	ora picture_on
	bne @none
	lda box_on
	beq :+
	lda teeth_on
	bne @none
:
	; nobody has them any more. Does somebody need them?
	lda status_shown
	ora hud_boss_max
	beq @none
	lda palettes_lost
	bit #QUESTION_COLOURS
	beq @frame
	lda #QUESTION_COLOURS
	trb palettes_lost
	lda #COLOUR_ORANGE
	sta colour_lost
	ldx #3 * 4 + 1
	lda water_here
	bne @water
	lda #.loword(ui_palettes) + (3 * 4 + 1) * 2
	ldy #(4 + 4 + 3) * 2
	jsr colours_send
	lda colour_last
	jsr last_colour
	bra @lost
@water:	; palette 4 is the Core's
	lda #.loword(ui_palettes) + (3 * 4 + 1) * 2
	ldy #6
	jsr colours_send
	lda #.loword(ui_palettes) + (5 * 4 + 1) * 2
	ldx #5 * 4 + 1
	ldy #6
	jsr colours_send
@lost:
	jsr lost_colour
@frame:
	lda box_on			; the box still stands, with a boss's bar
	beq :+
	lda box_border
	bne @done
:
	lda palettes_lost
	and #FRAME_COLOURS
	beq @done
	trb palettes_lost
	lda #.loword(ui_palettes) + (2 * 4 + 1) * 2
	ldx #2 * 4 + 1
	ldy #6
	jmp colours_send
@done:	rts

; draw_xp: level and experience bar of the current weapon. "MAX" when the last level is full.
; Changes: A, X, Y, u_a, u_b, u_c, u_f, u_ptr, seen_xp, drawn_xp, xp_send.
draw_xp:
	lda status_shown
	beq :+
	lda hud_hurt
	beq @there
:
	lda #ROW_LEVEL
	ldx #seen_xp
	jmp hide_row
@there:
	; the level, with the flash in bit 8 and up: one word to compare
	lda hud_weapon
	asl
	tax
	lda xp_white
	xba
	ora hud_level,x
	ldx hud_max_xp
	ldy hud_xp
	cmp seen_xp
	bne @new
	cpy seen_xp + 2
	bne @new
	cpx seen_xp + 4
	bne @new
	rts
@new:
	sta seen_xp
	sty seen_xp + 2
	stx seen_xp + 4
	and #$00FF
	pha
	cpx #0
	bne @part
	cmp #LEVEL_MAX			; the Blade's last level needs no experience: "MAX", as the original has it. The others are no weapon at all
	lda #0
	bcc :+
	lda #XP_W
	bra :+
@part:
	tya
	ldy #XP_W
	jsr fraction
:
	sta drawn_xp
	sta <u_c
	lda level_tiles
	sta f:MAP_LEVEL + 2 * 2
	lda level_tiles + 2
	sta f:MAP_LEVEL + 3 * 2
	lda 1,s
	asl
	tax
	lda digit_tiles,x
	sta f:MAP_LEVEL + 4 * 2
	pla
	cmp #LEVEL_MAX
	bne @bar
	lda <u_c
	cmp #XP_W
	bne @bar
	lda xp_white			; the flash covers MAX, too: the white bar for its steps
	bne @bar
	ldx #BAR_TILES * 2 - 2
:
	lda xp_max_tiles,x
	sta f:MAP_LEVEL + 5 * 2,x
	dex
	dex
	bpl :-
	ldy #xp_max_rim
	bra @touch
@bar:
	ldy #0
@tile:
	lda <u_c
	jsr left_part
	sta <u_a
	tyx
	tya
	lsr
	adc #TILE_XP | 2 << 10 | FRONT
	sta f:MAP_LEVEL + 5 * 2,x
	lda f:bar_width,x		; colour 2 brown = empty, and the upper line; white while the bar flashes
	xba
	sta <u_b
	lda xp_white
	beq :+
	lda f:MAP_LEVEL + 5 * 2,x
	and #.loword(~(7 << 10))	; palette 0
	sta f:MAP_LEVEL + 5 * 2,x
	lda <u_b
	bra @rows
:
	lda <u_a			; colour 1 orange = experience
	eor f:bar_width,x
	xba
	ora <u_a
@rows:
	cpy #(BAR_TILES - 1) * 2
	bne :+
	ora #$0101			; colour 3: the shadow behind the bar
	sta <u_a
	lda <u_b
	ora #$0101
	sta <u_b
	bra @built
:
	sta <u_a
@built:
	phy
	tya
	asl
	asl
	asl
	tax
	lda #UI_XP
	jsr bar_rows
	ply
	iny
	iny
	cpy #BAR_TILES * 2
	bne @tile
	inc xp_send
	ldy #xp_rim
@touch:
	jsr level_outer
	lda #ROW_LEVEL
	jmp map_touch

; draw_ammo: ammunition now and at most, of the current weapon, or the sign for one that needs none. Two rows.
; Changes: A, X, Y, u_a, u_b, u_c, seen_ammo; when an icon stands over the digits also what ammo_cut changes.
draw_ammo:
	lda status_shown
	bne :+
	lda #ROW_AMMO + 1
	ldx #seen_ammo
	jsr hide_row
	lda #ROW_AMMO
	ldx #seen_ammo + 2
	jmp hide_row
:
	; The first steps of a change to the next weapon have its icon over the numbers (ammo_cut), if no box needs the tiles for that
	ldy hud_hurt
	lda box_on
	ora fade_state
	bne @looks
	lda hud_weapons
	cmp #2
	bcc @looks
	lda status_slide
	cmp #COVERED_FROM
	bcc @looks
	cmp #SLIDE_START + 1
	bcs @looks
	jsr words_there
	bcs @looks
	tya
	ora #COVERED
	tay
@looks:	; Y = the blinking, and COVERED: what the numbers look like
	sty <u_c
	lda hud_weapon
	asl
	tax
	ldy hud_max_ammo,x
	lda hud_ammo,x
	ldx <u_c
	cpy seen_ammo
	bne @new
	cmp seen_ammo + 2
	bne @new
	cpx seen_ammo + 4
	bne @new
	rts
@new:
	sty seen_ammo
	sta seen_ammo + 2
	stx seen_ammo + 4
	lda #NOTHING
	sta f:MAP_AMMO + 6 * 2
	sta f:MAP_AMMO + 7 * 2
	lda seen_ammo
	beq @none
	; below the most, above what he has
	ldx #.loword(MAP_AMMO + UI_MAP_ROW + 6 * 2)
	jsr number
	lda seen_ammo + 2
	ldx #.loword(MAP_AMMO + 6 * 2)
	jsr number
	bra @slash
@none:
	ldx #2
:
	lda no_ammo_tiles,x
	sta f:MAP_AMMO + 8 * 2,x
	sta f:MAP_AMMO + UI_MAP_ROW + 8 * 2,x
	dex
	dex
	bpl :-
	lda #NOTHING
	sta f:MAP_AMMO + UI_MAP_ROW + 7 * 2
@slash:	; it blinks when the player does
	lda hud_hurt
	beq :+
	lda #NOTHING
	bra @put
:
	lda digit_tiles + SLASH
@put:
	sta f:MAP_AMMO + UI_MAP_ROW + 6 * 2
	bit seen_ammo + 4
	bvc :+
	jsr ammo_cut
:
	lda #ROW_AMMO
	jsr map_touch
	inc
	jmp map_touch
.assert COVERED = $4000, error, "bit and bvc"

; words_there: Out: carry set = the pause's window stands there, or comes with this picture. Its words take the tiles from TILE_FREE on, which nobody has who stands still
; (pause.s); who moves for a moment (TILE_QUESTION) lets go of them and takes them back in the frame in which the window goes. Over a list or the map it stands until that is there again.
; Changes A.
.export words_there
words_there:
	lda f:pause_state
	beq @no
	cmp #PAUSE_AWAY
	bcc @yes
	lda f:pause_screen
	beq @no
@yes:	sec
	rts
@no:	clc
	rts

; ammo_cut: the original draws the icons of the weapons last. A change to the next weapon begins with its icon on the place of the last two digits, and both move together,
; until it jumps to the left. Layer 3 is in front of all sprites, so those four cells get tiles without the points that the icon covers, in the place of the question's
; tiles: it is sent with each question. When the packet has no room: once more in the next frame.
; In:      the numbers in the map, hud_weapon.
; Changes: A, X, Y, u_a, those four cells of the map; without room seen_ammo, so that draw_ammo asks again. Queues.
CUT_TILES	= TILE_QUESTION
CUT_CELLS	= MAP_AMMO + 8 * 2
ammo_cut:
	lda <up_next			; a place in the list of jobs, too: the cells below would name tiles that never came
	cmp <up_end
	bcs @later
	lda <up_left
	cmp #4 * 16 + JOB_COST + 2 * UI_MAP_ROW + VRAM_COST
	bcc @later
	lda #4 * 16
	jsl farena_take
	bcc @there
@later:
	lda #COVERED
	trb seen_ammo + 4
	rts
@there:
	stx <u_a
	txy
	; The four tiles as they are, those of the upper row first
	.repeat 4, i
	lda f:CUT_CELLS + (i & 1) * 2 + (i / 2) * UI_MAP_ROW
	pha
	and #$FC00
	ora #CUT_TILES + i
	sta f:CUT_CELLS + (i & 1) * 2 + (i / 2) * UI_MAP_ROW
	pla
	and #$03FF
	asl
	asl
	asl
	asl
	clc
	adc #.loword(ui_tiles)
	tax
	phb
	lda #16 - 1
	mvn #^ui_tiles, #^BWRAM
	plb
	.endrepeat
	; The icon stands a point to the right and below: what stays of each line but the first is in icon_covers. 42 cycles for each
	lda hud_weapon
	asl
	tax
	lda hud_icon,x
	xba
	lsr
	lsr				; 64 bytes for each icon
	tax
	ldy <u_a
	phb
	pea ^BWRAM * $0101
	plb
	plb
	.repeat 15, i
	.repeat 2, t			; the left tile, the right one. The lower ones come behind both
	lda f:icon_covers + 4 * (i + 1) + 2 * t,x
	and a:2 * ((i + 1) & 7) + 32 * ((i + 1) / 8) + 16 * t,y
	sta a:2 * ((i + 1) & 7) + 32 * ((i + 1) / 8) + 16 * t,y
	.endrepeat
	.endrepeat
	plb
	lda <u_a
	sta <up_src
	lda #^BWRAM
	sta <up_bank
	lda #4 * 16
	sta <up_size
	lda #VRAM_BG3_CHR + CUT_TILES * 8
	sta <up_dest
	lda #UP_VRAM
	jsl fupload
	rts

; number: a number in four places of the map, zeroes in front left out.
; In:      A = number, 0 to 9999, X = offset of the first place in bank $40.
; Changes: A, X, Y, u_a, u_b.
; Cost:    below 100, as nearly all are, 160 to 270 cycles; else about 850.
number:
	cmp #100
	bcs @long
	sta <u_a
	lda #NOTHING
	sta f:BWRAM,x
	sta f:BWRAM + 2,x
	tay				; NOTHING: there are no tens
	lda <u_a
	cmp #10
	bcc @ones
	ldy #0
:	iny				; a digit's tile is a word
	iny
	sbc #10				; carry is set
	cmp #10
	bcs :-
	pha
	lda digit_tiles,y
	tay
	pla
@ones:	sta <u_a
	tya
	sta f:BWRAM + 4,x
	lda <u_a
	asl
	tay
	lda digit_tiles,y
	sta f:BWRAM + 6,x
	rts
@long:
	stz <u_b			; not 0: a digit has been written
	ldy #0
@place:
	stz <u_a
:
	cmp number_places,y
	bcc :+
	sbc number_places,y
	inc <u_a
	inc <u_a
	bra :-
:
	pha
	lda <u_a
	tsb <u_b
	cpy #6				; the last place is always written
	beq @digit
	lda <u_b
	bne @digit
	lda #NOTHING
	bra @put
@digit:
	phx
	ldx <u_a
	lda digit_tiles,x
	plx
@put:
	sta f:BWRAM,x
	inx
	inx
	pla
	iny
	iny
	cpy #8
	bne @place
	rts
.segment "RODATA"
number_places:	.word 1000, 100, 10, 1
.segment UI_CODE

AIR_COL		= 11
AIR_PART	= 12			; a hundredth of the air: 10 of the original's steps
AIR_PERIOD	= 36			; the mark before the number is away while the remainder is below AIR_RED: in 11 of the original's 30 steps
AIR_RED		= 14

; draw_air: "AIR" and what is left of it, in the middle of the screen.
; Changes: A, X, Y, u_a, u_b, u_f, seen_air, colour_lost, palettes_lost. Queues (colours).
draw_air:
	lda status_shown
	beq :+
	lda p_air_shown
	bne @shown
:
	lda seen_air
	beq :+
	jmp @hide
:
	rts
@shown:
	stz <u_f
	lda p_air			; below 0 when he is under water without air and no script ends it (flag 4000 outside of the Core's room):
	bpl @above			; the original shows it as 0, and the divider of a real chip rounds what is below 0 another way
	lda #0
@above:
	; the number, on the stack until its place is reached. Then what the mark looks like: seen_air = 1 or 2, + AIR_OWN
	ldx #AIR_PART
	jsr divide
	pha
	lda p_air
	bpl @above_too
	lda #0
@above_too:
	ldx #AIR_PERIOD
	jsr divide
	cpy #AIR_RED			; the remainder
	lda #0
	rol
	eor #1
	inc				; 1 = with the red mark, 2 = without
	tax
	jsr air_palette
	stx <u_a
	ora <u_a
	SEEN seen_air
	jsr lost_colour
	lda p_air_shown			; the number blinks: away in 2 of 6 of the original's steps, 5 of which are 6 frames
	asl
	asl
	adc p_air_shown
	ldx #6 * 6
	jsr divide
	pla
	cpy #4 * 6			; the remainder
	bcc :+
	lda #$FFFD
:
	SEEN seen_air + 2
	lda <u_f
	beq @done
	ldy #air_tiles_0
	lda seen_air
	lsr
	bcs :+
	ldy #air_tiles_1
:
	ldx #0
:
	lda a:0,y
	sta f:MAP_AIR + AIR_COL * 2,x
	iny
	iny
	inx
	inx
	cpx #8
	bne :-
	lda seen_air
	bit #AIR_OWN
	beq :+
	lda f:MAP_AIR + AIR_COL * 2
	eor #(5 ^ 7) << 10
	sta f:MAP_AIR + AIR_COL * 2
:
	; the number, or nothing while it blinks ($FFFD)
	lda seen_air + 2
	bmi :+
	ldx #.loword(MAP_AIR + (AIR_COL + 4) * 2)
	jsr number
	bra @touch
:
	lda #NOTHING
	bra @no_number
@hide:
	stz seen_air
	jsr lost_colour
	lda fade_drawn			; the fade has just written this row: bare cells would be a hole in it
	bne @done
	ldx #6
	lda #NOTHING
:
	sta f:MAP_AIR + AIR_COL * 2,x
	dex
	dex
	bpl :-
@no_number:
	ldx #6
:
	sta f:MAP_AIR + (AIR_COL + 4) * 2,x
	dex
	dex
	bpl :-
@touch:
	lda #ROW_AIR
	jmp map_touch
@done:
	rts

; draw_boss: the boss bar at the bottom: three rows, the outer two always the same. Its middle row is made in a buffer (UI_BOSS_ROW), because the fade
; may cover some of its cells.
; Changes: A, X, Y, u_a to u_g, u_ptr, seen_boss, drawn_boss, boss_edge, boss_send, hud_boss, hud_boss_max, fade_redraw. Queues.
draw_boss:
	jsr has_boss
	bcs :+
	jmp @hidden
:
	stz <u_f
	ldx hud_boss_max
	ldy boss_shown
	cpx seen_boss
	bne @new
	cmp seen_boss + 2
	bne @new
	cpy seen_boss + 4
	bne @new
	lda fade_state
	beq :+
	jmp @faded
:	jmp @send
@new:
	stx seen_boss
	sta seen_boss + 2
	sty seen_boss + 4
	; From here on u_f counts what differs in pixels: a small loss often gives the same bar
	jsr boss_pixels
	sta <u_c
	lda drawn_boss			; was it there? (a length is never this big)
	pha
	lda <u_c
	SEEN drawn_boss
	lda boss_shown
	jsr boss_pixels
	SEEN drawn_boss + 2
	sta <u_d
	lda 1,s
	cmp #BOSS_W + 1
	bcc :+
	jsr boss_frame
:
	lda <u_f
	beq :+
	jsr boss_bar
	inc <u_f			; it counted tiles there
:
	plx
	stx <u_e
	; u_e = the length before, or more than BOSS_W: the bar was not there
	lda fade_state
	bne @faded
	lda <u_f
	beq @send
	ldx <u_e
	cpx #BOSS_W + 1
	bcc :+
	jsr boss_edges
:
	ldx #BOSS_COLS * 2 - 2
	ldy #0				; tiles that change. Often it is only what the last ones look like (boss_build): then the row is not sent again
@tile:
	lda f:BWRAM + UI_BOSS_ROW + BOSS_COL * 2,x
	cmp f:MAP_BOSS + UI_MAP_ROW + BOSS_COL * 2,x
	beq :+
	sta f:MAP_BOSS + UI_MAP_ROW + BOSS_COL * 2,x
	iny
:
	dex
	dex
	bpl @tile
	tya
	beq @same
	lda #BOSS_ROW + 1
	jsr map_touch
@line:
	jsr boss_line
	bra @send
@same:	; the first line of the red hangs on more than the row's entries
	lda <u_e
	cmp #BOSS_W + 1
	bcs @line
	lda boss_edge
	eor <u_g
	beq @send
	bra @line
@faded:
	lda <u_f
	ora fade_drawn
	beq @send
	jsr boss_under_fade
	jsr boss_line
@send:
	lda boss_send
	beq :+
	jmp send_boss
:
	rts
@hidden:
	lda #$FFFE
	cmp seen_boss
	beq @done
	sta seen_boss
	sta drawn_boss
	lda fade_state
	beq :+
	inc fade_redraw			; the fade fills the gap in the next frame
	rts
:
	ldx #3 * UI_MAP_ROW - 2
	lda #NOTHING
:
	sta f:MAP_BOSS,x
	dex
	dex
	bpl :-
	jmp boss_touch
@done:
	rts

; boss_pixels: length of the bar for A health: A * 198 / most, rounded down as in the original. The product would be too big for
; the divider, so it is done in two parts, and the remainder of the first goes into the second. Exact up to 1820 health; no
; boss has more than 1200.
; In:      A = health. Out: A = pixels, 0 to BOSS_W.
; Changes: A, X, Y, u_a, u_b.
BOSS_PART_1	= 11
BOSS_PART_2	= 18
	.assert BOSS_PART_1 * BOSS_PART_2 = BOSS_W, error
boss_pixels:
	ldx hud_boss_max
	ldy #BOSS_PART_1
	jsr fraction
	pha
	tya				; the remainder
	ldy #BOSS_PART_2
	jsr fraction
	sta <u_a
	pla
	.assert BOSS_PART_2 = 18, error
	asl
	sta <u_b
	asl
	asl
	asl
	adc <u_b
	adc <u_a
	rts

; boss_frame: the middle row of the frame into its buffer. Changes A, X, u_f (one more).
boss_frame:
	ldx #UI_MAP_ROW - 2
:
	lda boss_rows + UI_MAP_ROW,x
	sta f:BWRAM + UI_BOSS_ROW,x
	dex
	dex
	bpl :-
	inc <u_f
	rts

; boss_edges: the whole frame into the map. Changes A, X.
boss_edges:
	ldx #3 * UI_MAP_ROW - 2
:
	lda boss_rows,x
	sta f:MAP_BOSS,x
	dex
	dex
	bpl :-
	jmp boss_touch

; boss_under_fade: the original draws the bar first and the fade over it. A cell of our map shows only one of them: the bar,
; until the fade covers half of the cell.
; In:      the fade in the map (fade_draw), the bar's middle row in UI_BOSS_ROW.
; Changes: A, X, Y, u_c and u_d (what the fade's two rows give), u_ptr.
.macro COPY_ENTRY from, to
	lda from,x
	cmp #NOTHING
	beq :+
	sta f:to,x
:
.endmacro
boss_under_fade:
	lda #.loword(fade_columns)
	clc
	adc fade_shape
	sta <u_ptr
	lda #^fade_columns
	sta <u_ptr + 2
	lda #BOSS_ROW / 2
	jsr fade_row
	lda <u_c
	sta <u_d
	lda #BOSS_ROW / 2 + 1
	jsr fade_row
	.assert BOSS_ROW .mod 2 = 1, error	; the bar's first row is the lower half of its cells
	ldx #0				; column of the map * 2
	ldy #0				; column of the cells * 2
@cell:
	lda [<u_ptr],y
	clc
	adc <u_d
	bmi :+
	cmp #FADE_HALF
	bcs @lower
:
	COPY_ENTRY boss_rows, MAP_BOSS
	COPY_ENTRY boss_rows + 2, MAP_BOSS + 2
@lower:
	lda [<u_ptr],y
	clc
	adc <u_c
	bmi :+
	cmp #FADE_HALF
	bcs @covered
:
	COPY_ENTRY f:BWRAM + UI_BOSS_ROW, MAP_BOSS + UI_MAP_ROW
	COPY_ENTRY f:BWRAM + UI_BOSS_ROW + 2, MAP_BOSS + UI_MAP_ROW + 2
	COPY_ENTRY boss_rows + 2 * UI_MAP_ROW, MAP_BOSS + 2 * UI_MAP_ROW
	COPY_ENTRY boss_rows + 2 * UI_MAP_ROW + 2, MAP_BOSS + 2 * UI_MAP_ROW + 2
@covered:
	iny
	iny
	inx
	inx
	inx
	inx
	cpx #UI_MAP_ROW
	bne @cell
	jmp boss_touch

; boss_bar: map entries of the bar, into the buffer: red ones, orange ones, empty ones, and where one of them ends inside a tile, that tile is built.
; In:      u_c = pixels of health, u_d = pixels still shown.
; Out:     u_g = boss_edge as it was before.
; Changes: A, X, Y, u_a, u_b, u_e, u_f (tiles built), u_ptr, boss_edge, boss_send.
; Cost:    1,300 cycles.
.macro BOSS_TILES length, entry		; X = tile * 2, up to the last whole one of `length` pixels: u_e
	.local @more, @done
	lda <length
	lsr
	lsr
	and #$FFFE
	sta <u_e
	lda #entry
	bra @done
@more:	sta f:BWRAM + UI_BOSS_ROW + BOSS_COL * 2,x
	inx
	inx
@done:	cpx <u_e
	bcc @more
.endmacro
boss_bar:
	stz <u_f			; tiles built
	lda boss_edge
	sta <u_g			; ... as it was, for draw_boss
	stz boss_edge
	ldx #0
	BOSS_TILES u_c, BOSS_RED
	lda <u_c
	and #7
	beq :+
	jsr boss_build
:	BOSS_TILES u_d, BOSS_ORANGE
	cpx <u_e
	bne :+				; less than the red: it has ended there
	lda <u_d
	and #7
	beq :+
	jsr boss_build
:	lda #BOSS_EMPTY
	bra @test
@empty:	sta f:BWRAM + UI_BOSS_ROW + BOSS_COL * 2,x
	inx
	inx
@test:	cpx #BOSS_COLS * 2
	bcc @empty
	lda #1
	sta boss_send
	rts
; boss_build: tile X / 2 with both ends: colour 1 = the box, 2 = orange, 3 = red.
; In:      X = tile * 2, u_c, u_d as boss_bar, u_f = tiles built before it.
; Out:     X + 2, u_f + 1.
; Changes: A, Y, u_a, u_b, u_ptr, boss_edge. Keeps u_e.
boss_build:
	txy
	lda <u_c
	jsr boss_part
	sta <u_a
	lda <u_d
	jsr boss_part
	sta <u_b
	cmp #$00FF
	bne :+
	lda <u_f			; the first one, red and orange all over: once more without the box's colour, for the red's first line (boss_line)
	bne :+
	inc boss_edge
	lda <u_a
	ora #$FF00
	.repeat 8, i
	sta f:BWRAM + UI_BOSS + 3 * 16 + i * 2
	.endrepeat
:	lda <u_b
	eor <u_a
	eor #$00FF			; plane 0: all but orange
	sta <u_a
	lda <u_b			; plane 1: red and orange
	xba
	ora <u_a
	pha
	lda <u_f
	asl
	asl
	asl
	asl
	tax
	lda #$00FF
	sta f:BWRAM + UI_BOSS,x
	sta f:BWRAM + UI_BOSS + 12,x
	sta f:BWRAM + UI_BOSS + 14,x
	pla
	.repeat 5, i
	sta f:BWRAM + UI_BOSS + 2 + i * 2,x
	.endrepeat
	lda <u_f
	inc <u_f
	clc
	adc #TILE_BOSS | 7 << 10 | FRONT
	tyx
	sta f:BWRAM + UI_BOSS_ROW + BOSS_COL * 2,x
	inx
	inx
	rts

; send_boss: the built tiles of the boss's bar. boss_send stays set when they are refused. Changes A, X. Queues.
send_boss:
	lda #UI_BOSS
	sta <up_src
	lda #^BWRAM
	sta <up_bank
	lda #BOSS_TILES_BUILT * 16
	sta <up_size
	lda #VRAM_BG3_CHR + TILE_BOSS * 8
	sta <up_dest
	lda #UP_VRAM
	jsl fupload
	bcs :+
	stz boss_send
:
	rts

; boss_touch: the bar's three rows of the map have changed. Changes A.
boss_touch:
	lda #BOSS_ROW
	jsr map_touch
	inc
	jsr map_touch
	inc
	jmp map_touch

; boss_part: like left_part, for a bar without an end pixel.
; In:      A = pixels of the whole bar, Y = tile * 2. Out: A = byte. Changes X, u_ptr. Keeps Y.
boss_part:
	sty <u_ptr
	asl <u_ptr
	asl <u_ptr
	sec
	sbc <u_ptr
	bpl :+
	lda #0
:
	cmp #8
	bcc :+
	lda #8
:
	asl
	tax
	lda f:left_pixels,x
	rts

; draw_clock: the Nikumaru counter: minutes, seconds, tenths, each point where the original has it. From the last digit of the minutes on it does not fit the
; grid of tiles: five tiles have a ready picture for every number they can show, and only those that change are sent.
; Films and the title draw it, too (film.s, title.s).
; Changes: A, X, Y, u_c, u_f, u_g, clock_cells, seen_clock, fade_redraw. Queues.
draw_clock:
	lda hud_clock_on
	bne :+
	lda #$FFFE
	cmp seen_clock
	bne @hide_near
	rts
@hide_near:
	jmp @hide
:
	stz <u_f			; not 0: map entries
	stz <u_g			; the tiles: a bit for each
	lda fade_drawn
	beq :+
	inc <u_f
	lda #%11111
	sta <u_g
:
	lda #CLOCK_PICTURE		; while the counter stands it shows the first picture
	ldx hud_locked
	bne :+
	ldx clock_blink
	cpx #CLOCK_FIRST
	bcs :+
	inc
:
	SEEN seen_clock
	lda hud_minutes
	cmp seen_clock + 6
	beq :+
	sta seen_clock + 6
	inc <u_f
	lda #%00001
	tsb <u_g
:
	lda hud_seconds
	cmp seen_clock + 4
	beq :+
	sta seen_clock + 4
	lda #%01110
	tsb <u_g
:
	lda hud_tenths
	cmp seen_clock + 2
	beq :+
	sta seen_clock + 2
	lda #%10000
	tsb <u_g
:
	lda <u_f
	ora <u_g
	bne :+
	rts
:
	; First each cell's place in clock_open (clock_cells), then the map entries from that
	.repeat CLOCK_COLS - CLOCK_FIXED, i
	stz <clock_cells + (CLOCK_FIXED + i) * 2
	.endrepeat
	lda <u_f
	bne :+
	jmp clock_send
:
	; What stands in the cells of the grid
	lda seen_clock
	asl
	sta <clock_cells
	lda #CLOCK_NOTHING * 2
	sta <clock_cells + 1 * 2
	sta <clock_cells + 2 * 2
	lda hud_minutes
	jsr digits
	cpx #0
	beq @grid
	stx <clock_cells + 2 * 2
	cpx #10 * 2
	bne @grid
	stz <clock_cells + 2 * 2		; 100 minutes
	lda #1 * 2
	sta <clock_cells + 1 * 2
@grid:
	ldx #CLOCK_COLS * 2 - 2
	lda fade_state
	bne @faded
	; the counter's own tiles, whose entries never change; then those on the grid
@own:
	txa
	lsr				; clears carry
	adc #(TILE_CLOCK - CLOCK_FIXED) | FRONT
	sta f:MAP_CLOCK + CLOCK_COL * 2,x
	dex
	dex
	cpx #CLOCK_FIXED * 2
	bcs @own
@cell:
	ldy <clock_cells,x
	lda clock_open,y
	sta f:MAP_CLOCK + CLOCK_COL * 2,x
	dex
	dex
	bpl @cell
@touch:
	lda #ROW_CLOCK
	jsr map_touch
	jmp clock_send

@faded:	; the original draws it over the fade: where that covers more than half of a cell, the digits get its colour behind them
	lda #ROW_CLOCK / 2
	jsr fade_row
@cell_faded:
	ldy <clock_cells,x
	cpy #CLOCK_NOTHING * 2
	beq @next
	phx
	txa
	lsr				; two columns of the map are a cell of the fade
	adc #CLOCK_COL			; carry is clear
	and #$FFFE
	adc fade_shape
	tax
	lda f:fade_columns,x
	plx
	clc
	adc <u_c
	bmi @open
	cmp #FADE_HALF
	bcc @open
	cpx #CLOCK_FIXED * 2
	bcs @own_filled
	lda clock_filled,y
	bra @put
@own_filled:
	lda #CLOCK_FILLED
	sta <clock_cells,x
	txa
	lsr
	clc
	adc #(TILE_CLOCK - CLOCK_FIXED) | 6 << 10 | FRONT
	bra @put
@open:
	cpx #CLOCK_FIXED * 2
	bcs @own_open
	lda clock_open,y
	bra @put
@own_open:
	txa
	lsr
	clc
	adc #(TILE_CLOCK - CLOCK_FIXED) | FRONT
@put:
	sta f:MAP_CLOCK + CLOCK_COL * 2,x
@next:
	dex
	dex
	bpl @cell_faded
	bra @touch

@hide:
	sta seen_clock
	lda fade_state
	beq :+
	inc fade_redraw			; the fade fills the gap in the next frame
	rts
:
	ldx #CLOCK_COLS * 2 - 2
	lda #NOTHING
:
	sta f:MAP_CLOCK + CLOCK_COL * 2,x
	dex
	dex
	bpl :-
	lda #ROW_CLOCK
	jmp map_touch

; clock_send: the counter's own tiles, those whose bit is set in u_g (bit 0 = the leftmost). A tile that finds no room in this packet is asked for
; again in the next frame, through seen_clock.
; Changes: A, X, Y, u_g, seen_clock. Queues.
.import clock_tiles
CLOCK_PAIR	= 16			; places in clock_tiles: minutes 0-9, tens of the seconds, the seconds, their last digit, the tenths
CLOCK_ONES	= 76
CLOCK_TENTHS	= 86
clock_send:
	lda hud_minutes
	jsr digits			; the last digit * 2
	ldy #0
	jsr @tile
	bcc :+
	sta seen_clock + 6
:
	; The seconds have three tiles: one with the tens, one whose picture hangs on both digits, one with the last digit
	lda hud_seconds
	jsr digits
	pha
	txa
	clc
	adc #10 * 2
	iny
	jsr @tile
	bcc :+
	sta seen_clock + 4
:
	lda hud_seconds
	asl
	adc #CLOCK_PAIR * 2
	iny
	jsr @tile
	bcc :+
	sta seen_clock + 4
:
	pla
	clc
	adc #CLOCK_ONES * 2
	iny
	jsr @tile
	bcc :+
	sta seen_clock + 4
:
	lda hud_tenths
	asl
	adc #CLOCK_TENTHS * 2
	iny
	jsr @tile
	bcc :+
	sta seen_clock + 2
:
	rts
; In: A = 2 * place in clock_tiles, Y = number of the tile. Out: carry set = refused, A = $FFFF. Keeps Y. Changes A, X.
@tile:
	lsr <u_g
	bcc @no
	asl
	asl
	asl
	sta <up_src
	phy
	tya
	asl
	tax
	lda <clock_cells + CLOCK_FIXED * 2,x
	clc
	adc #.loword(clock_tiles)
	adc <up_src
	sta <up_src
	lda #^clock_tiles
	sta <up_bank
	lda #16
	sta <up_size
	txa				; * 8 words
	asl
	asl
	adc #VRAM_BG3_CHR + TILE_CLOCK * 8
	sta <up_dest
	lda #UP_VRAM
	jsl fupload
	ply
	lda #$FFFF			; keeps carry
	rts
@no:
	clc
	rts

; digits: a number below 128 becomes tens and ones.
; In:      A. Out: X = tens * 2, A = ones * 2.
; Keeps:   Y.
digits:
	ldx #0
@ten:
	cmp #10
	bcc :+
	sbc #10
	inx
	inx
	bra @ten
:
	asl
	rts

; own_rows_again: the rest of own_rows, in the bank of tables, to spare that of the interface's code. Called far.
; Out:     A = ROW_LEVEL_RIM, the first of the three rows that own_rows marks as changed.
; Changes: A, X, rows_own (1), seen_health, seen_xp, seen_boss, drawn_boss, the three rows of the map.
; Last in the file: src/join/near_calls.py goes by the segment's name.
.segment "CODE7"
own_rows_again:
	inc rows_own
	lda #$FFFF
	sta seen_health
	sta seen_xp
	sta seen_boss
	sta drawn_boss
	ldx #3 * UI_MAP_ROW - 2
	lda #NOTHING
:
	sta f:MAP_LEVEL_RIM,x
	dex
	dex
	bpl :-
	lda #ROW_LEVEL_RIM
	rtl
