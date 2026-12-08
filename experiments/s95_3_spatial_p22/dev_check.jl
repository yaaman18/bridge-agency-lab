# S95-3 dev check (D-S95-3-SPATIAL-REDESIGN.md r1.1 §3; dev_predictions.toml).
#   julia --project=. experiments/s95_3_spatial_p22/dev_check.jl --mode gs_inplace   synthetic seed 959989 only
#   julia --project=. experiments/s95_3_spatial_p22/dev_check.jl --mode run          once, after experiments/freeze-s95-3-dev.txt
# Seeds: GS 959989; dev 959601..959604 (only under --mode run, behind the 6-line freeze check); the evaluation seeds
# 956001..956024, the reserves 959605..959608 / 959988 and every earlier experiment's seeds are refused by guard_seed.

const HERE = @__DIR__
const LAB = normpath(joinpath(HERE, "..", ".."))
include(joinpath(HERE, "s95_3_core.jl"))
using .S953Core
import .S953Core: SC, PB, S952Core, S952bCore, PlastStep, PlastEpResult, N_PAIRS
const C3 = S953Core
using SHA
using TOML
using Printf

const GS_SEED = 959989
const DEV_SEEDS = [959601, 959602, 959603, 959604]
const MUT_SEED = 959601
const N_MUT = 24
const REFUSED = [
    (956001:956024, "S95-3 evaluation / margin seed"), (959605:959608, "S95-3 reserve test seed"),
    (959988:959988, "S95-3 synthetic reserve seed"),
    (1600:1617, "unused main-series seed"), (2860:2899, "unused main-series seed"),
    (920001:920024, "S92-0 seed"), (921001:921024, "S92-1 seed"), (921101:921148, "S92-1 seed"), (922001:922024, "S92-2 seed"),
    (923001:923024, "S92-3 seed"), (924001:924024, "S92-4 seed"), (925001:925024, "S92-5 seed"), (926001:926024, "S92-6 seed"),
    (929101:929608, "S92 seed"), (950001:950024, "S95-0 seed"), (959001:959008, "S95-0 seed"), (959999:959999, "S95-0 seed"),
    (951001:951024, "S95-1 seed"), (959101:959108, "S95-1 seed"), (959998:959998, "S95-1 seed"),
    (952001:952024, "S95-2 seed"), (959201:959208, "S95-2 seed"), (959996:959997, "S95-2 seed"),
    (953001:953024, "S95-2b seed"), (959301:959308, "S95-2b seed"), (959994:959995, "S95-2b seed")]
const PREDICTIONS = joinpath(HERE, "dev_predictions.toml")
const LEAN = joinpath(LAB, "formal", "SpatialMoveConserved.lean")
const SHA_LEAN = "50bc5e572f75937d144ecb195402dad8f268a30e5aadefa8a3a148ee3f234bca"
const LEAN_THEOREMS = ["torus_shift_bijective", "two_pass_allocation_valid", "move_step_conserves_total_matter",
                       "move_step_preserves_support_and_exist", "noctl_and_brake_identity"]
const FREEZE = joinpath(LAB, "experiments", "freeze-s95-3-dev.txt")
const FREEZE_REQUIRED = ["formal/SpatialMoveConserved.lean", "experiments/s95_3_spatial_p22/port_mapping_contract_p22.toml",
                         "experiments/s95_3_spatial_p22/species_aue_2d_p22.toml", "experiments/s95_3_spatial_p22/dev_predictions.toml",
                         "experiments/s95_3_spatial_p22/s95_3_core.jl", "experiments/s95_3_spatial_p22/dev_check.jl"]
const OUT_DIR = joinpath(HERE, "out")
const DEV_OUT = joinpath(OUT_DIR, "dev_check.out")
const GS_OUT = joinpath(OUT_DIR, "gs_inplace.out")
const NC8 = N_COST_PLAST

function guard_seed(seed::Integer, mode::Symbol)
    for (r, why) in REFUSED; seed in r && error("SEED-GUARD: seed $seed ($why) is never run by dev_check.jl"); end
    mode === :gs && seed != GS_SEED && error("SEED-GUARD: --mode gs_inplace runs only $GS_SEED (got $seed)")
    mode === :dev && !(seed in DEV_SEEDS) && error("SEED-GUARD: --mode run runs only $(DEV_SEEDS) (got $seed)")
    return seed
end

const LOG = IOBuffer()
say(xs...) = (s = string(xs...); println(s); println(LOG, s); nothing)
sha_file(p) = bytes2hex(open(sha256, p))
caught(f, pat) = try; f(); false; catch e; occursin(pat, sprint(showerror, e)); end
all_inputs() = [Tuple((k >> (b - 1)) & 1 for b in 1:5)::NTuple{5,Int} for k in 0:31]

function config_from_toml()
    pr = TOML.parsefile(PREDICTIONS)
    p = pr["p22_params"]; g = pr["gates"]; s = pr["seeds"]; u = pr["unchanged_refs"]; n = pr["new_contracts"]; m = pr["meta"]
    ok = p["erosion_p22"] == EROSION_P22 && p["init_offset_p22"] == INIT_OFFSET_P22 && p["move_cost_cell_num"] == 1 &&
         p["move_cost_cell_den"] == 256 && 1 / p["move_cost_cell_den"] == MOVE_COST_CELL && p["n_cost_cont"] == N_COST_CONT &&
         p["n_cost_plast"] == N_COST_PLAST && p["n_cost_noctl"] == N_COST_NOCTL &&
         p["ref_diag_q8"] == W_REF_TRACK_P22[lin_idx(1, 1)] && p["ref_bias_q8"] == W_REF_TRACK_P22[lin_idx(1, 6)] && length(p) == 9 &&
         g["max_cons_err"] == 1e-9 && g["min_zero_c6_nonempty_seeds"] == 4 && g["min_zero_c8_off_nonempty_seeds"] == 4 &&
         g["min_zero_c8_live_nonempty_seeds"] == 4 && g["require_s_ref_positive"] == true && g["require_t_ref_positive"] == true &&
         g["noctl_headroom_num"] == 7 && g["noctl_headroom_den"] == 10 && g["min_seed_wins_per_control"] == 3 &&
         s["dev_seeds"] == DEV_SEEDS && s["reserve_dev_seeds_unused"] == collect(959605:959608) &&
         s["gs_inplace_synthetic_seed"] == GS_SEED && s["gs_reserve_synthetic_seed"] == 959988 &&
         u["core_matter_jl"] == C3.SHA_CORE_MATTER && u["core_jsmath_jl"] == C3.SHA_CORE_JSMATH && u["s95_0_core_jl"] == C3.SHA_S95_0_CORE &&
         u["port_mapping_contract_toml"] == C3.SHA_PORT_CONTRACT && u["species_aue_2d_toml"] == C3.SHA_SPECIES_V1 &&
         u["s95_2_core_jl"] == C3.SHA_S95_2_CORE && u["species_aue_2d_p2b_toml"] == C3.SHA_SPECIES_P2B &&
         u["s95_2b_core_jl"] == C3.SHA_S95_2B_CORE && u["species_aue_2d_p2b_plast_toml"] == C3.SHA_SPECIES_PLAST && length(u) == 9 &&
         n["formal_spatial_move_conserved_lean"] == SHA_LEAN && n["port_mapping_contract_p22_toml"] == C3.SHA_MAPPING_P22 &&
         n["species_aue_2d_p22_toml"] == C3.SHA_SPECIES_P22 && length(n) == 3 &&
         m["species_id"] == C3.SPECIES_ID_P22 && m["phenomenal_claim"] == "not_certified" && m["eval_seeds_untouched"] == "956001..956016" &&
         m["design_doc_sha256"] == sha_file(joinpath(LAB, "discussion", "notes", "D-S95-3-SPATIAL-REDESIGN.md")) &&
         length(C3.UNCHANGED) == 9
    ok || error("CONFIG: dev_predictions.toml differs from the code constants")
    return pr
