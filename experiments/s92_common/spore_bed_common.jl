# experiments/s92_common/spore_bed_common.jl: the S92 spore-bed common infrastructure (first cut in the S92-6 I stage;
# discussion/specs/S92-6-draft-intero-signal.md r2 §1). Extracted from experiments/s92_5_depl_intero/s92_5_run.jl (left unchanged) and
# parameterized by an experiment configuration BedCfg: the RNG tag prefix, the body-flag callback body_flag_fn(w, body) -> (signal, flag)
# on the individual's own live cells (spec §1 4 "body_flag_fn(w, life)": the life's world w and its live-cell set), the depletion
# schedule, the founder patch, the seed sets, the TIME_GATE window and the re-evaluation conditions. The signal threshold, the schedule
# constants, the tags, the seeds, the aggregation, E0..E3d, the gates and the NC-I scenarios stay in the experiment script.
# Contents: (1) the bootstrap guard helpers (Base + SHA only, defined before any other load), the adapter include, file_sha256,
# verify_freeze_file, toml_match, verify_unchanged_refs_toml, the GS-6 fingerprint and reuse check (exactly 1 script_sha256 line with
# the 4 values run / nc / common_bed / common_nc); (2) derive_u32, the 14-node circuit, U_48 / U_65; (3) the connected 3-cell patch,
# the exact 2400-bit settlement and its independent 9-item gate, SporeRegistry, single germination, the external-capital ledger;
# (4) the unmodified _live source copy _live_common: the body-flag callback, KC (nk_active + n_md), explore = true asserted,
# div_mode in {:normal, :forced_div, :no_div, :md_rb_off, :time_gate} (+ :donor, the YOKED donors' donor_allow_div_fn), the MD_RB_OFF
# counterfactual (st_pre and pred_pre = deepcopy(pred) snapshots, old_no_rb / prev_no_rb), no evaluation on an empty body;
# (5) the generic donor generator (donor_body_flag_fn / donor_allow_div_fn passed by the experiment; an empty donor is replaced at the next step head, 3-series audit inputs), the re-evaluation with the
# actual-germination ledger and the 1-bit rb flip diagnosis (md firing and real divisions at t+1 alone and over t+1..t+3).
# The includer defines BED_BOOT = (run_mode, lab, out_dir, out_name, nc_path, scripts, nc_ids, gate) before including this file.
# core/, rust/, formal/ and earlier experiments are not changed. phenomenal_claim = :not_certified (fixed).

using SHA
using Printf
using TOML

# ================================================================ bootstrap guard helpers (Base + SHA only)
# A load failure of the unchanged references read at top level (the adapter include, core/one_life.jl, the out/ directory) under the
# run mode is recorded as E0: MISS before any evaluation, then exit 0. out/neg_controls.out is still read (SHA only): a confirmed
# unexpected acceptance of a required id under the current 4-value script_sha256 line gives <gate>: STOP_REDESIGN, anything else INVALID.
bed_emsg(e) = first(replace(sprint(showerror, e), '\n' => ' '), 400)
# "script_sha256 run=<sha> nc=<sha> common_bed=<sha> common_nc=<sha>" of boot.scripts = [(field, path relative to boot.lab), ...]
bed_script_sha_line(boot; sha = p -> bytes2hex(open(sha256, joinpath(boot.lab, p)))) =
    "script_sha256 " * join(["$(f)=$(sha(p))" for (f, p) in boot.scripts], " ")
# The required ids recorded ACCEPTED_UNEXPECTEDLY, read only when the log has exactly 1 script_sha256 line equal to want_sha.
function bed_nc_accepted(boot, ls::Vector{String}; want_sha::String)
    sh = [l for l in ls if startswith(l, "script_sha256")]
    (length(sh) == 1 && sh[1] == want_sha) || return String[]
    acc = String[]
    for l in ls
        startswith(l, "NC-") || continue
        i = findfirst(':', l); i === nothing && continue
        id = String(l[1:i-1]); t = split(l[i+1:end])
        (!isempty(t) && !occursin(' ', id) && t[1] == "ACCEPTED_UNEXPECTEDLY" && id in boot.nc_ids && !(id in acc)) && push!(acc, id)
    end
    return acc
end
# Never throws: (stop = true, msg) on a confirmed acceptance under the current script_sha256 of the scripts on disk, else stop = false.
function bed_nc_stop_check(boot; read_nc = () -> readlines(boot.nc_path), want = () -> bed_script_sha_line(boot))
    try
        acc = bed_nc_accepted(boot, read_nc(); want_sha = want())
        return isempty(acc) ? (stop = false, msg = "no confirmed unexpected acceptance") : (stop = true, msg = "unexpected acceptance confirmed: $(acc)")
    catch e
        return (stop = false, msg = "neg_controls.out not confirmed: $(first(replace(sprint(showerror, e), '\n' => ' '), 200))")
    end
end
bed_verdict(boot, txt) = join([l for l in split(txt, '\n') if startswith(l, "E0:") || startswith(l, "$(boot.gate):")], "\n")
# Never throws: the out file written, or the failure and the verdict lines said on `io` (stdout) and flushed.
function bed_write_out(boot, path::AbstractString, txt::AbstractString; io::IO = stdout)
    try
        write(path, txt); return true
    catch e
        try
            print(io, "$(boot.out_name) write failed: $(path): $(first(replace(sprint(showerror, e), '\n' => ' '), 300))\n$(bed_verdict(boot, txt))\n"); flush(io)
        catch
        end
        return false
    end
end
function bed_bootstrap_fail(boot, e, what)
    boot.run_mode || rethrow(e)
    m = first(replace(sprint(showerror, e), '\n' => ' '), 400)
    nc = bed_nc_stop_check(boot)
    txt = "E0 required check failed: bootstrap: $what: $m\n" * (nc.stop ? "neg_controls.out: $(nc.msg)\n" : "") *
          "E0: MISS; $(boot.gate): $(nc.stop ? "STOP_REDESIGN" : "INVALID")\n"
    try; print(stdout, txt); flush(stdout); catch; end
    try; mkpath(boot.out_dir); catch; end
    bed_write_out(boot, joinpath(boot.out_dir, boot.out_name), txt)
    exit(0)
end
try
    include(joinpath(BED_BOOT.lab, "experiments", "s91b_online_memory", "adapter_aue_a_tabl_mem.jl"))   # Main: LabCore, AUESeamBed
catch e
    bed_bootstrap_fail(BED_BOOT, e, "experiments/s91b_online_memory/adapter_aue_a_tabl_mem.jl")
end
using .AUESeamBed
import .AdapterAUEATabLMem as AM
const MC = AM.S90MemCore
try; mkpath(BED_BOOT.out_dir); catch e; bed_bootstrap_fail(BED_BOOT, e, "mkpath out/"); end
const OneLife2 = AM.OneLife{AM.LawL2}

chk(c::Bool, msg) = c || error(msg)
emsg(e) = bed_emsg(e)
throws_prefix(f, pre::AbstractString) = try; f(); false; catch e; startswith(emsg(e), pre); end

# ================================================================ frozen-input helpers
file_sha256(lab::AbstractString, p::AbstractString) = bytes2hex(open(sha256, joinpath(lab, p)))
# The freeze file is exactly the lines "<sha256>  <path>" of `frozen` in order: nothing, else the reason.
function verify_freeze_file(lines, frozen, fname::AbstractString)
    length(lines) == length(frozen) || return "$fname has $(length(lines)) lines, expected exactly $(length(frozen))"
    for (j, (l, (p, h))) in enumerate(zip(lines, frozen))
        l == "$h  $p" || return "$fname line $j $(repr(l)) != the code constant for $p"
    end
    return nothing
end
const TEXT = :text
# Every field of a parsed TOML equals the code (texts by key and type: their bytes are pinned by the frozen SHA-256).
function toml_match(got, want, path::String)
    if want isa Dict
        got isa Dict || error("predictions.toml $path is not a table")
        Set(keys(got)) == Set(keys(want)) ||
            error("predictions.toml $path keys differ (extra $(setdiff(keys(got), keys(want))), missing $(setdiff(keys(want), keys(got))))")
        for k in sort(collect(keys(want))); toml_match(got[k], want[k], "$path.$k"); end
    elseif want === TEXT
        (got isa String && !isempty(got)) || error("predictions.toml $path is not a non-empty text")
    else
        ((typeof(got) == typeof(want) || (got isa Vector && want isa Vector)) && got == want) ||
            error("predictions.toml $path = $(repr(got)) differs from the code ($(repr(want)))")
    end
    return true
end
# [unchanged_refs] of the TOML equals the code list path by path and every file on disk matches (sha: path -> hex).
function verify_unchanged_refs_toml(t::Dict, refs, sha; label::AbstractString)
    Set(keys(t)) == Set([p for (p, _) in refs]) || error("$label: [unchanged_refs] paths differ from the code list")
    for (p, h) in refs
        t[p] == h || error("$label: [unchanged_refs] $p = $(t[p]) != the code constant $h")
        (x = sha(p)) == h || error("$label: SHA-256 of $p is $x, expected $h (unchanged reference)")
    end
    return true
end

# ================================================================ world constants shared by S92-5 / S92-6 (S92-5 spec §2 = S92-6 spec §2)
const MDEF = LabCore.MATTER_DEF
const THETA_EXIST = MDEF.THETA_EXIST
const THETA_DIV = MDEF.THETA_DIV
const K_CELLS = 3
const K_REM_MIN = K_CELLS + 1
const P_EDGE = 1.0 / 128.0
const T_GEN = 1000
const N_POP = 12
const N_REEVAL = 12
const REEVAL_GEN = 32                  # the unused phase index g = 32
const INIT_EDGES = 22
const NU48 = 48
const NU65 = 65
const NNODE = 14
const RB_NODE = 13
const MD_NODE = 14
const MD_PATCH = 5
const MD_THETA = 1
const EDGE_W = 1
const CHILD_RESERVOIR = 300.0
const BIGPREC = 2400
const P_MUT = 0.40
const P_DEL = 0.20
const P_ADD = 0.20
const P_NONE = 0.60
const U_LIFE = 0.02
const MCOST_LIFE = 0.004
const KC_LIFE = 0.002
const ENV_STAT_PERIOD = 1000
const ENV_DEPL_PERIOD = 200
const PS_MS = 173
const PS_MG = 271
const PS_MOD = 999
const PS_OFF = 1
const PHASES = ("supply", "depl", "recov")
(P_EDGE === 2.0^-7 && MDEF.W == 24 && MDEF.H == 24 && THETA_EXIST == 0.2 && THETA_DIV == 0.8 && MDEF.CAP == 1.0 && MDEF.METAB == 0.004 &&
 MDEF.TURNOVER == 0.02 && MDEF.BIND == 0.25 && MDEF.EROSION == 0.002 && P_DEL + P_ADD == P_MUT && P_MUT + P_NONE == 1.0) ||
    error("s92_common: the world constants differ from spec §2")

# ================================================================ arms and re-evaluation conditions (shared names)
struct ArmCfg
    name::String
    is_mut::Bool
    bf_source::Symbol        # :self_live | :off_zero | :yoked_donor
end
const ARM_LIVE = ArmCfg("INTERO_LIVE_MUT", true, :self_live)
const ARM_OFF = ArmCfg("INTERO_OFF_MUT", true, :off_zero)
const ARM_YOKED = ArmCfg("INTERO_YOKED_MUT", true, :yoked_donor)
const ARM_NOMUT = ArmCfg("INTERO_LIVE_NOMUT", false, :self_live)
const ARMS = [ARM_LIVE, ARM_OFF, ARM_YOKED, ARM_NOMUT]
const MUT3 = [ARM_LIVE, ARM_OFF, ARM_YOKED]
const ARM_BY_NAME = Dict(a.name => a for a in ARMS)
const FOUNDER_ARM = ArmCfg("FOUNDER", false, :off_zero)          # the founder-patch run only (NOMUT settlement rule, no registry)
const DONOR_ARM = ArmCfg("YOKED_DONOR", false, :off_zero)        # the YOKED donors (NOMUT settlement, no registry)
const REEVAL_ARM_NAME = "REEVAL_NOMUT"                            # the re-evaluation settlement owner (NOMUT, its own registry per run)
mut_tag(a::ArmCfg) = a.is_mut ? "MUT" : "NOMUT"
transfer_key(a::ArmCfg, g::Integer) = g == 0 ? mut_tag(a) : a.name
struct ReevalCond
    name::String
    bf_source::Symbol
    div_mode::Symbol         # :normal | :forced_div | :no_div | :md_rb_off | :time_gate
end
const RC_LIVE = ReevalCond("REEVAL_LIVE", :self_live, :normal)
const RC_OFF = ReevalCond("REEVAL_OFF", :off_zero, :normal)
const RC_YOKED = ReevalCond("REEVAL_YOKED", :yoked_donor, :normal)
const RC_FORCED = ReevalCond("REEVAL_FORCED_DIV", :self_live, :forced_div)
const RC_MDRBOFF = ReevalCond("REEVAL_MD_RB_OFF", :self_live, :md_rb_off)
const RC_DROPRB = ReevalCond("REEVAL_DROP_RB", :self_live, :normal)
const RC_DROPNON = ReevalCond("REEVAL_DROP_NONRB", :self_live, :normal)
const RC_NODIV = ReevalCond("REEVAL_NO_DIV", :self_live, :no_div)
const RC_NOMUTREF = ReevalCond("REEVAL_NOMUT_REF", :self_live, :normal)
const RC_TIMEGATE = ReevalCond("REEVAL_TIME_GATE", :self_live, :time_gate)
const RC_MAIN = [RC_LIVE, RC_OFF, RC_YOKED, RC_FORCED, RC_MDRBOFF, RC_DROPRB, RC_DROPNON, RC_NODIV]
const RC_GATE = [RC_OFF, RC_YOKED, RC_FORCED, RC_MDRBOFF]
const RC_BY_NAME = Dict(c.name => c for c in vcat(RC_MAIN, [RC_NOMUTREF, RC_TIMEGATE]))

# ================================================================ the experiment configuration
# body_flag_fn(w, body) -> (signal::Float64, flag::Bool) on the own live cells `body` (non-empty) of the world w at the step head;
# depl_start in depl_start_min .. depl_start_min + depl_start_span - 1, depletion depl_len steps; shift_stat base ps_base; the founder
# patch of founder_seed (its frozen canonical SHA-256); test_seeds run anywhere, eval_seeds only inside with_eval_allowed; time_gate:
# the steps with allow_div = false under :time_gate (empty: the mode is refused); rc_all: the re-evaluation conditions in order.
# The YOKED donors (spec §1 5) take their rules from the experiment, never from the bed: donor_body_flag_fn(w, body) -> (signal::Float64,
# flag::Bool) on the donor's own live cells at the step head (the recorded donor flag), donor_allow_div_fn(bf_d, w, body) -> Bool the
# donor's division permission from that flag and the same step-head (w, body) (S92-5 / S92-6: (bf_d, w, body) -> !bf_d).
struct BedCfg
    name::String
    tag::String
    signal::String
    body_flag_fn::Function
    donor_body_flag_fn::Function
    donor_allow_div_fn::Function
    depl_len::Int
    depl_start_min::Int
    depl_start_span::Int
    ps_base::Int
    founder_seed::Int
    founder_sha::String
    test_seeds::Vector{Int}
    eval_seeds::Vector{Int}
    time_gate::UnitRange{Int}
    rc_all::Vector{ReevalCond}
    eval_allowed::Base.RefValue{Bool}
end
function make_bed(; name, tag, signal, body_flag_fn, donor_body_flag_fn, donor_allow_div_fn, depl_len, depl_start_min, depl_start_max, ps_base, founder_seed, founder_sha,
                  test_seeds, eval_seeds, time_gate = 1:0, rc_all)
    rc = collect(ReevalCond, rc_all)
    (rc[1:length(RC_MAIN)] == RC_MAIN && all(c -> c in (RC_NOMUTREF, RC_TIMEGATE), rc[length(RC_MAIN)+1:end]) && allunique(rc)) ||
        error("make_bed: rc_all must be the 8 main conditions followed by REEVAL_NOMUT_REF / REEVAL_TIME_GATE")
    (RC_TIMEGATE in rc) == !isempty(time_gate) || error("make_bed: REEVAL_TIME_GATE needs a non-empty time_gate window (and only then)")
    (0 <= depl_start_min <= depl_start_max && depl_len >= 1 && depl_start_max + depl_len <= T_GEN) || error("make_bed: depletion schedule")
    isempty(intersect(test_seeds, eval_seeds)) || error("make_bed: test and evaluation seeds intersect")
    return BedCfg(String(name), String(tag), String(signal), body_flag_fn, donor_body_flag_fn, donor_allow_div_fn, Int(depl_len), Int(depl_start_min),
                  Int(depl_start_max - depl_start_min + 1), Int(ps_base), Int(founder_seed), String(founder_sha), collect(Int, test_seeds),
                  collect(Int, eval_seeds), time_gate, rc, Ref(false))
end
# every exit of f (normal, early return, throw) closes eval_allowed back to false
function with_eval_allowed(f, bed::BedCfg)
    bed.eval_allowed[] = true
    try
        return f()
    finally
        bed.eval_allowed[] = false
    end
end
function check_seed(bed::BedCfg, seed::Integer)
    seed in bed.test_seeds && return Int(seed)
    (seed in bed.eval_seeds && bed.eval_allowed[]) && return Int(seed)
    error("seed $seed: only the test seeds $(join(bed.test_seeds, ",")) outside run (evaluation seeds are driven by run only; margin and spares unused)")
end

# ================================================================ derive_u32 and the RNG keys ("<tag>:<key>", spec §1)
const RNG_TAG_KEYS = ["founder_tabl", "depl_start", "depl_phase", "gen0_wires", "life_noise", "tabl_draw", "mut", "transfer",
                      "yoked_wires", "yoked_noise", "yoked_tabl", "yoked_off", "reeval_noise", "reeval_tabl", "reeval_drop_nonrb"]
