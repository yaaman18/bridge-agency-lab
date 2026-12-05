# S92-6 negative controls (spec r2 §4.2): the 21 subcases NC-E1a..NC-E6d of the common suite experiments/s92_common/nc_common.jl
# (through the common bed s92_common) + the 11 S92-6 subcases NC-I1..NC-I11 = 32, on the S92-6 configuration BED6 (mean_A_pre < 0.09).
# Each subcase (i) runs its scenarios without the injection (normal control, must pass) and (ii) runs each injection, which must be
# rejected by the targeted gate (the error message starts with the gate's tag); rollback / non-consumption are checked inside the
# scenarios (NC-POST turns a rejection into WRONG_REASON). Test seed 929601 (and the founder patch of 929601) only.
# Writes out/neg_controls.out: exactly 1 script_sha256 line "script_sha256 run=<sha> nc=<sha> common_bed=<sha> common_nc=<sha>", the 32
# lines "<id>: REJECTED_AS_EXPECTED | ACCEPTED_UNEXPECTEDLY | WRONG_REASON | NORMAL_CONTROL_FAIL (gate=..., normal_control=PASS|FAIL) [...] ::
# <messages>", the normal-control results. A non-rejection is recorded before the script stops with an error.
# phenomenal_claim = :not_certified (fixed).
# usage: julia --project=. experiments/s92_6_intero_signal/neg_controls.jl

include(joinpath(@__DIR__, "s92_6_run.jl"))

# (id, gate, [(scenario, injection, expected tag), ...]); every scenario is called as sc(BED6) and sc(BED6; inj = inj)
const NC_I_ENTRIES = [
    ("NC-I1", "OFF arm body-flag source / value (off_zero, false)", [(sc_off_arm, Inj(off_case = :self_source), "INTERO-OFF"),
                                                                     (sc_off_arm, Inj(off_case = :true_value), "INTERO-OFF")]),
    ("NC-I2", "YOKED arm source identity (no own-body read, by source and reference)", [(sc_yoked_arm, Inj(yoked_case = :self_source), "INTERO-YOKED"),
                                                                                         (sc_yoked_arm, Inj(yoked_case = :self_ref), "INTERO-YOKED")]),
    ("NC-I3", "YOKED donor origin metadata (YOKED_DONOR of the same (seed, g, slot))", [(sc_yoked_arm, Inj(yoked_case = :live_record), "YOKED-ORIGIN")]),
    ("NC-I4", "body flag causal order (mean_A_pre at the step head, before the matter step)", [(sc_live_arm, Inj(future_bf = true), "INTERO-CAUSAL")]),
    ("NC-I5", "division gate in :normal only (allow_div = !md; :no_div and :time_gate not rejected)", [(sc_div_modes, Inj(normal_nodiv = true), "DIV-GATE")]),
    ("NC-I6", "md has no immediate side effect (same step head, before division)", [(sc_md_side, Inj(md_side = :mcost), "MD-SIDE"),
                                                                                    (sc_md_side, Inj(md_side = :kc_on_fire), "MD-SIDE")]),
    ("NC-I7", "wires universe U_65 (rb dst, md src)", [(sc_wires, Inj(wires_case = :germ_rbdst), "WIRES-U65"), (sc_wires, Inj(wires_case = :germ_mdsrc), "WIRES-U65"),
                                                       (sc_wires, Inj(wires_case = :build_rbdst), "WIRES-U65"), (sc_wires, Inj(wires_case = :build_mdsrc), "WIRES-U65")]),
    ("NC-I8", "KC (nk_active + n_md) every step", [(sc_kc_md, Inj(free_md = true), "KC-MD")]),
    ("NC-I9", "billing parity across arms (KC n_md, total upkeep at equal (q, sg), spore charge)",
     [(sc_bill_parity, Inj(bill_skew = :md, bill_skew_arm = "INTERO_OFF_MUT"), "BILL-PARITY"),
      (sc_bill_parity, Inj(bill_skew = :surcharge, bill_skew_arm = "INTERO_YOKED_MUT"), "BILL-PARITY")]),
    ("NC-I10", "explore = true (md route)", [(sc_explore, Inj(explore_off = true), "INTERO-EXPLORE")]),
    ("NC-I11", "MD_RB_OFF pair: counterexample identity and 2-step positive cut", [(sc_mdrboff_counter, Inj(cf_over = true), "MDRBOFF-COUNTER"),
                                                                                    (sc_mdrboff_positive, Inj(cf_shortcircuit = true), "MDRBOFF-POSITIVE")]),
]
const NCS926 = vcat(nc_e_entries(), NC_I_ENTRIES)
([x[1] for x in NCS926] == NC_IDS926 && [x[1] for x in nc_e_entries()] == NC_E_IDS) || error("NCS926 ids differ from NC_IDS926")

function main_nc()
    frozen92_6()
    common_sha_check()
    io = IOBuffer()
    say(x...) = (s = string(x...); println(s); flush(stdout); println(io, s))
    t0 = time()
    say("# S92-6 negative controls (spec r2 §4.2: NC-E1a..NC-E6d via s92_common + NC-I1..NC-I11); test seed $(TS) only; nthreads $(Threads.nthreads())")
    say(script_sha_line())
    fp = founder_patch(BED6)
    say("# FOUNDER_PATCH founder_patch_sha256 $(fp.sha) (step $(fp.emitted_step); frozen $(fp.sha == FOUNDER_SHA926 ? "match" : "MISMATCH"))")
    r = nc_run_suite(BED6, NCS926, say)
    say("# normal controls: $(r.normals)")
    say(@sprintf("# elapsed %.1f s", time() - t0))
    write(BED_BOOT.nc_path, take!(io))
    isempty(r.bad) || error("negative controls not rejected as expected: $(r.bad)")
end

main_nc()
