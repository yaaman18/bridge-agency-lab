# experiments/s92_common/nc_common.jl: the generic negative-control suite of the S92 spore bed (first cut in the S92-6 I stage;
# discussion/specs/S92-6-draft-intero-signal.md r2 §1, §4.2). The 21 subcases NC-E1a..NC-E6d (the S92-4 settlement / registry /
# germination / wiring subcases, as adapted in S92-5: every arm inherits the spore's wires) on the fixtures of a BedCfg (its founder
# seed is the test seed), the NC-I assertion helpers (rollback / non-consumption guards, the runner that classifies each subcase as
# REJECTED_AS_EXPECTED | ACCEPTED_UNEXPECTEDLY | WRONG_REASON | NORMAL_CONTROL_FAIL). Extracted from
# experiments/s92_5_depl_intero/s92_5_run.jl and neg_controls.jl (left unchanged). Included after spore_bed_common.jl.
# phenomenal_claim = :not_certified (fixed).

# ================================================================ fixtures (the bed's founder seed = its test seed)
fx_ts(bed::BedCfg) = bed.founder_seed
function synth_world(cells; reservoir = 300.0)
    w = LabCore.make_world(; reservoir = reservoir, spontaneous = false)
    for (x, y, b) in cells; i = site(x, y); w.B[i] = Float64(b); w.C[i] = 0x01; end
    return w
end
function synth_life(bed::BedCfg, w, wires; noise_seed = fx_ts(bed))
    b = build_circuit_from_wires(wires)
    return OneLife2(LabCore.init(b), b, copy(PERM17), LabCore.state_int32(LabCore.Mulberry(noise_seed)), w, [0.0, 0.0], 0, false, nothing)
end
const DISTINCT7 = [0.61, 0.62, 0.63, 0.6, 0.6, 0.6, 0.6]
line7(; reservoir = 300.0, vals = fill(0.6, 7)) = synth_world([(x, 8, vals[x-3]) for x in 4:10]; reservoir = reservoir)
mkctx(bed::BedCfg, arm::ArmCfg; seed = fx_ts(bed), gen = 0, slot = 1, emit_seq = 0, step = 0) = EmitCtx(seed, arm.name, arm.is_mut, gen, slot, emit_seq, step)
first_u(bed::BedCfg, seed, gen, slot, next_seq) = mrng(tag_of(bed, "mut"), seed, gen, slot, next_seq)()
function find_seq(bed::BedCfg, pred; seed = fx_ts(bed), gen = 0, slot = 1)
    for es in 0:100_000
        pred(first_u(bed, seed, gen, slot, es + 1)) && return es
    end
    error("find_seq: no key")
end
seq_del(bed::BedCfg; kw...) = find_seq(bed, u -> u < P_DEL; kw...)
seq_add(bed::BedCfg; kw...) = find_seq(bed, u -> P_DEL <= u < P_MUT; kw...)
seq_none(bed::BedCfg; kw...) = find_seq(bed, u -> u >= P_MUT; kw...)
function synth_spore(bed::BedCfg, arm::ArmCfg, wires; gen = 0, slot = 1, emit_seq = 0, vals = DISTINCT7, seed = fx_ts(bed))
    x = try_emit!(bed, synth_life(bed, line7(; vals = vals), wires), mkctx(bed, arm; seed = seed, gen = gen, slot = slot, emit_seq = emit_seq))
    x.status === :emitted || error("NC-SCENARIO: synthetic spore not emitted ($(x.status))")
    return x.rec
end
with_id(r::SporeRecord, id::SporeId) = SporeRecord(id, r.owner_seed, r.owner_arm, id[1], id[2], id[3], r.emitted_step, r.op, r.decision_calls,
                                                   r.rng_calls, copy(r.parent_wires), r.parent_n_edges, copy(r.wires), r.child_n_edges,
                                                   r.wires_sha256, r.billed_edges, r.charged_cost, copy(r.sites), copy(r.cell_rel), copy(r.cell_B))
