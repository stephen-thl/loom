// -----------------------------------------------------------------------------
// matmul_uvm_pkg: env, APB sequence and test for apb_matmul_4x4_with_ram
// -----------------------------------------------------------------------------
// UVM classes of ENV apb.
// Only the APB master agent from apb_vip (apb_master_pkg) is used.
// -----------------------------------------------------------------------------

`ifndef MATMUL_UVM_PKG_SV
`define MATMUL_UVM_PKG_SV

package matmul_uvm_pkg;

    import uvm_pkg::*;
    `include "uvm_macros.svh"

    import apb_common_pkg::*;
    import apb_master_pkg::*;

    // -------------------------------------------------------------------------
    // CSR map of apb_slave (same values as rtl/apb_slave.sv)
    // -------------------------------------------------------------------------

    localparam bit [7:0] CSR_START    = 8'h00;
    localparam bit [7:0] CSR_A_BASE   = 8'h02;
    localparam bit [7:0] CSR_B_BASE   = 8'h04;
    localparam bit [7:0] CSR_C_BASE   = 8'h06;
    localparam bit [7:0] CSR_A_STRIDE = 8'h08;
    localparam bit [7:0] CSR_B_STRIDE = 8'h0A;
    localparam bit [7:0] CSR_C_STRIDE = 8'h0C;
    localparam bit [7:0] CSR_DONE     = 8'h0E;
    localparam bit [7:0] CSR_FLAGS    = 8'h10;

    // -------------------------------------------------------------------------
    // Matrix RAM layout shared by the sequence (APB side) and the testbench
    // module (RAM loading / C checking side)
    // -------------------------------------------------------------------------

    localparam bit [9:0] A_BASE = 10'h010;
    localparam bit [9:0] B_BASE = 10'h020;
    localparam bit [9:0] C_BASE = 10'h030;

    localparam int NUM_JOBS = 4;

    `include "matmul_apb_seq.svh"
    `include "matmul_apb_env.svh"
    `include "matmul_apb_test.svh"

endpackage

`endif
