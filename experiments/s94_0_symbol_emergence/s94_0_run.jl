# S94-0 run (discussion/specs/S94-0-draft-symbol-emergence.md r2; predictions frozen in predictions.toml / experiments/freeze-s94-0.txt).
# AUE-1st: symbol emergence by pure alternating Obverter on the 3x3 compositional scene space C1 (64 scenes, 48 train / 16 held out),
# two isomorphic agents per pair, post-response disclosure, no reward, no correctness filter, no gradient or memory shared between the
# agents. Five arms per pair seed: TRM_PAIR (TRM(1,3,1)), TRM_PAIR_ALT (same seed, independent tags), ONE_PAIR (1X1(1,1,1)), TABL_PAIR
# (decayed count table), YOKED_TRM (the listener hears TRM_PAIR_ALT's message stream, regenerated inside the job).
# TrmS94 is the TrmC0 mathematics (experiments/c0_trm/TrmC0.jl: post-norm RMSNorm, RoPE, 4-head attention, SwiGLU, H/L cycles,
# truncated-normal init) at the spec size with a 4-class head logits = lm * zH .+ b_lm. TrmC0.jl and core/jsmath.jl are not changed
# (core/jsmath.jl is included for Mulberry; both are SHA-checked as unchanged references).
# smoke: the NC log, the frozen check and GS-1..GS-7 on the test seeds 949001..949004 only (no model of an evaluation seed is built),
# the summary / DET dry run on the GS-6 test jobs, the timing estimate of run, then out/smoke.out and out/smoke.fingerprint.
# run: the top-level NC guard, run_prechecks (NC log, frozen, the unchanged references, GS-1..GS-7 with GS-6 reused only on a matching
# smoke.fingerprint), 80 jobs (16 seeds x 5 arms, dynamic queue), the 17-job single-thread reverse-order rerun, E0..E3 and the gate to
# out/s94_0.out. run is not executed before the independent I-R ACCEPT.
# phenomenal_claim = :not_certified (fixed). Emergence, compositionality and recursive advantage are operational Hypotheses H only.
# usage: julia --project=. -t 12 experiments/s94_0_symbol_emergence/s94_0_run.jl [smoke|run]

using SHA
using Printf
using TOML
using LinearAlgebra

const S940 = @__DIR__
const LAB940 = normpath(joinpath(S940, "..", ".."))
const OUT940 = joinpath(S940, "out")
const MODE940 = abspath(PROGRAM_FILE) == abspath(@__FILE__) ? (isempty(ARGS) ? "smoke" : String(ARGS[1])) : ""
const NC_IDS = ["NC-S$i" for i in 1:11]
const SCRIPTS = ("experiments/s94_0_symbol_emergence/s94_0_run.jl", "experiments/s94_0_symbol_emergence/neg_controls.jl")
const NC_PATH = joinpath(OUT940, "neg_controls.out")
const SMOKE_PATH = joinpath(OUT940, "smoke.out")
const FP_PATH = joinpath(OUT940, "smoke.fingerprint")
const GATE_KEY = "s94_0_gate"
const GUARDED_MODES = ("run", "smoke", "smoke_probe_seed", "threadcheck")

# ================================================================ the light-weight NC guard (before any include or reference read)
lab_bytes(p) = read(joinpath(LAB940, p))
"the one script_sha256 line: SHA-256 of the bytes of s94_0_run.jl followed by the bytes of neg_controls.jl"
script_sha_line(; read_bytes = lab_bytes) = "script_sha256: " * bytes2hex(sha256(vcat(read_bytes(SCRIPTS[1]), read_bytes(SCRIPTS[2]))))
emsg(e) = first(replace(sprint(showerror, e), '\n' => ' '), 400)
clean_lines(ls) = [String(rstrip(l)) for l in ls]
# "NC-<id>: <STATUS> ..." -> (id, status) or nothing (malformed)
function nc_parse(l::AbstractString)
    i = findfirst(':', l); i === nothing && return nothing
    id = String(l[1:i-1]); t = split(l[i+1:end])
    (isempty(t) || occursin(' ', id) || !startswith(id, "NC-")) && return nothing
    return (id, String(t[1]))
end
"the required ids recorded ACCEPTED_UNEXPECTEDLY (any other line for the same id notwithstanding), read only when line 1 of the log is
the current script_sha256 line and it is the log's only script_sha256 line"
function nc_accepted(ls::Vector{String}; want_sha::String)
    sh = [l for l in ls if startswith(l, "script_sha256")]
    (!isempty(ls) && ls[1] == want_sha && length(sh) == 1) || return String[]
    acc = String[]
    for l in ls
        startswith(l, "NC-") || continue
        p = nc_parse(l); p === nothing && continue
        (p[2] == "ACCEPTED_UNEXPECTEDLY" && p[1] in NC_IDS && !(p[1] in acc)) && push!(acc, p[1])
    end
    return acc
end
"never throws: (stop = true, msg) on a confirmed acceptance under the current script_sha256 of the two scripts on disk"
function nc_stop_check(; read_nc = () -> readlines(NC_PATH), read_bytes = lab_bytes)
    try
        acc = nc_accepted(clean_lines(read_nc()); want_sha = script_sha_line(; read_bytes = read_bytes))
        return isempty(acc) ? (stop = false, msg = "no confirmed unexpected acceptance") : (stop = true, msg = "unexpected acceptance confirmed: $(acc)")
    catch e
        return (stop = false, msg = "neg_controls.out not confirmed: $(first(emsg(e), 200))")
    end
end
verdict_lines(txt) = join([l for l in split(txt, '\n') if startswith(l, "E0:") || startswith(l, GATE_KEY) || startswith(l, "smoke:")], "\n")
"never throws: the file written, or the failure, the file name and the verdict lines said on io (stdout) and flushed"
function write_out(path::AbstractString, txt::AbstractString; io::IO = stdout)
    try
        write(path, txt); return true
    catch e
        try
            print(io, "$(basename(path)) write failed: $(path): $(first(emsg(e), 300))\n$(verdict_lines(txt))\n"); flush(io)
        catch
        end
        return false
    end
end
out_name() = MODE940 == "run" ? "s94_0.out" : "smoke.out"
writes_out() = MODE940 in ("run", "smoke")
function toplevel_nc_guard()
    nc = nc_stop_check()
    nc.stop || return
    txt = "E0 required check failed: neg_controls.out: $(nc.msg)\nE0: MISS; $(GATE_KEY): STOP_REDESIGN\n" *
          (MODE940 == "run" ? "" : "smoke: STOP_REDESIGN\n")
    print(stdout, txt); flush(stdout)
    if writes_out()
        try; mkpath(OUT940); catch; end
        write_out(joinpath(OUT940, out_name()), txt)
    end
    exit(0)
end
MODE940 in GUARDED_MODES && toplevel_nc_guard()

# ================================================================ bootstrap (the unchanged reference read at top level)
function bootstrap_fail(e, what)
    MODE940 in GUARDED_MODES || rethrow(e)
    m = first(emsg(e), 400)
    nc = nc_stop_check()
    gate = nc.stop ? "STOP_REDESIGN" : "INVALID"
    txt = "E0 required check failed: bootstrap: $what: $m\n" * (nc.stop ? "neg_controls.out: $(nc.msg)\n" : "") *
          "E0: MISS; $(GATE_KEY): $gate\n" * (MODE940 == "run" ? "" : "smoke: FAIL bootstrap\n")
    print(stdout, txt); flush(stdout)
    if writes_out()
        try; mkpath(OUT940); catch; end
        write_out(joinpath(OUT940, out_name()), txt)
    end
    exit(0)
end
try
    include(joinpath(LAB940, "core", "jsmath.jl"))          # Mulberry (unchanged reference)
catch e
    bootstrap_fail(e, "core/jsmath.jl")
end
try; mkpath(OUT940); catch e; bootstrap_fail(e, "mkpath out/"); end

const REQUIRED_THREADS = 12
const BLAS_THREADS = 1
"""BLAS pinned to 1 thread. An OpenMP build of OpenBLAS (Homebrew 0.3.30 here) resets its thread count at every call to
omp_get_max_threads() of the calling OS thread, so BLAS.set_num_threads(1) alone does not hold after the first GEMM; the OpenMP
nthreads ICV is set to 1 on every Julia thread (and the main thread) as well. Returns whether omp_set_num_threads was found."""
function pin_blas!()
    BLAS.set_num_threads(BLAS_THREADS)
    fp = try
        Base.Libc.Libdl.dlsym(Base.Libc.Libdl.dlopen(BLAS.get_config().loaded_libs[1].libname), :omp_set_num_threads; throw_error = false)
    catch
        nothing
    end
    found = fp !== nothing && fp != C_NULL
    if found
        ccall(fp, Cvoid, (Cint,), BLAS_THREADS)
        Threads.@threads :static for _ in 1:Threads.nthreads(); ccall(fp, Cvoid, (Cint,), BLAS_THREADS); end
    end
    BLAS.set_num_threads(BLAS_THREADS)
    return found
end
const OMP_PINNED = pin_blas!()
"BLAS.get_num_threads() seen right after a threaded-size GEMM on the main thread and on every Julia thread (all must be 1)"
function blas_threads_seen()
    g() = (A = ones(Float32, 192, 192); C = similar(A); mul!(C, A, A); BLAS.get_num_threads())
    seen = zeros(Int, Threads.nthreads() + 1); seen[end] = g()
    Threads.@threads :static for i in 1:Threads.nthreads(); seen[i] = g(); end
    return seen
end
"julia -t 12 and BLAS = 1 on every thread are required by smoke, run and the CLI probes (spec §4.1 GS-6); otherwise E0: MISS /
INVALID before any gate"
function thread_guard()
    n = Threads.nthreads(); seen = blas_threads_seen(); nb = maximum(seen)
    (n == REQUIRED_THREADS && all(==(BLAS_THREADS), seen)) && return
    txt = "E0 required check failed: threads: julia -t $(REQUIRED_THREADS) and BLAS threads $(BLAS_THREADS) required (nthreads = $n, BLAS threads = $nb)\n" *
          "E0: MISS; $(GATE_KEY): INVALID\n" * (MODE940 == "run" ? "" : "smoke: FAIL threads\n")
    print(stdout, txt); flush(stdout)
    writes_out() && write_out(joinpath(OUT940, out_name()), txt)
    exit(2)
end
MODE940 in GUARDED_MODES && thread_guard()

chk(c::Bool, msg) = c || error(msg)
throws_prefix(f, pre::AbstractString) = try; f(); false; catch e; startswith(emsg(e), pre); end

# ================================================================ frozen inputs and unchanged references (spec header)
const FREEZE = "experiments/freeze-s94-0.txt"
const PRED_PATH = "experiments/s94_0_symbol_emergence/predictions.toml"
const SPEC_PATH = "discussion/specs/S94-0-draft-symbol-emergence.md"
const FROZEN = [
    (PRED_PATH, "f462c602e740d19a2b718e2a1fde877d403d654fa41971a7052ec185851b834a"),
    (SPEC_PATH, "199998c12b3a6527dded7b67a49aaf60440c1dda2e0481babe4eec9f96b386f6"),
]
const UNCHANGED = [
    ("core/jsmath.jl", "65cc0230ada6e88d91a527d30dc9660fb6da265cd4e3cd7bc0e7aebb109090b1"),
    ("experiments/c0_trm/TrmC0.jl", "5b5a92b32e45870dfb11ee471ae5717e83f1c06aee78abe7a932675b2fa8f23a"),
]
filesha(p) = bytes2hex(open(sha256, joinpath(LAB940, p)))
read_lines_lab(p) = readlines(joinpath(LAB940, p))
read_text_lab(p) = read(joinpath(LAB940, p), String)

# ================================================================ constants (spec §0..§2; mirrored in predictions.toml)
const S_ = 12; const V_ = 5; const C_ = 4; const H_ = 32; const NH_ = 4; const HD_ = 8; const IM_ = 64; const NL_ = 2
const N_PARAMS = 20_836
const B_TOTAL = 266_240
const NEURAL_LEDGER_BYTES = 250_736
const TABL_LEDGER_BYTES = 18_496
const META_BYTES = 64
const RING = 64
const RING_EX_BYTES = 10
const BATCH = 16
const UPD_EVERY = 4
const T_ROUNDS = 4000
const BETA = 4.0
const EPSILON = 0.05
const ADAMW_LR = 3e-3; const ADAMW_WD = 1e-2; const ADAMW_B1 = 0.9; const ADAMW_B2 = 0.99; const ADAMW_EPS = 1e-8; const GRAD_CLIP = 1.0
const TABL_INIT = 0.25; const TABL_DECAY = 0.995; const TABL_FLOOR = 0.01
const IV_DENOM = 576
const GS2_EPS = 1e-5
const GS4_L2_ROUNDS = 200
const GS6_SHORT_ROUNDS = 400
const GS5_B_LM_SPEC = [2.0, -0.67, -0.67, -0.67]
const GS5_B_LM = Float32.(GS5_B_LM_SPEC)
const GS5_LM_SIGMA = 0.02
const GS5_TABL_BG = 10.0; const GS5_TABL_FG = 0.5
const EVAL_SEEDS = 940001:940016
const TEST_SEEDS = 949001:949004
const DET_SEEDS = [940001, 940009, 940016]
const DET_CROSS_SUPPORT = [940002, 940010]
const GS5_SEED = 949003
const GS6_SEEDS = [949003, 949004]
const DEV_TOUCHED = [949001, 949002]
const PAST_SEEDS = vcat(collect(1600:1617), collect(2860:2899))
const EVAL_ALLOWED = Ref(false)
check_seed(s) = (s in TEST_SEEDS || (s in EVAL_SEEDS && EVAL_ALLOWED[])) || error("seed $s: models of evaluation seeds are built under run only")
const ARMS = ["TRM_PAIR", "TRM_PAIR_ALT", "ONE_PAIR", "TABL_PAIR", "YOKED_TRM"]
const GATE_VALUES = ["STOP_REDESIGN", "INVALID", "PROCEED_S94_1", "SYMBOL_EMERGED_NO_RECURSION_GAIN", "REDESIGN_EMERGENCE"]
const GATE_PRECEDENCE = ["1: confirmed NC ACCEPTED_UNEXPECTEDLY -> STOP_REDESIGN", "2: !E0 -> INVALID", "3: E0 && E1 && E2 && E3 -> PROCEED_S94_1",
                         "4: E0 && E1 && E2 && !E3 -> SYMBOL_EMERGED_NO_RECURSION_GAIN", "5: otherwise -> REDESIGN_EMERGENCE"]

"every threshold of predictions.toml with its operator (the frozen check compares each to the file; the gates read them from here)"
const THR = Dict{String,Tuple{String,Float64}}(
    "gates.gs2_max_rel_l2" => ("<", 1.0e-4), "gates.gs2_mut_min_rel_l2" => (">", 1.0e-3),
    "gates.gs5_neural_tr_exact" => (">=", 0.25), "gates.gs5_neural_tr_pix" => (">=", 0.80), "gates.gs5_neural_iv_chg" => (">=", 0.70),
    "gates.gs5_neural_uniq" => (">=", 20.0), "gates.gs5_tabl_tr_pix" => (">=", 0.75), "gates.gs5_tabl_iv_chg" => (">=", 0.40),
    "predictions.E1.med_tr_gain_over_t0" => (">=", 0.25), "predictions.E1.tr_gain_pair_thresh" => (">", 0.10),
    "predictions.E1.tr_gain_pairs" => (">=", 12), "predictions.E1.med_live_minus_yoked" => (">=", 0.20),
    "predictions.E1.live_gt_yoked_pairs" => (">=", 13), "predictions.E1.cross_same_ratio" => ("<", 0.80),
    "predictions.E1.cross_diff_ratio" => ("<", 0.80), "predictions.E1.shuffle_ratio" => ("<", 0.20), "predictions.E1.med_hm" => (">=", 3.5),
    "predictions.E2.med_ho_exact_diff" => (">=", 0.0625), "predictions.E2.med_ho_pix_diff" => (">=", 0.05),
    "predictions.E2.ho_ll_win_pairs" => (">=", 12), "predictions.E2.med_iv_chg" => (">=", 0.70), "predictions.E2.med_iv_1at_diff" => (">", 0.0),
    "predictions.E2.iv_1at_win_pairs" => (">=", 12),
    "predictions.E3.med_ho_ll_diff_trm_minus_one" => (">", 0.0), "predictions.E3.ho_ll_win_pairs_trm_over_one" => (">=", 10),
    "predictions.E3.med_ho_exact_diff_trm_minus_one" => (">=", 0.0),
)
function cmpop(op::AbstractString, x::Real, v::Real)
    op == ">=" && return x >= v
    op == ">" && return x > v
    op == "<" && return x < v
    op == "<=" && return x <= v
    error("THR: unknown operator $op")
end
thrv(name) = THR[name][2]
passes(name, x) = cmpop(THR[name][1], x, THR[name][2])
thr_str(name) = "$(THR[name][1]) $(THR[name][2])"

