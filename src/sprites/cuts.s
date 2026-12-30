; Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
;
; Pictures that the game shows only in part. Who teleports comes and goes row by row, two dissolve from above, the Doctor and Misery's block open and
; close at both ends. The console cannot cut a sprite, so the rows that are not to be seen are taken out of its tiles: they are sent once more with
; empty rows, in the packet that shows them, and only those 8 rows that are others than before.
;
; An object says how much is seen in its e_own_10 and with CUT_KNOWN that it has such a number: object_cut puts it into
; CUT_LIST. The frame calls cuts_before in front of draw_objects and cuts_after behind it when CUT_ANY is not 0; that question is all it costs else.
; When the number is 0 again, or the object is gone, its tiles become whole again: others may show the same ones.
; Which pictures can be cut, and where their rows of tiles lie, is known for each room (cuts.py writes the lists, CL_* and CS_*).
; The large door (138) loses columns instead, where it slides into its frame: CUT_COLUMNS + the number of columns, with CUT_RIGHT at the picture's
; right edge. Its strips are sent whole and then lose those columns; they are small and it happens in every eighth step.
; Who hangs on Quote's back (CUT_ON_QUOTE: 136, 259, 320 and her gun 321) is in the same list: in front of draw_objects it goes there where he is drawn, so it never
; moves a pixel against him. Nobody knows that place when the objects move: the walls, the camera and his own steady place come later.
; So it keeps where he was then (r_hung_x, r_hung_y), and what lies between the two is its place beside his picture.
;
; SA-1, A16, X16. Below, "number" is always 2 * a place in CUT_LIST: 0, 2, 4 or 6, and all cut_... are read with it.
.include "draw.inc"
.include "slots.inc"
.p816
.import CUT_ROOMS : far, ROOM_LOADS : far
.import up_src, up_bank, up_dest, up_size
.import fupload : far, farena_take : far
.import sprites_ready : far, loads_now : far
.import draw_x, draw_y
.export cuts_before : far, cuts_after : far, cuts_room

OBJ		= .loword(RECORDS)
CUTS		= ^CUT_ROOMS << 16	; bank of all tables
LOADS		= ^ROOM_LOADS << 16
r_type		= 80			; as in record.inc
r_hung_x	= 110			; own_6 and own_8, as in objects/shared_follow.inc
r_hung_y	= 112
r_own_10	= 114
UP_VRAM		= $80			; as in platform.inc
VRAM_OBJ	= $4000
; src/join/agree.s and agree_platform.s hold these numbers against their owners': the build stops when they differ
.export cuts_say_type : far = r_type, cuts_say_own : far = r_hung_x * 65536 + r_hung_y * 256 + r_own_10, cuts_say_upload : far = UP_VRAM, cuts_say_vram : far = VRAM_OBJ
PIXEL		= 1 << UNIT_SHIFT

; In e_own_10
CUT_ROWS	= $00FF
CUT_ASIDE	= $0100			; a pixel to the left; Pooh Black to the right
CUT_BOTH	= $0200			; the rows are missing at both ends
CUT_ABOVE	= $0400			; ... above
CUT_HIGHER	= $0800			; drawn 16 pixels higher
CUT_ON_QUOTE	= $1000			; it is drawn as far beside Quote's picture as it lies beside the place he had in its step. Alone, never with the others
CUT_LOWER	= $2000			; drawn 2 pixels lower: Misery's block, once it is open
DISSOLVES_UP	= 162			; Pooh Black goes down by the rows that he has lost, and what is left of him begins at the same place: so it is drawn higher by them

CUTS_MOST	= 4			; so many at once; one more is shown whole
CUT_COLUMNS	= $4000			; in e_own_10: CUT_ROWS is a number of columns, missing at the picture's left edge,
CUT_RIGHT	= $8000			; ... or at its right one
; In a strip's last byte, for a picture that loses columns (cuts.py, COLUMNS)
CS_MIRRORED	= $02			; shown mirrored: the strip's next tile stands left of its first one
CS_FIRST	= $1C			; * 4: the place of its first tile in the picture, in tiles
CS_WIDTH	= $E0			; * 32: the picture's width in tiles
UNKNOWN		= $FFFF			; in cut_done: not all of it could be sent