# NC-I assertion helpers: a rejected settlement leaves the parent's world unchanged; a failed germination consumes nothing.
function guarded(f, life)
    snap = world_snap(life.w)
    try
        return f()
    catch
        world_same(life.w, snap) || error("NC-POST: the parent's world changed after the rejected settlement")
        rethrow()
    end
end
function unconsumed(f, regs_ids...)
    try
        return f()
    catch
        for (reg, ids) in regs_ids
            for id in ids
                id isa Integer ? (id in reg.founder_slots_used && error("NC-POST: founder slot $id marked used after a failure")) :
                                 (id in reg.consumed && error("NC-POST: spore $id consumed after a failed germination"))
            end
        end
        rethrow()
    end
end
nc_vacuous(cond::Bool, msg) = cond || error("NC-SCENARIO: " * msg)

# ================================================================ NC-E1a..NC-E6d scenarios (the injection must be rejected; NOINJ must pass)
function sc_settle_nomut(bed::BedCfg; inj::Inj = NOINJ)
    TS = fx_ts(bed)
    fp = founder_patch(bed)
    out = []
    for (tag, life, ctx) in (("line7", synth_life(bed, line7(; vals = DISTINCT7), STD22), mkctx(bed, ARM_NOMUT)),
                             ("founder pre-state $(bed.founder_seed)", fp.pre_life, EmitCtx(bed.founder_seed, FOUNDER_ARM.name, false, 0, 0, 0, fp.emitted_step)))
        x = guarded(() -> try_emit!(bed, life, ctx; inj = inj), life)
        chk(x.status === :emitted && x.rec.op === :NONE && x.rec.billed_edges == 22 && x.decision_calls == 1 && x.rng_calls == 0,
            "NC-SCENARIO: $tag NOMUT settlement $(x.status)")
        chk(length(unique(x.rec.cell_B)) >= 2, "NC-SCENARIO: $tag carrier values all equal (the swap would be vacuous)")
        push!(out, (tag, x.rec.billed_edges))
    end
    return out
end
function sc_settle_add(bed::BedCfg; inj::Inj = NOINJ)
    TS = fx_ts(bed)
    es = seq_add(bed)
    life = synth_life(bed, line7(; vals = DISTINCT7), STD22)
    x = guarded(() -> try_emit!(bed, life, mkctx(bed, ARM_LIVE; emit_seq = es); inj = inj), life)
    chk(x.status === :emitted && x.rec.op === :ADD && x.rec.billed_edges == 23 && x.rec.child_n_edges == 23 && x.rng_calls == 2 &&
        x.decision_calls == 1, "NC-SCENARIO: ADD settlement $(x.status) $(x.status === :emitted ? x.rec.op : :none)")
    return (emit_seq = es, op = x.rec.op, billed = x.rec.billed_edges)
end
bal22_world() = synth_world([(4, 8, 0.6), (5, 8, 0.6), (6, 8, 0.6), (7, 8, 0.375), (8, 8, 0.2), (9, 8, 0.2), (10, 8, 0.2)])
function sc_bal_short(bed::BedCfg; inj::Inj = NOINJ)
    TS = fx_ts(bed)
    chk(q_units(0.375) == 22 && q_units(0.2) == 0, "NC-SCENARIO: bal22 fixture q")
    out = []
    for arm in (ARM_LIVE, ARM_NOMUT)
        life = synth_life(bed, bal22_world(), STD22)
        x = guarded(() -> try_emit!(bed, life, mkctx(bed, arm); inj = inj), life)
        chk(x.status === :insufficient && x.decision_calls == 0 && x.rng_calls == 0 && x.life === life,
            "NC-SCENARIO: bal22 $(arm.name) gave $(x.status) ($(x.decision_calls) / $(x.rng_calls))")
        push!(out, (arm.name, x.status))
    end
    return out
