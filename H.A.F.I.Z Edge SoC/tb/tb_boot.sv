`timescale 1ns/1ps
module tb_boot;
  reg clk=0, rn=0, we=0; reg signed [15:0] i=0,q=0;
  always #5 clk=~clk;
  wire ser_tx, csb, sck, trap; wire [3:0] oe, dout, din; wire [3:0] io;
  genvar g; generate for (g=0; g<4; g=g+1) begin : pad
    assign io[g] = oe[g] ? dout[g] : 1'bz; assign din[g] = io[g];
  end endgenerate
  hafiz_soc_top dut(.clk(clk),.resetn(rn),.sensor_wr_en(we),.i_in(i),.q_in(q),.trap(trap),
    .ser_tx(ser_tx),.ser_rx(1'b1),.flash_csb(csb),.flash_clk(sck),
    .flash_io0_oe(oe[0]),.flash_io1_oe(oe[1]),.flash_io2_oe(oe[2]),.flash_io3_oe(oe[3]),
    .flash_io0_do(dout[0]),.flash_io1_do(dout[1]),.flash_io2_do(dout[2]),.flash_io3_do(dout[3]),
    .flash_io0_di(din[0]),.flash_io1_di(din[1]),.flash_io2_di(din[2]),.flash_io3_di(din[3]),
    .mani_status_out(),.mani_xprev_out(),.mani_npu_irq(),.mani_habituated(),.mani_sram_wen(),
    .mani_sram_wdata(),.mani_delta_out(),.npu_result(),.npu_result_valid());
  spiflash flash(.csb(csb),.clk(sck),.io0(io[0]),.io1(io[1]),.io2(io[2]),.io3(io[3]));

  reg [7:0] exp [0:5]; integer n=0, err=0, k; reg [7:0] b;
  initial begin exp[0]="O"; exp[1]="K"; exp[2]=10; exp[3]=31; exp[4]=8'h5A; exp[5]=50; end
  // UART monitor (divider 4 -> 6 clocks per bit)
  initial begin
    wait(rn); #2000;
    forever begin
      @(negedge ser_tx); #90; for (k=0;k<8;k=k+1) begin b[k]=ser_tx; #60; end
      $display("  UART byte %0d: got %0d, expected %0d %s", n, b, exp[n], b===exp[n]?"ok":"FAIL");
      if (b!==exp[n]) err=err+1; n=n+1;
    end
  end
  initial begin
    repeat(10) @(negedge clk); rn=1;
    wait(n==5); repeat(50) @(negedge clk);
    for (k=0;k<64;k=k+1) begin @(negedge clk); we=1; i=40; q=0; end   // 1600: dropped at 2000
    for (k=0;k<64;k=k+1) begin @(negedge clk); we=1; i=50; q=0; end   // 2500: kept
    @(negedge clk); we=0;
    wait(n==6);
    $display("%s: %0d bytes, %0d errors, trap=%b", (err==0 && !trap)?"PASS":"FAIL", n, err, trap); $finish;
  end
  initial begin #3000000; $display("FAIL: timeout after %0d bytes, trap=%b", n, trap); $finish; end
endmodule
