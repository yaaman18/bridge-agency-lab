# S92-5 one-shot pre-freeze sanity check (D-S92-5-DEPL-INTERO-DENOVO.md r2 §2.5, user approval #94 S92-5-2; prediction frozen in
# dev_sanity_pred.md). Test seeds 929501..929504 only (no contact with eval seeds 925001..925024 or spare 929505..929508).
# Gen 0 standing_22 (12 independent uniform 22-edge wirings from U_48 per seed), NOMUT, under the 3-phase depletion drive
# (env_stat -> env_depl 400 steps -> env_stat), 2 fixed policies only: ALWAYS_DIVIDE (allow_div = true) and ALWAYS_NO_DIVIDE
# (allow_div = false), same wiring / drive / noise / TabL draws. ORACLE_BODY, mutation arms and intero arms are NOT run.
# s92_4_run.jl is included unchanged (its main only runs when it is PROGRAM_FILE); run_individual hard-codes allow_div = true, so a
# local copy dev_run_individual_s92_5 takes allow_div and records the alive state at the end of the last depletion step.

include(joinpath(@__DIR__, "..", "s92_4_longterm_denovo", "s92_4_run.jl"))

const DEV_SEEDS925 = [929501, 929502, 929503, 929504]
const DEV_FOUNDER_SEED = 929501
const TAG_FOUNDER925 = "S92-5:founder_tabl"
const TAG_GEN0_925 = "S92-5:gen0_wires"
const TAG_NOISE925 = "S92-5:life_noise"
const TAG_TABL925 = "S92-5:tabl_draw"
const DEPL_LEN = 400
const ARM_DIV925 = ArmCfg("ALWAYS_DIVIDE", true, false)
const ARM_NODIV925 = ArmCfg("ALWAYS_NO_DIVIDE", true, false)

t_depl_start(seed) = 250 + Int(derive_u32("S92-5:depl_start", seed, 0) % 201)
shift_stat(seed) = ((seed - 925000) * 173 + 0 * 271) % 999 + 1
shift_depl(seed) = Int(derive_u32("S92-5:depl_phase", seed, 0) % 200)
function drive925(seed, s)
    t0 = t_depl_start(seed)
    s < t0 && return AM.env_drive(:env_stat, s + shift_stat(seed))
    s <= t0 + DEPL_LEN - 1 && return AM.env_drive(:env_depl, (s - t0) + shift_depl(seed))
    return AM.env_drive(:env_stat, s + shift_stat(seed))
end

alive_now(life) = !life.dead && !AM._empty_body(life)

# run_individual (s92_4_run.jl) with allow_div as an argument; probe_step: the alive state after step probe_step was fully processed
# (_live, death detection, settlement). No inj, no registry, no max_emits.
function dev_run_individual_s92_5(life::OneLife2, seed::Integer, g::Integer, slot::Integer, arm::ArmCfg, allow_div::Bool;
                                  steps::Integer, ru::Vector{UInt64}, drive, probe_step::Integer)
    length(ru) >= steps || error("dev_run_individual_s92_5: rand_u64 stream shorter than $steps")
    pred = AM.TabL()
    emits = SporeRecord[]
    emit_seq = 0; nexec = 0
    probe_alive = false
    for s in 0:steps-1
        life.dead && break
        if AM._empty_body(life)
            life = detect924(life); break
        end
        gd = drive(s)
        AM._drive_ok(gd) || error("dev_run_individual_s92_5: drive $gd outside {0..5}^2 at step $s")
        box = AM._Box(AM.NOREC)
        ast = AM.AUEATabLMemState(life, pred, MC.MemoryState(), AD8.cfg, s, AM.NOPENDING, AM.NOREC)
        hx = H924(AM._make_draw(box, AD8, ast, ru[s+1]), allow_div, 0.0, 0.0)
        nl = live924(hx, life, gd); nexec += 1
        r = box.rec
        pred = r.drawn ? AM.update_c(pred, r.k, r.a_draw, r.Y_t, AM.OpCount()) : pred
        life = nl
        if AM._empty_body(life)
            life = detect924(life); break
        end
        res = try_emit_s92_4!(life, EmitCtx(seed, arm.name, arm.is_mut, g, slot, emit_seq, s))
        if res.status === :emitted
            push!(emits, res.rec); life = res.life; emit_seq = res.rec.emit_seq
        end
        s == probe_step && (probe_alive = alive_now(life))
    end
    return (life = life, emits = emits, nexec = nexec, probe_alive = probe_alive, alive_end = alive_now(life))
end

