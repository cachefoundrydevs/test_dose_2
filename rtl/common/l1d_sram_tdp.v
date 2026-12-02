`default_nettype none
module l1d_sram_tdp #(
    parameter DEPTH  = 64,
    parameter COLUMN_WIDTH  = 8,
    parameter NUM_COLUMNS = 64,
    parameter DATA_WIDTH = COLUMN_WIDTH * NUM_COLUMNS,
    parameter ROW_ADDR_WIDTH = (DEPTH > 1) ? $clog2(DEPTH) : 1
) (
    input  wire              clk,
    input  wire              port_a_en,
    input  wire [NUM_COLUMNS-1:0] port_a_wr_en,
    input  wire [ROW_ADDR_WIDTH-1:0] port_a_addr,
    input  wire [DATA_WIDTH-1:0] port_a_wr_data,
    output reg  [DATA_WIDTH-1:0] port_a_rd_data,
    input  wire              port_b_en,
    input  wire [NUM_COLUMNS-1:0] port_b_wr_en,
    input  wire [ROW_ADDR_WIDTH-1:0] port_b_addr,
    input  wire [DATA_WIDTH-1:0] port_b_wr_data,
    output reg  [DATA_WIDTH-1:0] port_b_rd_data
);
    reg [DATA_WIDTH-1:0] memory [0:DEPTH-1];
    integer row_idx, column_idx;
    initial begin
        for (row_idx = 0; row_idx < DEPTH; row_idx = row_idx + 1)
            memory[row_idx] = {DATA_WIDTH{1'b0}};
        port_a_rd_data = {DATA_WIDTH{1'b0}};
        port_b_rd_data = {DATA_WIDTH{1'b0}};
    end
    always @(posedge clk) begin
        if (port_a_en) begin
            for (column_idx = 0; column_idx < NUM_COLUMNS; column_idx = column_idx + 1)
                if (port_a_wr_en[column_idx]) memory[port_a_addr][column_idx*COLUMN_WIDTH +: COLUMN_WIDTH] <= port_a_wr_data[column_idx*COLUMN_WIDTH +: COLUMN_WIDTH];
            port_a_rd_data <= memory[port_a_addr];
        end
        if (port_b_en) begin
            for (column_idx = 0; column_idx < NUM_COLUMNS; column_idx = column_idx + 1)
                if (port_b_wr_en[column_idx]) memory[port_b_addr][column_idx*COLUMN_WIDTH +: COLUMN_WIDTH] <= port_b_wr_data[column_idx*COLUMN_WIDTH +: COLUMN_WIDTH];
            port_b_rd_data <= memory[port_b_addr];
        end
    end
`ifdef L1D_DEBUG
    always @(posedge clk)
        if (port_a_en && port_b_en && (port_a_addr == port_b_addr) && ((|port_a_wr_en) || (|port_b_wr_en)))
            $display("[%0t] L1D TDP %m same address on both ports with a write (port A reads old data)", $time);
`endif
endmodule
`default_nettype wire
