# Wraps LibreLane's default pad placement for the sky130 pad ring:
#  - makes the four fillers that join VCCHIB to vccd and VSWITCH to vddio
#  - names the ring's supply nets before the pads are joined by abutment
# Approach follows asic/pad_cfg.tcl in github.com/lai3d/suanpan (Apache-2.0).
set block [ord::get_db_block]
set conn [[ord::get_db] findMaster sky130_ef_io__connect_vcchib_vccd_and_vswitch_vddio_slice_20um]
foreach name {conn_s conn_e conn_n conn_w} {
    odb::dbInst_create $block $conn $name
}
foreach {net type} {vddio POWER vddio_q POWER vdda POWER vssio GROUND vssio_q GROUND vssa GROUND} {
    if { [$block findNet $net] == "NULL" } {
        set n [odb::dbNet_create $block $net]
        $n setSpecial
        $n setSigType $type
    }
}
proc ring_connections {} {
    set vpwr [lindex $::env(VDD_NETS) 0]
    if { $vpwr == "" } { set vpwr $::env(VDD_PIN) }
    set vgnd [lindex $::env(GND_NETS) 0]
    if { $vgnd == "" } { set vgnd $::env(GND_PIN) }
    foreach {net pins type} [list \
        $vpwr   {^(VCCD|VCCHIB)$}   -power  \
        vddio   {^(VDDIO|VSWITCH)$} -power  \
        vddio_q {^VDDIO_Q$}         -power  \
        vdda    {^VDDA$}            -power  \
        $vgnd   {^VSSD$}            -ground \
        vssio   {^VSSIO$}           -ground \
        vssio_q {^VSSIO_Q$}         -ground \
        vssa    {^VSSA$}            -ground ] {
        add_global_connection -net $net -inst_pattern {.*} -pin_pattern $pins $type
    }
}
rename connect_by_abutment _connect_by_abutment
proc connect_by_abutment {args} {
    ring_connections
    global_connect
    _connect_by_abutment {*}$args
}
source $::env(SCRIPTS_DIR)/openroad/common/pad_cfg.tcl