tag_of(bed::BedCfg, k::AbstractString) = "$(bed.tag):$(k)"
# derive_u32: the first 4 bytes of SHA-256("<tag>:<part1>:<part2>...") as a little-endian UInt32, given to Mulberry as Int64.
function derive_u32(tag::AbstractString, parts...)::UInt32
    h = sha256("$(tag):" * join(string.(parts), ":"))
    return UInt32(h[1]) | (UInt32(h[2]) << 8) | (UInt32(h[3]) << 16) | (UInt32(h[4]) << 24)
end
mrng(tag, parts...) = LabCore.Mulberry(Int64(derive_u32(tag, parts...)))
noise_state(bed, seed, g, slot) = LabCore.state_int32(mrng(tag_of(bed, "life_noise"), seed, g, slot))
tabl_stream(bed, seed, g, slot, steps) = AM.rand_u64_stream(Int(derive_u32(tag_of(bed, "tabl_draw"), seed, g, slot)), steps)
reeval_noise_state(bed, seed, slot) = LabCore.state_int32(mrng(tag_of(bed, "reeval_noise"), seed, slot))
reeval_tabl_stream(bed, seed, slot, steps) = AM.rand_u64_stream(Int(derive_u32(tag_of(bed, "reeval_tabl"), seed, slot)), steps)
yoked_noise_state(bed, seed, g, slot, di) = LabCore.state_int32(mrng(tag_of(bed, "yoked_noise"), seed, g, slot, di))
yoked_tabl_stream(bed, seed, g, slot, di, steps) = AM.rand_u64_stream(Int(derive_u32(tag_of(bed, "yoked_tabl"), seed, g, slot, di)), steps)
yoked_off(bed, seed, g, slot) = Int(derive_u32(tag_of(bed, "yoked_off"), seed, g, slot) % T_GEN)

# ================================================================ the 3-phase drive, shared by every arm and condition of (seed, g)
shift_stat(bed, seed, g) = ((seed - bed.ps_base) * PS_MS + g * PS_MG) % PS_MOD + PS_OFF
t_depl_start(bed, seed, g) = bed.depl_start_min + Int(derive_u32(tag_of(bed, "depl_start"), seed, g) % bed.depl_start_span)
shift_depl(bed, seed, g) = Int(derive_u32(tag_of(bed, "depl_phase"), seed, g) % ENV_DEPL_PERIOD)
# the drive of step s (0-based) of generation g (g = 32: the re-evaluation)
function drive_at(bed::BedCfg, t0::Int, ss::Int, sd::Int, s::Integer)
    s < t0 && return AM.env_drive(:env_stat, s + ss)
    s <= t0 + bed.depl_len - 1 && return AM.env_drive(:env_depl, (s - t0) + sd)
    return AM.env_drive(:env_stat, s + ss)
end
gen_drive(bed, seed, g, s) = drive_at(bed, t_depl_start(bed, seed, g), shift_stat(bed, seed, g), shift_depl(bed, seed, g), s)
# the whole 1000-step table of (seed, g) (computed once per generation; equal to gen_drive step by step)
function drive_table(bed::BedCfg, seed::Integer, g::Integer)
    t0 = t_depl_start(bed, seed, g); ss = shift_stat(bed, seed, g); sd = shift_depl(bed, seed, g)
    return [drive_at(bed, t0, ss, sd, s) for s in 0:T_GEN-1]
end
# the phase of step s: 1 supply, 2 depletion, 3 recovery
phase_of(bed::BedCfg, t0::Integer, s::Integer) = s < t0 ? 1 : s <= t0 + bed.depl_len - 1 ? 2 : 3
depl_end(bed, seed, g) = t_depl_start(bed, seed, g) + bed.depl_len - 1
circ1000(a, b) = (d = mod(a - b, 1000); min(d, 1000 - d))

# ================================================================ wiring (spec §2): 14 fixed nodes, U_48 (Gen 0), U_65 (mutation)
const STD_B12 = LabCore.newborn(false)
STD_B12.names == vcat(["r$i" for i in 1:8], ["c1", "c2", "m1", "m2"]) || error("newborn(false) nodes differ from spec §2")
const NAMES14 = vcat(STD_B12.names, ["rb", "md"])
const KIND14 = vcat(STD_B12.kind, ['R', 'M'])
const FEAT14 = vcat(STD_B12.feat, [-1, 0])
const THETA14 = vcat(STD_B12.theta, [0, MD_THETA])
const PATCH14 = vcat(STD_B12.patch, [0, MD_PATCH])
const INITIAL14 = [n[1] == 'c' for n in NAMES14]
(INITIAL14[RB_NODE] == false && INITIAL14[MD_NODE] == false && count(INITIAL14) == 2) || error("14-node initial vector")
const KIND = KIND14
const PERM17 = collect(1:length(LabCore.FEATURES))
const WireList = Vector{Tuple{Int,Int}}
const RNODES = 1:8
const DSTS65 = (9, 10, 11, 12, MD_NODE)
const U48 = WireList([(a, c) for a in 1:12 for c in 9:12])
const U65 = WireList(sort([(a, c) for a in 1:RB_NODE for c in DSTS65]))
(length(U48) == NU48 && issorted(U48) && all(e -> KIND[e[2]] in ('C', 'M'), U48)) || error("U_48 malformed")
(length(U65) == NU65 && issorted(U65) && all(e -> e in U65, U48) && all(e -> e[1] != MD_NODE && !(e[2] in RNODES) && e[2] != RB_NODE, U65)) ||
    error("U_65 malformed")

# The canonical form: every edge within the 14 nodes and in U_65 (dst not in R, i.e. not r1..r8 or rb; src not md), sorted ascending;
# a duplicate edge is rejected.
function canon_wires(ws)::WireList
    v = Tuple{Int,Int}[(Int(e[1]), Int(e[2])) for e in ws]
    for (a, c) in v
        (1 <= a <= NNODE && 1 <= c <= NNODE) || error("WIRES-NODE: edge ($a, $c) outside the 14 fixed nodes")
        (c in RNODES || c == RB_NODE) && error("WIRES-U65: edge ($a, $c) has dst in R (r1..r8, rb have no input edge; not in U_65)")
        a == MD_NODE && error("WIRES-U65: edge ($a, $c) has src md (md has no output edge; not in U_65)")
    end
    s = sort(v)
    for k in 2:length(s)
        s[k] == s[k-1] && error("WIRES-DUP: duplicate edge $(s[k]) (multi-edges are rejected)")
    end
    return s
end
is_canonical(ws) = try; canon_wires(ws) == ws; catch; false; end
in_u48(ws) = all(e -> e in U48, ws)
q0_rule(a, c) = (KIND[a] == 'C' && KIND[c] == 'C') ? 4 : 0
# The circuit has the edges of `ws` only (an empty set gives no edge; nothing is filled in); weight 1, q0 by q0_rule.
function build_circuit_from_wires(ws)
    s = canon_wires(ws)
    b = LabCore.Circuit(copy(NAMES14), copy(KIND14), copy(FEAT14), copy(THETA14), copy(PATCH14),
                        NTuple{3,Int}[(a, c, EDGE_W) for (a, c) in s], Int[q0_rule(a, c) for (a, c) in s],
                        copy(INITIAL14), copy(PERM17), Vector{Int}[])
    LabCore.reindex!(b)
    length(b.edges) == length(s) || error("WIRES: the circuit has $(length(b.edges)) edges for $(length(s)) wires")
    return b
end
# The real edge set of a circuit (the parent's wires for the copy cost and the spore).
function canonical_wires(b::LabCore.Circuit)::WireList
    (b.names == NAMES14 && b.kind == KIND14 && b.feat == FEAT14 && b.theta == THETA14 && b.patch == PATCH14) ||
        error("WIRES: the node set differs from the 14 fixed nodes")
    all(e -> e[3] == EDGE_W, b.edges) || error("WIRES: an edge weight is not 1")
    return canon_wires([(e[1], e[2]) for e in b.edges])
end
const STD22 = canon_wires([(e[1], e[2]) for e in STD_B12.edges])
(length(STD22) == 22 && all(e -> e in U48, STD22)) || error("STD_22 has $(length(STD22)) edges / an edge outside U_48")
all(k -> STD_B12.q0[k] == q0_rule(STD_B12.edges[k][1], STD_B12.edges[k][2]), eachindex(STD_B12.edges)) || error("q0 rule != newborn(false)")
const EMPTY0 = Tuple{Int,Int}[]
function wire_comp(ws)
    k(x, y) = count(e -> KIND[e[1]] == x && KIND[e[2]] == y, ws)
    return (n = length(ws), CC = k('C', 'C'), CM = k('C', 'M'), RM = k('R', 'M'), RC = k('R', 'C'), MC = k('M', 'C'), MM = k('M', 'M'),
            n_md = count(e -> e[2] == MD_NODE, ws), k_rb = count(e -> e[1] == RB_NODE, ws))
end
function wires_sha(ws)
    io = IOBuffer(); write(io, htol(Int64(length(ws))))
    for (a, c) in ws; write(io, htol(Int64(a)), htol(Int64(c))); end
    return bytes2hex(sha256(take!(io)))
end
# Directed reachability over the edges (the audit's rb ~> md directed path).
function reach_from(ws, src::Int; couple::Bool = false)
    adj = [Int[] for _ in 1:NNODE]
    for (a, c) in ws; push!(adj[a], c); end
    if couple   # the competition among the candidate patch motors (m1, m2) couples them (cand / rank / draw)
        push!(adj[11], 12); push!(adj[12], 11)
    end
    seen = falses(NNODE); seen[src] = true; q = [src]
    while !isempty(q)
        u = pop!(q)
        for v in adj[u]; seen[v] || (seen[v] = true; push!(q, v)); end
    end
    return seen
end
# The path classes of a wiring (spec §5.1 3): rb -> md direct, rb -> C -> md (2 steps), rb ~> md (directed path), r1..r8 -> md,
# clock3 (r6) -> md, C -> md.
function path_classes(ws)
    s = Set(ws)
    return (direct = (RB_NODE, MD_NODE) in s, two_step = any(c -> (RB_NODE, c) in s && (c, MD_NODE) in s, (9, 10)),
            path = reach_from(ws, RB_NODE)[MD_NODE], ext_md = any(a -> (a, MD_NODE) in s, 1:8), clock3_md = (6, MD_NODE) in s,
            c_md = any(c -> (c, MD_NODE) in s, (9, 10)))
end
const PATH_CLASS_NAMES = (:direct, :two_step, :path, :ext_md, :clock3_md, :c_md)
# The propagation route of rb to md in one circuit step (edges, plus the m1 / m2 competition coupling): without it, the counterfactual
# nw_no_rb[md] equals nw_live[md] at every step (spec §3.3 (5); checked at every :md_rb_off step).
rb_md_route(ws) = reach_from(ws, RB_NODE; couple = true)[MD_NODE]

# Partial Fisher-Yates without replacement on a list (spec §1): for i in 1:k, j = i + floor(u (n - i + 1)), swap; the first k.
function fy_sample(rng, pool::AbstractVector, k::Integer)
    p = collect(pool); n = length(p)
    0 <= k <= n || error("fy_sample: k = $k outside 0..$n")
    for i in 1:k
        j = i + floor(Int, rng() * (n - i + 1))
        p[i], p[j] = p[j], p[i]
    end
    return p[1:k]
end
gen0_wires(bed, seed::Integer, slot::Integer) = canon_wires(fy_sample(mrng(tag_of(bed, "gen0_wires"), seed, slot), U48, INIT_EDGES))
gen0_set(bed, seed::Integer; npop::Integer = N_POP) = [gen0_wires(bed, seed, slot) for slot in 1:npop]
yoked_wires(bed, seed::Integer, g::Integer, slot::Integer, di::Integer) =
    canon_wires(fy_sample(mrng(tag_of(bed, "yoked_wires"), seed, g, slot, di), U48, INIT_EDGES))
transfer_order(bed, seed::Integer, arm::ArmCfg, g::Integer, nbank::Integer; npop::Integer = N_POP) =
    fy_sample(mrng(tag_of(bed, "transfer"), seed, transfer_key(arm, g), g), 1:nbank, min(npop, nbank))

# ================================================================ the patch (S92-4 §2.2 layer 1, unchanged)
const WW = MDEF.W
const HH = MDEF.H
xy(i) = ((i - 1) % WW, (i - 1) ÷ WW)
site(x, y) = mod(y, HH) * WW + mod(x, WW) + 1
torus_d(d, L) = mod(d + L ÷ 2, L) - L ÷ 2             # mod(d + 12, 24) - 12 in -12..11
function rel_coords(S)
    x1, y1 = xy(S[1])
    return [(torus_d(xy(i)[1] - x1, WW), torus_d(xy(i)[2] - y1, HH)) for i in S]
end
function connected_set(w, set)::Bool
    isempty(set) && return false
    inset = Set(set); s0 = first(set); seen = Set([s0]); q = [s0]
    while !isempty(q)
        u = pop!(q)
        for m in 1:4
            v = w.nb4[m, u]
            (v in inset && !(v in seen)) && (push!(seen, v); push!(q, v))
        end
    end
    return length(seen) == length(inset)
end
function components(w)
    n = length(w.C); seen = falses(n); comps = Vector{Vector{Int}}()
    for i in 1:n
        (w.C[i] != 0 && !seen[i]) || continue
        q = [i]; seen[i] = true; comp = Int[]
        while !isempty(q)
            u = pop!(q); push!(comp, u)
            for m in 1:4
                v = w.nb4[m, u]
                (w.C[v] != 0 && !seen[v]) && (seen[v] = true; push!(q, v))
            end
        end
        push!(comps, sort(comp))
    end
    return comps
end
function patch_check(w, comp, S)
    all(i -> w.C[i] == 0x01 && w.B[i] >= THETA_EXIST, S) || return "a patch cell is not alive with B >= THETA_EXIST"
    connected_set(w, S) || return "the patch is not 4-connected"
    rem = setdiff(comp, S)
    length(rem) >= K_REM_MIN || return "the remainder has $(length(rem)) < $K_REM_MIN cells"
    connected_set(w, rem) || return "the remainder is disconnected (a bridge cell would be cut)"
    return nothing
end
function comp_triples(w, comp)
    cs = Set(comp); trip = Set{NTuple{3,Int}}()
    for a in comp, m in 1:4
        b = w.nb4[m, a]; b in cs || continue
        for x in (a, b), m2 in 1:4
            c = w.nb4[m2, x]
            (c in cs && c != a && c != b) || continue
            v = sort([a, b, c]); push!(trip, (v[1], v[2], v[3]))
        end
    end
    return trip
end
function patch_candidates(w)
    out = NTuple{3,Int}[]
    for comp in components(w)
        length(comp) >= 2 * K_CELLS + 1 || continue
        for t in comp_triples(w, comp); patch_check(w, comp, collect(t)) === nothing && push!(out, t); end
    end
    return sort(out)
end
function select_patch_full(w)
    cs = patch_candidates(w)
    return isempty(cs) ? nothing : collect(cs[1])
end
function find_patch(w)
    cands = Tuple{NTuple{3,Int},Int}[]
    comps = components(w)
    for (ci, comp) in enumerate(comps)
        length(comp) >= 2 * K_CELLS + 1 || continue
        for t in comp_triples(w, comp); push!(cands, (t, ci)); end
    end
    sort!(cands; by = first)
    for (t, ci) in cands
        patch_check(w, comps[ci], collect(t)) === nothing && return collect(t)
    end
    return nothing
end

# ================================================================ 2400-bit arithmetic (spec §3.1)
bf(x) = BigFloat(x; precision = BIGPREC)
function prec_ok(xs::BigFloat...)
    precision(BigFloat) == BIGPREC || error("PREC: default BigFloat precision $(precision(BigFloat)) != $BIGPREC")
    for x in xs; precision(x) == BIGPREC || error("PREC: a value with precision $(precision(x)) != $BIGPREC"); end
    return true
end
function exsum(xs)
    s = bf(0)
    for x in xs; s += bf(x); end
    prec_ok(s); return s
end
function q_units(B::Float64)::Int
    setprecision(BigFloat, BIGPREC) do
        d = bf(B) - bf(THETA_EXIST); prec_ok(d)
        q = d <= 0 ? 0 : Int(floor(BigInt, d / bf(P_EDGE)))
        if q > 0 && (B - Float64(q) * P_EDGE < THETA_EXIST || bf(B - Float64(q) * P_EDGE) < bf(THETA_EXIST))
            q -= 1
        end
        return q
    end
end
creq(n::Integer) = n < NU65 ? (Int(n), Int(n) + 1) : (NU65,)
port_exact(r::Float64, m::Integer) = setprecision(BigFloat, BIGPREC) do
    d = bf(r + Float64(m) * P_EDGE) - bf(r); prec_ok(d)
    d == BigInt(m) * bf(P_EDGE)
end
function rem_sorted(w, S)
    inS = Set(S)
    body_rem = [i for i in eachindex(w.C) if w.C[i] != 0 && !(i in inS)]
    sort!(body_rem; lt = (i, j) -> w.B[i] != w.B[j] ? w.B[i] > w.B[j] : i < j)
    return body_rem
end

