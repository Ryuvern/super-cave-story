; Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
;
; The fixed cells, 0 to 18: Quote, his gun, the rising word, the shots of up to three weapons (weapon.s). They are the same in all rooms, but only one picture of
; Quote and one of his gun, one word (turns.s) and few weapons are there at a time. Everything else is slots.s.
;
; What is sent, in this order: Quote's picture, his gun's, a new weapon, and then only what the room's own sprites need. All of it goes into the packet of
; the picture that shows it, so nothing is late; when there is no room, the old picture stays for a frame.
;
; SA-1, A16, X16. The far routine, sprites_level: any D and DB. Inside: D = $3000, DB = $40. A, X, Y are lost unless a line says otherwise.
.include "draw.inc"
.include "slots.inc"
.include "small_records.inc"
.p816
.import menu_on : far, CREDITS_SCREEN : abs		; src/ui: the open screen, and its number when the credits run
.import ROOM_SMALL : far, QUOTE_ROWS : far, GUN_ROWS : far, WEAPON_USES : far
.import weapon_turn : far, weapon_room : far, weapon_shots : far, weapon_wanted : far, weapon_now : far, weapon_short : far, shots_now : far
.import send_first
.importzp m_list, m_place
.import p_frame, p_dir, p_flags, p_equipment, p_up, p_down, hud_weapon
.import turn_lent : far, turn_lose : far
.import weapon_type : far, weapon_level : far, cells_lent : far
.import far_shots_all : far, far_trail_go : far
.export cells_begin, cells_room, sprites_level : far, cells_wanted : far
.export quote_shown : far, quote_row : far, gun_row : far, small_shield : far
.export small_fx : far, small_glyphs : far, small_usual : far, small_star : far

PAGE		= $3000
SMALL		= ^ROOM_SMALL << 16	; bank of small_rooms.s, which small.py makes
VRAM_OBJ	= $4000
PLAYER_HIDDEN	= $02			; p_flags
PLAYER_ALIVE	= $80
EQUIP_MASK	= $40			; p_equipment
; src/join/agree.s and agree_platform.s hold these numbers against their owners': the build stops when they differ
.export cells_say_vram : far = VRAM_OBJ, cells_say_player : far = PLAYER_HIDDEN * 256 + PLAYER_ALIVE, cells_say_mask : far = EQUIP_MASK

; ROOM_SMALL: 16 bytes for each room
RS_EFFECTS	= 0
RS_USUAL	= 2
RS_GLYPHS	= 4
RS_STAR		= 6
RS_SHIELD	= 8
RS_HERS		= 10			; what Curly shoots on Quote's back: the list of her pictures, 0 = she is not here. In a room without cells for all of them turns.s sends their tiles
HERS		= 175			; its first number; right, left, up, down, two each
HERS_COUNT	= 8

.segment "SPRITEKEPT" : far
quote_shown:	.res 2			; the list of his picture that is in his cell, 0 = none
quote_row:	.res 2			; what draw_player shows: its line
gun_shown:	.res 2			; the same for the gun in his hand
gun_row:	.res 2
weapon_next:	.res 2			; weapon * 4 + level + 1 of the weapon in use, when it or its level is a new one: before its first shot. 0 = none
cells_wanted:	.res 2			; not 0: weapon_wanted, weapon_short, or weapon_next is
hers_at:	.res 2			; her table, 0 = none
lent_seen:	.res 2			; cells_lent as it was in the last frame
small_fx:	.res 2			; ROOM_SMALL of this room
small_usual:	.res 2
small_glyphs:	.res 2
small_star:	.res 2
small_shield:	.res 2

.segment "SPRITECODE"
.a16
.i16

; ================================================================ once in each frame, before the room's own sprites (sprites_send)

; cells_begin: has Quote, his gun or his weapon another picture than in the last frame? Then it is sent. With this, sprites_send takes 370 cycles when nothing has changed.
; In:      D = $3000, DB = $40.
; Changes: A, X, Y, the scratch page (slots.s); quote_shown, quote_row, gun_shown, gun_row: what draw_player shows. When a weapon is wanted or the interface has
;          borrowed cells or given them back: also shots_now, cells_wanted, lent_seen and the words of weapon.s.
cells_begin:
	lda f:p_flags			; dead or hidden: nobody draws him
	and #PLAYER_ALIVE | PLAYER_HIDDEN
	cmp #PLAYER_ALIVE
	bne @weapon
	lda f:p_dir			; not 0 = to the right?
	cmp #1
	lda f:p_frame
	rol
	asl
	asl
	asl
	tax
	lda f:p_equipment
	and #EQUIP_MASK			; the second half of the rows is Quote with the mask of a Mimiga
	beq @his_row
	txa
	adc #12 * 16			; carry is clear
	tax
@his_row:
	lda f:SMALL + .loword(QUOTE_ROWS),x
	cmp a:.loword(quote_shown)
	bne @quote
@same:
	stx a:.loword(quote_row)	; the same tiles, but perhaps turned over
@gun:
	lda f:hud_weapon
	asl
	tax
	lda f:p_up
	cmp #1				; carry: looks up
	lda f:weapon_type,x
	rol				; 8 lines of 16 bytes for each weapon: 4 for the look, 2 for the direction
	tax
	lda f:p_down
	cmp #1
	txa
	rol
	tax
	lda f:p_dir
	cmp #1
	txa
	rol
	asl
	asl
	asl
	asl
	tax
	lda f:SMALL + .loword(GUN_ROWS),x
	cmp a:.loword(gun_shown)
	bne @new_gun
	stx a:.loword(gun_row)
@weapon:
	lda a:.loword(cells_lent)
	cmp a:.loword(lent_seen)
	bne @lent
	lda a:.loword(cells_wanted)
	bne wants
	rts
