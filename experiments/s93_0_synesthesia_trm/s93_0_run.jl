# S93-0 run (discussion/specs/S93-0-draft-synesthesia-trm.md r1; predictions frozen in predictions.toml / experiments/freeze-s93-0.txt).
# AUE-1st stage 0 (no body): the synesthetic cross-modal contingent-partner task (3x3 light grid x 4-tone sound, delay tau = 1, one
# shared structural rule with a per-seed mode permutation held by the partner only), prequential online training of 7 arms under the
# full byte ledger B_total = 266,240 B (TRM_2B_SGD, TRM_2B_ADAM, TRM_2A_SGD, TRM_2A_ADAM, TRM_1X1_2B_ADAM, TRM_1X1_2A_ADAM,
# TABL_MATCHED), the stopped-learning suites EVAL_HELDOUT / EVAL_TRAIN / EVAL_SILENCE, the negative controls NC_PRETRAIN / NC_REINIT /
# NC_SHUF_PAIR, the reversal diagnostic E4, and the gate E0..E3 -> s93_0_gate.
# TrmS93 is the TrmC0 mathematics (experiments/c0_trm/TrmC0.jl: post-norm RMSNorm, RoPE, 4-head attention, SwiGLU, H/L cycles, detach
# between ACT steps, gradient through the last H round of each ACT step only, AdamATan2, truncated-normal init) at the spec size, with
# the 5-class masked-position log-softmax head instead of the two-word head and e_head. TrmC0.jl and core/jsmath.jl are not changed
# (core/jsmath.jl is included for Mulberry; both are SHA-checked as unchanged references).
# smoke: the frozen check + GS-1..GS-7 on the test seeds 939001..939004 only (GS-1 also reads the partner specs of the evaluation seeds,
# no model of an evaluation seed is built), the summary dry run on the test seeds and the timing estimate of run.
# run: the top-level NC guard, run_prechecks (frozen, the unchanged references, out/neg_controls.out, GS-1..GS-7; any failure gives
# E0: MISS and s93_0_gate: INVALID, or STOP_REDESIGN on a confirmed unexpected NC acceptance), then 144 jobs (16 seeds x 9 jobs, dynamic
# queue), the single-thread reverse-order rerun of the representative seeds 930001, 930002, 930009, 930010, E0..E4 and the gate to
# out/s93_0.out. run is not executed before the independent I-R ACCEPT.
# Choices where the spec is silent (recorded here and in smoke.out): see IMPL_NOTES below.
# phenomenal_claim = :not_certified (fixed). The cross-modal gain is the operational Hypothesis H only.
# usage: julia --project=. -t 12 experiments/s93_0_synesthesia_trm/s93_0_run.jl [smoke|run]

using SHA
using Printf
using TOML
using LinearAlgebra

const S930 = @__DIR__
const LAB930 = normpath(joinpath(S930, "..", ".."))
const OUT930 = joinpath(S930, "out")
const MODE930 = abspath(PROGRAM_FILE) == abspath(@__FILE__) ? (isempty(ARGS) ? "smoke" : String(ARGS[1])) : ""
const NC_IDS = ["NC-X1", "NC-X2", "NC-X3", "NC-X4", "NC-X5", "NC-X6", "NC-X7"]
const SCRIPTS = ("experiments/s93_0_synesthesia_trm/s93_0_run.jl", "experiments/s93_0_synesthesia_trm/neg_controls.jl")
const NC_PATH = joinpath(OUT930, "neg_controls.out")
const GATE_KEY = "s93_0_gate"

# ================================================================ the light-weight NC guard (before any reference read)
lab_bytes(p) = read(joinpath(LAB930, p))
"the one script_sha256 line: SHA-256 of the bytes of s93_0_run.jl followed by the bytes of neg_controls.jl"
script_sha_line(; read_bytes = lab_bytes) = "script_sha256: " * bytes2hex(sha256(vcat(read_bytes(SCRIPTS[1]), read_bytes(SCRIPTS[2]))))
emsg(e) = first(replace(sprint(showerror, e), '\n' => ' '), 400)
clean_lines(ls) = [String(rstrip(l)) for l in ls]
# "NC-<id>: <STATUS> ..." -> (id, status) or nothing (malformed)
function nc_parse(l::AbstractString)
    i = findfirst(':', l); i === nothing && return nothing
    id = String(l[1:i-1]); t = split(l[i+1:end])
    (isempty(t) || occursin(' ', id)) && return nothing
    return (id, String(t[1]))
end
"the required ids recorded ACCEPTED_UNEXPECTEDLY (any other line for the same id notwithstanding), read only when the log has exactly
1 script_sha256 line equal to want_sha"
function nc_accepted(ls::Vector{String}; want_sha::String)
    sh = [l for l in ls if startswith(l, "script_sha256")]
    (length(sh) == 1 && sh[1] == want_sha) || return String[]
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
"never throws: the file written, or the failure and the verdict lines said on io (stdout) and flushed"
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
out_name() = MODE930 == "run" ? "s93_0.out" : "smoke.out"
function toplevel_nc_guard()
    nc = nc_stop_check()
    nc.stop || return
    txt = "E0 required check failed: neg_controls.out: $(nc.msg)\nE0: MISS; $(GATE_KEY): STOP_REDESIGN\n" *
          (MODE930 == "smoke" ? "smoke: STOP_REDESIGN\n" : "")
    print(stdout, txt); flush(stdout)
    try; mkpath(OUT930); catch; end
    write_out(joinpath(OUT930, out_name()), txt)
    exit(0)
end
MODE930 in ("run", "smoke") && toplevel_nc_guard()

# ================================================================ bootstrap (the unchanged reference read at top level)
function bootstrap_fail(e, what)
    MODE930 in ("run", "smoke") || rethrow(e)
    m = first(emsg(e), 400)
    nc = nc_stop_check()
    gate = nc.stop ? "STOP_REDESIGN" : "INVALID"
    txt = "E0 required check failed: bootstrap: $what: $m\n" * (nc.stop ? "neg_controls.out: $(nc.msg)\n" : "") *
          "E0: MISS; $(GATE_KEY): $gate\n" * (MODE930 == "smoke" ? "smoke: FAIL bootstrap\n" : "")
    print(stdout, txt); flush(stdout)
    try; mkpath(OUT930); catch; end
    write_out(joinpath(OUT930, out_name()), txt)
    exit(0)
end
try
    include(joinpath(LAB930, "core", "jsmath.jl"))          # Mulberry (unchanged reference)
catch e
    bootstrap_fail(e, "core/jsmath.jl")
end
try; mkpath(OUT930); catch e; bootstrap_fail(e, "mkpath out/"); end
BLAS.set_num_threads(1)

chk(c::Bool, msg) = c || error(msg)
throws_prefix(f, pre::AbstractString) = try; f(); false; catch e; startswith(emsg(e), pre); end

# ================================================================ frozen inputs and unchanged references (spec header, §2.1)
const FREEZE = "experiments/freeze-s93-0.txt"
const FROZEN = [
    ("experiments/s93_0_synesthesia_trm/predictions.toml", "d298983bb1939a72edd3641667b2c7d0d536ad477d3cce76db263012ca50f9f2"),
    ("discussion/specs/S93-0-draft-synesthesia-trm.md", "9963a054868cc36997c0e4ec09857465de7f5685a3e6c3478446b2660d260c61"),
]
const UNCHANGED = [
    ("experiments/c0_trm/TrmC0.jl", "5b5a92b32e45870dfb11ee471ae5717e83f1c06aee78abe7a932675b2fa8f23a"),
    ("core/jsmath.jl", "65cc0230ada6e88d91a527d30dc9660fb6da265cd4e3cd7bc0e7aebb109090b1"),
]
filesha(p) = bytes2hex(open(sha256, joinpath(LAB930, p)))
read_lines_lab(p) = readlines(joinpath(LAB930, p))
read_text_lab(p) = read(joinpath(LAB930, p), String)

# ================================================================ constants (spec §1, §2; mirrored in predictions.toml)
const S_ = 15; const V_ = 20; const H_ = 32; const NH_ = 4; const HD_ = 8; const IM_ = 64; const NL_ = 2
const N_PARAMS = 21_824
const B_TOTAL = 266_240
const META_BYTES = 64
const EX_BYTES = 45
const PEND_CAP = 3
const RING = 64
const T_TRAIN = 6000
const T_REV = 1200
const REV_EVERY = 100
const BLK = 4
const BATCH = 4
const P_SILENCE = 0.08
const MASK_PROBS = (0.30, 0.30, 0.30, 0.10)
const ADAM_LR = 3e-3; const ADAM_WD = 0.0; const ADAM_A = 1.27; const ADAM_B = 1.0; const ADAM_B1 = 0.9; const ADAM_B2 = 0.95; const WARM = 50
const SGD_LR = 5e-2; const SGD_WD = 0.0
const N_SLOTS = 8300; const MODE_SLOTS = 220; const UNI_SLOTS = 5800; const PAIR_SLOTS = 2280
const EVAL_SEEDS = 930001:930016
const TEST_SEEDS = 939001:939004
const DET_SEEDS = [930001, 930002, 930009, 930010]
const GS6_SEEDS = [939001, 939002]
const PAST_SEEDS = vcat(collect(1600:1617), collect(2860:2899))
const EVAL_ALLOWED = Ref(false)
check_seed(s) = (s in TEST_SEEDS || (s in EVAL_SEEDS && EVAL_ALLOWED[])) || error("seed $s: models of evaluation seeds are built under run only")
# token ids (spec §1.1)
const V_SIL = 0x0c; const V_MSK = 0x0d; const A_SIL = 0x12; const A_MSK = 0x13
const VPOS = 3:11; const APOS = 12:15

const IMPL_NOTES = [
    "derive_u32(tag, parts...) = first 4 bytes (LE UInt32) of SHA-256(\"<tag>:<part1>:...\") as S92-3; Mulberry from core/jsmath.jl",
    "RNG tags not named by the spec: S93_0_FRAME (silence draw then z uniform in Z_train, per step), S93_0_MASK (mask type then the MASK_BOTH subsets by partial Fisher-Yates), S93_0_RING (2A draw, state kept in meta rng_state)",
    "partner draw order: rho_V (24 perms, lexicographic), rho_A, the 4 (r_m, c_m) by partial Fisher-Yates over 0..15 (r = k div 4, c = k mod 4), alpha (r() < 0.5 -> 1 else 3), beta",
    "stream: per t, u_t then g_t (uniform 0..3); input of step t is (u_t, g_{t-1}) with g_0 = 0; streams run T_TRAIN + T_REV steps, the reversal phase (E4) is steps 6001..7200 with (r, c) of mode (m + 1) mod 4",
    "training loss: nats, mean over every masked position of the batch (equal weight per position), mean over ACT steps; reports in bits",
    "2A batch: 1 of the latest block's 4 examples (uniform) + 3 uniform with replacement from the ring slots 1..ring_len, all from the meta Mulberry",
    "EVAL_TRAIN (u, g): u = m and the unique g with (alpha g + beta) mod 4 = 0 (the parenthesis of spec §3.1 item 2)",
    "'median difference' of E2/E3: median of the paired per-seed differences (the difference of the medians is printed beside it)",
    "NC_SHUF_PAIR diagnostic suite: heldout z_i shown on the light side, audio of z_(i mod 16 + 1)",
    "E4: new-correspondence EVAL_HELDOUT every 100 steps; 50% step = first such step with delta_bi >= 0.5 x the trained delta_bi (NA if that is <= 0)",
    "ops: measured multiply-accumulate counts of the GEMMs and attention products (ops_pred: scoring forwards; ops_bwd: the gradient pass, its forward included; ops_upd: parameters touched by the optimizer; ops_tbl: table probes and updates)",
    "GS-2's array relative error: ||num - bwd||_2 / max(||num||_2, ||bwd||_2) over every element of the array (< 1e-4; the sign flip must give > 1e-3); TrmC0's element-wise max is printed beside it as a diagnostic (at eps 1e-5 it measures the 1/eps rounding noise of small elements)",
    "TABL_MATCHED keeps a derived key->slot index of T_PAIR (recomputable from the ledgered keys; GS-4 checks it equals the rebuild); T_MODE/T_UNI slots are direct-indexed, the key is stored and compared",
]

const TAG_PARTNER = "S93_0_PARTNER"; const TAG_STREAM = "S93_0_STREAM"; const TAG_SHUF = "S93_0_SHUF_A"; const TAG_INIT = "S93_0_INIT"
const TAG_REINIT = "S93_0_REINIT"; const TAG_FRAME = "S93_0_FRAME"; const TAG_MASK = "S93_0_MASK"; const TAG_RING = "S93_0_RING"
function derive_u32(tag::AbstractString, parts...)::UInt32
    d = sha256(tag * ":" * join(string.(parts), ":"))
    return UInt32(d[1]) | (UInt32(d[2]) << 8) | (UInt32(d[3]) << 16) | (UInt32(d[4]) << 24)
end
mrng(tag, parts...) = Mulberry(Int64(derive_u32(tag, parts...)))

# ================================================================ the partner (spec §1.2, §1.3) — never passed to the agent
const PERMS = [(a, b, c, d) for a in 0:3 for b in 0:3 for c in 0:3 for d in 0:3 if length(Set((a, b, c, d))) == 4]
const ZALL = [(z1, z2, z3) for z1 in 0:3 for z2 in 0:3 for z3 in 0:3]
zkey(z) = mod(z[1] + 2z[2] + 3z[3], 4)
const ZTRAIN = [z for z in ZALL if zkey(z) != 3]
const ZHELD = [z for z in ZALL if zkey(z) == 3]
struct Partner
    rhoV::NTuple{4,Int}; rhoA::NTuple{4,Int}; rc::NTuple{4,Tuple{Int,Int}}; alpha::Int; beta::Int
end
function make_partner(s)
    r = mrng(TAG_PARTNER, s)
    iv = floor(Int, r() * 24) + 1; ia = floor(Int, r() * 24) + 1
    pool = collect(0:15)
    for i in 1:4
        j = i + floor(Int, r() * (16 - i + 1)); pool[i], pool[j] = pool[j], pool[i]
    end
    rc = ntuple(i -> (pool[i] ÷ 4, pool[i] % 4), 4)
    alpha = r() < 0.5 ? 1 : 3; beta = floor(Int, r() * 4)
    return Partner(PERMS[iv], PERMS[ia], rc, alpha, beta)
end
mode_of(al::Int, be::Int, u, g) = mod(u + al * g + be, 4)
mode_of(P::Partner, u, g) = mode_of(P.alpha, P.beta, u, g)
"EVAL_TRAIN: the unique g with (alpha g + beta) mod 4 = 0 (alpha^-1 = alpha mod 4)"
gstar(P::Partner) = mod(-P.beta * P.alpha, 4)
vbase(z) = (z[1], z[2], z[3], mod(z[1] + z[2], 4), mod(z[2] + z[3], 4), mod(2z[1] + z[2] + z[3], 4),
            mod(z[1] + z[2] + z[3], 4), mod(z[1] - z[2], 4), mod(z[2] - z[3], 4))
