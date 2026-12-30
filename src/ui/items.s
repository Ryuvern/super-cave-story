; Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
;
; The list of weapons and items. The original's routines: loop 0x401D10, selection 0x4013C0, drawing 0x4016F0.
;
; Layer 3 draws the frame, letters, numbers and both selectors; icons and items are sprites that show through holes in it. Everything stands
; where the original has it, 32 points further left. The frame is one row of tiles shorter, so that the text box fits under it.
;
; menu.s calls while menu_on is SCREEN_ITEMS: items_step before the
; scripts and items_after behind them, both only in a step; then, once per frame, items_sprites, items_draw and items_regions. The words about the
; thing under the selector are scripts of the item file, which host_event starts: 1000 + weapon, 5000 + item, 6000 + item when it is chosen.
; The list comes in one picture: until the packet has room for all of it, the game's last picture stays (items_held, hold).
; Rules for all routines: menu.inc and ui.inc.
.include "menu.inc"

.export items_step, items_draw, items_sprites, items_regions, items_after, items_behind_prompt, items_question
.export items_open, items_leave, items_again
.import behind_list : far		; behind.s
.import map_items : far		; minimap.s
.import water_shown : far, rows_ours : far	; ui.s
.import map_open
.import weapon_values : far	; src/script/items.s
.import draw_frame		; box.s

COLUMNS		= 6			; items in a row
ROWS		= 4			; rows that can be seen
SLOTS		= ROWS * COLUMNS	; places for pictures: two cells of the sprites' memory each
ARMS_COL	= 2			; column of the first weapon, and of the first item
ARMS_STEP	= 5			; columns
ROW_LABEL_ARMS	= 2
ROW_ICON	= 3
ROW_LV		= 5
ROW_SHOTS	= 6			; ammunition ...
ROW_MOST	= 7			; ... and the most of it
ROW_LABEL_ITEMS	= LIST_SHIFTED
ROW_ITEMS	= 9
ROW_BLANK	= 17
ROW_BOTTOM	= LIST_BOTTOM
YESNO_TOP	= LIST_PROMPT_Y + YESNO_ROW * 8
SHIFT_FROM	= ROW_LABEL_ITEMS * 8	; screen line where that begins
SHIFT		= 4
ITEMS_Y		= ROW_ITEMS * 8 + SHIFT
ARMS_Y		= ROW_ICON * 8
TILE_LABELS	= TILE_NAME		; 16 tiles that are drawn again while the labels slide
TILE_LOW	= TILE_NAME + 16	; ... and what is still below their rows, on the first two icons and the selector: 8 tiles ...
TILE_LOW_ITEMS	= TILE_QUESTION + 8	; ... and 8 on the first two items. Nobody asks while they slide
TILE_LINE	= TILE_NAME + 24	; 8 tiles: the selector around the present item
LOW_ARMS	= 8
LOW_CELLS	= 16
SLIDE_FROM	= 24			; as in the original: goes down to 16
NO_ROW		= $FFFF			; in items_label and items_line, too: their tiles have never been sent, and what lies in their cells is somebody else's
AGAIN		= $FFFE			; in items_label: they have, but what stands behind them is another now
CLOSING		= 1
HELD_MOST	= 10			; the box under the list clears its lines first: two or three frames
SHOWN		= 1			; the list comes in this frame
LIST_ROWS	= (ROW_BOTTOM + 4) * UI_MAP_ROW + 3 * JOB_COST
LIST_ROOM	= (ROW_BOTTOM + 4) * UI_MAP_ROW + UI_LINE_BYTES + 40 + (16 + LOW_CELLS) * 16 + 128	; the map, a line of text and its rows, colours, labels, selector
ITEM_LIGHT	= $6ED3			; 9cb5de, the active selector in every second pair of steps
ITEM_DARK	= $3104			; 214263

SCREEN_VARS 0
SCREEN_VAR items_list, 2			; 0 = the weapons have the active selector, 1 = the items
SCREEN_VAR items_at, 2			; the item under the selector
SCREEN_VAR items_first, 2			; first row that is seen
SCREEN_VAR items_slide, 2
SCREEN_VAR items_flash, 2
SCREEN_VAR items_state, 2			; CLOSING, or 0
SCREEN_VAR items_changed, 2			; the map must be drawn again
SCREEN_VAR items_label, 2			; labels: slide that their tiles show
SCREEN_VAR items_low, 2			; not 0: the map has the cells of TILE_LOW
SCREEN_VAR items_line, 2			; not 0: the selector's tiles must be sent
SCREEN_VAR items_icons, 2			; weapon icons that are in video memory, 5 = all
SCREEN_VAR items_have, SLOTS			; a byte each: the picture that stands there (picture_of), 0 = none
SCREEN_VAR items_slots, 2			; so many of them are ours
SCREEN_VAR items_count, 2			; items and weapons there are
SCREEN_VAR arms_count, 2
SCREEN_VAR items_held, 2			; frames for which the game's last picture stays at most, until the list can come as a whole; SHOWN, or 0
LOW_BEHIND	= SCREEN_MEMORY + MAP_VARS	; low_cell's answers, 4 bytes for each cell: the map, whose variables these are, opens only when the labels stand
.assert LOW_BEHIND + LOW_CELLS * 4 <= SCREEN_MEMORY_END, error
	.assert screen_var <= SCREEN_MEMORY + MAP_VARS, error
.export items_held, items_slide
; In the list and in all pictures an item goes by its number, not by its place: when one is taken away (<IT-, the Life Pot) those behind it move up, and
; their pictures are there already.

.segment UI_CODE
.a16
.i16

; items_open: the menu button. The weapons have the active selector, the labels slide in, and the script about the present weapon begins, or
; without weapons the one about the item.
; Changes: A, X, Y, the scratch, all variables of the list. (host_event starts a script, which opens the text box.)
items_open:
	lda #0
	sta items_list
	sta items_at
	sta items_first
	PUT SLIDE_FROM, items_slide
	jsr open
	lda arms_count
	bne :+
	jsl tell_item
	rts
:
	jsl tell_arms
	rts

; items_leave: the script of an item opens the map. This screen goes, and minimap.s calls items_again when the map is closed.
items_leave:
	lda #CLOSING
	sta items_state
	sta items_changed
	jmp give_back_start
; items_again: ... and it is there again as it was left, without the labels' sliding. The script that opened the map goes on.
; Changes: A, X, Y, the scratch, items_slide, map_items, and what open changes.
items_again:
	PUT SLIDE_TO, items_slide
	jsr open
	lda #0
	sta map_items
	jsl host_answer			; the script goes on
	rts

; open: what both have in common: the screen opens, the room's sprites are noted (freeze), blocks for the pictures are chosen among theirs, and
; nothing of the list is in video memory yet.
; Changes: A, X, Y, u_a to u_f, u_ptr, items_... but for items_list, items_at, items_first and items_slide.
open:
	lda #SCREEN_ITEMS
	jsr menu_open
	lda #0				; all of the room's sprites are noted; those behind the frame come back when it closes
	sta cover_x1
	jsr freeze
	PUT 6, cover_x0
	PUT 250, cover_x1
	PUT 8, cover_y0
	PUT 152, cover_y1
	PUT HELD_MOST, items_held
	jsr count
	; Three blocks of 8 cells hold two rows of items
	lda items_count
	clc
	adc #COLUMNS - 1
	ldx #0