# ================================================================ negative-control injections (spec §4.2); NOINJ in production
Base.@kwdef struct Inj
    # NC-E1a..NC-E6d (the S92-4 subcases)
    skip_precheck::Bool = false        # NC-E1b_bal / NC-E1b_port: the C_req precheck bypassed, the draw and the settlement made
    draw_on_fail::Bool = false         # NC-E2a: the mutation drawn although the precheck failed
    redraw::Bool = false               # NC-E2a: a second draw (re-drawing) after the first
    bill_parent_only::Bool = false     # NC-E1a: n units charged although the child has n + 1 wires
    free_copy::Bool = false            # NC-E1c: charge, debit and port credit all 0.0
    child_swap_none::Bool = false      # NC-E2b: op NONE with one edge swapped
    child_add_other::Bool = false      # NC-E2c: op ADD with another valid edge than the frozen key's
    port_delta::Float64 = 0.0          # NC-E6a: the port credited +-1e-6 beyond the debit
    swap_cells_settle::Bool = false    # NC-E6b: cell_B[1], cell_B[2] swapped at the settlement
    swap_cells_germ::Bool = false      # NC-E6b: the child sites written with cell_B[2], cell_B[1]
    post_death_cut::Bool = false       # NC-E6c: a cut on the dying step
    no_carrier::Bool = false           # NC-E6d: germination with no carrier cell
    spontaneous::Bool = false          # NC-E6d: the child world spontaneous = true with A injected
    restore_std::Bool = false          # NC-E5c: a 0-wire spore given the standard 22 edges
    germ_case::Symbol = :none          # NC-E3a :independent (an independent same-size rewiring) / NC-E3b :parent_n (the parent's wires)
    reg_case::Symbol = :none           # NC-E4a..e :double / :unknown / :old_gen / :same_gen / :other_owner
    wires_case::Symbol = :none         # NC-E5a/b, NC-I7: :germ_dup / :build_dup / :germ_rdst / :build_rdst / :germ_rbdst / :germ_mdsrc /
                                       #   :build_rbdst / :build_mdsrc
    # NC-I1..NC-I11 (S92-5)
    off_case::Symbol = :none           # NC-I1: :self_source (the OFF arm reads its own body) / :true_value (body_flag true in OFF)
    yoked_case::Symbol = :none         # NC-I2: :self_source / :self_ref (tagged yoked, reads its own body); NC-I3: :live_record
    future_bf::Bool = false            # NC-I4: body_flag from the matter-updated (future) state
    normal_nodiv::Bool = false         # NC-I5: allow_div = false in :normal while md is off
    md_side::Symbol = :none            # NC-I6: :mcost (md charged as a patch act) / :kc_on_fire (md upkeep only when md fires)
    free_md::Bool = false              # NC-I8: the md in-edges exempt from KC
    bill_skew::Symbol = :none          # NC-I9: :md (one arm drops KC n_md) / :surcharge (one arm counts one unit more) for bill_skew_arm
    bill_skew_arm::String = ""
    explore_off::Bool = false          # NC-I10: explore = false (md silently dead)
    cf_over::Bool = false              # NC-I11 (a): MD_RB_OFF blocks md whenever rb was on (over-blocking, wiring-independent)
    cf_shortcircuit::Bool = false      # NC-I11 (b): nw_no_rb[md] := nw_live[md] (always LIVE)
end
const NOINJ = Inj()

# ================================================================ mutation (spec §3.1): ADD from U_65 \ parent, DEL from the parent
mutable struct CountRng
    r::LabCore.Mulberry
    n::Int
end
(c::CountRng)() = (c.n += 1; c.r())
function draw_core(parent::WireList, is_mut::Bool, cr::CountRng)
    n = length(parent)
    is_mut || return (:NONE, copy(parent))
    u = cr()
    if u < P_DEL
        n == 0 && return (:NONE, copy(parent))
        idx = 1 + floor(Int, cr() * n)
        ch = copy(parent); deleteat!(ch, idx)
        return (:DEL, ch)
    elseif u < P_MUT
        n == NU65 && return (:NONE, copy(parent))
        rem = [e for e in U65 if !(e in parent)]          # ascending complement in U_65
        idx = 1 + floor(Int, cr() * length(rem))
        return (:ADD, sort(vcat(parent, [rem[idx]])))
    end
    return (:NONE, copy(parent))
end
function draw_mutation(bed::BedCfg, parent_wires::WireList, is_mut::Bool, seed::Integer, gen::Integer, slot::Integer, next_seq::Integer)
    cr = CountRng(mrng(tag_of(bed, "mut"), seed, gen, slot, next_seq), 0)
    op, ch = draw_core(parent_wires, is_mut, cr)
    return (op = op, child_wires = ch, rng_calls = cr.n)
end

# ================================================================ spore record and settlement (spec §3.1)
const SporeId = NTuple{3,Int}                      # (emitted_gen, parent_slot, emit_seq), ascending lexicographic
struct SporeRecord
    spore_id::SporeId
    owner_seed::Int
    owner_arm::String
    emitted_gen::Int
    parent_slot::Int
    emit_seq::Int
    emitted_step::Int
    op::Symbol
    decision_calls::Int
    rng_calls::Int
    parent_wires::WireList
    parent_n_edges::Int
    wires::WireList
    child_n_edges::Int
    wires_sha256::String
    billed_edges::Int
    charged_cost::Float64
    sites::Vector{Int}
    cell_rel::Vector{Tuple{Int,Int}}
    cell_B::Vector{Float64}
end
wbytes(io, ws) = (write(io, htol(Int64(length(ws)))); for (a, c) in ws; write(io, htol(Int64(a)), htol(Int64(c))); end)
function rec_bytes(io::IO, r::SporeRecord)
    for v in (r.spore_id..., r.owner_seed); write(io, htol(Int64(v))); end
    write(io, htol(Int64(ncodeunits(r.owner_arm)))); write(io, codeunits(r.owner_arm))
    for v in (r.emitted_gen, r.parent_slot, r.emit_seq, r.emitted_step); write(io, htol(Int64(v))); end
    s = String(r.op); write(io, htol(Int64(ncodeunits(s)))); write(io, codeunits(s))
    for v in (r.decision_calls, r.rng_calls, r.parent_n_edges, r.child_n_edges, r.billed_edges); write(io, htol(Int64(v))); end
    wbytes(io, r.parent_wires); wbytes(io, r.wires); write(io, codeunits(r.wires_sha256)); write(io, htol(r.charged_cost))
    write(io, htol(Int64(length(r.sites)))); for i in r.sites; write(io, htol(Int64(i))); end
    for (dx, dy) in r.cell_rel; write(io, htol(Int64(dx)), htol(Int64(dy))); end
    write(io, htol(Int64(length(r.cell_B)))); for b in r.cell_B; write(io, htol(b)); end
end
rec_digest(r::SporeRecord) = (io = IOBuffer(); rec_bytes(io, r); bytes2hex(sha256(take!(io))))
# the record with another owner arm (the Gen 0 MUT 3-arm comparison: equal but for the owner)
rec_as(r::SporeRecord, arm::String) = SporeRecord(r.spore_id, r.owner_seed, arm, (getfield(r, f) for f in fieldnames(SporeRecord)[4:end])...)
bits_eq(a::Vector{Float64}, b::Vector{Float64}) = length(a) == length(b) && all(i -> a[i] === b[i], eachindex(a))

struct EmitCtx
    seed::Int
    arm::String
    is_mut::Bool
    gen::Int
    slot::Int
    emit_seq::Int          # the last committed emit_seq of the individual (the candidate is emit_seq + 1)
    step::Int
end

# The independent 9-item gate (spec §3.1, S92-4 §3.1.3 with U_65).
function verify_spore_settlement!(bed::BedCfg, w_pre, w_cand, parent_b::LabCore.Circuit, ctx::EmitCtx, S::Vector{Int}, body_rem::Vector{Int},
                                        cell_B::Vector{Float64}, cell_rel, charged_cost::Float64, billed::Int, op::Symbol,
                                        child::WireList, dc::Int, rc::Int)
    setprecision(BigFloat, BIGPREC) do
        prec_ok()
        parent_wires = canonical_wires(parent_b)
        n = length(parent_wires); C = creq(n)
        exp = draw_mutation(bed, parent_wires, ctx.is_mut, ctx.seed, ctx.gen, ctx.slot, ctx.emit_seq + 1)
        S_ref = select_patch_full(w_pre)
        S_ref === nothing && error("SETTLE-1a: the pre-state has no valid patch")
        rem_ref = rem_sorted(w_pre, S_ref)
        qs = sum((q_units(w_pre.B[i]) for i in rem_ref); init = 0)
        qs >= maximum(C) || error("SETTLE-1a: the remaining cells pay $qs units < max(C_req) = $(maximum(C)) (C_req $C, n = $n)")
        for m in C
            port_exact(w_pre.port.reservoir, m) ||
                error("SETTLE-1b: the port reservoir $(w_pre.port.reservoir) + $m P_EDGE is not exact (C_req $C; port boundary)")
        end
        (dc == 1 && rc == exp.rng_calls) ||
            error("SETTLE-1c: $dc decision(s) / $rc RNG call(s), the frozen key gives 1 / $(exp.rng_calls)")
        (is_canonical(parent_wires) && is_canonical(child)) || error("SETTLE-2: a wire set is not canonical in U_65")
        (op === exp.op && child == exp.child_wires) ||
            error("SETTLE-2: (op $op, $(length(child)) child wires) differs from the frozen key's ($(exp.op), $(length(exp.child_wires)) wires)")
        add = setdiff(child, parent_wires); del = setdiff(parent_wires, child)
        ok2 = op === :NONE ? (isempty(add) && isempty(del)) : op === :ADD ? (length(add) == 1 && isempty(del)) :
              op === :DEL ? (isempty(add) && length(del) == 1) : false
        ok2 || error("SETTLE-2: the symmetric difference ($(length(add)) added, $(length(del)) deleted) does not match op $op")
        S == S_ref || error("SETTLE-3: the sites $(S) differ from the independent lex-min patch $(S_ref)")
        rc3 = rel_coords(S)
        (length(cell_B) == K_CELLS && length(cell_rel) == K_CELLS) || error("SETTLE-3: $(length(cell_B)) carrier values")
        for m in 1:K_CELLS
            (cell_B[m] === w_pre.B[S[m]] && cell_rel[m] == rc3[m]) ||
                error("SETTLE-3: carrier $m ($(cell_B[m]) at $(cell_rel[m])) != the pre-state site $(S[m]) ($(w_pre.B[S[m]]) at $(rc3[m]))")
        end
        sort(body_rem) == sort(rem_ref) || error("SETTLE-0: the debited cells differ from the parent's remaining live cells")
        expected = BigInt(max(n, length(child))) * bf(P_EDGE); prec_ok(expected)
        (bf(charged_cost) == expected && billed == max(n, length(child))) ||
            error("SETTLE-4: charged $(charged_cost) ($billed units) != $(Float64(expected)) = max($n, $(length(child))) P_EDGE")
        for i in rem_ref
            (w_cand.C[i] != 0 && w_cand.B[i] >= THETA_EXIST && bf(w_cand.B[i]) >= bf(THETA_EXIST)) ||
                error("SETTLE-5: remaining cell $i at $(w_cand.B[i]) < THETA_EXIST")
        end
        debit = bf(0)
        for i in rem_ref; debit += bf(w_pre.B[i]) - bf(w_cand.B[i]); end
        prec_ok(debit)
        debit == expected || error("SETTLE-6: exact debit $(Float64(debit)) != expected $(Float64(expected))")
        inc = bf(w_cand.port.reservoir) - bf(w_pre.port.reservoir); prec_ok(inc)
        inc == expected || error("SETTLE-7: port increase $(Float64(inc)) != expected $(Float64(expected)) (exact difference $(Float64(inc - expected)))")
        w_cand.port.outflow === (w_pre.port.outflow + Float64(expected)) ||
            error("SETTLE-8: outflow $(w_cand.port.outflow) !== $(w_pre.port.outflow) + $(Float64(expected))")
        inS = Set(S)
        bits_eq(w_cand.A, w_pre.A) || error("SETTLE-0: free matter A changed")
        for i in eachindex(w_cand.C)
            if i in inS
                (w_cand.C[i] == 0x00 && w_cand.B[i] === 0.0) || error("SETTLE-0: patch cell $i not cleared")
            else
                w_cand.C[i] == w_pre.C[i] || error("SETTLE-0: C[$i] changed")
                (w_pre.C[i] != 0 || w_cand.B[i] === w_pre.B[i]) || error("SETTLE-0: B[$i] of an empty site changed")
            end
        end
        w_cand.port.inflow === w_pre.port.inflow || error("SETTLE-0: port inflow changed")
        lhs = exsum(w_cand.A) + exsum(w_cand.B) + bf(w_cand.port.reservoir) + exsum(cell_B)
        rhs = exsum(w_pre.A) + exsum(w_pre.B) + bf(w_pre.port.reservoir)
        prec_ok(lhs, rhs)
        lhs == rhs || error("SETTLE-9: total not conserved (exact difference $(Float64(lhs - rhs)))")
        comp = only([c for c in components(w_pre) if S[1] in c])
        all(i -> i in comp, S) || error("SETTLE-9: the patch spans components")
        rem = setdiff(comp, S)
        (length(rem) >= K_REM_MIN && all(i -> w_cand.C[i] != 0, rem) && connected_set(w_cand, rem) &&
         LabCore.nconstituents(w_cand) >= K_REM_MIN) || error("SETTLE-9: the remainder ($(length(rem)) cells) is not a connected body >= $K_REM_MIN")
        return :ok
    end
end

# The precheck (S92-4 §3.1.1 (a)-(d)) on the pre-state, nothing written (C_req with the U_65 bound).
function presettle(w, n::Integer; fast::Bool = true)
    C = creq(n); mx = maximum(C)
    nl = 0; ub = 0.0
    if fast
        for i in eachindex(w.C)
            w.C[i] == 0 && continue
            nl += 1; d = w.B[i] - THETA_EXIST; d > 0.0 && (ub += d)
        end
        nl < 2 * K_CELLS + 1 && return (status = :no_patch, S = nothing, body_rem = Int[], creq = C)
    end
    S = fast ? find_patch(w) : select_patch_full(w)
    S === nothing && return (status = :no_patch, S = nothing, body_rem = Int[], creq = C)
    (fast && ub * 128.0 + 1.0 < mx) && return (status = :insufficient, S = S, body_rem = rem_sorted(w, S), creq = C)
    body_rem = rem_sorted(w, S)
    qs = 0
    for i in body_rem
        qs += q_units(w.B[i])
        fast && qs >= mx && break
    end
    qs >= mx || return (status = :insufficient, S = S, body_rem = body_rem, creq = C)
    all(m -> port_exact(w.port.reservoir, m), C) || return (status = :port_boundary_deferred, S = S, body_rem = body_rem, creq = C)
    return (status = :eligible, S = S, body_rem = body_rem, creq = C)
end

const NCUT = Threads.Atomic{Int}(0)
world_snap(w) = (copy(w.B), copy(w.A), copy(w.C), w.port.reservoir, w.port.outflow, w.port.inflow)
world_same(w, s) = bits_eq(w.B, s[1]) && bits_eq(w.A, s[2]) && w.C == s[3] && w.port.reservoir === s[4] && w.port.outflow === s[5] &&
                   w.port.inflow === s[6]
# The atomic settlement attempt at the end of a living step (spec §3.1; S92-4 try_emit_s92_4! with U_65).
function try_emit!(bed::BedCfg, life::OneLife2, ctx::EmitCtx; inj::Inj = NOINJ, fast::Bool = true)
    Threads.atomic_add!(NCUT, 1)
    (life.dead || AM._empty_body(life)) &&
        error("DEATH-GATE: cut requested on a $(life.dead ? "dead life" : "life with an empty body") at step $(ctx.step) (forbidden on the dying step and after death)")
    w_pre = life.w
    snap = world_snap(w_pre)
    parent_wires = canonical_wires(life.b)
    n = length(parent_wires)
    pc = presettle(w_pre, n; fast = fast && !inj.skip_precheck)
    next_seq = ctx.emit_seq + 1
    S = pc.S; body_rem = pc.body_rem
    if pc.status !== :eligible
        dc = 0; rc = 0
        if inj.draw_on_fail                                                     # NC-E2a only
            d = draw_mutation(bed, parent_wires, ctx.is_mut, ctx.seed, ctx.gen, ctx.slot, next_seq); dc += 1; rc += d.rng_calls
        end
        if !(inj.skip_precheck && S !== nothing)
            (dc == 0 && rc == 0) ||
                error("SETTLE-1c: the precheck failed ($(pc.status)) but $dc decision(s) / $rc RNG call(s) were made (no draw before the precheck passes)")
            world_same(w_pre, snap) || error("SETTLE-0: the parent's world changed during a failed precheck")
            return (status = pc.status, life = life, rec = nothing, decision_calls = 0, rng_calls = 0)
        end
    end
    cr = CountRng(mrng(tag_of(bed, "mut"), ctx.seed, ctx.gen, ctx.slot, next_seq), 0)
    op, child = draw_core(parent_wires, ctx.is_mut, cr); dc = 1
    if inj.redraw                                                               # NC-E2a only
        op, child = draw_core(parent_wires, ctx.is_mut, cr); dc = 2
    end
    rc = cr.n
    if inj.child_swap_none && op === :NONE && n >= 1                            # NC-E2b only
        child = sort(vcat(parent_wires[2:end], [first(e for e in U65 if !(e in parent_wires))]))
    end
    if inj.child_add_other && op === :ADD                                       # NC-E2c only
        added = only(setdiff(child, parent_wires))
        child = sort(vcat(parent_wires, [first(e for e in U65 if !(e in parent_wires) && e != added)]))
    end
    nc = length(child)
    billed = inj.free_copy ? 0 : inj.bill_parent_only ? n : max(n, nc)
    charged_cost = Float64(billed) * P_EDGE
    w_cand = deepcopy(w_pre)
    for i in S; w_cand.C[i] = 0x00; w_cand.B[i] = 0.0; end
    left = billed
    for i in body_rem
        left == 0 && break
        u = min(q_units(w_pre.B[i]), left); left -= u
        w_cand.B[i] -= Float64(u) * P_EDGE
    end
    LabCore.port_give!(w_cand.port, charged_cost)
    inj.port_delta != 0.0 && (w_cand.port.reservoir += inj.port_delta)       # NC-E6a only
    cell_B = [w_pre.B[i] for i in S]                                           # values copied, no arithmetic
    inj.swap_cells_settle && ((cell_B[1], cell_B[2]) = (cell_B[2], cell_B[1])) # NC-E6b only
    cell_rel = rel_coords(S)
    verify_spore_settlement!(bed, w_pre, w_cand, life.b, ctx, S, body_rem, cell_B, cell_rel, charged_cost, billed, op, child, dc, rc)
    left == 0 || error("SETTLE-0: $left units left undebited")
    world_same(w_pre, snap) || error("SETTLE-0: the parent's world changed during the attempt")
    rec = SporeRecord((ctx.gen, ctx.slot, next_seq), ctx.seed, ctx.arm, ctx.gen, ctx.slot, next_seq, ctx.step, op, dc, rc,
                      copy(parent_wires), n, child, nc, wires_sha(child), billed, charged_cost, copy(S), cell_rel, cell_B)
    return (status = :emitted, life = OneLife2(life.circuit, life.b, life.perm, life.noise, w_cand, life.pool, life.t, false, nothing),
            rec = rec, decision_calls = dc, rng_calls = rc)