const VCOEF = ((1, 0, 0), (0, 1, 0), (0, 0, 1), (1, 1, 0), (0, 1, 1), (2, 1, 1), (1, 1, 1), (1, -1, 0), (0, 1, -1))
wvec(z) = (z[1], z[2], z[3], mod(z[1] + z[2] + z[3], 4))
abase(z, r, c) = (w = wvec(z); ntuple(j -> mod(w[mod(j - 1 + r, 4)+1] + c, 4), 4))
frameV_with(pv, z) = ntuple(i -> UInt8(8 + pv[vbase(z)[i]+1]), 9)
frameA_with(pa, rc, z) = (a = abase(z, rc[1], rc[2]); ntuple(j -> UInt8(14 + pa[a[j]+1]), 4))
frameV(P::Partner, z) = frameV_with(P.rhoV, z)
frameA(P::Partner, m::Int, z; shift::Int = 0) = frameA_with(P.rhoA, P.rc[mod(m + shift, 4)+1], z)
const VSILF = ntuple(_ -> V_SIL, 9); const ASILF = ntuple(_ -> A_SIL, 4)
"Live partner response (GS-3): the mode from the g actually passed"
live_response(P::Partner, u, gprev, z; shift = 0) = z === nothing ? (VSILF, ASILF) : (frameV(P, z), frameA(P, mode_of(P, u, gprev), z; shift = shift))
"Yoked: the recorded Live frames replayed; g is ignored (yoke_leak is NC-X4's injection)"
struct Yoked; xv::Vector{NTuple{9,UInt8}}; xa::Vector{NTuple{4,UInt8}}; g::Vector{Int}; end
const YOKE_LEAK = Ref(false)
function yoked_response(Y::Yoked, t, u, gprev)
    xa = Y.xa[t]
    if YOKE_LEAK[] && gprev != Y.g[t]
        xa = (UInt8(14 + mod(Int(xa[1]) - 14 + 1, 4)), xa[2], xa[3], xa[4])
    end
    return (Y.xv[t], xa)
end

"The agent-visible stream: tok (masked input), tgt (full frame), msk (1 = masked) as (15, T) UInt8 matrices. shuf: the audio side
regenerated from S93_0_SHUF_A (same mode, same P_SILENCE, z' uniform in Z_train)."
function build_env(s; shuf::Bool = false, T::Int = T_TRAIN + T_REV)
    P = make_partner(s)
    rs = mrng(TAG_STREAM, s); us = zeros(Int, T); gs = zeros(Int, T)
    for t in 1:T; us[t] = floor(Int, rs() * 4); gs[t] = floor(Int, rs() * 4); end
    rf = mrng(TAG_FRAME, s); rm = mrng(TAG_MASK, s); ra = mrng(TAG_SHUF, s)
    TOK = zeros(UInt8, S_, T); TGT = zeros(UInt8, S_, T); MSK = zeros(UInt8, S_, T)
    vperm = collect(1:9); aperm = collect(1:4)
    for t in 1:T
        gp = t == 1 ? 0 : gs[t-1]; sh = t > T_TRAIN ? 1 : 0
        sil = rf() < P_SILENCE
        z = sil ? nothing : ZTRAIN[floor(Int, rf() * 48)+1]
        xv, xa = live_response(P, us[t], gp, z; shift = sh)
        if shuf
            sil2 = ra() < P_SILENCE
            z2 = sil2 ? nothing : ZTRAIN[floor(Int, ra() * 48)+1]
            xa = z2 === nothing ? ASILF : frameA(P, mode_of(P, us[t], gp), z2; shift = sh)
        end
        TGT[1, t] = UInt8(us[t]); TGT[2, t] = UInt8(4 + gp)
        for i in 1:9; TGT[2+i, t] = xv[i]; end
        for j in 1:4; TGT[11+j, t] = xa[j]; end
        x = rm()
        if x < MASK_PROBS[1]
            for p in APOS; MSK[p, t] = 1; end
        elseif x < MASK_PROBS[1] + MASK_PROBS[2]
            for p in VPOS; MSK[p, t] = 1; end
        elseif x < MASK_PROBS[1] + MASK_PROBS[2] + MASK_PROBS[3]
            vperm .= 1:9; aperm .= 1:4
            for i in 1:4; j = i + floor(Int, rm() * (9 - i + 1)); vperm[i], vperm[j] = vperm[j], vperm[i]; MSK[2+vperm[i], t] = 1; end
            for i in 1:2; j = i + floor(Int, rm() * (4 - i + 1)); aperm[i], aperm[j] = aperm[j], aperm[i]; MSK[11+aperm[i], t] = 1; end
        else
            for p in 3:15; MSK[p, t] = 1; end
        end
        for p in 1:S_
            TOK[p, t] = MSK[p, t] == 0 ? TGT[p, t] : (p <= 11 ? V_MSK : A_MSK)
        end
    end
    return (tok = TOK, tgt = TGT, msk = MSK)
end

# ==== AGENT BLOCK BEGIN ====
# Everything the agent is or holds (spec §2): TrmS93, the ledgered state, predict_step (no target argument) and learn!. The static
# audit of GS-4 reads this block's text: no reference to the other side of the task may appear here.
module TrmS93

using LinearAlgebra

const S = 15; const V = 20; const H = 32; const NH = 4; const HD = 8; const IM = 64; const NL = 2
const RMS_EPS = 1e-5
const ROPE_BASE = 10000.0
const VROWS = (9, 10, 11, 12, 13)    # lm rows of the tokens 8..12 (light values, V_SILENCE)
const AROWS = (15, 16, 17, 18, 19)   # lm rows of the tokens 14..18 (sound values, A_SILENCE)
@inline rows_for(pos) = pos <= 11 ? VROWS : AROWS
@inline cls_of(pos, tok) = Int(tok) - (pos <= 11 ? 8 : 14) + 1

struct Cfg; Hc::Int; Lc::Int; hmax::Int; end
const CFG_TRM = Cfg(2, 4, 2)
const CFG_1X1 = Cfg(1, 1, 1)

# negative-control hook of GS-2 / NC-X3: :sign flips the sign of the correction term in the RMS-norm backward
const MUT = Ref(:none)

mutable struct Params{T}
    emb::Matrix{T}; wqkv::Vector{Matrix{T}}; wo::Vector{Matrix{T}}; wgu::Vector{Matrix{T}}; wd::Vector{Matrix{T}}
    lm::Matrix{T}; hinit::Vector{T}; linit::Vector{T}
end
Params{T}() where {T} = Params{T}(zeros(T, H, V), [zeros(T, 3H, H) for _ in 1:NL], [zeros(T, H, H) for _ in 1:NL],
                                  [zeros(T, 2IM, H) for _ in 1:NL], [zeros(T, H, IM) for _ in 1:NL], zeros(T, V, H), zeros(T, H), zeros(T, H))
plist(p::Params) = Any[p.emb, p.wqkv[1], p.wo[1], p.wgu[1], p.wd[1], p.wqkv[2], p.wo[2], p.wgu[2], p.wd[2], p.lm, p.hinit, p.linit]
const PNAMES = ["embed_tokens", "L0.qkv_proj", "L0.o_proj", "L0.gate_up_proj", "L0.down_proj",
                "L1.qkv_proj", "L1.o_proj", "L1.gate_up_proj", "L1.down_proj", "lm_head", "H_init", "L_init"]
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
"TrmC0's initialization order: embed_tokens, layer 0 (qkv, o, gate_up, down), layer 1, H_init, L_init; lm_head zero"
function init_params!(p::Params{Float32}, r)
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
init_params(r) = init_params!(Params{Float32}(), r)

"RoPE tables (S, HD), the official construction (TrmPort.RotaryEmbedding) in Float32"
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
"Scratch: every array is written before it is read in each call (GS-4 checks garbage-filled scratch gives bit-identical results);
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
                   z(), z(), z(), z(), z(), z(), [zeros(T, nb ? H : 0, nb ? 2IM : 0) for _ in 1:NL], 0)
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
    w.macs += bwd_macs(1) * B
    return dx
end
function call_bwd!(dres, w::Work, p, g, bf, dout)
    block_bwd!(w.tmp, w, bf[2], p, g, 2, dout)
    block_bwd!(dres, w, bf[1], p, g, 1, w.tmp)
end
function round_bwd!(w::Work, p, g, cfg::Cfg)
    call_bwd!(w.dzL, w, p, g, w.gr[cfg.Lc+1], w.dzH)
    copyto!(w.dzH0, w.dzL)
    for c in cfg.Lc:-1:1
        call_bwd!(w.dh0, w, p, g, w.gr[c], w.dzL)
        w.dzH0 .+= w.dh0; w.demb .+= w.dh0
        copyto!(w.dzL, w.dh0)
    end
end
@inline function dotcol(W, row, Z, col)
    T = eltype(Z); acc = zero(T)
    @inbounds for k in 1:H; acc += W[row, k] * Z[k, col]; end
    return acc
end
"5-class log-softmax of the masked position (Float64): (log-probabilities, the max, the normalizer)"
@inline function logits5(p::Params, zH, col, pos)
    rows = rows_for(pos)
    return ntuple(c -> Float64(dotcol(p.lm, rows[c], zH, col)), 5)
end
@inline function logsoftmax5(l::NTuple{5,Float64})
    mx = maximum(l); z = 0.0
    for c in 1:5; z += exp(l[c] - mx); end
    lse = mx + log(z)
    return ntuple(c -> l[c] - lse, 5)
end

struct GradRec{T}; zH0::Vector{Matrix{T}}; zL0::Vector{Matrix{T}}; end
GradRec{T}() where {T} = GradRec{T}(Matrix{T}[], Matrix{T}[])

"g <- d(loss)/d(params) for the batch (tok, tgt, msk (S, B)); loss = mean over ACT steps of the mean over every masked position of
the batch of the 5-class cross-entropy (nats). Returns the loss."
function grad!(g::Params{T}, p::Params{T}, w::Work{T}, cfg::Cfg, tok, tgt, msk; rec = nothing) where {T}
    B = w.B; size(tok, 2) == B || error("grad!: batch $(size(tok, 2)) != work $B")
    zero_params!(g)
    for a in w.gguT; fill!(a, 0); end
    nm = 0
    @inbounds for b in 1:B, s in 3:S; nm += msk[s, b] != 0; end
    nm > 0 || error("grad!: no masked position")
    ws = 1.0 / (cfg.hmax * nm)
    embed!(w, p, tok); init_carry!(w, p); fill!(w.demb, 0)
    L = 0.0
    for k in 1:cfg.hmax
        for _ in 1:cfg.Hc-1; h_round_ng!(w, p, cfg); end
        round_grad_fwd!(w, p, cfg)
        fill!(w.dzH, 0)
        @inbounds for b in 1:B, s in 3:S
            msk[s, b] == 0 && continue
            col = s + S * (b - 1); rows = rows_for(s); y = cls_of(s, tgt[s, b])
            lp = logsoftmax5(logits5(p, w.zH, col, s))
            L += -lp[y] * ws
            for c in 1:5
                G = T((exp(lp[c]) - (c == y ? 1.0 : 0.0)) * ws); rw = rows[c]
                for j in 1:H
                    g.lm[rw, j] += G * w.zH[j, col]
                    w.dzH[j, col] += G * p.lm[rw, j]
                end
            end
        end
        if rec !== nothing
            push!(rec.zH0, copy(w.zH0)); push!(rec.zL0, copy(w.zL0))
        end
        round_bwd!(w, p, g, cfg)
        if cfg.Hc == 1 && k == 1
            @inbounds for n in axes(w.dzH0, 2), j in 1:H; g.hinit[j] += w.dzH0[j, n]; g.linit[j] += w.dzL[j, n]; end
        end
    end
    es = sqrt(T(H))
    @inbounds for b in 1:B, s in 1:S
        t = Int(tok[s, b]) + 1; n = s + S * (b - 1)
        for j in 1:H; g.emb[j, t] += es * w.demb[j, n]; end
    end
    for l in 1:NL; g.wgu[l] .+= transpose(w.gguT[l]); end
    return L
end
"GS-2: the loss as a function of the parameters with every detach point (z_H, z_L at each ACT step's gradient round) fixed"
function loss_fixed(p::Params{T}, w::Work{T}, cfg::Cfg, tok, tgt, msk, rec::GradRec{T}) where {T}
    B = w.B
    nm = 0
    for b in 1:B, s in 3:S; nm += msk[s, b] != 0; end
    ws = 1.0 / (cfg.hmax * nm)
    embed!(w, p, tok)
    L = 0.0
    for k in 1:cfg.hmax
        if cfg.Hc == 1 && k == 1
            init_carry!(w, p)
        else
            copyto!(w.zH, rec.zH0[k]); copyto!(w.zL, rec.zL0[k])
        end
        h_round_ng!(w, p, cfg)
        for b in 1:B, s in 3:S
            msk[s, b] == 0 && continue
            lp = logsoftmax5(logits5(p, w.zH, s + S * (b - 1), s))
            L += -lp[cls_of(s, tgt[s, b])] * ws
        end
    end
    return L
end
lr_at(lr, t; warm = 50) = t <= warm ? lr * t / warm : lr
"AdamATan2 (TrmC0.adam_step!, wd 0 on every array); m, v the moments, t the update count after this update"
function adam_step!(p::Params{T}, g::Params{T}, mo::Vector{Array{T}}, vo::Vector{Array{T}}, t::Int, lr, wd;
                    a = 1.27, b = 1.0, b1 = 0.9, b2 = 0.95, warm = 50) where {T}
    eta = lr_at(lr, t; warm = warm)
    bc1 = T(1 - b1^t); bc2 = T(1 - b2^t)
    B1 = T(b1); B2 = T(b2); C1 = T(1 - b1); C2 = T(1 - b2); A = T(eta * a); Bb = T(b)
    dec = T(1 - eta * wd)
    for (i, (th, gr)) in enumerate(zip(plist(p), plist(g)))
        m = mo[i]; v = vo[i]
        @inbounds for j in eachindex(th)
            gj = gr[j]
            m[j] = B1 * m[j] + C1 * gj
            v[j] = B2 * v[j] + C2 * gj * gj
            mh = m[j] / bc1; vh = v[j] / bc2
            th[j] = th[j] * dec - A * atan(mh, Bb * sqrt(vh))
        end
    end
end
function sgd_step!(p::Params{T}, g::Params{T}, lr, wd) where {T}
    L = T(lr); dec = T(1 - lr * wd)
    for (th, gr) in zip(plist(p), plist(g))
        @inbounds for j in eachindex(th); th[j] = th[j] * dec - L * gr[j]; end
    end
end
final_state!(w::Work, p, cfg::Cfg, tok) = (embed!(w, p, tok); init_carry!(w, p); for _ in 1:cfg.hmax, _ in 1:cfg.Hc; h_round_ng!(w, p, cfg); end)
"LP[c, s, b] = natural log-probability of class c at the masked position s of column b (0 at unmasked positions)"
function predict!(LP::Array{Float64,3}, w::Work{T}, p::Params{T}, cfg::Cfg, tok, msk) where {T}
    final_state!(w, p, cfg, tok)
    fill!(LP, 0.0)
    @inbounds for b in 1:w.B, s in 3:S
        msk[s, b] == 0 && continue
        lp = logsoftmax5(logits5(p, w.zH, s + S * (b - 1), s))
        for c in 1:5; LP[c, s, b] = lp[c]; end
    end
    return LP
end

end # module TrmS93

const TS = TrmS93

"the meta area (64 B, the common layout of every model)"
mutable struct Meta
    rng_state::UInt32; blk_len::UInt32; ring_head::UInt32; ring_len::UInt32; step_cnt::UInt64; fifo_clock::UInt64; reserved_zero::NTuple{32,UInt8}
