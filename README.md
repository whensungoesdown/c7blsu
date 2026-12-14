# c7blsu — Load/Store Unit of cpu7b

c7blsu executes loads and stores for the cpu7b LA32R core. It takes a
one-cycle request pulse from the EXU control logic (ECL) in the E stage,
computes the effective address, checks alignment, translates the address
(direct address mode, DMW0/DMW1, or the 32-entry DTLB), raises address and
TLB exceptions, and issues one uncached read to the BIU or pushes the
store into the store buffer (STB), which writes it to the BIU. Read data is
extracted and sign/zero extended, or forwarded from the STB. There is no
data cache. The core stalls for each access until the LSU ends it, so only
one access is in the LS stages, but up to `STB_DEPTH` finished stores can
wait in the STB. The LSU also owns the DTLB and serves TLBSRCH, TLBWR,
TLBFILL, TLBRD and INVTLB for it.

```
              ECL (E stage): valid / op / base / offset / wdata / ibar / dbar
                              |
                              v
  +-------------+   +----------------+   +---------+   +-----------------+   +-----------+
  | E (_e)      |-->| LS1 _ls1 regs  |-->| c7btlb  |-->| LS2 _ls2 regs   |-->| LS3       |
  | addr, ALE,  |   | DA/DMW match,  |   | (DTLB)  |   | paddr, MAT, BIU |   | extract,  |
  | LL/SC, bar  |   | tlb_s_vld_ls1  |   | 1 cycle |   | rd req, STB push|   | extend    |
  +-------------+   +----------------+   +---------+   +-----------------+   +-----------+
        |                                     |              |      ^             |
        v                                     v              v      | fwd         v
  ALE, sc/ibar/dbar fin,          TLBR/PIL/PIS/PPI/PME   +-----------------+  data_valid /
  LLBit set/clr -> ECL/CSR        + badv -> ECL          | c7blsu_stb      |  wr_fin /
                                                         | STB_DEPTH stores|  bus error
                                                         +-----------------+  -> ECL
                                                                  |
                                                                  v BIU write port
```

## Files

| File | Module | Purpose |
|---|---|---|
| `rtl/c7blsu.v` | `c7blsu` | Top: address generation, ALE, translation, DTLB instance, MAT and ordering, BIU read request, STB push and load check, load data alignment, LL/SC |
| `rtl/c7blsu_stb.v` | `c7blsu_stb` | Store buffer: in-order queue of translated stores, drains to the BIU write port, load hit/forward check, asynchronous write error |
| `rtl/c7blsu_defs.v` | | 7-bit LSU opcode encodings (`LLSU_*`) |
| `rtl/lib/swrvr_clib.v`, `rtl/lib/swrvr_dlib.v` | | Flop and mux library (`dffrl_ns`, `dffe_ns`, `dffrle_ns`, ...) |
| `flist/`, `tb/`, `simulation/` | | File lists, testbenches (`tb_c7blsu.v`, store, load and STB tops), test scripts (`test1_store`, `test2_load`, `test3_stb`, `test4_stb_err`) |

The DTLB is an instance of `c7btlb` (`u_dtlb`, `../c7btlb/rtl/c7btlb.v`,
included through `flist/sim.files`), the same module as the ITLB.

## Pipeline stages

The suffix of every LSU signal names the stage in which it is valid:

```
   E   : ecl_lsu_*_e pulse for one cycle. Address add, decode, ALE,
         LLBit set/clear, sc_fin, ibar_fin, dbar_fin (all _e wires;
         ibar/dbar_fin wait until the STB is empty).
   LS1 : E registered. DTLB search with lsu_addr_ls1.
   LS2 : DTLB result, TLB exceptions, MAT. A load is checked against
         the STB and forwarded, held, or sent to the BIU (the request
         lsu_biu_rd_req_ls2 is registered and held until the ack). A
         store is pushed into the STB.
   LS3 : BIU read ack or STB forward captures _ls2 into _ls3; read data.

   Every stage register is enabled by the previous stage's valid (LS3 by
   the BIU ack), so its value is held while the core is stalled.

   ALE is detected in E and the request goes no further: lsu_valid_ls1
   stays low, so no DTLB search and no BIU request follow.
```

Cycle 0 is the EXU E cycle in which `ecl_lsu_valid_e` is 1.

### E (cycle 0): `_e` wires

Combinational from the ECL inputs; there is no LSU register in this stage.

- Address: `lsu_addr_e = ecl_lsu_base_e + ecl_lsu_offset_e`,
  `lsu_shift_e = lsu_addr_e[2:0]`.
- Decode of `ecl_lsu_op_e` into size classes, `lsu_load_e`,
  `lsu_store_e`, `lsu_align_mode_e`, and the store data and strobes
  `lsu_wdata_e` / `lsu_wstrb_e`.
- ALE check on `lsu_addr_e`.
- Operations that end in E, all outputs to the EXU or CSR in this cycle:

