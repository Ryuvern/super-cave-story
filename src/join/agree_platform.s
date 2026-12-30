; Cave Story for the SNES, by Ryuvern, 2027. Licence: GPLv3, see LICENCES.md
;
; The platform's numbers that other parts write down because they cannot include platform.inc. Each such file exports them as `<file>_say_<what>`; here the
; linker compares them with the platform's own and stops the build when they differ. Nothing of this is in the cartridge. agree.s does the same for the engine's.
.include "platform.inc"
.include "lines.inc"
.include "ui.inc"
; How full the frame is. With another address the drawing would misjudge the time that is left, and nothing else would tell
.import slots_say_clock : far, slots_say_busy : far, weapon_says_busy : far, turns_say_busy : far, draw_says_busy : far, draw_says_clock : far
.assert slots_say_clock = sh_clock .and draw_says_clock = sh_clock, lderror, "sh_clock: src/sprites/slots.s, or FRAME_PASSED in draw.inc"
.assert slots_say_busy = sh_busy .and weapon_says_busy = sh_busy, lderror, "sh_busy: src/sprites/slots.s or weapon.s"
.assert turns_say_busy = sh_busy .and draw_says_busy = sh_busy, lderror, "sh_busy: FRAME_BUSY_AT in src/sprites/turns.s or FRAME_TOOK in draw.s"
; The packet's list of uploads
.import slots_say_job : far, slots_say_list : far, slots_say_left : far, weapon_says_job : far, weapon_says_list : far, weapon_says_left : far
.assert slots_say_job = JOB_COST * 256 + JOB_BYTES .and weapon_says_job = slots_say_job, lderror, "JOB_COST, JOB_BYTES: src/sprites/slots.s or weapon.s"
.assert slots_say_list = PKT_FX .and weapon_says_list = PKT_FX, lderror, "LIST_END in src/sprites/slots.s or weapon.s: the list of uploads ends at PKT_FX"
.assert slots_say_left = weapon_says_left, lderror, "JOBS_LEFT: src/sprites/slots.s and weapon.s"
.import cuts_say_upload : far
.assert cuts_say_upload = UP_VRAM, lderror, "UP_VRAM: src/sprites/cuts.s"
; Where the sprites' tiles are, the limits of a line, the cells that the interface borrows
.import weapon_says_vram : far, cells_say_vram : far, turns_say_vram : far, cuts_say_vram : far
.assert weapon_says_vram = VRAM_OBJ_CHR .and cells_say_vram = VRAM_OBJ_CHR, lderror, "VRAM_OBJ: src/sprites/weapon.s or cells.s"
.assert turns_say_vram = VRAM_OBJ_CHR .and cuts_say_vram = VRAM_OBJ_CHR, lderror, "VRAM_OBJ: src/sprites/turns.s or cuts.s"
.import draw_says_pieces : far, shots_say_behind : far, weapon_says_lent : far
.assert draw_says_pieces = LINE_PIECES, lderror, "LINE_PIECES: src/sprites/draw.inc and src/platform/lines.inc"
.assert shots_say_behind = WHO_BEHIND, lderror, "WHO_BEHIND: src/sprites/shots.s"
.assert weapon_says_lent = LENT_PICTURE * 256 + LENT_FACE, lderror, "LENT_PICTURE, LENT_FACE: src/sprites/weapon.s and src/ui/ui.inc"
; The rooms: when a packet was shown, taken, and an upload refused
.import room_says_shown : far, room_says_taken : far, room_says_refused : far
.assert room_says_shown = sh_shown .and room_says_taken = sh_frame_go .and room_says_refused = sh_refused, lderror, "src/room/room.s: SHOWN, FRAMES_TAKEN, REFUSED"