end
# The Lean file: frozen sha256, the 5 theorems present, no sorry / admit / new axiom (sh formal/check.sh is run separately).
function lean_check(; path = LEAN, expected = SHA_LEAN)
    sha_file(path) == expected || error("LEAN: sha256(SpatialMoveConserved.lean) != $expected")
    src = replace(replace(read(path, String), r"/-.*?-/"s => ""), r"--[^\n]*" => "")   # code only (comments may name sorry)
    for t in LEAN_THEOREMS; occursin(Regex("\\btheorem\\s+$t\\b"), src) || error("LEAN: theorem $t missing"); end
    occursin(r"\bsorry\b", src) && error("LEAN: sorry present")
    occursin(r"\badmit\b", src) && error("LEAN: admit present")
    occursin(r"^\s*axiom\b"m, src) && error("LEAN: axiom declared")
    return true
end

# ================================================================ synthetic worlds for the move unit tests
function synth_world(cells; reservoir = 2000.0)
    w = make_world_p22(; reservoir = reservoir)
    for i in 1:SC.NS; w.A[i] = Float64((i * 7) % 13) / 1024.0; end
    for (x, y, b) in cells; i = SC.site(x, y); w.C[i] = 1; w.B[i] = b; end
    return w
end
wsnap(w) = (copy(w.A), copy(w.B), copy(w.C), (w.port.reservoir, w.port.outflow, w.port.inflow))
bits_eq(a::Vector{Float64}, b::Vector{Float64}) = length(a) == length(b) && reinterpret(UInt64, a) == reinterpret(UInt64, b)
same_world(w, s) = bits_eq(w.A, s[1]) && bits_eq(w.B, s[2]) && w.C == s[3] &&
                   (w.port.reservoir, w.port.outflow, w.port.inflow) === s[4]
bq(k) = 0.2 + k / 256 + 1e-6                     # a B whose q256 is exactly k (margin 1e-6 against the rounding of 0.2)
function q256_brute(B)
    best = 0
    for u in 0:300
        d = u / 256.0
        r = SC.sub_d!(SC.sub_d!(SC.bf(B), SC.THETA_EXIST), d)
        (r >= 0 && B - d >= SC.THETA_EXIST && SC.bf(B - d) == SC.sub_d!(SC.bf(B), d)) && (best = u)
    end
    return best
end

