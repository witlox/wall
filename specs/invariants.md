# Invariants

One row per rule. `verification/check.py` reads this table and fails when a row claims more than its evidence.

| Status | Means | Evidence it needs |
|---|---|---|
| SPECIFIED | written down | none |
| MODELLED | stated and used, or proved, in the Lean model | `lean:` |
| PROVEN | the compiled Rust decision is proved with Anneal | `unit:` |
| ENFORCED | real code applies it, and a test fails without it | `code:` and `test:` |

They are different things. A proof does not mean that anything calls the function, and a test does not mean that
the rule is right. Raise a status only when the evidence for it exists.

A row can name code and a test before it has the status. They then carry a part of the rule, or ran only on the test
board. What a PROVEN row leaves to others:
- `I-K1`: the proof is about numbers of cores. That a number stands for a whole core with its hyperthreads is a fact
  that the board has to get right.
- `I-S17`: the proof is about counting and the two signatures. That a monitor with the old key no longer runs is
  `I-S15`.
- `I-S9`: the proof is about which bricks end and start. No test has ended a brick yet.
- `I-S11` (not proven): the monitor has no way to read a name or a key from the disk, so no test can show it doing that.

| ID | Rule | Clause | Status | Evidence |
|---|---|---|---|---|
| I-M1 | A brick's second-stage tables map only frames the brick holds | M | PROVEN | lean:WF.mapped lean:mapped_is_needed unit:table_kernel code:crates/tables/src/lib.rs::build test:crates/acceptance/tests/scenarios.rs::leads_inside test:crates/acceptance/tests/scenarios.rs::leads_nowhere |
| I-M2 | No address is in two regions of a plan | M | PROVEN | unit:region_kernel code:crates/region/src/lib.rs::admit test:crates/region/src/lib.rs::one_shared_page_is_refused_in_either_order |
| I-M3 | The monitor's own memory is held by no brick | M | PROVEN | lean:Owner.holds code:crates/region/src/lib.rs::admit test:crates/acceptance/tests/scenarios.rs::sees_tables unit:region_kernel |
| I-M4 | An entry that points to a further table points only into the memory that holds this brick's tables of the level below | M | PROVEN | unit:table_kernel code:crates/tables/src/lib.rs::build test:crates/tables/src/lib.rs::a_page_or_table_below_its_place_maps_nothing test:crates/acceptance/tests/scenarios.rs::levels_match |
| I-M5 | Each brick has its own memory for the tables of each level, apart from all other memory. It is wiped first, and after that each word in it comes from `leaf` or `link` for that level and that brick's regions | M | SPECIFIED | code:crates/tables/src/lib.rs::build test:crates/acceptance/tests/scenarios.rs::nothing_left |
| I-M6 | A core that runs a brick walks that brick's tables, from its table of level 4, with four levels and without protection keys (`CR4.LA57` and `CR4.PKE` are 0), and entry 0 of the monitor's PAT is write-back | M | SPECIFIED | |
| I-M7 | A brick starts only if every page of its regions is mapped. Two of its regions never meet at the addresses the brick sees, and these stay below 2^48 | M | SPECIFIED | unit:page_kernel code:crates/region/src/lib.rs::admit test:crates/region/src/lib.rs::a_brick_sees_its_regions_apart_and_two_bricks_do_not_matter |
| I-D1 | A device reaches only memory that the brick holding it reaches | D | MODELLED | lean:WF.dma lean:dma_is_needed |
| I-D2 | A device's interrupts reach only cores of the brick that holds it | D | SPECIFIED | |
| I-D3 | A device is reset, with the memory inside it, before another brick gets it | D | SPECIFIED | |
| I-D4 | A device is handed over only when nothing outside the plan shares its IOMMU group | D | SPECIFIED | |
| I-D5 | A page with device registers that a brick reaches holds no registers of anything else | D | SPECIFIED | |
| I-D7 | The devices of a brick are translated by the same tables as its cores, and nothing goes around them: in the IOMMU's entry for the device translation is on, with this brick's table of level 4 and a domain number of its own. Requests that the device calls translated, port I/O and system management messages are refused, table walks see the CPU's caches, and no address range is excluded | D | SPECIFIED | |
| I-D6 | A device is handed out only when no brick holds it | D | MODELLED | lean:Admit.devNew lean:devices_kept lean:device_check_is_needed |
| I-R1 | A free frame holds nothing | R | MODELLED | lean:WF.wiped lean:wiped_is_needed |
| I-R2 | Registers, caches and cached table entries of a brick, those in the IOMMU included, are cleared before its cores, memory, tables, devices or domain number are used again | R | SPECIFIED | |
| I-R3 | What a brick leaves for the next one is out of reach of every brick and device until a start gives it to a new brick, and what the plan does not use is wiped | R | MODELLED | lean:handover_out_of_reach lean:unused_is_wiped |
| I-R4 | A brick starts only if all the memory it is granted holds what the plan names: the program where the plan says so, and nothing elsewhere | R | MODELLED | lean:Admit.checked lean:Admit.blank lean:check_is_needed lean:new_brick_is_as_planned code:crates/wall/src/check.rs::programs test:crates/acceptance/tests/scenarios.rs::finds_program test:crates/acceptance/tests/scenarios.rs::program_changed code:crates/wall/src/bricks.rs::wipe |
| I-R5 | Before the first start, all memory that is not the monitor's is wiped, or holds a program for that start and counts as handed over, and no device reaches any | R | SPECIFIED | code:crates/wall/src/bricks.rs::wipe test:crates/acceptance/tests/scenarios.rs::no_pattern |
| I-R6 | A wipe or a check of memory counts only once the CPU's caches have been written back and emptied for that memory, and nothing else can reach it any more | R | SPECIFIED | |
| I-E1 | A plan is accepted only if every region is inside the machine | E | PROVEN | unit:page_kernel code:crates/region/src/lib.rs::admit test:crates/region/src/lib.rs::a_region_lies_inside_one_usable_stretch |
| I-E2 | The memory a running brick reaches never grows | E | MODELLED | lean:envelope_never_grows |
| I-E3 | A plan hands out only frames that are free or handed over, and only to bricks | E | MODELLED | lean:Admit.onlyUnheld lean:Admit.toBrick |
| I-E4 | Every region of a plan is made of whole frames | E | PROVEN | unit:page_kernel code:crates/region/src/lib.rs::admit test:crates/region/src/lib.rs::only_whole_pages_are_accepted |
| I-E5 | A region is either memory that the firmware calls usable, or registers of a device that the plan gives to that brick. It never covers registers of the IOMMU or of an interrupt controller, PCI configuration space or the range for interrupt messages | E | SPECIFIED | unit:page_kernel code:crates/region/src/lib.rs::admit test:crates/acceptance/tests/scenarios.rs::region_over |
| I-C1 | A channel has exactly two ends | C | MODELLED | lean:Admit.twoEnds lean:shared_is_connected |
| I-C2 | When one end stops, the channel stays for the end that runs, with its content | C | MODELLED | lean:channel_survives |
| I-C3 | Each end treats what is in the channel as hostile input, also what an earlier brick left there | C | SPECIFIED | |
| I-C4 | A channel is joined only by a brick with the name of its missing end, while the other end runs | C | MODELLED | lean:Admit.joinsOwn lean:only_missing_end_joins |
| I-C5 | A channel may start with one end missing, if no brick with that name runs. Its place is kept for that name, and a running brick gets no new channel | C | MODELLED | lean:Admit.oneEndNew lean:Admit.othersAbsent lean:place_is_kept lean:running_brick_gets_no_channel |
| I-C6 | A plan in which two bricks appear and only one of them names a channel to the other is refused | C | SPECIFIED | |
| I-K1 | Two bricks never share a physical core, nor its hyperthreads | K | PROVEN | unit:region_kernel code:crates/wall/src/check.rs::bricks_apart test:crates/acceptance/tests/scenarios.rs::one_core_each |
| I-K2 | A brick cannot interrupt, stop or reset a core it does not hold | K | SPECIFIED | |
| I-K3 | Cores and memory are never promised twice | K | PROVEN | lean:Compared.coresApart lean:Compared.apart lean:cores_apart unit:region_kernel code:crates/wall/src/check.rs::bricks_apart test:crates/acceptance/tests/scenarios.rs::many_cores test:crates/acceptance/tests/scenarios.rs::one_core_each code:crates/region/src/lib.rs::admit test:crates/region/src/lib.rs::one_shared_page_is_refused_in_either_order |
| I-F1 | A trap into the monitor that the hardware does not strictly need ends the brick | F | SPECIFIED | |
| I-F2 | A channel behind a filter opens only after the filter's rules are loaded | F | SPECIFIED | |
| I-F3 | The monitor starts nothing when a hardware boundary it needs is missing or off | F | SPECIFIED | code:crates/wall/src/lib.rs::boot test:crates/acceptance/tests/scenarios.rs::boundary_off |
| I-F4 | A brick has no call into the monitor | F | MODELLED | lean:Action |
| I-F6 | A plan says which mode it needs. The engine starts no brick itself from a plan that asks for the monitor. It may prepare such a plan and hand it over | F | SPECIFIED | |
| I-F5 | The monitor does one start or stop at a time, and nothing changes between a check and the start that it allows | F | SPECIFIED | |
| I-F7 | The end of a brick counts only for the start it belongs to. A report about a start that is already over changes nothing | F | SPECIFIED | |
| I-S1 | Only a plan with a valid signature starts, with an image that matches its digest | S | SPECIFIED | code:crates/wall/src/trust.rs::trust test:crates/acceptance/tests/scenarios.rs::unsigned test:crates/acceptance/tests/scenarios.rs::program_changed code:crates/wall/src/check.rs::programs |
| I-S2 | What the plan does not name does not exist for the brick | S | SPECIFIED | |
| I-S3 | The monitor looks for a plan at boot, in two fixed places, where the newest acceptable one wins, and after that only when the control brick ends, in the memory that brick left | S | SPECIFIED | code:crates/wall/src/lib.rs::boot test:crates/acceptance/tests/scenarios.rs::two_places |
| I-S4 | A plan that is not newer than the last one accepted is refused, although its signature is valid. The last accepted plan itself is allowed again at boot and under `I-S6`, and nowhere else | S | PROVEN | unit:wall_kernel code:crates/wall/src/check.rs::check test:crates/acceptance/tests/scenarios.rs::disk_put_back |
| I-S5 | Before the bricks of an accepted plan start, one record is written to TPM storage that survives a reboot: the plan's number and digest, the key that signed it, the monitor it names and the lowest monitor number that may run. It is written in one step, and that write is the acceptance. No brick can write or clear it. If it is missing, nothing starts until the owner has set it at the machine | S | SPECIFIED | code:crates/wall/src/check.rs::record test:crates/acceptance/tests/scenarios.rs::no_record test:crates/acceptance/tests/scenarios.rs::tpm_broken |
| I-S6 | When the control brick ends without a valid plan, the monitor starts it again, alone, from the last accepted plan | S | SPECIFIED | |
| I-S7 | A plan is accepted as a whole or not at all: signature, the machine it names, version, fit, every program, and it starts the control brick. Only then is it recorded and replaces the program that the monitor keeps | S | SPECIFIED | code:crates/wall/src/check.rs::check test:crates/acceptance/tests/scenarios.rs::wrong_43 |
| I-S10 | A new plan is stored for the next boot before the control brick ends, together with its monitor and every program it names, those of unchanged bricks included, and never over what the plan in force needs. The control brick has to do this, and the monitor cannot check it | S | SPECIFIED | |
| I-S11 | The monitor knows the key that signs plans only from its own measured image, and its machine's name from there or from the TPM, never from a place a brick can write. Until the owner has set these on a new machine, it accepts no plan | S | SPECIFIED | code:crates/wall/src/trust.rs::trust test:crates/acceptance/tests/scenarios.rs::monitor_for test:crates/acceptance/tests/scenarios.rs::unknown_key |
| I-S12 | The program of the control brick carries the number of the plan that starts it, so that it knows which plan is in force | S | SPECIFIED | |
| I-S13 | A monitor starts bricks only from a plan that says partition mode and names exactly this monitor. A plan where either is missing is refused. When a running monitor gets a valid plan that names another monitor, it first checks everything it can, the new monitor and the programs included. Then it ends all bricks and restarts the machine, and the plan counts as accepted only when the monitor it names accepts it. That monitor does everything it can short of starting a brick before it accepts | S | SPECIFIED | code:crates/wall/src/check.rs::check test:crates/acceptance/tests/scenarios.rs::not_for_it |
| I-S14 | The monitor, the plan and each program are recorded in the TPM before they run, and no brick can change that record | S | SPECIFIED | |
| I-S15 | Each monitor carries its own number and the lowest number that may run, both signed with the monitor key. A monitor below the lowest number in the record of `I-S5` starts no brick. When a monitor accepts a plan, the record takes over the lowest number that this monitor carries if it is higher, and nothing lowers it | S | SPECIFIED | |
| I-S16 | A plan that names a new monitor gets one try. Its number is noted in the TPM before the restart, and unless it was accepted it is not tried again. If the new monitor does not accept the plan within a fixed time, the machine starts again with the old monitor and the old plan | S | SPECIFIED | |
| I-S17 | Plan numbers count per plan key. A new plan key comes with a new monitor, which no longer lets a monitor with the old key run. If the record is for another key than the monitor's own, the plan must be signed with both keys, and counting starts there | S | PROVEN | unit:wall_kernel code:crates/wall/src/check.rs::check test:crates/acceptance/tests/scenarios.rs::plan_7 |
| I-S18 | A monitor that starts and finds that the last accepted plan names another monitor starts no brick and starts that one instead. This is not a try, and a monitor below the lowest number does it too | S | SPECIFIED | |
| I-S19 | In a plan every brick has a name of its own, every device goes to one brick, and no brick has a channel to itself | S | SPECIFIED | code:crates/wall/src/check.rs::bricks_apart test:crates/acceptance/tests/scenarios.rs::two_names |
| I-S9 | A plan describes the whole machine. Once it is accepted, a brick that it does not name or names differently has ended, one that it names unchanged keeps running, or stays down if it had ended by itself, and the others that it names are started | S | PROVEN | unit:wall_kernel code:crates/wall/src/changes.rs::changes test:crates/wall/src/changes.rs::a_plan_keeps_changes_drops_and_adds |
| I-S8 | A brick can be started again alone with what it had, whatever it left, and gets no more than it had | S | MODELLED | lean:comes_back lean:comes_back_whole lean:comes_back_with_no_more lean:comes_back_with_no_more_devices |

`I-K2` and `I-F2` exist because a prototype got them wrong first: one brick could stop its neighbour's core, and a
firewall that failed to load let everything through.
