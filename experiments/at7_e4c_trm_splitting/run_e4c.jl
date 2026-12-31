# run_e4c.jl — Stage AT7 E4c 確定仕様 r1.1（固定再帰則下の状態・共有遷移行列 P 自律拡張 × 単一保存財布 P^2 採餌 × クローン未見 k=3 外挿）
# 正本仕様: discussion/notes/S-AT7-E4C-TRM-TRANSITION-SPLITTING.md（r1.1）
# 単一定数源: experiments/at7_e4c_trm_splitting/e4c_config.toml（1 回だけ読み込み、freeze 照合もそのバイト列で行う）
# 使い方:
#   julia experiments/at7_e4c_trm_splitting/run_e4c.jl --mode unit   # G-ENG-PRE（DP 監査 + U1..U8 + 0 bytes + 集約保存 < 1e-12、使い捨て帯 991101..991110 のみ）
#   julia experiments/at7_e4c_trm_splitting/run_e4c.jl --mode run    # 凍結照合 + G-ENG-PRE -> O_EXCL ロック -> CAL(711401..32) -> TEST(711501..32)
# phenomenal_claim = :not_certified 固定。用語は「運用中の重み更新（連続学習）」。
using Random, LinearAlgebra, Statistics, Printf, TOML, SHA

const ROOT = normpath(joinpath(@__DIR__, "..", ".."))
const CFG_PATH = joinpath(@__DIR__, "e4c_config.toml")
const CFG_RAW = read(CFG_PATH)
const CFG = TOML.parse(String(copy(CFG_RAW)))

include(joinpath(@__DIR__, "dp_audit_e4c.jl"))

# ---- 定数（すべて e4c_config.toml から単一読込） ----
const T = Int(CFG["wallet"]["T"])
const T_E1 = Int(CFG["wallet"]["T_E1"])
const T_PROBE = Int(CFG["wallet"]["T_PROBE"])
const PROBE_PAIRS = Int(CFG["wallet"]["PROBE_PAIRS"])
const E_INIT = Int64(CFG["wallet"]["E_INIT"])
const E_SRC_INIT = Int64(CFG["wallet"]["E_SRC_INIT"])
const TOTAL_E = Int64(CFG["wallet"]["TOTAL_E"])
const C_SPLIT = Int64(CFG["wallet"]["C_SPLIT"])
const C_STATE = Int64(CFG["wallet"]["c_state"])

const O6 = Int(CFG["env"]["O"])
const S_ALLOC = Int(CFG["env"]["S_MAX_ALLOC"])
const S_FMAX = Int(CFG["env"]["FIXED_SMAX_ACTIVE"])
const ETA1_LO = Float64(CFG["env"]["eta1_lo"])
const ETA1_HI = Float64(CFG["env"]["eta1_hi"])
const ETA2 = Float64(CFG["env"]["eta2"])
const G_SAFE = Int64(CFG["env"]["G_safe"])
const L_SAFE = Int64(CFG["env"]["L_safe"])
const G_HUB = Int64(CFG["env"]["G_hub"])
const L_HUB = Int64(CFG["env"]["L_hub"])
const RHOS = Float64.(CFG["env"]["rho_env"])
const NR = length(RHOS)
const SIG_S = Float64(CFG["env"]["sigma_sig"])
const SIG_D = Float64(CFG["env"]["sigma_dist"])
const DX = Int(CFG["env"]["D_x"])
const DS = Int(CFG["env"]["D_sig"])
const DD = Int(CFG["env"]["D_dist"])

const P_OBS = Float64(CFG["e1"]["p_obs"])
const NH = Int(CFG["e1"]["heads"])
const ETA0 = Float64(CFG["e1"]["eta0"])
const ETA_N = Float64(CFG["e1"]["eta_n"])
const L2 = Float64(CFG["e1"]["l2"])
const GCLIP = Float64(CFG["e1"]["grad_clip"])
const LCLIP = Float64(CFG["e1"]["logit_clip"])
const RMS_EPS = Float64(CFG["e1"]["rms_eps"])
const N_GATE = Int(CFG["e1"]["n_gate"])
const FIFO_N = Int(CFG["e1"]["fifo"])
const KC = Int(CFG["e1"]["K"])
const FSCL_LR = Float64(CFG["e1"]["fscl_lr"])
const F_KEEP = Float64(CFG["e1"]["f_keep"])
const F_GAIN = Float64(CFG["e1"]["f_gain"])
const DEAD_WIN = Int(CFG["e1"]["dead_window"])
const RECODE = Int(CFG["e1"]["recode_last"])

const N_MIN = Int(CFG["predictor"]["n_min"])
const Z_ACT = Float64(CFG["predictor"]["z_act"])
const P_STAR = Float64(CFG["predictor"]["p_star"])
const Q_TOT_MIN = Float64(CFG["predictor"]["q_tot_min"])

const STM_CAP = Int(CFG["split"]["STM_CAP"])
const STM_CAP_NS = Int(CFG["split"]["STM_CAP_NO_STM"])
const H_PAY = Int(CFG["split"]["H_pay"])
const RETRY_CD = Int(CFG["split"]["RETRY_COOLDOWN"])
const T_VERIFY = Int(CFG["split"]["T_VERIFY"])
const VERIFY_LAG = Int(CFG["split"]["VERIFY_SETTLE_LAG"])
const PRUNE_CD = Int(CFG["split"]["PRUNE_COOLDOWN"])
const KAPPA0 = Float64(CFG["split"]["kappa0"])
const LAMBDA_BIC = Float64(CFG["split"]["lambda_bic"])
const LUMP_TOL = Float64(CFG["split"]["lump_tol"])
const PROB_FLOOR = Float64(CFG["split"]["prob_floor"])
const DENOM_EPS = Float64(CFG["split"]["denom_eps"])
const LN2 = log(2.0)

const BB_TIGHT = b_sched(CFG["timing"]["tight"], T)
const BB_LOOSE = b_sched(CFG["timing"]["loose"], T)

# 環境番号
const ENV_ALIAS = 1; const ENV_MIXED = 2; const ENV_USELESS = 3; const ENV_COIN = 4; const ENV_SIMPLE = 5
const ENVS = (ENV_ALIAS, ENV_MIXED, ENV_USELESS, ENV_COIN, ENV_SIMPLE)
const ENV_NAMES = ("BRANCH_ALIAS", "BRANCH_MIXED", "USELESS_BRANCH", "BRANCH_COIN", "BRANCH_SIMPLE")

# 腕番号（1..11 オンラインゲート腕、12=ORACLE_TOK 診断専用）
const E4C = 1; const FIXED_SMALL = 2; const FIXED_SMAX = 3; const SHARED_ROW = 4; const TRUNC1 = 5
const NO_LIQ = 6; const BIC = 7; const BIC_CAL = 8; const SPLITW = 9; const FREE = 10; const NO_STM = 11
const ORACLE_TOK = 12
const N_ARMS = 12
const ARM_NAMES = ("E4C_TRM_SPLIT", "FIXED_SMALL_S", "FIXED_S_MAX", "SHARED_ROW_LIVE", "TRUNCATED_1STEP",
                   "NO_LIQ_SPLIT", "PURE_BIC_TRANS", "PURE_BIC_CAL", "SPLIT_WALLET", "FREE_SPLIT",
                   "NO_STM_SPLIT", "ORACLE_TOKEN")

# 経路ビットフラグ（G-ENG 0 bytes 網羅監査用）
const P_NORMAL = UInt8(1)
const P_SPLIT  = UInt8(2)
const P_PRUNE  = UInt8(4)
const P_DEAD   = UInt8(8)
const P_SETTLE = UInt8(16)
const P_ALL    = P_NORMAL | P_SPLIT | P_PRUNE | P_DEAD | P_SETTLE

struct Params
    tau_ll::Float64
    e_reserve::Int64
    lambda::Float64
    rho_split::Int
end

# ---- 凍結 E1（連続観測 x_t -> 接地トークン 1..6、0 bytes） ----
struct FrozenE1
    isc::Float64
    Va::Matrix{Float64}    # NH x DX
    ca::Vector{Float64}    # NH
    C::Matrix{Float64}     # NH x KC
end

struct E1Eval
    opened::Bool
    t_open::Int
    conf::Matrix{Int}
    perm::NTuple{6,Int}    # perm[true_o] = codeword k
    n_opt::Int
    valid::Bool
    unused::Int
    ab_tok::Vector{Bool}   # length KC
    tgt_tok::Vector{Bool}  # length KC
end

struct Stream
    o::Vector{Int8}        # 真の生観測型（評価と ORACLE_TOKEN のみ参照）
    r::Vector{Int8}        # Phase 1 のみ 1/2、他は 0
    x::Matrix{Float64}     # DX x T（エージェントへの唯一入力）
    fe::FrozenE1
    tok::Vector{Int8}      # 参照符号化器結果（診断・U2 照合のみ）
    ev::E1Eval
    target::Vector{Bool}   # 長さ O6（真の o 空間の対象ハブ）
    pr_o::Vector{Int8}     # 独立プローブ T_PROBE 真生観測型
    pr_r::Vector{Int8}     # 独立プローブ T_PROBE 外部結果
    pr_x::Matrix{Float64}  # 独立プローブ連続観測
    pr_x_rs::Matrix{Float64} # 独立プローブ・ノイズ独立再抽選診断ストリーム x'_t
    pr_tok::Vector{Int8}
    pr_tok_rs::Vector{Int8}
end

@inline sig_clip(z::Float64) = 1.0 / (1.0 + exp(-clamp(z, -LCLIP, LCLIP)))

@inline function tokenize_frozen!(xt::Vector{Float64}, yt::Vector{Float64}, fe::FrozenE1, x::Matrix{Float64}, t::Int)
    isc = fe.isc
    @inbounds for i in 1:DX
        xt[i] = x[i, t] * isc
    end
    @inbounds for h in 1:NH
        z = fe.ca[h]
        for i in 1:DX
            z += fe.Va[h, i] * xt[i]
        end
        yt[h] = sig_clip(z)
    end
    kb = 1; bd = Inf
    @inbounds for k in 1:KC
        d2 = 0.0
        for h in 1:NH
            u = yt[h] - fe.C[h, k]
            d2 += u * u
        end
        if d2 < bd
            bd = d2; kb = k
        end
    end
    kb
end

function tokenize_ref(fe::FrozenE1, x::Matrix{Float64}, t::Int)
    xt = zeros(DX); yt = zeros(NH)
    tokenize_frozen!(xt, yt, fe, x, t)
end

function farthest_init!(C::Matrix{Float64}, F::Matrix{Float64}, fn::Int)
    best = 1; bn = -1.0
    for j in 1:fn
        s = 0.0
        for h in 1:NH; s += F[h, j] * F[h, j]; end
        s > bn && (bn = s; best = j)
    end
    for h in 1:NH; C[h, 1] = F[h, best]; end
    for k in 2:KC
        bi = 1; bd = -1.0
        for j in 1:fn
            md = Inf
            for p in 1:k-1
                d2 = 0.0
                for h in 1:NH; u = F[h, j] - C[h, p]; d2 += u * u; end
                d2 < md && (md = d2)
            end
            md > bd && (bd = md; bi = j)
        end
        for h in 1:NH; C[h, k] = F[h, bi]; end
    end
end

function relocate_dead!(C::Matrix{Float64}, f::Vector{Float64}, wins::Vector{Int}, F::Matrix{Float64}, fn::Int)
    nrel = 0
    for k in 1:KC
        wins[k] > 0 && continue
        bi = 1; bd = -1.0
        for j in 1:fn
            md = Inf
            for p in 1:KC
                p == k && continue
                d2 = 0.0
                for h in 1:NH; u = F[h, j] - C[h, p]; d2 += u * u; end
                d2 < md && (md = d2)
            end
            md > bd && (bd = md; bi = j)
        end
        for h in 1:NH; C[h, k] = F[h, bi]; end
        f[k] = 1.0 / KC
        nrel += 1
    end
    nrel
end

