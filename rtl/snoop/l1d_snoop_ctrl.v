`default_nettype none
`include "l1d_defines.vh"
module l1d_snoop_ctrl #(`L1D_PARAMS) (
    clk, rst,
    snoop_request_valid, snoop_request_ready, snoop_request_addr, snoop_request_invalidate,
    bank_snoop_valid, bank_snoop_line_addr, bank_snoop_invalidate, bank_snoop_ready,
    bank_snoop_response_valid, bank_snoop_response_packet, bank_snoop_response_fifo_free,
    snoop_response_valid, snoop_response_ready, snoop_response_addr, snoop_response_present, snoop_response_dirty, snoop_response_data
);
    `include "l1d_encodings.vh"
    `include "l1d_fields.vh"
    localparam BANKS = NUM_BANKS;
    localparam [OFFSET_WIDTH-1:0] ZERO_OFFSET = {OFFSET_WIDTH{1'b0}};
    input  wire                     clk;
    input  wire                     rst;
    input  wire                     snoop_request_valid;
    output wire                     snoop_request_ready;
    input  wire [ADDR_WIDTH-1:0]        snoop_request_addr;
    input  wire                     snoop_request_invalidate;
    output wire [BANKS-1:0]            bank_snoop_valid;
    output wire [LINE_ADDR_WIDTH-1:0]   bank_snoop_line_addr;
    output wire                     bank_snoop_invalidate;
    input  wire [BANKS-1:0]            bank_snoop_ready;
    input  wire [BANKS-1:0]            bank_snoop_response_valid;
    input  wire [BANKS*SNP_RSP_WIDTH-1:0]     bank_snoop_response_packet;
    output wire [BANKS*SNP_RSP_FREE_CNT_WIDTH-1:0] bank_snoop_response_fifo_free;
    output reg                      snoop_response_valid;
    input  wire                     snoop_response_ready;
    output wire [ADDR_WIDTH-1:0]        snoop_response_addr;
    output wire                     snoop_response_present;
    output wire                     snoop_response_dirty;
    output wire [LINE_WIDTH-1:0]        snoop_response_data;
    wire [BANK_WIDTH-1:0] request_bank_idx = snoop_request_addr[BANK_LSB +: BANK_WIDTH];
    wire              snoop_enabled     = (HAS_SNOOP != 0);
    genvar bank_idx;
    generate
        for (bank_idx = 0; bank_idx < BANKS; bank_idx = bank_idx + 1) begin : g_bank_route
            assign bank_snoop_valid[bank_idx] = snoop_enabled && snoop_request_valid && (request_bank_idx == bank_idx);
        end
    endgenerate
    assign bank_snoop_line_addr = snoop_request_addr[OFFSET_WIDTH +: LINE_ADDR_WIDTH];
    assign bank_snoop_invalidate  = snoop_request_invalidate;
    assign snoop_request_ready   = snoop_enabled && bank_snoop_ready[request_bank_idx];
    localparam ANSWER_FIFO_DEPTH = (SNP_RSP_FIFO_DEPTH < 2) ? 2 : SNP_RSP_FIFO_DEPTH;
    wire [BANKS-1:0]        answer_fifo_empty;
    wire [BANKS*SNP_RSP_WIDTH-1:0] answer_fifo_front;
    wire [BANKS-1:0]        answer_fifo_pop;
    wire                 output_load = !snoop_response_valid || snoop_response_ready;
    wire [BANKS-1:0]     answer_gnt_onehot;
    wire [BANK_WIDTH-1:0] answer_gnt_idx;
    wire              answer_waiting;
    l1d_arb_rr #(.REQUESTERS(BANKS), .IDX_WIDTH(BANK_WIDTH)) u_answer_arb_rr (
        .clk          (clk),
        .rst          (rst),
        .request_bits (~answer_fifo_empty),
        .grant_taken  (output_load),
        .grant_onehot (answer_gnt_onehot),
        .grant_index  (answer_gnt_idx),
        .any_request  (answer_waiting)
    );
    generate
        for (bank_idx = 0; bank_idx < BANKS; bank_idx = bank_idx + 1) begin : g_answer_fifo
            l1d_fifo #(.WIDTH(SNP_RSP_WIDTH), .DEPTH(ANSWER_FIFO_DEPTH), .CNT_WIDTH(SNP_RSP_FREE_CNT_WIDTH), .POP_LAST(1)) u_answer_fifo (
                .clk        (clk),
                .rst        (rst),
                .push       (bank_snoop_response_valid[bank_idx]),
                .push_data  (bank_snoop_response_packet[bank_idx*SNP_RSP_WIDTH +: SNP_RSP_WIDTH]),
                .pop        (answer_fifo_pop[bank_idx]),
                .front_data (answer_fifo_front[bank_idx*SNP_RSP_WIDTH +: SNP_RSP_WIDTH]),
                .empty      (answer_fifo_empty[bank_idx]),
                .full       (),
                .used_slots (),
                .free_slots (bank_snoop_response_fifo_free[bank_idx*SNP_RSP_FREE_CNT_WIDTH +: SNP_RSP_FREE_CNT_WIDTH])
            );
            assign answer_fifo_pop[bank_idx] = output_load && answer_gnt_onehot[bank_idx];
        end
    endgenerate
    reg [SNP_RSP_WIDTH-1:0] granted_answer_packet;
    integer answer_bank_idx;
    always @* begin
        granted_answer_packet = {SNP_RSP_WIDTH{1'b0}};
        for (answer_bank_idx = 0; answer_bank_idx < BANKS; answer_bank_idx = answer_bank_idx + 1)
            granted_answer_packet = granted_answer_packet | ({SNP_RSP_WIDTH{answer_gnt_onehot[answer_bank_idx]}} & answer_fifo_front[answer_bank_idx*SNP_RSP_WIDTH +: SNP_RSP_WIDTH]);
    end
    reg [SNP_RSP_WIDTH-1:0] answer_packet_q;
    always @(posedge clk) begin
        if (rst) begin
            snoop_response_valid <= 1'b0;
            answer_packet_q    <= {SNP_RSP_WIDTH{1'b0}};
        end else if (output_load) begin
            snoop_response_valid <= answer_waiting;
            if (answer_waiting)
                answer_packet_q <= granted_answer_packet;
        end
    end
    assign snoop_response_addr    = {answer_packet_q[SNP_RSP_LINE_ADDR_LSB +: LINE_ADDR_WIDTH], ZERO_OFFSET};
    assign snoop_response_present = answer_packet_q[SNP_RSP_PRESENT_BIT];
    assign snoop_response_dirty   = answer_packet_q[SNP_RSP_DIRTY_BIT];
    assign snoop_response_data    = answer_packet_q[SNP_RSP_DATA_LSB +: LINE_WIDTH];
`ifdef L1D_DEBUG
    always @(posedge clk) begin
        if (!rst) begin
            if (snoop_request_valid && snoop_request_ready)
                $display("[%0t] L1D SNPC snoop %s addr=%h -> bank %0d", $time,
                         snoop_request_invalidate ? "INV " : "READ", snoop_request_addr, request_bank_idx);
            if (snoop_response_valid && snoop_response_ready)
                $display("[%0t] L1D SNPC answer addr=%h present=%b dirty=%b", $time,
                         snoop_response_addr, snoop_response_present, snoop_response_dirty);
        end
    end
`endif
endmodule
`default_nettype wire
