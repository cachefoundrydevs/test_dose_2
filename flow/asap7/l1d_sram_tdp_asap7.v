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
    output wire [DATA_WIDTH-1:0] port_a_rd_data,
    input  wire              port_b_en,
    input  wire [NUM_COLUMNS-1:0] port_b_wr_en,
    input  wire [ROW_ADDR_WIDTH-1:0] port_b_addr,
    input  wire [DATA_WIDTH-1:0] port_b_wr_data,
    output wire [DATA_WIDTH-1:0] port_b_rd_data
);
    generate
        if (DEPTH == 64 && DATA_WIDTH == 576) begin : g_data
            l1d_macro_data_tdp u_macro (
                .clk(clk),
                .a_en(port_a_en), .a_we(|port_a_wr_en), .a_addr(port_a_addr), .a_wdata(port_a_wr_data), .a_rdata(port_a_rd_data),
                .b_en(port_b_en), .b_we(|port_b_wr_en), .b_addr(port_b_addr), .b_wdata(port_b_wr_data), .b_rdata(port_b_rd_data));
        end else if (DEPTH == 64 && DATA_WIDTH == 57) begin : g_tag
            l1d_macro_tag_tdp u_macro (
                .clk(clk),
                .a_en(port_a_en), .a_we(|port_a_wr_en), .a_addr(port_a_addr), .a_wdata(port_a_wr_data), .a_rdata(port_a_rd_data),
                .b_en(port_b_en), .b_we(|port_b_wr_en), .b_addr(port_b_addr), .b_wdata(port_b_wr_data), .b_rdata(port_b_rd_data));
        end else begin : g_unsupported
            l1d_sram_tdp_size_not_supported_by_asap7_flow u_err ();
        end
    endgenerate
endmodule
`default_nettype wire