| Output | Value | Used by |
|---|---|---|
| `lsu_ecl_except_ale_e` / `_badv_e` | `lsu_ale_e & lsu_valid_e`, `lsu_addr_e` | EXU `flush`, ECL `lsu_end`, registered to `lsu_except_ale_m` |
| `lsu_ecl_ibar_fin_e` | IBAR and STB empty (in E, or later while it drains) | ECL `lsu_end` |
| `lsu_ecl_dbar_fin_e` | DBAR and STB empty (in E, or later while it drains) | ECL `lsu_end` |
| `lsu_ecl_sc_fin_e` | `SC.W & lsu_valid_e & ~llb` | ECL `lsu_end`, registered to `lsu_sc_fin_m` |
| `lsu_csr_llb_set_e` | `LL.W & lsu_valid_e` | CSR LLBit |
| `lsu_csr_llb_clr_e` | `SC.W & lsu_valid_e & llb` | CSR LLBit |

Because these end in E, an ALE or failing SC.W does not stall the core.
IBAR and DBAR do not stall it either when the STB is empty; otherwise they
stall it until the STB has drained (`ibar_wait_q`, `dbar_wait_q`).

### LS1 (cycle 1): `_ls1` registers

- `lsu_valid_ls1 <= lsu_valid_e & ~lsu_ale_e`. The E values are registered
  with enable `lsu_valid_e`: `lsu_addr_ls1`, `lsu_shift_ls1`,
  `lsu_load_ls1`, `lsu_store_ls1`, `lsu_iocsr_ls1`, `lsu_wdata_ls1`,
  `lsu_wstrb_ls1`, `lsu_align_mode_ls1`, and `lsu_scw_q` (`lsu_sc`).
- DMW match on `lsu_addr_ls1[31:29]` (`match_dmw0_ls1`, `match_dmw1_ls1`).
- DTLB search: `tlb_s_vld_ls1` for a load or store in PG mode without a DMW
  hit, key `lsu_addr_ls1[31:12]` and `CSR.ASID`. The DTLB latches the key
  at the end of the cycle.

### LS2 (cycle 2 .. BIU ack): `_ls2` registers

- `lsu_valid_ls2 <= lsu_valid_ls1`, and the LS1 values are registered with
  enable `lsu_valid_ls1` (`lsu_addr_ls2`, `lsu_load_ls2`, ...).
- `tlb_res_vld_ls2 <= tlb_s_vld_ls1` qualifies the DTLB result. The TLB
  exceptions TLBR/PIL/PIS/PPI/PME are decided in cycle 2.
- `lsu_paddr_ls2`: DA, DMW0, DMW1 or DTLB physical address, and the MAT
  (`lsu_mat_ls2`) that decides whether the access is strongly ordered.
- A load is checked against the STB: forwarded (`ld_fwd_ls2`), held
  (`ld_wait_q`), or sent to the BIU (`ld_issue_ls2`); the request register
  drives `lsu_biu_rd_req_ls2` from the next cycle until the BIU acks.
- A store is pushed into the STB (`stb_push_ls2`), or held while it is full
  (`st_wait_q`). A buffered store ends here; a strongly-ordered one ends
  when the STB is empty. The STB drives `lsu_biu_wr_req_ls2`.
- A TLB exception stops the access here. The
  `_ls2` values stay stable while waiting because the core is stalled.

### LS3 (BIU ack .. data / finish): `_ls3` registers

- `lsu_addr_ls3`, `lsu_shift_ls3` and `lsu_align_mode_ls3` are captured on
  `biu_lsu_rd_ack_ls2` or on an STB forward.
- Load data (`biu_lsu_data_ls3`, or the forwarded STB data one cycle after
  LS2) is extracted and extended combinationally and returned with
  `lsu_ecl_data_valid_ls3`. Bus faults end the access with
  `lsu_ecl_except_buserr_ls3`.

The stages are not a throughput pipeline: the core stalls until the LSU
ends the access, so each register holds the single in-flight request.

> The BIU request timelines, the store path and some notes below describe
> the LSU without the STB (they are the `STB_BUFFER` = 0 view of a load).
> "Store buffer" at the end describes the current store, ordering and
> barrier behaviour.

## Address generation

`lsu_addr_e = ecl_lsu_base_e + ecl_lsu_offset_e`. In the EXU `base` is
`rs1` (bypassed), `offset` is `rs2` for indexed forms (`lsu_double_read_e`)
or the shifted immediate otherwise, and `wdata` is `rs2`. `lsu_shift_e =
addr[2:0]` is carried to LS1, LS2 and LS3 for lane selection and
extraction.

Op decoding groups opcodes into size classes:

| Class | Opcodes |
|---|---|
| byte load `lsu_lb` | LD.B, LDX.B, LDGT.B, LDLE.B, IOCSRRD.B, PRELD, PRELDX |
| `lsu_lbu` / `lsu_lhu` / `lsu_lwu` | LD(X).BU / LD(X).HU / LD(X).WU |
| `lsu_lh` / `lsu_lw` | LD/LDX/LDGT/LDLE/IOCSRRD .H / .W |
| `lsu_sb` / `lsu_sh` | ST/STX/STGT/STLE/IOCSRWR .B / .H |
| `lsu_sw` | ST/STX/STGT/STLE/IOCSRWR .W and all AM*.W |
| `lsu_ld` / `lsu_sd` | .D forms and all AM*.D |
| LL/SC | LL.W, LL.D, SC.W, SC.D |

`lsu_load_e` = any load class including LL. `lsu_store_e` = any store
class, with SC.W/SC.D counted as a store only when `csr_lsu_llb` is 1.