; A line of a room's list (cuts.py)
CL_FIRST	= 0
CL_BYTES	= 2
CL_PICTURES	= 4
CL_BASE		= 6
CL_NEAR		= 8			; 2 words
CL_LENGTH	= 12
; A strip of a picture; two bytes are in front of the first one
CS_ROW		= 0
CS_SIZE		= 1
CS_PLACE	= 2
CS_TILES	= 4			; 3 bytes
CS_TURNED	= 7			; 1: it is shown upside down
CS_LENGTH	= 8

.segment "SPRITEKEPT" : far
; For each of CUT_LIST. They belong to this file alone, and cuts_room makes them 0
cut_type:	.res 2 * CUTS_MOST	; what it is; 0 = not looked at yet
cut_picture:	.res 2 * CUTS_MOST	; the picture whose tiles are cut, 0 = none
cut_base:	.res 2 * CUTS_MOST	; its slot in VRAM
cut_line:	.res 2 * CUTS_MOST	; its line in the room's list
cut_done:	.res 2 * CUTS_MOST	; what its tiles show, as e_own_10
cut_moved:	.res 2 * CUTS_MOST	; not 0: it was drawn at another place in this frame, and this is its own:
cut_x:		.res 2 * CUTS_MOST
cut_x_high:	.res 2 * CUTS_MOST
cut_y:		.res 2 * CUTS_MOST
cut_y_high:	.res 2 * CUTS_MOST
cut_lines:	.res 2			; the room's list, 0 = none
CUT_KEPT_END:

; The part of $3000 that everybody may use inside one call: only cuts_after and what it calls use it here
C_AT .set $C0
; C_VAR: the next bytes of it get this name
.macro C_VAR name, size
	name = C_AT
	C_AT .set C_AT + size
.endmacro
C_VAR n_at, 2				; 2 * place in CUT_LIST
C_VAR n_wanted, 2			; its e_own_10 without CUT_LOWER
C_VAR n_any, 2				; not 0: somebody is still in the list
C_VAR n_line, 2				; its line in the room's list, CL_*
C_VAR n_picture, 2			; this object's picture now, as cut_picture
C_VAR n_base, 2				; the place of its slot in VRAM, 0 = its strips have whole places
C_VAR n_rows, 2				; of the whole picture
C_VAR n_strips, 2			; strips that are still to be looked at
C_VAR n_from, 2				; the first row that is seen and the first behind it: now
C_VAR n_to, 2
C_VAR n_had_from, 2			; ... and as it is in VRAM
C_VAR n_had_to, 2
C_VAR n_row, 2				; a strip's first row
C_VAR n_low, 2				; the same for the 8 rows of a strip
C_VAR n_high, 2
C_VAR n_had_low, 2
C_VAR n_had_high, 2
C_VAR n_tiles, 4			; where its tiles lie in the cartridge
C_VAR n_size, 2				; and how many bytes they have
C_VAR n_columns, 2			; as e_own_10 when columns are missing now, else 0
C_VAR n_force, 2			; not 0: columns are or were missing, so every strip is another one
C_VAR n_info, 2				; the strip's last byte
C_VAR n_tile, 2				; which tile of the strip
C_VAR n_mask, 2				; places on the way, then the points of a tile that stay
C_VAR n_line_of, 2			; the strip, CS_*
C_VAR n_late, 2				; strips that did not fit into the packet
C_VAR n_lower, 2			; CUT_LOWER of the object: no row is cut for it, but it stays in the list
.assert C_AT <= $100, error, "the scratch page"

.segment "SPRITECODE"
.a16
.i16

; cuts_room: a room begins: nothing is cut in it yet, and nobody is in the list.
; In:      A = the number of the room, DB = $40. Any D.
; Out:     cut_lines, CUT_ANY and CUT_LIST = 0, everything of CUT_KEPT = 0.
; Changes: A, X.
cuts_room:
	asl
	tax
	lda f:CUT_ROOMS,x
	pha
	ldx #CUT_KEPT_END - cut_type - 2
