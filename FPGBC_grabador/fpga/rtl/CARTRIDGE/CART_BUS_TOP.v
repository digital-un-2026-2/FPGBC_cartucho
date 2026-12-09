module CART_BUS_TOP #(parameter [17:0] POLL_LIMIT = 18'd180000) (
    input wire             clk,
    input wire             start,
    input wire             start_bank,
    input wire             start_flash,
    input wire   [7:0]     cart_data_in,
    input wire   [255:0]   modify_page,
    input wire   [3:0]     flash_step,
    input wire             start_modify,
    input wire   [1:0]     modify_kind,
    input wire   [15:0]    modify_address,
    input wire   [15:0]    address,
    input wire   [12:0]    count,
    input wire   [8:0]     bank,
    output wire  [2:0]     buffer_error,
    output wire            modify_pending,
    output wire            mapper_locked,
    output wire            flash_done,
    output wire  [15:0]    cart_addr,
    output wire            cart_rd_n,
    output wire            cart_wr_n,
    output wire            cart_data_dir,
    output wire            drive_data,
    output wire  [7:0]     write_data,
    output wire            cart_ctrl_oe,
    output wire            busy,
    output wire            ready,
    output wire            bank_valid,
    output wire  [8:0]     selected_bank,
    output wire  [15:0]    saved_address,
    output wire  [12:0]    saved_count,
    output wire            sample_valid,
    output wire  [11:0]    sample_index
);

    wire idle;
    wire read_end;
    wire write_end;
    wire return_end;
    wire status_eval;
    wire begin_read;
    wire begin_bank;
    wire begin_flash;
    wire begin_modify;
    wire close_erase;
    wire clear_result;
    wire next_read;
    wire finish_read;
    wire next_sequence;
    wire next_bank;
    wire finish_write;
    wire begin_poll;
    wire finish_sequence;
    wire finish_flash;
    wire finish_bank;
    wire poll_success;
    wire poll_fail;
    wire poll_retry;
    wire shift_page;
    wire LD_TIMER;
    wire DEC_TIMER;
    wire LD_SEQUENCE;
    wire INC_ADDRESS;
    wire RD_LOW;
    wire RD_HIGH;
    wire WR_LOW;
    wire WR_HIGH;
    wire DIR_WRITE;
    wire DIR_READ;
    wire DRIVE_ON;
    wire DRIVE_OFF;
    wire CAPTURE_STATUS;
    wire [4:0] timer_value;
    wire timer_zero;
    wire [8:0] pending_bank;
    wire high_part;
    wire read_last;
    wire [1:0] active_kind;
    wire [5:0] modify_step;
    wire [255:0] active_page;
    wire [15:0] target_address;
    wire [7:0] last_data;
    wire poll_match;
    wire poll_timeout;
    wire [2:0] poll_fault;
    wire [15:0] seq_address;
    wire [7:0] seq_data;
    wire seq_last;
    wire [15:0] flash_address;
    wire [7:0] flash_value;

    CART_CONTROL operations (
        .clk              (clk),
        .start           (start),
        .start_bank      (start_bank),
        .start_flash     (start_flash),
        .flash_step      (flash_step),
        .start_modify    (start_modify),
        .modify_kind     (modify_kind),
        .modify_address  (modify_address),
        .address         (address),
        .count           (count),
        .cart_ctrl_oe    (cart_ctrl_oe),
        .buffer_error    (buffer_error),
        .modify_pending  (modify_pending),
        .mapper_locked   (mapper_locked),
        .bank_valid      (bank_valid),
        .selected_bank   (selected_bank),
        .idle            (idle),
        .read_end        (read_end),
        .write_end       (write_end),
        .return_end      (return_end),
        .status_eval     (status_eval),
        .high_part       (high_part),
        .modify_step     (modify_step),
        .seq_last        (seq_last),
        .read_last       (read_last),
        .poll_match      (poll_match),
        .poll_timeout    (poll_timeout),
        .poll_fault      (poll_fault),
        .begin_read      (begin_read),
        .begin_bank      (begin_bank),
        .begin_flash     (begin_flash),
        .begin_modify    (begin_modify),
        .close_erase     (close_erase),
        .clear_result    (clear_result),
        .next_read       (next_read),
        .finish_read     (finish_read),
        .next_sequence   (next_sequence),
        .next_bank       (next_bank),
        .finish_write    (finish_write),
        .begin_poll      (begin_poll),
        .finish_sequence (finish_sequence),
        .finish_flash    (finish_flash),
        .finish_bank     (finish_bank),
        .poll_success    (poll_success),
        .poll_fail       (poll_fail),
        .poll_retry      (poll_retry),
        .shift_page      (shift_page)
    );

    BUS_CONTROL control (
        .clk            (clk),
        .timer_zero     (timer_zero),
        .begin_read     (begin_read),
        .begin_bank     (begin_bank),
        .begin_flash    (begin_flash),
        .begin_modify   (begin_modify),
        .next_read      (next_read),
        .finish_read    (finish_read),
        .next_sequence  (next_sequence),
        .next_bank      (next_bank),
        .finish_write   (finish_write),
        .begin_poll     (begin_poll),
        .poll_success   (poll_success),
        .poll_fail      (poll_fail),
        .poll_retry     (poll_retry),
        .idle           (idle),
        .read_end       (read_end),
        .write_end      (write_end),
        .return_end     (return_end),
        .status_eval    (status_eval),
        .LD_TIMER       (LD_TIMER),
        .DEC_TIMER      (DEC_TIMER),
        .LD_SEQUENCE    (LD_SEQUENCE),
        .INC_ADDRESS    (INC_ADDRESS),
        .RD_LOW         (RD_LOW),
        .RD_HIGH        (RD_HIGH),
        .WR_LOW         (WR_LOW),
        .WR_HIGH        (WR_HIGH),
        .DIR_WRITE      (DIR_WRITE),
        .DIR_READ       (DIR_READ),
        .DRIVE_ON       (DRIVE_ON),
        .DRIVE_OFF      (DRIVE_OFF),
        .CAPTURE_STATUS (CAPTURE_STATUS),
        .sample_valid   (sample_valid),
        .timer_value    (timer_value)
    );

    BUS_TIMER timer (
        .clk         (clk),
        .LD_TIMER    (LD_TIMER),
        .DEC_TIMER   (DEC_TIMER),
        .timer_value (timer_value),
        .timer_zero  (timer_zero)
    );

    BUS_DATA data (
        .clk            (clk),
        .address        (address),
        .bank           (bank),
        .begin_read     (begin_read),
        .begin_bank     (begin_bank),
        .begin_flash    (begin_flash),
        .next_bank      (next_bank),
        .begin_poll     (begin_poll),
        .LD_SEQUENCE    (LD_SEQUENCE),
        .INC_ADDRESS    (INC_ADDRESS),
        .RD_LOW         (RD_LOW),
        .RD_HIGH        (RD_HIGH),
        .WR_LOW         (WR_LOW),
        .WR_HIGH        (WR_HIGH),
        .DIR_WRITE      (DIR_WRITE),
        .DIR_READ       (DIR_READ),
        .DRIVE_ON       (DRIVE_ON),
        .DRIVE_OFF      (DRIVE_OFF),
        .seq_address    (seq_address),
        .seq_data       (seq_data),
        .flash_address  (flash_address),
        .flash_value    (flash_value),
        .pending_bank   (pending_bank),
        .target_address (target_address),
        .cart_addr      (cart_addr),
        .cart_rd_n      (cart_rd_n),
        .cart_wr_n      (cart_wr_n),
        .cart_data_dir  (cart_data_dir),
        .drive_data     (drive_data),
        .write_data     (write_data),
        .cart_ctrl_oe   (cart_ctrl_oe)
    );

    MBC5_DATA mbc5 (
        .clk           (clk),
        .bank          (bank),
        .begin_bank    (begin_bank),
        .begin_flash   (begin_flash),
        .next_bank     (next_bank),
        .finish_bank   (finish_bank),
        .pending_bank  (pending_bank),
        .high_part     (high_part),
        .bank_valid    (bank_valid),
        .selected_bank (selected_bank)
    );

    CART_READ_DATA read_data (
        .clk           (clk),
        .address       (address),
        .count         (count),
        .begin_read    (begin_read),
        .next_read     (next_read),
        .saved_address (saved_address),
        .saved_count   (saved_count),
        .sample_index  (sample_index),
        .read_last     (read_last)
    );

    NOR_DATA nor_data (
        .clk             (clk),
        .modify_kind     (modify_kind),
        .modify_address  (modify_address),
        .modify_page     (modify_page),
        .begin_modify    (begin_modify),
        .next_sequence   (next_sequence),
        .shift_page      (shift_page),
        .poll_success    (poll_success),
        .active_kind     (active_kind),
        .modify_step     (modify_step),
        .active_page     (active_page),
        .target_address  (target_address),
        .last_data       (last_data)
    );

    NOR_POLLING #(.POLL_LIMIT(POLL_LIMIT)) polling (
        .clk            (clk),
        .cart_data_in   (cart_data_in),
        .begin_poll     (begin_poll),
        .poll_retry     (poll_retry),
        .poll_fail      (poll_fail),
        .CAPTURE_STATUS (CAPTURE_STATUS),
        .last_data      (last_data),
        .poll_match     (poll_match),
        .poll_timeout   (poll_timeout),
        .poll_fault     (poll_fault),
        .buffer_error   (buffer_error)
    );

    CART_STATUS status (
        .clk             (clk),
        .clear_result    (clear_result),
        .close_erase     (close_erase),
        .begin_modify    (begin_modify),
        .begin_flash     (begin_flash),
        .begin_bank      (begin_bank),
        .begin_read      (begin_read),
        .finish_read     (finish_read),
        .begin_poll      (begin_poll),
        .finish_sequence (finish_sequence),
        .finish_flash    (finish_flash),
        .finish_bank     (finish_bank),
        .poll_fail       (poll_fail),
        .active_kind     (active_kind),
        .busy            (busy),
        .ready           (ready),
        .flash_done      (flash_done),
        .modify_pending  (modify_pending),
        .mapper_locked   (mapper_locked)
    );

    NOR_SEQUENCE sequence_table (
        .kind    (active_kind),
        .step    (modify_step),
        .target  (target_address),
        .payload (active_page[255:248]),
        .addr    (seq_address),
        .value   (seq_data),
        .last    (seq_last)
    );
    NOR_IDENTIFICATION identification (
        .flash_step    (flash_step),
        .flash_address (flash_address),
        .flash_value   (flash_value)
    );

endmodule