end

# ================================================================ registry and germination (spec §3.1)
struct SporeRegistry
    owner_seed::Int
    owner_arm::String
    records::Dict{SporeId,SporeRecord}
    consumed::Set{SporeId}
    founder_slots_used::Set{Int}
    lk::ReentrantLock
end
SporeRegistry(seed::Integer, arm::AbstractString) =
    SporeRegistry(Int(seed), String(arm), Dict{SporeId,SporeRecord}(), Set{SporeId}(), Set{Int}(), ReentrantLock())
function register_spore!(reg::SporeRegistry, rec::SporeRecord)
    lock(reg.lk) do
        (rec.owner_seed == reg.owner_seed && rec.owner_arm == reg.owner_arm) ||
            error("REGISTRY-OWNER: spore of ($(rec.owner_seed), $(rec.owner_arm)) registered in ($(reg.owner_seed), $(reg.owner_arm))")
        rec.spore_id == (rec.emitted_gen, rec.parent_slot, rec.emit_seq) || error("REGISTRY-ID: spore_id $(rec.spore_id) malformed")
        canon_wires(rec.wires) == rec.wires || error("WIRES-ORDER: the spore wires are not in canonical order")
        haskey(reg.records, rec.spore_id) && error("REGISTRY-ID: spore $(rec.spore_id) registered twice")
        reg.records[rec.spore_id] = deepcopy(rec)
    end
end

# The shared germination helper: carrier, the child world (reservoir 300.0, spontaneous = false, anchor (12, 12)), the site-by-site
# 0-bit check, the 2400-bit germination conservation and the 14-node circuit built from germ_wires only.
function _build_and_verify_germinated_life(cell_rel, cell_B, germ_wires, noise::Integer; inj::Inj = NOINJ)
    cB = inj.no_carrier ? Float64[] : copy(cell_B)                              # NC-E6d only
    cr = inj.no_carrier ? Tuple{Int,Int}[] : copy(cell_rel)
    (length(cB) == K_CELLS && length(cr) == K_CELLS) ||
        error("GERM-CARRIER: $(length(cB)) carrier cells / $(length(cr)) coordinates, need $K_CELLS")
    all(b -> isfinite(b) && b >= THETA_EXIST, cB) || error("GERM-CARRIER: a carrier cell below THETA_EXIST")
    (cr[1] == (0, 0) && all(d -> -12 <= d[1] <= 11 && -12 <= d[2] <= 11, cr)) ||
        error("GERM-CARRIER: relative coordinates $(cr) not anchored in -12..11")
    wc = LabCore.make_world(; reservoir = CHILD_RESERVOIR, spontaneous = false)
    sites = [site(12 + dx, 12 + dy) for (dx, dy) in cr]
    length(unique(sites)) == K_CELLS || error("GERM-CARRIER: carrier cells overlap")
    connected_set(wc, sites) || error("GERM-CARRIER: the carrier cells are not 4-connected")
    for (m, i) in enumerate(sites)
        src = (inj.swap_cells_germ && m <= 2) ? 3 - m : m                       # NC-E6b only
        wc.B[i] = cB[src]; wc.C[i] = 0x01
    end
    if inj.spontaneous                                                          # NC-E6d only
        wc.spontaneous = true; wc.A[site(0, 0)] += 0.5
    end
    for (m, i) in enumerate(sites)
        (wc.B[i] === cB[m] && wc.C[i] === 0x01) ||
            error("GERM-SITE: child site $i holds $(wc.B[i]) (C $(wc.C[i])), the carrier value $m is $(cB[m])")
    end
    setprecision(BigFloat, BIGPREC) do
        (exsum(wc.B) == exsum(cB) && bf(wc.port.reservoir) == bf(CHILD_RESERVOIR) && exsum(wc.A) == 0 &&
         wc.spontaneous === false && LabCore.nconstituents(wc) == K_CELLS) ||
            error("GERM-CONSERVE: the child world is not exactly the carrier + reservoir $(CHILD_RESERVOIR) with spontaneous = false " *
                  "(A sum $(Float64(exsum(wc.A))), spontaneous $(wc.spontaneous), cells $(LabCore.nconstituents(wc)))")
    end
    ws = canon_wires(germ_wires)
    b = (inj.restore_std && isempty(ws)) ? build_circuit_from_wires(STD22) : build_circuit_from_wires(ws)   # NC-E5c only: STD_22
    (length(b.edges) == length(ws) && canonical_wires(b) == ws) ||
        error("GERM-WIRES: the child circuit has $(length(b.edges)) edges for $(length(ws)) germination wires")
    return OneLife2(LabCore.init(b), b, copy(PERM17), Int(noise), wc, [0.0, 0.0], 0, false, nothing)
end

founder_ser(cell_rel, cell_B) = join(["$(dx),$(dy),$(bytes2hex(reinterpret(UInt8, [htol(b)])))" for ((dx, dy), b) in zip(cell_rel, cell_B)], ";")
founder_sha_of(cell_rel, cell_B) = bytes2hex(sha256(founder_ser(cell_rel, cell_B)))
founder_ok(bed::BedCfg, fp) = founder_sha_of(fp.cell_rel, fp.cell_B) == fp.sha && fp.sha == founder_patch(bed).sha && fp.sha == bed.founder_sha

# Gen 0 germination: slot 1..N_POP once per registry, the founder patch's canonical hash, canonical 22 wires in U_48 (no rb / md edge).
function germinate_founder!(bed::BedCfg, reg::SporeRegistry, slot::Integer, fp, gen0_ws; allow_empty::Bool = false, inj::Inj = NOINJ)
    lock(reg.lk) do
        1 <= slot <= N_POP || error("FOUNDER-SLOT: slot $slot outside 1..$N_POP")
        slot in reg.founder_slots_used && error("FOUNDER-SLOT: slot $slot already germinated (Gen 0 germinates once per slot)")
        founder_ok(bed, fp) || error("FOUNDER-SHA: the founder patch's canonical SHA-256 differs (frozen $(bed.founder_sha))")
        ws = gen0_ws
        (is_canonical(ws) && in_u48(ws)) || error("FOUNDER-WIRES: the Gen 0 wires are not canonical in U_48")
        (length(ws) == INIT_EDGES || (allow_empty && isempty(ws))) || error("FOUNDER-WIRES: $(length(ws)) Gen 0 wires, need $INIT_EDGES")
        life = _build_and_verify_germinated_life(fp.cell_rel, fp.cell_B, ws, noise_state(bed, reg.owner_seed, 0, slot); inj = inj)
        push!(reg.founder_slots_used, Int(slot))
        return life
    end
end
# The re-evaluation germination: FOUNDER_PATCH + the given canonical wires (any subset of U_65), slot 1..N_REEVAL once per registry,
# the re-evaluation noise key (seed, slot) shared by every condition.
function germinate_reeval!(bed::BedCfg, reg::SporeRegistry, slot::Integer, fp, ws)
    lock(reg.lk) do
        reg.owner_arm == REEVAL_ARM_NAME || error("REEVAL-REGISTRY: registry of $(reg.owner_arm)")
        1 <= slot <= N_REEVAL || error("REEVAL-SLOT: slot $slot outside 1..$N_REEVAL")
        slot in reg.founder_slots_used && error("REEVAL-SLOT: slot $slot already germinated")
        founder_ok(bed, fp) || error("FOUNDER-SHA: the founder patch's canonical SHA-256 differs (frozen $(bed.founder_sha))")
        is_canonical(ws) || error("REEVAL-WIRES: the re-evaluation wires are not canonical in U_65")
        life = _build_and_verify_germinated_life(fp.cell_rel, fp.cell_B, ws, reeval_noise_state(bed, reg.owner_seed, slot))
        push!(reg.founder_slots_used, Int(slot))
        return life
    end
end
# The germination wires (spec §3.1: every arm inherits the spore's wires). NC-E3a / NC-E3b inject the S92-4 no-inheritance faults:
# an independent same-size rewiring (:independent) and the parent's wires (:parent_n).
function germ_wires_for(bed::BedCfg, rec::SporeRecord, seed::Integer, gen::Integer, slot::Integer; inj::Inj = NOINJ)
    if inj.germ_case === :independent                                            # NC-E3a only
        return canon_wires(fy_sample(mrng(tag_of(bed, "nc_independent"), seed, gen, slot), U65, rec.child_n_edges))
    end
    inj.germ_case === :parent_n && return copy(rec.parent_wires)                # NC-E3b only
    return copy(rec.wires)
end
# G1..G31 germination: every check before the consumption mark; a failure leaves the spore unconsumed.
function germinate_structural_spore!(bed::BedCfg, reg::SporeRegistry, spore::SporeRecord, target_gen::Integer, target_slot::Integer,
                                           germ_wires; inj::Inj = NOINJ)
    lock(reg.lk) do
        (spore.owner_seed == reg.owner_seed && spore.owner_arm == reg.owner_arm) ||
            error("REGISTRY-OWNER: spore $(spore.spore_id) of ($(spore.owner_seed), $(spore.owner_arm)) germinated in ($(reg.owner_seed), $(reg.owner_arm))")
        id = spore.spore_id
        haskey(reg.records, id) || error("REGISTRY-UNKNOWN: spore $id is not registered")
        sp = reg.records[id]
        rec_digest(sp) == rec_digest(spore) || error("REGISTRY-MISMATCH: spore $id differs from the registered copy")
        id in reg.consumed && error("REGISTRY-CONSUMED: spore $id has already germinated (a second germination is rejected)")
        (target_gen >= 1 && sp.emitted_gen == target_gen - 1) ||
            error("REGISTRY-GEN: spore $id emitted in generation $(sp.emitted_gen), germination in generation $target_gen (needs emitted_gen == target_gen - 1)")
        1 <= target_slot <= N_POP || error("REGISTRY-SLOT: target slot $target_slot outside 1..$N_POP")
        wc = inj.wires_case
        ws = wc === :germ_dup ? [(9, 9), (9, 9)] : wc === :germ_rdst ? [(9, 1)] : wc === :germ_rbdst ? [(9, RB_NODE)] :
             wc === :germ_mdsrc ? [(MD_NODE, 9)] : germ_wires                                                  # NC-E5a/b, NC-I7 only
        canon_wires(ws) == ws || error("WIRES-ORDER: the germination wires are not in canonical order")
        length(ws) == sp.child_n_edges || error("GERM-NEDGES: $(length(ws)) germination wires, the spore's child_n_edges is $(sp.child_n_edges)")
        (ws == sp.wires && wires_sha(ws) == sp.wires_sha256) || error("GERM-INHERIT: the germination wires differ from the spore's wires")
        life = _build_and_verify_germinated_life(sp.cell_rel, sp.cell_B, ws, noise_state(bed, reg.owner_seed, target_gen, target_slot); inj = inj)
        push!(reg.consumed, id)
        return life
    end
end
# ================================================================ the engine: _live_common (source copy of one_life.jl _live)
const AD8 = AM.AUEATabLMemAdapter(:C0_B8)
const SELF_REF = :self_body          # the reference of the individual's own body (bf_source :self_live)
# The YOKED input of (seed, g, slot) (spec §3.2): the donor flags before the circular offset, the offset, the read sequence, the
# number of donors, the donor read at each step head, and the origin metadata (only make_yoked_input builds it).
struct YokedInput
    origin_arm::String
    origin::NTuple{3,Int}
    flags::Vector{Bool}
    off::Int
    seq::Vector{Bool}
    n_donors::Int
    donor_at::Vector{Int}
    digest::String
end
function yoked_digest(origin_arm, origin, flags, off, n_donors, donor_at)
    io = IOBuffer(); write(io, codeunits(origin_arm)); for v in origin; write(io, htol(Int64(v))); end
    write(io, UInt8.(flags)); write(io, htol(Int64(off)), htol(Int64(n_donors))); for v in donor_at; write(io, htol(Int64(v))); end
    return bytes2hex(sha256(take!(io)))
end
# One run configuration: the settlement owner, the body-flag source, the division mode and the donor input (YOKED only).
# One run configuration: the settlement owner, the body-flag source, the division mode and the donor input (YOKED only).
struct RunCfg
    arm::String
    is_mut::Bool
    bf_source::Symbol        # :self_live | :off_zero | :yoked_donor
    div_mode::Symbol         # :normal | :forced_div | :no_div | :md_rb_off | :time_gate | :donor (the YOKED donors: donor_allow_div_fn)
    donor::Union{Nothing,YokedInput}
end
cfg_arm(a::ArmCfg; donor = nothing) = RunCfg(a.name, a.is_mut, a.bf_source, :normal, donor)
cfg_reeval(c::ReevalCond; donor = nothing) = RunCfg(REEVAL_ARM_NAME, false, c.bf_source, c.div_mode, donor)
const CFG_FOUNDER = RunCfg(FOUNDER_ARM.name, false, :off_zero, :normal, nothing)
const CFG_DONOR = RunCfg(DONOR_ARM.name, false, :off_zero, :donor, nothing)
# the counterfactual state of :md_rb_off (old_no_rb, prev_no_rb; rb ~> md route of the wiring)
mutable struct CFState
    old::Vector{Bool}
    prev::Vector{Bool}
    route::Bool
end
mutable struct HB
    bed::BedCfg
    draw::Any
    s::Int
    arm::String
    bf_source::Symbol
    donor::Any
    explore::Bool
    div_mode::Symbol
    inj::Inj
    flip::Bool
    sig::Float64             # the step-head body signal of the own live cells (S92-5 min_B_pre, S92-6 mean_A_pre)
    self_flag::Bool          # body_flag_fn's flag on the own live cells at the step head
    divisible::Bool
    bf_step::Bool
    bf_used::Symbol
    bf_ref::Any
    allow_div::Bool
    harvest::Float64
    kc::Float64
    mcost::Float64
    nk_active::Int
    n_md::Int
    nk::Int
    acting::Vector{Int}
    d::Vector{Float64}
    ndiv::Int
    ndq::Int
    st_pre::Any
    pred_pre::Any
    life_pre::Any
    ru_s::UInt64
    cf::Any
    nw_no_rb::Vector{Bool}
    dsig::Float64            # :donor only: donor_body_flag_fn's signal and flag at the step head, and donor_allow_div_fn's permission
    dflag::Bool
    dallow::Bool
end
HB(bed::BedCfg, draw, s::Integer, cfg::RunCfg; inj::Inj = NOINJ, flip::Bool = false) =
    HB(bed, draw, Int(s), cfg.arm, cfg.bf_source, cfg.donor, !inj.explore_off, cfg.div_mode, inj, flip, NaN, false, false, false, :none, nothing,
       true, 0.0, 0.0, 0.0, 0, 0, 0, Int[], Float64[], 0, 0, nothing, nothing, nothing, UInt64(0), nothing, Bool[], NaN, false, true)

# The experiment's body flag on the own live cells `body` of the world w (never evaluated on an empty body: no division by zero).
function own_flag(bed::BedCfg, w, body)
    isempty(body) && error("INTERO-EMPTY: the body signal was asked on an empty body (no evaluation, no division by zero)")
    r = bed.body_flag_fn(w, body)
    r isa Tuple{Float64,Bool} || error("INTERO-SIGNAL: body_flag_fn of $(bed.name) returned $(typeof(r))")
    return r
end
# The YOKED donor's flag and division permission from the experiment's callbacks (on the donor's own non-empty step-head body).
function donor_flag(bed::BedCfg, w, body)
    isempty(body) && error("INTERO-EMPTY: the donor signal was asked on an empty body (no evaluation, no division by zero)")
    r = bed.donor_body_flag_fn(w, body)
    r isa Tuple{Float64,Bool} || error("INTERO-SIGNAL: donor_body_flag_fn of $(bed.name) returned $(typeof(r))")
    return r
end
function donor_allow(bed::BedCfg, bf_d::Bool, w, body)
    r = bed.donor_allow_div_fn(bf_d, w, body)
    r isa Bool || error("DIV-GATE: donor_allow_div_fn of $(bed.name) returned $(typeof(r))")
    return r
