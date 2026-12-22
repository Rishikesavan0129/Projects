// =============================================================================
// edsa_if.sv  -  EDSA Interface Declarations
// Must be compiled FIRST before edsa_tb_pkg.sv and edsa_tb_top.sv.
//
// Interfaces CANNOT be declared inside a SystemVerilog package.
// They must live at the compilation-unit scope, in their own file.
// Vivado sim_1 compile order:
//   1. edsa_if.sv          (this file)
//   2. edsa_tb_pkg.sv
//   3. edsa_tb_top.sv
//
// FIX: explicit `wire clk` in interface port list resolves
//      "net type must be explicitly specified" under `default_nettype none`
// =============================================================================

`timescale 1ns/1ps
// NOTE: default_nettype intentionally NOT set to none here so the
// interface port implicit wire type resolves correctly in Vivado xsim.
// edsa_tb_top.sv sets it locally after the interface instantiations.

// =============================================================================
// AXI-S stream interface  (one instance for Q, one for K)
// =============================================================================
interface edsa_stream_if #(
    parameter int DATA_WIDTH  = 8,
    parameter int INDEX_WIDTH = 12
)(
    input wire clk   // explicit `wire` - required under default_nettype none
);
    logic                          valid;
    logic signed [DATA_WIDTH-1:0]  data;
    logic                          eos;
    logic                          ready;

    clocking driver_cb @(posedge clk);
        default input #1step output #1;
        output valid, data, eos;
        input  ready;
    endclocking

    clocking monitor_cb @(posedge clk);
        default input #1step;
        input valid, data, eos, ready;
    endclocking

    modport driver_mp  (clocking driver_cb,  input clk);
    modport monitor_mp (clocking monitor_cb, input clk);
endinterface : edsa_stream_if

// =============================================================================
// MAC result output interface  (monitor only)
// =============================================================================
interface edsa_mac_if (
    input wire clk   // explicit `wire` - required under default_nettype none
);
    logic               mac_valid;
    logic signed [31:0] mac_accum;

    clocking monitor_cb @(posedge clk);
        default input #1step;
        input mac_valid, mac_accum;
    endclocking

    modport monitor_mp (clocking monitor_cb, input clk);
endinterface : edsa_mac_if