function dev_compute_founder925()
    st = AM.make_s91b_initial_state(DEV_FOUNDER_SEED, AD8)
    l = st.life
    l.w.spontaneous === false || error("FOUNDER: spontaneous != false")
    b = build_circuit_from_wires(STD22)
    life = OneLife2(LabCore.init(b), b, l.perm, l.noise, l.w, l.pool, l.t, l.dead, l.death)
    ru = AM.rand_u64_stream(Int(derive_u32(TAG_FOUNDER925, DEV_FOUNDER_SEED)), T_GEN)
    x = run_individual(life, DEV_FOUNDER_SEED, 0, 0, FOUNDER_ARM, nothing;
                       steps = T_GEN, ru = ru, drive = s -> AM.env_drive(:env_stat, s), max_emits = 1)
    isempty(x.emits) && error("FOUNDER: no settlement within $T_GEN steps")
    r = x.emits[1]
    return (cell_rel = copy(r.cell_rel), cell_B = copy(r.cell_B),
            sha = founder_sha_of(r.cell_rel, r.cell_B), sites = copy(r.sites), emitted_step = r.emitted_step)
end

function run_policy925(fp, seed, wsets, arm, allow_div)
    t0 = t_depl_start(seed)
    t_end = t0 + DEPL_LEN - 1
    supply_paid = 0; total_paid = 0; depl_alive = 0; alive_end = 0
    for slot in 1:N_POP
        ns = LabCore.state_int32(LabCore.Mulberry(Int64(derive_u32(TAG_NOISE925, seed, 0, slot))))
        life = _build_and_verify_germinated_life(fp.cell_rel, fp.cell_B, wsets[slot], ns)
        ru = AM.rand_u64_stream(Int(derive_u32(TAG_TABL925, seed, 0, slot)), T_GEN)
        x = dev_run_individual_s92_5(life, seed, 0, slot, arm, allow_div;
                                     steps = T_GEN, ru = ru, drive = s -> drive925(seed, s), probe_step = t_end)
        supply_paid += count(r -> r.billed_edges >= 1 && r.emitted_step < t0, x.emits)
        total_paid += count(r -> r.billed_edges >= 1, x.emits)
        depl_alive += x.probe_alive ? 1 : 0
        alive_end += x.alive_end ? 1 : 0
    end
    return (supply_paid = supply_paid, total_paid = total_paid, depl_alive = depl_alive, alive_end = alive_end)
end

function main()
    fp = dev_compute_founder925()
    println("S92-5 dev_sanity_check (one-shot Gen 0 standing_22 ALWAYS_DIVIDE vs ALWAYS_NO_DIVIDE; test seeds 929501..929504 only)")
    println("FOUNDER_PATCH_929501: step=$(fp.emitted_step) sha=$(fp.sha)")
    rows = []
    for seed in DEV_SEEDS925
        wsets = [canon_wires(fy_sample(LabCore.Mulberry(Int64(derive_u32(TAG_GEN0_925, seed, slot))), U48, INIT_EDGES)) for slot in 1:N_POP]
        d = run_policy925(fp, seed, wsets, ARM_DIV925, true)
        n = run_policy925(fp, seed, wsets, ARM_NODIV925, false)
        tradeoff_ok = (d.supply_paid > n.supply_paid) && (n.depl_alive > d.depl_alive)
        push!(rows, (seed = seed, d = d, n = n, tradeoff_ok = tradeoff_ok))
        println("seed=$seed t_depl_start=$(t_depl_start(seed)) shift_stat=$(shift_stat(seed)) shift_depl=$(shift_depl(seed)) " *
                "supply_paid_div=$(d.supply_paid) supply_paid_nodiv=$(n.supply_paid) " *
                "depl_end_alive_div=$(d.depl_alive)/$N_POP depl_end_alive_nodiv=$(n.depl_alive)/$N_POP " *
                "total_paid_div=$(d.total_paid) total_paid_nodiv=$(n.total_paid) " *
                "alive_end_div=$(d.alive_end)/$N_POP alive_end_nodiv=$(n.alive_end)/$N_POP tradeoff_ok=$tradeoff_ok")
    end
    div_zero_count = count(r -> r.d.total_paid == 0, rows)
    all_zero = all(r -> r.d.total_paid == 0 && r.n.total_paid == 0, rows)
    tradeoff_count = count(r -> r.tradeoff_ok, rows)
    abort = (div_zero_count >= 2) || all_zero || (tradeoff_count == 0)
    verdict = abort ? "ABORT_TO_D_ROUND" : "PROCEED_SPEC"
    println("SUMMARY: div_zero_count=$div_zero_count/4 all_zero=$all_zero tradeoff_count=$tradeoff_count/4 abort=$abort verdict=$verdict")
end

main()