const IMPL_NOTES = [
    "derive_u32(tag, parts...) = first 4 bytes (LE UInt32) of SHA-256(\"<tag>:<part1>:...\"); mrng = Mulberry(Int64(derive_u32)) (core/jsmath.jl); tags S94_0_INIT_<X>, S94_0_LMR_<X>, S94_0_RNG_<X> (X = A, B; A2, B2 for TRM_PAIR_ALT), S94_0_ENV / S94_0_ENV2",
    "the individual Mulberry (Obverter draws, then replay draws) lives only in meta.rng_state (UInt64 holding the UInt32 state); the scene draw r_env() is taken before the speaker's draws in each round",
    "neural init: body TrmC0 order (embed, L0 qkv/o/gate_up/down, L1, H_init, L_init) from S94_0_INIT_<X>; lm (4 x 32) row-major truncated normal sigma 1/sqrt(H) from S94_0_LMR_<X>; b_lm = 0. GS-5 bg_collapse: lm sigma 0.02 from S94_0_LMR_<X>, b_lm = Float32[2.0, -0.67, -0.67, -0.67]",
    "an agent's model P(v | m, c) is the 64-message table lp (4, 9, 64): Float64 log-softmax of the Float32 logits (lm * zH .+ b_lm) of one batched forward of all 64 messages (TABL: log(counts / sum)); it is a derived cache of the ledgered parameters (recomputed after every update), not persistent state",
    "listener_draw(ag, m) takes no scene: Y_t is drawn every round from the pre-update table (strict >, lowest v); Y_t is read only by Layer 2 (spec §1.2 step 4), the update always uses (m, X_t) after the draw",
    "replay batch: first min(4, ring_len) rows = ring_pos, ring_pos - 1, ... (wrapping), then uniform with replacement floor(r() * ring_len) + 1 from the meta Mulberry; loss = mean cross-entropy over the 9 x 16 cells (nats)",
    "AdamW: decoupled decay lr * wd on all 13 arrays (b_lm and H/L_init included), bias-corrected moments, Float32; global L2 clip over the 13 arrays (Float32 accumulation) before the moments",
    "Layer 2 (read-only): per round a copy of exp(lp[:, :, m + 1]) of the listener before disclosure and the post-disclosure count of cells with Y_t != X_t, kept outside the agents",
    "metrics: every value is the mean of A->B and B->A (IV, TopSim: mean of A and B); uniq / Hm over the deterministic messages of the 48 train scenes; ll = mean log2-likelihood of the true scene per scene; t0_* = the same suite before round 1",
    "ops_train: forward / backward MACs of every GEMM and attention product during training (all 64-message forwards included) + parameters updated by AdamW; TABL: table cells written. ops_eval: MACs of the final 64-message forward of A and B; TABL: the 2 x 2304 table probes building lp",
    "GS-2: Float64, a 4-example batch (S94_0_GS2 stream on 949003; b_lm drawn sigma 0.5 so its gradient is tested off zero); per array ||num - bwd||_2 / max(||num||_2, ||bwd||_2)",
    "GS-3b also checks that YOKED_TRM's speakers emit TRM_PAIR's first 7 messages (no update before round 7) and that YOKED's m_alt equals the regenerated TRM_PAIR_ALT stream",
    "GS-6 jobs: 5 arms x seeds 949003, 949004 at T = 400; DET dry run in smoke on 949003 (+ 949004 as the CROSS_DIFF support); 'median difference' = median of the paired per-seed differences (the difference of the medians is printed beside it)",
    "check_ledger: at construction, every 1000 rounds and at the end of each job; smoke.fingerprint is 'key: value' lines",
    "BLAS = 1: BLAS.set_num_threads(1) plus omp_set_num_threads(1) on the main thread and every Julia thread (the OpenMP OpenBLAS build follows the calling thread's OpenMP ICV at each call); thread_guard and GS-6 check BLAS.get_num_threads() == 1 after a GEMM on every thread",
]

const TAG_ENV = "S94_0_ENV"; const TAG_ENV2 = "S94_0_ENV2"
function derive_u32(tag::AbstractString, parts...)::UInt32
    d = sha256(tag * ":" * join(string.(parts), ":"))
    return UInt32(d[1]) | (UInt32(d[2]) << 8) | (UInt32(d[3]) << 16) | (UInt32(d[4]) << 24)
end
mrng(tag, parts...) = Mulberry(Int64(derive_u32(tag, parts...)))

# ================================================================ the scene space C1 (spec §1.1) — never passed to the agent
const ROW_P = ((0x01, 0x02, 0x00), (0x02, 0x03, 0x00), (0x03, 0x01, 0x00), (0x01, 0x02, 0x03))
const ALL_Z = [(z1, z2, z3) for z1 in 0:3 for z2 in 0:3 for z3 in 0:3]
render_c1(z) = (ROW_P[z[1]+1]..., ROW_P[z[2]+1]..., ROW_P[z[3]+1]...)
const ALL_SCENES = NTuple{9,UInt8}[render_c1(z) for z in ALL_Z]
const Z_HO_IDX = [i for (i, z) in enumerate(ALL_Z) if mod(z[1] + z[2] + z[3], 4) == 3]
const Z_TR_IDX = [i for (i, z) in enumerate(ALL_Z) if mod(z[1] + z[2] + z[3], 4) != 3]
const ZERO9 = ntuple(_ -> 0x00, 9)

# ==== AGENT BLOCK BEGIN ====
# Everything an agent is or holds (spec §2): TrmS94, the ledgered state, the Obverter emission from the agent's own table, the
# scene-free listener draw and the post-disclosure update. The static audit of GS-4 reads this block's text: no reference to the
# environment, the other agent or the hooks may appear here.
module TrmS94

using LinearAlgebra

const S = 12; const V = 5; const C = 4; const H = 32; const NH = 4; const HD = 8; const IM = 64; const NL = 2
const RMS_EPS = 1e-5
const ROPE_BASE = 10000.0

struct Cfg; Hc::Int; Lc::Int; hmax::Int; end
const CFG_TRM = Cfg(1, 3, 1)
const CFG_1X1 = Cfg(1, 1, 1)

# negative-control hook of GS-2 / NC-S4: :sign flips the sign of the correction term in the RMS-norm backward
const MUT = Ref(:none)

mutable struct Params{T}
    emb::Matrix{T}; wqkv::Vector{Matrix{T}}; wo::Vector{Matrix{T}}; wgu::Vector{Matrix{T}}; wd::Vector{Matrix{T}}
    lm::Matrix{T}; b_lm::Vector{T}; hinit::Vector{T}; linit::Vector{T}
end
Params{T}() where {T} = Params{T}(zeros(T, H, V), [zeros(T, 3H, H) for _ in 1:NL], [zeros(T, H, H) for _ in 1:NL],
                                  [zeros(T, 2IM, H) for _ in 1:NL], [zeros(T, H, IM) for _ in 1:NL], zeros(T, C, H), zeros(T, C),
                                  zeros(T, H), zeros(T, H))
plist(p::Params) = Any[p.emb, p.wqkv[1], p.wo[1], p.wgu[1], p.wd[1], p.wqkv[2], p.wo[2], p.wgu[2], p.wd[2], p.lm, p.b_lm, p.hinit, p.linit]
const PNAMES = ["embed_tokens", "L0.qkv_proj", "L0.o_proj", "L0.gate_up_proj", "L0.down_proj",
                "L1.qkv_proj", "L1.o_proj", "L1.gate_up_proj", "L1.down_proj", "lm_head", "b_lm", "H_init", "L_init"]
nparams(p::Params) = sum(length, plist(p))
function convert_params(::Type{T}, p::Params) where {T}
    q = Params{T}()
    for (a, b) in zip(plist(q), plist(p)); a .= T.(b); end
    return q
end
copy_params(p::Params{T}) where {T} = convert_params(T, p)
zero_params!(p::Params) = (for a in plist(p); fill!(a, 0); end; p)

function tnorm(r, n, σ)
    out = Vector{Float64}(undef, n); i = 0
    while i < n
        u1 = r(); u2 = r()
        z = sqrt(-2.0 * log(u1)) * cos(2.0 * pi * u2)
        abs(z) <= 2.0 || continue
        i += 1; out[i] = σ * z
    end
    return out
end
function fill_rm!(W::AbstractMatrix, vals)
    no, ni = size(W)
    for o in 1:no, i in 1:ni; W[o, i] = vals[(o-1)*ni+i]; end
    return W
end
"TrmC0's initialization order: embed_tokens, layer 0 (qkv, o, gate_up, down), layer 1, H_init, L_init; lm_head and b_lm zero"
function init_body!(p::Params{Float32}, r)
    zero_params!(p)
    E = zeros(Float64, V, H); fill_rm!(E, tnorm(r, V * H, 1 / sqrt(H))); p.emb .= Float32.(permutedims(E))
    for l in 1:NL
        for (W, din) in ((p.wqkv[l], H), (p.wo[l], H), (p.wgu[l], H), (p.wd[l], IM))
            A = zeros(Float64, size(W)); fill_rm!(A, tnorm(r, length(W), 1 / sqrt(din))); W .= Float32.(A)
        end
    end
    p.hinit .= Float32.(tnorm(r, H, 0.02)); p.linit .= Float32.(tnorm(r, H, 0.02))
    return p
end
"the independent lm_head (row-major truncated normal, sigma) and the output bias"
function init_head!(p::Params{Float32}, r, σ::Float64, b::Vector{Float32})
    A = zeros(Float64, C, H); fill_rm!(A, tnorm(r, C * H, σ)); p.lm .= Float32.(A)
    p.b_lm .= b
    return p
end

function rope_tables()
    inv_freq = [1.0f0 / Float32(ROPE_BASE)^(Float32(2k) / Float32(HD)) for k in 0:(HD÷2-1)]
    cs = Matrix{Float32}(undef, S, HD); sn = Matrix{Float32}(undef, S, HD)
    for t in 0:S-1, k in 1:HD÷2
        ang = Float32(t) * inv_freq[k]; c = cos(ang); s = sin(ang)
        cs[t+1, k] = c; cs[t+1, k+HD÷2] = c; sn[t+1, k] = s; sn[t+1, k+HD÷2] = s
    end
    return cs, sn
end
const ROPE = rope_tables()

mutable struct BlockBuf{T}
    x::Matrix{T}; qkv::Matrix{T}; q::Array{T,4}; k::Array{T,4}; v::Array{T,4}; P::Array{T,4}; O::Array{T,4}
    o::Matrix{T}; t::Matrix{T}; r1::Vector{T}; h1::Matrix{T}; gu::Matrix{T}; a::Matrix{T}; m::Matrix{T}; r2::Vector{T}; out::Matrix{T}
end
function BlockBuf{T}(B) where {T}
    N = S * B
    return BlockBuf{T}(zeros(T, H, N), zeros(T, 3H, N), zeros(T, S, HD, NH, B), zeros(T, S, HD, NH, B), zeros(T, S, HD, NH, B),
                       zeros(T, S, S, NH, B), zeros(T, S, HD, NH, B), zeros(T, H, N), zeros(T, H, N), zeros(T, N), zeros(T, H, N),
                       zeros(T, 2IM, N), zeros(T, IM, N), zeros(T, H, N), zeros(T, N), zeros(T, H, N))
end
"Scratch: every array is written before it is read in each call (GS-4 checks NaN-filled scratch gives bit-identical results);
macs is a meter, not read by the computation."
mutable struct Work{T}
    B::Int
    cs::Matrix{T}; sn::Matrix{T}
    ng::BlockBuf{T}
    gr::Vector{Vector{BlockBuf{T}}}
    emb::Matrix{T}; zH::Matrix{T}; zL::Matrix{T}; zH0::Matrix{T}; zL0::Matrix{T}; inj::Matrix{T}
    d1::Matrix{T}; d2::Matrix{T}; dh1::Matrix{T}; dgu::Matrix{T}; da::Matrix{T}; dov::Matrix{T}
    dO::Array{T,4}; dQ::Array{T,4}; dK::Array{T,4}; dV::Array{T,4}; dP::Matrix{T}; dqkv::Matrix{T}
    dzH::Matrix{T}; dzH0::Matrix{T}; dzL::Matrix{T}; dh0::Matrix{T}; demb::Matrix{T}; tmp::Matrix{T}
    gguT::Vector{Matrix{T}}
    logits::Matrix{T}
    macs::Int
end
function Work{T}(B, ncalls) where {T}
    N = S * B; z() = zeros(T, H, N); z4() = zeros(T, S, HD, NH, B)
    gr = [[BlockBuf{T}(B) for _ in 1:NL] for _ in 1:ncalls]
    nb = ncalls > 0
    e2() = zeros(T, 0, 0); e4() = zeros(T, 0, 0, 0, 0)
    return Work{T}(B, T.(ROPE[1]), T.(ROPE[2]), BlockBuf{T}(B), gr, z(), z(), z(), z(), z(), z(),
                   nb ? z() : e2(), nb ? z() : e2(), nb ? z() : e2(), nb ? zeros(T, 2IM, N) : e2(), nb ? zeros(T, IM, N) : e2(), nb ? z() : e2(),
                   nb ? z4() : e4(), nb ? z4() : e4(), nb ? z4() : e4(), nb ? z4() : e4(), zeros(T, S, S), nb ? zeros(T, 3H, N) : e2(),
                   z(), z(), z(), z(), z(), z(), [zeros(T, nb ? H : 0, nb ? 2IM : 0) for _ in 1:NL], zeros(T, C, N), 0)
end
"fill every scratch array with NaN (GS-4's scratch-invariance check)"
function poison!(w::Work{T}) where {T}
    for f in fieldnames(Work)
        x = getfield(w, f)
        if x isa Array{T} && f ∉ (:cs, :sn)
            fill!(x, T(NaN))
        elseif x isa BlockBuf{T}
            for g in fieldnames(BlockBuf); fill!(getfield(x, g), T(NaN)); end
        elseif x isa Vector{Vector{BlockBuf{T}}}
            for v in x, b in v, g in fieldnames(BlockBuf); fill!(getfield(b, g), T(NaN)); end
        elseif x isa Vector{Matrix{T}}
            for a in x; fill!(a, T(NaN)); end
        end
    end
    return w
end
fwd_macs(B) = B * (S * (3H * H + H * H + 2IM * H + H * IM) + NH * 2 * S * S * HD)
bwd_macs(B) = B * (S * (H * IM + IM * H + H * 2IM + 2IM * H + H * H + H * H + 3H * H + H * 3H) + NH * 4 * S * S * HD)
head_macs(B) = B * S * C * H

@inline function fexp(x::Float32)
    x = clamp(x, -87.0f0, 88.0f0)
    k = round(x * 1.44269504088896341f0)
    r = (x - k * 0.693359375f0) - k * -2.12194440f-4
    z = r * r
    y = (((((1.9875691500f-4 * r + 1.3981999507f-3) * r + 8.3334519073f-3) * r + 4.1665795894f-2) * r +
          1.6666665459f-1) * r + 5.0000001201f-1) * z + r + 1.0f0
    return y * reinterpret(Float32, (unsafe_trunc(Int32, k) + Int32(127)) << 23)
end
@inline fexp(x::Float64) = exp(x)

function rmsnorm!(y, r, a, b)
    T = eltype(y); fh = T(H); e = T(RMS_EPS)
    @inbounds for n in axes(y, 2)
        ss = zero(T)
        for k in 1:H; v = a[k, n] + b[k, n]; y[k, n] = v; ss += v * v; end
        rn = one(T) / sqrt(ss / fh + e); r[n] = rn
        for k in 1:H; y[k, n] *= rn; end
    end
    return y
end

function block_fwd!(w::BlockBuf{T}, p::Params{T}, l::Int, cs, sn) where {T}
    B = size(w.q, 4); half = HD ÷ 2
    mul!(w.qkv, p.wqkv[l], w.x)
    q4 = reshape(w.qkv, HD, 3NH, S, B)
    @inbounds for b in 1:B, h in 1:NH, d in 1:HD
        dd = d <= half ? d + half : d - half; sg = d <= half ? -one(T) : one(T)
        for s in 1:S
            c = cs[s, d]; sv = sn[s, d]
            w.q[s, d, h, b] = q4[d, h, s, b] * c + (sg * q4[dd, h, s, b]) * sv
            w.k[s, d, h, b] = q4[d, NH+h, s, b] * c + (sg * q4[dd, NH+h, s, b]) * sv
            w.v[s, d, h, b] = q4[d, 2NH+h, s, b]
        end
    end
    scale = one(T) / sqrt(T(HD))
    @inbounds for b in 1:B, h in 1:NH
        Pm = view(w.P, :, :, h, b)
        mul!(Pm, view(w.k, :, :, h, b), transpose(view(w.q, :, :, h, b)))
        for i in 1:S
            mx = typemin(T)
            for j in 1:S; x = Pm[j, i] * scale; Pm[j, i] = x; mx = x > mx ? x : mx; end
            @simd for j in 1:S; Pm[j, i] = fexp(Pm[j, i] - mx); end
            z = zero(T)
            @simd for j in 1:S; z += Pm[j, i]; end
            @simd for j in 1:S; Pm[j, i] = Pm[j, i] / z; end
        end
        mul!(view(w.O, :, :, h, b), transpose(Pm), view(w.v, :, :, h, b))
    end
    o3 = reshape(w.o, HD, NH, S, B)
    @inbounds for b in 1:B, s in 1:S, h in 1:NH, d in 1:HD; o3[d, h, s, b] = w.O[s, d, h, b]; end
    mul!(w.t, p.wo[l], w.o)
    rmsnorm!(w.h1, w.r1, w.x, w.t)
    mul!(w.gu, p.wgu[l], w.h1)
    @inbounds for n in axes(w.a, 2)
        @simd for j in 1:IM
            g = w.gu[j, n]
            w.a[j, n] = (g * (one(T) / (one(T) + fexp(-g)))) * w.gu[IM+j, n]
        end
    end
    mul!(w.m, p.wd[l], w.a)
    rmsnorm!(w.out, w.r2, w.h1, w.m)
    return w.out
end

function embed!(w::Work{T}, p::Params{T}, tok::AbstractMatrix{UInt8}) where {T}
    es = sqrt(T(H)); B = w.B
    @inbounds for b in 1:B, s in 1:S
        t = Int(tok[s, b]) + 1; n = s + S * (b - 1)
        for k in 1:H; w.emb[k, n] = es * p.emb[k, t]; end
    end
end
function init_carry!(w::Work{T}, p::Params{T}) where {T}
    @inbounds for n in axes(w.zH, 2), k in 1:H; w.zH[k, n] = p.hinit[k]; w.zL[k, n] = p.linit[k]; end
end
function llevel_ng!(dst, w::Work, p, zin, inj)
    b = w.ng
    b.x .= zin .+ inj
    for l in 1:NL
        block_fwd!(b, p, l, w.cs, w.sn); w.macs += fwd_macs(w.B)
        l < NL && copyto!(b.x, b.out)
    end
    copyto!(dst, b.out)
end
function h_round_ng!(w::Work, p, cfg::Cfg)
    for _ in 1:cfg.Lc
        w.inj .= w.zH .+ w.emb
        llevel_ng!(w.zL, w, p, w.zL, w.inj)
    end
    llevel_ng!(w.zH, w, p, w.zH, w.zL)
end
"logits = lm * zH .+ b_lm (every column)"
function head!(w::Work{T}, p::Params{T}) where {T}
    mul!(w.logits, p.lm, w.zH)
    w.logits .+= p.b_lm
    w.macs += head_macs(w.B)
    return w.logits
end
"the 4-class log-softmax (Float64) of the scene cell `cell` of column b"
@inline function cell_lsm(lg::AbstractMatrix, b::Int, cell::Int)
    col = S * (b - 1) + 3 + cell
    l1 = Float64(lg[1, col]); l2 = Float64(lg[2, col]); l3 = Float64(lg[3, col]); l4 = Float64(lg[4, col])
    mx = max(max(l1, l2), max(l3, l4))
    lse = mx + log(exp(l1 - mx) + exp(l2 - mx) + exp(l3 - mx) + exp(l4 - mx))
    return (l1 - lse, l2 - lse, l3 - lse, l4 - lse)
