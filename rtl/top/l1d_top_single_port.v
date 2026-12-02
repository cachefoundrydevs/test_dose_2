`default_nettype none
`include "l1d_defines.vh"
module l1d_top_single_port #(
    parameter ADDR_WIDTH           = `L1D_ADDR_W,
    parameter LINE_BYTES       = `L1D_LINE_BYTES,
    parameter NUM_BANKS        = `L1D_NUM_BANKS,
    parameter SETS             = `L1D_SETS,
    parameter WAYS             = `L1D_WAYS,
    parameter WRITE_DATA_WIDTH = `L1D_WRITE_DATA_WIDTH,
    parameter ACCESS_SIZE_WIDTH    = `L1D_MEM_SIZE_BITS,
    parameter MASTER_ID_WIDTH   = `L1D_MASTER_ID_BITS,
    parameter ROB_IDX_WIDTH         = `L1D_IDX_BITS,
    parameter INPUT_QUEUE_DEPTH        = (1 << ROB_IDX_WIDTH),
    parameter HAS_INPUT_QUEUE  = 1,
    parameter PORT_QUEUE_DEPTH = `L1D_PORT_QUEUE_DEPTH,
    parameter LSU_BUF_DEPTH    = `L1D_LSU_BUF_DEPTH,
    parameter TRACKER_ENTRIES      = `L1D_TRK_ENTRIES,
    parameter TRACKER_REFILL_RESERVED   = `L1D_TRK_REFILL_RSV,
    parameter MSHR_ENTRIES     = `L1D_MSHR_ENTRIES,
    parameter MSHR_NC_ENTRIES  = `L1D_MSHR_NC_ENTRIES,
    parameter VC_SLOTS         = `L1D_VC_SLOTS,
    parameter RSP_FIFO_DEPTH  = `L1D_RESP_FIFO_DEPTH,
    parameter REFILL_SKIP_CYCLES      = `L1D_REFILL_SKIP,
    parameter SNP_BUF_DEPTH    = `L1D_SNP_BUF_DEPTH,
    parameter SNP_RSP_FIFO_DEPTH   = `L1D_SNP_RESP_DEPTH,
    parameter PF_FIFO_DEPTH    = `L1D_PF_FIFO_DEPTH,
    parameter REFILL_SNP_LOSS_MAX       = `L1D_SNP_STARVE,
    parameter AMO_LOCK_TIMEOUT     = `L1D_LOCK_TIMEOUT,
    parameter RESERVATION_CLEAR_ON_EVICT = `L1D_RSV_CLR_ON_EVICT,
    parameter HAS_SNOOP        = `L1D_HAS_SNOOP,
    parameter HAS_AMO          = `L1D_HAS_AMO,
    parameter AXI_DATA_WIDTH       = `L1D_AXI_DATA_W,
    parameter AXI_ADDR_WIDTH       = `L1D_AXI_ADDR_W,
    parameter L2_ADDR_WIDTH        = 56,
    parameter L2_MASTER_ID_WIDTH         = 2,
    parameter L2_ID_WIDTH         = 6,
    parameter L2_MASTER_ID     = 0,
    parameter L2_PACKET_WIDTH         = 1 + L2_ADDR_WIDTH + 1 + L2_MASTER_ID_WIDTH + L2_ID_WIDTH + 1 + LINE_BYTES + LINE_BYTES*8,
    parameter LSU_PORTS        = `L1D_LSU_PORTS,
    parameter HAS_MISS         = `L1D_HAS_MISS,
    parameter HAS_VC           = `L1D_HAS_VC,
    parameter HAS_NC           = `L1D_HAS_NC,
    parameter HAS_VPU          = 0,
    parameter PC_WIDTH             = `L1D_PC_W,
    parameter TRACKER_ALLOCATE_MAX    = `L1D_TRK_ALLOC_MAX,
    parameter PF_MSHR_MAX      = `L1D_PF_MSHR_MAX,
    parameter HAS_ECC          = `L1D_HAS_ECC,
    parameter HAS_PF           = `L1D_HAS_PF
) (
    input  wire                         clk,
    input  wire                         rst,
    input  wire                         flush_request,
    input  wire                         clean_request,
    output wire                         flush_complete,
    output wire                         clean_complete,
    input  wire                         cpu_request_valid,
    input  wire                         cpu_request_cacheable,
    input  wire                         cpu_request_is_write,
    input  wire [ACCESS_SIZE_WIDTH-1:0]     cpu_request_size,
    input  wire [MASTER_ID_WIDTH-1:0]    cpu_request_master_id,
    input  wire [ROB_IDX_WIDTH-1:0]          cpu_request_rob_index,
    input  wire [ADDR_WIDTH-1:0]            cpu_request_addr,
    input  wire [WRITE_DATA_WIDTH-1:0]  cpu_request_store_data,
    input  wire                         cpu_request_is_atomic,
    input  wire                         cpu_request_atomic_is_amo,
    input  wire [3:0]                   cpu_request_amo_operation,
    output wire                         input_queue_full,
    input  wire                         lsu_response_read_enable,
    output wire                         lsu_response_valid,
    output wire                         lsu_response_is_write_ack,
    output wire [ACCESS_SIZE_WIDTH-1:0]     lsu_response_size,
    output wire [MASTER_ID_WIDTH-1:0]    lsu_response_master_id,
    output wire [ROB_IDX_WIDTH-1:0]          lsu_response_rob_index,
    output wire [WRITE_DATA_WIDTH-1:0]  lsu_response_data,
    input  wire                         snoop_request_valid,
    output wire                         snoop_request_ready,
    input  wire [ADDR_WIDTH-1:0]            snoop_request_addr,
    input  wire                         snoop_request_invalidate,
    output wire                         snoop_response_valid,
    input  wire                         snoop_response_ready,
    output wire [ADDR_WIDTH-1:0]            snoop_response_addr,
    output wire                         snoop_response_present,
    output wire                         snoop_response_dirty,
    output wire [LINE_BYTES*8-1:0]      snoop_response_data,
    output wire                         l2_error_sticky,
    output wire                         amo_lock_timeout_sticky,
    output wire                         ecc_correctable_pulse,
    output wire                         ecc_uncorrectable_sticky,
    output wire                         l2_req_valid,
    input  wire                         l2_req_ready,
    output wire [L2_PACKET_WIDTH-1:0]          l2_req_packet,
    input  wire                         l2_rsp_valid,
    output wire                         l2_rsp_ready,
    input  wire [L2_PACKET_WIDTH-1:0]          l2_rsp_packet,
    input  wire                         l2_rsp_err
);
    localparam QUEUE_DATA_LSB      = 0;
    localparam QUEUE_ADDR_LSB      = QUEUE_DATA_LSB + WRITE_DATA_WIDTH;
    localparam QUEUE_ROB_INDEX_LSB       = QUEUE_ADDR_LSB + ADDR_WIDTH;
    localparam QUEUE_MASTER_ID_LSB    = QUEUE_ROB_INDEX_LSB + ROB_IDX_WIDTH;
    localparam QUEUE_SIZE_LSB      = QUEUE_MASTER_ID_LSB + MASTER_ID_WIDTH;
    localparam QUEUE_CACHEABLE_BIT = QUEUE_SIZE_LSB + ACCESS_SIZE_WIDTH;
    localparam QUEUE_IS_WRITE_BIT     = QUEUE_CACHEABLE_BIT + 1;
    localparam QUEUE_AMO_OPERATION_LSB    = QUEUE_IS_WRITE_BIT + 1;
    localparam QUEUE_IS_AMO_BIT       = QUEUE_AMO_OPERATION_LSB + 4;
    localparam QUEUE_IS_ATOMIC_BIT    = QUEUE_IS_AMO_BIT + 1;
    localparam QUEUE_STORE_PORT_BIT = QUEUE_IS_ATOMIC_BIT + 1;
    wire pin_goes_to_store_port = cpu_request_is_write || (cpu_request_is_atomic && cpu_request_atomic_is_amo);
    wire [QUEUE_STORE_PORT_BIT:0] pin_request = {pin_goes_to_store_port, cpu_request_is_atomic, cpu_request_atomic_is_amo,
                                           cpu_request_amo_operation, cpu_request_is_write, cpu_request_cacheable,
                                           cpu_request_size, cpu_request_master_id, cpu_request_rob_index,
                                           cpu_request_addr, cpu_request_store_data};
    wire load_port_stop;
    wire store_port_stop;
    wire                    issue_valid;
    wire [QUEUE_STORE_PORT_BIT:0] issue_request;
    generate
        if (HAS_INPUT_QUEUE != 0) begin : g_input_queue
            wire                    queue_empty;
            wire                    queue_full;
            wire [QUEUE_STORE_PORT_BIT:0] queue_front;
            wire                    queue_push;
            wire                    queue_pop;
            wire                    candidate_valid   = !queue_empty || cpu_request_valid;
            wire [QUEUE_STORE_PORT_BIT:0] candidate_request = queue_empty ? pin_request : queue_front;
            wire                    candidate_port_stopped = candidate_request[QUEUE_STORE_PORT_BIT] ? store_port_stop : load_port_stop;
            assign issue_valid   = candidate_valid && !candidate_port_stopped;
            assign issue_request = candidate_request;
            assign queue_pop     = !queue_empty && !candidate_port_stopped;
            assign queue_push    = cpu_request_valid && !(queue_empty && !candidate_port_stopped);
            l1d_fifo #(.WIDTH(QUEUE_STORE_PORT_BIT + 1), .DEPTH(INPUT_QUEUE_DEPTH)) u_input_queue (
                .clk        (clk),
                .rst        (rst),
                .push       (queue_push),
                .push_data  (pin_request),
                .pop        (queue_pop),
                .front_data (queue_front),
                .empty      (queue_empty),
                .full       (queue_full),
                .used_slots (),
                .free_slots ()
            );
            assign input_queue_full = queue_full;
`ifndef SYNTHESIS
            always @(posedge clk)
                if (!rst && cpu_request_valid && queue_full)
                    $display("[%0t] L1D SINGLE PORT  ERROR request idx %0d lost: input queue full (more than %0d requests in flight)",
                             $time, cpu_request_rob_index, INPUT_QUEUE_DEPTH);