function train_e1(xe::Matrix{Float64}, f6::Matrix{Float64}, obs::Vector{Bool})
    n = size(xe, 2)
    V = zeros(NH, DX); c = zeros(NH); Va = zeros(NH, DX); ca = zeros(NH)
    nh = zeros(Int, NH); npoly = 0; ms = 0.0
    xt = zeros(DX); yt = zeros(NH)
    C = zeros(NH, KC); F = zeros(NH, FIFO_N); fh = 1; fn = 0; opened = false; t_open = 0
    f = fill(1.0 / KC, KC); wins = zeros(Int, KC); nrel = 0
    for t in 1:n
        s2 = 0.0
        @inbounds for i in 1:DX; v = xe[i, t]; s2 += v * v; end
        ms += (s2 / DX - ms) / t
        isc = 1.0 / sqrt(ms + RMS_EPS)
        @inbounds for i in 1:DX; xt[i] = xe[i, t] * isc; end
        if opened || minimum(nh) >= N_GATE
            @inbounds for h in 1:NH
                z = ca[h]
                for i in 1:DX; z += Va[h, i] * xt[i]; end
                yt[h] = sig_clip(z)
                F[h, fh] = yt[h]
            end
            fh = fh == FIFO_N ? 1 : fh + 1; fn = min(fn + 1, FIFO_N)
            if !opened
                if fn == FIFO_N; farthest_init!(C, F, fn); opened = true; t_open = t; end
            else
                kb = 1; bd = Inf
                @inbounds for k in 1:KC
                    s = 0.0
                    for h in 1:NH; u = yt[h] - C[h, k]; s += u * u; end
                    s *= f[k]
                    s < bd && (bd = s; kb = k)
                end
                @inbounds for h in 1:NH; C[h, kb] += FSCL_LR * (yt[h] - C[h, kb]); end
                @inbounds for k in 1:KC; f[k] = F_KEEP * f[k] + F_GAIN * (k == kb); end
                wins[kb] += 1
                if (t - t_open) % DEAD_WIN == 0
                    nrel += relocate_dead!(C, f, wins, F, fn); fill!(wins, 0)
                end
            end
        end
        if obs[t]
            @inbounds for h in 1:NH
                z = c[h]
                for i in 1:DX; z += V[h, i] * xt[i]; end
                g = sig_clip(z) - f6[h, t]
                eta = ETA0 / sqrt(1.0 + nh[h] / ETA_N)
                for i in 1:DX
                    gi = clamp(g * xt[i], -GCLIP, GCLIP)
                    V[h, i] -= eta * (gi + L2 * V[h, i])
                end
                c[h] -= eta * g
                nh[h] += 1
            end
            npoly += 1
            @inbounds for h in 1:NH
                for i in 1:DX; Va[h, i] += (V[h, i] - Va[h, i]) / npoly; end
                ca[h] += (c[h] - ca[h]) / npoly
            end
        end
    end
    opened || (fn > 0 && farthest_init!(C, F, fn))
    (fe = FrozenE1(1.0 / sqrt(ms + RMS_EPS), Va, ca, C), opened = opened, t_open = t_open, n_reloc = nrel)
end

function build_perms6()
    out = NTuple{6,Int}[]
    p = collect(1:6)
    function gen(idx)
        if idx == 7
            push!(out, (p[1], p[2], p[3], p[4], p[5], p[6])); return
        end
        for j in idx:6
            p[idx], p[j] = p[j], p[idx]; gen(idx + 1); p[idx], p[j] = p[j], p[idx]
        end
    end
    gen(1)
    sort!(out)
    out
end
const PERMS6 = build_perms6()

function e1_recode(fe::FrozenE1, xe::Matrix{Float64}, oe::Vector{Int8})
    n = size(xe, 2); conf = zeros(Int, O6, KC); xt = zeros(DX); yt = zeros(NH)
    for t in n-RECODE+1:n
        conf[oe[t], tokenize_frozen!(xt, yt, fe, xe, t)] += 1
    end
    conf
end

function e1_eval(conf::Matrix{Int}, opened::Bool, t_open::Int, tgt::Vector{Bool})
    sc = [sum(conf[o, p[o]] for o in 1:O6) for p in PERMS6]
    mx = maximum(sc)
    opt = [PERMS6[i] for i in eachindex(PERMS6) if sc[i] == mx]
    perm = opt[1]
    unused = count(k -> sum(conf[:, k]) == 0, 1:KC)
    img(p) = sort([p[o] for o in 1:O6 if tgt[o]])
    same_tgt = all(p -> img(p) == img(perm), opt)
    valid = opened && unused == 0 && same_tgt
    tgt_tok = [any(o -> tgt[o] && perm[o] == k, 1:O6) for k in 1:KC]
    ab_tok = [all(p -> p[1] == k || p[2] == k, opt) for k in 1:KC]
    E1Eval(opened, t_open, conf, perm, length(opt), valid, unused, ab_tok, tgt_tok)
end

# ---- 外生ストリーム生成（seed ごと、全腕・両タイミングで共有） ----
function haar(rng::AbstractRNG, n::Int)
    F = qr(randn(rng, n, n))
    Matrix(F.Q) .* transpose(sign.(diag(F.R)))
end

function gen_chain(rng::AbstractRNG, n::Int, env::Int, eta1::Float64, pi_b::Int, mixed_hub::Int)
    o = zeros(Int8, n); r = zeros(Int8, n)
    cur_ab = rand(rng) < 0.5 ? Int8(1) : Int8(2)
    for t in 1:n
        ph = (t - 1) % 3 + 1
        if ph == 1
            o[t] = cur_ab
            r[t] = cur_ab # A -> 1, B -> 2
        elseif ph == 2
            o[t] = rand(rng) < 0.5 ? Int8(3) : Int8(4)
            r[t] = Int8(0)
        else
            prev_ab = Int(o[t-2]); hub = Int(o[t-1])
            r[t] = Int8(0)
            if env == ENV_ALIAS || env == ENV_USELESS
                tgt_m = (pi_b == 1) ? (prev_ab == 1 ? Int8(5) : Int8(6)) : (prev_ab == 1 ? Int8(6) : Int8(5))
                o[t] = rand(rng) < eta1 ? Int8(11 - tgt_m) : tgt_m
            elseif env == ENV_MIXED
                if hub == mixed_hub
                    tgt_m = (pi_b == 1) ? (prev_ab == 1 ? Int8(5) : Int8(6)) : (prev_ab == 1 ? Int8(6) : Int8(5))
                    o[t] = rand(rng) < eta1 ? Int8(11 - tgt_m) : tgt_m
                else
                    o[t] = rand(rng) < 0.5 ? Int8(5) : Int8(6)
                end
            elseif env == ENV_COIN
                o[t] = rand(rng) < 0.5 ? Int8(5) : Int8(6)
            else # ENV_SIMPLE
                tgt_m = (hub == 3) ? Int8(5) : Int8(6)
                o[t] = rand(rng) < eta1 ? Int8(11 - tgt_m) : tgt_m
            end
            # 下流遷移 M1/M2 -> 次周期 A/B（両極性で反相関振動を対称保存、USELESS のみ 50/50）
            if env == ENV_USELESS
                cur_ab = rand(rng) < 0.5 ? Int8(1) : Int8(2)
            else
                if pi_b == 1
                    tgt_ab = (o[t] == 5) ? Int8(2) : Int8(1) # M1 -> B, M2 -> A
                else
                    tgt_ab = (o[t] == 6) ? Int8(2) : Int8(1) # M2 -> B, M1 -> A
                end
                cur_ab = rand(rng) < ETA2 ? Int8(3 - tgt_ab) : tgt_ab
            end
        end
    end
    (o = o, r = r)
end

function build_feedback(o::Vector{Int8})
    n = length(o); f6 = zeros(Float64, NH, n)
    @inbounds for t in 1:n; f6[Int(o[t]), t] = 1.0; end
    f6
end

function build_x(Q::Matrix{Float64}, U::Matrix{Float64}, o::Vector{Int8}, eps::Matrix{Float64}, xi::Matrix{Float64}, rho::Float64)
    n = length(o); x = zeros(DX, n); d = zeros(DD); s = sqrt(1.0 - rho * rho) * SIG_D; z = zeros(DX)
    @inbounds for t in 1:n
        v = Int(o[t])
        for i in 1:DS; z[i] = U[i, v] + SIG_S * eps[i, t]; end
        for j in 1:DD
            d[j] = t == 1 ? SIG_D * xi[j, 1] : rho * d[j] + s * xi[j, t]
            z[DS + j] = d[j]
        end
        mul!(view(x, :, t), Q, z)
    end
    x
end

function make_seed_bundle(seed::Int)
    rng = MersenneTwister(seed)
    Q = haar(rng, DX); U = haar(rng, DS)
    eta1 = ETA1_LO + (ETA1_HI - ETA1_LO) * rand(rng)
    pi_b = rand(rng) < 0.5 ? 1 : 2
    mixed_hub = rand(rng) < 0.5 ? 3 : 4
    obs = [rand(rng) < P_OBS for _ in 1:T_E1]
    # 各環境ごとに探索・運用・独立プローブ・ノイズ再抽選プローブの乱数を確定順で引く
    eps_e = randn(rng, DS, T_E1); xi_e = randn(rng, DD, T_E1)
    eps_o = randn(rng, DS, T); xi_o = randn(rng, DD, T)
    eps_p = randn(rng, DS, T_PROBE); xi_p = randn(rng, DD, T_PROBE)
    xi_p_rs = randn(rng, DD, T_PROBE)
    ex_chains = Tuple(gen_chain(rng, T_E1, e, eta1, pi_b, mixed_hub) for e in ENVS)
    op_chains = Tuple(gen_chain(rng, T, e, eta1, pi_b, mixed_hub) for e in ENVS)
    pr_chains = Tuple(gen_chain(rng, T_PROBE, e, eta1, pi_b, mixed_hub) for e in ENVS)
    tg(ids) = [i in ids for i in 1:O6]
    targets = (tg((3, 4)), tg((mixed_hub,)), tg(()), tg(()), tg(()))
    streams = Tuple(Tuple(begin
        rho = RHOS[ri]
        xe = build_x(Q, U, ex_chains[e].o, eps_e, xi_e, rho)
        tr = train_e1(xe, build_feedback(ex_chains[e].o), obs)
        ev = e1_eval(e1_recode(tr.fe, xe, ex_chains[e].o), tr.opened, tr.t_open, targets[e])
        xo = build_x(Q, U, op_chains[e].o, eps_o, xi_o, rho)
        tok = Int8[tokenize_ref(tr.fe, xo, t) for t in 1:T]
        xp = build_x(Q, U, pr_chains[e].o, eps_p, xi_p, rho)
        xprs = build_x(Q, U, pr_chains[e].o, eps_p, xi_p_rs, rho)
        pr_tok = Int8[tokenize_ref(tr.fe, xp, t) for t in 1:T_PROBE]
        pr_tok_rs = Int8[tokenize_ref(tr.fe, xprs, t) for t in 1:T_PROBE]
        Stream(op_chains[e].o, op_chains[e].r, xo, tr.fe, tok, ev, targets[e],
               pr_chains[e].o, pr_chains[e].r, xp, xprs, pr_tok, pr_tok_rs)
    end for e in ENVS) for ri in 1:NR)
    (seed = seed, eta1 = eta1, pi_b = pi_b, mixed_hub = mixed_hub, streams = streams)
end

# ---- 個体（全バッファ事前確保、毎歩 0 bytes） ----
mutable struct Agent
    arm::Int
    S0::Int
    cap::Int
    p::Params
    E_body::Int64; E_struct::Int64; E_src::Int64; E_sink::Int64
    ledger::Int64; bust::Bool
    alive::Bool; t_death::Int
    s_active::Int
    prev_tok::Int; prev2_tok::Int; prev_s::Int; prev_o::Int; tok::Int
    # 状態空間・遷移行列（事前確保 18x18）
    alpha::Matrix{Float64}
    emp_out::Vector{Int}
    r_cnt::Matrix{Int}       # 18 x 2
    r_n::Vector{Int}         # 18
    vis::Vector{Int}         # 18
    sn1::Vector{Int64}; sn2::Vector{Int64}  # Phase 1 安全採餌計数
    # 分裂・固定大・検証・シャドウ状態
    splitd::Vector{Bool}; hstar::Vector{Int}; split_t::Vector{Int}
    first_prev::Vector{Int}  # FIXED_SMAX 用（先読みなし）
    verifying::Vector{Bool}; verify_end::Vector{Int}
    clone_net::Vector{Int64}; shadow_net::Vector{Int64}
    sh_alpha::Matrix{Float64} # 6 x 18
    sh_emp::Vector{Int}
    sh_r_cnt::Matrix{Int}     # 6 x 2
    sh_r_n::Vector{Int}; sh_vis::Vector{Int}
    pending::Vector{Bool}; pend_h::Vector{Int}
    # 2 スロット遅延決済リングバッファ
    pend_act::Vector{Int}; pend_sh_act::Vector{Int}; pend_hub::Vector{Int}; pend_t::Vector{Int}
    phead::Int
    # STM リングバッファ（6 x STM_CAP）
    stm_prev::Matrix{Int8}; stm_next::Matrix{Int8}; stm_t::Matrix{Int}
    stm_n::Vector{Int}; stm_head::Vector{Int}; cool_until::Vector{Int}
    # 診断・統計
    cum_splits::Vector{Int}; first_split_t::Vector{Int}
    n_prune::Int; n_evals::Int; tau_exec::Int
    paid_split::Int64; paid_maint::Int64; paid_loss::Int64; gained::Int64
    viol::Int; overflow::Int; revive::Int; nonfinite::Int
    # 0 bytes 計算用作業領域
    act_mask::Vector{Bool}; sh_mask::Vector{Bool}
    P::Matrix{Float64}; P_sh::Matrix{Float64}; P_old::Matrix{Float64}
    cL::Vector{Int}; cR::Vector{Int}; cP::Vector{Int}
    v_next::Matrix{Float64}   # 6 x 2
    qVL::Vector{Float64}; qVR::Vector{Float64}; qVP::Vector{Float64}
    xt::Vector{Float64}; yt::Vector{Float64}
end

