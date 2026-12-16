// -----------------------------------------------------------------------------
// matmul_mem_pkg: env, virtual sequence and test of ENV mem
// -----------------------------------------------------------------------------
// Reused from other folders (compiled by sim/Makefile, not copied):
//   apb_common_pkg, apb_master_pkg : APB VIP master agent (from ENV apb)
//   matmul_uvm_pkg                 : ENV apb package; ENV mem uses its CSR map,
//                                    RAM base addresses (A_BASE, B_BASE,
//                                    C_BASE) and the APB sequence
//                                    matmul_apb_seq
//   mem_pkg                        : memory slave agent (this folder)
// -----------------------------------------------------------------------------

`ifndef MATMUL_MEM_PKG_SV
`define MATMUL_MEM_PKG_SV

package matmul_mem_pkg;

    import uvm_pkg::*;
    `include "uvm_macros.svh"

    import apb_common_pkg::*;
    import apb_master_pkg::*;
    import matmul_uvm_pkg::*;
    import mem_pkg::*;

    `include "matmul_mem_env.svh"
    `include "matmul_mem_vseq.svh"
    `include "matmul_mem_test.svh"

endpackage

`endif
