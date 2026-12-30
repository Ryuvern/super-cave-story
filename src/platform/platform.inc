; Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
;
; Everything a game file needs from the platform.
.ifndef PLATFORM_INC
PLATFORM_INC = 1
.p816

ROM_MB		= 8		; megabytes of ROM

; ---------------------------------------------------------------- screen and VRAM (word addresses)
SCREEN_W	= 256
SCREEN_H	= 224
SCREEN_COLS	= SCREEN_W / 16 + 1	; blocks that can be partly visible in one row
SCREEN_ROWS	= SCREEN_H / 16 + 1	; ... and in one column

VRAM_BG1_CHR	= $0000		; level blocks, 512 tiles
VRAM_BG2_CHR	= $2000		; background picture
VRAM_BG3_MAP	= $2C00		; text layer: 32x64 entries, up to $33FF
VRAM_FREE_MAP	= $3400		; nothing, or the left half of a boss's map of 64x32 entries: VRAM_BG2_MAP is its right half
VRAM_BG2_MAP	= $3800
VRAM_BG1_MAP	= $3C00		; 32x32 entries of 16x16 pixels
VRAM_OBJ_CHR	= $4000		; 512 sprite tiles
VRAM_BG3_CHR	= $6000		; text layer: 512 tiles
VRAM_SKY_CHR	= $7000		; skies: 255 tiles. Also the blocks of a boss on layer 2 (src/bosses/make_looks.py)

; Background palettes, of 16 colours
BGPAL_TEXT	= 0		; two: the text layer's eight palettes of 4 colours
BGPAL_ROOM	= 2		; the room's blocks
BGPAL_PICTURE	= 3		; the picture behind the room
BGPAL_SHARED	= 4		; breakable blocks and water, the same in every room
BGPAL_BOSS	= 5		; three: bosses on layer 2, blocks with the picture drawn in

; ---------------------------------------------------------------- BW-RAM, 128 KB
BWRAM		= $400000
SAVE_AREA	= $400000	; 8 KB: saved games and settings. Write-protected; only save.s writes here
SAVE_AREA_BYTES	= $2000
SAVE_PROTECT	= $05		; for BWPA: protect 256 << 5 = 8 KB from the start of BW-RAM
PACKET_A	= $2000		; frame packets, PKT_SIZE each, offsets in bank $40
MAP_ROW		= $402E80	; first cell of each map row: 192 words, between packet A and packet B
MAP_ROWS_MAX	= 192
PACKET_B	= $3000
LINES_LISTS	= $3E80		; the sprite-line manager's lists, 384 bytes, offset in bank $40
OBJECTS		= $404000	; 256 object records of 128 bytes
OBJECT_BLOCK	= 2		; the same as a number for WINDOW_BLOCK: 8 KB each, blocks 2 to 5
UI_MEMORY	= $40C000	; the interface, 7,168 bytes
SMALL_THINGS	= $40DC00	; smoke, drops and effects, 3,072 bytes
EVENTS		= $40E800	; events of a step: 64 of 16 bytes
STORY_FLAGS	= $40EC00	; 1,024 bytes: segment SCRIPTBW, story_flags first
SAVE_IMAGE	= $40F000	; 1,280 bytes: one block of a saved game, for save.s and its callers
				; $40F500, 512 bytes: the engine's record of each place (src/engine/memory.inc)
BLOCK_KINDS	= $40F700	; 256 bytes: the kind of each block number, for the engine
				; $40F800, 256 bytes: variables of the objects' routines
BLOCK_PICTURES	= $40F900	; 256 words: tilemap word per block number
MAP_IN_FRONT	= $2000		; ... of a block that stands in front of things
				; $40FB00-$40FFFF: segment BWREST
.global MAP_BLOCKS : far	; $410000: block number per map cell, row by row, 19,456 bytes. In the linker
				; file. The largest room ends at $41:464F, the largest one with a boss at $41:2EDF: his parts lie
				; behind it, from $41:3000 on
