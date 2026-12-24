// =============================================================================
//  bouncer_buffer_energy
//  Sparsity Squelch Engine — Dual Ping-Pong Bank IQ Buffer
//
//  Input energy filter of the H.A.F.I.Z. SoC.
//
//  Operation:
//    Each incoming IQ sample has its energy computed as E = I^2 + Q^2.
//    If E > THRESHOLD the sample is written into the active ping-pong bank
//    and counted as a valid write.
//    If E <= THRESHOLD the sample is squelched (dropped) and counted in
//    squelched_cnt. No memory write occurs, saving dynamic power.
//
//  Dual-bank ping-pong:
//    bank_0 and bank_1 each hold DEPTH entries of width 2*D_WIDTH.
//    wr_bank fills; when full it swaps and signals bank_ready.
//    rd_bank drains independently.
//
//  Target Board : Digilent Nexys A7-100T (xc7a100tcsg324-1)
// =============================================================================

module bouncer_buffer_energy #(
    parameter D_WIDTH   = 16,
    parameter DEPTH     = 64,
    parameter THRESHOLD = 500
)(
    input  wire                         clk,
    input  wire                         rst_n,

    // ------------------------------------------------------------------ Write
    input  wire                         wr_en,
    input  wire signed [D_WIDTH-1:0]    i_in,
    input  wire signed [D_WIDTH-1:0]    q_in,
    output wire                         full,

    // ------------------------------------------------------------------ Read
    input  wire                         rd_en,
    output wire [2*D_WIDTH-1:0]         rd_data,
    output wire                         empty,
    output wire                         valid_out,

    // ---------------------------------------------------------------- Metrics
    output wire                         active_bank,
    output reg  [31:0]                  total_writes,
    output reg  [31:0]                  squelched_cnt
);

    // -------------------------------------------------------------------------
    //  Local parameters
    // -------------------------------------------------------------------------
    localparam PTR_WIDTH = $clog2(DEPTH);

    // -------------------------------------------------------------------------
    //  Dual ping-pong memory banks
    //  Each slot stores concatenated {I[D_WIDTH-1:0], Q[D_WIDTH-1:0]}
    // -------------------------------------------------------------------------
    reg [2*D_WIDTH-1:0] bank_0 [0:DEPTH-1];
    reg [2*D_WIDTH-1:0] bank_1 [0:DEPTH-1];

    // -------------------------------------------------------------------------
    //  Control registers
    // -------------------------------------------------------------------------
    reg [PTR_WIDTH-1:0] wr_ptr, rd_ptr;
    reg                 wr_bank, rd_bank;
    reg [1:0]           bank_ready;

    // -------------------------------------------------------------------------
    //  Sparsity Engine — combinational energy decision
    //  Extra sign/guard bit prevents overflow when squaring D_WIDTH values
    // -------------------------------------------------------------------------
    wire signed [2*D_WIDTH:0] energy_calc;
    wire                       valid_event;

    assign energy_calc = ($signed(i_in) * $signed(i_in)) +
                         ($signed(q_in) * $signed(q_in));
    assign valid_event  = (energy_calc > $signed({{1{1'b0}}, {(2*D_WIDTH){1'b0}}} |
                            THRESHOLD[2*D_WIDTH-1:0]));

    // Simpler equivalent that avoids elaborate cast — keeps it plain Verilog:
    // valid_event is 1 when energy > THRESHOLD
    wire valid_event_simple;
    assign valid_event_simple = (energy_calc[2*D_WIDTH:0] > THRESHOLD);

    // -------------------------------------------------------------------------
    //  Sequential core
    // -------------------------------------------------------------------------
    always @(posedge clk) begin
        if (!rst_n) begin
            wr_ptr        <= {PTR_WIDTH{1'b0}};
            rd_ptr        <= {PTR_WIDTH{1'b0}};
            wr_bank       <= 1'b0;
            rd_bank       <= 1'b0;
            bank_ready    <= 2'b00;
            total_writes  <= 32'd0;
            squelched_cnt <= 32'd0;
        end else begin

            // ------------------------------------------------------------------
            //  WRITE PATH — sparsity gated
            // ------------------------------------------------------------------
            if (wr_en && !full) begin
                if (valid_event_simple) begin
                    // Above threshold: write to active bank
                    if (wr_bank == 1'b0)
                        bank_0[wr_ptr] <= {i_in, q_in};
                    else
                        bank_1[wr_ptr] <= {i_in, q_in};

                    total_writes <= total_writes + 1'b1;

                    if (wr_ptr == DEPTH - 1) begin
                        bank_ready[wr_bank] <= 1'b1;
                        wr_bank             <= ~wr_bank;
                        wr_ptr              <= {PTR_WIDTH{1'b0}};
                    end else begin
                        wr_ptr <= wr_ptr + 1'b1;
                    end

                end else begin
                    // Below threshold: squelch — count only, no write
                    squelched_cnt <= squelched_cnt + 1'b1;
                end
            end

            // ------------------------------------------------------------------
            //  READ PATH
            // ------------------------------------------------------------------
            if (rd_en && !empty) begin
                if (rd_ptr == DEPTH - 1) begin
                    bank_ready[rd_bank] <= 1'b0;
                    rd_bank             <= ~rd_bank;
                    rd_ptr              <= {PTR_WIDTH{1'b0}};
                end else begin
                    rd_ptr <= rd_ptr + 1'b1;
                end
            end

        end
    end

    // -------------------------------------------------------------------------
    //  Output assignments
    // -------------------------------------------------------------------------
    assign full        = bank_ready[wr_bank];
    assign empty       = !bank_ready[rd_bank];
    assign rd_data     = (rd_bank == 1'b0) ? bank_0[rd_ptr] : bank_1[rd_ptr];
    assign valid_out   = !empty;
    assign active_bank = wr_bank;

endmodule
