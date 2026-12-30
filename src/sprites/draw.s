; Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
;
; What surrounds the object loop (loop.inc): begin a frame's sprite table, draw a chain of objects, end the table; and who gets the 128 places when more are wanted.
;
; The table is filled from its last entry down. While objects are drawn the stack pointer is the next free entry, seen in the window at $6000: always 4 * n - 1, so
; that `tsc / lsr / lsr` leaves the carry set. Between two calls draw_at has it. Numbers of entries are mostly counted 4 at a time, as bytes of the table.
;
; SA-1, A16, X16, D = DRAW_D, called with jsl, any DB, and both stay so. All of them change A, X, Y unless a line says otherwise, and the first 12 bytes of the
; drawing's page (draw.inc).
.include "draw.inc"
.p816
.import ROOM_PICTURES
.import lines_table		; lines.s
.import far_shots_all : far	; small_names.s
.export draw_fair, draw_begin, draw_use, draw_more : far, draw_leave, draw_forget, draw_camera, draw_sprite, draw_front, draw_objects, draw_objects_done, draw_end, draw_lines

.segment "DRAWCODE"
.a16
.i16

; draw_begin: a frame's sprite table begins: every entry is free, and has the room's usual size with x below 256 until somebody says otherwise. When the last frame wanted
; more sprites than there are, the places are shared out here (share_out).
; In:      A = the packet, its place in bank $40; Y = the room's block; X = entries that the objects have to leave, below 256: as many as others need in front of
;          them (the interface), and a number for shots, Quote and small things that is the same in every frame (DRAW_LATER in src/main/main.inc), since draw_more
;          takes it away again. Only in a frame of which nothing is shown may X be smaller than that number: then draw_more says no.
; Changes: A, X, Y; all of the drawing's page but the camera; the SA-1's window at $6000, which shows both packets from now on; KEPT_FRAME is 1 more.
draw_begin:
	sta <draw_packet
	lda f:KEPT_FRAME
	inc
	sta f:KEPT_FRAME
	lsr
	txa				; the entries to leave, for draw_end
	xba
	bcc :+
	ora #TURN			; the number's bit 0 becomes bit 7
:
	sta <draw_half
	lda f:KEPT_FULL
	beq :+
	jsr share_out
:
	jsl draw_use
	tyx
	lda f:^ROOM_PICTURES << 16 + ROOM_USUAL,x
	sta f:AGAIN_USUAL
	tay
	stz <draw_lost
	lda <draw_packet		; 4 * the high table's place - the window's place / 4
	clc
	adc #IN_WINDOW
	lsr
	lsr
	sta <draw_bits
	lda <draw_packet
	clc
	adc #PKT_OAM_HIGH
	asl
	asl
	sec
	sbc <draw_bits
	sta <draw_bits
	sep #$20
	.a8
	lda #PACKETS_BLOCK
	sta f:WINDOW_BLOCK
	rep #$20
	.a16
	tsx
	lda <draw_packet
	clc
	adc #IN_WINDOW + PKT_OAM_HIGH + 32 - 1
	tcs
	.repeat 16
	phy
	.endrepeat
	tsc				; the last entry of the table
	sta <draw_at
	txs
	rtl

; draw_use: from now on objects have pictures of this block: a room's, or common_16 or common_8. 110 cycles.
; In: Y = the block; X = entries that these objects have to leave. Keeps X, Y.
draw_use:
	phx
	tyx
	lda f:^ROOM_PICTURES << 16 + ROOM_LOOP,x
	sta <draw_room
	lda f:^ROOM_PICTURES << 16 + ROOM_BANK,x
	xba
	sta <draw_room_bank
	lda f:^ROOM_PICTURES << 16 + ROOM_LARGE,x
	sta <draw_large
	lda f:^ROOM_PICTURES << 16 + ROOM_ACROSS,x
	sta f:draw_reach_x
	lda f:^ROOM_PICTURES << 16 + ROOM_DOWN,x
	sta f:draw_reach_y
	lda f:^ROOM_PICTURES << 16 + ROOM_MOST,x
	sta <draw_most
	lda #FULL_NEXT
	sta <draw_next
	sta <draw_special
	stz <draw_priority
	plx
	; falls into draw_leave

