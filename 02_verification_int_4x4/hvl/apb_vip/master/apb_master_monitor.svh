/*--------------------------------------------------------------
 *  File Name 	: apb_master_monitor.svh
 *  Title 		: APB master monitor class 
 *  Author		: sefaveske@gmail.com	
 *  Date		: 08/19/2018
 *  
 *
 *               ##     ####   #    #
 *              #  #   #       #    #
 *             #    #   ####   #    #
 *             ######       #  #    #
 *             #    #  #    #   #  #
 *             #    #   ####     ##
 * ------------------------------------------------------------*/

`ifndef _APB_MASTER_MONITOR_
`define _APB_MASTER_MONITOR_

class apb_master_monitor extends uvm_monitor;
	`uvm_component_utils(apb_master_monitor)

	virtual apb_if vif;
	uvm_analysis_port#(apb_master_seq_item) ap;
	
	apb_master_seq_item tr;
	
	//------------------------------------------
	// Cover Group(s)
	//------------------------------------------
	covergroup apb_cov;
		OPCODE: coverpoint tr.apb_tr {
			bins WRITE = {apb_base_seq_item::WRITE};
			bins READ  = {apb_base_seq_item::READ};
		}
	endgroup	
	
	//--------------------------------------------------------------------
	//	Methods
	//--------------------------------------------------------------------
	extern function new(string name , uvm_component parent );
	extern virtual function void build_phase(uvm_phase phase);
	extern virtual task run_phase(uvm_phase phase);
endclass


// Function: new
// Definition: class constructor
function apb_master_monitor::new(string name, uvm_component parent);
	super.new(name, parent);
	ap = new("ap", this);
	apb_cov = new();
endfunction: new

// Function: build_phase
// Definition: standard uvm_phase
function void apb_master_monitor::build_phase(uvm_phase phase);
	super.build_phase(phase);
	if (!uvm_config_db#(virtual apb_if)::get(this, "", "apb_vif", vif)) begin
		`uvm_fatal(get_full_name(), "No virtual interface specified for apb_master_driver")
	end 
		
endfunction: build_phase

// Task: run_phase
// Definition: standard uvm_phase
// [changed] Sample on the falling edge. The DUT works on posedge and the
// driver changes signals on negedge, so at every negedge the monitor sees
// exactly the values the DUT sampled at the preceding posedge. A transfer
// is complete when PSEL, PENABLE and PREADY are all high.
task apb_master_monitor::run_phase(uvm_phase phase);
	forever begin
		@(negedge vif.PCLK);
		if (vif.PRESET_N !== 1'b1)
			continue;

		if (vif.PSEL === 1'b1 && vif.PENABLE === 1'b1 && vif.PREADY === 1'b1) begin
			tr = apb_master_seq_item::type_id::create("tr", this);
			tr.apb_tr = (vif.PWRITE === 1'b1) ? apb_base_seq_item::WRITE
			                                  : apb_base_seq_item::READ;
			tr.addr   = vif.PADDR;
			tr.data   = (vif.PWRITE === 1'b1) ? vif.PWDATA : vif.PRDATA;

			`uvm_info("APB_MASTER_MONITOR", {"Observed: ", tr.convert2string()}, UVM_HIGH)

			apb_cov.sample();
			ap.write(tr);
		end
	end
endtask


`endif
