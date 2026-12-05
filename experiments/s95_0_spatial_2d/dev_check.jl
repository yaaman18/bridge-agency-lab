# S95-0 dev check (D-S95-0-SPATIAL-2D.md r1.1 §5, §6.1; dev_predictions.toml).
#   julia -t 12 experiments/s95_0_spatial_2d/dev_check.jl --gs-inplace-only   GS-INPLACE on the synthetic seed 959999 only
#   julia -t 12 experiments/s95_0_spatial_2d/dev_check.jl --run-dev           once, after experiments/freeze-s95-0-dev.txt
# Seeds: GS 959999; dev 959001..959004 (only under --run-dev, behind the freeze check); the evaluation seeds 950001..950024
# are refused by guard_seed in every mode.

const HERE = @__DIR__
const LAB = normpath(joinpath(HERE, "..", ".."))
include(joinpath(HERE, "s95_0_core.jl"))
using .S950Core
import .S950Core as SC
using SHA
using TOML
using Printf

const GS_SEED = 959999
const DEV_SEEDS = [959001, 959002, 959003, 959004]
const EVAL_RANGE = 950001:950024
const SPECIES = joinpath(HERE, "species_aue_2d.toml")
const CONTRACT = joinpath(HERE, "port_mapping_contract.toml")
const PREDICTIONS = joinpath(HERE, "dev_predictions.toml")
const FREEZE = joinpath(LAB, "experiments", "freeze-s95-0-dev.txt")
const OUT_DIR = joinpath(HERE, "out")
const DEV_OUT = joinpath(OUT_DIR, "dev_check.out")
const GS_OUT = joinpath(OUT_DIR, "gs_inplace.out")
const FREEZE_REQUIRED = ["experiments/s95_0_spatial_2d/dev_predictions.toml", "experiments/s95_0_spatial_2d/dev_check.jl",
                         "experiments/s95_0_spatial_2d/s95_0_core.jl"]
const DEV_POLICIES = [("REF_TRACK", SC.REF_TRACK), ("REF_TRACK_NORET", SC.REF_TRACK_NORET), ("NOCTL", SC.CIRCUIT_NOCTL),
                      ("STATIC_HOLD", SC.STATIC_HOLD)]

function guard_seed(seed::Integer, mode::Symbol)
    seed in EVAL_RANGE && error("SEED-GUARD: evaluation seed $seed is never run by dev_check.jl")
    mode === :gs && seed != GS_SEED && error("SEED-GUARD: --gs-inplace-only runs only $GS_SEED (got $seed)")
    mode === :dev && !(seed in DEV_SEEDS) && error("SEED-GUARD: --run-dev runs only $(DEV_SEEDS) (got $seed)")
    return seed
end

const LOG = IOBuffer()
say(xs...) = (s = string(xs...); println(s); println(LOG, s); nothing)
chk(c::Bool, msg) = c || error(msg)
sha_file(p) = bytes2hex(open(sha256, p))

# ================================================================ 1. spec compatibility (rust/onelife-trm/src/spec.rs rules)
# A replica of SpeciesSpec::from_toml_bytes: comment stripping outside strings, [section] prefixes, duplicate keys,
# required keys, quoted strings, flat string arrays (as BTreeSet), and the invariants.
function strip_comment(line::AbstractString)
    in_str = false; esc = false
    for (k, ch) in pairs(line)
        if in_str
            if esc; esc = false
            elseif ch == '\\'; esc = true
            elseif ch == '"'; in_str = false
            end
        elseif ch == '"'; in_str = true
        elseif ch == '#'; return line[1:prevind(line, k)]
        end
    end
    return line
end
function parse_str(raw)
    s = strip(raw)
    (startswith(s, "\"") && endswith(s, "\"") && length(s) >= 2) || error("SPEC-PARSE: expected quoted string, got $(repr(s))")
    return String(s[2:end-1])
end
function parse_set(raw)
    s = strip(raw)
    (startswith(s, "[") && endswith(s, "]")) || error("SPEC-PARSE: expected array, got $(repr(s))")
    inner = strip(s[2:end-1]); set = Set{String}()
    isempty(inner) && return set
    for item in split(inner, ','); t = strip(item); isempty(t) || push!(set, parse_str(t)); end
    return set
