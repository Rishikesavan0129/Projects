// H.A.F.I.Z chip top: hafiz_soc_top inside a ring of SKY130 I/O pads.
// Pad pin settings follow the sky130 pad wrapper in github.com/lai3d/suanpan
// (asic/chip_pads.sv, Apache-2.0). The MANI/NPU debug outputs are not bonded out.
module hafiz_chip (
    inout wire clk_pad, resetn_pad, ser_rx_pad, ser_tx_pad, trap_pad,
    inout wire flash_csb_pad, flash_clk_pad,
    inout wire [3:0] flash_io_pad,
    inout wire [15:0] i_pad, q_pad,
    inout wire wr_en_pad,
    inout wire vccd_s, vccd_e, vccd_n, vccd_w,
    inout wire vssd_s, vssd_e, vssd_n, vssd_w,
    inout wire vddio_s, vddio_n, vssio_s, vssio_n,
    inout wire vdda_e, vssa_w
);
    wire clk, resetn, ser_rx, ser_tx, trap, flash_csb, flash_clk, sensor_wr_en;
    wire [15:0] i_in, q_in;
    wire [3:0] io_oe, io_do, io_di;

    hafiz_soc_top u_core (
        .clk(clk), .resetn(resetn),
        .sensor_wr_en(sensor_wr_en), .i_in(i_in), .q_in(q_in),
        .trap(trap), .ser_tx(ser_tx), .ser_rx(ser_rx),
        .flash_csb(flash_csb), .flash_clk(flash_clk),
        .flash_io0_oe(io_oe[0]), .flash_io1_oe(io_oe[1]), .flash_io2_oe(io_oe[2]), .flash_io3_oe(io_oe[3]),
        .flash_io0_do(io_do[0]), .flash_io1_do(io_do[1]), .flash_io2_do(io_do[2]), .flash_io3_do(io_do[3]),
        .flash_io0_di(io_di[0]), .flash_io1_di(io_di[1]), .flash_io2_di(io_di[2]), .flash_io3_di(io_di[3])
    );

