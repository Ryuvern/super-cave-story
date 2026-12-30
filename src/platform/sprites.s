; Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
;
; Sprite list: the 512 + 32 byte sprite table of the packet being filled. Every sprite has a class (spr_who, platform.inc). At
; the end of the frame the line manager hides what is too much for a line.
; Sprites added first are in front. Everything is SA-1, A16, X16, D = $3000, DB = 0.
; In the game only the interface adds its sprites here, at the table's lower end; all that belongs to the room goes through src/sprites, which fills
; the table from the upper end. src/join/sprites.s ends the table there, and the line manager is src/sprites/lines.s.
; sprites_end_alone below, for a table that only the platform fills, stands in the cartridge too, but the game does not call it.
;
; More than 128 sprites: in the first such frame a sprite that finds the table full takes the place of a less important one,
; and it is counted how many each group asks for. In the frame after it the 128 entries are shared out beforehand: the most
; important groups get what they asked for last time, the least important ones are refused at once. That goes on until a frame
; asks for no more than 128.
.include "lines.inc"
.import up_left
.export sprites_begin

.segment "PLATDP"
spr_x:		.res 2
spr_y:		.res 2
spr_tile:	.res 2
spr_flip:	.res 2			; argument of sprite_meta: 0 or SPR_HFLIP
spr_who:	.res 2			; argument of all three: WHO_... constants
oam_next:	.res 2			; next free entry, offset in bank $40
oam_limit:	.res 2			; where the quick way of adding a sprite ends: at oam_end, or at once while spr_counting
oam_end:	.res 2			; end of the 128 entries
oam_high:	.res 32			; ninth x bit and size bit of all sprites, 2 bits each

full_sorted:	.res 2			; full list: 1 + sprites that have taken another one's entry in this frame; 0 = its entries are not
					;   in the lists of FULL_TOPS yet,
full_place:	.res 2			;   place in give_way of the group that gives way now, * 2,
full_below:	.res 2			;   place of the new sprite's group, * 2,
full_size:	.res 2			;   and its size: 0 = 16x16, not 0 = 8x8

; How many more sprites each group may add, a word at 2 * spr_who. Valid while spr_counting; else 0. The class 7 does not
; exist, so its words hold other variables.
spr_left:	.res 2 * WHO_CLASS
spr_counting:	.res 2			; not 0: every sprite is counted in spr_left
		.res 2 * WHO_CLASS
share_who:	.res 2			; 2 * spr_who of the group that got only a part of what it asks for, or NOBODY,
		.res 2 * WHO_CLASS
share_part:	.res 2			;   and how much that was
		.res 2 * WHO_CLASS
MOST_REPLACED	= 32			; so many may do that in one frame. The others are not worth its 300 cycles each
UNLIMITED	= $4000			; value of spr_left for a group that may add as many as it wants
NOBODY		= $FFFF
; Scratch of share_out
share_turn	= full_below
share_room	= full_place

.segment "PLATRAM"
spr_turn:	.res 2			; frame number modulo 4, times WHO_TURN
spr_spared:	.res 2			; goes on by SPARED each time spr_turn has gone round. Nothing in the game reads it

.segment "CODE"
.a16
.i16

; sprites_begin: empty the list. Changes A.
sprites_begin:
	lda <pkt_base
	sta <oam_next
	clc
	adc #ENTRIES * 4
	sta <oam_end
	sta <oam_limit
	stz <full_sorted
	lda spr_turn
	adc #WHO_TURN			; carry is clear
	and #WHO_TURNS
	sta spr_turn
	bne :+
	lda spr_spared
	adc #SPARED_STEP
	and #ENTRIES - 1
	sta spr_spared
:
	; Every sprite starts as "16x16, x below 256"; the rare others are corrected one by one
	lda #$AAAA
	.repeat 16, i
	sta <oam_high + i * 2
	.endrepeat
	lda <spr_counting
	bne share_out
	rts

; share_out: the last frame asked for more than 128 sprites, or its entries were shared out. Share them out by what it asked
; for, or go back to the quick way when that was no more than 128. Changes A, X, Y.
share_out:
	lda spr_turn
	asl
	sta <share_turn
	lda #ENTRIES
	sta <share_room
	ldx #(ALL_GROUPS - 1) * 2
@group:	; from the most important one down. Y = 2 * spr_who of its sprites
	lda a:give_way,x
	eor <share_turn
	tay
	lda #0
	sec
	sbc a:spr_left,y
	cpy <share_who
	bne :+
	clc
	adc <share_part
	bra @asked
:
	cmp #$8000
	bcc @asked
	adc #UNLIMITED - 1		; carry is set