end
function spec_rs_parse(path)
    raw = read(path); text = String(copy(raw))
    isvalid(text) || error("SPEC-PARSE: non-UTF8 TOML")
    kv = Dict{String,String}(); section = ""
    for (ln, line) in enumerate(split(text, '\n'))
        clean = strip(strip_comment(line)); isempty(clean) && continue
        if startswith(clean, "[") && endswith(clean, "]"); section = strip(clean[2:end-1]); continue; end
        eq = findfirst('=', clean); eq === nothing && error("SPEC-PARSE: line $ln: expected key = value")
        k = strip(clean[1:eq-1]); v = strip(clean[eq+1:end])
        full = isempty(section) ? String(k) : "$section.$k"
        haskey(kv, full) && error("SPEC-PARSE: duplicate key $full")
        kv[full] = String(v)
    end
    req(k) = haskey(kv, k) ? kv[k] : error("SPEC-PARSE: missing required key $k")
    pc = parse_str(req("phenomenal_claim")); pc == "not_certified" || error("SPEC-INVARIANT: phenomenal_claim $pc")
    sg = parse(Float64, req("budget.step_granularity_sec")); (isfinite(sg) && sg > 0) || error("SPEC-INVARIANT: step_granularity_sec")
    bps = parse(UInt64, req("budget.ops_per_step")); bph = parse(UInt64, req("budget.ops_per_hour"))
    (bps > 0 && bph > 0) || error("SPEC-INVARIANT: budget caps must be positive")
    dr = parse(Float64, req("dormancy.upkeep_rate_per_slot")); (isfinite(dr) && dr > 0) || error("SPEC-INVARIANT: dormancy upkeep")
    ms = parse(UInt64, req("dormancy.max_slots"))
    return (species_id = parse_str(req("species_id")), spec_version = parse_str(req("spec_version")), substrate = parse_str(req("substrate")),
            individual_boundary = parse_str(req("individual_boundary")), organs = parse_set(req("allowed_organ_types")),
            ports_in = parse_set(req("ports.inputs")), ports_out = parse_set(req("ports.outputs")), mapping_spec_hash = parse_str(req("mapping_spec_hash")),
            phenomenal_claim = pc, max_slots = ms, spec_sha256 = bytes2hex(sha256(raw)))
end

