# S92-5 negative controls (spec r2 §4.2): the 21 S92-4 subcases NC-E1a..NC-E6d (NC-E3a / NC-E3b adapted to the S92-5 arms, which all
# inherit: an independent same-size rewiring and the parent's wires at germination) + the 11 S92-5 subcases NC-I1..NC-I11 = 32.
# Each subcase (i) runs its scenarios without the injection (normal control, must pass) and (ii) runs each injection, which must be
# rejected by the targeted gate (the error message starts with the gate's tag); rollback / non-consumption are checked inside the
# scenarios (NC-POST turns a rejection into WRONG_REASON). Test seed 929501 (and the founder patch of 929501) only.
# Writes out/neg_controls.out: one script_sha256 line (s92_5_run.jl and this file), the 32 lines
# "<id>: REJECTED_AS_EXPECTED | ACCEPTED_UNEXPECTEDLY | WRONG_REASON | NORMAL_CONTROL_FAIL (gate=..., normal_control=PASS|FAIL) [...] :: <messages>",
# the normal-control results. A non-rejection is recorded before the script stops with an error.
# phenomenal_claim = :not_certified (fixed).
# usage: julia --project=. -t 12 experiments/s92_5_depl_intero/neg_controls.jl

include(joinpath(@__DIR__, "s92_5_run.jl"))

# (id, gate, [(scenario, injection, expected tag), ...])
const NCS925 = [
    ("NC-E1a", "settlement (4) independent expected cost", [(sc_settle_add, Inj925(bill_parent_only = true), "SETTLE-4")]),
    ("NC-E1b_bal", "settlement (1a) precheck balance", [(sc_bal_short, Inj925(skip_precheck = true), "SETTLE-1a")]),
    ("NC-E1b_port", "settlement (1b) precheck port boundary", [(sc_port_cross, Inj925(skip_precheck = true), "SETTLE-1b")]),
    ("NC-E1c", "settlement (4) independent expected cost", [(sc_settle_nomut, Inj925(free_copy = true), "SETTLE-4")]),
    ("NC-E2a", "settlement (1c) draw count / atomicity", [(sc_bal_short, Inj925(draw_on_fail = true), "SETTLE-1c"),
                                                           (sc_settle_add, Inj925(redraw = true), "SETTLE-1c")]),
    ("NC-E2b", "settlement (2) frozen-key reproduction / symmetric difference", [(sc_settle_nomut, Inj925(child_swap_none = true), "SETTLE-2")]),
    ("NC-E2c", "settlement (2) frozen-key reproduction", [(sc_settle_add, Inj925(child_add_other = true), "SETTLE-2")]),
    ("NC-E3a", "germination inheritance audit (an independent same-size rewiring)", [(sc_inherit_germ, Inj925(germ_case = :independent), "GERM-INHERIT")]),
    ("NC-E3b", "germination edge-count match (the parent's wires)", [(sc_inherit_germ, Inj925(germ_case = :parent_n), "GERM-NEDGES")]),
    ("NC-E4a", "SporeRegistry single germination", [(sc_registry, Inj925(reg_case = :double), "REGISTRY-CONSUMED")]),
    ("NC-E4b", "SporeRegistry existence", [(sc_registry, Inj925(reg_case = :unknown), "REGISTRY-UNKNOWN")]),
    ("NC-E4c", "SporeRegistry generation match (emitted_gen = g - 2)", [(sc_registry, Inj925(reg_case = :old_gen), "REGISTRY-GEN")]),
    ("NC-E4d", "SporeRegistry generation match (emitted_gen = g)", [(sc_registry, Inj925(reg_case = :same_gen), "REGISTRY-GEN")]),
    ("NC-E4e", "SporeRegistry owner (seed, arm)", [(sc_registry, Inj925(reg_case = :other_owner), "REGISTRY-OWNER")]),
    ("NC-E5a", "wires duplicate edge", [(sc_wires, Inj925(wires_case = :germ_dup), "WIRES-DUP"), (sc_wires, Inj925(wires_case = :build_dup), "WIRES-DUP")]),
    ("NC-E5b", "wires universe U_65 (dst in R)", [(sc_wires, Inj925(wires_case = :germ_rdst), "WIRES-U65"), (sc_wires, Inj925(wires_case = :build_rdst), "WIRES-U65")]),
    ("NC-E5c", "germination circuit edge match", [(sc_wires, Inj925(restore_std = true), "GERM-WIRES")]),
    ("NC-E6a", "settlement (7) 2400-bit port equality", [(sc_settle_nomut, Inj925(port_delta = 1e-6), "SETTLE-7"),
                                                         (sc_settle_nomut, Inj925(port_delta = -1e-6), "SETTLE-7")]),
    ("NC-E6b", "site-by-site 0-bit carrier match", [(sc_settle_nomut, Inj925(swap_cells_settle = true), "SETTLE-3"),
                                                    (sc_germ_carrier, Inj925(swap_cells_germ = true), "GERM-SITE")]),
    ("NC-E6c", "death gate", [(sc_death, Inj925(post_death_cut = true), "DEATH-GATE")]),
    ("NC-E6d", "germination invariants", [(sc_germ_carrier, Inj925(no_carrier = true), "GERM-CARRIER"),
                                          (sc_germ_carrier, Inj925(spontaneous = true), "GERM-CONSERVE")]),
    ("NC-I1", "OFF arm body-flag source / value (off_zero, false)", [(sc_off_arm, Inj925(off_case = :self_source), "INTERO-OFF"),
                                                                     (sc_off_arm, Inj925(off_case = :true_value), "INTERO-OFF")]),
    ("NC-I2", "YOKED arm source identity (no own-body read, by source and reference)", [(sc_yoked_arm, Inj925(yoked_case = :self_source), "INTERO-YOKED"),
                                                                                         (sc_yoked_arm, Inj925(yoked_case = :self_ref), "INTERO-YOKED")]),
    ("NC-I3", "YOKED donor origin metadata (YOKED_DONOR of the same (seed, g, slot))", [(sc_yoked_arm, Inj925(yoked_case = :live_record), "YOKED-ORIGIN")]),
    ("NC-I4", "body flag causal order (step head, before the matter step)", [(sc_live_arm, Inj925(future_bf = true), "INTERO-CAUSAL")]),
    ("NC-I5", "division gate in :normal (allow_div = !md; :no_div not rejected)", [(sc_div_modes, Inj925(normal_nodiv = true), "DIV-GATE")]),
    ("NC-I6", "md has no immediate side effect (same step head, before division)", [(sc_md_side, Inj925(md_side = :mcost), "MD-SIDE"),
                                                                                    (sc_md_side, Inj925(md_side = :kc_on_fire), "MD-SIDE")]),
    ("NC-I7", "wires universe U_65 (rb dst, md src)", [(sc_wires, Inj925(wires_case = :germ_rbdst), "WIRES-U65"), (sc_wires, Inj925(wires_case = :germ_mdsrc), "WIRES-U65"),
                                                       (sc_wires, Inj925(wires_case = :build_rbdst), "WIRES-U65"), (sc_wires, Inj925(wires_case = :build_mdsrc), "WIRES-U65")]),
    ("NC-I8", "KC (nk_active + n_md) every step", [(sc_kc_md, Inj925(free_md = true), "KC-MD")]),
    ("NC-I9", "billing parity across arms (KC n_md, total upkeep at equal (q, sg), spore charge)",
     [(sc_bill_parity, Inj925(bill_skew = :md, bill_skew_arm = "INTERO_OFF_MUT"), "BILL-PARITY"),
      (sc_bill_parity, Inj925(bill_skew = :surcharge, bill_skew_arm = "INTERO_YOKED_MUT"), "BILL-PARITY")]),
    ("NC-I10", "explore = true (md route)", [(sc_explore, Inj925(explore_off = true), "INTERO-EXPLORE")]),
    ("NC-I11", "MD_RB_OFF pair: counterexample identity and 2-step positive cut", [(sc_mdrboff_counter, Inj925(cf_over = true), "MDRBOFF-COUNTER"),
                                                                                    (sc_mdrboff_positive, Inj925(cf_shortcircuit = true), "MDRBOFF-POSITIVE")]),
]
[x[1] for x in NCS925] == NC_IDS925 || error("NCS925 ids differ from NC_IDS925")

