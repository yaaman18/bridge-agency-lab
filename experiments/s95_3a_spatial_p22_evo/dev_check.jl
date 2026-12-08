# S95-3a dev check (D-S95-3a-SPATIAL-P22-EVO.md r1.1 §3; dev_predictions.toml).
#   julia --project=. experiments/s95_3a_spatial_p22_evo/dev_check.jl --mode gs_inplace   synthetic seed 959988 only
#   julia --project=. experiments/s95_3a_spatial_p22_evo/dev_check.jl --mode run          once, after experiments/freeze-s95-3a-dev.txt
# Seeds: GS 959988; dev 959605..959608 (only under --mode run, behind the 3-line freeze check and the 18 existing freezes);
# the evaluation seeds 956001..956024, the consumed S95-3 seeds 959601..959604 / 959989 and every earlier experiment's seeds
# are refused by guard_seed.

const HERE = @__DIR__
const LAB = normpath(joinpath(HERE, "..", ".."))
include(joinpath(HERE, "s95_3a_core.jl"))
using .S953aCore
const A3 = S953aCore
import .S953aCore.S953Core: MoveRec, same_move, PlastStep, PlastEpResult, eval_immediate_reversal, reversal_count, patch_static,
                            N_OUT, N_IN, N_PARAMS
using SHA
using TOML
using Printf

const GS_SEED = 959988
const DEV_SEEDS = [959605, 959606, 959607, 959608]
const MUT_SEED = 959605
const N_MUT = 24
const DIAG_TAG = "S95-3a:dev_diag"
const REFUSED = [
    (956001:956024, "S95-3a evaluation / margin seed"), (959601:959604, "consumed S95-3 dev seed"),
    (959989:959989, "consumed S95-3 synthetic seed"),
    (1600:1617, "unused main-series seed"), (2860:2899, "unused main-series seed"),
    (920001:920024, "S92-0 seed"), (921001:921024, "S92-1 seed"), (921101:921148, "S92-1 seed"), (922001:922024, "S92-2 seed"),
    (923001:923024, "S92-3 seed"), (924001:924024, "S92-4 seed"), (925001:925024, "S92-5 seed"), (926001:926024, "S92-6 seed"),
    (929101:929608, "S92 seed"), (950001:950024, "S95-0 seed"), (959001:959008, "S95-0 seed"), (959999:959999, "S95-0 seed"),
    (951001:951024, "S95-1 seed"), (959101:959108, "S95-1 seed"), (959998:959998, "S95-1 seed"),
    (952001:952024, "S95-2 seed"), (959201:959208, "S95-2 seed"), (959996:959997, "S95-2 seed"),
    (953001:953024, "S95-2b seed"), (959301:959308, "S95-2b seed"), (959994:959995, "S95-2b seed")]
const PREDICTIONS = joinpath(HERE, "dev_predictions.toml")
const DESIGN_DOC = joinpath(LAB, "discussion", "notes", "D-S95-3a-SPATIAL-P22-EVO.md")
const LEAN_THEOREMS = ["torus_shift_bijective", "two_pass_allocation_valid", "move_step_conserves_total_matter",
                       "move_step_preserves_support_and_exist", "noctl_and_brake_identity"]
const FREEZE = joinpath(LAB, "experiments", "freeze-s95-3a-dev.txt")
const FREEZE_REQUIRED = ["experiments/s95_3a_spatial_p22_evo/dev_predictions.toml", "experiments/s95_3a_spatial_p22_evo/s95_3a_core.jl",
                         "experiments/s95_3a_spatial_p22_evo/dev_check.jl"]
const OUT_DIR = joinpath(HERE, "out")
const DEV_OUT = joinpath(OUT_DIR, "dev_check.out")
const GS_OUT = joinpath(OUT_DIR, "gs_inplace.out")
const NC6 = N_COST_CONT
const CONDS = ["W_ZERO_C6", "REF_C6", "NOCTL_C4", "OFF_C6", "YOKED2D_C6", "YOKEDMOVE_C6"]

function guard_seed(seed::Integer, mode::Symbol)
    for (r, why) in REFUSED; seed in r && error("SEED-GUARD: seed $seed ($why) is never run by dev_check.jl"); end
    mode === :gs && seed != GS_SEED && error("SEED-GUARD: --mode gs_inplace runs only $GS_SEED (got $seed)")
    mode === :dev && !(seed in DEV_SEEDS) && error("SEED-GUARD: --mode run runs only $(DEV_SEEDS) (got $seed)")
    (mode === :gs || mode === :dev) || error("SEED-GUARD: mode $mode")
    return seed
end

const LOG = IOBuffer()
say(xs...) = (s = string(xs...); println(s); println(LOG, s); nothing)
sha_file(p) = bytes2hex(open(sha256, p))
caught(f, pat) = try; f(); false; catch e; occursin(pat, sprint(showerror, e)); end
all_inputs() = [Tuple((k >> (b - 1)) & 1 for b in 1:5)::NTuple{5,Int} for k in 0:31]

# ================================================================ dev_predictions.toml == code constants
const KEYS = Dict(
    "meta" => ["experiment", "blueprint", "design_doc", "design_doc_sha256", "approval_id", "species_id", "organ_type",
               "phenomenal_claim", "eval_seeds_untouched", "post_hoc_params_disclosure"],
    "unchanged_refs" => ["core_matter_jl", "core_jsmath_jl", "s95_0_core_jl", "port_mapping_contract_toml", "species_aue_2d_toml",
                         "s95_2_core_jl", "species_aue_2d_p2b_toml", "s95_2b_core_jl", "species_aue_2d_p2b_plast_toml",
                         "formal_spatial_move_conserved_lean", "port_mapping_contract_p22_toml", "species_aue_2d_p22_toml", "s95_3_core_jl"],
    "seeds" => ["dev_seeds", "gs_inplace_synthetic_seed", "mut_diag_seed", "consumed_s95_3_dev_seeds_refused", "consumed_s95_3_gs_seed_refused"],
    "p22_evo_params" => ["erosion_p22", "init_offset_p22", "move_cost_cell_num", "move_cost_cell_den", "n_cost_cont", "n_cost_noctl",
                         "p_mut_num", "p_mut_den", "p_mut_shift_bits", "ref_diag_q8", "ref_bias_q8", "donor_patch_dir_tag",
                         "yoked_shift_tag", "mut_gate_tag", "mut_row_tag", "mut_val_tag", "dev_diag_tag"],
    "gates" => ["max_cons_err", "existing_freeze_files", "existing_freeze_entries", "min_zero_c6_nonempty_seeds",
                "require_s_ref_positive", "require_t_ref_positive", "noctl_headroom_num", "noctl_headroom_den", "min_seed_wins_per_control"],
    "predicted_verdict" => ["d0_contracts_freezes_and_gs_inplace", "d1_zero_c6_nonempty", "d2_p22_c6_headroom_all_4_controls", "verdict",
                            "d3_mutant_beats_zero_c6"])
const UREF_ORDER = ["core_matter_jl", "core_jsmath_jl", "s95_0_core_jl", "port_mapping_contract_toml", "species_aue_2d_toml",
                    "s95_2_core_jl", "species_aue_2d_p2b_toml", "s95_2b_core_jl", "species_aue_2d_p2b_plast_toml",
                    "formal_spatial_move_conserved_lean", "port_mapping_contract_p22_toml", "species_aue_2d_p22_toml", "s95_3_core_jl"]
