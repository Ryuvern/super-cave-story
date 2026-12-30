; Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
;
; The frame of the interface. Everything that the interface shows lies on layer 3 or is a sprite: status display, text box, fade, the rooms' names and
; the screens of the menus. The files beside this one draw it into copies in cartridge RAM. This one says in which order they come (ui_begin before
; the game's own sprites, ui_end last in the frame), sends the rows of layer 3's map that have changed, and tells the picture chip for each group of
; screen lines which part of the map it shows (the regions). In rooms with the Core's water, or with a boss on layer 2, layer 3 shows something of the
; room as well: water_room.
; Rules for all routines: ui.inc.
.include "ui.inc"
.include "snes.inc"
.include "menu.inc"
.include "../main/clock.inc"
KIND_WATER	= 3			; back_kind / 2 in a room with the Core's water (backgrounds.inc)
.import ui_tiles, ui_palettes
.import status_reset, status_needs, fade_reset
.import menu_draw, menu_regions		; menu.s
.global save_state
.import power_saving : far, power_early : far
.import saving_begin, saving_draw, saving_forget
.import colour_screens : abs		; the colour effects': TS and TMW of this frame
.import back_kind : abs			; the backgrounds': what the room has behind the level
.import behind_lines : abs
.import water_rows : abs, behind_first : abs, behind_screen : abs, behind_sent : abs, behind_wanted : abs, six_back : abs	; behind.s
.import back_water_again : abs, water_lines : abs
.import pause_state : far, sprites_wait : far, saving_word_row : far
.import status_new_place
.import beside_water, beside_water_off
.global water_here : far, water_lost : far, water_shown : far, rows_known : far, rows_ours : far, rows_due : far
.global behind_colours : far, behind_from : far, behind_to : far, behind_bits : far, behind_six : far
.import map_items : far

.segment "UIDP"
u_ptr:		.res 4			; long pointer
u_a:		.res 2			; scratch, any routine may change it
u_b:		.res 2
u_c:		.res 2
u_d:		.res 2
u_e:		.res 2
u_f:		.res 2
u_g:		.res 2
u_h:		.res 2
u_i:		.res 2
u_j:		.res 2
u_k:		.res 2

.segment "UIRAM"
ui_pressed:	.res 2			; buttons pressed since the last step
ui_sound:	.res 2
map_dirty:	.res UI_MAP_ROWS			; a byte per row of layer 3's map: not 0 = to be sent
map_first:	.res 2			; no dirty row before this one ...
map_last:	.res 2			; ... or after this one; less than map_first: none
region_y:	.res 2			; screen line the next region starts on
region_next:	.res 2			; where its entry goes, offset in bank $40
ui_kept:	.res 2			; bytes of this packet that the game has to leave for us: ui_begin took them from up_left, ui_end gives them back
.export ui_kept

REGION_BYTES	= 160			; space for the table: 31 entries
REGION_BYTES_MENU = 256
REGION_LINES_MAX = 127

.segment "BWREST" : far		; what is needed only now and then
ui_waited:	.res 2			; passes of the wait loop in ui_end
late_frames:	.res 2			; frames in which something has waited because they were late; 0 again when it comes
water_here:	.res 2			; not 0: something of the room is on our layer: HERE_...
water_lost:	.res 2			; not 0: a screen has written over its places in video memory. Negative: the pause's window lies there now
water_shown:	.res 2			; not 0: in this frame the lines without anything of ours show it
rows_known:	.res 2			; not 0: rows_ours is right, but for the rows that have changed in this frame
rows_ours:	.res SCREEN_MAP_ROWS		; a byte for each row that stands where the screen's rows are: not 0 = there is something in it

.segment "BWREST2" : far
region_stop:	.res 2			; the line behind the last one of region_screen
; The room's picture behind a boss who has layer 2 (src/bosses/body.s sets them, back_room clears the first one)
behind_colours:	.res 4			; not 0: there is one: address and bank of its record (BEHIND_TABLES)
behind_from:	.res 2			; the first of his lines in this frame,
behind_to:	.res 2			; ... and the line behind the last one
rows_due:	.res SCREEN_MAP_ROWS		; a byte for each of these rows: not 0 = there is something in it, but video memory does not have it yet (behind.s)
behind_bits:	.res 2			; the mode in which its rows of the map are in video memory (behind.s, MODE_...)
behind_six:	.res 2			; not 0: it has had palette 6

.segment UI_CODE
.a16
.i16

; ui_init: the interface starts from nothing: at power-on and whenever the game starts again (src/main/modes.s). Empty map, no box, no fade, no
; screen; the fixed tiles, the map and the colours are queued.
; In:      a packet for a dark screen: it queues more than a packet of a lit screen carries, and nobody looks whether an upload was refused.
; Changes: A, X, Y, u_ptr, everything of the interface. Queues.
ui_init:
	ldx #0
	lda #NOTHING
@map:
	sta f:BWRAM + UI_MAP,x
	inx
	inx
	cpx #UI_MAP_ROWS * UI_MAP_ROW
	bne @map
	lda #UI_MAP_ROWS
	sta map_first
	stz map_last
	stz ui_pressed
	stz ui_sound
	stz menu_on
	stz menu_next
	lda #0
	sta map_items
	sta behind_bits
	sta behind_six
	jsl cells_forget
	jsl box_reset
	jsr status_reset
	jsr fade_reset
	jsr saving_forget

	; the uploads of the list below. A row of it is laid out as up_src to up_size are, so the fields are copied as they stand
	ldx #.loword(@jobs)
	stx <u_ptr
	lda #^@jobs
	sta <u_ptr + 2
	ldy #0
@job:
	ldx #0
@field:
	lda [<u_ptr],y
	sta <up_src,x
	iny
	iny
	inx
	inx
	cpx #JOB_BYTES
	bne @field
	lda <up_bank + 1
	and #$00FF
	phy
	jsl fupload
	ply
	cpy #@jobs_end - @jobs
	bne @job
	rtl

.macro JOB source, kind, dest, size
	.faraddr source
	.byte kind
	.word dest, size
.endmacro
@jobs:
	JOB ui_tiles, UP_VRAM, VRAM_BG3_CHR, TILES_FIXED * 16
	JOB BWRAM + UI_MAP, UP_VRAM, VRAM_BG3_MAP, UI_MAP_ROWS * UI_MAP_ROW
	JOB menu_tiles, UP_VRAM, VRAM_BG3_CHR + TILE_MENU * 8, TILES_MENU * 16
	JOB BWRAM + UI_MAP, UP_VRAM, VRAM_BG3_MAP + UI_MAP_ROWS * 32, (64 - UI_MAP_ROWS) * UI_MAP_ROW	; the rows that stay empty
	JOB ui_palettes, UP_CGRAM, 0, 64
@jobs_end:

; ui_begin: the first half of the interface's frame: moves everything one step when one is due, then adds the sprites that must be in front of all
; others: "Saving", the face or the item in the box, the weapon icons. Called before the game adds sprites of its own; ui_end belongs to it.
; Out:     up_left is smaller by ui_kept bytes, which the display needs at the end of the frame. ui_end gives them back.
; Changes: A, X, Y, ui_pressed (0 after a step), spr_who, u_a to u_e, the variables of display, fade, name and box. Queues.
ui_begin:
	lda <pad_pressed
	tsb ui_pressed
	lda #WHO_PLAYER			; the class of all our sprites: never left out
	sta <spr_who
	; (an open screen: no display and no fade move, only the credits have steps of their own)
	lda <step50
	beq @sprites			; no step in this frame
	lda menu_on
	bne @menu
	jsr status_step
	jsr fade_step
	jsr name_step
	bra @text
@menu:
	cmp #SCREEN_CREDITS
	bne @screen
	jsr credits_step		; with the fade. There is no text box then: its memory is the list's
	bra @stepped
@screen:
	lda menu_leaving
	bne @stepped			; it has been left: its text stands as it is until the room is back
@text:
	jsr text_step
@stepped:
	stz ui_pressed
@sprites:
	jsr saving_begin		; first: in front of all others
	lda menu_on
	cmp #SCREEN_CREDITS
	beq @credits
	jsr text_begin
	lda menu_on
	bne ui_begin_done		; the open screen adds its own
	jsr status_begin
	; The original draws the status display and the boss's bar in the step that changes them. Our rows and tiles of them are the last jobs of the frame, so
	; the room's pictures, which come before, find that much less room. Only what changes in this frame counts
	jsr status_needs
	cmp <up_left
	bcs ui_begin_done
	sta ui_kept
	eor #$FFFF
	sec
	adc <up_left
	sta <up_left
	bra ui_begin_done
@credits:
	jsr credits_climbed		; a frame without a step, too
	jsr credits_sprites
ui_begin_done:
	lda f:pause_state
	beq :+
	jsl sprites_wait
:
	rtl

; ui_end: the second half: draws what has changed since the last frame and queues it. The last thing in the frame, so that it takes what room the
; game has left in the packet. Also here: one step of saving a game, because now the time that is left is known.
; Out:     ui_sound = the sounds that the drawing asks for. It is cleared first: those of ui_begin have been taken by then (src/main/frame.s), and
;          these are heard in the next frame.
; Changes: A, X, Y, the scratch, everything of the interface, and the packet's layers and HDMA channels 3 and 4. Queues.
ui_end:
	stz ui_sound
	lda ui_kept
	beq :+
	clc
	adc <up_left
	sta <up_left
	stz ui_kept
:
	; The last packet's uploads read our buffers in BW-RAM. The main CPU is done with them when it has shown as many packets
	; as were published. With the game's own work before this, there is nothing left to wait for.
	ldx #0
	bra @test
@wait:
	inx
@test:
	lda sh_frames
	cmp sh_shown
	bne @wait
	txa
	sta ui_waited
	lda power_early			; the first seconds of a ROM with the FXPak key (settings.s)
	beq :+
	dec
	sta power_early
:
	lda save_state			; a game or the settings are being saved: the next step
	beq @saved
	UNLESS_LATE CLOCK_SAVE, @late
@save:
	IN_TIME
	jsl power_saving		; fsave_step, and what the FXPak Pro needs (settings.s)
	bra @saved
@late:
	jsr put_off
	bcs @save
@saved:

	; From here on the order matters: who draws later stands over what is there already, and the regions come when all rows are known
	ldx menu_on
	bne ui_end_menu
	lda fade_state			; the fade and a name need what the water has between the display's cells
	ora name_left
	beq :+
	jsr beside_water_off
:
	jsr water_room
	jsr fade_draw
	jsr status_draw
	jsr name_draw
	jsr text_draw
	jsr saving_draw			; last: its word stands over what the others have written
	jsl water_rows
	jsr beside_water
	jsr teeth_draw
	jsr regions
	jsr line_layers
	lda fade_state
	cmp #FADE_DONE
	bne :+
	ldx <pkt_base
	lda #LAYERS_FADED		; the room is gone; what shines through the box's jagged edge is colour 0
	sta f:BWRAM + PKT_LAYERS,x
:
	; Text first: a line of the map must not show tiles that have not arrived
	jsr text_send
	bcs @covered
	jsr map_send
	jsr icons_early
@covered:
	jsr rims_there
	; A fade in that begins over a room without a fade before it: the room is covered from its first picture on, as in the original. When the cells were put off, or have found no
	; room in a full first packet, that picture is colour 0 alone
	lda fade_state
	cmp #FADE_MOVING
	bne ui_end_done
	lda fade_count
	bne ui_end_done
	lda fade_in_out
	beq ui_end_done
	lda fade_redraw
	bne @dark
	lda map_first
	cmp #SCREEN_MAP_ROWS
	bcs ui_end_done
@dark:
	ldx <pkt_base
	lda #LAYERS_FADED & ~$10	; layer 3 without the sprites
	sta f:BWRAM + PKT_LAYERS,x
ui_end_done:
	rtl
; ui_end_menu: ui_end's other way, while a screen around the game is open: that screen draws itself, and the display and the fade are away.
; In:      X = menu_on.
ui_end_menu:	; a screen around the game is open
	lda palettes_lost
	and #AIR_COLOURS | AIR_LENT
	cmp #AIR_COLOURS
	bne @screen
	phx
	jsr air_gives			; it may need the palette that AIR's mark has had
	bcs :+
	lda f:pause_state		; the pause brings the mark's colours back itself, so what is said of them has to stay
	beq :+
	lda #AIR_COLOURS | AIR_LENT
	tsb palettes_lost
:
	plx
@screen:
	; water_lost: the screen writes over the places of the water or of a boss's picture, so they have to come again afterwards
	txa
	sta water_lost
	lda #0
	sta water_shown
	cpx #SCREEN_CREDITS
	bne :+
	sta rows_known
	jsr credits_draw
	jsr regions
	bra ui_end_done
:
	jsl behind_first
	jsr text_draw
	ldx menu_on
	jsr menu_draw
	jsr saving_draw
	jsl behind_screen
	jsr text_send
	bcs :+
	jsr map_send
:
	jsl behind_sent
	jsr regions
	bra ui_end_done

; rims_there: the bars' own rows (status.s, own_rows) have just been taken back from an item box or a question. When they have found no room in this packet, video memory still has the box there: this picture
; shows the bars' natural rows, without their outer lines. Else a line of the box stands across the screen for one frame, and the numbers are cut.
; In:      rows_own: 0 = the display does not have these rows, 1 = it has them, not known yet whether they were sent, 2 = they were.
; Changes: A, X, Y, the scratch, rows_own (1 becomes 2, or stays 1 when they were refused; the table of the regions is built a
;          second time then).
rims_there:
	lda rows_own
	cmp #1
	bne @done
	lda map_dirty + ROW_LEVEL_RIM
	ora map_dirty + ROW_LEVEL_RIM + 1	; three rows, a byte each
	beq :+
	stz rows_own
	jsr regions
	stz rows_own
:
	inc rows_own
@done:
	rts

; put_off: a step of a fade, a whole line or a step of saving finds too little time left in the frame (UNLESS_LATE) and waits for the next
; one: only what is seen, no script waits for it. In a room whose frames are all late it must come too: after LATE_MOST frames.
; Out:     carry clear = wait, carry set = now. Who then does it says IN_TIME, which starts the count again.
; Changes: A, late_frames. Keeps X, Y.
LATE_MOST	= 3
put_off:
	lda f:late_frames
	inc
	cmp #LATE_MOST + 1
	bcs :+
	sta f:late_frames
:
	rts

; ---------------------------------------------------------------- map

; map_touch: a row of the map's copy has changed: map_send sends it at the end of the frame.
; In:      A = row, 0 to UI_MAP_ROWS - 1.
; Changes: map_dirty, map_first, map_last. Keeps A, X, Y.
map_touch:
	cmp map_first
	bcs :+
	sta map_first
:
	cmp map_last
	bcc :+
	sta map_last
:
	phx
	tax
	sep #$20
	.a8
	inc map_dirty,x
	bne :+
	inc map_dirty,x			; 256 changes, none of them sent yet: still not 0
:
	rep #$20
	.a16
	txa
	plx
	rts

; map_touch_screen: the same for all rows that stand where the screen's rows are: the fade, a screen that opens or closes.
; Changes: A, map_dirty, map_first, map_last. Keeps X, Y.
map_touch_screen:
	stz map_first
	lda map_last
	cmp #SCREEN_MAP_ROWS - 1
	bcs :+
	lda #SCREEN_MAP_ROWS - 1
	sta map_last
:
	lda #$0101
	.repeat SCREEN_MAP_ROWS / 2, i
	sta map_dirty + i * 2
	.endrepeat
	rts

; map_send: the changed rows go into the packet, neighbours together in one upload. Rows that find no room stay marked for the next frame.
; Changes: A, X, Y, u_a, u_b, map_dirty, map_first, map_last. Queues.
map_send:
	ldx map_first
	cpx #UI_MAP_ROWS
	bcs @done
@look:
	cpx map_last
	beq :+
	bcs @clean
:
	lda map_dirty,x
	and #$00FF
	bne @start
	inx
	bra @look
@start:
	stx <u_a			; first row of the run
@run:
	inx
	cpx #UI_MAP_ROWS
	beq @send
	lda map_dirty,x
	and #$00FF
	bne @run
@send:
	stx <u_b			; first row behind it
	; the run goes out in one piece: a row is 64 bytes in cartridge RAM and 32 words in video memory
	lda <u_a
	xba				; * 64
	lsr
	lsr
	tay
	clc
	adc #UI_MAP
	sta <up_src
	tya
	lsr
	adc #VRAM_BG3_MAP
	sta <up_dest
	lda <u_b
	sec
	sbc <u_a
	xba
	lsr
	lsr
	sta <up_size
	lda #^BWRAM
	sta <up_bank
	lda #UP_VRAM
	jsl fupload
	bcs @refused
@sent:	ldx <u_a
	sep #$20
	.a8
@unmark:
	stz map_dirty,x
	inx
	cpx <u_b
	bne @unmark
	rep #$20
	.a16
	bra @look
@done:
	rts
@clean:
	lda #UI_MAP_ROWS
	sta map_first
	stz map_last
	rts
@refused:
	lda <u_a
	sta map_first
	cmp #ROW_TEXT			; a face comes, and the text's rows with its hole do not fit behind it: those of the box's three lines may,
	bne @off			; and the two of the line under the box, which nobody sees yet, go in the next frame
	lda <u_b
	cmp #ROW_BOX_END
	bne @off
	lda box_ring
	ora box_scroll
	bne @off
	lda #ROW_BOX_END - 2
	sta <u_b
	lda #(ROW_BOX_END - 2 - ROW_TEXT) * UI_MAP_ROW
	sta <up_size
	lda #UP_VRAM
	jsl fupload
	bcc @sent
@off:	rts

; copy_rom: copies from the ROM to bank $40 with the SA-1's own DMA and waits until it is done.
; In:      u_ptr = source, a long pointer to an even address. X = destination in bank $40, A = bytes.
; Changes: A, Y. Keeps X.
copy_rom:
	tay
	sep #$20
	.a8
	lda #$84			; on, ROM to BW-RAM
	sta DCNT
	lda <u_ptr
	sta SDA
	lda <u_ptr + 1
	sta SDA + 1
	lda <u_ptr + 2
	sta SDA + 2
	sty DTC
	stx DDA
	lda #^BWRAM
	sta DDA + 2			; starts it
@wait:
	lda CFR
	and #$20
	beq @wait
	sta CIC
	stz DCNT
	rep #$20
	.a16
	rts

; ---------------------------------------------------------------- regions: which part of the map each group of screen lines shows

; Layer 3's scroll registers get new values on certain lines, from a table that lies in the packet and is read by HDMA channel
; 4: number of lines, x scroll, y scroll. The packet is not written again while it is shown, so the table needs no copy.

; region: the next lines of the screen show the map from pixel row Y on, moved left by X. One region follows the other from the screen's top to
; its bottom: region_y is the line on which this one begins, region_next the place of its entry in the table.
; In:      A = lines (0 = none), X = x scroll, Y = pixel row of the map.
; Changes: A, X, Y, u_a, u_b, region_y, region_next.
region:
	ora #0
	beq @none
	cmp #REGION_LINES_MAX + 1
	bcs @long
	sta <u_a			; one entry, as nearly always: 90 cycles instead of 130. While the display slides there are twelve in each frame
	stx <u_b
	ldx region_next
	sta f:BWRAM,x
	tya
	clc
	sbc region_y			; register = row - line - 1, because line 0 of the picture is never seen
	sta f:BWRAM + 3,x
	lda <u_b
	sta f:BWRAM + 1,x
	lda <u_a
	clc
	adc region_y
	sta region_y
	txa
	adc #5				; carry is clear
	sta region_next
@none:	rts
@long:	sta <u_a
	stx <u_b
	tya
	clc
	sbc region_y
	tay
@part:
	lda <u_a
	beq @done
	cmp #REGION_LINES_MAX + 1
	bcc :+
	lda #REGION_LINES_MAX
:
	ldx region_next
	sta f:BWRAM,x
	pha
	clc
	adc region_y
	sta region_y
	lda <u_b
	sta f:BWRAM + 1,x
	tya
	sta f:BWRAM + 3,x
	txa
	clc
	adc #5
	sta region_next
	lda <u_a
	sec
	sbc 1,s
	sta <u_a
	pla
	bra @part
@done:
	rts

; region_screen: from region_y down to screen line A the map's rows show at their natural place: row 0 at the top of the screen. Where they are empty
; the room shows, if something of it is on our layer: the Core's water, or the picture behind a boss who has layer 2, but that only on his lines.
; In:      A = the line behind the last one, not above region_y.
; Changes: A, X, Y, u_a, u_b, region_y, region_next, region_stop; with something of the room on the layer also u_d to u_h.
region_screen:
	pha
	lda water_shown
	bne :+
	pla
; region_plain: the same without looking for empty rows. In: A = a line that is not above region_y. Changes A, X, Y, u_a, u_b, region_y, region_next.
region_plain:
	sec
	sbc region_y
	ldx #0
	ldy region_y
	jmp region
:
	cmp #HERE_BEHIND
	beq :+
	pla
	jmp region_rows
:
	pla
	; The room's picture shows on the boss's lines alone, behind_from to behind_to. So there are three parts: above him as the rows are, his
	; own lines, below him as the rows are. Each part ends at region_stop at the latest
	sta region_stop
	lda behind_from
	jsr region_stops
	bcs :+
	jsr region_plain
:
	ldx menu_on
	bne @all			; no boss bar
	lda rows_ours + BOSS_ROW
	and #$00FF
	beq @all
	; The bar needs only some lines of its three rows
	lda #BOSS_ROW * 8
	cmp behind_to
	bcc @bar
@all:
	lda behind_to
	jsr region_stops
	bcs :+
	jsr region_rows
:
	lda region_stop
	jsr region_stops
	bcs :+
	jmp region_plain
:
	rts
@bar:
	jsr region_stops
	bcs :+
	jsr region_rows
:
	lda #BOSS_ROW * 8 + BOSS_BOX	; on his lines the bar is without its darker teeth, whose cells have nothing of the picture (behind.s, below: the same)
	cmp behind_to
	bcc :+
	lda behind_to
:
	jsr region_stops
	bcs :+
	jsr region_behind
:
	lda #BOSS_ROW * 8 + BOSS_BOX_TO
	jsr region_stops
	bcs :+
	jsr region_plain
:
	lda behind_to
	jsr region_stops
	bcs :+
	jsr region_behind
:
	lda region_stop
	jsr region_stops
	bcs :+
	jmp region_plain
:
	rts

; region_stops: a border between two parts, for region_screen.
; In:      A = a line.
; Out:     A = it, or region_stop when that comes first. Carry set = the table is there already: no lines before it.
; Keeps:   X, Y.
region_stops:
	cmp region_stop
	bcc :+
	lda region_stop
:
	cmp region_y
	beq :+
	bcc @none
	clc
:	rts
@none:	sec
	rts

; region_rows: from region_y down to line A row by row: rows in which we have something as they are, empty ones with the room. Neighbours of
; one kind become one region.
; In:      A = a line. rows_ours = what is in the rows (behind.s, water_rows).
; Changes: X, Y, u_a, u_b, u_d to u_h, region_y, region_next.
region_rows:
	pha
@rows:
	lda region_y
	cmp 1,s
	bcs @end
	lsr
	lsr
	lsr
	tax
	lda rows_ours,x
	and #$00FF
	sta <u_a
	; how many rows behind it are of the same kind, down to line A at most
@same:
	inx
	txa
	asl
	asl
	asl
	cmp 1,s
	bcs @cut
	lda rows_ours,x
	and #$00FF
	cmp <u_a
	beq @same
	txa
	asl
	asl
	asl
	bra @lines
@cut:
	lda 1,s
@lines:
	ldx <u_a
	beq @room
	jsr region_plain
	bra @rows
@room:
	jsr region_behind
	bra @rows
@end:
	pla
	rts

; region_behind: from region_y down to line A the layer shows the room: the Core's water, or the picture behind a boss.
; In:      A = a line below region_y.
; Changes: A, X, Y, u_d to u_h (the backgrounds' scratch lies there), region_y, region_next.
region_behind:
	sec
	sbc region_y
	pha
	tay
	lda water_shown
	cmp #HERE_BEHIND
	beq @picture
	lda region_y
	ldx region_next
	jsl water_lines			; (our scratch is lost)
	bra :+
@picture:
	lda region_y
	ldx region_next
	jsl behind_lines
:
	stx region_next
	pla
	clc
	adc region_y
	sta region_y
	rts

; regions: the table for this frame: which part of the map each group of screen lines shows. In most frames one of four ready tables in the ROM
; does; while something moves or a box is there it is built, in this order: the open screen's regions, or the display's; a box at the top; item box
; and question; a box at the bottom; the boss's bar; the rest of the screen.
; Out:     HDMA channel 4 of this packet. Without room for the table the packet has none.
; Changes: A, X, Y, u_a to u_i, region_y, region_next, region_stop; with an open screen the scratch and what that screen's regions change
;          (menu_regions, which may queue).
regions:
	lda menu_on
	ora box_on
	bne @list
	lda water_shown
	bne @list
	lda status_slide
	beq :+
	lda status_shown
	bne @list			; the ammunition moves, also while he blinks
:	jsr bars_show
	bcc :+
	lda #LINES_BARS - LINES_PLAIN
:
	sta <u_a
	; Most frames of the game: every line at its natural place, but for those of the bars that stand in other rows. Nothing of that depends on the frame, so it
	; is one of four ready tables, and the channel reads it where it stands, in bank 0 of the ROM
	jsr boss_shows
	bcc :+
	lda #4
:
	ora <u_a
	tay
	lda pause_state
	bne @copy
	lda lines_tables,y
	jmp regions_there
@copy:	; the pause puts its window into the table
	lda lines_tables + 2,y
	jsl farena_take
	bcs @full
	stx <u_b
	lda lines_tables,y
	adc lines_tables + 2,y		; from the last word to the first one. Carry is clear
	dec
	dec
	pha
	txa
	adc lines_tables + 2,y
	tax
	lda lines_tables + 2,y
	ply
@word:	dex
	dex
	pha
	lda a:0,y
	sta f:BWRAM,x
	dey
	dey
	pla
	dec
	dec
	bne @word
	lda <u_b
	jmp regions_send
@full:
	rts
@list:
	lda menu_on
	cmp #SCREEN_CREDITS		; a single region, and at a door the whole map must find room beside it
	bne :+
	lda #0
	bra @bytes
:
	ora water_shown
	beq @bytes
	lda #REGION_BYTES_MENU - REGION_BYTES
@bytes:
	clc
	adc #REGION_BYTES
	jsl farena_take
	bcc :+
	jmp regions_none
:
	stx region_next
	phx
	stz region_y

	ldx menu_on
	beq :+
	jsr menu_regions
	bra @no_slide
:
	jsr status_regions
@no_slide:
	lda box_on
	beq @rest
	lda box_high
	beq :+
	lda #BOX_HIGH_Y
	jsr region_box
:
	lda prompt_on
	ora picture_on
	beq @no_prompt
	; Item box and Yes/No. While Yes/No rises, its rows stand lower; the box below covers their end.
	lda menu_on
	bne @prompt_list
	lda #PROMPT_Y
	jsr region_screen
	lda #ROW_PROMPT * 8
	ldx picture_on
	bne :+				; the item box stands still beside it (prompts_map)
	sec
	sbc prompt_rise
:
	tay
	lda #BOX_LOW_Y - PROMPT_Y
	bra @prompt_rows
@prompt_list:	; there these rows hold a part of the open screen, too
	lda #LIST_PROMPT_Y
	jsr region_screen
	ldy #ROW_PROMPT * 8
	lda #BOX_LOW_Y - LIST_PROMPT_Y
@prompt_rows:
	ldx #0
	jsr region
@no_prompt:
	lda box_high
	bne @rest
	lda #BOX_LOW_Y
	jsr region_box
@rest:
	lda menu_on
	bne @no_boss
	jsr boss_shows			; (not with a prompt)
	bcc @no_boss
	lda box_on
	beq @boss
	lda box_high
	beq @no_boss
@boss:	lda #BOSS_LINE
	jsr region_screen
	lda #1
	ldx #0
	ldy #ROW_BOSS_LINE * 8 + (BOSS_LINE & 7)
	jsr region
@no_boss:
	lda #SCREEN_H
	jsr region_screen
regions_end:	; the list of items comes here from its regions while it is not there yet: no box either
	ldx region_next
	lda #0
	sta f:BWRAM,x			; end of the table

	pla
regions_send:	; A = the table's place in the packet's own part of cartridge RAM (farena_take): the main CPU sees that at PKT_WINDOW
	clc
	adc #PKT_WINDOW
regions_there:	; A = its address in bank 0
	ldx <pkt_base
	sta f:BWRAM + PKT_HDMA_TABLES + (HDMA_BG3_SCROLL - HDMA_FIRST) * 2,x
	lda f:BWRAM + PKT_HDMA,x	; the colour effects may have channels of their own
	ora #HDMA_BG3_BIT
	sta f:BWRAM + PKT_HDMA,x
regions_none:	; (credits.s comes here, too)
.export regions_none
	rts

; bars_show: does the display have lines on this picture that come from the bars' own rows (status.s, own_rows)?
; Out:     carry set = yes. Carry clear = no, and A = 0. They blink with the player after a hit.
; Keeps:   X, Y.
bars_show:
	lda status_shown
	beq @no
	lda rows_own
	beq @no
	lda hud_hurt			; they blink with him
	bne @away
	sec
	rts
@away:	lda #0
@no:	clc
	rts

; boss_shows: the same for the one line of the boss's bar.
; Out:     carry set = yes. Carry clear = no, and A = 0.
; Keeps:   X, Y.
boss_shows:
	lda rows_own
	beq @no
	lda seen_boss
	cmp #$FFFE			; not drawn
	bcs @away
	sec
	rts
@away:	lda #0
@no:	clc
	rts

; status_regions: the display's part of the table, down to the health bar: the lines of the bars that lie in rows of their own, and while weapons
; change the rows of ammunition, level and experience, which move sideways.
; In:      region_y = 0, status_slide = how far they have moved (0 = they stand).
; Changes: A, X, Y, u_a, u_b, u_c (the movement), region_y, region_next, region_stop; with water or a boss's picture on the layer also u_d to u_h.
.global rows_own
.import seen_boss
status_regions:
	lda status_shown
	beq @done
	ldx status_slide
	lda fade_state			; its cells stand on these rows, too
	beq :+
	ldx #0
:
	stx <u_c
	jsr bars_show
	bcs @bars
	lda <u_c
	beq @done
	lda #ROW_AMMO * 8
	jsr region_screen
	jsr @moved
	lda #(ROW_LEVEL + 1 - ROW_AMMO) * 8
	ldy #ROW_AMMO * 8
	jmp region
@done:
	rts
@bars:
	; the bars, line by line, from the list bars_parts: first the three pieces of level and experience, then the three of the health
	lda #ROW_AMMO * 8
	jsr region_screen
	jsr @moved
	lda #(ROW_LEVEL - ROW_AMMO) * 8
	ldy #ROW_AMMO * 8
	jsr region
	ldy #0
@line:
	cpy #3 * 4
	bcc :+
	stz <u_c			; the health does not move
:
	phy
	jsr @moved
	lda bars_parts,y
	pha
	lda bars_parts + 2,y
	tay
	pla
	jsr region
	pla
	clc
	adc #4
	tay
	cpy #6 * 4
	bne @line
	rts
@moved:	lda #0
	sec
	sbc <u_c
	tax
	rts
.segment "RODATA"
bars_parts:	; lines, first line of the map
	.word 1, ROW_LEVEL_RIM * 8, 5, ROW_LEVEL * 8 + 1, 2, ROW_LEVEL_RIM * 8 + 6
	.word 1, ROW_HEALTH_RIM * 8, 5, ROW_HEALTH * 8 + 1, 2, ROW_HEALTH_RIM * 8 + 6
; The tables for the frames in which nothing else is moved: number of lines, x, y (row - line - 1; the value stays until the next entry). LINE_ENTRY lines, first line of the
; screen, row of the map that belongs there
.macro LINE_ENTRY lines, line, row
	.byte lines
	.word 0, .loword((row) - (line) - 1)
.endmacro
.macro BARS_LINES
	LINE_ENTRY ROW_LEVEL * 8, 0, 0
	LINE_ENTRY 1, ROW_LEVEL * 8, ROW_LEVEL_RIM * 8
	LINE_ENTRY 5, ROW_LEVEL * 8, ROW_LEVEL * 8
	.assert ROW_HEALTH_RIM - ROW_HEALTH = ROW_LEVEL_RIM - ROW_LEVEL, error
	LINE_ENTRY 3, ROW_LEVEL * 8, ROW_LEVEL_RIM * 8		; the level's last two and the health's first
	LINE_ENTRY 5, ROW_LEVEL * 8, ROW_LEVEL * 8
	LINE_ENTRY 2, ROW_LEVEL * 8, ROW_LEVEL_RIM * 8
.endmacro
BARS_END	= (ROW_HEALTH + 1) * 8
BOSS_LINE	= BOSS_ROW * 8 + 9	; the first line of the red
lines_plain:
	LINE_ENTRY 1, 0, 0
	.byte 0
lines_boss:
	LINE_ENTRY 127, 0, 0
	LINE_ENTRY BOSS_LINE - 127, 0, 0
	LINE_ENTRY 1, BOSS_LINE, ROW_BOSS_LINE * 8 + (BOSS_LINE & 7)
	LINE_ENTRY 1, 0, 0
	.byte 0, 0
.export lines_bars
lines_bars:
	BARS_LINES
	LINE_ENTRY 1, 0, 0
	.byte 0
lines_both:
	BARS_LINES
	LINE_ENTRY 127, 0, 0
	LINE_ENTRY BOSS_LINE - BARS_END - 127, 0, 0
	LINE_ENTRY 1, BOSS_LINE, ROW_BOSS_LINE * 8 + (BOSS_LINE & 7)
	LINE_ENTRY 1, 0, 0
	.byte 0, 0
lines_end:
LINES_PLAIN	= 0			; places in lines_tables
LINES_BARS	= 8
lines_tables:	; where, and how many bytes
.assert ^lines_plain = 0 .and .loword(lines_plain) >= $8000, lderror, "channel 4 reads bank 0, and an address below PKT_WINDOW is none"
	.word .loword(lines_plain), lines_boss - lines_plain
	.word .loword(lines_boss), lines_bars - lines_boss
	.word .loword(lines_bars), lines_both - lines_bars
	.word .loword(lines_both), lines_end - lines_both
.assert ((lines_boss - lines_plain) | (lines_bars - lines_boss) | (lines_both - lines_bars) | (lines_end - lines_both)) & 1 = 0, error, "they are copied in words"
.segment UI_CODE

; region_box: the text box: the upper edge of its frame, three lines of the ring of four, the lower edge. Without a frame the letters stand
; one point further right in their tiles, because the first one has an edge at its left: the map moves one point more (box_edge = 1).
; In:      A = the screen line on which it begins.
; Changes: A, X, Y, u_a to u_d, region_y, region_next, region_stop; with water or a boss's picture on the layer also u_e to u_h.
region_box:
	jsr region_screen
	lda box_edge
	clc
	adc #MAP_SHIFT
	sta <u_d
	; While a fade runs behind the box, the lines with the jagged teeth lie in rows of their own, with the fade between the teeth (box_cuts.s)
	lda teeth_on
	beq :+
	lda #TEETH_LINES
	ldx #0
	ldy #ROW_TEETH * 8 + (BOX_LOW_Y & 7)
	jsr region
	lda #8 - TEETH_LINES
	ldx #MAP_SHIFT
	ldy #ROW_BOX * 8 + TEETH_LINES
	bra @edge
:
	lda #8
	ldx #MAP_SHIFT
	ldy #ROW_BOX * 8
@edge:
	jsr region
	; The four lines of text are a ring: the first one that shows is number box_ring, box_scroll points of it have gone. Down to the ring's end
	; that is one region, and what is still missing of the window comes from the ring's beginning
	lda box_ring
	asl
	asl
	asl
	asl
	clc
	adc box_scroll
	sta <u_c			; first pixel row of the ring that shows
	clc
	adc #ROW_TEXT * 8
	tay
	lda #4 * LINE_H
	sec
	sbc <u_c			; rows until the ring starts again
	cmp #WINDOW_H
	bcc :+
	lda #WINDOW_H
:
	pha
	ldx <u_d
	jsr region
	pla
	eor #$FFFF
	sec
	adc #WINDOW_H
	ldx <u_d
	ldy #ROW_TEXT * 8
	jsr region
	ldx #MAP_SHIFT
	ldy #ROW_BOX_END * 8
	lda teeth_on
	beq :+
	lda #8 - TEETH_LINES
	jsr region
	lda #TEETH_LINES
	ldx #0
	ldy #(ROW_TEETH + 1) * 8 + ((BOX_LOW_Y + BOX_H - TEETH_LINES) & 7)
	jmp region
:
	lda #8
	jmp region

; ---------------------------------------------------------------- the Core's water
; In two rooms the lower rows of layer 3's map have a picture of water, and there are tiles and colours for it, all of it the backgrounds'. The rows of the
; screen in which we have nothing show it in front of the level, as the original does. Its three colours need one of our eight palettes: number 4, which
; the health bar goes without there (status.s, water_here).

; Behind a boss who has layer 2 the same rows have the room's picture (src/bosses/behind.py). Its tiles lie among the boss's and its rows above the
; pause's window, so no screen writes over them; its colours come on every line anew (behind.s).

; water_room: once per frame without a screen, before anything is drawn: does our layer show something of the room, and does it still have its
; tiles and colours? A room that begins, a boss who comes or goes and a screen that has just closed are noticed here.
; Out:     water_here = 0, HERE_WATER or HERE_BEHIND. What finds no room in the packet is tried again in the next frame.
; Changes: A, X, Y, u_a, u_e, u_h, u_ptr, water_lost, water_shown, rows_known, water_dark, behind_bits, behind_six, light_of; at a change also
;          everything that status_new_place starts anew. Queues.
; Cost:    34 cycles in a room without any of it.
WATER_COLOURS	= 4 * 4 + 1		; the first of the three
water_room:
	lda behind_colours
	bne @behind
	lda back_kind
	cmp #KIND_WATER * 2
	beq @here
	lda water_here
	bne @left
	rts
@left:	; another room, or the boss has gone: our palettes come back, and 6 has the fade's cells
	jsl six_back
	bcs @wait
	ldx #.loword(ui_palettes) + WATER_COLOURS * 2
	lda #^ui_palettes
	jsr water_colours
	bcs @wait
	lda #0
	sta water_shown
	sta rows_known
	bra @change
@here:	; a room's tiles and colours of water come with its other pictures; after a screen they come again
	lda water_here
	beq @new
	cmp #HERE_BEHIND		; from a boss's room straight here, by a saved game
	beq @other
	lda water_lost
	beq @wait
	bmi @wait			; the pause gives them back itself (pause.s)
	jsl back_water_again
	bcs @wait
	jsr water_dark_again
	lda #0
	sta water_lost
@wait:
	rts
@other:
	jsl six_back
	bcs @wait
	lda #0
@new:
	sta water_lost
	inc
@change:
	sta water_here
	jmp status_new_place		; the health bar without palette 4, or with it
@behind:
	lda fade_state			; it does not show in a fade, whose cells have palette 6
	bne @fade
	lda name_left			; nothing of what the routine asks, and it has both palettes: so it is in nearly every frame of the fight
	ora f:saving_word_row
	ora box_on
	ora f:pause_state
	ora f:behind_bits
	ora water_lost
	bne :+
	lda water_here
	bne @wait
:
	jsl behind_wanted
	bra @dressed
@fade:
	jsl six_back
@dressed:
	bcs @wait			; no room: the next frame tries again
	lda #0
	sta water_lost
	lda water_here
	bne @wait
	lda #HERE_BEHIND
	bra @change

; water_colours: palette 4 gets three colours.
; In:      A = bank, X = address of the three.
; Out:     carry set = refused.
; Changes: A, X. Keeps Y. Queues.
water_colours:
	stx <up_src
	sta <up_bank
	lda #WATER_COLOURS
	sta <up_dest
	lda #6
	sta <up_size
	lda #UP_CGRAM
	jsl fupload
	rts

; line_layers: on some lines the screen has other layers than on the rest. HDMA channel 3 writes four registers there: TM, TS, TMW, TSW. A frame that
; needs none of it has no table and costs 40 to 53 cycles.
; Out:     HDMA channel 3 of this packet. Without room for the table all lines have the room's layers.
; Changes: A, X, Y, the scratch.
; The kinds of lines:
;   LINES_ROOM	The room's own layers.
;   LINES_FADED	While the screen fades, the layers under the box, too, must go at some moment, because the fade's cells cannot reach the six pixels
;		beside it and its jagged edge. When the fade has covered half of what surrounds the box, its lines lose the room; colour 0 stays.
;   LINES_OURS	Water is tinted in a window that cuts the sprites out of the main screen (src/colour). Ours would be tinted, too, and lie behind the
;		level, so on their lines no sprite is cut out.
;   LINES_CUT	A fade beside a low box: on its lines the window takes the room's layers and the sprites away where the fade has passed (box_cuts.s).
LINES_ROOM	= 0			; offsets in line_kinds
LINES_FADED	= 4
LINES_OURS	= 8
LINES_CUT	= 12
CUT_LAYERS	= $1313			; TMW and TSW: the room's two layers and the sprites
LINES_BYTES	= 11 * 5 + 1		; seven groups of lines at most, and the longest gaps are two entries
OBJ_TINTED	= $1010			; colour_screens: TS and TMW both have the sprites. (The star of a beaten boss has them in TMW alone, and covers ours, too)
ICON_LINES	= 16
line_layers:
	lda water_shown
	cmp #HERE_BEHIND		; the channel gives the picture behind a boss its colours (behind.s, behind_light). When he takes the layer in tinted water, the tint has still this one picture
	beq @none
	ldx #LINES_ROOM
	lda colour_screens
	and #OBJ_TINTED
	cmp #OBJ_TINTED
	bne :+
	ldx #LINES_OURS
:
	lda box_on
	bne @box
	cpx #LINES_ROOM
	beq @none
	lda status_shown
	bne @some
@none:	rts
@box:
	; a box: while the fade moves its lines are cut, or, where box_cuts cannot, they lose the room when half of them is covered
	phx
	lda fade_state
	cmp #FADE_MOVING
	bne @wanted
	lda box_high
	ora prompt_on
	ora picture_on
	bne @whole
	jsr box_cuts
	bcs @whole
	lda #LINES_CUT
	sta 1,s
	bra @wanted
@whole:
	lda #(BOX_LOW_Y + BOX_H / 2) / 16
	ldx box_high
	beq :+
	lda #(BOX_HIGH_Y + BOX_H / 2) / 16
:
	jsr fade_covers
	bcc @wanted
	lda #LINES_FADED
	sta 1,s
@wanted:
	plx
	beq @none
@some:
	; X = the kind of the lines above and below what is ours
	stx <u_c
	lda #LINES_BYTES
	jsl farena_take
	bcs @none
	stx <u_j
	ldx <pkt_base
	lda f:BWRAM + PKT_LAYERS,x
	and #$00FF
	sta <u_e
	lda colour_screens
	and #$FF00
	xba
	sta <u_f			; TMW, and TSW = 0
	lda colour_screens
	and #$00FF
	xba
	ora <u_e
	sta <u_e			; TM, TS
	ldx <u_j
	stz <u_g			; lines that have an entry

	lda colour_screens
	and #OBJ_TINTED
	cmp #OBJ_TINTED
	bne @no_icons
	lda status_shown
	beq @no_icons
	lda #ICON_Y
	ldy #LINES_ROOM
	jsr lines_to
	lda #ICON_Y + ICON_LINES
	ldy #LINES_OURS
	jsr lines_to
@no_icons:
	; from the top to the bottom: weapon icons, a box at the top, item box and question, a box at the bottom
	lda box_on
	beq @rest
	lda box_high
	beq :+
	lda #BOX_HIGH_Y
	ldy #LINES_ROOM
	jsr lines_to
	lda #BOX_HIGH_Y + BOX_H
	ldy <u_c
	jsr lines_to
:
	lda prompt_on
	ora picture_on
	beq :+
	lda #PROMPT_Y
	ldy #LINES_ROOM
	jsr lines_to
	lda #BOX_LOW_Y
	ldy <u_c
	cpy #LINES_OURS
	beq @prompt
	ldy #LINES_ROOM
@prompt:
	jsr lines_to
:
	lda box_high
	bne @rest
	lda #BOX_LOW_Y
	ldy #LINES_ROOM
	jsr lines_to
	lda #BOX_LOW_Y + BOX_H
	ldy <u_c
	jsr lines_to
@rest:
	lda #SCREEN_H + 1		; the last entry always has the room's own values: they stay until the effects send others
	ldy #LINES_ROOM
	jsr lines_to
	lda #0
	sta f:BWRAM,x			; end of the table
	; the table belongs to this packet
	lda <u_j
	clc
	adc #PKT_WINDOW
	ldx <pkt_base
	sta f:BWRAM + PKT_HDMA_TABLES + (HDMA_LAYERS - HDMA_FIRST) * 2,x
	lda f:BWRAM + PKT_HDMA,x
	ora #HDMA_LAYERS_BIT
	sta f:BWRAM + PKT_HDMA,x
	rts


; lines_to: all lines before line A that have no entry yet get one, of kind Y.
; In:      A = a line, Y = LINES_..., X = place in the table, u_g = lines that have an entry, u_e and u_f = TM, TS and TMW, TSW of the room.
; Out:     X and u_g go on.
; Changes: A, Y, u_h, u_i.
lines_to:
	sty <u_h
	sec
	sbc <u_g
	beq @done
	bcc @done
@part:
	sta <u_i			; lines that are left
	cmp #REGION_LINES_MAX + 1
	bcc :+
	lda #REGION_LINES_MAX
:
	sta f:BWRAM,x			; (each word lies over the end of the one before)
	pha
	clc
	adc <u_g
	sta <u_g
	ldy <u_h
	lda <u_e
	and line_kinds,y
	sta f:BWRAM + 1,x
	lda <u_f
	and line_kinds + 2,y
	cpy #LINES_CUT
	bne :+
	ora #CUT_LAYERS
:
	sta f:BWRAM + 3,x
	txa
	clc
	adc #5
	tax
	pla
	eor #$FFFF
	sec
	adc <u_i
	bne @part
@done:
	rts
.segment "RODATA"
line_kinds:				; what of TM and TS, and of TMW and TSW
	.word $FFFF, $FFFF
	.word LAYERS_FADED | LAYERS_FADED << 8, 0
	.word $FFFF, $FFEF
	.word $FFFF, $FFFF
.segment UI_CODE