end
"LP[v, cell, b] = natural log P(v - 1 | message of column b, cell); Hc = hmax = 1 for both configurations"
function forward_logp!(LP::Array{Float64,3}, w::Work{T}, p::Params{T}, cfg::Cfg, tok::AbstractMatrix{UInt8}) where {T}
    embed!(w, p, tok); init_carry!(w, p)
    for _ in 1:cfg.hmax, _ in 1:cfg.Hc; h_round_ng!(w, p, cfg); end
    head!(w, p)
    @inbounds for b in 1:w.B, cell in 1:9
        ls = cell_lsm(w.logits, b, cell)
        for v in 1:4; LP[v, cell, b] = ls[v]; end
    end
    return LP
end

function round_grad_fwd!(w::Work, p, cfg::Cfg)
    copyto!(w.zH0, w.zH); copyto!(w.zL0, w.zL)
    w.inj .= w.zH0 .+ w.emb
    zin = w.zL0
    for c in 1:cfg.Lc
        bf = w.gr[c]
        bf[1].x .= zin .+ w.inj
        for l in 1:NL
            block_fwd!(bf[l], p, l, w.cs, w.sn); w.macs += fwd_macs(w.B)
            l < NL && copyto!(bf[l+1].x, bf[l].out)
        end
        zin = bf[NL].out
    end
    bf = w.gr[cfg.Lc+1]
    bf[1].x .= w.zH0 .+ zin
    for l in 1:NL
        block_fwd!(bf[l], p, l, w.cs, w.sn); w.macs += fwd_macs(w.B)
        l < NL && copyto!(bf[l+1].x, bf[l].out)
    end
    copyto!(w.zL, zin); copyto!(w.zH, bf[NL].out)
end
function rms_bwd!(dx, y, r, dy)
    T = eltype(dx); fh = T(H); sgn = MUT[] === :sign ? -one(T) : one(T)
    @inbounds for n in axes(dx, 2)
        c = zero(T)
        for k in 1:H; c += dy[k, n] * y[k, n]; end
        c /= fh; rn = r[n]
        for k in 1:H; dx[k, n] = rn * (dy[k, n] - sgn * y[k, n] * c); end
    end
    return dx
end
function block_bwd!(dx, w::Work{T}, c::BlockBuf{T}, p::Params{T}, g::Params{T}, l::Int, dout) where {T}
    B = w.B; half = HD ÷ 2; o1 = one(T)
    rms_bwd!(w.d2, c.out, c.r2, dout)
    mul!(g.wd[l], w.d2, transpose(c.a), o1, o1)
    mul!(w.da, transpose(p.wd[l]), w.d2)
    @inbounds for n in axes(w.da, 2)
        @simd for j in 1:IM
            gg = c.gu[j, n]; uu = c.gu[IM+j, n]
            sg = o1 / (o1 + fexp(-gg)); sl = gg * sg; dav = w.da[j, n]
            w.dgu[j, n] = dav * uu * (sg * (o1 + gg * (o1 - sg)))
            w.dgu[IM+j, n] = dav * sl
        end
    end
    mul!(w.gguT[l], c.h1, transpose(w.dgu), o1, o1)
    mul!(w.dh1, transpose(p.wgu[l]), w.dgu)
    w.dh1 .+= w.d2
    rms_bwd!(w.d1, c.h1, c.r1, w.dh1)
    mul!(g.wo[l], w.d1, transpose(c.o), o1, o1)
    mul!(w.dov, transpose(p.wo[l]), w.d1)
    o3 = reshape(w.dov, HD, NH, S, B)
    @inbounds for b in 1:B, h in 1:NH, d in 1:HD, s in 1:S; w.dO[s, d, h, b] = o3[d, h, s, b]; end
    scale = o1 / sqrt(T(HD))
    @inbounds for b in 1:B, h in 1:NH
        Pm = view(c.P, :, :, h, b); dOm = view(w.dO, :, :, h, b)
        mul!(view(w.dV, :, :, h, b), Pm, dOm)
        mul!(w.dP, view(c.v, :, :, h, b), transpose(dOm))
        for i in 1:S
            cc = zero(T)
            for j in 1:S; cc += Pm[j, i] * w.dP[j, i]; end
            for j in 1:S; w.dP[j, i] = Pm[j, i] * (w.dP[j, i] - cc); end
        end
        mul!(view(w.dQ, :, :, h, b), transpose(w.dP), view(c.k, :, :, h, b), scale, zero(T))
        mul!(view(w.dK, :, :, h, b), w.dP, view(c.q, :, :, h, b), scale, zero(T))
    end
    q4 = reshape(w.dqkv, HD, 3NH, S, B)
    @inbounds for b in 1:B, h in 1:NH, d in 1:HD
        for s in 1:S
            cv = w.cs[s, d]
            if d <= half
                s2 = w.sn[s, d+half]
                q4[d, h, s, b] = cv * w.dQ[s, d, h, b] + s2 * w.dQ[s, d+half, h, b]
                q4[d, NH+h, s, b] = cv * w.dK[s, d, h, b] + s2 * w.dK[s, d+half, h, b]
            else
                s2 = w.sn[s, d-half]
                q4[d, h, s, b] = cv * w.dQ[s, d, h, b] - s2 * w.dQ[s, d-half, h, b]
                q4[d, NH+h, s, b] = cv * w.dK[s, d, h, b] - s2 * w.dK[s, d-half, h, b]
            end
            q4[d, 2NH+h, s, b] = w.dV[s, d, h, b]
        end
    end
    mul!(g.wqkv[l], w.dqkv, transpose(c.x), o1, o1)
    mul!(dx, transpose(p.wqkv[l]), w.dqkv)
    dx .+= w.d1
    w.macs += bwd_macs(B)
    return dx
end
function call_bwd!(dres, w::Work, p, g, bf, dout)
    block_bwd!(w.tmp, w, bf[2], p, g, 2, dout)
    block_bwd!(dres, w, bf[1], p, g, 1, w.tmp)
end

"g <- d(loss)/d(params); loss = mean over the 9 B scene cells of the 4-class cross-entropy (nats). tgt (9, B) values 0..3."
function grad!(g::Params{T}, p::Params{T}, w::Work{T}, cfg::Cfg, tok::AbstractMatrix{UInt8}, tgt::AbstractMatrix{UInt8}) where {T}
    (cfg.Hc == 1 && cfg.hmax == 1) || error("grad!: only Hc = 1, hmax = 1")
    B = w.B; size(tok, 2) == B || error("grad!: batch $(size(tok, 2)) != work $B")
    zero_params!(g)
    for l in 1:NL; fill!(w.gguT[l], zero(T)); end
    fill!(w.demb, zero(T))
    embed!(w, p, tok); init_carry!(w, p)
    round_grad_fwd!(w, p, cfg)
    head!(w, p)
    fill!(w.dzH, zero(T))
    inv_cnt = 1.0 / (9 * B)
    loss = 0.0
    @inbounds for b in 1:B, cell in 1:9
        col = S * (b - 1) + 3 + cell
        y = Int(tgt[cell, b]) + 1
        ls = cell_lsm(w.logits, b, cell)
        loss -= ls[y]
        for c in 1:4
            dc = T((exp(ls[c]) - (c == y ? 1.0 : 0.0)) * inv_cnt)
            g.b_lm[c] += dc
            for k in 1:H
                g.lm[c, k] += dc * w.zH[k, col]
                w.dzH[k, col] += p.lm[c, k] * dc
            end
        end
    end
    call_bwd!(w.dzL, w, p, g, w.gr[cfg.Lc+1], w.dzH)
    copyto!(w.dzH0, w.dzL)
    for c in cfg.Lc:-1:1
        call_bwd!(w.dh0, w, p, g, w.gr[c], w.dzL)
        w.dzH0 .+= w.dh0; w.demb .+= w.dh0
        copyto!(w.dzL, w.dh0)
    end
    for l in 1:NL; g.wgu[l] .+= transpose(w.gguT[l]); end
    es = sqrt(T(H))
    @inbounds for b in 1:B, s in 1:S
        t = Int(tok[s, b]) + 1; n = s + S * (b - 1)
        for k in 1:H
            g.emb[k, t] += es * w.demb[k, n]
            g.hinit[k] += w.dzH0[k, n]
            g.linit[k] += w.dzL[k, n]
        end
    end
    return loss * inv_cnt
end
"GS-2: the same loss by the plain forward (no gradient buffers)"
function loss_full(p::Params{T}, w::Work{T}, cfg::Cfg, tok::AbstractMatrix{UInt8}, tgt::AbstractMatrix{UInt8}) where {T}
    embed!(w, p, tok); init_carry!(w, p)
    for _ in 1:cfg.hmax, _ in 1:cfg.Hc; h_round_ng!(w, p, cfg); end
    head!(w, p)
    L = 0.0
    @inbounds for b in 1:w.B, cell in 1:9
        L -= cell_lsm(w.logits, b, cell)[Int(tgt[cell, b])+1]
    end
    return L / (9 * w.B)
end

function acc_sq(gn2::Float32, ga::Array{Float32})
    @inbounds for x in ga; gn2 += x * x; end
    return gn2
end
function adamw_arr!(pa::Array{Float32}, ga::Array{Float32}, ma::Array{Float32}, va::Array{Float32}, sc, B1, B2, E, L, dec, bc1, bc2)
    @inbounds for i in eachindex(pa)
        gi = ga[i] * sc
        m = B1 * ma[i] + (1.0f0 - B1) * gi
        v = B2 * va[i] + (1.0f0 - B2) * gi * gi
        ma[i] = m; va[i] = v
        pa[i] = pa[i] * dec - L * (m / bc1) / (sqrt(v / bc2) + E)
    end
end
"AdamW with global L2 clipping (sum of squares over the 13 arrays in order, Float32); m, v the moments, t the update count after this
update. Returns the parameters touched."
function adamw_step!(p::Params{Float32}, g::Params{Float32}, mo::Params{Float32}, vo::Params{Float32}, t::Int;
                     lr = 3e-3, wd = 1e-2, b1 = 0.9, b2 = 0.99, eps = 1e-8, clip = 1.0)
    gn2 = 0.0f0
    for ga in plist(g); gn2 = acc_sq(gn2, ga); end
    gn = sqrt(gn2); cl = Float32(clip)
    sc = gn > cl ? cl / gn : 1.0f0
    B1 = Float32(b1); B2 = Float32(b2); E = Float32(eps); L = Float32(lr); dec = 1.0f0 - L * Float32(wd)
    bc1 = 1.0f0 - B1^t; bc2 = 1.0f0 - B2^t
    for (pa, ga, ma, va) in zip(plist(p), plist(g), plist(mo), plist(vo))
        adamw_arr!(pa, ga, ma, va, sc, B1, B2, E, L, dec, bc1, bc2)
    end
    return nparams(p)
end

end # module TrmS94

const TS = TrmS94

"the meta area (64 B): step, rng_state, ring_pos, ring_len, obs_cnt, reserved (3 x Int64, zero)"
mutable struct Meta
    step::Int64; rng_state::UInt64; ring_pos::Int64; ring_len::Int64; obs_cnt::Int64; reserved::NTuple{3,Int64}
end
Meta(rng_seed::UInt32) = Meta(0, UInt64(rng_seed), 0, 0, 0, (0, 0, 0))
function meta_bytes(m::Meta)
    io = IOBuffer()
    write(io, htol(m.step), htol(m.rng_state), htol(m.ring_pos), htol(m.ring_len), htol(m.obs_cnt))
    for x in m.reserved; write(io, htol(x)); end
    return take!(io)
end
"one draw of the agent's own Mulberry (the state lives in meta.rng_state only)"
@inline function draw!(mt::Meta)
    r = Mulberry(UInt32(mt.rng_state)); x = r(); mt.rng_state = UInt64(r.s)
    return x
end

const LRN_LR = 3e-3; const LRN_WD = 1e-2; const LRN_B1 = 0.9; const LRN_B2 = 0.99; const LRN_EPS = 1e-8; const LRN_CLIP = 1.0
const LRN_RING = 64; const LRN_BATCH = 16; const LRN_UPD = 4
const TBL_INIT = 0.25; const TBL_DECAY = 0.995; const TBL_FLOOR = 0.01

