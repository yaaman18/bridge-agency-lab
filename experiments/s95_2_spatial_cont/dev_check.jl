# S95-2 dev check (D-S95-2-SPATIAL-CONTINUOUS.md r1.1 §3, §4.5 NC-S4 / NC-S13 parts; dev_predictions.toml).
#   julia --project=. experiments/s95_2_spatial_cont/dev_check.jl --mode gs_inplace   synthetic seed 959997 only
#   julia --project=. experiments/s95_2_spatial_cont/dev_check.jl --mode run          once, after experiments/freeze-s95-2-dev.txt
# Seeds: GS 959997; dev 959201..959204 (only under --mode run, behind the freeze check); the evaluation seeds 952001..952024
# and the reserve 959205..959208 are refused by guard_seed in every mode.

const HERE = @__DIR__
const LAB = normpath(joinpath(HERE, "..", ".."))
include(joinpath(HERE, "s95_2_core.jl"))
using .S952Core
import .S952Core: SC
using SHA
using TOML
using Printf

const GS_SEED = 959997
const DEV_SEEDS = [959201, 959202, 959203, 959204]
const DIAG_SEED = 959201
const REFUSED = vcat(collect(952001:952024), collect(959205:959208))
const PREDICTIONS = joinpath(HERE, "dev_predictions.toml")
const FREEZE = joinpath(LAB, "experiments", "freeze-s95-2-dev.txt")
const OUT_DIR = joinpath(HERE, "out")
const DEV_OUT = joinpath(OUT_DIR, "dev_check.out")
const GS_OUT = joinpath(OUT_DIR, "gs_inplace.out")
const P2B_REL = "experiments/s95_2_spatial_cont/species_aue_2d_p2b.toml"
const FREEZE_REQUIRED = ["experiments/s95_2_spatial_cont/dev_predictions.toml", P2B_REL,
                         "experiments/s95_2_spatial_cont/dev_check.jl", "experiments/s95_2_spatial_cont/s95_2_core.jl"]
const NOCTL_ARM = SC.Arm("NOCTL_C4", SC.CIRCUIT_NOCTL, :live)

function guard_seed(seed::Integer, mode::Symbol)
    seed in REFUSED && error("SEED-GUARD: seed $seed is never run by dev_check.jl")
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
    r = pr["representation"]; g = pr["gates"]; s = pr["seeds"]
    ok = r["organ_type"] == "spatial_cont_lin30" && r["n_params"] == N_PARAMS && r["q_scale"] == Q_SCALE && r["w_max"] == W_MAX &&
         r["n_cost_cont"] == N_COST_CONT && r["n_cost_noctl"] == N_COST_NOCTL && r["u5_limit"] == U5_LIMIT &&
         r["u33_limit"] == U33_LIMIT && r["ih_k"] == IH_K && r["ih_half_span"] == IH_HALF_SPAN &&
         g["max_cons_err"] == 1e-9 && g["min_zero_c6_nonempty_seeds"] == 4 && g["require_s_ref_positive"] == true &&
         g["require_t_ref_positive"] == true && g["headroom_num"] == 7 && g["headroom_den"] == 10 && g["diag_n_mutants"] == 24 &&
         s["dev_seeds"] == DEV_SEEDS && s["gs_inplace_synthetic_seed"] == GS_SEED && s["diag_seed"] == DIAG_SEED &&
         pr["meta"]["species_id"] == S952Core.SPECIES_ID_P2B && pr["meta"]["phenomenal_claim"] == "not_certified" &&
         [sha for sha in values(pr["unchanged_refs"])] ⊆ [S952Core.SHA_S95_0_CORE, S952Core.SHA_PORT_CONTRACT, S952Core.SHA_SPECIES_V1] &&
         length(pr["unchanged_refs"]) == 3
    ok || error("CONFIG: dev_predictions.toml differs from the code constants")
    return pr
end

