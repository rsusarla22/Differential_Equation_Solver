`timescale 1ns/1ps

// Fixed-point matrix RAM for differential equation solver
// Uses Q16.16 format (16 integer bits, 16 fractional bits)
module matrix_ram #(
    parameter DATA_WIDTH = 32,
    parameter ADDR_WIDTH = 7,                     // 0....83
    parameter RAM_DEPTH  = 1 << ADDR_WIDTH,
    parameter FRAC_BITS = 16                      // Q16.16 format
)(
    input  wire clk,
    input  wire en_a, en_b,
    input  wire wr_en_a, wr_en_b,
    input  wire [ADDR_WIDTH-1:0] addr_a, addr_b,
    input  wire [DATA_WIDTH-1:0] data_in_a, data_in_b,
    output reg  [DATA_WIDTH-1:0] data_out_a, data_out_b
);

    (* ram_style = "block" *)
    (* rw_addr_collision = "yes" *)
    reg [DATA_WIDTH-1:0] ram [0:RAM_DEPTH-1];

    integer i;
    // --- RAM Initialization with FIXED-POINT VALUES (Q16.16) ---
    initial begin
        // Initialize all to zero for determinism
        for(i=0;i<RAM_DEPTH;i=i+1)
            ram[i]=32'b0;
            
        // ----- u (addresses 0-5) - INPUT CONTROL VECTOR (Q16.16) -----
        ram[0] = 32'h00028000; // u[0] = 2.5      (163840 in Q16.16)
        ram[1] = 32'h0001C000; // u[1] = 1.75     (114688 in Q16.16)
        ram[2] = 32'h00034000; // u[2] = 3.25     (212992 in Q16.16)
        ram[3] = 32'h00022000; // u[3] = 2.125    (139264 in Q16.16)
        ram[4] = 32'h00016000; // u[4] = 1.375    (90112 in Q16.16)
        ram[5] = 32'h0004A000; // u[5] = 4.625    (303104 in Q16.16)

        // ----- x (addresses 6-11) - STATE VECTOR (Q16.16) -----
        ram[6]  = 32'h00018000; // x[0] = 1.5      (98304 in Q16.16)
        ram[7]  = 32'h00024000; // x[1] = 2.25     (147456 in Q16.16)
        ram[8]  = 32'h00032000; // x[2] = 3.125    (204800 in Q16.16)
        ram[9]  = 32'h0004C000; // x[3] = 4.75     (311296 in Q16.16)
        ram[10] = 32'h00051000; // x[4] = 5.0625   (331776 in Q16.16)
        ram[11] = 32'h0006E000; // x[5] = 6.875    (450560 in Q16.16)

        // ----- B (addresses 12-47) - INPUT MATRIX (Q16.16, Column-major) -----
        // B matrix with fractional values in Q16.16 format
        ram[12] = 32'h00014000; // B[0][0] = 1.25    (81920 in Q16.16)
        ram[13] = 32'h00018000; // B[1][0] = 1.5     (98304 in Q16.16)
        ram[14] = 32'h00000000; // B[2][0] = 0.0     (0 in Q16.16)
        ram[15] = 32'h00000000; // B[3][0] = 0.0     (0 in Q16.16)
        ram[16] = 32'h00000000; // B[4][0] = 0.0     (0 in Q16.16)
        ram[17] = 32'h00000000; // B[5][0] = 0.0     (0 in Q16.16)
        
        ram[18] = 32'h00000000; // B[0][1] = 0.0     (0 in Q16.16)
        ram[19] = 32'h00014000; // B[1][1] = 1.25    (81920 in Q16.16)
        ram[20] = 32'h0001C000; // B[2][1] = 1.75    (114688 in Q16.16)
        ram[21] = 32'h00000000; // B[3][1] = 0.0     (0 in Q16.16)
        ram[22] = 32'h00000000; // B[4][1] = 0.0     (0 in Q16.16)
        ram[23] = 32'h00000000; // B[5][1] = 0.0     (0 in Q16.16)
        
        ram[24] = 32'h00000000; // B[0][2] = 0.0     (0 in Q16.16)
        ram[25] = 32'h00000000; // B[1][2] = 0.0     (0 in Q16.16)
        ram[26] = 32'h00018000; // B[2][2] = 1.5     (98304 in Q16.16)
        ram[27] = 32'h00014000; // B[3][2] = 1.25    (81920 in Q16.16)
        ram[28] = 32'h00000000; // B[4][2] = 0.0     (0 in Q16.16)
        ram[29] = 32'h00000000; // B[5][2] = 0.0     (0 in Q16.16)
        
        ram[30] = 32'h00000000; // B[0][3] = 0.0     (0 in Q16.16)
        ram[31] = 32'h00000000; // B[1][3] = 0.0     (0 in Q16.16)
        ram[32] = 32'h00000000; // B[2][3] = 0.0     (0 in Q16.16)
        ram[33] = 32'h00016000; // B[3][3] = 1.375   (90112 in Q16.16)
        ram[34] = 32'h0001A000; // B[4][3] = 1.625   (106496 in Q16.16)
        ram[35] = 32'h00000000; // B[5][3] = 0.0     (0 in Q16.16)
        
        ram[36] = 32'h00000000; // B[0][4] = 0.0     (0 in Q16.16)
        ram[37] = 32'h00000000; // B[1][4] = 0.0     (0 in Q16.16)
        ram[38] = 32'h00000000; // B[2][4] = 0.0     (0 in Q16.16)
        ram[39] = 32'h00000000; // B[3][4] = 0.0     (0 in Q16.16)
        ram[40] = 32'h0001C000; // B[4][4] = 1.75    (114688 in Q16.16)
        ram[41] = 32'h00014000; // B[5][4] = 1.25    (81920 in Q16.16)
        
        ram[42] = 32'h0001C000; // B[0][5] = 1.75    (114688 in Q16.16)
        ram[43] = 32'h00000000; // B[1][5] = 0.0     (0 in Q16.16)
        ram[44] = 32'h00000000; // B[2][5] = 0.0     (0 in Q16.16)
        ram[45] = 32'h00000000; // B[3][5] = 0.0     (0 in Q16.16)
        ram[46] = 32'h00000000; // B[4][5] = 0.0     (0 in Q16.16)
        ram[47] = 32'h0001E000; // B[5][5] = 1.875   (122880 in Q16.16)

        // ----- A (addresses 48-83) - SYSTEM MATRIX (Q16.16, Column-major) -----
        // A matrix with fractional values in Q16.16 format
        ram[48] = 32'h00018000; // A[0][0] = 1.5     (98304 in Q16.16)
        ram[49] = 32'h00000000; // A[1][0] = 0.0     (0 in Q16.16)
        ram[50] = 32'h00000000; // A[2][0] = 0.0     (0 in Q16.16)
        ram[51] = 32'h00000000; // A[3][0] = 0.0     (0 in Q16.16)
        ram[52] = 32'h00000000; // A[4][0] = 0.0     (0 in Q16.16)
        ram[53] = 32'h00000000; // A[5][0] = 0.0     (0 in Q16.16)
        
        ram[54] = 32'h00024000; // A[0][1] = 2.25    (147456 in Q16.16)
        ram[55] = 32'h0001C000; // A[1][1] = 1.75    (114688 in Q16.16)
        ram[56] = 32'h00000000; // A[2][1] = 0.0     (0 in Q16.16)
        ram[57] = 32'h00000000; // A[3][1] = 0.0     (0 in Q16.16)
        ram[58] = 32'h00000000; // A[4][1] = 0.0     (0 in Q16.16)
        ram[59] = 32'h00000000; // A[5][1] = 0.0     (0 in Q16.16)
        
        ram[60] = 32'h00000000; // A[0][2] = 0.0     (0 in Q16.16)
        ram[61] = 32'h00028000; // A[1][2] = 2.5     (163840 in Q16.16)
        ram[62] = 32'h00014000; // A[2][2] = 1.25    (81920 in Q16.16)
        ram[63] = 32'h00000000; // A[3][2] = 0.0     (0 in Q16.16)
        ram[64] = 32'h00000000; // A[4][2] = 0.0     (0 in Q16.16)
        ram[65] = 32'h00000000; // A[5][2] = 0.0     (0 in Q16.16)
        
        ram[66] = 32'h00000000; // A[0][3] = 0.0     (0 in Q16.16)
        ram[67] = 32'h00000000; // A[1][3] = 0.0     (0 in Q16.16)
        ram[68] = 32'h0002C000; // A[2][3] = 2.75    (180224 in Q16.16)
        ram[69] = 32'h00016000; // A[3][3] = 1.375   (90112 in Q16.16)
        ram[70] = 32'h00000000; // A[4][3] = 0.0     (0 in Q16.16)
        ram[71] = 32'h00000000; // A[5][3] = 0.0     (0 in Q16.16)
        
        ram[72] = 32'h00000000; // A[0][4] = 0.0     (0 in Q16.16)
        ram[73] = 32'h00000000; // A[1][4] = 0.0     (0 in Q16.16)
        ram[74] = 32'h00000000; // A[2][4] = 0.0     (0 in Q16.16)
        ram[75] = 32'h00022000; // A[3][4] = 2.125   (139264 in Q16.16)
        ram[76] = 32'h0001A000; // A[4][4] = 1.625   (106496 in Q16.16)
        ram[77] = 32'h00024000; // A[5][4] = 2.25    (147456 in Q16.16)
        
        ram[78] = 32'h00000000; // A[0][5] = 0.0     (0 in Q16.16)
        ram[79] = 32'h00000000; // A[1][5] = 0.0     (0 in Q16.16)
        ram[80] = 32'h00000000; // A[2][5] = 0.0     (0 in Q16.16)
        ram[81] = 32'h00000000; // A[3][5] = 0.0     (0 in Q16.16)
        ram[82] = 32'h0002E000; // A[4][5] = 2.875   (188416 in Q16.16)
        ram[83] = 32'h00018000; // A[5][5] = 1.5     (98304 in Q16.16)
    end

    // Port A - Read first to avoid write-read conflicts
    always @(posedge clk) begin
        if (en_a) begin
            data_out_a <= ram[addr_a];  // Read first
            if (wr_en_a)
                ram[addr_a] <= data_in_a;
        end
    end

    // Port B - Read first to avoid write-read conflicts
    always @(posedge clk) begin
        if (en_b) begin
            data_out_b <= ram[addr_b];  // Read first
            if (wr_en_b)
                ram[addr_b] <= data_in_b;
        end
    end

endmodule