## Alignment check (ALE)

Computed combinationally in E:

| Access | Condition for ALE |
|---|---|
| .D, AM*.D, LL.D, SC.D | `addr[2:0] != 0` |
| .W, .WU, AM*.W, LL.W, SC.W | `addr[1:0] != 0` |
| .H, .HU | `addr[0] != 0` |
| byte, PRELD | never |

`lsu_ecl_except_ale_e = lsu_ale_e & lsu_valid_e`, BADV is `lsu_addr_e`
(virtual address). ALE gates the input of `lsu_valid_ls1`
(`din = lsu_valid_e & ~lsu_ale_e`), so no translation and no BIU request
follow. The EXU puts `lsu_except_ale_e` into `flush` directly and
registers it to `lsu_except_ale_m`, which merges into the M-stage exception
(`c7bexu.v`).

## Address translation

`lsu_paddr_ls2` selects the physical address from `lsu_addr_ls2`:

| Mode | Condition | Physical address |
|---|---|---|
| DA | `csr_lsu_crmd_da` = 1 | `lsu_addr_ls2 & 0x1FFFFFFF` |
| DMW0 | not DA, `addr[31:29] == dmw0_vseg` | `{dmw0_pseg, addr[28:0]}` |
| DMW1 | not DA, no DMW0 hit, `addr[31:29] == dmw1_vseg` | `{dmw1_pseg, addr[28:0]}` |
| DTLB | not DA, no DMW hit | `{tlb_s_pfn, addr[11:0]}` |

DMW0 has priority over DMW1. The DTLB is searched in LS1 only when

```verilog
tlb_s_vld_ls1 = lsu_valid_ls1 & (lsu_load_ls1 | lsu_store_ls1) & pg_mode & ~(match_dmw0_ls1 | match_dmw1_ls1);
// pg_mode = ~DA & PG
// key: vppn = addr_ls1[31:13], odd_page = addr_ls1[12], asid = CSR.ASID.ASID
```

DTLB match (`c7btlb.v`): `vppn` equal, (`asid` equal or `G`), and `E`. The
lowest matching index wins (`enc32`). The odd/even page selects V, D, MAT,
PLV and PPN.

### DTLB timing

`c7btlb` takes **one cycle** per search. The search inputs are latched into
`s_vppn_g`, `s_odd_page_g`, `s_asid_g`, `s_vld_g`, and `s_found` / `s_v` /
`s_d` / `s_plv` / `s_pfn` are combinational from the latched values. The LSU
keeps a matching flag `tlb_res_vld_ls2 <= tlb_s_vld_ls1` to qualify the
result.

```
cycle            1 (LS1)            2 (LS2)
lsu_valid_ls1    1                  0
lsu_valid_ls2    0                  1
tlb_s_vld_ls1    1                  0
s_vppn           addr_ls1[31:13]    x
tlb_res_vld_ls2  0                  1
s_found          -                  result for addr_ls1 (= addr_ls2)
```

Because the search inputs are only reloaded when `s_vld` is high, `s_pfn`
stays stable while the request waits for the BIU.

The BIU request is armed from `lsu_valid_ls2` (cycle 2) for every mode,
including DA and DMW hits that do not use the DTLB. The request register
drives the BIU from cycle 3.

## BIU request

### Signals

```verilog
// read
biu_rd_req_in = ~(biu_lsu_rd_ack_ls2 | tlbr | pil | ppi)
                & ((lsu_valid_ls2 & lsu_load_ls2) | biu_rd_req_q);
lsu_biu_rd_req_ls2  = biu_rd_req_q;
lsu_biu_rd_addr_ls2 = lsu_paddr_ls2;

// write
biu_wr_req_in = ~(biu_lsu_wr_ack_ls2 | tlbr | pis | ppi | pme)
                & ((lsu_valid_ls2 & lsu_store_ls2) | biu_wr_req_q);
lsu_biu_wr_req_ls2  = biu_wr_req_q;
lsu_biu_wr_addr_ls2 = lsu_paddr_ls2;
lsu_biu_wr_data_ls2 = paddr[2] ? {wdata_ls2, 32'b0} : {32'b0, wdata_ls2};
lsu_biu_wr_strb_ls2 = paddr[2] ? {wstrb_ls2, 4'b0}  : {4'b0, wstrb_ls2};

lsu_ecl_wr_fin_ls3 = biu_lsu_wr_fin_ls3;
```

The request is a registered level held until the ack cycle and drops the
cycle after (option 2 in the source comment).

In the top level (`c7b.v:172-177, 282-290`) the single LSU write request
drives both the BIU AW and W requests, `last` is 1, and `biu_lsu_wr_ack` is
`biu_lsu_wr_aw_ack & biu_lsu_wr_aw_ack`. `biu_lsu_wr_fin` is the BIU
`write_done` (B response). The BIU read arbiter gives the LSU priority and
acks combinationally (`axi_ar_ready & lsu_select & ~busy_q`,
`c7bbiu_rd_arb.v:99`).

In the timelines below cycle 0 is the E stage where `ecl_lsu_valid_e`
pulses, `A` is the BIU ack cycle (A >= 3) and `D` the data/finish cycle
(D > A). BIU wait cycles depend on the BIU/AXI.

