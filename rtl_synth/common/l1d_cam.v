`default_nettype none
module l1d_cam #(
    parameter ENTRIES     = 8,
    parameter KEY_WIDTH = 16
) (
    input  wire [ENTRIES*KEY_WIDTH-1:0] stored_keys,
    input  wire [ENTRIES-1:0]       stored_valid,
    input  wire [KEY_WIDTH-1:0]   search_key,
    output wire [ENTRIES-1:0]       match_onehot
);
    genvar entry_idx;
    generate
        for (entry_idx = 0; entry_idx < ENTRIES; entry_idx = entry_idx + 1) begin : g_compare
            assign match_onehot[entry_idx] = stored_valid[entry_idx] && (stored_keys[entry_idx*KEY_WIDTH +: KEY_WIDTH] == search_key);
        end
    endgenerate
endmodule
`default_nettype wire