function config_check(pr::AbstractDict)
    sort(collect(keys(pr))) == sort(collect(keys(KEYS))) || error("CONFIG: sections $(sort(collect(keys(pr))))")
    for (sec, ks) in KEYS; sort(collect(keys(pr[sec]))) == sort(ks) || error("CONFIG: keys of [$sec]"); end
    m = pr["meta"]; u = pr["unchanged_refs"]; s = pr["seeds"]; p = pr["p22_evo_params"]; g = pr["gates"]
    m["experiment"] == "S95-3a-dev" && m["species_id"] == C3.SPECIES_ID_P22 && m["organ_type"] == ORGAN_TYPE_3A &&
        m["phenomenal_claim"] == "not_certified" && m["eval_seeds_untouched"] == "956001..956016" &&
        m["design_doc_sha256"] == sha_file(DESIGN_DOC) || error("CONFIG: [meta]")
    length(A3.UNCHANGED_13) == 13 && all(u[UREF_ORDER[k]] == A3.UNCHANGED_13[k][2] for k in 1:13) || error("CONFIG: [unchanged_refs]")
    s["dev_seeds"] == DEV_SEEDS && s["gs_inplace_synthetic_seed"] == GS_SEED && s["mut_diag_seed"] == MUT_SEED &&
        s["consumed_s95_3_dev_seeds_refused"] == collect(959601:959604) && s["consumed_s95_3_gs_seed_refused"] == 959989 ||
        error("CONFIG: [seeds]")
    p["erosion_p22"] == C3.EROSION_P22 && p["init_offset_p22"] == C3.INIT_OFFSET_P22 && p["move_cost_cell_num"] == C3.MOVE_COST_NUM &&
        p["move_cost_cell_den"] == C3.MOVE_COST_DEN && p["n_cost_cont"] == N_COST_CONT && p["n_cost_noctl"] == N_COST_NOCTL &&
        p["p_mut_num"] == 1 && p["p_mut_den"] == 4 && p["p_mut_shift_bits"] == A3.P_MUT_SHIFT && 2^(32 - p["p_mut_shift_bits"]) == p["p_mut_den"] &&
        p["ref_diag_q8"] == W_REF_TRACK_P22[lin_idx(1, 1)] && p["ref_bias_q8"] == W_REF_TRACK_P22[lin_idx(1, 6)] &&
        p["donor_patch_dir_tag"] == A3.TAGS_3A[1] && p["yoked_shift_tag"] == A3.TAGS_3A[2] && p["mut_gate_tag"] == A3.TAGS_3A[3] &&
        p["mut_row_tag"] == A3.TAGS_3A[4] && p["mut_val_tag"] == A3.TAGS_3A[5] && p["dev_diag_tag"] == A3.TAGS_3A[8] == DIAG_TAG &&
        A3.TAGS_3A[3:5] == ("$(TAG_3A):mut_gate", "$(TAG_3A):mut_row", "$(TAG_3A):mut_val") || error("CONFIG: [p22_evo_params]")
    g["max_cons_err"] == 1e-9 && g["existing_freeze_files"] == A3.N_EXISTING_FREEZE_FILES &&
        g["existing_freeze_entries"] == A3.N_EXISTING_FREEZE_ENTRIES && g["min_zero_c6_nonempty_seeds"] == 4 &&
        g["require_s_ref_positive"] == true && g["require_t_ref_positive"] == true && g["noctl_headroom_num"] == 7 &&
        g["noctl_headroom_den"] == 10 && g["min_seed_wins_per_control"] == 3 || error("CONFIG: [gates]")
    return true
end
config_from_toml() = (pr = TOML.parsefile(PREDICTIONS); config_check(pr); pr)
# The Lean file: frozen sha256, the 5 theorems present, no sorry / admit / new axiom (sh formal/check.sh is run separately).
function lean_check(; path = A3.PATH_LEAN, expected = A3.SHA_LEAN)
    sha_file(path) == expected || error("LEAN: sha256(SpatialMoveConserved.lean) != $expected")
    src = replace(replace(read(path, String), r"/-.*?-/"s => ""), r"--[^\n]*" => "")
    for t in LEAN_THEOREMS; occursin(Regex("\\btheorem\\s+$t\\b"), src) || error("LEAN: theorem $t missing"); end
    occursin(r"\bsorry\b", src) && error("LEAN: sorry present")
    occursin(r"\badmit\b", src) && error("LEAN: admit present")
    occursin(r"^\s*axiom\b"m, src) && error("LEAN: axiom declared")
    return true
end

# ================================================================ in-place vs deepcopy reference (as s95_3 dev_check.jl)
bits_eq(a::Vector{Float64}, b::Vector{Float64}) = length(a) == length(b) && reinterpret(UInt64, a) == reinterpret(UInt64, b)
snap(s, w, inp, out, sp, mv, ps) = (s, copy(w.A), copy(w.B), copy(w.C), (w.port.reservoir, w.port.inflow, w.port.outflow),
                                    (w.t, w.born, w.died), inp, out, sp, mv, ps)
function snap_eq(x, y)
    x[1] == y[1] || return false
    (bits_eq(x[2], y[2]) && bits_eq(x[3], y[3]) && x[4] == y[4]) || return false
    all(k -> x[5][k] === y[5][k], 1:3) || return false
    (x[6] == y[6] && x[7] == y[7] && x[8] == y[8]) || return false
    (x[9] === nothing) == (y[9] === nothing) || return false
    (x[9] === nothing || SC.same_rec(x[9], y[9])) || return false
    same_move(x[10], y[10]) || return false
    return x[11] === y[11]
end
function fields_eq(a, b)
    for f in fieldnames(typeof(a))
        x = getfield(a, f); y = getfield(b, f)
        if x isa Vector{Float64}; bits_eq(x, y) || return false
        elseif x isa Float64; x === y || return false
        else; x == y || return false
        end
    end
    return true
end
ep_eq(a::SC.EpResult, b::SC.EpResult) =
    a.steps == b.steps && length(a.spores) == length(b.spores) && all(SC.same_rec(x, y) for (x, y) in zip(a.spores, b.spores)) &&
    a.deferred == b.deferred && a.vis_rec == b.vis_rec && a.max_cons_err === b.max_cons_err && fields_eq(a.metrics, b.metrics) &&
    a.final_digest == b.final_digest && a.restarts == b.restarts
plast_eq(a::PlastEpResult, b::PlastEpResult) = ep_eq(a.ep, b.ep) && all(getfield(a, f) == getfield(b, f) for f in fieldnames(PlastEpResult) if f !== :ep)
result_eq(a::P22Result, b::P22Result) = plast_eq(a.pr, b.pr) && fields_eq(a.ms, b.ms) && a.vel_cmd == b.vel_cmd &&
                                        a.vel_used == b.vel_used && a.restarts == b.restarts
donor_eq(a, b) = a.vis == b.vis && a.vel == b.vel && a.restarts == b.restarts && result_eq(a.res, b.res)

# A case: (name, W_gen, n_cost, vision_mode, plast_mode, keyword arguments, env)
run_case(buf, c; obs = nothing) = run_p22_episode!(buf, c[7], c[1], c[2], c[3], c[4], c[5]; c[6]..., obs = obs)
run_case_ref(c; obs = nothing) = run_p22_deepcopy_ref(c[7], c[1], c[2], c[3], c[4], c[5]; c[6]..., obs = obs)
function compare_inplace(buf, c, snaps)
    k = Ref(0); bad = Ref(0); first_bad = Ref(-1)
    r = run_case(buf, c; obs = (s, w, inp, out, sp, mv, ps) -> begin
        k[] += 1
        ok = k[] <= length(snaps) && snap_eq(snap(s, w, inp, out, sp, mv, ps), snaps[k[]])
        ok || (bad[] += 1; first_bad[] < 0 && (first_bad[] = s))
    end)
    return (r = r, steps_ok = k[] == length(snaps), bad = bad[], first_bad = first_bad[])
end
function bit_eq_check(buf, c)
    snaps = Any[]
    rr = run_case_ref(c; obs = (s, w, inp, out, sp, mv, ps) -> push!(snaps, snap(s, w, inp, out, sp, mv, ps)))
    cc = compare_inplace(buf, c, snaps)
    return (eq = cc.steps_ok && cc.bad == 0 && result_eq(cc.r, rr), ref = rr, inpl = cc.r, snaps = snaps, bad = cc.bad,
            first_bad = cc.first_bad)