# ================================================================ unit tests (representation, sampler, mutation)
function unit_tests()
    res = Pair{String,Bool}[]
    t(name, ok) = (push!(res, name => ok); say(@sprintf("  %-66s %s", name, ok ? "PASS" : "FAIL")))
    ins = all_inputs()
    t("W_ZERO -> (1,1,1,1,0) on all 32 inputs", all(eval_lin30(W_ZERO, x) == (1, 1, 1, 1, 0) for x in ins))
    xb = zeros(Int, 14)
    t("W_REF_TRACK == SC.REF_TRACK on all 32 inputs",
      all(eval_lin30(W_REF_TRACK, x) == SC.eval_circuit!(xb, SC.REF_TRACK, x) for x in ins))
    t("W_ZERO == SC.CIRCUIT_NOCTL on all 32 inputs", all(eval_lin30(W_ZERO, x) == SC.eval_circuit!(xb, SC.CIRCUIT_NOCTL, x) for x in ins))
    # z in {-1, 0, +1} on every output: ctl_1..4 = (0, 1, 1), ctl_5 = (0, 0, 1); z made by the bias and by bias + weight
    zok = true
    for o in 1:5, z in -1:1
        exp = o <= 4 ? Int(z >= 0) : Int(z > 0)
        v = zeros(Int16, 30); v[lin_idx(o, 6)] = Int16(z)
        zok &= eval_lin30(Tuple(v), (0, 0, 0, 0, 0))[o] == exp
        v = zeros(Int16, 30); v[lin_idx(o, 6)] = Int16(-1024); v[lin_idx(o, o)] = Int16(1024 + z)   # 1025 is not allowed
        z == 1 && (v[lin_idx(o, 6)] = Int16(-1023); v[lin_idx(o, o)] = Int16(1024))
        inp = ntuple(k -> Int(k == o), 5)
        zok &= eval_lin30(Tuple(v), inp)[o] == exp && eval_lin30(Tuple(v), (0, 0, 0, 0, 0))[o] == 0
        for oo in 1:5; oo == o || (zok &= eval_lin30(Tuple(v), inp)[oo] == (oo <= 4 ? 1 : 0)); end
    end
    t("z = -1, 0, +1 on all 5 outputs (ctl_1..4 = 0,1,1; ctl_5 = 0,0,1)", zok)
    wmax = ntuple(_ -> Int16(1024), 30); wmin = ntuple(_ -> Int16(-1024), 30)
    t("extremes: |z| <= 6144 exact (all +1024 / all -1024)", eval_lin30(wmax, (1, 1, 1, 1, 1)) == (1, 1, 1, 1, 1) &&
      eval_lin30(wmin, (1, 1, 1, 1, 1)) == (0, 0, 0, 0, 0) && validate_lin30(wmax) && validate_lin30(wmin))
    # rejections
    r = true
    r &= caught(() -> validate_lin30_any(Tuple(zeros(Int16, 29))), "LIN30")
    r &= caught(() -> validate_lin30_any(Tuple(zeros(Int16, 31))), "LIN30")
    r &= caught(() -> validate_lin30_any(zeros(Int16, 30)), "LIN30")
    r &= caught(() -> validate_lin30_any(Tuple(zeros(Int32, 30))), "LIN30")
    for bad in (Int16(1025), Int16(-1025)), k in (1, 30)
        v = zeros(Int16, 30); v[k] = bad; r &= caught(() -> validate_lin30(Tuple(v)), "LIN30")
    end
    r &= caught(() -> eval_lin30(W_ZERO, (0, 0, 2, 0, 0)), "LIN30") && caught(() -> eval_lin30(W_ZERO, (0, 0, 0, 0, -1)), "LIN30")
    r &= caught(() -> mutate_lin30(Tuple(setindex!(zeros(Int16, 30), Int16(1025), 7)), GS_SEED, 0, 1, 1; force = true), "LIN30")
    t("rejects length 29/31, Vector, Int32, |W| = 1025, input 2 / -1", r)
    # clamp
    t("apply_delta clamp: 1024+5 -> 1024, -1024-5 -> -1024, 1000+64 -> 1024, 0+64 -> 64, 0-64 -> -64",
      apply_delta(Int16(1024), 5) == 1024 && apply_delta(Int16(-1024), -5) == -1024 && apply_delta(Int16(1000), 64) == 1024 &&
      apply_delta(Int16(0), 64) == 64 && apply_delta(Int16(0), -64) == -64 && apply_delta(Int16(-1000), -64) == -1024)
    # forced sampler boundaries (NC-S13)
    seq(a0, a1) = att -> att == 0 ? UInt32(a0) : UInt32(a1)
    t("U33: u = 4294967291 accepted at attempt 0 (value +16)", draw_u33_from(seq(4294967291, 0)) == (4294967291 % 33 - 16, 0) &&
      draw_u33_from(seq(4294967291, 0))[1] == 16)
    t("U33: u = 4294967292..4294967295 rejected -> attempt 1",
      all(draw_u33_from(seq(u, 32)) == (16, 1) for u in 4294967292:4294967295))
    t("U33: u = 0 -> -16, u = 32 -> +16, u = 33 -> -16 (attempt 0)",
      draw_u33_from(seq(0, 1)) == (-16, 0) && draw_u33_from(seq(32, 1)) == (16, 0) && draw_u33_from(seq(33, 1)) == (-16, 0))
    t("U5: u = 4294967294 accepted at attempt 0 (row 5)", draw_row_from(seq(4294967294, 0)) == (5, 0))
    t("U5: u = 4294967295 rejected -> attempt 1 (u = 7 -> row 3)", draw_row_from(seq(4294967295, 7)) == (3, 1))
    t("U5: u = 0 -> row 1, u = 4 -> row 5", draw_row_from(seq(0, 1)) == (1, 0) && draw_row_from(seq(4, 1)) == (5, 0))
    # mutation on the synthetic seed: unselected rows unchanged, |delta| <= 64, the gate = the top bit, rows 1..5 all reached
    mok = true; gate_ok = true; nmut = 0; rows = zeros(Int, 5); maxd = 0
    for slot in 1:400
        ch, mut, o = mutate_lin30(W_ZERO, GS_SEED, 0, slot, 1)
        ug = SC.derive_u32("S95-2:mut_gate", GS_SEED, 0, slot, 1)
        gate_ok &= mut == ((ug >> 31) == 0)
        if mut
            nmut += 1; rows[o] += 1
            for oo in 1:5, j in 1:6
                d = Int(ch[lin_idx(oo, j)]); oo == o ? (maxd = max(maxd, abs(d))) : (mok &= d == 0)
            end
            # recompute the selected row by hand
            o2, _ = draw_row_from(att -> SC.derive_u32("S95-2:mut_row", GS_SEED, 0, slot, 1, att)); mok &= o2 == o
            for j in 1:6
                d = sum(draw_u33_from(att -> SC.derive_u32("S95-2:mut_val", GS_SEED, 0, slot, 1, o, j, m, att))[1] for m in 1:4)
                mok &= Int(ch[lin_idx(o, j)]) == d
            end
        else
            mok &= ch === W_ZERO && o == 0
        end
    end
    t("mutate (400 slots): gate = top bit, unselected 24 entries unchanged, hand recompute", gate_ok && mok && maxd <= 64)
    say(@sprintf("    mutated %d / 400, rows %s, max |delta| %d", nmut, string(rows), maxd))
    t("mutate: every row 1..5 reached, mutated share in [0.40, 0.60] (descriptive sanity)", all(>(0), rows) && 0.40 <= nmut / 400 <= 0.60)
    cl = true
    for slot in 1:40
        for (P, lim) in ((wmax, 1024), (wmin, -1024))
            ch, _, o = mutate_lin30(P, GS_SEED, 0, slot, 1; force = true)
            for j in 1:6
                d = sum(draw_u33_from(att -> SC.derive_u32("S95-2:mut_val", GS_SEED, 0, slot, 1, o, j, m, att))[1] for m in 1:4)
                cl &= Int(ch[lin_idx(o, j)]) == clamp(lim + d, -1024, 1024)
            end
            for oo in 1:5, j in 1:6; oo == o || (cl &= ch[lin_idx(oo, j)] == P[lin_idx(oo, j)]); end
        end
    end
    t("mutate clamp at W = +1024 / -1024 (forced, 40 slots each)", cl)
    ch1 = mutate_lin30(W_ZERO, GS_SEED, 0, 3, 1; force = true); ch2 = mutate_lin30(W_ZERO, GS_SEED, 0, 3, 1; force = true)
    ch3 = mutate_lin30(W_ZERO, GS_SEED, 0, 3, 1; force = true, tag_prefix = "S95-2:dev_diag")
    t("mutate deterministic, tag_prefix separates the streams", ch1 == ch2 && ch1[1] != ch3[1])
    return res
