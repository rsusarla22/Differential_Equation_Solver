`timescale 1ns/1ps

module top_diff_eqn #(
    parameter M = 6,           // 6×6 
    parameter N = 6,           
    parameter P = 6,           
    parameter DATA_WIDTH = 32,
    parameter ACC_WIDTH = 32,
    parameter SHIFT_N = 4,     
    parameter ADDR_WIDTH = 7   
)(
    input  wire clk,
    input  wire rst,
    input  wire start,
    
    input  wire mmio_wr_en,
    input  wire [ADDR_WIDTH-1:0] mmio_addr,
    input  wire [DATA_WIDTH-1:0] mmio_wdata,
    
    output wire done,
    output wire [2:0] state_out
);

    // Address ranges per MMIO map
    localparam ADDR_U_BASE = 0;    
    localparam ADDR_X_BASE = 6;    
    localparam ADDR_B_BASE = 12;   
    localparam ADDR_A_BASE = 48;   

    // Control signals
    wire [2:0] state;
    wire load_en, compute_en, post_en, wr_en;
    wire load_done, compute_done, out_valid, wr_done;
    
    assign state_out = state;
    assign done = (state == 3'b000);

    // Controller FSM
    controller #(
        .M(M), .N(N), .P(P),
        .DATA_WIDTH(DATA_WIDTH),
        .ACC_WIDTH(ACC_WIDTH)
    ) u_controller (
        .clk(clk),
        .rst(rst),
        .start(start),
        .load_done(load_done),
        .compute_done(compute_done),
        .out_valid(out_valid),
        .wr_done(wr_done),
        .state(state),
        .load_en(load_en),
        .compute_en(compute_en),
        .post_en(post_en),
        .wr_en(wr_en)
    );

    // Memory interface signals
    wire ram_en_a, ram_en_b;
    wire ram_wr_en_a, ram_wr_en_b;
    wire [ADDR_WIDTH-1:0] ram_addr_a, ram_addr_b;
    wire [DATA_WIDTH-1:0] ram_data_in_a, ram_data_in_b;
    wire [DATA_WIDTH-1:0] ram_data_out_a, ram_data_out_b;


    // Memory read states  
    reg [3:0] read_state;
    reg [6:0] read_counter;
    localparam READ_IDLE = 4'd0, READ_A = 4'd1, READ_B = 4'd2, READ_X = 4'd3, READ_U = 4'd4, READ_DONE = 4'd5;
    
    // Storage for matrices and vectors
    reg [M*N*DATA_WIDTH-1:0] A_flat, B_flat;
    reg [N*DATA_WIDTH-1:0] X_flat, U_flat;
    reg data_loaded;
    
    wire [2:0] row_idx;  // Row index  
    wire [2:0] col_idx;  // Column index
    
    reg[2:0] prev_row_idx, prev_col_idx; 
    
    always @(posedge clk) begin
        prev_row_idx <= row_idx;
        prev_col_idx <= col_idx;
    end
    
    
    assign row_idx = read_counter % M;  // Row index  
    assign col_idx = read_counter / M;  // Column index
    
    // Memory read controller
    always @(posedge clk) begin
        if (rst) begin
            read_state <= READ_IDLE;
            read_counter <= 0;
            A_flat <= 0;
            B_flat <= 0;
            X_flat <= 0;
            U_flat <= 0;
            data_loaded <= 0;
        end
        else if (compute_en && !data_loaded) begin
            case (read_state)
                READ_IDLE: begin
                    read_state <= READ_A;
                    read_counter <= 0;
                end
                
                READ_A: begin
                    if (read_counter > 0) begin // Data available from previous cycle
                        // Load into row-major position:
                        A_flat[(prev_row_idx*N + prev_col_idx + 1)*DATA_WIDTH-1 -: DATA_WIDTH] <= ram_data_out_a;
                    end
                    
                    if (read_counter < M*N) begin
                        read_counter <= read_counter + 1;
                    end
                    else begin
                        read_state <= READ_B;
                        read_counter <= 0;
                    end
                end
                
                READ_B: begin
                    if (read_counter > 0) begin // Data available from previous cycle
                         B_flat[(prev_row_idx*N + prev_col_idx + 1)*DATA_WIDTH-1 -: DATA_WIDTH] <= ram_data_out_a;
                    end
                    
                    if (read_counter < M*N) begin
                        read_counter <= read_counter + 1;
                    end
                    else begin
                        read_state <= READ_X;
                        read_counter <= 0;
                    end
                end
                
                READ_X: begin
                    if (read_counter > 0) begin // Data available from previous cycle
                        X_flat[read_counter*DATA_WIDTH-1 -: DATA_WIDTH] <= ram_data_out_a;
                    end
                    
                    if (read_counter < N) begin
                        read_counter <= read_counter + 1;
                    end
                    else begin
                        read_state <= READ_U;
                        read_counter <= 0;
                    end
                end
                
                READ_U: begin
                    if (read_counter > 0) begin // Data available from previous cycle  
                        U_flat[read_counter*DATA_WIDTH-1 -: DATA_WIDTH] <= ram_data_out_a;
                    end
                    
                    if (read_counter < N) begin
                        read_counter <= read_counter + 1;
                    end
                    else begin
                        read_state <= READ_DONE;
                        data_loaded <= 1;
                    end
                end
                
                READ_DONE: begin
                    // Data loading complete
                end
                
                default: read_state <= READ_IDLE;
            endcase
        end
        else if (!compute_en) begin
            read_state <= READ_IDLE;
            read_counter <= 0;
            data_loaded <= 0;
        end
    end
    
    // Memory read address generation
    wire [ADDR_WIDTH-1:0] read_addr;
    assign read_addr = (read_state == READ_A) ? (ADDR_A_BASE + read_counter) :
                      (read_state == READ_B) ? (ADDR_B_BASE + read_counter) :
                      (read_state == READ_X) ? (ADDR_X_BASE + read_counter) :
                      (read_state == READ_U) ? (ADDR_U_BASE + read_counter) : 7'h0;


    // Systolic array for A*x
    wire [M*ACC_WIDTH-1:0] AX_result;
    wire AX_done;
    
    // Start signal when all data is loaded
    reg systolic_start;
    reg prev_data_loaded;
    always @(posedge clk) begin
        if (rst) begin
            prev_data_loaded <= 0;
            systolic_start <= 0;
        end else begin
            prev_data_loaded <= data_loaded;
            systolic_start <= data_loaded && !prev_data_loaded;
        end
    end
    
    systolic_mv #(
        .M(M), .N(N),
        .DATA_WIDTH(DATA_WIDTH),
        .ACC_WIDTH(ACC_WIDTH)
    ) u_systolic_AX (
        .clk(clk),
        .rst(rst),
        .start(systolic_start),        
        .clear(systolic_start),
        .A_flat(A_flat),
        .X_flat(X_flat),
        .Y_flat(AX_result),
        .done(AX_done)
    );
    
    
    // Systolic array for B*u  
    wire [M*ACC_WIDTH-1:0] BU_result;
    wire BU_done;
    
    systolic_mv #(
        .M(M), .N(N),
        .DATA_WIDTH(DATA_WIDTH),
        .ACC_WIDTH(ACC_WIDTH)
    ) u_systolic_BU (
        .clk(clk),
        .rst(rst),
        .start(systolic_start),        
        .clear(systolic_start),
        .A_flat(B_flat),
        .X_flat(U_flat),
        .Y_flat(BU_result),
        .done(BU_done)
    );
   
    assign compute_done = AX_done && BU_done;
    

    // Element-wise addition: A*x + B*u
    wire [DATA_WIDTH-1:0] sum_result;
    reg [2:0] add_index; 
    reg add_valid;
    
    always @(posedge clk) begin
        if (rst) begin
            add_index <= 0;
        end
        else if (post_en) begin
            if (add_index < M) begin
                add_index <= add_index + 1;
            end
        end
        else begin
            add_index <= 0;
        end
    end
    
    // add_valid combinational based on current add_index
    always @(*) begin
        add_valid = post_en && (add_index < M);
    end
    
    // Extract current elements and add them
    wire [ACC_WIDTH-1:0] ax_element = AX_result[(add_index+1)*ACC_WIDTH-1 -: ACC_WIDTH];
    wire [ACC_WIDTH-1:0] bu_element = BU_result[(add_index+1)*ACC_WIDTH-1 -: ACC_WIDTH];
    
    assign sum_result = ax_element + bu_element;
   
   
    // Time scaling (using barrel shifter)
    wire [DATA_WIDTH-1:0] scaled_result;
    wire scale_valid;
    
    barrel_shifter_pipeline #(
        .DATA_WIDTH(DATA_WIDTH),
        .SHIFT_N(SHIFT_N)
    ) u_scaler (
        .clk(clk),
        .rst(rst),
        .enable(add_valid),
        .data_in(sum_result),
        .data_out(scaled_result),
        .data_valid(scale_valid)
    );

    // Post-processing completion detection
    reg post_complete;
    always @(posedge clk) begin
        if (rst) begin
            post_complete <= 0;
        end
        else if (post_en && add_index == M && scale_valid) begin
            post_complete <= 1;  // All M elements processed and last result scaled
        end
        else if (!post_en) begin
            post_complete <= 0;
        end
    end
    
    assign out_valid = post_complete;


    // Write-back logic
    reg [2:0] write_addr;      
    reg write_busy;
    reg [M*DATA_WIDTH-1:0] scaled_results;  // Store all scaled results
    reg [2:0] result_count;   

    // Capture scaled results during POST stage
    always @(posedge clk) begin
        if (rst) begin
            scaled_results <= 0;
            result_count <= 0;
        end
        else if (post_en && scale_valid) begin
            scaled_results[(result_count+1)*DATA_WIDTH-1 -: DATA_WIDTH] <= scaled_result;
            result_count <= result_count + 1;
        end
        else if (!post_en) begin
            result_count <= 0;
        end
    end

    // Write-back logic - writes one result per cycle
    always @(posedge clk) begin
        if (rst) begin
            write_addr <= 0;
            write_busy <= 0;
        end
        else if (wr_en && !write_busy) begin
            write_busy <= 1;
            write_addr <= 0;
        end
        else if (write_busy) begin  // No longer waits for scale_valid
            write_addr <= write_addr + 1;
            if (write_addr == M-1) begin
                write_busy <= 0;
            end
        end
        else if (!wr_en) begin
            write_busy <= 0;
            write_addr <= 0;
        end
    end

    assign wr_done = write_busy && (write_addr == M-1);  // No scale_valid dependency
    assign load_done = 1'b1;

    // Memory connections
    assign ram_en_a = mmio_wr_en || (compute_en && !data_loaded) || wr_en;
    assign ram_en_b = 1'b0;
    assign ram_wr_en_a = mmio_wr_en || wr_en;
    assign ram_wr_en_b = 1'b0;
    
    // Priority-based address assignment: MMIO > WR > READ
    assign ram_addr_a = mmio_wr_en ? mmio_addr : 
                       (wr_en ? (ADDR_X_BASE + write_addr) :
                       ((compute_en && !data_loaded) ? read_addr : 7'h0));
                       
    assign ram_addr_b = 7'h0;
    
    assign ram_data_in_a = mmio_wr_en ? mmio_wdata : 
                          (wr_en ? scaled_results[(write_addr+1)*DATA_WIDTH-1 -: DATA_WIDTH] : 32'h0);
    assign ram_data_in_b = 32'h0;

    // Dual-port RAM
    matrix_ram #(
        .DATA_WIDTH(DATA_WIDTH),
        .ADDR_WIDTH(ADDR_WIDTH),
        .RAM_DEPTH(1 << ADDR_WIDTH)
    ) u_ram (
        .clk(clk),
        .en_a(ram_en_a),
        .en_b(ram_en_b),
        .wr_en_a(ram_wr_en_a),
        .wr_en_b(ram_wr_en_b),
        .addr_a(ram_addr_a),
        .addr_b(ram_addr_b),
        .data_in_a(ram_data_in_a),
        .data_in_b(ram_data_in_b),
        .data_out_a(ram_data_out_a),
        .data_out_b(ram_data_out_b)
    );

endmodule