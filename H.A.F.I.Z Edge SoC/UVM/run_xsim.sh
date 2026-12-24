#!/bin/sh
# Run from the UVM folder. Needs Vivado's xvlog, xelab, xsim on PATH.
set -e
S=../RTL
xvlog -sv -L uvm $S/picorv32.v $S/bouncer_buffer_energy.v $S/hafiz_soc_top.v $S/mani.sv $S/npu_core.v $S/npu_pcpi_wrapper.v \
  $S/spimemio.v $S/simpleuart.v ../tb/spiflash.v hafiz_if.sv hafiz_sva.sv hafiz_pkg.sv tb_top.sv
xelab tb_top -L uvm -timescale 1ns/1ps -debug typical -s hafiz_sim
cp fw_uvm.hex firmware.hex
xsim hafiz_sim -R