@clear_one:
	stz a:.loword(cut_type),x
	dex
	dex
	bpl @clear_one
	pla
	sta a:.loword(cut_lines)
	lda #0
	sta f:CUT_ANY
	.repeat CUTS_MOST, k
	sta f:CUT_LIST + 2 * k
	.endrepeat
	rts

; AS_QUOTE: object Y goes as far beside its place as Quote is drawn beside the one that he had in its step: less than a pixel, on a slope and where something
; pushes him a few more. drawn: his picture's place in pixels; had: the object's word with his place in its step; place: the object's field. For one direction.
; Changes A, keeps X, Y
.macro AS_QUOTE drawn, had, place
	.assert UNIT_SHIFT = 9, error, "pixels into the unit of the places"
	lda f:drawn
	xba
	and #$FF00
	asl
	sec
	sbc a:OBJ + had,y
	clc
	adc #PIXEL / 2			; to the nearest whole pixel beside him: between two of them it would shake with the camera
	pha
	clc
	adc a:OBJ + place,y
	and #.loword(-PIXEL)		; keeps C
	sta a:OBJ + place,y
	pla				; keeps C
	bmi :+
	bcc :+++
	lda a:OBJ + place + 2,y
	inc
	bra :++
:	bcs :++
	lda a:OBJ + place + 2,y
	dec
:	sta a:OBJ + place + 2,y
:
.endmacro

; cuts_before: whoever is drawn beside, above or below its place goes there for draw_objects; cut_x to cut_y_high keep its own place, and cuts_after brings it back.
; That is: Pooh Black, who dissolves from above and gets lower so; who hangs on Quote's back; a pixel to the side while somebody appears; and so on (CUT_*).
; To be called only when CUT_ANY is not 0, in front of draw_objects, and cuts_after has to follow behind it.
; In:      any D and DB.
; Changes: A, X, Y. Keeps D, DB.
cuts_before:
	phb
	pea $4040
	plb
	plb
	ldx #2 * CUTS_MOST - 2
@one:
	lda f:CUT_LIST,x
	bne @number_in_use
@away:
	jmp @next
@number_in_use:
	tay
	lda a:OBJ + r_type,y
	sec
	sbc a:.loword(cut_type),x
	beq @same			; 0: it was looked at in the last frame, or this is its first
	cmp a:OBJ + r_type,y
	bne @away			; another object has its record: cuts_after sees to that
@same:
	lda a:OBJ + r_own_10,y
	and #CUT_ASIDE | CUT_ABOVE | CUT_HIGHER | CUT_ON_QUOTE | CUT_LOWER
	beq @away
	sta a:.loword(cut_moved),x
	lda a:OBJ + r_x + 2,y
	sta a:.loword(cut_x_high),x
	lda a:OBJ + r_y,y
	sta a:.loword(cut_y),x
	lda a:OBJ + r_y + 2,y
	sta a:.loword(cut_y_high),x
	lda a:OBJ + r_x,y
	sta a:.loword(cut_x),x
	lda a:OBJ + r_type,y
	cmp #DISSOLVES_UP
	beq @dissolves
	lda a:.loword(cut_moved),x
	bit #CUT_ON_QUOTE
	bne @on_quote
	bit #CUT_LOWER
	bne @lower
	bit #CUT_HIGHER
	beq @aside
	lda #16 * PIXEL
	jsr up
@aside:
	lda a:.loword(cut_moved),x
	bit #CUT_ASIDE
	beq @next
	lda a:OBJ + r_x,y
	sec
	sbc #PIXEL
	sta a:OBJ + r_x,y
	bcs @next
	lda a:OBJ + r_x + 2,y
	dec
	bra @x_high
@dissolves:
	lda a:OBJ + r_own_10,y
	and #CUT_ROWS
	xba
	.repeat UNIT_SHIFT - 8
	asl
	.endrepeat
	jsr up
	lda a:.loword(cut_moved),x
	bit #CUT_ASIDE
	beq @next
	lda a:OBJ + r_x,y
	clc
	adc #PIXEL
	sta a:OBJ + r_x,y
	bcc @next
	lda a:OBJ + r_x + 2,y
	inc
@x_high:
	sta a:OBJ + r_x + 2,y
@next:
	dex
	dex
	bmi @all_seen_to
	jmp @one