end
const R_CROSS23 = 256.0 - 23.0 / 128.0 + 2.0^-45
function sc_port_cross(bed::BedCfg; inj::Inj = NOINJ)
    TS = fx_ts(bed)
    chk(port_exact(R_CROSS23, 22) && !port_exact(R_CROSS23, 23), "NC-SCENARIO: the port-cross fixture is not a 23-unit boundary")
    out = []
    for arm in (ARM_NOMUT, ARM_LIVE)
        life = synth_life(bed, line7(; reservoir = R_CROSS23), STD22)
        x = guarded(() -> try_emit!(bed, life, mkctx(bed, arm); inj = inj), life)
        chk(x.status === :port_boundary_deferred && x.decision_calls == 0 && x.rng_calls == 0 && x.life === life,
            "NC-SCENARIO: port-cross $(arm.name) gave $(x.status)")
        push!(out, (arm.name, x.status))
    end
    return out
end
# germination inheritance (the S92-4 no-inheritance subcases adapted; every S92-5 arm inherits): a NONE spore (slot 1) and an ADD spore
# (slot 2) of INTERO_LIVE_MUT, germinated at generation 1
function sc_inherit_germ(bed::BedCfg; inj::Inj = NOINJ)
    TS = fx_ts(bed)
    reg = SporeRegistry(TS, ARM_LIVE.name)
    ra = synth_spore(bed, ARM_LIVE, STD22; slot = 1, emit_seq = seq_none(bed; slot = 1))
    rb = synth_spore(bed, ARM_LIVE, STD22; slot = 2, emit_seq = seq_add(bed; slot = 2))
    chk(ra.op === :NONE && rb.op === :ADD && rb.parent_n_edges != rb.child_n_edges, "NC-SCENARIO: inheritance fixture ops")
    register_spore!(reg, ra); register_spore!(reg, rb)
    kids = []
    for (j, r) in enumerate((ra, rb))
        l = unconsumed(reg => [x.spore_id for x in (ra, rb)[j:end]]) do
            germinate_structural_spore!(bed, reg, r, 1, j, germ_wires_for(bed, r, TS, 1, j; inj = inj); inj = inj)
        end
        cw = canonical_wires(l.b)
        chk(cw == r.wires && length(cw) == r.child_n_edges, "NC-SCENARIO: inherited child wires")
        push!(kids, length(cw))
    end
    return kids
end
function sc_registry(bed::BedCfg; inj::Inj = NOINJ)
    TS = fx_ts(bed)
    rA = SporeRegistry(TS, ARM_LIVE.name); rB = SporeRegistry(TS, ARM_OFF.name)
    s0 = synth_spore(bed, ARM_LIVE, STD22; gen = 0, emit_seq = seq_none(bed; gen = 0))
    s1 = synth_spore(bed, ARM_LIVE, STD22; gen = 1, emit_seq = seq_none(bed; gen = 1))
    s2 = synth_spore(bed, ARM_LIVE, STD22; gen = 2, emit_seq = seq_none(bed; gen = 2))
    sb = synth_spore(bed, ARM_OFF, STD22; gen = 1, emit_seq = seq_none(bed; gen = 1))
    for r in (s0, s1, s2); register_spore!(rA, r); end
    register_spore!(rB, sb)
    ids = [s0.spore_id, s1.spore_id, s2.spore_id]
    germ(reg, r) = germinate_structural_spore!(bed, reg, r, 2, 1, germ_wires_for(bed, r, TS, 2, 1))
    c = inj.reg_case
    c === :unknown && unconsumed(() -> germ(rA, with_id(s1, (1, 5, 1))), rA => ids)
    c === :old_gen && unconsumed(() -> germ(rA, s0), rA => ids)
    c === :same_gen && unconsumed(() -> germ(rA, s2), rA => ids)
    c === :other_owner && unconsumed(() -> germ(rA, sb), rA => ids, rB => [sb.spore_id])
    l = germ(rA, s1)
    chk(rA.consumed == Set([s1.spore_id]) && isempty(rB.consumed) && canonical_wires(l.b) == s1.wires, "NC-SCENARIO: registry state")
    c === :double && unconsumed(() -> germ(rA, s1), rA => [s0.spore_id, s2.spore_id])
    chk(rA.consumed == Set([s1.spore_id]), "NC-SCENARIO: registry consumed set changed")
    return (consumed = collect(rA.consumed), registered = length(rA.records))