:
	sec
	sbc #COLUMNS
	bcc :+
	inx
	cpx #ROWS
	bne :-
:
	txa				; X = rows, at most four: rows * 3 / 2, rounded up
	sta <u_a
	asl
	adc <u_a
	inc
	lsr
	pha
	asl				; four of them in a block
	asl
	sta items_slots
	lda host_jars
	beq :+
	lda #$7FFF			; several jars: their picture has palette 6, which item_colours lends with the cell. So the room's sprites that need it go
	sta f:MENU_PALETTES + PAL_BESIDE * 2
:
	pla
	ldx #2
	jsr borrow_blocks
	lda #0
	sta items_flash
	sta items_state
	sta items_icons
	.repeat SLOTS / 2, i
	sta items_have + i * 2
	.endrepeat
	inc
	sta items_changed
	dec
	sta items_low
	lda #NO_ROW
	sta items_label
	sta items_line
	lda #0
	ldx #1
	jsr menu_clear
	ldx #BOSS_ROW			; a boss's bar stays until the list comes, unless there is another screen already
	lda items_slide
	cmp #SLIDE_TO
	bne :+
	ldx #SCREEN_MAP_ROWS
:
	lda #ROW_BOTTOM + 1
	jsr menu_clear
	lda #PAGE_ITEMS
	sta host_page
	rts

; tell_arms, tell_item: the text about what is under the selector: its script starts, number 1000 or 5000 when there is none. Called far, and they
; end in host_event, whose changes are theirs: A, X, Y, the scratch, the box.
tell_arms:
	lda arms_count
	beq :+
	lda hud_weapon
	asl
	tax
	lda hud_icon,x
:
	clc
	adc #1000
	jml host_event
tell_item:
	lda items_at
	asl
	tax
	lda items_count
	beq :+
	lda host_inventory,x
:
	clc
	adc #5000
	jml host_event

; count: how many weapons and items there are. Out: arms_count, items_count, also in A. Changes X.
count:
	lda hud_weapons
	sta arms_count
	ldx #0
:
	lda host_inventory,x
	beq :+
	inx
	inx
	cpx #32 * 2
	bne :-
:
	txa
	lsr
	sta items_count
	rts

; ---------------------------------------------------------------- a step: buttons

; items_step: one step, before the scripts: the buttons, unless a script has the controls, the labels' sliding and the selector's flashing.
; Changes: A, X, Y, the scratch, and what choose changes.
items_step:
	lda items_state
	beq :+
	rts
:
	lda hud_locked
	bne @still
	jsr choose
@still:
	; The labels come in, the selector flashes
	lda items_slide
	cmp #SLIDE_TO
	beq :+
	dec
	sta items_slide
	cmp #SLIDE_TO
	bne :+
	PUT 1, items_changed		; the cells below them are the list's own again
:
	MORE items_flash
	rts

; choose: the direction buttons move the selector, among the weapons or among the items; up and down also change between the two. "Jump" on an item
; starts its script. When something has moved, the text about the new thing begins.
; Changes: A, X, Y, the scratch, hud_weapon, items_list, items_at, items_first, items_line, items_changed, ui_sound.
choose:
	lda arms_count
	ora items_count
	bne :+
	rts
:
	stz <u_a			; not 0 = something was moved
	lda items_list
	bne @items
	lda menu_pressed
	bit #PAD_LEFT
	beq :+
	dec hud_weapon
	inc <u_a
:
	bit #PAD_RIGHT
	beq :+
	inc hud_weapon
	inc <u_a
:
	bit #PAD_UP | PAD_DOWN
	beq @round
	inc <u_a
	lda items_count
	beq @round
	PUT 1, items_list
@round:	; to the left of the first weapon is the last one, and to the right of that the first
	lda hud_weapon
	bpl :+
	lda arms_count
	dec
	sta hud_weapon
:
	lda arms_count
	beq @first			; the original's may be -1 without any weapon, which moves the selector out of the frame
	dec
	cmp hud_weapon
	bcs :+
@first:
	stz hud_weapon
:
	brl @moved

@items:
	; Column and row of the item
	lda items_at
	ldx #0
:
	cmp #COLUMNS
	bcc :+
	sbc #COLUMNS
	inx
	bra :-
:
	sta <u_b			; column
	stx <u_c			; row
	lda menu_pressed
	bit #PAD_LEFT
	beq @right
	inc <u_a
	lda <u_b
	bne :+
	lda #COLUMNS
	sta <u_b
:
	dec <u_b
@right:
	lda menu_pressed
	bit #PAD_RIGHT
	beq @up
	inc <u_a
	jsr place
	inc
	cmp items_count
	beq @row_start
	lda <u_b
	inc
	cmp #COLUMNS
	bcc :+
@row_start:
	lda #0
:
	sta <u_b
@up:
	lda menu_pressed
	bit #PAD_UP
	beq @down
	inc <u_a
	lda <u_c
	bne :+
	sta items_list
	bra @down
:
	dec <u_c
@down:
	lda menu_pressed
	bit #PAD_DOWN
	beq @clamp
	inc <u_a
	jsr last_row
	cmp <u_c
	bne :+
	PUT 0, items_list
	bra @clamp
:
	inc <u_c
	; no place behind the last item
@clamp:
	jsr place
	cmp items_count
	bcc :+
	lda items_count
	beq :+				; the last one has just been used
	dec
:
	sta items_at
	jsr follow
	PUT 1, items_line
	lda items_list
	beq @moved
	lda menu_pressed
	bit #BUTTON_JUMP
	beq @moved
	lda <u_a			; the script's start uses the same scratch
	pha
	lda items_at
	asl
	tax
	lda host_inventory,x
	clc
	adc #6000
	jsl host_event
	pla
	sta <u_a
@moved:
	lda <u_a
	bne :+
	rts
:
	PUT 1, items_changed
	lda items_list
	bne :+
	lda #SOUND_WEAPON
	tsb ui_sound
	jsl tell_arms
	rts
:
	lda #SOUND_CURSOR
	tsb ui_sound
	jsl tell_item
	rts

; place: In: u_b = column, u_c = row. Out: A = number of the item there, carry clear. Keeps X, Y.
place:
	lda <u_c
	asl
	adc <u_c
	asl
	adc <u_b
	rts

; last_row: Out: A = row of the last item, 0 when the only one has been used. Changes X. Keeps Y.
last_row:
	lda items_count
	beq @done
	dec
	ldx #0
:
	sec
	sbc #COLUMNS
	bcc :+
	inx
	bra :-
:
	txa
@done:
	rts

; follow: with more than four rows: the row of the selector is seen. In: items_at. Changes A, X, items_first. Keeps Y.
follow:
	lda items_at
	ldx #0