; draw_leave: how many entries have to stay free from now on, for those who come later.
; In:      X = how many. One more is always left. No picture needs it, since each store writes the two bits of one entry only; draw_front counts on it.
; Changes: A; draw_last and the floors of the stack pointer. Keeps X, Y.
draw_leave:
	txa
	inc
	asl
	asl				; carry is clear
	adc #IN_WINDOW - 1
	adc <draw_packet
	sta <draw_last
	lda <draw_most
	and #$00FF
	adc <draw_last			; carry is clear
	sta <draw_floor
	sta <draw_real_floor
	lda <draw_most + 1
	and #$00FF
	adc <draw_last			; carry is clear
	sta <draw_large_floor
	lda <draw_half
	lsr
	bcc @for_all
	lda #$FFFF			; the places are shared out: every object is asked
	sta <draw_floor
	sta <draw_real_floor
	lda #SHARED_NEXT
	sta <draw_next
	sta <draw_special
@for_all:
	rtl

.macro KEEP_NEW				; MORE_FLOOR is there: it is NEW_SHOT entries higher when there are more shots than in the last frame. Changes A
	lda f:KEPT_COUNT
	cmp f:far_shots_all
	bcs :+
	lda f:MORE_FLOOR
	adc #4 * NEW_SHOT		; carry is clear
	sta f:MORE_FLOOR
:
.endmacro
BASE		= IN_WINDOW - 1		; + the packet: the stack pointer when no entry is free
; draw_more: an object that matters has found no place in the table, or its half of its class has none left (loop.inc). Shots and Quote have places kept that they may
; never ask for, and then the effects would get them: a part of a boss would be away in every second frame while sparks had 20 places. So who needs them first gets them:
;	as long as there was room for all, the objects leave no more than what shots and Quote took in the last frame, and MORE_SHOTS
;	when that is not enough, or the places are shared out, not even the MORE_SHOTS, but only for actors and danger; scenery and items leave ACTORS_MORE of
;	them, effects get none. In a frame in which a shot was fired NEW_SHOT of them stay for it
; In:      X = its half of its class (its place in draw_left; it does not matter in the first case), draw_count = 4 * its entries, draw_at = the stack pointer in the
;          table, draw_p = the word in front of its picture.
; Out:     carry set = there is room for it now, or there was less left than there could be: ask once more. Clear = there is none.
; Changes: A, X; draw_last, draw_large_floor, draw_real_floor (where draw_floor has to follow that, the caller sees to it),
;          draw_left and draw_asked of its half; MORE_FLOOR, MORE_NEED.
; Cost:    60 to 160 cycles with the call.
draw_more:
	lda <draw_half
	lsr
	bcc :+
	jmp @shared
:
	lda <draw_half			; X of draw_begin
	xba
	and #$00FF
	inc
	asl
	asl
	sec
	sbc f:KEPT_LATER		; now it is 4 * what others have taken
	bcc @none			; a frame of which nothing is shown
	adc f:KEPT_SHOTS		; carry is set
	sec
	sbc f:KEPT_EFFECTS
	clc
	adc #4 * MORE_SHOTS + 4 - 1 + BASE
	adc <draw_packet
	sta f:MORE_FLOOR
	cmp <draw_last
	bcs @again
	lda <draw_last
	sbc f:MORE_FLOOR		; carry is clear: 1 less
	inc
@all:	tax
	eor #$FFFF
	sec
	adc <draw_real_floor
	sta <draw_real_floor
	txa
	brl @lower
@again:	; it was asked before: MORE_SHOTS too, but as in a frame in which the places are shared out
	sbc #4 * (MORE_SHOTS - QUOTE_KEPT)	; carry is set. The shots leave him QUOTE_KEPT, however few he took
	sta f:MORE_FLOOR
	KEEP_NEW
	lda <draw_p			; the word in front of its picture
	and #CLASS_OF
	beq @none
	cmp #2 * ACTOR
	bcs @floor_known
	lda f:MORE_FLOOR
	adc #4 * ACTORS_MORE		; carry is clear
	sta f:MORE_FLOOR
@floor_known:
	lda <draw_at
	sec
	sbc <draw_count
	cmp f:MORE_FLOOR
	bcc @none
	eor #$FFFF
	sec
	adc <draw_last
	beq @none
	bpl @all
@none:	clc
	rtl
@shared:	; what is missing in its share, or in the table: the larger one
	lda <draw_at
	sec
	sbc <draw_count
	eor #$FFFF
	sec
	adc <draw_last
	bpl @in_table
	lda #0
@in_table:	sta f:MORE_NEED
	lda <draw_count
	sec
	sbc <draw_left,x
	bmi @table_lacks
	cmp f:MORE_NEED
	bcs @the_larger
@table_lacks:	lda f:MORE_NEED
	beq @none			; neither: never the same question twice
