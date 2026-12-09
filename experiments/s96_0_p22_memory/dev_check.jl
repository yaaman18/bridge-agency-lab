# S96-0 dev check (D-S96-0-PHASE3-MEMORY-ENTRY.md r2.1 §2 P4; dev_predictions.toml).
#   julia --project=. experiments/s96_0_p22_memory/dev_check.jl --mode gs    synthetic seed 969999 only -> out/gs_inplace.out
#   julia --project=. -t 12 experiments/s96_0_p22_memory/dev_check.jl --mode dev
#                                                         once, after experiments/freeze-s96-0-dev.txt -> out/dev_check.out
# Seeds: GS 969999; dev 969001..969004 (only under --mode dev, behind the 6-line freeze check and the 21 existing freezes);
# the evaluation seeds 960001..960024, the reserves 969005..969008 / 969998 and every earlier experiment's seeds are refused.
#
# Interpretation points of the dev gates (to be reviewed before freeze-s96-0-dev.txt):
#   (d1) S = spores paid in one 1000-step episode on make_env_p22(seed, 0) (P22-OCCLUDE unless "NOMASK"); a seed win is strict >.
#   (d2) MEM_YOKED_SELF: REF_MEM's own donor run on make_donor_env_p22_s96(seed, 0), h_yoked = shifted_h_self(h_rec, seed, 0, 1).
#   (d3) D3 lineage: g = 0 is N_POP copies of W90_ZERO; children are mutate_lin90_s96(W, seed, g, slot, emit_seq) of every settled
#        spore (emit_seq 1-based); generation g >= 1 picks N_POP spores of bank_{g-1} (sorted by (g, slot, seq)) without replacement
#        by derive_u32("S96-0:pick", seed, g, slot) % length; the re-evaluation picks N_REEVAL of bank_{G_dev - 1} by
#        "S96-0:reeval_pick" (seed, G_dev, slot) and runs each on make_env_p22(seed, G_dev) with mem :live and :reset (n_cost 8).
#        A lineage passes iff some picked W has a non-zero weight in rows 6..9 and a non-zero weight in columns 7..10 of rows 1..5,
#        and S(MEM_LIVE) > S(MEM_RESET) (sums over the picked individuals).

const HERE = @__DIR__
const LAB = normpath(joinpath(HERE, "..", ".."))
include(joinpath(HERE, "s96_0_core.jl"))
using .S960Core
const K = S960Core
import .S960Core.S953Core: MoveRec, same_move
using SHA
using TOML
using Printf

const GS_SEED = 969999
const DEV_SEEDS = [969001, 969002, 969003, 969004]
const G_DEV = 24
const N_POP = 24
const N_REEVAL = 24
const REFUSED = [
    (960001:960024, "S96-0 evaluation / margin seed"), (969005:969008, "S96-0 dev reserve"), (969998:969998, "S96-0 GS reserve"),
    (957001:957024, "S95-3b seed"), (959701:959708, "S95-3b reserve"), (959986:959987, "S95-3b smoke seed"),
    (956001:956024, "S95-3a seed"), (959601:959608, "S95-3 / S95-3a dev seed"), (959988:959989, "S95-3 / S95-3a synthetic seed"),
    (1600:1617, "unused main-series seed"), (2860:2899, "unused main-series seed"),
    (920001:920024, "S92-0 seed"), (921001:921024, "S92-1 seed"), (921101:921148, "S92-1 seed"), (922001:922024, "S92-2 seed"),
    (923001:923024, "S92-3 seed"), (924001:924024, "S92-4 seed"), (925001:925024, "S92-5 seed"), (926001:926024, "S92-6 seed"),
    (929101:929608, "S92 seed"), (950001:950024, "S95-0 seed"), (959001:959008, "S95-0 seed"), (959999:959999, "S95-0 seed"),
    (951001:951024, "S95-1 seed"), (959101:959108, "S95-1 seed"), (959998:959998, "S95-1 seed"),
    (952001:952024, "S95-2 seed"), (959201:959208, "S95-2 seed"), (959996:959997, "S95-2 seed"),
    (953001:953024, "S95-2b seed"), (959301:959308, "S95-2b seed"), (959994:959995, "S95-2b seed")]
const PREDICTIONS = joinpath(HERE, "dev_predictions.toml")
const DESIGN_DOC = joinpath(LAB, "discussion", "notes", "D-S96-0-PHASE3-MEMORY-ENTRY.md")
const SHA_DESIGN_DOC = "a879522606f32f7bcad82110b4e920be804abd880162907eea1d9f00ec4fce00"
const LEAN_THEOREMS = ["torus_shift_bijective", "two_pass_allocation_valid", "move_step_conserves_total_matter",
                       "move_step_preserves_support_and_exist", "noctl_and_brake_identity"]
const FREEZE = joinpath(LAB, "experiments", "freeze-s96-0-dev.txt")
const FREEZE_REQUIRED = ["experiments/s96_0_p22_memory/dev_predictions.toml", "experiments/s96_0_p22_memory/s96_0_core.jl",
                         "experiments/s96_0_p22_memory/dev_check.jl", "experiments/s96_0_p22_memory/port_mapping_contract_p22_occ.toml",
                         "experiments/s96_0_p22_memory/species_aue_2d_p22_mem.toml", "discussion/notes/D-S96-0-PHASE3-MEMORY-ENTRY.md"]
const OUT_DIR = joinpath(HERE, "out")
const DEV_OUT = joinpath(OUT_DIR, "dev_check.out")
const GS_OUT = joinpath(OUT_DIR, "gs_inplace.out")
const C8 = K.N_COST_MEM
const C6 = K.N_COST_NOMEM
const C4 = K.N_COST_NOCTL
const W_REF90 = embed_lin30(W_REF_TRACK_P22)

function guard_seed(seed::Integer, mode::Symbol)
    for (r, why) in REFUSED; seed in r && error("SEED-GUARD: seed $seed ($why) is never run by dev_check.jl"); end
    mode === :gs && seed != GS_SEED && error("SEED-GUARD: --mode gs runs only $GS_SEED (got $seed)")
    mode === :dev && !(seed in DEV_SEEDS) && error("SEED-GUARD: --mode dev runs only $(DEV_SEEDS) (got $seed)")
    (mode === :gs || mode === :dev) || error("SEED-GUARD: mode $mode")
    return Int(seed)
end

const LOG = IOBuffer()
say(xs...) = (s = string(xs...); println(s); println(LOG, s); nothing)
sha_file(p) = bytes2hex(open(sha256, p))
caught(f, pat) = try; f(); false; catch e; occursin(pat, sprint(showerror, e)); end
all_inputs() = [Tuple((k >> (b - 1)) & 1 for b in 1:5)::NTuple{5,Int} for k in 0:31]
all_states() = [Tuple((k >> (b - 1)) & 1 for b in 1:4)::NTuple{4,Int} for k in 0:15]
vis4(x::NTuple{5,Int}) = (x[1], x[2], x[3], x[4])

# ================================================================ dev_predictions.toml == code constants
const UREF_ORDER = ["core_matter_jl", "core_jsmath_jl", "s95_0_core_jl", "port_mapping_contract_toml", "species_aue_2d_toml",
                    "s95_2_core_jl", "species_aue_2d_p2b_toml", "s95_2b_core_jl", "species_aue_2d_p2b_plast_toml",
                    "formal_spatial_move_conserved_lean", "port_mapping_contract_p22_toml", "species_aue_2d_p22_toml", "s95_3_core_jl",
                    "s95_3a_core_jl", "port_mapping_contract_p22_occ_toml", "species_aue_2d_p22_mem_toml"]
const T = K.TAGS_S96
expected_sections() = Dict(
    "meta" => Dict("experiment" => "S96-0-dev", "blueprint" => "discussion/notes/D-PHASE2-CONVERGENCE-BLUEPRINT.md (r2.1)",
                   "design_doc" => "discussion/notes/D-S96-0-PHASE3-MEMORY-ENTRY.md (r2.1)", "design_doc_sha256" => SHA_DESIGN_DOC,
                   "approval_id" => "decisions-log #103 (S96-0-1..S96-0-5)", "species_id" => K.SPECIES_ID_MEM,
                   "organ_type" => K.ORGAN_TYPE_MEM, "phenomenal_claim" => "not_certified", "eval_seeds_untouched" => "960001..960016"),
    "unchanged_refs" => Dict(UREF_ORDER[k] => [K.UNCHANGED_14..., K.NEW_CONTRACTS_2...][k][2] for k in 1:16),
    "seeds" => Dict("dev_seeds" => DEV_SEEDS, "dev_reserve_unused" => collect(969005:969008), "gs_inplace_synthetic_seed" => GS_SEED,
                    "gs_reserve_unused" => [969998], "eval_seeds_untouched" => collect(960001:960016)),
    "p22_occ_mem_params" => Dict(
        "erosion_p22" => C3.EROSION_P22, "init_offset_p22" => C3.INIT_OFFSET_P22, "move_cost_cell_num" => C3.MOVE_COST_NUM,
        "move_cost_cell_den" => C3.MOVE_COST_DEN, "t_gen" => SC.T_GEN, "t_init_light" => K.T_INIT_LIGHT, "t_occ" => K.T_OCC,
        "t_off" => K.T_OFF, "t_on" => K.T_ON, "light_sum_1000" => K.LIGHT_SUM, "dark_sum_1000" => K.DARK_SUM, "h_bits" => K.H_BITS,
        "n_params" => K.N90, "n_action_rows" => 5, "n_state_rows" => 4, "n_cols" => K.N_COLS, "w_max" => K.W_MAX90,
        "n_cost_mem" => C8, "n_cost_nomem" => C6, "n_cost_noctl" => C4, "p_mut_num" => 1, "p_mut_den" => 4, "p_mut_mem_num" => 1,
        "p_mut_mem_den" => 4, "p_mut_shift_bits" => K.P_MUT_SHIFT, "g_main" => 64, "g_dev" => G_DEV, "n_pop_dev" => N_POP,
        "n_reeval_dev" => N_REEVAL, "yoked_k_min" => 2, "yoked_k_max" => 5, "donor_patch_dir_tag" => T[1], "yoked_k_tag" => T[2],
        "mut_act_gate_tag" => T[3], "mut_act_row_tag" => T[4], "mut_act_val_tag" => T[5], "mut_mem_gate_tag" => T[6],
        "mut_mem_row_tag" => T[7], "mut_mem_val_tag" => T[8], "pick_tag" => T[9], "reeval_pick_tag" => T[10]),
    "gates" => Dict("max_cons_err" => 1e-9, "existing_freeze_files" => K.N_EXISTING_FREEZE_FILES,
                    "existing_freeze_entries" => K.N_EXISTING_FREEZE_ENTRIES, "min_zero_nonempty_seeds" => 4,
                    "require_s_mem_positive" => true, "mem_headroom_num" => 13, "mem_headroom_den" => 10, "min_seed_wins" => 4,
                    "nomask_noninf_num" => 9, "nomask_noninf_den" => 10, "d3_min_pass_lineages" => 1),
    "predicted_verdict" => Dict("d0_contracts_freezes_and_gs_inplace" => "PASS", "d1_zero_c8_and_c6_nonempty" => "PASS",
                                "d2_mem_headroom_and_noninterference" => "PASS", "d3_short_evo_mem_emergence" => "PASS",
                                "verdict" => "PROCEED_SPEC", "d3_predicted_min_lineages" => 2))