### Timeline: load, DA or DMW (BIU read)

```
cycle                   0     1     2     3 .. A      A+1 .. D-1   D
ecl_lsu_valid_e         1     0     0     0           0            0
lsu_valid_ls1           0     1     0     0           0            0
lsu_valid_ls2           0     0     1     0           0            0
biu_rd_req_in           0     0     1     1 (0 in A)  0            0
lsu_biu_rd_req_ls2      0     0     0     1           0            0
biu_lsu_rd_ack_ls2      0     0     0     1 in A      0            0
_ls3 regs               -     -     -     load in A   held         held
lsu_ecl_data_valid_ls3  0     0     0     0           0            1
ECL stall               1     1     1     1           1            ends
```

- 0: address add and ALE check; the `_ls1` registers load at the end of
  the cycle.
- 1: the `_ls2` registers load.
- 2: `lsu_valid_ls2` sets `biu_rd_req_in`.
- 3 .. A: request held until the BIU acks; `_ls3` registers load in A.
- D: `biu_lsu_data_valid_ls3`; data is extracted combinationally and
  written into `rd_data_m` (`c7bexu.v`).

### Timeline: store (BIU AW/W/B)

```
cycle                   0     1     2     3 .. A      A+1 .. D-1   D
ecl_lsu_valid_e         1     0     0     0           0            0
lsu_valid_ls1           0     1     0     0           0            0
lsu_valid_ls2           0     0     1     0           0            0
lsu_biu_wr_req_ls2      0     0     0     1           0            0
wr_addr/data/strb       -     -     -     paddr, lane by paddr[2]
biu_lsu_wr_ack_ls2      0     0     0     1 in A      0            0
biu_lsu_wr_fin_ls3 (B)  0     0     0     0           0            1
lsu_ecl_wr_fin_ls3      0     0     0     0           0            1
```

- 0: strobes and data replicated (see Store data), `_ls1` registers load.
- 3 .. A: AW and W requests driven together; ack is the AW ack.
- D: B response, `lsu_ecl_wr_fin_ls3` ends the ECL stall.

### Timeline: DTLB-mapped load (hit, V=1, PLV ok)

```
cycle                   0     1        2                 3 .. A    D
lsu_valid_ls1           0     1        0                 0         0
tlb_s_vld_ls1           0     1        0                 0         0
tlb_res_vld_ls2/s_vld_g 0     0        1                 0         0
tlb_s_found, s_v        -     -        1, 1              -         -
lsu_paddr_ls2           -     -        {pfn,addr[11:0]}  same      -
biu_rd_req_in           0     0        1                 1 until A 0
lsu_biu_rd_req_ls2      0     0        0                 1         0
lsu_ecl_data_valid_ls3  0     0        0                 0         1
```

- 1: DTLB latches the key from `lsu_addr_ls1` at the end of the cycle.
- 2: result valid, no exception, request input set.

The DA/DMW and DTLB paths have the same timing; the DTLB lookup is hidden
by the LS1 cycle.

## Load data extraction

The BIU returns 64 bits. LS3 selects `data[63:32]` when `lsu_addr_ls3[2]`
is 1, else `data[31:0]`. Using the virtual address bit is valid because
bit 2 is part of the page offset in every translation mode.

`lsu_align_mode`: bit0 = 64-bit, bit1 = word, bit2 = half, bit3 = byte,
bit4 = unsigned; all zero for SC.

| Access | `shift[1:0]` | Result |
|---|---|---|
| byte signed / unsigned | 0, 1, 2, 3 | byte `[8*s+7:8*s]`, sign / zero extended |
| half signed / unsigned | 0, 2 | half `[15:0]` or `[31:16]`, sign / zero extended |
| word (W or WU) | 0 | `[31:0]` |
| none of byte/half/word set | - | `32'h1` |

`lsu_ecl_data_valid_ls3 = biu_lsu_data_valid_ls3` and the result is driven
combinationally in the same cycle.

## Store data and byte strobes

Built in E and registered into `_ls1`, then `_ls2`:

| Access | `wstrb[3:0]` | `wdata[31:0]` |
|---|---|---|
| W, SC.W, AM*.W | `1111` | `rs2` |
| H | `0011 << shift[1:0]` | `{rs2[15:0], rs2[15:0]}` |
| B | `0001 << shift[1:0]` | `{4{rs2[7:0]}}` |
| others (.D, SC.D) | `0000` | `0` |

In LS2 they are placed in the 64-bit bus lane by `lsu_paddr_ls2[2]` (see
BIU request).

## Exceptions

| Exception | Detected | Condition | Request sent | BADV | EXU code |
|---|---|---|---|---|---|
| ALE | E (cycle 0) | see alignment table | no | `lsu_addr_e` | 0x09 |
| TLBR | LS2 (cycle 2) | `tlb_res_vld_ls2 & ~found` | no | `lsu_addr_ls2` | 0x3F |
| PIL | LS2 (cycle 2) | found, `~V`, load | no | `lsu_addr_ls2` | 0x01 |
| PIS | LS2 (cycle 2) | found, `~V`, store | no | `lsu_addr_ls2` | 0x02 |
| PPI | LS2 (cycle 2) | found, `V`, `CRMD.PLV > page PLV` | no | `lsu_addr_ls2` | 0x07 |
| PME | LS2 (cycle 2) | found, `V`, `~D`, store | no | `lsu_addr_ls2` | 0x04 |
| ADEM (bus error) | LS3 | `biu_lsu_fault_ls3 \| biu_lsu_wr_fault_ls3` | yes | read: `lsu_addr_ls3`, write: `lsu_addr_ls2` | 0x08, subcode 1 |
| ECC | - | tied to 0 | - | - | - |