function spec_compat()
    sp = spec_rs_parse(SPECIES)
    tsp = TOML.parsefile(SPECIES); con = TOML.parsefile(CONTRACT); pr = TOML.parsefile(PREDICTIONS)
    chk(sp.mapping_spec_hash == sha_file(CONTRACT), "SPEC: mapping_spec_hash $(sp.mapping_spec_hash) != sha256(port_mapping_contract.toml) $(sha_file(CONTRACT))")
    chk(sp.species_id == con["species_id"] == "AUE-2D-Spatial-P21", "SPEC: species_id")
    chk(con["phenomenal_claim"] == "not_certified" && pr["meta"]["phenomenal_claim"] == "not_certified", "SPEC: phenomenal_claim")
    ins = con["inputs"]["order"]; ctl = con["outputs"]["control_order"]; obs = con["outputs"]["observation_order"]
    chk(ins == ["s_E", "s_W", "s_S", "s_N", "s_intero"], "SPEC: input order")
    chk(ctl == ["ctl_E", "ctl_W", "ctl_S", "ctl_N", "ctl_retract"] && obs == ["alive", "constituents"], "SPEC: output order")
    chk(sp.ports_in == Set(ins) && length(ins) == 5, "SPEC: ports.inputs set != contract inputs")
    chk(sp.ports_out == Set(vcat(ctl, obs)) && length(sp.ports_out) == 7 == con["outputs"]["total_outputs"], "SPEC: ports.outputs set")
    chk(tsp["ports"]["inputs"] == ins && tsp["ports"]["outputs"] == vcat(ctl, obs), "SPEC: TOML port arrays differ from the contract order")
    for (k, n) in enumerate(ins); chk(con["inputs"]["index_$n"] == k, "SPEC: index_$n"); end
    for (k, n) in enumerate(ctl); chk(con["outputs"]["index_$n"] == k, "SPEC: index_$n"); end
    chk(con["inputs"]["r_sense_chebyshev"] == SC.R_SENSE && con["inputs"]["intero_theta_A"] == SC.INTERO_THETA_A, "SPEC: sense constants")
    chk(con["read_timing"] == "step_head_before_matter_step", "SPEC: read_timing")
    m = con["ctl_mapping_p21"]
    chk(m["activity_fixed"] == 1.0 && m["bind_selected"] == 1.0 && m["bind_unselected_retract_on"] == 0.0 &&
        m["bind_unselected_retract_off"] == 1.0 && m["center_threshold_chebyshev"] == 0.5, "SPEC: ctl_mapping_p21")
    e = pr["environment"]
    chk(e["W"] == SC.WW && e["H"] == SC.HH && e["reservoir"] == SC.RESERVOIR && e["spontaneous"] == false && e["t_gen"] == SC.T_GEN &&
        e["t_seg"] == SC.T_SEG && e["t_move"] == SC.T_MOVE && e["expected_moves"] == 49 && e["expected_turns"] == 3 &&
        e["patch_radius"] == 1 && e["patch_src_scale"] == SC.PATCH_SRC_SCALE && e["init_offset"] == SC.INIT_OFFSET &&
        e["r_sense"] == SC.R_SENSE && e["intero_theta_A"] == SC.INTERO_THETA_A && e["kc_life"] == SC.KC_LIFE &&
        e["p_edge"] == SC.P_EDGE && e["k_cells"] == SC.K_CELLS && e["k_rem_min"] == SC.K_REM_MIN && e["bigprec"] == SC.BIGPREC,
        "SPEC: dev_predictions [environment] differs from the code constants")
    dp = pr["dev_policies"]
    chk(dp["ref_track_edges"] == length(SC.REF_TRACK) == 5 && dp["ref_track_noret_edges"] == length(SC.REF_TRACK_NORET) == 4 &&
        dp["noctl_edges"] == length(SC.CIRCUIT_NOCTL) == 4 && dp["static_hold_edges"] == length(SC.STATIC_HOLD) == 0, "SPEC: dev edge counts")
    s = pr["seeds"]
    chk(s["dev_seeds"] == DEV_SEEDS && s["gs_inplace_synthetic_seed"] == GS_SEED, "SPEC: seeds")
    for c in (SC.REF_TRACK, SC.REF_TRACK_NORET, SC.CIRCUIT_NOCTL, SC.STATIC_HOLD); SC.validate_circuit(c); end
    say(@sprintf("spec_compat: species sha256 %s, mapping_spec_hash ok, ports_in %d / ports_out %d, organs %d, max_slots %d",
                 sp.spec_sha256, length(sp.ports_in), length(sp.ports_out), length(sp.organs), sp.max_slots))
    return true
end

function gates_from_toml()
    g = TOML.parsefile(PREDICTIONS)["gates"]
    chk(g["min_ref_spores_sum"] == 1 && g["min_ratio_vs_noctl"] == 1.30 && g["min_ratio_vs_static"] == 1.30 &&
        g["max_noctl_spores_share"] == 0.70 && g["max_noctl_track_share"] == 0.70 && g["centroid_track_chebyshev_max"] == SC.TRACK_CHEB &&
        g["static_hold_must_be_zero"] == true && g["min_speedup_1t"] == 2.0 && g["min_speedup_12t"] == 4.0, "GATES: dev_predictions [gates]")
    return g
end

# ================================================================ 2. in-place vs deepcopy reference, all steps, all state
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
function result_eq(a::SC.EpResult, b::SC.EpResult)
    a.steps == b.steps && length(a.spores) == length(b.spores) && all(SC.same_rec(x, y) for (x, y) in zip(a.spores, b.spores)) &&
        a.deferred == b.deferred && a.vis_rec == b.vis_rec && a.max_cons_err === b.max_cons_err && metrics_eq(a.metrics, b.metrics) &&
        a.final_digest == b.final_digest && a.restarts == b.restarts