@all_seen_to:
	plb
	rtl

@lower:
	lda a:OBJ + r_y,y
	clc
	adc #2 * PIXEL
	sta a:OBJ + r_y,y
	bcc @next
	lda a:OBJ + r_y + 2,y
	inc
	sta a:OBJ + r_y + 2,y
	bra @next

@on_quote:
	AS_QUOTE draw_x, r_hung_x, r_x
	AS_QUOTE draw_y, r_hung_y, r_y
	bra @next

; up: object Y goes up by A, in units of its place. Changes A. Keeps X, Y
up:
	eor #$FFFF
	sec
	adc a:OBJ + r_y,y
	sta a:OBJ + r_y,y
	bcs @no_borrow
	lda a:OBJ + r_y + 2,y
	dec
	sta a:OBJ + r_y + 2,y
@no_borrow:
	rts

; cuts_after: everybody is at its own place again (cuts_before), and tiles that show too much or too little of a picture are sent, in the packet that shows them.
; An object leaves the list when its e_own_10 is 0 and its tiles are whole, or when it is gone.
; To be called only when CUT_ANY is not 0, behind draw_objects: that has found the picture (r_pic). The packet's space and its jobs have to be open.
; In:      any D and DB.
; Out:     CUT_ANY: 0 when nobody is left.
; Changes: A, X, Y. Keeps D, DB.
cuts_after:
	phb
	phd
	pea $4040
	plb
	plb
	lda #IRAM
	tcd
	stz <n_any
	ldx #2 * CUTS_MOST - 2
@one:
	stx <n_at
	lda f:CUT_LIST,x
	bne @number_taken
	jmp @next
@number_taken:
	tay
	lda a:.loword(cut_moved),x
	beq @at_its_place
	stz a:.loword(cut_moved),x
	lda a:.loword(cut_x),x
	sta a:OBJ + r_x,y
	lda a:.loword(cut_x_high),x
	sta a:OBJ + r_x + 2,y
	lda a:.loword(cut_y),x
	sta a:OBJ + r_y,y
	lda a:.loword(cut_y_high),x
	sta a:OBJ + r_y + 2,y
@at_its_place:
	lda a:.loword(cut_type),x
	beq @new
	cmp a:OBJ + r_type,y
	beq @there
	; It is gone, or its record is another's
	jsr whole_again
	bcc @forget
	bra @stays
@new:
	lda a:OBJ + r_type,y
	bmi @forget
	sta a:.loword(cut_type),x
@there:
	lda a:OBJ + r_own_10,y
	bit #CUT_ON_QUOTE		; nothing is cut from these
	bne @stays
	pha
	and #CUT_LOWER
	sta <n_lower
	pla
	and #.loword(~CUT_LOWER)
	sta <n_wanted
	jsr find_cut
	beq @known			; nothing of it was drawn: its tiles stay as they are
	cmp a:.loword(cut_picture),x
	bne @other
	lda <n_base
	cmp a:.loword(cut_base),x
	beq @known
@other:
	lda <n_base			; in a slot the new picture has gone over the old one
	beq @leaves
	cmp a:.loword(cut_base),x
	beq @takes
@leaves:
	jsr whole_again			; what it showed until now
	bcs @stays
	ldx <n_at
@takes:
	lda <n_picture
	sta a:.loword(cut_picture),x
	lda <n_base
	sta a:.loword(cut_base),x
	lda <n_line
	sta a:.loword(cut_line),x
	stz a:.loword(cut_done),x
@known:
	lda <n_wanted
	jsr cut_to
	bcs @stays
	ldx <n_at
	lda <n_wanted
	ora <n_lower
	bne @stays
@forget:
	ldx <n_at
	lda #0
	sta f:CUT_LIST,x
	stz a:.loword(cut_type),x
	stz a:.loword(cut_picture),x
	bra @next
@stays:
	inc <n_any
@next:
	ldx <n_at
	dex
	dex
	bmi @end
	jmp @one
@end:
	lda <n_any
	sta f:CUT_ANY
	pld
	plb
	rtl

