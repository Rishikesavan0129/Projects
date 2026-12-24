@echo off
rem Run from the UVM folder in a Vivado command prompt
call xvlog -sv -L uvm ..\RTL\picorv32.v ..\RTL\bouncer_buffer_energy.v ..\RTL\hafiz_soc_top.v ..\RTL\mani.sv ..\RTL\npu_core.v ..\RTL\npu_pcpi_wrapper.v ..\RTL\spimemio.v ..\RTL\simpleuart.v ..\tb\spiflash.v hafiz_if.sv hafiz_sva.sv hafiz_pkg.sv tb_top.sv || exit /b 1
call xelab tb_top -L uvm -timescale 1ns/1ps -debug typical -s hafiz_sim || exit /b 1
copy /y fw_uvm.hex firmware.hex
call xsim hafiz_sim -R