function config_check(pr::AbstractDict)
    ex = expected_sections()
    sort(collect(keys(pr))) == sort(collect(keys(ex))) || error("CONFIG: sections $(sort(collect(keys(pr))))")
    for (sec, d) in ex
        sort(collect(keys(pr[sec]))) == sort(collect(keys(d))) || error("CONFIG: keys of [$sec]")
        for (k, v) in d; pr[sec][k] == v || error("CONFIG: [$sec] $k = $(pr[sec][k]) != $v"); end
    end
    sha_file(DESIGN_DOC) == SHA_DESIGN_DOC || error("CONFIG: sha256(design doc) != $SHA_DESIGN_DOC")
    2^(32 - K.P_MUT_SHIFT) == pr["p22_occ_mem_params"]["p_mut_den"] || error("CONFIG: p_mut shift")
    return true
end
config_from_toml() = (pr = TOML.parsefile(PREDICTIONS); config_check(pr); pr)
function lean_check(; path = A3.PATH_LEAN, expected = A3.SHA_LEAN)
    sha_file(path) == expected || error("LEAN: sha256(SpatialMoveConserved.lean) != $expected")
    src = replace(replace(read(path, String), r"/-.*?-/"s => ""), r"--[^\n]*" => "")
    for t in LEAN_THEOREMS; occursin(Regex("\\btheorem\\s+$t\\b"), src) || error("LEAN: theorem $t missing"); end
    occursin(r"\bsorry\b", src) && error("LEAN: sorry present")
    occursin(r"\badmit\b", src) && error("LEAN: admit present")
    occursin(r"^\s*axiom\b"m, src) && error("LEAN: axiom declared")
    return true
end

# ================================================================ in-place vs deepcopy reference
bits_eq(a::Vector{Float64}, b::Vector{Float64}) = length(a) == length(b) && reinterpret(UInt64, a) == reinterpret(UInt64, b)
snap(s, w, inp, out, sp, mv, hs) = (s, copy(w.A), copy(w.B), copy(w.C), (w.port.reservoir, w.port.inflow, w.port.outflow),
                                    (w.t, w.born, w.died), inp, out, sp, mv, hs)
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
result_eq(a::MemResult, b::MemResult) = ep_eq(a.ep, b.ep) && fields_eq(a.ms, b.ms) && a.vel_cmd == b.vel_cmd && a.vis_obs == b.vis_obs &&
    a.intero == b.intero && a.h_in == b.h_in && a.h_cur == b.h_cur && a.ctl == b.ctl && a.restarts == b.restarts

# A case: (name, W, n_cost, vision_mode, mem_mode, keyword arguments, env)
run_case(buf, c; obs = nothing) = run_p22_mem_episode!(buf, c[7], c[1], c[2], c[3], c[4], c[5]; c[6]..., obs = obs)
run_case_ref(c; obs = nothing) = run_p22_mem_deepcopy_ref(c[7], c[1], c[2], c[3], c[4], c[5]; c[6]..., obs = obs)
function compare_inplace(buf, c, snaps)
    k = Ref(0); bad = Ref(0); first_bad = Ref(-1)
    r = run_case(buf, c; obs = (s, w, inp, out, sp, mv, hs) -> begin
        k[] += 1
        ok = k[] <= length(snaps) && snap_eq(snap(s, w, inp, out, sp, mv, hs), snaps[k[]])
        ok || (bad[] += 1; first_bad[] < 0 && (first_bad[] = s))
    end)
    return (r = r, steps_ok = k[] == length(snaps), bad = bad[], first_bad = first_bad[])
end
function bit_eq_check(buf, c)
    snaps = Any[]
    rr = run_case_ref(c; obs = (s, w, inp, out, sp, mv, hs) -> push!(snaps, snap(s, w, inp, out, sp, mv, hs)))
    cc = compare_inplace(buf, c, snaps)
    return (eq = cc.steps_ok && cc.bad == 0 && result_eq(cc.r, rr), ref = rr, inpl = cc.r, snaps = snaps, bad = cc.bad,
            first_bad = cc.first_bad)
end
function digest_move!(ctx, mv::MoveRec)
    SHA.update!(ctx, Vector{UInt8}(string(mv.status)))
    SHA.update!(ctx, reinterpret(UInt8, Int64[mv.vel..., mv.ncomp, mv.need, length(mv.comp), mv.comp..., mv.u...]))
end
function step_digest(f)
    ctx = SHA.SHA256_CTX()
    r = f((s, w, inp, out, sp, mv, hs) -> (SC.digest_step!(ctx, s, w, inp, out, sp); digest_move!(ctx, mv);
                                           SHA.update!(ctx, reinterpret(UInt8, Int64[hs[1]..., hs[2]..., hs[3]...]))))
    return (bytes2hex(SHA.digest!(ctx)), r.ep.steps, length(r.ep.spores), r.ep.final_digest, r.ms.moves)
end
nspores(r::MemResult) = length(r.ep.spores)

# ================================================================ unit tests
function contract_tests(t)
    verify_contracts!()
    for (p, h) in (K.UNCHANGED_14..., K.NEW_CONTRACTS_2...); say("  OK  $h  $(relpath(p, LAB))"); end
    fz = verify_existing_freezes!()
    say("  existing freezes: $(fz.files) files, $(fz.entries) entries OK")
    t("14 unchanged files + 2 new S96-0 contracts sha256, S953aCore.verify_contracts!, occ / mem contract fields; 21 freezes / 55 entries",
      fz == (files = 21, entries = 55))
    pr = config_from_toml()
    t("config: dev_predictions.toml (6 sections, exact keys and values) == code constants, design doc sha256 $(SHA_DESIGN_DOC[1:16])...", true)
    t("lean: formal/SpatialMoveConserved.lean sha256 + 5 theorems, no sorry / admit / axiom", lean_check())
    U = collect(K.UNCHANGED_14); N2 = collect(K.NEW_CONTRACTS_2)
    t("tamper: each of the 14 + 2 expected sha256 replaced by 0^64 -> CONTRACT (16/16); 13 refs / 1 new ref -> CONTRACT",
      all(i -> caught(() -> verify_contracts!(; refs = Tuple(k == i ? (U[k][1], "0"^64) : U[k] for k in 1:14)), "CONTRACT"), 1:14) &&
      all(i -> caught(() -> verify_contracts!(; new_refs = Tuple(k == i ? (N2[k][1], "0"^64) : N2[k] for k in 1:2)), "CONTRACT"), 1:2) &&
      caught(() -> verify_contracts!(; refs = Tuple(U[1:13])), "CONTRACT") && caught(() -> verify_contracts!(; new_refs = (N2[1],)), "CONTRACT"))
    occ = TOML.parsefile(K.PATH_MAPPING_OCC); spm = TOML.parsefile(K.PATH_SPECIES_MEM)
    to(f) = (o = deepcopy(occ); f(o); caught(() -> verify_contracts!(; occ = o), "CONTRACT"))
    ts(f) = (o = deepcopy(spm); f(o); caught(() -> verify_contracts!(; species = o), "CONTRACT"))
    t("tamper: occ contract light_sum_1000 361 / t_off 79 / light_formula / step_head_order swapped / n_cost_mem 6 / h_init -> CONTRACT",
      to(o -> o["occlusion_schedule"]["light_sum_1000"] = 361) && to(o -> o["occlusion_schedule"]["t_off"] = 79) &&
      to(o -> o["occlusion_schedule"]["light_formula"] = "s < 81 ? 1 : (((s - 81) % 120) < 80 ? 0 : 1)") &&
      to(o -> begin v = o["occlusion_schedule"]["step_head_order"]; v[5], v[6] = v[6], v[5] end) &&
      to(o -> o["internal_state_h4"]["n_cost_mem"] = 6) && to(o -> o["internal_state_h4"]["h_init"] = [1, 0, 0, 0]) &&
      to(o -> o["inputs"]["index_s_E"] = 2) && !to(o -> nothing))
    t("tamper: species without $(K.ORGAN_TYPE_MEM) / wrong mapping_spec_hash / derived_from_sha256 / ports -> CONTRACT",
      ts(o -> o["allowed_organ_types"] = ["spatial_p22_cont_lin30"]) && ts(o -> o["mapping_spec_hash"] = "0"^64) &&
      ts(o -> o["derived_from_sha256"] = "0"^64) && ts(o -> o["ports"]["inputs"] = ["s_E"]) && !ts(o -> nothing))
    rd(f) = read(joinpath(LAB, "experiments", f), String)
    function flip_hex(txt)
        l = first(l for l in split(txt, '\n') if occursin(r"^[0-9a-f]{64}  ", l))
        return replace(txt, l => (l[1] == '0' ? "1" : "0") * l[2:end]; count = 1)
    end
    t("tamper: freeze-s95-3b sha flipped -> FREEZE; 20 files -> FREEZE; an extra entry (56) -> FREEZE; untouched OK",
      caught(() -> verify_existing_freezes!(; read_fn = f -> f == "freeze-s95-3b.txt" ? flip_hex(rd(f)) : rd(f)), "FREEZE") &&
      caught(() -> verify_existing_freezes!(; files = K.EXISTING_FREEZES[1:20]), "FREEZE") &&
      caught(() -> verify_existing_freezes!(; read_fn = f -> f == "freeze-s95-3a.txt" ?
                                                rd(f) * "\n" * first(l for l in split(rd(f), '\n') if occursin(r"^[0-9a-f]{64}  ", l)) : rd(f)), "FREEZE") &&
      verify_existing_freezes!(; read_fn = rd) == fz)
    tc(f) = (p = deepcopy(pr); f(p); caught(() -> config_check(p), "CONFIG"))
    t("tamper: dev_predictions copies with n_cost_mem 6 / light_sum 361 / mem_headroom_num 12 / extra key / dev seed / ref sha -> CONFIG",
      tc(p -> p["p22_occ_mem_params"]["n_cost_mem"] = 6) && tc(p -> p["p22_occ_mem_params"]["light_sum_1000"] = 361) &&
      tc(p -> p["gates"]["mem_headroom_num"] = 12) && tc(p -> p["gates"]["extra"] = 1) &&
      tc(p -> p["seeds"]["dev_seeds"] = [969001, 969002, 969003, 969005]) && tc(p -> p["unchanged_refs"]["s95_3a_core_jl"] = "0"^64) &&
      tc(p -> p["predicted_verdict"]["d3_predicted_min_lineages"] = 1) && !tc(p -> nothing))
    t("tamper: Lean with a wrong expected sha -> LEAN", caught(() -> lean_check(; expected = "0"^64), "LEAN"))
