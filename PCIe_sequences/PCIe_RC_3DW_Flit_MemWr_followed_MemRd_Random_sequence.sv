//=========================================================================================
// File         : PCIe_RC_3DW_Flit_MemWr_followed_MemRd_Random_sequence.sv
// Project      : PCIE_Gen6
// Description  : PCIe_sequences/PCIe_RC_3DW_Flit_MemWr_followed_MemRd_Random_sequence.sv
// Author       :
// Date         : 2026-09-09
//=========================================================================================

/**********************************************************************************************************************
* Copyright by the SILICIOM TECHNOLOGIES PVT LTD,
* By using, accessing or downloading any part of this file/document,  including by copying, saving,
* distributing, displaying or preparing derivatives of,
* you agree to be and are bound to the terms of the SILICIOM TECHNOLOGIES PVT LTD license agreement.
* All other rights reserved.
***********************************************************************************************************************/

////////////////////////////////////////////////////////////////
// FILE:  PCIe_RC_3DW_Flit_MemWr_followed_MemRd_Random_sequence.sv
// DESC:  3DW-header MemWr immediately followed by MemRd to the same address, Flit mode, random.
//
//        Sends num_txns TLPs (random 4..16, or +NUM_TXNS=<n>), each with a
//        random address (inside one random 4 KB page), random length
//        (2..128 DW) and its own tag. Requests are not waited for one
//        by one, so many of them are outstanding at the same time.
////////////////////////////////////////////////////////////////

class PCIe_RC_3DW_Flit_MemWr_followed_MemRd_Random_sequence extends PCIe_RC_Flit_Random_base_sequence;

  `uvm_object_utils(PCIe_RC_3DW_Flit_MemWr_followed_MemRd_Random_sequence)

  function new(string name="PCIe_RC_3DW_Flit_MemWr_followed_MemRd_Random_sequence");
    super.new(name);
  endfunction

  task body();
    bit [`PCIe_TL_ADDR_W-1:0] rnd_addr;
    bit [`PCIe_TL_TAG_W-1:0]  rnd_tag;
    int unsigned              rnd_len;

    `uvm_info("3DW_FLIT_MEMWR_FOLLOWED_","ENTERED_INTO_3DW_FLIT_MEMWR_FOLLOWED__SEQUENCE_BODY", UVM_LOW)

    start_random_run(.use_4dw(1'b0));

    for (int i = 0; i < num_txns; i++) begin
      rnd_len  = $urandom_range(2, 128);
      rnd_addr = get_rand_addr(rnd_len);

      // ---- Memory Write ----
      rnd_tag  = get_next_tag();

      pcie_seq_item = PCIe_sequence_item::type_id::create($sformatf("pcie_seq_item_%0d", i));
      start_item(pcie_seq_item);
      if (!pcie_seq_item.randomize() with {
           // LTSSM information
           electrical_idle_test == 1'b0;
           no_receiver_test     == 1'b0;
           tx_elec_idle         == 1'b1;
           pkt_mode             == FLIT;

           txn_type == PCIe_TL_MEM;
           dir      == PCIe_TL_WRITE;

           mem_locked     == 1'b0;
           mem_deferrable == 1'b0;

           address == local::rnd_addr;   // random, inside the 4 KB page
           length  == local::rnd_len;    // random length
           tag     == local::rnd_tag;    // new tag for every request

           requester_id == 16'h0100;
           attr         == 3'b110;      // [ATTR] IDO = 1 and RO = 1 (attr[2:0] = {IDO, RO, NS})

           // Fields belonging to other transaction categories MUST be zero for a MEM transaction
           cfg_reg_num          == '0;
           cfg_ext_reg_num      == '0;
           cfg_bus_num          == '0;
           cfg_dev_num          == '0;
           cfg_fn_num           == '0;
           cfg_type1            == 1'b0;
           io_data              == '0;
           msg_code             == '0;
           msg_route            == PCIe_MSG_ROUTE_TO_RC;
           msg_has_data         == 1'b0;
         })
        `uvm_error("3DW_FLIT_MEMWR_FOLLOWED_MEMRD_RANDOM","randomize failed for mwr")

      `uvm_info("TL_MWR",$sformatf("Sending_3DW_Flit_MemWr (Random) - part of Wr followed by Rd [%0d/%0d] addr=0x%0h len=%0d tag=0x%0h", i+1, num_txns, rnd_addr, rnd_len, rnd_tag), UVM_LOW)
      if (uvm_top.uvm_report_enabled(UVM_HIGH, UVM_INFO, "ITEM_PRINT")) pcie_seq_item.print();

      finish_item(pcie_seq_item);

      // ---- Memory Read of the same address / length (read-back) ----
      rnd_tag  = get_next_tag();

      pcie_seq_item = PCIe_sequence_item::type_id::create($sformatf("pcie_seq_item_%0d", i));
      start_item(pcie_seq_item);
      if (!pcie_seq_item.randomize() with {
           // LTSSM information
           electrical_idle_test == 1'b0;
           no_receiver_test     == 1'b0;
           tx_elec_idle         == 1'b1;
           pkt_mode             == FLIT;

           txn_type == PCIe_TL_MEM;
           dir      == PCIe_TL_READ;

           mem_locked     == 1'b0;
           mem_deferrable == 1'b0;

           address == local::rnd_addr;   // random, inside the 4 KB page
           length  == local::rnd_len;    // random length
           tag     == local::rnd_tag;    // new tag for every request

          //requester_id == 16'h0200; //different requester id

           requester_id == 16'h0100;
           attr         == 3'b110;      // [ATTR] IDO = 1 and RO = 1 (attr[2:0] = {IDO, RO, NS})

           // Fields belonging to other transaction categories MUST be zero for a MEM transaction
           cfg_reg_num          == '0;
           cfg_ext_reg_num      == '0;
           cfg_bus_num          == '0;
           cfg_dev_num          == '0;
           cfg_fn_num           == '0;
           cfg_type1            == 1'b0;
           io_data              == '0;
           msg_code             == '0;
           msg_route            == PCIe_MSG_ROUTE_TO_RC;
           msg_has_data         == 1'b0;
         })
        `uvm_error("3DW_FLIT_MEMWR_FOLLOWED_MEMRD_RANDOM","randomize failed for mrd")

      `uvm_info("TL_MRD",$sformatf("Sending_3DW_Flit_MemRd (Random) - readback of prior MemWr [%0d/%0d] addr=0x%0h len=%0d tag=0x%0h", i+1, num_txns, rnd_addr, rnd_len, rnd_tag), UVM_LOW)
      if (uvm_top.uvm_report_enabled(UVM_HIGH, UVM_INFO, "ITEM_PRINT")) pcie_seq_item.print();

      finish_item(pcie_seq_item);
    end

    // all requests are sent : now wait for every completion
    wait_for_all_completions();

    `uvm_info("3DW_FLIT_MEMWR_FOLLOWED_","EXIT_FROM_3DW_FLIT_MEMWR_FOLLOWED__SEQUENCE_BODY", UVM_LOW)
  endtask

endclass
