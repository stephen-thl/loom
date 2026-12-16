/*--------------------------------------------------------------
 *  File Name 	: apb_master_seq_item.sv
 *  Title 		: APB master transaction item class 	
 *  Author		: sefaveske@gmail.com	
 *  Date		: 08/19/2018
 *
 *               ##     ####   #    #
 *              #  #   #       #    #
 *             #    #   ####   #    #
 *             ######       #  #    #
 *             #    #  #    #   #  #
 *             #    #   ####     ##
 * ------------------------------------------------------------*/

`ifndef _APB_MASTER_SEQ_ITEM_
`define _APB_MASTER_SEQ_ITEM_
	
class apb_master_seq_item extends apb_base_seq_item;
	`uvm_object_utils(apb_master_seq_item)
	
	//--------------------------------------------------------------------
	//	Methods
	//--------------------------------------------------------------------
	extern function new (string name = "apb_master_seq_item");
	extern function string convert2string();
endclass

// Function: new
// Definition: class constructor
function apb_master_seq_item::new (string name = "apb_master_seq_item");
	super.new(name);
endfunction 

// Function: convert2string
// Definition: this function is used to show apb_master transaction.
function string apb_master_seq_item::convert2string();
	// [changed] one-line format (original printed a multi-line banner)
	return $sformatf("%-5s addr=0x%02h data=0x%04h", apb_tr.name(), addr, data);
endfunction : convert2string


`endif