WALL_MAP	= $414C00	; 18,944 bytes each, for the engine. Behind Oside's, the largest room's: $419552-$4197CF turns.s and draw.s; $41DC00-$41E1C7 POOL_WAITS
NEAR_MAP	= $419800
SHOTS		= $41E400	; 64 shots of 64 bytes, and behind them the weapons' variables, marks, numbers and trails (src/weapons/shot.inc)
SHOTS_BLOCK	= 15		; ... for WINDOW_BLOCK
BWRAM_SPARE	= $41FC00	; 1,024 bytes: starts of the map rows at the beginning, what the drawing keeps at the end
.assert UI_MEMORY = OBJECTS + 256 * 128, error, "BW-RAM: objects"
.assert SAVE_IMAGE + 1280 = $40F500 && BLOCK_KINDS + 512 = BLOCK_PICTURES && BLOCK_PICTURES + 512 = $40FB00, error, "BW-RAM: small parts"

; Offsets inside a frame packet
PKT_OAM		= $0000		; 512 bytes
PKT_OAM_HIGH	= $0200		; 32 bytes
PKT_JOBS	= $0220		; number of bytes in the job list
PKT_BRIGHT	= $0222		; value for INIDISP
PKT_SCROLL	= $0224		; BG1 x, BG1 y, BG2 x, BG2 y, BG3 x, BG3 y
PKT_OAM_USED	= $0230		; bytes of the sprite table in use (SA-1 only)
PKT_SOUND	= $0232		; 3 words: what the frame wants to hear (src/sound/own/sound.inc)
PKT_HDMA	= $0238		; HDMA channels of the text layer that are on, one bit each; packet_begin clears it
PKT_CLIMBED	= $0239		; a byte: sh_climbed as the SA-1 knew it, for the next word
PKT_HDMA_TABLES	= $023A		; address of the table of channel 3 and of channel 4, seen through the packet window. The word of channel 4 below PKT_WINDOW: no table, but the
				;	height of the credits' list in half points (vblank.s, climb)
PKT_PLACES	= $023E		; address of the table of channel 1 (HDMA_PLACES_BIT), seen through the packet window
PKT_LOOKS	= $0240		; address of the lines on which the main CPU's interrupt comes in the frame behind this one (line_irq in vblank.s)
PKT_LAYERS	= $0244		; value for TM: the layers that are shown
PKT_LAST	= $0246		; a handler that waits for it takes it on the lines before this one: VBLANK_LAST for the fullest packet, later for one with less
PKT_JOBLIST	= $0248		; upload jobs
PKT_FX		= $0300		; colour effects of this frame: colour.inc of the colour part
PKT_FX_SIZE	= $0088
PKT_FX_FILLED	= PKT_FX	; the byte in it that is never 0 when the effects have filled it; packet_begin clears it
PKT_ARENA	= PKT_FX + PKT_FX_SIZE	; space for data the jobs send
PKT_LINES	= $0C80		; the sprite-line manager's, 512 bytes
PKT_SIZE	= $0E80
LAYERS_ALL	= $17		; for PKT_LAYERS: BG1, BG2, BG3, sprites. packet_begin sets it
LAYERS_FADED	= $14		; BG3 and sprites, for a screen that is faded out
PKT_WINDOW	= $4000		; packet offset + this = address in the main CPU's window
.assert PKT_LINES + 512 = PKT_SIZE, error, "the packet's last part"
.assert MAP_ROW = BWRAM + PACKET_A + PKT_SIZE, error, "MAP_ROW must follow packet A"
.assert PACKET_A + PKT_SIZE + MAP_ROWS_MAX * 2 <= PACKET_B, error, "MAP_ROW runs into packet B"
OAM_BYTES	= 512 + 32