end
# Compares the in-place run step by step with the reference snapshots (snaps may be tampered by the negative control).
function compare_inplace(buf, env, arm, snaps; donor = false)
    k = Ref(0); bad = Ref(0); first_bad = Ref(-1)
    r = run_episode!(buf, env, arm; donor = donor, obs = (s, w, inp, out, sp) -> begin
        k[] += 1
        ok = k[] <= length(snaps) && snap_eq(snap(s, w, inp, out, sp), snaps[k[]])
        ok || (bad[] += 1; first_bad[] < 0 && (first_bad[] = s))
    end)
    return (r = r, steps_ok = k[] == length(snaps), bad = bad[], first_bad = first_bad[])
end
function bit_eq_check(buf, env, arm; donor = false)
    snaps = Any[]
    rr = run_episode_deepcopy_ref(env, arm; donor = donor, obs = (s, w, inp, out, sp) -> push!(snaps, snap(s, w, inp, out, sp)))
    c = compare_inplace(buf, env, arm, snaps; donor = donor)
    eq = c.steps_ok && c.bad == 0 && result_eq(c.r, rr)
    return (eq = eq, ref = rr, inp = c.r, snaps = snaps, bad = c.bad, first_bad = c.first_bad)
end

function arm_set(env, buf)
    donor = make_donor(env; buf = buf)
    yk = YokedInput(donor.vis_rec, yoked_shift(env.seed, env.g, 1))
    return Dict("LIVE/REF_TRACK" => Arm("LIVE/REF_TRACK", SC.REF_TRACK, :live), "OFF" => Arm("OFF", SC.REF_TRACK, :off),
                "YOKED-2D" => Arm("YOKED-2D", SC.REF_TRACK, :yoked, yk), "NOCTL" => Arm("NOCTL", SC.CIRCUIT_NOCTL, :live),
                "STATIC_HOLD" => Arm("STATIC_HOLD", SC.STATIC_HOLD, :live)), donor
end
const ARM_ORDER = ["LIVE/REF_TRACK", "OFF", "YOKED-2D", "NOCTL", "STATIC_HOLD"]
# One shared buffer for every arm in the given order (the donor is made when YOKED-2D comes, on the same buffer).
function arm_digests(env, order, buf)
    out = Dict{String,Tuple{String,Int,Int}}(); yk = nothing; dd = ""
    for name in order
        arm = if name == "YOKED-2D"
            dn = make_donor(env; buf = buf); dd = dn.final_digest
            Arm(name, SC.REF_TRACK, :yoked, YokedInput(dn.vis_rec, yoked_shift(env.seed, env.g, 1)))
        else
            Dict("LIVE/REF_TRACK" => Arm(name, SC.REF_TRACK, :live), "OFF" => Arm(name, SC.REF_TRACK, :off),
                 "NOCTL" => Arm(name, SC.CIRCUIT_NOCTL, :live), "STATIC_HOLD" => Arm(name, SC.STATIC_HOLD, :live))[name]
        end
        ctx = SHA.SHA256_CTX()
        r = run_episode!(buf, env, arm; obs = (s, w, inp, out, sp) -> digest_step!(ctx, s, w, inp, out, sp))
        out[name] = (bytes2hex(SHA.digest!(ctx)), r.steps, length(r.spores))
    end
    return out, dd
end