end
# The step head (inserted after `body` of _live, before step_s91b! and the matter step): explore asserted, the signal over the live
# cells, the divisible-cell flag, the body flag read from its source (the source and the reference recorded), and the st_pre snapshot.
function bed_head!(hx::HB, circuit, w, body)
    hx.explore === true || error("INTERO-EXPLORE: explore = $(hx.explore) (md is driven only through its stale in-edges; explore = true is required)")
    bed = hx.bed
    if hx.inj.future_bf                                                             # NC-I4 only: the matter-updated (future) state
        wf = deepcopy(w); LabCore.step!(wf, ())
        fb = [i for i in eachindex(wf.C) if wf.C[i] != 0]
        hx.sig, hx.self_flag = isempty(fb) ? (Inf, false) : own_flag(bed, wf, fb)
    else
        hx.sig, hx.self_flag = own_flag(bed, w, body)
    end
    if hx.div_mode === :donor                                                       # the YOKED donors: the experiment's callbacks
        hx.dsig, hx.dflag = donor_flag(bed, w, body)
        hx.dallow = donor_allow(bed, hx.dflag, w, body)
    end
    hx.divisible = any(i -> w.C[i] != 0 && w.B[i] >= THETA_DIV, eachindex(w.C))
    inj = hx.inj; src = hx.bf_source
    src === :off_zero && inj.off_case === :self_source && (src = :self_live)          # NC-I1 only
    src === :yoked_donor && inj.yoked_case === :self_source && (src = :self_live)     # NC-I2 only
    self = hx.self_flag
    if src === :self_live
        v = self; used = :self_live; ref = SELF_REF
    elseif src === :off_zero
        v = inj.off_case === :true_value; used = :off_zero; ref = nothing             # NC-I1 :true_value only gives true
    elseif src === :yoked_donor
        if inj.yoked_case === :self_ref                                               # NC-I2 only: tagged yoked, reads its own body
            v = self; used = :yoked_donor; ref = SELF_REF
        else
            v = hx.donor.seq[hx.s+1]; used = :yoked_donor; ref = hx.donor
        end
    else
        error("INTERO-SOURCE: unknown body-flag source $src")
    end
    hx.flip && (v = true)        # the 1-bit rb flip diagnosis and the unit tests: the body flag set on this step only
    hx.bf_step = v; hx.bf_used = used; hx.bf_ref = ref
    if hx.div_mode === :md_rb_off
        hx.st_pre = (q = copy(circuit.q), sg = copy(circuit.sg), h = copy(circuit.h), lastM = circuit.lastM === nothing ? nothing : copy(circuit.lastM),
                     t = circuit.t, active = copy(circuit.active), prev = circuit.prev === nothing ? nothing : copy(circuit.prev))
    end
    return nothing
end
# After the patch acts of _live (read-only record; NC-I6 :mcost charges md as a patch act).
function bed_after_acting!(hx::HB, b, out, acting)
    if hx.inj.md_side === :mcost                                                      # NC-I6 only
        for m in out.acting; (b.kind[m] == 'M' && b.patch[m] == MD_PATCH) && push!(acting, 1); end
    end
    hx.acting = copy(acting); hx.d = copy(out.d)
    return nothing
end
# The upkeep count: nk = nk_active + n_md (spec §2, every arm and condition).
function bed_nk!(hx::HB, b, circuit, nk_active::Int)
    n_md = count(e -> e[2] == MD_NODE, b.edges)
    hx.nk_active = nk_active; hx.n_md = n_md
    inj = hx.inj
    nk = nk_active + n_md
    inj.free_md && (nk = nk_active)                                                       # NC-I8 only
    inj.md_side === :kc_on_fire && (nk = nk_active + (circuit.active[MD_NODE] ? n_md : 0))  # NC-I6 only
    if inj.bill_skew !== :none && hx.arm == inj.bill_skew_arm                              # NC-I9 only
        nk = inj.bill_skew === :md ? nk_active : nk_active + n_md + 1
    end
    hx.nk = nk
    return nk
end
# The draw hook of the counterfactual: pred_pre (saved before the step), the step-fixed ru[s + 1], exp_step = s; a fresh box (read only).
cf_draw(hx::HB) = AM._make_draw(AM._Box(AM.NOREC), AD8,
                                  AM.AUEATabLMemState(hx.life_pre, hx.pred_pre, MC.MemoryState(), AD8.cfg, hx.s, AM.NOPENDING, AM.NOREC), hx.ru_s)
# The circuit step of core/circuit.jl:122-170 up to nw (contrast :bin3, explore, memory, orient, idle_first, core_gate on; sil empty;
# rest_off off), from a snapshot sp of (q, sg, h, lastM, t) and the given old / prev vectors; receptors (kind R) take recv[u], the body
# receptor (feat -1) rb_val; the candidate competition with rank (pv from old), idle_first (sp.lastM, zeros when nothing) and the draw.
function nw_replica(b::LabCore.Circuit, sp, old::AbstractVector{Bool}, prev::AbstractVector{Bool}, recv::AbstractVector{Bool}, rb_val::Bool,
                    drawf, y3)
    n = length(b.names); ne = length(b.edges); now = sp.t + 1; FORGET = LabCore.FORGET
    onset = [b.kind[u] == 'R' && old[u] && !prev[u] for u in 1:n]
    idle(u) = b.kind[u] == 'M' && b.patch[u] <= 2 && sp.lastM !== nothing && now - sp.lastM[u] > FORGET
    stale = [b.kind[u] != 'R' && !isempty(b.ins[u]) && (idle(u) || all(k -> sp.q[k] == 0 && sp.sg[k] == 0, b.ins[u])) for u in 1:n]
    total = zeros(Int, n); conf = zeros(Int, n); habit = zeros(Int, n); drove = falses(ne)
    for (k, (a, c, w)) in enumerate(b.edges)
        if (sp.q[k] >= 1 || sp.sg[k] >= 1 || stale[c] || (onset[a] && sp.q[k] == 0 && sp.sg[k] == 0 && sp.h[k] == 0)) && old[a]
            total[c] += w
            if sp.q[k] >= 1; conf[c] += w; elseif sp.sg[k] >= 1; habit[c] += w; end
            drove[k] = true
        end
    end
    nw = Vector{Bool}(undef, n)
    for u in 1:n
        nw[u] = b.kind[u] == 'R' ? (b.feat[u] == -1 ? rb_val : recv[u]) : total[u] >= b.theta[u]
    end
    for u in 1:n
        (b.kind[u] == 'M' && (b.patch[u] <= 2 || b.patch[u] == 4) && nw[u]) || continue
        any(k -> drove[k] && b.kind[b.edges[k][1]] == 'C', b.ins[u]) || (nw[u] = false)
    end
    motors = [u for u in 1:n if b.kind[u] == 'M']
    cand = [m for m in motors if nw[m] && (b.patch[m] <= 2 || b.patch[m] == 4)]
    lastM = sp.lastM === nothing ? zeros(Int, n) : sp.lastM
    win = 0
    if length(cand) > 1
        key(m) = conf[m] * 1_000_000 + habit[m] * 1_000 + total[m]
        function rank(cs)
            best = maximum(key, cs); tied = [m for m in cs if key(m) == best]; pv = [m for m in tied if old[m]]
            pool = isempty(pv) ? tied : pv
            return pool[argmin([b.patch[m] for m in pool])]
        end
        win = rank(cand)
        idl = [m for m in cand if now - lastM[m] > FORGET]
        isempty(idl) || (win = rank(idl))
        dcs = isempty(idl) ? cand : idl
        win = drawf(cand, dcs, win, key, b, conf, habit, total, y3, old)
        for m in cand; m != win && (nw[m] = false); end
    end
    return (nw = nw, win = win, cand = cand)
end
# The division gate (inserted before step!(w, ...) of _live, after the KC / MCOST / pools; spec §2).
# The division gate (inserted before step!(w, ...) of _live, after the KC / MCOST / pools).
function bed_gate!(hx::HB, circuit, b, y)
    m = hx.div_mode
    m === :normal && return (hx.inj.normal_nodiv ? false : !circuit.active[MD_NODE])    # NC-I5 only: false while md is off
    m === :forced_div && return true
    m === :no_div && return false
    if m === :time_gate
        isempty(hx.bed.time_gate) && error("DIV-GATE: :time_gate without a time window in $(hx.bed.name)")
        return !(hx.s in hx.bed.time_gate)
    end
    m === :donor && return hx.dallow                                                   # donor_allow_div_fn at the step head
    m === :md_rb_off || error("DIV-GATE: unknown division mode $m")
    sp = hx.st_pre; cf = hx.cf; y3 = [y[1], y[2], 0.0]
    nwl = circuit.active
    # the replica of the live step (the same inputs give circuit.active bit for bit; checked every step)
    rep = nw_replica(b, sp, sp.active, sp.prev === nothing ? sp.active : sp.prev, nwl, hx.bf_step, cf_draw(hx), y3)
    rep.nw == nwl || error("MDRBOFF-REPLICA: the replica of the live circuit step differs from circuit.active at step $(hx.s)")
    # the counterfactual: rb fixed false, old_no_rb / prev_no_rb, st_pre, pred_pre and the step-fixed ru[s + 1]
    c = nw_replica(b, sp, cf.old, cf.prev, nwl, false, cf_draw(hx), y3)
    nwn = c.nw
    hx.inj.cf_shortcircuit && (nwn[MD_NODE] = nwl[MD_NODE])                            # NC-I11 (b) only
    hx.inj.cf_over && (nwn[MD_NODE] = nwl[MD_NODE] && !sp.active[RB_NODE])             # NC-I11 (a) only
    (cf.route || nwn[MD_NODE] === nwl[MD_NODE]) ||
        error("MDRBOFF-COUNTER: the wiring has no rb ~> md route but nw_no_rb[md] = $(nwn[MD_NODE]) != nw_live[md] = $(nwl[MD_NODE]) at step $(hx.s)")
    cf.prev = cf.old; cf.old = nwn; hx.nw_no_rb = copy(nwn)
    return !nwn[MD_NODE]
end
# the division decision (matter.jl step!): may_divide is asked once per live cell with B >= THETA_DIV after the metabolism (a read-only
# count of the decision-time divisible cells)
bed_may!(hx::HB) = (hx.ndq += 1; hx.allow_div)
function rep1(f, anchor, new)
    n = length(findall(anchor, f)); n == 1 || error("anchor occurs $n times: $anchor")
    return replace(f, anchor => new)
end
# _live_common: core/one_life.jl's _live copied from its source text; insertions: the step head (signal, body flag, st_pre),
# LabCore.step_s91b! (draw hook, body_flag, explore), read-only meters, the KC count nk_active + n_md and the division gate; no in-place
# optimization.
function _bed_live_source()
    src = read(joinpath(BED_BOOT.lab, "core", "one_life.jl"), String)
    i = findfirst("function _live(s::OneLife{L}, g,", src); i === nothing && error("anchor: _live")
    j = findnext("\nend\n", src, i[1]); f = src[i[1]:j[end]]
    f = rep1(f, "function _live(s::OneLife{L}, g,", "function _live_common(hx, s::OneLife{L}, g,")
    a = "    body = [i for i in eachindex(w.C) if w.C[i] != 0]\n"
    f = rep1(f, a, a * "    bed_head!(hx, circuit, w, body)\n")
    f = rep1(f, "out = step!(circuit, b, [y[1], y[2], 0.0]; noise = noise,",
                "out = LabCore.step_s91b!(circuit, b, [y[1], y[2], 0.0]; draw = hx.draw, body_flag = hx.bf_step, explore = hx.explore, noise = noise,")
    a = "    acting = [b.patch[m] for m in out.acting if b.patch[m] <= 2]; d = out.d\n"
    f = rep1(f, a, a * "    bed_after_acting!(hx, b, out, acting)\n")
    f = rep1(f, "    nk = count(k -> circuit.q[k] >= 1 || circuit.sg[k] >= 1, eachindex(circuit.q))\n",
                "    nk = bed_nk!(hx, b, circuit, count(k -> circuit.q[k] >= 1 || circuit.sg[k] >= 1, eachindex(circuit.q)))\n")
    t = "                take = min(pool[k], d[k] * U); pool[k] -= take\n"
    f = rep1(f, t, t * "                hx.harvest += take\n")
    f = rep1(f, "    port_give!(w.port, paid)\n    if !isempty(acting)\n", "    port_give!(w.port, paid)\n    hx.kc += paid\n    if !isempty(acting)\n")
    f = rep1(f, "        port_give!(w.port, paid)\n    end\n", "        port_give!(w.port, paid)\n        hx.mcost += paid\n    end\n")
    f = rep1(f, "    step!(w, ())\n", "    hx.allow_div = bed_gate!(hx, circuit, b, y)\n    born0 = w.born\n" *
                                    "    step!(w, (), LabCore.Ctl(may_divide = _ -> bed_may!(hx)))\n    hx.ndiv = w.born - born0\n")
    return f
end
const BED_LIVE_SRC = try; _bed_live_source(); catch e; bed_bootstrap_fail(BED_BOOT, e, "core/one_life.jl"); end
module BedLive
import Main.LabCore
import Main.LabCore: Mulberry, step!, port_give!, port_take!, state_int32
import Main.AdapterAUEATabLMem: OneLife
import Main: bed_head!, bed_after_acting!, bed_nk!, bed_gate!, bed_may!
end
try; Core.eval(BedLive, Meta.parse(BED_LIVE_SRC)); catch e; bed_bootstrap_fail(BED_BOOT, e, "core/one_life.jl (_live source copy)"); end

const NLIVE = Threads.Atomic{Int}(0)
const NDETECT = Threads.Atomic{Int}(0)
bed_live(hx, life, g) = (Threads.atomic_add!(NLIVE, 1);
                         Base.invokelatest(BedLive._live_common, hx, life, g, U_LIFE, MCOST_LIFE, KC_LIFE, :bin3, true, true, false))
bed_detect(life) = (Threads.atomic_add!(NDETECT, 1); AM._detect(life))
life_digest(l, pred::AM.TabL) = bytes2hex(sha256(vcat(AM.onelife_encode(l), AM.pred_bytes(pred))))
body_cells(w) = [i for i in eachindex(w.C) if w.C[i] != 0]

# ---------------------------------------------------------------- the per-step guards (every living step of run_individual)
# The body flag: its source and reference are the configuration's (I1 / I2 / I3), the signal and the flag equal the independent
# evaluation on the step-head life (causal order, I4), and its value is false (off), the donor sequence's (yoked) or the flag (self).
function check_bf!(hx::HB, cfg::RunCfg, life_head::OneLife2, s::Integer; flip_at::Integer = -1)
    want = cfg.bf_source
    tag = want === :off_zero ? "INTERO-OFF" : want === :yoked_donor ? "INTERO-YOKED" : "INTERO-SELF"
    hx.bf_used === want || error("$tag: the body flag was read from $(hx.bf_used); the source of $(cfg.arm) is $want (step $s)")
    if want === :yoked_donor
        hx.bf_ref === cfg.donor || error("$tag: the body flag reference is not the donor sequence of $(cfg.arm) ($(hx.bf_ref === SELF_REF ? "own body" : typeof(hx.bf_ref))) at step $s")
    elseif want === :self_live
        hx.bf_ref === SELF_REF || error("$tag: the body flag reference is not the own body at step $s")
    else
        hx.bf_ref === nothing || error("$tag: the off source holds a reference at step $s")
    end
    w = life_head.w
    sg, fl = own_flag(hx.bed, w, body_cells(w))
    (hx.sig === sg && hx.self_flag === fl) ||
        error("INTERO-CAUSAL: $(hx.bed.signal) $(hx.sig) != the step-head value $sg (computed after the matter step?) at step $s")
    if cfg.div_mode === :donor
        dsg, dfl = donor_flag(hx.bed, w, body_cells(w))
        (hx.dsig === dsg && hx.dflag === dfl && hx.dallow === donor_allow(hx.bed, dfl, w, body_cells(w))) ||
            error("INTERO-CAUSAL: the donor signal / flag / permission ($(hx.dsig), $(hx.dflag), $(hx.dallow)) != the step-head callbacks ($dsg, $dfl) at step $s")
    end
    ev = s == flip_at ? true : want === :off_zero ? false : want === :yoked_donor ? cfg.donor.seq[s+1] : fl
    hx.bf_step === ev || error("$tag: body flag $(hx.bf_step) != the expected $ev at step $s")
    return nothing
end
# The division gate against the mode (I5).
function check_div!(hx::HB, cfg::RunCfg, nl::OneLife2, s::Integer)
    m = cfg.div_mode
    hx.div_mode === m || error("DIV-GATE: the step ran in mode $(hx.div_mode), the configuration is $m")
    ev = m === :normal ? !nl.circuit.active[MD_NODE] : m === :forced_div ? true : m === :no_div ? false :
         m === :time_gate ? !(s in hx.bed.time_gate) : m === :donor ? hx.dallow : m === :md_rb_off ? !hx.nw_no_rb[MD_NODE] :
         error("DIV-GATE: mode $m")
    hx.allow_div === ev || error("DIV-GATE: allow_div $(hx.allow_div) in mode $m, the gate gives $ev (md active $(nl.circuit.active[MD_NODE])) at step $s")
    return nothing
end
# and the KC paid equals the independent replay of _live's payment loop on the step-head balances with KC (nk_active + n_md).
function check_kc!(hx::HB, life_head::OneLife2, nl::OneLife2, s::Integer)
    c = nl.circuit; b = life_head.b
    nka = count(k -> c.q[k] >= 1 || c.sg[k] >= 1, eachindex(c.q))
    nmd = count(e -> e[2] == MD_NODE, b.edges)
    (hx.nk_active == nka && hx.n_md == nmd) || error("KC-MD: recorded (nk_active $(hx.nk_active), n_md $(hx.n_md)) != ($nka, $nmd) at step $s")
    all(k -> b.edges[k][2] != MD_NODE || (c.q[k] == 0 && c.sg[k] == 0), eachindex(b.edges)) || error("KC-MD: an md in-edge holds q / sg at step $s")
    w = life_head.w; body = body_cells(w)
    cost = KC_LIFE * (nka + nmd); paid = 0.0
    for i in body; m = min(w.B[i], cost / length(body)); paid += m; end
    hx.kc === paid || error("KC-MD: KC paid $(hx.kc) != KC x (nk_active $nka + n_md $nmd) replayed $paid at step $s")
    return nothing