function make_agent(arm::Int, p::Params)
    s_init = arm == FIXED_SMAX ? S_FMAX : O6
    cap = arm == NO_STM ? STM_CAP_NS : STM_CAP
    alpha = zeros(Float64, S_ALLOC, S_ALLOC)
    if arm == FIXED_SMAX
        init_v = 1.0 / S_FMAX
        for o in 1:O6
            c1 = O6 + 2 * (o - 1) + 1; c2 = c1 + 1
            for o2 in 1:O6
                d1 = O6 + 2 * (o2 - 1) + 1; d2 = d1 + 1
                alpha[c1, d1] = init_v; alpha[c1, d2] = init_v
                alpha[c2, d1] = init_v; alpha[c2, d2] = init_v
            end
        end
    else
        init_v = 1.0 / O6
        for i in 1:O6, j in 1:O6
            alpha[i, j] = init_v
        end
    end
    a = Agent(arm, O6, cap, p,
              E_INIT, Int64(0), E_SRC_INIT, Int64(0), E_INIT, false, true, 0,
              s_init, 0, 0, 0, 0, 0,
              alpha, zeros(Int, S_ALLOC), zeros(Int, S_ALLOC, 2), zeros(Int, S_ALLOC), zeros(Int, S_ALLOC),
              ones(Int64, S_ALLOC), ones(Int64, S_ALLOC),
              falses(O6), zeros(Int, O6), zeros(Int, O6), zeros(Int, O6),
              falses(O6), zeros(Int, O6), zeros(Int64, O6), zeros(Int64, O6),
              zeros(Float64, O6, S_ALLOC), zeros(Int, O6), zeros(Int, O6, 2), zeros(Int, O6), zeros(Int, O6),
              falses(O6), zeros(Int, O6),
              zeros(Int, 2), zeros(Int, 2), zeros(Int, 2), zeros(Int, 2), 1,
              zeros(Int8, O6, STM_CAP), zeros(Int8, O6, STM_CAP), zeros(Int, O6, STM_CAP),
              zeros(Int, O6), ones(Int, O6), zeros(Int, O6),
              zeros(Int, O6), fill(T + 1, O6), 0, 0, T + 1, 0, 0, 0, 0, 0, 0, 0, 0,
              falses(S_ALLOC), falses(S_ALLOC),
              zeros(Float64, S_ALLOC, S_ALLOC), zeros(Float64, S_ALLOC, S_ALLOC), zeros(Float64, S_ALLOC, S_ALLOC),
              zeros(Int, O6), zeros(Int, O6), zeros(Int, O6),
              zeros(Float64, O6, 2), zeros(Float64, 2), zeros(Float64, 2), zeros(Float64, 2),
              zeros(Float64, DX), zeros(Float64, NH))
    if arm == SPLITW
        a.E_struct = div(E_INIT * p.rho_split, 100)
        a.E_body = E_INIT - a.E_struct
    end
    a
end

# ---- 0 bytes 補助関数群 ----
@inline base_tok(u::Int) = u <= O6 ? u : ((u - O6 - 1) >> 1) + 1
@inline child_idx(o::Int, is_c1::Bool) = O6 + 2 * (o - 1) + (is_c1 ? 1 : 2)

@inline function state_of(a::Agent, o::Int, prev::Int)
    if a.arm == FIXED_SMAX
        if prev == 0 || a.first_prev[o] == 0
            return child_idx(o, true)
        end
        return child_idx(o, prev == a.first_prev[o])
    end
    a.splitd[o] ? child_idx(o, prev == a.hstar[o]) : o
end

@inline function row_of(a::Agent, s::Int, o::Int)
    (a.arm == SHARED_ROW && a.splitd[o]) ? o : s
end

@inline function choose_safe(n1::Int64, n2::Int64)
    k = n1 + n2 - 2
    k < N_MIN && return 0
    n1 == n2 && return 0
    nm = n1 > n2 ? n1 : n2
    p = nm / (n1 + n2)
    p - Z_ACT * sqrt(p * (1.0 - p) / (k + 3)) > P_STAR ? (n1 > n2 ? 1 : 2) : 0
end

@inline function choose_lcb(q1::Float64, q2::Float64, keff::Int)
    qt = q1 + q2
    (qt < Q_TOT_MIN || keff < N_MIN) && return 0
    p1 = q1 / qt; p2 = q2 / qt
    p1 == p2 && return 0
    pm = p1 > p2 ? p1 : p2
    pm - Z_ACT * sqrt(pm * (1.0 - pm) / (keff + 3)) > P_STAR ? (p1 > p2 ? 1 : 2) : 0
end

@inline function cadd(a::Agent, x::Int64, y::Int64)
    r, f = Base.Checked.add_with_overflow(x, y)
    f && (a.overflow += 1)
    r
end

@inline function pay_body!(a::Agent, x::Int64)
    x <= 0 && return Int64(0)
    y = min(x, max(a.E_body, Int64(0)))
    a.E_body = cadd(a, a.E_body, -y); a.E_sink = cadd(a, a.E_sink, y)
    y
end

@inline function gain!(a::Agent, g::Int64)
    a.E_src = cadd(a, a.E_src, -g)
    if a.arm == SPLITW
        s = div(g * a.p.rho_split, 100)
        a.E_struct = cadd(a, a.E_struct, s); a.E_body = cadd(a, a.E_body, g - s)
    else
        a.E_body = cadd(a, a.E_body, g)
    end
    a.gained += g
end

@inline function die!(a::Agent, t::Int)
    a.alive = false; a.t_death = t
end

@inline function ledger!(a::Agent, x::Int64)
    a.arm == FREE || return
    a.bust && return
    a.ledger = cadd(a, a.ledger, x)
    a.ledger <= 0 && (a.bust = true; a.ledger = 0)
end

@inline function wallet_ok(a::Agent)
    a.E_body >= 0 && a.E_struct >= 0 && a.E_src >= 0 && a.E_sink >= 0 &&
    a.E_body + a.E_struct + a.E_src + a.E_sink == TOTAL_E
end

@inline function fill_active_mask!(m::Vector{Bool}, a::Agent)
    @inbounds for i in 1:S_ALLOC; m[i] = false; end
    @inbounds for o in 1:O6
        if a.arm == FIXED_SMAX || a.splitd[o]
            m[O6 + 2 * (o - 1) + 1] = true
            m[O6 + 2 * (o - 1) + 2] = true
        else
            m[o] = true
        end
    end
end

# 活性状態上の行正規化 P（0 bytes）
function build_P!(P::Matrix{Float64}, m::Vector{Bool}, a::Agent)
    fill_active_mask!(m, a)
    @inbounds for s in 1:S_ALLOC
        need = m[s] || (a.arm == SHARED_ROW && s <= O6 && a.splitd[s])
        if !need
            for v in 1:S_ALLOC; P[s, v] = 0.0; end
            continue
        end
        rs = 0.0
        for v in 1:S_ALLOC
            m[v] && (rs += a.alpha[s, v])
        end
        if rs > 0.0
            inv_rs = 1.0 / rs
            for v in 1:S_ALLOC
                P[s, v] = m[v] ? a.alpha[s, v] * inv_rs : 0.0
            end
        else
            for v in 1:S_ALLOC; P[s, v] = 0.0; end
        end
    end
end

# §3.2 2 歩展開（0 bytes）
function pred_p2(a::Agent, P::Matrix{Float64}, m::Vector{Bool}, r::Int, emp_r::Int)
    q1 = 0.0; q2 = 0.0; e_next = 0.0; e_term = 0.0
    @inbounds for u in 1:S_ALLOC
        m[u] || continue
        pu = P[r, u]
        pu == 0.0 && continue
        ru = (a.arm == SHARED_ROW && u > O6) ? base_tok(u) : u
        e_next += pu * a.emp_out[ru]
        for v in 1:S_ALLOC
            m[v] || continue
            p2 = pu * P[ru, v]
            p2 == 0.0 && continue
            rn = a.r_n[v]
            ws = rn / (a.vis[v] + 1.0)
            q1 += p2 * ws * ((a.r_cnt[v, 1] + 1.0) / (rn + 2.0))
            q2 += p2 * ws * ((a.r_cnt[v, 2] + 1.0) / (rn + 2.0))
            e_term += p2 * rn
        end
    end
    keff = min(emp_r, floor(Int, e_next), floor(Int, e_term))
    (q1, q2, keff)
end

# §3.2 1 歩打切り（TRUNCATED_1STEP 用、0 bytes）
function pred_p1(a::Agent, P::Matrix{Float64}, m::Vector{Bool}, r::Int, emp_r::Int)
    q1 = 0.0; q2 = 0.0; e_term = 0.0
    @inbounds for v in 1:S_ALLOC
        m[v] || continue
        pv = P[r, v]
        pv == 0.0 && continue
        rn = a.r_n[v]
        ws = rn / (a.vis[v] + 1.0)
        q1 += pv * ws * ((a.r_cnt[v, 1] + 1.0) / (rn + 2.0))
        q2 += pv * ws * ((a.r_cnt[v, 2] + 1.0) / (rn + 2.0))
        e_term += pv * rn
    end
    keff = min(emp_r, floor(Int, e_term))
    (q1, q2, keff)
end

# §3.3 シャドウ 2 歩予測 P_shadow^2（トークン ho だけ M_ho で畳み親行を sh_alpha[ho, :] に置換、0 bytes）
function pred_shadow_p2(a::Agent, P::Matrix{Float64}, m::Vector{Bool}, ho::Int)
    c1 = child_idx(ho, true); c2 = c1 + 1
    shm = a.sh_mask
    Psh = a.P_sh
    @inbounds for i in 1:S_ALLOC
        shm[i] = m[i]
    end
    @inbounds shm[c1] = false; shm[c2] = false; shm[ho] = true
    # P_sh 構築: 他の活性行 u は列 (c1, c2) -> ho に合算、親行 ho は sh_alpha[ho, :] を合算正規化
    @inbounds for u in 1:S_ALLOC
        if !shm[u]
            for v in 1:S_ALLOC; Psh[u, v] = 0.0; end
            continue
        end
        if u == ho
            rs = 0.0
            for v in 1:S_ALLOC
                if v == ho
                    rs += a.sh_alpha[ho, c1] + a.sh_alpha[ho, c2]
                elseif shm[v]
                    rs += a.sh_alpha[ho, v]
                end
            end
            if rs > 0.0
                inv_rs = 1.0 / rs
                for v in 1:S_ALLOC
                    if v == ho
                        Psh[ho, v] = (a.sh_alpha[ho, c1] + a.sh_alpha[ho, c2]) * inv_rs
                    elseif shm[v]
                        Psh[ho, v] = a.sh_alpha[ho, v] * inv_rs
                    else
                        Psh[ho, v] = 0.0
                    end
                end
            else
                for v in 1:S_ALLOC; Psh[ho, v] = 0.0; end
            end
        else
            ru = (a.arm == SHARED_ROW && u > O6) ? base_tok(u) : u
            for v in 1:S_ALLOC
                if v == ho
                    Psh[u, v] = P[ru, c1] + P[ru, c2]
                elseif shm[v]
                    Psh[u, v] = P[ru, v]
                else
                    Psh[u, v] = 0.0
                end
            end
        end
    end
    q1 = 0.0; q2 = 0.0; e_next = 0.0; e_term = 0.0
    @inbounds for u in 1:S_ALLOC
        shm[u] || continue
        pu = Psh[ho, u]
        pu == 0.0 && continue
        eu = (u == ho) ? a.sh_emp[ho] : a.emp_out[(a.arm == SHARED_ROW && u > O6) ? base_tok(u) : u]
        e_next += pu * eu
        for v in 1:S_ALLOC
            shm[v] || continue
            p2 = pu * Psh[u, v]
            p2 == 0.0 && continue
            rn = (v == ho) ? a.sh_r_n[ho] : a.r_n[v]
            vs = (v == ho) ? a.sh_vis[ho] : a.vis[v]
            rc1 = (v == ho) ? a.sh_r_cnt[ho, 1] : a.r_cnt[v, 1]
            rc2 = (v == ho) ? a.sh_r_cnt[ho, 2] : a.r_cnt[v, 2]
            ws = rn / (vs + 1.0)
            q1 += p2 * ws * ((rc1 + 1.0) / (rn + 2.0))
            q2 += p2 * ws * ((rc2 + 1.0) / (rn + 2.0))
            e_term += p2 * rn
        end
    end
    keff = min(a.sh_emp[ho], floor(Int, e_next), floor(Int, e_term))
    (q1, q2, keff)
end

@inline function stm_clear!(a::Agent, o::Int)
    a.stm_n[o] = 0; a.stm_head[o] = 1
end

@inline function stm_push!(a::Agent, o::Int, prev2::Int, nxt::Int, step_t::Int)
    h = a.stm_head[o]
    @inbounds begin
        a.stm_prev[o, h] = Int8(prev2)
        a.stm_next[o, h] = Int8(nxt)
        a.stm_t[o, h] = step_t
    end
    a.stm_head[o] = h == a.cap ? 1 : h + 1
    a.stm_n[o] = min(a.stm_n[o] + 1, a.cap)
end

@inline stm_pos(a::Agent, o::Int, i::Int) = a.stm_n[o] < a.cap ? i : mod1(a.stm_head[o] + i - 1, a.cap)

@inline xlogx(k::Int, n::Int) = k == 0 ? 0.0 : k * log(k / n)

