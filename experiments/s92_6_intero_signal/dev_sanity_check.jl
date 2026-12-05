# S92-6 one-shot pre-freeze sanity check (D-S92-6-INTERO-SIGNAL.md r1 §2.5, user approval #95 S92-6-3; prediction frozen in
# dev_sanity_pred.md). Test seeds 929601..929604 only (no contact with eval seeds 926001..926016, margin 926017..926024 or spares
# 929605..929608). Gen 0 standing_22 (12 independent uniform 22-edge wirings from U_48 per seed), NOMUT, under the early 3-phase depletion
# drive (env_stat -> env_depl 200 steps from t_depl_start in 100..200 -> env_stat), 2 fixed policies only: ALWAYS_DIVIDE
# (div_mode :forced_div) and ALWAYS_NO_DIVIDE (div_mode :no_div), same wiring / drive / noise / TabL draws, body flag off (:off_zero).
# PHASE_ORACLE, ORACLE_BODY, mutation arms and intero arms are NOT run.
# s92_5_run.jl is included unchanged (its main only runs when it is PROGRAM_FILE). Its run_individual probes the alive state at
# t0 + 399 (DEPL_LEN = 400) and its compute_founder is fixed to seed 929501, so local copies dev_run_individual_s92_6 (probe at
# t0 + 199, the step-head mean_A_pre diagnostic) and dev_compute_founder926 (seed 929601, tag S92-6:founder_tabl) are used; the step
# order, the guards (check_bf! / check_div! / check_kc!) and the settlement call are those of run_individual. check_seed is not called.
# mean_A_pre < 0.09 is a read-only reference diagnostic and enters no verdict.

include(joinpath(@__DIR__, "..", "s92_5_depl_intero", "s92_5_run.jl"))

const DEV_SEEDS926 = [929601, 929602, 929603, 929604]
const DEV_FOUNDER_SEED = 929601
const TAG_FOUNDER926 = "S92-6:founder_tabl"
const TAG_GEN0_926 = "S92-6:gen0_wires"
const TAG_NOISE926 = "S92-6:life_noise"
const TAG_TABL926 = "S92-6:tabl_draw"
const DEPL_LEN_926 = 200
const MEAN_A_THRESH926 = 0.09
const CFG_DIV926 = RunCfg("ALWAYS_DIVIDE", false, :off_zero, :forced_div, nothing)
const CFG_NODIV926 = RunCfg("ALWAYS_NO_DIVIDE", false, :off_zero, :no_div, nothing)

t_depl_start926(seed) = 100 + Int(derive_u32("S92-6:depl_start", seed, 0) % 101)
shift_stat926(seed) = ((seed - 926000) * 173 + 0 * 271) % 999 + 1
shift_depl926(seed) = Int(derive_u32("S92-6:depl_phase", seed, 0) % 200)
function drive926(seed, s)
    t0 = t_depl_start926(seed)
    s < t0 && return AM.env_drive(:env_stat, s + shift_stat926(seed))
    s <= t0 + DEPL_LEN_926 - 1 && return AM.env_drive(:env_depl, (s - t0) + shift_depl926(seed))
    return AM.env_drive(:env_stat, s + shift_stat926(seed))
end

alive_now(life) = !life.dead && !AM._empty_body(life)