end

# ================================================================ in-place vs deepcopy reference
snap(s, w, inp, out, sp) = (s, copy(w.A), copy(w.B), copy(w.C), (w.port.reservoir, w.port.inflow, w.port.outflow), (w.t, w.born, w.died),
                            inp, out, sp)
bits_eq(a::Vector{Float64}, b::Vector{Float64}) = length(a) == length(b) && reinterpret(UInt64, a) == reinterpret(UInt64, b)
function snap_eq(x, y)
    x[1] == y[1] || return false
    (bits_eq(x[2], y[2]) && bits_eq(x[3], y[3]) && x[4] == y[4]) || return false
    all(k -> x[5][k] === y[5][k], 1:3) || return false
    (x[6] == y[6] && x[7] == y[7] && x[8] == y[8]) || return false
    (x[9] === nothing) == (y[9] === nothing) || return false
    return x[9] === nothing || SC.same_rec(x[9], y[9])
end
function metrics_eq(a::SC.Metrics, b::SC.Metrics)
    for f in fieldnames(SC.Metrics)
        x = getfield(a, f); y = getfield(b, f)
        if x isa Vector{Float64}; bits_eq(x, y) || return false
        elseif x isa Float64; x === y || return false
        else; x == y || return false
        end
    end
    return true
end
result_eq(a::SC.EpResult, b::SC.EpResult) =
    a.steps == b.steps && length(a.spores) == length(b.spores) && all(SC.same_rec(x, y) for (x, y) in zip(a.spores, b.spores)) &&
    a.deferred == b.deferred && a.vis_rec == b.vis_rec && a.max_cons_err === b.max_cons_err && metrics_eq(a.metrics, b.metrics) &&
    a.final_digest == b.final_digest