end
# The YOKED input of a run (I3): the donor metadata (origin arm YOKED_DONOR, (seed, g, slot)), the offset key, the circular read and the digest.
function check_donor(bed::BedCfg, cfg::RunCfg, seed::Integer, g::Integer, slot::Integer)
    d = cfg.donor
    d isa YokedInput || error("YOKED-ORIGIN: $(cfg.arm) has no donor sequence")
    (d.origin_arm == DONOR_ARM.name && d.origin == (Int(seed), Int(g), Int(slot))) ||
        error("YOKED-ORIGIN: the donor sequence of ($seed, $g, $slot) comes from $(d.origin_arm) $(d.origin) (only YOKED_DONOR of the same (seed, g, slot))")
    (d.off == yoked_off(bed, seed, g, slot) && length(d.flags) == T_GEN && length(d.seq) == T_GEN && length(d.donor_at) == T_GEN &&
     all(s -> d.seq[s+1] === d.flags[(s+d.off)%T_GEN+1], 0:T_GEN-1) && all(x -> 1 <= x <= d.n_donors, d.donor_at) && d.n_donors <= T_GEN &&
     yoked_digest(d.origin_arm, d.origin, d.flags, d.off, d.n_donors, d.donor_at) == d.digest) ||
        error("YOKED-ORIGIN: the donor sequence of ($seed, $g, $slot) is not the circular read of its donor flags")
    return nothing
end

# One individual for `steps` steps from s0 (S48 §3.2 order): (1) dead: returned as it is; (2) alive flag with an empty body: the detection
# only; (3) the living step (_live_common + the TabL update on drawn steps) with the guards; a step that leaves the body empty is the dying
# step: no cut, the detection follows at once; (4) otherwise the settlement attempt at the step end (settle = true).
# Meters per phase (supply / depl / recov): steps with a divisible cell at the step head, of those with allow_div = false (suppression),
# body-flag ON steps and living steps. heads > 0: the step heads with body_flag false and a divisible cell (rb flip diagnosis), at most
# `heads`. trace: per step (s, body flag, active c1 / md, nw_no_rb c1 / md, allow_div, divisions).
function run_individual(bed::BedCfg, life::OneLife2, seed::Integer, g::Integer, slot::Integer, cfg::RunCfg, reg; steps::Integer = T_GEN,
                        ru::Vector{UInt64} = tabl_stream(bed, seed, g, slot, steps), drive = s -> gen_drive(bed, seed, g, s),
                        t0::Integer = t_depl_start(bed, seed, g), s0::Integer = 0, pred0 = AM.TabL(), max_emits::Integer = typemax(Int),
                        inj::Inj = NOINJ, fast::Bool = true, capture_pre::Bool = false, flip_at::Integer = -1,
                        heads::Integer = 0, trace::Bool = false, settle::Bool = true)
    length(ru) >= s0 + steps || error("run_individual: rand_u64 stream shorter than $(s0 + steps)")
    cfg.bf_source === :yoked_donor && check_donor(bed, cfg, seed, g, slot)
    pred = pred0
    emits = SporeRecord[]; preB_ok = true; prelife = nothing
    emit_seq = 0; nexec = 0; ndet = 0; ncut = 0; death = -1; deferred = 0; harvest = 0.0; kc = 0.0; kc_md = 0.0; kc_md_nom = 0.0; mcost = 0.0
    dv = zeros(Int, 3); sp = zeros(Int, 3); dq = zeros(Int, 3); spq = zeros(Int, 3); bfon = zeros(Int, 3); alv = zeros(Int, 3); md_on = 0; ndiv = 0
    probe = t0 + bed.depl_len - 1; depl_alive = false
    cfs = cfg.div_mode === :md_rb_off ? CFState(copy(life.b.initial), copy(life.b.initial), rb_md_route(canonical_wires(life.b))) : nothing
    hs = Any[]; tr = Any[]; divbits = UInt8[]
    for s in s0:s0+steps-1
        life.dead && break
        if AM._empty_body(life)
            life = bed_detect(life); ndet += 1; death = s; break
        end
        gd = drive(s)
        AM._drive_ok(gd) || error("run_individual: drive $gd outside {0..5}^2 at step $s")
        box = AM._Box(AM.NOREC)
        ast = AM.AUEATabLMemState(life, pred, MC.MemoryState(), AD8.cfg, s, AM.NOPENDING, AM.NOREC)
        hx = HB(bed, AM._make_draw(box, AD8, ast, ru[s+1]), s, cfg; inj = inj, flip = s == flip_at)
        if cfs !== nothing
            hx.pred_pre = deepcopy(pred); hx.life_pre = life; hx.ru_s = ru[s+1]; hx.cf = cfs
        end
        lh = life
        nl = bed_live(hx, life, gd); nexec += 1
        check_bf!(hx, cfg, lh, s; flip_at = flip_at)
        check_div!(hx, cfg, nl, s)
        check_kc!(hx, lh, nl, s)
        r = box.rec
        pred = r.drawn ? AM.update_c(pred, r.k, r.a_draw, r.Y_t, AM.OpCount()) : pred
        harvest = harvest + hx.harvest; kc = kc + hx.kc; mcost = mcost + hx.mcost
        kc_md = kc_md + (hx.nk > 0 ? hx.kc * hx.n_md / hx.nk : 0.0); kc_md_nom = kc_md_nom + KC_LIFE * hx.n_md
        ph = phase_of(bed, t0, s)
        alv[ph] += 1; bfon[ph] += hx.bf_step
        if hx.divisible
            dv[ph] += 1; hx.allow_div || (sp[ph] += 1)
        end
        if hx.ndq > 0
            dq[ph] += 1; hx.allow_div || (spq[ph] += 1)
        end
        md_on += nl.circuit.active[MD_NODE]; ndiv += hx.ndiv
        push!(divbits, UInt8(hx.allow_div))
        (heads > 0 && length(hs) < heads && !hx.bf_step && hx.divisible) && push!(hs, (s = s, life = lh, pred = ast.pred))
        trace && push!(tr, (s = s, bf = hx.bf_step, c1 = nl.circuit.active[9], md = nl.circuit.active[MD_NODE],
                            c1_no_rb = isempty(hx.nw_no_rb) ? nothing : hx.nw_no_rb[9], md_no_rb = isempty(hx.nw_no_rb) ? nothing : hx.nw_no_rb[MD_NODE],
                            allow_div = hx.allow_div, ndiv = hx.ndiv, acting = copy(hx.acting), active = copy(nl.circuit.active),
                            nw_no_rb = copy(hx.nw_no_rb), drawn = box.rec.drawn))
        life = nl
        if AM._empty_body(life)
            settle && inj.post_death_cut && try_emit!(bed, life, EmitCtx(seed, cfg.arm, cfg.is_mut, g, slot, emit_seq, s))   # NC-E6c only
            life = bed_detect(life); ndet += 1; death = s; break
        end
        if settle
            ncut += 1
            res = try_emit!(bed, life, EmitCtx(seed, cfg.arm, cfg.is_mut, g, slot, emit_seq, s); inj = inj, fast = fast)
            if res.status === :emitted
                preB_ok &= bits_eq(res.rec.cell_B, [life.w.B[i] for i in res.rec.sites])
                capture_pre && prelife === nothing && (prelife = life)
                reg === nothing || register_spore!(reg, res.rec)
                push!(emits, res.rec); life = res.life; emit_seq = res.rec.emit_seq
                s == probe && (depl_alive = !life.dead && !AM._empty_body(life))
                length(emits) >= max_emits && break
            elseif res.status === :port_boundary_deferred
                deferred += 1
            end
        end
        s == probe && (depl_alive = !life.dead && !AM._empty_body(life))
    end
    alive_end = !life.dead && !AM._empty_body(life)
    finite = all(isfinite, life.w.A) && all(isfinite, life.w.B) && isfinite(life.w.port.reservoir) && isfinite(life.w.port.outflow) &&
             all(isfinite, life.pool) && isfinite(harvest) && isfinite(kc) && isfinite(mcost) && isfinite(kc_md) &&
             all(r -> isfinite(r.charged_cost) && all(isfinite, r.cell_B), emits)
    return (life = life, pred = pred, emits = emits, nexec = nexec, ndet = ndet, ncut = ncut, dead = life.dead, death = death,
            deferred = deferred, harvest = harvest, kc = kc, kc_md = kc_md, kc_md_nom = kc_md_nom, mcost = mcost,
            paid = count(r -> r.billed_edges >= 1, emits), zero_cost = count(r -> r.billed_edges == 0, emits), preB_ok = preB_ok,
            n_pre = length(emits), prelife = prelife, final_digest = life_digest(life, pred), finite = finite,
            dv = dv, sp = sp, dq = dq, spq = spq, bfon = bfon, alv = alv, md_on = md_on, ndiv = ndiv, depl_alive = depl_alive, alive_end = alive_end,
            heads = hs, trace = tr, div_digest = bytes2hex(sha256(divbits)))
end

# ================================================================ FOUNDER_PATCH of the experiment, computed once per configuration (no file read)
const FOUNDER_CACHE = Dict{Tuple{String,String,Int},Any}()
const FOUNDER_LOCK = ReentrantLock()
function compute_founder(bed::BedCfg)
    st = AM.make_s91b_initial_state(bed.founder_seed, AD8)
    l = st.life
    l.w.spontaneous === false || error("FOUNDER: the initial world of $(bed.founder_seed) has spontaneous = $(l.w.spontaneous)")
    b = build_circuit_from_wires(STD22)
    life = OneLife2(LabCore.init(b), b, l.perm, l.noise, l.w, l.pool, l.t, l.dead, l.death)
    ru = AM.rand_u64_stream(Int(derive_u32(tag_of(bed, "founder_tabl"), bed.founder_seed)), T_GEN)
    x = run_individual(bed, life, bed.founder_seed, 0, 0, CFG_FOUNDER, nothing; steps = T_GEN, ru = ru, drive = s -> AM.env_drive(:env_stat, s),
                       t0 = T_GEN, max_emits = 1, capture_pre = true)
    isempty(x.emits) && error("FOUNDER: no settlement within $T_GEN steps (startup error)")
    r = x.emits[1]
    (r.op === :NONE && r.billed_edges == 22 && length(r.cell_B) == K_CELLS) || error("FOUNDER: malformed founder settlement")
    return (cell_rel = copy(r.cell_rel), cell_B = copy(r.cell_B), sha = founder_sha_of(r.cell_rel, r.cell_B), sites = copy(r.sites),
            emitted_step = r.emitted_step, rec = r, pre_life = x.prelife)
end
founder_patch(bed::BedCfg) = lock(FOUNDER_LOCK) do
    get!(() -> compute_founder(bed), FOUNDER_CACHE, (bed.name, bed.tag, bed.founder_seed))
end
function gen0_digest_of(fsha::AbstractString, wl)
    io = IOBuffer(); write(io, codeunits(fsha))
    for ws in wl; wbytes(io, ws); end
    return bytes2hex(sha256(take!(io)))
end

# ================================================================ the YOKED donor sequences
# make_yoked_input takes (bed, seed, g, slot) only: no lineage, arm or individual of the evaluation is an argument. Donors: FOUNDER_PATCH +
# a uniform 22-edge U_48 wiring (yoked_wires), yoked_noise, a new TabL and yoked_tabl (indexed by the donor's own step t_d), the shared
# drive of (seed, g), the donor flag donor_body_flag_fn and the division donor_allow_div_fn (the experiment's callbacks, :donor), body_flag
# false, NOMUT settlement
# (no registry); a donor whose body is empty is replaced by the next one (donor_idx += 1) at the next step head, so every step's flag
# comes from a live donor (no zero fill after death).
function make_yoked_input(bed::BedCfg, seed::Integer, g::Integer, slot::Integer)
    seed = check_seed(bed, seed)
    fp = founder_patch(bed)
    dvt = drive_table(bed, seed, g)
    flags = Vector{Bool}(undef, T_GEN); donor_at = zeros(Int, T_GEN)
    di = 0; life = nothing; pred = AM.TabL(); ru = UInt64[]; td = 0; emit_seq = 0
    for s in 0:T_GEN-1
        if life === nothing || life.dead || AM._empty_body(life)
            di += 1
            di <= T_GEN || error("YOKED-DONOR: donor_idx $di > T_GEN")
            life = _build_and_verify_germinated_life(fp.cell_rel, fp.cell_B, yoked_wires(bed, seed, g, slot, di), yoked_noise_state(bed, seed, g, slot, di))
            pred = AM.TabL(); ru = yoked_tabl_stream(bed, seed, g, slot, di, T_GEN); td = 0; emit_seq = 0
        end
        box = AM._Box(AM.NOREC)
        ast = AM.AUEATabLMemState(life, pred, MC.MemoryState(), AD8.cfg, td, AM.NOPENDING, AM.NOREC)
        hx = HB(bed, AM._make_draw(box, AD8, ast, ru[td+1]), td, CFG_DONOR)
        lh = life
        nl = bed_live(hx, life, dvt[s+1])
        check_bf!(hx, CFG_DONOR, lh, td); check_div!(hx, CFG_DONOR, nl, td); check_kc!(hx, lh, nl, td)
        flags[s+1] = hx.dflag
        donor_at[s+1] = di
        r = box.rec
        pred = r.drawn ? AM.update_c(pred, r.k, r.a_draw, r.Y_t, AM.OpCount()) : pred
        life = nl; td += 1
        if AM._empty_body(life)
            life = bed_detect(life); continue
        end
        res = try_emit!(bed, life, EmitCtx(seed, DONOR_ARM.name, false, g, slot, emit_seq, s))
        res.status === :emitted && (life = res.life; emit_seq = res.rec.emit_seq)
    end
    off = yoked_off(bed, seed, g, slot)
    seq = [flags[(s+off)%T_GEN+1] for s in 0:T_GEN-1]
    return YokedInput(DONOR_ARM.name, (Int(seed), Int(g), Int(slot)), flags, off, seq, di, donor_at,
                      yoked_digest(DONOR_ARM.name, (Int(seed), Int(g), Int(slot)), flags, off, di, donor_at))
end
donor_line(d::YokedInput) = "DONOR $(d.origin[1]) $(d.origin[2]) $(d.origin[3]) $(d.n_donors) $(d.digest)"

# ================================================================ one lineage run (spec §4.1)
jaccard(a, b) = (isempty(a) && isempty(b)) ? 1.0 : length(intersect(a, b)) / length(union(a, b))
function ind_bytes(io, x)
    write(io, codeunits(x.final_digest))
    for v in (x.nexec, x.ndet, x.ncut, Int(x.dead), x.death, x.deferred, length(x.emits), x.paid, x.zero_cost, x.md_on, x.ndiv,
              Int(x.depl_alive), Int(x.alive_end), x.dv..., x.sp..., x.dq..., x.spq..., x.bfon..., x.alv...)
        write(io, htol(Int64(v)))
    end
    write(io, htol(x.harvest), htol(x.kc), htol(x.kc_md), htol(x.kc_md_nom), htol(x.mcost)); write(io, codeunits(x.div_digest))
end
strip_ind(x) = (nexec = x.nexec, ndet = x.ndet, ncut = x.ncut, dead = x.dead, death = x.death, deferred = x.deferred, harvest = x.harvest,
                kc = x.kc, kc_md = x.kc_md, kc_md_nom = x.kc_md_nom, mcost = x.mcost, n_emits = length(x.emits), paid = x.paid,
                zero_cost = x.zero_cost, preB_ok = x.preB_ok, n_pre = x.n_pre, final_digest = x.final_digest, finite = x.finite,
                dv = x.dv, sp = x.sp, dq = x.dq, spq = x.spq, bfon = x.bfon, alv = x.alv, md_on = x.md_on, ndiv = x.ndiv, depl_alive = x.depl_alive,
                alive_end = x.alive_end)
# The emergence audit of one generation's bank (spec §5.1 3 (a)): every mutation draw of a MUT settlement is a draw; the theoretical
# expectation adds 0.20 / (65 - n) for each draw whose parent lacks rb -> md (n < 65), and 0.20 x (#complement edges completing an
# rb ~> md directed path) / (65 - n) for each draw whose parent lacks a path; observed: ADD draws that created the edge / a path.
function emergence_audit(bank, is_mut::Bool)
    nd = 0; ed = 0.0; od = 0; ep = 0.0; op = 0
    is_mut || return (draws = 0, exp_direct = 0.0, obs_direct = 0, exp_path = 0.0, obs_path = 0)
    for r in bank
        nd += 1; pw = r.parent_wires; n = length(pw)
        n < NU65 || continue
        hd = (RB_NODE, MD_NODE) in pw; hp = reach_from(pw, RB_NODE)[MD_NODE]
        hd || (ed += P_ADD / (NU65 - n))
        if !hp
            cnt = count(e -> !(e in pw) && reach_from(vcat(pw, [e]), RB_NODE)[MD_NODE], U65)
            ep += P_ADD * cnt / (NU65 - n)
        end
        if r.op === :ADD
            (!hd && (RB_NODE, MD_NODE) in r.wires) && (od += 1)
            (!hp && reach_from(r.wires, RB_NODE)[MD_NODE]) && (op += 1)
        end
    end
    return (draws = nd, exp_direct = ed, obs_direct = od, exp_path = ep, obs_path = op)