# 区間 [i0, i1] で 1 歩遷移最尤対数尤度最大の単一文脈 h*（両群非空・同点は最小 h*、0 bytes）
function best_candidate_trans(a::Agent, o::Int, i0::Int, i1::Int)
    best = 0; bestll = -Inf
    cL = a.cL; cR = a.cR
    @inbounds for h in 1:O6
        for j in 1:O6; cL[j] = 0; cR[j] = 0; end
        nL = 0; nR = 0
        for i in i0:i1
            q = stm_pos(a, o, i)
            nt = Int(a.stm_next[o, q])
            if Int(a.stm_prev[o, q]) == h
                cL[nt] += 1; nL += 1
            else
                cR[nt] += 1; nR += 1
            end
        end
        (nL > 0 && nR > 0) || continue
        ll = 0.0
        for j in 1:O6
            ll += xlogx(cL[j], nL) + xlogx(cR[j], nR)
        end
        if ll > bestll
            bestll = ll; best = h
        end
    end
    best
end

# 既学習下流分布 v_next[nt, 1..2] の算出（分裂済み語は 2 子の訪問比加重、0 bytes）
function fill_v_next!(a::Agent)
    build_P!(a.P, a.act_mask, a)
    P = a.P; m = a.act_mask; vn = a.v_next
    @inbounds for nt in 1:O6
        vn[nt, 1] = 0.0; vn[nt, 2] = 0.0
        if a.arm == FIXED_SMAX || a.splitd[nt]
            c1 = child_idx(nt, true); c2 = c1 + 1
            r1 = (a.arm == SHARED_ROW) ? nt : c1
            r2 = (a.arm == SHARED_ROW) ? nt : c2
            w1 = a.vis[c1] + 1.0; w2 = a.vis[c2] + 1.0; ws_tot = w1 + w2
            w1 /= ws_tot; w2 /= ws_tot
            for v in 1:S_ALLOC
                m[v] || continue
                pv = w1 * P[r1, v] + w2 * P[r2, v]
                pv == 0.0 && continue
                rn = a.r_n[v]; wset = rn / (a.vis[v] + 1.0)
                vn[nt, 1] += pv * wset * ((a.r_cnt[v, 1] + 1.0) / (rn + 2.0))
                vn[nt, 2] += pv * wset * ((a.r_cnt[v, 2] + 1.0) / (rn + 2.0))
            end
        else
            for v in 1:S_ALLOC
                m[v] || continue
                pv = P[nt, v]
                pv == 0.0 && continue
                rn = a.r_n[v]; wset = rn / (a.vis[v] + 1.0)
                vn[nt, 1] += pv * wset * ((a.r_cnt[v, 1] + 1.0) / (rn + 2.0))
                vn[nt, 2] += pv * wset * ((a.r_cnt[v, 2] + 1.0) / (rn + 2.0))
            end
        end
    end
end

@inline function maxQ_hub(q1::Float64, q2::Float64)
    v1 = q1 * G_HUB - q2 * L_HUB
    v2 = q2 * G_HUB - q1 * L_HUB
    m = v1 > v2 ? v1 : v2
    m > 0.0 ? m : 0.0
end

# §3.3 / §3.4 STM 候補評価（0 bytes）。合格で h* (>0)、不合格で 0。
function eval_candidate(a::Agent, o::Int, t::Int)
    n = a.cap
    cL = a.cL; cR = a.cR; cP = a.cP
    if a.arm == BIC || a.arm == BIC_CAL
        h = best_candidate_trans(a, o, 1, n)
        h == 0 && return 0
        @inbounds for j in 1:O6; cL[j] = 0; cR[j] = 0; end
        nL = 0; nR = 0
        @inbounds for i in 1:n
            q = stm_pos(a, o, i); nt = Int(a.stm_next[o, q])
            if Int(a.stm_prev[o, q]) == h; cL[nt] += 1; nL += 1
            else; cR[nt] += 1; nR += 1; end
        end
        (nL > 0 && nR > 0) || return 0
        lls = 0.0; llp = 0.0; k_obs = 0
        @inbounds for j in 1:O6
            cp = cL[j] + cR[j]
            cp > 0 && (k_obs += 1)
            lls += xlogx(cL[j], nL) + xlogx(cR[j], nR)
            llp += xlogx(cp, n)
        end
        df = max(1, k_obs - 1)
        lam = a.arm == BIC ? LAMBDA_BIC : a.p.lambda
        return 2.0 * (lls - llp) > lam * df * log(n) ? h : 0
    end
    half = n >> 1
    h = best_candidate_trans(a, o, 1, half)
    h == 0 && return 0
    @inbounds for j in 1:O6; cL[j] = 0; cR[j] = 0; end
    nL = 0; nR = 0
    @inbounds for i in 1:half
        q = stm_pos(a, o, i); nt = Int(a.stm_next[o, q])
        if Int(a.stm_prev[o, q]) == h; cL[nt] += 1; nL += 1
        else; cR[nt] += 1; nR += 1; end
    end
    nP = nL + nR
    @inbounds for j in 1:O6; cP[j] = cL[j] + cR[j]; end
    # 保留後半: 片群空なら即棄却（Codex P4）
    nVL = 0; nVR = 0; dl = 0.0
    invO = 1.0 / O6
    @inbounds for i in half+1:n
        q = stm_pos(a, o, i); nt = Int(a.stm_next[o, q])
        pp = (cP[nt] + invO) / (nP + 1.0)
        if Int(a.stm_prev[o, q]) == h
            ps = (cL[nt] + invO) / (nL + 1.0); nVL += 1
        else
            ps = (cR[nt] + invO) / (nR + 1.0); nVR += 1
        end
        dl += log(ps) - log(pp)
    end
    (nVL > 0 && nVR > 0) || return 0
    isfinite(dl) || (a.nonfinite += 1; return 0)
    if a.arm == FREE || a.arm == NO_STM
        return dl > 0.0 ? h : 0
    end
    dl >= a.p.tau_ll || return 0
    # 凸最大 2 歩採算ゲート（§3.3）
    fill_v_next!(a)
    vn = a.v_next; qVL = a.qVL; qVR = a.qVR; qVP = a.qVP
    qVL[1] = 0.0; qVL[2] = 0.0; qVR[1] = 0.0; qVR[2] = 0.0
    @inbounds for i in half+1:n
        q = stm_pos(a, o, i); nt = Int(a.stm_next[o, q])
        if Int(a.stm_prev[o, q]) == h
            qVL[1] += vn[nt, 1]; qVL[2] += vn[nt, 2]
        else
            qVR[1] += vn[nt, 1]; qVR[2] += vn[nt, 2]
        end
    end
    qVL[1] /= nVL; qVL[2] /= nVL; qVR[1] /= nVR; qVR[2] /= nVR
    nv = nVL + nVR
    wL = nVL / nv; wR = nVR / nv
    qVP[1] = wL * qVL[1] + wR * qVR[1]; qVP[2] = wL * qVL[2] + wR * qVR[2]
    dr = wL * maxQ_hub(qVL[1], qVL[2]) + wR * maxQ_hub(qVR[1], qVR[2]) - maxQ_hub(qVP[1], qVP[2])
    t_old = a.stm_t[o, stm_pos(a, o, 1)]
    pv = n / max(1, t - t_old)
    H_PAY * pv * dr >= C_SPLIT + C_STATE * H_PAY ? h : 0
end

@inline function gate_ok(a::Agent)
    arm = a.arm
    (arm == E4C || arm == SHARED_ROW || arm == NO_STM || arm == ORACLE_TOK) && return a.E_body - C_SPLIT >= a.p.e_reserve
    arm == SPLITW && return a.E_struct >= C_SPLIT
    arm == FREE && return true
    a.E_body >= C_SPLIT # NO_LIQ / PURE_BIC_*
end

# §3.3 自己遷移・既分裂前駆込みの厳密集約保存分裂（0 bytes）
function exec_split!(a::Agent, o::Int, h::Int, t::Int)
    if a.arm == SPLITW
        a.E_struct = cadd(a, a.E_struct, -C_SPLIT); a.E_sink = cadd(a, a.E_sink, C_SPLIT); a.paid_split += C_SPLIT
    elseif a.arm == FREE
        ledger!(a, -C_SPLIT)
    else
        a.paid_split += pay_body!(a, C_SPLIT)
    end
    build_P!(a.P_old, a.act_mask, a)
    m_old = a.act_mask; P_old = a.P_old
    c1 = child_idx(o, true); c2 = c1 + 1

    # 1. シャドウ領域へ現在の親状態を退避（活性列上の alpha[o, :]）
    @inbounds for v in 1:S_ALLOC
        a.sh_alpha[o, v] = m_old[v] ? a.alpha[o, v] : 0.0
    end
    a.sh_emp[o] = a.emp_out[o]
    a.sh_r_cnt[o, 1] = a.r_cnt[o, 1]; a.sh_r_cnt[o, 2] = a.r_cnt[o, 2]
    a.sh_r_n[o] = a.r_n[o]; a.sh_vis[o] = a.vis[o]

    # 2. 流入列の再配分（すべての旧活性行 u != o、および既に検証中の他語 o' の sh_alpha[o', :]）
    @inbounds for u in 1:S_ALLOC
        m_old[u] || continue
        u == o && continue
        mass = a.alpha[u, o]
        if base_tok(u) == h
            a.alpha[u, c1] = mass; a.alpha[u, c2] = 0.0
        else
            a.alpha[u, c1] = 0.0; a.alpha[u, c2] = mass
        end
        a.alpha[u, o] = 0.0
    end
    # SHARED_ROW 用: 既に分裂している他の親行 o' の列 o も変換
    if a.arm == SHARED_ROW
        @inbounds for op in 1:O6
            (op != o && a.splitd[op]) || continue
            mass = a.alpha[op, o]
            if op == h
                a.alpha[op, c1] = mass; a.alpha[op, c2] = 0.0
            else
                a.alpha[op, c1] = 0.0; a.alpha[op, c2] = mass
            end
            a.alpha[op, o] = 0.0
        end
    end
    @inbounds for op in 1:O6
        (op != o && a.splitd[op]) || continue
        mass = a.sh_alpha[op, o]
        if op == h
            a.sh_alpha[op, c1] = mass; a.sh_alpha[op, c2] = 0.0
        else
            a.sh_alpha[op, c1] = 0.0; a.sh_alpha[op, c2] = mass
        end
        a.sh_alpha[op, o] = 0.0
    end
    # 自身の sh_alpha[o, :] の自己遷移列も c1/c2 へ移しておく（列表現を現行活性集合へ整合）
    @inbounds begin
        sm = a.sh_alpha[o, o]
        if o == h
            a.sh_alpha[o, c1] = sm; a.sh_alpha[o, c2] = 0.0
        else
            a.sh_alpha[o, c1] = 0.0; a.sh_alpha[o, c2] = sm
        end
        a.sh_alpha[o, o] = 0.0
    end
    # SHARED_ROW の親行 alpha[o, :] 自身の自己遷移列も c1/c2 へ移す
    if a.arm == SHARED_ROW
        @inbounds begin
            sm = a.alpha[o, o]
            if o == h
                a.alpha[o, c1] = sm; a.alpha[o, c2] = 0.0
            else
                a.alpha[o, c1] = 0.0; a.alpha[o, c2] = sm
            end
            a.alpha[o, o] = 0.0
        end
    end

    # 3. 子の流出行（自己遷移質量を含む厳密保存配分、軽量集中度 kappa0 = 2.0）
    @inbounds for ci in (c1, c2)
        for v in 1:S_ALLOC
            a.alpha[ci, v] = 0.0
        end
        for v in 1:S_ALLOC
            (m_old[v] && v != o) && (a.alpha[ci, v] = KAPPA0 * P_old[o, v])
        end
        if o == h
            a.alpha[ci, c1] = KAPPA0 * P_old[o, o]
        else
            a.alpha[ci, c2] = KAPPA0 * P_old[o, o]
        end
        a.emp_out[ci] = 0
        a.r_cnt[ci, 1] = a.r_cnt[o, 1]; a.r_cnt[ci, 2] = a.r_cnt[o, 2]
        a.r_n[ci] = a.r_n[o]; a.vis[ci] = a.vis[o]
        a.sn1[ci] = a.sn1[o]; a.sn2[ci] = a.sn2[o]
    end

    a.splitd[o] = true; a.hstar[o] = h; a.split_t[o] = t
    a.verifying[o] = true; a.verify_end[o] = t + T_VERIFY + VERIFY_LAG
    a.clone_net[o] = 0; a.shadow_net[o] = 0
    a.pending[o] = false
    stm_clear!(a, o)
    a.s_active += 1
    a.cum_splits[o] += 1
    a.tau_exec > T && (a.tau_exec = t)
    t < a.first_split_t[o] && (a.first_split_t[o] = t)
    a.E_body <= 0 && die!(a, t)
    nothing
end