; ---- What cuts_after calls: with D = IRAM, DB = $40 ----
; find_cut: which picture of the room's list object Y shows.
; Out:     A, n_picture = its strips (as cut_picture); 0, with the zero flag = none of the list, or nothing was drawn. Else also n_line and n_base.
; Changes: n_low, n_high. Keeps X, Y.
find_cut:
	phx
	stz <n_picture
	lda a:OBJ + r_pic,y
	sta <n_low
	lda a:.loword(cut_lines)
@line:
	beq @none
	tax
	lda f:CUTS + CL_FIRST,x
	beq @none
	sta <n_high
	lda <n_low
	sec
	sbc <n_high
	cmp f:CUTS + CL_BYTES,x
	bcc @found
	txa
	adc #CL_LENGTH - 1		; carry is set
	bra @line
@found:
	stx <n_line
	adc f:CUTS + CL_PICTURES,x	; carry is clear
	pha
	lda f:CUTS + CL_BASE,x
	cmp #$FFFF			; it lies where the loader has put this object's slot: that is in its tile word
	bne @slot_in_vram
	lda a:OBJ + r_tile,y
	and #$01FF
	asl
	asl
	asl
	asl
	ora #VRAM_OBJ
@slot_in_vram:
	sta <n_base
	plx
	lda f:CUTS,x
	sta <n_picture
@none:
	plx
	lda <n_picture
	rts

; whole_again: nothing is cut any more from the tiles that number n_at has shown until now. Nobody has to send anything when they are whole, or when others lie in
; their place by now.
; In:      n_at.
; Out:     carry set: not now, the packet is full: call it again in the next frame. For tiles in a slot nothing is sent: slot_shown of that slot is 0 afterwards.
; Changes: A, X, Y and all that cut_to changes.
whole_again:
	ldx <n_at
	lda a:.loword(cut_done),x
	beq @yes			; they are whole
	lda a:.loword(cut_picture),x
	beq @yes
	ldy a:.loword(cut_line),x
	tyx
	lda f:CUTS + CL_NEAR,x
	ora f:CUTS + CL_NEAR + 2,x
	beq @no_near
	lda f:CUTS + CL_NEAR,x		; a near sprite that is not there any more: somebody else has its place
	and f:sprites_ready
	bne @send
	lda f:CUTS + CL_NEAR + 2,x
	and f:sprites_ready + 2
	beq @yes
@send:
	lda #0
	jmp cut_to
@no_near:
	ldx <n_at
	lda a:.loword(cut_base),x
	beq @send			; it is always there
	; In a slot: the next picture is sent as a whole in any case, so the loader forgets which one is there
	sta <n_low
	ldx a:.loword(loads_now) + LOADS_SLOTS
	ldy #0
@slot:
	lda f:LOADS + SLOT_VRAM,x
	cmp <n_low
	bne @on
	lda a:.loword(slot_shown),y
	bne @found			; two slots may lie in one place (room 37), but only one of them is in use
@on:
	txa
	clc
	adc #SLOT_BYTES
	tax
	iny
	iny
	cpy #2 * SLOTS_MOST
	bcc @slot
	bra @yes
@found:
	lda #0
	sta a:.loword(slot_shown),y
@yes:
	clc
	rts

; rows_of: which rows of a picture are seen.
; In:      A = as e_own_10, n_rows = how many the whole picture has.
; Out:     A = the first row that is seen, X = the first one behind it; not below A means none. $7F as the end: all to the last one.
; Changes: nothing else. Keeps Y.
rows_of:
	bit #CUT_COLUMNS
	bne @whole			; all rows of it
	bit #CUT_ROWS | CUT_ASIDE | CUT_BOTH | CUT_ABOVE
	beq @whole
	bit #CUT_BOTH
	bne @both
	bit #CUT_ABOVE
	bne @above
	and #CUT_ROWS
	tax
	lda #0
	rts
@whole:
	lda #0
	ldx #$7F
	rts
@above:
	and #CUT_ROWS
	ldx #$7F
	rts
@both:
	and #CUT_ROWS
	pha
	eor #$FFFF
	sec
	adc <n_rows
	bpl @some_rows
	lda #0
@some_rows:
	tax
	pla
	rts