end
Meta() = Meta(0x00000000, 0x00000000, 0x00000000, 0x00000000, 0x0000000000000000, 0x0000000000000000, ntuple(_ -> 0x00, 32))
meta_bytes(m::Meta) = vcat(reinterpret(UInt8, [htol(m.rng_state), htol(m.blk_len), htol(m.ring_head), htol(m.ring_len)]),
                           reinterpret(UInt8, [htol(m.step_cnt), htol(m.fifo_clock)]), collect(m.reserved_zero))
const CFG_OF = Dict(:TRM => TS.CFG_TRM, :X1 => TS.CFG_1X1)

"a TRM / 1x1 learner. Ledgered: p (weights), mo/vo (AdamATan2 moments, empty for SGD), the ring (64 examples, 2A only), the pending
block (3 examples), meta, pad (empty; NC-X1's injection). Not ledgered (scratch, written before read, or meters): g, the Work buffers,
the batch buffers, lp, ops_*."
mutable struct TrmModel
    name::String; cfg::TS.Cfg; adam::Bool; replay::Bool
    p::TS.Params{Float32}; mo::Vector{Array{Float32}}; vo::Vector{Array{Float32}}
    rtok::Matrix{UInt8}; rtgt::Matrix{UInt8}; rmsk::Matrix{UInt8}
    ptok::Matrix{UInt8}; ptgt::Matrix{UInt8}; pmsk::Matrix{UInt8}
    meta::Meta; pad::Vector{UInt8}
    g::TS.Params{Float32}; w1::TS.Work{Float32}; wb::TS.Work{Float32}; we::TS.Work{Float32}
    btok::Matrix{UInt8}; btgt::Matrix{UInt8}; bmsk::Matrix{UInt8}; lp::Array{Float64,3}
    ops_pred::Int; ops_bwd::Int; ops_upd::Int; ops_tbl::Int
end
const EVAL_B = 16
function TrmModel(name, cfg::TS.Cfg, adam::Bool, replay::Bool, p0::TS.Params{Float32}, ring_seed::UInt32)
    p = TS.copy_params(p0)
    mo = adam ? Array{Float32}[zero(a) for a in TS.plist(p)] : Array{Float32}[]
    vo = adam ? Array{Float32}[zero(a) for a in TS.plist(p)] : Array{Float32}[]
    nr = replay ? RING : 0
    meta = Meta(); replay && (meta.rng_state = ring_seed)
    return TrmModel(name, cfg, adam, replay, p, mo, vo, zeros(UInt8, S_, nr), zeros(UInt8, S_, nr), zeros(UInt8, S_, nr),
                    zeros(UInt8, S_, PEND_CAP), zeros(UInt8, S_, PEND_CAP), zeros(UInt8, S_, PEND_CAP), meta, UInt8[],
                    TS.Params{Float32}(), TS.Work{Float32}(1, 0), TS.Work{Float32}(BATCH, cfg.Lc + 1), TS.Work{Float32}(EVAL_B, 0),
                    zeros(UInt8, S_, BATCH), zeros(UInt8, S_, BATCH), zeros(UInt8, S_, BATCH), zeros(Float64, 5, S_, 1), 0, 0, 0, 0)
end
arr_bytes(a::AbstractArray) = sizeof(eltype(a)) * length(a)
function ledger(m::TrmModel)
    wts = sum(arr_bytes, TS.plist(m.p)); mom = sum(arr_bytes, m.mo; init = 0) + sum(arr_bytes, m.vo; init = 0)
    ring = arr_bytes(m.rtok) + arr_bytes(m.rtgt) + arr_bytes(m.rmsk); pend = arr_bytes(m.ptok) + arr_bytes(m.ptgt) + arr_bytes(m.pmsk)
    met = length(meta_bytes(m.meta)); pad = arr_bytes(m.pad)
    return (weights = wts, moments = mom, ring = ring, pending = pend, meta = met, pad = pad, total = wts + mom + ring + pend + met + pad)
end
function state_bytes(m::TrmModel)
    io = IOBuffer()
    for a in TS.plist(m.p); write(io, htol.(vec(a))); end
    for a in m.mo; write(io, htol.(vec(a))); end
    for a in m.vo; write(io, htol.(vec(a))); end
    for a in (m.rtok, m.rtgt, m.rmsk, m.ptok, m.ptgt, m.pmsk); write(io, vec(a)); end
    write(io, meta_bytes(m.meta)); write(io, m.pad)
    return take!(io)
end
"predict_step: the agent's prediction at the masked positions from the masked input only (no target argument). Returns LP (5, 15)
natural log-probabilities (0 at unmasked positions)."
function predict_step(m::TrmModel, tok::AbstractVector{UInt8}, msk::AbstractVector{UInt8})
    w = m.w1; mac0 = w.macs
    TS.predict!(m.lp, w, m.p, m.cfg, reshape(tok, S_, 1), reshape(msk, S_, 1))
    m.ops_pred += w.macs - mac0
    return view(m.lp, :, :, 1)
end
"batched read-only prediction for the evaluation suites (no state change; the Work meter is not added to ops_pred)"
function predict_many(m::TrmModel, tok::Matrix{UInt8}, msk::Matrix{UInt8})
    N = size(tok, 2); out = zeros(Float64, 5, S_, N); w = m.we; B = EVAL_B
    lp = zeros(Float64, 5, S_, B); tb = zeros(UInt8, S_, B); mb = zeros(UInt8, S_, B)
    for c0 in 1:B:N
        n = min(B, N - c0 + 1)
        for b in 1:B
            j = c0 + min(b, n) - 1
            tb[:, b] .= view(tok, :, j); mb[:, b] .= view(msk, :, j)
        end
        TS.predict!(lp, w, m.p, m.cfg, tb, mb)
        out[:, :, c0:c0+n-1] .= view(lp, :, :, 1:n)
    end
    return out
end
"learn!: the example arrives after scoring. The first 3 of a block wait in the pending buffer; the 4th triggers one update (2B: the
block; 2A: the block written into the ring, then 1 of the block + 3 from the ring), and the pending buffer is cleared."
function learn!(m::TrmModel, tok::AbstractVector{UInt8}, tgt::AbstractVector{UInt8}, msk::AbstractVector{UInt8})
    mt = m.meta
    if mt.blk_len < PEND_CAP
        j = Int(mt.blk_len) + 1
        m.ptok[:, j] .= tok; m.ptgt[:, j] .= tgt; m.pmsk[:, j] .= msk
        mt.blk_len += 0x00000001
        return false
    end
    bt = m.btok; bg = m.btgt; bm = m.bmsk
    for j in 1:PEND_CAP; bt[:, j] .= view(m.ptok, :, j); bg[:, j] .= view(m.ptgt, :, j); bm[:, j] .= view(m.pmsk, :, j); end
    bt[:, BLK] .= tok; bg[:, BLK] .= tgt; bm[:, BLK] .= msk
    if m.replay
        h = Int(mt.ring_head)
        for j in 1:BLK
            m.rtok[:, h+j] .= view(bt, :, j); m.rtgt[:, h+j] .= view(bg, :, j); m.rmsk[:, h+j] .= view(bm, :, j)
        end
        mt.ring_head = UInt32(mod(h + BLK, RING)); mt.ring_len = UInt32(min(Int(mt.ring_len) + BLK, RING))
        r = Mulberry(mt.rng_state)
        i1 = floor(Int, r() * BLK) + 1
        js = ntuple(_ -> floor(Int, r() * Int(mt.ring_len)) + 1, 3)
        mt.rng_state = r.s
        # the latest block's example first, then the 3 ring draws (read from the ring after the write)
        t1 = bt[:, i1]; g1 = bg[:, i1]; m1 = bm[:, i1]
        bt[:, 1] .= t1; bg[:, 1] .= g1; bm[:, 1] .= m1
        for (k, j) in enumerate(js)
            bt[:, k+1] .= view(m.rtok, :, j); bg[:, k+1] .= view(m.rtgt, :, j); bm[:, k+1] .= view(m.rmsk, :, j)
        end
    end
    w = m.wb; mac0 = w.macs
    TS.grad!(m.g, m.p, w, m.cfg, bt, bg, bm)
    m.ops_bwd += w.macs - mac0
    mt.step_cnt += 0x0000000000000001
    if m.adam
        TS.adam_step!(m.p, m.g, m.mo, m.vo, Int(mt.step_cnt), ADAM_LR, ADAM_WD; a = ADAM_A, b = ADAM_B, b1 = ADAM_B1, b2 = ADAM_B2, warm = WARM)
    else
        TS.sgd_step!(m.p, m.g, SGD_LR, SGD_WD)
    end
    m.ops_upd += TS.nparams(m.p)
    TS.zero_params!(m.g)
    fill!(m.ptok, 0); fill!(m.ptgt, 0); fill!(m.pmsk, 0); mt.blk_len = 0x00000000
    return true
end
"NC_REINIT: the weights of the learned model replaced in place by the truncated-normal init of the stream r (REINIT_SKIP: NC-X7)"
const REINIT_SKIP = Ref(false)
reinit!(m::TrmModel, r) = (REINIT_SKIP[] || TS.init_params!(m.p, r); m)

# TABL_MATCHED (spec §2.2): 8300 slots of (key::UInt64, stamp::UInt32, counts 5 x Float32); T_MODE 1..220, T_UNI 221..6020,
# T_PAIR 6021..8300 (FIFO by meta fifo_clock). pidx: the derived key -> slot index of T_PAIR (recomputable from key).
const V_PAIRS = ((3, 4), (4, 5), (3, 5))
const A_PAIRS = ((12, 13), (12, 14), (12, 15), (13, 14), (13, 15), (14, 15))
const UNI0 = MODE_SLOTS; const PAIR0 = MODE_SLOTS + UNI_SLOTS
mutable struct TablModel
    name::String; key::Vector{UInt64}; stamp::Vector{UInt32}; cnt::Matrix{Float32}; meta::Meta; pad::Vector{UInt8}
    pidx::Dict{UInt64,Int}; lp::Matrix{Float64}; acc::Vector{Float64}
    ops_pred::Int; ops_bwd::Int; ops_upd::Int; ops_tbl::Int
end
TablModel(name = "TABL_MATCHED") = TablModel(name, zeros(UInt64, N_SLOTS), zeros(UInt32, N_SLOTS), zeros(Float32, 5, N_SLOTS), Meta(), UInt8[],
                                             Dict{UInt64,Int}(), zeros(Float64, 5, S_), zeros(Float64, 5), 0, 0, 0, 0)
ledger(m::TablModel) = (slots = arr_bytes(m.key) + arr_bytes(m.stamp) + arr_bytes(m.cnt), meta = length(meta_bytes(m.meta)), pad = arr_bytes(m.pad),
                        total = arr_bytes(m.key) + arr_bytes(m.stamp) + arr_bytes(m.cnt) + length(meta_bytes(m.meta)) + arr_bytes(m.pad))
function state_bytes(m::TablModel)
    io = IOBuffer()
    write(io, htol.(m.key)); write(io, htol.(m.stamp)); write(io, htol.(vec(m.cnt))); write(io, meta_bytes(m.meta)); write(io, m.pad)
    return take!(io)
end
@inline tcls(pos, t) = Int(t) - (pos <= 11 ? 8 : 14)            # 0..4
@inline packkey(kind, u, g, pos, k1, t1, k2, t2) = (UInt64(kind) << 56) | (UInt64(u) << 52) | (UInt64(g) << 48) | (UInt64(pos) << 40) |
                                                   (UInt64(k1) << 32) | (UInt64(t1) << 24) | (UInt64(k2) << 16) | (UInt64(t2) << 8) | 0x01
@inline mode_slot(u, g, pos) = 1 + (u * 4 + g) * 13 + (pos - 3)
@inline uni_slot(u, g, pos, k, c) = pos >= 12 ? UNI0 + 1 + ((((u * 4 + g) * 4 + (pos - 12)) * 9 + (k - 3)) * 5 + c) :
                                                UNI0 + 2880 + 1 + ((((u * 4 + g) * 9 + (pos - 3)) * 4 + (k - 12)) * 5 + c)
@inline function addlogq!(acc, cnt, slot)
    s = 0.0
    for c in 1:5; s += Float64(cnt[c, slot]); end
    for c in 1:5; acc[c] += log((Float64(cnt[c, slot]) + 0.5) / (s + 2.5)); end
end
function predict_step(m::TablModel, tok::AbstractVector{UInt8}, msk::AbstractVector{UInt8})
    LP = m.lp; fill!(LP, 0.0); acc = m.acc
    u = Int(tok[1]); g = Int(tok[2]) - 4
    for pos in 3:S_
        msk[pos] == 0 && continue
        fill!(acc, 0.0); n = 0
        prs = pos <= 11 ? A_PAIRS : V_PAIRS
        for (k1, k2) in prs
            (msk[k1] == 0 && msk[k2] == 0) || continue
            m.ops_tbl += 1
            sl = get(m.pidx, packkey(3, u, g, pos, k1, tok[k1], k2, tok[k2]), 0)
            sl == 0 && continue
            addlogq!(acc, m.cnt, sl); n += 1
        end
        if n == 0
            for k in (pos <= 11 ? APOS : VPOS)
                msk[k] == 0 || continue
                m.ops_tbl += 1
                sl = uni_slot(u, g, pos, k, tcls(k, tok[k]))
                m.key[sl] == packkey(2, u, g, pos, k, tok[k], 0, 0) || continue
                addlogq!(acc, m.cnt, sl); n += 1
            end
        end
        if n == 0
            m.ops_tbl += 1
            sl = mode_slot(u, g, pos)
            if m.key[sl] == packkey(1, u, g, pos, 0, 0, 0, 0)
                addlogq!(acc, m.cnt, sl); n = 1
            else
                for c in 1:5; LP[c, pos] = log(0.2); end
                continue
            end
        end
        l = ntuple(c -> acc[c] / n, 5)
        mx = maximum(l); z = 0.0
        for c in 1:5; z += exp(l[c] - mx); end
        lse = mx + log(z)
        for c in 1:5; LP[c, pos] = l[c] - lse; end
    end
    return LP
end
function predict_many(m::TablModel, tok::Matrix{UInt8}, msk::Matrix{UInt8})
    N = size(tok, 2); out = zeros(Float64, 5, S_, N); o0 = m.ops_tbl
    for j in 1:N; out[:, :, j] .= predict_step(m, view(tok, :, j), view(msk, :, j)); end
    m.ops_tbl = o0
    return out
end
@inline function tbump!(m::TablModel, sl, key, y)
    if m.key[sl] != key
        m.key[sl] = key; m.stamp[sl] = UInt32(m.meta.step_cnt % 0x100000000); m.cnt[:, sl] .= 0f0
    end
    m.cnt[y, sl] += 1f0; m.ops_tbl += 1
end
function learn!(m::TablModel, tok::AbstractVector{UInt8}, tgt::AbstractVector{UInt8}, msk::AbstractVector{UInt8})
    u = Int(tok[1]); g = Int(tok[2]) - 4
    for pos in 3:S_
        msk[pos] == 0 && continue
        y = tcls(pos, tgt[pos]) + 1
        tbump!(m, mode_slot(u, g, pos), packkey(1, u, g, pos, 0, 0, 0, 0), y)
        for k in (pos <= 11 ? APOS : VPOS)
            msk[k] == 0 || continue
            tbump!(m, uni_slot(u, g, pos, k, tcls(k, tok[k])), packkey(2, u, g, pos, k, tok[k], 0, 0), y)
        end
        for (k1, k2) in (pos <= 11 ? A_PAIRS : V_PAIRS)
            (msk[k1] == 0 && msk[k2] == 0) || continue
            key = packkey(3, u, g, pos, k1, tok[k1], k2, tok[k2])
            sl = get(m.pidx, key, 0)
            if sl == 0
                fc = m.meta.fifo_clock
                sl = PAIR0 + Int(fc % UInt64(PAIR_SLOTS)) + 1
                old = m.key[sl]; old != 0 && delete!(m.pidx, old)
                m.key[sl] = key; m.stamp[sl] = UInt32(fc % 0x100000000); m.cnt[:, sl] .= 0f0
                m.pidx[key] = sl; m.meta.fifo_clock = fc + 0x0000000000000001
            end
            m.cnt[y, sl] += 1f0; m.ops_tbl += 1
        end
    end
    m.meta.step_cnt += 0x0000000000000001
    return true