@the_larger:	sta f:MORE_NEED
	lda <draw_last
	sec
	sbc f:MORE_NEED
	cmp f:MORE_FLOOR
	bcc @none
	sbc #4 * ACTORS_MORE		; carry is set
	cmp f:MORE_FLOOR
	bcs @may_have
	txa				; not so many are left: are they for this one, too?
	and #CLASS_OF
	cmp #2 * ACTOR
	bcc @none
@may_have:
	lda <draw_count
	sec
	sbc <draw_left,x
	bmi @share_is_enough
	pha				; its share has that much more, and it asked for it
	clc
	adc <draw_left,x
	sta <draw_left,x
	pla
	clc
	adc <draw_asked,x
	sta <draw_asked,x
@share_is_enough:	lda f:MORE_NEED
@lower:	; A = 4 * the entries that the objects need not leave any more
	eor #$FFFF
	tax
	sec
	adc <draw_large_floor
	sta <draw_large_floor
	txa
	sec
	adc <draw_last
	sta <draw_last
	sec
	rtl

SHOT		= 4			; the classes that come behind the objects
PLAYER		= 6
DANGER		= 5
; share_out: after a frame that wanted more entries than there are: how many each half of each class may have now. The most important ones get what they
; wanted last time, the one that finds too little gets the rest, those below it nothing. The halves take turns: who was in the better one is in the
; other one now, so each half gets what the other one of its class had wanted. While a script holds the world they do not change places (src/main/frame.s): then the
; two wishes change places first (halves_stay, 330 cycles), and each half gets what it had wanted itself. Of the entries that the objects should leave for shots and
; Quote, those that they did not want last time are shared out as well.
; share_again: the same with KEPT_ASKED as it is (draw_fair).
; In:      X = entries to leave, as in draw_begin; KEPT_ASKED, KEPT_FULL.
; Out:     X = entries to leave now, for draw_leave; draw_left, draw_asked; bit 0 of draw_half is set.
; Changes: A, draw_p, draw_before, draw_corner, draw_hidden, MORE_FLOOR. Keeps Y.
; Cost:    with the sum in draw_end about 1,280 cycles more than in a frame with room for all, and 82 more for each object.
.macro SHARE class, better		; one half of a class
	.local all, set
	lda f:KEPT_ASKED + 2 * (class) + 16 * (1 - (better))
	cmp <draw_p
	bcc all
	beq all
	lda <draw_p			; not all: it gets the rest
	stz <draw_p
	.if (class) = SHOT || (class) = PLAYER
	tax
	clc
	adc <draw_before
	sta <draw_before
	txa
	.endif
	bra set
all:
	.if (class) = SHOT || (class) = PLAYER
	tax
	clc
	adc <draw_before
	sta <draw_before
	txa
	.endif
	eor #$FFFF
	sec
	adc <draw_p
	sta <draw_p
	lda #$4000			; as many as it wants
set:
	sta <draw_left + 2 * (class) + 16 * (better)
	sta <draw_asked + 2 * (class) + 16 * (better)
.endmacro
share_out:
	lda <draw_half
	eor f:KEPT_TURN
	bit #TURN
	bne :+
	jsr halves_stay
:	inc <draw_half
share_again:
	stz <draw_left + 2 * DOOR
	stz <draw_left + 2 * DOOR + 16
	stz <draw_hidden
	txa
	asl
	asl				; carry is clear
	adc #4				; the one more that is always left (draw_leave)
	sta <draw_corner
	sec
	sbc f:KEPT_FULL
	bcc :+				; fewer than were left for shots and Quote alone: nothing is left for them, all of it is what others have taken
	adc #3				; carry is set
	sta <draw_corner		; 4 * what others have taken, and the one more
:
	lda f:KEPT_FULL
	cmp #4 * MORE_SHOTS + 4
	bcc :+
	lda #4 * MORE_SHOTS + 4
:
	clc
	adc <draw_corner
	eor #$FFFF
	sec
	adc #4 * ENTRIES + 4
	sta <draw_p			; places that are left
	stz <draw_before		; what shots and Quote get
	; From the most important ones down. They give way in the order from below: all effects first, then as on a line (SCAN in lines.s). For effects the objects
	; of a room would flicker, and most of them could stay
	SHARE PLAYER, 1
	SHARE PLAYER, 0
	lda #4 * QUOTE_KEPT		; the shots leave him so many, also when he wants fewer
	sec
	sbc <draw_before
	bcs :+
	lda #0
