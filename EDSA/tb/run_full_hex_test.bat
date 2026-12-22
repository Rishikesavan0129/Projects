@echo off
set VIVADO_BIN=E:\Xilinx\2025.1\Vivado\bin
set PATH=%VIVADO_BIN%;%PATH%

REM This script expects to run from a folder that also contains
REM q_tokens.hex and k_tokens.hex (copy them in, or adjust the cd below).
cd /d "%~dp0"

echo === Compiling ===
call xvlog -sv --relax ..\RTL\edsa_squelch_unit.sv ..\RTL\edsa_coo_packer.sv ..\RTL\edsa_sparse_mac.sv ..\RTL\edsa_top.sv full_hex_tb.sv
if errorlevel 1 goto :error

echo === Elaborating ===
call xelab --relax full_hex_tb -s full_hex_snap
if errorlevel 1 goto :error

echo === Running (this drives all 4094 tokens, may take ~30-60s) ===
call xsim full_hex_snap -runall

goto :end

:error
echo.
echo *** FAILED - see errors above ***

:end
pause