end

function light_yoked_tests(t)
    L = [light_at(s) for s in 0:999]
    t("light_at: sum 360, dark 640; 80 initial light, 8 dark windows of 80, 7 light windows of 40; == contract-rebuilt LIGHT_REF",
      sum(L) == 360 && count(==(0), L) == 640 && all(==(1), L[1:80]) && verify_light_schedule(light_at) &&
      count(s -> L[s] == 0 && L[s-1] == 1, 2:1000) == 8 && count(s -> L[s] == 1 && L[s-1] == 0, 2:1000) == 7 &&
      all(L[80+120*k+1:80+120*k+80] == zeros(Int, 80) for k in 0:7) && all(L[160+120*k+1:160+120*k+40] == ones(Int, 40) for k in 0:6) &&
      collect(K.LIGHT_REF) == L && caught(() -> light_at(1000), "LIGHT") && caught(() -> light_at(-1), "LIGHT"))
    cyc = s -> light_at(mod(s + 1, 1000)); cyc2 = s -> light_at(mod(s - 1, 1000))
    lin = s -> s == 0 ? 1 : light_at(s - 1); lin2 = s -> s == 999 ? 0 : light_at(s + 1)
    say("  1-step shifts: cyclic +1 sum $(sum(cyc(s) for s in 0:999)), cyclic -1 sum $(sum(cyc2(s) for s in 0:999)), delayed sum $(sum(lin(s) for s in 0:999)), advanced sum $(sum(lin2(s) for s in 0:999))")
    t("NC: 1-step shifted schedules (cyclic +-1: sum kept 360, refused pointwise; delayed / advanced) -> LIGHT (4/4); 81-step initial light -> LIGHT",
      caught(() -> verify_light_schedule(cyc), "LIGHT") && caught(() -> verify_light_schedule(cyc2), "LIGHT") &&
      caught(() -> verify_light_schedule(lin), "LIGHT") && caught(() -> verify_light_schedule(lin2), "LIGHT") &&
      caught(() -> verify_light_schedule(s -> s < 81 ? 1 : (((s - 81) % 120) < 80 ? 0 : 1)), "LIGHT"))
    ks = [yoked_mem_k(GS_SEED, g, sl) for g in 0:64 for sl in 1:24]
    t("yoked_mem_k == 2 + derive_u32(S96-0:yoked_k) % 4, in 2..5, all 4 values seen ($(join([count(==(k), ks) for k in 2:5], "/")))",
      all(k -> 2 <= k <= 5, ks) && all(k -> k in ks, 2:5) &&
      yoked_mem_k(GS_SEED, 3, 7) == 2 + Int(SC.derive_u32("S96-0:yoked_k", GS_SEED, 3, 7) % 4))
    ok = true
    for k in 2:5
        f = s -> yoked_mem_src_idx(s, k)
        ok &= verify_yoked_mem_phase(f, light_at)
        ok &= [f(s) for s in 0:79] == collect(0:79) && sort([f(s) for s in 80:919]) == collect(80:919)
        ok &= [f(s) for s in 920:999] == collect(80+120*((k+1)%7):80+120*((k+1)%7)+79) && all(f(s) != s for s in 80:999)
    end
    t("src_idx (k 2..5): identity on 0..79, a rotation of 80..919 (no fixed point), tail -> dark window (k+1)%7; light(src(s)) === light(s) all 1000",
      ok && caught(() -> yoked_mem_src_idx(1000, 2), "YOKED-MEM"))
    nc = true
    for k in 2:5
        f = s -> yoked_mem_src_idx(s, k)
        nc &= caught(() -> verify_yoked_mem_phase(s -> mod(f(s) + 1, 1000)), "YOKED-MEM")
        nc &= caught(() -> verify_yoked_mem_phase(s -> mod(f(s) - 1, 1000)), "YOKED-MEM")
        nc &= caught(() -> verify_yoked_mem_phase(s -> s < 920 ? f(s) : f(s) + 40), "YOKED-MEM")
        nc &= caught(() -> verify_yoked_mem_phase(s -> s < 920 ? f(s) : f(s) + 1000), "YOKED-MEM")
    end
    nc &= caught(() -> verify_yoked_mem_phase(s -> s < 80 ? s : 80 + ((s - 80 + 60) % 840)), "YOKED-MEM")
    t("NC: src_idx shifted +1 / -1, tail moved into a light window, out of range (k 2..5), and a half-period (60-step) rotation -> YOKED-MEM", nc)
    h = [((s >> 0) & 1, (s >> 1) & 1, (s >> 2) & 1, (s >> 3) & 1) for s in 0:999]
    hy = shifted_h_self(h, GS_SEED, 0, 1); k1 = yoked_mem_k(GS_SEED, 0, 1)
    t("shifted_h_self == h_rec[src_idx(s, k = $k1) + 1] on all 1000 steps (k from (seed, 0, 1)); length 999 refused",
      hy == [h[yoked_mem_src_idx(s, k1)+1] for s in 0:999] && caught(() -> shifted_h_self(h[1:999], GS_SEED, 0, 1), "YOKED-MEM"))
end

function lin90_tests(t)
    ins = all_inputs(); hs = all_states()
    nz = [(r, j, Int(REF_MEM[lin90_idx(r, j)])) for r in 1:9 for j in 1:10 if REF_MEM[lin90_idx(r, j)] != 0]
    want = Set{Tuple{Int,Int,Int}}()
    for d in 1:4
        for j in 1:4; push!(want, (5 + d, j, j == d ? 512 : -128)); push!(want, (d, j, j == d ? 640 : -128)); end
        push!(want, (5 + d, 6 + d, 128)); push!(want, (5 + d, 6, -64))
        push!(want, (d, 5, 128)); push!(want, (d, 6, -192)); push!(want, (d, 6 + d, 128))
    end
    t("REF_MEM: the 52 non-zero weights are exactly r2.1 §2 P2 (+512/-128/+128/-64 rows 6..9; +640/-128/+128/-192/+128 rows 1..4; row 5 zero)",
      length(nz) == 52 && Set(nz) == want && all(REF_MEM[lin90_idx(5, j)] == 0 for j in 1:10) && validate_lin90(REF_MEM))
    function expct(x, h)
        v = vis4(x); nv = v != (0, 0, 0, 0)
        return (((nv ? v : x[5] == 1 ? h : (0, 0, 0, 0))..., 0), nv ? v : h)
    end
    nm = count(((x, h),) -> eval_lin90(REF_MEM, x, h) != expct(x, h), [(x, h) for x in ins for h in hs])
    t("REF_MEM truth table: all 512 (32 inputs x 16 states): ctl = vis (vis != 0), h (vis == 0, intero 1), 0 (vis == 0, intero 0); h' = vis or h ($nm mismatches)",
      nm == 0)
    t("W90_ZERO: ctl (1,1,1,1,0) -> (0,0), h' = 0 on all 512; eval_lin90 == the 9 x 10 matrix reference on 512 x {REF_MEM, W90_ZERO, fixed / intero dark}",
      all(eval_lin90(W90_ZERO, x, h) == ((1, 1, 1, 1, 0), (0, 0, 0, 0)) for x in ins for h in hs) &&
      all(eval_lin90(W, x, h) == K.eval_lin90_ref(W, x, h) for W in (REF_MEM, W90_ZERO, W_REF90,
          (make_fixed_dark_nomem(m) for m in K.FIXED_DARK_MODES)..., (make_intero_dark_nomem(d) for d in K.INTERO_DARK_DIRS)...)
          for x in ins for h in hs))
    t("embed_lin30: eval_lin90(embed(W)) == (eval_lin30(W), 0) for W_REF_TRACK_P22, W_ZERO and 40 S95-2 mutants on all 512; == fixed :idle",
      all(eval_lin90(embed_lin30(W), x, h) == (eval_lin30(W, x), (0, 0, 0, 0))
          for W in (W_REF_TRACK_P22, W_ZERO, (S952Core.mutate_lin30(W_REF_TRACK_P22, GS_SEED, 0, 1, k; force = true)[1] for k in 1:40)...)
          for x in ins for h in hs) && make_fixed_dark_nomem(:idle) == W_REF90)
    dark_ctl = Dict(:idle => (0, 0, 0, 0, 0), :brake => (0, 0, 0, 0, 1), :E => (1, 0, 0, 0, 0), :W => (0, 1, 0, 0, 0),
                    :S => (0, 0, 1, 0, 0), :N => (0, 0, 0, 1, 0))
    okf = all(begin
                  W = make_fixed_dark_nomem(m)
                  all(begin
                          c, hn = eval_lin90(W, x, h)
                          hn == (0, 0, 0, 0) && (vis4(x) != (0, 0, 0, 0) ? c == eval_lin30(W_REF_TRACK_P22, x) : c == dark_ctl[m])
                      end for x in ins for h in hs) && all(W[lin90_idx(r, j)] == 0 for r in 6:9 for j in 1:10) &&
                  all(W[lin90_idx(r, j)] == 0 for r in 1:5 for j in 7:10)
              end for m in K.FIXED_DARK_MODES)
    t("FIXED_DARK_NOMEM x 6: vis != 0 -> ctl == W_REF_TRACK_P22 exactly; vis == 0 -> fixed idle/brake/E/W/S/N; h' = 0; no memory weights (512 each)", okf)
    oki = all(begin
                  W = make_intero_dark_nomem(d); e = dark_ctl[d]
                  all(begin
                          c, hn = eval_lin90(W, x, h)
                          hn == (0, 0, 0, 0) && (vis4(x) != (0, 0, 0, 0) ? c == eval_lin30(W_REF_TRACK_P22, x) :
                                                  c == (x[5] == 1 ? e : (0, 0, 0, 0, 0)))
                      end for x in ins for h in hs)
              end for d in K.INTERO_DARK_DIRS)
    t("INTERO_DARK_NOMEM x 4 (descriptive): vis != 0 -> W_REF_TRACK_P22; vis == 0 -> ctl_d iff s_intero == 1 (512 each)", oki)
    bad = Base.setindex(W90_ZERO, Int16(1025), 13)
    t("refusals: input 2 / state 2 -> LIN90; a 1025 weight -> LIN90 (validate, eval engine args, mutate); Lin30 passed as Lin90 -> LIN90",
      caught(() -> eval_lin90(REF_MEM, (2, 0, 0, 0, 0), (0, 0, 0, 0)), "LIN90") &&
      caught(() -> eval_lin90(REF_MEM, (0, 0, 0, 0, 0), (0, 2, 0, 0)), "LIN90") && caught(() -> validate_lin90(bad), "LIN90") &&
      caught(() -> mutate_lin90_s96(bad, GS_SEED, 0, 1, 1), "LIN90") && caught(() -> validate_lin90(W_ZERO), "LIN90") &&
      caught(() -> lin90_idx(10, 1), "LIN90") && caught(() -> lin90_idx(1, 11), "LIN90"))
