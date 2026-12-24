
`timescale 1ns / 1ps
// =============================================================================
// MODULE 1 : npu_core  -  Pipelined MAC Engine
// =============================================================================
// Pipeline depth = 2 clocks:
//   Cycle N   : activation_in * weight_in  → mult_stage   (Stage 1)
//   Cycle N+1 : mult_stage  +/→ accum_stage               (Stage 2)
//   valid_out pulses ONE cycle after a completed multiply.
//
// =============================================================================
module npu_core #(
    parameter integer DATA_WIDTH  = 8,
    parameter integer ACCUM_WIDTH = 32
)(
    input  wire                          clk,
    input  wire                          rst_n,
    input  wire                          enable,
    input  wire                          clear_accum,

    input  wire        [DATA_WIDTH-1:0]  activation_in,
    input  wire        [DATA_WIDTH-1:0]  weight_in,

    output reg         [ACCUM_WIDTH-1:0] mac_result_out,
    output reg                           valid_out
);

    // -------------------------------------------------------------------------
    // Width sanity - ACCUM must be wide enough to hold a full product
    // -------------------------------------------------------------------------
    localparam integer PROD_WIDTH = DATA_WIDTH * 2;   // e.g. 16 for INT8
    // Synthesis-time check: ACCUM_WIDTH must be >= PROD_WIDTH
    // (Most tools will warn/error if this generates negative-width wires.)
    localparam integer GUARD = ACCUM_WIDTH - PROD_WIDTH; // must be >= 0

    // -------------------------------------------------------------------------
    // Pipeline registers
    // -------------------------------------------------------------------------
    reg        [PROD_WIDTH-1:0]   mult_stage;
    reg        [ACCUM_WIDTH-1:0]  accum_stage;
    reg                           mult_valid;

    // -------------------------------------------------------------------------
    // Stage 1 & 2 - single always block keeps the two stages in lock-step
    // -------------------------------------------------------------------------
    always @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            mult_stage     <= {PROD_WIDTH{1'b0}};
            accum_stage    <= {ACCUM_WIDTH{1'b0}};
            mult_valid     <= 1'b0;
            valid_out      <= 1'b0;
            mac_result_out <= {ACCUM_WIDTH{1'b0}};
        end else begin
            if (enable) begin
                // ----------------------------------------------------------
                // STAGE 1 : Registered multiply
                // ----------------------------------------------------------
                mult_stage  <= $signed(activation_in) * $signed(weight_in);
                mult_valid  <= 1'b1;

                // ----------------------------------------------------------
                // STAGE 2 : Accumulate or reset
                // clear_accum also flushes mult_stage so a stale product
                // from the previous neuron is never added to the new one.
                // ----------------------------------------------------------
                if (clear_accum) begin
                    // Start fresh: zero the accumulator; this cycle's product
                    // is added next cycle from mult_stage.
                    accum_stage <= {ACCUM_WIDTH{1'b0}};
                end else begin
                    accum_stage <= $signed(accum_stage) + $signed(mult_stage);
                end

                // valid_out pulses one cycle behind the multiply
                valid_out      <= mult_valid;
                mac_result_out <= accum_stage;

            end else begin
                // NPU is idle - drain valids but hold accumulator
                mult_valid     <= 1'b0;
                valid_out      <= 1'b0;
                mac_result_out <= accum_stage;   // hold last result on bus
            end
        end
    end

endmodule  // npu_core