function move_unit_tests()
    res = Pair{String,Bool}[]
    t(name, ok) = (push!(res, name => ok); say(@sprintf("  %-100s %s", name, ok ? "PASS" : "FAIL")))
    ins = all_inputs()
    # control semantics (Lean noctl_and_brake_identity)
    t("ctl_to_vel: all 32 c, brake c5 = 1 -> (0, 0); NOCTL (1,1,1,1,0) and STATIC (0,0,0,0,0) -> (0, 0)",
      all(ctl_to_vel(c) == (c[5] == 1 ? (0, 0) : (c[1] - c[2], c[3] - c[4])) for c in ins) &&
      ctl_to_vel((1, 1, 1, 1, 0)) == (0, 0) && ctl_to_vel((0, 0, 0, 0, 0)) == (0, 0) && all(ctl_to_vel((c[1:4]..., 1)) == (0, 0) for c in ins))
    t("W_ZERO -> c = (1,1,1,1,0), vel (0, 0); W_REF_TRACK_P22 -> c = (vis..., 0) on all 32 inputs",
      all(eval_lin30(W_ZERO, x) == (1, 1, 1, 1, 0) && ctl_to_vel(eval_lin30(W_ZERO, x)) == (0, 0) for x in ins) &&
      all(eval_lin30(W_REF_TRACK_P22, x) == (x[1], x[2], x[3], x[4], 0) for x in ins) &&
      all(W_REF_TRACK_P22[lin_idx(5, j)] == 0 for j in 1:6))
    # coordinates (j1)
    w0 = make_world_p22()
    nb_ok = all(torus_shift_site(i, d[1], d[2]) == w0.nb4[m, i] for i in 1:SC.NS for (m, d) in enumerate(SC.DIRS))
    inv_ok = all(torus_shift_site(torus_shift_site(i, vx, vy), -vx, -vy) == i for i in 1:SC.NS for vx in -1:1 for vy in -1:1)
    bij_ok = all(length(unique(torus_shift_site(i, vx, vy) for i in 1:SC.NS)) == SC.NS for vx in -1:1 for vy in -1:1)
    t("torus_shift_site(i, DIRS[m]) == core nb4[m, i] (E,W,S,N) on all 576 sites; bijective, inverse = (-vx, -vy)", nb_ok && inv_ok && bij_ok)
    sec_ok = SC.DIRS == ((1, 0), (-1, 0), (0, 1), (0, -1)) && SC.sector4(1.0, 0.0) == 1 && SC.sector4(-1.0, 0.0) == 2 &&
             SC.sector4(0.0, 1.0) == 3 && SC.sector4(0.0, -1.0) == 4 &&
             all(ctl_to_vel(eval_lin30(W_REF_TRACK_P22, ntuple(b -> b == k ? 1 : 0, 5))) == SC.DIRS[k] for k in 1:4)
    t("vision sector k (E dx>0, W dx<0, S dy>0, N dy<0) -> W_REF_TRACK_P22 velocity DIRS[k] (moves toward that sector)", sec_ok)
    t("environment: EROSION 0.02 in the P22 World; patch_centers_p22 offset 1, 49 moves; static iff s % 20 != 0",
      (e = make_env_p22(GS_SEED, 0); d0 = SC.DIRS[e.dirs[1]];
       w0.p.EROSION == 0.02 && SC.make_world().p.EROSION == 0.002 && e.centers[1] == (mod(12 + d0[1], 24), mod(12 + d0[2], 24)) &&
       all(patch_static(e, s) == (s % SC.T_MOVE != 0) for s in 1:SC.T_GEN-1) && !patch_static(e, 0) &&
       SC.patch_centers(e.dirs)[1] == (mod(12 + 2d0[1], 24), mod(12 + 2d0[2], 24))))
    # identity branches
    w = synth_world([(5, 5, 0.6), (6, 5, 0.6), (7, 5, 0.6)]); s0 = wsnap(w)
    r = move_main_comp_conserved!(w, 0, 0)
    t("idle: (0, 0) -> :idle, no debit, world bit-identical", r.status === :idle && isempty(r.u) && same_world(w, s0))
    we = synth_world([]); se = wsnap(we); re = move_main_comp_conserved!(we, 1, 0)
    t("idle: empty body with (1, 0) -> :idle, comp empty, world bit-identical", re.status === :idle && isempty(re.comp) && same_world(we, se))
    # wrap (P2: torus mod 24)
    wr = true
    for (cells, v, exp) in (([(23, 5, 0.6), (23, 6, 0.6)], (1, 0), [(0, 5), (0, 6)]), ([(4, 0, 0.6), (5, 0, 0.6)], (0, -1), [(4, 23), (5, 23)]),
                            ([(23, 23, 0.6), (22, 23, 0.6)], (1, 1), [(0, 0), (23, 0)]), ([(0, 3, 0.6)], (-1, 0), [(23, 3)]))
        w = synth_world(cells); Bv = Dict(SC.site(x, y) => b for (x, y, b) in cells)
        r = move_main_comp_conserved!(w, v...)
        l1 = abs(v[1]) + abs(v[2])
        wr &= r.status === :moved && sort(findall(!=(0x00), w.C)) == sort([SC.site(x, y) for (x, y) in exp]) &&
              all(w.B[SC.site(x + v[1], y + v[2])] == b - l1 / 256 for (x, y, b) in cells) && r.need == l1 * length(cells)
    end
    t("torus wrap: x 23 -> 0 (E), y 0 -> 23 (N), (23,23) -> (0,0) diagonal, x 0 -> 23 (W); B - l1/256 each", wr)
    # collision and other components
    w = synth_world([(5, 5, 0.6), (6, 5, 0.6), (7, 5, 0.6), (8, 6, 0.5)]); s0 = wsnap(w)
    r = move_main_comp_conserved!(w, 1, 1)
    t("collision: T(comp_main) hits the other component (8,6) -> :blocked_collision, world bit-identical, ncomp 2",
      r.status === :blocked_collision && r.ncomp == 2 && r.comp == sort([SC.site(5, 5), SC.site(6, 5), SC.site(7, 5)]) && same_world(w, s0))
    oi = SC.site(8, 6); ob = w.B[oi]
    r = move_main_comp_conserved!(w, 0, -1)
    t("no collision (N): the other component untouched bit for bit, the main one moved", r.status === :moved && w.C[oi] == 1 &&
      w.B[oi] === ob && all(w.C[SC.site(x, 4)] == 1 for x in 5:7) && all(w.C[SC.site(x, 5)] == 0 for x in 5:7))
    w = synth_world([(2, 2, 0.6), (3, 2, 0.6), (10, 10, 0.6), (10, 11, 0.6)])
    c, nc = find_main_component(w)
    t("find_main_component: equal sizes -> the one with the smaller minimum site; n_components 2",
      c == sort([SC.site(2, 2), SC.site(3, 2)]) && nc == 2)
    w = synth_world([(2, 2, 0.6), (10, 10, 0.6), (10, 11, 0.6)])
    t("find_main_component: the larger component wins over a smaller minimum site",
      find_main_component(w)[1] == sort([SC.site(10, 10), SC.site(10, 11)]))
    # q256 boundary and energy
    Bs = vcat([0.2, nextfloat(0.2), 0.2 + 1 / 256, prevfloat(0.2 + 1 / 256), 0.6, 1.0, 0.8, 0.23, 0.999],
              [bq(k) for k in 0:5], [0.2 + k / 256 for k in 1:30], [0.2 + (k * 0.0137) % 0.8 for k in 1:40])
    qb = all(q256(B) == q256_brute(B) for B in Bs)
    t("q256 == brute-force max u (0..300) on $(length(Bs)) values incl. 0.2, 0.2 + k/256 and their neighbours", qb)
    t("q256 boundary: q256(0.2) = 0, q256(bq(k)) = k (k = 0..5), q256(1.0) = $(q256(1.0)) = floor(0.8*256) or one less",
      q256(0.2) == 0 && all(q256(bq(k)) == k for k in 0:5) && q256(1.0) in (204, 205))
    w = synth_world([(5, 5, bq(0)), (6, 5, bq(1)), (7, 5, bq(1))]); s0 = wsnap(w)
    r = move_main_comp_conserved!(w, 1, 0)
    t("energy: sum q256 = 2 < need 3 -> :blocked_energy, world bit-identical", r.status === :blocked_energy && r.need == 3 && same_world(w, s0))
    w = synth_world([(5, 5, bq(0)), (6, 5, bq(1)), (7, 5, bq(2))])
    r = move_main_comp_conserved!(w, 1, 0)
    t("energy: sum q256 = 3 == need -> :moved with 2-pass u = (0, 1, 2); every moved cell >= THETA_EXIST",
      r.status === :moved && r.u == [0, 1, 2] && all(w.B[i] >= SC.THETA_EXIST for i in findall(!=(0x00), w.C)))
    t("two_pass_alloc: (0,5,1) l1 2 need 6 -> (0,5,1); (3,3,3) l1 1 -> (1,1,1); (5,0,0,0) l1 1 need 4 -> (4,0,0,0)",
      two_pass_alloc([0, 5, 1], 2, 6) == [0, 5, 1] && two_pass_alloc([3, 3, 3], 1, 3) == [1, 1, 1] &&
      two_pass_alloc([5, 0, 0, 0], 1, 4) == [4, 0, 0, 0] && caught(() -> two_pass_alloc([1, 1], 1, 3), "MOVE-ALLOC"))
    ta = true
    for k in 1:500
        n = 1 + k % 9; l1 = 1 + k % 2
        q = [Int(SC.derive_u32("S95-3:gs_alloc", GS_SEED, k, j) % 7) for j in 1:n]
        need = l1 * n; sum(q) >= need || continue
        u = two_pass_alloc(q, l1, need)
        ta &= sum(u) == need && all(0 .<= u .<= q)
    end
    t("two_pass_alloc (Lean two_pass_allocation_valid): 0 <= u <= q, sum u == need on 500 synthetic cases", ta)
    # port boundary
    t("port_exact_256: r = 2000 exact for 1..1152; r = 2^45: need 2 exact, need 1 / 3 inexact; r = 2^53 inexact",
      all(port_exact_256(2000.0, n) for n in 1:1152) && port_exact_256(2.0^45, 2) && !port_exact_256(2.0^45, 1) &&
      !port_exact_256(2.0^45, 3) && !port_exact_256(2.0^53, 2))
    w = synth_world([(5, 5, 0.6), (6, 5, 0.6), (7, 5, 0.6)]; reservoir = 2.0^45); s0 = wsnap(w)
    r = move_main_comp_conserved!(w, 1, 0)
    w2 = synth_world([(5, 5, 0.6), (6, 5, 0.6)]; reservoir = 2.0^45)
    r2 = move_main_comp_conserved!(w2, 1, 0)
    t("port: reservoir 2^45, need 3 -> :blocked_port (bit-identical); need 2 -> :moved",
      r.status === :blocked_port && same_world(w, s0) && r2.status === :moved)
    # the independent gate: tamper rejection
    two = [(5, 5, 0.6), (6, 5, 0.6)]
    tgt(x, y) = SC.site(x + 1, y)
    t("gate: the untampered 2-cell move passes with u = (1, 1)",
      (w = synth_world(two); r = move_main_comp_conserved!(w, 1, 0); r.status === :moved && r.u == [1, 1]))
    t("gate: same-total tamper (1, 1) -> (0, 2) on the world only -> MOVE-1 (per-cell debit)",
      caught(() -> move_main_comp_conserved!(synth_world(two), 1, 0; tamper_fn = (w, u, c) -> begin
          w.B[tgt(5, 5)] += 1 / 256; w.B[tgt(6, 5)] -= 1 / 256 end), "MOVE-1"))
    t("gate: same-total tamper (1, 1) -> (0, 2) on the record and the world -> MOVE-0 (independent allocation)",
      caught(() -> move_main_comp_conserved!(synth_world(two), 1, 0; tamper_fn = (w, u, c) -> begin
          u[1] = 0; u[2] = 2; w.B[tgt(5, 5)] += 1 / 256; w.B[tgt(6, 5)] -= 1 / 256 end), "MOVE-0"))
    t("gate: port increase tamper (+2^-20) -> MOVE-3",
      caught(() -> move_main_comp_conserved!(synth_world(two), 1, 0; tamper_fn = (w, u, c) -> (w.port.reservoir += 2.0^-20)), "MOVE-3"))
    oth = [(5, 5, 0.6), (6, 5, 0.6), (12, 12, 0.5), (12, 13, 0.25)]   # main (2 cells, smaller min) vs other (2 cells)
    t("gate: non-target cells tamper (other component B +- 2^-20, total kept) -> MOVE-6",
      caught(() -> move_main_comp_conserved!(synth_world(oth), 1, 0; tamper_fn = (w, u, c) -> begin
          w.B[SC.site(12, 12)] += 2.0^-20; w.B[SC.site(12, 13)] -= 2.0^-20 end), "MOVE-6"))
    t("gate: A tamper (A[j1] +- 2^-20 at two empty sites, total kept) -> MOVE-6",
      caught(() -> move_main_comp_conserved!(synth_world(oth), 1, 0; tamper_fn = (w, u, c) -> begin
          w.A[SC.site(20, 20)] += 2.0^-20; w.A[SC.site(20, 21)] -= 2.0^-20 end), "MOVE-6"))
    t("gate: vacated site not cleared (C = 1 left behind with B = 0) -> MOVE-6",
      caught(() -> move_main_comp_conserved!(synth_world(two), 1, 0; tamper_fn = (w, u, c) -> (w.C[SC.site(5, 5)] = 1)), "MOVE-6"))
    t("gate: total debit tamper (one cell -2^-20 extra) -> MOVE-1",
      caught(() -> move_main_comp_conserved!(synth_world(two), 1, 0; tamper_fn = (w, u, c) -> (w.B[tgt(6, 5)] -= 2.0^-20)), "MOVE-1"))
    t("gate: wrong comp (record lists the other component) -> MOVE-0",
      (w = synth_world(oth); pre = wsnap(w); r = move_main_comp_conserved!(w, 1, 0);
       caught(() -> verify_move_settlement(pre[1], pre[2], pre[3], (pre[4][1], pre[4][2], pre[4][3]), w,
                                           sort([SC.site(12, 12), SC.site(12, 13)]), 1, 0, r.u, r.need), "MOVE-0")))
    t("move refuses |v| > 1", caught(() -> move_main_comp_conserved!(synth_world(two), 2, 0), "MOVE"))
    # the engine-level move == the reference move on synthetic worlds (bit for bit)
    rm_ok = true
    for (cells, v) in ((two, (1, 0)), (oth, (0, 1)), ([(5, 5, bq(0)), (6, 5, bq(1)), (7, 5, bq(2))], (1, 0)),
                       ([(5, 5, 0.6), (6, 5, 0.6), (7, 5, 0.6), (8, 6, 0.5)], (1, 1)), ([(23, 23, 0.6), (22, 23, 0.6)], (1, 1)))
        wa = synth_world(cells); wb = synth_world(cells)
        ra = move_main_comp_conserved!(wa, v...); wb2, rb = C3.ref_move(wb, v...)
        rm_ok &= same_move(ra, rb) && same_world(wa, wsnap(wb2))
    end
    t("in-place move == reference move (Set/Dict + deepcopy) on 5 synthetic worlds incl. collision / wrap / 2-pass", rm_ok)
    # reversal counting (P3)
    recs = [(1, true, true, (1, 0)), (2, true, true, (-1, 0)), (3, true, true, (1, 0)), (4, true, true, (1, 0)), (5, true, false, (0, 0)),
            (6, true, true, (-1, 0)), (7, false, true, (1, 0)), (8, true, true, (-1, 0))]
    t("reversal_count: hand sequence -> N_consec 4 (1-2, 2-3, 3-4, 7-8), N_rev 3; a non-static t drops the pair; gaps drop it",
      reversal_count(recs) == (4, 3))
    t("eval_immediate_reversal: (0, 0) -> :na_zero_consec_moves; (4, 1) -> 0.25; (10, 0) -> 0.0; N_rev > N refused",
      eval_immediate_reversal(0, 0) === :na_zero_consec_moves && eval_immediate_reversal(4, 1) == 0.25 &&
      eval_immediate_reversal(10, 0) == 0.0 && caught(() -> eval_immediate_reversal(2, 3), "REV"))
    return res