end

function mutation_tests(t)
    P = REF_MEM
    ga(k) = SC.derive_u32("S96-0:mut_act_gate", GS_SEED, 0, 1, k); gm(k) = SC.derive_u32("S96-0:mut_mem_gate", GS_SEED, 0, 1, k)
    na = 0; nmm = 0; nb = 0; eqv = true; rows_ok = true; alg = true; os = zeros(Int, 5); rs = zeros(Int, 4)
    for k in 1:1000
        Wc, i = mutate_lin90_s96(P, GS_SEED, 0, 1, k)
        eqv &= i.act == ((ga(k) >> 30) == 0) && i.mem == ((gm(k) >> 30) == 0)
        na += i.act; nmm += i.mem; nb += i.act && i.mem
        if i.act
            os[i.o] += 1
            alg &= i.o == S952Core.draw_row_from(att -> SC.derive_u32("S96-0:mut_act_row", GS_SEED, 0, 1, k, att))[1]
        else
            alg &= i.o == 0
        end
        if i.mem
            rs[i.r-5] += 1
            alg &= i.r == 6 + Int(SC.derive_u32("S96-0:mut_mem_row", GS_SEED, 0, 1, k) % 4)
        else
            alg &= i.r == 0
        end
        (i.act || i.mem) || (alg &= Wc === P)
        rows_ok &= all(Wc[lin90_idx(r, j)] == P[lin90_idx(r, j)] for r in 1:9 if r != i.o && r != i.r for j in 1:10) &&
                   (i.o == 0 || 1 <= i.o <= 5) && (i.r == 0 || 6 <= i.r <= 9)
    end
    t("gates: act == ((u_act >> 30) == 0), mem == ((u_mem >> 30) == 0) on 1000 trials; act $na, mem $nmm (in [190, 310]), both $nb (independent, in [30, 100])",
      eqv && 190 <= na <= 310 && 190 <= nmm <= 310 && 30 <= nb <= 100)
    t("rows: action row o == S952Core.draw_row_from(S96-0:mut_act_row) in 1..5 ($(join(os, "/"))); memory row r == 6 + u % 4 in 6..9 ($(join(rs, "/"))); others unchanged",
      alg && rows_ok && all(>(0), os) && all(>(0), rs))
    u4 = [Int(SC.derive_u32("S96-0:mut_mem_row", GS_SEED, 1, 2, k) % 4) for k in 1:4000]
    t("U4: 2^32 % 4 == 0 (no rejection needed); 4000 draws per value $(join([count(==(v), u4) for v in 0:3], "/")) (in [900, 1100])",
      UInt64(2)^32 % 4 == 0 && all(900 <= count(==(v), u4) <= 1100 for v in 0:3))
    # hand recomputation of one forced child (both rows)
    Wc, i = mutate_lin90_s96(W90_ZERO, GS_SEED, 2, 3, 4; force_act = true, force_mem = true)
    ihd(tag, r, j) = sum(S952Core.draw_u33_from(att -> SC.derive_u32(tag, GS_SEED, 2, 3, 4, r, j, m, att))[1] for m in 1:4)
    t("forced child == hand Irwin-Hall (IH_K 4, U33 - 16) on its action row $(i.o) (S96-0:mut_act_val) and memory row $(i.r) (S96-0:mut_mem_val)",
      i.act && i.mem && all(Wc[lin90_idx(i.o, j)] == ihd("S96-0:mut_act_val", i.o, j) for j in 1:10) &&
      all(Wc[lin90_idx(i.r, j)] == ihd("S96-0:mut_mem_val", i.r, j) for j in 1:10) &&
      all(abs(Wc[lin90_idx(r, j)]) <= 64 for r in (i.o, i.r) for j in 1:10))
    cl = true
    for k in 1:30, v in (Int16(1024), Int16(-1024))
        W0c, i0 = mutate_lin90_s96(W90_ZERO, GS_SEED, 3, 2, k; force_act = true, force_mem = true)
        Wc, i1 = mutate_lin90_s96(ntuple(_ -> v, 90), GS_SEED, 3, 2, k; force_act = true, force_mem = true)
        cl &= i0 == i1 && all(-1024 <= x <= 1024 for x in Wc) &&
              all(Wc[lin90_idx(r, j)] == clamp(Int(v) + Int(W0c[lin90_idx(r, j)]), -1024, 1024) for r in (i1.o, i1.r) for j in 1:10)
    end
    t("+-1024 clamp: all-1024 / all-(-1024) parents stay in range, mutated rows == clamp(W + d)", cl)
    fa = all(mutate_lin90_s96(P, GS_SEED, 0, 1, k; force_act = true)[2].act for k in 1:50)
    fm = all(mutate_lin90_s96(P, GS_SEED, 0, 1, k; force_mem = true)[2].mem for k in 1:50)
    t("force_act / force_mem always mutate their part", fa && fm)
    g9 = [ga(k) for k in 1:200]; g3 = [SC.derive_u32("S95-3a:mut_gate", GS_SEED, 0, 1, k) for k in 1:200]
    t("tag independence: S96-0:mut_act_gate vs S96-0:mut_mem_gate vs S95-3a:mut_gate words differ (200 draws); 10 distinct S96-0 tags",
      count(g9 .== [gm(k) for k in 1:200]) == 0 && count(g9 .== g3) == 0 && length(unique(K.TAGS_S96)) == 10 &&
      all(startswith(x, "S96-0:") for x in K.TAGS_S96))
end