end
pidx_rebuild(m::TablModel) = Dict{UInt64,Int}(m.key[s] => s for s in PAIR0+1:N_SLOTS if m.key[s] != 0)
# ==== AGENT BLOCK END ====

# ================================================================ the harness: arms, the online loop, the suites
const ARMS = [
    (name = "TRM_2B_SGD", kind = :TRM, adam = false, replay = false),
    (name = "TRM_2B_ADAM", kind = :TRM, adam = true, replay = false),
    (name = "TRM_2A_SGD", kind = :TRM, adam = false, replay = true),
    (name = "TRM_2A_ADAM", kind = :TRM, adam = true, replay = true),
    (name = "TRM_1X1_2B_ADAM", kind = :X1, adam = true, replay = false),
    (name = "TRM_1X1_2A_ADAM", kind = :X1, adam = true, replay = true),
    (name = "TABL_MATCHED", kind = :TABL, adam = false, replay = false),
]
const ARM_NAMES = [a.name for a in ARMS]
arm_of(name) = only(a for a in ARMS if a.name == name)
const JOBS = vcat(ARM_NAMES, ["SHUF_TRM_2B_ADAM", "SHUF_TRM_2A_ADAM"])
const EXPECTED_LEDGER = Dict("TRM_2B_SGD" => 87_495, "TRM_2B_ADAM" => 262_087, "TRM_2A_SGD" => 90_375, "TRM_2A_ADAM" => 264_967,
                             "TRM_1X1_2B_ADAM" => 262_087, "TRM_1X1_2A_ADAM" => 264_967, "TABL_MATCHED" => 265_664)
init_weights(s) = TS.init_params(mrng(TAG_INIT, s))
function make_model(a, s)
    a.kind === :TABL && return TablModel(a.name)
    return TrmModel(a.name, CFG_OF[a.kind], a.adam, a.replay, init_weights(s), a.replay ? derive_u32(TAG_RING, s) : 0x00000000)
end
state_sha(m) = bytes2hex(sha256(state_bytes(m)))
function check_ledger(m)
    l = ledger(m)
    l.total <= B_TOTAL || error("LEDGER: $(m.name) total $(l.total) B > B_total $(B_TOTAL) B ($(l))")
    l.meta == META_BYTES || error("LEDGER: $(m.name) meta $(l.meta) B != $(META_BYTES) B")
    all(==(0x00), m.meta.reserved_zero) || error("LEDGER: $(m.name) reserved_zero not zero")
    return l.total
end

# the scoring phase of one step; LEAK is NC-X2's injection (the step's target reaches the learner before the prediction)
const LEAK = Ref(false)
function score!(m, tok, tgt, msk)
    if LEAK[]
        if m isa TablModel
            learn!(m, tok, tgt, msk)
            return predict_step(m, tok, msk)
        else
            return predict_step(m, tgt, msk)
        end
    end
    return predict_step(m, tok, msk)
end
"mean bits over the masked positions"
function step_bits(LP, tgt, msk)
    s = 0.0; n = 0
    for pos in 3:S_
        msk[pos] == 0 && continue
        s += -LP[tcls(pos, tgt[pos])+1, pos] / log(2); n += 1
    end
    return s / n
end
"the online prequential loop over steps t1..t2 of env; every step: score (no target), loss, learn, ledger check"
function online!(m, env, t1, t2; preq = nothing, times = nothing)
    for t in t1:t2
        tok = view(env.tok, :, t); tgt = view(env.tgt, :, t); msk = view(env.msk, :, t)
        a = time_ns()
        LP = score!(m, tok, tgt, msk)
        b = time_ns()
        x = step_bits(LP, tgt, msk)
        isfinite(x) || error("NONFINITE: $(m.name) step $t prequential loss $x")
        preq === nothing || (preq[t] = x)
        learn!(m, tok, tgt, msk)
        c = time_ns()
        check_ledger(m)
        if times !== nothing; times[1] += (b - a) / 1e9; times[2] += (c - b) / 1e9; end
    end
end

# evaluation suites (spec §3.1): 3 columns per case: MASK_A (light shown), MASK_V (sound shown), all masked
struct Suite; tok::Matrix{UInt8}; msk::Matrix{UInt8}; tgt::Matrix{UInt8}; n::Int; end
function make_suite(cases)
    n = length(cases); tok = zeros(UInt8, S_, 3n); msk = zeros(UInt8, S_, 3n); tgt = zeros(UInt8, S_, 3n)
    for (i, (u, g, xv, xa)) in enumerate(cases)
        for k in 1:3
            c = 3(i - 1) + k
            tgt[1, c] = UInt8(u); tgt[2, c] = UInt8(4 + g)
            for j in 1:9; tgt[2+j, c] = xv[j]; end
            for j in 1:4; tgt[11+j, c] = xa[j]; end
            for p in 3:S_
                masked = k == 1 ? p >= 12 : k == 2 ? p <= 11 : true
                msk[p, c] = masked ? 0x01 : 0x00
                tok[p, c] = masked ? (p <= 11 ? V_MSK : A_MSK) : tgt[p, c]
            end
            tok[1, c] = tgt[1, c]; tok[2, c] = tgt[2, c]
        end
    end
    return Suite(tok, msk, tgt, n)
end
const UG = [(u, g) for u in 0:3 for g in 0:3]
heldout_suite(P; shift = 0) = make_suite([(u, g, frameV(P, z), frameA(P, mode_of(P, u, g), z; shift = shift)) for z in ZHELD for (u, g) in UG])
train_suite(P) = make_suite([(m, gstar(P), frameV(P, z), frameA(P, mode_of(P, m, gstar(P)), z)) for z in ZTRAIN for m in 0:3])
silence_suite() = make_suite([(u, g, VSILF, ASILF) for (u, g) in UG])
shufpair_suite(P) = make_suite([(u, g, frameV(P, ZHELD[i]), frameA(P, mode_of(P, u, g), ZHELD[mod(i, 16)+1])) for i in 1:16 for (u, g) in UG])
const METRICS = (:dva, :dav, :dbi, :nll_va, :nll_av, :nll_a_all, :nll_v_all, :acc_va, :acc_av, :frame_va, :frame_av)
"per-seed means over the suite's cases"
function suite_metrics(LP, su::Suite)
    L2 = log(2); acc = zeros(Float64, length(METRICS))
    for i in 1:su.n
        cA = 3i - 2; cV = 3i - 1; cN = 3i
        dva = 0.0; nva = 0.0; naa = 0.0; ava = 0; fva = true
        for j in APOS
            y = tcls(j, su.tgt[j, cA]) + 1
            lc = LP[y, j, cA] / L2; la = LP[y, j, cN] / L2
            dva += lc - la; nva -= lc; naa -= la
            am = argmax(view(LP, :, j, cA)); ava += am == y; fva &= am == y
        end
        dav = 0.0; nav = 0.0; nvv = 0.0; aav = 0; fav = true
        for j in VPOS
            y = tcls(j, su.tgt[j, cV]) + 1
            lc = LP[y, j, cV] / L2; la = LP[y, j, cN] / L2
            dav += lc - la; nav -= lc; nvv -= la
            am = argmax(view(LP, :, j, cV)); aav += am == y; fav &= am == y
        end
        dva /= 4; dav /= 9
        v = (dva, dav, 0.5 * (dva + dav), nva / 4, nav / 9, naa / 4, nvv / 9, ava / 4, aav / 9, Float64(fva), Float64(fav))
        acc .+= v
    end
    acc ./= su.n
    r = NamedTuple{METRICS}(Tuple(acc))
    all(isfinite, acc) || error("NONFINITE: suite metrics $(r)")
    return r
end
function eval_model(m, su::Suite)
    d0 = state_sha(m)
    LP = predict_many(m, su.tok, su.msk)
    state_sha(m) == d0 || error("EVAL: $(m.name) state changed during evaluation")
    return suite_metrics(LP, su)
end
evalstr(x::NamedTuple) = join(["$(k)=$(bytes2hex(reinterpret(UInt8, [htol(Float64(getfield(x, k)))])))" for k in keys(x)], ",")

"One job of one seed (spec §2.3, §3): the online training (6000 steps) and the stopped-learning suites; the ADAM jobs add NC_PRETRAIN
(2B only), NC_REINIT and the E4 reversal; the SHUF jobs train on the SHUF_PAIR environment and are evaluated on the real suites."
function run_job(s::Int, job::String; T::Int = T_TRAIN, rev::Bool = true)
    check_seed(s)
    t0 = time()
    shuf = startswith(job, "SHUF_")
    a = arm_of(shuf ? job[6:end] : job)
    P = make_partner(s)
    env = build_env(s; shuf = shuf)
    m = make_model(a, s)
    preq = zeros(Float64, T); times = zeros(2)
    online!(m, env, 1, T; preq = preq, times = times)
    t1 = time()
    HO = heldout_suite(P); TR = train_suite(P); SI = silence_suite()
    ev = Dict{String,Any}()
    ev["heldout"] = eval_model(m, HO); ev["train"] = eval_model(m, TR); ev["silence"] = eval_model(m, SI)
    shuf && (ev["shufpair"] = eval_model(m, shufpair_suite(P)))
    led = ledger(m); dig = state_sha(m)
    tail = T >= T_TRAIN ? sum(preq[T_TRAIN-599:T_TRAIN]) / 600 : sum(preq[max(1, T - 599):T]) / min(T, 600)
    ops = (pred = m.ops_pred, bwd = m.ops_bwd, upd = m.ops_upd, tbl = m.ops_tbl)
    extra = Dict{String,Any}()
    if !shuf && a.adam && a.kind === :TRM
        if a.name == "TRM_2B_ADAM"
            m0 = make_model(a, s)
            extra["NC_PRETRAIN"] = Dict("heldout" => eval_model(m0, HO), "silence" => eval_model(m0, SI), "digest" => state_sha(m0))
        end
        mr = deepcopy(m)
        reinit!(mr, mrng(TAG_REINIT, s))
        fresh = TS.init_params(mrng(TAG_REINIT, s))
        all(i -> TS.plist(mr.p)[i] == TS.plist(fresh)[i], eachindex(TS.plist(fresh))) || error("REINIT: $(a.name) $s weights after reinit != init(S93_0_REINIT)")
        TS.plist(mr.p)[2] != TS.plist(m.p)[2] || error("REINIT: $(a.name) $s weights after reinit equal the learned weights")
        extra["NC_REINIT"] = Dict("heldout" => eval_model(mr, HO), "weights_sha" => bytes2hex(sha256(reduce(vcat, [reinterpret(UInt8, htol.(vec(x))) for x in TS.plist(mr.p)]))))
        if rev && T == T_TRAIN
            HN = heldout_suite(P; shift = 1)
            curve = Pair{Int,Float64}[0 => eval_model(m, HN).dbi]
            for k in 1:(T_REV÷REV_EVERY)
                online!(m, env, T_TRAIN + (k - 1) * REV_EVERY + 1, T_TRAIN + k * REV_EVERY)
                push!(curve, k * REV_EVERY => eval_model(m, HN).dbi)
            end
            extra["E4"] = Dict("curve" => curve, "orig_dbi" => ev["heldout"].dbi, "digest_after" => state_sha(m))
        end
    end
    es = join([evalstr(ev[k]) for k in sort(collect(keys(ev)))], ";")
    for k in sort(collect(keys(extra)))
        x = extra[k]
        es *= ";" * k * ":" * (k == "E4" ? join(["$(p[1])=$(bytes2hex(reinterpret(UInt8, [htol(p[2])])))" for p in x["curve"]], ",") * "," * x["digest_after"] :
                               evalstr(x["heldout"]) * (haskey(x, "digest") ? "," * x["digest"] : "") * (haskey(x, "weights_sha") ? "," * x["weights_sha"] : ""))
    end
    isfinite(tail) || error("NONFINITE: $job $s tail $tail")
    return (seed = s, job = job, arm = a.name, shuf = shuf, ev = ev, extra = extra, tail = tail, ops = ops, ledger = led.total,
            digest = dig, evalsha = bytes2hex(sha256(es)), t_score = times[1], t_learn = times[2], t_eval = time() - t1, t_total = time() - t0)
end
dig_line(r) = "DIG $(r.seed) $(r.job) $(r.digest) $(r.evalsha)"

"dynamic task queue over the Julia threads; (ok, result-or-message) per job, in job order"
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
function frozen93(; read_lines = read_lines_lab, read_text = read_text_lab, sha = filesha)
    ls = [l for l in clean_lines(read_lines(FREEZE)) if !isempty(l)]
    length(ls) == 2 || error("FROZEN: $(FREEZE) has $(length(ls)) lines (2 expected)")
    rec = Set([(String(split(l)[2]), String(split(l)[1])) for l in ls])
    rec == Set(FROZEN) || error("FROZEN: $(FREEZE) entries $(rec) != $(FROZEN)")
    for (p, h) in FROZEN
        (x = sha(p)) == h || error("FROZEN: SHA-256 of $p is $x, frozen $h")
    end
    t = TOML.parse(read_text(FROZEN[1][1]))
    m = t["meta"]; b = t["task_and_budget"]; g = t["gate_priority"]
    ok = m["experiment"] == "S93-0" && m["branch"] == "AUE-1st" && m["phenomenal_claim"] == ":not_certified" &&
         m["eval_seeds_start"] == first(EVAL_SEEDS) && m["eval_seeds_end"] == last(EVAL_SEEDS) && m["eval_seed_count"] == 16 &&
         m["test_seeds"] == collect(TEST_SEEDS) && m["det_rep_seeds"] == DET_SEEDS &&
         b["seq_len"] == S_ && b["vocab_size"] == V_ && b["hidden_dim"] == H_ && b["num_heads"] == NH_ && b["head_dim"] == HD_ &&
         b["inter_dim"] == IM_ && b["num_layers"] == NL_ && b["trm_cfg"] == [TS.CFG_TRM.Hc, TS.CFG_TRM.Lc, TS.CFG_TRM.hmax] &&
         b["ctrl_1x1_cfg"] == [TS.CFG_1X1.Hc, TS.CFG_1X1.Lc, TS.CFG_1X1.hmax] && b["n_params_exact"] == N_PARAMS &&
         b["b_total_bytes"] == B_TOTAL && b["meta_bytes"] == META_BYTES && b["tabl_total_slots"] == N_SLOTS &&
         b["tabl_mode_slots"] == MODE_SLOTS && b["tabl_uni_slots"] == UNI_SLOTS && b["tabl_pair_slots"] == PAIR_SLOTS &&
         b["t_train"] == T_TRAIN && b["blk"] == BLK && b["batch"] == BATCH && b["ring_size"] == RING && b["p_silence"] == P_SILENCE &&
         b["mask_probs"] == collect(MASK_PROBS) && b["t_rev_diag"] == T_REV && b["adam_lr"] == ADAM_LR && b["sgd_lr"] == SGD_LR &&
         g["required_nc_ids"] == NC_IDS && g["exact_once_per_id"] == true &&
         t["predictions"]["E1"]["min_median_delta_va_bits"] == E1_MED && t["predictions"]["E1"]["min_median_delta_av_bits"] == E1_MED &&
         t["predictions"]["E1"]["min_positive_seeds"] == E1_POS && t["predictions"]["E1"]["min_wins_vs_each_nc"] == E1_NCW &&
         t["predictions"]["E1"]["min_median_delta_silence_bits"] == E1_SIL && t["predictions"]["E1"]["ties_count_as_win"] == false &&
         t["predictions"]["E2"]["single_arm_min_wins_adam_vs_sgd"] == E2_WINS && t["predictions"]["E2"]["select_2a_min_median_diff_bits"] == SEL_MED &&
         t["predictions"]["E2"]["select_2a_min_wins_heldout"] == SEL_WH && t["predictions"]["E2"]["select_2a_min_wins_train"] == SEL_WT &&
         t["predictions"]["E3"]["min_wins_vs_tabl"] == E3_TW && t["predictions"]["E3"]["min_median_diff_vs_tabl_bits"] == E3_TM &&
         t["predictions"]["E3"]["min_wins_vs_1x1"] == E3_XW && t["predictions"]["E3"]["min_median_diff_vs_1x1_bits"] == E3_XM &&
         t["predictions"]["E0"]["require_det_matches"] == 4 && t["predictions"]["E4"]["outside_gate"] == true
    ok || error("FROZEN: predictions.toml fields differ from the constants of this script")
    return true