; IN_STRIP: A = row A of the picture as one of the 8 rows of the strip at n_row: 0 to 8, 0 when it lies above it and 8 when below. Keeps X, Y
.macro IN_STRIP
	.local @low, @end
	sec
	sbc <n_row
	bpl @low
	lda #0
@low:
	cmp #9
	bcc @end
	lda #8
@end:
.endmacro

; cut_to: the tiles of number n_at show what A says: every strip that shows other rows than before is sent once more. While columns are missing, or were, every strip.
; In:      n_at, A = as e_own_10 without CUT_LOWER; 0 = the whole picture. cut_picture, cut_base, cut_done of this number.
; Out:     carry set: not all of them could be sent, and cut_done = UNKNOWN: in the next frame all are sent again. Clear: it is done, or there is nothing to do.
; Changes: A, X, Y, all n_... from n_rows on but n_lower, up_src, up_bank, up_dest, up_size.
cut_to:
	ldx <n_at
	cmp a:.loword(cut_done),x
	bne @is_another
	clc
	rts
@is_another:
	pha
	lda a:.loword(cut_picture),x
	bne @was_drawn
	pla
	clc				; it has not been drawn yet
	rts
@was_drawn:
	tax
	lda f:CUTS,x
	and #$00FF
	sta <n_rows
	lda f:CUTS + 1,x
	and #$00FF
	sta <n_strips
	inx
	inx
	stx <n_line_of
	stz <n_late
	stz <n_columns
	lda 1,s				; what was asked for
	bit #CUT_COLUMNS
	beq @rows_only
	sta <n_columns
@rows_only:
	ldx <n_at
	ora a:.loword(cut_done),x	; (UNKNOWN has the bit too, and then every strip is sent in any case)
	and #CUT_COLUMNS
	sta <n_force
	lda 1,s
	jsr rows_of
	sta <n_from
	stx <n_to
	ldx <n_at
	lda a:.loword(cut_done),x
	cmp #UNKNOWN
	bne @had_known
	lda #$4000			; no row of any strip: every one is another
	tax
	bra @had_rows
@had_known:
	jsr rows_of
@had_rows:
	sta <n_had_from
	stx <n_had_to
@strip:	; what it shows now: rows n_low to n_high of the 8, and what it showed: both 0 when none
	ldx <n_line_of
	lda f:CUTS + CS_ROW,x
	and #$00FF
	sta <n_row
	lda <n_had_from
	cmp #$4000
	beq @unknown
	IN_STRIP
	sta <n_had_low
	lda <n_had_to
	IN_STRIP
	cmp <n_had_low
	beq @had_none
	bcs @had_some
@had_none:
	stz <n_had_low
	lda #0
@had_some:
@unknown:
	sta <n_had_high
	lda <n_from
	IN_STRIP
	sta <n_low
	lda <n_to
	IN_STRIP
	cmp <n_low
	beq @none
	bcs @sees_some
@none:
	stz <n_low
	lda #0
@sees_some:
	sta <n_high
	cmp <n_had_high
	bne @other
	lda <n_low
	cmp <n_had_low
	bne @other
	lda <n_force
	beq @next
@other:
	jsr send_strip
@next:
	lda <n_line_of
	clc
	adc #CS_LENGTH
	sta <n_line_of
	dec <n_strips
	beq @last_strip
	jmp @strip
@last_strip:
	pla
	ldx <n_at
	ldy <n_late
	beq @all_sent
	lda #UNKNOWN
@all_sent:
	sta a:.loword(cut_done),x
	cpy #1				; carry: some are late
	rts

; send_strip: the strip n_line_of goes into the packet: its rows from n_low on and below n_high, the others empty; then without the columns that are missing.
; In:      n_line_of, n_low, n_high, n_columns, n_at.
; Out:     n_late is 1 more when the packet has no room for it.
; Changes: A, X, Y, n_low, n_high (a strip upside down), n_tiles, n_size, n_info, n_tile, n_mask, up_src, up_bank, up_dest, up_size.
send_strip:
	ldx <n_line_of
	lda f:CUTS + CS_TURNED - 1,x
	bit #$0100
	beq @not_turned
	lda #8
	sec
	sbc <n_low
	pha
	lda #8
	sbc <n_high			; carry is set
	sta <n_low
	pla
	sta <n_high