:
	sec
	sbc #COLUMNS
	bcc :+
	inx
	bra :-
:
	txa
	cmp items_first
	bcs :+
	sta items_first
:
	sec
	sbc #ROWS - 1
	bcc :+
	cmp items_first
	bcc :+
	sta items_first
:
	rts

; items_after: behind the scripts, in a step: what have they taken, and does the player leave? The items close with "back" or the menu button, the
; weapons also with "jump" or "fire"; while a script has the controls the items do not.
; Changes: A, X, u_a, arms_count, items_count, items_at, items_first, items_changed, items_line, items_state, menu_leaving.
items_after:
	lda items_state
	bne @done
	; A script that is asked from here may take an item away (<IT-, the Life Pot): the original draws from the inventory in every step, behind the scripts
	lda items_count
	sta <u_a
	jsr count
	cmp <u_a
	beq @same
	bcs :+
	PUT 0, items_at			; as 0x401330 puts the selector on the first one
	sta items_first
:
	PUT 1, items_changed
	sta items_line
@same:
	lda items_list
	beq @arms
	lda hud_locked
	bne @done
	lda menu_pressed
	bit #BUTTON_BACK | BUTTON_ITEMS
	bne @leave
@done:
	rts
@arms:
	lda menu_pressed
	bit #BUTTONS_GO_ON | BUTTON_ITEMS
	beq @done
@leave:
	lda #CLOSING
	sta items_state
	sta items_changed
	jmp give_back_start


; ---------------------------------------------------------------- drawing

; items_draw: once per frame, from ui_end: what is still missing goes into the packet: pictures, labels, selector, the map's rows. Four cases:
;	the game's last picture still stands (items_held above SHOWN): the room's pictures that will be in the way are saved meanwhile;
;	the list comes in this frame (SHOWN): everything at once;
;	it stands: the map when something has changed, and what the packet has refused before;
;	it closes (CLOSING): first the holes of its pictures, then what was borrowed goes back, then the room comes, or the map (map_open).
; Changes: A, X, Y, the scratch, up_left, the variables of the list. Queues.
items_draw:
	lda items_held
	cmp #SHOWN + 1
	bcc :+
	bra @save			; nothing of the list may be there yet, but the cells for its pictures can be saved
:
	lda items_held
	bne @comes
	lda items_changed
	beq :+
	jsr draw_map
:
	lda items_state
	bne @close
	PUT 0, items_changed
	jsr borrow_send			; Three blocks fill a packet, so the labels wait for them and for the icons
	bcs @signs
	lda items_icons
	cmp #HUD_WEAPONS_MAX
	bcs @icons
	jsr load
@signs:
	jsr labels
	jsr selector
	jmp flash
@icons:
	jsr flash
	jsr labels
	jsr selector
	jmp load
@comes:
	PUT 0, items_held
	jsr flash
	jsr labels
	jsr selector
	jsr draw_map			; behind them: it leaves a hole only where the tiles are
	PUT 0, items_changed
	lda #BOSS_ROW			; the box stands over these rows: they may go a frame later
	ldx #SCREEN_MAP_ROWS
	jsr menu_clear
	jsr text_waits
	bcc @save
@no_room:
	rts
@save:
	lda <up_left			; the map's rows follow at the end of this frame: their room is put aside
	sec
	sbc #LIST_ROWS
	bcc @no_room
	sta <up_left
	jsr borrow_send
	lda #LENT_PICTURE		; item_colours needs that later
	jsr lend
	lda <up_left
	clc
	adc #LIST_ROWS
	sta <up_left
	rts
@close:	; the list stands as it is, without its pictures, until the room can be shown whole
	lda items_changed
	beq @rows_sent
	PUT 0, items_changed
	jsr only_holes
	lda map_last			; the list's rows only: those of the text may have letters that are sent later, or find no room (text_send, behind us). Else a list closed at
	pha				; once has bits of the room's name in its lower box for two frames
	lda #SCREEN_MAP_ROWS - 1
	sta map_last
	jsr map_send			; before the pictures' cells become the room's
	pla
	sta map_last
	lda map_first
	cmp #UI_MAP_ROWS
	bcc @rows_sent
	lda #SCREEN_MAP_ROWS		; all are sent: it goes on behind them
	sta map_first
@rows_sent:
	lda host_jars
	beq @lent
	lda menu_leaving
	cmp #LEAVES_GIVES
	bne @lent
	lda f:cells_lent
	lsr
	bcc @lent
	ROOM_OR 1, 32, @done		; palette 6 as the room has it, before the room's sprites with its colours are seen again; and the map may open behind the list
	UPLOAD KEEP_BANK << 16 | (KEEP_PICTURE + 384), UP_CGRAM, 128 + PAL_BESIDE * 16, 32
@lent:
	jsr give_back
	bcs @done
	jsr room_whole
	bcs @done
	lda map_items
	bne :+
	jsl host_event_stop		; and with it the text goes
	PUT PAGE_ROOM, host_page
:
	jsl weapon_values		; the weapon chosen here is the one in use: its bar of experience, and the pictures of its shots before the first one. The buttons for it do the same (src/weapons/fire.s)
	jsr menu_close
	bcs @done
	lda map_items
	beq :+
	jmp map_open
:
	ldx hud_weapon
	lda #0
	jsl hud_slide
@done:
	rts

; flash: both selectors: the active one flashes between two colours, the other one has the darker.
; Changes: A, X, Y, u_a, u_ptr (menu_colours). Queues when a colour has changed.
flash:
	lda items_flash
	and #2
	beq :+
	lda #ITEM_DARK
	bra @colours
:
	lda #ITEM_LIGHT
@colours:
	ldx #ITEM_DARK
	; A = the flashing one, X = the dark one
	pha
	lda items_list
	bne :+
	pla
	jmp menu_colours
:
	txa
	plx
	jmp menu_colours

; only_holes: of the list that has just been drawn only the rows with pictures are sent, and those in which the letters stand on the line of the selected weapon:
; nothing else has changed. Changes A, X.
only_holes:
	sep #$20
	.a8
	ldx #SCREEN_MAP_ROWS - 1
@row:
	cpx #ROW_BLANK
	bcs @no
	cpx #ROW_ITEMS
	bcs @next
	cpx #ROW_MOST + 1
	bcs @no
	cpx #ROW_ICON
	bcs @next
@no:
	stz map_dirty,x
@next:
	dex
	bpl @row
	rep #$20
	.a16
	rts

; labels: "--ARMS--" and "--ITEM--" slide up by one point in each step. What is still below their row stands in cells of its own on the first row of the icons and items, behind
; the pictures and the selector's line, as in the original.
; Changes: A, X, Y, the scratch, items_label (the slide that the tiles show now; as it was when the packet has no room), items_changed. Queues.
labels:
	lda items_slide
	cmp items_label
	bne :+
@later:
	jmp @done
