# S92-3 negative controls (spec r2 §5.1): the 21 subcases NC-E1a..NC-E6d. Each subcase (i) runs its scenarios without the injection
# (normal control, must pass) and (ii) runs each injection, which must be rejected by the targeted gate (the error message starts with
# the gate's tag) with the rollback / non-consumption checked inside the scenario (guarded / unconsumed: a changed parent world or a
# consumed spore after the failure turns the rejection into NC-POST, i.e. WRONG_REASON). Test seed 929301 (and the founder patch of
# 929301) only. Writes out/neg_controls.out: one script_sha256 line (s92_3_run.jl and this file), the 21 lines
# "<id>: REJECTED_AS_EXPECTED | ACCEPTED_UNEXPECTEDLY | WRONG_REASON | NORMAL_CONTROL_FAIL (gate=..., normal_control=PASS|FAIL) :: <messages>",
# the normal-control results. A non-rejection is recorded before the script stops with an error.
# phenomenal_claim = :not_certified (fixed).
# usage: julia --project=. -t 12 experiments/s92_3_multigen_topo/neg_controls.jl

include(joinpath(@__DIR__, "s92_3_run.jl"))

# (id, gate, [(scenario, injection, expected tag), ...])
const NCS923 = [
    ("NC-E1a", "settlement (4) independent expected cost", [(sc_settle_add, Inj923(bill_parent_only = true), "SETTLE-4")]),
    ("NC-E1b_bal", "settlement (1a) precheck balance", [(sc_bal_short, Inj923(skip_precheck = true), "SETTLE-1a")]),
    ("NC-E1b_port", "settlement (1b) precheck port boundary", [(sc_port_cross, Inj923(skip_precheck = true), "SETTLE-1b")]),
    ("NC-E1c", "settlement (4) independent expected cost", [(sc_settle_nomut, Inj923(free_copy = true), "SETTLE-4")]),
    ("NC-E2a", "settlement (1c) draw count / atomicity", [(sc_bal_short, Inj923(draw_on_fail = true), "SETTLE-1c"),
                                                           (sc_settle_add, Inj923(redraw = true), "SETTLE-1c")]),
    ("NC-E2b", "settlement (2) frozen-key reproduction / symmetric difference", [(sc_settle_nomut, Inj923(child_swap_none = true), "SETTLE-2")]),
    ("NC-E2c", "settlement (2) frozen-key reproduction", [(sc_settle_add, Inj923(child_add_other = true), "SETTLE-2")]),
    ("NC-E3a", "germination no-inheritance independence audit", [(sc_noinherit, Inj923(noinherit_case = :copy_parent), "GERM-NOINHERIT")]),
    ("NC-E3b", "germination edge-count match", [(sc_noinherit, Inj923(noinherit_case = :parent_n), "GERM-NEDGES")]),
    ("NC-E4a", "SporeRegistry single germination", [(sc_registry, Inj923(reg_case = :double), "REGISTRY-CONSUMED")]),
    ("NC-E4b", "SporeRegistry existence", [(sc_registry, Inj923(reg_case = :unknown), "REGISTRY-UNKNOWN")]),
    ("NC-E4c", "SporeRegistry generation match (emitted_gen = g - 2)", [(sc_registry, Inj923(reg_case = :old_gen), "REGISTRY-GEN")]),
    ("NC-E4d", "SporeRegistry generation match (emitted_gen = g)", [(sc_registry, Inj923(reg_case = :same_gen), "REGISTRY-GEN")]),
    ("NC-E4e", "SporeRegistry owner (seed, arm)", [(sc_registry, Inj923(reg_case = :other_owner), "REGISTRY-OWNER")]),
    ("NC-E5a", "wires duplicate edge", [(sc_wires, Inj923(wires_case = :germ_dup), "WIRES-DUP"), (sc_wires, Inj923(wires_case = :build_dup), "WIRES-DUP")]),
    ("NC-E5b", "wires universe U_48", [(sc_wires, Inj923(wires_case = :germ_rdst), "WIRES-U48"), (sc_wires, Inj923(wires_case = :build_rdst), "WIRES-U48")]),
    ("NC-E5c", "germination circuit edge match", [(sc_wires, Inj923(restore_std = true), "GERM-WIRES")]),
    ("NC-E6a", "settlement (7) 2400-bit port equality", [(sc_settle_nomut, Inj923(port_delta = 1e-6), "SETTLE-7"),
                                                         (sc_settle_nomut, Inj923(port_delta = -1e-6), "SETTLE-7")]),
    ("NC-E6b", "site-by-site 0-bit carrier match", [(sc_settle_nomut, Inj923(swap_cells_settle = true), "SETTLE-3"),
                                                    (sc_germ_carrier, Inj923(swap_cells_germ = true), "GERM-SITE")]),
    ("NC-E6c", "death gate", [(sc_death, Inj923(post_death_cut = true), "DEATH-GATE")]),
    ("NC-E6d", "germination invariants", [(sc_germ_carrier, Inj923(no_carrier = true), "GERM-CARRIER"),
                                          (sc_germ_carrier, Inj923(spontaneous = true), "GERM-CONSERVE")]),
]
[x[1] for x in NCS923] == NC_IDS923 || error("NCS923 ids differ from NC_IDS923")

function main_nc()
    frozen92_3()
    io = IOBuffer()
    say(x...) = (s = string(x...); println(s); flush(stdout); println(io, s))
    t0 = time()
    say("# S92-3 negative controls (spec r2 §5.1); test seed 929301 only; nthreads $(Threads.nthreads())")
    say(script_sha_line())
    fp = founder_patch()
    say("# FOUNDER_PATCH founder_patch_sha256 $(fp.sha) (step $(fp.emitted_step))")
    normals = Dict{String,Any}()
    bad = String[]
    for (id, gname, entries) in NCS923
        # (i) the normal control: every scenario of the subcase passes without the injection
        nc_ok = true; nmsgs = String[]
        for sc in unique([e[1] for e in entries])
            try
                normals[string(sc)] = sc()
            catch e
                nc_ok = false; push!(nmsgs, "$(sc): $(emsg(e))")
            end
        end
        # (ii) every injection rejected by the targeted gate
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
    write(NC_PATH923, take!(io))
    isempty(bad) || error("negative controls not rejected as expected: $(bad)")
end

main_nc()
