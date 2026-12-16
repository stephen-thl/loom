`timescale 1ns/1ps

`include "apb_defs.svh"

// -----------------------------------------------------------------------------
// apb_slave: APB register interface for the FP8 8x8 matrix multiplier
// -----------------------------------------------------------------------------
//  - zero-wait-state APB slave (PREADY tied high, no PSLVERR)
//  - register map: see apb_defs.svh
//  - control FSM IDLE -> PE_CLEAR -> RUN: a START write is accepted only in
//    IDLE; PE_CLEAR holds pe_resetn low for one cycle, RUN holds start high
//    until the core reports done
//  - DONE and FLAGS (sticky OR of the core flags during RUN) stay readable
//    until the next accepted START. While a job runs, writes to START and to
//    the configuration registers are ignored.
//
// Reset: PRESETn is the AMBA active-low reset and is used asynchronously
// here, as is usual for APB. The matmul core uses a synchronous active-high
// reset; apb_matmul_8x8_with_ram inverts PRESETn for it. Both sample PRESETn
// on PCLK edges, so releasing PRESETn synchronously (as the testbench does)
// keeps them in step.
// -----------------------------------------------------------------------------

module apb_slave (
    // APB interface
    input  logic                        PCLK,
    input  logic                        PRESETn,
    input  logic [`APB_ADDRWIDTH-1:0]   PADDR,
    input  logic                        PWRITE,
    input  logic                        PSEL,
    input  logic                        PENABLE,
    input  logic [`APB_DATAWIDTH-1:0]   PWDATA,
    output logic [`APB_DATAWIDTH-1:0]   PRDATA,
    output logic                        PREADY,

    // Matrix multiplier control signals
    output logic                        start,
    output logic                        pe_resetn,
    output logic [`MAT_ADDRWIDTH-1:0]   address_mat_a,
    output logic [`MAT_ADDRWIDTH-1:0]   address_mat_b,
    output logic [`MAT_ADDRWIDTH-1:0]   address_mat_c,
    output logic [`MAT_STRIDEWIDTH-1:0] address_stride_a,
    output logic [`MAT_STRIDEWIDTH-1:0] address_stride_b,
    output logic [`MAT_STRIDEWIDTH-1:0] address_stride_c,

    // Matrix multiplier status signals
    input  logic                        done,
    input  logic [`FP8_FLAGWIDTH-1:0]   flags
);

    // -------------------------------------------------------------------------
    // Internal state
    // -------------------------------------------------------------------------

    // Stored completion status for APB polling
    logic done_reg;

    // Accumulated FP8 exception flags
    logic [`FP8_FLAGWIDTH-1:0] flags_reg;

    // Prevents a new start until the previous done signal is cleared
    logic wait_done_clear;

    // Internal operation state
    typedef enum logic [1:0] {
        IDLE,
        PE_CLEAR,
        RUN
    } ctrl_state_t;

    ctrl_state_t ctrl_state;

    // -------------------------------------------------------------------------
    // Control outputs
    // -------------------------------------------------------------------------

    // Zero APB wait states
    assign PREADY = 1'b1;

    assign start = (ctrl_state == RUN);

    // PRESETn resets both the overall engine and the PEs. Each START also
    // asserts PE reset for one full clock period before computation begins.
    assign pe_resetn = PRESETn && (ctrl_state != PE_CLEAR);

    // -------------------------------------------------------------------------
    // Control and configuration registers
    // -------------------------------------------------------------------------

    always_ff @(posedge PCLK or negedge PRESETn) begin
        if (!PRESETn) begin
            ctrl_state       <= IDLE;
            done_reg         <= 1'b0;
            flags_reg        <= '0;
            wait_done_clear  <= 1'b0;

            address_mat_a    <= '0;
            address_mat_b    <= '0;
            address_mat_c    <= '0;
            address_stride_a <= '0;
            address_stride_b <= '0;
            address_stride_c <= '0;
        end
        else begin
            // Collect exceptions throughout the operation, including the
            // cycle in which done is asserted.
            if (ctrl_state == RUN) begin
                flags_reg <= flags_reg | flags;
            end

            // Operation complete.
            if ((ctrl_state == RUN) && done) begin
                ctrl_state      <= IDLE;
                done_reg        <= 1'b1;
                wait_done_clear <= 1'b1;
            end
            else if (ctrl_state == PE_CLEAR) begin
                // A rising edge with pe_resetn = 0 has now cleared all PEs.
                ctrl_state <= RUN;
            end

            // Do not accept a new job until the previous core done signal
            // has deasserted.
            if (wait_done_clear && !done) begin
                wait_done_clear <= 1'b0;
            end

            // APB write transaction
            if (PSEL && PENABLE && PWRITE && PREADY) begin
                case (PADDR)
                    `REG_STRT_ADDR: begin
                        if (PWDATA[0] && (ctrl_state == IDLE) &&
                            !wait_done_clear && !done) begin
                            ctrl_state <= PE_CLEAR;
                            done_reg   <= 1'b0;
                            flags_reg  <= '0;
                        end
                    end

                    // Freeze configuration during PE reset and execution.
                    `REG_MAT_A_ADDR: begin
                        if (ctrl_state == IDLE) begin
                            address_mat_a <= PWDATA[`MAT_ADDRWIDTH-1:0];
                        end
                    end

                    `REG_MAT_B_ADDR: begin
                        if (ctrl_state == IDLE) begin
                            address_mat_b <= PWDATA[`MAT_ADDRWIDTH-1:0];
                        end
                    end

                    `REG_MAT_C_ADDR: begin
                        if (ctrl_state == IDLE) begin
                            address_mat_c <= PWDATA[`MAT_ADDRWIDTH-1:0];
                        end
                    end

                    `REG_STRIDE_A_ADDR: begin
                        if (ctrl_state == IDLE) begin
                            address_stride_a <=
                                PWDATA[`MAT_STRIDEWIDTH-1:0];
                        end
                    end

                    `REG_STRIDE_B_ADDR: begin
                        if (ctrl_state == IDLE) begin
                            address_stride_b <=
                                PWDATA[`MAT_STRIDEWIDTH-1:0];
                        end
                    end

                    `REG_STRIDE_C_ADDR: begin
                        if (ctrl_state == IDLE) begin
                            address_stride_c <=
                                PWDATA[`MAT_STRIDEWIDTH-1:0];
                        end
                    end

                    default: begin
                    end
                endcase
            end
        end
    end

    // -------------------------------------------------------------------------
    // APB readback
    // -------------------------------------------------------------------------

    always_comb begin
        PRDATA = '0;

        if (PSEL && !PWRITE) begin
            case (PADDR)
                `REG_MAT_A_ADDR:
                    PRDATA = `APB_DATAWIDTH'(address_mat_a);

                `REG_MAT_B_ADDR:
                    PRDATA = `APB_DATAWIDTH'(address_mat_b);

                `REG_MAT_C_ADDR:
                    PRDATA = `APB_DATAWIDTH'(address_mat_c);

                `REG_STRIDE_A_ADDR:
                    PRDATA = `APB_DATAWIDTH'(address_stride_a);

                `REG_STRIDE_B_ADDR:
                    PRDATA = `APB_DATAWIDTH'(address_stride_b);

                `REG_STRIDE_C_ADDR:
                    PRDATA = `APB_DATAWIDTH'(address_stride_c);

                `REG_DONE_ADDR:
                    PRDATA = `APB_DATAWIDTH'(done_reg);

                `REG_FLAGS_ADDR:
                    PRDATA = `APB_DATAWIDTH'(flags_reg);

                default:
                    PRDATA = '0;
            endcase
        end
    end

endmodule
