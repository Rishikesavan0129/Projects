// =============================================================================
// Module   : edsa_sparse_mac  (CLEAN REBUILD)
// Project  : Event-Driven Spiking Attention (EDSA)
//
// Single always_ff, no DRAIN state machine. EOS gating (ensuring the
// pipeline is fully drained before EOS reaches this module) is entirely
// the responsibility of edsa_top's EOS_DELAY counter -- this module only
// has to trust that q_eos_in/k_eos_in arrive after q_valid_in/k_valid_in
// have both gone low for good.
// =============================================================================

`timescale 1ns/1ps
`default_nettype none

module edsa_sparse_mac #(
    parameter int DATA_WIDTH  = 8,
    parameter int INDEX_WIDTH = 12
) (
    input  wire clk,
    input  wire rst_n,

    input  wire                          q_valid_in,
    input  wire signed [DATA_WIDTH-1:0]  q_data_in,
    input  wire [INDEX_WIDTH-1:0]        q_index_in,
    input  wire                          q_eos_in,
    output wire                          q_ready_out,

    input  wire                          k_valid_in,
    input  wire signed [DATA_WIDTH-1:0]  k_data_in,
    input  wire [INDEX_WIDTH-1:0]        k_index_in,
    input  wire                          k_eos_in,
    output wire                          k_ready_out,

    output logic                         mac_valid_out,
    output logic signed [31:0]           mac_accum_out
);

    logic q_eos_seen, k_eos_seen;
    wire  q_eos_active = q_eos_seen || q_eos_in;
    wire  k_eos_active = k_eos_seen || k_eos_in;

    wire q_drained = q_eos_active && !q_valid_in;
    wire k_drained = k_eos_active && !k_valid_in;

    logic consume_q, consume_k;
    always_comb begin
        consume_q = 1'b0;
        consume_k = 1'b0;
        if (q_valid_in && k_valid_in) begin
            if (q_index_in == k_index_in) begin
                consume_q = 1'b1;
                consume_k = 1'b1;
            end else if (q_index_in < k_index_in) begin
                consume_q = 1'b1;
            end else begin
                consume_k = 1'b1;
            end
        end else begin
            if (q_valid_in && k_drained) consume_q = 1'b1;
            if (k_valid_in && q_drained) consume_k = 1'b1;
        end
    end

    assign q_ready_out = consume_q;
    assign k_ready_out = consume_k;

    (* use_dsp = "yes" *) logic signed [31:0] accumulator;

    wire signed [31:0] q_data_32   = $signed(q_data_in);
    wire signed [31:0] k_data_32   = $signed(k_data_in);
    wire signed [31:0] mac_product = q_data_32 * k_data_32;

    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            accumulator   <= 32'sh0;
            q_eos_seen    <= 1'b0;
            k_eos_seen    <= 1'b0;
            mac_valid_out <= 1'b0;
            mac_accum_out <= 32'sh0;
        end else begin
            mac_valid_out <= 1'b0;

            if (q_eos_in) q_eos_seen <= 1'b1;
            if (k_eos_in) k_eos_seen <= 1'b1;

            if (q_valid_in && k_valid_in && (q_index_in == k_index_in)) begin
                accumulator <= accumulator + mac_product;
            end

            if (q_eos_active && k_eos_active && !q_valid_in && !k_valid_in) begin
                mac_valid_out <= 1'b1;
                mac_accum_out <= accumulator;
                accumulator   <= 32'sh0;
                q_eos_seen    <= 1'b0;
                k_eos_seen    <= 1'b0;
            end
        end
    end

endmodule
`default_nettype wire
