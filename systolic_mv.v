`timescale 1ns/1ps

module systolic_mv #(
    parameter M = 6,           // Number of rows in A, length of result Y
    parameter N = 6,           // Number of cols in A, length of vector X  
    parameter DATA_WIDTH = 32, // Width of A and X elements (Q16.16)
    parameter ACC_WIDTH = 32,  // Width of Y elements (Q16.16)
    parameter FRAC_BITS = 16   // Number of fractional bits in Q16.16
)(
    input  wire                        clk,
    input  wire                        rst,
    input  wire                        start,   // One-cycle load pulse
    input  wire                        clear,   // Reset all PE accumulators
    input  wire [M*N*DATA_WIDTH-1:0]   A_flat,  // Row-major A(M×N) in Q16.16
    input  wire [N*DATA_WIDTH-1:0]     X_flat,  // Vector X(N×1) in Q16.16
    output wire [(M+1)*ACC_WIDTH-1:0]      Y_flat,  // Result Y(M×1) in Q16.16
    output reg                         done
);

    // Row-wise A feeders with staggered delays
    wire [DATA_WIDTH-1:0] A_ser [0:M-1];
    wire                  A_val [0:M-1];
    
    genvar r;
    generate
        for (r = 0; r < M; r = r + 1) begin : GEN_A_PISO
            delayed_piso #(
                .DATA_WIDTH  (DATA_WIDTH),
                .NUM_ELEMENTS(N),
                .DELAY_CYCLES(r+1)           // Row-dependent delay
            ) u_piso_A (
                .clk     (clk),
                .rst     (rst), 
                .start   (start),
                .data_in (A_flat[((r*N+N)*DATA_WIDTH-1) -: N*DATA_WIDTH]),
                .data_out(A_ser[r]),
                .valid   (A_val[r])
            );
        end
    endgenerate

    // Single vector X feeder (no delay)
    wire [DATA_WIDTH-1:0] X_ser;
    wire                  X_val;
    
    delayed_piso #(
        .DATA_WIDTH  (DATA_WIDTH),
        .NUM_ELEMENTS(N),
        .DELAY_CYCLES(1)
    ) u_piso_X (
        .clk     (clk),
        .rst     (rst),
        .start   (start), 
        .data_in (X_flat),
        .data_out(X_ser),
        .valid   (X_val)
    );

    // Single column of M PEs - USING FIXED-POINT PE UNITS
    wire [DATA_WIDTH-1:0] X_link [0:M-1];  // X propagates downward
    wire                  X_link_val [0:M-1];
    wire [ACC_WIDTH-1:0]  psum [0:M-1];

    generate
        for (r = 0; r < M; r = r + 1) begin : GEN_PE_COLUMN
            
            // Input connections
            wire [DATA_WIDTH-1:0] x_in  = (r == 0) ? X_ser : X_link[r-1];
            wire                  x_vld = (r == 0) ? X_val : X_link_val[r-1];
            
            pe_unit_fixed #(
                .DATA_WIDTH(DATA_WIDTH),
                .ACC_WIDTH (48),              // Extended accumulator width
                .FRAC_BITS (FRAC_BITS)        // Q16.16 format
            ) u_pe (
                .clk     (clk),
                .rst     (rst),
                .en      (A_val[r] && x_vld),
                .clear   (clear),
                .a_in    (A_ser[r]),          // A[r][n] from row feeder (Q16.16)
                .b_in    (x_in),              // X[n] from above PE or feeder (Q16.16)
                .a_out   (/* unused */),      // No horizontal propagation needed
                .b_out   (X_link[r]),         // X[n] passes down to next PE
                .psum_out(psum[r])            // Accumulates Y[r] (Q16.16 output)
            );
            
            // Propagate valid signal downward
            assign X_link_val[r] = x_vld;
        end
    endgenerate

    // Flatten Y outputs
    reg [ACC_WIDTH-1:0] psum_reg [0:M-1];
    integer i;
    
    always @(posedge clk) begin
        for (i = 0; i < M; i = i + 1) begin
            psum_reg[i] <= psum[i];
        end
    end
    
    generate
        for (r = 0; r < M; r = r + 1) begin : GEN_Y_FLAT
            assign Y_flat[(r+1)*ACC_WIDTH-1 -: ACC_WIDTH] = psum_reg[r];
        end
    endgenerate

    // Done signal generation: N + (M-1) cycles = 6 + 5 = 11 cycles
    localparam LAT = N + (M-1);  // LAT = 11
    reg [3:0] counter;           
    reg busy;

    always @(posedge clk) begin
        if (rst) begin
            counter <= 0;
            busy    <= 1'b0;
            done    <= 1'b0;
        end
        else if (start) begin
            counter <= 0;
            busy    <= 1'b1;
            done    <= 1'b0;
        end
        else if (busy) begin
            counter <= counter + 1;
            if (counter == LAT+3) begin
                busy <= 1'b0;
                done <= 1'b1;  // Single-cycle pulse
            end
        end
        else begin
            done <= 1'b0;
        end
    end

endmodule