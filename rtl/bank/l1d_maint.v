`default_nettype none
`include "l1d_defines.vh"
module l1d_maint #(`L1D_PARAMS) (
    clk, rst,
    maintenance_start, maintenance_is_flush, bank_idle, victim_cache_empty, victim_cache_drain,
    token_valid, token_set, token_way, token_is_flush, token_granted,
    s2_result_valid, s2_result_held,
    maintenance_done, maintenance_busy
);
    `include "l1d_encodings.vh"
    `include "l1d_fields.vh"
    input  wire               clk;
    input  wire               rst;
    input  wire               maintenance_start;
    input  wire               maintenance_is_flush;
    input  wire               bank_idle;
    input  wire               victim_cache_empty;
    output wire               victim_cache_drain;
    output wire               token_valid;
    output wire [INDEX_WIDTH-1:0] token_set;
    output wire [WAY_WIDTH-1:0]   token_way;
    output wire               token_is_flush;
    input  wire               token_granted;
    input  wire               s2_result_valid;
    input  wire               s2_result_held;
    output reg                maintenance_done;
    output wire               maintenance_busy;
    localparam [2:0] WALK_IDLE  = 3'd0;
    localparam [2:0] WALK_WAIT_BANK_IDLE  = 3'd1;
    localparam [2:0] WALK_DRAIN_VC = 3'd2;
    localparam [2:0] WALK_OFFER_TOKEN   = 3'd3;
    localparam [2:0] WALK_TOKEN_RUN   = 3'd4;
    localparam [2:0] WALK_FINAL = 3'd5;
    localparam [INDEX_WIDTH-1:0] LAST_SET = SETS - 1;
    localparam [WAY_WIDTH-1:0]   LAST_WAY = WAYS - 1;
    reg [2:0]         walk_state;
    reg               walk_is_flush;
    reg [INDEX_WIDTH-1:0] walk_set;
    reg [WAY_WIDTH-1:0]   walk_way;
    reg               way_is_last_q;
    reg               set_is_last_q;
    reg [INDEX_WIDTH-1:0] set_plus_one_q;
    localparam        RESET_WAY_IS_LAST = (LAST_WAY == {WAY_WIDTH{1'b0}});
    localparam        RESET_SET_IS_LAST = (LAST_SET == {INDEX_WIDTH{1'b0}});
    always @(posedge clk) begin
        if (rst) begin
            walk_state    <= WALK_IDLE;
            walk_is_flush  <= MAINTENANCE_CLEAN;
            walk_set <= {INDEX_WIDTH{1'b0}};
            walk_way <= {WAY_WIDTH{1'b0}};
            way_is_last_q   <= RESET_WAY_IS_LAST;
            set_is_last_q   <= RESET_SET_IS_LAST;
            set_plus_one_q <= {INDEX_WIDTH{1'b0}} + 1'b1;
            maintenance_done  <= 1'b0;
        end else begin
            maintenance_done <= 1'b0;
            case (walk_state)
                WALK_IDLE: if (maintenance_start) begin
                    walk_is_flush  <= maintenance_is_flush;
                    walk_set <= {INDEX_WIDTH{1'b0}};
                    walk_way <= {WAY_WIDTH{1'b0}};
                    way_is_last_q   <= RESET_WAY_IS_LAST;
                    set_is_last_q   <= RESET_SET_IS_LAST;
                    set_plus_one_q <= {INDEX_WIDTH{1'b0}} + 1'b1;
                    walk_state    <= WALK_WAIT_BANK_IDLE;
                end
                WALK_WAIT_BANK_IDLE:  if (bank_idle) walk_state <= WALK_DRAIN_VC;
                WALK_DRAIN_VC: if (victim_cache_empty)  walk_state <= WALK_OFFER_TOKEN;
                WALK_OFFER_TOKEN:   if (token_granted)   walk_state <= WALK_TOKEN_RUN;
                WALK_TOKEN_RUN: if (s2_result_valid) begin
                    if (s2_result_held) begin
                        walk_state <= WALK_OFFER_TOKEN;
                    end else if (way_is_last_q && set_is_last_q) begin
                        walk_state <= WALK_FINAL;
                    end else begin
                        if (way_is_last_q) begin
                            walk_way     <= {WAY_WIDTH{1'b0}};
                            walk_set     <= set_plus_one_q;
                            way_is_last_q   <= RESET_WAY_IS_LAST;
                            set_is_last_q   <= (set_plus_one_q == LAST_SET);
                            set_plus_one_q <= set_plus_one_q + 1'b1;
                        end else begin
                            walk_way     <= walk_way + 1'b1;
                            way_is_last_q   <= ((walk_way + 1'b1) == LAST_WAY);
                        end
                        walk_state <= WALK_OFFER_TOKEN;
                    end
                end
                WALK_FINAL: if (victim_cache_empty) begin
                    maintenance_done <= 1'b1;
                    walk_state   <= WALK_IDLE;
                end
                default: walk_state <= WALK_IDLE;
            endcase
        end
    end
    assign victim_cache_drain  = (walk_state == WALK_DRAIN_VC) || (walk_state == WALK_FINAL);
    assign token_valid = (walk_state == WALK_OFFER_TOKEN);
    assign token_set   = walk_set;
    assign token_way   = walk_way;
    assign token_is_flush    = walk_is_flush;
    assign maintenance_busy      = (walk_state != WALK_IDLE);
`ifdef L1D_DEBUG
    function [8*5-1:0] get_walk_state_name;
        input [2:0] state_code;
        begin
            case (state_code)
                WALK_IDLE:  get_walk_state_name = "IDLE";
                WALK_WAIT_BANK_IDLE:  get_walk_state_name = "WAIT";
                WALK_DRAIN_VC: get_walk_state_name = "DRAIN";
                WALK_OFFER_TOKEN:   get_walk_state_name = "REQ";
                WALK_TOKEN_RUN:   get_walk_state_name = "RUN";
                default: get_walk_state_name = "FINAL";
            endcase
        end
    endfunction
    reg [2:0] debug_prev_state;
    integer   debug_state_cycles;
    initial begin debug_prev_state = WALK_IDLE; debug_state_cycles = 0; end
    always @(posedge clk) begin
        if (rst) begin
            debug_prev_state  = WALK_IDLE;
            debug_state_cycles = 0;
        end else begin
            if (walk_state != debug_prev_state) begin
                if (!(debug_prev_state == WALK_OFFER_TOKEN && walk_state == WALK_TOKEN_RUN) && !(debug_prev_state == WALK_TOKEN_RUN && walk_state == WALK_OFFER_TOKEN))
                    $display("[%0t] L1D MAINT %m: %0s -> %0s (%s)", $time, get_walk_state_name(debug_prev_state), get_walk_state_name(walk_state),
                             walk_is_flush == MAINTENANCE_FLUSH ? "flush" : "clean");
                debug_prev_state  = walk_state;
                debug_state_cycles = 0;
            end else if (walk_state != WALK_IDLE) begin
                debug_state_cycles = debug_state_cycles + 1;
                if (debug_state_cycles % `L1D_DBG_WD == 0)
                    $display("[%0t] L1D MAINT %m STUCK in %0s for %0d cycles  set=%0d way=%0d bank_idle=%b vc_empty=%b",
                             $time, get_walk_state_name(walk_state), debug_state_cycles, walk_set, walk_way, bank_idle, victim_cache_empty);
            end
            if (walk_state == WALK_TOKEN_RUN && s2_result_valid && s2_result_held)
                $display("[%0t] L1D MAINT %m set %0d way %0d held (no victim-cache slot), retry", $time, walk_set, walk_way);
            if (walk_state == WALK_TOKEN_RUN && s2_result_valid && !s2_result_held && walk_way == LAST_WAY && (walk_set % 16) == 15)
                $display("[%0t] L1D MAINT %m walked sets 0..%0d", $time, walk_set);
            if (maintenance_done)
                $display("[%0t] L1D MAINT %m done", $time);
        end
    end
`endif
endmodule
`default_nettype wire