; HDMA channels. 0 to 2 carry the uploads, 5 to 7 belong to the colour effects.
HDMA_FIRST	= 3		; first one in PKT_HDMA_TABLES
HDMA_LAYERS	= 3		; other layers on some lines: mode 0 to TM, and with the colour effects mode 4 to TM, TS, TMW, TSW (colour_start)
HDMA_BG3_SCROLL	= 4		; mode 3 to BG3HOFS: x low, x high, y low, y high
HDMA_PLACES	= 1		; where layer 2's map is, on some lines: mode 0 to BG2SC. In the vertical blank the channel sends the sprite table
HDMA_PLACES_BIT	= 1 << HDMA_PLACES
HDMA_LAYERS_BIT	= 1 << HDMA_LAYERS
HDMA_BG3_BIT	= 1 << HDMA_BG3_SCROLL

; One upload job
JOB_SRC		= 0		; 24-bit source address (cartridge side)
JOB_BANK	= 2
JOB_KIND	= 3		; UP_...
JOB_DEST	= 4		; VRAM word address, or colour number
JOB_SIZE	= 6		; bytes
JOB_BYTES	= 8
JOBS_MAX	= (PKT_FX - PKT_JOBLIST) / JOB_BYTES
.assert PKT_JOBLIST + JOBS_MAX * JOB_BYTES = PKT_FX, error, "the list must end where the next part begins: see upload"

UP_VRAM		= $80		; VRAM, address + 1 after each word
UP_VRAM_DOWN	= $81		; VRAM, address + 32 after each word: a tilemap column
UP_CGRAM	= $00		; colours
UP_WRAM		= $01		; work RAM of the main CPU, JOB_DEST = address in bank $7E. The job must end below $7E:FFFF
; The other way: JOB_SRC and JOB_BANK say where the bytes go. That is work RAM of the main CPU ($7E, $7F); the cartridge's memory is
; the SA-1's at that moment. A later packet's job brings them back with UP_VRAM or UP_CGRAM and the same address. Such a job takes the
; handler longer than the JOB_COST it is charged: who adds one takes SAVE_COST off up_left too.
UP_SAVE_VRAM	= $02		; from VRAM, address + 1 after each word
UP_SAVE_CGRAM	= $03		; from the colours
SAVE_COST	= 28

; Budget of one vertical blank, in bytes, the sprite table included. Each job is charged JOB_COST more.
; Not the most that fits: the lines left over are for the FXPak's own code before our interrupt handler.
VBLANK_BYTES	= 4608
JOB_COST	= 88
COLOUR_COST	= 336		; kept free in every frame for the colour effects
VBLANK_FIRST	= 225		; scanlines between which a handler may begin its transfers; one that begins later would
VBLANK_LAST	= 230		; still be at work when HDMA starts at line 0
VBLANK_PRIME	= 255		; last line for the few colours that an old picture needs again (colour_prime)
VBLANK_WAITS	= 250		; so long the handler waits for a packet that is late
BLANKED_BYTES	= 32000		; limit for a packet that keeps the screen dark
SLOW		= $C0		; PKT_BRIGHT: what a dark packet carries, but the picture before stays on the screen until all of it is through, over as many
				;	vertical blanks as that takes; then this one comes, with the brightness in the low bits (vblank.s, slow_part)
CLIMB_START	= 241		; the list of the credits begins so far below the top (src/ui/credits.s, LIST_START), and line 0 is never seen
LOOK_FIRST	= $20		;	together with SLOW: the packet's own picture comes first and stands while its jobs run: nothing in it may need them
VRAM_COST	= 64		; a job to video memory is charged this in place of JOB_COST. Who asks up_left with JOB_COST for each is on the safe side

; ---------------------------------------------------------------- I-RAM
; $3000-$30B7 platform direct page, $30B8-$30FF scratch direct page: nothing in it survives a call,
; $3100-$313F shared block (below), $3140-$317F platform variables, $3180-$31FF colour, saving and scripts,
; $3200-$33FF engine, objects' routines and weapons; while a picture is made $3380-$33FF are the bosses', $3400-$34FF Quote, $3500-$351F main
; program and what a boss keeps, $3520-$366F interface, $3670-$367F line manager, $3680-$37FF SA-1 stack: while a picture is made it has the
; upper 256 bytes, the rest is the drawing's and then the line manager's.
IRAM		= $3000
SA1_STACK_TOP	= $37FF
MAIN_STACK_TOP	= $0FFF		; in work RAM