function compare_inplace(buf, env, name, W, nc, vm, yk, snaps)
    k = Ref(0); bad = Ref(0); first_bad = Ref(-1)
    r = run_cont_episode!(buf, env, name, W, nc, vm; yoked = yk, obs = (s, w, inp, out, sp) -> begin
        k[] += 1
        ok = k[] <= length(snaps) && snap_eq(snap(s, w, inp, out, sp), snaps[k[]])
        ok || (bad[] += 1; first_bad[] < 0 && (first_bad[] = s))
    end)
    return (r = r, steps_ok = k[] == length(snaps), bad = bad[], first_bad = first_bad[])
end
function bit_eq_check(buf, env, name, W, nc, vm; yk = nothing)
    snaps = Any[]
    rr = run_cont_deepcopy_ref(env, name, W, nc, vm; yoked = yk, obs = (s, w, inp, out, sp) -> push!(snaps, snap(s, w, inp, out, sp)))
    c = compare_inplace(buf, env, name, W, nc, vm, yk, snaps)
    return (eq = c.steps_ok && c.bad == 0 && result_eq(c.r, rr), ref = rr, snaps = snaps, bad = c.bad, first_bad = c.first_bad)
end
function step_digest(f)
    ctx = SHA.SHA256_CTX()
    r = f((s, w, inp, out, sp) -> SC.digest_step!(ctx, s, w, inp, out, sp))
    return (bytes2hex(SHA.digest!(ctx)), r.steps, length(r.spores), r.final_digest)
end
const ORDER = ["W_ZERO_C6", "W_REF_TRACK_C6", "NOCTL_C4"]
run_named(buf, env, name, obs) =
    name == "W_ZERO_C6" ? run_cont_episode!(buf, env, name, W_ZERO, N_COST_CONT, :live; obs = obs) :
    name == "W_REF_TRACK_C6" ? run_cont_episode!(buf, env, name, W_REF_TRACK, N_COST_CONT, :live; obs = obs) :
    name == "NOCTL_C4" ? SC.run_episode!(buf, env, NOCTL_ARM; obs = obs) : error("arm $name")