:
	ROOM_OR 2, LABEL_BYTES, @later
	lda #LABEL_BYTES
	jsl farena_take
	bcc :+
	jmp @later
:
	phx
	lda items_slide
	sec
	sbc #SLIDE_TO			; rows that are missing
	asl
	sta <u_a			; bytes of empty rows in each tile
	txa
	sta <u_b
	stz <u_c			; tile * 16
@tile:
	ldx <u_b
	ldy #0
	lda #$00FF
@empty:
	cpy <u_a
	beq @letters
	sta f:BWRAM,x
	inx
	inx
	iny
	iny
	bra @empty
@letters:
	; below the empty rows the upper part of the letters, as much as the tile still takes
	stx <u_d
	ldx <u_c
@row:
	cpy #16
	beq @next
	lda f:label_arms,x
	inx
	inx
	phx
	ldx <u_d
	sta f:BWRAM,x
	inx
	inx
	stx <u_d
	plx
	iny
	iny
	bra @row
@next:
	lda <u_b
	clc
	adc #16
	sta <u_b
	lda <u_c
	adc #16
	sta <u_c
	cmp #256
	bne @tile
	jsr low_tiles
	pla
	sta <up_src
	lda #^BWRAM
	sta <up_bank
	lda #VRAM_BG3_CHR + TILE_LABELS * 8
	sta <up_dest
	lda #(16 + LOW_ARMS) * 16
	sta <up_size
	lda #UP_VRAM
	jsl fupload
	bcs @done
	lda <up_src
	adc #(16 + LOW_ARMS) * 16	; carry is clear
	sta <up_src
	lda #VRAM_BG3_CHR + TILE_LOW_ITEMS * 8
	sta <up_dest
	lda #(LOW_CELLS - LOW_ARMS) * 16
	sta <up_size
	lda #UP_VRAM
	jsl fupload
	bcs @done
	lda items_label
	pha
	lda items_slide
	sta items_label
	pla
	jmp first_sent
@done:
	rts
.assert label_items = label_arms + 128, lderror, "both labels in one table"
LABEL_BYTES	= (16 + LOW_CELLS) * 16

; low_tiles: the points of the labels that are below their rows. In: u_a = twice the number of their lines, u_b = where the tiles go.
; Changes: A, X, Y, u_c to u_k, u_ptr. Keeps u_a, u_b.
low_tiles:
	lda <u_b
	sta <u_ptr
	lda #^BWRAM
	sta <u_ptr + 2
	lda #MENU_BANK			; u_f and u_h become long pointers: the selector's points, and what a picture leaves of the label
	sta <u_g
	lda #^item_tops
	sta <u_i
	stz <u_c			; cell
@cell:
	stz <u_d
	stz <u_e
	lda items_low
	beq :+				; the map does not have them yet, and nothing stands behind them
	lda <u_c
	asl
	asl
	tax
	lda f:LOW_BEHIND,x
	sta <u_d
	lda f:LOW_BEHIND + 2,x
	sta <u_e
:
	lda <u_c
	asl
	asl
	asl
	asl
	clc
	adc #16
	sec
	sbc <u_a			; the last lines of the label's tile
	tax
	ldy #0
	lda <u_d
	bne @covered
	lda <u_e
	bne @bare
@plain:	; nothing behind it: the label in the frame
	cpy <u_a
	beq @frame
	lda f:label_arms,x
	sta [<u_ptr],y
	inx
	inx
	iny
	iny
	bra @plain
@frame:
	lda #$00FF
@rest:
	cpy #16
	beq @next
	sta [<u_ptr],y
	iny
	iny
	bra @rest

	; What is behind is a sprite, a picture or the frame's colour: the frame's points, which have the first plane alone, lose it
@covered:
	sta <u_h
@masked:
	cpy <u_a
	beq @open
	lda f:label_arms,x
	xba
	ora #$FF00
	and f:label_arms,x
	and [<u_h],y			; the picture is in front of the label
	sta [<u_ptr],y
	inx
	inx
	iny
	iny
	bra @masked
	; only the selector's line stands behind it
@bare:
	cpy <u_a
	beq @open
	lda f:label_arms,x
	xba
	ora #$FF00
	and f:label_arms,x
	sta [<u_ptr],y
	inx
	inx
	iny
	iny
	bra @bare
@open:
	lda #0
:
	cpy #16
	beq :+
	sta [<u_ptr],y
	iny
	iny
	bra :-
:
	lda <u_e
	beq @next
	sta <u_f
	ldy #14
@line:
	lda [<u_f],y			; and so is the selector, in the first plane
	beq :+
	sta <u_j
	eor #$FFFF
	and [<u_ptr],y
	sta <u_k
	lda <u_j
	and #$00FF
	ora <u_k
	sta [<u_ptr],y
:
	dey
	dey
	bpl @line
@next:
	lda <u_ptr
	clc
	adc #16
	sta <u_ptr
	inc <u_c
	lda <u_c
	cmp #LOW_CELLS
	beq :+
	jmp @cell
:
	rts

; low_cell: what else is in a cell below the labels.
; In:      u_c = cell, LOW_ARMS for each label.
; Out:     u_d = the points that the weapon's icon or the item's picture leaves open, u_e = those of the selector: addresses in the banks of
;          item_tops and of line_low, or 0. Both 0: nothing stands behind this cell.
; Changes: A, X, Y, u_f.
low_cell:
	stz <u_d
	stz <u_e
	jsr icons_there
	bcs :+
	rts				; no sprite can stand behind it yet, and the labels' tiles of the list's first picture have been sent without a line
:
	lda <u_c
	cmp #LOW_ARMS
	bcs @items
	ldx <u_c
	lda hud_weapon
	bpl :+
	lda #0
:
	tay
	txa				; the cell
	cpy #0
	beq @column
	dey
	bne @icon
	sec
	sbc #ARMS_STEP			; the second one's selector
	bcc @icon
@column:
	cmp #ARMS_STEP
	bcs @icon
	tay
	bne :+
	lda arms_count
	cmp #1
	lda #0
	bcs :+
	lda #ARMS_STEP			; the corner that no icon covers
:
	asl
	asl
	asl
	asl
	adc #.loword(line_low)
	sta <u_e
@icon:
	lda arms_count
	beq @done
	ldy #0
	lda <u_c
	cmp #2
	bcc @half
	sbc #ARMS_STEP
	bcc @done
	cmp #2
	bcs @done
	tax
	lda arms_count
	dec
	beq @done
	txa
	ldy #2				; the second weapon's icon
@half:
	sta <u_d
	lda hud_icon,y
	asl
	ora <u_d
	asl
	asl
	asl
	asl
	adc #.loword(icon_tops)
	sta <u_d
@done:
	rts
@items:
	lda items_state
	bne @none
	lda items_count
	bne :+
	lda <u_c			; no items at all: the selector alone
	cmp #LOW_ARMS + 4
	bcs @none
	tax
	lda #0
	bra @line
