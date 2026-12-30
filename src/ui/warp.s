; Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
;
; The teleporter: a row of places, each with its picture, and what it is called in the text box. The original's routines: loop 0x41DA00,
; choice 0x41D740, drawing 0x41D840. It lies over the room, which stands still; everything stands where the original has it,
; 32 points further left and 8 higher.
; The rule for all routines (registers, D, DB, "Changes") stands at the head of menu.inc.
.include "menu.inc"
.export warp_step, warp_draw, warp_sprites, warp_regions, warp_after
.export warp_open

PLACES_MAX	= 6			; as many as two blocks of cells hold beside both forms of the selector. The game has five
PLACE_STEP	= 40
PLACE_Y		= 56
LABEL_FROM	= 46			; "- WARP -" rises from this line of the screen to the next one
LABEL_TO	= 38
LABEL_COL	= 12
ROW_LABEL	= 1			; the lines above the label show empty rows instead of this one
WORDS		= 8			; cells of the label

; warp_state
LOADING		= 0
OPEN		= 1
CLOSING		= 2

SCREEN_VARS 0
SCREEN_VAR warp_state, 2
SCREEN_VAR warp_at, 2			; the place under the selector
SCREEN_VAR warp_count, 2			; places there are
SCREEN_VAR warp_flash, 2
SCREEN_VAR warp_label_y, 2
SCREEN_VAR warp_sent, 2			; pictures that are in video memory
SCREEN_VAR warp_answer, 2			; event of the place that was chosen
SCREEN_VAR warp_x, 2			; place of the first picture

.segment UI_CODE
.a16
.i16

; warp_open: the opener for the script command <SLP (menu_warp_open). Its script does not go on: the texts of the places are scripts too. host_answer
; says what comes next. In: host_places = the places, each with its event. Changes u_a to u_f, u_ptr.
warp_open:
	lda #SCREEN_WARP
	jsr menu_open
	lda #0
	sta cover_x1			; all sprites stay
	jsr freeze
	lda #2
	ldx #1
	jsr borrow
	lda #0
	ldx #SCREEN_MAP_ROWS
	jsr menu_clear
	ldx #WORDS * 2 - 2
:
	lda f:warp_label,x
	sta f:BWRAM + UI_MAP + ROW_LABEL * UI_MAP_ROW + LABEL_COL * 2,x
	dex
	dex
	bpl :-
	; How many places
	ldx #0
@count_place:
	lda host_places,x
	beq :+
	inx
	inx
	inx
	inx
	cpx #PLACES_MAX * 4
	bne @count_place
:
	txa
	lsr
	lsr
	sta warp_count
	asl				; x = 128 - 20 * places
	asl
	adc warp_count
	asl
	asl
	eor #$FFFF
	sec
	adc #SCREEN_W / 2
	sta warp_x
	lda #BOX_LOW			; the script has just closed the box, and that of the places comes with their pictures: the original shows no picture without one
	jsl box_open
	lda #0
	sta warp_state
	sta warp_at
	sta warp_flash
	sta warp_sent
	PUT LABEL_FROM, warp_label_y
	rts

; ---------------------------------------------------------------- a step

; warp_step: left and right go round the row of places; the label rises. Nothing happens until the pictures are there. Changes u_a to u_c.
warp_step:
	lda warp_state
	cmp #OPEN
	bne @done
	lda warp_count
	beq @draw
	stz <u_a			; not 0 = the selector moves
	lda menu_pressed
	bit #PAD_LEFT
	beq :+
	inc <u_a
	lda warp_at
	dec
	sta warp_at
:
	lda menu_pressed
	bit #PAD_RIGHT
	beq :+
	inc <u_a
	MORE warp_at
:
	; in a ring
	lda warp_at
	bpl :+
	lda warp_count
	dec
	sta warp_at
:
	cmp warp_count
	bcc :+
	PUT 0, warp_at
:
	lda <u_a
	beq @draw
	lda #SOUND_CURSOR
	tsb ui_sound
	jsr tell
@draw:
	; the selector blinks, and the label rises to its place, a point in each step
	MORE warp_flash
	lda warp_label_y
	cmp #LABEL_TO
	beq @done
	dec
	sta warp_label_y
@done:
	rts

; tell: the text about the chosen place: event 1000 and its number, in the file of the places. Changes u_a to u_c.
tell:
	jsr place
	lda host_places,x
	clc
	adc #1000
	jsl host_event
	rts
; place: Out: X = offset of the chosen place in host_places. Changes A.
place:
	lda warp_at
	asl
	asl
	tax
	rts

; warp_after: behind the scripts, in a step: yes or no? Then the label goes, and the cells are given back (CLOSING). Changes u_b.
warp_after:
	lda warp_state
	cmp #OPEN
	bne @done
	lda menu_pressed
	bit #BUTTON_JUMP
	bne @yes
	bit #BUTTON_BACK
	beq @done
	lda #0
	bra :+
@yes:
	jsr place
	lda host_places + 2,x
:
	sta warp_answer
	PUT CLOSING, warp_state
	lda #ROW_LABEL
	ldx #ROW_LABEL + 1
	jsr menu_clear
	jmp give_back_start
@done:
	rts

; ---------------------------------------------------------------- drawing

