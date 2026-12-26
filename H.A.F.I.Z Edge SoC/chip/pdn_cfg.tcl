# LibreLane's power grid, with the core ring joined to the supply pads through
# their metal3 pins. Adapted from asic/pdn_cfg.tcl in github.com/lai3d/suanpan
# (Apache-2.0).
rename add_pdn_ring add_pdn_ring_as_given
proc add_pdn_ring {args} {
    add_pdn_ring_as_given {*}$args -connect_to_pad_layers met3
}
source $::env(SCRIPTS_DIR)/openroad/common/pdn_cfg.tcl
add_pdn_connect -grid stdcell_grid -layers "met3 $::env(PDN_VERTICAL_LAYER)"
add_pdn_connect -grid stdcell_grid -layers "met3 $::env(PDN_HORIZONTAL_LAYER)"