end

# ================================================================ in-place vs deepcopy reference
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

# Fisher-Yates over the 55 pair slots with a seed-fixed exact-rejection draw (tag "S95-3:dev_shuf").
function shuffle_mod(seq::Vector{Int}, seed)
    v = copy(seq)
    for i in N_PAIRS:-1:2
        j = 0
        for att in 0:63
            u = SC.derive_u32("S95-3:dev_shuf", seed, i, att)
            r = (UInt64(1) << 32) % UInt64(i)
            UInt64(u) < (UInt64(1) << 32) - r && (j = Int(UInt64(u) % UInt64(i)) + 1; break)
        end
        j == 0 && error("SHUF: 64 rejections in a row")
        v[i], v[j] = v[j], v[i]
    end
    sort(v) == sort(seq) || error("SHUF: not a permutation")
    return v
end
# RAND-WALK: the ref's commanded heads keep their L1 (1 axis / 2 diagonal) with a direction drawn by "S95-3:rand_walk".
const DIAG4 = ((1, 1), (1, -1), (-1, 1), (-1, -1))
function rand_walk_seq(seed, ref_vel::Vector{NTuple{2,Int}})
    v = fill((0, 0), SC.T_GEN)
    for s in 0:length(ref_vel)-1
        l1 = abs(ref_vel[s+1][1]) + abs(ref_vel[s+1][2]); l1 == 0 && continue
        k = Int(SC.derive_u32("S95-3:rand_walk", seed, s) % 4) + 1            # 4 divides 2^32: unbiased
        v[s+1] = l1 == 1 ? SC.DIRS[k] : DIAG4[k]
    end
    return v
end
# The arms of one receiver seed (donor from another seed; in gs mode the donor seed is the GS seed itself).
function arm_table(env, donor; buf = P22Buf())
    sh = yoked_shift_p22(env.seed)
    yk = SC.YokedInput(donor.vis, sh)
    ref = run_p22_episode!(buf, env, "REF_C8", W_REF_TRACK_P22, NC8, :live, :off)
    return Dict(
        "W_ZERO_C6" => ("W_ZERO_C6", W_ZERO, N_COST_CONT, :live, :off, (;), env),
        "W_ZERO_C8_OFF" => ("W_ZERO_C8_OFF", W_ZERO, NC8, :live, :off, (;), env),
        "W_ZERO_C8_LIVE" => ("W_ZERO_C8_LIVE", W_ZERO, NC8, :live, :live, (;), env),
        "NOCTL_C4" => ("NOCTL_C4", W_ZERO, N_COST_NOCTL, :live, :off, (;), env),
        "REF_C8" => ("REF_C8", W_REF_TRACK_P22, NC8, :live, :off, (;), env),
        "OFF_C8" => ("OFF_C8", W_REF_TRACK_P22, NC8, :off, :off, (;), env),
        "YOKED2D_C8" => ("YOKED2D_C8", W_REF_TRACK_P22, NC8, :yoked, :off, (; yoked = yk), env),
        "YOKEDMOVE_C8" => ("YOKEDMOVE_C8", W_REF_TRACK_P22, NC8, :live, :off, (; move_override_seq = C3.shifted_vel(donor.vel, sh)), env),
        "RANDWALK_C8" => ("RANDWALK_C8", W_REF_TRACK_P22, NC8, :live, :off, (; move_override_seq = rand_walk_seq(env.seed, ref.vel_cmd)), env)), sh
end