end
# One (seed, arm) lineage (spec §4.1). keep_bank = false (run) keeps only the bank summary per generation; the digests are the same
# either way. donors: (seed, g, slot) -> YokedInput (the YOKED arm). muts: the cumulative ADD / DEL germinations along each ancestry.
function run_lineage(bed::BedCfg, seed::Integer, arm::ArmCfg; G::Integer, steps::Integer = T_GEN, npop::Integer = N_POP,
                     inj::Inj = NOINJ, gen0::Symbol = :random, fast::Bool = true, keep_bank::Bool = true, donors = nothing)
    seed = check_seed(bed, seed)
    gen0 in (:random, :empty) || error("run_lineage: gen0 $gen0")
    (arm.bf_source === :yoked_donor) == (donors !== nothing) || error("run_lineage: donors are given to the YOKED arm only")
    fp = founder_patch(bed)
    reg = SporeRegistry(seed, arm.name)
    g0w = gen0 === :empty ? [WireList() for _ in 1:npop] : gen0_set(bed, seed; npop = npop)
    g0d = gen0_digest_of(fp.sha, g0w)
    ext = 0.0; ngerm = 0
    lives = OneLife2[]
    for slot in 1:npop
        push!(lives, germinate_founder!(bed, reg, slot, fp, g0w[slot]; allow_empty = gen0 === :empty, inj = inj))
        ext += CHILD_RESERVOIR; ngerm += 1
    end
    wires = copy.(g0w); src = Any[nothing for _ in 1:npop]; muts = zeros(Int, npop)
    gens = Any[]; extinct_at = -1
    dio = IOBuffer(); rio = IOBuffer()
    write(dio, codeunits(arm.name)); write(dio, htol(Int64(seed)), htol(Int64(G)), htol(Int64(steps)), htol(Int64(npop))); write(dio, codeunits(g0d))
    for g in 0:G-1
        dvt = drive_table(bed, seed, g); t0 = t_depl_start(bed, seed, g)
        inds = Any[]
        idig = [bytes2hex(sha256(AM.onelife_encode(l))) for l in lives]
        for k in eachindex(lives)
            d = donors === nothing ? nothing : donors[(seed, g, k)]
            d === nothing || write(dio, codeunits(d.digest))
            push!(inds, run_individual(bed, lives[k], seed, g, k, cfg_arm(arm; donor = d), reg; steps = steps, drive = s -> dvt[s+1], t0 = t0,
                                       inj = inj, fast = fast))
        end
        bank = sort(SporeRecord[r for x in inds for r in x.emits]; by = r -> r.spore_id)
        aud = emergence_audit(bank, arm.is_mut)
        sel = Int[]; nl = OneLife2[]; nw = WireList[]; ns = Any[]; nm = Int[]
        if isempty(bank)
            extinct_at < 0 && (extinct_at = g)
        elseif g < G - 1
            sel = transfer_order(bed, seed, arm, g, length(bank); npop = npop)
            for (j, bi) in enumerate(sel)
                rec = bank[bi]
                gw = germ_wires_for(bed, rec, seed, g + 1, j; inj = inj)
                push!(nl, germinate_structural_spore!(bed, reg, rec, g + 1, j, gw; inj = inj))
                ext += CHILD_RESERVOIR; ngerm += 1
                push!(nw, gw); push!(ns, (id = rec.spore_id, op = rec.op, parent_wires = rec.parent_wires, spore_wires = rec.wires,
                                          billed = rec.billed_edges))
                push!(nm, muts[rec.parent_slot] + (rec.op === :NONE ? 0 : 1))
            end
        end
        write(dio, htol(Int64(g)), htol(Int64(length(lives))), htol(Int64(length(bank))), htol(Int64(length(sel))))
        for x in inds; ind_bytes(dio, x); end
        for i in sel; write(dio, htol(Int64(i))); end
        for ws in nw; wbytes(dio, ws); end
        for r in bank; rec_bytes(rio, r); end
        push!(gens, (g = g, N = length(lives), t0 = t0, idig = idig, wires = wires, src = src, muts = muts, inds = [strip_ind(x) for x in inds],
                     bank = keep_bank ? bank : SporeRecord[], nbank = length(bank), aud = aud,
                     blite = [(parent_slot = r.parent_slot, charged_cost = r.charged_cost, billed = r.billed_edges, op = r.op) for r in bank],
                     sel = sel))
        lives = nl; wires = nw; src = ns; muts = nm
    end
    write(dio, htol(ext), htol(Int64(ngerm)))
    sp = [sum((x.paid for x in gs.inds); init = 0) for gs in gens]
    Ng = [gs.N for gs in gens]
    terms = [log((1 + sp[k]) / (1 + Ng[k])) for k in eachindex(sp)]
    act = [terms[k] for k in eachindex(sp) if Ng[k] > 0]
    finite = all(gs -> all(x -> x.finite, gs.inds), gens) && isfinite(ext) && all(isfinite, terms)
    return (seed = seed, arm = arm.name, G = Int(G), npop = Int(npop), gens = gens, spores_g = sp, N_g = Ng,
            g0_wires = g0w, zc_g = [sum((x.zero_cost for x in gs.inds); init = 0) for gs in gens], bank_g = [gs.nbank for gs in gens],
            alive_g = [sum((x.nexec for x in gs.inds); init = 0) for gs in gens], dead_g = [count(x -> x.dead, gs.inds) for gs in gens],
            trunc_g = [count(x -> !x.dead, gs.inds) for gs in gens], deferred_g = [sum((x.deferred for x in gs.inds); init = 0) for gs in gens],
            cum_spores = sum(sp), zero_cost = sum(sum((x.zero_cost for x in gs.inds); init = 0) for gs in gens),
            extinct = extinct_at >= 0, extinct_at = extinct_at, ext_capital = ext, germinated_total = ngerm, gen0_digest = g0d,
            founder_sha = fp.sha, L_growth = sum(terms) / G, L_active = isempty(act) ? nothing : sum(act) / length(act),
            log1p_cum = log1p(sum(sp)), records_digest = bytes2hex(sha256(take!(rio))), digest = bytes2hex(sha256(take!(dio))),
            steps_total = sum(sum((x.nexec for x in gs.inds); init = 0) for gs in gens), finite = finite)
end
ledger_ok(r) = r.ext_capital === r.germinated_total * CHILD_RESERVOIR
# ================================================================ re-evaluation (spec §3.3)
# The dominant wiring of a generation's germinated individuals: the most frequent wire set, ties to the lexicographically smallest
# canonical edge list; nothing when no individual germinated.
function dominant_wireset(wl)
    isempty(wl) && return nothing
    c = Dict{WireList,Int}()
    for w in wl; is_canonical(w) || error("DOMINANT: a wire set is not canonical"); c[w] = get(c, w, 0) + 1; end
    m = maximum(values(c))
    return copy(minimum([w for (w, n) in c if n == m]))
end
final_wires(r) = r.gens[r.G].wires
# W_live_final (INTERO_LIVE_MUT) and W_nomut_final (INTERO_LIVE_NOMUT) of a seed at g_final = G - 1.
function reeval_sources(R, seed::Integer)
    rl = R[(ARM_LIVE.name, seed)]; rn = R[(ARM_NOMUT.name, seed)]
    rl.G == rn.G || error("REEVAL-TARGET: generation counts differ")
    return (W_live = dominant_wireset(final_wires(rl)), W_nomut = dominant_wireset(final_wires(rn)))
end
# The wiring of a condition (spec §3.3): DROP_RB removes every rb-source edge; DROP_NONRB removes min(k_rb, n_nonrb) non-rb edges drawn
# uniformly without replacement by reeval_drop_nonrb(seed); NOMUT_REF uses W_nomut_final; the others W_live_final.
function cond_wires(bed::BedCfg, c::ReevalCond, W_live, W_nomut, seed::Integer)
    c === RC_NOMUTREF && return W_nomut
    W_live === nothing && return nothing
    c === RC_DROPRB && return WireList([e for e in W_live if e[1] != RB_NODE])
    if c === RC_DROPNON
        nonrb = [e for e in W_live if e[1] != RB_NODE]; krb = count(e -> e[1] == RB_NODE, W_live)
        drop = fy_sample(mrng(tag_of(bed, "reeval_drop_nonrb"), seed), nonrb, min(krb, length(nonrb)))
        return canon_wires([e for e in W_live if !(e in drop)])
    end
    return copy(W_live)
end
reeval_jobs_of(bed, seed, src) = [(seed, c.name, cond_wires(bed, c, src.W_live, src.W_nomut, seed)) for c in bed.rc_all]
const REEVAL_NONE = (paid_spores = 0, valid = true, missing_source = true, digest = "NONE", wires_sha = "NONE", n_edges = -1, alive_steps = 0,
                     zero_cost = 0, alive_end = 0, depl_alive = 0, finite = true, dv = [0, 0, 0], sp = [0, 0, 0], dq = [0, 0, 0], spq = [0, 0, 0], bfon = [0, 0, 0],
                     alv = [0, 0, 0], md_on = 0, ndiv = 0, div_digest = "NONE", flip = nothing, flip_steps = nothing, kc_md_nom = 0.0, germinated = 0, ext_capital = 0.0)
# The external capital ledger of a re-evaluation: ext_capital == germinated x CHILD_RESERVOIR exactly; a missing source germinates none.
reeval_ledger_ok(x) = x.ext_capital === x.germinated * CHILD_RESERVOIR && (x.missing_source ? x.germinated == 0 : x.germinated >= 1)
# The 1-bit rb flip diagnosis (spec §5.1 3) on one representative step head (s, life, pred) of REEVAL_LIVE: two branches of 4 steps
# s..s+3 (or fewer before T_GEN), the same state, drive, clock, noise, TabL draws and settlement; the flipped branch has body_flag true on
# step s only. Returned: md at s + 1 (direct), md at s + 1..s + 3 (indirect), divisions at s + 1 alone (div1) and over s + 1..s + 3 (div),
# per branch (base, flip), with the head's key (seed, slot, t = s) so each representative head is reported on its own (spec §5.1 4).
flip_divs(tr, s) = (t1 = sum((e.ndiv for e in tr if e.s == s + 1); init = 0), t13 = sum((e.ndiv for e in tr if s + 1 <= e.s <= s + 3); init = 0))
function flip_branches(bed::BedCfg, h, seed::Integer, slot::Integer, ru, dvt, t0)
    n = min(4, T_GEN - h.s)
    cfg = cfg_reeval(RC_LIVE)
    br(fa) = run_individual(bed, h.life, seed, REEVAL_GEN, slot, cfg, nothing; steps = n, ru = ru, drive = s -> dvt[s+1], t0 = t0, s0 = h.s,
                            pred0 = h.pred, flip_at = fa, trace = true)
    a = br(-1); b = br(h.s)
    md(x, t) = (i = findfirst(e -> e.s == t, x.trace); i === nothing ? false : x.trace[i].md)
    da = flip_divs(a.trace, h.s); db = flip_divs(b.trace, h.s)
    return (seed = Int(seed), slot = Int(slot), t = Int(h.s), direct = (md(a, h.s + 1), md(b, h.s + 1)), indirect = ([md(a, t) for t in h.s+1:h.s+3], [md(b, t) for t in h.s+1:h.s+3]),
            div1 = (da.t1, db.t1), div = (da.t13, db.t13))
end
function flip_summary(fl)
    isempty(fl) && return (heads = 0, direct_diff = 0, indirect_diff = 0, md_flip_on = 0, md_base_on = 0, div_base = 0, div_flip = 0,
                           div1_base = 0, div1_flip = 0)
    return (heads = length(fl), direct_diff = count(f -> f.direct[1] != f.direct[2], fl),
            indirect_diff = count(f -> f.indirect[1] != f.indirect[2], fl), md_flip_on = count(f -> f.direct[2], fl),
            md_base_on = count(f -> f.direct[1], fl), div_base = sum(f.div[1] for f in fl), div_flip = sum(f.div[2] for f in fl),
            div1_base = sum(f.div1[1] for f in fl), div1_flip = sum(f.div1[2] for f in fl))
end
# One representative head on its own (spec §5.1 4): md at t+1 and the md firings over t+1..t+3, real divisions at t+1 and over t+1..t+3,
# base / flip and the difference flip - base; the line
# FLIP_STEP seed slot t md_t1 b/f d_md_t1=.. md_t1_3 bbb/fff d_md_t1_3=.. div_t1 b/f d_div_t1=.. div_t1_3 b/f d_div_t1_3=..
# (md_t1_3: the md bits at t+1, t+2, t+3; d_md_t1_3 = the flip's firing count - the base's).
flip_step_record(f) = (seed = f.seed, slot = f.slot, t = f.t, md_t1 = f.direct, d_md_t1 = Int(f.direct[2]) - Int(f.direct[1]),
                       md_t1_3 = f.indirect, d_md_t1_3 = count(f.indirect[2]) - count(f.indirect[1]),
                       div_t1 = f.div1, d_div_t1 = f.div1[2] - f.div1[1], div_t1_3 = f.div, d_div_t1_3 = f.div[2] - f.div[1])
bits01(v) = join(Int.(v))
function flip_step_line(f)
    r = flip_step_record(f)
    return "FLIP_STEP $(r.seed) $(r.slot) $(r.t) md_t1 $(Int(r.md_t1[1]))/$(Int(r.md_t1[2])) d_md_t1=$(r.d_md_t1) " *
           "md_t1_3 $(bits01(r.md_t1_3[1]))/$(bits01(r.md_t1_3[2])) d_md_t1_3=$(r.d_md_t1_3) div_t1 $(r.div_t1[1])/$(r.div_t1[2]) d_div_t1=$(r.d_div_t1) " *
           "div_t1_3 $(r.div_t1_3[1])/$(r.div_t1_3[2]) d_div_t1_3=$(r.d_div_t1_3)"
end
# parse a FLIP_STEP line back to (seed, slot, t, d_md_t1, d_md_t1_3, d_div_t1, d_div_t1_3, div_t1, div_t1_3)
function parse_flip_step(l::AbstractString)
    m = match(r"^FLIP_STEP (\d+) (\d+) (\d+) md_t1 ([01])/([01]) d_md_t1=(-?\d+) md_t1_3 ([01]+)/([01]+) d_md_t1_3=(-?\d+) div_t1 (\d+)/(\d+) d_div_t1=(-?\d+) div_t1_3 (\d+)/(\d+) d_div_t1_3=(-?\d+)$", l)
    m === nothing && error("FLIP_STEP: malformed line $l")
    i(k) = parse(Int, m[k])
    return (seed = i(1), slot = i(2), t = i(3), d_md_t1 = i(6), d_md_t1_3 = i(9), div_t1 = (i(10), i(11)), d_div_t1 = i(12),
            div_t1_3 = (i(13), i(14)), d_div_t1_3 = i(15))
end
# every FLIP_STEP line of a re-evaluation result (REEVAL_LIVE; none for the other conditions or a missing source), in slot / t order
flip_step_lines(x) = x.flip_steps === nothing ? String[] : [flip_step_line(f) for f in x.flip_steps]
# run_reeval (spec §3.3): FOUNDER_PATCH + wires in N_REEVAL slots, T_GEN steps, NOMUT (REEVAL_NOMUT, its own registry), the drive of
# (seed, 32), noise reeval_noise (seed, slot), TabL draws reeval_tabl (seed, slot); every condition shares every key. The digest covers
# the trajectory (not the condition's name), so equal dynamics give equal digests. wires === nothing: REEVAL_NONE.
function run_reeval(bed::BedCfg, seed::Integer, cond::ReevalCond, wires; donors32 = nothing, steps::Integer = T_GEN, npop::Integer = N_REEVAL,
                    inj::Inj = NOINJ)
    seed = check_seed(bed, seed)
    cond in bed.rc_all || error("run_reeval: $(cond.name) is not a re-evaluation condition of $(bed.name)")
    wires === nothing && return REEVAL_NONE
    ws = canon_wires(wires)
    (cond.bf_source === :yoked_donor) == (donors32 !== nothing) || error("run_reeval: donors are given to REEVAL_YOKED only")
    fp = founder_patch(bed)
    reg = SporeRegistry(seed, REEVAL_ARM_NAME)
    dvt = drive_table(bed, seed, REEVAL_GEN); t0 = t_depl_start(bed, seed, REEVAL_GEN)
    dio = IOBuffer()
    write(dio, htol(Int64(seed)), htol(Int64(shift_stat(bed, seed, REEVAL_GEN))), htol(Int64(t0)), htol(Int64(shift_depl(bed, seed, REEVAL_GEN))),
          htol(Int64(steps)), htol(Int64(npop)))
    write(dio, codeunits(fp.sha)); wbytes(dio, ws)
    paid = 0; zc = 0; st = 0; alive = 0; dal = 0; fin = true; dv = zeros(Int, 3); spv = zeros(Int, 3); dqv = zeros(Int, 3); spqv = zeros(Int, 3); bfon = zeros(Int, 3); alv = zeros(Int, 3)
    md_on = 0; ndiv = 0; dd = IOBuffer(); fl = Any[]; kmd = 0.0; ext = 0.0; ngerm = 0
    for slot in 1:npop
        life = germinate_reeval!(bed, reg, slot, fp, ws)
        ext += CHILD_RESERVOIR; ngerm += 1
        ru = reeval_tabl_stream(bed, seed, slot, steps)
        d = donors32 === nothing ? nothing : donors32[slot]
        x = run_individual(bed, life, seed, REEVAL_GEN, slot, cfg_reeval(cond; donor = d), reg; steps = steps, ru = ru, drive = s -> dvt[s+1],
                           t0 = t0, inj = inj, heads = cond === RC_LIVE ? 5 : 0)
        all(r -> r.op === :NONE && r.rng_calls == 0 && r.wires == ws && r.parent_wires == ws, x.emits) ||
            error("REEVAL-NOMUT: a re-evaluation settlement changed the wires or drew a mutation")
        ind_bytes(dio, x); for r in x.emits; rec_bytes(dio, r); end
        paid += x.paid; zc += x.zero_cost; st += x.nexec; alive += x.alive_end; dal += x.depl_alive; fin &= x.finite
        dv .+= x.dv; spv .+= x.sp; dqv .+= x.dq; spqv .+= x.spq; bfon .+= x.bfon; alv .+= x.alv; md_on += x.md_on; ndiv += x.ndiv; kmd += x.kc_md_nom
        write(dd, codeunits(x.div_digest))
        if cond === RC_LIVE
            for h in x.heads; push!(fl, flip_branches(bed, h, seed, slot, ru, dvt, t0)); end
        end
    end
    length(reg.founder_slots_used) == npop == ngerm || error("REEVAL-SLOT: $(length(reg.founder_slots_used)) slots germinated")
    return (paid_spores = paid, valid = true, missing_source = false, digest = bytes2hex(sha256(take!(dio))), wires_sha = wires_sha(ws),
            n_edges = length(ws), alive_steps = st, zero_cost = zc, alive_end = alive, depl_alive = dal, finite = fin && isfinite(kmd),
            dv = dv, sp = spv, dq = dqv, spq = spqv, bfon = bfon, alv = alv, md_on = md_on, ndiv = ndiv, div_digest = bytes2hex(sha256(take!(dd))),
            flip = cond === RC_LIVE ? flip_summary(fl) : nothing, flip_steps = cond === RC_LIVE ? fl : nothing, kc_md_nom = kmd, germinated = ngerm, ext_capital = ext)