function probe_tests(t)
    Q = Rational{BigInt}
    E = (1, 0, 0, 0); Wd = (0, 1, 0, 0); S = (0, 0, 1, 0); Z = (0, 0, 0, 0)
    p1 = probe_mem_history_axes(REF_MEM, [(E, 0)], 1)
    p2 = probe_mem_history_axes(REF_MEM, [(E, 0)], 0)
    p3 = probe_mem_history_axes(REF_MEM, [(S, 1), (Z, 1)], 1)
    p4 = probe_mem_history_axes(REF_MEM, [(E, 0), (Wd, 0)], 1)
    p5 = probe_mem_history_axes(REF_MEM, [((1, 0, 1, 0), 0)], 1)
    say("  hand table REF_MEM: [E] si1 -> y $(p1.x.y) swapX $(p1.x.y_swap); [S, 0] si1 -> y $(p3.y.y) swapY $(p3.y.y_swap); [ES] si1 -> y $(p5.x.y) X $(p5.x.y_swap) Y $(p5.y.y_swap)")
    t("E_mem' hand: REF_MEM [E] si 1: y (1,0), swapX (-1,0): x flip 1 dir +1 equiv 1, y-axis excluded (bias 0)",
      p1.bias == (1, 0) && p1.x == (included = true, flip = 1, dir = 1, equiv = 1, y = (1, 0), y_swap = (-1, 0)) && !p1.y.included)
    t("E_mem' hand: REF_MEM [E] si 0 -> y = y_swap = (0,0): flip 0 dir 0 (equivariance trivially 1)",
      p2.x == (included = true, flip = 0, dir = 0, equiv = 1, y = (0, 0), y_swap = (0, 0)))
    t("E_mem' hand: REF_MEM [S, 0] si 1 (h held through the zero head) -> y (0,1), swapY (0,-1): y flip 1 dir +1 equiv 1; x excluded",
      p3.y == (included = true, flip = 1, dir = 1, equiv = 1, y = (0, 1), y_swap = (0, -1)) && !p3.x.included)
    t("E_mem' hand: symmetric history [E, W] -> both axes excluded; [E+S] -> y (1,1), X (-1,1), Y (1,-1): both flip 1 dir +1 equiv 1",
      !p4.x.included && !p4.y.included && p4.bias == (0, 0) &&
      p5.x == (included = true, flip = 1, dir = 1, equiv = 1, y = (1, 1), y_swap = (-1, 1)) &&
      p5.y == (included = true, flip = 1, dir = 1, equiv = 1, y = (1, 1), y_swap = (1, -1)))
    anti = collect(REF_MEM)
    for d in 1:4; opp = isodd(d) ? d + 1 : d - 1; anti[lin90_idx(d, 6 + d)] = 0; anti[lin90_idx(d, 6 + opp)] = 128; end
    WA = Tuple(anti)::K.Lin90
    pa = probe_mem_history_axes(WA, [(E, 0)], 1)
    t("E_mem' hand: anti-memory W (reads the opposite state bit) [E] si 1 -> y (-1,0), swapX (1,0): flip 1 dir -1 equiv 1",
      pa.x == (included = true, flip = 1, dir = -1, equiv = 1, y = (-1, 0), y_swap = (1, 0)))
    hists = [([(E, 0)], 1), ([(S, 1), (Z, 1)], 1), ([((1, 0, 1, 0), 0)], 1), ([(Wd, 1), (Wd, 0), (S, 0)], 1)]
    rz = all(begin
                 p = probe_mem_history_axes(W, h, si; mem_mode = mm)
                 p.x.flip == 0 && p.y.flip == 0 && p.x.dir == 0 && p.y.dir == 0
             end for (W, mm) in ((REF_MEM, :reset), (WA, :reset), (W90_ZERO, :live), (make_fixed_dark_nomem(:E), :live)) for (h, si) in hists)
    pe = probe_mem_history_axes(make_fixed_dark_nomem(:E), [(E, 0)], 1)
    t("E_mem' hand: MEM_RESET (REF_MEM, anti) / W90_ZERO / FIXED_DARK :E -> flip 0, dir 0 on 4 histories; fixed :E y (1,0) not equivariant",
      rz && pe.x.y == (1, 0) && pe.x.equiv == 0)
    t("E_mem' refusals: 41-step history, mem_mode :yoked, s_intero 2 -> PROBE",
      caught(() -> probe_mem_history_axes(REF_MEM, [(E, 0) for _ in 1:41], 1), "PROBE") &&
      caught(() -> probe_mem_history_axes(REF_MEM, [(E, 0)], 1; mem_mode = :yoked), "PROBE") &&
      caught(() -> probe_mem_history_axes(REF_MEM, [(E, 0)], 2), "PROBE"))
    a = aggregate_mem_probe([(4, 2, 1, 3), (0, 0, 0, 0), (6, 6, -3, 6)]); a0 = aggregate_mem_probe(NTuple{4,Int}[])
    t("aggregate_mem_probe: [(4,2,1,3), (0,0,0,0), (6,6,-3,6)] -> n 10, flip 4/5, delta -1/5, equiv 9/10 (Rational{BigInt}); empty -> nothing; malformed -> PROBE",
      a.n == 10 && a.flip_q == Q(4, 5) && a.delta_q == Q(-1, 5) && a.equiv_q == Q(9, 10) && a.flip_q isa Q &&
      a0.n == 0 && a0.flip_q === nothing && caught(() -> aggregate_mem_probe([(2, 3, 0, 0)]), "PROBE") &&
      caught(() -> aggregate_mem_probe([(3, 1, 2, 0)]), "PROBE"))
end

# Replays the in-place engine up to the head of step s_target and returns a copy of the World at that head (tamper tests).
function world_at_head(buf, c, s_target)
    s_target >= 1 || error("world_at_head: step 0 not supported")
    w0 = Ref{Any}(nothing)
    run_case(buf, c; obs = (s, w, args...) -> (s == s_target - 1 && (w0[] = deepcopy(w)); nothing))
    return w0[]
end
# The step pipeline of the engine up to (and including) step!, on a copy of the World at the head of step s.
function head_and_step!(w, c, s, h_in)
    W = c[2]; occluded = get(c[6], :occluded, true); env = c[7]
    cx, cy = SC.torus_centroid(w); raw = SC.vision(w.A, cx, cy)
    vo = (c[4] === :off || (occluded && light_at(s) == 0)) ? (0, 0, 0, 0) : raw
    ctl, _ = eval_lin90(W, (vo..., SC.intero(w)), h_in)
    SC.step!(w, [(i, SC.PATCH_AMT) for i in env.sites[s+1]], SC.NOCTL)
    return ctl_to_vel(ctl)
end