# ================================================================ negative controls
function nc_controls(env, buf, gs_live)
    # NC-1: one flipped bit of A in the reference snapshot at a middle step must be found at exactly that step.
    sn = deepcopy(gs_live.snaps); j = cld(length(sn), 2)
    sn[j][2][1] = reinterpret(Float64, reinterpret(UInt64, sn[j][2][1]) ⊻ 0x1)
    c = compare_inplace(buf, env, Arm("LIVE/REF_TRACK", SC.REF_TRACK, :live), sn)
    nc1 = c.bad == 1 && c.first_bad == sn[j][1]
    # NC-2: on a synthetic fixture (a 3x3 body of B = 0.9 at (10..12, 10..12), A = 0.05 everywhere) the clean cut passes the
    # 2400-bit gate, and a tampered one fails it (port +2^-40; swapped carrier values; another valid triple than the lex-min).
    w = SC.make_world(reservoir = SC.RESERVOIR, spontaneous = false)
    for i in 1:SC.NS; w.A[i] = SC.port_take!(w.port, 0.05); end
    for y in 10:12, x in 10:12; i = SC.site(x, y); w.B[i] = SC.port_take!(w.port, 0.9); w.C[i] = 1; end
    pp = (w.port.reservoir, w.port.outflow, w.port.inflow)
    b2 = SimBuf(); rec, _ = SC.try_spore!(b2, w, 4, 0)
    caught(f) = try; f(); false; catch e; occursin("SETTLE", sprint(showerror, e)); end
    nc2 = false; nc2_note = "the fixture gave no cut"
    if rec !== nothing
        ok_clean = SC.verify_settlement(b2.preA, b2.preB, b2.preC, pp, w, rec, 4) === :ok
        w2 = deepcopy(w); w2.port.reservoir += 2.0^-40
        t1 = caught(() -> SC.verify_settlement(b2.preA, b2.preB, b2.preC, pp, w2, rec, 4))
        rec2 = SC.SporeRec(rec.step, rec.S, rec.cell_rel, (rec.cell_B[2] + 2.0^-20, rec.cell_B[1], rec.cell_B[3]), rec.billed, rec.charged)
        t2 = caught(() -> SC.verify_settlement(b2.preA, b2.preB, b2.preC, pp, w, rec2, 4))
        alt = (SC.site(10, 12), SC.site(11, 12), SC.site(12, 12))
        rec3 = SC.SporeRec(rec.step, alt, SC.rel_coords(alt), Tuple(b2.preB[i] for i in alt), rec.billed, rec.charged)
        t3 = alt != rec.S && caught(() -> SC.verify_settlement(b2.preA, b2.preB, b2.preC, pp, w, rec3, 4))
        nc2 = ok_clean && t1 && t2 && t3
        nc2_note = "fixture cut $(rec.S): clean ok $ok_clean, port +2^-40 caught $t1, carrier changed caught $t2, non-lex-min triple caught $t3"
    end
    # NC-3: the seed guard refuses the dev and evaluation seeds in GS mode.
    nc3 = all(s -> try; guard_seed(s, :gs); false; catch; true; end, [959001, 959004, 950001, 950016])
    return nc1, nc2, nc2_note, nc3
end

# ================================================================ benchmark (identical alive trajectory)
function run_chunked(f, njobs)
    nt = Threads.nthreads(); chunks = [collect(k:nt:njobs) for k in 1:min(nt, njobs)]
    tasks = [Threads.@spawn begin
                 st = f(:init); [f(st, j) for j in ch]
             end for ch in chunks]
    return reduce(vcat, fetch.(tasks))
end
function best_timed(f; reps = 3)
    best = nothing
    for _ in 1:reps
        GC.gc(); t = @timed f()
        (best === nothing || t.time < best.time) && (best = t)
    end
    return best
end
function benchmark(env, arm, ref_result)
    fref = () -> run_episode_deepcopy_ref(env, arm)
    buf = SimBuf(); finp = () -> run_episode!(buf, env, arm)
    fref(); finp()
    t1r = best_timed(fref); t1i = best_timed(finp)
    jobs_ref = () -> run_chunked((a...) -> length(a) == 1 ? nothing : run_episode_deepcopy_ref(env, arm), 24)
    jobs_inp = () -> run_chunked((a...) -> length(a) == 1 ? SimBuf() : run_episode!(a[1], env, arm), 24)
    jobs_ref(); jobs_inp()
    t12r = best_timed(jobs_ref; reps = 2); t12i = best_timed(jobs_inp; reps = 2)
    alls = vcat([t1r.value, t1i.value], t12r.value, t12i.value)
    beq = length(alls) == 50 && all(r -> result_eq(r, ref_result), alls)
    return (t1r = t1r, t1i = t1i, t12r = t12r, t12i = t12i, bit_eq = beq, sp1 = t1r.time / t1i.time, sp12 = t12r.time / t12i.time)
end
fmt_t(t) = @sprintf("%.4f s (gc %.4f s = %.1f%%, alloc %.1f MiB)", t.time, t.gctime, 100 * t.gctime / t.time, t.bytes / 2^20)