; Shared block. "main" or "SA-1" says who writes it.
sh_packet_ready	= $3100		; SA-1/main: 0 = none, else high byte of the packet's window address
sh_frame_go	= $3101		; main: + 1 each time it has taken a packet
sh_stopped	= $3102		; SA-1: a byte that is not 0 when it ran into BRK or COP and stands still: STOPPED_BRK, STOPPED_COP (ramcheck.s)
sh_stopped_bank	= $3103		; SA-1: ... the bank of that instruction
sh_stopped_at	= $313E		; SA-1: ... its address, a word
sh_pad		= $3104		; main: controller 1 (word, bits as in JOY1)
sh_pad2		= $3106		; main: controller 2
sh_vblanks	= $3108		; main: vertical blanks since the start
sh_lag		= $310A		; main: vertical blanks without a new packet while the picture is on
sh_shown	= $310C		; main: packets shown
sh_vbl_start	= $310E		; main: scanline when the last vertical blank handler began
sh_vbl_end	= $3110		; main: scanline when its last transfer was done
sh_vbl_lines	= $3112		; main: scanlines between the two
sh_vbl_max	= $3114		; main: highest sh_vbl_lines so far, dark packets left out
sh_waited	= $3116		; main: packets that came after the vertical blank had begun, and still in time (PKT_LAST)
sh_end_max	= $3118		; main: highest line on which a handler was done, dark packets left out: 262 is line 0
sh_climbed	= $311A		; main (byte): steps that the list of the credits has climbed in pictures for which no packet came (vblank.s, climb), modulo 256
sh_busy		= $3120		; SA-1: busy time of the last frame, in units of 16 SA-1 cycles
sh_busy_max	= $3122		; SA-1: highest since the start
sh_busy_sum	= $3124		; SA-1: 32-bit sum of sh_busy
sh_frames	= $3128		; SA-1: frames in that sum
sh_sprites	= $312A		; SA-1: sprites in the last frame
sh_dropped	= $312C		; SA-1: sprites after the 128th of a frame, total: refused, or in another one's place
sh_up_bytes	= $312E		; SA-1: vertical blank budget used by the last frame
sh_up_max	= $3130		; SA-1: highest so far, dark packets left out
sh_refused	= $3132		; SA-1: upload jobs refused, total
sh_over		= $3134		; main (byte): sprite limits that the last picture passed on some line: bit 6 = 32
				; sprites, bit 7 = 34 tiles
sh_look		= $3135		; main (byte): BUTTON_FIRE at the look that belongs to this frame's step: $80 up, $81 down, 0 = no look was made, so sh_pad says it
sh_clock	= $3136		; main: limits of time that the SA-1's frame has passed, 0 to CLOCK_LIMITS (the upper byte stays 0). See line_irq
CLOCK_LIMITS	= 3
CLOCK_LINE_1	= 116			; the last screen lines on which 101,800, 103,000 and 115,400 SA-1 cycles have not quite passed since the main CPU
CLOCK_LINE_2	= 118			;   released the SA-1. A line is 682 cycles.
CLOCK_LINE_3	= 136
sh_fire_at	= $3138		; SA-1: how many buttons the controller sends before the one that shoots, 0 (B) to 11 (R): for the look by hand (pads.inc)


; Controller bits
PAD_B		= $8000
PAD_Y		= $4000
PAD_SELECT	= $2000
PAD_START	= $1000
PAD_UP		= $0800
PAD_DOWN	= $0400
PAD_LEFT	= $0200
PAD_RIGHT	= $0100
PAD_A		= $0080
PAD_X		= $0040
PAD_L		= $0020
PAD_R		= $0010