@asked:	; A = sprites that the group asked for
	sta <pl_tmp
	lda <share_room
	sec
	sbc <pl_tmp
	bcc @part
	sta <share_room
	lda #UNLIMITED
	sta a:spr_left,y
	dex
	dex
	bpl @group

	; There was room for all
	.repeat 4, i
	.repeat WHO_CLASS, j
	stz <spr_left + (i * 8 + j) * 2
	.endrepeat
	.endrepeat
	stz <spr_counting
	rts

@part:	; this group gets what is left, those below it nothing
	sty <share_who
	lda <share_room
	sta <share_part
	sta a:spr_left,y
	bra @nothing_next
@nothing:
	lda a:give_way,x
	eor <share_turn
	tay
	lda #0
	sta a:spr_left,y
@nothing_next:
	dex
	dex
	bpl @nothing
	lda <pkt_base
	sta <oam_limit
	rts

; sprites_end_alone: hide the entries that the last use of this packet filled and this one did not, copy the high table.
; Changes A, X, Y. Nothing calls it: the game's is sprites_end of src/join/sprites.s.
sprites_end_alone:
	ldx <pkt_base
	lda f:BWRAM + PKT_OAM_USED,x
	clc
	adc <pkt_base
	sta <pl_tmp			; end of the entries that are visible in the old list
	lda <oam_next
	sec
	sbc <pkt_base
	sta f:BWRAM + PKT_OAM_USED,x
	lsr
	lsr
	sta sh_sprites
	ldx <oam_next
	lda #HIDDEN_Y << 8
	bra @test
@hide:
	sta f:BWRAM,x
	inx
	inx
	inx
	inx
@test:
	cpx <pl_tmp
	bcc @hide
	ldx <oam_end			; the high table follows the 128 entries
	.repeat 16, i
	lda <oam_high + i * 2
	sta f:BWRAM + i * 2,x
	.endrepeat
	rts

; APPEND: write one entry. In: X = x, Y = y, A = tile word. Out: X = the entry's offset, A = X + 4, carry clear.
; When the quick way is closed it jumps to "ask", which may come back to "write" with A = x and X = oam_next.
.macro APPEND ask, write
	sta <spr_tile
	txa
	ldx <oam_next
	cpx <oam_limit
	bcs ask
write:
	SPRITE_WRITE			; the limit test left carry clear
.endmacro

; ASK: may this sprite use an entry? In: A = x, Y = y, spr_tile, spr_who. Keeps Y.
.macro ASK write, refused, full
	sta <spr_x
	lda <spr_who
	asl
	tax
	dec <spr_left,x
	bpl :+
	jmp refused
:
	ldx <oam_next
	cpx <oam_end
	bcc :+
	jmp full
:
	lda <spr_x
	jmp write
.endmacro

; CHANGE_HIGH: change a fresh entry's two bits in oam_high. In: X = the entry's offset. Changes A, X. Keeps Y.
.macro CHANGE_HIGH bits
	sty <spr_y
	txa
	and #$01FC			; 4 * the entry's number
	tax
	ldy a:high_word,x
	lda a:$0000,y
	eor a:bits,x
	sta a:$0000,y
	ldy <spr_y
.endmacro

; sprite16: add a 16x16 sprite; nothing happens when it is off the screen.
; In: X, Y = screen position of its top left corner (signed), A = tile word (SPR_... constants, plus
; SPR_HFLIP / SPR_VFLIP), spr_who. Changes A, X. Keeps Y.
sprite16:
	cpy #SCREEN_H
	bcs @above
@tall:
	cpx #SCREEN_W
	bcs @beside
	APPEND @ask, @write
	rts
@above:
	cpy #.loword(-15)
	bcs @tall
@off:
	rts
@beside:
	cpx #.loword(-15)
	bcc @off
	APPEND @ask_beside, @write_beside
	CHANGE_HIGH high_left		; x is negative: set the ninth bit
	rts
@ask:
	ASK @write, refused16, full16
@ask_beside:
	ASK @write_beside, refused16, full16

refused16:	; In: Y = y, X = 2 * spr_who. Its group has used up its share, or this is the first sprite of the frame that finds the table full
	lda <spr_counting
	beq :+
	inc sh_dropped
	rts
:
	jsr count_entries
full16:
	stz <full_size
	bra table_full

refused8:	; as refused16, for a small sprite
	lda <spr_counting
	beq :+
	inc sh_dropped
	rts
:
	jsr count_entries
full8:
	lda #1
	sta <full_size