All BADV values are virtual addresses. TLB exceptions only exist in the
cycle where `tlb_res_vld_ls2` is high, and they clear the BIU request input
in that cycle: TLBR/PIL/PPI block a read, TLBR/PIS/PPI/PME block a write.
Because the request register was never set, no bus access is made.

The EXU merges the LSU exceptions into the M-stage exception in this
priority (`c7bexu.v:1100-1143`): bus error > ALE > TLBR > PIL > PIS > PPI >
PME > other M-stage exceptions, registers them to `exc_vld_w`, and
redirects to `csr_tlbr_addr` when the code is 0x3F (`c7bexu.v:947`). TLB
exceptions are not added to `flush` directly (`c7bexu.v:962-966`); the ECL
ends the LSU stall on `exc_vld_w` (`c7bexu.v:983`).

### Timeline: load with TLB refill exception

```
cycle                       0     1     2           3     4
lsu_valid_ls1/tlb_s_vld_ls1 0     1     0           0     0
tlb_res_vld_ls2             0     0     1           0     0
tlb_s_found                 -     -     0           -     -
lsu_ecl_except_tlbr_ls2     0     0     1           0     0
biu_rd_req_in               0     0     0 (blocked) 0     0
lsu_biu_rd_req_ls2          0     0     0           0     0
EXU exc_vld_merge_m         0     0     1 (0x3F)    0     0
EXU exc_vld_w               0     0     0           1     0
```

- 2: TLBR with BADV `lsu_addr_ls2`; the request input is blocked.
- 3: `exc_vld_w` ends the ECL stall; IFU goes to `csr_tlbr_addr`.

PIL/PIS/PPI/PME follow the same timing with their own codes.

### Timeline: ALE

```
cycle                    0     1     2
ecl_lsu_valid_e          1     0     0
lsu_ecl_except_ale_e     1     0     0
EXU flush                1     -     1 (exc_vld_w)
ECL lsu_end              1     0     0
lsu_valid_ls1            0     0     0
BIU request              -     none  none
EXU lsu_except_ale_m     0     1     0
EXU exc_vld_w            0     0     1
```

- 0: ALE with BADV `lsu_addr_e`; `flush` and `lsu_end` in the same cycle,
  so there is no stall; `lsu_valid_ls1` is not set.
- 1: `lsu_except_ale_m` (code 0x09) merges into the M-stage exception.

## LL/SC and LLBit

All in E; the CSR holds LLBit:

| Signal | Value |
|---|---|
| `lsu_csr_llb_set_e` | `LL.W & lsu_valid_e` |
| `lsu_csr_llb_clr_e` | `SC.W & lsu_valid_e & llb` |
| `lsu_ecl_sc_fin_e` | `SC.W & lsu_valid_e & ~llb` |
| `lsu_sc` | `lsu_scw_q`, registered `SC.W & llb` on `lsu_valid_e` |

LL.W is a normal word load. SC.W with LLBit = 0 is not a store
(`lsu_store_e` = 0); `lsu_ecl_sc_fin_e` ends the ECL stall in E and the
EXU writes `rd = 0` one cycle later through `lsu_sc_fin_m` (`c7bexu.v`).
SC.W with LLBit = 1 clears LLBit in E, performs the store, and the EXU
writes `rd = 1` when `lsu_wr_fin_ls3 & lsu_sc`.

### Timeline: SC.W, LLBit = 0

```
cycle                    0     1     2
lsu_ecl_sc_fin_e         1     0     0
lsu_store_e              0     -     -
ECL stall                none
lsu_valid_ls1            0     1     0     (load/store = 0, no request)
EXU lsu_sc_fin_m         0     1     0     (rd_data_m = 0)
```

### Timeline: SC.W, LLBit = 1

```
cycle                    0     1     2     3 .. A   D
lsu_csr_llb_clr_e        1     0     0     0        0
lsu_sc (lsu_scw_q)       0     1     1     1        1
lsu_biu_wr_req_ls2       0     0     0     1        0     (strb 1111)
lsu_ecl_wr_fin_ls3       0     0     0     0        1
EXU rd_data_m = 1        -     -     -     -        1
```

## IBAR / DBAR

`lsu_ecl_ibar_fin_e = ibar_pend & stb_lsu_empty` and
`lsu_ecl_dbar_fin_e = dbar_pend & stb_lsu_empty`. Both complete in E when
the STB is empty, otherwise they wait until it has drained. IBAR waits too,
because IFU and ICU reads do not check the STB. They are neither loads nor
stores, so no DTLB search and no BIU request follow.

## DTLB maintenance (TLBSRCH, TLBWR/TLBFILL, TLBRD, INVTLB)

