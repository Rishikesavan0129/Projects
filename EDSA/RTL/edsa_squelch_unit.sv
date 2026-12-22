// =============================================================================
// Module   : edsa_squelch_unit  (CLEAN REBUILD)
// Project  : Event-Driven Spiking Attention (EDSA)
//
// Design: standard circular-buffer FIFO with extra-bit pointers for
// full/empty disambiguation. No count register, no simultaneous-push/pop
// case statement, no skid buffer. wr_ptr and rd_ptr each independently
// increment on their own condition; full/empty are pure combinational
// comparisons of the pointers. This is the textbook-standard, well-proven
// FIFO pattern specifically because it has no race conditions between
// concurrent push and pop.
// =============================================================================

`timescale 1ns/1ps
`default_nettype none

module edsa_squelch_unit #(
    parameter int DATA_WIDTH  = 8,
    parameter int INDEX_WIDTH = 12,
    parameter int W_WIDTH     = 16,
    parameter int FIFO_DEPTH  = 4    // must be a power of 2
) (
    input  wire                   clk,
    input  wire                   rst_n,

    input  wire                          tx_valid_in,
    input  wire signed [DATA_WIDTH-1:0]  tx_data_in,
    input  wire signed [DATA_WIDTH-1:0]  threshold_in,
    output wire                          tx_ready_out,

    input  wire                          rx_ready_in,
    output wire                          rx_valid_out,
    output wire signed [DATA_WIDTH-1:0]  rx_data_out,
    output wire [INDEX_WIDTH-1:0]        rx_index_out,
    output wire                          egress_pending_out
);

    localparam int PTR_W = $clog2(FIFO_DEPTH) + 1;  // +1 bit for wrap detection

    // ------------------------------------------------------------------
    // Spike detection (combinational, predictive-coding residual)
    // ------------------------------------------------------------------
    logic [INDEX_WIDTH-1:0]    seq_index;
    logic signed [W_WIDTH-1:0] weight_reg;

    wire signed [DATA_WIDTH-1:0] predict_w     = weight_reg[W_WIDTH-1 : W_WIDTH-DATA_WIDTH];
    wire signed [DATA_WIDTH:0]   tx_ext        = $signed(tx_data_in);
    wire signed [DATA_WIDTH:0]   pr_ext        = $signed(predict_w);
    wire signed [DATA_WIDTH:0]   residual_wide = tx_ext - pr_ext;
    wire signed [DATA_WIDTH:0]   l1_residual   = (residual_wide < 0) ? (~residual_wide + 1'b1) : residual_wide;
    wire signed [DATA_WIDTH:0]   thresh_ext    = $signed({1'b0, threshold_in});
    wire                         spike_flag    = (l1_residual >= thresh_ext);
    wire signed [W_WIDTH-1:0]    hebb_delta_w  = $signed(residual_wide);

    // ------------------------------------------------------------------
    // Circular buffer FIFO storage
    // ------------------------------------------------------------------
    logic signed [DATA_WIDTH-1:0] fifo_data  [0:FIFO_DEPTH-1];
    logic [INDEX_WIDTH-1:0]       fifo_index [0:FIFO_DEPTH-1];

    logic [PTR_W-1:0] wr_ptr, rd_ptr;

    wire [PTR_W-2:0] wr_addr = wr_ptr[PTR_W-2:0];
    wire [PTR_W-2:0] rd_addr = rd_ptr[PTR_W-2:0];

    wire fifo_empty = (wr_ptr == rd_ptr);
    wire fifo_full  = (wr_ptr[PTR_W-1] != rd_ptr[PTR_W-1]) && (wr_addr == rd_addr);

    assign tx_ready_out       = rst_n && !fifo_full;
    assign rx_valid_out       = rst_n && !fifo_empty;
    assign rx_data_out        = fifo_data[rd_addr];
    assign rx_index_out       = fifo_index[rd_addr];
    assign egress_pending_out = rst_n && !fifo_empty;

    wire push       = tx_valid_in && tx_ready_out;
    wire pop        = rx_valid_out && rx_ready_in;
    wire spike_push = push && spike_flag;

    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            seq_index  <= '0;
            weight_reg <= '0;
            wr_ptr     <= '0;
            rd_ptr     <= '0;
        end else begin
            // Sequence index and predictor weight advance on every accepted
            // token, spike or not -- this defines "token position".
            if (push) begin
                seq_index  <= seq_index + 1'b1;
                weight_reg <= weight_reg + hebb_delta_w;
            end

            // FIFO write: only spikes get pushed, carrying (data, index)
            // as a single atomic write to the same array slot.
            if (spike_push) begin
                fifo_data[wr_addr]  <= tx_data_in;
                fifo_index[wr_addr] <= seq_index;   // pre-increment value
                wr_ptr              <= wr_ptr + 1'b1;
            end

            // FIFO read: independent of write, no shared state with the
            // write side other than the pointer comparison above.
            if (pop) begin
                rd_ptr <= rd_ptr + 1'b1;
            end
        end
    end

endmodule
`default_nettype wire