`endif
        end else begin : g_no_input_queue
            assign issue_valid      = cpu_request_valid;
            assign issue_request    = pin_request;
            assign input_queue_full = load_port_stop || store_port_stop;
`ifndef SYNTHESIS
            always @(posedge clk)
                if (!rst && cpu_request_valid && (pin_goes_to_store_port ? store_port_stop : load_port_stop))
                    $display("[%0t] L1D SINGLE PORT  ERROR request idx %0d sent while its port is stopped (HAS_INPUT_QUEUE = 0)",
                             $time, cpu_request_rob_index);
`endif
        end
    endgenerate
    wire                        issue_to_store_port = issue_request[QUEUE_STORE_PORT_BIT];
    wire                        issue_is_atomic     = issue_request[QUEUE_IS_ATOMIC_BIT];
    wire                        issue_is_amo        = issue_request[QUEUE_IS_AMO_BIT];
    wire [3:0]                  issue_amo_operation        = issue_request[QUEUE_AMO_OPERATION_LSB +: 4];
    wire                        issue_cacheable     = issue_request[QUEUE_CACHEABLE_BIT];
    wire [ACCESS_SIZE_WIDTH-1:0]    issue_size          = issue_request[QUEUE_SIZE_LSB +: ACCESS_SIZE_WIDTH];
    wire [MASTER_ID_WIDTH-1:0]   issue_master_id     = issue_request[QUEUE_MASTER_ID_LSB +: MASTER_ID_WIDTH];
    wire [ROB_IDX_WIDTH-1:0]         issue_rob_index     = issue_request[QUEUE_ROB_INDEX_LSB +: ROB_IDX_WIDTH];
    wire [ADDR_WIDTH-1:0]           issue_addr          = issue_request[QUEUE_ADDR_LSB +: ADDR_WIDTH];
    wire [WRITE_DATA_WIDTH-1:0] issue_data          = issue_request[QUEUE_DATA_LSB +: WRITE_DATA_WIDTH];
    wire load_port_valid  = issue_valid && !issue_to_store_port;
    wire store_port_valid = issue_valid &&  issue_to_store_port;
    wire                        load_answer_valid;
    wire [ACCESS_SIZE_WIDTH-1:0]    load_answer_size;
    wire [MASTER_ID_WIDTH-1:0]   load_answer_master_id;
    wire [ROB_IDX_WIDTH-1:0]         load_answer_rob_index;
    wire [WRITE_DATA_WIDTH-1:0] load_answer_data;
    wire                        store_answer_valid;
    wire                        store_answer_is_write_ack;
    wire [ACCESS_SIZE_WIDTH-1:0]    store_answer_size;
    wire [MASTER_ID_WIDTH-1:0]   store_answer_master_id;
    wire [ROB_IDX_WIDTH-1:0]         store_answer_rob_index;
    wire [WRITE_DATA_WIDTH-1:0] store_answer_data;
    reg  store_turn_q;
    reg  shown_held_q;
    reg  shown_is_store_q;
    wire show_store = shown_held_q ? shown_is_store_q
                                   : (store_answer_valid && (!load_answer_valid || store_turn_q));
    assign lsu_response_valid        = show_store ? store_answer_valid        : load_answer_valid;
    assign lsu_response_is_write_ack = show_store ? store_answer_is_write_ack : 1'b0;
    assign lsu_response_size         = show_store ? store_answer_size         : load_answer_size;
    assign lsu_response_master_id    = show_store ? store_answer_master_id    : load_answer_master_id;
    assign lsu_response_rob_index    = show_store ? store_answer_rob_index    : load_answer_rob_index;
    assign lsu_response_data         = show_store ? store_answer_data         : load_answer_data;
    wire answer_taken      = lsu_response_valid && lsu_response_read_enable;
    wire take_load_answer  = answer_taken && !show_store;
    wire take_store_answer = answer_taken &&  show_store;
    always @(posedge clk) begin
        if (rst) begin
            store_turn_q     <= 1'b0;
            shown_held_q     <= 1'b0;
            shown_is_store_q <= 1'b0;
        end else begin
            if (answer_taken)
                store_turn_q <= !show_store;
            shown_held_q     <= lsu_response_valid && !lsu_response_read_enable;
            shown_is_store_q <= show_store;
        end
    end
`ifndef SYNTHESIS
    initial if (LSU_PORTS != 4)
        $display("L1D SINGLE PORT  ERROR LSU_PORTS = %0d: l1d_top has the named ports _0 .. _3 and needs 4", LSU_PORTS);