The CSR bit `TLBIDX.I_D` (bit 16, `c7bcsr.v:627`) selects the target TLB:
1 = DTLB (this module), 0 = ITLB (`c7bifu.v:383-400`).

| Operation | DTLB connection |
|---|---|
| TLBSRCH | `s_vld = tlb_s_vld_ls1 \| exu_dtlb_tlbsrch_vld_e`; while `tlbsrch_vld_e` is high the key is `CSR.TLBEHI.VPPN` and `CSR.ASID`. Result is read one cycle later: `dtlb_csr_tlbidx_e = tlbsrch_vld_m ? s_found : r_e`, `dtlb_csr_tlbidx_index = s_index`. The ECL stalls the IFU during the TLB op's E cycle so TLBSRCH owns the search port (`c7bexu.v:996`, `c7bexu_ecl.v:115`). A TLBSRCH does not set `tlb_res_vld_ls2`, so it raises no LSU exception. |
| TLBWR / TLBFILL | `we = (tlbfill_vld_e \| tlbwr_vld_e) & I_D`; index = `TLBIDX.INDEX` (TLBWR) or `exu_dtlb_random_index` (TLBFILL); `w_e = tlbrefill_ctx ? 1 : ~TLBIDX.NE`; `w_g = TLBELO0.G & TLBELO1.G`. |
| TLBRD | Read port indexed by `TLBIDX.INDEX`, outputs go to CSR (`dtlb_csr_*`). |
| INVTLB | `inv_en = invtlb_vld_e`, independent of `I_D` (the ITLB is invalidated by the same INVTLB); op = `rd`, asid = `rs1[9:0]`, vppn = `rs2[31:13]` (`c7bexu.v:907-910`). Ops 0-6 clear `E` per op; other ops do nothing. INVTLB has priority over a write in the same cycle (`c7btlb.v:159-225`). |

## Notes / limitations

- No data cache. Every load is an uncached single BIU read; stores go
  through the STB. Only one access is in the LS stages; the core stalls
  until it ends.
- The BIU request is always armed from `lsu_valid_ls2`, so the first
  request cycle is cycle 3 even for DA and DMW accesses that need no DTLB
  lookup.
- DMW match compares only `VSEG`; the DMW PLV0/PLV3 enable bits are not
  inputs, so a DMW window matches in any privilege level, including user
  mode accessing a kernel window. DMW MAT is used only for the STB
  ordering rules.
- DA mode masks the address with `0x1FFFFFFF` instead of using VA as PA.
- With DA = 0 and PG = 0 the address goes through the DMW/DTLB mux but no
  DTLB search is made, so a non-DMW address uses a stale `tlb_s_pfn`.
- DTLB `MAT` is used only for the STB ordering rules; all accesses look
  the same to the BIU.
- DTLB matching ignores the page size `PS`; only 19-bit VPPN with 4 KB
  odd/even pages is matched (`c7btlb.v`).
- PPI is checked for loads and stores, and is evaluated before PME in the
  EXU priority (`c7bexu.v:1116-1117`).
- The EXU sets exception subcode 1 for all TLB-related exceptions, not only
  for ADEM (`c7bexu.v:1127`).
- `lsu_csr_llb_set_e` (LL.W) and `lsu_csr_llb_clr_e` (SC.W) are not gated
  by ALE, and the SC.W clear happens in E before the store's TLB check and
  bus completion. A misaligned SC.W with LLBit = 0 asserts both
  `lsu_ecl_sc_fin_e` and ALE.
- LL.D/SC.D and .D accesses are decoded, but store strobes/data are only
  generated for W/H/B, so `lsu_sd`/SC.D writes have strobe `0`; .D loads
  return `32'h1` from the default extraction term.
- AM* opcodes are decoded as plain stores (`lsu_sw` / `lsu_sd`), with no
  read-modify-write.
- LDGT/LDLE/STGT/STLE are treated as plain loads/stores; the bound check is
  commented out.
- PRELD/PRELDX are decoded by the LSU as `lsu_lb` and would issue a real
  BIU read. In the core they do not reach the LSU: the IFU decoder removed
  them from `lsu_related`, so they execute as NOPs
  (`c7bifu/rtl/decoder.v:510-514`, commit 1b41723).
- IOCSR ops go through the same address translation and BIU path as memory
  accesses.
- `lsu_ecl_except_ecc_ls3` is tied to 0, and `biu_lsu_fault_code_ls3` /
  `biu_lsu_wr_fault_code_ls3` are unused.
- The `_ls3` registers are enabled only by `biu_lsu_rd_ack_ls2`; the write
  bus-error BADV uses `lsu_addr_ls2`.
- In the TLBSRCH path `s_odd_page` still comes from `lsu_addr_ls1[12]`; it
  only affects the page-select outputs, not `found` or `index`.
- Top-level integration: `biu_lsu_wr_ack` is wired to
  `biu_lsu_wr_aw_ack & biu_lsu_wr_aw_ack`, so the W-channel ack is not used
  (`c7b.v:177`).
- The ECL ends the stall for TLB exceptions on `exc_vld_w` rather than on
  the LSU TLB exception signals (`c7bexu.v:983`, marked "uty: test").

## Interface summary