@not_turned:
	lda f:CUTS + CS_SIZE,x
	and #$00FF
	sta <n_size
	lda f:CUTS + CS_TILES,x
	sta <n_tiles
	lda f:CUTS + CS_TILES + 2,x
	sta <n_tiles + 2
	lda f:CUTS + CS_PLACE,x
	ldx <n_at
	clc
	adc a:.loword(cut_base),x
	sta <up_dest
	lda <n_size
	jsl farena_take			; it takes nothing with DB
	bcc @has_space
	jmp @late
@has_space:
	stx <up_src
	; Tile by tile into the packet's space (X): each row has two bytes at Y and two more 16 bytes further
	ldy #0
@tile:
	lda #0
@row:
	cmp <n_low
	bcc @empty
	cmp <n_high
	bcs @empty
	pha
	lda [<n_tiles],y
	sta a:0,x
	tya
	ora #16
	tay
	lda [<n_tiles],y
	sta a:16,x
	tya
	and #$FFEF
	tay
	pla
	bra @done
@empty:
	stz a:0,x
	stz a:16,x
@done:
	iny
	iny
	inx
	inx
	inc
	cmp #8
	bne @row
	txa
	clc
	adc #16
	tax
	tya
	adc #16
	tay
	cpy <n_size
	bcc @tile
	sty <up_size
	lda <n_columns
	bne @loses_columns
	jmp @send
@loses_columns:
	; Columns: tile by tile, how many of its eight lie in what is missing
	ldx <n_line_of
	lda f:CUTS + CS_TURNED,x
	and #$00FF
	sta <n_info
	stz <n_tile
	ldx <up_src
@column:
	lda <n_info			; the tile's place in the picture, in tiles
	and #CS_FIRST
	lsr
	lsr
	sta <n_mask
	lda <n_info
	and #CS_MIRRORED
	beq @to_the_right
	lda <n_mask
	sec
	sbc <n_tile
	bra @tile_place
@to_the_right:	lda <n_mask
	clc
	adc <n_tile
@tile_place:
	bit <n_columns
	bpl @from_left_edge				; from the left edge: so many tiles lie between
	sta <n_mask			; from the right one
	lda <n_info
	.repeat 5
	lsr
	.endrepeat
	dec
	sec
	sbc <n_mask
@from_left_edge:
	asl
	asl
	asl
	sta <n_mask
	lda <n_columns
	and #CUT_ROWS
	sec
	sbc <n_mask			; so many columns of this tile are missing
	beq @whole_tile
	bmi @whole_tile
	cmp #8
	bcc @eight_at_most
	lda #8
@eight_at_most:
	asl
	tay
	lda <n_columns			; on the left of the tile as it lies in video memory, when the picture's left edge is cut and it is not mirrored,
	asl				; or the right edge and it is
	lda <n_info
	and #CS_MIRRORED
	bcc @which_side
	eor #CS_MIRRORED
@which_side:
	phx
	tyx
	cmp #0
	bne @left_stays
	lda f:keep_right,x
	bra @mask_known
@left_stays:	lda f:keep_left,x
@mask_known:
	plx
	sta <n_mask
	ldy #16
@points:
	lda a:0,x
	and <n_mask
	sta a:0,x
	inx
	inx
	dey
	bne @points
	bra @tile_done
@whole_tile:
	txa
	clc
	adc #32
	tax
@tile_done:
	inc <n_tile
	lda <n_tile
	.repeat 5
	asl
	.endrepeat
	cmp <up_size
	bcs @send
	jmp @column
@send:
	lda #$0040
	sta <up_bank
	phb
	pea 0				; it counts what it refuses with DB = 0
	plb
	plb
	lda #UP_VRAM
	jsl fupload
	plb
	bcs @late
	rts
@late:
	inc <n_late
	rts
; What is left of a tile's rows of points when so many columns are missing: on its left, on its right. Both bit planes of a row at once
keep_right:	.word $FFFF, $7F7F, $3F3F, $1F1F, $0F0F, $0707, $0303, $0101, $0000
keep_left:	.word $FFFF, $FEFE, $FCFC, $F8F8, $F0F0, $E0E0, $C0C0, $8080, $0000