# ================================================================ --gs-inplace-only
function gs_inplace()
    say("== S95-0 GS-INPLACE (synthetic seed $GS_SEED only), threads = $(Threads.nthreads()), julia $(VERSION)")
    say("phenomenal_claim = not_certified")
    spec_ok = spec_compat(); gates_from_toml()
    env = make_env(guard_seed(GS_SEED, :gs), 0)
    say("env: d = $(join(SC.DIR_NAMES[d] for d in env.dirs)), center(0) = $(env.centers[1]), center(999) = $(env.centers[end]), init body $(init_body_sites(env.dirs[1]))")
    buf = SimBuf()
    # 2. bit equality (4 fixed policies, OFF, YOKED-2D with its donor)
    donor_chk = bit_eq_check(buf, env, Arm("DONOR", SC.REF_TRACK, :live); donor = true)
    yk = YokedInput(donor_chk.ref.vis_rec, yoked_shift(env.seed, env.g, 1))
    arms = [Arm("REF_TRACK", SC.REF_TRACK, :live), Arm("REF_TRACK_NORET", SC.REF_TRACK_NORET, :live), Arm("NOCTL", SC.CIRCUIT_NOCTL, :live),
            Arm("STATIC_HOLD", SC.STATIC_HOLD, :live), Arm("OFF", SC.REF_TRACK, :off), Arm("YOKED-2D", SC.REF_TRACK, :yoked, yk)]
    res = Dict{String,Any}("DONOR" => donor_chk)
    say(@sprintf("  %-16s steps %4d  spores %3d  restarts %d  max_cons_err %.3e  bit_eq %s", "DONOR(REF_TRACK)", donor_chk.ref.steps,
                 length(donor_chk.ref.spores), donor_chk.ref.restarts, donor_chk.ref.max_cons_err, donor_chk.eq))
    for a in arms
        r = bit_eq_check(buf, env, a); res[a.name] = r
        say(@sprintf("  %-16s steps %4d  spores %3d  deferred %d  max_cons_err %.3e  bit_eq %s%s", a.name, r.ref.steps, length(r.ref.spores),
                     r.ref.deferred, r.ref.max_cons_err, r.eq, r.eq ? "" : "  (first mismatch at step $(r.first_bad), $(r.bad) steps)"))
    end
    bit_eq_all = all(r.eq for r in values(res))
    nsettle = sum(length(r.ref.spores) for r in values(res))
    maxerr = maximum(r.ref.max_cons_err for r in values(res))
    static0 = isempty(res["STATIC_HOLD"].ref.spores)
    say("bit_eq_all_steps = $bit_eq_all  (settlements verified at 2400 bits in both engines: $nsettle; max conservation error $(@sprintf("%.3e", maxerr)) < 1e-9; STATIC_HOLD spores 0: $static0)")
    # 3. arm order reversal on one shared buffer
    sh = SimBuf()
    dfwd, dnf = arm_digests(env, ARM_ORDER, sh)
    drev, dnr = arm_digests(env, reverse(ARM_ORDER), sh)
    rev_eq = all(dfwd[n] == drev[n] for n in ARM_ORDER) && dnf == dnr
    distinct = length(unique(first(dfwd[n]) for n in ARM_ORDER)) == length(ARM_ORDER)
    for n in ARM_ORDER
        say(@sprintf("  %-16s %s  steps %4d spores %3d  fwd==rev %s", n, first(dfwd[n])[1:16], dfwd[n][2], dfwd[n][3], dfwd[n] == drev[n]))
    end
    say("arm_order_reversal_eq = $rev_eq  (donor digest equal: $(dnf == dnr); 5 arm digests distinct: $distinct)")
    # negative controls
    nc1, nc2, nc2_note, nc3 = nc_controls(env, buf, res["REF_TRACK"])
    say("NC-1 (one flipped bit of A in the reference found at that step): $nc1")
    say("NC-2 (tampered settlement fails the 2400-bit gate): $nc2  [$nc2_note]")
    say("NC-3 (seed guard refuses 959001/959004/950001/950016 in GS mode): $nc3")
    # 4. benchmark on the longest-living trajectory among REF_TRACK / NOCTL
    bn = res["REF_TRACK"].ref.steps >= res["NOCTL"].ref.steps ? "REF_TRACK" : "NOCTL"
    barm = bn == "REF_TRACK" ? arms[1] : arms[3]
    b = benchmark(env, barm, res[bn].ref)
    say("benchmark arm $bn (steps $(res[bn].ref.steps), spores $(length(res[bn].ref.spores))):")
    say("  1T  deepcopy  1 job : ", fmt_t(b.t1r)); say("  1T  in-place 1 job : ", fmt_t(b.t1i))
    say("  12T deepcopy 24 jobs: ", fmt_t(b.t12r)); say("  12T in-place 24 jobs: ", fmt_t(b.t12i))
    g = gates_from_toml()
    say(@sprintf("  speedup 1T = %.2fx (gate >= %.1fx: %s), 12T = %.2fx (gate >= %.1fx: %s), bench bit_eq = %s", b.sp1, g["min_speedup_1t"],
                 b.sp1 >= g["min_speedup_1t"], b.sp12, g["min_speedup_12t"], b.sp12 >= g["min_speedup_12t"], b.bit_eq))
    pass = spec_ok && bit_eq_all && rev_eq && distinct && static0 && nc1 && nc2 && nc3 && b.bit_eq
    say("spec_compat = $spec_ok")
    say("GS-INPLACE correctness: ", pass ? "PASS" : "FAIL", "  (performance gate, recorded separately: ",
        b.sp1 >= g["min_speedup_1t"] && b.sp12 >= g["min_speedup_12t"] ? "MET" : "NOT MET", ")")
    return (pass = pass, nsettle = nsettle)