arm_digests(env, order, buf) = Dict(n => step_digest(obs -> run_named(buf, env, n, obs)) for n in order)

# ================================================================ --mode gs_inplace
function gs_inplace(; expected_p2b_sha = nothing)
    say("== S95-2 GS-INPLACE (synthetic seed $GS_SEED only), threads = $(Threads.nthreads()), julia $(VERSION)")
    say("phenomenal_claim = not_certified")
    verify_contracts!(; expected_p2b_sha = expected_p2b_sha)
    say("contracts: s95_0_core.jl / port_mapping_contract.toml / species_aue_2d.toml sha256 match; species_aue_2d_p2b.toml sha256 ",
        sha_file(S952Core.PATH_SPECIES_P2B), expected_p2b_sha === nothing ? " (fields checked)" : " (== frozen, fields checked)")
    config_from_toml()
    say("config: dev_predictions.toml [representation] / [gates] / [seeds] match the code constants")
    contract_nc = caught(() -> verify_contracts!(; expected_p2b_sha = "0"^64), "CONTRACT")
    verify_contracts!(; expected_p2b_sha = expected_p2b_sha)
    say("  NC: a wrong expected p2b sha256 is refused: $contract_nc")
    say("-- unit tests")
    ut = unit_tests()
    ut_ok = all(last, ut)
    env = SC.make_env(guard_seed(GS_SEED, :gs), 0)
    say("env: d = $(join(SC.DIR_NAMES[d] for d in env.dirs)), center(0) = $(env.centers[1]), init body $(SC.init_body_sites(env.dirs[1]))")
    buf = SC.SimBuf()
    say("-- in-place vs deepcopy reference (all 1000 steps, full state, every spore record)")
    donor = SC.make_donor(env; buf = buf)
    yk = SC.YokedInput(donor.vis_rec, SC.yoked_shift(env.seed, env.g, 1))
    cases = [("W_ZERO_C6", W_ZERO, N_COST_CONT, :live, nothing), ("W_REF_TRACK_C6", W_REF_TRACK, N_COST_CONT, :live, nothing),
             ("W_REF_TRACK_C6/OFF", W_REF_TRACK, N_COST_CONT, :off, nothing), ("W_REF_TRACK_C6/YOKED", W_REF_TRACK, N_COST_CONT, :yoked, yk)]
    res = Dict{String,Any}()
    for (n, W, nc, vm, y) in cases
        r = bit_eq_check(buf, env, n, W, nc, vm; yk = y); res[n] = r
        say(@sprintf("  %-22s steps %4d  spores %3d  deferred %d  track %4d  max_cons_err %.3e  bit_eq %s%s", n, r.ref.steps,
                     length(r.ref.spores), r.ref.deferred, r.ref.metrics.track, r.ref.max_cons_err, r.eq,
                     r.eq ? "" : "  (first mismatch at step $(r.first_bad), $(r.bad) steps)"))
    end
    req_eq = res["W_ZERO_C6"].eq && res["W_REF_TRACK_C6"].eq
    extra_eq = res["W_REF_TRACK_C6/OFF"].eq && res["W_REF_TRACK_C6/YOKED"].eq
    nsettle = sum(length(r.ref.spores) for r in values(res))
    nonvac = length(res["W_ZERO_C6"].ref.spores) > 0 && length(res["W_REF_TRACK_C6"].ref.spores) > 0
    say("bit_eq (W_ZERO_C6, W_REF_TRACK_C6) = $req_eq; extra (OFF, YOKED) = $extra_eq; settlements verified at 2400 bits in both engines: $nsettle; both required arms emit >= 1 spore: $nonvac")
    # cross-engine identity with the frozen circuit engine: same outputs and same cost -> the same bits
    say("-- identity with the frozen S95-0 circuit engine (same Ctl on all 32 inputs, same n_cost)")
    xz = step_digest(obs -> run_cont_episode!(buf, env, "W_ZERO_C4", W_ZERO, N_COST_NOCTL, :live; obs = obs))
    xn = step_digest(obs -> SC.run_episode!(buf, env, NOCTL_ARM; obs = obs))
    xr = step_digest(obs -> run_cont_episode!(buf, env, "W_REF_TRACK_C5", W_REF_TRACK, 5, :live; obs = obs))
    xt = step_digest(obs -> SC.run_episode!(buf, env, SC.Arm("REF_TRACK", SC.REF_TRACK, :live); obs = obs))
    id_ok = xz == xn && xr == xt
    say("  W_ZERO (n_cost 4) == CIRCUIT_NOCTL: $(xz == xn)  [$(xz[1][1:16]) steps $(xz[2]) spores $(xz[3])]")
    say("  W_REF_TRACK (n_cost 5) == REF_TRACK: $(xr == xt)  [$(xr[1][1:16]) steps $(xr[2]) spores $(xr[3])]")
    say("-- arm order reversal on one shared buffer: $(ORDER) vs reverse")
    sh = SC.SimBuf()
    dfwd = arm_digests(env, ORDER, sh); drev = arm_digests(env, reverse(ORDER), sh)
    rev_eq = all(dfwd[n] == drev[n] for n in ORDER)
    distinct = length(unique(first(dfwd[n]) for n in ORDER)) == length(ORDER)
    for n in ORDER
        say(@sprintf("  %-16s %s  steps %4d spores %3d  fwd==rev %s", n, dfwd[n][1][1:16], dfwd[n][2], dfwd[n][3], dfwd[n] == drev[n]))
    end
    say("arm_order_reversal_eq = $rev_eq  (3 arm digests distinct: $distinct)")
    say("-- negative controls")
    sn = deepcopy(res["W_REF_TRACK_C6"].snaps); j = cld(length(sn), 2)
    sn[j][2][1] = reinterpret(Float64, reinterpret(UInt64, sn[j][2][1]) ⊻ 0x1)
    c = compare_inplace(buf, env, "W_REF_TRACK_C6", W_REF_TRACK, N_COST_CONT, :live, nothing, sn)
    nc1 = c.bad == 1 && c.first_bad == sn[j][1]
    say("  NC: one flipped bit of A in the reference at step $(sn[j][1]) found at exactly that step: $nc1")
    nc2 = all(s -> caught(() -> guard_seed(s, :gs), "SEED-GUARD"), [959201, 959204, 952001, 952016, 952024, 959205, 959208])
    say("  NC: seed guard refuses 959201/959204/952001/952016/952024/959205/959208 in gs mode: $nc2")
    nc3 = caught(() -> run_cont_episode!(buf, env, "x", W_ZERO, N_COST_CONT, :yoked), "ENGINE") &&
          caught(() -> run_cont_episode!(buf, env, "x", W_ZERO, N_COST_CONT, :live; yoked = yk), "ENGINE") &&
          caught(() -> run_cont_episode!(buf, env, "x", W_ZERO, 0, :live), "ENGINE")
    say("  NC: engine refuses :yoked without input, input without :yoked, n_cost 0: $nc3")
    maxerr = maximum(r.ref.max_cons_err for r in values(res))
    pass = contract_nc && ut_ok && req_eq && extra_eq && nonvac && id_ok && rev_eq && distinct && nc1 && nc2 && nc3 && maxerr < 1e-9
    say(@sprintf("max conservation error %.3e (< 1e-9)", maxerr))
    say("GS-INPLACE: ", pass ? "PASS" : "FAIL")
    return (pass = pass, nsettle = nsettle)