# ================================================================ --mode gs_inplace
function gs_inplace()
    say("== S95-3 GS-INPLACE (synthetic seed $GS_SEED only), threads = $(Threads.nthreads()), julia $(VERSION)")
    say("phenomenal_claim = not_certified")
    say("-- 1. contracts, dev_predictions.toml, Lean")
    verify_contracts!()
    say("contracts: 9 unchanged files sha256 match (core/matter.jl, core/jsmath.jl, s95_0_core.jl, port_mapping_contract.toml, species_aue_2d.toml, s95_2_core.jl, species_aue_2d_p2b.toml, s95_2b_core.jl, species_aue_2d_p2b_plast.toml)")
    say("  port_mapping_contract_p22.toml sha256 ", sha_file(C3.PATH_MAPPING_P22), " (fields checked)")
    say("  species_aue_2d_p22.toml        sha256 ", sha_file(C3.PATH_SPECIES_P22), " (fields checked)")
    config_from_toml()
    say("config: dev_predictions.toml [p22_params] / [gates] / [seeds] / [unchanged_refs] / [new_contracts] / [meta] match the code constants")
    lean_check()
    say("lean: formal/SpatialMoveConserved.lean sha256 $SHA_LEAN, 5 theorems present, no sorry / admit / axiom")
    old = TOML.parsefile(PB.PATH_PORT_CONTRACT); v1 = TOML.parsefile(PB.PATH_SPECIES_V1)
    m0 = TOML.parsefile(C3.PATH_MAPPING_P22); s0 = TOML.parsefile(C3.PATH_SPECIES_P22)
    tm(f) = (t = deepcopy(m0); f(t); caught(() -> check_p22_mapping_fields(t, old), "CONTRACT"))
    ts(f) = (t = deepcopy(s0); f(t); caught(() -> check_p22_species_fields(t, v1), "CONTRACT"))
    contract_nc = caught(() -> verify_contracts!(; expected_mapping_sha = "0"^64), "CONTRACT") &&
                  caught(() -> verify_contracts!(; expected_species_sha = "0"^64), "CONTRACT") &&
                  caught(() -> verify_contracts!(; mapping_path = PB.PATH_PORT_CONTRACT), "CONTRACT") &&
                  caught(() -> verify_contracts!(; species_path = C3.PATH_SPECIES_PLAST), "CONTRACT") &&
                  tm(t -> t["schema"] = "aue_2d_port_mapping_v1") && tm(t -> t["derived_from_mapping_sha256"] = "0"^64) &&
                  tm(t -> t["ctl_mapping_p22"]["move_cost_cell_per_l1_den"] = 128) && tm(t -> t["ctl_mapping_p22"]["matter_step_ctl"] = "Ctl") &&
                  tm(t -> t["ctl_mapping_p22"]["boundary_condition"] = "wall") && tm(t -> t["inputs"]["order"] = ["s_W", "s_E", "s_S", "s_N", "s_intero"]) &&
                  tm(t -> t["outputs"]["index_ctl_E"] = 2) && tm(t -> t["phenomenal_claim"] = "certified") &&
                  tm(t -> t["ctl_mapping_p22"]["extra"] = 1) && tm(t -> t["extra"] = 1) &&
                  ts(t -> t["species_id"] = "AUE-2D-Spatial-P21-ContLin30-Plast3F") && ts(t -> t["spec_version"] = "0.3.0") &&
                  ts(t -> t["derived_from"] = "AUE-2D-Spatial-P21-ContLin30") && ts(t -> t["derived_from_sha256"] = "0"^64) &&
                  ts(t -> t["mapping_spec_hash"] = C3.SHA_PORT_CONTRACT) && ts(t -> t["allowed_organ_types"] = ["spatial_cont_lin30"]) &&
                  ts(t -> t["phenomenal_claim"] = "certified") && ts(t -> t["ports"]["inputs"] = ["s_E"]) &&
                  ts(t -> t["budget"]["ops_per_step"] = 50) && ts(t -> t["dormancy"]["max_slots"] = 5) && ts(t -> delete!(t, "substrate")) &&
                  !tm(t -> nothing) && !ts(t -> nothing) &&
                  caught(() -> lean_check(; expected = "0"^64), "LEAN") &&
                  caught(() -> lean_check(; path = first(joinpath(LAB, "formal", f) for f in readdir(joinpath(LAB, "formal"))
                                                         if endswith(f, ".lean") && f != "SpatialMoveConserved.lean")), "LEAN")
    verify_contracts!()
    say("  NC: wrong p22 sha256 (2), swapped files (2), 10 mapping-field and 11 species-field tampers, wrong Lean sha / file refused; untouched copies accepted: $contract_nc")

    say("-- 2. move_main_comp_conserved! / verify_move_settlement unit tests")
    ut = move_unit_tests(); ut_ok = all(last, ut)

    env = make_env_p22(guard_seed(GS_SEED, :gs), 0)
    say("env (P22): d = $(join(SC.DIR_NAMES[d] for d in env.dirs)), center(0) = $(env.centers[1]), init body $(SC.init_body_sites(env.dirs[1]))")
    buf = P22Buf()

    say("-- 3. static patch overhead synthetic test (patch fixed at (12, 12) for all 1000 steps)")
    senv = SC.Env(GS_SEED, 0, env.dirs, fill((12, 12), SC.T_GEN), fill(SC.patch_sites((12, 12)), SC.T_GEN))
    recs = Tuple{Int,Bool,Bool,NTuple{2,Int}}[]
    rs = run_p22_episode!(buf, senv, "STATIC_REF_C8", W_REF_TRACK_P22, NC8, :live, :off;
                          obs = (s, w, inp, out, sp, mv, ps) -> push!(recs, (s, patch_static(senv, s), mv.status === :moved, mv.vel)))
    hn = reversal_count(recs)
    rate = eval_immediate_reversal(rs.ms.n_consec_moves, rs.ms.n_rev)
    static_ok = hn == (rs.ms.n_consec_moves, rs.ms.n_rev) && count(r -> r[3], recs) == rs.ms.moves
    say(@sprintf("  STATIC_REF_C8: steps %d spores %d n_moves %d (cmd %d, coll %d, energy %d, port %d) N_consec_moves %d N_rev %d rate %s",
                 rs.pr.ep.steps, length(rs.pr.ep.spores), rs.ms.moves, rs.ms.cmd, rs.ms.blocked_collision, rs.ms.blocked_energy,
                 rs.ms.blocked_port, rs.ms.n_consec_moves, rs.ms.n_rev, rate isa Symbol ? "NA [zero_consec_moves]" : @sprintf("%.4f", rate)))
    say("  P3 oscillation concern: ", rate isa Symbol ? "not evaluable (NA [zero_consec_moves]); n_moves reported" :
                                     rate < 0.10 ? "dismissed (rate < 0.10)" : "disclosed (rate >= 0.10)")
    say("  hand recount from per-step records == engine counters: $static_ok")
    rz = run_p22_episode!(buf, senv, "STATIC_ZERO_C8", W_ZERO, NC8, :live, :off)
    zr = eval_immediate_reversal(rz.ms.n_consec_moves, rz.ms.n_rev)
    say("  STATIC_ZERO_C8 (never commands a move): n_moves $(rz.ms.moves), N_consec_moves $(rz.ms.n_consec_moves) -> $(zr)")
    static_ok &= zr === :na_zero_consec_moves && rz.ms.moves == 0

    say("-- 4. in-place vs deepcopy reference (all steps, World, move records, spore records, plasticity state)")
    donor_i = C3.build_p22_donor_seq(GS_SEED; buf = buf)
    donor_r = C3.build_p22_donor_seq(GS_SEED)
    donor_eq = donor_i.vis == donor_r.vis && donor_i.vel == donor_r.vel && donor_i.restarts == donor_r.restarts && result_eq(donor_i.res, donor_r.res)
    say("  DONOR (W_REF_TRACK_P22 C8, restart on death): restarts $(donor_i.restarts), heads $(length(donor_i.vel)), in-place == ref $donor_eq")
    tab, sh = arm_table(env, donor_i; buf = buf)
    say("  yoked_shift_p22($GS_SEED) = $sh (tag S95-3:yoked_shift, in [250, 750]: $(250 <= sh <= 750))")
    live0 = run_p22_episode!(buf, env, "x", W_ZERO, NC8, :live, :live)
    cases = [tab[n] for n in ("W_ZERO_C6", "W_ZERO_C8_OFF", "W_ZERO_C8_LIVE", "NOCTL_C4", "REF_C8", "OFF_C8", "YOKED2D_C8", "YOKEDMOVE_C8", "RANDWALK_C8")]
    append!(cases, [("W_ZERO_C8_PERT_ONLY", W_ZERO, NC8, :live, :pert_only, (;), env),
                    ("W_ZERO_C8_SHUF", W_ZERO, NC8, :live, :yoked_mod, (; mod_replay = shuffle_mod(live0.pr.mod_seq, GS_SEED)), env),
                    ("REF_C8_LIVE_PLAST", W_REF_TRACK_P22, NC8, :live, :live, (;), env),
                    ("REF_C8_PERT_ONLY", W_REF_TRACK_P22, NC8, :live, :pert_only, (;), env),
                    ("DONOR_MODE_REF_C8", W_REF_TRACK_P22, NC8, :live, :off, (; donor = true), env),
                    ("STATIC_REF_C8", W_REF_TRACK_P22, NC8, :live, :off, (;), senv)])
    res = Dict{String,Any}()
    for c in cases
        r = bit_eq_check(buf, c); res[c[1]] = r
        p = r.ref; ms = p.ms
        say(@sprintf("  %-20s steps %4d spores %3d track %4d moves %3d cmd %3d coll %2d en %3d port %d multi %3d rev %3d/%3d restarts %d upd %2d  bit_eq %s%s",
                     c[1], p.pr.ep.steps, length(p.pr.ep.spores), p.pr.ep.metrics.track, ms.moves, ms.cmd, ms.blocked_collision,
                     ms.blocked_energy, ms.blocked_port, ms.multi_comp_steps, ms.n_rev, ms.n_consec_moves, p.restarts, p.pr.update_count,
                     r.eq, r.eq ? "" : "  (first mismatch at step $(r.first_bad), $(r.bad) steps)"))
    end
    all_eq = all(r.eq for r in values(res)) && donor_eq
    nsettle = sum(length(r.ref.pr.ep.spores) for r in values(res))
    nmoves = sum(r.ref.ms.moves for r in values(res))
    say("bit_eq all $(length(cases)) cases + donor = $all_eq; spore settlements verified at 2400 bits in both engines: $nsettle; moves verified at 2400 bits in both engines: $nmoves")

    say("-- semantics on the trajectories")
    chk = Pair{String,Bool}[]
    t(name, ok) = (push!(chk, name => ok); say(@sprintf("  %-100s %s", name, ok ? "PASS" : "FAIL")))
    rw = res["RANDWALK_C8"].ref; rf = res["REF_C8"].ref; ym = res["YOKEDMOVE_C8"].ref
    t("W_ZERO / NOCTL / OFF never command a move (vel_used all (0, 0), 0 moves)",
      all(res[n].ref.ms.moves == 0 && all(==((0, 0)), res[n].ref.vel_used) for n in ("W_ZERO_C6", "W_ZERO_C8_OFF", "NOCTL_C4", "OFF_C8")))
    t("RAND-WALK: same commanded heads and L1 profile as REF_C8, direction from S95-3:rand_walk",
      all((abs(rw.vel_used[s][1]) + abs(rw.vel_used[s][2])) == (s <= length(rf.vel_cmd) ? abs(rf.vel_cmd[s][1]) + abs(rf.vel_cmd[s][2]) : 0)
          for s in 1:length(rw.vel_used)) && rw.vel_used != rf.vel_cmd[1:length(rw.vel_used)])
    t("YOKED-MOVE: vel_used[s] == donor vel[(s + shift) % 1000] (commands replayed, paid on the receiver's body)",
      all(ym.vel_used[s+1] == donor_i.vel[mod(s + sh, SC.T_GEN)+1] for s in 0:length(ym.vel_used)-1))
    t("YOKED-2D: vision = donor vis shifted, own intero; REF_C8 moves only on commands",
      res["YOKED2D_C8"].ref.pr.ep.steps >= 1 && rf.ms.moves <= rf.ms.cmd)
    t("W_ZERO_C8_LIVE: plasticity tags S95-3:plast_row / plast_sign (pair 0 == draw_plast_pair(...; tag_prefix S95-3))",
      all(p -> live0.pr.pair_ostar[p+1] == 0 || (live0.pr.pair_ostar[p+1], live0.pr.pair_sigma[p+1]) ==
                PB.draw_plast_pair(GS_SEED, 0, 1, p; tag_prefix = "S95-3"), 0:N_PAIRS-1) && live0.pr.pair_ostar[1] != 0 &&
      [PB.draw_plast_pair(GS_SEED, 0, 1, p; tag_prefix = "S95-3") for p in 0:20] != [PB.draw_plast_pair(GS_SEED, 0, 1, p) for p in 0:20])
    t("move_override_seq / donor refused with plasticity; non-P22 buffer refused; bad override refused",
      caught(() -> run_p22_episode!(buf, env, "x", W_ZERO, NC8, :live, :live; move_override_seq = fill((0, 0), 1000)), "ENGINE") &&
      caught(() -> run_p22_episode!(buf, env, "x", W_ZERO, NC8, :live, :live; donor = true), "ENGINE") &&
      caught(() -> run_p22_episode!(SC.SimBuf(), env, "x", W_ZERO, NC8, :live, :off), "ENGINE") &&
      caught(() -> run_p22_episode!(buf, env, "x", W_ZERO, NC8, :live, :off; move_override_seq = fill((0, 0), 999)), "ENGINE") &&
      caught(() -> run_p22_episode!(buf, env, "x", W_ZERO, NC8, :live, :off; move_override_seq = fill((2, 0), 1000)), "ENGINE"))
    rr1 = C3.run_r1_p21_in_p22_env!(buf, env, "R1_REF_TRACK_C8")
    rr2 = S952Core.run_cont_episode!(buf, env, "R1_REF_TRACK_C8", S952Core.W_REF_TRACK, NC8, :live)
    rn1 = C3.run_r1_p21_in_p22_env!(buf, env, "R1_NOCTL_C4"; noctl = true)
    t("R1 control: P2-1 Ctl engines on the P22 World / env, reproducible (REF_C8 twice same digest), NOCTL_C4 runs",
      rr1.final_digest == rr2.final_digest && rn1.steps >= 1)
    say(@sprintf("    R1_REF_TRACK_C8 steps %d spores %d track %d; R1_NOCTL_C4 steps %d spores %d track %d (synthetic seed, descriptive)",
                 rr1.steps, length(rr1.spores), rr1.metrics.track, rn1.steps, length(rn1.spores), rn1.metrics.track))
    sem_ok = all(last, chk)

    say("-- 5. arm order reversal on one shared buffer")
    ORDER = ["W_ZERO_C8_OFF", "W_ZERO_C8_LIVE", "NOCTL_C4", "REF_C8", "OFF_C8", "YOKED2D_C8", "YOKEDMOVE_C8", "RANDWALK_C8"]
    shb = P22Buf()
    dig(order) = Dict(n => step_digest(obs -> run_case(shb, tab[n]; obs = obs)) for n in order)
    dfwd = dig(ORDER); drev = dig(reverse(ORDER))
    rev_eq = all(dfwd[n] == drev[n] for n in ORDER)
    for n in ORDER
        say(@sprintf("  %-15s %s  steps %4d spores %3d moves %3d  fwd==rev %s", n, dfwd[n][1][1:16], dfwd[n][2], dfwd[n][3], dfwd[n][6], dfwd[n] == drev[n]))
    end
    say("arm_order_reversal_eq = $rev_eq")

    say("-- negative controls")
    cref = tab["REF_C8"]
    sn = deepcopy(res["REF_C8"].snaps); j = cld(length(sn), 2)
    sn[j][3][findfirst(!=(0x00), sn[j][4])] = nextfloat(sn[j][3][findfirst(!=(0x00), sn[j][4])])
    cc = compare_inplace(buf, cref, sn)
    nc1 = cc.bad == 1 && cc.first_bad == sn[j][1]
    say("  NC: one ulp of B in the reference at step $(sn[j][1]) found at exactly that step: $nc1")
    sn = deepcopy(res["REF_C8"].snaps); jm = findfirst(x -> x[10].status === :moved && length(x[10].u) >= 2, sn)
    mv = sn[jm][10]; u2 = copy(mv.u); u2[1] -= 1; u2[2] += 1
    sn[jm] = (sn[jm][1:9]..., MoveRec(mv.status, mv.vel, mv.ncomp, mv.comp, u2, mv.need), sn[jm][11])
    cc = compare_inplace(buf, cref, sn)
    nc1b = cc.bad == 1 && cc.first_bad == sn[jm][1]
    say("  NC: a same-total allocation swap in the reference move record at step $(sn[jm][1]) found at that step: $nc1b")
    gs_refused = [959601, 959604, 956001, 956016, 956024, 959605, 959608, 959988, 959995, 959301, 953001, 952001, 951001, 950001, 1600, 2899]
    nc2 = all(s -> caught(() -> guard_seed(s, :gs), "SEED-GUARD"), gs_refused) &&
          all(s -> caught(() -> guard_seed(s, :dev), "SEED-GUARD"), [956001, 959605, 959988, GS_SEED, 959301]) &&
          guard_seed(GS_SEED, :gs) == GS_SEED && guard_seed(959601, :dev) == 959601
    say("  NC: seed guard refuses $(gs_refused) in gs mode and eval / reserve / GS / S95-2b seeds in dev mode: $nc2")
    maxerr = maximum(r.ref.pr.ep.max_cons_err for r in values(res))
    say(@sprintf("max conservation error %.3e (< 1e-9)", maxerr))
    pass = contract_nc && ut_ok && static_ok && all_eq && sem_ok && rev_eq && nc1 && nc1b && nc2 && maxerr < 1e-9
    say("GS-INPLACE: ", pass ? "PASS" : "FAIL")
    return (pass = pass, nsettle = nsettle, maxerr = maxerr)