end
const E1_MED = 0.20; const E1_POS = 14; const E1_NCW = 14; const E1_SIL = 0.20
const E2_WINS = 13; const SEL_MED = 0.10; const SEL_WH = 12; const SEL_WT = 12
const E3_TW = 14; const E3_TM = 0.15; const E3_XW = 12; const E3_XM = 0.05

# ================================================================ GS-1 (G-IDENT)
"(i) the value frequencies of the 9 light cells and 4 sound slots: (12,12,12,12) on Z_train and (4,4,4,4) on Z_heldout, per base
value and per token of every partner mode"
function freq_check(Ps::Vector{Partner})
    cnt(f, Z, n) = all(i -> all(v -> count(z -> f(z)[i] == v, Z) == n, 0:3), 1:length(f(Z[1])))
    chk(length(ZTRAIN) == 48 && length(ZHELD) == 16, "GS-1: split sizes $(length(ZTRAIN)) / $(length(ZHELD))")
    chk(cnt(vbase, ZTRAIN, 12) && cnt(vbase, ZHELD, 4), "GS-1: light cell base frequencies")
    chk(cnt(wvec, ZTRAIN, 12) && cnt(wvec, ZHELD, 4), "GS-1: sound slot base frequencies")
    chk(all(c -> mod(c[1], 2) != 1 || mod(c[2], 2) != 0 || mod(c[3], 2) != 1, VCOEF), "GS-1: a light cell coefficient = (1,0,1) mod 2")
    chk(all(!iszero, VCOEF[6]) && all(!iszero, VCOEF[7]), "GS-1: cells (2,3) / (3,1) do not depend on all 3 variables")
    for P in Ps, m in 0:3
        fa(z) = Int.(frameA(P, m, z)); fv(z) = Int.(frameV(P, z))
        tc(f, Z, n) = all(i -> all(v -> count(z -> f(z)[i] == v, Z) == n, unique(f(z)[i] for z in ZALL)), 1:length(f(Z[1])))
        chk(tc(fv, ZTRAIN, 12) && tc(fv, ZHELD, 4) && tc(fa, ZTRAIN, 12) && tc(fa, ZHELD, 4), "GS-1: token frequencies of a partner mode")
    end
    return true
end
"(ii) every candidate of the family (rho_V, rho_A, alpha, beta, distinct (r_m, c_m)) consistent with the observable (u, g, X_V, X_A) of
the training states x 16 (u, g) (latent z, m not used) predicts the held-out states x 16 (u, g) exactly in both directions"
function ident_proof(P::Partner; trainpred = z -> zkey(z) != 3)
    Ztr = [z for z in ZALL if trainpred(z)]; Zho = [z for z in ZALL if !trainpred(z)]
    obs = [(u, g, frameV(P, z), frameA(P, mode_of(P, u, g), z)) for z in Ztr for (u, g) in UG]
    hob = [(u, g, frameV(P, z), frameA(P, mode_of(P, u, g), z)) for z in Zho for (u, g) in UG]
    decV(pv, xv) = begin
        xs = ntuple(i -> Int(xv[i]) - 8, 3)
        all(x -> 0 <= x <= 3, xs) || return nothing
        z = ntuple(i -> findfirst(==(xs[i]), pv) - 1, 3)
        frameV_with(pv, z) == xv ? z : nothing
    end
    decA(pa, rc, xa) = begin
        ys = ntuple(j -> Int(xa[j]) - 14, 4)
        all(y -> 0 <= y <= 3, ys) || return nothing
        a = ntuple(j -> mod(findfirst(==(ys[j]), pa) - 1 - rc[2], 4), 4)       # a[j] = w[(j - 1 + r) mod 4 + 1]
        w = zeros(Int, 4)
        for j in 1:4; w[mod(j - 1 + rc[1], 4)+1] = a[j]; end
        w[4] == mod(w[1] + w[2] + w[3], 4) || return nothing
        z = (w[1], w[2], w[3])
        frameA_with(pa, rc, z) == xa ? z : nothing
    end
    cands = Tuple{Int,Int,Int,Int,NTuple{4,Int}}[]
    for (iv, pv) in enumerate(PERMS)
        zs = [decV(pv, o[3]) for o in obs]
        any(z -> z === nothing, zs) && continue
        for (ia, pa) in enumerate(PERMS)
            M = falses(length(obs), 16)
            for (oi, o) in enumerate(obs), k in 0:15
                M[oi, k+1] = frameA_with(pa, (k ÷ 4, k % 4), zs[oi]) == o[4]
            end
            for al in (1, 3), be in 0:3
                okm = trues(4, 16)
                for (oi, o) in enumerate(obs)
                    mm = mode_of(al, be, o[1], o[2]) + 1
                    for k in 1:16; okm[mm, k] &= M[oi, k]; end
                end
                Sm = [[k - 1 for k in 1:16 if okm[m, k]] for m in 1:4]
                for k0 in Sm[1], k1 in Sm[2], k2 in Sm[3], k3 in Sm[4]
                    allunique((k0, k1, k2, k3)) || continue
                    push!(cands, (iv, ia, al, be, (k0, k1, k2, k3)))
                end
            end
        end
    end
    truth = (findfirst(==(P.rhoV), PERMS), findfirst(==(P.rhoA), PERMS), P.alpha, P.beta, ntuple(m -> P.rc[m][1] * 4 + P.rc[m][2], 4))
    nbad = 0
    for (iv, ia, al, be, ks) in cands
        pv = PERMS[iv]; pa = PERMS[ia]; rcs = ntuple(m -> (ks[m] ÷ 4, ks[m] % 4), 4)
        for (u, g, xv, xa) in hob
            rc = rcs[mode_of(al, be, u, g)+1]
            zv = decV(pv, xv); za = decA(pa, rc, xa)
            okVA = zv !== nothing && frameA_with(pa, rc, zv) == xa
            okAV = za !== nothing && frameV_with(pv, za) == xv
            (okVA && okAV) || (nbad += 1; break)
        end
    end
    return (n_cand = length(cands), truth_in = truth in cands, n_disagree = nbad, n_train_obs = length(obs), n_held_obs = length(hob))
end
function gate_gs1(; seeds = vcat(collect(TEST_SEEDS), collect(EVAL_SEEDS)), trainpred = z -> zkey(z) != 3, freq = true)
    Ps = [make_partner(s) for s in seeds]
    freq && freq_check(Ps)
    ns = Int[]
    for (s, P) in zip(seeds, Ps)
        r = ident_proof(P; trainpred = trainpred)
        chk(r.n_cand >= 1 && r.truth_in, "GS-1: identification seed $s: $(r.n_cand) consistent candidates, truth included $(r.truth_in)")
        chk(r.n_disagree == 0, "GS-1: identification seed $s: $(r.n_disagree) of $(r.n_cand) consistent candidates mispredict a held-out case")
        push!(ns, r.n_cand)
    end
    return (seeds = length(seeds), candidates_min = minimum(ns), candidates_max = maximum(ns), train_obs = 768, held_obs = 256)
end