| Signal | Dir | Description |
|---|---|---|
| `clk` / `resetn` | in | Clock, active-low reset |
| `ecl_lsu_valid_e` | in | One-cycle request pulse (E) |
| `ecl_lsu_ibar_e` / `ecl_lsu_dbar_e` | in | IBAR / DBAR |
| `ecl_lsu_op_e[6:0]` | in | `LLSU_*` opcode |
| `ecl_lsu_base_e` / `_offset_e` / `_wdata_e` [31:0] | in | rs1, rs2 or imm, store data |
| `lsu_ecl_data_valid_ls3` / `lsu_ecl_data_ls3[31:0]` | out | Load data |
| `lsu_ecl_wr_fin_ls3` | out | Store complete |
| `lsu_ecl_ibar_fin_e` / `lsu_ecl_dbar_fin_e` / `lsu_ecl_sc_fin_e` | out | Completion in E |
| `lsu_ecl_except_ale_e` / `lsu_ecl_except_ale_badv_e` | out | ALE, in E |
| `lsu_ecl_except_tlbr_ls2`, `lsu_except_{pil,pis,ppi,pme}_ls2` and `_badv_ls2` | out | TLB exceptions |
| `lsu_ecl_except_buserr_ls3` / `_badv_ls3` | out | Bus error (ADEM) |
| `lsu_ecl_except_ecc_ls3` | out | Tied 0 |
| `lsu_sc` | out | SC.W with LLBit = 1 in progress (from LS1) |
| `lsu_csr_llb_set_e` / `lsu_csr_llb_clr_e` | out | LLBit set / clear, in E |
| `csr_lsu_llb` | in | Current LLBit |
| `lsu_biu_rd_req_ls2` / `lsu_biu_rd_addr_ls2[31:0]` | out | Read request, physical address |
| `biu_lsu_rd_ack_ls2` | in | Read request accepted |
| `biu_lsu_data_valid_ls3` / `biu_lsu_data_ls3[63:0]` | in | Read data |
| `biu_lsu_fault_ls3` / `biu_lsu_fault_code_ls3[1:0]` | in | Read fault (code unused) |
| `lsu_biu_wr_req_ls2` / `_addr_ls2[31:0]` / `_data_ls2[63:0]` / `_strb_ls2[7:0]` | out | Write request |
| `biu_lsu_wr_ack_ls2` / `biu_lsu_wr_fin_ls3` | in | Write accepted, completed |
| `biu_lsu_wr_fault_ls3` / `biu_lsu_wr_fault_code_ls3[1:0]` | in | Write fault (code unused) |
| `csr_lsu_crmd_da` / `csr_lsu_crmd_pg` / `csr_dtlb_crmd_plv[1:0]` | in | Translation mode and privilege |
| `csr_lsu_dmw{0,1}_{vseg,pseg}[2:0]` | in | DMW windows |
| `csr_lsu_dmw0_mat` / `csr_lsu_dmw1_mat` | in | DMWn.MAT, for the STB ordering rules |
| `lsu_stb_err` / `lsu_stb_err_ovf` / `lsu_stb_err_vaddr[31:0]` | out | Asynchronous write error of a buffered store (level), overflow, VA of the first failed store |
| `csr_lsu_stb_err_clr` | in | Clear the STB write error (STBERR CSR write) |
| `csr_dtlb_asid_asid[9:0]` / `csr_dtlb_tlbehi_vppn[18:0]` | in | Search / write key |
| `csr_dtlb_tlbidx_{ne,ps,i_d,index}`, `csr_dtlb_tlbelo{0,1}_{ppn,g,mat,plv,d,v}`, `csr_dtlb_tlbrefill_ctx` | in | TLB write data and control |
| `csr_dtlb_tlbfill_vld_e` / `csr_dtlb_tlbwr_vld_e` / `exu_dtlb_random_index[4:0]` | in | TLBFILL / TLBWR |
| `exu_dtlb_tlbsrch_vld_e` / `exu_dtlb_tlbsrch_vld_m` | in | TLBSRCH issue / result cycle |
| `exu_dtlb_invtlb_vld_e` / `_op_e[4:0]` / `_asid_e[9:0]` / `_vppn_e[18:0]` | in | INVTLB |
| `dtlb_csr_*` | out | DTLB read and TLBSRCH results to CSR |

## Store buffer

`c7blsu_stb` (`u_stb`) holds up to `STB_DEPTH` (default 4) translated
stores in program order and writes them to the BIU one at a time from the
oldest entry. An entry is freed by its B response (`biu_lsu_wr_fin_ls3` or
`biu_lsu_wr_fault_ls3`), not by the ack, because AXI does not order a read
behind a write whose response has not come back. The STB is never flushed:
every entry is a store that has already ended in the core.

### Parameters (`c7blsu`)

| Parameter | Default | Meaning |
|---|---|---|
| `STB_DEPTH` | 4 | STB entries, at least 2 |
| `STB_BUFFER` | 0 | 0: every access is strongly ordered, so a store ends only after its B response, as without an STB. 1: CC/WUC stores end when they enter the STB. |

### Memory access type

The MAT of an access in LS2 is SUC (`2'b00`) in DA mode (CRMD.DATM is not
implemented; SUC is its reset value), DMWn.MAT on a DMW hit
(`csr_lsu_dmw0_mat`, `csr_lsu_dmw1_mat` from `c7bcsr`), and the DTLB MAT
otherwise. An access is strongly ordered (`lsu_so_ls2`) if its MAT is SUC,
if it is an IOCSR access, or if `STB_BUFFER` is 0.