end
function digest_move!(ctx, mv::MoveRec)
    SHA.update!(ctx, Vector{UInt8}(string(mv.status)))
    SHA.update!(ctx, reinterpret(UInt8, Int64[mv.vel..., mv.ncomp, mv.need, length(mv.comp), mv.comp..., mv.u...]))
end
function digest_plast_step!(ctx, ps::PlastStep)
    SHA.update!(ctx, Vector{UInt8}(string(ps.action)))
    SHA.update!(ctx, reinterpret(UInt8, collect(ps.W_soma)))
    SHA.update!(ctx, reinterpret(UInt8, Int64[ps.p, ps.phase, ps.o_star, ps.sigma, ps.x0..., ps.d1, ps.d2, ps.M_1, ps.M_2, ps.dc,
                                               ps.dm_q, ps.c_det..., ps.upkeep_ok, ps.budget_ok, ps.mod_sign, ps.pair_end,
                                               ps.updated_now, ps.update_count, ps.applied_pairs, ps.kc_deaths]))
end
function step_digest(f)
    ctx = SHA.SHA256_CTX()
    r = f((s, w, inp, out, sp, mv, ps) -> (SC.digest_step!(ctx, s, w, inp, out, sp); digest_move!(ctx, mv); digest_plast_step!(ctx, ps)))
    return (bytes2hex(SHA.digest!(ctx)), r.pr.ep.steps, length(r.pr.ep.spores), r.pr.ep.final_digest, r.pr.plast_digest, r.ms.moves)
end
# The heads (s, inp, commanded velocity) of one run, for the probe (k3).
heads_obs(hs) = (s, w, inp, out, sp, mv, ps) -> push!(hs, (s, inp, ctl_to_vel((out[1], out[2], out[3], out[4], out[5]))))

# The 6 dev conditions of one receiver seed; both donors come from the receiver's own seed on the donor environment.
function arm_table(env; buf = P22Buf())
    seed = env.seed
    vd = build_vision_donor_p22(seed, 0; buf = buf)
    md = build_self_move_donor_p22(seed, 0, W_REF_TRACK_P22; buf = buf)
    sh = yoked_shift_3a(seed, 0, 1)
    tab = Dict(
        "W_ZERO_C6" => ("W_ZERO_C6", W_ZERO, NC6, :live, :off, (;), env),
        "REF_C6" => ("REF_C6", W_REF_TRACK_P22, NC6, :live, :off, (;), env),
        "NOCTL_C4" => ("NOCTL_C4", W_ZERO, N_COST_NOCTL, :live, :off, (;), env),          # as S95-3 dev_check.jl NOCTL_C4
        "OFF_C6" => ("OFF_C6", W_REF_TRACK_P22, NC6, :off, :off, (;), env),
        "YOKED2D_C6" => ("YOKED2D_C6", W_REF_TRACK_P22, NC6, :yoked, :off, (; yoked = SC.YokedInput(vd.vis, sh)), env),
        "YOKEDMOVE_C6" => ("YOKEDMOVE_C6", W_REF_TRACK_P22, NC6, :live, :off, (; move_override_seq = shifted_vel(md.vel, sh)), env))
    return (tab = tab, sh = sh, vd = vd, md = md)
end

# ================================================================ unit tests
function mutation_tests(t)
    S2 = S952Core
    P = W_REF_TRACK_P22
    gate(pref, k) = SC.derive_u32("$(pref):mut_gate", GS_SEED, 0, 1, k)
    # gate == (u >> 30) == 0 on 1000 trials; mutated child == the forced S95-2 algorithm under the S95-3a tags
    nm = 0; eqv = true; rows_ok = true; same_alg = true
    for k in 1:1000
        Wc, m, o = mutate_lin30_3a(P, GS_SEED, 0, 1, k)
        eqv &= m == ((gate(TAG_3A, k) >> 30) == 0)
        if m
            nm += 1
            same_alg &= (Wc, true, o) == S2.mutate_lin30(P, GS_SEED, 0, 1, k; force = true, tag_prefix = TAG_3A) &&
                        o == S2.draw_row_from(att -> SC.derive_u32("S95-3a:mut_row", GS_SEED, 0, 1, k, att))[1]
            rows_ok &= all(Wc[lin_idx(oo, j)] == P[lin_idx(oo, j)] for oo in 1:N_OUT if oo != o for j in 1:N_IN) && 1 <= o <= 5
        else
            same_alg &= Wc === P && o == 0
        end
    end
    t("mut gate: mutated == ((u_gate >> 30) == 0) on 1000 trials (tag S95-3a:mut_gate); $nm / 1000 mutated (1/4 -> 250, in [190, 310])",
      eqv && 190 <= nm <= 310)
    t("mutated child == S952Core.mutate_lin30(force, tag_prefix S95-3a) (row from S95-3a:mut_row); unmutated returns the parent", same_alg)
    t("non-selected rows unchanged on every mutated child", rows_ok)
    kin = findfirst(k -> (gate(TAG_3A, k) >> 30) == 0, 1:10_000)
    kmid = findfirst(k -> (gate(TAG_3A, k) >> 30) == 1, 1:10_000)          # 2^30 <= u < 2^31: S95-2's p = 1/2 gate would mutate
    khi = findfirst(k -> (gate(TAG_3A, k) >> 30) >= 2, 1:10_000)
    t("gate boundary: u < 2^30 (k=$kin) mutates; 2^30 <= u < 2^31 (k=$kmid, p=1/2 would mutate) and u >= 2^31 (k=$khi) do not",
      mutate_lin30_3a(P, GS_SEED, 0, 1, kin)[2] && !mutate_lin30_3a(P, GS_SEED, 0, 1, kmid)[2] &&
      !mutate_lin30_3a(P, GS_SEED, 0, 1, khi)[2] && (gate(TAG_3A, kmid) >> 31) == 0 &&
      (UInt32(0x3fffffff) >> A3.P_MUT_SHIFT) == 0 && (UInt32(0x40000000) >> A3.P_MUT_SHIFT) != 0)
    # +-1024 clamp: the deltas d are read from the same draw on W = 0 (|d| <= 64, no clamp there)
    cl = true; seen_pos = false; seen_neg = false
    for k in 1:40
        W0c, _, o = mutate_lin30_3a(W_ZERO, GS_SEED, 3, 2, k; force = true)
        for v in (Int16(1024), Int16(-1024))
            Wv = ntuple(_ -> v, N_PARAMS)
            Wc, m, o2 = mutate_lin30_3a(Wv, GS_SEED, 3, 2, k; force = true)
            cl &= m && o2 == o && all(-1024 <= x <= 1024 for x in Wc) &&
                  all(Wc[lin_idx(o, j)] == clamp(Int(v) + Int(W0c[lin_idx(o, j)]), -1024, 1024) for j in 1:N_IN)
        end
        seen_pos |= any(W0c[lin_idx(o, j)] > 0 for j in 1:N_IN); seen_neg |= any(W0c[lin_idx(o, j)] < 0 for j in 1:N_IN)
    end
    t("+-1024 clamp: all-1024 / all-(-1024) parents stay in range, selected row == clamp(W + d) (d > 0 and d < 0 both seen)",
      cl && seen_pos && seen_neg)
    bad = Base.setindex(W_ZERO, Int16(1025), 7)
    t("validate_lin30: a parent with 1025 is refused (gated and forced)",
      caught(() -> mutate_lin30_3a(bad, GS_SEED, 0, 1, 1), "LIN30") && caught(() -> mutate_lin30_3a(bad, GS_SEED, 0, 1, 1; force = true), "LIN30"))
    g3 = [gate(TAG_3A, k) for k in 1:200]; g2 = [gate("S95-2", k) for k in 1:200]; gd = [gate(DIAG_TAG, k) for k in 1:200]
    c3 = [mutate_lin30_3a(W_ZERO, GS_SEED, 0, 1, k; force = true) for k in 1:200]
    c2 = [S2.mutate_lin30(W_ZERO, GS_SEED, 0, 1, k; force = true) for k in 1:200]
    cd = [mutate_lin30_3a(W_ZERO, GS_SEED, 0, 1, k; force = true, tag_prefix = DIAG_TAG) for k in 1:200]
    t("tag independence: S95-3a vs S95-2 vs S95-3a:dev_diag gate words and forced children differ (200 draws, $(count(c3 .== c2)) / $(count(c3 .== cd)) equal)",
      g3 != g2 && g3 != gd && count(g3 .== g2) == 0 && count(c3 .== c2) <= 10 && count(c3 .== cd) <= 10)