:
	lda items_first
	asl
	sta <u_f
	asl
	adc <u_f
	.assert COLUMNS = 6, error, "low_cell"
	sta <u_f			; the first item of the row
	lda <u_c
	lsr
	lsr
	and #1
	clc
	adc <u_f
	cmp items_count
	bcs @none
	sta <u_f
	asl
	tax
	jsr picture_of
	jsr slot_of
	bcc @none			; its picture is not there yet
	tax
	lda f:item_top,x
	and #$00FF
	asl
	asl
	sta <u_d
	lda <u_c
	and #3
	ora <u_d
	asl
	asl
	asl
	asl
	adc #.loword(item_tops)
	sta <u_d
	lda <u_f
	cmp items_at
	bne @none
	txa
	bra @line
@none:
	rts
@line:	; the selector as item A leaves it
	tax
	lda f:item_line,x
	and #$00FF
	asl
	asl
	asl
	sta <u_f
	lda <u_c
	and #3
	ora <u_f
	asl
	asl
	asl
	asl
	adc #.loword(item_lines)
	sta <u_e
	rts
.assert ^item_lines = MENU_BANK .and ^line_low = MENU_BANK .and ^icon_tops = ^item_tops, lderror

; low_cells: their entries in the map, as long as the labels move, and what low_tiles has to know of them. Every change of the map comes this way.
; Changes: A, X, Y, u_c to u_f, items_low, items_label (AGAIN: their tiles have to be sent with them), LOW_BEHIND.
low_cells:
	lda #0
	sta items_low
	lda items_label
	inc
	beq @done			; their tiles have never been sent (NO_ROW)
	lda items_slide
	cmp #SLIDE_TO
	beq @done
	lda items_state
	bne @done
	PUT 1, items_low
	lda #AGAIN			; the tiles go with them
	sta items_label
	stz <u_c
@cell:
	jsr low_cell
	lda <u_c
	asl
	asl
	tax
	lda <u_d
	sta f:LOW_BEHIND,x
	lda <u_e
	sta f:LOW_BEHIND + 2,x
	lda <u_c
	asl
	tax
	lda f:low_there,x		; its entry before a sprite
	ldy <u_d
	bne :+
	ldy <u_e
	bne :+
	and #$E3FF			; and as a piece of the frame
:
	pha
	lda f:low_at,x
	tax
	pla
	sta f:BWRAM,x
	inc <u_c
	lda <u_c
	cmp #LOW_CELLS
	bne @cell
@done:
	rts
low_at:
	.repeat LOW_ARMS, i
	.word UI_MAP + ROW_ICON * UI_MAP_ROW + (ARMS_COL + i) * 2
	.endrepeat
	.repeat LOW_CELLS - LOW_ARMS, i
	.word UI_MAP + ROW_ITEMS * UI_MAP_ROW + (ARMS_COL + i) * 2
	.endrepeat
low_there:	; palette 4 has the colour of the weapons' selector, palette 3 that of the items', as long as the labels move (menu_colours)
	.repeat LOW_ARMS, i
	.word TILE_LOW + i | 4 << 10 | FRONT
	.endrepeat
	.repeat LOW_CELLS - LOW_ARMS, i
	.word TILE_LOW_ITEMS + i | 3 << 10 | FRONT
	.endrepeat

; selector: the line around the present item, without the points that the item covers. Only when items_line asks for it.
; Changes: A, X, items_line, items_changed. Queues.
selector:
	lda items_line
	beq @done
	ROOM_OR 1, 128, @done
	jsr item_number
	tax
	lda f:item_line,x
	and #$00FF
	xba				; * 128
	lsr
	clc
	adc #.loword(item_lines)
	sta <up_src
	lda #^item_lines
	sta <up_bank
	lda #VRAM_BG3_CHR + TILE_LINE * 8
	sta <up_dest
	lda #128
	sta <up_size
	lda #UP_VRAM
	jsl fupload
	bcs @done
	lda items_line
	pha
	PUT 0, items_line
	pla
	bra first_sent
@done:
	rts
; first_sent: tiles were sent. For the first time? Then the map does not show them yet. In: A = items_label or items_line as it was.
first_sent:
	inc
	bne :+
	PUT 1, items_changed
:
	rts
.assert NO_ROW = $FFFF, error

; item_number: Out: A = the picture of the item under the selector, 0 = none. Changes X.
item_number:
	lda items_at
	cmp items_count
	bcs :+
	asl
	tax
	bra picture_of
:
	lda #0
	rts

; picture_of: A = number of the picture of the item at offset X of the list: the item's own, or for two jars and more the one with their number. Keeps X, Y.
picture_of:
	lda host_inventory,x
	cmp #ITEM_JUICE
	bne @done
	lda host_jars
	bne :+
	lda #ITEM_JUICE
@done:
	rts
:
	clc
	adc #JARS_PICTURE - 1		; two jars have the first
	rts

; load: icons and item pictures, as many as the packet takes: first the colours, then the weapons' icons, then the items that can be seen. Each one
; that has come makes items_changed ask for the map, whose holes open only for pictures that are there.
; Changes: A, X, Y, u_a to u_d, items_icons, items_have, items_changed, cells_lent. Queues.
load:
	lda items_icons
	bne @icon
	jsr item_colours
	bcs @full
@icon:
	lda items_icons
	cmp #HUD_WEAPONS_MAX
	bcs @items
	tax
	asl
	tay
	lda hud_icon,y
	jsr icon_send
	bcs @full
	MORE items_icons
	cmp #HUD_WEAPONS_MAX
	bne @icon
	PUT 1, items_changed
@full:
	rts
@items:
	jsr seen_places
@next_one:
	jsr next_item
	bcs @full			; all there
	phy
	phx
	pha
	jsr slot_tile
	tax
	pla
	pha
	cmp #JARS_PICTURE
	bcc @send
	phx
	lda <up_left
	cmp #3 * JOB_COST + 256 + 32
	bcc @no_room
	UPLOAD jars_palette, UP_CGRAM, 128 + PAL_BESIDE * 16, 32
	plx
	lda 1,s
@send:
	jsr item_send
	pla
	plx
	ply
	bcs @full
	sep #$20
	.a8
	; it is in the packet: its slot is known by its number from now on
	sta items_have,x
	rep #$20
	.a16
	PUT 1, items_changed
	bra @next_one
@no_room:
	plx
	pla
	plx
	ply
	rts

; next_item: an item that is seen and whose picture is not there.
; In:      Y = twice the place to begin at; all before it have theirs.
; Out:     A = its picture, Y = twice its place, X = a slot for it; carry set = none.
; Changes: u_b, u_c, u_d.
next_item:
	phy
	jsr seen_places
	ply
@look:
	cpy <u_b
	bcs @none
	tyx
	jsr picture_of
	jsr slot_of
	bcc @this
	iny
	iny
	bra @look
@this:
	pha
	ldx #0				; an empty slot: that is found at once, and as long as a list fills there is one
	sep #$20
	.a8
:	lda items_have,x
	beq @empty
	inx
	txa
	cmp items_slots
	bcc :-
	rep #$20
	.a16
	ldx #0				; one whose item is not seen now