# §3.3 刈り込み（流入列合算＋シャドウ復元、0 bytes）
function prune!(a::Agent, o::Int, t::Int)
    c1 = child_idx(o, true); c2 = c1 + 1
    fill_active_mask!(a.act_mask, a)
    m = a.act_mask
    # 流入列合算 c1, c2 -> o
    @inbounds for u in 1:S_ALLOC
        m[u] || continue
        (u == c1 || u == c2) && continue
        a.alpha[u, o] = a.alpha[u, c1] + a.alpha[u, c2]
        a.alpha[u, c1] = 0.0; a.alpha[u, c2] = 0.0
    end
    if a.arm == SHARED_ROW
        @inbounds for op in 1:O6
            (op != o && a.splitd[op]) || continue
            a.alpha[op, o] = a.alpha[op, c1] + a.alpha[op, c2]
            a.alpha[op, c1] = 0.0; a.alpha[op, c2] = 0.0
        end
    end
    @inbounds for op in 1:O6
        (op != o && a.splitd[op]) || continue
        a.sh_alpha[op, o] = a.sh_alpha[op, c1] + a.sh_alpha[op, c2]
        a.sh_alpha[op, c1] = 0.0; a.sh_alpha[op, c2] = 0.0
    end
    # 親行・親結果表の復元
    @inbounds for v in 1:S_ALLOC
        if v == o
            a.alpha[o, o] = a.sh_alpha[o, c1] + a.sh_alpha[o, c2]
        elseif v == c1 || v == c2
            a.alpha[o, v] = 0.0
        else
            a.alpha[o, v] = a.sh_alpha[o, v]
        end
        a.alpha[c1, v] = 0.0; a.alpha[c2, v] = 0.0
    end
    a.emp_out[o] = a.sh_emp[o]
    a.r_cnt[o, 1] = a.sh_r_cnt[o, 1]; a.r_cnt[o, 2] = a.sh_r_cnt[o, 2]
    a.r_n[o] = a.sh_r_n[o]; a.vis[o] = a.sh_vis[o]
    a.splitd[o] = false; a.verifying[o] = false
    a.s_active -= 1
    stm_clear!(a, o)
    a.cool_until[o] = t + PRUNE_CD
    a.n_prune += 1
    nothing
end

# ---- 1 歩実行（§3.1 (a)〜(g)、全経路 0 bytes） ----
function step_agent!(a::Agent, st::Stream, bb::Vector{Int64}, t::Int)
    if !a.alive
        a.E_body > 0 && (a.revive += 1)
        wallet_ok(a) || (a.viol += 1)
        return P_DEAD
    end
    flags = P_NORMAL

    # (a) 維持費決済
    if a.arm == SPLITW
        extra = C_STATE * (a.s_active - a.S0)
        while extra > a.E_struct && a.s_active > a.S0
            r = 0; rt = -1
            @inbounds for j in 1:O6
                (a.splitd[j] && a.split_t[j] > rt) && (r = j; rt = a.split_t[j])
            end
            r == 0 && break
            prune!(a, r, t); flags |= P_PRUNE
            extra = C_STATE * (a.s_active - a.S0)
        end
        a.E_struct = cadd(a, a.E_struct, -extra); a.E_sink = cadd(a, a.E_sink, extra); a.paid_maint += extra
        a.paid_maint += pay_body!(a, bb[t])
    elseif a.arm == FREE
        a.paid_maint += pay_body!(a, bb[t])
        ledger!(a, -(bb[t] + C_STATE * (a.s_active - a.S0)))
    else
        a.paid_maint += pay_body!(a, bb[t] + C_STATE * (a.s_active - a.S0))
    end
    if a.E_body <= 0
        die!(a, t); wallet_ok(a) || (a.viol += 1); return flags
    end

    # (b) 連続観測 x_t の凍結 E1 符号化と 1 歩遷移更新・STM 格納
    o = a.arm == ORACLE_TOK ? Int(st.o[t]) : tokenize_frozen!(a.xt, a.yt, st.fe, st.x, t)
    a.tok = o
    if a.arm == FIXED_SMAX && a.prev_tok > 0 && a.first_prev[o] == 0
        a.first_prev[o] = a.prev_tok
    end
    s = state_of(a, o, a.prev_tok)

    if t >= 2
        r_prev = row_of(a, a.prev_s, a.prev_o)
        @inbounds a.alpha[r_prev, s] += 1.0
        @inbounds a.emp_out[r_prev] += 1
        if a.splitd[a.prev_o]
            @inbounds a.sh_alpha[a.prev_o, s] += 1.0
            @inbounds a.sh_emp[a.prev_o] += 1
        end
        if t >= 3 && !a.splitd[a.prev_o] && a.arm != FIXED_SMALL && a.arm != FIXED_SMAX && a.arm != TRUNC1
            stm_push!(a, a.prev_o, a.prev2_tok, o, t - 1)
        end
    end

    # (c) 行動決定 -> 決済 -> 局所結果更新
    ph = (t - 1) % 3 + 1
    if ph == 1
        asafe = choose_safe(a.sn1[s], a.sn2[s])
        rt = Int(st.r[t])
        # (c1) 2 歩前ハブ予約の遅延決済
        if t >= 4
            @inbounds for sl in 1:2
                if a.pend_t[sl] == t - 2
                    flags |= P_SETTLE
                    ah = a.pend_act[sl]; ash = a.pend_sh_act[sl]; ho = a.pend_hub[sl]; pt = a.pend_t[sl]
                    pnl_c = ah == 0 ? Int64(0) : (ah == rt ? G_HUB : -L_HUB)
                    pnl_s = ash == 0 ? Int64(0) : (ash == rt ? G_HUB : -L_HUB)
                    if pnl_c > 0
                        gain!(a, pnl_c); ledger!(a, pnl_c)
                    elseif pnl_c < 0
                        a.paid_loss += pay_body!(a, -pnl_c); ledger!(a, pnl_c)
                    end
                    if a.verifying[ho] && pt > a.split_t[ho] && pt <= a.split_t[ho] + T_VERIFY
                        a.clone_net[ho] += pnl_c; a.shadow_net[ho] += pnl_s
                    end
                    a.pend_t[sl] = 0
                end
            end
            if a.E_body <= 0
                die!(a, t); wallet_ok(a) || (a.viol += 1); return flags
            end
        end
        # (c2) 基礎安全行動決済
        if asafe != 0
            if asafe == rt
                gain!(a, G_SAFE); ledger!(a, G_SAFE)
            else
                a.paid_loss += pay_body!(a, L_SAFE); ledger!(a, -L_SAFE)
            end
            if a.E_body <= 0
                die!(a, t); wallet_ok(a) || (a.viol += 1); return flags
            end
        end
        # (c3) 局所結果表更新
        @inbounds begin
            a.r_cnt[s, rt] += 1; a.r_n[s] += 1
            rt == 1 ? (a.sn1[s] += 1) : (a.sn2[s] += 1)
            if a.splitd[o]
                a.sh_r_cnt[o, rt] += 1; a.sh_r_n[o] += 1
            end
        end
    elseif ph == 2
        build_P!(a.P, a.act_mask, a)
        r = row_of(a, s, o)
        if a.arm == TRUNC1
            q1, q2, keff = pred_p1(a, a.P, a.act_mask, r, a.emp_out[r])
            ah = choose_lcb(q1, q2, keff)
            ash = 0
        else
            q1, q2, keff = pred_p2(a, a.P, a.act_mask, r, a.emp_out[r])
            ah = choose_lcb(q1, q2, keff)
            ash = 0
            if a.verifying[o]
                q1s, q2s, keffs = pred_shadow_p2(a, a.P, a.act_mask, o)
                ash = choose_lcb(q1s, q2s, keffs)
            end
        end
        sl = a.phead
        @inbounds begin
            a.pend_act[sl] = ah; a.pend_sh_act[sl] = ash; a.pend_hub[sl] = o; a.pend_t[sl] = t
        end
        a.phead = sl == 2 ? 1 : 2
    end

    # (d) 訪問数更新
    @inbounds begin
        a.vis[s] += 1
        a.splitd[o] && (a.sh_vis[o] += 1)
    end

    # (e) 遅延ライブ刈り込み判定（t == split_t + T_VERIFY + 2）
    @inbounds for ho in 1:O6
        if a.verifying[ho] && t == a.verify_end[ho]
            a.verifying[ho] = false
            if a.clone_net[ho] <= a.shadow_net[ho] + C_STATE * T_VERIFY
                prune!(a, ho, t); flags |= P_PRUNE
            end
        end
    end

    # (f) STM 候補評価
    if t >= 3 && !a.splitd[a.prev_o] && t >= a.cool_until[a.prev_o] && a.stm_n[a.prev_o] == a.cap &&
       a.arm != FIXED_SMALL && a.arm != FIXED_SMAX && a.arm != TRUNC1
        a.n_evals += 1
        h = eval_candidate(a, a.prev_o, t)
        if h > 0
            a.pending[a.prev_o] = true; a.pend_h[a.prev_o] = h
        else
            a.cool_until[a.prev_o] = t + RETRY_CD
        end
    end

    # (g) 保留分裂実行
    @inbounds for oc in 1:O6
        a.pending[oc] || continue
        gate_ok(a) || continue
        exec_split!(a, oc, a.pend_h[oc], t); flags |= P_SPLIT
        !a.alive && break
    end

    a.prev2_tok = a.prev_tok; a.prev_tok = o; a.prev_s = s; a.prev_o = o
    wallet_ok(a) || (a.viol += 1)
    flags
end

# ---- 読み取り専用クローン未見 k=3（独立プローブ 299 対）評価 ----
function eval_k3_probe(a::Agent, pr_tok::Vector{Int8}, pr_o::Vector{Int8}, pr_r::Vector{Int8}; pool_children::Bool = false)
    !a.alive && return LN2
    fill_active_mask!(a.act_mask, a)
    m = a.act_mask
    # 実効 1 歩遷移行列 P_eff を構成
    P_eff = zeros(Float64, S_ALLOC, S_ALLOC)
    for s in 1:S_ALLOC
        m[s] || continue
        os = base_tok(s)
        if pool_children && a.splitd[os]
            c1 = child_idx(os, true); c2 = c1 + 1
            rs = 0.0
            for v in 1:S_ALLOC; m[v] && (rs += a.alpha[c1, v] + a.alpha[c2, v]); end
            if rs > 0.0
                for v in 1:S_ALLOC; m[v] && (P_eff[s, v] = (a.alpha[c1, v] + a.alpha[c2, v]) / rs); end
            end
        else
            r = (a.arm == SHARED_ROW && a.splitd[os]) ? os : s
            rs = 0.0
            for v in 1:S_ALLOC; m[v] && (rs += a.alpha[r, v]); end
            if rs > 0.0
                for v in 1:S_ALLOC; m[v] && (P_eff[s, v] = a.alpha[r, v] / rs); end
            end
        end
    end
    P3 = P_eff * P_eff * P_eff
    tot_ll = 0.0; n_pairs = 0
    for t in 1:3:(T_PROBE - 3)
        o0 = a.arm == ORACLE_TOK ? Int(pr_o[t]) : Int(pr_tok[t])
        prev0 = t == 1 ? 0 : (a.arm == ORACLE_TOK ? Int(pr_o[t - 1]) : Int(pr_tok[t - 1]))
        s0 = state_of(a, o0, prev0)
        y3 = Int(pr_r[t + 3])
        q1 = 0.0; q2 = 0.0
        for v in 1:S_ALLOC
            m[v] || continue
            p3 = P3[s0, v]
            p3 == 0.0 && continue
            rn = a.r_n[v]
            ws = rn / (a.vis[v] + 1.0)
            q1 += p3 * ws * ((a.r_cnt[v, 1] + 1.0) / (rn + 2.0))
            q2 += p3 * ws * ((a.r_cnt[v, 2] + 1.0) / (rn + 2.0))
        end
        qt = q1 + q2
        py = qt > DENOM_EPS ? clamp((y3 == 1 ? q1 : q2) / qt, PROB_FLOOR, 1.0 - PROB_FLOOR) : 0.5
        tot_ll += -log(py)
        n_pairs += 1
    end
    n_pairs == PROBE_PAIRS || error("probe pairs mismatch: $n_pairs != $PROBE_PAIRS")
    tot_ll / n_pairs
end

function run_episode(arm::Int, st::Stream, bb::Vector{Int64}, p::Params; audit_alloc::Bool = false)
    a = make_agent(arm, p)
    max_b = 0; max_ms = 0.0; seen = UInt8(0)
    if audit_alloc
        for t in 1:T
            t0 = time_ns()
            b = @allocated (fl = step_agent!(a, st, bb, t))
            ms = (time_ns() - t0) * 1e-6
            b > max_b && (max_b = b)
            ms > max_ms && (max_ms = ms)
            seen |= fl
        end
    else
        for t in 1:T
            step_agent!(a, st, bb, t)
        end
    end
    sc = !a.alive ? Int64(0) : (arm == FREE ? (a.bust ? Int64(0) : a.ledger) : (a.E_body + a.E_struct))
    ev = st.ev
    # 真分裂到達判定（§4）
    max_split_t = T - T_VERIFY - VERIFY_LAG
    reach = ev.valid && a.alive
    unnec_res = 0
    for k in 1:O6
        if ev.tgt_tok[k]
            reach = reach && a.splitd[k] && ev.ab_tok[a.hstar[k]] && a.split_t[k] <= max_split_t
        else
            a.splitd[k] && (unnec_res += 1)
            reach = reach && !a.splitd[k]
        end
    end
    cum_unnec = sum(ev.tgt_tok[k] ? 0 : a.cum_splits[k] for k in 1:O6)
    k3_ll = eval_k3_probe(a, st.pr_tok, st.pr_o, st.pr_r; pool_children = false)
    k3_sh_clone = arm == E4C ? eval_k3_probe(a, st.pr_tok, st.pr_o, st.pr_r; pool_children = true) : LN2
    k3_rs = arm == E4C ? eval_k3_probe(a, st.pr_tok_rs, st.pr_o, st.pr_r; pool_children = false) : LN2
    k3_rs_sh = arm == E4C ? eval_k3_probe(a, st.pr_tok_rs, st.pr_o, st.pr_r; pool_children = true) : LN2
    (alive = a.alive, score = sc, reach = reach, unnec_res = unnec_res, cum_unnec = cum_unnec,
     cum_splits = sum(a.cum_splits), tau = a.tau_exec, n_prune = a.n_prune,
     k3_ll = k3_ll, k3_sh_clone = k3_sh_clone, k3_rs = k3_rs, k3_rs_sh = k3_rs_sh,
     viol = a.viol, ovf = a.overflow, rev = a.revive, nf = a.nonfinite,
     max_b = max_b, max_ms = max_ms, seen = seen)