// DM=001: input only. DM=110: push-pull output. hi/lo are the pad's own
// tie signals for the pins that live in the I/O supply.
`define PAD(name, padnet, dm, oe_n, out, inp_dis, in) \
    wire name``_hi, name``_lo; \
    sky130_ef_io__gpiov2_pad name (.PAD(padnet), .TIE_HI_ESD(name``_hi), .TIE_LO_ESD(name``_lo), \
        .ENABLE_H(name``_hi), .HLD_H_N(name``_hi), .ENABLE_INP_H(name``_lo), \
        .ENABLE_VDDA_H(name``_lo), .ENABLE_VSWITCH_H(name``_lo), .ENABLE_VDDIO(1'b1), \
        .IB_MODE_SEL(1'b0), .VTRIP_SEL(1'b0), .SLOW(1'b0), .HLD_OVR(1'b0), \
        .ANALOG_EN(1'b0), .ANALOG_SEL(1'b0), .ANALOG_POL(1'b0), \
        .DM(dm), .OE_N(oe_n), .OUT(out), .INP_DIS(inp_dis), .IN(in));

    // S
    `PAD(io_clk, clk_pad, 3'b001, 1'b1, 1'b0, 1'b0, clk)
    `PAD(io_resetn, resetn_pad, 3'b001, 1'b1, 1'b0, 1'b0, resetn)
    `PAD(io_rx, ser_rx_pad, 3'b001, 1'b1, 1'b0, 1'b0, ser_rx)
    `PAD(io_tx, ser_tx_pad, 3'b110, 1'b0, ser_tx, 1'b1, )
    `PAD(io_trap, trap_pad, 3'b110, 1'b0, trap, 1'b1, )
    `PAD(io_csb, flash_csb_pad, 3'b110, 1'b0, flash_csb, 1'b1, )
    `PAD(io_sck, flash_clk_pad, 3'b110, 1'b0, flash_clk, 1'b1, )
    `PAD(io_io0, flash_io_pad[0], 3'b110, ~io_oe[0], io_do[0], 1'b0, io_di[0])
    `PAD(io_io1, flash_io_pad[1], 3'b110, ~io_oe[1], io_do[1], 1'b0, io_di[1])
    `PAD(io_io2, flash_io_pad[2], 3'b110, ~io_oe[2], io_do[2], 1'b0, io_di[2])
    `PAD(io_io3, flash_io_pad[3], 3'b110, ~io_oe[3], io_do[3], 1'b0, io_di[3])
    // E
    `PAD(io_i0, i_pad[0], 3'b001, 1'b1, 1'b0, 1'b0, i_in[0])
    `PAD(io_i1, i_pad[1], 3'b001, 1'b1, 1'b0, 1'b0, i_in[1])
    `PAD(io_i2, i_pad[2], 3'b001, 1'b1, 1'b0, 1'b0, i_in[2])
    `PAD(io_i3, i_pad[3], 3'b001, 1'b1, 1'b0, 1'b0, i_in[3])
    `PAD(io_i4, i_pad[4], 3'b001, 1'b1, 1'b0, 1'b0, i_in[4])
    `PAD(io_i5, i_pad[5], 3'b001, 1'b1, 1'b0, 1'b0, i_in[5])
    `PAD(io_i6, i_pad[6], 3'b001, 1'b1, 1'b0, 1'b0, i_in[6])
    `PAD(io_i7, i_pad[7], 3'b001, 1'b1, 1'b0, 1'b0, i_in[7])
    `PAD(io_i8, i_pad[8], 3'b001, 1'b1, 1'b0, 1'b0, i_in[8])
    `PAD(io_i9, i_pad[9], 3'b001, 1'b1, 1'b0, 1'b0, i_in[9])
    `PAD(io_i10, i_pad[10], 3'b001, 1'b1, 1'b0, 1'b0, i_in[10])
    // N
    `PAD(io_i11, i_pad[11], 3'b001, 1'b1, 1'b0, 1'b0, i_in[11])
    `PAD(io_i12, i_pad[12], 3'b001, 1'b1, 1'b0, 1'b0, i_in[12])
    `PAD(io_i13, i_pad[13], 3'b001, 1'b1, 1'b0, 1'b0, i_in[13])
    `PAD(io_i14, i_pad[14], 3'b001, 1'b1, 1'b0, 1'b0, i_in[14])
    `PAD(io_i15, i_pad[15], 3'b001, 1'b1, 1'b0, 1'b0, i_in[15])
    `PAD(io_wr, wr_en_pad, 3'b001, 1'b1, 1'b0, 1'b0, sensor_wr_en)
    `PAD(io_q0, q_pad[0], 3'b001, 1'b1, 1'b0, 1'b0, q_in[0])
    `PAD(io_q1, q_pad[1], 3'b001, 1'b1, 1'b0, 1'b0, q_in[1])
    `PAD(io_q2, q_pad[2], 3'b001, 1'b1, 1'b0, 1'b0, q_in[2])
    `PAD(io_q3, q_pad[3], 3'b001, 1'b1, 1'b0, 1'b0, q_in[3])
    `PAD(io_q4, q_pad[4], 3'b001, 1'b1, 1'b0, 1'b0, q_in[4])
    // W
    `PAD(io_q5, q_pad[5], 3'b001, 1'b1, 1'b0, 1'b0, q_in[5])
    `PAD(io_q6, q_pad[6], 3'b001, 1'b1, 1'b0, 1'b0, q_in[6])
    `PAD(io_q7, q_pad[7], 3'b001, 1'b1, 1'b0, 1'b0, q_in[7])
    `PAD(io_q8, q_pad[8], 3'b001, 1'b1, 1'b0, 1'b0, q_in[8])
    `PAD(io_q9, q_pad[9], 3'b001, 1'b1, 1'b0, 1'b0, q_in[9])
    `PAD(io_q10, q_pad[10], 3'b001, 1'b1, 1'b0, 1'b0, q_in[10])
    `PAD(io_q11, q_pad[11], 3'b001, 1'b1, 1'b0, 1'b0, q_in[11])
    `PAD(io_q12, q_pad[12], 3'b001, 1'b1, 1'b0, 1'b0, q_in[12])
    `PAD(io_q13, q_pad[13], 3'b001, 1'b1, 1'b0, 1'b0, q_in[13])
    `PAD(io_q14, q_pad[14], 3'b001, 1'b1, 1'b0, 1'b0, q_in[14])
    `PAD(io_q15, q_pad[15], 3'b001, 1'b1, 1'b0, 1'b0, q_in[15])

    // supply pads
    sky130_ef_io__vccd_lvc_clamped_pad pwr_vccd_s (.VCCD_PAD(vccd_s));
    sky130_ef_io__vssd_lvc_clamped_pad pwr_vssd_s (.VSSD_PAD(vssd_s));
    sky130_ef_io__vccd_lvc_clamped_pad pwr_vccd_e (.VCCD_PAD(vccd_e));
    sky130_ef_io__vssd_lvc_clamped_pad pwr_vssd_e (.VSSD_PAD(vssd_e));
    sky130_ef_io__vccd_lvc_clamped_pad pwr_vccd_n (.VCCD_PAD(vccd_n));
    sky130_ef_io__vssd_lvc_clamped_pad pwr_vssd_n (.VSSD_PAD(vssd_n));
    sky130_ef_io__vccd_lvc_clamped_pad pwr_vccd_w (.VCCD_PAD(vccd_w));
    sky130_ef_io__vssd_lvc_clamped_pad pwr_vssd_w (.VSSD_PAD(vssd_w));
    sky130_ef_io__vddio_hvc_clamped_pad pwr_vddio_s (.VDDIO_PAD(vddio_s));
    sky130_ef_io__vssio_hvc_clamped_pad pwr_vssio_s (.VSSIO_PAD(vssio_s));
    sky130_ef_io__vddio_hvc_clamped_pad pwr_vddio_n (.VDDIO_PAD(vddio_n));
    sky130_ef_io__vssio_hvc_clamped_pad pwr_vssio_n (.VSSIO_PAD(vssio_n));
    sky130_ef_io__vdda_hvc_clamped_pad pwr_vdda_e (.VDDA_PAD(vdda_e));
    sky130_ef_io__vssa_hvc_clamped_pad pwr_vssa_w (.VSSA_PAD(vssa_w));
endmodule