# ================================================================ GS-2 (G-GRAD)
"the Float64 parameters of the check: the test seed's init, lm_head drawn from the same stream after it (sigma 1/sqrt(H)) since a zero
lm_head passes no gradient to the body (as TrmC0's G2(a))"
function g2params(s)
    r = mrng(TAG_INIT, s)
    p32 = TS.init_params(r)
    L = zeros(Float64, V_, H_); TS.fill_rm!(L, TS.tnorm(r, V_ * H_, 1 / sqrt(H_))); p32.lm .= Float32.(L)
    return TS.convert_params(Float64, p32)
end
function g2_batch(s)
    env = build_env(s; T = 40)
    cols = Int[]; seen = Set{Int}()
    for t in 1:40
        k = count(!iszero, view(env.msk, :, t))
        (k in seen) && continue
        push!(seen, k); push!(cols, t); length(cols) == BATCH && break
    end
    while length(cols) < BATCH; push!(cols, length(cols) + 1); end
    return env.tok[:, cols], env.tgt[:, cols], env.msk[:, cols]
end
"""per array: the relative error ||num - bwd||_2 / max(||num||_2, ||bwd||_2) over every element (the gate's measure), and the
element-wise max of |bwd - num| / max(|bwd|, |num|, 1e-6 max|bwd|) (TrmC0's G2(a) measure, a diagnostic: at eps 1e-5 it is dominated
by the 1/eps rounding noise of the elements with small gradients). The elements are split over the threads (each with its own copy of
the parameters and work space; the per-element results do not depend on the split). Stops after the array where the worst
array relative error exceeds stop."""
function g2_check(cfg::TS.Cfg, s; stop = Inf)
    p = g2params(s); tok, tgt, msk = g2_batch(s)
    w = TS.Work{Float64}(BATCH, cfg.Lc + 1)
    g = TS.Params{Float64}(); rec = TS.GradRec{Float64}()
    TS.grad!(g, p, w, cfg, tok, tgt, msk; rec = rec)
    eps = 1e-5; worst = 0.0; per = Dict{String,Float64}(); elem = Dict{String,Float64}()
    nt = Threads.nthreads()
    ps = [TS.copy_params(p) for _ in 1:nt]; ws = [TS.Work{Float64}(BATCH, cfg.Lc + 1) for _ in 1:nt]
    for (i, nm) in enumerate(TS.PNAMES)
        ga = TS.plist(g)[i]; n = length(ga)
        num = zeros(Float64, n); nxt = Threads.Atomic{Int}(1); CH = 64
        @sync for k in 1:min(nt, cld(n, CH))
            Threads.@spawn begin
                th = TS.plist(ps[k])[i]; wk = ws[k]
                while true
                    j0 = Threads.atomic_add!(nxt, CH); j0 > n && break
                    for j in j0:min(n, j0 + CH - 1)
                        old = th[j]
                        th[j] = old + eps; lp = TS.loss_fixed(ps[k], wk, cfg, tok, tgt, msk, rec)
                        th[j] = old - eps; lm = TS.loss_fixed(ps[k], wk, cfg, tok, tgt, msk, rec)
                        th[j] = old
                        num[j] = (lp - lm) / (2eps)
                    end
                end
            end
        end
        a = vec(Float64.(ga)); d = max(norm(num), norm(a))
        rel = d == 0 ? 0.0 : norm(num .- a) / d
        gmax = maximum(abs, a)
        el = gmax == 0 ? 0.0 : maximum(abs.(num .- a) ./ max.(abs.(a), abs.(num), 1e-6 * gmax))
        per[nm] = rel; elem[nm] = el; worst = max(worst, rel)
        worst > stop && break
    end
    zero_groups = [nm for (i, nm) in enumerate(TS.PNAMES) if all(iszero, TS.plist(g)[i])]
    return (worst = worst, per = per, elem_max = maximum(values(elem)), elem = elem, zero_groups = zero_groups)
end
function gate_gs2(; s = 939001)
    out = Dict{String,Any}()
    for (nm, cfg) in (("CFG_TRM", TS.CFG_TRM), ("CFG_1X1", TS.CFG_1X1))
        r = g2_check(cfg, s)
        chk(r.worst < 1e-4, "GS-2: $nm backward vs Float64 central difference (eps 1e-5), worst array relative error $(r.worst) >= 1e-4 ($(r.per))")
        TS.MUT[] = :sign
        rn = try
            g2_check(cfg, s; stop = 1e-3)
        finally
            TS.MUT[] = :none
        end
        chk(rn.worst > 1e-3, "GS-2: $nm negative control (RMS-norm sign flip) worst array relative error $(rn.worst) <= 1e-3")
        out[nm] = (worst_array_rel = r.worst, elementwise_max_diag = r.elem_max, neg_worst_array_rel = rn.worst, zero_groups = r.zero_groups)
    end
    return out
end

# ================================================================ GS-3 (G-LIVE-YOKE)
function gate_gs3(; seeds = collect(TEST_SEEDS), T = 300)
    nint = 0
    for s in seeds
        P = make_partner(s)
        for u in 0:3, g in 0:3, g2 in 0:3
            g == g2 && continue
            m1 = mode_of(P, u, g); m2 = mode_of(P, u, g2)
            chk(m1 != m2 && P.rc[m1+1] != P.rc[m2+1], "GS-3: Live seed $s (u, g, g') = ($u, $g, $g2): the mode or (r, c) unchanged")
            nint += 1
        end
        for m1 in 0:3, m2 in 0:3
            m1 == m2 && continue
            chk(any(z -> frameA(P, m1, z) != frameA(P, m2, z), ZTRAIN), "GS-3: modes $m1, $m2 of seed $s give the same X_A on Z_train")
        end
        # a Live run, then its Yoked replay under every intervention g'
        rs = mrng(TAG_STREAM, s); rf = mrng(TAG_FRAME, s)
        us = Int[]; gs = Int[]; xv = NTuple{9,UInt8}[]; xa = NTuple{4,UInt8}[]; gp = Int[]; zs = Any[]
        for t in 1:T
            push!(us, floor(Int, rs() * 4)); push!(gs, floor(Int, rs() * 4))
            sil = rf() < P_SILENCE; z = sil ? nothing : ZTRAIN[floor(Int, rf() * 48)+1]
            g0 = t == 1 ? 0 : gs[t-1]; push!(gp, g0); push!(zs, z)
            a, b = live_response(P, us[t], g0, z); push!(xv, a); push!(xa, b)
        end
        Y = Yoked(xv, xa, gp)
        nlive = 0
        for t in 1:T, g2 in 0:3
            ry = yoked_response(Y, t, us[t], g2)
            chk(ry[1] == xv[t] && ry[2] == xa[t], "GS-3: Yoked seed $s step $t g' = $g2: the response changed")
            if g2 != gp[t] && zs[t] !== nothing
                live_response(P, us[t], g2, zs[t])[2] != xa[t] && (nlive += 1)
            end
        end
        chk(nlive > 0, "GS-3: Live seed $s: no intervention changed X_A")
    end
    return (seeds = length(seeds), interventions = nint, yoked_steps = T)
end

# ================================================================ GS-4 (G-LEDGER, future leak, static audit)
const AGENT_BEGIN = "# ==== AGENT BLOCK BEGIN ===="
const AGENT_END = "# ==== AGENT BLOCK END ===="
const FORBIDDEN = r"\b(Partner|rhoV|rhoA|alpha|beta|make_partner|frameV|frameA|frameV_with|frameA_with|live_response|yoked_response|mode_of|gstar|vbase|abase|wvec|ZTRAIN|ZHELD|PERMS|build_env|TAG_PARTNER|TAG_SHUF)\b|\.rc\b|S93_0_PARTNER|S93_0_SHUF_A"
function agent_block(txt::AbstractString)
    ls = split(txt, '\n')
    ib = findall(l -> l == AGENT_BEGIN, ls); ie = findall(l -> l == AGENT_END, ls)
    (length(ib) == 1 && length(ie) == 1 && ib[1] < ie[1]) || error("AUDIT: agent block markers $(length(ib)) / $(length(ie))")
    return ls[ib[1]+1:ie[1]-1]
end
function static_audit(txt::AbstractString)
    bl = agent_block(txt)
    hits = [(i, strip(l)) for (i, l) in enumerate(bl) if occursin(FORBIDDEN, l)]
    isempty(hits) || error("AUDIT: $(length(hits)) reference(s) to the other side in the agent block: $(first(hits, 3))")
    for f in (predict_step, learn!, predict_many)
        for mt in methods(f)
            occursin("Partner", string(mt.sig)) && error("AUDIT: a method of $f takes a Partner: $(mt.sig)")
        end
    end
    return length(bl)
end
"the future-leak check at one step: two copies scored with the true target and with a different target at the masked positions; the
outputs and the states right after scoring must be bit-identical"
function leak_check(m, tok, tgt, msk)
    tgt2 = copy(tgt)
    for p in 3:S_
        msk[p] == 0 && continue
        base = p <= 11 ? 8 : 14
        tgt2[p] = UInt8(base + mod(Int(tgt[p]) - base + 1, 5))
    end
    A = deepcopy(m); B = deepcopy(m)
    la = copy(score!(A, tok, tgt, msk)); lb = copy(score!(B, tok, tgt2, msk))
    la == lb || error("LEAK: $(m.name) the prediction depends on the step's target")
    state_bytes(A) == state_bytes(B) || error("LEAK: $(m.name) the state after scoring depends on the step's target")
    state_bytes(A) == state_bytes(m) || error("LEAK: $(m.name) scoring changed the ledgered state")
    return true
end
const LEAK_STEPS = (1, 2, 3, 4, 5, 8, 50, 101, 199, 200)
function leak_run(a, s; T = 200)
    env = build_env(s; T = T); m = make_model(a, s); nchk = 0
    for t in 1:T
        tok = view(env.tok, :, t); tgt = view(env.tgt, :, t); msk = view(env.msk, :, t)
        if t in LEAK_STEPS
            leak_check(m, collect(tok), collect(tgt), collect(msk)); nchk += 1
        end
        score!(m, tok, tgt, msk); learn!(m, tok, tgt, msk); check_ledger(m)
    end
    return (m = m, nchk = nchk)
end
function gate_gs4(; s = 939003)
    # the ledger of every arm against the spec's exact totals and components
    for a in ARMS
        m = make_model(a, s); l = ledger(m)
        chk(l.total == EXPECTED_LEDGER[a.name] && l.total <= B_TOTAL && l.meta == META_BYTES, "GS-4: ledger $(a.name) $(l) != $(EXPECTED_LEDGER[a.name])")
        if m isa TrmModel
            chk(TS.nparams(m.p) == N_PARAMS && l.weights == 4N_PARAMS && l.pending == PEND_CAP * EX_BYTES && l.moments == (a.adam ? 8N_PARAMS : 0) &&
                l.ring == (a.replay ? RING * EX_BYTES : 0), "GS-4: ledger components $(a.name) $(l)")
        else
            chk(l.slots == N_SLOTS * 32, "GS-4: TABL slots $(l)")
        end
    end
    chk(sizeof(Meta) == 64 && fieldcount(Meta) == 7, "GS-4: Meta layout $(sizeof(Meta)) B, $(fieldcount(Meta)) fields")
    chk(MODE_SLOTS + UNI_SLOTS + PAIR_SLOTS == N_SLOTS && 16 * 13 <= MODE_SLOTS && 2 * 2880 <= UNI_SLOTS, "GS-4: TABL slot split")
    # T_MODE / T_UNI direct slots stay in range and are distinct
    ms = Set(mode_slot(u, g, p) for u in 0:3, g in 0:3, p in 3:15)
    us_ = Set(uni_slot(u, g, p, k, c) for u in 0:3, g in 0:3, p in 12:15, k in 3:11, c in 0:4) ∪ Set(uni_slot(u, g, p, k, c) for u in 0:3, g in 0:3, p in 3:11, k in 12:15, c in 0:4)
    chk(length(ms) == 208 && maximum(ms) <= MODE_SLOTS && length(us_) == 5760 && minimum(us_) > UNI0 && maximum(us_) <= PAIR0, "GS-4: direct slot maps")
    # the dynamic future-leak check and the per-step ledger on a 200-step run of every arm
    nl = 0
    for a in ARMS
        r = leak_run(a, s); nl += r.nchk
        if r.m isa TablModel
            chk(r.m.pidx == pidx_rebuild(r.m), "GS-4: TABL derived T_PAIR index != rebuild from the ledgered keys")
        else
            # scratch invariance: NaN-filled work buffers give the same prediction
            env = build_env(s; T = 201); tok = env.tok[:, 201]; msk = env.msk[:, 201]
            l1 = copy(predict_step(r.m, tok, msk)); TS.poison!(r.m.w1); TS.poison!(r.m.we); l2 = copy(predict_step(r.m, tok, msk))
            chk(l1 == l2, "GS-4: $(a.name) prediction depends on the scratch buffers")
            su = silence_suite(); e1 = predict_many(r.m, su.tok, su.msk); TS.poison!(r.m.we); e2 = predict_many(r.m, su.tok, su.msk)
            chk(e1 == e2, "GS-4: $(a.name) batched prediction depends on the scratch buffers")
        end
    end
    nlines = static_audit(read_text_lab(SCRIPTS[1]))
    return (arms = length(ARMS), leak_checks = nl, agent_block_lines = nlines, ledger = EXPECTED_LEDGER)
end

# ================================================================ GS-5 (G-NC) and the NC log status
function nc_log_status(ls::Vector{String}; want_sha::String)
    ls = clean_lines(ls)
    acc = nc_accepted(ls; want_sha = want_sha)
    isempty(acc) || return (status = :STOP_REDESIGN, msg = "unexpected acceptance confirmed: $(acc)")
    sh = [l for l in ls if startswith(l, "script_sha256")]
    length(sh) == 1 || return (status = :INVALID, msg = "$(length(sh)) script_sha256 lines (exactly 1 required)")
    sh[1] == want_sha || return (status = :INVALID, msg = "script_sha256 line $(repr(sh[1])) != current $(repr(want_sha))")
    nl = [l for l in ls if startswith(l, "NC-")]
    ps = [nc_parse(l) for l in nl]
    any(p -> p === nothing, ps) && return (status = :INVALID, msg = "a malformed NC line")
    ids = [p[1] for p in ps]
    unknown = setdiff(ids, NC_IDS)
    isempty(unknown) || return (status = :INVALID, msg = "unknown NC ids $(unknown)")
    dup = [i for i in unique(ids) if count(==(i), ids) > 1]
    isempty(dup) || return (status = :INVALID, msg = "duplicate NC ids $(dup) ($(length(ids)) NC lines)")
    miss = setdiff(NC_IDS, ids)
    isempty(miss) || return (status = :INVALID, msg = "missing NC ids $(miss)")
    bad = [p[1] for p in ps if p[2] != "REJECTED_AS_EXPECTED"]
    isempty(bad) || return (status = :INVALID, msg = "NC ids not REJECTED_AS_EXPECTED: $(bad)")
    return (status = :OK, msg = "NC-X1..NC-X7 exactly once each, REJECTED_AS_EXPECTED, 1 script_sha256 line OK")
end
function gate_gs5(; read_nc = () -> readlines(NC_PATH), sha_line = script_sha_line())
    r = nc_log_status(read_nc(); want_sha = sha_line)
    r.status === :OK || error("GS-5: neg_controls.out $(r.status): $(r.msg)")
    return r.msg
end

# ================================================================ GS-6 (G-DET + timing)
gs6_jobs() = [(s, j) for s in GS6_SEEDS for j in JOBS]
function gate_gs6()
    Threads.nthreads() == 12 || error("GS-6: needs julia -t 12 (nthreads = $(Threads.nthreads()))")
    jobs = gs6_jobs()
    tw = time()
    par = tmap_try(j -> run_job(j[1], j[2]), jobs)
    wall12 = time() - tw
    bad = [jobs[i] for i in eachindex(par) if !par[i][1]]
    chk(isempty(bad), "GS-6: parallel jobs failed: $(bad) $([p[2] for p in par if !p[1]])")
    rs = [p[2] for p in par]
    cmd = `$(Base.julia_cmd()) --project=$(LAB930) -t 1 $(@__FILE__) smoke_t1`
    cout = IOBuffer(); cerr = IOBuffer()
    pr = run(pipeline(ignorestatus(cmd); stdout = cout, stderr = cerr))
    txt = String(take!(cout))
    chk(pr.exitcode == 0, "GS-6: the -t 1 subprocess exit code $(pr.exitcode): $(first(String(take!(cerr)), 800))")
    ls = split(txt, '\n')
    nt = only([l for l in ls if startswith(l, "NTHREADS ")]); chk(nt == "NTHREADS 1", "GS-6: subprocess $nt")
    fwd = Set([String(l[3:end]) for l in ls if startswith(l, "F DIG ")]); rev = Set([String(l[3:end]) for l in ls if startswith(l, "R DIG ")])
    mine = Set(dig_line.(rs))
    chk(length(mine) == length(jobs) && fwd == mine && rev == mine,
        "GS-6: -t 1 forward / -t 1 reverse / -t $(Threads.nthreads()) parallel digests differ (fwd $(length(intersect(fwd, mine))), rev $(length(intersect(rev, mine))) of $(length(mine)))")
    tj = Dict{String,Float64}(); ts = Dict{String,Tuple{Float64,Float64,Float64}}()
    for l in ls
        startswith(l, "TIME ") || continue
        x = split(l)          # TIME seed job total score learn eval
        tj["$(x[2]) $(x[3])"] = parse(Float64, x[4]); ts["$(x[2]) $(x[3])"] = (parse(Float64, x[5]), parse(Float64, x[6]), parse(Float64, x[7]))
    end
    chk(length(tj) == length(jobs), "GS-6: $(length(tj)) TIME lines")
    tf = parse(Float64, split(only([l for l in ls if startswith(l, "FWD_SECONDS ")]))[2])
    trv = parse(Float64, split(only([l for l in ls if startswith(l, "REV_SECONDS ")]))[2])
    return (results = rs, jobs = length(jobs), nthreads = Threads.nthreads(), wall_t12 = wall12, wall_t1_fwd = tf, wall_t1_rev = trv, per_job = tj, per_job_split = ts)
end

# ================================================================ the gate (spec §5) and the summary
function s93_gate(; nc_status::Symbol, e0::Bool, e1::Bool, e2::Bool, e3::Bool)
    nc_status === :STOP_REDESIGN && return "STOP_REDESIGN"
    e0 || return "INVALID"
    return (e1 && e2 && e3) ? "PROCEED_S93_1" : "REDESIGN_TASK"
end
function med(x::AbstractVector{<:Real})
    isempty(x) && error("NONFINITE: median of an empty vector")
    y = sort(Float64.(x)); n = length(y)
    v = isodd(n) ? y[(n+1)÷2] : 0.5 * (y[n÷2] + y[n÷2+1])
    isfinite(v) || error("NONFINITE: median $v")
    return v
end
fmtv(x::Real) = isfinite(x) ? @sprintf("%+.4f", x) : error("NONFINITE: $x")
fmtna(x) = x === nothing ? "NA" : fmtv(x)
wins(a, b) = count(i -> a[i] > b[i], eachindex(a))     # ties are not wins
"E0..E4 and the gate from the per-seed results R[(seed, job)] (also the dry run on the test seeds; thresholds are the 16-seed ones)"
function summarize(say, R, seeds; e0::Bool, det_line::String = "")
    n = length(seeds)
    hv(job, k; suite = "heldout") = [getfield(R[(s, job)].ev[suite], k) for s in seeds]
    xv(job, nc, k = :dbi) = [getfield(R[(s, job)].extra[nc]["heldout"], k) for s in seeds]
    say("\n# per-arm suites (median over $n seeds of the per-seed means; bits/token; ties are not wins)")
    for job in JOBS
        for suite in (job in ("SHUF_TRM_2B_ADAM", "SHUF_TRM_2A_ADAM") ? ("heldout", "train", "silence", "shufpair") : ("heldout", "train", "silence"))
            say(@sprintf("%-18s %-8s ", job, suite) * join(["$(k) $(fmtv(med(hv(job, k; suite = suite))))" for k in METRICS], " "))
        end
        say(@sprintf("%-18s preq_tail(5401..6000) %s ops_pred %d ops_bwd %d ops_upd %d ops_tbl %d ledger_max %d B", job,
                     fmtv(med([R[(s, job)].tail for s in seeds])), maximum(R[(s, job)].ops.pred for s in seeds), maximum(R[(s, job)].ops.bwd for s in seeds),
                     maximum(R[(s, job)].ops.upd for s in seeds), maximum(R[(s, job)].ops.tbl for s in seeds), maximum(R[(s, job)].ledger for s in seeds)))
    end
    pre = xv("TRM_2B_ADAM", "NC_PRETRAIN"); say("NC_PRETRAIN heldout delta_bi median $(fmtv(med(pre)))")
    for j in ("TRM_2B_ADAM", "TRM_2A_ADAM")
        say("NC_REINIT ($j) heldout delta_bi median $(fmtv(med(xv(j, "NC_REINIT"))))")
    end
    rsame = count(s -> R[(s, "TRM_2B_ADAM")].extra["NC_REINIT"]["weights_sha"] == R[(s, "TRM_2A_ADAM")].extra["NC_REINIT"]["weights_sha"], seeds)
    say("NC_REINIT weights identical across the two ADAM jobs (both = init(S93_0_REINIT)): $(rsame)/$n")
    # E2 and the selection
    sgd = hv("TRM_2B_SGD", :dbi); b2 = hv("TRM_2B_ADAM", :dbi); a2 = hv("TRM_2A_ADAM", :dbi)
    w2b = wins(b2, sgd); w2a = wins(a2, sgd); wsg = wins(hv("TRM_2A_SGD", :dbi), sgd)
    e2 = w2b >= E2_WINS || w2a >= E2_WINS
    dsel = a2 .- b2; mdsel = med(dsel); wh = wins(a2, b2); wt = wins(hv("TRM_2A_ADAM", :dbi; suite = "train"), hv("TRM_2B_ADAM", :dbi; suite = "train"))
    sel = (mdsel >= SEL_MED && wh >= SEL_WH && wt >= SEL_WT) ? "2A_ADAM" : "2B_ADAM"
    selarm = "TRM_" * sel; selx1 = "TRM_1X1_" * sel
    # E1
    e1 = true; e1txt = String[]
    for W in unique(["TRM_2B_ADAM", selarm])
        va = hv(W, :dva); av = hv(W, :dav); bi = hv(W, :dbi); sil = hv(W, :dbi; suite = "silence")
        wp = wins(bi, pre); wr = wins(bi, xv(W, "NC_REINIT")); ws = wins(bi, hv("SHUF_" * W, :dbi))
        ok = med(va) > E1_MED && count(>(0), va) >= E1_POS && med(av) > E1_MED && count(>(0), av) >= E1_POS &&
             wp >= E1_NCW && wr >= E1_NCW && ws >= E1_NCW && med(sil) > E1_SIL
        e1 &= ok
        push!(e1txt, "$W: delta_va median $(fmtv(med(va))) (> $E1_MED) positive $(count(>(0), va))/$n (>= $E1_POS), delta_av median $(fmtv(med(av))) positive $(count(>(0), av))/$n, " *
                     "delta_bi wins vs NC_PRETRAIN $wp, NC_REINIT $wr, NC_SHUF_PAIR $ws (>= $E1_NCW each), delta_sil median $(fmtv(med(sil))) (> $E1_SIL) -> $(ok ? "HIT" : "MISS")")
        say("NC_SHUF_PAIR ($W) delta_bi median: real-pair heldout $(fmtv(med(hv("SHUF_" * W, :dbi)))), shuffled-pair suite $(fmtv(med(hv("SHUF_" * W, :dbi; suite = "shufpair")))) (diagnostic)")
    end
    # E3
    sb = hv(selarm, :dbi); tb = hv("TABL_MATCHED", :dbi); x1 = hv(selx1, :dbi)
    wt3 = wins(sb, tb); mt3 = med(sb .- tb); wx3 = wins(sb, x1); mx3 = med(sb .- x1)
    e3 = wt3 >= E3_TW && mt3 > E3_TM && wx3 >= E3_XW && mx3 > E3_XM
    say("\n# predictions (frozen r1)")
    say("E0: $(e0 ? "HIT" : "MISS") $(det_line)")
    say("E1: $(e1 ? "HIT" : "MISS") ($(join(e1txt, " | ")))")
    say("E2: $(e2 ? "HIT" : "MISS") (TRM_2B_ADAM vs TRM_2B_SGD wins $w2b/$n, TRM_2A_ADAM vs TRM_2B_SGD wins $w2a/$n, >= $E2_WINS for one arm; " *
        "reported TRM_2A_SGD vs TRM_2B_SGD wins $wsg/$n)")
    say("SELECTED_OPT: $sel (TRM_2A_ADAM - TRM_2B_ADAM heldout delta_bi median of paired differences $(fmtv(mdsel)) (>= $SEL_MED) " *
        "[difference of medians $(fmtv(med(a2) - med(b2)))], heldout wins $wh/$n (>= $SEL_WH), train wins $wt/$n (>= $SEL_WT))")
    say("E3: $(e3 ? "HIT" : "MISS") ($selarm vs TABL_MATCHED wins $wt3/$n (>= $E3_TW) median diff $(fmtv(mt3)) (> $E3_TM) [difference of medians $(fmtv(med(sb) - med(tb)))]; " *
        "vs $selx1 wins $wx3/$n (>= $E3_XW) median diff $(fmtv(mx3)) (> $E3_XM) [difference of medians $(fmtv(med(sb) - med(x1)))]; " *
        "ops per run (median) $selarm pred $(med([R[(s, selarm)].ops.pred for s in seeds])) bwd $(med([R[(s, selarm)].ops.bwd for s in seeds])) " *
        "upd $(med([R[(s, selarm)].ops.upd for s in seeds])), TABL tbl $(med([R[(s, "TABL_MATCHED")].ops.tbl for s in seeds])), $selx1 pred $(med([R[(s, selx1)].ops.pred for s in seeds])) " *
        "bwd $(med([R[(s, selx1)].ops.bwd for s in seeds])); same B_total, op counts differ; 1500 updates each is not an equal compute budget)")
    say("E4 (outside the gate): reversal m' = (m + 1) mod 4, $T_REV steps, new-correspondence heldout delta_bi")
    for j in ("TRM_2B_ADAM", "TRM_2A_ADAM")
        cs = [R[(s, j)].extra["E4"]["curve"] for s in seeds]
        at(k) = med([only(p[2] for p in c if p[1] == k) for c in cs])
        steps = Any[]
        for (s, c) in zip(seeds, cs)
            o = R[(s, j)].extra["E4"]["orig_dbi"]
            if o <= 0
                push!(steps, nothing)
            else
                k = findfirst(p -> p[1] > 0 && p[2] >= 0.5o, c); push!(steps, k === nothing ? "not_reached" : c[k][1])
            end
        end
        say("  $j: median delta_bi at 0 $(fmtv(at(0))), 400 $(fmtv(at(400))), 800 $(fmtv(at(800))), 1200 $(fmtv(at(1200))); trained $(fmtv(med([R[(s, j)].extra["E4"]["orig_dbi"] for s in seeds]))); " *
            "50% recovery step per seed: $(join([x === nothing ? "NA" : string(x) for x in steps], " "))")
    end
    gate = s93_gate(; nc_status = :OK, e0 = e0, e1 = e1, e2 = e2, e3 = e3)
    say("$(GATE_KEY): $gate")
    say("\n# per-seed heldout delta_bi (seed: " * join(JOBS, " ") * " NC_PRETRAIN NC_REINIT_2B NC_REINIT_2A)")
    for s in seeds
        say("$s: " * join([fmtv(R[(s, j)].ev["heldout"].dbi) for j in JOBS], " ") * " " * fmtv(R[(s, "TRM_2B_ADAM")].extra["NC_PRETRAIN"]["heldout"].dbi) * " " *
            fmtv(R[(s, "TRM_2B_ADAM")].extra["NC_REINIT"]["heldout"].dbi) * " " * fmtv(R[(s, "TRM_2A_ADAM")].extra["NC_REINIT"]["heldout"].dbi))
    end
    return (e1 = e1, e2 = e2, e3 = e3, sel = sel, gate = gate)
end

# ================================================================ GS-7 (isolated-copy CLI and the precheck priority)
function gate_gs7()
    want = script_sha_line()
    good = ["# synthetic NC log (GS-7 only)"; want; ["$id: REJECTED_AS_EXPECTED (gate=X, normal_control=PASS) :: synthetic" for id in NC_IDS]]
    chk(nc_log_status(good; want_sha = want).status === :OK, "GS-7: the synthetic valid NC log was rejected")
    acc = [replace(l, "NC-X2: REJECTED_AS_EXPECTED" => "NC-X2: ACCEPTED_UNEXPECTEDLY") for l in good]
    wrong = "script_sha256: " * "0"^64
    dupid = vcat(good, ["NC-X2: ACCEPTED_UNEXPECTEDLY (gate=X, normal_control=PASS) :: synthetic duplicate"])  # (c): same id twice
    chk(nc_log_status(acc; want_sha = want).status === :STOP_REDESIGN, "GS-7: accepted under the valid sha not STOP_REDESIGN")
    chk(nc_log_status(dupid; want_sha = want).status === :STOP_REDESIGN, "GS-7: duplicate id with an acceptance under the valid sha not STOP_REDESIGN")
    chk(nc_log_status([l == want ? wrong : l for l in dupid]; want_sha = want).status === :INVALID, "GS-7: duplicate id under a wrong sha not INVALID")
    chk(nc_log_status(vcat(acc, [want]); want_sha = want).status === :INVALID, "GS-7: 2 script_sha256 lines not INVALID")
    chk(nc_log_status(good[1:end-1]; want_sha = want).status === :INVALID, "GS-7: a missing id not INVALID")
    chk(nc_log_status(vcat(good, ["NC-X9: REJECTED_AS_EXPECTED"]); want_sha = want).status === :INVALID, "GS-7: an unknown id not INVALID")
    chk(nc_log_status(vcat(good, [good[end]]); want_sha = want).status === :INVALID, "GS-7: a duplicate id not INVALID")
    # isolated copies in /tmp lacking core/jsmath.jl (the reference read fails at bootstrap: no evaluation can start)
    function isocli(mode; nc = nothing, outdir = false)
        d = mktempdir("/tmp"; cleanup = false); src = joinpath(d, "experiments", "s93_0_synesthesia_trm"); mkpath(joinpath(src, "out"))
        cp(@__FILE__, joinpath(src, "s93_0_run.jl")); cp(joinpath(S930, "neg_controls.jl"), joinpath(src, "neg_controls.jl"))
        nc === nothing || write(joinpath(src, "out", "neg_controls.out"), join(nc, "\n") * "\n")
        fname = mode == "run" ? "s93_0.out" : "smoke.out"
        outdir && mkpath(joinpath(src, "out", fname))
        isfile(joinpath(d, "core", "jsmath.jl")) && error("GS-7: the isolated copy has core/jsmath.jl")
        o = IOBuffer(); p = run(pipeline(ignorestatus(`$(Base.julia_cmd()) --project=$(LAB930) -t 1 $(joinpath(src, "s93_0_run.jl")) $mode`); stdout = o, stderr = o))
        fo = joinpath(src, "out", fname)
        return (code = p.exitcode, out = String(take!(o)), file = isfile(fo) ? read(fo, String) : "", dir = d)
    end
    noeval(t) = !occursin("jobs started", t) && !occursin("frozen: OK", t) && !occursin("GS-1 PASS", t)
    res = Dict{String,String}()
    # (a) the output path is an empty directory: stdout fallback, exit 0 (run and smoke)
    for mode in ("run", "smoke")
        c = isocli(mode; outdir = true)
        fname = mode == "run" ? "s93_0.out" : "smoke.out"
        chk(c.code == 0 && occursin("$fname write failed", c.out) && occursin("E0: MISS; $(GATE_KEY): INVALID", c.out) && occursin("bootstrap:", c.out) &&
            c.file == "" && noeval(c.out), "GS-7 (a) $mode: unwritable out/$fname: code $(c.code) :: $(first(c.out, 600))")
        res["a_$mode"] = "exit $(c.code), stdout fallback, INVALID ($(c.dir))"
    end
    # (b) reference read failure + a valid-sha ACCEPTED_UNEXPECTEDLY (plus a missing and a duplicate id): STOP_REDESIGN beats INVALID
    bad = vcat(acc[1:end-1], [acc[3]])
    c = isocli("run"; nc = bad)
    for (w, t) in (("stdout", c.out), ("out/s93_0.out", c.file))
        chk(c.code == 0 && occursin("$(GATE_KEY): STOP_REDESIGN", t) && !occursin("$(GATE_KEY): INVALID", t) && occursin("NC-X2", t) && noeval(t),
            "GS-7 (b): $w lacks STOP_REDESIGN: code $(c.code) :: $(first(t, 600))")
    end
    res["b"] = "exit $(c.code), STOP_REDESIGN ($(c.dir))"
    # (b') the bootstrap path itself (top-level guard bypassed by a readable but unconfirmed log): INVALID
    c = isocli("run"; nc = [l == want ? wrong : l for l in bad])
    chk(c.code == 0 && occursin("$(GATE_KEY): INVALID", c.out) && occursin("$(GATE_KEY): INVALID", c.file) && occursin("bootstrap:", c.out) &&
        !occursin("STOP_REDESIGN", c.out * c.file) && noeval(c.out), "GS-7 (b'): wrong sha + bootstrap failure not INVALID: $(first(c.out, 600))")
    res["b_wrong_sha"] = "exit $(c.code), INVALID ($(c.dir))"
    # (c) the same id ACCEPTED_UNEXPECTEDLY and REJECTED_AS_EXPECTED: valid sha -> STOP_REDESIGN, invalid sha -> INVALID
    c = isocli("run"; nc = dupid)
    chk(c.code == 0 && occursin("$(GATE_KEY): STOP_REDESIGN", c.out) && occursin("$(GATE_KEY): STOP_REDESIGN", c.file) && !occursin("$(GATE_KEY): INVALID", c.out * c.file) &&
        noeval(c.out), "GS-7 (c) valid sha: $(first(c.out, 600))")
    res["c_valid"] = "exit $(c.code), STOP_REDESIGN ($(c.dir))"
    c = isocli("run"; nc = [l == want ? wrong : l for l in dupid])
    chk(c.code == 0 && occursin("$(GATE_KEY): INVALID", c.out) && occursin("$(GATE_KEY): INVALID", c.file) && !occursin("STOP_REDESIGN", c.out * c.file) && noeval(c.out),
        "GS-7 (c) invalid sha: $(first(c.out, 600))")
    res["c_invalid"] = "exit $(c.code), INVALID ($(c.dir))"
    # main_run in process with failing readers (no gate reached, no evaluation)
    stopg() = error("GS-7: the gates must not be reached")
    badsha(p) = any(u -> u[1] == p, UNCHANGED) ? throw(SystemError("opening file $p", 5)) : filesha(p)
    tmp = tempname()
    mr = main_run(; outpath = tmp, echo = false, sha = badsha, gates = stopg)
    t1 = read(tmp, String)
    chk(mr === false && !EVAL_ALLOWED[] && occursin("E0: MISS", t1) && occursin("$(GATE_KEY): INVALID", t1), "GS-7: main_run under a reference I/O error: $t1")
    tmp2 = tempname()
    m2 = main_run(; outpath = tmp2, echo = false, sha = badsha, read_nc = () -> bad, gates = stopg)
    t2 = read(tmp2, String)
    chk(m2 === false && !EVAL_ALLOWED[] && occursin("E0: MISS; $(GATE_KEY): STOP_REDESIGN", t2), "GS-7: main_run reference error + NC accepted: $t2")
    fb = IOBuffer(); dout = mktempdir("/tmp"; cleanup = false)
    m3 = main_run(; outpath = dout, echo = false, fallback = fb, sha = badsha, gates = stopg)
    t3 = String(take!(fb))
    chk(m3 === false && occursin("write failed", t3) && occursin("$(GATE_KEY): INVALID", t3), "GS-7: main_run unwritable out file: $t3")
    # the gate's priority order, seeds, NA / isfinite
    g(; nc = :OK, e0 = true, e1 = true, e2 = true, e3 = true) = s93_gate(; nc_status = nc, e0 = e0, e1 = e1, e2 = e2, e3 = e3)
    chk(g(; nc = :STOP_REDESIGN, e0 = false) == "STOP_REDESIGN" && g(; e0 = false) == "INVALID" && g() == "PROCEED_S93_1" &&
        g(; e1 = false) == "REDESIGN_TASK" && g(; e2 = false) == "REDESIGN_TASK" && g(; e3 = false) == "REDESIGN_TASK", "GS-7: gate priority")
    chk(throws_prefix(() -> check_seed(930001), "seed 930001") && throws_prefix(() -> run_job(930005, "TABL_MATCHED"), "seed 930005"), "GS-7: check_seed")
    chk(isempty(intersect(EVAL_SEEDS, TEST_SEEDS)) && isempty(intersect(EVAL_SEEDS, PAST_SEEDS)) && isempty(intersect(TEST_SEEDS, PAST_SEEDS)) &&
        DET_SEEDS ⊆ EVAL_SEEDS && length(EVAL_SEEDS) == 16, "GS-7: seed sets")
    chk(throws_prefix(() -> fmtv(NaN), "NONFINITE") && throws_prefix(() -> med(Float64[]), "NONFINITE") && fmtna(nothing) == "NA", "GS-7: NA / isfinite")
    # P1: verify GS-6 rejects -t 2 (must require exact -t 12)
    t2cmd = `$(Base.julia_cmd()) --project=$(LAB930) -t 2 -e "include(\"$(@__FILE__)\"); gate_gs6()"`
    t2out = IOBuffer(); t2err = IOBuffer()
    t2p = run(pipeline(ignorestatus(t2cmd); stdout = t2out, stderr = t2err))
    t2txt = String(take!(t2out)) * String(take!(t2err))
    chk(t2p.exitcode != 0 && occursin("GS-6: needs julia -t 12 (nthreads = 2)", t2txt), "GS-7: -t 2 must fail GS-6: $(first(t2txt, 400))")
    res["gs6_t2_reject"] = "exit $(t2p.exitcode), rejected nthreads=2"
    return res
end

# ================================================================ NC-test scenarios (used by neg_controls.jl; production never sets the hooks)
"NC-X1: the ledger check on a TABL model padded to B_total + 1 bytes (pad = 0: the normal control)"
function sc_ledger(; pad::Bool = false)
    m = TablModel()
    pad && (m.pad = zeros(UInt8, B_TOTAL + 1 - ledger(m).total))
    check_ledger(m)
    return ledger(m).total
end
"NC-X2: the dynamic leak check on 200 steps of TRM_2B_ADAM and TABL_MATCHED with the leak hook"
function sc_leak(arm; leak::Bool = false)
    LEAK[] = leak
    try
        return leak_run(arm_of(arm), 939003).nchk
    finally
        LEAK[] = false
    end
end
"NC-X3: GS-2's positive check (CFG_1X1 for the normal control; both configs under the sign flip)"
function sc_grad(cfg; corrupt::Bool = false)
    corrupt && (TS.MUT[] = :sign)
    try
        r = g2_check(cfg, 939001; stop = corrupt ? 1e-3 : Inf)
        r.worst < 1e-4 || error("GS-2: backward vs central difference worst array relative error $(r.worst) >= 1e-4")
        return r.worst
    finally
        TS.MUT[] = :none
    end
end
"NC-X4: GS-3 with the Yoked leak hook"
function sc_yoke(; leak::Bool = false)
    YOKE_LEAK[] = leak
    try
        return gate_gs3(; seeds = [939001], T = 200)
    finally
        YOKE_LEAK[] = false
    end
end
"NC-X5: GS-1 identification under an ambiguous split (training states z1 = z3 = 0 only: the values of z1 and z3 are absent from the
training data; the frequency part is skipped so that the identification proof itself must reject)"
sc_ident(; ambiguous::Bool = false) = ambiguous ? gate_gs1(; seeds = [939001, 939002], trainpred = z -> z[1] == 0 && z[3] == 0, freq = false) :
                                                  gate_gs1(; seeds = [939001, 939002])