"a TRM / 1X1 agent. Ledgered (persistent): p (13 arrays), am / av (AdamW moments), ring_m / ring_x (64 x (1 + 9) B), meta, pad
(empty; NC-S7's injection). Not ledgered: lp (the derived 64-message table, recomputed from p after every update), the gradient g,
the Work scratch, the token / batch buffers (written before read) and the ops meter."
mutable struct NeuralAgent
    cfg::TS.Cfg
    p::TS.Params{Float32}; am::TS.Params{Float32}; av::TS.Params{Float32}
    ring_m::Vector{UInt8}; ring_x::Matrix{UInt8}
    meta::Meta; pad::Vector{UInt8}
    lp::Array{Float64,3}; dirty::Bool
    g::TS.Params{Float32}; w64::TS.Work{Float32}; wb::TS.Work{Float32}
    tok64::Matrix{UInt8}; tok_b::Matrix{UInt8}; tgt_b::Matrix{UInt8}
    ops::Int
end
function make_neural_agent(cfg::TS.Cfg, init_seed::UInt32, lmr_seed::UInt32, rng_seed::UInt32; bg::Bool = false)
    p = TS.init_body!(TS.Params{Float32}(), Mulberry(Int64(init_seed)))
    if bg
        TS.init_head!(p, Mulberry(Int64(lmr_seed)), 0.02, Float32[2.0, -0.67, -0.67, -0.67])
    else
        TS.init_head!(p, Mulberry(Int64(lmr_seed)), 1 / sqrt(TS.H), zeros(Float32, TS.C))
    end
    return NeuralAgent(cfg, p, TS.Params{Float32}(), TS.Params{Float32}(), zeros(UInt8, LRN_RING), zeros(UInt8, 9, LRN_RING),
                       Meta(rng_seed), UInt8[], zeros(Float64, 4, 9, 64), true, TS.Params{Float32}(),
                       TS.Work{Float32}(64, 0), TS.Work{Float32}(LRN_BATCH, cfg.Lc + 1),
                       zeros(UInt8, TS.S, 64), zeros(UInt8, TS.S, LRN_BATCH), zeros(UInt8, 9, LRN_BATCH), 0)
end
"message tokens: positions 1..3 = the digits m1, m2, m3 of m = 16 m1 + 4 m2 + m3; positions 4..12 = the cell query token 4"
@inline function put_msg!(tok::AbstractMatrix{UInt8}, b::Int, m::Int)
    tok[1, b] = UInt8((m >> 4) & 3); tok[2, b] = UInt8((m >> 2) & 3); tok[3, b] = UInt8(m & 3)
    @inbounds for s in 4:TS.S; tok[s, b] = 0x04; end
end
function ensure_logP!(ag::NeuralAgent)
    if ag.dirty
        for m in 0:63; put_msg!(ag.tok64, m + 1, m); end
        w = ag.w64; mac0 = w.macs
        TS.forward_logp!(ag.lp, w, ag.p, ag.cfg, ag.tok64)
        ag.ops += w.macs - mac0
        ag.dirty = false
    end
    return ag.lp
end

"a TABL agent. Ledgered: counts (4, 9, 64) Float64, meta, pad. Not ledgered: lp (derived from counts), the ops meter."
mutable struct TablAgent
    counts::Array{Float64,3}; meta::Meta; pad::Vector{UInt8}
    lp::Array{Float64,3}; dirty::Bool
    ops::Int
end
function make_tabl_agent(rng_seed::UInt32; bg::Bool = false)
    c = fill(TBL_INIT, 4, 9, 64)
    if bg
        c[1, :, :] .= 10.0
        c[2:4, :, :] .= 0.5
    end
    return TablAgent(c, Meta(rng_seed), UInt8[], zeros(Float64, 4, 9, 64), true, 0)
end
function ensure_logP!(ag::TablAgent)
    if ag.dirty
        @inbounds for m in 1:64, cell in 1:9
            s = ag.counts[1, cell, m] + ag.counts[2, cell, m] + ag.counts[3, cell, m] + ag.counts[4, cell, m]
            for v in 1:4; ag.lp[v, cell, m] = log(ag.counts[v, cell, m] / s); end
        end
        ag.dirty = false
    end
    return ag.lp
end

"draw from a table: per cell argmax_v lp[v, cell, m + 1] (strict >, lowest v)"
function draw_lp(lp::AbstractArray{Float64,3}, m::Int)::NTuple{9,UInt8}
    mi = m + 1
    return ntuple(cell -> begin
        bv = 0; bl = lp[1, cell, mi]
        for v in 1:3
            x = lp[v+1, cell, mi]
            if x > bl; bl = x; bv = v; end
        end
        UInt8(bv)
    end, 9)
end
"u(m) = sum_c log P(scene[c] | m, c) (nats)"
@inline function u_of(lp::AbstractArray{Float64,3}, sc::NTuple{9,UInt8}, mi::Int)
    u = 0.0
    @inbounds for cell in 1:9; u += lp[Int(sc[cell])+1, cell, mi]; end
    return u
end
"the deterministic emission: argmax_m u(m) (strict >, lowest m)"
function emit_det(lp::AbstractArray{Float64,3}, sc::NTuple{9,UInt8})::Int
    bm = 0; bu = -Inf
    for m in 0:63
        u = u_of(lp, sc, m + 1)
        if u > bu; bu = u; bm = m; end
    end
    return bm
end
"the listener's response: the message only (no scene argument)"
listener_draw(ag, m::Int) = draw_lp(ensure_logP!(ag), m)
"the Obverter emission (training): with the agent's own Mulberry, r < eps -> uniform 0..63, else a draw from softmax(beta u)"
function emit_obverter!(ag, sc::NTuple{9,UInt8}, β::Float64, ε::Float64)::Int
    lp = ensure_logP!(ag)
    us = Vector{Float64}(undef, 64); bu = -Inf
    for i in 1:64; u = u_of(lp, sc, i); us[i] = u; u > bu && (bu = u); end
    mt = ag.meta
    draw!(mt) < ε && return floor(Int, draw!(mt) * 64)
    mx = bu * β; z = 0.0
    for i in 1:64; w = exp(us[i] * β - mx); us[i] = w; z += w; end
    r = draw!(mt) * z; acc = 0.0
    for m in 0:63
        acc += us[m+1]
        r <= acc && return m
    end
    return 63
end
"the post-disclosure update of the listener with (m, scene): ring write; every 4th observation one AdamW step on 16 rows"
function update_agent!(ag::NeuralAgent, m::Int, sc::NTuple{9,UInt8})
    mt = ag.meta
    mt.ring_pos = (mt.ring_pos % LRN_RING) + 1
    ag.ring_m[mt.ring_pos] = UInt8(m)
    @inbounds for i in 1:9; ag.ring_x[i, mt.ring_pos] = sc[i]; end
    mt.ring_len < LRN_RING && (mt.ring_len += 1)
    mt.obs_cnt += 1
    (mt.obs_cnt % LRN_UPD == 0) || return false
    nrec = min(LRN_UPD, Int(mt.ring_len))
    @inbounds for b in 1:LRN_BATCH
        idx = b <= nrec ? mod(Int(mt.ring_pos) - b, LRN_RING) + 1 : floor(Int, draw!(mt) * Int(mt.ring_len)) + 1
        put_msg!(ag.tok_b, b, Int(ag.ring_m[idx]))
        for i in 1:9; ag.tgt_b[i, b] = ag.ring_x[i, idx]; end
    end
    w = ag.wb; mac0 = w.macs
    TS.grad!(ag.g, ag.p, w, ag.cfg, ag.tok_b, ag.tgt_b)
    ag.ops += w.macs - mac0
    mt.step += 1
    ag.ops += TS.adamw_step!(ag.p, ag.g, ag.am, ag.av, Int(mt.step); lr = LRN_LR, wd = LRN_WD, b1 = LRN_B1, b2 = LRN_B2, eps = LRN_EPS, clip = LRN_CLIP)
    ag.dirty = true
    return true
end
function update_agent!(ag::TablAgent, m::Int, sc::NTuple{9,UInt8})
    mi = m + 1; d = TBL_DECAY; mt = ag.meta
    @inbounds for cell in 1:9
        for v in 1:4; ag.counts[v, cell, mi] = d * ag.counts[v, cell, mi] + (1.0 - d) * TBL_FLOOR; end
        ag.counts[Int(sc[cell])+1, cell, mi] += 1.0
    end
    ag.ops += 36
    mt.obs_cnt += 1; mt.step += 1
    ag.dirty = true
    return true
end

arr_bytes(a::AbstractArray) = sizeof(eltype(a)) * length(a)
function ledger(ag::NeuralAgent)
    prm = sum(arr_bytes, TS.plist(ag.p)); mom = sum(arr_bytes, TS.plist(ag.am)) + sum(arr_bytes, TS.plist(ag.av))
    ring = arr_bytes(ag.ring_m) + arr_bytes(ag.ring_x); met = length(meta_bytes(ag.meta)); pad = arr_bytes(ag.pad)
    return (params = prm, adamw = mom, ring = ring, meta = met, pad = pad, total = prm + mom + ring + met + pad)
end
function ledger(ag::TablAgent)
    cnt = arr_bytes(ag.counts); met = length(meta_bytes(ag.meta)); pad = arr_bytes(ag.pad)
    return (counts = cnt, meta = met, pad = pad, total = cnt + met + pad)
end
"every persistent byte of the agent (the ledger's content)"
function state_bytes(ag::NeuralAgent)
    io = IOBuffer()
    for P in (ag.p, ag.am, ag.av), a in TS.plist(P); write(io, htol.(vec(a))); end
    write(io, ag.ring_m); write(io, vec(ag.ring_x)); write(io, meta_bytes(ag.meta)); write(io, ag.pad)
    return take!(io)
end
function state_bytes(ag::TablAgent)
    io = IOBuffer()
    write(io, htol.(vec(ag.counts))); write(io, meta_bytes(ag.meta)); write(io, ag.pad)
    return take!(io)
end
# ==== AGENT BLOCK END ====

# ================================================================ the harness: pairs, rounds, hooks, Layer 2
# negative-control hooks (production never sets them)
const LEAK_X = Ref(false)            # NC-S5: the listener's response replaced by the undisclosed scene X_t
const YOKE_LEAK = Ref(false)         # NC-S6: the Yoked listener fed the current live message instead of m_alt
const LEDGER_OVERFLOW = Ref(false)   # NC-S7: a pad making each agent's ledger B_TOTAL + 1 bytes
const L2_LEAK = Ref(false)           # NC-S8: Layer 2 feeds its post-disclosure error back into the listener

arm_kind(arm) = arm == "TABL_PAIR" ? :TABL : arm == "ONE_PAIR" ? :ONE : :TRM
function make_pair(arm::String, s::Int; bg::Bool = false)
    check_seed(s)
    arm in ARMS || error("make_pair: unknown arm $arm")
    sfx = arm == "TRM_PAIR_ALT" ? ("A2", "B2") : ("A", "B")
    k = arm_kind(arm)
    mk(x) = k === :TABL ? make_tabl_agent(derive_u32("S94_0_RNG_" * x, s); bg = bg) :
            make_neural_agent(k === :ONE ? TS.CFG_1X1 : TS.CFG_TRM, derive_u32("S94_0_INIT_" * x, s), derive_u32("S94_0_LMR_" * x, s),
                              derive_u32("S94_0_RNG_" * x, s); bg = bg)
    A = mk(sfx[1]); B = mk(sfx[2])
    if LEDGER_OVERFLOW[]
        A.pad = zeros(UInt8, B_TOTAL + 1 - ledger(A).total); B.pad = zeros(UInt8, B_TOTAL + 1 - ledger(B).total)
    end
    return A, B, mrng(arm == "TRM_PAIR_ALT" ? TAG_ENV2 : TAG_ENV, s)
end
expected_ledger(ag) = ag isa TablAgent ? TABL_LEDGER_BYTES : NEURAL_LEDGER_BYTES
function check_ledger(ag)
    l = ledger(ag)
    (l.total <= B_TOTAL && l.total == expected_ledger(ag) && l.total == length(state_bytes(ag))) ||
        error("GS-4: ledger $(l) (expected $(expected_ledger(ag)) B, B_TOTAL $(B_TOTAL) B)")
    return l.total
end

"Layer 2 (read-only overlay): copies of the listener's P(. | m) before disclosure and the post-disclosure cell errors"
mutable struct Layer2
    pre::Vector{Float64}; err::Vector{Int}
end
Layer2() = Layer2(Float64[], Int[])
function l2_feedback!(lst, err::Int)          # NC-S8 only
    if lst isa NeuralAgent
        lst.p.b_lm[1] += 1f-3 * Float32(err + 1)
    else
        lst.counts[1, 1, 1] += 1e-3 * (err + 1)
    end
    lst.dirty = true
end
"the harness's response phase: the listener hears m_l only (X is here for the NC-S5 hook alone)"
response_phase(lst, m_l::Int, X::NTuple{9,UInt8}) = LEAK_X[] ? X : listener_draw(lst, m_l)
"the listener's side of one round: the message heard (live, or m_alt for YOKED), the scene-free draw Y_t, Layer 2, then the
post-disclosure update with (m_l, X_t)"
function lstep!(lst, m_live::Int, X::NTuple{9,UInt8}; m_alt::Int = -1, l2 = nothing)
    m_l = m_alt < 0 ? m_live : (YOKE_LEAK[] ? m_live : m_alt)
    Y = response_phase(lst, m_l, X)
    if l2 !== nothing
        lp = ensure_logP!(lst)
        for cell in 1:9, v in 1:4; push!(l2.pre, exp(lp[v, cell, m_l+1])); end
        err = count(c -> Y[c] != X[c], 1:9); push!(l2.err, err)
        L2_LEAK[] && l2_feedback!(lst, err)
    end
    update_agent!(lst, m_l, X)
    return Y
end
"T rounds of a pair (r_env draws the scene first, then the speaker's own draws); returns the emitted messages"
function simulate!(A, B, renv, T::Int; malt::Vector{UInt8} = UInt8[], l2 = nothing)
    rec = Vector{UInt8}(undef, T)
    for t in 1:T
        X = ALL_SCENES[Z_TR_IDX[floor(Int, renv() * 48)+1]]
        spk, lst = isodd(t) ? (A, B) : (B, A)
        m = emit_obverter!(spk, X, BETA, EPSILON)
        rec[t] = UInt8(m)
        lstep!(lst, m, X; m_alt = isempty(malt) ? -1 : Int(malt[t]), l2 = l2)
        t % 1000 == 0 && (check_ledger(A); check_ledger(B))
    end
    return rec
end
"TRM_PAIR_ALT(s)'s message stream regenerated (YOKED_TRM's input)"
function alt_stream(s::Int, T::Int)
    A, B, renv = make_pair("TRM_PAIR_ALT", s)
    return simulate!(A, B, renv, T)
end

# ================================================================ evaluation (learning stopped; spec §3), from the lp tables only
msg_digits(m::Int) = ((m >> 4) & 3, (m >> 2) & 3, m & 3)
function eval_dir(spk::Array{Float64,3}, lst::Array{Float64,3}, idxs::Vector{Int}; shuffle::Bool = false)
    n = length(idxs)
    ms = [emit_det(spk, ALL_SCENES[i]) for i in idxs]
    mu = shuffle ? [ms[mod(k, n)+1] for k in 1:n] : ms
    ex = 0; px = 0; ll = 0.0
    for (k, i) in enumerate(idxs)
        sc = ALL_SCENES[i]; y = draw_lp(lst, mu[k])
        ex += y == sc; px += count(c -> y[c] == sc[c], 1:9)
        ll += u_of(lst, sc, mu[k] + 1) / log(2.0)
    end
    cnt = zeros(Int, 64); for m in ms; cnt[m+1] += 1; end
    Hm = 0.0
    for c in cnt; c > 0 && (Hm -= (c / n) * log2(c / n)); end
    return (exact = ex / n, pix = px / (9n), ll = ll / n, uniq = count(>(0), cnt), Hm = Hm)
end
function eval_both(lpA, lpB, idxs; shuffle::Bool = false)
    a = eval_dir(lpA, lpB, idxs; shuffle = shuffle); b = eval_dir(lpB, lpA, idxs; shuffle = shuffle)
    return (exact = 0.5 * (a.exact + b.exact), pix = 0.5 * (a.pix + b.pix), ll = 0.5 * (a.ll + b.ll), uniq = 0.5 * (a.uniq + b.uniq), Hm = 0.5 * (a.Hm + b.Hm))
end
const SCENE_Z = Dict(ALL_SCENES[i] => ALL_Z[i] for i in 1:64)
"1-component intervention on all 64 messages x 3 digits x 3 other values (576)"
function eval_iv(lp::Array{Float64,3})
    chg = 0; val = 0; one = 0; tot = 0
    for m in 0:63
        y0 = draw_lp(lp, m); z0 = get(SCENE_Z, y0, nothing); d0 = msg_digits(m)
        for pos in 1:3, nv in 0:3
            nv == d0[pos] && continue
            d1 = pos == 1 ? (nv, d0[2], d0[3]) : pos == 2 ? (d0[1], nv, d0[3]) : (d0[1], d0[2], nv)
            y1 = draw_lp(lp, 16 * d1[1] + 4 * d1[2] + d1[3]); tot += 1
            y1 != y0 && (chg += 1)
            z1 = get(SCENE_Z, y1, nothing)
            if z1 !== nothing
                val += 1
                (z0 !== nothing && (z0[1] != z1[1]) + (z0[2] != z1[2]) + (z0[3] != z1[3]) == 1) && (one += 1)
            end
        end
    end
    tot == IV_DENOM || error("IV: $tot interventions != $(IV_DENOM)")
    return (chg = chg / tot, val = val / tot, one = one / tot)
end
function pearson(x::Vector{Float64}, y::Vector{Float64})
    n = length(x); mx = sum(x) / n; my = sum(y) / n
    sxx = 0.0; syy = 0.0; sxy = 0.0
    for i in 1:n; a = x[i] - mx; b = y[i] - my; sxx += a * a; syy += b * b; sxy += a * b; end
    (sxx == 0 || syy == 0) && return 0.0
    return sxy / sqrt(sxx * syy)
end
function eval_topsim(lp::Array{Float64,3})
    ms = [msg_digits(emit_det(lp, ALL_SCENES[i])) for i in Z_TR_IDX]; zs = [ALL_Z[i] for i in Z_TR_IDX]
    dm = Float64[]; dz = Float64[]
    for a in 1:47, b in a+1:48
        push!(dm, (ms[a][1] != ms[b][1]) + (ms[a][2] != ms[b][2]) + (ms[a][3] != ms[b][3]))
        push!(dz, (zs[a][1] != zs[b][1]) + (zs[a][2] != zs[b][2]) + (zs[a][3] != zs[b][3]))
    end
    return pearson(dm, dz)
end
const METRICS = (:t0_TR_exact, :t0_TR_pix, :t0_HO_exact, :t0_HO_pix, :TR_exact, :TR_pix, :TR_ll, :uniq, :Hm, :HO_exact, :HO_pix, :HO_ll,
                 :SH_exact, :IV_chg, :IV_val, :IV_1at, :TopSim)
function evaluate(lpA, lpB, lpA0, lpB0)
    t0tr = eval_both(lpA0, lpB0, Z_TR_IDX); t0ho = eval_both(lpA0, lpB0, Z_HO_IDX)
    tr = eval_both(lpA, lpB, Z_TR_IDX); ho = eval_both(lpA, lpB, Z_HO_IDX); sh = eval_both(lpA, lpB, Z_TR_IDX; shuffle = true)
    ia = eval_iv(lpA); ib = eval_iv(lpB)
    return (t0_TR_exact = t0tr.exact, t0_TR_pix = t0tr.pix, t0_HO_exact = t0ho.exact, t0_HO_pix = t0ho.pix,
            TR_exact = tr.exact, TR_pix = tr.pix, TR_ll = tr.ll, uniq = tr.uniq, Hm = tr.Hm,
            HO_exact = ho.exact, HO_pix = ho.pix, HO_ll = ho.ll, SH_exact = sh.exact,
            IV_chg = 0.5 * (ia.chg + ib.chg), IV_val = 0.5 * (ia.val + ib.val), IV_1at = 0.5 * (ia.one + ib.one),
            TopSim = 0.5 * (eval_topsim(lpA) + eval_topsim(lpB)))
end
"exact transmission on the 48 train scenes, 4-direction mean of two pairs (CROSS_SAME / CROSS_DIFF)"
cross4(A1, B1, A2, B2) = 0.25 * (eval_dir(A1, B2, Z_TR_IDX).exact + eval_dir(A2, B1, Z_TR_IDX).exact +
                                 eval_dir(B1, A2, Z_TR_IDX).exact + eval_dir(B2, A1, Z_TR_IDX).exact)

f64bytes(x) = reinterpret(UInt8, [htol(Float64(x))])
"one job: build the pair, t0 suite, T rounds, the stopped-learning suite; digests of the persistent state, the metrics and messages"
function run_job(s::Int, arm::String; T::Int = T_ROUNDS, bg::Bool = false, l2::Bool = false)
    t0 = time()
    A, B, renv = make_pair(arm, s; bg = bg)
    check_ledger(A); check_ledger(B)
    lpA0 = copy(ensure_logP!(A)); lpB0 = copy(ensure_logP!(B))
    malt = arm == "YOKED_TRM" ? alt_stream(s, T) : UInt8[]
    L2 = l2 ? Layer2() : nothing
    t1 = time()
    rec = simulate!(A, B, renv, T; malt = malt, l2 = L2)
    t_train = time() - t1
    la = check_ledger(A); lb = check_ledger(B)
    ops_train = A.ops + B.ops
    A.dirty = true; B.dirty = true          # the evaluation table recomputed from the final parameters (metered as ops_eval)
    lpA = copy(ensure_logP!(A)); lpB = copy(ensure_logP!(B))
    ops_eval = A.ops + B.ops - ops_train + (A isa TablAgent ? 2 * 2304 : 0)
    met = evaluate(lpA, lpB, lpA0, lpB0)
    all(isfinite, values(met)) || error("NONFINITE: job $s $arm metrics $(met)")
    st = bytes2hex(sha256(vcat(state_bytes(A), state_bytes(B))))
    io = IOBuffer()
    for k in METRICS; write(io, f64bytes(met[k])); end
    write(io, htol.(vec(lpA))); write(io, htol.(vec(lpB)))
    ev = bytes2hex(sha256(take!(io)))
    return (seed = s, arm = arm, T = T, bg = bg, met = met, lpA = lpA, lpB = lpB, lpA0 = lpA0, lpB0 = lpB0,
            state_sha = st, eval_sha = ev, m_sha = bytes2hex(sha256(rec)), malt_sha = isempty(malt) ? "" : bytes2hex(sha256(malt)),
            m_head = rec[1:min(7, T)], ledgerA = la, ledgerB = lb, ops_train = ops_train, ops_eval = ops_eval,
            l2n = L2 === nothing ? 0 : length(L2.err), t_total = time() - t0, t_train = t_train)
end
dig_line(r) = "$(r.seed) $(r.arm) $(r.state_sha) $(r.eval_sha) $(r.m_sha)"
same_job(x, y) = x.state_sha == y.state_sha && x.eval_sha == y.eval_sha && x.m_sha == y.m_sha && x.malt_sha == y.malt_sha &&
                 x.ops_train == y.ops_train && x.ops_eval == y.ops_eval

"dynamic queue over the threads; each entry (true, result) or (false, message)"
function tmap_try(f, jobs)
    n = length(jobs); out = Vector{Any}(undef, n); nxt = Threads.Atomic{Int}(1)
    @sync for _ in 1:min(Threads.nthreads(), n)
        Threads.@spawn while true
            i = Threads.atomic_add!(nxt, 1); i > n && break
            out[i] = try
                (true, f(jobs[i]))
            catch e
                (false, emsg(e))
            end
        end
    end
    return out
end

# ================================================================ frozen check (spec header; predictions.toml mirrored)
getk(t, path) = foldl((d, k) -> d[String(k)], split(path, '.'); init = t)
const MIRROR_CONST = Dict{String,Any}(
    "S" => S_, "V" => V_, "C" => C_, "H" => H_, "NH" => NH_, "HD" => HD_, "IM" => IM_, "NL" => NL_, "RMS_EPS" => TS.RMS_EPS,
    "ROPE_BASE" => TS.ROPE_BASE, "N_PARAMS" => N_PARAMS, "B_TOTAL" => B_TOTAL, "NEURAL_LEDGER_BYTES" => NEURAL_LEDGER_BYTES,
    "TABL_LEDGER_BYTES" => TABL_LEDGER_BYTES, "META_BYTES" => META_BYTES, "RING" => RING, "RING_EX_BYTES" => RING_EX_BYTES,
    "BATCH" => BATCH, "UPD_EVERY" => UPD_EVERY, "T_ROUNDS" => T_ROUNDS, "BETA" => BETA, "EPSILON" => EPSILON,
    "ADAMW_LR" => ADAMW_LR, "ADAMW_WD" => ADAMW_WD, "ADAMW_B1" => ADAMW_B1, "ADAMW_B2" => ADAMW_B2, "ADAMW_EPS" => ADAMW_EPS,
    "GRAD_CLIP" => GRAD_CLIP, "TABL_INIT" => TABL_INIT, "TABL_DECAY" => TABL_DECAY, "TABL_FLOOR" => TABL_FLOOR,
    "REQUIRED_THREADS" => REQUIRED_THREADS, "BLAS_THREADS" => BLAS_THREADS,
    "TRM_CFG" => [TS.CFG_TRM.Hc, TS.CFG_TRM.Lc, TS.CFG_TRM.hmax], "ONE_CFG" => [TS.CFG_1X1.Hc, TS.CFG_1X1.Lc, TS.CFG_1X1.hmax],
    "IV_DENOM" => IV_DENOM, "GS2_EPS" => GS2_EPS, "GS4_L2_ROUNDS" => GS4_L2_ROUNDS, "GS6_SHORT_ROUNDS" => GS6_SHORT_ROUNDS)
const MIRROR_FIELDS = Dict{String,Any}(
    "meta.experiment" => "S94-0", "meta.branch" => "AUE-1st", "meta.spec_path" => SPEC_PATH, "meta.spec_rev" => "r2",
    "meta.phenomenal_claim" => "not_certified", "meta.space" => "C1_3x3_3band_64_injective",
    "meta.protocol" => "pure_alternating_obverter_post_disclosure_zero_reward",
    "seeds.eval_start" => first(EVAL_SEEDS), "seeds.eval_end" => last(EVAL_SEEDS), "seeds.eval_count" => length(EVAL_SEEDS),
    "seeds.test_start" => first(TEST_SEEDS), "seeds.test_end" => last(TEST_SEEDS), "seeds.det_rep_seeds" => DET_SEEDS,
    "seeds.det_cross_support_trm_seeds" => DET_CROSS_SUPPORT, "seeds.gs5_seed" => GS5_SEED, "seeds.gs6_seeds" => GS6_SEEDS,
    "seeds.disclosed_dev_touched" => DEV_TOUCHED, "seeds.forbidden_main_seq_a.start" => 1600, "seeds.forbidden_main_seq_a.end" => 1617,
    "seeds.forbidden_main_seq_b.start" => 2860, "seeds.forbidden_main_seq_b.end" => 2899,
    "tiebreak.emit" => "strict_gt_lowest_m", "tiebreak.draw" => "strict_gt_lowest_v",
    "gs5_init.neural_b_lm" => Float64.(GS5_B_LM_SPEC), "gs5_init.neural_lm_sigma" => GS5_LM_SIGMA, "gs5_init.tabl_bg_count" => GS5_TABL_BG,
    "gs5_init.tabl_fg_count" => GS5_TABL_FG, "gs5_init.require_all_64_zero_draw_at_t0" => true,
    "unchanged_refs.jsmath_path" => UNCHANGED[1][1], "unchanged_refs.jsmath_sha256" => UNCHANGED[1][2],
    "unchanged_refs.trmc0_path" => UNCHANGED[2][1], "unchanged_refs.trmc0_sha256" => UNCHANGED[2][2],
    "gates.nc_ids" => NC_IDS, "predictions.E0.expected" => "HIT", "predictions.E1.expected" => "HIT", "predictions.E2.expected" => "HIT",
    "predictions.E3.expected" => "NO_PREDICTION_INDEPENDENT_GATE", "gate_order.key" => GATE_KEY, "gate_order.precedence" => GATE_PRECEDENCE,
    "gate_order.values" => GATE_VALUES)
"the TOML tables whose every key must be mirrored (no key of the file left unchecked)"
function mirror_check(t)
    bad = String[]
    c = t["constants"]
    Set(keys(c)) == Set(keys(MIRROR_CONST)) || push!(bad, "constants keys $(symdiff(Set(keys(c)), Set(keys(MIRROR_CONST))))")
    for (k, v) in MIRROR_CONST; (haskey(c, k) && c[k] == v) || push!(bad, "constants.$k = $(get(c, k, nothing)) != $v"); end
    for (k, v) in MIRROR_FIELDS
        x = try; getk(t, k); catch; nothing; end
        x == v || push!(bad, "$k = $(repr(x)) != $(repr(v))")
    end
    seen = String[]
    for (tbl, skip) in (("gates", ("nc_ids",)), ("predictions.E1", ("description", "expected")), ("predictions.E2", ("description", "expected")),
                        ("predictions.E3", ("description", "expected")))
        for (k, v) in getk(t, tbl)
            k in skip && continue
            nm = "$tbl.$k"; push!(seen, nm)
            haskey(THR, nm) || (push!(bad, "threshold $nm not mirrored"); continue)
            (v isa AbstractDict && get(v, "op", nothing) == THR[nm][1] && get(v, "value", nothing) == THR[nm][2]) ||
                push!(bad, "threshold $nm = $(v) != $(THR[nm])")
        end
    end
    Set(seen) == Set(keys(THR)) || push!(bad, "THR keys not in the file: $(setdiff(Set(keys(THR)), Set(seen)))")
    for tbl in ("meta", "seeds", "tiebreak", "gs5_init", "unchanged_refs", "gate_order")
        want = Set(String(split(k, '.')[2]) for k in keys(MIRROR_FIELDS) if startswith(k, tbl * "."))
        Set(keys(t[tbl])) == want || push!(bad, "$tbl keys $(symdiff(Set(keys(t[tbl])), want))")
    end
    Set(keys(t)) == Set(["meta", "seeds", "constants", "tiebreak", "gs5_init", "unchanged_refs", "gates", "predictions", "gate_order"]) ||
        push!(bad, "top-level tables $(sort(collect(keys(t))))")
    Set(keys(t["predictions"])) == Set(["E0", "E1", "E2", "E3"]) || push!(bad, "prediction ids $(sort(collect(keys(t["predictions"]))))")
    return bad
end
function frozen94(; read_lines = read_lines_lab, read_text = read_text_lab, sha = filesha)
    ls = clean_lines(read_lines(FREEZE))
    length(ls) == 2 || error("FROZEN: $(FREEZE) has $(length(ls)) lines (exactly 2 expected)")
    rec = Set{Tuple{String,String}}()
    for l in ls
        x = split(l)
        (length(x) == 2 && occursin(r"^[0-9a-f]{64}$", x[1])) || error("FROZEN: $(FREEZE) malformed line $(repr(l))")
        push!(rec, (String(x[2]), String(x[1])))
    end
    rec == Set(FROZEN) || error("FROZEN: $(FREEZE) entries $(rec) != $(FROZEN)")
    for (p, h) in FROZEN
        (x = sha(p)) == h || error("FROZEN: SHA-256 of $p is $x, frozen $h")
    end
    bad = mirror_check(TOML.parse(read_text(PRED_PATH)))
    isempty(bad) || error("FROZEN: predictions.toml differs from the constants of this script: $(first(bad, 5))")
    return true
end
function unchanged_check(; sha = filesha)
    for (p, h) in UNCHANGED
        (x = sha(p)) == h || error("UNCHANGED: SHA-256 of $p is $x, expected $h")
    end
    return true
end

# ================================================================ GS-1 (C1)
hamming(a, b) = count(i -> a[i] != b[i], eachindex(a))
function gate_gs1()
    pats = collect(ROW_P)
    chk(length(Set(pats)) == 4, "GS-1: ROW_P patterns not all distinct")
    chk(all(p -> length(Set(p)) == 3, pats), "GS-1: a ROW_P pattern with repeated cells")
    dmin = minimum(hamming(pats[i], pats[j]) for i in 1:4 for j in i+1:4)
    chk(dmin == 1 && hamming(ROW_P[1], ROW_P[4]) == 1, "GS-1: minimum Hamming distance $dmin (1 expected, ROW_P[0] vs ROW_P[3])")
    chk(length(ALL_Z) == 64 && ALL_Z[1] == (0, 0, 0) && ALL_Z[64] == (3, 3, 3) && issorted(ALL_Z), "GS-1: ALL_Z order")
    chk(length(Set(ALL_SCENES)) == 64, "GS-1: X(z) not injective ($(length(Set(ALL_SCENES)))/64)")
    chk(all(i -> ALL_SCENES[i] == (ROW_P[ALL_Z[i][1]+1]..., ROW_P[ALL_Z[i][2]+1]..., ROW_P[ALL_Z[i][3]+1]...), 1:64), "GS-1: X(z) rows")
    chk(length(Z_TR_IDX) == 48 && length(Z_HO_IDX) == 16 && issorted(Z_TR_IDX) && issorted(Z_HO_IDX) && isempty(intersect(Z_TR_IDX, Z_HO_IDX)),
        "GS-1: split $(length(Z_TR_IDX))/$(length(Z_HO_IDX))")
    uni = all(count(i -> ALL_Z[i][d] == v, Z_TR_IDX) == 12 && count(i -> ALL_Z[i][d] == v, Z_HO_IDX) == 4 for d in 1:3, v in 0:3)
    chk(uni, "GS-1: single-attribute balance (12 train / 4 held out)")
    pr = all(count(i -> ALL_Z[i][d1] == v1 && ALL_Z[i][d2] == v2, Z_TR_IDX) == 3 && count(i -> ALL_Z[i][d1] == v1 && ALL_Z[i][d2] == v2, Z_HO_IDX) == 1
             for (d1, d2) in ((1, 2), (2, 3), (1, 3)), v1 in 0:3, v2 in 0:3)
    chk(pr, "GS-1: attribute-pair balance (3 train / 1 held out)")
    return (patterns = 4, min_hamming = dmin, injective = "64/64", split = "48/16", single = "12/4", pairs = "3/1")
end

# ================================================================ GS-2 (backward vs Float64 central difference)
const G2_LAST = Ref(0.0)
function g2_setup(cfg::TS.Cfg; s = GS5_SEED, B = 4)
    p32 = TS.init_body!(TS.Params{Float32}(), mrng("S94_0_INIT_A", s))
    r = mrng("S94_0_GS2", s)
    TS.init_head!(p32, r, 1 / sqrt(TS.H), Float32.(TS.tnorm(r, TS.C, 0.5)))
    tok = zeros(UInt8, TS.S, B); tgt = zeros(UInt8, 9, B)
    for b in 1:B
        put_msg!(tok, b, floor(Int, r() * 64))
        sc = ALL_SCENES[Z_TR_IDX[floor(Int, r() * 48)+1]]
        for c in 1:9; tgt[c, b] = sc[c]; end
    end
    return TS.convert_params(Float64, p32), tok, tgt
end
"per array: ||num - bwd||_2 / max(||num||_2, ||bwd||_2); elements split over the threads (each with its own parameter copy)"
function g2_check(cfg::TS.Cfg; stop = Inf)
    p, tok, tgt = g2_setup(cfg); B = size(tok, 2)
    w = TS.Work{Float64}(B, cfg.Lc + 1); g = TS.Params{Float64}()
    TS.grad!(g, p, w, cfg, tok, tgt)
    eps = GS2_EPS; worst = 0.0; per = Dict{String,Float64}()
    nt = Threads.nthreads()
    ps = [TS.copy_params(p) for _ in 1:nt]; ws = [TS.Work{Float64}(B, 0) for _ in 1:nt]
    for (i, nm) in enumerate(TS.PNAMES)
        ga = TS.plist(g)[i]; n = length(ga)
        num = zeros(Float64, n); nxt = Threads.Atomic{Int}(1); CH = 32
        @sync for k in 1:min(nt, cld(n, CH))
            Threads.@spawn begin
                th = TS.plist(ps[k])[i]; wk = ws[k]
                while true
                    j0 = Threads.atomic_add!(nxt, CH); j0 > n && break
                    for j in j0:min(n, j0 + CH - 1)
                        old = th[j]
                        th[j] = old + eps; lp = TS.loss_full(ps[k], wk, cfg, tok, tgt)
                        th[j] = old - eps; lm = TS.loss_full(ps[k], wk, cfg, tok, tgt)
                        th[j] = old
                        num[j] = (lp - lm) / (2eps)
                    end
                end
            end
        end
        a = vec(Float64.(ga)); d = max(norm(num), norm(a))
        rel = d == 0 ? 0.0 : norm(num .- a) / d
        per[nm] = rel; worst = max(worst, rel)
        worst > stop && break
    end
    zero_groups = [nm for (i, nm) in enumerate(TS.PNAMES) if all(iszero, TS.plist(g)[i])]
    G2_LAST[] = worst
    return (worst = worst, per = per, zero_groups = zero_groups)
end
"GS-2 on one configuration; corrupt = true sets MUT[] = :sign (NC-S4)"
function gs2_one(cfg::TS.Cfg; corrupt::Bool = false)
    corrupt && (TS.MUT[] = :sign)
    try
        r = g2_check(cfg; stop = corrupt ? thrv("gates.gs2_mut_min_rel_l2") : Inf)
        passes("gates.gs2_max_rel_l2", r.worst) || error("GS-2: backward vs Float64 central difference rel_l2 $(r.worst) not $(thr_str("gates.gs2_max_rel_l2")) ($(r.per))")
        isempty(r.zero_groups) || error("GS-2: arrays with an all-zero gradient $(r.zero_groups)")
        return r
    finally
        TS.MUT[] = :none
    end
end
function gate_gs2()
    out = Dict{String,Any}()
    for (nm, cfg) in (("CFG_TRM", TS.CFG_TRM), ("CFG_1X1", TS.CFG_1X1))
        r = gs2_one(cfg)
        chk(length(r.per) == 13, "GS-2: $(length(r.per)) arrays checked")
        rejected = try; gs2_one(cfg; corrupt = true); false; catch e; startswith(emsg(e), "GS-2:"); end
        chk(rejected && passes("gates.gs2_mut_min_rel_l2", G2_LAST[]), "GS-2: $nm MUT = :sign rel_l2 $(G2_LAST[]) not $(thr_str("gates.gs2_mut_min_rel_l2"))")
        out[nm] = (arrays = length(r.per), worst_rel_l2 = r.worst, b_lm_rel_l2 = r.per["b_lm"], mut_sign_rel_l2 = G2_LAST[])
    end
    return out
end

# ================================================================ GS-3 (X_t blocked before the response; Yoked independence)
"GS-3a: the response has no scene input (static), and for every message the response is bit-identical under two different X_t and
leaves the persistent state unchanged"
function gate_gs3a(; s = GS5_SEED, T = 200)
    for mt in methods(listener_draw)
        any(x -> x <: Tuple || x <: AbstractArray, mt.sig.parameters[2:end]) && error("GS-3a: listener_draw takes a scene: $(mt.sig)")
    end
    nchk = 0
    for arm in ("TRM_PAIR", "TABL_PAIR")
        A, B, renv = make_pair(arm, s); simulate!(A, B, renv, T)
        for lst in (A, B)
            st0 = state_bytes(lst)
            for m in 0:63, (i, j) in ((1, 2), (5, 40), (17, 33))
                X1 = ALL_SCENES[Z_TR_IDX[i]]; X2 = ALL_SCENES[Z_TR_IDX[j]]
                y1 = response_phase(lst, m, X1); y2 = response_phase(lst, m, X2)
                y1 == y2 || error("GS-3a: $arm response to m = $m depends on the undisclosed X_t ($y1 vs $y2)")
                nchk += 1
            end
            state_bytes(lst) == st0 || error("GS-3a: $arm the response changed the persistent state")
        end
    end
    return (checks = nchk,)
end
"GS-3b: under m_alt, replacing the live message leaves the listener's updates bit-identical; YOKED's speakers match TRM_PAIR before
the first update and its m_alt equals the regenerated TRM_PAIR_ALT stream"
function gate_gs3b(; s = GS5_SEED, T = 200)
    A, B, renv = make_pair("TRM_PAIR", s); simulate!(A, B, renv, 40)
    r = mrng("S94_0_GS3B", s)
    for lst in (A, B)
        c1 = deepcopy(lst); c2 = deepcopy(lst)
        for k in 1:8
            X = ALL_SCENES[Z_TR_IDX[floor(Int, r() * 48)+1]]; ma = floor(Int, r() * 64)
            m1 = floor(Int, r() * 64); m2 = mod(m1 + 1 + floor(Int, r() * 63), 64)
            y1 = lstep!(c1, m1, X; m_alt = ma); y2 = lstep!(c2, m2, X; m_alt = ma)
            y1 == y2 || error("GS-3b: Yoked response depends on the current live message (step $k)")
        end
        state_bytes(c1) == state_bytes(c2) || error("GS-3b: Yoked listener update depends on the current live message")
        c1.meta.step >= 2 || error("GS-3b: no update reached")
    end
    ry = run_job(s, "YOKED_TRM"; T = T); rt = run_job(s, "TRM_PAIR"; T = T); ra = run_job(s, "TRM_PAIR_ALT"; T = T)
    ry.m_head == rt.m_head || error("GS-3b: YOKED speakers' first 7 messages $(ry.m_head) != TRM_PAIR $(rt.m_head)")
    ry.malt_sha == ra.m_sha || error("GS-3b: YOKED m_alt SHA $(ry.malt_sha) != TRM_PAIR_ALT m SHA $(ra.m_sha)")
    return (yoked_m_head = Int.(ry.m_head), malt_sha = ry.malt_sha[1:16])
end
gate_gs3() = (a = gate_gs3a(), b = gate_gs3b())

# ================================================================ GS-4 (ledger, static audit, disjoint storage, scratch, Layer 2)
const AGENT_BEGIN = "# ==== AGENT BLOCK BEGIN ===="
const AGENT_END = "# ==== AGENT BLOCK END ===="
const FORBIDDEN = r"\b(ALL_Z|ALL_SCENES|Z_TR_IDX|Z_HO_IDX|ROW_P|render_c1|SCENE_Z|TAG_ENV2?|renv|r_env|make_pair|simulate|alt_stream|malt|m_alt|lstep|response_phase|LEAK_X|YOKE_LEAK|LEDGER_OVERFLOW|L2_LEAK|Layer2|l2_feedback|EVAL_SEEDS|TEST_SEEDS|EVAL_ALLOWED|partner)\b|S94_0_ENV|(^|;)\s*global\s"
function agent_block(txt::AbstractString)
    ls = split(txt, '\n')
    ib = findall(l -> l == AGENT_BEGIN, ls); ie = findall(l -> l == AGENT_END, ls)
    (length(ib) == 1 && length(ie) == 1 && ib[1] < ie[1]) || error("GS-4: agent block markers $(length(ib)) / $(length(ie))")
    return ls[ib[1]+1:ie[1]-1]
end
function static_audit(txt::AbstractString)
    bl = agent_block(txt)
    hits = [(i, strip(l)) for (i, l) in enumerate(bl) if occursin(FORBIDDEN, l)]
    isempty(hits) || error("GS-4: AGENT BLOCK audit: $(length(hits)) reference(s) to the environment / partner / hooks: $(first(hits, 3))")
    return length(bl)
end
"every memory range reachable from x (arrays: data buffer; mutable structs: the object), recursively"
function mem_ranges!(acc::Vector{Tuple{UInt,UInt,String}}, x, path::String, seen::Set{UInt})
    if x isa Array
        id = objectid(x); id in seen && return; push!(seen, id)
        if isbitstype(eltype(x))
            sizeof(x) > 0 && push!(acc, (UInt(pointer(x)), UInt(pointer(x)) + UInt(sizeof(x)), path))
        else
            for (i, y) in enumerate(x); mem_ranges!(acc, y, "$path[$i]", seen); end
        end
    elseif ismutable(x) && !(x isa Module) && !(x isa DataType) && !(x isa String) && !(x isa Symbol)
        id = objectid(x); id in seen && return; push!(seen, id)
        sizeof(x) > 0 && push!(acc, (UInt(pointer_from_objref(x)), UInt(pointer_from_objref(x)) + UInt(sizeof(x)), path))
        for f in fieldnames(typeof(x)); isdefined(x, f) && mem_ranges!(acc, getfield(x, f), "$path.$f", seen); end
    elseif x isa Tuple || (isstructtype(typeof(x)) && !isbits(x))
        for f in fieldnames(typeof(x)); mem_ranges!(acc, getfield(x, f), "$path.$f", seen); end
    end
    return acc
end
function disjoint_storage(A, B)
    ra = mem_ranges!(Tuple{UInt,UInt,String}[], A, "A", Set{UInt}()); rb = mem_ranges!(Tuple{UInt,UInt,String}[], B, "B", Set{UInt}())
    for a in ra, b in rb
        (a[1] < b[2] && b[1] < a[2]) && error("GS-4: disjoint_storage: $(a[3]) overlaps $(b[3])")
    end
    return (length(ra), length(rb))
end
function gate_gs4(; s = GS5_SEED)
    # the ledger of every arm against the spec's exact totals
    led = Dict{String,Int}()
    for arm in ARMS
        A, B, _ = make_pair(arm, s)
        for ag in (A, B)
            check_ledger(ag); l = ledger(ag)
            if ag isa NeuralAgent
                chk(TS.nparams(ag.p) == N_PARAMS && l.params == 4N_PARAMS && l.adamw == 8N_PARAMS && l.ring == RING * RING_EX_BYTES &&
                    l.meta == META_BYTES && l.pad == 0, "GS-4: ledger components $arm $(l)")
            else
                chk(l.counts == 4 * 9 * 64 * 8 && l.meta == META_BYTES && l.pad == 0, "GS-4: ledger components $arm $(l)")
            end
        end
        led[arm] = ledger(A).total
    end
    chk(sizeof(Meta) == META_BYTES && fieldcount(Meta) == 6 && fieldtypes(Meta) == (Int64, UInt64, Int64, Int64, Int64, NTuple{3,Int64}) &&
        length(meta_bytes(Meta(0x00000001))) == META_BYTES, "GS-4: Meta layout $(sizeof(Meta)) B, $(fieldtypes(Meta))")
    nlines = static_audit(read_text_lab(SCRIPTS[1]))
    chk((LRN_LR, LRN_WD, LRN_B1, LRN_B2, LRN_EPS, LRN_CLIP, LRN_RING, LRN_BATCH, LRN_UPD, TBL_INIT, TBL_DECAY, TBL_FLOOR) ==
        (ADAMW_LR, ADAMW_WD, ADAMW_B1, ADAMW_B2, ADAMW_EPS, GRAD_CLIP, RING, BATCH, UPD_EVERY, TABL_INIT, TABL_DECAY, TABL_FLOOR) &&
        (TS.S, TS.V, TS.C, TS.H, TS.NH, TS.HD, TS.IM, TS.NL) == (S_, V_, C_, H_, NH_, HD_, IM_, NL_), "GS-4: agent-block constants differ from the frozen constants")
    # runtime storage disjointness and scratch NaN invariance on trained pairs
    nr = Dict{String,Any}()
    for arm in ("TRM_PAIR", "ONE_PAIR", "TABL_PAIR")
        A, B, renv = make_pair(arm, s); simulate!(A, B, renv, 40)
        nr[arm] = disjoint_storage(A, B)
        if A isa NeuralAgent
            for ag in (A, B)
                ensure_logP!(ag); l1 = copy(ag.lp)
                TS.poison!(ag.w64); ag.dirty = true; ensure_logP!(ag)
                chk(ag.lp == l1, "GS-4: $arm inference depends on the scratch buffers")
                g1 = TS.Params{Float32}(); g2 = TS.Params{Float32}(); wb2 = deepcopy(ag.wb)
                TS.grad!(g1, ag.p, ag.wb, ag.cfg, ag.tok_b, ag.tgt_b)
                TS.poison!(wb2); TS.grad!(g2, ag.p, wb2, ag.cfg, ag.tok_b, ag.tgt_b)
                chk(all(i -> TS.plist(g1)[i] == TS.plist(g2)[i], 1:13), "GS-4: $arm gradient depends on the scratch buffers")
            end
        end
    end
    # Layer 2 ON / OFF on 200 rounds: the persistent state and every evaluation value bit-identical
    l2 = Dict{String,Int}()
    for arm in ARMS
        off = run_job(s, arm; T = GS4_L2_ROUNDS, l2 = false); on = run_job(s, arm; T = GS4_L2_ROUNDS, l2 = true)
        chk(on.l2n == GS4_L2_ROUNDS, "GS-4: Layer 2 recorded $(on.l2n) rounds")
        chk(same_job(on, off), "GS-4: Layer 2 ON/OFF $arm persistent state or evaluation differs (state $(off.state_sha[1:12]) vs $(on.state_sha[1:12]))")
        l2[arm] = on.l2n
    end
    return (ledger = led, agent_block_lines = nlines, disjoint_ranges = nr, layer2_rounds = l2)
end

# ================================================================ GS-5 (escape from the absorbing background state)
const GS5_LAST = Ref{Any}(nothing)     # the last GS-5 results (kept for the report and the timing estimate when the gate fails)
function gate_gs5(; s = GS5_SEED, T = T_ROUNDS)
    for arm in ("TRM_PAIR", "ONE_PAIR", "TABL_PAIR")
        A, B, _ = make_pair(arm, s; bg = true)
        for (nm, ag) in (("A", A), ("B", B)), m in 0:63
            listener_draw(ag, m) == ZERO9 || error("GS-5: $arm $nm at t = 0 draws $(listener_draw(ag, m)) for m = $m (all-zero required)")
        end
        if A isa NeuralAgent
            chk(A.p.b_lm == GS5_B_LM && B.p.b_lm == GS5_B_LM, "GS-5: b_lm $(A.p.b_lm)")
        end
    end
    jobs = ["TRM_PAIR", "ONE_PAIR", "TABL_PAIR"]
    res = tmap_try(a -> run_job(s, a; T = T, bg = true), jobs)
    bad = [jobs[i] * ": " * res[i][2] for i in eachindex(res) if !res[i][1]]
    isempty(bad) || error("GS-5: jobs failed $(bad)")
    R = Dict(jobs[i] => res[i][2] for i in eachindex(jobs))
    GS5_LAST[] = R
    fails = String[]
    for a in ("TRM_PAIR", "ONE_PAIR")
        m = R[a].met
        for (k, nm) in ((:TR_exact, "gates.gs5_neural_tr_exact"), (:TR_pix, "gates.gs5_neural_tr_pix"), (:IV_chg, "gates.gs5_neural_iv_chg"), (:uniq, "gates.gs5_neural_uniq"))
            passes(nm, m[k]) || push!(fails, "$a $k = $(m[k]) not $(thr_str(nm))")
        end
    end
    m = R["TABL_PAIR"].met
    for (k, nm) in ((:TR_pix, "gates.gs5_tabl_tr_pix"), (:IV_chg, "gates.gs5_tabl_iv_chg"))
        passes(nm, m[k]) || push!(fails, "TABL_PAIR $k = $(m[k]) not $(thr_str(nm))")
    end
    isempty(fails) || error("GS-5: escape thresholds missed: $(join(fails, "; ")) :: $(gs5_line(R))")
    return (results = R, line = gs5_line(R))
end
gs5_line(R) = join([@sprintf("%s TR_exact %.3f TR_pix %.3f IV_chg %.3f uniq %.1f HO_exact %.3f (t0 TR_exact %.3f, %.1f s)", a, R[a].met.TR_exact,
                             R[a].met.TR_pix, R[a].met.IV_chg, R[a].met.uniq, R[a].met.HO_exact, R[a].met.t0_TR_exact, R[a].t_total)
                    for a in ("TRM_PAIR", "ONE_PAIR", "TABL_PAIR")], "; ")

# ================================================================ GS-6 (determinism, -t 12, BLAS = 1, smoke.fingerprint)
gs6_jobs() = [(s, a) for s in GS6_SEEDS for a in ARMS]
function gate_gs6()
    Threads.nthreads() == REQUIRED_THREADS || error("GS-6: needs julia -t $(REQUIRED_THREADS) (nthreads = $(Threads.nthreads()))")
    (seen = blas_threads_seen(); all(==(BLAS_THREADS), seen)) || error("GS-6: BLAS threads after a GEMM $(seen) != $(BLAS_THREADS) (main + every thread)")
    jobs = gs6_jobs(); T = GS6_SHORT_ROUNDS
    ta = time(); asc = [run_job(j[1], j[2]; T = T) for j in jobs]; t_asc = time() - ta
    td = time(); desc = reverse([run_job(j[1], j[2]; T = T) for j in reverse(jobs)]); t_desc = time() - td
    tp = time(); par = tmap_try(j -> run_job(j[1], j[2]; T = T), jobs); t_par = time() - tp
    (seen = blas_threads_seen(); all(==(BLAS_THREADS), seen)) || error("GS-6: BLAS threads after the jobs $(seen) != $(BLAS_THREADS)")
    bad = [jobs[i] for i in eachindex(par) if !par[i][1]]
    chk(isempty(bad), "GS-6: parallel jobs failed: $(bad) $([p[2] for p in par if !p[1]])")
    pr = [p[2] for p in par]
    for i in eachindex(jobs)
        (same_job(asc[i], desc[i]) && same_job(asc[i], pr[i])) || error("GS-6: $(jobs[i]) ascending / descending / parallel digests differ")
    end
    return (results = asc, jobs = length(jobs), nthreads = Threads.nthreads(), wall_asc = t_asc, wall_desc = t_desc, wall_par = t_par,
            per_job = Dict("$(r.seed) $(r.arm)" => r.t_total for r in asc))
end
const FP_KEYS = ["s94_0_run_sha256", "neg_controls_sha256", "jsmath_sha256", "trmc0_sha256", "project_toml_sha256", "manifest_toml_sha256",
                 "freeze_sha256", "julia_version", "nthreads", "blas_threads", "cpu_name", "julia_cpu_target_env", "jl_cpu_target",
                 "opt_level", "check_bounds", "fast_math"]
function env_fingerprint(; sha = filesha)
    o = Base.JLOptions()
    jct = o.cpu_target == C_NULL ? "" : unsafe_string(o.cpu_target)
    return [
        "s94_0_run_sha256" => sha(SCRIPTS[1]), "neg_controls_sha256" => sha(SCRIPTS[2]),
        "jsmath_sha256" => sha(UNCHANGED[1][1]), "trmc0_sha256" => sha(UNCHANGED[2][1]),
        "project_toml_sha256" => sha("Project.toml"), "manifest_toml_sha256" => sha("Manifest.toml"), "freeze_sha256" => sha(FREEZE),
        "julia_version" => string(VERSION), "nthreads" => string(Threads.nthreads()), "blas_threads" => string(BLAS.get_num_threads()),
        "cpu_name" => Sys.CPU_NAME, "julia_cpu_target_env" => get(ENV, "JULIA_CPU_TARGET", "(unset)"), "jl_cpu_target" => jct,
        "opt_level" => string(o.opt_level), "check_bounds" => string(o.check_bounds), "fast_math" => string(o.fast_math)]
end
fingerprint_text(fp, smoke_sha) = join(["$k: $v" for (k, v) in fp], "\n") * "\nsmoke_out_sha256: $smoke_sha\n"
function parse_fp(txt::AbstractString)
    d = Dict{String,String}()
    for l in split(txt, '\n')
        isempty(strip(l)) && continue
        i = findfirst(": ", l); i === nothing && return nothing
        k = String(l[1:first(i)-1]); haskey(d, k) && return nothing
        d[k] = String(l[last(i)+1:end])
    end
    return d
end
"GS-6 reuse: both files present, every fingerprint field equal to the current environment, sha256(smoke.out) recorded, smoke: PASS"
function can_reuse_gs6(; smoke_path = SMOKE_PATH, fp_path = FP_PATH, fp_now = env_fingerprint())
    try
        (isfile(smoke_path) && isfile(fp_path)) || return (ok = false, why = "smoke.out / smoke.fingerprint missing")
        sm = read(smoke_path); d = parse_fp(read(fp_path, String))
        d === nothing && return (ok = false, why = "smoke.fingerprint malformed")
        Set(keys(d)) == Set(vcat(FP_KEYS, ["smoke_out_sha256"])) || return (ok = false, why = "fingerprint keys differ")
        for (k, v) in fp_now
            d[k] == v || return (ok = false, why = "fingerprint field $k differs ($(d[k]) vs $v)")
        end
        d["smoke_out_sha256"] == bytes2hex(sha256(sm)) || return (ok = false, why = "smoke_out_sha256 != sha256(smoke.out)")
        any(l -> startswith(l, "smoke: PASS"), split(String(sm), '\n')) || return (ok = false, why = "smoke.out lacks smoke: PASS")
        return (ok = true, why = "fingerprint matches; smoke.out SHA-256 and smoke: PASS confirmed")
    catch e
        return (ok = false, why = "reuse check error: $(first(emsg(e), 200))")
    end
end

# ================================================================ NC log status
function nc_log_status(ls::Vector{String}; want_sha::String)
    ls = clean_lines(ls)
    acc = nc_accepted(ls; want_sha = want_sha)
    isempty(acc) || return (status = :STOP_REDESIGN, msg = "unexpected acceptance confirmed: $(acc)")
    isempty(ls) && return (status = :INVALID, msg = "empty log")
    ls[1] == want_sha || return (status = :INVALID, msg = "line 1 $(repr(first(ls[1], 90))) != current $(repr(want_sha))")
    sh = [l for l in ls if startswith(l, "script_sha256")]
    length(sh) == 1 || return (status = :INVALID, msg = "$(length(sh)) script_sha256 lines (exactly 1 required)")
    rest = [l for l in ls[2:end] if !isempty(l)]
    nsum = count(l -> startswith(l, "summary:"), rest)
    nsum <= 1 || return (status = :INVALID, msg = "$nsum summary lines")
    nl = [l for l in rest if !startswith(l, "summary:")]
    ps = [nc_parse(l) for l in nl]
    any(p -> p === nothing, ps) && return (status = :INVALID, msg = "a malformed line: $(repr(first(nl[findfirst(p -> p === nothing, ps)], 80)))")
    ids = [p[1] for p in ps]
    unknown = setdiff(ids, NC_IDS)
    isempty(unknown) || return (status = :INVALID, msg = "unknown NC ids $(unknown)")
    dup = [i for i in unique(ids) if count(==(i), ids) > 1]
    isempty(dup) || return (status = :INVALID, msg = "duplicate NC ids $(dup) ($(length(ids)) NC lines)")
    miss = setdiff(NC_IDS, ids)
    isempty(miss) || return (status = :INVALID, msg = "missing NC ids $(miss)")
    bad = [p[1] for p in ps if p[2] != "REJECTED_AS_EXPECTED"]
    isempty(bad) || return (status = :INVALID, msg = "NC ids not REJECTED_AS_EXPECTED: $(bad)")
    return (status = :OK, msg = "line 1 script_sha256 current; NC-S1..NC-S11 exactly once each, REJECTED_AS_EXPECTED")
end
nc_file_status() = try
    nc_log_status(readlines(NC_PATH); want_sha = script_sha_line())
catch e
    (status = :INVALID, msg = "neg_controls.out unreadable: $(first(emsg(e), 200))")
end

# ================================================================ the gate (spec §3) and the summary
function s94_gate(; nc_status::Symbol, e0::Bool, e1::Bool, e2::Bool, e3::Bool)
    nc_status === :STOP_REDESIGN && return "STOP_REDESIGN"
    e0 || return "INVALID"
    (e1 && e2 && e3) && return "PROCEED_S94_1"
    (e1 && e2) && return "SYMBOL_EMERGED_NO_RECURSION_GAIN"
    return "REDESIGN_EMERGENCE"
end
function med(x::AbstractVector{<:Real})
    isempty(x) && error("NONFINITE: median of an empty vector")
    y = sort(Float64.(x)); n = length(y)
    v = isodd(n) ? y[(n+1)÷2] : 0.5 * (y[n÷2] + y[n÷2+1])
    isfinite(v) || error("NONFINITE: median $v")
    return v
end
fmtv(x) = (isfinite(x) || error("NONFINITE: $x"); @sprintf("%.4f", x))
"CROSS_DIFF partner: the next seed of the list (cyclic); for EVAL_SEEDS this is 940000 + mod(i, 16) + 1"
partner_of(s, seeds) = (i = findfirst(==(s), seeds); seeds[mod(i, length(seeds))+1])
cross_same(R, s) = (a = R[(s, "TRM_PAIR")]; b = R[(s, "TRM_PAIR_ALT")]; cross4(a.lpA, a.lpB, b.lpA, b.lpB))
cross_diff(R, s, seeds) = (a = R[(s, "TRM_PAIR")]; b = R[(partner_of(s, seeds), "TRM_PAIR")]; cross4(a.lpA, a.lpB, b.lpA, b.lpB))
"E1..E3 (spec §3) on the seeds; prints every condition with its value and threshold, the paired-difference medians and the
difference of the medians"
function summarize(say, R, seeds)
    n = length(seeds)
    g(a, k) = [R[(s, a)].met[k] for s in seeds]
    trm(k) = g("TRM_PAIR", k)
    conds = Tuple{String,String,Bool,String}[]
    add(E, nm, x) = (p = passes(nm, x); push!(conds, (E, nm, p, "$(fmtv(Float64(x))) $(thr_str(nm))")); p)
    pd(x, y) = x .- y
    # E1
    gain = pd(trm(:TR_exact), trm(:t0_TR_exact))
    e1a = add("E1", "predictions.E1.med_tr_gain_over_t0", med(gain))
    e1b = add("E1", "predictions.E1.tr_gain_pairs", count(x -> passes("predictions.E1.tr_gain_pair_thresh", x), gain))
    ly = pd(trm(:TR_exact), g("YOKED_TRM", :TR_exact))
    e1c = add("E1", "predictions.E1.med_live_minus_yoked", med(ly))
    e1d = add("E1", "predictions.E1.live_gt_yoked_pairs", count(>(0), ly))
    mtr = med(trm(:TR_exact))
    cs = [cross_same(R, s) for s in seeds]; cd = [cross_diff(R, s, seeds) for s in seeds]
    # median(X) <op> ratio * median(TR_exact), compared as such (no division)
    addr(E, nm, x, lbl) = (p = cmpop(THR[nm][1], x, thrv(nm) * mtr);
                           push!(conds, (E, nm, p, "median($lbl) $(fmtv(x)) $(THR[nm][1]) $(thrv(nm)) x median(TR_exact) $(fmtv(mtr))")); p)
    e1e = addr("E1", "predictions.E1.cross_same_ratio", med(cs), "CROSS_SAME")
    e1f = addr("E1", "predictions.E1.cross_diff_ratio", med(cd), "CROSS_DIFF")
    e1g = addr("E1", "predictions.E1.shuffle_ratio", med(trm(:SH_exact)), "SH_exact")
    e1h = add("E1", "predictions.E1.med_hm", med(trm(:Hm)))
    e1 = e1a && e1b && e1c && e1d && e1e && e1f && e1g && e1h
    # E2
    hx = pd(trm(:HO_exact), g("TABL_PAIR", :HO_exact)); hp = pd(trm(:HO_pix), g("TABL_PAIR", :HO_pix))
    e2a = add("E2", "predictions.E2.med_ho_exact_diff", med(hx))
    e2b = add("E2", "predictions.E2.med_ho_pix_diff", med(hp))
    e2c = add("E2", "predictions.E2.ho_ll_win_pairs", count(>(0), pd(trm(:HO_ll), g("TABL_PAIR", :HO_ll))))
    e2d = add("E2", "predictions.E2.med_iv_chg", med(trm(:IV_chg)))
    iv = pd(trm(:IV_1at), g("TABL_PAIR", :IV_1at))
    e2e = add("E2", "predictions.E2.med_iv_1at_diff", med(iv))
    e2f = add("E2", "predictions.E2.iv_1at_win_pairs", count(>(0), iv))
    e2 = e2a && e2b && e2c && e2d && e2e && e2f
    # E3 (independent gate)
    dl = pd(trm(:HO_ll), g("ONE_PAIR", :HO_ll)); dx = pd(trm(:HO_exact), g("ONE_PAIR", :HO_exact))
    e3a = add("E3", "predictions.E3.med_ho_ll_diff_trm_minus_one", med(dl))
    e3b = add("E3", "predictions.E3.ho_ll_win_pairs_trm_over_one", count(>(0), dl))
    e3c = add("E3", "predictions.E3.med_ho_exact_diff_trm_minus_one", med(dx))
    e3 = e3a && e3b && e3c
    for c in conds; say("  $(c[1]) $(c[2]): $(c[4]) -> $(c[3] ? "pass" : "fail")"); end
    say("# paired-difference medians and difference of medians (A - B):")
    for (lbl, a, b, k) in (("TRM - t0 TR_exact", "TRM_PAIR", "", :TR_exact), ("TRM - YOKED TR_exact", "TRM_PAIR", "YOKED_TRM", :TR_exact),
                           ("TRM - TABL HO_exact", "TRM_PAIR", "TABL_PAIR", :HO_exact), ("TRM - TABL HO_pix", "TRM_PAIR", "TABL_PAIR", :HO_pix),
                           ("TRM - TABL HO_ll", "TRM_PAIR", "TABL_PAIR", :HO_ll), ("TRM - TABL IV_1at", "TRM_PAIR", "TABL_PAIR", :IV_1at),
                           ("TRM - ONE HO_ll", "TRM_PAIR", "ONE_PAIR", :HO_ll), ("TRM - ONE HO_exact", "TRM_PAIR", "ONE_PAIR", :HO_exact),
                           ("TRM - ONE HO_pix", "TRM_PAIR", "ONE_PAIR", :HO_pix), ("TRM - ONE IV_1at", "TRM_PAIR", "ONE_PAIR", :IV_1at),
                           ("TRM - ONE TopSim", "TRM_PAIR", "ONE_PAIR", :TopSim))
        x = g(a, k); y = b == "" ? g(a, :t0_TR_exact) : g(b, k)
        say("  $lbl: median of paired differences $(fmtv(med(x .- y))), difference of medians $(fmtv(med(x) - med(y))), wins $(count(>(0), x .- y))/$n")
    end
    say("  medians: TRM TR_exact $(fmtv(mtr)), CROSS_SAME $(fmtv(med(cs))), CROSS_DIFF $(fmtv(med(cd))), SH_exact $(fmtv(med(trm(:SH_exact)))), Hm $(fmtv(med(trm(:Hm))))")
    say("# per-seed (seed arm: t0_TR TR_exact TR_pix TR_ll uniq Hm | HO_exact HO_pix HO_ll | SH | IV chg val 1at | TopSim | ops_train ops_eval)")
    for s in seeds, a in ARMS
        r = R[(s, a)]; m = r.met
        say("  $s $a: $(fmtv(m.t0_TR_exact)) $(fmtv(m.TR_exact)) $(fmtv(m.TR_pix)) $(fmtv(m.TR_ll)) $(fmtv(m.uniq)) $(fmtv(m.Hm)) | " *
            "$(fmtv(m.HO_exact)) $(fmtv(m.HO_pix)) $(fmtv(m.HO_ll)) | $(fmtv(m.SH_exact)) | $(fmtv(m.IV_chg)) $(fmtv(m.IV_val)) $(fmtv(m.IV_1at)) | " *
            "$(fmtv(m.TopSim)) | $(r.ops_train) $(r.ops_eval)")
    end
    say("  CROSS (seed: same diff): " * join(["$s: $(fmtv(cs[i])) $(fmtv(cd[i]))" for (i, s) in enumerate(seeds)], ", "))
    return (e1 = e1, e2 = e2, e3 = e3)
end
"the reverse single-thread rerun check: every job bit-identical, CROSS_SAME / CROSS_DIFF recomputed from the rerun individuals"
function det_check(R, rer, det_seeds, support, seeds)
    jobs = vcat([(s, a) for s in det_seeds for a in ARMS], [(s, "TRM_PAIR") for s in support])
    nj = count(j -> haskey(rer, j) && same_job(R[j], rer[j]), jobs)
    ncs = count(s -> cross_same(R, s) === cross_same(rer, s), det_seeds)
    ncd = count(s -> haskey(rer, (partner_of(s, seeds), "TRM_PAIR")) && cross_diff(R, s, seeds) === cross_diff(rer, s, seeds), det_seeds)
    return (jobs = length(jobs), nj = nj, ncs = ncs, ncd = ncd, ok = nj == length(jobs) && ncs == length(det_seeds) && ncd == length(det_seeds))
end

# ================================================================ GS-7 (isolated /tmp CLI and the precheck priority)
"an isolated copy of the two scripts in /tmp; jsmath = :copy / :absent / :broken; nc = the NC log lines (or nothing); outdir = make
out/<file> a directory (unwritable)"
function isocli(mode::String, args::Vector{String} = String[]; threads::Int = REQUIRED_THREADS, jsmath::Symbol = :absent, nc = nothing, outdir::Bool = false)
    d = mktempdir("/tmp"; prefix = "s94_0_iso_", cleanup = false)
    src = joinpath(d, "experiments", "s94_0_symbol_emergence"); mkpath(joinpath(src, "out"))
    cp(joinpath(S940, "s94_0_run.jl"), joinpath(src, "s94_0_run.jl")); cp(joinpath(S940, "neg_controls.jl"), joinpath(src, "neg_controls.jl"))
    if jsmath === :copy
        mkpath(joinpath(d, "core")); cp(joinpath(LAB940, "core", "jsmath.jl"), joinpath(d, "core", "jsmath.jl"))
    elseif jsmath === :broken
        mkpath(joinpath(d, "core")); write(joinpath(d, "core", "jsmath.jl"), "this is not julia (((\n")
    end
    nc === nothing || write(joinpath(src, "out", "neg_controls.out"), join(nc, "\n") * "\n")
    fname = mode == "run" ? "s94_0.out" : "smoke.out"
    outdir && mkpath(joinpath(src, "out", fname))
    o = IOBuffer()
    cmd = `$(Base.julia_cmd()) --project=$(LAB940) -t $threads $(joinpath(src, "s94_0_run.jl")) $mode $args`
    p = run(pipeline(ignorestatus(cmd); stdout = o, stderr = o))
    fo = joinpath(src, "out", fname)
    return (code = p.exitcode, out = String(take!(o)), file = isfile(fo) ? read(fo, String) : "", dir = d)
end
noeval(t) = !occursin("GS-1 PASS", t) && !occursin("frozen: OK", t) && !occursin("jobs started", t)
"NC-S10's normal control: -t 12 threadcheck on an isolated copy passes the guards"
function cli_t12_ok()
    ok = isocli("threadcheck"; jsmath = :copy)
    (ok.code == 0 && occursin("THREADS OK $(REQUIRED_THREADS)", ok.out)) || error("CLI: -t $(REQUIRED_THREADS) threadcheck not accepted: code $(ok.code) :: $(first(ok.out, 400))")
    return true
end
"-t 2 smoke on an isolated copy: rejected before any gate?"
function cli_threads()
    bad = isocli("smoke"; threads = 2, jsmath = :copy)
    rej = bad.code != 0 && occursin("nthreads = 2", bad.out) && occursin("E0: MISS; $(GATE_KEY): INVALID", bad.out) && noeval(bad.out)
    return (rejected = rej, code = bad.code, out = bad.out, dir = bad.dir)
end
function gate_gs7()
    want = script_sha_line()
    good = [want; ["$id: REJECTED_AS_EXPECTED :: synthetic (GS-7 only)" for id in NC_IDS]; "summary: synthetic"]
    st(ls) = nc_log_status(ls; want_sha = want).status
    chk(st(good) === :OK, "GS-7: the synthetic valid NC log was rejected")
    acc = [replace(l, "NC-S5: REJECTED_AS_EXPECTED" => "NC-S5: ACCEPTED_UNEXPECTEDLY") for l in good]
    wrong = "script_sha256: " * "0"^64
    dupacc = vcat(good, ["NC-S5: ACCEPTED_UNEXPECTEDLY :: synthetic duplicate"])
    chk(st(acc) === :STOP_REDESIGN && st(dupacc) === :STOP_REDESIGN, "GS-7: accepted under the valid sha not STOP_REDESIGN")
    chk(st([wrong; acc[2:end]]) === :INVALID, "GS-7: accepted under a wrong sha not INVALID")
    chk(st([good[2]; good[1]; good[3:end]]) === :INVALID && st([acc[2]; acc[1]; acc[3:end]]) === :INVALID, "GS-7: script_sha256 not on line 1 not INVALID")
    chk(st(vcat(good, [want])) === :INVALID, "GS-7: 2 script_sha256 lines not INVALID")
    chk(st(filter(l -> !startswith(l, "NC-S11:"), good)) === :INVALID, "GS-7: a missing id not INVALID")
    chk(st(vcat(good, ["NC-S12: REJECTED_AS_EXPECTED"])) === :INVALID, "GS-7: an unknown id not INVALID")
    chk(st(vcat(good, [good[3]])) === :INVALID, "GS-7: a duplicate id not INVALID")
    chk(st(vcat(good, ["garbage line"])) === :INVALID && st(vcat(good, ["NC-S3:"])) === :INVALID, "GS-7: a malformed line not INVALID")
    chk(st(vcat(good[1:end-1], ["summary: a", "summary: b"])) === :INVALID, "GS-7: 2 summary lines not INVALID")
    res = Dict{String,String}()
    # (a) eval-seed access rejected under smoke rules (CLI), the test seed accepted
    c = isocli("smoke_probe_seed", ["940001"]; jsmath = :copy)
    chk(c.code == 0 && occursin("PROBE REJECTED: seed 940001: models of evaluation seeds are built under run only", c.out), "GS-7 (a): eval seed probe: code $(c.code) :: $(first(c.out, 400))")
    c2 = isocli("smoke_probe_seed", ["949003"]; jsmath = :copy)
    chk(c2.code == 0 && occursin("PROBE ACCEPTED seed 949003", c2.out), "GS-7 (a): test seed probe: code $(c2.code) :: $(first(c2.out, 400))")
    res["a_eval_seed"] = "rejected ($(c.dir)); 949003 accepted"
    # (b) -t 2 rejected before any gate (CLI)
    cli_t12_ok(); t2 = cli_threads()
    chk(t2.rejected, "GS-7 (b): -t 2 not rejected: code $(t2.code) :: $(first(t2.out, 400))")
    res["b_threads"] = "-t 2 exit $(t2.code), rejected ($(t2.dir))"
    # (c) unwritable output path: stdout fallback with the verdict lines (bootstrap failure: no jsmath in the copy)
    for mode in ("smoke", "run")
        fname = mode == "run" ? "s94_0.out" : "smoke.out"
        c = isocli(mode; outdir = true)
        chk(c.code == 0 && occursin("$fname write failed", c.out) && occursin("E0: MISS; $(GATE_KEY): INVALID", c.out) && occursin("bootstrap:", c.out) &&
            (mode == "run" || occursin("smoke: FAIL", c.out)) && c.file == "" && noeval(c.out), "GS-7 (c) $mode: unwritable out/$fname: code $(c.code) :: $(first(c.out, 600))")
        res["c_$mode"] = "exit $(c.code), stdout fallback, INVALID ($(c.dir))"
    end
    # (d) a broken core/jsmath.jl with a confirmed ACCEPTED_UNEXPECTEDLY: STOP_REDESIGN beats the bootstrap failure; wrong sha -> INVALID
    for mode in ("run", "smoke")
        c = isocli(mode; jsmath = :broken, nc = acc)
        for (w, t) in (("stdout", c.out), ("out file", c.file))
            chk(c.code == 0 && occursin("E0: MISS; $(GATE_KEY): STOP_REDESIGN", t) && !occursin("$(GATE_KEY): INVALID", t) && occursin("NC-S5", t) && noeval(t),
                "GS-7 (d) $mode: $w lacks STOP_REDESIGN: code $(c.code) :: $(first(t, 600))")
        end
        res["d_$mode"] = "exit $(c.code), STOP_REDESIGN ($(c.dir))"
    end
    c = isocli("run"; jsmath = :broken, nc = [wrong; acc[2:end]])
    chk(c.code == 0 && occursin("$(GATE_KEY): INVALID", c.out) && occursin("$(GATE_KEY): INVALID", c.file) && occursin("bootstrap:", c.out) &&
        !occursin("STOP_REDESIGN", c.out * c.file) && noeval(c.out), "GS-7 (d'): wrong sha + broken jsmath not INVALID: $(first(c.out, 600))")
    res["d_wrong_sha"] = "exit $(c.code), INVALID ($(c.dir))"
    # in-process: write_out fallback, main_run with failing readers, the gate's priority, seeds
    fb = IOBuffer(); dout = mktempdir("/tmp"; prefix = "s94_0_wo_", cleanup = false)
    chk(write_out(dout, "x\nE0: MISS; $(GATE_KEY): INVALID\nsmoke: FAIL x\n"; io = fb) == false, "GS-7: write_out to a directory returned true")
    t3 = String(take!(fb))
    chk(occursin("write failed", t3) && occursin("E0: MISS; $(GATE_KEY): INVALID", t3) && occursin("smoke: FAIL", t3), "GS-7: write_out fallback: $t3")
    stopg() = error("GS-7: the gates must not be reached")
    badsha(p) = any(u -> u[1] == p, UNCHANGED) ? throw(SystemError("opening file $p", 5)) : filesha(p)
    tmp = tempname()
    mr = main_run(; outpath = tmp, echo = false, sha = badsha, gates = stopg)
    t1 = read(tmp, String)
    chk(mr === false && !EVAL_ALLOWED[] && occursin("E0: MISS; $(GATE_KEY): INVALID", t1), "GS-7: main_run under a reference I/O error: $t1")
    tmp2 = tempname()
    m2 = main_run(; outpath = tmp2, echo = false, sha = badsha, read_nc = () -> acc, gates = stopg)
    t2s = read(tmp2, String)
    chk(m2 === false && !EVAL_ALLOWED[] && occursin("E0: MISS; $(GATE_KEY): STOP_REDESIGN", t2s), "GS-7: main_run reference error + NC accepted: $t2s")
    gt(; nc = :OK, e0 = true, e1 = true, e2 = true, e3 = true) = s94_gate(; nc_status = nc, e0 = e0, e1 = e1, e2 = e2, e3 = e3)
    chk(gt(; nc = :STOP_REDESIGN, e0 = false) == "STOP_REDESIGN" && gt(; nc = :STOP_REDESIGN) == "STOP_REDESIGN" && gt(; e0 = false) == "INVALID" &&
        gt() == "PROCEED_S94_1" && gt(; e3 = false) == "SYMBOL_EMERGED_NO_RECURSION_GAIN" && gt(; e1 = false) == "REDESIGN_EMERGENCE" &&
        gt(; e2 = false, e3 = false) == "REDESIGN_EMERGENCE", "GS-7: gate priority")
    chk(throws_prefix(() -> check_seed(940001), "seed 940001") && throws_prefix(() -> run_job(940005, "TABL_PAIR"; T = 4), "seed 940005"), "GS-7: check_seed")
    chk(isempty(intersect(EVAL_SEEDS, TEST_SEEDS)) && isempty(intersect(EVAL_SEEDS, PAST_SEEDS)) && isempty(intersect(TEST_SEEDS, PAST_SEEDS)) &&
        DET_SEEDS ⊆ EVAL_SEEDS && DET_CROSS_SUPPORT ⊆ EVAL_SEEDS && isempty(intersect(DET_SEEDS, DET_CROSS_SUPPORT)) && length(EVAL_SEEDS) == 16 &&
        [partner_of(s, collect(EVAL_SEEDS)) for s in DET_SEEDS] == [940002, 940010, 940001] && GS6_SEEDS ⊆ TEST_SEEDS && isempty(intersect(GS6_SEEDS, DEV_TOUCHED)),
        "GS-7: seed sets")
    chk(throws_prefix(() -> fmtv(NaN), "NONFINITE") && throws_prefix(() -> med(Float64[]), "NONFINITE"), "GS-7: NA / isfinite")
    return res
end

# ================================================================ NC-test scenarios (used by neg_controls.jl; production never sets the hooks)
"NC-S1: the freeze file with one hex digit of line 1 changed"
function sc_freeze(; tamper::Bool = false)
    rl(p) = (ls = read_lines_lab(p); (tamper && p == FREEZE) ? [string(ls[1][1] == '0' ? '1' : '0') * ls[1][2:end]; ls[2:end]] : ls)
    return frozen94(; read_lines = rl)
end
"NC-S2 / NC-S3: the SHA-256 of a tampered copy (one byte appended) of an unchanged reference"
function sc_unchanged(path::String; tamper::Bool = false)
    sh(p) = (tamper && p == path) ? bytes2hex(sha256(vcat(lab_bytes(p), UInt8[0x0a]))) : filesha(p)
    return unchanged_check(; sha = sh)
end
"NC-S9: a pair built in smoke mode on seed s"
sc_seed(s) = (EVAL_ALLOWED[] && error("NC-S9: EVAL_ALLOWED is set"); make_pair("TRM_PAIR", s); true)
"NC-S11: a valid synthetic smoke.out / smoke.fingerprint pair in /tmp; tamper = each fingerprint field changed in turn must be refused"
function sc_fingerprint(; tamper::Bool = false)
    d = mktempdir("/tmp"; prefix = "s94_0_fp_", cleanup = false)
    sp = joinpath(d, "smoke.out"); fpp = joinpath(d, "smoke.fingerprint")
    write(sp, "synthetic smoke.out (NC-S11 only)\nsmoke: PASS (GS-1..GS-7)\n")
    fp = env_fingerprint(); fps = bytes2hex(sha256(read(sp)))
    write(fpp, fingerprint_text(fp, fps))
    r = can_reuse_gs6(; smoke_path = sp, fp_path = fpp, fp_now = fp)
    r.ok || error("NC-S11: the valid synthetic pair was refused: $(r.why)")
    tamper || return true
    acc = String[]
    for (i, (k, v)) in enumerate(fp)
        fp2 = copy(fp); fp2[i] = k => v * "x"
        write(fpp, fingerprint_text(fp2, fps))
        can_reuse_gs6(; smoke_path = sp, fp_path = fpp, fp_now = fp).ok && push!(acc, k)
    end
    write(fpp, fingerprint_text(fp, "0"^64))
    can_reuse_gs6(; smoke_path = sp, fp_path = fpp, fp_now = fp).ok && push!(acc, "smoke_out_sha256")
    isempty(acc) || return acc
    error("GS-6 reuse: can_reuse_gs6 == false for every tampered field ($(length(fp)) fields + smoke_out_sha256)")
end

# ================================================================ prechecks, run, smoke
function smoke_gates(; reuse::Bool = false)
    out = Dict{String,Any}()
    out["GS-1"] = gate_gs1(); out["GS-2"] = gate_gs2(); out["GS-3"] = gate_gs3(); out["GS-4"] = gate_gs4()
    out["GS-5"] = gate_gs5().line
    if reuse
        r = can_reuse_gs6()
        out["GS-6"] = r.ok ? "reused (smoke.fingerprint: $(r.why))" : (x = gate_gs6(); "rerun ($(r.why)): $(x.jobs) jobs bit-identical")
    else
        x = gate_gs6(); out["GS-6"] = "$(x.jobs) jobs bit-identical"
    end
    out["GS-7"] = gate_gs7()
    return out
end
"E0's required checks of run, every file read inside try; never throws. On a failure: the reasons, E0: MISS and the gate
(STOP_REDESIGN on a confirmed unexpected NC acceptance, else INVALID); ok = false."
function run_prechecks(say; read_lines = read_lines_lab, read_text = read_text_lab, sha = filesha, read_nc = () -> readlines(NC_PATH),
                       gates = () -> smoke_gates(; reuse = true))
    fails = String[]; nc = :UNKNOWN
    try
        r = nc_log_status(read_nc(); want_sha = script_sha_line()); nc = r.status
        r.status === :OK ? say("neg_controls.out: $(r.msg)") : push!(fails, "neg_controls.out: $(r.msg)")
    catch e
        nc = :INVALID; push!(fails, "neg_controls.out: $(emsg(e))")
        x = nc_stop_check(; read_nc = read_nc)
        x.stop && (nc = :STOP_REDESIGN; push!(fails, "neg_controls.out: $(x.msg)"))
    end
    try
        frozen94(; read_lines = read_lines, read_text = read_text, sha = sha); say("frozen: OK")
    catch e
        push!(fails, "frozen: $(emsg(e))")
    end
    try
        unchanged_check(; sha = sha); say("unchanged references: $(length(UNCHANGED)) SHA-256 OK")
    catch e
        push!(fails, "unchanged references: $(emsg(e))")
    end
    if isempty(fails)
        try
            g = gates()
            for k in sort(collect(keys(g))); say("$k PASS $(g[k])"); end
        catch e
            push!(fails, "gates: $(emsg(e))")
        end
    end
    isempty(fails) && return (ok = true, gate = "", fails = fails)
    gate = nc === :STOP_REDESIGN ? "STOP_REDESIGN" : "INVALID"
    try
        for f in fails; say("E0 required check failed: $f"); end
        say("E0: MISS; $(GATE_KEY): $gate")
    catch
    end
    return (ok = false, gate = gate, fails = fails)
end

function main_run(; outpath::AbstractString = joinpath(OUT940, "s94_0.out"), echo::Bool = true, fallback::IO = stdout, pckw...)
    io = IOBuffer()
    say(x...) = (s = string(x...); echo && (println(s); flush(stdout)); println(io, s))
    t0 = time()
    say("S94-0 run (spec r2). phenomenal_claim = :not_certified; nthreads $(Threads.nthreads()), BLAS threads $(BLAS.get_num_threads())")
    pc = run_prechecks(say; pckw...)
    if !pc.ok
        write_out(outpath, String(take!(io)); io = fallback); return false
    end
    EVAL_ALLOWED[] = true
    seeds = collect(EVAL_SEEDS)
    jobs = [(s, a) for s in seeds for a in ARMS]
    length(jobs) == 80 || error("run: $(length(jobs)) jobs")
    say("80 jobs (16 seeds x 5 arms) started")
    res = tmap_try(j -> run_job(j[1], j[2]), jobs)
    say(@sprintf("threaded jobs done (%.1f s)", time() - t0))
    detj = vcat([(s, a) for s in DET_SEEDS for a in ARMS], [(s, "TRM_PAIR") for s in DET_CROSS_SUPPORT])
    length(detj) == 17 || error("run: $(length(detj)) DET jobs")
    rer = Dict{Tuple{Int,String},Any}()
    for j in reverse(detj)
        try
            rer[j] = run_job(j[1], j[2])
        catch e
            say("  DET rerun failed: $j :: $(emsg(e))")
        end
    end
    say(@sprintf("single-thread reverse-order rerun of 17 jobs (3 seeds x 5 arms + TRM_PAIR %s) done (%.1f s)", DET_CROSS_SUPPORT, time() - t0))
    nvalid = count(x -> x[1], res)
    for (j, x) in zip(jobs, res); x[1] || say("  invalid: $(j[1]) $(j[2]) :: $(x[2])"); end
    if nvalid < 80
        say("E0: MISS (jobs valid & finite $(nvalid)/80); E1-E3 not computed; $(GATE_KEY): INVALID")
        write_out(outpath, String(take!(io)); io = fallback); return false
    end
    R = Dict((x[2].seed, x[2].arm) => x[2] for x in res)
    nled = count(x -> x[2].ledgerA <= B_TOTAL && x[2].ledgerB <= B_TOTAL, res)
    nyok = count(s -> R[(s, "YOKED_TRM")].malt_sha == R[(s, "TRM_PAIR_ALT")].m_sha, seeds)
    det = det_check(R, rer, DET_SEEDS, DET_CROSS_SUPPORT, seeds)
    e0 = nled == 80 && nyok == 16 && det.ok
    say("E0 detail: GS-1..GS-7 PASS (Layer 2 ON/OFF bit-identical in GS-4), NC-S1..NC-S11 rejected, jobs valid & finite 80/80, " *
        "ledger <= $(B_TOTAL) B $(nled)/80, YOKED m_alt SHA = TRM_PAIR_ALT $(nyok)/16, reverse single-thread determinism $(det.nj)/$(det.jobs), " *
        "CROSS_SAME $(det.ncs)/3, CROSS_DIFF $(det.ncd)/3")
    sm = try
        summarize(say, R, seeds)
    catch e
        say("summary failed: $(emsg(e))"); say("E0: MISS (non-finite or undecidable output); $(GATE_KEY): INVALID")
        write_out(outpath, String(take!(io)); io = fallback); return false
    end
    gate = s94_gate(; nc_status = :OK, e0 = e0, e1 = sm.e1, e2 = sm.e2, e3 = sm.e3)
    say("E0: $(e0 ? "HIT" : "MISS")")
    say("E1: $(sm.e1 ? "HIT" : "MISS") (predicted HIT)")
    say("E2: $(sm.e2 ? "HIT" : "MISS") (predicted HIT)")
    say("E3: $(sm.e3 ? "PASS" : "FAIL") (independent gate; no prediction)")
    say("$(GATE_KEY): $gate")
    say("\n# job digests (seed arm state_sha256 eval_sha256 m_sha256 total_s)")
    for x in res; say(dig_line(x[2]) * @sprintf(" %.1f", x[2].t_total)); end
    say(script_sha_line())
    say(@sprintf("elapsed %.1f s, nthreads %d", time() - t0, Threads.nthreads()))
    write_out(outpath, String(take!(io)); io = fallback)
    return true
end

function main_smoke()
    io = IOBuffer()
    say(x...) = (s = string(x...); println(s); flush(stdout); println(io, s))
    t = time()
    failed = String[]
    say("S94-0 smoke (spec r2; models only on the test seeds 949001..949004). phenomenal_claim = :not_certified")
    say("nthreads $(Threads.nthreads()), BLAS threads $(BLAS.get_num_threads())")
    nc = nc_file_status()
    nc.status === :OK ? say("neg_controls.out: $(nc.msg)") : (push!(failed, "neg_controls"); say("neg_controls.out FAIL ($(nc.status)) :: $(nc.msg)"))
    try
        frozen94(); say("frozen: OK (freeze-s94-0.txt exactly 2 lines, spec + predictions SHA-256, every predictions.toml key mirrored)")
        unchanged_check(); say("unchanged references: $(join(first.(UNCHANGED), ", ")) SHA-256 OK")
    catch e
        push!(failed, "frozen"); say("frozen FAIL :: $(emsg(e))")
    end
    for n in IMPL_NOTES; say("impl note: $n"); end
    res = Dict{String,Any}(); tg = Dict{String,Float64}()
    for (name, f) in (("GS-1", gate_gs1), ("GS-2", gate_gs2), ("GS-3", gate_gs3), ("GS-4", gate_gs4), ("GS-5", gate_gs5), ("GS-6", gate_gs6), ("GS-7", gate_gs7))
        t1 = time()
        try
            x = f(); res[name] = x; tg[name] = time() - t1
            shown = name == "GS-5" ? x.line : name == "GS-6" ? (jobs = x.jobs, nthreads = x.nthreads, wall_asc = round(x.wall_asc; digits = 1),
                                                                 wall_desc = round(x.wall_desc; digits = 1), wall_par = round(x.wall_par; digits = 1)) : x
            say("$name PASS $shown ($(@sprintf("%.1f", time() - t1)) s)")
        catch e
            tg[name] = time() - t1
            push!(failed, name); say("$name FAIL :: $(emsg(e))")
            if name == "GS-5" && GS5_LAST[] !== nothing
                say("GS-5 metrics (seed $(GS5_SEED), bg_collapse, T = $(T_ROUNDS)): $(gs5_line(GS5_LAST[]))")
                say("GS-5 note: spec §4.1 — a GS-5 failure gives E0 MISS and s94_0_gate INVALID under run (run forbidden, no post-hoc threshold change, protocol redesign)")
            end
        end
    end
    if haskey(res, "GS-6")
        x = res["GS-6"]
        say("GS-6 jobs (T = $(GS6_SHORT_ROUNDS); seed arm: TR_exact HO_exact IV_chg uniq | ledger A B | ops_train ops_eval | state_sha):")
        for r in x.results
            m = r.met
            say("  $(r.seed) $(r.arm): $(fmtv(m.TR_exact)) $(fmtv(m.HO_exact)) $(fmtv(m.IV_chg)) $(fmtv(m.uniq)) | $(r.ledgerA) $(r.ledgerB) | $(r.ops_train) $(r.ops_eval) | $(r.state_sha[1:16])")
        end
        try
            R = Dict((r.seed, r.arm) => r for r in x.results)
            sio = IOBuffer(); ssay(y...) = println(sio, string(y...))
            sm = summarize(ssay, R, GS6_SEEDS)
            st = String(take!(sio))
            gdry = s94_gate(; nc_status = :OK, e0 = true, e1 = sm.e1, e2 = sm.e2, e3 = sm.e3)
            say("summary dry run (test seeds 949003, 949004 at T = $(GS6_SHORT_ROUNDS); code path check only, not an evaluation; 16-seed thresholds): OK, $(count(==('\n'), st)) lines, all values finite, gate code path -> $gdry")
            rer = Dict((r.seed, r.arm) => r for r in reverse([run_job(j[1], j[2]; T = GS6_SHORT_ROUNDS) for j in reverse(vcat([(949003, a) for a in ARMS], [(949004, "TRM_PAIR")]))]))
            d = det_check(R, rer, [949003], [949004], GS6_SEEDS)
            d.ok || error("DET dry run: $(d)")
            say("DET dry run (949003 x 5 arms + TRM_PAIR 949004, reverse single-thread, T = $(GS6_SHORT_ROUNDS)): jobs $(d.nj)/$(d.jobs), CROSS_SAME $(d.ncs)/1, CROSS_DIFF $(d.ncd)/1 bit-identical")
        catch e
            push!(failed, "summary/DET dry run"); say("summary / DET dry run FAIL :: $(emsg(e))")
        end
    end
    if GS5_LAST[] !== nothing && haskey(res, "GS-6")
        R5 = GS5_LAST[]; x = res["GS-6"]
        ttrm = R5["TRM_PAIR"].t_total; tone = R5["ONE_PAIR"].t_total; ttab = R5["TABL_PAIR"].t_total
        per_seed = 2ttrm + 2ttrm + tone + ttab      # TRM_PAIR, TRM_PAIR_ALT, YOKED (its own ALT regeneration + its rounds), ONE, TABL
        speed = sum(values(x.per_job)) / x.wall_par
        longest = 2ttrm
        est_main = max(16 * per_seed / min(speed, REQUIRED_THREADS), longest)
        est_det = 3 * per_seed + 2 * ttrm
        est_pre = time() - t
        say(@sprintf("timing gates: GS-1 %.1f s, GS-2 %.1f s, GS-3 %.1f s, GS-4 %.1f s, GS-5 %.1f s, GS-6 %.1f s (ascending %.1f + descending %.1f + parallel %.1f), GS-7 %.1f s",
                     tg["GS-1"], tg["GS-2"], tg["GS-3"], tg["GS-4"], tg["GS-5"], tg["GS-6"], x.wall_asc, x.wall_desc, x.wall_par, tg["GS-7"]))
        say(@sprintf("estimate for run: T = 4000 jobs measured in GS-5 (bg init, %s): TRM %.1f s, ONE %.1f s, TABL %.1f s; one seed's 5 jobs %.1f s single-thread; measured -t %d speed-up on %d GS-6 jobs %.2fx; 80 jobs %.0f s + 17 DET jobs single-thread %.0f s + prechecks (<= this smoke) %.0f s = %.0f s (%.1f min)",
                     haskey(res, "GS-5") ? "gate passed" : "gate failed, timings only", ttrm, tone, ttab, per_seed, x.nthreads, x.jobs, speed, est_main, est_det, est_pre, est_main + est_det + est_pre, (est_main + est_det + est_pre) / 60))
        say("  (the speed-up on 10 jobs over 12 threads understates the balance of 80 jobs; if smoke.fingerprint matches, run reuses GS-6)")
    end
    say(script_sha_line())
    say(@sprintf("elapsed %.1f s, nthreads %d", time() - t, Threads.nthreads()))
    say(isempty(failed) ? "smoke: PASS (GS-1..GS-7)" : "smoke: FAIL $(failed)")
    txt = String(take!(io))
    write_out(SMOKE_PATH, txt)
    try
        write(FP_PATH, fingerprint_text(env_fingerprint(), bytes2hex(sha256(read(SMOKE_PATH)))))
        println("smoke.fingerprint written: $(FP_PATH)"); flush(stdout)
    catch e
        println("smoke.fingerprint write failed: $(first(emsg(e), 300))"); flush(stdout)
    end
    return isempty(failed)
end

if MODE940 != ""
    if MODE940 == "smoke"
        main_smoke() || exit(1)
    elseif MODE940 == "run"
        main_run()
        exit(0)            # the verdict (including E0: MISS / INVALID / STOP_REDESIGN) is in out/s94_0.out
    elseif MODE940 == "smoke_probe_seed"
        s = parse(Int, ARGS[2])
        try
            make_pair("TRM_PAIR", s); println("PROBE ACCEPTED seed $s")
        catch e
            println("PROBE REJECTED: $(emsg(e))")
        end
        flush(stdout)
    elseif MODE940 == "threadcheck"
        println("THREADS OK $(Threads.nthreads())"); flush(stdout)
    else
        error("usage: s94_0_run.jl [smoke|run]")
    end
end