end
# wires: a 22-wire spore (slot 1) and a 0-wire (zero-cost) spore (slot 2) of INTERO_LIVE_MUT, germinated at generation 1; the
# construction injections (NC-E5a/b, NC-I7) build a circuit from an illegal wire set
function sc_wires(bed::BedCfg; inj::Inj = NOINJ)
    TS = fx_ts(bed)
    reg = SporeRegistry(TS, ARM_LIVE.name)
    r1 = synth_spore(bed, ARM_LIVE, STD22; slot = 1, emit_seq = seq_none(bed; slot = 1))
    r0 = synth_spore(bed, ARM_LIVE, EMPTY0; slot = 2, emit_seq = seq_none(bed; slot = 2))
    chk(r0.child_n_edges == 0 && r0.billed_edges == 0 && r1.child_n_edges == 22, "NC-SCENARIO: wires fixture")
    register_spore!(reg, r1); register_spore!(reg, r0)
    ids = [r1.spore_id, r0.spore_id]
    wc = inj.wires_case
    wc === :build_dup && build_circuit_from_wires([(9, 9), (9, 9)])             # NC-E5a only
    wc === :build_rdst && build_circuit_from_wires([(9, 1)])                    # NC-E5b only
    wc === :build_rbdst && build_circuit_from_wires([(9, RB_NODE)])             # NC-I7 only
    wc === :build_mdsrc && build_circuit_from_wires([(MD_NODE, 9)])             # NC-I7 only
    l1 = unconsumed(() -> germinate_structural_spore!(bed, reg, r1, 1, 1, germ_wires_for(bed, r1, TS, 1, 1); inj = inj), reg => ids)
    l0 = unconsumed(() -> germinate_structural_spore!(bed, reg, r0, 1, 2, germ_wires_for(bed, r0, TS, 1, 2); inj = inj), reg => [r0.spore_id])
    chk(length(l1.b.edges) == 22 && isempty(l0.b.edges), "NC-SCENARIO: wires germination edges")
    chk(!any(e -> e[2] == RB_NODE || e[1] == MD_NODE || e[2] in RNODES, U65) && all(e -> e in U65, [(RB_NODE, MD_NODE), (RB_NODE, 9), (6, MD_NODE)]),
        "NC-SCENARIO: U_65 membership")
    return (edges = (length(l1.b.edges), length(l0.b.edges)),)
end
function sc_germ_carrier(bed::BedCfg; inj::Inj = NOINJ)
    TS = fx_ts(bed)
    reg = SporeRegistry(TS, ARM_LIVE.name)
    r = synth_spore(bed, ARM_LIVE, STD22; emit_seq = seq_none(bed))
    chk(length(unique(r.cell_B)) == K_CELLS, "NC-SCENARIO: carrier values not distinct")
    register_spore!(reg, r)
    l = unconsumed(() -> germinate_structural_spore!(bed, reg, r, 1, 1, germ_wires_for(bed, r, TS, 1, 1); inj = inj), reg => [r.spore_id])
    chk(all(m -> l.w.B[site(12 + r.cell_rel[m][1], 12 + r.cell_rel[m][2])] === r.cell_B[m], 1:K_CELLS), "NC-SCENARIO: carrier sites")
    regf = SporeRegistry(TS, ARM_LIVE.name)
    lf = unconsumed(() -> germinate_founder!(bed, regf, 1, founder_patch(bed), gen0_wires(bed, TS, 1); inj = inj), regf => [1])
    chk(LabCore.nconstituents(lf.w) == K_CELLS && regf.founder_slots_used == Set([1]), "NC-SCENARIO: founder germination")
    return (g1 = LabCore.nconstituents(l.w), founder = LabCore.nconstituents(lf.w))