@slot:
	lda items_have,x
	and #$00FF
	sta <u_c
	phy
	stx <u_d
	jsr seen_places
	tyx
:	cpx <u_b
	bcs @free
	jsr picture_of
	cmp <u_c
	beq @used
	inx
	inx
	bra :-
@used:
	ply
	ldx <u_d
	inx
	txa
	cmp items_slots
	bcc @slot
	pla				; none: more items than there were when the list was opened
@none:
	sec
	rts
@free:
	ply
	ldx <u_d
@empty:	rep #$20
	pla
	clc
	rts

; seen_places: the part of the inventory that can be seen. Out: Y = 2 * its first place, u_b = 2 * the one behind its last. Changes A. Keeps X.
seen_places:
	lda items_first
	asl
	adc items_first
	asl
	asl				; * COLUMNS * 2
	tay
	adc #ROWS * COLUMNS * 2
	sta <u_b
	lda items_count
	asl
	cmp <u_b
	bcs :+
	sta <u_b
:	rts
.assert COLUMNS = 6, error, "seen_places"

; slot_of: where is a picture? In: A = its number (picture_of). Out: carry set = in slot X. Keeps A, Y.
slot_of:
	sep #$20
	.a8
	ldx #SLOTS - 1
:	cmp items_have,x
	beq @there
	dex
	bpl :-
	rep #$21
	.a16
	rts
@there:	rep #$20			; carry is set
	rts

; slot_tile: In: X = slot. Out: A = its first sprite tile, carry clear: four slots of two cells side by side in each borrowed block. Changes X.
slot_tile:
	txa
	and #3
	asl
	asl
	pha
	txa
	lsr
	lsr
	asl
	tax
	pla
	clc
	adc block_tiles,x
	rts

; hold: the list needs a packet that takes its map and what the box still has to send. Until then the game's last picture stays as it is: with the
; list's regions alone, the rows of the last text or of the map would stand in it: draw_frame says that the box is open and has not drawn its rows.
; What the list hides of the room's sprites or of a boss's bar goes in the frame in which it comes.
; In:      A = items_held, not 0. It counts down from HELD_MOST; at SHOWN + 1 the list comes in any case.
; Out:     items_held: SHOWN = in this frame.
; Changes: A, X, Y, u_a to u_d.
hold:
	cmp #HELD_MOST
	beq @wait
	cmp #SHOWN + 1
	beq @show
	lda box_on			; right behind the map its script opens the box a step later than usual
	beq @wait
	lda draw_frame
	bne @wait
	jsr text_waits
	bcs @wait
	lda map_first			; the empty rows and the box's go before it. Nobody sees a question's yet
	cmp #ROW_PROMPT
	bcc @wait
	ROOM_OR 7, LIST_ROOM, @wait
@show:
	PUT SHOWN, items_held
	lda items_state
	bne :+
	jsr borrow_leave
	lda #FROZEN_HIDDEN
	jmp frozen_cover
@wait:
	lda items_held
	dec
	sta items_held
:
	rts

; items_sprites: once per frame, before items_draw: icons and items, a cell in the frame's colour behind every hole that no picture fills, then the
; room's sprites that still show.
; Changes: A, X, Y, u_a to u_e, items_held, the list of sprites.
items_sprites:
	lda items_held
	beq :+
	jsr hold
	lda items_held
	cmp #SHOWN + 1
	bcc :+
	jmp frozen_all			; as they were: none is left out
:
	lda items_state
	beq :+
	jmp frozen_draw
:
	lda items_icons
	cmp #HUD_WEAPONS_MAX
	bcs :+
	jmp frozen_draw
:
	; Behind the cells of the selected weapon in which the line and letters meet
	jsr arms_x
	phx
	ldy #ROW_LV * 8
	jsr @fill
	plx
	phx
	ldy #ROW_MOST * 8
	jsr @fill
	pla
	clc
	adc #16
	tax
	ldy #ROW_MOST * 8
	jsr @fill
	; Icons; without weapons the hole in the selector gets the colour of the frame
	lda arms_count
	bne :+
	ldx #ARMS_COL * 8
	ldy #ARMS_Y
	jsr @fill
:
	ldy #0
@icon:
	tya
	cmp arms_count
	bcs @icons_done
	phy
	asl
	adc #CELL_ICONS | PAL_ICONS << 9 | 3 << 12
	pha
	tya
	jsr column_of
	asl
	asl
	asl
	tax
	pla
	ldy #ARMS_Y
	jsl fsprite16
	ply
	iny
	bra @icon
@icons_done:
	lda items_low			; behind the selector's line in the cells of the labels
	beq :+
	.repeat 3, i
	ldx #(ARMS_COL + 2 + 2 * i + i / 2) * 8
	ldy #ARMS_Y
	jsr @fill
	.endrepeat
:
	; Items
	lda items_count
	bne @items
	ldx #ARMS_COL * 8
	ldy #ITEMS_Y
	jsr @fill
	ldx #ARMS_COL * 8 + 16
	ldy #ITEMS_Y
	jsr @fill
@items:
	stz <u_e			; row on the screen
@row:
	lda <u_e
	clc
	adc items_first
	sta <u_c
	stz <u_b
@item:
	jsr place
	cmp items_count
	bcs @items_done
	asl
	tax
	jsr picture_of
	jsr slot_of
	bcc @next_item
	phx
	jsr item_attr
	plx
	sta <u_a
	jsr slot_tile
	ora <u_a
	pha
	lda <u_e
	asl
	asl
	asl
	asl
	adc #ITEMS_Y
	tay
	lda <u_b
	xba
	lsr
	lsr
	lsr
	adc #ARMS_COL * 8
	tax
	lda 1,s
	phx
	phy
	jsl fsprite16
	ply
	pla
	clc
	adc #16
	tax
	pla
	inc
	inc
	jsl fsprite16
@next_item:
	inc <u_b
	lda <u_b
	cmp #COLUMNS
	bne @item
	inc <u_e
	lda <u_e
	cmp #ROWS
	bne @row
@items_done:
	lda prompt_on
	beq @room
	; What the hand and the question's edge leave free, as far as items can lie there
	ldx #YESNO_COL * 8
	ldy #YESNO_TOP + 8
	jsr @fill
	lda prompt_rise			; a row lower in its first step
	and #8
	clc
	adc #YESNO_TOP
	pha
	.repeat 3, i
	ldx #YESNO_COL * 8 + i * 16
	lda 1,s
	tay
	jsr @fill
	.endrepeat
	pla
@room:
	jmp frozen_draw
@fill:	; X, Y = its place
	lda #CELL_FILL | PAL_ICONS << 9 | 3 << 12
	jsl fsprite16
	rts

; arms_x: Out: X = left edge of the selected weapon, in points. Changes A, u_a. Keeps Y.
arms_x:
	lda hud_weapon
	bpl :+
	lda #0
:
	jsr column_of
	asl
	asl
	asl
	tax
	rts
