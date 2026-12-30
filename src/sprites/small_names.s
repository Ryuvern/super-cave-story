; Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
;
; Where the weapons keep what the drawing of small things reads: addresses for shots.s, and a look whether small_records.inc still fits their headers.
; No code and no data: only names and assertions. IN_41: a place in the window at $6000 as the same place in bank $41, block 7 of the cartridge RAM
.include "shot.inc"
.include "effects.inc"
.include "small_records.inc"
.define IN_41(at) ($410000 + (((at) & $1FFF) | $E000))

.assert SH_NEXT = sh_next && SH_X = sh_x && SH_Y = sh_y && SH_PICTURE = sh_picture && SH_XSPEED = sh_xspeed && SH_YSPEED = sh_yspeed && SH_BITS = sh_bits && SH_CLOCKS = SHOT_CLOCKS && SHOT_HEAD_AT = SHOT_HEAD && SHOT_BLOCK = 15, error, "The record of a shot"
.assert FX_LINK = f_link && FX_GO = f_go && FX_X = f_x && FX_Y = f_y && FX_PICTURE = f_picture && FX_TYPE = f_type && FX_LAST = 2 * FXA_END && FX_BLOCK = 7, error, "The record of an effect"
.assert NO_OWNER = N_OWNER && NO_AGE = N_AGE && NO_UP = N_UP && NO_GLYPHS = N_GLYPHS && NO_COUNT = N_CELLS && NO_SIZE = NUMBER_SIZE && OWNER_QUOTE = NUMBER_PLAYER, error, "The record of a number"
.assert UNIT = 512, error, "NO_UP"

; FAR_NAME: this name for this far address, for the other files
.macro FAR_NAME name, at
	name = at
	.export name : far
.endmacro
FAR_NAME far_shots_all, IN_41(shots_all)
FAR_NAME far_shots_still, IN_41(shots_still)
FAR_NAME far_fx_link, IN_41(fx_link)
FAR_NAME far_fx_go, IN_41(fx_go)
FAR_NAME far_trail_link, IN_41(trail_link)
FAR_NAME far_trail_go, IN_41(trail_go)
FAR_NAME far_numbers, IN_41(NUMBERS_AT)
FAR_NAME far_number_count, IN_41(number_count)
FAR_NAME far_p_stars, IN_41(p_stars)
FAR_NAME far_stars, IN_41(stars)
.export small_whimstar := EQUIP_WHIMSTAR, small_hidden := PLAYER_HIDDEN