end

# ================================================================ --run-dev (once, after the freeze)
function verify_freeze()
    isfile(FREEZE) || error("FREEZE: $FREEZE missing")
    lines = filter(l -> !isempty(strip(l)) && !startswith(strip(l), "#"), readlines(FREEZE))
    seen = String[]
    for l in lines
        m = match(r"^([0-9a-f]{64})  (\S+)$", l); m === nothing && error("FREEZE: malformed line $(repr(l))")
        p = joinpath(LAB, m[2]); isfile(p) || error("FREEZE: $(m[2]) missing")
        sha_file(p) == m[1] || error("FREEZE: sha256 of $(m[2]) differs from the frozen $(m[1])")
        say("FREEZE OK  $(m[2])"); push!(seen, m[2])
    end
    for r in FREEZE_REQUIRED; r in seen || error("FREEZE: $r not frozen"); end
    return true
end
med4(v) = (s = sort(v); (s[2] + s[3]) / 2)
function run_dev()
    isfile(DEV_OUT) && error("DEV-ONCE: $DEV_OUT exists; the dev seeds are run once only")
    say("== S95-0 dev (P2-1), seeds $(DEV_SEEDS), threads = $(Threads.nthreads()), julia $(VERSION)")
    say("phenomenal_claim = not_certified")
    verify_freeze()
    g = gates_from_toml()
    verdict = "FAIL_BUG"; reasons = String[]
    try
        gs = gs_inplace()
        gs.pass || error("GS-INPLACE correctness failed")
        jobs = [(s, p) for s in DEV_SEEDS for p in DEV_POLICIES]
        for (s, _) in jobs; guard_seed(s, :dev); end
        rs = run_chunked((a...) -> length(a) == 1 ? SimBuf() : begin
                (seed, (pn, c)) = jobs[a[2]]; env = make_env(seed, 0); (seed, pn, env, run_episode!(a[1], env, Arm(pn, c, :live)))
            end, length(jobs))
        tab = Dict((r[1], r[2]) => r for r in rs)
        say("\n== per seed x policy (Gen 0, 1 individual, 1000 steps; rates over 1000 steps, 0 after death)")
        for seed in DEV_SEEDS, (pn, _) in DEV_POLICIES
            (_, _, env, r) = tab[(seed, pn)]; m = r.metrics; st = max(m.steps, 1)
            seg = join([m.seg_moves[k] == 0 ? "-" : @sprintf("%.2f", m.seg_proj[k] / m.seg_moves[k]) for k in 1:4], "/")
            ir = m.intero_on / st
            say(@sprintf("%d d=%s %-15s spores %3d track %.3f contact %.3f steps %4d cells mean %.1f final %d rear %.3f | supply %.2f/%.2f req (810 nominal) on_body %.3f minres %.2f | cmd_steps %d cmd_proj %.3f front/patch per seg %s crossings %d | s_intero %.3f%s vis_on %s | cons %.2e deferred %d",
                         seed, join(SC.DIR_NAMES[d] for d in env.dirs), pn, length(r.spores), m.track / 1000, m.contact / 1000, m.steps,
                         m.cells_sum / st, m.final_cells, m.rear_frac_sum / st, m.supplied, m.requested,
                         m.supplied > 0 ? m.supplied_on_body / m.supplied : 0.0, m.min_reservoir, m.cmd_n,
                         m.cmd_n > 0 ? m.cmd_proj_sum / m.cmd_n : 0.0, seg, m.crossings, ir, (ir < 0.05 || ir > 0.95) ? " [STUCK: intero separation insufficient]" : "",
                         string(m.vis_on), r.max_cons_err, r.deferred))
        end
        S(pn) = sum(length(tab[(s, pn)][4].spores) for s in DEV_SEEDS)
        T(pn) = sum(tab[(s, pn)][4].metrics.track / 1000 for s in DEV_SEEDS) / length(DEV_SEEDS)
        say("\n== aggregates")
        for (pn, _) in DEV_POLICIES
            v = [length(tab[(s, pn)][4].spores) for s in DEV_SEEDS]
            say(@sprintf("%-15s S = %4d  per seed %s  median %.1f  mean_track %.4f", pn, S(pn), string(v), med4(Float64.(v)), T(pn)))
        end
        maxerr = maximum(r[4].max_cons_err for r in rs)
        say(@sprintf("max conservation error %.3e", maxerr))
        sr = S("REF_TRACK"); sn = S("NOCTL"); ss = S("STATIC_HOLD"); tr = T("REF_TRACK"); tn = T("NOCTL")
        if ss != 0
            verdict = "FAIL_BUG"; push!(reasons, "S(STATIC_HOLD) = $ss != 0")
        else
            sr < g["min_ref_spores_sum"] && push!(reasons, "S(REF_TRACK) == 0")
            sr < g["min_ratio_vs_noctl"] * sn && push!(reasons, "S(REF_TRACK) $sr < 1.30 * S(NOCTL) $sn")
            sr < g["min_ratio_vs_static"] * ss && push!(reasons, "S(REF_TRACK) $sr < 1.30 * S(STATIC_HOLD) $ss")
            sn >= g["max_noctl_spores_share"] * sr && push!(reasons, "S(NOCTL) $sn >= 0.70 * S(REF_TRACK) $sr")
            tn >= g["max_noctl_track_share"] * tr && push!(reasons, @sprintf("mean_track(NOCTL) %.4f >= 0.70 * mean_track(REF_TRACK) %.4f", tn, tr))
            verdict = isempty(reasons) ? "PROCEED_SPEC" : "STOP_TO_P2_2"
        end
    catch e
        verdict = "FAIL_BUG"; push!(reasons, sprint(showerror, e))
    end
    say("\nverdict = $verdict", isempty(reasons) ? "" : "  [" * join(reasons, "; ") * "]")
    mkpath(OUT_DIR); write(DEV_OUT, String(take!(copy(LOG))))
    say("written $DEV_OUT")
end

# ================================================================ main
if abspath(PROGRAM_FILE) == @__FILE__
    mode = length(ARGS) == 1 ? ARGS[1] : ""
    if mode == "--gs-inplace-only"
        r = gs_inplace()
        mkpath(OUT_DIR); write(GS_OUT, String(take!(copy(LOG))))
        println("written $GS_OUT")
        r.pass || exit(1)
    elseif mode == "--run-dev"
        run_dev()
    else
        println(stderr, "usage: julia -t 12 dev_check.jl --gs-inplace-only | --run-dev"); exit(2)
    end
end