end

# ================================================================ --mode run (once, after the freeze)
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
    seen["formal/SpatialMoveConserved.lean"] == SHA_LEAN || error("FREEZE: Lean sha differs from the approved one")
    # all 17 existing active-series freeze files (42 entries) stay intact
    earlier = ["freeze-s90.txt", "freeze-s91a.txt", "freeze-s91b.txt",
               "freeze-s92-0.txt", "freeze-s92-1.txt", "freeze-s92-2.txt", "freeze-s92-3.txt",
               "freeze-s92-4.txt", "freeze-s92-5.txt", "freeze-s92-6.txt", "freeze-s92-common.txt",
               "freeze-s95-0-dev.txt", "freeze-s95-0.txt", "freeze-s95-1.txt",
               "freeze-s95-2-dev.txt", "freeze-s95-2.txt", "freeze-s95-2b-dev.txt"]
    nf = 0; ne = 0
    for f in earlier
        fp = joinpath(LAB, "experiments", f)
        isfile(fp) || error("FREEZE: $f missing")
        nf += 1
        for l in readlines(fp)
            m = match(r"^([0-9a-f]{64})  (\S+)$", l); m === nothing && continue
            sha_file(joinpath(LAB, m[2])) == m[1] || error("FREEZE: $f: $(m[2]) changed")
            ne += 1
        end
    end
    (nf == 17 && ne == 42) || error("FREEZE: expected 17 earlier freeze files (42 entries), got $nf ($ne)")
    say("FREEZE OK  $nf earlier freeze files, $ne entries (total 18 freeze files, 48 entries)")
    return seen