### Rules

| Access | Behaviour |
|---|---|
| CC/WUC store | Pushed in LS2 and ends in the same cycle (`lsu_ecl_wr_fin_ls3`). Held in LS2 while the STB is full. |
| Strongly-ordered store | Marked `so` and pushed behind the older stores; stays in LS2 until its own entry is popped (its B response, `stb_lsu_so_done`). A write fault gives a precise bus error with its own address (`stb_lsu_so_fault`). |
| CC/WUC load | No entry writes a byte of the load: BIU read. The youngest such entry writes all bytes of the load: forwarded, data in LS3 one cycle later. Otherwise: held until those entries are written. |
| Strongly-ordered load | Held until the STB is empty, then BIU read. |
| IBAR, DBAR | End when the STB is empty. IBAR waits too, because IFU and ICU reads do not check the STB. |
| TLB exception | Checked before the push or the read; a faulting store never enters the STB. |

### Write errors of buffered stores (asynchronous)

A buffered store has already ended when its write gets an error response,
so the error cannot be precise. It is reported asynchronously, like an Arm
SError or a Cortex-M imprecise BusFault:

1. The failed entry is popped (not retried). The STB sets a sticky error
   with the store's virtual address. Further errors before the clear keep
   the first address and set the overflow bit.
2. `lsu_stb_err` drives ESTAT.IS bit 5 (HWI1). It is taken as an interrupt
   when CRMD.IE and ECFG.LIE bit 5 are set, so never inside exception
   entry or the TLB refill handler, and ERA/PRMD of the interrupted code
   are never overwritten.
3. Software reads the error through two CSRs and clears it:

| CSR | Name | Bits |
|---|---|---|
| 0x102 | STBERR | bit 0 E: error pending, write 1 to clear; bit 1 OVF: more than one error since the last clear |
| 0x103 | STBEVA | Virtual address of the first failed store (read only) |

Loads and stores go on normally while an error is pending. A strongly-
ordered store's own fault is precise (bus error on the store) and does not
set the sticky error, and an older buffered store's fault is never blamed
on it. With `STB_BUFFER` = 0 every store is strongly ordered, so every
write error is precise, as without an STB.

The SoC2 Linux kernel enables ECFG.LIE bit 5 and handles the interrupt in
`loongson32/irq.c` (`soc2_stb_error()`). It logs the address and clears the
error; a user address is a SIGBUS (`BUS_ADRERR`) for the task, delivered on
its next return to user, and a kernel address is a panic. To blame the
right task, `switch_to()` calls `soc2_stb_sync(prev)`: `dbar 0` drains the
STB, and a pending error is taken for `prev` before `next` runs (like Arm
ESB/IESB).

### Timing of a buffered store

```
cycle                 0     1     2     3     4 .. A    B
ecl_lsu_valid_e       1     0     0     0     0         0
lsu_valid_ls1         0     1     0     0     0         0
lsu_valid_ls2         0     0     1     0     0         0
stb_push_ls2          0     0     1     0     0         0
lsu_ecl_wr_fin_ls3    0     0     1     0     0         0     store ends, core goes on
lsu_biu_wr_req_ls2    0     0     0     0     1 .. 1    0     from STB entry 0
biu_lsu_wr_ack_ls2    0     0     0     0     0 .. 1    0
biu_lsu_wr_fin_ls3    0     0     0     0     0         1     B response: entry popped
```

With `STB_BUFFER` = 0, or for a SUC store, `lsu_ecl_wr_fin_ls3` comes in
cycle B (with the B response, as without an STB) instead of cycle 2.

### Before setting `STB_BUFFER` to 1

Devices must be reached through a SUC mapping, otherwise a device status
load could overtake an earlier device store. The SoC2 Linux kernel maps
DMW0 (0xa0000000) MAT=CC and DMW1 (0x80000000) MAT=SUC; its UART accesses
use the SUC window (`TO_UNCAC(0x20000)` = 0x80020000).

### Tests

`simulation/test3_stb` runs `tb/test3_stb_top_tb.v`: random byte, halfword
and word loads and stores, IBAR and DBAR on a 32-byte region, against a BIU
model with random ack and response delays that updates its memory only at
the B response. It checks every load against a reference memory, the
ordering of strongly-ordered loads, stores and barriers, and the final
memory, for buffered CC, buffered SUC and `STB_BUFFER` = 0.

`simulation/test4_stb_err` runs `tb/test4_stb_err_top_tb.v` with a BIU
model that fails every write to PA 0xF000-0xFFFF. It checks that a buffered
store's error is asynchronous (no bus error, loads and stores go on,
`lsu_stb_err` with the right address), the overflow bit, the clear, the
precise error of a strongly-ordered store, that a good strongly-ordered
store is not blamed for an older buffered error, and the memory contents.

The whole-core test `cpu7b/simulation/test109_stb_write_error` runs a
program with `STB_BUFFER` = 1 that stores to an unmapped address through a
CC window and checks the interrupt, ESTAT, STBERR, STBEVA and the clear.