end

function probe_tests(t)
    ins = all_inputs()
    t("proj_dir: E (1,0) -> 1, W (-1,0) -> 1, S (0,1) -> 1, N (0,-1) -> 1; opposite -> -1; orthogonal -> 0; d = 5 refused",
      all(proj_dir(d, SC.DIRS[d]) == 1 && proj_dir(d, (-SC.DIRS[d][1], -SC.DIRS[d][2])) == -1 for d in 1:4) &&
      proj_dir(1, (0, 1)) == 0 && proj_dir(3, (1, 0)) == 0 && proj_dir(4, (-1, 0)) == 0 && caught(() -> proj_dir(5, (0, 0)), "PROBE"))
    t("unique_vis_dir: the single 1 among the 4 vision bits (intero ignored), else 0, on all 32 inputs; input 2 refused",
      all(unique_vis_dir(x) == (sum(x[1:4]) == 1 ? findfirst(==(1), x[1:4]) : 0) for x in ins) &&
      count(x -> unique_vis_dir(x) > 0, ins) == 8 && caught(() -> unique_vis_dir((2, 0, 0, 0, 0)), "PROBE"))
    t("non-unique inputs -> (unique false, flip 0, dir_score 0, y (0,0), y_flip (0,0)) for any W",
      all(probe_step_p22(W, x) == (unique = false, d = 0, flip = 0, dir_score = 0, y = (0, 0), y_flip = (0, 0))
          for W in (W_ZERO, W_REF_TRACK_P22) for x in ins if unique_vis_dir(x) == 0))
    t("W_ZERO: flip 0, dir_score 0 on all 8 unique inputs (y = y_flip = (0, 0))",
      all((p = probe_step_p22(W_ZERO, x); p.unique && p.flip == 0 && p.dir_score == 0 && p.y == p.y_flip == (0, 0))
          for x in ins if unique_vis_dir(x) > 0))
    t("W_REF_TRACK_P22: all 4 axes, intero 0/1: y = DIRS[d*], y_flip = (0,0), flip 1, dir_score +1",
      all((p = probe_step_p22(W_REF_TRACK_P22, x); p.flip == 1 && p.dir_score == 1 && p.y == SC.DIRS[p.d] && p.y_flip == (0, 0))
          for x in ins if unique_vis_dir(x) > 0))
    # brake: E on -> ctl_N = 1 (north); E off -> ctl_5 = 1 (brake, (0, 0)); rows E, W, S constant 0
    vb = zeros(Int16, N_PARAMS)
    for o in 1:3; vb[lin_idx(o, 6)] = -128; end
    vb[lin_idx(4, 1)] = 256; vb[lin_idx(4, 6)] = -128; vb[lin_idx(5, 1)] = -256; vb[lin_idx(5, 6)] = 128
    WB = Tuple(vb)::Lin30
    pb = [probe_step_p22(WB, (1, 0, 0, 0, i)) for i in 0:1]
    t("brake (ctl_5 = 1): E bit flip turns north (0,-1) into brake stop (0,0): flip 1, dir_score 0 (orthogonal, not axis-aligned)",
      all(p.d == 1 && p.y == (0, -1) && p.y_flip == (0, 0) && p.flip == 1 && p.dir_score == 0 for p in pb) &&
      eval_lin30(WB, (1, 0, 0, 0, 0)) == (0, 0, 0, 1, 0) && eval_lin30(WB, (0, 0, 0, 0, 0)) == (0, 0, 0, 0, 1))
    va = zeros(Int16, N_PARAMS)
    for d in 1:4; va[lin_idx(d, d)] = -256; va[lin_idx(d, 6)] = 128; end
    WA = Tuple(va)::Lin30
    t("anti-tracking (W[d,d] = -256, bias +128): moves away from d*, flip 1, dir_score -1 on all 4 axes",
      all((p = probe_step_p22(WA, x); p.flip == 1 && p.dir_score == -1 && p.y == (-SC.DIRS[p.d][1], -SC.DIRS[p.d][2]) && p.y_flip == (0, 0))
          for x in ins if unique_vis_dir(x) > 0))
    # exact aggregation
    a = aggregate_probe_p22([(4, 2, 1), (0, 0, 0), (6, 6, -3)])
    Q = Rational{BigInt}
    t("aggregate: [(4,2,1), (0,0,0), (6,6,-3)] -> N 10, contrib 2, flip_pooled 4/5, delta_pooled -1/5, flip_ind 3/4, delta_ind -1/8 (Rational{BigInt})",
      a.N_k == 10 && a.n_contrib_ind == 2 && a.flip_pooled_q == Q(4, 5) && a.delta_pooled_q == Q(-1, 5) &&
      a.flip_ind_mean_q == Q(3, 4) && a.delta_ind_mean_q == Q(-1, 8) && a.flip_pooled_q isa Q && a.delta_ind_mean_q isa Q)
    a0 = aggregate_probe_p22([(0, 0, 0), (0, 0, 0)]); ae = aggregate_probe_p22(NTuple{3,Int}[])
    big_n = typemax(Int32)
    ab = aggregate_probe_p22([(big_n, big_n, big_n), (big_n, 0, 0), (1, 1, -1)])
    t("aggregate: no T_unique head -> N 0, contrib 0, all quotients nothing; empty bank likewise; large counts exact",
      a0.N_k == 0 && a0.n_contrib_ind == 0 && all(isnothing, (a0.flip_pooled_q, a0.delta_pooled_q, a0.flip_ind_mean_q, a0.delta_ind_mean_q)) &&
      ae.N_k == 0 && ae.n_contrib_ind == 0 && isnothing(ae.flip_ind_mean_q) &&
      ab.flip_pooled_q == Q(big(big_n) + 1, 2 * big(big_n) + 1) && ab.delta_ind_mean_q == Q(1 + 0 - 1, 3))
    t("aggregate: malformed stats refused (nflip > n, |dsum| > nflip, n < 0)",
      caught(() -> aggregate_probe_p22([(2, 3, 0)]), "PROBE") && caught(() -> aggregate_probe_p22([(3, 1, 2)]), "PROBE") &&
      caught(() -> aggregate_probe_p22([(-1, 0, 0)]), "PROBE"))
    hs = [(0, (1, 0, 0, 0, 0), (1, 0)), (1, (0, 0, 0, 0, 0), (0, 0)), (2, (0, 1, 0, 0, 1), (-1, 0)), (3, (1, 1, 0, 0, 0), (0, 0))]
    ph = probe_heads_p22(W_REF_TRACK_P22, hs)
    hs2 = copy(hs); hs2[3] = (2, (0, 1, 0, 0, 1), (0, 0))
    t("probe_heads_p22: hand heads -> n 2, nflip 2, dsum 2, 0 mismatches; a wrong recorded command -> 1 mismatch",
      (ph.n, ph.nflip, ph.dsum, ph.n_mismatch) == (2, 2, 2, 0) && probe_heads_p22(W_REF_TRACK_P22, hs2).n_mismatch == 1)