# run_individual (s92_5_run.jl) without registry / inj / meters; probe_step: the alive state after step probe_step was fully processed
# (_live, death detection, settlement). aon / ahd: step heads with mean_A_pre < 0.09 / living step heads, per phase (supply, depl, recov).
function dev_run_individual_s92_6(life::OneLife2, seed::Integer, g::Integer, slot::Integer, cfg::RunCfg;
                                  steps::Integer, ru::Vector{UInt64}, drive, t0::Integer, probe_step::Integer, max_emits::Integer = typemax(Int))
    length(ru) >= steps || error("dev_run_individual_s92_6: rand_u64 stream shorter than $steps")
    pred = AM.TabL()
    emits = SporeRecord[]
    emit_seq = 0; nexec = 0
    probe_alive = false
    aon = zeros(Int, 3); ahd = zeros(Int, 3)
    for s in 0:steps-1
        life.dead && break
        if AM._empty_body(life)
            life = detect925(life); break
        end
        gd = drive(s)
        AM._drive_ok(gd) || error("dev_run_individual_s92_6: drive $gd outside {0..5}^2 at step $s")
        ph = s < t0 ? 1 : s <= t0 + DEPL_LEN_926 - 1 ? 2 : 3
        body = body_cells(life.w)
        mean_A_pre = sum(life.w.A[i] for i in body) / length(body)
        ahd[ph] += 1; aon[ph] += mean_A_pre < MEAN_A_THRESH926
        box = AM._Box(AM.NOREC)
        ast = AM.AUEATabLMemState(life, pred, MC.MemoryState(), AD8.cfg, s, AM.NOPENDING, AM.NOREC)
        hx = H925(AM._make_draw(box, AD8, ast, ru[s+1]), s, cfg)
        lh = life
        nl = live925(hx, life, gd); nexec += 1
        check_bf!(hx, cfg, lh, s)
        check_div!(hx, cfg, nl, s)
        check_kc!(hx, lh, nl, s)
        r = box.rec
        pred = r.drawn ? AM.update_c(pred, r.k, r.a_draw, r.Y_t, AM.OpCount()) : pred
        life = nl
        if AM._empty_body(life)
            life = detect925(life); break
        end
        res = try_emit_s92_5!(life, EmitCtx(seed, cfg.arm, cfg.is_mut, g, slot, emit_seq, s))
        if res.status === :emitted
            push!(emits, res.rec); life = res.life; emit_seq = res.rec.emit_seq
            if length(emits) >= max_emits
                s == probe_step && (probe_alive = alive_now(life))
                break
            end
        end
        s == probe_step && (probe_alive = alive_now(life))
    end
    return (life = life, emits = emits, nexec = nexec, probe_alive = probe_alive, alive_end = alive_now(life), aon = aon, ahd = ahd)
end

# compute_founder (s92_5_run.jl) with seed 929601 and tag S92-6:founder_tabl (env_stat, NOMUT, max_emits = 1)
function dev_compute_founder926()
    st = AM.make_s91b_initial_state(DEV_FOUNDER_SEED, AD8)
    l = st.life
    l.w.spontaneous === false || error("FOUNDER: the initial world of $DEV_FOUNDER_SEED has spontaneous = $(l.w.spontaneous)")
    b = build_circuit_from_wires(STD22)
    life = OneLife2(LabCore.init(b), b, l.perm, l.noise, l.w, l.pool, l.t, l.dead, l.death)
    ru = AM.rand_u64_stream(Int(derive_u32(TAG_FOUNDER926, DEV_FOUNDER_SEED)), T_GEN)
    x = dev_run_individual_s92_6(life, DEV_FOUNDER_SEED, 0, 0, CFG_FOUNDER; steps = T_GEN, ru = ru, drive = s -> AM.env_drive(:env_stat, s),
                                 t0 = T_GEN, probe_step = -1, max_emits = 1)
    isempty(x.emits) && error("FOUNDER: no settlement within $T_GEN steps (startup error)")
    r = x.emits[1]
    (r.op === :NONE && r.billed_edges == 22 && length(r.cell_B) == K_CELLS) || error("FOUNDER: malformed founder settlement")
    return (cell_rel = copy(r.cell_rel), cell_B = copy(r.cell_B), sha = founder_sha_of(r.cell_rel, r.cell_B), sites = copy(r.sites),
            emitted_step = r.emitted_step)
end