; warp_draw: sends the pictures when the screen opens, one place after the other, and takes the screen down when it closes: then host_answer gets the
; event of the chosen place, or 0. Changes u_a to u_g, u_ptr.
warp_draw:
	lda warp_state
	beq @load
	cmp #CLOSING
	bne @done
	jsr give_back
	bcs @done
	jsr room_whole
	bcs @done
	lda box_on
	pha
	jsl host_event_stop		; with the text about the place
	PUT PAGE_ROOM, host_page
	plx
	lda warp_answer
	beq :+
	stx box_on			; the script of the place begins. The box stays for its words, as the original's does ...
	sta hud_locked			; ... and he has no controls: no status display in between
:
	jsr menu_close
	bcs @done
	lda warp_answer
	jsl host_answer
@done:
	rts

@load:	; the room's pictures are saved, then ours come; when all are there, the screen is open (OPEN) and its steps begin
	jsr borrow_send
	bcs @done
@picture:
	lda warp_sent
	cmp warp_count
	bcs @rest
	ROOM_OR 2, 256, @done
	lda warp_sent			; which picture ...
	asl
	asl
	tax
	lda host_places,x
	and #7
	xba				; * 256
	clc
	adc #.loword(warp_pictures)
	sta <up_src
	lda #^warp_pictures
	sta <up_bank
	lda warp_sent			; ... and where to
	jsr tile
	jsr @both
	MORE warp_sent
	bra @picture
@rest:
	ROOM_OR 6, 512 + 32 + WARP_LABEL_BYTES, @done
	; what all places share: the label, the colours, and the selector's two pictures
	lda #.loword(warp_label_tiles)
	sta <up_src
	lda #^warp_label_tiles
	sta <up_bank
	lda #WARP_LABEL_BYTES
	sta <up_size
	lda #VRAM_BG3_CHR + TILE_QUESTION * 8
	sta <up_dest
	lda #UP_VRAM
	jsl fupload
	lda borrowed_palettes
	asl
	asl
	asl
	asl
	adc #128
	sta <up_dest
	lda #.loword(warp_palette)
	sta <up_src
	lda #^warp_palette
	sta <up_bank
	lda #32
	sta <up_size
	lda #UP_CGRAM
	jsl fupload
	lda #.loword(warp_line)
	sta <up_src
	lda #^warp_line
	sta <up_bank
	lda block_tiles
	clc
	adc #12
	jsr @both
	lda #.loword(warp_line) + 256
	sta <up_src
	lda block_tiles + 2
	clc
	adc #12
	jsr @both
	PUT OPEN, warp_state
	PUT PAGE_PLACES, host_page
	jsr tell			; a new script begins without a box, and opens its own in the next step
	lda #BOX_LOW
	jsl box_open
	rts
@both:	; A = first tile: upper and lower half of 32x16 points
	asl
	asl
	asl
	asl
	adc #VRAM_OBJ_CHR
	sta <up_dest
	lda #128
	jmp send_pair

; tile: A = number of a place in the row. Out: A = first tile of its picture. Changes X.
tile:
	ldx #0
	cmp #3
	bcc :+
	sbc #3
	ldx #2
:
	asl
	asl
	clc
	adc block_tiles,x
	rts

; warp_sprites: the selector and the places, then the room's sprites. The original draws the selector first; here the first one is in front,
; so it comes last. Changes u_a, u_c, u_d, spr_who.
warp_sprites:
	jsr showing
	bne @room
	lda warp_count
	beq @room
	lda warp_x
	sta <u_c
	lda #0
@place:
	pha
	jsr tile
	jsr @pair
	lda <u_c
	clc
	adc #PLACE_STEP
	sta <u_c
	pla
	inc
	cmp warp_count
	bne @place
	lda warp_at			; * 40
	asl
	asl
	adc warp_at
	asl
	asl
	asl
	adc warp_x
	sta <u_c
	ldx #0
	lda warp_flash			; two forms, two steps each
	and #2
	beq :+
	ldx #2
:
	lda block_tiles,x
	clc
	adc #12
	jsr @pair
@room:
	jmp frozen_draw
@pair:	; A = first tile, u_c = x: 32x16 points
	sta <u_d
	lda borrowed_palettes
	xba
	asl
	ora #3 << 12
	ora <u_d
	sta <u_d
	ldx <u_c
	ldy #PLACE_Y
	jsl fsprite16
	lda <u_c
	clc
	adc #16
	tax
	lda <u_d
	inc
	inc
	ldy #PLACE_Y
	jsl fsprite16
	rts

; showing: are the places to be seen? Out: zero flag set = yes: open, and the first step was done. Changes A.
showing:
	lda warp_flash
	beq :+
	lda warp_state
	cmp #OPEN
	rts
:
	inc
	rts

; warp_regions: the label's lines in the list of regions (ui.s): its row stands at warp_label_y, and nothing above it. Changes what region changes.
warp_regions:
	jsr showing
	bne @done
	lda warp_label_y
	ldx #0
	ldy #ROW_EMPTY * 8
	jsr region
	lda #8
	ldx #0
	ldy #ROW_LABEL * 8
	jmp region
@done:	; the label must not show in its row
	lda #(ROW_LABEL + 1) * 8
	ldx #0
	ldy #ROW_EMPTY * 8
	jmp region