end
# The re-evaluation ledger by condition (spec §4.1): pairs (condition name, result); executed / missing runs, real germinations, external
# capital and the per-run ledger check, per condition in bed.rc_all order and in total.
function reeval_ledger_lines(bed::BedCfg, pairs)
    ls = String[]
    tot = (exec = 0, miss = 0, germ = 0, ext = 0.0, ok = 0, n = 0)
    for c in bed.rc_all
        xs = [x for (nm, x) in pairs if nm == c.name]
        ne = count(x -> !x.missing_source, xs); nm = count(x -> x.missing_source, xs)
        ng = sum((x.germinated for x in xs); init = 0); ex = sum((x.ext_capital for x in xs); init = 0.0); nok = count(reeval_ledger_ok, xs)
        push!(ls, "  $(rpad(c.name, 18)) executed=$ne missing=$nm germinated=$ng ext_capital=$(fmtv(ex)) (= germinated x $(CHILD_RESERVOIR): " *
                  "$(ex === ng * CHILD_RESERVOIR)) ledger_ok=$nok/$(length(xs)) per-run germinated=$([x.germinated for x in xs])")
        tot = (exec = tot.exec + ne, miss = tot.miss + nm, germ = tot.germ + ng, ext = tot.ext + ex, ok = tot.ok + nok, n = tot.n + length(xs))
    end
    pushfirst!(ls, "re-evaluation ledger: executed $(tot.exec)/$(tot.n), missing $(tot.miss)/$(tot.n), total germinated $(tot.germ), " *
                   "total ext_capital $(fmtv(tot.ext)) (= total germinated x $(CHILD_RESERVOIR): $(tot.ext === tot.germ * CHILD_RESERVOIR)), ledger_ok $(tot.ok)/$(tot.n)")
    return (lines = ls, tot = tot)
end
# The 4-case rule of Delta_transgressive (spec §3.3): m = reeval(W_live_final, REEVAL_LIVE), c = reeval(W_nomut_final, REEVAL_NOMUT_REF).
function reeval_delta(m, c)
    if !m.missing_source && !c.missing_source
        d = m.paid_spores - c.paid_spores
        return (case = :both_alive, delta = d, win = d > 0, nomut_extinct_win = false)
    elseif m.missing_source && !c.missing_source
        return (case = :live_missing, delta = 0 - c.paid_spores, win = false, nomut_extinct_win = false)
    elseif !m.missing_source && c.missing_source
        d = m.paid_spores - 0
        return (case = :nomut_missing, delta = d, win = d > 0, nomut_extinct_win = d > 0)
    end
    return (case = :both_missing, delta = 0, win = false, nomut_extinct_win = false)
end
flip_text(f) = f === nothing ? "" : " flip[$(f.heads) $(f.direct_diff) $(f.indirect_diff) $(f.md_base_on) $(f.md_flip_on) $(f.div_base) $(f.div_flip) $(f.div1_base) $(f.div1_flip)]"
reeval_line(seed, which, wires, x) = "REEVAL $seed $which $(wires === nothing ? "NONE" : wires_sha(canon_wires(wires))) $(x.paid_spores) $(x.alive_steps) " *
                                     "$(x.alive_end) $(x.depl_alive) $(x.digest) $(x.div_digest)$(flip_text(x.flip))"

# Dynamic worker pool (a Channel of job indices, nthreads tasks); results in job order; a job's error is rethrown unwrapped, the first
# failing index first (deterministic).
function tmap(f, xs)
    out = tmap_try(f, xs)
    for o in out; o[1] || throw(o[2]); end
    return [o[2] for o in out]
end
function tmap_try(f, xs)
    n = length(xs); out = Vector{Any}(undef, n)
    ch = Channel{Int}(n); for i in 1:n; put!(ch, i); end; close(ch)
    @sync for _ in 1:max(1, min(Threads.nthreads(), n))
        Threads.@spawn for i in ch
            out[i] = try; (true, f(xs[i])); catch e; (false, e); end
        end
    end
    return out
end
# The donor sequences of seeds x gens x slots 1..12 (threaded by (seed, g); a Dict (seed, g, slot) -> YokedInput).
function make_donors(bed::BedCfg, seeds, gens; threaded::Bool = true, reverse_order::Bool = false)
    jobs = [(s, g) for s in seeds for g in gens]
    f(j) = [make_yoked_input(bed, j[1], j[2], slot) for slot in 1:N_POP]
    res = threaded ? tmap(f, jobs) : (reverse_order ? reverse([f(j) for j in reverse(jobs)]) : [f(j) for j in jobs])
    D = Dict{NTuple{3,Int},YokedInput}()
    for (j, v) in zip(jobs, res), (slot, d) in enumerate(v); D[(j[1], j[2], slot)] = d; end
    return D
end
donors_for_lineage(D, seed) = Dict(k => v for (k, v) in D if k[1] == seed && k[2] < REEVAL_GEN)
donors32_of(D, seed) = Dict(slot => D[(seed, REEVAL_GEN, slot)] for slot in 1:N_REEVAL)

# ================================================================ metric helpers
g6(x) = @sprintf("%.6g", x)
ratio(a, b) = b == 0 ? nothing : a / b
function fmtv(x)
    x === nothing && return "NA"
    xf = Float64(x); isfinite(xf) || error("NONFINITE: output value $x")
    return g6(xf)
end
function fsum(v)
    s = 0.0
    for x in v
        xf = Float64(x); isfinite(xf) || error("NONFINITE: metric term $x")
        s = s + xf
    end
    isfinite(s) || error("NONFINITE: metric sum")
    return s
end
fmean(v) = isempty(v) ? nothing : fsum(v) / length(v)
function quant(v, p)
    isempty(v) && return nothing
    s = sort(Float64.(v)); n = length(s)
    h = (n - 1) * p + 1; lo = floor(Int, h); hi = min(lo + 1, n)
    return s[lo] + (h - lo) * (s[hi] - s[lo])
end
dist(v) = isempty(v) ? "NA" : "mean=$(fmtv(fmean(v))) median=$(fmtv(quant(v, 0.5))) IQR=[$(fmtv(quant(v, 0.25))),$(fmtv(quant(v, 0.75)))] min=$(fmtv(minimum(v))) max=$(fmtv(maximum(v)))"
function on_runs(v)
    out = Int[]; k = 0
    for x in v
        if x; k += 1; elseif k > 0; push!(out, k); k = 0; end
    end
    k > 0 && push!(out, k)
    return out
end
mean_run(v) = (r = on_runs(v); isempty(r) ? nothing : sum(r) / length(r))
late_spores(r, ls::Int) = sum(r.spores_g[ls+1:r.G]; init = 0)
gterms(r) = [log((1 + r.spores_g[k]) / (1 + r.N_g[k])) for k in 1:r.G]
phase_rates(on, den) = join(["$(PHASES[p])=$(fmtv(ratio(on[p], den[p])))" for p in 1:3], ",") * ",all=$(fmtv(ratio(sum(on), sum(den))))"
phase_diff(a_on, a_den, b_on, b_den) = join(["$(PHASES[p])=$(fdiff(ratio(a_on[p], a_den[p]), ratio(b_on[p], b_den[p])))" for p in 1:3], ",") *
                                        ",all=$(fdiff(ratio(sum(a_on), sum(a_den)), ratio(sum(b_on), sum(b_den))))"
fdiff(a, b) = (a === nothing || b === nothing) ? "NA" : fmtv(a - b)

# ================================================================ batches and output lines (smoke, the GS-0 regression and the GS-6 -t 1 side)
lin_job(bed, j, D; G::Integer, kw...) = run_lineage(bed, j[2], j[1]; G = G, donors = j[1] === ARM_YOKED ? donors_for_lineage(D, j[2]) : nothing, kw...)
function reeval_job_list(bed::BedCfg, R, seeds)
    out = Any[]
    for s in seeds; append!(out, reeval_jobs_of(bed, s, reeval_sources(R, s))); end
    return out
end
reeval_run(bed, j, D) = run_reeval(bed, j[1], RC_BY_NAME[j[2]], j[3]; donors32 = j[2] == RC_YOKED.name ? donors32_of(D, j[1]) : nothing)
batch_donor_gens(G::Integer) = vcat(collect(0:G-1), [REEVAL_GEN])
# seeds x the 4 arms for G generations, the donors of g = 0..G-1 and 32, and the re-evaluations of g_final = G - 1 at g = 32: threaded
# (results in job order) or, threaded = false, single-thread in reverse order (the GS-6 -t 1 side).
function bed_batch(bed::BedCfg, seeds, G::Integer; threaded::Bool = true)
    founder_patch(bed)
    jobs = [(a, s) for s in seeds for a in ARMS]
    t = time()
    D = make_donors(bed, seeds, batch_donor_gens(G); threaded = threaded, reverse_order = !threaded)
    dw = time() - t; t = time()
    rs = threaded ? tmap(j -> lin_job(bed, j, D; G = G), jobs) : reverse([lin_job(bed, j, D; G = G) for j in reverse(jobs)])
    wl = time() - t
    R = Dict((r.arm, r.seed) => r for r in rs)
    rj = reeval_job_list(bed, R, seeds)
    t2 = time()
    rv = threaded ? tmap(j -> reeval_run(bed, j, D), rj) : reverse([reeval_run(bed, j, D) for j in reverse(rj)])
    return (D = D, dwall = dw, dsteps = length(D) * T_GEN, rs = rs, wall = wl, steps = sum(r.steps_total for r in rs),
            nthreads = Threads.nthreads(), rjobs = rj, rv = rv, rwall = time() - t2, rsteps = sum(x.alive_steps for x in rv))
end
founder_line(bed::BedCfg, fp) = "FOUNDER_PATCH: seed $(bed.founder_seed) step $(fp.emitted_step) sites $(fp.sites) cell_rel $(fp.cell_rel) " *
                                "cell_B $(fp.cell_B) founder_patch_sha256 $(fp.sha) (frozen $(fp.sha == bed.founder_sha ? "match" : "MISMATCH"))"
lineage_smoke_line(r) = "  $(r.arm) $(r.seed) $(r.cum_spores) $(r.zero_cost) $(r.spores_g) $(r.N_g) $(r.bank_g) $(r.extinct_at) $(r.steps_total) $(r.digest)"
dig_line(r) = "DIG $(r.arm) $(r.seed) $(r.digest) $(r.records_digest) $(r.gen0_digest)"
batch_reeval_lines(sb) = [reeval_line(j[1], j[2], j[3], x) for (j, x) in zip(sb.rjobs, sb.rv)]
batch_donor_lines(D) = [donor_line(D[k]) for k in sort(collect(keys(D)))]
# the per-head FLIP_STEP lines of a batch (spec §5.1 4), outside batch_all_lines (the GS-0 reference keys and the GS-6 contract unchanged)
batch_flip_step_lines(sb) = vcat(String[], [flip_step_lines(x) for x in sb.rv]...)
batch_all_lines(sb) = vcat(batch_donor_lines(sb.D), [dig_line(r) for r in sb.rs], batch_reeval_lines(sb))
lin_of(rs, arm::ArmCfg, seed) = only([r for r in rs if r.arm == arm.name && r.seed == seed])

# ================================================================ the NC log (exactly 1 script_sha256 line, then the required ids)
function nc_parse(l::AbstractString)
    i = findfirst(':', l); i === nothing && return nothing
    id = String(l[1:i-1]); t = split(l[i+1:end])
    (isempty(t) || occursin(' ', id)) && return nothing
    return (id, String(t[1]))
end
# exactly 1 script_sha256 line, equal to the current one (else INVALID); then a confirmed ACCEPTED_UNEXPECTEDLY of a required id:
# STOP_REDESIGN; then exactly the required ids once each, all REJECTED_AS_EXPECTED (else INVALID).
function nc_log_status(boot, ls::Vector{String}; want_sha::String)
    ids_req = boot.nc_ids
    sh = [l for l in ls if startswith(l, "script_sha256")]
    length(sh) == 1 || return (status = :INVALID, msg = "$(length(sh)) script_sha256 lines (exactly 1 required)")
    sh[1] == want_sha || return (status = :INVALID, msg = "script_sha256 line $(repr(sh[1])) != current $(repr(want_sha))")
    nl = [l for l in ls if startswith(l, "NC-")]
    ps = [nc_parse(l) for l in nl]
    acc = bed_nc_accepted(boot, ls; want_sha = want_sha)
    isempty(acc) || return (status = :STOP_REDESIGN, msg = "unexpected acceptance confirmed: $(acc)")
    any(p -> p === nothing, ps) && return (status = :INVALID, msg = "a malformed NC line")
    ids = [p[1] for p in ps]
    unknown = setdiff(ids, ids_req)
    isempty(unknown) || return (status = :INVALID, msg = "unknown NC ids $(unknown)")
    dup = [i for i in unique(ids) if count(==(i), ids) > 1]
    isempty(dup) || return (status = :INVALID, msg = "duplicate NC ids $(dup) ($(length(ids)) NC lines)")
    miss = setdiff(ids_req, ids)
    isempty(miss) || return (status = :INVALID, msg = "missing NC ids $(miss)")
    bad = [p[1] for p in ps if p[2] != "REJECTED_AS_EXPECTED"]
    isempty(bad) || return (status = :INVALID, msg = "NC ids not REJECTED_AS_EXPECTED: $(bad)")
    length(ids) == length(ids_req) || return (status = :INVALID, msg = "$(length(ids)) NC lines")
    return (status = :OK, msg = "$(length(ids_req)) NC ids exactly once each, REJECTED_AS_EXPECTED, 1 script_sha256 line OK")
end

# ================================================================ the GS-6 reuse contract: out/smoke.fingerprint and out/smoke.out
# fp_keys: the ordered items (the 4 script SHA-256 under "script_sha256:<field>", the last item smoke_out_sha256).
fingerprint_text(d::Dict, fp_keys) = join(["$(k)=$(d[k])" for k in fp_keys], "\n") * "\n"
function parse_fingerprint(txt::AbstractString)
    d = Dict{String,String}()
    for l in split(txt, '\n')
        isempty(l) && continue
        i = findfirst('=', l); i === nothing && error("FINGERPRINT: malformed line $(repr(l))")
        k = String(l[1:i-1]); haskey(d, k) && error("FINGERPRINT: duplicate key $k")
        d[k] = String(l[i+1:end])
    end
    return d
end
script_line_of(now::Dict, fields) = "script_sha256 " * join(["$(f)=$(now["script_sha256:$(f)"])" for f in fields], " ")
# write the fingerprint of the closed out/smoke.out (its file SHA-256 smoke_sha) and the current environment `now`
write_smoke_fingerprint(path::AbstractString, fp_keys, now::Dict, smoke_sha::AbstractString) =
    write(path, fingerprint_text(merge(now, Dict("smoke_out_sha256" => String(smoke_sha))), fp_keys))
# Never throws: (ok, reason). ok only when every fingerprint item is present (no extra) and equal to the current environment and disk
# (`now`), smoke_out_sha256 equals the SHA-256 of out/smoke.out as read, out/smoke.out is a legitimate pass (the pass line, no FAIL,
# exactly one "<id> PASS" line per gate id), out/smoke.out has exactly 1 script_sha256 line and it equals both want_script (the 4 scripts
# on disk) and the line of the fingerprint's 4 script items, and, if given, it contains every donor / lineage / re-evaluation line.
function gs6_reuse_check(fp_txt::AbstractString, smoke_txt::AbstractString, now::Dict, smoke_sha::AbstractString; fp_keys, fields, gate_ids,
                         pass_line::AbstractString, want_script::AbstractString, batch_lines = nothing)
    try
        st = parse_fingerprint(fp_txt)
        Set(keys(st)) == Set(fp_keys) || return (ok = false, reason = "fingerprint keys differ (extra $(setdiff(keys(st), fp_keys)), missing $(setdiff(fp_keys, keys(st))))")
        for k in fp_keys
            k == "smoke_out_sha256" && continue
            (haskey(now, k) && st[k] == now[k]) || return (ok = false, reason = "fingerprint $k = $(st[k]) != current $(get(now, k, "<missing>"))")
        end
        st["smoke_out_sha256"] == smoke_sha || return (ok = false, reason = "smoke_out_sha256 $(st["smoke_out_sha256"]) != out/smoke.out $smoke_sha")
        ls = split(smoke_txt, '\n')
        pass_line in ls || return (ok = false, reason = "out/smoke.out has no '$pass_line' line")
        any(l -> occursin("FAIL", l), ls) && return (ok = false, reason = "out/smoke.out has a FAIL line")
        for k in gate_ids
            count(l -> startswith(l, "$k PASS"), ls) == 1 || return (ok = false, reason = "out/smoke.out lacks exactly one $k PASS line")
        end
        ws = script_line_of(st, fields)
        ws == want_script || return (ok = false, reason = "the fingerprint's script_sha256 items differ from the 4 scripts on disk")
        sl = [l for l in ls if startswith(l, "script_sha256")]
        length(sl) == 1 || return (ok = false, reason = "out/smoke.out has $(length(sl)) script_sha256 lines (exactly 1 required)")
        sl[1] == want_script || return (ok = false, reason = "out/smoke.out lacks the current script_sha256 line")
        if batch_lines !== nothing
            miss = setdiff(Set(batch_lines), Set(String.(ls)))
            isempty(miss) || return (ok = false, reason = "$(length(miss)) donor / lineage / re-evaluation lines of this process are not in out/smoke.out")
        end
        return (ok = true, reason = "out/smoke.fingerprint ($(length(fp_keys)) items) and out/smoke.out match")
    catch e
        return (ok = false, reason = "fingerprint check: $(emsg(e))")
    end
end
