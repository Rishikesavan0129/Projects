#!/bin/sh
# Boot test: run from the tb folder
S=../RTL
iverilog -g2012 -o boot.vvp tb_boot.sv spiflash.v $S/hafiz_soc_top.v $S/picorv32.v $S/bouncer_buffer_energy.v $S/mani.sv \
  $S/npu_core.v $S/npu_pcpi_wrapper.v $S/spimemio.v $S/simpleuart.v && vvp boot.vvp +firmware=firmware.hex