end

# ---- 厳密統計関数（二項・McNemar・CP 上限・UB95・Holm-Bonferroni） ----
logfact(n::Int) = n <= 1 ? 0.0 : sum(log(k) for k in 2:n)
logbinom(n::Int, k::Int) = logfact(n) - logfact(k) - logfact(n - k)
binom_upper_p(k::Int, n::Int; p0::Float64 = 0.5) = sum(exp(logbinom(n, i) + i * log(p0) + (n - i) * log(1 - p0)) for i in k:n)
mcnemar_one_sided_p(b::Int, c::Int) = (b + c == 0) ? 1.0 : binom_upper_p(b, b + c; p0 = 0.5)
cp_upper(k::Int, n::Int; alpha::Float64 = 0.05) = k == n ? 1.0 : (k == 0 ? 1.0 - alpha^(1.0 / n) : begin
    lo, hi = 0.0, 1.0
    for _ in 1:80
        mid = 0.5 * (lo + hi)
        cdf = sum(exp(logbinom(n, i) + i * log(mid) + (n - i) * log(1 - mid)) for i in 0:k)
        cdf > alpha ? (lo = mid) : (hi = mid)
    end
    hi
end)

# 正規化不完全ベータ（連分数）で t_{0.95, 31} を独立算出
function betacf(a::Float64, b::Float64, x::Float64)
    qab = a + b; qap = a + 1.0; qam = a - 1.0
    c = 1.0; d = 1.0 - qab * x / qap; abs(d) < 1e-30 && (d = 1e-30); d = 1.0 / d; h = d
    for m in 1:200
        m2 = 2 * m
        aa = m * (b - m) * x / ((qam + m2) * (a + m2))
        d = 1.0 + aa * d; abs(d) < 1e-30 && (d = 1e-30); c = 1.0 + aa / c; abs(c) < 1e-30 && (c = 1e-30)
        d = 1.0 / d; h *= d * c
        aa = -(a + m) * (qab + m) * x / ((a + m2) * (qap + m2))
        d = 1.0 + aa * d; abs(d) < 1e-30 && (d = 1e-30); c = 1.0 + aa / c; abs(c) < 1e-30 && (c = 1e-30)
        d = 1.0 / d; del = d * c; h *= del
        abs(del - 1.0) < 1e-12 && break
    end
    h
end
function reg_ibeta(a::Float64, b::Float64, x::Float64)
    bt = (x == 0.0 || x == 1.0) ? 0.0 : exp(lgamma_approx(a + b) - lgamma_approx(a) - lgamma_approx(b) + a * log(x) + b * log(1.0 - x))
    x < (a + 1.0) / (a + b + 2.0) ? bt * betacf(a, b, x) / a : 1.0 - bt * betacf(b, a, 1.0 - x) / b
end
function lgamma_approx(z::Float64)
    # Lanczos approximation (15 digits)
    g = 7.0
    p = (0.99999999999980993, 676.5203681218851, -1259.1392167224028, 771.32342877765313,
         -176.61502916214059, 12.507343278686905, -0.13857109526572012, 9.9843695780195716e-6, 1.5056327351493116e-7)
    z -= 1.0
    x = p[1]
    for i in 2:9; x += p[i] / (z + i - 1); end
    t = z + g + 0.5
    0.5 * log(2 * pi) + (z + 0.5) * log(t) - t + log(x)
end
function t_quantile_95(df::Int)
    lo, hi = 0.0, 10.0
    for _ in 1:80
        mid = 0.5 * (lo + hi)
        x = df / (df + mid * mid)
        cdf = 1.0 - 0.5 * reg_ibeta(0.5 * df, 0.5, x)
        cdf < 0.95 ? (lo = mid) : (hi = mid)
    end
    0.5 * (lo + hi)
end
const T95_31 = t_quantile_95(31)

function ub95_diff(ctrl::Vector{Int64}, main::Vector{Int64})
    d = Float64.(ctrl .- main)
    all(==(0.0), d) && return 0.0
    mean(d) + T95_31 * std(d; corrected = true) / sqrt(length(d))
end

function holm_adjust(pvals::Vector{Float64})
    m = length(pvals)
    ord = sortperm(pvals)
    adj = zeros(Float64, m)
    running = 0.0
    for (rank, idx) in enumerate(ord)
        v = min(1.0, (m - rank + 1) * pvals[idx])
        running = max(running, v)
        adj[idx] = running
    end
    adj
end

# ---- 凍結照合（単一読込・正規 4 パス厳密一致） ----
function verify_freeze()
    fpath = joinpath(ROOT, "experiments", "freeze-at7-e4c.txt")
    isfile(fpath) || error("凍結マニフェストがない: $fpath")
    expected = [
        "discussion/notes/S-AT7-E4C-TRM-TRANSITION-SPLITTING.md",
        "experiments/at7_e4c_trm_splitting/e4c_config.toml",
        "experiments/at7_e4c_trm_splitting/dp_audit_e4c.jl",
        "experiments/at7_e4c_trm_splitting/run_e4c.jl",
    ]
    lines = [strip(l) for l in eachline(fpath) if !isempty(strip(l))]
    length(lines) == 4 || error("凍結マニフェストの行数が 4 でない: $(length(lines))")
    seen = String[]
    for l in lines
        parts = split(l)
        length(parts) == 2 || error("不正な凍結行: $l")
        h, rel = String(parts[1]), String(parts[2])
        push!(seen, rel)
        abs_p = joinpath(ROOT, rel)
        actual = rel == "experiments/at7_e4c_trm_splitting/e4c_config.toml" ? bytes2hex(sha256(CFG_RAW)) : bytes2hex(sha256(read(abs_p)))
        actual == h || error("SHA-256 不一致: $rel (manifest=$h, actual=$actual)")
        if rel == expected[1]
            actual == CFG["meta"]["spec_sha256"] || error("config spec_sha256 不一致")
        end
    end
    Set(seen) == Set(expected) || error("凍結パス集合不一致")
    println("FREEZE VERIFY: PASS (4/4 canonical paths verified, manifest sha256=$(bytes2hex(sha256(read(fpath)))))")
    true
end

# ---- G-ENG-PRE（U1..U8 ユニット監査・使い捨て帯 991101..991110 のみ） ----
function run_unit_audit()
    ok = Bool[]
    chk(name, c) = (push!(ok, c); println(c ? "  ok   " : "  FAIL ", name); c)
    println("=== E4c G-ENG-PRE Unit Audit (disposable band 991101..991110) ===")

    # U1: DP 監査
    chk("U1 dp_audit_e4c PASS", dp_audit_report())

    # U2: 使い捨て帯で全 5 経路発火・全 0 bytes・max <= 2.0 ms ＋ 負対照
    p_u = Params(Float64(CFG["cal"]["unit_tau_ll"]), Int64(CFG["cal"]["unit_e_reserve"]),
                 Float64(CFG["cal"]["unit_lambda_bic"]), Int(CFG["cal"]["unit_rho_split"]))
    b1 = make_seed_bundle(Int(CFG["seeds"]["unit_first"]))
    # Warm-up JIT on every arm/path
    for arm in (E4C, FIXED_SMALL, FIXED_SMAX, SHARED_ROW, TRUNC1, NO_LIQ, BIC, SPLITW, FREE, NO_STM, ORACLE_TOK)
        run_episode(arm, b1.streams[2][ENV_ALIAS], BB_TIGHT, p_u; audit_alloc = false)
    end
    # Verify all 5 paths fire with 0 bytes on audited runs (E4C ALIAS TIGHT, NO_LIQ ALIAS TIGHT [P_DEAD], FREE COIN TIGHT [P_PRUNE])
    r_e4c = run_episode(E4C, b1.streams[2][ENV_ALIAS], BB_TIGHT, p_u; audit_alloc = true)
    r_noliq = run_episode(NO_LIQ, b1.streams[2][ENV_ALIAS], BB_TIGHT, p_u; audit_alloc = true)
    r_nostm = run_episode(NO_STM, b1.streams[2][ENV_COIN], BB_LOOSE, p_u; audit_alloc = true)
    seen_all = r_e4c.seen | r_noliq.seen | r_nostm.seen
    max_b = max(r_e4c.max_b, r_noliq.max_b, r_nostm.max_b)
    max_ms = max(r_e4c.max_ms, r_noliq.max_ms, r_nostm.max_ms)
    neg_ctrl_b = @allocated zeros(Float64, 64)
    chk(@sprintf("U2 0-bytes all 5 paths (seen=0x%02x == 0x%02x): max_b=%d, max_ms=%.4f ms <= %.1f ms, neg_ctrl=%d B",
                 seen_all, P_ALL, max_b, max_ms, Float64(CFG["gates"]["max_step_ms"]), neg_ctrl_b),
        seen_all == P_ALL && max_b == 0 && max_ms <= Float64(CFG["gates"]["max_step_ms"]) && neg_ctrl_b > 0)

    # U3: choose_safe と dp_act の全格子照合 (k1, k2 in 0..40)
    grid_ok = true
    for k1 in 0:40, k2 in 0:40
        (choose_safe(Int64(k1 + 1), Int64(k2 + 1)) != 0) == dp_act(k1, k2) || (grid_ok = false)
    end
    chk("U3 choose_safe == dp_act across 41x41 grid", grid_ok)

    # U4: live exec_split! における厳密集約保存則 max|P_new^k M - M P_old^k| < 1e-12 (自己遷移＋既分裂前駆含む)
    a_lp = make_agent(E4C, p_u)
    rng_lp = MersenneTwister(991101)
    for i in 1:O6, j in 1:O6; a_lp.alpha[i, j] = 0.5 + 5.0 * rand(rng_lp); end
    # まず語 1 を h*=2 で分裂（既分裂前駆を作る）
    exec_split!(a_lp, 1, 2, 100)
    # 語 3 を h*=1 で分裂（既分裂前駆 base=1 の 2 子と、語 3 自身の正の自己遷移を含む）
    build_P!(a_lp.P_old, a_lp.act_mask, a_lp)
    act_old = findall(a_lp.act_mask)
    P_old_sub = [a_lp.P_old[u, v] for u in act_old, v in act_old]
    exec_split!(a_lp, 3, 1, 101)
    build_P!(a_lp.P, a_lp.act_mask, a_lp)
    act_new = findall(a_lp.act_mask)
    P_new_sub = [a_lp.P[u, v] for u in act_new, v in act_new]
    M = zeros(Float64, length(act_new), length(act_old))
    c1_3 = child_idx(3, true); c2_3 = c1_3 + 1
    idx_old_3 = findfirst(==(3), act_old)
    for (ni, snew) in enumerate(act_new)
        if snew == c1_3 || snew == c2_3
            M[ni, idx_old_3] = 1.0
        else
            oi = findfirst(==(snew), act_old)
            M[ni, oi] = 1.0
        end
    end
    el1 = maximum(abs.(P_new_sub * M - M * P_old_sub))
    el2 = maximum(abs.((P_new_sub^2) * M - M * (P_old_sub^2)))
    el3 = maximum(abs.((P_new_sub^3) * M - M * (P_old_sub^3)))
    chk(@sprintf("U4 live exec_split! lumpability (self-loops + pre-split precursor): k1=%.2e k2=%.2e k3=%.2e < %.1e",
                 el1, el2, el3, LUMP_TOL), max(el1, el2, el3) < LUMP_TOL)

    # U5: tokenize_frozen! == tokenize_ref ビット一致（3000 歩）
    xt = zeros(DX); yt = zeros(NH); mm = 0
    for t in 1:T
        tokenize_frozen!(xt, yt, b1.streams[2][ENV_ALIAS].fe, b1.streams[2][ENV_ALIAS].x, t) != Int(b1.streams[2][ENV_ALIAS].tok[t]) && (mm += 1)
    end
    chk("U5 tokenize_frozen! bit-exact match with reference ($mm mismatches)", mm == 0)

    # U6: 統計定数照合
    st_ok = abs(T95_31 - Float64(CFG["gates"]["t95_df31"])) < 1e-4 &&
            abs(binom_upper_p(23, 32) - Float64(CFG["stats"]["binom_23_32"])) < 1e-4 &&
            abs(binom_upper_p(24, 32) - Float64(CFG["stats"]["binom_24_32"])) < 1e-4 &&
            abs(binom_upper_p(25, 32) - Float64(CFG["stats"]["binom_25_32"])) < 1e-4 &&
            abs(cp_upper(0, 32) - Float64(CFG["stats"]["cp_upper_0_32"])) < 1e-4 &&
            mcnemar_one_sided_p(0, 0) == 1.0
    chk(@sprintf("U6 exact stats (t95_31=%.4f, binom23=%.5f, cp0=%.5f, mcnemar00=1.0)", T95_31, binom_upper_p(23, 32), cp_upper(0, 32)), st_ok)

    # U7: 保存則・無オーバーフロー・無復活（全 12 腕）
    tot_v = 0
    for arm in 1:N_ARMS
        r = run_episode(arm, b1.streams[2][ENV_ALIAS], BB_TIGHT, p_u)
        tot_v += r.viol + r.ovf + r.rev + r.nf
    end
    chk("U7 conservation / overflow / revive / nonfinite = $tot_v across all 12 arms", tot_v == 0)

    # U8: 静的ソース検査（step_agent! 内に st.ev / tgt_tok / perm の参照がないこと）
    src = read(@__FILE__, String)
    i_start = findfirst("function step_agent!(", src)
    i_end = findfirst("function eval_k3_probe(", src)
    body = src[first(i_start):first(i_end)]
    leak = occursin("st.ev", body) || occursin("tgt_tok", body) || occursin("ab_tok", body) || occursin(".perm", body)
    chk("U8 static source audit: zero evaluation-oracle reference in step_agent!", !leak)

    pass = all(ok)
    println("UNIT AUDIT: ", pass ? "PASS" : "FAIL", " ($(count(ok))/$(length(ok)))")
    pass