# ================================================================ --mode gs
function gs_inplace()
    say("== S96-0 GS-INPLACE (synthetic seed $GS_SEED only), threads = $(Threads.nthreads()), julia $(VERSION)")
    say("phenomenal_claim = not_certified")
    chk = Pair{String,Bool}[]
    t(name, ok) = (push!(chk, name => ok); say(@sprintf("  %-140s %s", name, ok ? "PASS" : "FAIL")))

    say("-- 1. 14 unchanged files + 2 new contracts, 21 existing freezes, dev_predictions.toml, Lean, tamper tests")
    contract_tests(t)
    say("-- 2. the occlusion schedule and the phase-preserving self-yoked map")
    light_yoked_tests(t)
    say("-- 3. CONT_LIN30_H4 (Lin90): REF_MEM 512-entry table, memoryless baselines, evaluator agreement")
    lin90_tests(t)
    say("-- 4. mutate_lin90_s96 (independent action / memory 1-row, p = 1/4 each)")
    mutation_tests(t)
    say("-- 5. E_mem' history-swap probe (hand table, MEM_RESET exact 0)")
    probe_tests(t)

    say("-- 6. donor environment (tag S96-0:donor_patch_dir)")
    seed = guard_seed(GS_SEED, :gs)
    hand(seed, g) = begin
        d = zeros(Int, 4); d[1] = Int(SC.derive_u32("S96-0:donor_patch_dir", seed, g, 0) % 4) + 1
        for k in 1:3; r = [x for x in 1:4 if x != d[k]]; d[k+1] = r[Int(SC.derive_u32("S96-0:donor_patch_dir", seed, g, k) % 3) + 1]; end
        Tuple(d)
    end
    nd = count(g -> donor_patch_dirs_s96(seed, g) != SC.patch_dirs(seed, g), 0:64)
    t("donor_patch_dirs_s96 == hand recomputation (g 0..64), differs from main env in $nd / 65 and from S95-3a donor words; env built from it",
      all(donor_patch_dirs_s96(seed, g) == hand(seed, g) for g in 0:64) && nd >= 2 &&
      all(SC.derive_u32("S96-0:donor_patch_dir", seed, g, 0) != SC.derive_u32("S95-3a:donor_patch_dir", seed, g, 0) for g in 0:64) &&
      make_donor_env_p22_s96(seed, 0).centers == C3.patch_centers_p22(donor_patch_dirs_s96(seed, 0)))

    say("-- 7. in-place vs deepcopy reference on seed $seed (all steps, World, move / spore records, h_in / h_next / raw vision)")
    env = make_env_p22(seed, 0)
    say("  env (P22): d = $(join(SC.DIR_NAMES[d] for d in env.dirs)); donor env d = $(join(SC.DIR_NAMES[d] for d in donor_patch_dirs_s96(seed, 0)))")
    buf = P22Buf()
    dn_i = build_self_mem_donor_s96(seed, 0, REF_MEM, C8; buf = buf); dn_r = build_self_mem_donor_s96(seed, 0, REF_MEM, C8)
    dz_i = build_self_mem_donor_s96(seed, 0, W90_ZERO, C8; buf = buf); dz_r = build_self_mem_donor_s96(seed, 0, W90_ZERO, C8)
    for (n, a, b) in (("SELF_MEM_DONOR (REF_MEM, C8)", dn_i, dn_r), ("SELF_MEM_DONOR (W90_ZERO, C8)", dz_i, dz_r))
        say(@sprintf("  %-30s restarts %d heads %4d spores %3d moves %3d  in-place == ref %s", n, a.restarts, length(a.h_rec),
                     nspores(a.res), a.res.ms.moves, a.h_rec == b.h_rec && result_eq(a.res, b.res)))
    end
    rs_chain = all(s -> dn_i.res.h_in[s+1] == (s == 0 ? K.H0 : dn_i.res.h_cur[s]), 0:999) || dn_i.restarts > 0
    t("2 self-memory donors in-place == deepcopy (1000 heads); donor h_rec == its h_in; h_in[s] == h_next[s-1] (no restart) or restarts > 0",
      dn_i.h_rec == dn_r.h_rec && result_eq(dn_i.res, dn_r.res) && dz_i.h_rec == dz_r.h_rec && result_eq(dz_i.res, dz_r.res) &&
      dn_i.h_rec == dn_i.res.h_in && rs_chain && all(==(K.H0), dz_i.h_rec))
    hy = shifted_h_self(dn_i.h_rec, seed, 0, 1); ky = yoked_mem_k(seed, 0, 1)
    say("  MEM_YOKED_SELF: k = $ky, donor restarts $(dn_i.restarts), distinct h states fed $(length(unique(hy)))")
    Wm, im = mutate_lin90_s96(REF_MEM, seed, 0, 1, 1; force_act = true, force_mem = true)
    say("  MUT1_C8: mutate_lin90_s96(REF_MEM, $seed, 0, 1, 1; force both) rows $(im.o), $(im.r)")
    tab = Dict(
        "REF_MEM_C8" => ("REF_MEM_C8", REF_MEM, C8, :live, :live, (;), env),
        "W_ZERO_C8" => ("W_ZERO_C8", W90_ZERO, C8, :live, :live, (;), env),
        "W_ZERO_C6" => ("W_ZERO_C6", W90_ZERO, C6, :live, :live, (;), env),
        "MEM_RESET_C8" => ("MEM_RESET_C8", REF_MEM, C8, :live, :reset, (;), env),
        "MEM_YOKED_SELF_C8" => ("MEM_YOKED_SELF_C8", REF_MEM, C8, :live, :yoked, (; h_yoked = hy), env),
        "OFF_C8" => ("OFF_C8", REF_MEM, C8, :off, :live, (;), env),
        "NOCTL_C4" => ("NOCTL_C4", W90_ZERO, C4, :live, :live, (;), env),
        "NOMASK_MEM_C8" => ("NOMASK_MEM_C8", REF_MEM, C8, :live, :live, (; occluded = false), env),
        "NOMASK_REF_C6" => ("NOMASK_REF_C6", W_REF90, C6, :live, :live, (; occluded = false), env),
        "FIXED_DARK_E_C6" => ("FIXED_DARK_E_C6", make_fixed_dark_nomem(:E), C6, :live, :live, (;), env),
        "FIXED_DARK_BRAKE_C6" => ("FIXED_DARK_BRAKE_C6", make_fixed_dark_nomem(:brake), C6, :live, :live, (;), env),
        "MUT1_C8" => ("MUT1_C8", Wm, C8, :live, :live, (;), env))
    names = ["REF_MEM_C8", "W_ZERO_C8", "W_ZERO_C6", "MEM_RESET_C8", "MEM_YOKED_SELF_C8", "OFF_C8", "NOCTL_C4", "NOMASK_MEM_C8",
             "NOMASK_REF_C6", "FIXED_DARK_E_C6", "FIXED_DARK_BRAKE_C6", "MUT1_C8"]
    res = Dict{String,Any}()
    for n in names
        r = bit_eq_check(buf, tab[n]); res[n] = r
        p = r.ref; ms = p.ms
        say(@sprintf("  %-20s steps %4d spores %3d track %4d moves %3d cmd %3d coll %2d en %3d port %d  bit_eq %s%s",
                     n, p.ep.steps, nspores(p), p.ep.metrics.track, ms.moves, ms.cmd, ms.blocked_collision, ms.blocked_energy,
                     ms.blocked_port, r.eq, r.eq ? "" : "  (first mismatch at step $(r.first_bad), $(r.bad) steps)"))
    end
    nsettle = sum(nspores(res[n].ref) for n in names) + nspores(dn_i.res) + nspores(dz_i.res)
    nmoves = sum(res[n].ref.ms.moves for n in names) + dn_i.res.ms.moves + dz_i.res.ms.moves
    t("bit_eq: 12 conditions, in-place == deepcopy on every step ($nsettle spore / $nmoves move 2400-bit settlements incl. donors)",
      all(res[n].eq for n in names))

    say("-- semantics on the trajectories")
    rm = res["REF_MEM_C8"].ref; n = rm.ep.steps
    t("occlusion: vis_obs == 0 on every dark head, == raw vision on every light head (REF_MEM_C8, MUT1_C8); NOMASK vis_obs == raw; OFF all 0",
      all(r -> all(s -> r.vis_obs[s+1] == (light_at(s) == 0 ? K.H0 : r.ep.vis_rec[s+1]), 0:r.ep.steps-1),
          (rm, res["MUT1_C8"].ref)) &&
      res["NOMASK_MEM_C8"].ref.vis_obs == res["NOMASK_MEM_C8"].ref.ep.vis_rec && all(==(K.H0), res["OFF_C8"].ref.vis_obs))
    ndi = count(s -> light_at(s) == 0 && rm.intero[s+1] == 1, 0:n-1)
    say("  REF_MEM_C8: dark heads with s_intero = 1: $ndi / $(count(s -> light_at(s) == 0, 0:n-1)); dark heads with a non-zero command: $(count(s -> light_at(s) == 0 && rm.vel_cmd[s+1] != (0, 0), 0:n-1))")
    t("s_intero is never masked (dark heads with s_intero = 1 exist: $ndi) and equals the engine-independent ref_intero (bit_eq)", ndi >= 1)
    okc = all(begin
                  r = res[nm].ref; W = tab[nm][2]
                  all(s -> (r.ctl[s+1], r.h_cur[s+1]) == eval_lin90(W, (r.vis_obs[s+1]..., r.intero[s+1]), r.h_in[s+1]) &&
                           r.vel_cmd[s+1] == ctl_to_vel(r.ctl[s+1]), 0:r.ep.steps-1)
              end for nm in names)
    t("every head: (ctl, h_next) == eval_lin90(W, (vis_obs, s_intero), h_in) and vel_cmd == ctl_to_vel(ctl) (12 conditions)", okc)
    t("memory modes: live h_in[s] == h_next[s-1] (h_0 = 0); MEM_RESET h_in all 0; MEM_YOKED_SELF h_in[s] == h_yoked[s] (== donor h_in[src(s)])",
      all(s -> rm.h_in[s+1] == (s == 0 ? K.H0 : rm.h_cur[s]), 0:n-1) && all(==(K.H0), res["MEM_RESET_C8"].ref.h_in) &&
      (ry = res["MEM_YOKED_SELF_C8"].ref; all(s -> ry.h_in[s+1] == hy[s+1] == dn_i.h_rec[yoked_mem_src_idx(s, ky)+1], 0:ry.ep.steps-1)))
    t("REF_MEM on its trajectory: vis_obs != 0 -> ctl_1..4 == vis_obs; vis_obs == 0 & s_intero 1 -> ctl_1..4 == h_in; else (0,0,0,0); h_next per table",
      all(s -> begin
              v = rm.vis_obs[s+1]; c = rm.ctl[s+1]
              (c[1], c[2], c[3], c[4]) == (v != K.H0 ? v : rm.intero[s+1] == 1 ? rm.h_in[s+1] : K.H0) && c[5] == 0 &&
              rm.h_cur[s+1] == (v != K.H0 ? v : rm.h_in[s+1])
          end, 0:n-1))
    t("W_ZERO_C8 / W_ZERO_C6 / NOCTL_C4 / OFF_C8 never move (0 moves); FIXED_DARK_E_C6 commands (1,0) on every dark head",
      all(res[x].ref.ms.moves == 0 for x in ("W_ZERO_C8", "W_ZERO_C6", "NOCTL_C4")) && res["OFF_C8"].ref.ms.moves == 0 &&
      (rf = res["FIXED_DARK_E_C6"].ref; all(s -> rf.vis_obs[s+1] != K.H0 || rf.vel_cmd[s+1] == (1, 0), 0:rf.ep.steps-1)))
    s3 = run_p22_episode!(buf, env, "S953_REF_C6", W_REF_TRACK_P22, C6, :live, :off); q = res["NOMASK_REF_C6"].ref
    t("the memory engine with embed(W_REF_TRACK_P22), n_cost 6, unmasked == the frozen S953Core.run_p22_episode! (spores, digest, vis, vel, moves)",
      q.ep.final_digest == s3.pr.ep.final_digest && length(q.ep.spores) == length(s3.pr.ep.spores) &&
      all(SC.same_rec(x, y) for (x, y) in zip(q.ep.spores, s3.pr.ep.spores)) && q.ep.vis_rec == s3.pr.ep.vis_rec &&
      q.vel_cmd == s3.vel_cmd && fields_eq(q.ms, s3.ms) && q.ep.max_cons_err === s3.pr.ep.max_cons_err)
    segs = K.probe_segments(rm)
    pl = K.probe_mem_run(REF_MEM, rm); pr0 = K.probe_mem_run(REF_MEM, res["MEM_RESET_C8"].ref; mem_mode = :reset)
    say("  E_mem' on trajectories: REF_MEM live x $(pl.x) y $(pl.y); MEM_RESET x $(pr0.x) y $(pr0.y)  (n, nflip, dsum, nequiv)")
    t("E_mem' segments: $(length(segs)) dark windows reached, 40 light heads each; MEM_RESET on its trajectory flip 0 dsum 0 exactly",
      length(segs) == count(s0 -> light_at(s0) == 0 && light_at(s0 - 1) == 1, 1:n-1) && all(length(x[2]) == 40 for x in segs) &&
      pr0.x[2] == 0 && pr0.x[3] == 0 && pr0.y[2] == 0 && pr0.y[3] == 0)
    dl = dark_move_intero_log(rm, env)
    say("  dark-window patch moves (REF_MEM_C8, first 6): ", join(["s $(x.s) si $(x.intero) hungry+$(x.hungry_after) recontact+$(x.recontact_after)" for x in dl[1:min(6, end)]], "; "))
    t("dark_move_intero_log: one entry per dark head with a patch move ($(length(dl))), latencies within the dark window",
      length(dl) == count(s -> light_at(s) == 0 && env.centers[s+1] != env.centers[s], 1:n-1) &&
      all(x -> -1 <= x.hungry_after < 80 && -1 <= x.recontact_after < 80, dl))

    say("-- arm order reversal on one shared buffer")
    shb = P22Buf()
    dig(order) = Dict(x => step_digest(obs -> run_case(shb, tab[x]; obs = obs)) for x in order)
    dfwd = dig(names); drev = dig(reverse(names))
    t("arm order reversal: 12 runs forward vs reverse on one buffer, step digests identical", all(dfwd[x] == drev[x] for x in names))

    say("-- negative controls")
    cref = tab["REF_MEM_C8"]
    sn = deepcopy(res["REF_MEM_C8"].snaps); j = cld(length(sn), 2)
    sn[j][3][findfirst(!=(0x00), sn[j][4])] = nextfloat(sn[j][3][findfirst(!=(0x00), sn[j][4])])
    cc = compare_inplace(buf, cref, sn)
    t("NC: one ulp of B in the reference at step $(sn[j][1]) found at exactly that step", cc.bad == 1 && cc.first_bad == sn[j][1])
    sn = deepcopy(res["REF_MEM_C8"].snaps); jh = findfirst(x -> x[1] > 100, sn)
    hs = sn[jh][11]; sn[jh] = (sn[jh][1:10]..., ((1 - hs[1][1], hs[1][2], hs[1][3], hs[1][4]), hs[2], hs[3]))
    cc = compare_inplace(buf, cref, sn)
    t("NC: one h_in bit flipped in the reference record at step $(sn[jh][1]) found at that step", cc.bad == 1 && cc.first_bad == sn[jh][1])
    # 2400-bit move and spore settlement tamper on the real trajectory
    sm = findfirst(s -> s >= 1 && res["REF_MEM_C8"].snaps[s+1][10].status === :moved && length(res["REF_MEM_C8"].snaps[s+1][10].comp) >= 2, 0:n-1) - 1
    wm = world_at_head(buf, cref, sm); w1 = deepcopy(wm)
    v = head_and_step!(w1, cref, sm, rm.h_in[sm+1])
    mv_ok = C3.move_main_comp_conserved!(deepcopy(w1), v[1], v[2])
    t1 = caught(() -> C3.move_main_comp_conserved!(deepcopy(w1), v[1], v[2]; tamper_fn = (w, u, comp) -> (w.B[findfirst(!=(0x00), w.C)] += 1 / 256)), "MOVE-")
    t2 = caught(() -> C3.move_main_comp_conserved!(deepcopy(w1), v[1], v[2]; tamper_fn = (w, u, comp) -> (w.port.reservoir += 1 / 256)), "MOVE-")
    t3 = caught(() -> C3.move_main_comp_conserved!(deepcopy(w1), v[1], v[2]; tamper_fn = (w, u, comp) -> (w.A[1] = nextfloat(w.A[1]))), "MOVE-")
    t("NC: the replayed move at step $sm == the recorded one; tampered B (+1/256) / port / one ulp of A after the move -> MOVE- (2400-bit gate)",
      same_move(mv_ok, res["REF_MEM_C8"].snaps[sm+1][10]) && t1 && t2 && t3)
    ss = findfirst(s -> s >= 1 && res["REF_MEM_C8"].snaps[s+1][9] !== nothing, 0:n-1) - 1
    w2 = deepcopy(world_at_head(buf, cref, ss))
    v = head_and_step!(w2, cref, ss, rm.h_in[ss+1])
    C3.move_main_comp_conserved!(w2, v[1], v[2]); SC.kc_upkeep!(w2, C8)
    b2 = P22Buf(); pre_port = (w2.port.reservoir, w2.port.outflow, w2.port.inflow)
    rec, dfr = SC.try_spore!(b2, w2, C8, ss)
    ok_rec = rec !== nothing && !dfr && SC.same_rec(rec, res["REF_MEM_C8"].snaps[ss+1][9])
    vs(r, w) = SC.verify_settlement(b2.preA, b2.preB, b2.preC, pre_port, w, r, C8)
    badB = SC.SporeRec(rec.step, rec.S, rec.cell_rel, (nextfloat(rec.cell_B[1]), rec.cell_B[2], rec.cell_B[3]), rec.billed, rec.charged)
    badC = SC.SporeRec(rec.step, rec.S, rec.cell_rel, rec.cell_B, rec.billed, rec.charged + 1 / 256)
    w3 = deepcopy(w2); w3.B[findfirst(!=(0x00), w3.C)] += 1 / 256
    t("NC: the replayed spore at step $ss == the recorded one, its settlement verifies; tampered cell_B / charge / World -> SETTLE- (2400-bit gate)",
      ok_rec && (vs(rec, w2); true) && caught(() -> vs(badB, w2), "SETTLE-") && caught(() -> vs(badC, w2), "SETTLE-") &&
      caught(() -> vs(rec, w3), "SETTLE-"))
    t("NC: engine argument refusals (h_yoked without :yoked, :yoked without h_yoked, 999-step h_yoked, mem :yoked donor, vision :yoked)",
      caught(() -> run_p22_mem_episode!(buf, env, "x", REF_MEM, C8, :live, :live; h_yoked = hy), "ENGINE") &&
      caught(() -> run_p22_mem_episode!(buf, env, "x", REF_MEM, C8, :live, :yoked), "ENGINE") &&
      caught(() -> run_p22_mem_episode!(buf, env, "x", REF_MEM, C8, :live, :yoked; h_yoked = hy[1:999]), "ENGINE") &&
      caught(() -> run_p22_mem_episode!(buf, env, "x", REF_MEM, C8, :live, :reset; donor = true), "ENGINE") &&
      caught(() -> run_p22_mem_episode!(buf, env, "x", REF_MEM, C8, :yoked, :live), "ENGINE"))
    gs_refused = [960001, 960016, 960024, 969005, 969008, 969998, 957001, 956001, 959605, 959988, 959987, 959999, 1600, 2899, 969001, 969004]
    t("NC: seed guard refuses eval / margin / reserve / earlier / main-series seeds and dev seeds in gs mode; GS / eval / reserve seeds in dev mode",
      all(s -> caught(() -> guard_seed(s, :gs), "SEED-GUARD"), gs_refused) &&
      all(s -> caught(() -> guard_seed(s, :dev), "SEED-GUARD"), [960001, 969005, 969998, GS_SEED, 957001, 969009]) &&
      guard_seed(GS_SEED, :gs) == GS_SEED && all(s -> guard_seed(s, :dev) == s, DEV_SEEDS))
    maxerr = max(maximum(res[x].ref.ep.max_cons_err for x in names), dn_i.res.ep.max_cons_err, dz_i.res.ep.max_cons_err)
    say(@sprintf("max conservation error %.3e (< 1e-9)", maxerr))
    t("conservation: max |total + exported - total0| < 1e-9 over all runs", maxerr < 1e-9)
    nfail = count(x -> !last(x), chk)
    pass = nfail == 0
    say("checks: $(length(chk)) total, $(length(chk) - nfail) PASS, $nfail FAIL")
    say("GS-INPLACE: ", pass ? "PASS" : "FAIL")
    return (pass = pass, nsettle = nsettle, maxerr = maxerr)