; table_full: all 128 entries are in use. An effect is not worth a search; anything else takes the place of the last sprite of
; the group that gives way first, if that group comes before its own. The first such search of a frame sorts the 128 entries,
; and after MOST_REPLACED of them the rest is refused.
; In: spr_x, Y = y, spr_tile, spr_who, full_size. Changes A, X. Keeps Y.
table_full:
	inc sh_dropped
	lda <spr_who
	and #WHO_CLASS
	bne sprite_replace
	.assert WHO_EFFECT = 0, error
	rts
sprite_replace:
	lda <full_sorted
	beq @sort
	cmp #MOST_REPLACED + 1
	bcc @ready
	rts
@sort:
	sty <spr_y
	jsr full_sort
	ldy <spr_y
@ready:
	sty <spr_y
	lda <spr_who
	eor spr_turn
	asl
	tay
	lda a:place_of,y
	sta <full_below
	ldx <full_place
@look:
	cpx <full_below
	bcs @refuse
	ldy a:give_way,x
	lda a:FULL_TOPS,y
	bne @found
	inx
	inx
	bra @look
@refuse:
	stx <full_place
	ldy <spr_y
	rts

@found:	; A = offset of the entry that gives way
	inc <full_sorted
	stx <full_place
	tax
	lda f:SPR_LINK,x
	sta a:FULL_TOPS,y
	lda <spr_who
	sta f:SPR_INFO,x
	eor spr_turn
	asl
	tay
	lda a:FULL_TOPS,y
	sta f:SPR_LINK,x
	txa
	sta a:FULL_TOPS,y
	lda <spr_x
	sta f:BWRAM,x
	lda <spr_y
	sta f:BWRAM + 1,x
	lda <spr_tile
	sta f:BWRAM + 2,x
	; Its two bits: 16x16 = 2, 8x8 = 0, plus 1 when x is negative
	txa
	and #$01FC
	tax
	ldy a:high_word,x
	lda <full_size
	bne @small
	lda a:$0000,y
	ora a:high_small_left,x		; both bits on, and one off
	eor a:high_left,x
@sign:
	bit <spr_x
	bmi @left
@put:
	sta a:$0000,y
	ldy <spr_y
	rts
@small:
	lda a:$0000,y
	ora a:high_small_left,x		; both bits on, and both off
	eor a:high_small_left,x
	bra @sign
@left:
	ora a:high_left,x
	bra @put

; sprite8: add an 8x8 sprite. In, Changes, Keeps: as sprite16.
sprite8:
	cpy #SCREEN_H
	bcs @above
@tall:
	cpx #SCREEN_W
	bcs @beside
	APPEND @ask, @write
	CHANGE_HIGH high_small
	rts
@above:
	cpy #.loword(-7)
	bcs @tall
@off:
	rts
@beside:
	cpx #.loword(-7)
	bcc @off
	APPEND @ask_beside, @write_beside
	CHANGE_HIGH high_small_left
	rts
@ask:
	ASK @write, refused8, full8
@ask_beside:
	ASK @write_beside, refused8, full8

; count_entries: count the 128 sprites of the table and the new one in spr_left, so that the next frame knows what this one asked
; for. In: X = 2 * spr_who of the new one, Y = y. Changes A, X. Keeps Y.
count_entries:
	sty <spr_y
	lda #UNLIMITED
	.repeat 4, i
	.repeat WHO_CLASS, j
	sta <spr_left + (i * 8 + j) * 2
	.endrepeat
	.endrepeat
	dec <spr_left,x
	inc <spr_counting
	lda #NOBODY
	sta <share_who
	ldy <pkt_base
	phb
	pea .loword((^BWRAM << 8) | ^BWRAM)
	plb
	plb
@four:
	.repeat 4, i
	lda a:.loword(SPR_INFO) + i * 4,y
	asl
	tax
	dec <spr_left,x
	.endrepeat
	tya
	clc
	adc #16
	tay
	cpy <oam_end
	bcc @four
	plb
	ldy <spr_y
	rts

; full_sort: put all 128 entries on the lists of their groups (FULL_TOPS, SPR_LINK), the first one last: so the one that is furthest behind gives way first.
; Changes A, X, Y, full_sorted, full_place.
full_sort:
	.repeat WHO_GROUPS, i
	stz a:FULL_TOPS + i * 2
	.endrepeat
	inc <full_sorted
	stz <full_place
	ldx <pkt_base
@four:
	.repeat 4, i
	lda f:SPR_INFO + i * 4,x
	eor spr_turn
	asl
	tay
	lda a:FULL_TOPS,y
	sta f:SPR_LINK + i * 4,x
	txa
	.if i > 0
	clc
	adc #i * 4
	.endif
	sta a:FULL_TOPS,y
	.endrepeat
	txa
	clc
	adc #16
	tax
	cpx <oam_end
	bcc @four
	rts