end

# ================================================================ --mode run (once, after the freeze)
function verify_freeze()
    isfile(FREEZE) || error("FREEZE: $FREEZE missing")
    lines = filter(l -> !isempty(strip(l)) && !startswith(strip(l), "#"), readlines(FREEZE))
    seen = Dict{String,String}()
    for l in lines
        m = match(r"^([0-9a-f]{64})  (\S+)$", l); m === nothing && error("FREEZE: malformed line $(repr(l))")
        p = joinpath(LAB, m[2]); isfile(p) || error("FREEZE: $(m[2]) missing")
        sha_file(p) == m[1] || error("FREEZE: sha256 of $(m[2]) differs from the frozen $(m[1])")
        say("FREEZE OK  $(m[2])"); seen[m[2]] = m[1]
    end
    for r in FREEZE_REQUIRED; haskey(seen, r) || error("FREEZE: $r not frozen"); end
    return seen[P2B_REL]
end
summ(r) = (spores = length(r.spores), track = r.metrics.track, rate = r.metrics.track / SC.T_GEN, steps = r.steps,
           err = r.max_cons_err, digest = r.final_digest, deferred = r.deferred)
function run_dev()
    isfile(DEV_OUT) && error("DEV-ONCE: $DEV_OUT exists; the dev seeds are run once only")
    say("== S95-2 dev (CONT_LIN30), seeds $(DEV_SEEDS), julia $(VERSION)")
    say("phenomenal_claim = not_certified")
    d0_pass = false; d1_pass = false; d2_pass = false; reasons = String[]
    try
        p2b_sha = verify_freeze()
        pr = config_from_toml()
        gs = gs_inplace(; expected_p2b_sha = p2b_sha)
        gs.pass || error("GS-INPLACE failed")
        for s in DEV_SEEDS; guard_seed(s, :dev); end
        buf = SC.SimBuf(); tab = Dict{Tuple{Int,String},Any}()
        for seed in DEV_SEEDS
            env = SC.make_env(seed, 0)
            tab[(seed, "W_ZERO_C6")] = summ(run_cont_episode!(buf, env, "W_ZERO_C6", W_ZERO, N_COST_CONT, :live))
            tab[(seed, "W_REF_TRACK_C6")] = summ(run_cont_episode!(buf, env, "W_REF_TRACK_C6", W_REF_TRACK, N_COST_CONT, :live))
            tab[(seed, "NOCTL_C4")] = summ(SC.run_episode!(buf, env, NOCTL_ARM))
        end
        say("\n== per seed x policy (Gen 0, 1 individual, 1000 steps)")
        for seed in DEV_SEEDS, n in ORDER
            x = tab[(seed, n)]
            say(@sprintf("%d %-15s spores_paid %3d  track_steps %4d  centroid_track_rate %.4f  steps %4d  deferred %d  max_cons_err %.3e  final_digest %s",
                         seed, n, x.spores, x.track, x.rate, x.steps, x.deferred, x.err, x.digest))
        end
        S(n) = sum(tab[(s, n)].spores for s in DEV_SEEDS); T(n) = sum(tab[(s, n)].track for s in DEV_SEEDS)
        say("\n== 4-seed totals")
        for n in ORDER
            say(@sprintf("%-15s spores_paid %4d  track_steps %5d  centroid_track_rate %.4f  max_cons_err %.3e", n, S(n), T(n),
                         T(n) / (SC.T_GEN * length(DEV_SEEDS)), maximum(tab[(s, n)].err for s in DEV_SEEDS)))
        end
        maxerr = maximum(x.err for x in values(tab))
        d0_pass = gs.pass && maxerr < pr["gates"]["max_cons_err"]
        zs = [tab[(s, "W_ZERO_C6")].spores for s in DEV_SEEDS]
        d1_pass = all(s >= 1 for s in zs)
        S_ref = S("W_REF_TRACK_C6"); T_ref = T("W_REF_TRACK_C6"); S_noctl = S("NOCTL_C4"); T_noctl = T("NOCTL_C4")
        hn = pr["gates"]["headroom_num"]; hd = pr["gates"]["headroom_den"]
        d2_pass = (S_ref > 0) && (T_ref > 0) && (hd * S_noctl < hn * S_ref) && (hd * T_noctl < hn * T_ref)
        say(@sprintf("\nD0 (GS-INPLACE, contracts, conservation %.3e < 1e-9): %s", maxerr, d0_pass ? "PASS" : "FAIL"))
        say("D1 (W_ZERO_C6 spores_paid >= 1 on 4/4 seeds; per seed $(zs)): ", d1_pass ? "PASS" : "FAIL")
        say("D2 (S_ref $S_ref > 0, T_ref $T_ref > 0, 10*S_noctl $(10S_noctl) < 7*S_ref $(7S_ref), 10*T_noctl $(10T_noctl) < 7*T_ref $(7T_ref)): ",
            d2_pass ? "PASS" : "FAIL")
        S_ref > 0 && say(@sprintf("    descriptive: S_noctl / S_ref = %.4f, T_noctl / T_ref = %s; W_ZERO_C6 / NOCTL_C4 spores = %s",
                                  S_noctl / S_ref, T_ref > 0 ? @sprintf("%.4f", T_noctl / T_ref) : "undefined",
                                  S_noctl > 0 ? @sprintf("%.4f", S("W_ZERO_C6") / S_noctl) : "undefined"))
        d1_pass || push!(reasons, "D1: W_ZERO_C6 empty on some seed")
        d2_pass || push!(reasons, "D2: headroom inequality not met")
        d0_pass || push!(reasons, "D0")
    catch e
        push!(reasons, "exception: " * sprint(showerror, e)); d0_pass = false
    end
    if d0_pass                                   # D3 runs after the gate is decided and never changes it
        try; diag(config_from_toml()); catch e; say("D3 not completed: ", sprint(showerror, e)); end
    end
    verdict = (d0_pass && d1_pass && d2_pass) ? "PROCEED_SPEC" : "STOP_REDESIGN"
    say("\nverdict = $verdict", isempty(reasons) ? "" : "  [" * join(reasons, "; ") * "]")
    mkpath(OUT_DIR); write(DEV_OUT, String(take!(copy(LOG))))
    say("written $DEV_OUT")
