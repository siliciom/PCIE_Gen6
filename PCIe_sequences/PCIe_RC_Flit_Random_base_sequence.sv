//=========================================================================================
// File         : PCIe_RC_Flit_Random_base_sequence.sv
// Project      : PCIE_Gen6
// Description  : PCIe_sequences/PCIe_RC_Flit_Random_base_sequence.sv
// Author       :
// Date         : 2026-12-18
//=========================================================================================

/**********************************************************************************************************************
* Copyright by the SILICIOM TECHNOLOGIES PVT LTD,
* By using, accessing or downloading any part of this file/document,  including by copying, saving,
* distributing, displaying or preparing derivatives of,
* you agree to be and are bound to the terms of the SILICIOM TECHNOLOGIES PVT LTD license agreement.
* All other rights reserved.
***********************************************************************************************************************/

////////////////////////////////////////////////////////////////
// FILE:  PCIe_RC_Flit_Random_base_sequence.sv
// DESC:  Common helper for the Flit Mode Memory "_Random" sequences.
//
//        Every Flit Memory Random sequence extends this class and gets:
//          1. num_txns        : how many TLPs to send in one run
//                               (random 4..16, or +NUM_TXNS=<n>)
//          2. get_rand_addr() : random DW aligned address that never
//                               crosses a 4 KB boundary
//          3. get_next_tag()  : a new tag for every request, so many
//                               requests can be outstanding together
//          4. wait_for_all_completions() : waits until every
//                               Non-Posted request of this run got
//                               its completion
//
//        Address rule : one random 4 KB page is picked per run and all
//        TLPs of that run go inside this page. The EP memory model is
//        4 KB deep, so this keeps the RC read-back check correct.
//          3DW sequence -> page below 4 GB  (32-bit address)
//          4DW sequence -> page above 4 GB  (64-bit address)
////////////////////////////////////////////////////////////////

class PCIe_RC_Flit_Random_base_sequence extends PCIe_RC_controller_base_sequence;

  `uvm_object_utils(PCIe_RC_Flit_Random_base_sequence)

  // ---- knobs ---------------------------------------------------------------
  int unsigned min_txns = 4;      // fewest TLPs in one run
  int unsigned max_txns = 16;     // most   TLPs in one run
  int unsigned tag_step = 8;      // gap between tags (a split DMWr uses tag, tag+1, ...)
  int unsigned cpl_timeout_ns = 200000;

  // ---- values for the current run -----------------------------------------
  int unsigned             num_txns;
  bit [63:0]               page_base;   // 4 KB aligned
  bit [`PCIe_TL_TAG_W-1:0] next_tag;

  PCIe_RC_TL_model         rc_tl;          // RC TL handle : to see open requests
  int unsigned             open_at_start;  // requests already open before this run

  function new(string name="PCIe_RC_Flit_Random_base_sequence");
    super.new(name);
  endfunction

  //--------------------------------------------------------------------------
  // start_random_run : call once at the start of body()
  //--------------------------------------------------------------------------
  function void start_random_run(bit use_4dw);
    // number of TLPs
    if (!$value$plusargs("NUM_TXNS=%d", num_txns))
      num_txns = $urandom_range(min_txns, max_txns);
    if (num_txns == 0) num_txns = 1;

    // one random 4 KB page
    page_base        = '0;
    page_base[31:12] = $urandom;
    if (use_4dw)
      page_base[63:32] = $urandom_range(32'h0000_0001, 32'hFFFF_FFFF);

    // RC TL handle (used to wait for the completions)
    if (rc_tl == null)
      void'(uvm_config_db#(PCIe_RC_TL_model)::get(m_sequencer, "", "rc_tl_model", rc_tl));
    open_at_start = (rc_tl != null) ? rc_tl.n_outstanding() : 0;

    // first tag (not 0)
    next_tag = $urandom_range(1, (1 << `PCIe_TL_TAG_W) - 1);

    `uvm_info("FLIT_RANDOM", $sformatf("RANDOM_RUN : %s  num_txns=%0d  page=0x%016h  first_tag=0x%0h",
              use_4dw ? "4DW" : "3DW", num_txns, page_base, next_tag), UVM_LOW)
  endfunction

  //--------------------------------------------------------------------------
  // get_rand_addr : random DW aligned address in the page, addr + len stays
  //                 inside the same 4 KB (1024 DW) page
  //--------------------------------------------------------------------------
  function bit [63:0] get_rand_addr(int unsigned len_dw);
    int unsigned offset_dw;
    if (len_dw > 1024) len_dw = 1024;
    offset_dw = $urandom_range(0, 1024 - len_dw);
    return page_base + (64'(offset_dw) << 2);
  endfunction

  //--------------------------------------------------------------------------
  // get_next_tag : new tag for every request
  //--------------------------------------------------------------------------
  function bit [`PCIe_TL_TAG_W-1:0] get_next_tag();
    get_next_tag = next_tag;
    next_tag     = next_tag + tag_step;
    if (next_tag == 0) next_tag = 1;
  endfunction

  //--------------------------------------------------------------------------
  // wait_for_all_completions : wait until the RC has no open request
  //--------------------------------------------------------------------------
  task wait_for_all_completions();
    if (rc_tl == null) begin
      `uvm_warning("FLIT_RANDOM", "rc_tl_model not found : not waiting for completions")
      return;
    end

    fork begin
      fork
        while (rc_tl.n_outstanding() > open_at_start) #100ns;
        #(cpl_timeout_ns * 1ns);
      join_any
      disable fork;
    end join

    if (rc_tl.n_outstanding() > open_at_start)
      `uvm_error("FLIT_RANDOM", $sformatf("COMPLETION_TIMEOUT : %0d request(s) still open after %0d ns",
                 rc_tl.n_outstanding() - open_at_start, cpl_timeout_ns))
    else
      `uvm_info("FLIT_RANDOM", "ALL_REQUESTS_COMPLETED", UVM_LOW)
  endtask

endclass
