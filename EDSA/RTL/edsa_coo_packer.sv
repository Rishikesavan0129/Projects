// =============================================================================
// Module   : edsa_coo_packer  (CLEAN REBUILD)
// Project  : Event-Driven Spiking Attention (EDSA)
//
// Same standard circular-buffer FIFO pattern as edsa_squelch_unit.
// =============================================================================

`timescale 1ns/1ps
`default_nettype none

module edsa_coo_packer #(
    parameter int DATA_WIDTH  = 8,
    parameter int INDEX_WIDTH = 12,
    parameter int FIFO_DEPTH  = 4    // must be a power of 2
) (
    input  wire clk,
    input  wire rst_n,

    input  wire                          spike_valid_in,
    input  wire signed [DATA_WIDTH-1:0]  spike_data_in,
    input  wire [INDEX_WIDTH-1:0]        spike_index_in,
    output wire                          spike_ready_out,

    input  wire                          coo_ready_in,
    output wire                          coo_valid_out,
    output wire signed [DATA_WIDTH-1:0]  coo_data_out,
    output wire [INDEX_WIDTH-1:0]        coo_index_out,
    output wire                          coo_empty_out
);

    localparam int PTR_W = $clog2(FIFO_DEPTH) + 1;

    logic signed [DATA_WIDTH-1:0] fifo_data  [0:FIFO_DEPTH-1];
    logic [INDEX_WIDTH-1:0]       fifo_index [0:FIFO_DEPTH-1];

    logic [PTR_W-1:0] wr_ptr, rd_ptr;

    wire [PTR_W-2:0] wr_addr = wr_ptr[PTR_W-2:0];
    wire [PTR_W-2:0] rd_addr = rd_ptr[PTR_W-2:0];

    wire fifo_empty = (wr_ptr == rd_ptr);
    wire fifo_full  = (wr_ptr[PTR_W-1] != rd_ptr[PTR_W-1]) && (wr_addr == rd_addr);

    assign spike_ready_out = rst_n && !fifo_full;
    assign coo_valid_out   = rst_n && !fifo_empty;
    assign coo_data_out    = fifo_data[rd_addr];
    assign coo_index_out   = fifo_index[rd_addr];
    assign coo_empty_out   = !coo_valid_out;

    wire push = spike_valid_in && spike_ready_out;
    wire pop  = coo_valid_out && coo_ready_in;

    always_ff @(posedge clk or negedge rst_n) begin
        if (!rst_n) begin
            wr_ptr <= '0;
            rd_ptr <= '0;
        end else begin
            if (push) begin
                fifo_data[wr_addr]  <= spike_data_in;
                fifo_index[wr_addr] <= spike_index_in;
                wr_ptr              <= wr_ptr + 1'b1;
            end
            if (pop) begin
                rd_ptr <= rd_ptr + 1'b1;
            end
        end
    end

endmodule
`default_nettype wire