end

# ---- CAL 選定手続き（§3.4、711401..711432、両 rho_env 共通の 1 組） ----
function run_cal(bundles)
    c = CFG["cal"]
    tau_grid = Float64.(c["tau_ll_grid"])
    eres_s1 = Int64(c["e_reserve_step1"])
    eres_grid = Int64.(c["e_reserve_grid"])
    lam_grid = Float64.(c["lambda_bic_grid"])
    rho_grid = Int.(c["rho_split_grid"])
    pen = Int(c["neg_penalty"])

    # Step 1: tau_ll*
    best_tau = tau_grid[1]; best_obj = typemin(Int)
    for tl in tau_grid
        p = Params(tl, eres_s1, 1.0, 50)
        reach_sum = 0; neg_res = 0
        for b in bundles, ri in 1:NR
            reach_sum += run_episode(E4C, b.streams[ri][ENV_ALIAS], BB_TIGHT, p).reach
            reach_sum += run_episode(E4C, b.streams[ri][ENV_ALIAS], BB_LOOSE, p).reach
            neg_res += (run_episode(E4C, b.streams[ri][ENV_USELESS], BB_TIGHT, p).unnec_res > 0)
            neg_res += (run_episode(E4C, b.streams[ri][ENV_COIN], BB_TIGHT, p).unnec_res > 0)
        end
        obj = reach_sum - pen * neg_res
        @printf("  [CAL Step1] tau_ll=%.1f -> reach=%d/128, neg_res=%d/128, obj=%d\n", tl, reach_sum, neg_res, obj)
        if obj > best_obj
            best_obj = obj; best_tau = tl
        end
    end

    # Step 2: E_reserve*
    best_er = eres_grid[1]; best_al = -1; best_med = -Inf
    for er in eres_grid
        p = Params(best_tau, er, 1.0, 50)
        al = 0; scs = Int64[]
        for b in bundles, ri in 1:NR
            for bb in (BB_TIGHT, BB_LOOSE)
                r = run_episode(E4C, b.streams[ri][ENV_ALIAS], bb, p)
                al += r.alive; push!(scs, r.score)
            end
        end
        md = median(Float64.(scs))
        @printf("  [CAL Step2] e_reserve=%d -> alive=%d/128, med_score=%.1f\n", er, al, md)
        if al > best_al || (al == best_al && md > best_med)
            best_al = al; best_med = md; best_er = er
        end
    end

    # Step 3a: PURE_BIC_CAL lambda*
    best_lam = lam_grid[1]; best_bal = -1; best_bmed = -Inf
    for lam in lam_grid
        p = Params(best_tau, best_er, lam, 50)
        al = 0; scs = Int64[]
        for b in bundles, ri in 1:NR
            for (e, bb) in ((ENV_ALIAS, BB_TIGHT), (ENV_ALIAS, BB_LOOSE), (ENV_USELESS, BB_TIGHT), (ENV_COIN, BB_TIGHT))
                r = run_episode(BIC_CAL, b.streams[ri][e], bb, p)
                al += r.alive; push!(scs, r.score)
            end
        end
        md = median(Float64.(scs))
        @printf("  [CAL Step3a] lambda_bic=%.1f -> alive=%d/256, med_score=%.1f\n", lam, al, md)
        if al > best_bal || (al == best_bal && md > best_bmed)
            best_bal = al; best_bmed = md; best_lam = lam
        end
    end

    # Step 3b: SPLIT_WALLET rho_split*
    best_rs = rho_grid[1]; best_sal = -1; best_smed = -Inf
    for rs in rho_grid
        p = Params(best_tau, best_er, best_lam, rs)
        al = 0; scs = Int64[]
        for b in bundles, ri in 1:NR
            for bb in (BB_TIGHT, BB_LOOSE)
                r = run_episode(SPLITW, b.streams[ri][ENV_ALIAS], bb, p)
                al += r.alive; push!(scs, r.score)
            end
        end
        md = median(Float64.(scs))
        @printf("  [CAL Step3b] rho_split=%d%% -> alive=%d/128, med_score=%.1f\n", rs, al, md)
        if al > best_sal || (al == best_sal && md > best_smed)
            best_sal = al; best_smed = md; best_rs = rs
        end
    end

    p_star = Params(best_tau, best_er, best_lam, best_rs)
    println("CAL SELECTED: tau_ll*=$(p_star.tau_ll), E_reserve*=$(p_star.e_reserve), lambda_bic*=$(p_star.lambda), rho_split*=$(p_star.rho_split)%")

    # G-CAL-PRECOND (両 rho_env 個別)
    g = CFG["gates"]
    pre_ok = true
    for ri in 1:NR
        fs_al = count(b -> run_episode(FIXED_SMALL, b.streams[ri][ENV_ALIAS], BB_TIGHT, p_star).alive, bundles)
        fm_al = count(b -> run_episode(FIXED_SMAX, b.streams[ri][ENV_ALIAS], BB_LOOSE, p_star).alive, bundles)
        tau_ord = count(bundles) do b
            re = run_episode(E4C, b.streams[ri][ENV_ALIAS], BB_TIGHT, p_star)
            rn = run_episode(NO_LIQ, b.streams[ri][ENV_ALIAS], BB_TIGHT, p_star)
            re.tau <= T && rn.tau <= T && re.tau > rn.tau
        end
        ok_r = fs_al >= Int(g["precond_fixed_small_alive"]) &&
               fm_al >= Int(g["precond_fixed_smax_alive"]) &&
               tau_ord >= Int(g["precond_tau_order"])
        pre_ok = pre_ok && ok_r
        @printf("  [G-CAL-PRECOND rho=%.2f] FIXED_SMALL TIGHT=%d/32 (>=30), FIXED_SMAX LOOSE=%d/32 (>=16), tau(E4C)>tau(NO_LIQ)=%d/32 (>=16) -> %s\n",
                RHOS[ri], fs_al, fm_al, tau_ord, ok_r ? "PASS" : "FAIL")
    end
    (p = p_star, precond_pass = pre_ok)
end