@quote:	; another picture of him, A = its list, X = its row. When the packet has no room the old one stays, and its row, too
	sta <m_list
	lda f:menu_on			; behind each door of the credits he is there for a moment where a play begins at such a door, until the script hides
	cmp #CREDITS_SCREEN		; him: his picture, and at @new_gun the gun in his hand with its colours, would lie over those of a figure beside
	beq @gun			; the list, which came with the room (menu_credits_cells)
	lda #VRAM_OBJ
	jsr send_cell
	bcs @gun
	sta a:.loword(quote_shown)
	bra @same
@new_gun:
	cmp #0				; none
	beq @gun_there
	sta <m_list
	lda f:menu_on			; as at @quote
	cmp #CREDITS_SCREEN
	beq @weapon
	lda #VRAM_OBJ + 2 * 16
	jsr send_cell
	bcs @weapon
@gun_there:
	sta a:.loword(gun_shown)
	stx a:.loword(gun_row)
	bra @weapon
@lent:	; the interface has borrowed cells of the shots, or given them back: what is there has to be found out anew
	sta a:.loword(lent_seen)
	lda f:turn_lent
	beq @all_again
	lda #HIGH_CELLS			; the interface has something there, or gives back what was there before
	jsl turn_lose
@all_again:
	jsl weapon_turn
	jsr build
	bra still_wanted

; build: shots_now, all of it: where the picture of every shot is. Changes A, X, Y, the scratch page
build:
	jsl weapon_shots
	jmp hers_build

; wants: cells_wanted is not 0: a weapon has been fired that is not there (weapon_wanted), one is not complete (weapon_short), or he has another one in his hand
; (weapon_next). That one is sent before its first shot when no shot is in the air. Who has to wait for the next packet is still wanted
wants:
	lda a:.loword(weapon_wanted)
	ora a:.loword(weapon_short)
	bne @weapon
	lda a:.loword(weapon_next)	; nobody has shot with it yet
	beq waits
	cmp a:.loword(weapon_now)	; the one that fired last: its pictures are there or on their way
	beq has_it
	lda f:far_shots_all		; what is in the air would get its colours
	bne none_wanted
	lda f:far_trail_go
	cmp #FX_LAST
	bcc none_wanted
	lda a:.loword(cells_lent)
	bne none_wanted
	lda a:.loword(weapon_next)
	sta a:.loword(weapon_wanted)
	stz a:.loword(weapon_next)
@weapon:
	jsl weapon_turn
still_wanted:	; cells_wanted = what is left to be done. Changes A
	lda a:.loword(weapon_wanted)
	ora a:.loword(weapon_short)
	ora a:.loword(weapon_next)
	sta a:.loword(cells_wanted)
	rts
has_it:
	stz a:.loword(weapon_next)
waits:
	jsr still_wanted
none_wanted:
	rts

; hers_build: the pictures of the shots that Curly fires on Quote's back go into shots_now, where the stars are already. Changes A, X
hers_build:
	ldx a:.loword(hers_at)
	beq @no_hers
	.repeat HERS_COUNT, k
	lda f:SMALL + 2 * k,x
	sta f:shots_now + 2 * (HERS + k)
	.endrepeat
@no_hers:
	rts

; send_cell: list m_list to place A in VRAM. Out: carry clear, A = the list; carry set: not now. Keeps X. Changes A, Y, m_place, m_end
send_cell:
	sta <m_place
	phx
	ldx <m_list
	jsr send_first
	plx
	lda <m_list
	rts

; ================================================================ what others call

; sprites_level: the weapon in use or its level is another one: its pictures are sent when no shot is in the air any more, so that its first shot has them.
; In:      hud_weapon, weapon_type, weapon_level. Any D, any DB. Changes A, X; weapon_next, cells_wanted. A weapon without pictures changes neither.
sprites_level:
	lda f:hud_weapon
	asl
	tax
	lda f:weapon_level,x
	beq @none			; no weapon yet
	pha
	lda f:weapon_type,x
	tax
	lda f:SMALL + .loword(WEAPON_USES),x
	and #$00FF
	beq @nothing			; it shoots nothing that has a picture
	clc
	adc 1,s
	dec
	sta f:weapon_next
	lda #1
	sta f:cells_wanted
@nothing:
	plx
@none:
	rtl

; ================================================================ a room begins

; cells_room: a room begins: all of the fixed cells are sent again, for some screens without play use them for something else,
; and what the room has for small things is noted.
; In:      A = the room's number, D = $3000, DB = $40. Changes A, X, Y, the scratch page
cells_room:
	asl
	asl
	asl
	asl
	tax
	lda f:SMALL + .loword(ROOM_SMALL) + RS_EFFECTS,x
	sta a:.loword(small_fx)
	lda f:SMALL + .loword(ROOM_SMALL) + RS_USUAL,x
	sta a:.loword(small_usual)
	lda f:SMALL + .loword(ROOM_SMALL) + RS_GLYPHS,x
	sta a:.loword(small_glyphs)
	lda f:SMALL + .loword(ROOM_SMALL) + RS_STAR,x
	sta a:.loword(small_star)
	lda f:SMALL + .loword(ROOM_SMALL) + RS_SHIELD,x
	sta a:.loword(small_shield)
	stz a:.loword(quote_shown)
	stz a:.loword(quote_row)
	stz a:.loword(gun_shown)
	stz a:.loword(gun_row)
	lda f:SMALL + .loword(ROOM_SMALL) + RS_HERS,x
	sta a:.loword(hers_at)
	jsl weapon_room
	inc a:.loword(cells_wanted)
	lda f:cells_lent
	sta a:.loword(lent_seen)
	jmp build