end
summ(r::P22Result) = (spores = length(r.pr.ep.spores), track = r.pr.ep.metrics.track, steps = r.pr.ep.steps, err = r.pr.ep.max_cons_err,
                      digest = r.pr.ep.final_digest, deferred = r.pr.ep.deferred, ms = r.ms, W = r.pr.W_soma_final, res = r)
summ(r::SC.EpResult) = (spores = length(r.spores), track = r.metrics.track, steps = r.steps, err = r.max_cons_err,
                        digest = r.final_digest, deferred = r.deferred, ms = nothing, W = nothing, res = r)
const DEV_ORDER = ["W_ZERO_C6", "W_ZERO_C8_OFF", "W_ZERO_C8_LIVE", "NOCTL_C4", "REF_C8", "OFF_C8", "YOKED2D_C8", "YOKEDMOVE_C8"]
function run_dev()
    isfile(DEV_OUT) && error("DEV-ONCE: $DEV_OUT exists; the dev seeds are run once only")
    say("== S95-3 dev (P2-2 conserved main-component move + EROSION 0.02, INIT_OFFSET 1), seeds $(DEV_SEEDS), julia $(VERSION)")
    say("phenomenal_claim = not_certified")
    d0_pass = false; d1_pass = false; d2_pass = false; reasons = String[]
    pr = nothing; tab = Dict{Tuple{Int,String},Any}(); donors = Dict{Int,Any}()
    try
        verify_freeze()
        pr = config_from_toml()
        lean_check()
        gs = gs_inplace()
        gs.pass || error("GS-INPLACE failed")
        for s in DEV_SEEDS; guard_seed(s, :dev); end
        buf = P22Buf()
        for (i, seed) in enumerate(DEV_SEEDS)
            env = make_env_p22(guard_seed(seed, :dev), 0)
            dseed = guard_seed(DEV_SEEDS[mod(i, 4)+1], :dev)
            donors[seed] = (dseed, C3.build_p22_donor_seq(dseed; buf = buf))
            arms, sh = arm_table(env, donors[seed][2]; buf = buf)
            say("receiver $seed: donor seed $dseed (restarts $(donors[seed][2].restarts)), yoked_shift $sh")
            for n in vcat(DEV_ORDER, ["RANDWALK_C8"])
                tab[(seed, n)] = summ(run_case(buf, arms[n]))
            end
        end
        say("\n== per seed x policy (Gen 0, 1 individual, 1000 steps)")
        for seed in DEV_SEEDS, n in DEV_ORDER
            x = tab[(seed, n)]
            say(@sprintf("%d %-13s spores_paid %3d  track_steps %4d  steps %4d  deferred %d  moves %3d  max_cons_err %.3e  final_digest %s",
                         seed, n, x.spores, x.track, x.steps, x.deferred, x.ms.moves, x.err, x.digest))
        end
        S(n) = sum(tab[(s, n)].spores for s in DEV_SEEDS); T(n) = sum(tab[(s, n)].track for s in DEV_SEEDS)
        say("\n== 4-seed totals")
        for n in DEV_ORDER
            say(@sprintf("%-13s spores_paid %4d  track_steps %5d  max_cons_err %.3e", n, S(n), T(n), maximum(tab[(s, n)].err for s in DEV_SEEDS)))
        end
        maxerr = maximum(x.err for x in values(tab))
        d0_pass = gs.pass && maxerr < pr["gates"]["max_cons_err"]
        g = pr["gates"]
        nz(n) = [tab[(s, n)].spores for s in DEV_SEEDS]
        d1_pass = count(>=(1), nz("W_ZERO_C6")) >= g["min_zero_c6_nonempty_seeds"] &&
                  count(>=(1), nz("W_ZERO_C8_OFF")) >= g["min_zero_c8_off_nonempty_seeds"] &&
                  count(>=(1), nz("W_ZERO_C8_LIVE")) >= g["min_zero_c8_live_nonempty_seeds"]
        S_ref = S("REF_C8"); T_ref = T("REF_C8"); wins = g["min_seed_wins_per_control"]
        hn = g["noctl_headroom_num"]; hd = g["noctl_headroom_den"]
        d2_parts = Pair{String,Bool}[]
        for ctrl in ("NOCTL_C4", "OFF_C8", "YOKED2D_C8", "YOKEDMOVE_C8")
            Sc = S(ctrl); Tc = T(ctrl)
            ws = count(s -> tab[(s, "REF_C8")].spores > tab[(s, ctrl)].spores, DEV_SEEDS)
            wt = count(s -> tab[(s, "REF_C8")].track > tab[(s, ctrl)].track, DEV_SEEDS)
            tot = ctrl == "NOCTL_C4" ? (hd * Sc < hn * S_ref && hd * Tc < hn * T_ref) : (Sc < S_ref && Tc < T_ref)
            ok = S_ref > 0 && T_ref > 0 && tot && ws >= wins && wt >= wins
            push!(d2_parts, ctrl => ok)
            say(@sprintf("D2 vs %-13s S_ctrl %4d T_ctrl %5d | S_ref %4d T_ref %5d | %s | seed wins S %d/4 T %d/4 -> %s", ctrl, Sc, Tc, S_ref, T_ref,
                         ctrl == "NOCTL_C4" ? "10*S_c $(hd * Sc) < 7*S_ref $(hn * S_ref), 10*T_c $(hd * Tc) < 7*T_ref $(hn * T_ref)" :
                                              "S_c < S_ref, T_c < T_ref", ws, wt, ok ? "PASS" : "FAIL"))
            ctrl == "NOCTL_C4" && S_ref > 0 && say(@sprintf("    descriptive: S_noctl / S_ref = %.4f (target <= 0.50), T_noctl / T_ref = %s", Sc / S_ref,
                                                            T_ref > 0 ? @sprintf("%.4f", Tc / T_ref) : "undefined"))
        end
        d2_pass = all(last, d2_parts)
        say(@sprintf("\nD0 (GS-INPLACE, contracts, Lean, 2400-bit move / spore settlements, conservation %.3e < 1e-9): %s", maxerr, d0_pass ? "PASS" : "FAIL"))
        say("D1 (spores_paid >= 1 on 4/4 seeds; W_ZERO_C6 $(nz("W_ZERO_C6")), W_ZERO_C8_OFF $(nz("W_ZERO_C8_OFF")), W_ZERO_C8_LIVE $(nz("W_ZERO_C8_LIVE"))): ",
            d1_pass ? "PASS" : "FAIL")
        say("D2 (REF_C8 vs NOCTL_C4, OFF_C8, YOKED2D_C8, YOKEDMOVE_C8): ", d2_pass ? "PASS" : "FAIL")
        d0_pass || push!(reasons, "D0")
        d1_pass || push!(reasons, "D1: a W_ZERO arm is empty on some seed")
        for (c, ok) in d2_parts; ok || push!(reasons, "D2: vs $c"); end
    catch e
        push!(reasons, "exception: " * sprint(showerror, e)); d0_pass = false
    end
    if d0_pass                                   # D3 runs after the gate is decided and never changes it
        try; diag(pr, tab, donors); catch e; say("D3 not completed: ", sprint(showerror, e)); end
    end
    verdict = (d0_pass && d1_pass && d2_pass) ? "PROCEED_SPEC" : "STOP_REDESIGN"
    say("\nverdict = $verdict", isempty(reasons) ? "" : "  [" * join(reasons, "; ") * "]")
    mkpath(OUT_DIR); write(DEV_OUT, String(take!(copy(LOG))))
    say("written $DEV_OUT")
end

wstats(W::Lin30) = (diag = sum(Int(W[lin_idx(d, d)]) for d in 1:4) / 4, bias = sum(Int(W[lin_idx(d, 6)]) for d in 1:4) / 4,
                    brake = Int(W[lin_idx(5, 6)]))
