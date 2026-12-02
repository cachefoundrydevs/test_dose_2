`ifndef L1D_PREFETCH_UNIT_V
`define L1D_PREFETCH_UNIT_V
`default_nettype none
`include "l1d_defines.vh"
module l1d_prefetch_unit #(
    `L1D_PARAMS,
    parameter PF_HOLD_MAX = `L1D_PF_HOLD_MAX,
    parameter PF_PHYSICAL_ADDR_WIDTH     = 56,
    parameter PF_REGION_BYTES = 2048
) (
    clk, rst, pf_enable,
    train_valid, train_pc, train_addr, train_is_store, train_miss,
    train_pf_hit, train_no_train,
    evict_valid, evict_line_addr,
    pf_feedback_valid, pf_feedback_line_addr, pf_feedback_result,
    pf_req_ready, pf_req_valid, pf_req_line_addr, pf_req_unique
);
    `include "l1d_fields.vh"
    localparam BANKS = NUM_BANKS;
    localparam SMS_LINE_IN_REGION_WIDTH = $clog2(PF_REGION_BYTES / LINE_BYTES);
    localparam SMS_PATTERN_WIDTH = (1 << SMS_LINE_IN_REGION_WIDTH);
    input  wire                      clk;
    input  wire                      rst;
    input  wire                      pf_enable;
    input  wire [BANKS-1:0]             train_valid;
    input  wire [BANKS*PC_WIDTH-1:0]        train_pc;
    input  wire [BANKS*ADDR_WIDTH-1:0]      train_addr;
    input  wire [BANKS-1:0]             train_is_store;
    input  wire [BANKS-1:0]             train_miss;
    input  wire [BANKS-1:0]             train_pf_hit;
    input  wire [BANKS-1:0]             train_no_train;
    input  wire [BANKS-1:0]             evict_valid;
    input  wire [BANKS*LINE_ADDR_WIDTH-1:0] evict_line_addr;
    input  wire [BANKS-1:0]             pf_feedback_valid;
    input  wire [BANKS*LINE_ADDR_WIDTH-1:0] pf_feedback_line_addr;
    input  wire [BANKS*2-1:0]           pf_feedback_result;
    input  wire [BANKS-1:0]             pf_req_ready;
    output wire [BANKS-1:0]             pf_req_valid;
    output wire [BANKS*LINE_ADDR_WIDTH-1:0] pf_req_line_addr;
    output wire [BANKS-1:0]             pf_req_unique;
    wire                   stride_clear;
    wire                   stride_valid;
    wire [BANKS:0]            stride_valid_copies;
    wire [LINE_ADDR_WIDTH-1:0] stride_line_addr;
    wire [BANKS-1:0]          stride_bank_onehot;
    wire                   stride_unique;
    wire                   stream_valid;
    wire [BANKS:0]            stream_valid_copies;
    wire [LINE_ADDR_WIDTH-1:0] stream_line_addr;
    wire [LINE_ADDR_WIDTH-1:0] stream_scan_line_addr;
    wire [LINE_ADDR_WIDTH-1:0] stream_direct_line_addr;
    wire                   stream_pick_scan;
    wire [BANKS-1:0]          stream_bank_onehot;
    wire                   stream_unique;
    wire                   stream_held;
    wire                   sms_valid;
    wire                   sms_valid_copy;
    wire [LINE_ADDR_WIDTH-1:0] sms_line_addr;
    wire [LINE_ADDR_WIDTH-1:0] sms_scan_line_addr;
    wire [LINE_ADDR_WIDTH-1:0] sms_direct_line_addr;
    wire                   sms_pick_scan;
    wire [BANKS-1:0]          sms_bank_onehot;
    wire                   sms_held;
    wire                   load_valid;
    wire [PF_PHYSICAL_ADDR_WIDTH-OFFSET_WIDTH-SMS_LINE_IN_REGION_WIDTH-1:0] load_region;
    wire [SMS_LINE_IN_REGION_WIDTH-1:0]   load_trigger_line;
    wire [SMS_LINE_IN_REGION_WIDTH-1:0]   load_first_line;
    wire [BANKS-1:0]          load_first_bank_onehot;
    wire [SMS_LINE_IN_REGION_WIDTH-1:0]   load_second_line;
    wire [SMS_PATTERN_WIDTH-1:0]   load_rest_mask;
    wire                   feedback_unused;
    assign stride_clear = 1'b0;
    assign feedback_unused    = &{1'b0, pf_feedback_line_addr, pf_feedback_result};
    l1d_pf3_stride #(
        .BANKS         (BANKS),
        .PC_WIDTH       (PC_WIDTH),
        .ADDR_WIDTH     (ADDR_WIDTH),
        .PHYSICAL_ADDR_WIDTH       (PF_PHYSICAL_ADDR_WIDTH),
        .LINE_BYTES (LINE_BYTES)
    ) u_stride (
        .clk            (clk),
        .rst            (rst),
        .pf_enable      (pf_enable),
        .clear          (stride_clear),
        .train_valid    (train_valid),
        .train_no_train (train_no_train),
        .train_is_store (train_is_store),
        .train_pc       (train_pc),
        .train_addr     (train_addr),
        .candidate_valid     (stride_valid),
        .candidate_valid_copies  (stride_valid_copies),
        .candidate_line_addr      (stride_line_addr),
        .candidate_bank_onehot      (stride_bank_onehot),
        .candidate_unique    (stride_unique)
    );
    l1d_pf3_stream #(
        .BANKS         (BANKS),
        .ADDR_WIDTH     (ADDR_WIDTH),
        .PHYSICAL_ADDR_WIDTH       (PF_PHYSICAL_ADDR_WIDTH),
        .LINE_BYTES (LINE_BYTES)
    ) u_stream (
        .clk            (clk),
        .rst            (rst),
        .pf_enable      (pf_enable),
        .train_valid    (train_valid),
        .train_no_train (train_no_train),
        .train_addr     (train_addr),
        .train_is_store (train_is_store),
        .train_miss     (train_miss),
        .train_pf_hit   (train_pf_hit),
        .offer_held           (stream_held),
        .candidate_valid     (stream_valid),
        .candidate_valid_data  (stream_valid_copies),
        .candidate_line      (stream_line_addr),
        .candidate_line_scan   (stream_scan_line_addr),
        .candidate_line_direct (stream_direct_line_addr),
        .candidate_pick_scan   (stream_pick_scan),
        .candidate_bank      (stream_bank_onehot),
        .candidate_unique    (stream_unique)
    );
    l1d_pf3_sms_core #(
        .BANKS         (BANKS),
        .PC_WIDTH       (PC_WIDTH),
        .ADDR_WIDTH     (ADDR_WIDTH),
        .PHYSICAL_ADDR_WIDTH       (PF_PHYSICAL_ADDR_WIDTH),
        .LINE_BYTES (LINE_BYTES),
        .REGION_BYTES (PF_REGION_BYTES),
        .LINE_ADDR_WIDTH     (LINE_ADDR_WIDTH)
    ) u_sms_core (
        .clk             (clk),
        .rst             (rst),
        .pf_enable       (pf_enable),
        .train_valid     (train_valid),
        .train_no_train  (train_no_train),
        .train_pc        (train_pc),
        .train_addr      (train_addr),
        .evict_valid     (evict_valid),
        .evict_line_addr (evict_line_addr),
        .load_valid      (load_valid),
        .load_region     (load_region),
        .load_trigger_line       (load_trigger_line),
        .load_first_line      (load_first_line),
        .load_first_bank_onehot (load_first_bank_onehot),
        .load_second_line     (load_second_line),
        .load_rest_mask       (load_rest_mask)
    );
    l1d_pf3_sms_expand #(
        .BANKS           (BANKS),
        .LINE_ADDR_WIDTH       (LINE_ADDR_WIDTH),
        .REGION_NUMBER_WIDTH (PF_PHYSICAL_ADDR_WIDTH - OFFSET_WIDTH - SMS_LINE_IN_REGION_WIDTH),
        .LINE_IN_REGION_WIDTH        (SMS_LINE_IN_REGION_WIDTH)
    ) u_sms_expand (
        .clk             (clk),
        .rst             (rst),
        .pf_enable       (pf_enable),
        .load_valid      (load_valid),
        .load_region     (load_region),
        .load_trigger_line       (load_trigger_line),
        .load_first_line      (load_first_line),
        .load_first_bank_onehot (load_first_bank_onehot),
        .load_second_line     (load_second_line),
        .load_rest_mask       (load_rest_mask),
        .offer_held            (sms_held),
        .candidate_valid      (sms_valid),
        .candidate_line       (sms_line_addr),
        .candidate_bank       (sms_bank_onehot),
        .candidate_valid_data   (sms_valid_copy),
        .candidate_line_scan  (sms_scan_line_addr),
        .candidate_line_direct(sms_direct_line_addr),
        .candidate_pick_scan  (sms_pick_scan)
    );
    l1d_pf3_rank #(
        .BANKS       (BANKS),
        .LINE_ADDR_WIDTH   (LINE_ADDR_WIDTH),
        .HOLD_MAX (PF_HOLD_MAX)
    ) u_rank (
        .clk           (clk),
        .rst           (rst),
        .pf_enable     (pf_enable),
        .pf_req_ready  (pf_req_ready),
        .stride_valid       (stride_valid),
        .stride_valid_copies    (stride_valid_copies),
        .stride_line_addr        (stride_line_addr),
        .stride_bank_onehot        (stride_bank_onehot),
        .stride_unique      (stride_unique),
        .stream_valid       (stream_valid),
        .stream_valid_copies    (stream_valid_copies),
        .stream_line_addr        (stream_line_addr),
        .stream_scan_line_addr   (stream_scan_line_addr),
        .stream_direct_line_addr (stream_direct_line_addr),
        .stream_pick_scan   (stream_pick_scan),
        .stream_bank_onehot        (stream_bank_onehot),
        .stream_unique      (stream_unique),
        .sms_valid       (sms_valid),
        .sms_valid_copy    (sms_valid_copy),
        .sms_line_addr        (sms_line_addr),
        .sms_scan_line_addr   (sms_scan_line_addr),
        .sms_direct_line_addr (sms_direct_line_addr),
        .sms_pick_scan   (sms_pick_scan),
        .sms_bank_onehot        (sms_bank_onehot),
        .pf_feedback_valid      (pf_feedback_valid),
        .stream_held        (stream_held),
        .sms_held        (sms_held),
        .pf_req_valid  (pf_req_valid),
        .pf_req_line_addr   (pf_req_line_addr),
        .pf_req_unique (pf_req_unique)
    );
endmodule
`default_nettype wire
`endif