; column_of: In: A = weapon. Out: A = its column of the map, carry clear. Changes u_a. Keeps X, Y.
column_of:
	sta <u_a
	asl
	asl
	adc <u_a
	adc #ARMS_COL
	rts

; items_regions: the screen's lines down to the frame's end (called by regions, ui.s, for its table). The items stand four lines lower than their
; rows. With a question or an item's picture open, the rows from LIST_PROMPT_Y on are that one's (items_behind_prompt).
; While the game's last picture stands, the lines are the game's, and the way back goes around regions: it ends the table itself.
; Changes: A, X, Y, u_a, u_b, u_c, region_y, region_next, region_stop; with something of the room on the layer also u_d to u_h.
items_regions:
	lda items_held
	cmp #SHOWN + 1
	bcc :+
	jsr status_regions		; as in the game, down to the last line: the box is not there either
	lda #SCREEN_H
	jsr region_screen
	pla				; not back into regions, but to its end, which takes the table's place from the stack
	jmp regions_end
:
	lda water_shown			; the room's picture is behind the list: it stays until the list's rows are sent (behind.s)
	cmp #HERE_BEHIND
	bne :+
	lda rows_ours + ROW_LABEL_ITEMS + 2
	and #$00FF
	bne :+
	rts
:
	lda #SHIFT_FROM
	jsr region_screen
	lda #SHIFT
	ldx #0
	ldy #ROW_BLANK * 8 + 4
	jsr region
	lda prompt_on
	ora picture_on
	beq :+
	lda #LIST_PROMPT_Y - SHIFT_FROM - SHIFT
	bra @items
:
	lda #(ROW_BLANK - ROW_LABEL_ITEMS) * 8 + 4
@items:
	ldx #0
	ldy #ROW_LABEL_ITEMS * 8
	jmp region

; items_behind_prompt: a question is open: its rows of the map show the lower part of the items beside it: four rows are copied, and the frame's lower
; edge follows. From box.s, prompts_map, before the question itself.
; Changes: A, X, Y.
items_behind_prompt:
	lda #ROW_PROMPT
	ldx #UI_MAP + 13 * UI_MAP_ROW	; the row that stands at LIST_PROMPT_Y
	.assert LIST_PROMPT_Y = 13 * 8 + SHIFT, error, "the question's rows and those of the items"
@row:
	pha
	phx
	jsr row_offset
	pla
	pha
	tax
	lda #UI_MAP_ROW - 1
	phb
	mvn #^BWRAM, #^BWRAM
	plb
	pla
	clc
	adc #UI_MAP_ROW
	tax
	pla
	inc
	cmp #ROW_PROMPT + 4
	bne @row
	ldx #.loword(menu_bottom_high)
	jsr menu_row
	lda #ROW_PROMPT + 5
	ldx #.loword(menu_bottom_high) + UI_MAP_ROW
	jmp menu_row

; items_question: the question over the lower part of the items. It stands half a tile off their rows, so it has tiles of its own for each of its places
; (src/ui/convert/menus.py), and an entry 0 is one of theirs. What is open in the holes of its edge gets the colour of the frame from sprites (items_sprites).
; In:      prompt_rise, ask_time, ask_choice; its rows of the map as items_behind_prompt has left them.
; Out:     carry set = no room for its tiles in this packet: the next frame draws it.
; Changes: A, X, Y, u_a, u_b. Queues.
.import ask_time, ask_choice, ASK_WAIT : abs
items_question:
	ldy #0
	lda prompt_rise			; 8, 4, 0
	beq :+
	ldy #4
	cmp #8
	bne :+
	ldy #2 * 4
:
	tyx
	lda f:@tiles,x
	sta <up_src
	lda f:@tiles + 2,x
	sta <up_size
	lda #MENU_BANK
	sta <up_bank
	lda #VRAM_BG3_CHR + TILE_QUESTION * 8
	sta <up_dest
	phy
	lda #UP_VRAM
	jsl fupload
	ply
	bcc :+
	rts
:
	ldx #.loword(question_rising_low)
	cpy #2 * 4
	beq @draw
	ldx #.loword(question_rising)
	cpy #4
	beq @draw
	ldx #.loword(question_there)
	lda ask_time
	cmp #ASK_WAIT			; without the hand until buttons count
	bcc @draw
	ldx #.loword(question_there_yes)
	lda ask_choice
	bne @draw
	ldx #.loword(question_there_no)
@draw:
	ldy #UI_MAP + (ROW_PROMPT + YESNO_ROW) * UI_MAP_ROW + YESNO_COL * 2
	lda #4
	sta <u_b
	; four rows of its cells, over those of the items
@row:
	lda #YESNO_COLS
	sta <u_a
@cell:
	lda f:MENU_LONG,x
	beq :+
	phx
	tyx
	sta f:BWRAM,x
	plx
:
	inx
	inx
	iny
	iny
	dec <u_a
	bne @cell
	tya
	clc
	adc #UI_MAP_ROW - YESNO_COLS * 2
	tay
	dec <u_b
	bne @row
	clc
	rts
@tiles:	.word .loword(question_there_tiles), QUESTION_THERE_BYTES
	.word .loword(question_rising_tiles), QUESTION_RISING_BYTES
	.word .loword(question_rising_low_tiles), QUESTION_RISING_LOW_BYTES
; row_offset: In: A = row of the map. Out: Y = its offset in bank $40. Changes A. Keeps X.
row_offset:
	xba
	lsr
	lsr
	clc
	adc #UI_MAP
	tay
	rts
.assert SCREEN_ITEMS = 2, error, "the only screen with questions"

; ---------------------------------------------------------------- the map of layer 3

; draw_map: the whole list into the map: frame, labels, the selector around the weapon, each weapon's numbers, the items' holes. It leaves a hole
; only where the picture behind it is in video memory (icons_there, slot_of) and shows the frame's colour elsewhere.
; Changes: A, X, Y, u_a to u_f, u_ptr, and what low_cells changes.
draw_map:
	lda #1
	ldx #ROW_BOTTOM
	jsr menu_frame_rows
	jsl behind_list			; with a boss's room behind it
	; Labels
	ldx #0
	lda items_label
	inc
	beq @labels_done
	lda #TILE_LABELS | FRONT
:
	sta f:BWRAM + (UI_MAP + ROW_LABEL_ARMS * UI_MAP_ROW + ARMS_COL * 2),x
	clc
	adc #8
	sta f:BWRAM + (UI_MAP + ROW_LABEL_ITEMS * UI_MAP_ROW + ARMS_COL * 2),x
	sec
	sbc #7
	inx
	inx
	cpx #16
	bne :-
@labels_done:
	; The selector around the weapon
	lda hud_weapon
	bpl :+
	lda #0
:
	jsr column_of
	asl
	adc #(UI_MAP + ROW_ICON * UI_MAP_ROW + 0 * 2)
	sta <u_b
	tax
	; five rows of five cells
	ldy #0
@line_row:
	lda #5
	sta <u_c