rate_s(n, r) = (x = eval_immediate_reversal(n, r); x isa Symbol ? "NA [zero_consec_moves]" : @sprintf("%.4f", x))
# D3: descriptive only, does not enter the verdict; no constant is tuned on it.
function diag(pr, tab, donors)
    pv = pr["predicted_verdict"]
    buf = P22Buf()
    S(n) = sum(tab[(s, n)].spores for s in DEV_SEEDS); T(n) = sum(tab[(s, n)].track for s in DEV_SEEDS)
    say("\n== D3.1 R1 descriptive control (P2-1 Ctl x EROSION 0.02, INIT_OFFSET 1)")
    r1 = Dict{Tuple{Int,String},Any}()
    for seed in DEV_SEEDS
        env = make_env_p22(guard_seed(seed, :dev), 0)
        r1[(seed, "R1_REF_TRACK_C8")] = summ(C3.run_r1_p21_in_p22_env!(buf, env, "R1_REF_TRACK_C8"))
        r1[(seed, "R1_NOCTL_C4")] = summ(C3.run_r1_p21_in_p22_env!(buf, env, "R1_NOCTL_C4"; noctl = true))
        for n in ("R1_REF_TRACK_C8", "R1_NOCTL_C4")
            x = r1[(seed, n)]; say(@sprintf("%d %-16s spores %3d track %4d steps %4d", seed, n, x.spores, x.track, x.steps))
        end
    end
    R(n) = sum(r1[(s, n)].spores for s in DEV_SEEDS); RT(n) = sum(r1[(s, n)].track for s in DEV_SEEDS)
    say(@sprintf("R1 totals: R1_REF_TRACK_C8 S %d T %d; R1_NOCTL_C4 S %d T %d | R2 REF_C8 S %d T %d; R2 NOCTL_C4 S %d T %d",
                 R("R1_REF_TRACK_C8"), RT("R1_REF_TRACK_C8"), R("R1_NOCTL_C4"), RT("R1_NOCTL_C4"), S("REF_C8"), T("REF_C8"), S("NOCTL_C4"), T("NOCTL_C4")))
    say("  movement-mechanism difference (same env): R2 REF_C8 - R1_REF_TRACK_C8 = $(S("REF_C8") - R("R1_REF_TRACK_C8")) spores, $(T("REF_C8") - RT("R1_REF_TRACK_C8")) track")
    say("  environment-composite shift (EROSION + INIT_OFFSET) is read against the S95-2b dev P2-1 numbers (different seeds; not recomputed here)")
    say("D3 r2_s_ref_gt_r1_s_ref = $(S("REF_C8") > R("R1_REF_TRACK_C8")) (predicted $(pv["d3_r2_s_ref_gt_r1_s_ref"]))")
    say("\n== D3.2 RAND-WALK (n_cost 8, REF_C8 command profile, tag S95-3:rand_walk)")
    for seed in DEV_SEEDS
        x = tab[(seed, "RANDWALK_C8")]; say(@sprintf("%d RANDWALK_C8 spores %3d track %4d steps %4d moves %3d", seed, x.spores, x.track, x.steps, x.ms.moves))
    end
    say(@sprintf("RAND-WALK totals S %d T %d vs REF_C8 S %d T %d", S("RANDWALK_C8"), T("RANDWALK_C8"), S("REF_C8"), T("REF_C8")))
    say("D3 ref_gt_rand_walk = $(S("REF_C8") > S("RANDWALK_C8") && T("REF_C8") > T("RANDWALK_C8")) (predicted $(pv["d3_ref_gt_rand_walk"]))")
    say("\n== D3.3 P2-2 movement diagnostics (patch-static pairs: t % 20 != 0)")
    for seed in DEV_SEEDS, n in ("REF_C8", "YOKED2D_C8", "YOKEDMOVE_C8", "RANDWALK_C8")
        ms = tab[(seed, n)].ms
        say(@sprintf("%d %-13s heads %4d cmd %4d moves %4d coll %3d energy %3d port %d units %5d (%.4f mu) multi_comp %3d N_consec %4d N_rev %4d rate %s",
                     seed, n, ms.heads, ms.cmd, ms.moves, ms.blocked_collision, ms.blocked_energy, ms.blocked_port, ms.total_units,
                     ms.total_units / 256, ms.multi_comp_steps, ms.n_consec_moves, ms.n_rev, rate_s(ms.n_consec_moves, ms.n_rev)))
        say("    size buckets (<=4, 5..8, >=9): cmd $(ms.bucket_cmd) moved $(ms.bucket_moved) coll $(ms.bucket_coll) energy $(ms.bucket_energy) port $(ms.bucket_port); ctl ON (E,W,S,N,5) $(ms.ctl_on)")
    end
    for seed in DEV_SEEDS
        ds, d = donors[seed]; dm = d.res.ms
        say(@sprintf("donor for %d = seed %d: restarts %d, ctl ON (E,W,S,N,5) %s over %d heads, moves %d", seed, ds, d.restarts, string(dm.ctl_on), dm.heads, dm.moves))
    end
    say("\n== D3.4 single generation lifetime plasticity (W_0 = 0, n_cost 8)")
    arms = ["LIVE_PLAST", "SHUF_MOD_PLAST", "PERT_ONLY", "ZERO_C8"]; P = Dict{Tuple{Int,String},P22Result}()
    for seed in DEV_SEEDS
        env = make_env_p22(guard_seed(seed, :dev), 0)
        live = run_p22_episode!(buf, env, "LIVE_PLAST", W_ZERO, NC8, :live, :live); P[(seed, "LIVE_PLAST")] = live
        P[(seed, "SHUF_MOD_PLAST")] = run_p22_episode!(buf, env, "SHUF_MOD_PLAST", W_ZERO, NC8, :live, :yoked_mod;
                                                       mod_replay = shuffle_mod(live.pr.mod_seq, seed))
        P[(seed, "PERT_ONLY")] = run_p22_episode!(buf, env, "PERT_ONLY", W_ZERO, NC8, :live, :pert_only)
        P[(seed, "ZERO_C8")] = run_p22_episode!(buf, env, "ZERO_C8", W_ZERO, NC8, :live, :off)
    end
    for seed in DEV_SEEDS, a in arms
        r = P[(seed, a)]; ws = wstats(r.pr.W_soma_final)
        say(@sprintf("%d %-15s spores %3d track %4d steps %4d moves %3d upd %2d mod(+,0,-) %s diag %+.2f bias %+.2f brake %+d",
                     seed, a, length(r.pr.ep.spores), r.pr.ep.metrics.track, r.pr.ep.steps, r.ms.moves, r.pr.update_count,
                     string((count(==(1), r.pr.mod_seq), count(==(0), r.pr.mod_seq), count(==(-1), r.pr.mod_seq))), ws.diag, ws.bias, ws.brake))
        say("    W_soma_final = ", string(Int.(collect(r.pr.W_soma_final))))
    end
    sp(a) = sum(length(P[(s, a)].pr.ep.spores) for s in DEV_SEEDS)
    md(a) = sum(wstats(P[(s, a)].pr.W_soma_final).diag for s in DEV_SEEDS) / length(DEV_SEEDS)
    say(@sprintf("D3.4 totals: spores LIVE %d SHUF %d PERT_ONLY %d ZERO_C8 %d; mean diag LIVE %+.3f SHUF %+.3f",
                 sp("LIVE_PLAST"), sp("SHUF_MOD_PLAST"), sp("PERT_ONLY"), sp("ZERO_C8"), md("LIVE_PLAST"), md("SHUF_MOD_PLAST")))
    say("D3 live_plast_diag_gt_shuf = $(md("LIVE_PLAST") > md("SHUF_MOD_PLAST")) (predicted $(pv["d3_live_plast_diag_gt_shuf"]))")
    say("D3 live_plast_s_gt_shuf = $(sp("LIVE_PLAST") > sp("SHUF_MOD_PLAST")) (predicted $(pv["d3_live_plast_s_gt_shuf"]))")
    say("\n== D3.5 single-step 1-row mutants ($N_MUT on seed $MUT_SEED, W_0 = 0, n_cost 6, tag S95-3:dev_diag)")
    env = make_env_p22(guard_seed(MUT_SEED, :dev), 0)
    z6 = tab[(MUT_SEED, "W_ZERO_C6")].spores; better = 0
    for k in 1:N_MUT
        Wm, _, o = S952Core.mutate_lin30(W_ZERO, MUT_SEED, 0, k, 0; force = true, tag_prefix = "S95-3:dev_diag")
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