; Sprite tile word: bits 0-8 tile, 9-11 palette, 12-13 priority
SPR_HFLIP	= $4000
SPR_VFLIP	= $8000

; spr_who: what the next sprite is. The game stores one of these words before it calls sprite16, sprite8 or sprite_meta.
; When a line has more sprites than the picture chip shows, a class with a lower number gives way first.
; Any other value overwrites variables of the platform.
WHO_EFFECT	= 0		; smoke, sparks, numbers
WHO_SCENE	= 1		; doors, signs, flowers
WHO_ITEM	= 2		; energy, hearts, missiles
WHO_ACTOR	= 3		; enemies, bosses, people
WHO_SHOT	= 4		; Quote's shots
WHO_DANGER	= 5		; enemy shots, falling things, warning signs
WHO_PLAYER	= 6		; Quote, his gun, the status display: never left out
WHO_BEHIND	= 7		; behind a body that is a layer, so hardly anything of it is seen; also rings, blasts, words and numbers. The drawing's line manager (src/sprites/lines.s) takes them right after the smoke, the platform's never
WHO_CLASS	= 7		; mask
WHO_HALF	= $80		; which half of its class, in the words of the drawing (TURN of src/sprites/draw.inc)
WHO_TURN	= 8		; add 0 to 3 times this: these four parts of a class take turns. Neighbours need different
				; numbers, and an object keeps its number from frame to frame
WHO_TURNS	= 3 * WHO_TURN	; mask

; Register that chooses the BW-RAM block (8 KB) in the $6000 window of the SA-1
WINDOW_BLOCK	= $2225

; SPRITE_WRITE: one entry of the sprite list. In: A = x, Y = y, spr_tile = tile word, spr_who, X = oam_next, which is below
; oam_limit, carry clear. Three overlapping word writes put x, y and tile in place without any masking.
; Out: X = the entry's offset, A = oam_next = X + 4. Changes nothing else.
.macro SPRITE_WRITE
	sta f:BWRAM,x
	tya
	sta f:BWRAM + 1,x
	lda <spr_tile
	sta f:BWRAM + 2,x
	lda <spr_who
	sta f:BWRAM + PKT_LINES,x
	txa
	adc #4
	sta <oam_next
.endmacro

; ---------------------------------------------------------------- platform variables and routines
.global pl_ptr, pl_tmp, up_src, up_bank, up_dest, up_size, spr_x, spr_y, spr_tile, spr_flip, spr_who
.global pkt_base, pad_held, pad_pressed, pad_last, last_go, fire_held, fire_new
.global pad_words : far, fpad_layout		; pads.inc: what each button means
.global cam_x, cam_y, room_w, room_h, cam_max_x, cam_max_y, bg3_x, bg3_y
.global bg2_x, bg2_y, level_layer, level_shift
.global map_valid					; 0 = fcamera_show draws the whole map next time
.global step50						; 1 in five of six frames, 0 in the sixth: the original's clock of 50 steps a
							; second, for scripts, text, fades and colour effects. The same all through a frame

.global game_init, game_frame				; written by the game, both end in RTL
.global sprite16, sprite8, sprite_meta, sprite_stream	; sprites.s
.global oam_next, oam_limit				; only for SPRITE_WRITE
.global upload, arena_take, screen_set			; upload.s
.global room_load, camera_show, map_set_block		; map.s
.global map_fronts : far				; ... has MAP_IN_FRONT: a block that stands in front of things came to some place
.global room_attrs					; far pointer to the .pxa byte of each block number

; Call a platform routine from any bank. The routines live in bank 0 and end in RTS; each has a
; far entry with an f in front that ends in RTL.
.global fsprite16, fsprite8, fsprite_meta, fsprite_stream
.global fnumbers_update					; text.s
.global fupload, farena_take, fscreen_set, froom_load, fcamera_show, fmap_set_block, fmap_in_front

.endif
