# S92-4 one-shot pre-freeze Gen 0 viability sanity check for Block B (clonal_22)
# Uses ONLY dev test seeds 929401..929404 (no contact with eval seeds 924001..924024 or spare 929405..929408).
# Checks ONLY the pre-frozen abort criterion (>= 2/4 Gen 0 zero-spore extinctions -> ABORT_TO_D_ROUND).
# Does NOT compare arms or tune p_mut.

include(joinpath(@__DIR__, "..", "s92_3_multigen_topo", "s92_3_run.jl"))

const DEV_SEEDS924 = [929401, 929402, 929403, 929404]
const DEV_FOUNDER_SEED = 929401
const DEV_PS_BASE = 924000
const DEV_PS_MS = 173
const DEV_PS_MG = 271
const DEV_PS_MOD = 999
const DEV_PS_OFF = 1

dev_phase_shift(seed, g) = ((seed - DEV_PS_BASE) * DEV_PS_MS + g * DEV_PS_MG) % DEV_PS_MOD + DEV_PS_OFF
dev_drive(seed, g, s) = AM.env_drive(:env_stat, s + dev_phase_shift(seed, g))

function dev_sample_u48(k::Int, tag::AbstractString, parts...)
    rng = LabCore.Mulberry(Int64(derive_u32(tag, parts...)))
    idx = collect(1:NU)
    for i in 1:k
        j = i + floor(Int, rng() * (NU - i + 1))
        idx[i], idx[j] = idx[j], idx[i]
    end
    return sort([U48[idx[i]] for i in 1:k])
end

function dev_compute_founder()
    st = AM.make_s91b_initial_state(DEV_FOUNDER_SEED, AD8)
    l = st.life
    l.w.spontaneous === false || error("FOUNDER: spontaneous != false")
    b = build_circuit_from_wires(STD22)
    life = OneLife2(LabCore.init(b), b, l.perm, l.noise, l.w, l.pool, l.t, l.dead, l.death)
    ru = AM.rand_u64_stream(Int(derive_u32("S92-4:founder_tabl", DEV_FOUNDER_SEED)), T_GEN)
    x = run_individual(life, DEV_FOUNDER_SEED, 0, 0, FOUNDER_ARM, nothing;
                       steps = T_GEN, ru = ru, drive = s -> AM.env_drive(:env_stat, s), max_emits = 1)
    isempty(x.emits) && error("FOUNDER: no settlement within $T_GEN steps")
    r = x.emits[1]
    return (cell_rel = copy(r.cell_rel), cell_B = copy(r.cell_B),
            sha = founder_sha_of(r.cell_rel, r.cell_B), sites = copy(r.sites), emitted_step = r.emitted_step)
end

function main()
    fp = dev_compute_founder()
    println("S92-4 dev_sanity_check (one-shot clonal_22 Gen 0 viability; test seeds 929401..929404 only)")
    println("FOUNDER_PATCH_929401: step=$(fp.emitted_step) sha=$(fp.sha)")
    zero_count = 0
    for seed in DEV_SEEDS924
        ws = dev_sample_u48(INIT_EDGES, "S92-4:gen0_clone", seed)
        n_cm = count(e -> (e[1] == 9 || e[1] == 10) && (e[2] == 11 || e[2] == 12), ws)
        n_cc = count(e -> (e[1] == 9 || e[1] == 10) && (e[2] == 9 || e[2] == 10), ws)
        sh = dev_phase_shift(seed, 0)
        reg = SporeRegistry(seed, ARM_IM.name)
        total_paid = 0
        alive_end = 0
        total_steps = 0
        for slot in 1:N_POP
            ns = LabCore.state_int32(LabCore.Mulberry(Int64(derive_u32("S92-4:life_noise", seed, 0, slot))))
            life = _build_and_verify_germinated_life(fp.cell_rel, fp.cell_B, ws, ns)
            ru = AM.rand_u64_stream(Int(derive_u32("S92-4:tabl_draw", seed, 0, slot)), T_GEN)
            x = run_individual(life, seed, 0, slot, ARM_IM, reg;
                               steps = T_GEN, ru = ru, drive = s -> dev_drive(seed, 0, s))
            total_paid += x.paid
            alive_end += (!x.dead ? 1 : 0)
            total_steps += x.nexec
        end
        ext = (total_paid == 0)
        ext && (zero_count += 1)
        println("seed=$seed shift=$sh clone_edges=$(length(ws)) CC=$n_cc CM=$n_cm gen0_paid_spores=$total_paid alive_end=$alive_end/$N_POP steps=$total_steps extinct=$ext")
    end
    verdict = zero_count >= 2 ? "ABORT_TO_D_ROUND" : "PROCEED_SPEC"
    println("SUMMARY: gen0_zero_spore=$zero_count/4 verdict=$verdict")
end

main()