end
function sc_death(bed::BedCfg; inj::Inj = NOINJ)
    TS = fx_ts(bed)
    cl = _build_and_verify_germinated_life([(0, 0), (1, 0), (2, 0)], [0.25, 0.25, 0.25], EMPTY0, noise_state(bed, TS, 0, 1))
    x = run_individual(bed, cl, TS, 0, 1, cfg_arm(ARM_LIVE), nothing; inj = inj)
    chk(x.dead && x.death >= 0 && x.ndet == 1, "NC-SCENARIO: the death fixture did not die within $T_GEN steps (vacuous)")
    chk(x.ncut == x.nexec - 1, "NC-SCENARIO: $(x.ncut) cut attempts for $(x.nexec) living steps (the dying step must have none)")
    chk(throws_prefix(() -> try_emit!(bed, x.life, mkctx(bed, ARM_LIVE; step = x.death + 1)), "DEATH-GATE"), "NC-SCENARIO: a cut on a dead life was not rejected")
    e = deepcopy(cl); e.w.C .= 0x00
    chk(throws_prefix(() -> try_emit!(bed, e, mkctx(bed, ARM_LIVE)), "DEATH-GATE"), "NC-SCENARIO: a cut on an empty body was not rejected")
    return (died_at = x.death, living_steps = x.nexec, cut_attempts = x.ncut)
end

# ================================================================ the NC-E table and the runner
# (id, gate, [(scenario, injection, expected tag), ...]); each scenario is called as sc(bed) (normal control) and sc(bed; inj = inj).
nc_e_entries() = [
    ("NC-E1a", "settlement (4) independent expected cost", [(sc_settle_add, Inj(bill_parent_only = true), "SETTLE-4")]),
    ("NC-E1b_bal", "settlement (1a) precheck balance", [(sc_bal_short, Inj(skip_precheck = true), "SETTLE-1a")]),
    ("NC-E1b_port", "settlement (1b) precheck port boundary", [(sc_port_cross, Inj(skip_precheck = true), "SETTLE-1b")]),
    ("NC-E1c", "settlement (4) independent expected cost", [(sc_settle_nomut, Inj(free_copy = true), "SETTLE-4")]),
    ("NC-E2a", "settlement (1c) draw count / atomicity", [(sc_bal_short, Inj(draw_on_fail = true), "SETTLE-1c"),
                                                           (sc_settle_add, Inj(redraw = true), "SETTLE-1c")]),
    ("NC-E2b", "settlement (2) frozen-key reproduction / symmetric difference", [(sc_settle_nomut, Inj(child_swap_none = true), "SETTLE-2")]),
    ("NC-E2c", "settlement (2) frozen-key reproduction", [(sc_settle_add, Inj(child_add_other = true), "SETTLE-2")]),
    ("NC-E3a", "germination inheritance audit (an independent same-size rewiring)", [(sc_inherit_germ, Inj(germ_case = :independent), "GERM-INHERIT")]),
    ("NC-E3b", "germination edge-count match (the parent's wires)", [(sc_inherit_germ, Inj(germ_case = :parent_n), "GERM-NEDGES")]),
    ("NC-E4a", "SporeRegistry single germination", [(sc_registry, Inj(reg_case = :double), "REGISTRY-CONSUMED")]),
    ("NC-E4b", "SporeRegistry existence", [(sc_registry, Inj(reg_case = :unknown), "REGISTRY-UNKNOWN")]),
    ("NC-E4c", "SporeRegistry generation match (emitted_gen = g - 2)", [(sc_registry, Inj(reg_case = :old_gen), "REGISTRY-GEN")]),
    ("NC-E4d", "SporeRegistry generation match (emitted_gen = g)", [(sc_registry, Inj(reg_case = :same_gen), "REGISTRY-GEN")]),
    ("NC-E4e", "SporeRegistry owner (seed, arm)", [(sc_registry, Inj(reg_case = :other_owner), "REGISTRY-OWNER")]),
    ("NC-E5a", "wires duplicate edge", [(sc_wires, Inj(wires_case = :germ_dup), "WIRES-DUP"), (sc_wires, Inj(wires_case = :build_dup), "WIRES-DUP")]),
    ("NC-E5b", "wires universe U_65 (dst in R)", [(sc_wires, Inj(wires_case = :germ_rdst), "WIRES-U65"), (sc_wires, Inj(wires_case = :build_rdst), "WIRES-U65")]),
    ("NC-E5c", "germination circuit edge match", [(sc_wires, Inj(restore_std = true), "GERM-WIRES")]),
    ("NC-E6a", "settlement (7) 2400-bit port equality", [(sc_settle_nomut, Inj(port_delta = 1e-6), "SETTLE-7"),
                                                         (sc_settle_nomut, Inj(port_delta = -1e-6), "SETTLE-7")]),
    ("NC-E6b", "site-by-site 0-bit carrier match", [(sc_settle_nomut, Inj(swap_cells_settle = true), "SETTLE-3"),
                                                    (sc_germ_carrier, Inj(swap_cells_germ = true), "GERM-SITE")]),
    ("NC-E6c", "death gate", [(sc_death, Inj(post_death_cut = true), "DEATH-GATE")]),
    ("NC-E6d", "germination invariants", [(sc_germ_carrier, Inj(no_carrier = true), "GERM-CARRIER"),
                                          (sc_germ_carrier, Inj(spontaneous = true), "GERM-CONSERVE")]),
]
const NC_E_IDS = ["NC-E1a", "NC-E1b_bal", "NC-E1b_port", "NC-E1c", "NC-E2a", "NC-E2b", "NC-E2c", "NC-E3a", "NC-E3b",
                  "NC-E4a", "NC-E4b", "NC-E4c", "NC-E4d", "NC-E4e", "NC-E5a", "NC-E5b", "NC-E5c", "NC-E6a", "NC-E6b", "NC-E6c", "NC-E6d"]