@line_cell:
	phx
	tyx
	lda f:arms_line,x
	plx
	sta f:BWRAM,x
	inx
	inx
	iny
	iny
	dec <u_c
	bne @line_cell
	txa
	clc
	adc #UI_MAP_ROW - 10
	tax
	cpy #50
	bne @line_row
	ldx <u_b
	jsr icons_there
	bcs :+
	jsr no_hole			; without the icons there is no sprite behind the selector either
	bra @selector_done
:
	lda arms_count
	bne :+
	lda #LINE_CORNER
	sta f:BWRAM,x
	bra @selector_done
:
	lda #LINE_LEVEL
	sta f:BWRAM + 2 * UI_MAP_ROW,x
	lda #LINE_SLASH
	sta f:BWRAM + 4 * UI_MAP_ROW,x
@selector_done:
	; Each weapon
	ldy #0
@weapon:
	tya
	cmp arms_count
	bcs @weapons_done
	phy
	jsr weapon
	ply
	iny
	bra @weapon
@weapons_done:
	jsr draw_items
	jmp low_cells

; icons_there: Out: carry set = the icons can be seen: all are in video memory, and the list does not close. Changes A. Keeps X, Y.
icons_there:
	lda items_state
	eor #CLOSING
	cmp #1
	bcc :+
	lda items_icons
	cmp #HUD_WEAPONS_MAX
:
	rts

; no_hole: the four cells of an icon in the colour of the frame. In: X = their offset. Changes A. Keeps X, Y.
no_hole:
	lda #MENU_FILL
	sta f:BWRAM,x
	sta f:BWRAM + 2,x
	sta f:BWRAM + UI_MAP_ROW,x
	sta f:BWRAM + UI_MAP_ROW + 2,x
	rts

; weapon: numbers of a weapon, and the hole for its icon. The selected one has other digits, those on the line: a sprite stands behind them, so they
; come and go with the icons.
; In:      Y = weapon.
; Changes: A, X, Y, u_a, u_b, u_d, u_e, u_ptr.
weapon:
	tya
	asl
	sta <u_d			; weapon * 2
	tya
	jsr column_of
	asl
	adc #(UI_MAP + ROW_ICON * UI_MAP_ROW + 0 * 2)
	sta <u_e
	tax
	cpy hud_weapon
	beq @numbers
	jsr icons_there
	bcs :+
	jsr no_hole
	bra @signs
:
	lda #NOTHING
	sta f:BWRAM,x
	sta f:BWRAM + 2,x
	sta f:BWRAM + UI_MAP_ROW,x
	sta f:BWRAM + UI_MAP_ROW + 2,x
@signs:
	lda f:menu_level
	sta f:BWRAM + 2 * UI_MAP_ROW,x
	lda #MENU_SLASH
	sta f:BWRAM + 4 * UI_MAP_ROW,x
@numbers:
	jsr selected
	bne :+
	jsr icons_there			; the L comes with the icons, so the v does
	bcc @level
:
	lda f:menu_level + 2
	sta f:BWRAM + 2 * UI_MAP_ROW + 2,x
@level:
	; Level
	txa
	clc
	adc #2 * UI_MAP_ROW + 6
	tax
	ldy <u_d
	lda hud_level,y
	ldy #.loword(menu_digits)
	jsr menu_number
	; Ammunition
	ldy <u_d
	lda hud_max_ammo,y
	bne @shots
	ldx <u_e
	lda f:menu_none
	sta f:BWRAM + 3 * UI_MAP_ROW + 4,x
	lda f:menu_none + 2
	sta f:BWRAM + 3 * UI_MAP_ROW + 6,x
	jsr selected
	beq @none_on_line
	lda f:menu_none
	sta f:BWRAM + 4 * UI_MAP_ROW + 4,x
	lda f:menu_none + 2
	sta f:BWRAM + 4 * UI_MAP_ROW + 6,x
@bare:
	rts
@none_on_line:
	jsr icons_there
	bcc @bare
	lda f:line_none
	sta f:BWRAM + 4 * UI_MAP_ROW + 4,x
	lda f:line_none + 2
	sta f:BWRAM + 4 * UI_MAP_ROW + 6,x
	rts
@shots:
	lda <u_e
	clc
	adc #3 * UI_MAP_ROW + 6
	tax
	lda hud_ammo,y
	ldy #.loword(menu_digits)
	jsr menu_number
	lda <u_e
	clc
	adc #4 * UI_MAP_ROW + 6
	tax
	ldy #.loword(menu_digits)
	jsr selected
	bne :+
	jsr icons_there
	bcc @bare
	ldy #.loword(line_digits)
:
	phy
	ldy <u_d
	lda hud_max_ammo,y
	ply
	jmp menu_number

; selected: In: u_d = weapon * 2. Out: zero flag set = it is the selected one. Changes A. Keeps X, Y.
selected:
	lda hud_weapon
	asl
	cmp <u_d
	rts

; draw_items: holes for the pictures that are there, and the selector.
; Changes: A, X, Y, u_b, u_c, u_d, u_e.
draw_items:
	stz <u_e			; row on the screen
@row:
	lda <u_e
	clc
	adc items_first
	sta <u_c
	stz <u_b
@item:
	; Its place in the map
	lda <u_b
	asl
	asl
	asl
	adc #(UI_MAP + ROW_ITEMS * UI_MAP_ROW + ARMS_COL * 2)
	sta <u_d
	lda <u_e
	xba
	lsr
	clc
	adc <u_d
	sta <u_d
	tax
	; an item whose picture is there gets a hole, the present one the selector, and everything else the colour of the frame
	jsr place
	cmp items_at
	bne @plain
	cmp items_count
	bcs @line			; no items at all: a sprite stands behind the selector
	jsr @there
	bne @fill_box
@line:
	jsr icons_there			; it has points without colour: before the icons nothing stands behind them
	bcc @fill_box
	lda items_line
	inc
	beq @fill_box			; (NO_ROW)
	ldx <u_d
	ldy #4
	lda #TILE_LINE | 2 << 10 | FRONT
:
	sta f:BWRAM,x
	clc
	adc #4
	sta f:BWRAM + UI_MAP_ROW,x
	sec
	sbc #3
	inx
	inx
	dey
	bne :-
	bra @next
@plain:
	cmp items_count
	bcs @fill_box
	jsr @there
	bne @fill_box
	ldy #NOTHING
	bra @fill
@fill_box:
	ldy #MENU_FILL
@fill:
	ldx <u_d
	tya
	.repeat 4, i
	sta f:BWRAM + i * 2,x
	sta f:BWRAM + UI_MAP_ROW + i * 2,x
	.endrepeat
@next:
	inc <u_b
	lda <u_b
	cmp #COLUMNS
	beq :+
	jmp @item
:
	inc <u_e
	lda <u_e
	cmp #ROWS
	beq :+
	jmp @row
:
	rts
@there:	; zero = the picture of the item in column u_b of row u_c can be seen
	lda items_state
	bne :+
	jsr place
	asl
	tax
	jsr picture_of
	jsr slot_of
	lda #0
	bcs :+
	inc
:
	rts