"NC-X6: the static audit of the agent block with a mock hard-coded mapping inserted"
function sc_audit(; mock::Bool = false)
    txt = read_text_lab(SCRIPTS[1])
    if mock
        txt = replace(txt, AGENT_END => "const HARD_MAP = (P::Partner) -> P.rhoV   # mock hard-coded mapping (NC-X6 only)\n" * AGENT_END; count = 1)
    end
    return static_audit(txt)
end
"NC-X7: NC_REINIT's check on a learned model (100 steps) with the reinit-skip hook"
function sc_reinit(; skip::Bool = false)
    s = 939004; a = arm_of("TRM_2B_ADAM")
    env = build_env(s; T = 100); m = make_model(a, s); online!(m, env, 1, 100)
    REINIT_SKIP[] = skip
    try
        mr = deepcopy(m); reinit!(mr, mrng(TAG_REINIT, s))
        fresh = TS.init_params(mrng(TAG_REINIT, s))
        all(i -> TS.plist(mr.p)[i] == TS.plist(fresh)[i], eachindex(TS.plist(fresh))) || error("REINIT: weights after reinit != init(S93_0_REINIT)")
        TS.plist(mr.p)[2] != TS.plist(m.p)[2] || error("REINIT: weights after reinit equal the learned weights")
        return true
    finally
        REINIT_SKIP[] = false
    end