end

# ================================================================ --mode gs_inplace
function gs_inplace()
    say("== S95-3a GS-INPLACE (synthetic seed $GS_SEED only), threads = $(Threads.nthreads()), julia $(VERSION)")
    say("phenomenal_claim = not_certified")
    chk = Pair{String,Bool}[]
    t(name, ok) = (push!(chk, name => ok); say(@sprintf("  %-118s %s", name, ok ? "PASS" : "FAIL")))

    say("-- 1. 13 unchanged files, 18 existing freezes, dev_predictions.toml, Lean, tamper tests")
    verify_contracts!()
    for (p, h) in A3.UNCHANGED_13; say("  OK  $h  $(relpath(p, LAB))"); end
    fz = verify_existing_freezes!()
    say("  existing freezes: $(fz.files) files, $(fz.entries) entries OK")
    t("13 unchanged files sha256 + S953Core.verify_contracts! + organ type $(ORGAN_TYPE_3A) allowed; 18 freezes / 48 entries",
      fz == (files = 18, entries = 48))
    pr = config_from_toml()
    t("config: dev_predictions.toml (all 6 sections, exact keys) == code constants, design doc sha256 $(sha_file(DESIGN_DOC)[1:16])...", true)
    t("lean: formal/SpatialMoveConserved.lean sha256 + 5 theorems, no sorry / admit / axiom", lean_check())
    U = collect(A3.UNCHANGED_13)
    t("tamper: each of the 13 expected sha256 replaced by 0^64 -> CONTRACT (13/13); 12 refs -> CONTRACT",
      all(i -> caught(() -> verify_contracts!(; refs = Tuple(k == i ? (U[k][1], "0"^64) : U[k] for k in 1:13)), "CONTRACT"), 1:13) &&
      caught(() -> verify_contracts!(; refs = Tuple(U[1:12])), "CONTRACT"))
    sp = TOML.parsefile(C3.PATH_SPECIES_P22)
    t("tamper: species without $(ORGAN_TYPE_3A) -> CONTRACT; the real species accepted",
      caught(() -> A3.check_organ_type(Dict("allowed_organ_types" => ["spatial_p22_cont_lin30_plast3f"])), "CONTRACT") &&
      caught(() -> A3.check_organ_type(Dict{String,Any}()), "CONTRACT") && A3.check_organ_type(sp))
    rd(f) = read(joinpath(LAB, "experiments", f), String)
    function flip_hex(txt)
        l = first(l for l in split(txt, '\n') if occursin(r"^[0-9a-f]{64}  ", l))
        return replace(txt, l => (l[1] == '0' ? "1" : "0") * l[2:end]; count = 1)
    end
    function swap_path(txt)
        l = first(l for l in split(txt, '\n') if occursin(r"^[0-9a-f]{64}  ", l))
        return replace(txt, l => l[1:66] * "experiments/s95_3_spatial_p22/s95_3_core.jl"; count = 1)
    end
    t("tamper: a freeze sha flipped / path swapped -> FREEZE; 17 files -> FREEZE; an extra entry (49) -> FREEZE; untouched OK",
      caught(() -> verify_existing_freezes!(; read_fn = f -> f == "freeze-s95-3-dev.txt" ? flip_hex(rd(f)) : rd(f)), "FREEZE") &&
      caught(() -> verify_existing_freezes!(; read_fn = f -> f == "freeze-s90.txt" ? swap_path(rd(f)) : rd(f)), "FREEZE") &&
      caught(() -> verify_existing_freezes!(; files = A3.EXISTING_FREEZES[1:17]), "FREEZE") &&
      caught(() -> verify_existing_freezes!(; read_fn = f -> f == "freeze-s95-2.txt" ?
                                                rd(f) * "\n" * first(l for l in split(rd(f), '\n') if occursin(r"^[0-9a-f]{64}  ", l)) : rd(f)), "FREEZE") &&
      verify_existing_freezes!(; read_fn = rd) == fz)
    tc(f) = (p = deepcopy(pr); f(p); caught(() -> config_check(p), "CONFIG"))
    t("tamper: dev_predictions copies with n_cost_cont 8 / p_mut_shift_bits 31 / extra key / design sha 0^64 / dev seed changed -> CONFIG",
      tc(p -> p["p22_evo_params"]["n_cost_cont"] = 8) && tc(p -> p["p22_evo_params"]["p_mut_shift_bits"] = 31) &&
      tc(p -> p["gates"]["extra"] = 1) && tc(p -> p["meta"]["design_doc_sha256"] = "0"^64) &&
      tc(p -> p["seeds"]["dev_seeds"] = [959601, 959606, 959607, 959608]) && tc(p -> p["unchanged_refs"]["s95_3_core_jl"] = "0"^64) &&
      !tc(p -> nothing))
    t("tamper: Lean with a wrong expected sha / another .lean file -> LEAN",
      caught(() -> lean_check(; expected = "0"^64), "LEAN") &&
      caught(() -> lean_check(; path = first(joinpath(LAB, "formal", f) for f in readdir(joinpath(LAB, "formal"))
                                             if endswith(f, ".lean") && f != "SpatialMoveConserved.lean")), "LEAN"))

    say("-- 2. the self-contained donor environment (tag S95-3a:donor_patch_dir)")
    seed = guard_seed(GS_SEED, :gs)
    hand(seed, g) = begin
        d = zeros(Int, 4); d[1] = Int(SC.derive_u32("S95-3a:donor_patch_dir", seed, g, 0) % 4) + 1
        for k in 1:3; r = [x for x in 1:4 if x != d[k]]; d[k+1] = r[Int(SC.derive_u32("S95-3a:donor_patch_dir", seed, g, k) % 3) + 1]; end
        Tuple(d)
    end
    gs_ = 0:64
    nd = count(g -> donor_patch_dirs(seed, g) != SC.patch_dirs(seed, g), gs_)
    nc = count(g -> make_donor_env_p22(seed, g).centers != make_env_p22(seed, g).centers, gs_)
    for g in 0:3
        say("  g $g: donor dirs $(join(SC.DIR_NAMES[d] for d in donor_patch_dirs(seed, g)))  main dirs $(join(SC.DIR_NAMES[d] for d in SC.patch_dirs(seed, g)))")
    end
    t("donor tag S95-3a:donor_patch_dir != S95-0:patch_dir; derive_u32 words differ on (seed, g, k) for g 0..64, k 0..3",
      A3.TAGS_3A[1] != "S95-0:patch_dir" && length(unique(A3.TAGS_3A)) == 8 && all(startswith(x, "S95-3a:") for x in A3.TAGS_3A) &&
      all(SC.derive_u32("S95-3a:donor_patch_dir", seed, g, k) != SC.derive_u32("S95-0:patch_dir", seed, g, k) for g in gs_ for k in 0:3))
    t("donor_patch_dirs == hand recomputation from the donor tag only; consecutive directions differ (g 0..64)",
      all(donor_patch_dirs(seed, g) == hand(seed, g) for g in gs_) &&
      all((d = donor_patch_dirs(seed, g); all(d[k] != d[k+1] for k in 1:3)) for g in gs_))
    t("donor env != main env on seed $seed: dirs differ in $nd / 65 generations, patch paths in $nc / 65 (>= 2 required)", nd >= 2 && nc >= 2)
    e1 = make_donor_env_p22(seed, 5); _ = make_env_p22(seed, 5); e2 = make_donor_env_p22(seed, 5)
    t("make_donor_env_p22 == SC.Env(seed, g, dirs, patch_centers_p22(dirs), sites), independent of make_env_p22 calls; main env as donor detected",
      e1.dirs == e2.dirs && e1.centers == e2.centers && e1.sites == e2.sites && e1.seed == seed && e1.g == 5 &&
      e1.centers == C3.patch_centers_p22(donor_patch_dirs(seed, 5)) && e1.sites == [SC.patch_sites(c) for c in e1.centers] &&
      all(make_env_p22(seed, g).dirs != donor_patch_dirs(seed, g) for g in gs_ if donor_patch_dirs(seed, g) != SC.patch_dirs(seed, g)))
    t("yoked_shift_3a in [250, 750] and from tag S95-3a:yoked_shift (!= S95-0 / S95-3 shift words)",
      all(250 <= yoked_shift_3a(seed, g, s) <= 750 for g in 0:64 for s in 1:24) &&
      yoked_shift_3a(seed, 0, 1) == 250 + Int(SC.derive_u32("S95-3a:yoked_shift", seed, 0, 1) % 501) &&
      SC.derive_u32("S95-3a:yoked_shift", seed, 0, 1) != SC.derive_u32("S95-0:yoked_shift", seed, 0, 1) &&
      SC.derive_u32("S95-3a:yoked_shift", seed, 0, 1) != SC.derive_u32("S95-3:yoked_shift", seed, 0, 1))

    say("-- 3. mutate_lin30_3a (p_mut = 1/4)")
    mutation_tests(t)

    say("-- 4. P2-2 axis-aligned 1-bit vision flip probe")
    probe_tests(t)

    say("-- 5. in-place vs deepcopy reference on seed $seed (all steps, World, move records, spore records)")
    env = make_env_p22(seed, 0)
    denv = make_donor_env_p22(seed, 0)
    say("  env (P22): d = $(join(SC.DIR_NAMES[d] for d in env.dirs)), center(0) = $(env.centers[1]); donor env d = $(join(SC.DIR_NAMES[d] for d in denv.dirs)), center(0) = $(denv.centers[1])")
    buf = P22Buf()
    vd_i = build_vision_donor_p22(seed, 0; buf = buf); vd_r = build_vision_donor_p22(seed, 0)
    md_i = build_self_move_donor_p22(seed, 0, W_REF_TRACK_P22; buf = buf); md_r = build_self_move_donor_p22(seed, 0, W_REF_TRACK_P22)
    mz_i = build_self_move_donor_p22(seed, 0, W_ZERO; buf = buf); mz_r = build_self_move_donor_p22(seed, 0, W_ZERO)
    for (n, a, b) in (("VISION_DONOR (REF, C6)", vd_i, vd_r), ("SELF_MOVE_DONOR (REF, C6)", md_i, md_r), ("SELF_MOVE_DONOR (W_ZERO, C6)", mz_i, mz_r))
        say(@sprintf("  %-30s restarts %d heads %4d spores %3d moves %3d  in-place == ref %s", n, a.restarts, length(a.vel),
                     length(a.res.pr.ep.spores), a.res.ms.moves, donor_eq(a, b)))
    end
    t("3 donors (vision REF, self-move REF, self-move W_ZERO) in-place == deepcopy, 1000 heads each",
      donor_eq(vd_i, vd_r) && donor_eq(md_i, md_r) && donor_eq(mz_i, mz_r) && length(vd_i.vis) == length(md_i.vel) == length(mz_i.vel) == 1000)
    t("vision donor == self-move donor for the same W (REF): same vel / vis / restarts; W_ZERO donor commands only (0, 0)",
      vd_i.vel == md_i.vel && vd_i.vis == md_i.vis && vd_i.restarts == md_i.restarts && all(==((0, 0)), mz_i.vel))
    at = arm_table(env; buf = buf)
    tab = at.tab; sh = at.sh
    say("  yoked_shift_3a($seed, 0, 1) = $sh")
    Wm, mm, om = mutate_lin30_3a(W_ZERO, seed, 0, 1, 1; force = true)
    tab["MUT1_C6"] = ("MUT1_C6", Wm, NC6, :live, :off, (;), env)
    say("  MUT1_C6: mutate_lin30_3a(W_ZERO, $seed, 0, 1, 1; force) row $om = $(Int.([Wm[lin_idx(om, j)] for j in 1:6]))")
    names = vcat(CONDS, ["MUT1_C6"])
    res = Dict{String,Any}(); heads = Dict{String,Any}()
    for n in names
        r = bit_eq_check(buf, tab[n]); res[n] = r
        hs = Any[]; run_case(buf, tab[n]; obs = heads_obs(hs)); heads[n] = hs
        p = r.ref; ms = p.ms
        say(@sprintf("  %-13s steps %4d spores %3d track %4d moves %3d cmd %3d coll %2d en %3d port %d multi %3d rev %3d/%3d  bit_eq %s%s",
                     n, p.pr.ep.steps, length(p.pr.ep.spores), p.pr.ep.metrics.track, ms.moves, ms.cmd, ms.blocked_collision,
                     ms.blocked_energy, ms.blocked_port, ms.multi_comp_steps, ms.n_rev, ms.n_consec_moves,
                     r.eq, r.eq ? "" : "  (first mismatch at step $(r.first_bad), $(r.bad) steps)"))
    end
    all_eq = all(res[n].eq for n in names)
    nsettle = sum(length(res[n].ref.pr.ep.spores) for n in names) +
              sum(length(d.res.pr.ep.spores) for d in (vd_i, md_i, mz_i))
    nmoves = sum(res[n].ref.ms.moves for n in names) + sum(d.res.ms.moves for d in (vd_i, md_i, mz_i))
    t("bit_eq: 6 conditions + 1 single-step mutant, in-place == deepcopy on every step ($nsettle spore / $nmoves move 2400-bit settlements incl. donors)", all_eq)

    say("-- semantics on the trajectories")
    rf = res["REF_C6"].ref; ym = res["YOKEDMOVE_C6"].ref
    t("W_ZERO_C6 / NOCTL_C4 / OFF_C6 never command a move (vel_used all (0, 0), 0 moves); NOCTL_C4 = (W_ZERO, n_cost 4, :live, :off) as S95-3",
      all(res[n].ref.ms.moves == 0 && all(==((0, 0)), res[n].ref.vel_used) for n in ("W_ZERO_C6", "NOCTL_C4", "OFF_C6")) &&
      tab["NOCTL_C4"][2:6] == (W_ZERO, 4, :live, :off, (;)) && all(eval_lin30(W_ZERO, x) == (1, 1, 1, 1, 0) for x in all_inputs()))
    t("OFF_C6: vision bits fed all 0; YOKED2D_C6: vision bits fed == donor vis[(s + shift) % 1000]",
      all(h -> h[2][1:4] == (0, 0, 0, 0), heads["OFF_C6"]) &&
      all(h -> h[2][1:4] == at.vd.vis[mod(h[1] + sh, SC.T_GEN)+1], heads["YOKED2D_C6"]))
    t("YOKEDMOVE_C6: vel_used[s] == self-move donor vel[(s + shift) % 1000] (paid on the receiver's body); REF_C6 vel_used == vel_cmd",
      all(ym.vel_used[s+1] == at.md.vel[mod(s + sh, SC.T_GEN)+1] for s in 0:length(ym.vel_used)-1) && rf.vel_used == rf.vel_cmd &&
      at.md.vel == md_i.vel)
    pz = probe_heads_p22(W_ZERO, heads["W_ZERO_C6"]); pf = probe_heads_p22(W_REF_TRACK_P22, heads["REF_C6"])
    pm = probe_heads_p22(Wm, heads["MUT1_C6"])
    az = aggregate_probe_p22([(pz.n, pz.nflip, pz.dsum)]); af = aggregate_probe_p22([(pf.n, pf.nflip, pf.dsum)])
    say("  probe on trajectories: W_ZERO_C6 n $(pz.n) flip $(pz.nflip) dsum $(pz.dsum); REF_C6 n $(pf.n) flip $(pf.nflip) dsum $(pf.dsum); MUT1_C6 n $(pm.n) flip $(pm.nflip) dsum $(pm.dsum)")
    t("probe on trajectories: y == engine command on every T_unique head (0 mismatches, 3 runs); W_ZERO 0/0; REF flip = delta = 1",
      pz.n_mismatch == 0 && pf.n_mismatch == 0 && pm.n_mismatch == 0 && pf.n >= 1 &&
      (az.N_k == 0 || (az.flip_pooled_q == 0 && az.delta_pooled_q == 0)) && af.flip_pooled_q == 1 && af.delta_pooled_q == 1 &&
      af.flip_ind_mean_q == 1 && af.delta_ind_mean_q == 1)

    say("-- arm order reversal on one shared buffer")
    shb = P22Buf()
    dig(order) = Dict(n => step_digest(obs -> run_case(shb, tab[n]; obs = obs)) for n in order)
    dfwd = dig(names); drev = dig(reverse(names))
    for n in names
        say(@sprintf("  %-13s %s  steps %4d spores %3d moves %3d  fwd==rev %s", n, dfwd[n][1][1:16], dfwd[n][2], dfwd[n][3], dfwd[n][6], dfwd[n] == drev[n]))
    end
    t("arm order reversal: 7 runs forward vs reverse on one buffer, step digests identical", all(dfwd[n] == drev[n] for n in names))

    say("-- negative controls")
    cref = tab["REF_C6"]
    sn = deepcopy(res["REF_C6"].snaps); j = cld(length(sn), 2)
    sn[j][3][findfirst(!=(0x00), sn[j][4])] = nextfloat(sn[j][3][findfirst(!=(0x00), sn[j][4])])
    cc = compare_inplace(buf, cref, sn)
    t("NC: one ulp of B in the reference at step $(sn[j][1]) found at exactly that step", cc.bad == 1 && cc.first_bad == sn[j][1])
    sn = deepcopy(res["REF_C6"].snaps); jm = findfirst(x -> x[10].status === :moved && length(x[10].u) >= 2, sn)
    if jm === nothing
        t("NC: same-total allocation swap in a reference move record (no multi-cell move on this trajectory)", false)
    else
        mv = sn[jm][10]; u2 = copy(mv.u); u2[1] -= 1; u2[2] += 1
        sn[jm] = (sn[jm][1:9]..., MoveRec(mv.status, mv.vel, mv.ncomp, mv.comp, u2, mv.need), sn[jm][11])
        cc = compare_inplace(buf, cref, sn)
        t("NC: a same-total allocation swap in the reference move record at step $(sn[jm][1]) found at that step", cc.bad == 1 && cc.first_bad == sn[jm][1])
    end
    md_bad = (vis = md_i.vis, vel = [k == 500 ? (md_i.vel[k] == (0, 0) ? (1, 0) : (0, 0)) : md_i.vel[k] for k in 1:1000],
              restarts = md_i.restarts, res = md_i.res)
    t("NC: a self-move donor with one command changed is not equal to the reference donor", !donor_eq(md_bad, md_r))
    gs_refused = [959601, 959604, 959989, 956001, 956016, 956024, 959995, 959301, 953001, 952001, 951001, 950001, 1600, 2899, 959605, 959608]
    t("NC: seed guard refuses consumed S95-3 / eval / margin / earlier / main-series seeds and dev seeds in gs mode; GS / eval seeds in dev mode",
      all(s -> caught(() -> guard_seed(s, :gs), "SEED-GUARD"), gs_refused) &&
      all(s -> caught(() -> guard_seed(s, :dev), "SEED-GUARD"), [956001, 959601, 959989, GS_SEED, 959604, 959609]) &&
      guard_seed(GS_SEED, :gs) == GS_SEED && all(s -> guard_seed(s, :dev) == s, DEV_SEEDS))
    maxerr = max(maximum(res[n].ref.pr.ep.max_cons_err for n in names), maximum(d.res.pr.ep.max_cons_err for d in (vd_i, md_i, mz_i)))
    say(@sprintf("max conservation error %.3e (< 1e-9)", maxerr))
    t("conservation: max |total + exported - total0| < 1e-9 over all runs", maxerr < 1e-9)
    nfail = count(x -> !last(x), chk)
    pass = nfail == 0
    say("checks: $(length(chk)) total, $(length(chk) - nfail) PASS, $nfail FAIL")
    say("GS-INPLACE: ", pass ? "PASS" : "FAIL")
    return (pass = pass, nsettle = nsettle, maxerr = maxerr)
