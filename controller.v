`timescale 1ns/1ps

module controller #(
    parameter M = 6,               // State dimension
    parameter N = 6,               // Same as M for square A matrix
    parameter P = 3,               // Input dimension  
    parameter DATA_WIDTH = 32,
    parameter ACC_WIDTH = 32
)(
    input  wire clk,
    input  wire rst, 
    input  wire start,
    input  wire load_done,
    input  wire compute_done, 
    input  wire out_valid,
    input  wire wr_done,
    
    output reg [2:0] state, 
    output reg load_en,
    output reg compute_en, 
    output reg out_en, 
    output reg wr_en,
    output reg post_en        // Enable post-processing (add + scale)
);

    // state encoding 
    localparam IDLE       = 3'b000; 
    localparam LOAD       = 3'b001; 
    localparam COMPUTE    = 3'b010;
    localparam POST       = 3'b011; 
    localparam MEM_UPDATE = 3'b100; 
    
    reg [2:0] next_state; 
    
    // Sequential: state register
    always @(posedge clk or posedge rst) begin
        if (rst) 
            state <= IDLE; 
        else 
            state <= next_state; 
    end       
    
    // Combinational: next-state logic
    always @(*) begin
        case (state)
            IDLE:       next_state = start ? LOAD : IDLE;
            LOAD:       next_state = load_done    ? COMPUTE    : LOAD;
            COMPUTE:    next_state = compute_done ? POST       : COMPUTE;
            POST:       next_state = out_valid    ? MEM_UPDATE : POST;
            MEM_UPDATE: next_state = wr_done      ? IDLE       : MEM_UPDATE;
            default:    next_state = IDLE;
        endcase
    end

    // Combinational: output logic (Moore style)
    always @(*) begin
        // Default all signals to 0
        load_en    = 0;
        compute_en = 0;
        out_en     = 0;
        wr_en      = 0;
        post_en    = 0;

        case (state)
            LOAD:       load_en    = 1;
            COMPUTE:    compute_en = 1;
            POST:       post_en    = 1;
            MEM_UPDATE: wr_en      = 1;
        endcase
    end

endmodule
