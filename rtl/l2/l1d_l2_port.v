`ifndef L1D_L2_PORT_V
`define L1D_L2_PORT_V
`default_nettype none
`include "l1d_defines.vh"
module l1d_l2_port #(
    `L1D_PARAMS,
    parameter L2_ADDR_WIDTH    = 56,
    parameter L2_MASTER_ID_WIDTH     = 2,
    parameter L2_ID_WIDTH     = 6,
    parameter L2_MASTER_ID = 0
) (
    clk, rst,
    bank_read_req_valid, bank_read_req_ready, bank_read_req_addr, bank_read_req_burst_len, bank_read_req_size,
    bank_read_req_sub_id, bank_read_req_non_cacheable, bank_read_req_unique,
    bank_read_data_valid, bank_read_data_sub_id, bank_read_data_non_cacheable, bank_read_data, bank_read_data_last,
    bank_read_data_error, bank_read_data_shared,
    bank_write_req_valid, bank_write_req_ready, bank_write_req_addr, bank_write_req_burst_len, bank_write_req_size,
    bank_write_req_sub_id, bank_write_req_non_cacheable, bank_write_req_data, bank_write_req_strobe,
    bank_write_rsp_valid, bank_write_rsp_sub_id, bank_write_rsp_non_cacheable, bank_write_rsp_error,
    bank_refill_handover_busy,
    l2_error_pulse,
    l2_req_valid, l2_req_ready, l2_req_packet,
    l2_rsp_valid, l2_rsp_ready, l2_rsp_packet, l2_rsp_err
);
    `include "l1d_encodings.vh"
    `include "l1d_fields.vh"
    localparam BANKS        = NUM_BANKS;
    localparam MASK_WIDTH    = LINE_BYTES;
    localparam L2_PACKET_WIDTH  = 1 + L2_ADDR_WIDTH + 1 + L2_MASTER_ID_WIDTH + L2_ID_WIDTH + 1 + MASK_WIDTH + LINE_WIDTH;
    localparam PACKET_MASK_LSB   = LINE_WIDTH;
    localparam PACKET_NC_BIT     = PACKET_MASK_LSB + MASK_WIDTH;
    localparam PACKET_L2_ID_LSB    = PACKET_NC_BIT + 1;
    localparam PACKET_MASTER_ID_LSB    = PACKET_L2_ID_LSB + L2_ID_WIDTH;
    localparam PACKET_IS_WRITE_BIT     = PACKET_MASTER_ID_LSB + L2_MASTER_ID_WIDTH;
    localparam PACKET_ADDR_LSB   = PACKET_IS_WRITE_BIT + 1;
    localparam PACKET_UNIQUE_SHARED_BIT    = PACKET_ADDR_LSB + L2_ADDR_WIDTH;
    localparam NUM_L2_IDS      = 1 << L2_ID_WIDTH;
    localparam UNUSED_ADDR_WIDTH    = AXI_ADDR_WIDTH - L2_ADDR_WIDTH;
    localparam [BEAT_IDX_WIDTH-1:0]   LAST_BEAT = AXI_BEATS - 1;
    localparam [7:0]          LINE_BURST_LEN  = AXI_BEATS - 1;
    localparam [L2_MASTER_ID_WIDTH-1:0] MASTER_ID_VALUE = L2_MASTER_ID;
    localparam ROUTE_WIDTH   = 2 + BANK_WIDTH + AXI_SUB_ID_WIDTH + BEAT_IDX_WIDTH;
    localparam NC_SIZE_WIDTH       = 3;
    localparam NC_SIZE_CODES   = 1 << NC_SIZE_WIDTH;
    localparam CANDIDATES      = 2 * BANKS;
    localparam CANDIDATE_ADDR_LSB    = 0;
    localparam CANDIDATE_SUB_ID_LSB     = CANDIDATE_ADDR_LSB + AXI_ADDR_WIDTH;
    localparam CANDIDATE_NC_BIT     = CANDIDATE_SUB_ID_LSB + AXI_SUB_ID_WIDTH;
    localparam CANDIDATE_UNIQUE_BIT = CANDIDATE_NC_BIT + 1;
    localparam CANDIDATE_MASK_LSB    = CANDIDATE_UNIQUE_BIT + 1;
    localparam CANDIDATE_DATA_LSB    = CANDIDATE_MASK_LSB + MASK_WIDTH;
    localparam CANDIDATE_WIDTH          = CANDIDATE_DATA_LSB + LINE_WIDTH;
    localparam L2_ID_DIGIT_WIDTH     = L2_ID_WIDTH / 3;
    localparam L2_ID_QUAD_SIZE   = 1 << L2_ID_DIGIT_WIDTH;
    localparam L2_ID_QUADS       = NUM_L2_IDS / L2_ID_QUAD_SIZE;
    localparam L2_ID_BLOCK_SIZE  = L2_ID_QUAD_SIZE * L2_ID_QUAD_SIZE;
    localparam L2_ID_BLOCKS      = NUM_L2_IDS / L2_ID_BLOCK_SIZE;
    localparam L2_ID_QUAD_DIGIT_LSB  = L2_ID_DIGIT_WIDTH;
    localparam L2_ID_BLOCK_DIGIT_LSB = 2 * L2_ID_DIGIT_WIDTH;
    input  wire                        clk;
    input  wire                        rst;
    input  wire [BANKS-1:0]               bank_read_req_valid;
    output wire [BANKS-1:0]               bank_read_req_ready;
    input  wire [BANKS*AXI_ADDR_WIDTH-1:0]    bank_read_req_addr;
    input  wire [BANKS*8-1:0]             bank_read_req_burst_len;
    input  wire [BANKS*3-1:0]             bank_read_req_size;
    input  wire [BANKS*AXI_SUB_ID_WIDTH-1:0]   bank_read_req_sub_id;
    input  wire [BANKS-1:0]               bank_read_req_non_cacheable;
    input  wire [BANKS-1:0]               bank_read_req_unique;
    output wire [BANKS-1:0]               bank_read_data_valid;
    output wire [AXI_SUB_ID_WIDTH-1:0]      bank_read_data_sub_id;
    output wire                        bank_read_data_non_cacheable;
    output wire [AXI_DATA_WIDTH-1:0]       bank_read_data;
    output wire                        bank_read_data_last;
    output wire                        bank_read_data_error;
    output wire                        bank_read_data_shared;
    input  wire [BANKS-1:0]               bank_write_req_valid;
    output wire [BANKS-1:0]               bank_write_req_ready;
    input  wire [BANKS*AXI_ADDR_WIDTH-1:0]    bank_write_req_addr;
    input  wire [BANKS*8-1:0]             bank_write_req_burst_len;
    input  wire [BANKS*3-1:0]             bank_write_req_size;
    input  wire [BANKS*AXI_SUB_ID_WIDTH-1:0]   bank_write_req_sub_id;
    input  wire [BANKS-1:0]               bank_write_req_non_cacheable;
    input  wire [BANKS*LINE_WIDTH-1:0]        bank_write_req_data;
    input  wire [BANKS*AXI_STROBE_WIDTH-1:0]    bank_write_req_strobe;
    output wire [BANKS-1:0]               bank_write_rsp_valid;
    output wire [AXI_SUB_ID_WIDTH-1:0]      bank_write_rsp_sub_id;
    output wire                        bank_write_rsp_non_cacheable;
    output wire                        bank_write_rsp_error;
    output wire [BANKS-1:0]               bank_refill_handover_busy;
    output wire                        l2_error_pulse;
    output wire                        l2_req_valid;
    input  wire                        l2_req_ready;
    output wire [L2_PACKET_WIDTH-1:0]         l2_req_packet;
    input  wire                        l2_rsp_valid;
    output wire                        l2_rsp_ready;
    input  wire [L2_PACKET_WIDTH-1:0]         l2_rsp_packet;
    input  wire                        l2_rsp_err;
    wire [BANKS-1:0]           read_grant_onehot;
    wire [BANK_WIDTH-1:0]       read_grant_bank_idx;
    wire                    read_any_req;
    wire [BANKS-1:0]           write_grant_onehot;
    wire [BANK_WIDTH-1:0]       write_grant_bank_idx;
    wire                    write_any_req;
    wire                    pick_write;
    wire                    req_take;
    wire                    read_take;
    wire                    write_take;
    reg                     last_was_write_q;
    reg  [NUM_L2_IDS-1:0]         l2_id_busy_q;
    wire [NUM_L2_IDS-1:0]         l2_id_free;
    wire [L2_ID_WIDTH-1:0]     l2_id_lowest_free;
    wire                    l2_id_any_free;
    wire [BANK_WIDTH-1:0]       sel_bank_idx;
    wire [AXI_ADDR_WIDTH-1:0]   sel_addr;
    wire                    sel_nc;
    wire                    sel_unique;
    wire [AXI_SUB_ID_WIDTH-1:0]  sel_sub_id;
    wire [2:0]              sel_read_size;
    wire [LINE_WIDTH-1:0]       sel_write_line;
    wire [AXI_STROBE_WIDTH-1:0]   sel_write_strobe;
    wire [OFFSET_WIDTH-1:0]     sel_offset;
    wire [BEAT_IDX_WIDTH-1:0]       sel_beat;
    wire [LINE_WIDTH-1:0]       nc_write_line;
    wire [MASK_WIDTH-1:0]       nc_write_mask;
    reg  [MASK_WIDTH-1:0]       nc_read_mask;
    wire [MASK_WIDTH-1:0]       sel_mask;
    wire [LINE_WIDTH-1:0]       sel_data;
    wire [L2_PACKET_WIDTH-1:0]     sel_packet;
    wire [ROUTE_WIDTH-1:0]      sel_route;
    integer                 nc_read_bytes;
    integer                 mask_bit_idx;
    reg                     req_valid_q;
    reg  [L2_PACKET_WIDTH-1:0]     req_packet_q;
    reg  [ROUTE_WIDTH-1:0]      route_table [0:NUM_L2_IDS-1];
    wire [L2_ID_WIDTH-1:0]     rsp_l2_id;
    wire [ROUTE_WIDTH-1:0]      rsp_route;
    wire                    rsp_take;
    reg                     answer_valid_q;
    reg                     answer_is_write_q;
    reg                     answer_nc_q;
    reg                     answer_shared_q;
    reg  [BANK_WIDTH-1:0]       answer_bank_idx_q;
    reg  [AXI_SUB_ID_WIDTH-1:0]  answer_sub_id_q;
    reg                     answer_err_q;
    reg  [LINE_WIDTH-1:0]       answer_line_q;
    reg  [BEAT_IDX_WIDTH-1:0]       answer_beat_q;
    reg  [BEAT_IDX_WIDTH-1:0]       answer_end_beat_q;
    wire                    answer_last;
    wire                    rsp_ready;
    reg                     error_pulse_q;
    genvar                  bank_idx;
    wire [BANKS-1:0]                read_pick_onehot;
    wire [BANKS-1:0]                write_pick_onehot;
    wire [CANDIDATES-1:0]        candidate_pick;
    wire [BANKS*MASK_WIDTH-1:0]         read_nc_mask_per_bank;
    wire [BANKS*MASK_WIDTH-1:0]         write_nc_mask_per_bank;
    wire [BANKS*LINE_WIDTH-1:0]         write_nc_line_per_bank;
    wire [CANDIDATES*CANDIDATE_WIDTH-1:0] candidate_fields;
    wire [CANDIDATE_WIDTH*CANDIDATES-1:0] candidate_columns;
    wire [CANDIDATE_WIDTH-1:0]            sel_candidate;
    wire [NUM_L2_IDS-1:0]              l2_id_free_below;
    wire [NUM_L2_IDS-1:0]              l2_id_lowest_free_onehot;
    wire [L2_ID_WIDTH*NUM_L2_IDS-1:0]     l2_id_index_terms;
    wire [L2_ID_WIDTH-1:0]          l2_id_new;
    integer                      route_entry_idx;
    genvar                       mask_idx;
    genvar                       size_idx;
    genvar                       beat_idx;
    genvar                       candidate_idx;
    genvar                       field_bit_idx;
    genvar                       l2_id_idx;
    genvar                       l2_id_bit_idx;
    wire                           take_if_requested;
    wire                           take_if_l2_id_free;
    wire                           read_turn;
    wire                           write_turn;
    wire [NUM_L2_IDS-1:0]                rsp_l2_id_onehot;
    wire [ROUTE_WIDTH*NUM_L2_IDS-1:0]        route_columns;
    wire [BEAT_IDX_WIDTH*NUM_L2_IDS-1:0]         route_start_columns;
    wire [BEAT_IDX_WIDTH*NUM_L2_IDS-1:0]         route_end_columns;
    wire [NUM_L2_IDS-1:0]                route_line_read_column;
    wire [BEAT_IDX_WIDTH-1:0]              rsp_start_beat;
    wire [BEAT_IDX_WIDTH-1:0]              rsp_end_beat;
    wire                           rsp_line_read;
    genvar                         place_idx;
    genvar                         route_bit_idx;
    genvar                         beat_bit_idx;
    (* keep *) wire [L2_ID_QUADS-1:0]  l2_id_quads_below_free;
    (* keep *) wire [L2_ID_BLOCKS-1:0] l2_id_block_free;
    (* keep *) wire [L2_ID_BLOCKS-1:0] l2_id_blocks_below_free;
    (* keep *) wire [NUM_L2_IDS-1:0]       l2_id_bits_below_free;
    wire [NUM_L2_IDS-1:0]                l2_id_take_onehot;
    reg  [L2_ID_QUADS-1:0]           l2_id_quad_free_q;
    (* keep *) wire [L2_ID_QUADS-1:0]  l2_id_quad_take;
    wire [L2_ID_QUADS-1:0]           l2_id_quad_two_free;
    wire [L2_ID_QUADS-1:0]           l2_id_quad_clear;
    wire [L2_ID_QUADS-1:0]           l2_id_quad_free_next;
    wire                           no_req;
    wire [CANDIDATE_WIDTH-1:0]              read_grant_value;
    wire [CANDIDATE_WIDTH-1:0]              write_grant_value;
    genvar                         quad_idx;
    genvar                         block_idx;
    wire [NUM_L2_IDS-1:0]                l2_id_in_quad_first;
    wire [L2_ID_QUADS*L2_ID_DIGIT_WIDTH-1:0]  l2_id_quad_place;
    wire [L2_ID_QUADS-1:0]           l2_id_quad_first_in_block;
    wire [L2_ID_BLOCKS*L2_ID_DIGIT_WIDTH-1:0] l2_id_block_place;
    wire [L2_ID_BLOCKS*L2_ID_DIGIT_WIDTH-1:0] l2_id_block_quad;
    wire [L2_ID_BLOCKS-1:0]          l2_id_block_first;
    genvar                         digit_bit_idx;
    l1d_arb_rr_flat #(.REQUESTERS(BANKS), .IDX_WIDTH(BANK_WIDTH)) u_read_round_robin (
        .clk          (clk),
        .rst          (rst),
        .request_bits (bank_read_req_valid),
        .grant_taken  (read_take),
        .grant_onehot (read_grant_onehot),
        .grant_index  (read_grant_bank_idx),
        .any_request  (read_any_req)
    );
    l1d_arb_rr_flat #(.REQUESTERS(BANKS), .IDX_WIDTH(BANK_WIDTH)) u_write_round_robin (
        .clk          (clk),
        .rst          (rst),
        .request_bits (bank_write_req_valid),
        .grant_taken  (write_take),
        .grant_onehot (write_grant_onehot),
        .grant_index  (write_grant_bank_idx),
        .any_request  (write_any_req)
    );
    assign l2_id_free = ~l2_id_busy_q;
    l1d_pri_enc #(.REQUESTERS(NUM_L2_IDS), .IDX_WIDTH(L2_ID_WIDTH)) u_free_l2_id_encoder (
        .request_bits     (l2_id_free),
        .lowest_set_index (l2_id_lowest_free),
        .any_set          (l2_id_any_free)
    );
    generate
        for (quad_idx = 0; quad_idx < L2_ID_QUADS; quad_idx = quad_idx + 1) begin : g_l2_id_quad
            if ((quad_idx % L2_ID_QUAD_SIZE) == 0) begin : g_block_first
                assign l2_id_quads_below_free[quad_idx] = 1'b0;
            end else begin : g_block_rest
                assign l2_id_quads_below_free[quad_idx] =
                    |l2_id_quad_free_q[quad_idx - (quad_idx % L2_ID_QUAD_SIZE) +: (quad_idx % L2_ID_QUAD_SIZE)];
            end
            assign l2_id_quad_first_in_block[quad_idx] = l2_id_quad_free_q[quad_idx] & ~l2_id_quads_below_free[quad_idx];
            assign l2_id_quad_take[quad_idx] = take_if_l2_id_free & l2_id_quad_first_in_block[quad_idx]
                                           & ~l2_id_blocks_below_free[quad_idx / L2_ID_QUAD_SIZE];
            assign l2_id_quad_two_free[quad_idx] = |(l2_id_free[quad_idx*L2_ID_QUAD_SIZE +: L2_ID_QUAD_SIZE]
                                                 & l2_id_bits_below_free[quad_idx*L2_ID_QUAD_SIZE +: L2_ID_QUAD_SIZE]);
            assign l2_id_quad_clear[quad_idx] = rsp_take & (rsp_l2_id[L2_ID_WIDTH-1:L2_ID_DIGIT_WIDTH] == quad_idx);
            assign l2_id_quad_free_next[quad_idx] = l2_id_quad_clear[quad_idx]
                                                | l2_id_quad_two_free[quad_idx]
                                                | (l2_id_quad_free_q[quad_idx] & ~l2_id_quad_take[quad_idx]);
        end
        for (block_idx = 0; block_idx < L2_ID_BLOCKS; block_idx = block_idx + 1) begin : g_l2_id_block
            assign l2_id_block_free[block_idx] = |l2_id_quad_free_q[block_idx*L2_ID_QUAD_SIZE +: L2_ID_QUAD_SIZE];
            if (block_idx == 0) begin : g_lowest_block
                assign l2_id_blocks_below_free[block_idx] = 1'b0;
            end else begin : g_upper_block
                assign l2_id_blocks_below_free[block_idx] = |l2_id_block_free[block_idx-1:0];
            end
            assign l2_id_block_first[block_idx] = l2_id_block_free[block_idx] & ~l2_id_blocks_below_free[block_idx];
        end
        for (l2_id_idx = 0; l2_id_idx < NUM_L2_IDS; l2_id_idx = l2_id_idx + 1) begin : g_l2_id_onehot
            if ((l2_id_idx % L2_ID_QUAD_SIZE) == 0) begin : g_quad_first
                assign l2_id_bits_below_free[l2_id_idx] = 1'b0;
            end else begin : g_quad_rest
                assign l2_id_bits_below_free[l2_id_idx] =
                    |l2_id_free[l2_id_idx - (l2_id_idx % L2_ID_QUAD_SIZE) +: (l2_id_idx % L2_ID_QUAD_SIZE)];
            end
            assign l2_id_in_quad_first[l2_id_idx] = l2_id_free[l2_id_idx] & ~l2_id_bits_below_free[l2_id_idx];
            assign l2_id_free_below[l2_id_idx]  = l2_id_bits_below_free[l2_id_idx]
                                            | l2_id_quads_below_free[l2_id_idx / L2_ID_QUAD_SIZE]
                                            | l2_id_blocks_below_free[l2_id_idx / L2_ID_BLOCK_SIZE];
            assign l2_id_lowest_free_onehot[l2_id_idx]  = l2_id_free[l2_id_idx] & ~l2_id_free_below[l2_id_idx];
            assign l2_id_take_onehot[l2_id_idx] = l2_id_quad_take[l2_id_idx / L2_ID_QUAD_SIZE] & l2_id_in_quad_first[l2_id_idx];
            for (l2_id_bit_idx = 0; l2_id_bit_idx < L2_ID_WIDTH; l2_id_bit_idx = l2_id_bit_idx + 1) begin : g_l2_id_term
                if ((l2_id_idx >> l2_id_bit_idx) & 1) begin : g_index_bit_set
                    assign l2_id_index_terms[l2_id_bit_idx*NUM_L2_IDS + l2_id_idx] = l2_id_lowest_free_onehot[l2_id_idx];
                end else begin : g_index_bit_clear
                    assign l2_id_index_terms[l2_id_bit_idx*NUM_L2_IDS + l2_id_idx] = 1'b0;
                end
            end
        end
        for (quad_idx = 0; quad_idx < L2_ID_QUADS; quad_idx = quad_idx + 1) begin : g_quad_place
            for (digit_bit_idx = 0; digit_bit_idx < L2_ID_DIGIT_WIDTH; digit_bit_idx = digit_bit_idx + 1) begin : g_quad_place_bit
                wire [L2_ID_QUAD_SIZE-1:0] place_terms;
                for (place_idx = 0; place_idx < L2_ID_QUAD_SIZE; place_idx = place_idx + 1) begin : g_quad_place_term
                    if ((place_idx >> digit_bit_idx) & 1) begin : g_place_set
                        assign place_terms[place_idx] = l2_id_in_quad_first[quad_idx*L2_ID_QUAD_SIZE + place_idx];
                    end else begin : g_place_clear
                        assign place_terms[place_idx] = 1'b0;
                    end
                end
                assign l2_id_quad_place[quad_idx*L2_ID_DIGIT_WIDTH + digit_bit_idx] = |place_terms;
            end
        end
        for (block_idx = 0; block_idx < L2_ID_BLOCKS; block_idx = block_idx + 1) begin : g_block_digits
            for (digit_bit_idx = 0; digit_bit_idx < L2_ID_DIGIT_WIDTH; digit_bit_idx = digit_bit_idx + 1) begin : g_block_digit_bit
                wire [L2_ID_QUAD_SIZE-1:0] place_terms;
                wire [L2_ID_QUAD_SIZE-1:0] quad_terms;
                for (place_idx = 0; place_idx < L2_ID_QUAD_SIZE; place_idx = place_idx + 1) begin : g_block_digit_term
                    assign place_terms[place_idx] = l2_id_quad_first_in_block[block_idx*L2_ID_QUAD_SIZE + place_idx]
                                                  & l2_id_quad_place[(block_idx*L2_ID_QUAD_SIZE + place_idx)*L2_ID_DIGIT_WIDTH + digit_bit_idx];
                    if ((place_idx >> digit_bit_idx) & 1) begin : g_quad_set
                        assign quad_terms[place_idx] = l2_id_quad_first_in_block[block_idx*L2_ID_QUAD_SIZE + place_idx];
                    end else begin : g_quad_clear
                        assign quad_terms[place_idx] = 1'b0;
                    end
                end
                assign l2_id_block_place[block_idx*L2_ID_DIGIT_WIDTH + digit_bit_idx] = |place_terms;
                assign l2_id_block_quad[block_idx*L2_ID_DIGIT_WIDTH + digit_bit_idx]  = |quad_terms;
            end
        end
        for (digit_bit_idx = 0; digit_bit_idx < L2_ID_DIGIT_WIDTH; digit_bit_idx = digit_bit_idx + 1) begin : g_l2_id_digit
            wire [L2_ID_BLOCKS-1:0] place_terms;
            wire [L2_ID_BLOCKS-1:0] quad_terms;
            wire [L2_ID_BLOCKS-1:0] block_terms;
            for (block_idx = 0; block_idx < L2_ID_BLOCKS; block_idx = block_idx + 1) begin : g_l2_id_digit_term
                assign place_terms[block_idx] = l2_id_block_first[block_idx] & l2_id_block_place[block_idx*L2_ID_DIGIT_WIDTH + digit_bit_idx];
                assign quad_terms[block_idx]  = l2_id_block_first[block_idx] & l2_id_block_quad[block_idx*L2_ID_DIGIT_WIDTH + digit_bit_idx];
                if ((block_idx >> digit_bit_idx) & 1) begin : g_block_set
                    assign block_terms[block_idx] = l2_id_block_first[block_idx];
                end else begin : g_block_clear
                    assign block_terms[block_idx] = 1'b0;
                end
            end
            assign l2_id_new[digit_bit_idx]                      = |place_terms;
            assign l2_id_new[L2_ID_QUAD_DIGIT_LSB + digit_bit_idx]  = |quad_terms;
            assign l2_id_new[L2_ID_BLOCK_DIGIT_LSB + digit_bit_idx] = |block_terms;
        end
    endgenerate
    assign pick_write = write_any_req & (~read_any_req | ~last_was_write_q);
    assign req_take   = take_if_requested & (read_any_req | write_any_req);
    assign read_take  = req_take & ~pick_write;
    assign write_take = req_take &  pick_write;
    assign take_if_requested = ~req_valid_q & (|l2_id_block_free);
    assign take_if_l2_id_free  = ~req_valid_q & (read_any_req | write_any_req);
    assign read_turn         = ~write_any_req | last_was_write_q;
    assign write_turn        = ~read_any_req | ~last_was_write_q;
    assign bank_read_req_ready  = read_grant_onehot  & {BANKS{take_if_requested & read_turn}};
    assign bank_write_req_ready = write_grant_onehot & {BANKS{take_if_requested & write_turn}};
    always @(posedge clk) begin : read_write_turn_proc
        if (rst)
            last_was_write_q <= 1'b0;
        else if (req_take)
            last_was_write_q <= pick_write;
    end
    generate
        for (bank_idx = 0; bank_idx < BANKS; bank_idx = bank_idx + 1) begin : g_candidate
            wire [OFFSET_WIDTH-1:0]  read_offset;
            wire [NC_SIZE_WIDTH-1:0] read_size;
            wire [BEAT_IDX_WIDTH-1:0]    write_beat;
            assign read_offset = bank_read_req_addr[bank_idx*AXI_ADDR_WIDTH +: OFFSET_WIDTH];
            assign read_size   = bank_read_req_size[bank_idx*NC_SIZE_WIDTH +: NC_SIZE_WIDTH];
            assign write_beat  = (AXI_BEATS > 1) ? bank_write_req_addr[bank_idx*AXI_ADDR_WIDTH + AXI_BYTE_OFFSET_WIDTH +: BEAT_IDX_WIDTH]
                                                 : {BEAT_IDX_WIDTH{1'b0}};
            for (mask_idx = 0; mask_idx < MASK_WIDTH; mask_idx = mask_idx + 1) begin : g_read_nc_mask
                wire [NC_SIZE_CODES-1:0] ends_after;
                for (size_idx = 0; size_idx < NC_SIZE_CODES; size_idx = size_idx + 1) begin : g_size_code
                    if (mask_idx + 1 <= (1 << size_idx)) begin : g_always_inside
                        assign ends_after[size_idx] = 1'b1;
                    end else begin : g_compare
                        assign ends_after[size_idx] = (read_offset >= mask_idx + 1 - (1 << size_idx));
                    end
                end
                assign read_nc_mask_per_bank[bank_idx*MASK_WIDTH + mask_idx] =
                    (read_offset <= mask_idx) & ends_after[read_size];
            end
            for (beat_idx = 0; beat_idx < AXI_BEATS; beat_idx = beat_idx + 1) begin : g_write_beat
                assign write_nc_line_per_bank[bank_idx*LINE_WIDTH + beat_idx*AXI_DATA_WIDTH +: AXI_DATA_WIDTH] =
                    (write_beat == beat_idx) ? bank_write_req_data[bank_idx*LINE_WIDTH +: AXI_DATA_WIDTH] : {AXI_DATA_WIDTH{1'b0}};
                assign write_nc_mask_per_bank[bank_idx*MASK_WIDTH + beat_idx*AXI_STROBE_WIDTH +: AXI_STROBE_WIDTH] =
                    (write_beat == beat_idx) ? bank_write_req_strobe[bank_idx*AXI_STROBE_WIDTH +: AXI_STROBE_WIDTH] : {AXI_STROBE_WIDTH{1'b0}};
            end
            assign candidate_fields[bank_idx*CANDIDATE_WIDTH + CANDIDATE_ADDR_LSB +: AXI_ADDR_WIDTH] =
                bank_read_req_addr[bank_idx*AXI_ADDR_WIDTH +: AXI_ADDR_WIDTH];
            assign candidate_fields[bank_idx*CANDIDATE_WIDTH + CANDIDATE_SUB_ID_LSB +: AXI_SUB_ID_WIDTH] =
                bank_read_req_sub_id[bank_idx*AXI_SUB_ID_WIDTH +: AXI_SUB_ID_WIDTH];
            assign candidate_fields[bank_idx*CANDIDATE_WIDTH + CANDIDATE_NC_BIT] = bank_read_req_non_cacheable[bank_idx];
            assign candidate_fields[bank_idx*CANDIDATE_WIDTH + CANDIDATE_UNIQUE_BIT] =
                ~bank_read_req_non_cacheable[bank_idx] & bank_read_req_unique[bank_idx];
            assign candidate_fields[bank_idx*CANDIDATE_WIDTH + CANDIDATE_MASK_LSB +: MASK_WIDTH] =
                bank_read_req_non_cacheable[bank_idx] ? read_nc_mask_per_bank[bank_idx*MASK_WIDTH +: MASK_WIDTH] : {MASK_WIDTH{1'b1}};
            assign candidate_fields[bank_idx*CANDIDATE_WIDTH + CANDIDATE_DATA_LSB +: LINE_WIDTH] = {LINE_WIDTH{1'b0}};
            assign candidate_fields[(BANKS+bank_idx)*CANDIDATE_WIDTH + CANDIDATE_ADDR_LSB +: AXI_ADDR_WIDTH] =
                bank_write_req_addr[bank_idx*AXI_ADDR_WIDTH +: AXI_ADDR_WIDTH];
            assign candidate_fields[(BANKS+bank_idx)*CANDIDATE_WIDTH + CANDIDATE_SUB_ID_LSB +: AXI_SUB_ID_WIDTH] =
                bank_write_req_sub_id[bank_idx*AXI_SUB_ID_WIDTH +: AXI_SUB_ID_WIDTH];
            assign candidate_fields[(BANKS+bank_idx)*CANDIDATE_WIDTH + CANDIDATE_NC_BIT] = bank_write_req_non_cacheable[bank_idx];
            assign candidate_fields[(BANKS+bank_idx)*CANDIDATE_WIDTH + CANDIDATE_UNIQUE_BIT] = 1'b0;
            assign candidate_fields[(BANKS+bank_idx)*CANDIDATE_WIDTH + CANDIDATE_MASK_LSB +: MASK_WIDTH] =
                bank_write_req_non_cacheable[bank_idx] ? write_nc_mask_per_bank[bank_idx*MASK_WIDTH +: MASK_WIDTH] : {MASK_WIDTH{1'b1}};
            assign candidate_fields[(BANKS+bank_idx)*CANDIDATE_WIDTH + CANDIDATE_DATA_LSB +: LINE_WIDTH] =
                bank_write_req_non_cacheable[bank_idx] ? write_nc_line_per_bank[bank_idx*LINE_WIDTH +: LINE_WIDTH]
                                                       : bank_write_req_data[bank_idx*LINE_WIDTH +: LINE_WIDTH];
            if (bank_idx == 0) begin : g_pick_first
                assign read_pick_onehot[bank_idx]  = (read_grant_onehot[bank_idx] & read_turn) | (~read_any_req & ~write_any_req);
                assign write_pick_onehot[bank_idx] =  write_grant_onehot[bank_idx] & write_turn;
            end else begin : g_pick_rest
                assign read_pick_onehot[bank_idx]  = read_grant_onehot[bank_idx]  & read_turn;
                assign write_pick_onehot[bank_idx] = write_grant_onehot[bank_idx] & write_turn;
            end
        end
    endgenerate
    assign candidate_pick = {write_pick_onehot, read_pick_onehot};
    assign no_req = ~read_any_req & ~write_any_req;
    generate
        for (field_bit_idx = 0; field_bit_idx < CANDIDATE_WIDTH; field_bit_idx = field_bit_idx + 1) begin : g_pick_bit
            for (candidate_idx = 0; candidate_idx < CANDIDATES; candidate_idx = candidate_idx + 1) begin : g_candidate_column
                assign candidate_columns[field_bit_idx*CANDIDATES + candidate_idx] = candidate_fields[candidate_idx*CANDIDATE_WIDTH + field_bit_idx];
            end
            assign read_grant_value[field_bit_idx]  = |(read_grant_onehot  & candidate_columns[field_bit_idx*CANDIDATES      +: BANKS]);
            assign write_grant_value[field_bit_idx] = |(write_grant_onehot & candidate_columns[field_bit_idx*CANDIDATES + BANKS +: BANKS]);
            assign sel_candidate[field_bit_idx] = (read_turn  & read_grant_value[field_bit_idx])
                                       | (write_turn & write_grant_value[field_bit_idx])
                                       | (no_req & candidate_columns[field_bit_idx*CANDIDATES]);
        end
    endgenerate
    assign sel_bank_idx         = pick_write ? write_grant_bank_idx : read_grant_bank_idx;
    assign sel_addr         = sel_candidate[CANDIDATE_ADDR_LSB +: AXI_ADDR_WIDTH];
    assign sel_nc           = sel_candidate[CANDIDATE_NC_BIT];
    assign sel_unique       = sel_candidate[CANDIDATE_UNIQUE_BIT];
    assign sel_sub_id          = sel_candidate[CANDIDATE_SUB_ID_LSB +: AXI_SUB_ID_WIDTH];
    assign sel_beat         = (AXI_BEATS > 1) ? sel_addr[AXI_BYTE_OFFSET_WIDTH +: BEAT_IDX_WIDTH] : {BEAT_IDX_WIDTH{1'b0}};
    assign sel_read_size    = bank_read_req_size[read_grant_bank_idx*NC_SIZE_WIDTH +: NC_SIZE_WIDTH];
    assign sel_write_line   = bank_write_req_data[write_grant_bank_idx*LINE_WIDTH +: LINE_WIDTH];
    assign sel_write_strobe = bank_write_req_strobe[write_grant_bank_idx*AXI_STROBE_WIDTH +: AXI_STROBE_WIDTH];
    assign sel_offset       = sel_addr[OFFSET_WIDTH-1:0];
    assign nc_write_line = {{(LINE_WIDTH - AXI_DATA_WIDTH){1'b0}}, sel_write_line[AXI_DATA_WIDTH-1:0]} << (sel_beat * AXI_DATA_WIDTH);
    assign nc_write_mask = {{(MASK_WIDTH - AXI_STROBE_WIDTH){1'b0}}, sel_write_strobe} << (sel_beat * AXI_STROBE_WIDTH);
    always @* begin : nc_read_mask_proc
        nc_read_bytes = 1 << sel_read_size;
        for (mask_bit_idx = 0; mask_bit_idx < MASK_WIDTH; mask_bit_idx = mask_bit_idx + 1)
            nc_read_mask[mask_bit_idx] = (mask_bit_idx >= sel_offset) && (mask_bit_idx < sel_offset + nc_read_bytes);
    end
    assign sel_mask  = sel_candidate[CANDIDATE_MASK_LSB +: MASK_WIDTH];
    assign sel_data  = sel_candidate[CANDIDATE_DATA_LSB +: LINE_WIDTH];
    assign sel_packet   = {sel_unique, sel_addr[L2_ADDR_WIDTH-1:0], pick_write, MASTER_ID_VALUE, l2_id_new, sel_nc, sel_mask, sel_data};
    assign sel_route = {pick_write, sel_nc, sel_bank_idx, sel_sub_id, sel_beat};
    always @(posedge clk) begin : req_valid_proc
        if (rst)
            req_valid_q <= 1'b0;
        else if (req_take)
            req_valid_q <= 1'b1;
        else if (req_valid_q && l2_req_ready)
            req_valid_q <= 1'b0;
    end
    always @(posedge clk) begin : req_packet_proc
        if (req_take)
            req_packet_q <= sel_packet;
    end
    always @(posedge clk) begin : route_write_proc
        for (route_entry_idx = 0; route_entry_idx < NUM_L2_IDS; route_entry_idx = route_entry_idx + 1)
            if (l2_id_take_onehot[route_entry_idx])
                route_table[route_entry_idx] <= sel_route;
    end
    always @(posedge clk) begin : l2_id_busy_proc
        if (rst)
            l2_id_busy_q <= {NUM_L2_IDS{1'b0}};
        else
            l2_id_busy_q <= (l2_id_busy_q | l2_id_take_onehot)
                      & ~({NUM_L2_IDS{rsp_take}} & rsp_l2_id_onehot);
    end
    always @(posedge clk) begin : l2_id_quad_free_proc
        if (rst)
            l2_id_quad_free_q <= {L2_ID_QUADS{1'b1}};
        else
            l2_id_quad_free_q <= l2_id_quad_free_next;
    end
    assign l2_req_valid = req_valid_q;
    assign l2_req_packet   = req_packet_q;
    assign rsp_l2_id       = l2_rsp_packet[PACKET_L2_ID_LSB +: L2_ID_WIDTH];
    generate
        for (l2_id_idx = 0; l2_id_idx < NUM_L2_IDS; l2_id_idx = l2_id_idx + 1) begin : g_route_entry
            assign rsp_l2_id_onehot[l2_id_idx] = (rsp_l2_id == l2_id_idx);
            for (route_bit_idx = 0; route_bit_idx < ROUTE_WIDTH; route_bit_idx = route_bit_idx + 1) begin : g_route_column
                assign route_columns[route_bit_idx*NUM_L2_IDS + l2_id_idx] = route_table[l2_id_idx][route_bit_idx];
            end
            for (beat_bit_idx = 0; beat_bit_idx < BEAT_IDX_WIDTH; beat_bit_idx = beat_bit_idx + 1) begin : g_beat_column
                assign route_start_columns[beat_bit_idx*NUM_L2_IDS + l2_id_idx] =
                    route_table[l2_id_idx][ROUTE_WIDTH-2] & route_table[l2_id_idx][beat_bit_idx];
                assign route_end_columns[beat_bit_idx*NUM_L2_IDS + l2_id_idx] =
                    route_table[l2_id_idx][ROUTE_WIDTH-2] ? route_table[l2_id_idx][beat_bit_idx] : LAST_BEAT[beat_bit_idx];
            end
            assign route_line_read_column[l2_id_idx] =
                ~route_table[l2_id_idx][ROUTE_WIDTH-1] & ~route_table[l2_id_idx][ROUTE_WIDTH-2];
        end
        for (route_bit_idx = 0; route_bit_idx < ROUTE_WIDTH; route_bit_idx = route_bit_idx + 1) begin : g_route_read
            assign rsp_route[route_bit_idx] = |(rsp_l2_id_onehot & route_columns[route_bit_idx*NUM_L2_IDS +: NUM_L2_IDS]);
        end
        for (beat_bit_idx = 0; beat_bit_idx < BEAT_IDX_WIDTH; beat_bit_idx = beat_bit_idx + 1) begin : g_beat_read
            assign rsp_start_beat[beat_bit_idx] = |(rsp_l2_id_onehot & route_start_columns[beat_bit_idx*NUM_L2_IDS +: NUM_L2_IDS]);
            assign rsp_end_beat[beat_bit_idx]   = |(rsp_l2_id_onehot & route_end_columns[beat_bit_idx*NUM_L2_IDS +: NUM_L2_IDS]);
        end
    endgenerate
    assign rsp_line_read = |(rsp_l2_id_onehot & route_line_read_column);
    assign answer_last      = answer_valid_q & (answer_is_write_q | (answer_beat_q == answer_end_beat_q));
    assign rsp_ready = ~answer_valid_q | answer_last;
    assign rsp_take      = l2_rsp_valid & rsp_ready;
    always @(posedge clk) begin : answer_control_proc
        if (rst) begin
            answer_valid_q   <= 1'b0;
            error_pulse_q <= 1'b0;
        end else begin
            error_pulse_q <= rsp_take & l2_rsp_err;
            if (rsp_take)
                answer_valid_q <= 1'b1;
            else if (answer_last)
                answer_valid_q <= 1'b0;
        end
    end
    always @(posedge clk) begin : answer_data_proc
        if (rsp_take) begin
            answer_is_write_q <= rsp_route[ROUTE_WIDTH-1];
            answer_nc_q       <= rsp_route[ROUTE_WIDTH-2];
            answer_shared_q   <= rsp_line_read & l2_rsp_packet[PACKET_UNIQUE_SHARED_BIT];
            answer_bank_idx_q     <= rsp_route[AXI_SUB_ID_WIDTH + BEAT_IDX_WIDTH +: BANK_WIDTH];
            answer_sub_id_q      <= rsp_route[BEAT_IDX_WIDTH +: AXI_SUB_ID_WIDTH];
            answer_err_q      <= l2_rsp_err;
            answer_line_q     <= l2_rsp_packet[LINE_WIDTH-1:0];
            answer_beat_q     <= rsp_start_beat;
            answer_end_beat_q <= rsp_end_beat;
        end else if (answer_valid_q && !answer_last) begin
            answer_beat_q <= answer_beat_q + 1'b1;
        end
    end
    generate
        for (bank_idx = 0; bank_idx < BANKS; bank_idx = bank_idx + 1) begin : g_steer_answer
            assign bank_read_data_valid[bank_idx]    = answer_valid_q & ~answer_is_write_q & (answer_bank_idx_q == bank_idx);
            assign bank_write_rsp_valid[bank_idx]   = answer_valid_q &  answer_is_write_q & (answer_bank_idx_q == bank_idx);
            assign bank_refill_handover_busy[bank_idx] = answer_valid_q & ~answer_is_write_q & ~answer_nc_q & (answer_bank_idx_q == bank_idx);
        end
    endgenerate
    assign bank_read_data_sub_id         = answer_sub_id_q;
    assign bank_read_data_non_cacheable  = answer_nc_q;
    assign bank_read_data                = answer_line_q[answer_beat_q*AXI_DATA_WIDTH +: AXI_DATA_WIDTH];
    assign bank_read_data_last           = (answer_beat_q == answer_end_beat_q);
    assign bank_read_data_error          = answer_err_q;
    assign bank_read_data_shared         = answer_shared_q;
    assign bank_write_rsp_sub_id        = answer_sub_id_q;
    assign bank_write_rsp_non_cacheable = answer_nc_q;
    assign bank_write_rsp_error         = answer_err_q;
    assign l2_rsp_ready                 = rsp_ready;
    assign l2_error_pulse                = error_pulse_q;
`ifdef L1D_DEBUG
    integer debug_req_wait_cnt, debug_answer_wait_cnt, debug_l2_id_idx, debug_busy_cnt;
    initial begin
        debug_req_wait_cnt = 0;
        debug_answer_wait_cnt = 0;
    end
    always @(posedge clk) begin : debug_proc
        if (rst) begin
            debug_req_wait_cnt = 0;
            debug_answer_wait_cnt = 0;
        end else begin
            if (req_take) begin
                $display("[%0t] L1D L2P  REQ %s %s bank %0d sub %0d tid %0d us %b addr %h", $time, pick_write ? "WR" : "RD",
                         sel_nc ? "NC  " : "line", sel_bank_idx, sel_sub_id, l2_id_lowest_free, sel_unique, sel_addr);
                if ((UNUSED_ADDR_WIDTH > 0) && (sel_addr[AXI_ADDR_WIDTH-1:L2_ADDR_WIDTH] != {UNUSED_ADDR_WIDTH{1'b0}}))
                    $display("[%0t] L1D L2P  ERROR address %h has bits above the %0d-bit packet address", $time, sel_addr, L2_ADDR_WIDTH);
                if (!pick_write && (bank_read_req_burst_len[read_grant_bank_idx*8 +: 8] != (sel_nc ? 8'd0 : LINE_BURST_LEN)))
                    $display("[%0t] L1D L2P  ERROR bank %0d read len %0d", $time, read_grant_bank_idx, bank_read_req_burst_len[read_grant_bank_idx*8 +: 8]);
                if (pick_write && (bank_write_req_burst_len[write_grant_bank_idx*8 +: 8] != (sel_nc ? 8'd0 : LINE_BURST_LEN)))
                    $display("[%0t] L1D L2P  ERROR bank %0d write len %0d", $time, write_grant_bank_idx, bank_write_req_burst_len[write_grant_bank_idx*8 +: 8]);
            end
            if (rsp_take) begin
                $display("[%0t] L1D L2P  RESP tid %0d %s bank %0d sub %0d us %b err %b", $time, rsp_l2_id,
                         rsp_route[ROUTE_WIDTH-1] ? "WR" : "RD", rsp_route[AXI_SUB_ID_WIDTH + BEAT_IDX_WIDTH +: BANK_WIDTH],
                         rsp_route[BEAT_IDX_WIDTH +: AXI_SUB_ID_WIDTH], l2_rsp_packet[PACKET_UNIQUE_SHARED_BIT], l2_rsp_err);
                if (!l2_id_busy_q[rsp_l2_id])
                    $display("[%0t] L1D L2P  ERROR answer with tid %0d, which is not in use", $time, rsp_l2_id);
                if (l2_rsp_packet[PACKET_MASTER_ID_LSB +: L2_MASTER_ID_WIDTH] != MASTER_ID_VALUE)
                    $display("[%0t] L1D L2P  ERROR answer with master id %0d, expected %0d", $time, l2_rsp_packet[PACKET_MASTER_ID_LSB +: L2_MASTER_ID_WIDTH], MASTER_ID_VALUE);
                if (l2_rsp_packet[PACKET_IS_WRITE_BIT] != rsp_route[ROUTE_WIDTH-1])
                    $display("[%0t] L1D L2P  ERROR answer rw %b for tid %0d does not match the request", $time, l2_rsp_packet[PACKET_IS_WRITE_BIT], rsp_l2_id);
            end
            if (req_valid_q && !l2_req_ready) begin
                debug_req_wait_cnt = debug_req_wait_cnt + 1;
                if (debug_req_wait_cnt % `L1D_DBG_WD == 0)
                    $display("[%0t] L1D L2P  STUCK request not taken by the L2 for %0d cycles", $time, debug_req_wait_cnt);
            end else
                debug_req_wait_cnt = 0;
            debug_busy_cnt = 0;
            for (debug_l2_id_idx = 0; debug_l2_id_idx < NUM_L2_IDS; debug_l2_id_idx = debug_l2_id_idx + 1) debug_busy_cnt = debug_busy_cnt + l2_id_busy_q[debug_l2_id_idx];
            if ((debug_busy_cnt > 0) && !l2_rsp_valid) begin
                debug_answer_wait_cnt = debug_answer_wait_cnt + 1;
                if (debug_answer_wait_cnt % `L1D_DBG_WD == 0)
                    $display("[%0t] L1D L2P  STUCK %0d tid(s) in use, no answer for %0d cycles", $time, debug_busy_cnt, debug_answer_wait_cnt);
            end else
                debug_answer_wait_cnt = 0;
        end
    end
`endif
endmodule
`default_nettype wire
`endif