:	sta f:MORE_FLOOR
	KEEP_NEW
	SHARE DANGER, 1
	SHARE SHOT, 1
	SHARE DANGER, 0
	SHARE SHOT, 0
	.repeat 3, k
	SHARE 3 - k, 1
	.endrepeat
	.repeat 3, k
	SHARE 3 - k, 0
	.endrepeat
	SHARE 0, 1
	SHARE 0, 0
	lda <draw_before
	clc
	adc <draw_corner
	adc #BASE
	adc <draw_packet
	adc f:MORE_FLOOR		; carry is clear
	sta f:MORE_FLOOR
	lda <draw_before
	clc
	adc #4 * MORE_SHOTS + 4
	cmp f:KEPT_FULL
	bcc :+
	lda f:KEPT_FULL			; not more than they are kept in every frame
:
	clc
	adc <draw_corner
	lsr
	lsr
	dec				; ... which draw_leave adds again
	dec
	tax
	rts

; draw_camera: where is the screen in the room? Behind draw_begin, before anything is drawn.
; In:      A, X = its left and upper edge, exactly, from the second byte on (as r_x + 1 has it); Y = the lowest bytes, that of A in the lower half.
;          The background must be drawn at the same place without the part of a pixel.
; Changes: A; draw_cam_x, draw_held_x, draw_low_x and the same for y. Keeps X, Y.
draw_camera:
	sta <draw_held_x
	stx <draw_held_y
	and #.loword(-2 * HALF_PIXEL)
	sec
	sbc #.loword(LEFT * 2 * HALF_PIXEL)
	sta <draw_cam_x
	txa
	and #.loword(-2 * HALF_PIXEL)
	clc
	sbc #UP * 2 * HALF_PIXEL
	sta <draw_cam_y
	QUARTER_PIXEL = 1 << (UNIT_SHIFT - 2)
	tya
	xba
	and #$FF00
	sec
	sbc #.lobyte(QUARTER_PIXEL) << 8
	sta <draw_low_x
	lda <draw_held_x
	sbc #.loword(LEFT * 2 * HALF_PIXEL + .hibyte(QUARTER_PIXEL) + HALF_PIXEL)
	sta <draw_held_x
	tya
	and #$FF00
	sec
	sbc #.lobyte(QUARTER_PIXEL) << 8
	sta <draw_low_y
	lda <draw_held_y
	sbc #UP * 2 * HALF_PIXEL + .hibyte(QUARTER_PIXEL) + HALF_PIXEL
	sta <draw_held_y
	rtl

; draw_objects: draw a chain of objects of the room, the first one behind all others. What is drawn later is in front. An object with a new picture that comes and
; goes asks the loader on the way (sprite_service).
; In: Y = the link to the first one, CHAIN_END = there is none. Changes A, X, Y and the scratch page of slots.s
draw_objects:
	tya
	and #CHAIN_HANDLE
	bne :+
	rtl
:
	phb
	tsc
	sta <draw_stack
	pea .loword(^RECORDS * $0101)
	plb
	plb
	lda <draw_at
	tcs
	cmp <draw_floor
	bcc :+
	jml [DRAW_D + draw_room]		; first, in the bank of the room's pictures
:
	lda <draw_room_bank
	sta <draw_gy + 2
	lda <draw_next
	cmp #SHARED_NEXT
	beq @all_asked
	lda #FULL_BEGIN
	bra @enters
@all_asked:
	lda #SHARED_BEGIN
@enters:
	sta <draw_gy
	jml [DRAW_D + draw_gy]
; draw_objects_done: every chain ends here: the loops of the room's pictures, the shots, the numbers. S is the table's place while they draw: draw_at
; gets it, and the stack and the DB of whoever called come back. Reached with jml, ends with rtl to that caller. D = DRAW_D. Changes A
draw_objects_done:
	tsc
	sta <draw_at
	lda <draw_stack
	tcs
	plb
	rtl

; halves_stay: the halves have not changed places since the frame that left KEPT_ASKED: SHARE reads the other half's wish, so the two change places. Keeps X, Y. Changes A
halves_stay:
	.repeat DRAW_CLASSES, k
	lda f:KEPT_ASKED + 2 * k
	pha
	lda f:KEPT_ASKED + 2 * k + 16
	sta f:KEPT_ASKED + 2 * k
	pla
	sta f:KEPT_ASKED + 2 * k + 16
	.endrepeat
	rts