function main_nc()
    frozen92_5()
    io = IOBuffer()
    say(x...) = (s = string(x...); println(s); flush(stdout); println(io, s))
    t0 = time()
    say("# S92-5 negative controls (spec r2 §4.2: NC-E1a..NC-E6d + NC-I1..NC-I11); test seed 929501 only; nthreads $(Threads.nthreads())")
    say(script_sha_line())
    fp = founder_patch()
    say("# FOUNDER_PATCH founder_patch_sha256 $(fp.sha) (step $(fp.emitted_step))")
    normals = Dict{String,Any}()
    bad = String[]
    for (id, gname, entries) in NCS925
        nc_ok = true; nmsgs = String[]
        for sc in unique([e[1] for e in entries])
            try
                normals[string(sc)] = sc()
            catch e
                nc_ok = false; push!(nmsgs, "$(sc): $(emsg(e))")
            end
        end
        msgs = String[]; ok = true; accepted = false
        for (sc, inj, want) in entries
            try
                sc(; inj = inj)
                push!(msgs, "the scenario passed under the injection"); ok = false; accepted = true
            catch e
                m = emsg(e); push!(msgs, m)
                startswith(m, want * ":") || (ok = false)
            end
        end
        st = accepted ? "ACCEPTED_UNEXPECTEDLY" : !nc_ok ? "NORMAL_CONTROL_FAIL" : ok ? "REJECTED_AS_EXPECTED" : "WRONG_REASON"
        gates = join(unique([e[3] for e in entries]), "+")
        say("$id: $st (gate=$gates, normal_control=$(nc_ok ? "PASS" : "FAIL")) [$gname] :: $(join(vcat(nmsgs, msgs), " || "))")
        st == "REJECTED_AS_EXPECTED" || push!(bad, id)
    end
    say("normal controls: $(normals)")
    say(@sprintf("elapsed %.1f s", time() - t0))
    write(NC_PATH925, take!(io))
    isempty(bad) || error("negative controls not rejected as expected: $(bad)")
end

main_nc()
