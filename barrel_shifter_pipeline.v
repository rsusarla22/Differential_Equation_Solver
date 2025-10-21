// 32-bit arithmetic barrel shifter with one-stage pipeline register
module barrel_shifter_pipeline #(
    parameter DATA_WIDTH = 32,
    parameter SHIFT_N    = 4    // Right-shift amount N for T = 2⁻ⁿ
)(
    input  wire                  clk,
    input  wire                  rst,
    input  wire                  enable,      // Valid strobe from adder stage
    input  wire [DATA_WIDTH-1:0] data_in,     // Sum output from adder
    output reg  [DATA_WIDTH-1:0] data_out,    // Scaled result (x[k+1])
    output reg                   data_valid   // Valid strobe to FSM/memory
);

    // Combinational barrel shifter stages (signed shift)
    wire [DATA_WIDTH-1:0] stage0 = (SHIFT_N[0] ? {data_in[DATA_WIDTH-1], data_in[DATA_WIDTH-1:1]}   : data_in);
    wire [DATA_WIDTH-1:0] stage1 = (SHIFT_N[1] ? {stage0[DATA_WIDTH-1], stage0[DATA_WIDTH-1:2]}     : stage0);
    wire [DATA_WIDTH-1:0] stage2 = (SHIFT_N[2] ? {stage1[DATA_WIDTH-1], stage1[DATA_WIDTH-1:4]}     : stage1);
    wire [DATA_WIDTH-1:0] stage3 = (SHIFT_N[3] ? {stage2[DATA_WIDTH-1], stage2[DATA_WIDTH-1:8]}     : stage2);
    wire [DATA_WIDTH-1:0] stage4 = (SHIFT_N[4] ? {stage3[DATA_WIDTH-1], stage3[DATA_WIDTH-1:16]}    : stage3);
    // (For DATA_WIDTH=32, only 5 levels needed: shift by 1,2,4,8,16)

    // Pipeline register to align timing with previous adder
    always @(posedge clk) begin
        if (rst) begin
            data_out   <= 0;
            data_valid <= 0;
        end else if (enable) begin
            data_out   <= stage4;
            data_valid <= 1;
        end else begin
            data_valid <= 0;
        end
    end

endmodule