end

# ================================================================ --mode run (once, after the freeze)
function verify_freeze()
    isfile(FREEZE) || error("FREEZE: $FREEZE missing")
    lines = filter(l -> !isempty(strip(l)) && !startswith(strip(l), "#"), readlines(FREEZE))
    length(lines) == 3 || error("FREEZE: $(length(lines)) lines, expected exactly 3")
    seen = Dict{String,String}()
    for l in lines
        m = match(r"^([0-9a-f]{64})  (\S+)$", l); m === nothing && error("FREEZE: malformed line $(repr(l))")
        p = joinpath(LAB, m[2]); isfile(p) || error("FREEZE: $(m[2]) missing")
        sha_file(p) == m[1] || error("FREEZE: sha256 of $(m[2]) differs from the frozen $(m[1])")
        say("FREEZE OK  $(m[2])"); seen[m[2]] = m[1]
    end
    sort(collect(keys(seen))) == sort(FREEZE_REQUIRED) || error("FREEZE: the 3 frozen paths differ from $(FREEZE_REQUIRED)")
    fz = verify_existing_freezes!()
    say("FREEZE OK  $(fz.files) existing freeze files, $(fz.entries) entries (+ freeze-s95-3a-dev.txt 3/3)")
    return seen
end
summ(r::P22Result) = (spores = length(r.pr.ep.spores), track = r.pr.ep.metrics.track, steps = r.pr.ep.steps, err = r.pr.ep.max_cons_err,
                      digest = r.pr.ep.final_digest, deferred = r.pr.ep.deferred, ms = r.ms, res = r)
