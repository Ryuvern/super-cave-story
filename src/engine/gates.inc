; Cave Story for the SNES, by Ryuvern, 2027. Based on NXEngine. Licence: GPLv3, see LICENCES.md
;
; The routines of the engine that a type's routine in another bank of code may call: GATE name. There the name is a gate, jsl and rts
; (objects.s); in the engine's bank far_name is its far entry, jsr and rtl (gates.s). Registers and flags pass through both ways.
; A routine that a type needs and that is not here: one more line.
GATE random_below
GATE random_between
GATE random_next
GATE create_object
GATE create_many
GATE object_delete
GATE object_become
GATE object_hit_box
GATE object_ends
GATE object_show
GATE object_hide
GATE object_rest
GATE object_wake
GATE object_shake
GATE object_of_event
GATE relink
GATE hide_here
GATE show_behind
GATE shake_shows
GATE event_new
GATE sound_new
GATE sine_times
GATE cosine_times
GATE void_boxes
GATE set_tile
GATE change_tile
GATE change_column
GATE smoke_around
GATE smoke_thrown
GATE exp_drop
GATE angle_of
GATE angle_to_player
GATE object_throw
GATE divide
GATE tile_kind
GATE tile_of
GATE object_sprite
GATE object_to_front
GATE object_to_back
GATE object_cut
GATE type_first
GATE type_next
GATE type_count
GATE type_delete
; Near routines of other parts (src/names.inc says whose). A type calls them with CALL_NEAR (object.inc), because they
; want D = 0
GATE_PART effect_new
GATE_PART number_new
GATE_PART object_dies
GATE_PART object_kill
GATE_PART drop_reward
GATE_PART smoke_right
GATE_PART smoke_up
GATE_PART shot_make
GATE_PART shots_clear
GATE_PART blade_or_missile
GATE_PART weapon_exp_add
GATE_PART weapon_exp_lose
GATE_PART death_early
GATE_PART stars_place
GATE_PART missiles_add
GATE_PART ammo_full
; Routines of the second walk's bank (walk.inc), which has their far entries
GATE_WALK script_start
GATE_WALK player_hurt
GATE_WALK rest_begins_0
GATE_WALK rest_begins_1
GATE_WALK rest_ends_0
GATE_WALK rest_ends_1
GATE_WALK own_walls_0
GATE_WALK own_walls_1