`endif
    wire [PC_WIDTH-1:0] pc_zero;
    wire            prefetch_on;
    assign pc_zero     = {PC_WIDTH{1'b0}};
    assign prefetch_on = 1'b1;
    l1d_top #(
        .ADDR_WIDTH(ADDR_WIDTH), .LINE_BYTES(LINE_BYTES), .NUM_BANKS(NUM_BANKS), .SETS(SETS), .WAYS(WAYS),
        .WRITE_DATA_WIDTH(WRITE_DATA_WIDTH), .ACCESS_SIZE_WIDTH(ACCESS_SIZE_WIDTH), .MASTER_ID_WIDTH(MASTER_ID_WIDTH),
        .ROB_IDX_WIDTH(ROB_IDX_WIDTH), .PORT_QUEUE_DEPTH(PORT_QUEUE_DEPTH), .LSU_BUF_DEPTH(LSU_BUF_DEPTH), .TRACKER_ENTRIES(TRACKER_ENTRIES),
        .TRACKER_REFILL_RESERVED(TRACKER_REFILL_RESERVED), .MSHR_ENTRIES(MSHR_ENTRIES), .MSHR_NC_ENTRIES(MSHR_NC_ENTRIES),
        .VC_SLOTS(VC_SLOTS), .RSP_FIFO_DEPTH(RSP_FIFO_DEPTH), .REFILL_SKIP_CYCLES(REFILL_SKIP_CYCLES),
        .SNP_BUF_DEPTH(SNP_BUF_DEPTH), .SNP_RSP_FIFO_DEPTH(SNP_RSP_FIFO_DEPTH), .PF_FIFO_DEPTH(PF_FIFO_DEPTH),
        .REFILL_SNP_LOSS_MAX(REFILL_SNP_LOSS_MAX), .AMO_LOCK_TIMEOUT(AMO_LOCK_TIMEOUT), .RESERVATION_CLEAR_ON_EVICT(RESERVATION_CLEAR_ON_EVICT),
        .HAS_SNOOP(HAS_SNOOP), .HAS_AMO(HAS_AMO), .AXI_DATA_WIDTH(AXI_DATA_WIDTH), .AXI_ADDR_WIDTH(AXI_ADDR_WIDTH),
        .L2_ADDR_WIDTH(L2_ADDR_WIDTH), .L2_MASTER_ID_WIDTH(L2_MASTER_ID_WIDTH), .L2_ID_WIDTH(L2_ID_WIDTH), .L2_MASTER_ID(L2_MASTER_ID),
        .LSU_PORTS(LSU_PORTS), .HAS_MISS(HAS_MISS), .HAS_VC(HAS_VC), .HAS_NC(HAS_NC), .HAS_VPU(HAS_VPU),
        .PC_WIDTH(PC_WIDTH), .TRACKER_ALLOCATE_MAX(TRACKER_ALLOCATE_MAX), .PF_MSHR_MAX(PF_MSHR_MAX), .HAS_ECC(HAS_ECC), .HAS_PF(HAS_PF)
    ) u_dcache (
        .clk(clk), .rst(rst),
        .flush_request(flush_request), .clean_request(clean_request), .flush_complete(flush_complete), .clean_complete(clean_complete),
        .cpu_request_pc_0(pc_zero), .cpu_request_pc_1(pc_zero), .cpu_request_pc_2(pc_zero), .pf_enable(prefetch_on),
        .ecc_correctable_pulse(ecc_correctable_pulse), .ecc_uncorrectable_sticky(ecc_uncorrectable_sticky),
        .cpu_request_valid_0          (load_port_valid),
        .cpu_request_cacheable_0          (issue_cacheable),
        .cpu_request_size_0       (issue_size),
        .cpu_request_master_id_0 (issue_master_id),
        .cpu_request_rob_index_0       (issue_rob_index),
        .cpu_request_addr_0        (issue_addr),
        .cpu_request_is_lr_0          (issue_is_atomic),
        .cpu_request_stop_0               (load_port_stop),
        .cpu_request_valid_1          (1'b0),
        .cpu_request_cacheable_1          (1'b1),
        .cpu_request_size_1       ({ACCESS_SIZE_WIDTH{1'b0}}),
        .cpu_request_master_id_1 ({MASTER_ID_WIDTH{1'b0}}),
        .cpu_request_rob_index_1       ({ROB_IDX_WIDTH{1'b0}}),
        .cpu_request_addr_1        ({ADDR_WIDTH{1'b0}}),
        .cpu_request_is_lr_1          (1'b0),
        .cpu_request_stop_1               (),
        .cpu_request_valid_2          (store_port_valid),
        .cpu_request_cacheable_2          (issue_cacheable),
        .cpu_request_size_2       (issue_size),
        .cpu_request_master_id_2 (issue_master_id),
        .cpu_request_rob_index_2       (issue_rob_index),
        .cpu_request_addr_2        (issue_addr),
        .cpu_request_store_data_2      (issue_data),
        .cpu_request_is_sc_2          (issue_is_atomic && !issue_is_amo),
        .cpu_request_is_amo_2         (issue_is_atomic &&  issue_is_amo),
        .cpu_request_amo_operation_2         (issue_amo_operation),
        .cpu_request_stop_2               (store_port_stop),
        .cpu_request_valid_3          (1'b0),
        .cpu_request_is_write_3          (1'b0),
        .cpu_request_cacheable_3          (1'b1),
        .cpu_request_master_id_3 ({MASTER_ID_WIDTH{1'b0}}),
        .cpu_request_rob_index_3       ({ROB_IDX_WIDTH{1'b0}}),
        .cpu_request_addr_3        ({ADDR_WIDTH{1'b0}}),
        .cpu_request_line_data_3      ({(LINE_BYTES*8){1'b0}}),
        .cpu_request_stop_3               (),
        .lsu_response_read_enable_0             (take_load_answer),
        .lsu_response_valid_0 (load_answer_valid),
        .lsu_response_size_0  (load_answer_size),
        .lsu_response_master_id_0 (load_answer_master_id),
        .lsu_response_rob_index_0       (load_answer_rob_index),
        .lsu_response_data_0      (load_answer_data),
        .lsu_response_read_enable_1             (1'b1),
        .lsu_response_valid_1 (),
        .lsu_response_size_1  (),
        .lsu_response_master_id_1 (),
        .lsu_response_rob_index_1       (),
        .lsu_response_data_1      (),
        .lsu_response_read_enable_2             (take_store_answer),
        .lsu_response_valid_2 (store_answer_valid),
        .lsu_response_is_write_ack_2 (store_answer_is_write_ack),
        .lsu_response_size_2  (store_answer_size),
        .lsu_response_master_id_2 (store_answer_master_id),
        .lsu_response_rob_index_2       (store_answer_rob_index),
        .lsu_response_data_2      (store_answer_data),
        .lsu_response_read_enable_3             (1'b1),
        .lsu_response_valid_3 (),
        .lsu_response_is_write_ack_3 (),
        .lsu_response_master_id_3 (),
        .lsu_response_rob_index_3       (),
        .lsu_response_data_3      (),
        .snoop_request_valid     (snoop_request_valid),
        .snoop_request_ready     (snoop_request_ready),
        .snoop_request_addr      (snoop_request_addr),
        .snoop_request_invalidate(snoop_request_invalidate),
        .snoop_response_valid    (snoop_response_valid),
        .snoop_response_ready    (snoop_response_ready),
        .snoop_response_addr     (snoop_response_addr),
        .snoop_response_present  (snoop_response_present),
        .snoop_response_dirty    (snoop_response_dirty),
        .snoop_response_data     (snoop_response_data),
        .l2_error_sticky                 (l2_error_sticky),
        .amo_lock_timeout_sticky                 (amo_lock_timeout_sticky),
        .l2_req_valid            (l2_req_valid),
        .l2_req_ready            (l2_req_ready),
        .l2_req_packet              (l2_req_packet),
        .l2_rsp_valid           (l2_rsp_valid),
        .l2_rsp_ready           (l2_rsp_ready),
        .l2_rsp_packet             (l2_rsp_packet),
        .l2_rsp_err             (l2_rsp_err)
    );
endmodule
`default_nettype wire
