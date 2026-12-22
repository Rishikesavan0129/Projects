// =============================================================================
// Module   : edsa_top  (CLEAN REBUILD)
// Project  : Event-Driven Spiking Attention (EDSA)
// =============================================================================

`timescale 1ns/1ps
`default_nettype none

module edsa_top #(
    parameter int DATA_WIDTH  = 8,
    parameter int INDEX_WIDTH = 12,
    parameter int W_WIDTH     = 16,
    parameter int EOS_DELAY   = 4
) (
    input  wire clk,
    input  wire rst_n,

    input  wire                          q_valid_in,
    input  wire signed [DATA_WIDTH-1:0]  q_data_in,
    input  wire signed [DATA_WIDTH-1:0]  q_threshold_in,
    input  wire                          q_eos_in,
    output wire                          q_ready_out,

    input  wire                          k_valid_in,
    input  wire signed [DATA_WIDTH-1:0]  k_data_in,
    input  wire signed [DATA_WIDTH-1:0]  k_threshold_in,
    input  wire                          k_eos_in,
    output wire                          k_ready_out,

    output wire                          mac_valid_out,
    output wire signed [31:0]            mac_accum_out
);

    wire q_sq_valid, q_sq_ready, q_sq_pending;
    wire signed [DATA_WIDTH-1:0] q_sq_data;
    wire [INDEX_WIDTH-1:0] q_sq_index;

    wire q_coo_valid, q_coo_ready, q_coo_empty;
    wire signed [DATA_WIDTH-1:0] q_coo_data;
    wire [INDEX_WIDTH-1:0] q_coo_index;

    wire k_sq_valid, k_sq_ready, k_sq_pending;
    wire signed [DATA_WIDTH-1:0] k_sq_data;
    wire [INDEX_WIDTH-1:0] k_sq_index;

    wire k_coo_valid, k_coo_ready, k_coo_empty;
    wire signed [DATA_WIDTH-1:0] k_coo_data;
    wire [INDEX_WIDTH-1:0] k_coo_index;

    logic q_eos_latched, k_eos_latched;
    logic q_eos_mac, k_eos_mac;
    logic q_eos_mac_fired, k_eos_mac_fired;

    logic [$clog2(EOS_DELAY+1):0] q_empty_cnt, k_empty_cnt;

    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            q_eos_latched   <= 1'b0;
            k_eos_latched   <= 1'b0;
            q_eos_mac       <= 1'b0;
            k_eos_mac       <= 1'b0;
            q_eos_mac_fired <= 1'b0;
            k_eos_mac_fired <= 1'b0;
            q_empty_cnt     <= '0;
            k_empty_cnt     <= '0;
        end else begin
            q_eos_mac <= 1'b0;
            k_eos_mac <= 1'b0;

            if (q_eos_in) q_eos_latched <= 1'b1;
            if (k_eos_in) k_eos_latched <= 1'b1;

            if (q_eos_latched && !q_eos_mac_fired) begin
                if (!q_sq_pending && q_coo_empty) begin
                    if (q_empty_cnt == EOS_DELAY[$clog2(EOS_DELAY+1):0]) begin
                        q_eos_mac       <= 1'b1;
                        q_eos_mac_fired <= 1'b1;
                        q_empty_cnt     <= '0;
                    end else begin
                        q_empty_cnt <= q_empty_cnt + 1'b1;
                    end
                end else begin
                    q_empty_cnt <= '0;
                end
            end

            if (k_eos_latched && !k_eos_mac_fired) begin
                if (!k_sq_pending && k_coo_empty) begin
                    if (k_empty_cnt == EOS_DELAY[$clog2(EOS_DELAY+1):0]) begin
                        k_eos_mac       <= 1'b1;
                        k_eos_mac_fired <= 1'b1;
                        k_empty_cnt     <= '0;
                    end else begin
                        k_empty_cnt <= k_empty_cnt + 1'b1;
                    end
                end else begin
                    k_empty_cnt <= '0;
                end
            end

            if (mac_valid_out) begin
                q_eos_latched   <= 1'b0;
                k_eos_latched   <= 1'b0;
                q_eos_mac_fired <= 1'b0;
                k_eos_mac_fired <= 1'b0;
                q_empty_cnt     <= '0;
                k_empty_cnt     <= '0;
            end
        end
    end

    edsa_squelch_unit #(.DATA_WIDTH(DATA_WIDTH), .INDEX_WIDTH(INDEX_WIDTH), .W_WIDTH(W_WIDTH)) u_q_squelch (
        .clk(clk), .rst_n(rst_n),
        .tx_valid_in(q_valid_in), .tx_data_in(q_data_in), .threshold_in(q_threshold_in),
        .tx_ready_out(q_ready_out),
        .rx_ready_in(q_sq_ready), .rx_valid_out(q_sq_valid), .rx_data_out(q_sq_data),
        .rx_index_out(q_sq_index), .egress_pending_out(q_sq_pending)
    );

    edsa_coo_packer #(.DATA_WIDTH(DATA_WIDTH), .INDEX_WIDTH(INDEX_WIDTH)) u_q_packer (
        .clk(clk), .rst_n(rst_n),
        .spike_valid_in(q_sq_valid), .spike_data_in(q_sq_data), .spike_index_in(q_sq_index),
        .spike_ready_out(q_sq_ready),
        .coo_ready_in(q_coo_ready), .coo_valid_out(q_coo_valid), .coo_data_out(q_coo_data),
        .coo_index_out(q_coo_index), .coo_empty_out(q_coo_empty)
    );

    edsa_squelch_unit #(.DATA_WIDTH(DATA_WIDTH), .INDEX_WIDTH(INDEX_WIDTH), .W_WIDTH(W_WIDTH)) u_k_squelch (
        .clk(clk), .rst_n(rst_n),
        .tx_valid_in(k_valid_in), .tx_data_in(k_data_in), .threshold_in(k_threshold_in),
        .tx_ready_out(k_ready_out),
        .rx_ready_in(k_sq_ready), .rx_valid_out(k_sq_valid), .rx_data_out(k_sq_data),
        .rx_index_out(k_sq_index), .egress_pending_out(k_sq_pending)
    );

    edsa_coo_packer #(.DATA_WIDTH(DATA_WIDTH), .INDEX_WIDTH(INDEX_WIDTH)) u_k_packer (
        .clk(clk), .rst_n(rst_n),
        .spike_valid_in(k_sq_valid), .spike_data_in(k_sq_data), .spike_index_in(k_sq_index),
        .spike_ready_out(k_sq_ready),
        .coo_ready_in(k_coo_ready), .coo_valid_out(k_coo_valid), .coo_data_out(k_coo_data),
        .coo_index_out(k_coo_index), .coo_empty_out(k_coo_empty)
    );

    edsa_sparse_mac #(.DATA_WIDTH(DATA_WIDTH), .INDEX_WIDTH(INDEX_WIDTH)) u_sparse_mac (
        .clk(clk), .rst_n(rst_n),
        .q_valid_in(q_coo_valid), .q_data_in(q_coo_data), .q_index_in(q_coo_index),
        .q_eos_in(q_eos_mac), .q_ready_out(q_coo_ready),
        .k_valid_in(k_coo_valid), .k_data_in(k_coo_data), .k_index_in(k_coo_index),
        .k_eos_in(k_eos_mac), .k_ready_out(k_coo_ready),
        .mac_valid_out(mac_valid_out), .mac_accum_out(mac_accum_out)
    );

endmodule
`default_nettype wire