end

# ================================================================ --mode dev (once, after the freeze)
function verify_freeze()
    isfile(FREEZE) || error("FREEZE: $FREEZE missing")
    lines = filter(l -> !isempty(strip(l)) && !startswith(strip(l), "#"), readlines(FREEZE))
    length(lines) == 6 || error("FREEZE: $(length(lines)) lines, expected exactly 6")
    seen = Dict{String,String}()
    for l in lines
        m = match(r"^([0-9a-f]{64})  (\S+)$", l); m === nothing && error("FREEZE: malformed line $(repr(l))")
        p = joinpath(LAB, m[2]); isfile(p) || error("FREEZE: $(m[2]) missing")
        sha_file(p) == m[1] || error("FREEZE: sha256 of $(m[2]) differs from the frozen $(m[1])")
        say("FREEZE OK  $(m[2])"); seen[m[2]] = m[1]
    end
    sort(collect(keys(seen))) == sort(FREEZE_REQUIRED) || error("FREEZE: the 6 frozen paths differ from $(FREEZE_REQUIRED)")
    fz = verify_existing_freezes!()
    say("FREEZE OK  $(fz.files) existing freeze files, $(fz.entries) entries (+ freeze-s96-0-dev.txt 6/6 = 22 files)")
    return seen
end

# Runs f(buf, j) for j in 1:n in parallel tasks with a fresh P22Buf each; results in slot order.
function run_par(f, n::Int)
    tasks = [Threads.@spawn f(P22Buf(), j) for j in 1:n]
    return [fetch(x) for x in tasks]
end

struct BankEntry
    g::Int
    slot::Int
    seq::Int
    W::K.Lin90
end
function pick_bank(bank::Vector{BankEntry}, n::Int, tagf)
    rem = sort(bank; by = e -> (e.g, e.slot, e.seq)); out = BankEntry[]
    for slot in 1:min(n, length(rem))
        k = Int(tagf(slot) % UInt32(length(rem))) + 1
        push!(out, rem[k]); deleteat!(rem, k)
    end
    return out
end
mem_struct(W) = any(W[lin90_idx(r, j)] != 0 for r in 6:9 for j in 1:10) && any(W[lin90_idx(o, j)] != 0 for o in 1:5 for j in 7:10)
function d3_lineage(seed::Int)
    bank = BankEntry[]; paid = Int[]; maxerr = 0.0
    for g in 0:G_DEV-1
        env = make_env_p22(guard_seed(seed, :dev), g)
        Ws = g == 0 ? [W90_ZERO for _ in 1:N_POP] : [e.W for e in pick_bank(bank, N_POP, sl -> SC.derive_u32("S96-0:pick", seed, g, sl))]
        if isempty(Ws)
            push!(paid, 0); continue
        end
        rs = run_par((b, j) -> run_p22_mem_episode!(b, env, "P22_MEM_LIVE_MUT", Ws[j], C8, :live, :live), length(Ws))
        nb = BankEntry[]
        for (slot, r) in enumerate(rs)
            maxerr = max(maxerr, r.ep.max_cons_err)
            for q in 1:nspores(r)
                push!(nb, BankEntry(g, slot, q, mutate_lin90_s96(Ws[slot], seed, g, slot, q)[1]))
            end
        end
        push!(paid, sum(nspores, rs)); bank = nb
    end
    picks = pick_bank(bank, N_REEVAL, sl -> SC.derive_u32("S96-0:reeval_pick", seed, G_DEV, sl))
    env = make_env_p22(seed, G_DEV)
    Ws = [e.W for e in picks]
    live = run_par((b, j) -> run_p22_mem_episode!(b, env, "MEM_LIVE", Ws[j], C8, :live, :live), length(Ws))
    rst = run_par((b, j) -> run_p22_mem_episode!(b, env, "MEM_RESET", Ws[j], C8, :live, :reset), length(Ws))
    maxerr = max(maxerr, maximum((r.ep.max_cons_err for r in [live; rst]); init = 0.0))
    s_live = sum(nspores, live; init = 0); s_reset = sum(nspores, rst; init = 0)
    n_struct = count(mem_struct, Ws)
    pl = [K.probe_mem_run(Ws[j], live[j]) for j in eachindex(Ws)]
    pz = [K.probe_mem_run(Ws[j], rst[j]; mem_mode = :reset) for j in eachindex(Ws)]
    return (paid = paid, n_reeval = length(Ws), s_live = s_live, s_reset = s_reset, n_struct = n_struct,
            pass = n_struct >= 1 && s_live > s_reset, ex = aggregate_mem_probe([p.x for p in pl]), ey = aggregate_mem_probe([p.y for p in pl]),
            zx = aggregate_mem_probe([p.x for p in pz]), zy = aggregate_mem_probe([p.y for p in pz]), maxerr = maxerr)
end
qs(x) = x === nothing ? "n/a" : string(numerator(x), "/", denominator(x))

