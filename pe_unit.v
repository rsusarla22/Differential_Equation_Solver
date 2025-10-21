`timescale 1ns / 1ps

// Processing element for Q16.16 arithmetic with fixed syntax
module pe_unit_fixed #(
    parameter DATA_WIDTH = 32,    // Q16.16 format
    parameter ACC_WIDTH = 48,     // Extended accumulator for overflow protection
    parameter FRAC_BITS = 16      // Number of fractional bits
)(
    input wire clk,
    input wire rst,
    input wire en,
    input wire clear,                           // Clear signal for accumulator reset
    input wire [DATA_WIDTH-1:0] a_in,           // Q16.16 input
    input wire [DATA_WIDTH-1:0] b_in,           // Q16.16 input
    output reg [DATA_WIDTH-1:0] a_out,          // Pass-through
    output reg [DATA_WIDTH-1:0] b_out,          // Pass-through
    (* use_dsp = "yes" *) output reg [DATA_WIDTH-1:0] psum_out    // Q16.16 accumulator output
);

    // Internal accumulator with extra precision to prevent overflow
    reg [ACC_WIDTH-1:0] accumulator;
    
    // Multiplication result (Q32.32 format after multiplying two Q16.16 numbers)
    wire [63:0] mult_result;
    assign mult_result = $signed(a_in) * $signed(b_in);
    
    // Extract Q16.16 result from Q32.32 multiplication
    // For Q16.16 * Q16.16 -> Q32.32, we take bits [47:16] to get Q16.16
    wire [DATA_WIDTH-1:0] mult_q16_16;
    reg [ACC_WIDTH-1:0] new_accumulator;
    assign mult_q16_16 = mult_result[47:16];
    
    always @(posedge clk) begin
        if (rst) begin
            a_out <= 0;
            b_out <= 0;
            accumulator <= 0;
            psum_out <= 0;
        end else begin
            // Pass through data
            a_out <= a_in;
            b_out <= b_in;
            
            // Accumulator logic with clear signal
            if (clear) begin
                accumulator <= 0;              // Clear has priority over enable
                psum_out <= 0;
            end else if (en) begin
                // Calculate new accumulator value using reg, not wire
                
                new_accumulator = accumulator + $signed(mult_q16_16);
                
                // Update accumulator register
                accumulator <= new_accumulator;
                
                // Saturate output based on NEW accumulator value
                if (new_accumulator[ACC_WIDTH-1] == 1'b0) begin  // Positive
                    if (new_accumulator > {16'h7FFF, 16'hFFFF}) // Max positive Q16.16
                        psum_out <= {16'h7FFF, 16'hFFFF};   // Saturate to max positive
                    else
                        psum_out <= new_accumulator[DATA_WIDTH-1:0];  // Use new value
                end else begin  // Negative
                    if ($signed(new_accumulator) < $signed({16'h8000, 16'h0000})) // Min negative Q16.16
                        psum_out <= {16'h8000, 16'h0000};   // Saturate to min negative  
                    else
                        psum_out <= new_accumulator[DATA_WIDTH-1:0];  // Use new value
                end
            end
        end
    end

endmodule