; What draw_fair remembers, and when it may draw the chain a second time
AGAIN		= LAST_KEPT		; behind the tables of turns.s, which clears it with them for each room: what each half of each class wanted before the chain
					; began (the boss's parts)
AGAIN_AT	= AGAIN + 14		; there is no class 7
AGAIN_LOST	= AGAIN + 30
AGAIN_HIDDEN	= AGAIN + 32
AGAIN_CHAIN	= AGAIN + 34
AGAIN_KEPT	= AGAIN + 36		; not 0: the frame before was drawn twice, so it was longer
AGAIN_COUNT	= AGAIN + 38		; counts the frames that were drawn twice
AGAIN_USUAL	= AGAIN + 40		; the bits of draw_begin, ROOM_USUAL, in every frame
.assert AGAIN_USUAL + 2 <= DARK_ASKED, error, "what turns.s keeps"
AGAIN_LEAST	= 4			; places that have to be free, or it is not worth it
AGAIN_ONCE	= 125000 / 16		; the frame before may have taken so long when it drew once ...
AGAIN_TWICE	= 163000 / 16		; ... and twice
SHARED_PASSED	= 3			; draw_end: when this frame has passed the third mark of sh_clock (115,400 cycles, src/main/clock.inc), ...
SHARED_TOOK	= 135000 / 16		; ... or the last one took longer than this, the places are shared out no longer than they must
FRAME_TOOK	= $003120		; sh_busy of the platform: what the last frame took, in 16 cycles
.export draw_says_busy : far = FRAME_TOOK, draw_says_clock : far = FRAME_PASSED, draw_says_pieces : far = LINE_PIECES	; src/join/agree_platform.s holds them against the platform's
; draw_fair: draw_objects for the chain of the room. When the places are shared out, they are shared by what each class wanted in the frame before. Where a crowd has just
; gone or come, some of it is not there although places are free. Then everything is known now: the places are shared once more, by what each wants in this frame, and the
; chain is drawn anew over the first time. It takes as long as the first time (about 90 cycles for each entry), so only in a frame that has the time.
; In: Y as draw_objects. Changes A, X, Y. A frame in which nothing is shared: 8 cycles more
draw_fair:
	lda <draw_half
	lsr
	bcs :+
	jmp draw_objects
:
	tya
	sta f:AGAIN_CHAIN
	.repeat 2 * DRAW_CLASSES, k
	lda <draw_asked + 2 * (k .mod DRAW_CLASSES) + 16 * (k / DRAW_CLASSES)
	sec
	sbc <draw_left + 2 * (k .mod DRAW_CLASSES) + 16 * (k / DRAW_CLASSES)
	sta f:AGAIN + 2 * (k .mod DRAW_CLASSES) + 16 * (k / DRAW_CLASSES)
	.endrepeat
	lda <draw_at
	sta f:AGAIN_AT
	lda <draw_lost
	sta f:AGAIN_LOST
	lda <draw_hidden
	sta f:AGAIN_HIDDEN
	jsl draw_objects
	lda <draw_lost
	cmp f:AGAIN_LOST
	beq @once			; everybody is there
	lda <draw_at
	sec
	sbc <draw_last
	bcc @once
	cmp #4 * AGAIN_LEAST
	bcc @once			; there is no place
	lda f:FRAME_PASSED
	bne @once
	lda f:AGAIN_KEPT
	beq :+
	lda #AGAIN_TWICE - AGAIN_ONCE
:	clc
	adc #AGAIN_ONCE
	cmp f:FRAME_TOOK
	bcs @again
@once:
	lda #0
	sta f:AGAIN_KEPT
	rtl
@again:
	lda #1
	sta f:AGAIN_KEPT
	lda f:AGAIN_COUNT
	inc
	sta f:AGAIN_COUNT
	.repeat 2 * DRAW_CLASSES, k	; share_out gives each half what the other one had wanted
	.if (k .mod DRAW_CLASSES) <> SHOT && (k .mod DRAW_CLASSES) <> PLAYER
	lda <draw_asked + 2 * (k .mod DRAW_CLASSES) + 16 * (k / DRAW_CLASSES)
	sec
	sbc <draw_left + 2 * (k .mod DRAW_CLASSES) + 16 * (k / DRAW_CLASSES)
	sta f:KEPT_ASKED + 2 * (k .mod DRAW_CLASSES) + 16 * (1 - k / DRAW_CLASSES)
	.endif
	.endrepeat
	lda <draw_half			; X of draw_begin
	xba
	and #$00FF
	tax
	jsr share_again
	jsl draw_leave
	; ... less what the boss's parts have
	.repeat 2 * DRAW_CLASSES, k
	lda <draw_left + 2 * (k .mod DRAW_CLASSES) + 16 * (k / DRAW_CLASSES)
	sec
	sbc f:AGAIN + 2 * (k .mod DRAW_CLASSES) + 16 * (k / DRAW_CLASSES)
	bpl :+
	lda f:AGAIN + 2 * (k .mod DRAW_CLASSES) + 16 * (k / DRAW_CLASSES)
	sta <draw_asked + 2 * (k .mod DRAW_CLASSES) + 16 * (k / DRAW_CLASSES)
	lda #0
:	sta <draw_left + 2 * (k .mod DRAW_CLASSES) + 16 * (k / DRAW_CLASSES)
	.endrepeat
	lda f:AGAIN_LOST
	sta <draw_lost
	lda f:AGAIN_HIDDEN
	sta <draw_hidden
	; The entries of the first time: their two bits as draw_begin leaves them, and those of the entry in front of them (that is not needed)
	lda f:AGAIN_AT
	sec
	sbc <draw_at
	lsr
	lsr
	inc
	sta <draw_p
	lda <draw_at
	lsr
	lsr				; carry is set, as everywhere: a place is 4 * n - 1
	adc <draw_bits
	dec
	tay
	jsr usual_bits
	; What this packet has filled: draw_end hides what is not filled again
	lda <draw_packet
	tax
	clc
	adc #IN_WINDOW + PKT_OAM_HIGH - 1
	sec
	sbc <draw_at
	cmp f:$400000 + PKT_OAM_USED,x
	bcc :+
	sta f:$400000 + PKT_OAM_USED,x
:
	lda f:AGAIN_AT
	sta <draw_at
	lda f:AGAIN_CHAIN
	tay
	jmp draw_objects

; usual_bits: the bits of draw_p entries from Y on (their places in BITS), as those of a sprite of the room's usual size with x from 0 to 255. Changes A, X, Y
usual_bits:
	phb
	pea ^BITS * $0101
	plb
	plb
	ldx <draw_p
	lda f:AGAIN_USUAL
	sep #$20
	.a8
	and #$03
:
	sta a:0,y			; a byte at a time: the view is not made for words
	iny
	dex
	bne :-
	rep #$20
	.a16
	plb
	rts

; draw_sprite: one sprite that belongs to no object: drops, lightning, the interface. Between two calls of draw_objects or after the last one.
; In:      A, X = its left and upper edge on the screen (signed, any value); Y = tile word; draw_size, draw_who: set once, they stay until the next draw_objects.
;          Nothing is drawn when it is not on the screen or no entry is free.
; Changes: A, X. Keeps Y.
; Cost:    140 cycles, 22 beside the screen.
draw_sprite:
	sta <draw_p
	cmp #SCREEN_W
	bcc :+
	cmp #.loword(-15)
	bcc @out
:
	cpx #SCREEN_H
	bcc :+
	cpx #.loword(-15)
	bcc @out
:
	and #$0100			; ninth bit
	ora <draw_size
	sta <draw_gy
	txa
	xba
	sep #$20
	.a8
	lda <draw_p
	rep #$20
	.a16
	sta <draw_p
	lda <draw_at
	sec
	sbc #4
	cmp <draw_last
	bcc @lost
	sta <draw_at
	tax
	lda <draw_p
	sta f:ENTRY,x
	tya
	sta f:ENTRY + 2,x
	lda <draw_who
	sta f:INFO,x
	txa
	lsr
	lsr				; carry is set
	adc <draw_bits
	tax
	sep #$20
	.a8
	lda <draw_gy + 1		; 1 when x is below 0
	ora <draw_gy
	sta f:BITS,x
	rep #$20
	.a16
@out:
	rtl
@lost:
	inc <draw_lost
	rtl

; draw_front: behind the last sprite, before draw_end. The interface puts its sprites at the table's lower end, in front of all others: entry 0 on, as
; the platform's sprites.s writes them, with their class and their bits. draw_lines begins at draw_at, so it would not count them; a line with too much
; would get past it, and the first thing that the picture chip then leaves out is what is furthest in front: the interface. Here they go to
; the end of the drawing's sprites, still in front of all others.
; In:      A = how many; since draw_leave nobody may have used their entries.
; Out:     A = 0, or as many as before: with 17 sprites or fewer in all no line can have too many, and they stay. FRONT_MOVED for draw_end.
; Cost:    with the call 82 cycles when they stay, 26 when there is none, else about 170 and 106 for each.
draw_front:
	sta <draw_gy
	asl
	asl
	bne :+				; carry is clear
	sta f:FRONT_MOVED		; 0
	rtl
:
	sta <draw_p
	lda <draw_at
	sec
	sbc <draw_p
	tay				; what it will be
	sbc #IN_WINDOW - 1		; carry is set
	sbc <draw_packet		; 4 * so many entries they go up: at least 1, which draw_leave has kept free
	cmp #(ENTRIES - LINE_PIECES / 2) * 4
	bcs @stay
	sty <draw_at
	pha
	lda <draw_p
	sta f:FRONT_MOVED
	lda 1,s
	adc <draw_p			; carry is clear
	adc <draw_packet
	sbc #3				; carry is clear: 4 less
	tay				; the new place of the last one
	sbc 1,s
	tax				; and the old one
	phb
	pea $4040
	plb
	plb
@entry:	; from the last one on, because the places may overlap
	lda a:0,x
	sta a:0,y
	lda a:2,x
	sta a:2,y
	lda a:PKT_LINES,x
	sta a:PKT_LINES,y
	lda #HIDDEN_Y << 8
	sta a:0,x
	dey
	dey
	dey
	dey
	dex
	dex
	dex
	dex
	cpx <draw_packet
	bcs @entry
	; the two bits of each: a byte in the view at BITS
	lda <draw_at
	lsr
	lsr				; carry is set
	adc <draw_bits
	dec
	clc
	adc <draw_gy
	tay
	lda 2,s				; 4 * the way up, below DB
	lsr
	lsr
	sta <draw_p
	tya
	sec
	sbc <draw_p
	tax
	pea ^BITS * $0101
	plb
	plb
	sep #$20
	.a8
	.assert .loword(BITS) = 0, error, "the bits begin their bank"
@bits:
	lda a:0,x
	sta a:0,y
	dex
	dey
	dec <draw_gy
	bne @bits
	rep #$20
	.a16
	plb
	pla
	lda #0
	rtl
@stay:	; the last use of this packet may have filled the table down to here: draw_end would hide them
	ldx <draw_packet
	lda #PKT_OAM_HIGH
	sec
	sbc <draw_p
	cmp f:$400000 + PKT_OAM_USED,x
	bcs :+
	sta f:$400000 + PKT_OAM_USED,x
:
	lda #0
	sta f:FRONT_MOVED
	lda <draw_gy
	rtl

; draw_end: a frame's sprite table is complete. Hides the entries that the last use of this packet filled and this one did not,
; and finds out if the next frame has to share out the 128 places.
; Out:     PKT_OAM_USED = bytes in use, at the upper end of the table. KEPT_FULL, KEPT_LATER, KEPT_BEHIND, KEPT_TURN,
;          and KEPT_ASKED when the places are or will be shared out.
; Changes: A, X, draw_p. Keeps Y.
draw_end:
	lda f:KEPT_SHOTS
	sec
	sbc <draw_at
	sbc f:FRONT_MOVED		; carry is set: the table fills from above
	sta f:KEPT_BEHIND
	lda <draw_half
	lsr
	bcs @shared
	lda <draw_lost			; so far there was room: now there was none for some?
	bne :+
	jmp @full
:	; Nobody has counted what each class wanted. But what shots and Quote took is known, and share_out keeps so much for them
	lda f:KEPT_SHOTS
	sec
	sbc f:KEPT_EFFECTS
	sta f:KEPT_ASKED + 2 * SHOT
	lda #0
	sta f:KEPT_ASKED + 2 * SHOT + 16
	sta f:KEPT_ASKED + 2 * PLAYER
	sta f:KEPT_ASKED + 2 * PLAYER + 16
	jmp @too_many
@shared:	; what each half of each class wanted, and what the table needs without sharing: first all of it, then only the objects
	lda <draw_hidden
	.repeat DRAW_CLASSES * 2, k
	sta <draw_p
	lda <draw_asked + 2 * (k .mod DRAW_CLASSES) + 16 * (k / DRAW_CLASSES)
	sec
	sbc <draw_left + 2 * (k .mod DRAW_CLASSES) + 16 * (k / DRAW_CLASSES)
	sta f:KEPT_ASKED + 2 * (k .mod DRAW_CLASSES) + 16 * (k / DRAW_CLASSES)
	clc
	adc <draw_p
	.endrepeat
	adc #4 * (MORE_SHOTS - 1)	; ... and that many must be left when they are not shared out (draw_more). One of them is the one that is always left; carry is clear
	adc <draw_last
	sec
	sbc <draw_packet
	cmp #.loword(IN_WINDOW - 1 + 4 * ENTRIES)
	bcs @too_many
	; The objects would have room without sharing. But what they gave back because nobody sees it (draw_hidden) they would take again, and trails, smoke, effects and
	; numbers have filled the table: then a number finds no place, the next frame is shared out again, and what comes behind the objects blinks from frame to frame.
	; So the free places have to be enough for that, too. But a shared frame takes up to 11,000 cycles more: only as long as the last one left time for that, and this
	; one has not become a long one suddenly
	lda f:FRAME_PASSED
	cmp #SHARED_PASSED
	bcs @enough
	lda f:FRAME_TOOK
	cmp #SHARED_TOOK
	bcs @enough
	lda <draw_at
	clc
	adc f:FRONT_MOVED		; the interface's: draw_last leaves their places free already
	sec
	sbc <draw_last
	sbc <draw_hidden		; carry is set as long as nothing is below draw_last; else one more or less does not matter
	bmi @too_many
	cmp #4 * SHARED_MORE
	bcc @too_many
@enough:
	lda #0
	bra @full
@too_many:	; how many entries the objects had to leave besides those that nobody may have, for share_out. Never 0
	lda <draw_half			; X of draw_begin
	sta f:KEPT_TURN
	xba
	and #$00FF
	inc				; ... and the one that draw_leave adds
	asl
	asl
	adc <draw_packet		; carry is clear
	clc
	adc #.loword(IN_WINDOW - 1 + 4)
	sec
	sbc <draw_last
	beq @least
	bpl :+
@least:
	lda #4
:
	sta f:KEPT_LATER
@full:
	sta f:KEPT_FULL
	lda <draw_packet
	clc
	adc #PKT_OAM_HIGH
	sec
	ldx <draw_packet
	sbc f:$400000 + PKT_OAM_USED,x
	tax				; first entry of the old table
	lda <draw_at
	sec
	sbc #.loword(IN_WINDOW - 1)
	sta <draw_p			; first entry of the new one
	lda #HIDDEN_Y << 8
	bra @test
@hide:
	sta f:$400000,x
	inx
	inx
	inx
	inx
@test:
	cpx <draw_p
	bcc @hide
	lda <draw_packet
	tax
	clc
	adc #PKT_OAM_HIGH
	sec
	sbc <draw_p
	sta f:$400000 + PKT_OAM_USED,x
	rtl

; draw_forget: in place of draw_end: nothing of what was drawn in this frame is shown, and the next one does not share out any places. For a picture that
; is covered: the chain has asked the loader for its pictures all the same.
; In: X = how many entries at the table's lower end are the interface's: they stay, also when the last use of this packet filled the table down to there.
draw_forget:
	jsr forget_drawn
	jmp draw_end
; draw_anew: the same, and what is drawn from here on is shown: draw_end follows as always. In: X as there
.export draw_anew
draw_anew:
	jsr forget_drawn
	rtl
; forget_drawn: draw_at goes back to the top of the table. PKT_OAM_USED becomes how many bytes were written, by this frame or by an earlier use of the packet, whichever
; is more, so that draw_end hides them all; never so many that the interface's X entries would go, too. Changes A, X, Y
forget_drawn:
	txa
	asl
	asl
	eor #$FFFF
	sec
	adc #PKT_OAM_HIGH
	sta <draw_p			; the drawing can have had so many bytes at most
	lda <draw_packet
	clc
	adc #IN_WINDOW + PKT_OAM_HIGH - 1	; the last entry of the table
	tay
	sec
	sbc <draw_at			; so many bytes are in use
	ldx <draw_packet
	cmp f:$400000 + PKT_OAM_USED,x
	bcs :+
	lda f:$400000 + PKT_OAM_USED,x
:
	cmp <draw_p
	bcc :+
	lda <draw_p
:
	sta f:$400000 + PKT_OAM_USED,x	; draw_end hides all of them
	sty <draw_at
	stz <draw_lost
	lda #1
	trb <draw_half
	rts

; draw_lines: after draw_end: the line manager (lines_table in lines.s) leaves out what a line cannot show. With 17 sprites or fewer there is nothing to do.
; In:      A = a number that goes up by one with every frame that is shown; the window as draw_begin left it.
; Changes: A, X, Y; the drawing's page and what the line manager borrows. Afterwards that page is the stack's again. D is DRAW_D.
draw_lines:
	tay
	lda <draw_at
	sec
	sbc #IN_WINDOW - 1
	sbc <draw_packet		; carry is set
	cmp #(ENTRIES - LINE_PIECES / 2) * 4
	bcc :+
	rtl				; that few can never be too many
:
	ldx <draw_packet
	pea IRAM
	pld
	jsl lines_table
	pea DRAW_D
	pld
	rtl