function run_policy926(fp, seed, wsets, cfg)
    t0 = t_depl_start926(seed)
    t_end = t0 + DEPL_LEN_926 - 1
    supply_paid = 0; total_paid = 0; depl_alive = 0; alive_end = 0
    aon = zeros(Int, 3); ahd = zeros(Int, 3)
    for slot in 1:N_POP
        ns = LabCore.state_int32(LabCore.Mulberry(Int64(derive_u32(TAG_NOISE926, seed, 0, slot))))
        life = _build_and_verify_germinated_life(fp.cell_rel, fp.cell_B, wsets[slot], ns)
        ru = AM.rand_u64_stream(Int(derive_u32(TAG_TABL926, seed, 0, slot)), T_GEN)
        x = dev_run_individual_s92_6(life, seed, 0, slot, cfg; steps = T_GEN, ru = ru, drive = s -> drive926(seed, s), t0 = t0, probe_step = t_end)
        supply_paid += count(r -> r.billed_edges >= 1 && r.emitted_step < t0, x.emits)
        total_paid += count(r -> r.billed_edges >= 1, x.emits)
        depl_alive += x.probe_alive ? 1 : 0
        alive_end += x.alive_end ? 1 : 0
        aon .+= x.aon; ahd .+= x.ahd
    end
    return (supply_paid = supply_paid, total_paid = total_paid, depl_alive = depl_alive, alive_end = alive_end, aon = aon, ahd = ahd)
end

rate_str(on, n) = n == 0 ? "$on/0(NA)" : @sprintf("%d/%d(%.4f)", on, n, on / n)

function main()
    fp = dev_compute_founder926()
    println("S92-6 dev_sanity_check (one-shot Gen 0 standing_22 ALWAYS_DIVIDE vs ALWAYS_NO_DIVIDE; test seeds 929601..929604 only)")
    println("FOUNDER_PATCH_929601: step=$(fp.emitted_step) sha=$(fp.sha)")
    rows = []
    for seed in DEV_SEEDS926
        wsets = [canon_wires(fy_sample(LabCore.Mulberry(Int64(derive_u32(TAG_GEN0_926, seed, slot))), U48, INIT_EDGES)) for slot in 1:N_POP]
        d = run_policy926(fp, seed, wsets, CFG_DIV926)
        n = run_policy926(fp, seed, wsets, CFG_NODIV926)
        tradeoff_ok = (d.supply_paid > n.supply_paid) && (n.depl_alive > d.depl_alive)
        push!(rows, (seed = seed, d = d, n = n, tradeoff_ok = tradeoff_ok))
        println("seed=$seed t_depl_start=$(t_depl_start926(seed)) shift_stat=$(shift_stat926(seed)) shift_depl=$(shift_depl926(seed)) " *
                "supply_paid_div=$(d.supply_paid) supply_paid_nodiv=$(n.supply_paid) " *
                "depl_end_alive_div=$(d.depl_alive)/$N_POP depl_end_alive_nodiv=$(n.depl_alive)/$N_POP " *
                "total_paid_div=$(d.total_paid) total_paid_nodiv=$(n.total_paid) " *
                "alive_end_div=$(d.alive_end)/$N_POP alive_end_nodiv=$(n.alive_end)/$N_POP tradeoff_ok=$tradeoff_ok")
        println("  REF(diagnostic only, not used in verdict) ALWAYS_DIVIDE mean_A_pre<$(MEAN_A_THRESH926) ON rate: " *
                "supply=$(rate_str(d.aon[1], d.ahd[1])) depl=$(rate_str(d.aon[2], d.ahd[2]))")
    end
    div_zero_count = count(r -> r.d.total_paid == 0, rows)
    all_zero = all(r -> r.d.total_paid == 0 && r.n.total_paid == 0, rows)
    tradeoff_count = count(r -> r.tradeoff_ok, rows)
    abort = (div_zero_count >= 2) || all_zero || (tradeoff_count == 0)
    verdict = abort ? "ABORT_TO_D_ROUND" : "PROCEED_SPEC"
    println("SUMMARY: div_zero_count=$div_zero_count/4 all_zero=$all_zero tradeoff_count=$tradeoff_count/4 abort=$abort verdict=$verdict")
end

main()