function run_dev()
    isfile(DEV_OUT) && error("DEV-ONCE: $DEV_OUT exists; the dev seeds are run once only")
    say("== S96-0 dev (P22-OCCLUDE x CONT_LIN30_H4 n_cost 8), seeds $(DEV_SEEDS), threads = $(Threads.nthreads()), julia $(VERSION)")
    say("phenomenal_claim = not_certified")
    gates = Dict("D0" => false, "D1" => false, "D2" => false, "D3" => false)
    try
        verify_freeze()
        verify_contracts!()
        pr = config_from_toml()
        lean_check()
        gs = gs_inplace()
        gs.pass || error("GS-INPLACE failed")
        G = pr["gates"]
        maxerr = 0.0
        for s in DEV_SEEDS; guard_seed(s, :dev); end
        gates["D0"] = true
        say("== D1 / D2 (one episode per condition on make_env_p22(seed, 0); S = spores paid)")
        fixed = ["FIXED_DARK_$(uppercase(string(m)))_C6" for m in K.FIXED_DARK_MODES]
        intd = ["INTERO_DARK_$(d)_C6" for d in K.INTERO_DARK_DIRS]
        conds = ["REF_MEM_C8", "MEM_RESET_C8", "MEM_YOKED_SELF_C8", "NOCTL_C4", "OFF_C8", "W_ZERO_C8", "W_ZERO_C6", fixed..., intd...,
                 "NOMASK_MEM_C8", "NOMASK_REF_C6"]
        S = Dict{Tuple{Int,String},Int}(); logs = Dict{Int,Any}()
        for seed in DEV_SEEDS
            env = make_env_p22(guard_seed(seed, :dev), 0)
            dn = build_self_mem_donor_s96(seed, 0, REF_MEM, C8; buf = P22Buf())
            hy = shifted_h_self(dn.h_rec, seed, 0, 1)
            spec = Dict(
                "REF_MEM_C8" => (REF_MEM, C8, :live, :live, (;)), "MEM_RESET_C8" => (REF_MEM, C8, :live, :reset, (;)),
                "MEM_YOKED_SELF_C8" => (REF_MEM, C8, :live, :yoked, (; h_yoked = hy)), "NOCTL_C4" => (W90_ZERO, C4, :live, :live, (;)),
                "OFF_C8" => (REF_MEM, C8, :off, :live, (;)), "W_ZERO_C8" => (W90_ZERO, C8, :live, :live, (;)),
                "W_ZERO_C6" => (W90_ZERO, C6, :live, :live, (;)),
                "NOMASK_MEM_C8" => (REF_MEM, C8, :live, :live, (; occluded = false)),
                "NOMASK_REF_C6" => (W_REF90, C6, :live, :live, (; occluded = false)))
            for (m, nm) in zip(K.FIXED_DARK_MODES, fixed); spec[nm] = (make_fixed_dark_nomem(m), C6, :live, :live, (;)); end
            for (d, nm) in zip(K.INTERO_DARK_DIRS, intd); spec[nm] = (make_intero_dark_nomem(d), C6, :live, :live, (;)); end
            rs = run_par((b, j) -> (c = spec[conds[j]]; run_p22_mem_episode!(b, env, conds[j], c[1], c[2], c[3], c[4]; c[5]...)), length(conds))
            for (j, nm) in enumerate(conds); S[(seed, nm)] = nspores(rs[j]); maxerr = max(maxerr, rs[j].ep.max_cons_err); end
            maxerr = max(maxerr, dn.res.ep.max_cons_err)
            logs[seed] = (dl = dark_move_intero_log(rs[1], env), restarts = dn.restarts, k = yoked_mem_k(seed, 0, 1), ref = rs[1])
        end
        say(@sprintf("  %-22s %s  %s", "condition", join([@sprintf("%7d", s) for s in DEV_SEEDS]), "    sum"))
        for nm in conds
            say(@sprintf("  %-22s %s  %7d", nm, join([@sprintf("%7d", S[(s, nm)]) for s in DEV_SEEDS]), sum(S[(s, nm)] for s in DEV_SEEDS)))
        end
        sumc(nm) = sum(S[(s, nm)] for s in DEV_SEEDS)
        wins(a, b) = count(s -> S[(s, a)] > S[(s, b)], DEV_SEEDS)
        # D1
        d1 = all(S[(s, "W_ZERO_C8")] >= 1 && S[(s, "W_ZERO_C6")] >= 1 for s in DEV_SEEDS)
        say("D1: W_ZERO_C8 non-empty $(count(s -> S[(s, "W_ZERO_C8")] >= 1, DEV_SEEDS))/4, W_ZERO_C6 non-empty $(count(s -> S[(s, "W_ZERO_C6")] >= 1, DEV_SEEDS))/4 -> ", d1 ? "PASS" : "FAIL")
        gates["D1"] = d1
        # D2
        Hn = G["mem_headroom_num"]; Hd = G["mem_headroom_den"]; Wn = G["min_seed_wins"]
        smem = sumc("REF_MEM_C8")
        best = fixed[argmax([sumc(f) for f in fixed])]
        sref_a = sumc(best); wa = wins("REF_MEM_C8", best)
        perseed = Dict(s => maximum(S[(s, f)] for f in fixed) for s in DEV_SEEDS)
        sref_b = sum(perseed[s] for s in DEV_SEEDS); wb = count(s -> S[(s, "REF_MEM_C8")] > perseed[s], DEV_SEEDS)
        d2a = smem > 0 && Hd * smem >= Hn * sref_a && wa >= Wn
        d2b = smem > 0 && Hd * smem >= Hn * sref_b && wb >= Wn
        say("D2.1(a) S_mem $smem vs S_best_sum ($best) $sref_a: $Hd*S_mem = $(Hd * smem) >= $Hn*S_ref = $(Hn * sref_a) $(Hd * smem >= Hn * sref_a); wins $wa/4 -> ", d2a ? "PASS" : "FAIL")
        say("D2.1(b) S_mem $smem vs S_best_per_seed $sref_b ($(join([perseed[s] for s in DEV_SEEDS], "/"))): $(Hd * smem) >= $(Hn * sref_b) $(Hd * smem >= Hn * sref_b); wins $wb/4 -> ", d2b ? "PASS" : "FAIL")
        say("D2 (descriptive) intero-dark memoryless: ", join(["$nm $(sumc(nm))" for nm in intd], ", "))
        d2c = true
        for c in ("MEM_RESET_C8", "MEM_YOKED_SELF_C8", "NOCTL_C4", "OFF_C8")
            w = wins("REF_MEM_C8", c); d2c &= w >= Wn
            say("D2.2 REF_MEM_C8 vs $c: wins $w/4 (sum $smem vs $(sumc(c))) -> ", w >= Wn ? "PASS" : "FAIL")
        end
        nm8 = sumc("NOMASK_MEM_C8"); nr6 = sumc("NOMASK_REF_C6")
        d2d = G["nomask_noninf_den"] * nm8 >= G["nomask_noninf_num"] * nr6
        say("D2.3 unmasked: 10*S_nomask_mem = $(10 * nm8) >= 9*S_nomask_nomem = $(9 * nr6) -> ", d2d ? "PASS" : "FAIL")
        for s in DEV_SEEDS
            L = logs[s]; r = L.ref
            say("  seed $s: donor restarts $(L.restarts), yoked k $(L.k); REF_MEM dark heads with s_intero 1: $(count(t -> light_at(t) == 0 && r.intero[t+1] == 1, 0:r.ep.steps-1))")
            say("    dark patch moves (s, s_intero, hungry+k, recontact+k): ", join(["($(x.s),$(x.intero),$(x.hungry_after),$(x.recontact_after))" for x in L.dl], " "))
        end
        gates["D2"] = d2a && d2b && d2c && d2d
        say("D2 -> ", gates["D2"] ? "PASS" : "FAIL")
        # D3
        say("== D3 (W_0 = 0, G_dev = $G_DEV, N_POP = $N_POP, re-evaluation g = $G_DEV, N_REEVAL = $N_REEVAL, n_cost 8)")
        npass = 0
        for seed in DEV_SEEDS
            L = d3_lineage(seed); maxerr = max(maxerr, L.maxerr); npass += L.pass
            say("  seed $seed: paid per g $(L.paid); reeval n $(L.n_reeval), mem-structured W $(L.n_struct), S(MEM_LIVE) $(L.s_live) vs S(MEM_RESET) $(L.s_reset) -> ", L.pass ? "pass" : "no")
            say("    E_mem' live: x n $(L.ex.n) flip $(qs(L.ex.flip_q)) delta $(qs(L.ex.delta_q)) equiv $(qs(L.ex.equiv_q)); y n $(L.ey.n) flip $(qs(L.ey.flip_q)) delta $(qs(L.ey.delta_q)) equiv $(qs(L.ey.equiv_q)); reset flip x $(qs(L.zx.flip_q)) y $(qs(L.zy.flip_q))")
        end
        gates["D3"] = npass >= G["d3_min_pass_lineages"]
        say("D3: $npass/4 lineages (gate >= $(G["d3_min_pass_lineages"]), predicted >= $(pr["predicted_verdict"]["d3_predicted_min_lineages"])) -> ", gates["D3"] ? "PASS" : "FAIL")
        say(@sprintf("max conservation error over the dev runs %.3e (< 1e-9)", maxerr))
        maxerr < G["max_cons_err"] || (gates["D0"] = false)
    catch e
        say("ERROR: ", sprint(showerror, e))
    end
    failed = [g for g in ("D0", "D1", "D2", "D3") if !gates[g]]
    say("VERDICT: ", isempty(failed) ? "PROCEED_SPEC" : "STOP_REDESIGN [$(join(failed, ", "))]")
    mkpath(OUT_DIR); write(DEV_OUT, String(take!(LOG)))
    return isempty(failed)
end

function main(args)
    mode = length(args) == 2 && args[1] == "--mode" ? args[2] : error("usage: dev_check.jl --mode gs|dev")
    if mode == "gs"
        r = try
            gs_inplace()
        catch e
            say("ERROR: ", sprint(showerror, e)); (pass = false,)
        end
        mkpath(OUT_DIR); write(GS_OUT, String(take!(LOG)))
        exit(r.pass ? 0 : 1)
    elseif mode == "dev"
        exit(run_dev() ? 0 : 1)
    else
        error("usage: dev_check.jl --mode gs|dev")
    end
end
abspath(PROGRAM_FILE) == (@__FILE__) && main(ARGS)