end

# D3: descriptive only, does not enter the verdict.
function diag(pr)
    n = pr["gates"]["diag_n_mutants"]
    env = SC.make_env(guard_seed(DIAG_SEED, :dev), 0); buf = SC.SimBuf()
    base = eval_lin30(W_ZERO, (0, 0, 0, 0, 0))
    say("\n== D3 descriptive: $n forced 1-row mutants of W_ZERO (tag S95-2:dev_diag, seed $DIAG_SEED, g 0, emit_seq 1), n_cost 6, live")
    n_all4 = 0; n_resp = 0; n_emit = 0; rows = zeros(Int, 5)
    for slot in 1:n
        W, mut, o = mutate_lin30(W_ZERO, DIAG_SEED, 0, slot, 1; force = true, tag_prefix = "S95-2:dev_diag")
        mut || error("DIAG: force did not mutate")
        rows[o] += 1
        a0 = eval_lin30(W, (0, 0, 0, 0, 0)); a1 = eval_lin30(W, (0, 0, 0, 0, 1))
        all4 = all(a0[k] == 1 && a1[k] == 1 for k in 1:4)
        ndiff = Ref(0); outs = Set{NTuple{5,Int}}()
        r = run_cont_episode!(buf, env, "DIAG_$slot", W, N_COST_CONT, :live; obs = (s, w, inp, out, sp) -> begin
            c = (out[1], out[2], out[3], out[4], out[5]); push!(outs, c); c == base || (ndiff[] += 1)
        end)
        n_all4 += all4; n_resp += ndiff[] >= 1; n_emit += length(r.spores) >= 1
        say(@sprintf("  slot %2d row %d  row W = %s  all4_on_at_zero_vis %-5s  spores_paid %3d  steps %4d  heads_differing_from_W0 %4d  distinct_outputs %d",
                     slot, o, string(Int.(collect(W[lin_idx(o, 1):lin_idx(o, 6)]))), all4, length(r.spores), r.steps, ndiff[], length(outs)))
    end
    pv = pr["predicted_verdict"]
    say(@sprintf("D3 all4_on_at_zero_vis %d/%d = %.3f (predicted range %s); differing-head mutants %d/%d = %.3f (predicted ~0.15..0.60); spore emitters %d/%d (predicted >= %d); rows %s",
                 n_all4, n, n_all4 / n, string(pv["d3_diag_all4_on_range"]), n_resp, n, n_resp / n, n_emit, n, pv["d3_diag_nonempty_min"], string(rows)))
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
