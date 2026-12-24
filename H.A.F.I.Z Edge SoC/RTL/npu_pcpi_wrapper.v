`default_nettype none

module npu_pcpi_wrapper (
    input  wire        clk,
    input  wire        rst_n,
    
    // PCPI Interface directly from PicoRV32
    input  wire        pcpi_valid,
    input  wire [31:0] pcpi_insn,
    input  wire [31:0] pcpi_rs1,  // ECG Data
    input  wire [31:0] pcpi_rs2,  // AI Weight
    output wire        pcpi_wr,   
    output wire [31:0] pcpi_rd,   // Answer
    output wire        pcpi_wait,
    output wire        pcpi_ready 
);

    // 1. Instruction Decoder
    wire is_our_mac = (pcpi_valid && (pcpi_insn[6:0] == 7'b0001011));
    
    // 2. The 4-State FSM (Upgraded for 3-Stage Pipeline)
    reg [1:0] state;
    localparam IDLE = 0, COMP1 = 1, COMP2 = 2, COMP3 = 3;

    always @(posedge clk) begin
        if (!rst_n) state <= IDLE;
        else case (state)
            IDLE:  if (is_our_mac) state <= COMP1;
            COMP1: state <= COMP2;
            COMP2: state <= COMP3; // <--- The extra cycle for your output register
            COMP3: state <= IDLE;
            default: state <= IDLE;
        endcase
    end

    // 3. The 3-Cycle Pipeline Flush
    // We must keep the core awake until the data hits the final mac_result_out register.
    wire core_enable = (state == IDLE && is_our_mac) || (state == COMP1) || (state == COMP2);

    // Feed real data on Cycle 1. Feed ZEROS on Cycle 2 & 3 to prevent double-math.
    wire [7:0] core_act_in = (state == IDLE) ? pcpi_rs1[7:0] : 8'd0;
    wire [7:0] core_wt_in  = (state == IDLE) ? pcpi_rs2[7:0] : 8'd0;

    wire [31:0] core_result;
    wire        core_valid;

    // 4. Instantiate the Core
    // (Ensure your core instance is named u_core to match previous scripts, or update accordingly)
    npu_core #(
        .DATA_WIDTH(8),
        .ACCUM_WIDTH(32)
    ) u_core (
        .clk(clk),
        .rst_n(rst_n),
        .enable(core_enable),
        .clear_accum(pcpi_insn[25] && (state == IDLE)), 
        .activation_in(core_act_in),
        .weight_in(core_wt_in),
        .mac_result_out(core_result),
        .valid_out(core_valid)
    );

    // 5. Handshake Return
    // Wait until COMP3 to tell the CPU that the bus data is valid
    assign pcpi_wr    = (state == COMP3);
    assign pcpi_ready = (state == COMP3);
    assign pcpi_rd    = core_result;
    assign pcpi_wait  = 1'b0;

endmodule
`default_nettype wire