# ---- TEST 実行と全 7 主ゲート評価（§4、711501..711532、両 rho_env 個別 AND） ----
function run_test_and_evaluate(bundles, p::Params, g_precond::Bool)
    N = length(bundles)
    g = CFG["gates"]
    # 評価が必要な (env, timing) = 6 組: ALIAS TIGHT, ALIAS LOOSE, MIXED TIGHT, USELESS TIGHT, COIN TIGHT, SIMPLE TIGHT
    COMBOS = ((ENV_ALIAS, BB_TIGHT, "ALIAS_TIGHT"),
              (ENV_ALIAS, BB_LOOSE, "ALIAS_LOOSE"),
              (ENV_MIXED, BB_TIGHT, "MIXED_TIGHT"),
              (ENV_USELESS, BB_TIGHT, "USELESS_TIGHT"),
              (ENV_COIN, BB_TIGHT, "COIN_TIGHT"),
              (ENV_SIMPLE, BB_TIGHT, "SIMPLE_TIGHT"))

    # 全結果格納: res[ri][ci][arm][si]
    res = [[[Vector{Any}(undef, N) for _ in 1:N_ARMS] for _ in 1:length(COMBOS)] for _ in 1:NR]
    max_b_run = 0; max_ms_run = 0.0; seen_run = UInt8(0); tot_viol = 0; tot_steps_aud = 0

    for ri in 1:NR
        for (ci, (e, bb, _)) in enumerate(COMBOS)
            for arm in 1:N_ARMS
                aud = (arm == E4C)
                for si in 1:N
                    r = run_episode(arm, bundles[si].streams[ri][e], bb, p; audit_alloc = aud)
                    res[ri][ci][arm][si] = r
                    tot_viol += r.viol + r.ovf + r.rev + r.nf
                    if aud
                        r.max_b > max_b_run && (max_b_run = r.max_b)
                        r.max_ms > max_ms_run && (max_ms_run = r.max_ms)
                        seen_run |= r.seen
                        tot_steps_aud += T
                    end
                end
            end
        end
    end

    # E1 接地診断（全 5 環境 × 両 rho_env）
    println("\n=== E1 Grounding Diagnostics (TEST N=$N, all 5 envs x 2 rhos) ===")
    e1_all_ge30 = true; err_all_lt05 = true
    for ri in 1:NR, e in ENVS
        val = count(b -> b.streams[ri][e].ev.valid, bundles)
        errs = [count(t -> Int(b.streams[ri][e].tok[t]) != b.streams[ri][e].ev.perm[Int(b.streams[ri][e].o[t])], 1:T) / T for b in bundles]
        val < 30 && (e1_all_ge30 = false)
        mean(errs) >= 0.05 && (err_all_lt05 = false)
        @printf("  [E1 rho=%.2f %-14s] valid=%2d/32, tok_err mean=%.2f%% max=%.2f%%\n",
                RHOS[ri], ENV_NAMES[e], val, 100 * mean(errs), 100 * maximum(errs))
    end

    # 1. G-ENG-RUN
    g_eng = (tot_viol == 0 && max_b_run == 0 && max_ms_run <= Float64(g["max_step_ms"]))
    @printf("\n[G-ENG-RUN] viol=%d, E4C audited steps=%d, max_bytes=%d, max_ms=%.4f ms (<=%.1f ms), seen=0x%02x -> %s\n",
            tot_viol, tot_steps_aud, max_b_run, max_ms_run, Float64(g["max_step_ms"]), seen_run, g_eng ? "PASS" : "FAIL")

    g_pos = true; g_k3 = true; g_mix = true; g_wal = true; g_neg = true
    k3_med_ok = true; useless_bic_gt = true

    for ri in 1:NR
        println("\n==================== TEST RESULTS rho_env = $(@sprintf("%.2f", RHOS[ri])) (N=$N) ====================")
        holm_names = String[]; holm_p = Float64[]
        add_holm(nm, pv) = (push!(holm_names, nm); push!(holm_p, pv))

        # Helper
        sc_vec(ci, arm) = Int64[r.score for r in res[ri][ci][arm]]
        wins_score(ci, ctrl) = count(i -> res[ri][ci][E4C][i].score > res[ri][ci][ctrl][i].score, 1:N)
        ub_score(ci, ctrl) = ub95_diff(sc_vec(ci, ctrl), sc_vec(ci, E4C))

        # 3. G-POS-ALIAS (ci=1 TIGHT, ci=2 LOOSE)
        for (ci, lab) in ((1, "ALIAS_TIGHT"), (2, "ALIAS_LOOSE"))
            al = count(r -> r.alive, res[ri][ci][E4C])
            rc = count(r -> r.reach, res[ri][ci][E4C])
            ok_c = al >= Int(g["pos_complete"]) && rc >= Int(g["pos_reach"])
            @printf("  [G-POS %s] E4C alive=%2d/32 (>=28), reach=%2d/32 (>=24), meanE=%.1f\n",
                    lab, al, rc, mean(Float64.(sc_vec(ci, E4C))))
            for ctrl in (FIXED_SMALL, FIXED_SMAX, TRUNC1, SHARED_ROW)
                w = wins_score(ci, ctrl); ub = ub_score(ci, ctrl)
                ok_ct = w >= Int(g["sign_wins"]) && ub < 0.0
                ok_c = ok_c && ok_ct
                add_holm("$(lab)_vs_$(ARM_NAMES[ctrl])", binom_upper_p(w, N))
                @printf("    vs %-16s: wins=%2d/32 (>=23), UB95=%9.1f (<0), ctrl_meanE=%7.1f -> %s\n",
                        ARM_NAMES[ctrl], w, ub, mean(Float64.(sc_vec(ci, ctrl))), ok_ct ? "PASS" : "FAIL")
            end
            # ORACLE diagnostic
            orc_rc = count(r -> r.reach, res[ri][ci][ORACLE_TOK])
            @printf("    [diag] ORACLE_TOKEN: alive=%2d/32, reach=%2d/32, meanE=%.1f\n",
                    count(r -> r.alive, res[ri][ci][ORACLE_TOK]), orc_rc, mean(Float64.(sc_vec(ci, ORACLE_TOK))))
            g_pos = g_pos && ok_c
        end

        # 4. G-K3-CLONE (ci=1 TIGHT, ci=2 LOOSE)
        for (ci, lab) in ((1, "ALIAS_TIGHT"), (2, "ALIAS_LOOSE"))
            e4_k3 = [r.k3_ll for r in res[ri][ci][E4C]]
            shc_k3 = [r.k3_sh_clone for r in res[ri][ci][E4C]]
            rs_k3 = [r.k3_rs for r in res[ri][ci][E4C]]
            rs_sh = [r.k3_rs_sh for r in res[ri][ci][E4C]]
            ci == 1 && median(e4_k3) >= 0.55 && (k3_med_ok = false)
            @printf("  [G-K3-CLONE %s] E4C med=%.4f (noise-resampled med=%.4f vs sh_clone %.4f, wins=%d/32)\n",
                    lab, median(e4_k3), median(rs_k3), median(rs_sh), count(i -> rs_k3[i] < rs_sh[i], 1:N))
            for (cname, cvec, calive) in (("FIXED_SMALL_S", [r.k3_ll for r in res[ri][ci][FIXED_SMALL]], [r.alive for r in res[ri][ci][FIXED_SMALL]]),
                                          ("SHARED_ROW_LIVE", [r.k3_ll for r in res[ri][ci][SHARED_ROW]], [r.alive for r in res[ri][ci][SHARED_ROW]]),
                                          ("SHARED_ROW_CLONE", shc_k3, [r.alive for r in res[ri][ci][E4C]]))
                w = count(i -> e4_k3[i] < cvec[i], 1:N) # ties & both-dead (ln2==ln2) are non-wins
                ba = [e4_k3[i] - cvec[i] for i in 1:N if res[ri][ci][E4C][i].alive && calive[i]]
                med_ok = !isempty(ba) && median(ba) < 0.0
                ok_ct = w >= Int(g["k3_wins"]) && med_ok
                g_k3 = g_k3 && ok_ct
                add_holm("K3_$(lab)_vs_$(cname)", binom_upper_p(w, N))
                @printf("    vs %-16s: wins=%2d/32 (>=25), both_alive=%2d, med_diff=%7.4f (<0) -> %s\n",
                        cname, w, length(ba), isempty(ba) ? NaN : median(ba), ok_ct ? "PASS" : "FAIL")
            end
        end

        # 5. G-MIXED (ci=3 MIXED_TIGHT)
        m_rc = count(r -> r.reach, res[ri][3][E4C])
        ok_m = m_rc >= Int(g["mixed_reach"])
        g_mix = g_mix && ok_m
        add_holm("MIXED_reach", binom_upper_p(m_rc, N))
        @printf("  [G-MIXED] E4C reach=%2d/32 (>=23), alive=%2d/32, meanE=%.1f -> %s\n",
                m_rc, count(r -> r.alive, res[ri][3][E4C]), mean(Float64.(sc_vec(3, E4C))), ok_m ? "PASS" : "FAIL")

        # 6. G-WALLET (ci=1 ALIAS_TIGHT + ci=2 ALIAS_LOOSE timing)
        b_mc = count(i -> res[ri][1][E4C][i].alive && !res[ri][1][NO_LIQ][i].alive, 1:N)
        c_mc = count(i -> !res[ri][1][E4C][i].alive && res[ri][1][NO_LIQ][i].alive, 1:N)
        p_mc = mcnemar_one_sided_p(b_mc, c_mc)
        ub_nl = ub_score(1, NO_LIQ); mn_e4 = mean(Float64.(sc_vec(1, E4C)))
        ok_nl = p_mc <= Float64(g["wallet_mcnemar_p"]) && ub_nl < 0.0 && mn_e4 > 0.0
        add_holm("WALLET_NO_LIQ_McNemar", p_mc)
        @printf("  [G-WALLET] vs NO_LIQ: alive %d vs %d (McNemar p=%.5f <=0.05), UB95=%.1f (<0), sign=%d/32 -> %s\n",
                b_mc, c_mc, p_mc, ub_nl, wins_score(1, NO_LIQ), ok_nl ? "PASS" : "FAIL")
        g_wal = g_wal && ok_nl
        for ctrl in (BIC, BIC_CAL, SPLITW)
            w = wins_score(1, ctrl); ub = ub_score(1, ctrl)
            ok_ct = w >= Int(g["sign_wins"]) && ub < 0.0
            g_wal = g_wal && ok_ct
            add_holm("WALLET_vs_$(ARM_NAMES[ctrl])", binom_upper_p(w, N))
            @printf("    vs %-16s: wins=%2d/32 (>=23), UB95=%9.1f (<0) -> %s\n",
                    ARM_NAMES[ctrl], w, ub, ok_ct ? "PASS" : "FAIL")
        end
        ti = count(i -> res[ri][1][E4C][i].tau <= T && res[ri][2][E4C][i].tau <= T &&
                        res[ri][1][E4C][i].tau > res[ri][2][E4C][i].tau, 1:N)
        ok_ti = ti >= Int(g["wallet_timing_i"])
        add_holm("WALLET_timing_i", binom_upper_p(ti, N))
        @printf("    timing (i) tau_TIGHT > tau_LOOSE: %2d/32 (>=24) -> %s\n", ti, ok_ti ? "PASS" : "FAIL")
        g_wal = g_wal && ok_ti
        for ctrl in (NO_LIQ, BIC)
            tii = count(i -> begin
                e_ok = res[ri][1][E4C][i].tau <= T && res[ri][2][E4C][i].tau <= T
                c_ok = res[ri][1][ctrl][i].tau <= T && res[ri][2][ctrl][i].tau <= T
                e_ok && c_ok && (res[ri][1][E4C][i].tau - res[ri][2][E4C][i].tau) > (res[ri][1][ctrl][i].tau - res[ri][2][ctrl][i].tau)
            end, 1:N)
            ok_tii = tii >= Int(g["wallet_timing_ii"])
            add_holm("WALLET_timing_ii_$(ARM_NAMES[ctrl])", binom_upper_p(tii, N))
            @printf("    timing (ii) vs %-14s: %2d/32 (>=24) -> %s\n", ARM_NAMES[ctrl], tii, ok_tii ? "PASS" : "FAIL")
            g_wal = g_wal && ok_tii
        end

        # 7. G-NEG (ci=4 USELESS, ci=5 COIN, ci=6 SIMPLE)
        for (ci, ename, ctrls_sp, ctrls_sc) in (
            (4, "USELESS_BRANCH", (BIC, BIC_CAL, FREE, NO_STM), (BIC, BIC_CAL, FREE, NO_STM)),
            (5, "BRANCH_COIN",    (FREE, NO_STM),               (FREE, NO_STM)),
            (6, "BRANCH_SIMPLE",  (),                           (FIXED_SMAX, TRUNC1)))
            res_n = count(r -> r.unnec_res > 0, res[ri][ci][E4C])
            both_al = count(i -> res[ri][ci][E4C][i].alive && res[ri][ci][FIXED_SMALL][i].alive, 1:N)
            only_dead = count(i -> !res[ri][ci][E4C][i].alive && res[ri][ci][FIXED_SMALL][i].alive, 1:N)
            cum_e4 = sum(r.cum_unnec for r in res[ri][ci][E4C])
            if ci == 4
                cum_bic = sum(r.cum_unnec for r in res[ri][ci][BIC])
                cum_bic <= cum_e4 && (useless_bic_gt = false)
            end
            ok_n = res_n <= Int(g["neg_residual_max"]) && both_al >= Int(g["neg_both_alive"]) && only_dead <= Int(g["neg_only_e4c_dead_max"])
            @printf("  [G-NEG %-14s] res=%d/32 (<=4), both_alive=%d/32 (>=28), only_E4C_dead=%d/32 (==0, CP UB=%.4f), cum_unnec=%d -> %s\n",
                    ename, res_n, both_al, only_dead, cp_upper(only_dead, N), cum_e4, ok_n ? "PASS" : "FAIL")
            for ctrl in ctrls_sp
                ws = count(i -> res[ri][ci][E4C][i].cum_unnec < res[ri][ci][ctrl][i].cum_unnec, 1:N)
                ok_ws = ws >= Int(g["sign_wins"])
                ok_n = ok_n && ok_ws
                add_holm("NEG_$(ename)_cumsp_$(ARM_NAMES[ctrl])", binom_upper_p(ws, N))
                @printf("    cum_unnec < %-14s: %2d/32 (>=23, ctrl_tot=%d) -> %s\n",
                        ARM_NAMES[ctrl], ws, sum(r.cum_unnec for r in res[ri][ci][ctrl]), ok_ws ? "PASS" : "FAIL")
            end
            for ctrl in ctrls_sc
                w = wins_score(ci, ctrl); ub = ub_score(ci, ctrl)
                ok_ct = w >= Int(g["sign_wins"]) && ub < 0.0
                ok_n = ok_n && ok_ct
                add_holm("NEG_$(ename)_score_$(ARM_NAMES[ctrl])", binom_upper_p(w, N))
                @printf("    score_E >  %-14s: %2d/32 (>=23), UB95=%9.1f (<0) -> %s\n",
                        ARM_NAMES[ctrl], w, ub, ok_ct ? "PASS" : "FAIL")
            end
            g_neg = g_neg && ok_n
        end

        adj = holm_adjust(holm_p)
        @printf("  [Holm diagnostic rho=%.2f] %d directional tests: max_holm_p=%.5f, count(p<=0.05)=%d/%d\n",
                RHOS[ri], length(adj), maximum(adj), count(<=(0.05), adj), length(adj))
    end

    overall = g_eng && g_precond && g_pos && g_k3 && g_mix && g_wal && g_neg
    println("\n==================== OVERALL E4c GATE SUMMARY (両 rho_env 個別 AND) ====================")
    for (nm, v, pr_k) in (("G_ENG", g_eng, "G_ENG"), ("G_CAL_PRECOND", g_precond, "G_CAL_PRECOND"),
                          ("G_POS_ALIAS", g_pos, "G_POS_ALIAS"), ("G_K3_CLONE", g_k3, "G_K3_CLONE"),
                          ("G_MIXED", g_mix, "G_MIXED"), ("G_WALLET", g_wal, "G_WALLET"), ("G_NEG", g_neg, "G_NEG"))
        pr = CFG["predictions"][pr_k]
        obs = v ? "PASS" : "FAIL"
        @printf("  %-15s: %-4s (pred=%-4s -> %s)\n", nm, obs, pr, obs == pr ? "HIT" : "MISS")
    end
    ov_str = overall ? "E4C_PASS" : "E4C_FAIL"
    pr_ov = CFG["predictions"]["OVERALL"]
    println("OVERALL E4c VERDICT: $ov_str (pred=$pr_ov -> $(ov_str == pr_ov ? "HIT" : "MISS"))")
    println("QUANTITATIVE PREDICTIONS:")
    for (nm, val, pk) in (("e1_valid_ge_30_all", e1_all_ge30, "e1_valid_ge_30_all"),
                          ("token_err_mean_lt_0_05_all", err_all_lt05, "token_err_mean_lt_0_05_all"),
                          ("k3_ll_e4c_lt_0_55_alias_tight", k3_med_ok, "k3_ll_e4c_lt_0_55_alias_tight"),
                          ("useless_bic_cum_splits_gt_e4c_all", useless_bic_gt, "useless_bic_cum_splits_gt_e4c_all"))
        pr = Bool(CFG["predictions"][pk])
        @printf("  %-35s: %s (pred=%s -> %s)\n", nm, val, pr, val == pr ? "HIT" : "MISS")
    end
    overall
end

function main()
    mode = length(ARGS) >= 2 && ARGS[1] == "--mode" ? ARGS[2] : "unit"
    if mode == "unit"
        run_unit_audit() || exit(1)
    elseif mode == "run"
        verify_freeze()
        run_unit_audit() || error("G-ENG-PRE failed before test_started.stamp")
        outdir = joinpath(@__DIR__, "out"); mkpath(outdir)
        stamp = joinpath(outdir, "test_started.stamp")
        fd = Base.Filesystem.open(stamp, Base.JL_O_CREAT | Base.JL_O_EXCL | Base.JL_O_WRONLY, 0o644)
        write(fd, "E4c run started at $(time())\n")
        close(fd)
        println("\n=== Building CAL bundles ($(CFG["seeds"]["cal_first"])..$(CFG["seeds"]["cal_last"])) ===")
        cal_bundles = [make_seed_bundle(s) for s in Int(CFG["seeds"]["cal_first"]):Int(CFG["seeds"]["cal_last"])]
        cal = run_cal(cal_bundles)
        println("\n=== Building unseen TEST bundles ($(CFG["seeds"]["test_first"])..$(CFG["seeds"]["test_last"])) ===")
        test_bundles = [make_seed_bundle(s) for s in Int(CFG["seeds"]["test_first"]):Int(CFG["seeds"]["test_last"])]
        run_test_and_evaluate(test_bundles, cal.p, cal.precond_pass)
    else
        error("unknown mode: $mode (use --mode unit or --mode run)")
    end
end

if abspath(PROGRAM_FILE) == @__FILE__
    main()
end