function run_dev()
    isfile(DEV_OUT) && error("DEV-ONCE: $DEV_OUT exists; the dev seeds are run once only")
    say("== S95-3a dev (P2-2 x CONT_LIN30 n_cost 6, plasticity off), seeds $(DEV_SEEDS), julia $(VERSION)")
    say("phenomenal_claim = not_certified")
    d0_pass = false; d1_pass = false; d2_pass = false; reasons = String[]
    pr = nothing; tab = Dict{Tuple{Int,String},Any}(); donors = Dict{Int,Any}()
    try
        verify_freeze()
        verify_contracts!()
        pr = config_from_toml()
        lean_check()
        gs = gs_inplace()
        gs.pass || error("GS-INPLACE failed")
        for s in DEV_SEEDS; guard_seed(s, :dev); end
        buf = P22Buf()
        for seed in DEV_SEEDS
            env = make_env_p22(guard_seed(seed, :dev), 0)
            at = arm_table(env; buf = buf)
            donors[seed] = at
            say("receiver $seed: vision donor restarts $(at.vd.restarts), self-move donor restarts $(at.md.restarts), yoked_shift $(at.sh)")
            for n in CONDS
                tab[(seed, n)] = summ(run_case(buf, at.tab[n]))
            end
        end
        say("\n== per seed x condition (Gen 0, 1 individual, 1000 steps)")
        for seed in DEV_SEEDS, n in CONDS
            x = tab[(seed, n)]
            say(@sprintf("%d %-13s spores_paid %3d  track_steps %4d  steps %4d  deferred %d  moves %3d  max_cons_err %.3e  final_digest %s",
                         seed, n, x.spores, x.track, x.steps, x.deferred, x.ms.moves, x.err, x.digest))
        end
        S(n) = sum(tab[(s, n)].spores for s in DEV_SEEDS); T(n) = sum(tab[(s, n)].track for s in DEV_SEEDS)
        say("\n== 4-seed totals")
        for n in CONDS
            say(@sprintf("%-13s spores_paid %4d  track_steps %5d  max_cons_err %.3e", n, S(n), T(n), maximum(tab[(s, n)].err for s in DEV_SEEDS)))
        end
        g = pr["gates"]
        maxerr = max(maximum(x.err for x in values(tab)),
                     maximum(max(d.vd.res.pr.ep.max_cons_err, d.md.res.pr.ep.max_cons_err) for d in values(donors)))
        d0_pass = gs.pass && maxerr < g["max_cons_err"]
        nz = [tab[(s, "W_ZERO_C6")].spores for s in DEV_SEEDS]
        d1_pass = count(>=(1), nz) >= g["min_zero_c6_nonempty_seeds"]
        S_ref = S("REF_C6"); T_ref = T("REF_C6"); wins = g["min_seed_wins_per_control"]
        hn = g["noctl_headroom_num"]; hd = g["noctl_headroom_den"]
        pos = (!g["require_s_ref_positive"] || S_ref > 0) && (!g["require_t_ref_positive"] || T_ref > 0)
        d2_parts = Pair{String,Bool}[]
        for ctrl in ("NOCTL_C4", "OFF_C6", "YOKED2D_C6", "YOKEDMOVE_C6")
            Sc = S(ctrl); Tc = T(ctrl)
            ws = count(s -> tab[(s, "REF_C6")].spores > tab[(s, ctrl)].spores, DEV_SEEDS)
            wt = count(s -> tab[(s, "REF_C6")].track > tab[(s, ctrl)].track, DEV_SEEDS)
            tot = ctrl == "NOCTL_C4" ? (hd * Sc < hn * S_ref && hd * Tc < hn * T_ref) : (Sc < S_ref && Tc < T_ref)
            ok = pos && tot && ws >= wins && wt >= wins
            push!(d2_parts, ctrl => ok)
            say(@sprintf("D2 vs %-13s S_ctrl %4d T_ctrl %5d | S_ref %4d T_ref %5d | %s | seed wins S %d/4 T %d/4 -> %s", ctrl, Sc, Tc, S_ref, T_ref,
                         ctrl == "NOCTL_C4" ? "10*S_c $(hd * Sc) < 7*S_ref $(hn * S_ref), 10*T_c $(hd * Tc) < 7*T_ref $(hn * T_ref)" :
                                              "S_c < S_ref, T_c < T_ref", ws, wt, ok ? "PASS" : "FAIL"))
        end
        d2_pass = all(last, d2_parts)
        say(@sprintf("\nD0 (13 unchanged files, 18 freezes 48/48, freeze-s95-3a-dev 3/3, GS-INPLACE, 2400-bit move / spore settlements, conservation %.3e < 1e-9): %s",
                     maxerr, d0_pass ? "PASS" : "FAIL"))
        say("D1 (W_ZERO_C6 spores_paid >= 1 on 4/4 seeds; $(nz)): ", d1_pass ? "PASS" : "FAIL")
        say("D2 (REF_C6 vs NOCTL_C4, OFF_C6, YOKED2D_C6, YOKEDMOVE_C6; S_ref > 0 and T_ref > 0: $pos): ", d2_pass ? "PASS" : "FAIL")
        d0_pass || push!(reasons, "D0")
        d1_pass || push!(reasons, "D1: W_ZERO_C6 is empty on some seed")
        for (c, ok) in d2_parts; ok || push!(reasons, "D2: vs $c"); end
    catch e
        push!(reasons, "exception: " * sprint(showerror, e)); d0_pass = false
    end
    if d0_pass                                   # D3 runs after the gate is decided and never changes it
        try; diag(pr, tab, donors); catch e; say("D3 not completed: ", sprint(showerror, e)); end
    end
    verdict = (d0_pass && d1_pass && d2_pass) ? "PROCEED_SPEC" : "STOP_REDESIGN"
    say("\nverdict = $verdict", isempty(reasons) ? "" : " [" * join(reasons, "; ") * "]")
    mkpath(OUT_DIR); write(DEV_OUT, String(take!(copy(LOG))))
    say("written $DEV_OUT")