# One subcase: (i) every scenario without the injection (normal control, must pass), (ii) each injection, rejected by the targeted gate
# (the message starts with the expected tag). Returns the status, the log line and the normal-control results.
function nc_run_entry(bed::BedCfg, id, gname, entries)
    nc_ok = true; nmsgs = String[]; normals = Dict{String,Any}()
    for sc in unique([e[1] for e in entries])
        try
            normals[string(sc)] = sc(bed)
        catch e
            nc_ok = false; push!(nmsgs, "$(sc): $(emsg(e))")
        end
    end
    msgs = String[]; ok = true; accepted = false
    for (sc, inj, want) in entries
        try
            sc(bed; inj = inj)
            push!(msgs, "the scenario passed under the injection"); ok = false; accepted = true
        catch e
            m = emsg(e); push!(msgs, m)
            startswith(m, want * ":") || (ok = false)
        end
    end
    st = accepted ? "ACCEPTED_UNEXPECTEDLY" : !nc_ok ? "NORMAL_CONTROL_FAIL" : ok ? "REJECTED_AS_EXPECTED" : "WRONG_REASON"
    gates = join(unique([e[3] for e in entries]), "+")
    line = "$id: $st (gate=$gates, normal_control=$(nc_ok ? "PASS" : "FAIL")) [$gname] :: $(join(vcat(nmsgs, msgs), " || "))"
    return (status = st, line = line, normals = normals)
end
# Every subcase in order; the log lines through `say`; returns the ids not REJECTED_AS_EXPECTED and the normal-control results.
function nc_run_suite(bed::BedCfg, ncs, say)
    normals = Dict{String,Any}(); bad = String[]
    for (id, gname, entries) in ncs
        r = nc_run_entry(bed, id, gname, entries)
        merge!(normals, r.normals)
        say(r.line)
        r.status == "REJECTED_AS_EXPECTED" || push!(bad, id)
    end
    return (bad = bad, normals = normals)
end
