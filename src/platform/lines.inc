; Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
;
; The sprite-line manager's memory and its order of giving way, for src/platform/sprites.s, src/sprites/lines.s and src/join/sprites.s.
; What a file of the game needs (WHO_..., spr_who) is in platform.inc.
.ifndef LINES_INC
LINES_INC = 1
.include "platform.inc"

WHO_GROUPS	= 32

.global lines_table
.global oam_high, spr_turn, spr_spared

; Work memory of the line manager and of sprites_end. Nothing is kept there between two frames.
LINES_WORK	= $3600		; direct page. Only its last 144 bytes are used: 16 of their own and the lower 128 of the SA-1's stack
WORK		= $70		; first offset there
FULL_TOPS	= LINES_WORK + WORK	; 32 words, used from the 129th sprite of a frame on: last sprite of each group
.assert PACKET_B + PKT_SIZE <= LINES_LISTS && LINES_LISTS + $180 = $4000, error, "the lists' place"

; What is known of every sprite, at the place of its entry in the packet's sprite table, this many bytes further: in the last 512
; bytes of the packet. Used only while the SA-1 fills it. Bytes 0 and 1 of the four: spr_who
SPR_INFO	= BWRAM + PKT_LINES
SPR_LINK	= SPR_INFO + 2	; bytes 2 and 3: next sprite in the same list of FULL_TOPS

HIDDEN_Y	= $F0		; below the last visible line for both sizes
ENTRIES		= 128		; in the sprite table
SPARED		= 16		; entries of the table that give way last in the best part of a class,
SPARED_STEP	= 48		;   and how far these places move every fourth frame. All have had their turn after 8 steps
.assert ENTRIES .mod SPARED = 0 && SPARED_STEP .mod SPARED = 0 && (SPARED_STEP / SPARED) .mod 2 = 1, error

; What one line can show
LINE_SPRITES	= 32
LINE_PIECES	= 34		; of 8 pixels

; GIVE_WAY_ORDER: the groups in the order in which they give way, as arguments of the macro "each".
; Group = class, plus WHO_TURN when the frame is one of the two in which this half of the class is to be shown, plus 2 *
; WHO_TURN when it is the better quarter of its half.
; Every second frame shows an effect.
.macro GIVE_WAY_ORDER each
	.repeat 2, half
	.repeat 4, class
	each class + half * WHO_TURN
	each class + half * WHO_TURN + 2 * WHO_TURN
	.endrepeat
	.endrepeat
	.repeat 2, half
	.repeat 2, quarter
	each WHO_SHOT + half * WHO_TURN + quarter * 2 * WHO_TURN
	each WHO_DANGER + half * WHO_TURN + quarter * 2 * WHO_TURN
	.endrepeat
	.endrepeat
.endmacro
GIVE_WAY_GROUPS	= 24

; PLACES_OF_GROUPS: a word for each group: 2 * its place in that order.
.macro PLACES_OF_GROUPS
	.repeat WHO_GROUPS, group
	.if (group & WHO_CLASS) >= WHO_PLAYER
	.word 2 * GIVE_WAY_GROUPS
	.elseif (group & WHO_CLASS) >= WHO_SHOT
	.word 2 * (16 + ((group >> 3) & 1) * 4 + ((group >> 4) & 1) * 2 + (group & WHO_CLASS) - WHO_SHOT)
	.else
	.word 2 * (((group >> 3) & 1) * 8 + (group & WHO_CLASS) * 2 + ((group >> 4) & 1))
	.endif
	.endrepeat
.endmacro

.endif