end

rate_s(n, r) = (x = eval_immediate_reversal(n, r); x isa Symbol ? "NA [zero_consec_moves]" : @sprintf("%.4f", x))
# D3: descriptive only, does not enter the verdict; no constant is tuned on it.
function diag(pr, tab, donors)
    pv = pr["predicted_verdict"]
    buf = P22Buf()
    say("\n== D3.1 REF_C6 movement diagnostics (patch-static pairs: t % 20 != 0)")
    for seed in DEV_SEEDS
        ms = tab[(seed, "REF_C6")].ms
        say(@sprintf("%d REF_C6 heads %4d cmd %4d moves %4d (rate %s) coll %3d energy %3d port %d units %5d multi_comp %3d N_consec %4d N_rev %4d rev_rate %s",
                     seed, ms.heads, ms.cmd, ms.moves, ms.cmd == 0 ? "NA" : @sprintf("%.4f", ms.moves / ms.cmd), ms.blocked_collision,
                     ms.blocked_energy, ms.blocked_port, ms.total_units, ms.multi_comp_steps, ms.n_consec_moves, ms.n_rev,
                     rate_s(ms.n_consec_moves, ms.n_rev)))
        say("    size buckets (<=4, 5..8, >=9): cmd $(ms.bucket_cmd) moved $(ms.bucket_moved) coll $(ms.bucket_coll) energy $(ms.bucket_energy) port $(ms.bucket_port); ctl ON (E,W,S,N,5) $(ms.ctl_on)")
    end
    for seed in DEV_SEEDS
        at = donors[seed]
        say(@sprintf("donors for %d: vision donor restarts %d (moves %d, spores %d); self-move donor restarts %d (moves %d); shift %d",
                     seed, at.vd.restarts, at.vd.res.ms.moves, length(at.vd.res.pr.ep.spores), at.md.restarts, at.md.res.ms.moves, at.sh))
    end
    say("\n== D3.2 single-step 1-row mutants ($N_MUT on seed $MUT_SEED, W_0 = 0, n_cost 6, tag $DIAG_TAG)")
    env = make_env_p22(guard_seed(MUT_SEED, :dev), 0)
    z6 = tab[(MUT_SEED, "W_ZERO_C6")].spores; better = 0
    for k in 1:N_MUT
        Wm, _, o = mutate_lin30_3a(W_ZERO, MUT_SEED, 0, 1, k; force = true, tag_prefix = DIAG_TAG)
        r = run_p22_episode!(buf, env, "MUT$k", Wm, N_COST_CONT, :live, :off)
        length(r.pr.ep.spores) > z6 && (better += 1)
        say(@sprintf("  mutant %2d row %d spores %3d track %4d steps %4d moves %3d  row = %s", k, o, length(r.pr.ep.spores),
                     r.pr.ep.metrics.track, r.pr.ep.steps, r.ms.moves, string(Int.([Wm[lin_idx(o, j)] for j in 1:6]))))
    end
    say("D3 mutant_beats_zero_c6 = $(better >= 1) ($better / $N_MUT above W_ZERO_C6 = $z6; predicted $(pv["d3_mutant_beats_zero_c6"]))")
end

# ================================================================ main
if abspath(PROGRAM_FILE) == @__FILE__
    mode = length(ARGS) == 2 && ARGS[1] == "--mode" ? ARGS[2] : ""
    if mode == "gs_inplace"
        r = gs_inplace()
        mkpath(OUT_DIR); write(GS_OUT, String(take!(copy(LOG))))
        println("written $GS_OUT")
        r.pass || exit(1)
    elseif mode == "run"
        run_dev()
    else
        println(stderr, "usage: julia --project=. dev_check.jl --mode gs_inplace | --mode run"); exit(2)
    end
end