end

# ================================================================ prechecks, run, smoke
function smoke_gates()
    return (gs1 = gate_gs1(), gs2 = gate_gs2(), gs3 = gate_gs3(), gs4 = gate_gs4(), gs5 = gate_gs5(), gs6 = (x = gate_gs6(); (jobs = x.jobs, wall_t12 = x.wall_t12)), gs7 = gate_gs7())
end
"E0's required checks of run, every file read inside try; never throws. On a failure: the reasons, E0: MISS and the gate
(STOP_REDESIGN on a confirmed unexpected NC acceptance, else INVALID); ok = false."
function run_prechecks(say; read_lines = read_lines_lab, read_text = read_text_lab, sha = filesha, read_nc = () -> readlines(NC_PATH), gates = smoke_gates)
    fails = String[]; nc = :UNKNOWN
    try
        want = script_sha_line()
        r = nc_log_status(read_nc(); want_sha = want); nc = r.status
        r.status === :OK ? say("neg_controls.out: $(r.msg)") : push!(fails, "neg_controls.out: $(r.msg)")
    catch e
        nc = :INVALID; push!(fails, "neg_controls.out: $(emsg(e))")
        x = nc_stop_check(; read_nc = read_nc)
        x.stop && (nc = :STOP_REDESIGN; push!(fails, "neg_controls.out: $(x.msg)"))
    end
    try
        frozen93(; read_lines = read_lines, read_text = read_text, sha = sha); say("frozen: OK")
    catch e
        push!(fails, "frozen: $(emsg(e))")
    end
    try
        for (p, h) in UNCHANGED
            (x = sha(p)) == h || error("SHA-256 of $p is $x, expected $h (unchanged reference)")
        end
        say("unchanged references: $(length(UNCHANGED)) SHA-256 OK")
    catch e
        push!(fails, "unchanged references: $(emsg(e))")
    end
    if isempty(fails)
        try
            g = gates(); say("smoke gates GS-1..GS-7: PASS $(g)")
        catch e
            push!(fails, "smoke gates: $(emsg(e))")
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

function main_run(; outpath::AbstractString = joinpath(OUT930, "s93_0.out"), echo::Bool = true, fallback::IO = stdout, pckw...)
    io = IOBuffer()
    say(x...) = (s = string(x...); echo && (println(s); flush(stdout)); println(io, s))
    t0 = time()
    say("S93-0 run (spec r1). phenomenal_claim = :not_certified; nthreads $(Threads.nthreads())")
    pc = run_prechecks(say; pckw...)
    if !pc.ok
        write_out(outpath, String(take!(io)); io = fallback); return false
    end
    EVAL_ALLOWED[] = true
    jobs = [(s, j) for s in EVAL_SEEDS for j in JOBS]
    length(jobs) == 144 || error("run: $(length(jobs)) jobs")
    say("144 jobs (16 seeds x 9 jobs) started")
    res = tmap_try(j -> run_job(j[1], j[2]), jobs)
    say(@sprintf("threaded jobs done (%.1f s)", time() - t0))
    repj = [(s, j) for s in DET_SEEDS for j in JOBS]
    try_job(j) = try
        (true, run_job(j[1], j[2]))
    catch e
        (false, emsg(e))
    end
    rer = reverse([try_job(j) for j in reverse(repj)])
    say(@sprintf("single-thread reverse-order rerun of the 4 representative seeds (36 jobs) done (%.1f s)", time() - t0))
    idx = Dict(j => i for (i, j) in enumerate(jobs))
    nvalid = count(x -> x[1], res)
    for (j, x) in zip(jobs, res); x[1] || say("  invalid: $(j[1]) $(j[2]) :: $(x[2])"); end
    nled = count(x -> x[1] && x[2].ledger <= B_TOTAL, res)
    detok(s) = all(j -> (k = findfirst(==((s, j)), repj); x = res[idx[(s, j)]]; y = rer[k];
                         x[1] && y[1] && x[2].digest == y[2].digest && x[2].evalsha == y[2].evalsha), JOBS)
    ndet = count(detok, DET_SEEDS)
    e0 = nvalid == 144 && nled == 144 && ndet == 4
    det_line = "(GS-1..GS-7 PASS, NC-X1..NC-X7 rejected, jobs valid & finite $(nvalid)/144, ledger <= $(B_TOTAL) B $(nled)/144, " *
               "representative reverse-order single-thread determinism $(ndet)/4)"
    if nvalid < 144
        say("E0: MISS $det_line; E1-E3 not computed; $(GATE_KEY): INVALID")
        write_out(outpath, String(take!(io)); io = fallback); return false
    end
    R = Dict((x[2].seed, x[2].job) => x[2] for x in res)
    sm = try
        summarize(say, R, collect(EVAL_SEEDS); e0 = e0, det_line = det_line)
    catch e
        say("summary failed: $(emsg(e))"); say("E0: MISS (non-finite or undecidable output); $(GATE_KEY): INVALID")
        write_out(outpath, String(take!(io)); io = fallback); return false
    end
    say("\n# job digests (seed job state_sha256 eval_sha256 total_s)")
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
    say("S93-0 smoke (spec r1; test seeds 939001..939004 for every model; GS-1 also reads the partner specs of 930001..930016). phenomenal_claim = :not_certified")
    say("nthreads $(Threads.nthreads()), BLAS threads $(BLAS.get_num_threads())")
    try
        frozen93(); say("frozen: OK (freeze-s93-0.txt 2 lines, spec + predictions SHA-256, every mirrored predictions.toml field)")
        for (p, h) in UNCHANGED
            (x = filesha(p)) == h || error("SHA-256 of $p is $x, expected $h")
        end
        say("unchanged references: $(join(first.(UNCHANGED), ", ")) SHA-256 OK")
    catch e
        push!(failed, "frozen"); say("frozen FAIL :: $(emsg(e))")
    end
    for n in IMPL_NOTES; say("impl note: $n"); end
    res = Dict{String,Any}(); tg = Dict{String,Float64}()
    for (name, f) in (("GS-1", gate_gs1), ("GS-2", gate_gs2), ("GS-3", gate_gs3), ("GS-4", gate_gs4), ("GS-5", gate_gs5), ("GS-6", gate_gs6), ("GS-7", gate_gs7))
        t1 = time()
        try
            x = f(); res[name] = x; tg[name] = time() - t1
            say("$name PASS $(name == "GS-6" ? (jobs = x.jobs, nthreads = x.nthreads, wall_t12 = round(x.wall_t12; digits = 1), wall_t1_fwd = round(x.wall_t1_fwd; digits = 1), wall_t1_rev = round(x.wall_t1_rev; digits = 1)) : x) ($(@sprintf("%.1f", time() - t1)) s)")
        catch e
            tg[name] = time() - t1
            push!(failed, name); say("$name FAIL :: $(emsg(e))")
        end
    end
    if haskey(res, "GS-6")
        x = res["GS-6"]
        say("smoke jobs (seed job heldout dva dav dbi | silence dbi | preq_tail | ledger | ops pred bwd upd tbl | digest):")
        for r in x.results
            h = r.ev["heldout"]
            say("  $(r.seed) $(r.job) $(fmtv(h.dva)) $(fmtv(h.dav)) $(fmtv(h.dbi)) | $(fmtv(r.ev["silence"].dbi)) | $(fmtv(r.tail)) | $(r.ledger) | $(r.ops.pred) $(r.ops.bwd) $(r.ops.upd) $(r.ops.tbl) | $(r.digest[1:16])")
        end
        say("timing (-t 1 forward pass; seconds per job: total = score + learn + eval/other):")
        for j in JOBS
            ts_ = [x.per_job_split["$s $j"] for s in GS6_SEEDS]; tt = [x.per_job["$s $j"] for s in GS6_SEEDS]
            say(@sprintf("  %-18s total %.1f  score %.1f  learn %.1f  eval+rest %.1f  (mean of %d test seeds)", j, sum(tt) / 2,
                         sum(first.(ts_)) / 2, sum(getindex.(ts_, 2)) / 2, sum(getindex.(ts_, 3)) / 2, length(GS6_SEEDS)))
        end
        per_seed = sum(values(x.per_job)) / length(GS6_SEEDS)
        speed = sum(values(x.per_job)) / x.wall_t12
        est_main = 16 * per_seed / speed
        est_rep = 4 * per_seed
        est_pre = time() - t
        say(@sprintf("timing gates: GS-1 %.1f s, GS-2 %.1f s (gradient check), GS-3 %.1f s, GS-4 %.1f s, GS-5 %.1f s, GS-6 %.1f s (parallel %.1f s + -t 1 forward %.1f s + -t 1 reverse %.1f s), GS-7 %.1f s",
                     tg["GS-1"], tg["GS-2"], tg["GS-3"], tg["GS-4"], tg["GS-5"], tg["GS-6"], x.wall_t12, x.wall_t1_fwd, x.wall_t1_rev, tg["GS-7"]))
        say(@sprintf("estimate for run: one seed's 9 jobs %.1f s single-thread; measured -t %d speed-up on %d jobs %.2fx; 144 jobs %.0f s + 4 representative seeds single-thread reverse %.0f s + prechecks (= this smoke) %.0f s = %.0f s (%.1f min)",
                     per_seed, x.nthreads, x.jobs, speed, est_main, est_rep, est_pre, est_main + est_rep + est_pre, (est_main + est_rep + est_pre) / 60))
        say("  (the speed-up on 18 jobs over 12 threads understates the balance of 144 jobs; the estimate is conservative in that respect)")
        try
            R = Dict((r.seed, r.job) => r for r in x.results)
            sio = IOBuffer(); ssay(y...) = println(sio, string(y...))
            sm = summarize(ssay, R, GS6_SEEDS; e0 = true, det_line = "(dry run)")
            st = String(take!(sio))
            say("summary dry run (test seeds 939001, 939002; code path check only, not an evaluation; 16-seed thresholds): OK, $(count(==('\n'), st)) lines, all values finite, gate code path -> $(sm.gate)")
        catch e
            push!(failed, "summary"); say("summary dry run FAIL :: $(emsg(e))")
        end
    end
    say(script_sha_line())
    say(@sprintf("elapsed %.1f s, nthreads %d", time() - t, Threads.nthreads()))
    say(isempty(failed) ? "smoke: GS-1..GS-7 PASS" : "smoke: FAIL $(failed)")
    write_out(joinpath(OUT930, "smoke.out"), String(take!(io)))
    return isempty(failed)
end

"the -t 1 side of GS-6 (a subprocess of gate_gs6): the GS-6 jobs sequentially forward, then in reverse order"
function main_smoke_t1()
    Threads.nthreads() == 1 || error("smoke_t1: nthreads $(Threads.nthreads()) != 1")
    jobs = gs6_jobs()
    println("NTHREADS $(Threads.nthreads())")
    t = time()
    for j in jobs
        r = run_job(j[1], j[2])
        println("F " * dig_line(r)); println(@sprintf("TIME %d %s %.3f %.3f %.3f %.3f", r.seed, r.job, r.t_total, r.t_score, r.t_learn, r.t_total - r.t_score - r.t_learn))
        flush(stdout)
    end
    println("FWD_SECONDS $(time() - t)")
    t = time()
    for j in reverse(jobs)
        r = run_job(j[1], j[2]); println("R " * dig_line(r)); flush(stdout)
    end
    println("REV_SECONDS $(time() - t)")
end

if MODE930 != ""
    if MODE930 == "smoke"
        main_smoke() || exit(1)
    elseif MODE930 == "smoke_t1"
        main_smoke_t1()
    elseif MODE930 == "run"
        main_run()
        exit(0)            # the verdict (including E0: MISS / INVALID / STOP_REDESIGN) is in out/s93_0.out
    else
        error("usage: s93_0_run.jl [smoke|run]")
    end
end
