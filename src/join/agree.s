; Cave Story for the SNES, by Ryuvern, 2027. Licence: GPLv3, see LICENCES.md
;
; The engine's record and the drawing's must be the same: draw_names.s has the drawing's numbers, engine.inc and record.inc the engine's.
; Nothing of this file is in the cartridge: the linker compares, and stops the build with the sentence behind the pair that differs.
.include "engine.inc"
.import drawn_cuts : far
.assert drawn_cuts = CUT_ANY, lderror, "CUT_ANY, CUT_LIST: engine.inc and draw.inc"
.import drawn_dark : far
.assert drawn_dark = DARK_ASKED, lderror, "DARK_ASKED: engine.inc and draw.inc"
.import drawn_records : far, drawn_x : far, drawn_link : far, drawn_last : far, drawn_unborn : far
.assert drawn_records = RECORDS, lderror, "The drawing looks for the records somewhere else"
.assert drawn_x = r_x * 65536 + r_y * 256 + r_dir, lderror, "r_x, r_y, r_dir: record.inc and draw.inc"
.assert drawn_link = r_draw * 65536 + r_pic * 256 + r_pics, lderror, "r_draw, r_pic, r_pics: record.inc and draw.inc"
.assert drawn_last = r_frame * 65536 + r_sx * 256 + r_tile, lderror, "r_frame, r_sx, r_tile: record.inc and draw.inc"
.assert r_sy = r_sx + 2, error, "The drawing keeps both places beside each other"
.assert drawn_unborn = UNBORN_ROW, lderror, "UNBORN_ROW: record.inc and draw.inc"

; Numbers that a file writes down although they are another part's, because it cannot include that part's file: it exports each as `<file>_say_<what>`,
; and the linker stops the build when one is not the owner's any more. The platform's are in agree_platform.s
.include "names.inc"
.import slots_say_fields : far, slots_say_row : far, slots_say_parts : far, slots_say_last : far, slots_say_lent : far
.assert slots_say_fields = r_type * 65536 + r_behind * 256 + r_state, lderror, "src/sprites/slots.s: r_type, r_behind, r_state are others in record.inc"
.assert slots_say_row = r_parent, lderror, "src/sprites/slots.s: part_row is r_parent of record.inc"
.import cuts_say_type : far, cuts_say_own : far
.assert cuts_say_type = r_type, lderror, "src/sprites/cuts.s: r_type is another one in record.inc"
.assert cuts_say_own = r_own_6 * 65536 + r_own_8 * 256 + r_own_10, lderror, "src/sprites/cuts.s: r_hung_x, r_hung_y, r_own_10 are an object's own fields"
.import cells_say_player : far, cells_say_mask : far
.assert cells_say_player = PLAYER_HIDDEN * 256 + PLAYER_ALIVE, lderror, "src/sprites/cells.s: bits of p_flags are others in engine.inc"
.assert cells_say_mask = EQUIP_MIMIGA, lderror, "src/sprites/cells.s: EQUIP_MASK is EQUIP_MIMIGA of names.inc"
.if STEPS <> 50			; the comparison build has no sight_near
.import sight_near : far, turns_say_end : far
.assert turns_say_end <= sight_near, lderror, "src/sprites/turns.s keeps something where step.s has sight_near"
.endif
; The boss's parts, as the loader and the drawing know them
.import parts_say_first : far, parts_say_last : far, parts_say_lent : far, parts_say_frames : far, picture_says_page : far
.import drawn_page : far, drawn_frames : far
.assert slots_say_parts = parts_say_first .and slots_say_last = parts_say_last, lderror, "src/sprites/slots.s: PARTS, LAST_PART and bosses.inc"
.assert slots_say_lent = parts_say_lent, lderror, "ROW_LENT: src/sprites/slots.s and src/bosses/drawing.inc"
.assert parts_say_frames = drawn_frames, lderror, "src/bosses/drawing.inc: DRAWN_FRAMES is KEPT_FRAME of draw.inc"
.assert picture_says_page = drawn_page, lderror, "src/bosses/picture.s: DRAWING_PAGE is DRAW_D of draw.inc"
; The walking skull and its feet: a foot reads and writes the skull's record, and both know how far a foot lifts and pushes it
.import foot_says_skull : far, foot_says_lifted : far, foot_says_lifts : far, foot_says_throws : far, foot_says_pushes : far
.import skull_says_skull : far, skull_says_lifts : far, skull_says_throws : far, skull_says_pushes : far
.assert foot_says_skull = skull_says_skull, lderror, "053_skullstep_foot.inc: SKULL_ANGLE, SKULL_REST_X, SKULL_REST_Y are the first fields of 054_skullstep.inc"
.assert foot_says_lifts = skull_says_lifts .and foot_says_throws = skull_says_throws .and foot_says_pushes = skull_says_pushes, lderror, "053 and 054: how far a foot lifts, throws and pushes the skull"
.if STEPS <> 50			; only there the skull lets itself be lifted
.import skull_says_lifted : far
.assert foot_says_lifted = skull_says_lifted, lderror, "053_skullstep_foot.inc: SKULL_LIFTED is step_lifted of 054_skullstep.inc"
.endif