.segment "RODATA"
.macro GROUP_WORD group
	.word (group) * 2
.endmacro
give_way:	; groups in the order in which they give way,
	GIVE_WAY_ORDER GROUP_WORD
	.repeat 4, i			; and the player's, which never do
	GROUP_WORD WHO_PLAYER + i * WHO_TURN
	.endrepeat
ALL_GROUPS	= (* - give_way) / 2
	.assert ALL_GROUPS = GIVE_WAY_GROUPS + 4, error
place_of:	; and the place of each group in that list; the player's come after all others
	PLACES_OF_GROUPS
; For entry n, at n * 4: the address of its word in oam_high, and the changes that make a fresh "16x16, x below 256" an 8x8
; sprite, one with a negative x, or both.
high_word:
	.repeat 128, n
	.word oam_high + (n / 8) * 2, 2 << ((n & 7) * 2)
	.endrepeat
high_small	= high_word + 2
high_left:
	.repeat 128, n
	.word 1 << ((n & 7) * 2), 3 << ((n & 7) * 2)
	.endrepeat
high_small_left	= high_left + 2

.segment "CODE"

; sprite_meta: add a picture made of several sprites. Neighbouring parts take turns when a line is too full.
; In: X, Y = screen position of the top left corner, A = its description (bank 0):
;	.byte count of 16x16 parts, count of 8x8 parts, width in pixels, 0
;	.word x, y, tile word		for each part, the 16x16 ones first
; spr_flip = 0, or SPR_HFLIP to mirror it; spr_who. Changes A, X, Y, pl_ptr, meta_..., spr_tile, and the turn in spr_who.
; The game does not call it, nor sprite_stream.
sprite_meta:
	sta <pl_ptr
	stx <meta_x
	sty <meta_y
	lda (<pl_ptr)
	and #$00FF
	sta <meta_big
	ldy #1
	lda (<pl_ptr),y
	and #$00FF
	sta <meta_small
	iny
	lda (<pl_ptr),y
	and #$00FF
	sta <meta_width
	lda <pl_ptr
	clc
	adc #4
	sta <pl_ptr
	lda <meta_big
	beq @small
@big:
	lda #16
	jsr meta_part
	jsr sprite16
	dec <meta_big
	bne @big
@small:
	lda <meta_small
	beq @done
@next:
	lda #8
	jsr meta_part
	jsr sprite8
	dec <meta_small
	bne @next
@done:
	rts

; meta_part: fetch the next part and step pl_ptr past it.
; In: A = the part's size in pixels. Out: X, Y, A as sprite16 and sprite8 want them, spr_who with the next turn.
meta_part:
	bit <spr_flip
	bvs @mirror			; bit 14
	lda <meta_x
	clc
	adc (<pl_ptr)
	bra @have_x
@mirror:	; x = meta_x + width - size - part x
	eor #$FFFF
	sec
	adc <meta_width
	clc
	adc <meta_x
	sec
	sbc (<pl_ptr)
@have_x:
	tax
	lda <spr_who
	clc
	adc #WHO_TURN
	and #WHO_CLASS | WHO_TURNS
	sta <spr_who
	ldy #4
	lda (<pl_ptr),y
	eor <spr_flip
	sta <spr_tile
	ldy #2
	lda (<pl_ptr),y
	clc
	adc <meta_y
	tay
	lda <pl_ptr
	clc
	adc #6
	sta <pl_ptr
	lda <spr_tile
	rts

.segment "PLATDP"
meta_x:		.res 2
meta_y:		.res 2
meta_width:	.res 2
meta_big:	.res 2
meta_small:	.res 2

.segment "CODE"

; sprite_stream: send one 16x16 frame (128 bytes: top two tiles, then bottom two) to a sprite cell.
; Call it only when the frame has changed. In: X = address of the frame, A = its bank, Y = VRAM word
; address of the cell (VRAM_... constants). Out: carry set = refused, try again next frame. Changes A, X, up_...
sprite_stream:
	stx <up_src
	sta <up_bank
	sty <up_dest
	lda #64
	sta <up_size
	; Refuse both halves or none
	lda <up_left
	cmp #2 * (64 + JOB_COST)
	bcc @refuse
	lda #UP_VRAM
	jsr upload
	bcs @refuse
	lda <up_src
	adc #64
	sta <up_src
	lda <up_dest
	adc #$100			; 16 tiles further: the row below
	sta <up_dest
	lda #UP_VRAM
	jmp upload
@refuse:
	sec
	rts

fsprite16:	jsr sprite16
		rtl
fsprite8:	jsr sprite8
		rtl
fsprite_meta:	jsr sprite_meta
		rtl
fsprite_stream:	jsr sprite_stream
		rtl
