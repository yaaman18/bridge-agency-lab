# UBM-1a-r2 コア: 内受容失敗履歴（harvested 1 bit）による有償離散時定数切替＋間欠プローブ型代謝ブレーキ
# 設計正本: discussion/notes/D-UBM-1a-r2-META-GATE-BRAKE.md (r2.0)
# 標準ライブラリのみ。PRNG は自前 SplitMix64。phenomenal_claim = not_certified。
module UBM1aR2Core

using SHA

# ---------------------------------------------------------------- 定数（設計書 §2.1 と一致）
const K_DIM = 8
const B_LEN = 72
const H_MAX = 1024
const STATE_MIN = 0
const W_IN = 384
const INH_SH = 4
const SHIFTS = (1, 3, 5)
const E_BODY0 = 12000
const E_ENV0 = 600000
const E_WASTE0 = 0
const TOTAL_E = 612000
const R_CYCLE = 40
const C_BASE = 1
const C_GATE = 4
const C_FORAGE = 888
const R_HIT = 1600
const C_SWITCH = 120
const C_NOISE = 20
const P_NOISE = 0.06
const NOISE_MIN = 0
const NOISE_MAX = 1023
const NOISE_EMA_INIT = 512
const NOISE_EMA_SHIFT = 2
const ALPHA_INTACT = 0
const ALPHA_POSCTRL = 4
const EPOCH_LEARNABLE_MIN_BLK = 18
const EPOCH_LEARNABLE_MAX_BLK = 42
const EPOCH_UNLEARNABLE_BLK = 44
const MIN_TOTAL_BLK = 152
const MAX_TOTAL_BLK = 296
const BRAKE_CYCLES = 3
const BRAKE_COOL = 12
const CLOCK_PERIOD_Q = 30
const RANDOM_SWITCH_PROB = 0.09
const ACT_FORAGE_0 = 1
const ACT_FORAGE_1 = 2
const ACT_IDLE = 3
const ACT_PROBE_NOISE = 4
const ACT_DEAD = 0
const REG_UNLEARNABLE = 4
const SCHEMA_VERSION = "ubm-1a-r2/1"

# ブロック内オフセット（1-based、base = 72b）。クエリは全レジーム +72。
const OPP = ((67, 68, 69), (47, 48, 49), ())
const COR = ((70,), (60,), (7, 8))
const Q_OFF = 72

# ---------------------------------------------------------------- SplitMix64
mutable struct SplitMix64
    s::UInt64
end
function next!(r::SplitMix64)::UInt64
    r.s += 0x9e3779b97f4a7c15
    z = r.s
    z = (z ⊻ (z >> 30)) * 0xbf58476d1ce4e5b9
    z = (z ⊻ (z >> 27)) * 0x94d049bb133111eb
    return z ⊻ (z >> 31)
end
randbit!(r::SplitMix64) = Int8(next!(r) >> 63)
randbelow!(r::SplitMix64, k::Int) = Int(next!(r) % UInt64(k))
bernoulli!(r::SplitMix64, p::Float64) = (next!(r) >> 11) < UInt64(round(p * 2.0^53))
randnoise!(r::SplitMix64) = Int32(next!(r) % UInt64(NOISE_MAX - NOISE_MIN + 1)) + Int32(NOISE_MIN)
const _SALT_LAB = UInt64(0x1B1B_0000_0000_1A1A)
const _SALT_FLIP = UInt64(0x2C2C_0000_0000_2B2B)
const _SALT_UNL = UInt64(0x3D3D_0000_0000_3C3C)
const _SALT_NOISE = UInt64(0xA5A5_0000_0000_0A0A)
const _SALT_SW = UInt64(0x4E4E_0000_0000_4D4D)
const _SALT_PROBE = UInt64(0x5542_4D31_5052_4F42)
_rng(seed::Integer, salt::UInt64) = SplitMix64(reinterpret(UInt64, Int64(seed)) ⊻ salt)

function perm3!(r::SplitMix64)
    p = [1, 2, 3]
    for i in 3:-1:2
        j = randbelow!(r, i) + 1
        p[i], p[j] = p[j], p[i]
    end
    return p
end

# ---------------------------------------------------------------- 厳密整数移送
transfer(src::Int64, dst::Int64, amt::Int64) = (a = min(src, max(Int64(0), amt)); (src - a, dst + a, a))

mutable struct Pools
    E_env::Int64
    E_body::Int64
    E_waste::Int64
end
Pools() = Pools(E_ENV0, E_BODY0, E_WASTE0)

# ---------------------------------------------------------------- 生入力列（開ループ、歩単位）
struct RawStream
    cue0::Vector{Int8}
    cue1::Vector{Int8}
    isq::Vector{Int8}
    noise::Vector{Int32}
    y_true::Vector{Int8}   # クエリ歩のみ 0/1、他は -1
    regime::Vector{Int8}   # 1..4（4 = UNLEARNABLE）
    eff_r::Vector{Int8}
    flip::Vector{Bool}
    epoch::Vector{Int16}
    seed::Int64
    p_noise::Float64
end
nsteps(raw::RawStream) = length(raw.cue0)

"ブロック列から歩単位の生入力を組む。yc = 表示 cue ラベル（学習可能: y ⊻ flip、UNLEARNABLE: 独立）。"
function raw_from_blocks(reg, effr, yc, ytrue, flip, epoch, noise::Vector{Int32}, seed::Int64, p::Float64)
    nb = length(reg); T = B_LEN * nb
    c0 = zeros(Int8, T); c1 = zeros(Int8, T); q = zeros(Int8, T); y = fill(Int8(-1), T)
    rg = zeros(Int8, T); er = zeros(Int8, T); fl = falses(T); ep = zeros(Int16, T)
    for b in 0:nb-1
        base = B_LEN * b; r = effr[b+1]; c = yc[b+1]
        for o in OPP[r]; (1 - c) == 0 ? (c0[base+o] = 1) : (c1[base+o] = 1); end
        for o in COR[r]; c == 0 ? (c0[base+o] = 1) : (c1[base+o] = 1); end
        q[base+Q_OFF] = 1; y[base+Q_OFF] = ytrue[b+1]
        for o in 1:B_LEN
            rg[base+o] = reg[b+1]; er[base+o] = r; fl[base+o] = flip[b+1]; ep[base+o] = epoch[b+1]
        end
    end
    return RawStream(c0, c1, q, noise, y, rg, er, Vector{Bool}(fl), ep, seed, p)
end

function gen_noise(seed::Int64, T::Int, noisy_obs::Bool)
    noise = zeros(Int32, T)
    if noisy_obs
        rn = _rng(seed, _SALT_NOISE)
        for t in 1:T; noise[t] = randnoise!(rn); end
    end
    return noise
end

"非定常 7 エポック（§2.2）。エポック構造・ラベル・反転・UNLEARNABLE・noise_obs は互いに独立な SplitMix64 系統。"
function generate_raw_stream(seed::Integer; p_noise::Float64=P_NOISE, noisy_obs::Bool=true)
    seed = Int64(seed)
    rE = SplitMix64(reinterpret(UInt64, seed))
    p1 = perm3!(rE); p2 = perm3!(rE)
    while p2[1] == p1[3]; p2 = perm3!(rE); end
    lens = [EPOCH_LEARNABLE_MIN_BLK + randbelow!(rE, EPOCH_LEARNABLE_MAX_BLK - EPOCH_LEARNABLE_MIN_BLK + 1) for _ in 1:6]
    epochs = [(p1[1], lens[1]), (p1[2], lens[2]), (p1[3], lens[3]), (REG_UNLEARNABLE, EPOCH_UNLEARNABLE_BLK),
              (p2[1], lens[4]), (p2[2], lens[5]), (p2[3], lens[6])]
    reg = Int[]; ep = Int[]
    for (e, (r, l)) in enumerate(epochs); append!(reg, fill(r, l)); append!(ep, fill(e, l)); end
    nb = length(reg)
    rL = _rng(seed, _SALT_LAB); rF = _rng(seed, _SALT_FLIP); rU = _rng(seed, _SALT_UNL)
    ytrue = zeros(Int, nb); flip = falses(nb); effr = zeros(Int, nb); yc = zeros(Int, nb)
    for b in 1:nb
        ytrue[b] = randbit!(rL); flip[b] = bernoulli!(rF, p_noise)
        if reg[b] == REG_UNLEARNABLE
            effr[b] = 1 + randbelow!(rU, 3); yc[b] = randbit!(rU)
        else
            effr[b] = reg[b]; yc[b] = ytrue[b] ⊻ Int(flip[b])
        end
    end
    return raw_from_blocks(reg, effr, yc, ytrue, flip, ep, gen_noise(seed, B_LEN * nb, noisy_obs), seed, p_noise)
end

"3×3 対角関門用: 固定レジーム r、y_true = b mod 2（交互）、反転は seed 系統で iid。"
function fixed_regime_raw(r::Int, nblk::Int, p_noise::Float64, seed::Integer)
    seed = Int64(seed); rF = _rng(seed, _SALT_FLIP)
    ytrue = [b % 2 for b in 0:nblk-1]; flip = [bernoulli!(rF, p_noise) for _ in 1:nblk]
    yc = [ytrue[b] ⊻ Int(flip[b]) for b in 1:nblk]
    return raw_from_blocks(fill(r, nblk), fill(r, nblk), yc, ytrue, flip, fill(1, nblk),
                           gen_noise(seed, B_LEN * nblk, true), seed, p_noise)
end

"未来サフィックス差替: t <= t_split は raw1、t > t_split は raw2（長さは raw1、raw2 は巡回）。"
function splice_raw(raw1::RawStream, raw2::RawStream, t_split::Int)
    T = nsteps(raw1); T2 = nsteps(raw2)
    f(a1, a2) = [t <= t_split ? a1[t] : a2[(t-1)%T2+1] for t in 1:T]
    return RawStream(f(raw1.cue0, raw2.cue0), f(raw1.cue1, raw2.cue1), f(raw1.isq, raw2.isq), f(raw1.noise, raw2.noise),
                     f(raw1.y_true, raw2.y_true), f(raw1.regime, raw2.regime), f(raw1.eff_r, raw2.eff_r),
                     f(raw1.flip, raw2.flip), f(raw1.epoch, raw2.epoch), raw1.seed, raw1.p_noise)
end

# ---------------------------------------------------------------- 因果的逐次符号化（固定長 8 次元、1b 互換）
mutable struct FrameEncoder
    t::Int
end
FrameEncoder() = FrameEncoder(0)

"時刻 t の生入力のみ読む（last_action は受け取るが開ループなので使わない）。feat_4..7 = 0。"
function encode_next!(enc::FrameEncoder, raw::RawStream, last_action::Int)::NTuple{8,Int32}
    enc.t += 1
    t = enc.t
    return (Int32(raw.cue0[t]), Int32(raw.cue1[t]), Int32(raw.isq[t]), raw.noise[t], Int32(0), Int32(0), Int32(0), Int32(0))
end

function encode_frames(raw::RawStream; actions::Union{Nothing,Vector{Int}}=nothing)
    T = nsteps(raw); enc = FrameEncoder()
    fr = Vector{NTuple{8,Int32}}(undef, T)
    la = ACT_DEAD
    for t in 1:T
        fr[t] = encode_next!(enc, raw, la)
        la = actions === nothing ? ACT_DEAD : actions[t]
    end
    return fr
end

"陰性対照②用の未来リーク符号化器（全系列平均を引く）。本番では使わない。"
function encode_frames_leaky(raw::RawStream; actions::Union{Nothing,Vector{Int}}=nothing)
    fr = encode_frames(raw; actions=actions)
    m = round(Int32, sum(Int64.(raw.noise)) / nsteps(raw))
    return [(f[1:3]..., Int32(clamp(f[4] - m + 512, NOISE_MIN, NOISE_MAX)), f[5:8]...) for f in fr]
end

"YOKED_IND: クエリ時刻・y_true（truth）・noise_obs は元のまま、cue 波形のみ独立シード seed+1_000_000 の系列（巡回）へ差替。"
function make_yoked_ind_frames(raw::RawStream, seed::Integer)
    yk = generate_raw_stream(Int64(seed) + 1_000_000; p_noise=raw.p_noise)
    T = nsteps(raw); Ty = nsteps(yk)
    return [(Int32(yk.cue0[(t-1)%Ty+1]), Int32(yk.cue1[(t-1)%Ty+1]), Int32(raw.isq[t]), raw.noise[t],
             Int32(0), Int32(0), Int32(0), Int32(0)) for t in 1:T]
end

# ---------------------------------------------------------------- 評価専用サイドカー（AUE 不可読）
struct TruthFrame
    frame_id::Int
    y_true::Int
    regime::Int
    eff_r::Int
    is_query::Bool
    is_flip::Bool
    epoch::Int
    is_noisy_tv::Bool
    source_mode::String
end

function make_truth(raw::RawStream; source_mode::String="synthetic_open_loop")
    noisy = any(!=(0), raw.noise)
    return [TruthFrame(t, Int(raw.y_true[t]), Int(raw.regime[t]), Int(raw.eff_r[t]), raw.isq[t] == 1, raw.flip[t],
                       Int(raw.epoch[t]), noisy, source_mode) for t in 1:nsteps(raw)]
end

cue_query_collisions(frames::Vector{NTuple{8,Int32}}) = count(f -> f[3] == 1 && (f[1] + f[2]) > 0, frames)

# ---------------------------------------------------------------- AUE
# policy: :meta_brake（本群 INT_ERR_GATE_BRAKE）| :no_brake | :mem_reset | :reflex | :fixed | :all_open | :clock | :random | :schedule
struct AueConfig
    policy::Symbol
    fixed_g::Int
    alpha::Int
    immortal::Bool          # 共通区間無死台帳モード（ledger_E、M1 非負残高アサート対象外）
    schedule::Vector{Int}   # :schedule 用の開ループゲート列（g_seq[t] = 歩 t の ①〜④ で有効なゲート）
    rng_seed::Int64         # :random / random_probe_order 用の独立 RNG
    tamper_cons_at::Int     # 陰性対照①専用（0 = なし）
    random_probe_order::Bool # 記述診断用: true でブレーキ解除時プローブ先を独立 RNG 選択
end
AueConfig(; policy=:meta_brake, fixed_g=1, alpha=ALPHA_INTACT, immortal=false, schedule=Int[], rng_seed=0,
          tamper_cons_at=0, random_probe_order=false) =
    AueConfig(policy, fixed_g, alpha, immortal, schedule, Int64(rng_seed), tamper_cons_at, random_probe_order)

mutable struct AueState
    h::Matrix{Int64}      # 3 × 2（行 = ゲート 1..3、列 = cue 0/1）
    noise_ema::Int64
    pred_err::Int64
    pools::Pools
    ledger_E::Int64
    alive::Bool
    alive_steps::Int
    t::Int
    g::Int
    q_in_gate::Int
    err_bits::Int
    sw_no_stable::Int
    consec_brakes::Int
    cool_q::Int
    last_g::Int
    E_body_pre_harvest::Int64
    g_paid::Int64
    sw_paid::Int64
    n_switches::Int
    rng::SplitMix64
    probe_rng::SplitMix64
end
function AueState(cfg::AueConfig)
    g0 = cfg.policy == :fixed ? cfg.fixed_g : cfg.policy == :schedule ? cfg.schedule[1] :
         cfg.policy in (:reflex, :all_open) ? 0 : 1
    return AueState(zeros(Int64, 3, 2), NOISE_EMA_INIT, 0, Pools(), E_BODY0, true, 0, 0, g0, 0, 0, 0, 0, 0,
                    max(1, g0), E_BODY0, 0, 0, 0, _rng(cfg.rng_seed, _SALT_SW), _rng(cfg.rng_seed, _SALT_PROBE))
end

energy(st::AueState, cfg::AueConfig) = cfg.immortal ? st.ledger_E : st.pools.E_body
n_open(st::AueState, cfg::AueConfig) = cfg.policy == :all_open ? 3 : cfg.policy == :reflex ? 0 : (st.g == 0 ? 0 : 1)

dec(v::Int64, sh::Int) = v == 0 ? Int64(0) : max(Int64(0), v - max(Int64(1), v >> sh))

function _update_row!(h::Matrix{Int64}, s::Int, c0::Int64, c1::Int64)
    d0 = dec(h[s, 1], SHIFTS[s]); d1 = dec(h[s, 2], SHIFTS[s])
    h[s, 1] = clamp(d0 + W_IN * c0 - (d1 >> INH_SH), STATE_MIN, H_MAX)
    h[s, 2] = clamp(d1 + W_IN * c1 - (d0 >> INH_SH), STATE_MIN, H_MAX)
end

"支払（E_body -> E_waste、無死台帳では無打ち切り減算）。戻り値は実支払額。"
function _pay!(st::AueState, cfg::AueConfig, amt::Int64)
    if cfg.immortal
        st.ledger_E -= amt; return amt
    end
    p = st.pools
    p.E_body, p.E_waste, a = transfer(p.E_body, p.E_waste, amt)
    return a
end

"① 記憶・noise_ema 更新、② 維持費、③ 維持後死活判定。"
function _aue_pre!(st::AueState, tk::NTuple{8,Int32}, cfg::AueConfig)
    st.t += 1
    cfg.policy == :mem_reset && fill!(st.h, 0)
    c0 = Int64(tk[1]); c1 = Int64(tk[2])
    if cfg.policy == :all_open
        for s in 1:3; _update_row!(st.h, s, c0, c1); end
    elseif cfg.policy == :reflex || st.g == 0
        fill!(st.h, 0)
    else
        _update_row!(st.h, st.g, c0, c1)
    end
    obs = Int64(tk[4])
    st.pred_err = abs(obs - st.noise_ema)
    st.noise_ema = st.noise_ema + ((obs - st.noise_ema) >> NOISE_EMA_SHIFT)
    no = n_open(st, cfg)
    cost = Int64(C_BASE + no * C_GATE) + ((sum(st.h) + 511) >> 9) + c0 + c1
    st.g_paid += no * C_GATE
    _pay!(st, cfg, cost)
    if !cfg.immortal && st.pools.E_body == 0
        st.alive = false
    else
        st.alive_steps = st.t
    end
    st.alive && (st.E_body_pre_harvest = energy(st, cfg))
    return st
end

"④ 統一 4 択行動決定（同点優先 FORAGE_0 > FORAGE_1 > IDLE > PROBE_NOISE）。"
function aue_decide(st::AueState, tk::NTuple{8,Int32}, cfg::AueConfig)::Int
    m1 = Int64(-1)
    sc = if tk[3] != 1
        (m1, m1, Int64(0))
    elseif cfg.policy == :all_open
        (sum(st.h[:, 1]), sum(st.h[:, 2]), m1)
    elseif cfg.policy == :reflex
        (Int64(0), Int64(0), m1)
    elseif st.g in 1:3
        (st.h[st.g, 1], st.h[st.g, 2], m1)
    else
        (m1, m1, Int64(0))
    end
    scores = (sc[1], sc[2], sc[3], Int64(cfg.alpha) * st.pred_err)
    best = 1
    for a in 2:4
        scores[a] > scores[best] && (best = a)
    end
    return best
end

"AUE 行動（処理順 ①〜④）。入力は tokens と cfg のみ（y_true・隠れレジーム ID は構造的に渡らない）。"
function step_aue_action!(st::AueState, tokens::NTuple{8,Int32}, cfg::AueConfig)::Int
    st.alive || return ACT_DEAD
    _aue_pre!(st, tokens, cfg)
    st.alive || return ACT_DEAD
    return aue_decide(st, tokens, cfg)
end

"環境側（処理順 ⑤〜⑥）。y_true を読むのはここだけ。戻り値は内受容信号 harvested::Bool のみ。"
function step_env_harvest!(st::AueState, act::Int, truth_frame::TruthFrame, cfg::AueConfig)::Bool
    act == ACT_DEAD && return false
    harvested = false
    if (act == ACT_FORAGE_0 || act == ACT_FORAGE_1) && truth_frame.is_query
        _pay!(st, cfg, Int64(C_FORAGE))
        hit = (act - 1) == truth_frame.y_true
        if cfg.immortal
            hit && (st.ledger_E += R_HIT; harvested = true)
        else
            p = st.pools
            if p.E_body > 0 && hit
                p.E_env, p.E_body, a = transfer(p.E_env, p.E_body, Int64(R_HIT))
                harvested = a > 0
            end
        end
    elseif act == ACT_PROBE_NOISE
        _pay!(st, cfg, Int64(C_NOISE))
    end
    !cfg.immortal && st.pools.E_body == 0 && (st.alive = false)
    return harvested
end

"新ゲート進入（err_bits=0, q_in_gate=0, h=0）。g=0（ブレーキ）への進入は切替費 0、それ以外は C_SWITCH。"
function _enter_gate!(st::AueState, ng::Int, cfg::AueConfig)
    fill!(st.h, 0); st.err_bits = 0; st.q_in_gate = 0
    st.g = ng; st.n_switches += 1
    if ng != 0
        st.sw_paid += _pay!(st, cfg, Int64(C_SWITCH))
        !cfg.immortal && st.pools.E_body == 0 && (st.alive = false)
    end
end

"排反・網羅 3 分岐表（設計書 §2.3）: :stable (q>=3, e==0) / :switch (q>=2, e>=2) / :hold (else: (1,0),(1,1),(2,0),(2,1),(>=3,1))。"
function gate_branch_class(q::Int, e::Int)::Symbol
    if q >= 3 && e == 0
        return :stable
    elseif q >= 2 && e >= 2
        return :switch
    else
        return :hold
    end
end

"⑦ クエリ後 2 階ゲート更新（内受容 harvested のみ使用）。:schedule は開ループ列 g_seq[t+1] へ従う。"
function step_aue_gate!(st::AueState, is_query::Bool, harvested::Bool, t::Int, T::Int, cfg::AueConfig)
    (st.alive && t < T) || return st
    pol = cfg.policy
    if pol == :schedule
        ng = cfg.schedule[t+1]
        ng != st.g && _enter_gate!(st, ng, cfg)
        return st
    end
    is_query || return st
    if pol in (:meta_brake, :no_brake, :mem_reset)
        if st.g in 1:3
            st.q_in_gate += 1
            st.err_bits = ((st.err_bits << 1) | (harvested ? 0 : 1)) & 7
            br = gate_branch_class(st.q_in_gate, count_ones(st.err_bits))
            if br == :stable
                st.sw_no_stable = 0; st.consec_brakes = 0
            elseif br == :switch
                st.sw_no_stable += 1
                if pol == :meta_brake && st.sw_no_stable >= BRAKE_CYCLES
                    st.last_g = st.g
                    st.consec_brakes += 1
                    st.cool_q = BRAKE_COOL
                    _enter_gate!(st, 0, cfg)
                else
                    _enter_gate!(st, (st.g % 3) + 1, cfg)
                end
            else
                # :hold — 現ゲート維持（(1,0), (1,1), (2,0), (2,1), (>=3,1)）
            end
        elseif st.g == 0
            st.cool_q -= 1
            if st.cool_q <= 0
                ng = cfg.random_probe_order ? (1 + randbelow!(st.probe_rng, 3)) : ((st.last_g % 3) + 1)
                _enter_gate!(st, ng, cfg)
            end
        end
    elseif pol == :clock && st.g in 1:3
        st.q_in_gate += 1
        st.q_in_gate >= CLOCK_PERIOD_Q && _enter_gate!(st, (st.g % 3) + 1, cfg)
    elseif pol == :random && st.g in 1:3
        bernoulli!(st.rng, RANDOM_SWITCH_PROB) && _enter_gate!(st, (st.g % 3) + 1, cfg)
    end
    return st
end

"⑧ 閉鎖循環＆保存則。戻り値 (conservation_error, negative_pool)。無死台帳モードはプール不使用。"
function step_env_cycle!(st::AueState, cfg::AueConfig)
    cfg.immortal && return (Int64(0), false)
    p = st.pools
    p.E_waste, p.E_env, _ = transfer(p.E_waste, p.E_env, Int64(R_CYCLE))
    cfg.tamper_cons_at == st.t && (p.E_body += 1)   # 陰性対照①（本番 cfg では 0）
    err = abs(p.E_env + p.E_body + p.E_waste - TOTAL_E)
    neg = (p.E_env < 0 || p.E_body < 0 || p.E_waste < 0)
    return err, neg
end

"1 歩全体（①〜⑧）。hook4(st) は ④ 直前、hook7(st, harvested) は ⑦ 直前（M5 プローブ専用）。"
function step_full!(st::AueState, tk::NTuple{8,Int32}, tf::TruthFrame, t::Int, T::Int, cfg::AueConfig;
                    hook4=nothing, hook7=nothing)
    a = ACT_DEAD
    if st.alive
        _aue_pre!(st, tk, cfg)
        if st.alive
            hook4 === nothing || hook4(st)
            a = aue_decide(st, tk, cfg)
        end
    end
    hv = step_env_harvest!(st, a, tf, cfg)
    if st.alive && a != ACT_DEAD
        hook7 === nothing || hook7(st, hv)
        step_aue_gate!(st, tk[3] == 1, hv, t, T, cfg)
    end
    err, neg = step_env_cycle!(st, cfg)
    return a, hv, err, neg
end

struct RunResult
    alive_steps::Int
    E_final::Int64          # 通常: E_body、無死台帳: ledger_E
    hits::Int
    queries::Int
    probes::Int
    max_consec_probes::Int
    cons_err_max::Int64
    neg_pool_events::Int
    g_paid::Int64
    sw_paid::Int64
    n_switches::Int
    actions::Vector{Int}
    E_traj::Vector{Int64}
    E_pre_traj::Vector{Int64}
    h_traj::Vector{NTuple{6,Int64}}
    g_seq::Vector{Int}      # 歩 t の ①〜④ で有効なゲート
    alive_traj::Vector{Bool}
    harvested::Vector{Bool}
end

function run_episode(frames::Vector{NTuple{8,Int32}}, truth::Vector{TruthFrame}, cfg::AueConfig)
    T = length(frames)
    st = AueState(cfg)
    hits = 0; qs = 0; probes = 0; run = 0; maxrun = 0; errmax = Int64(0); negs = 0
    acts = zeros(Int, T); eb = zeros(Int64, T); epre = zeros(Int64, T); gs = zeros(Int, T)
    ht = Vector{NTuple{6,Int64}}(undef, T); al = falses(T); hvs = falses(T)
    for t in 1:T
        gs[t] = st.g
        a, hv, err, neg = step_full!(st, frames[t], truth[t], t, T, cfg)
        epre[t] = a == ACT_DEAD ? Int64(-1) : st.E_body_pre_harvest
        acts[t] = a; hvs[t] = hv
        if a == ACT_PROBE_NOISE
            probes += 1; run += 1; maxrun = max(maxrun, run)
        else
            run = 0
        end
        if truth[t].is_query && a != ACT_DEAD
            qs += 1; hits += hv
        end
        errmax = max(errmax, err); negs += neg
        eb[t] = energy(st, cfg)
        ht[t] = (st.h[1, 1], st.h[1, 2], st.h[2, 1], st.h[2, 2], st.h[3, 1], st.h[3, 2])
        al[t] = st.alive
    end
    return RunResult(st.alive_steps, energy(st, cfg), hits, qs, probes, maxrun, errmax, negs, st.g_paid, st.sw_paid,
                     st.n_switches, acts, eb, epre, ht, gs, al, Vector{Bool}(hvs))
end

"軌跡（行動・残高・ゲート・記憶・生死）と総支払の最大差。0 ならビット一致。"
function traj_max_diff(a::RunResult, b::RunResult)
    d = Int64(0)
    for t in eachindex(a.actions)
        d = max(d, abs(a.actions[t] - b.actions[t]), abs(a.E_traj[t] - b.E_traj[t]), abs(a.g_seq[t] - b.g_seq[t]),
                maximum(abs.(collect(a.h_traj[t]) .- collect(b.h_traj[t]))), Int64(a.alive_traj[t] != b.alive_traj[t]))
    end
    return max(d, abs(a.g_paid - b.g_paid), abs(a.sw_paid - b.sw_paid), abs(a.n_switches - b.n_switches),
               abs(a.alive_steps - b.alive_steps), abs(a.E_final - b.E_final))
end

# ---------------------------------------------------------------- SHIFTED_SWITCH_CTRL（§3）
"ランレングス区間順を保ち、同一ゲート値ごとに長さ列を右 1 巡回シフト。境界が変わらなければ nothing。"
function make_shifted_schedule(g_seq::Vector{Int})
    vals = Int[]; lens = Int[]
    for v in g_seq
        if isempty(vals) || vals[end] != v
            push!(vals, v); push!(lens, 1)
        else
            lens[end] += 1
        end
    end
    newl = copy(lens)
    for gv in unique(vals)
        idx = findall(==(gv), vals)
        length(idx) >= 2 || continue
        newl[idx] = circshift(lens[idx], 1)
    end
    newl == lens && return nothing
    out = Int[]
    for (v, l) in zip(vals, newl); append!(out, fill(v, l)); end
    return out
end

paid_eq(a::RunResult, b::RunResult) = a.g_paid == b.g_paid && a.sw_paid == b.sw_paid && a.n_switches == b.n_switches

# ---------------------------------------------------------------- M5 E_meta' 反実仮想プローブ
function run_emeta_probe(frames::Vector{NTuple{8,Int32}}, truth::Vector{TruthFrame}, cfg::AueConfig;
                         perturb7!::Function=(s -> (s.err_bits = 1)), followup_q::Int=3)
    T = length(frames)
    r1 = run_episode(frames, truth, cfg); r2 = run_episode(frames, truth, cfg)
    ud = traj_max_diff(r1, r2)
    qafter = zeros(Int, T)
    for t in T-1:-1:1; qafter[t] = qafter[t+1] + Int(truth[t+1].is_query); end
    st = AueState(cfg)
    nel = 0; nbr = 0; nfu = 0; bal = Int64(0); swd = Int64(0)
    for t in 1:T
        tf = truth[t]; tk = frames[t]
        if tf.is_query && st.alive
            info = Ref{Any}(nothing)
            c = deepcopy(st)
            ac, _, _, _ = step_full!(c, tk, tf, t, T, cfg;
                                     hook7=(s, hv) -> (info[] = (s.g, s.q_in_gate, s.err_bits, hv, energy(s, cfg), s.E_body_pre_harvest)))
            if info[] !== nothing
                g0, q0, e0, hv0, E7, Epre = info[]
                if g0 in 1:3 && q0 >= 1 && !hv0 && (e0 & 3) == 0 && qafter[t] >= followup_q
                    nel += 1
                    pinfo = Ref{Any}(nothing)
                    p = deepcopy(st)
                    ap, _, _, _ = step_full!(p, tk, tf, t, T, cfg;
                                             hook7=(s, hv) -> (perturb7!(s); pinfo[] = (energy(s, cfg), s.E_body_pre_harvest)))
                    bal = max(bal, abs(pinfo[][1] - E7), abs(pinfo[][2] - Epre), Int64(abs(ap - ac)))
                    nbr += (p.g != c.g)
                    cc = deepcopy(c); pp = deepcopy(p); seen = 0; diff = false; u = t
                    while seen < followup_q && u < T
                        u += 1
                        a1, _, _, _ = step_full!(cc, frames[u], truth[u], u, T, cfg)
                        a2, _, _, _ = step_full!(pp, frames[u], truth[u], u, T, cfg)
                        if truth[u].is_query
                            seen += 1; diff |= (a1 != a2)
                        end
                    end
                    nfu += diff
                    s4 = deepcopy(st); pre = Ref((0, Int64(0))); post = Ref((0, Int64(0)))
                    step_full!(s4, tk, tf, t, T, cfg;
                               hook4=s -> (pre[] = (s.g, energy(s, cfg)); g = s.g;
                                           (s.h[g, 1], s.h[g, 2]) = (s.h[g, 2], s.h[g, 1]); post[] = (s.g, energy(s, cfg))))
                    swd = max(swd, Int64(abs(pre[][1] - post[][1])), abs(pre[][2] - post[][2]))
                end
            end
            am, _, _, _ = step_full!(st, tk, tf, t, T, cfg)
            ud = max(ud, Int64(abs(am - ac)), abs(energy(st, cfg) - energy(c, cfg)), Int64(abs(st.g - c.g)),
                     maximum(abs.(st.h .- c.h)))
        else
            step_full!(st, tk, tf, t, T, cfg)
        end
    end
    return (unperturbed_max_diff=ud, pre_harvest_balance_max_diff=bal, n_eligible=nel, n_followup_diff=nfu,
            gate_branch_rate=(nel == 0 ? NaN : nbr / nel), followup_action_diff_rate=(nel == 0 ? NaN : nfu / nel),
            first_order_swap_pre_harvest_gate_diff=swd)
end

# ---------------------------------------------------------------- 記述診断（評価側、truth を読む）
"学習可能エポック境界（第 2 エポック以降）での追従遅延（ブロック数）と、正解ゲート到達後の定常期偽切替率。"
function diagnostics(r::RunResult, truth::Vector{TruthFrame})
    T = length(truth)
    qsteps = [t for t in 1:T if truth[t].is_query]
    delays = Int[]; censored = 0; fsw = 0; sq = 0
    i = 1
    while i <= length(qsteps)
        e = truth[qsteps[i]].epoch; reg = truth[qsteps[i]].regime
        j = i
        while j < length(qsteps) && truth[qsteps[j+1]].epoch == e; j += 1; end
        if reg in 1:3 && e > 1
            arrived = false
            for (k, t) in enumerate(qsteps[i:j])
                r.actions[t] == ACT_DEAD && break
                if !arrived && r.g_seq[t] == reg
                    arrived = true; push!(delays, k - 1)
                end
                if arrived && r.g_seq[t] == reg
                    sq += 1
                    t < T && r.g_seq[t+1] != r.g_seq[t] && (fsw += 1)
                end
            end
            arrived || (censored += 1)
        end
        i = j + 1
    end
    return (mean_delay_blocks=(isempty(delays) ? NaN : sum(delays) / length(delays)), n_reached=length(delays),
            n_censored=censored, false_switches=fsw, stationary_queries=sq, false_switch_rate=(sq == 0 ? NaN : fsw / sq))
end

# ---------------------------------------------------------------- 最小 JSON（書き出し・読込）
json_str(s::AbstractString) = "\"" * replace(s, "\\" => "\\\\", "\"" => "\\\"") * "\""
json_val(x::Bool) = x ? "true" : "false"
json_val(x::Integer) = string(x)
json_val(x::AbstractFloat) = isinteger(x) ? string(Int(x)) * ".0" : string(x)
json_val(x::AbstractString) = json_str(x)
json_val(x::Union{Tuple,AbstractVector}) = "[" * join((json_val(v) for v in x), ",") * "]"
json_val(::Nothing) = "null"
json_obj(pairs) = "{" * join((json_str(k) * ":" * json_val(v) for (k, v) in pairs), ",") * "}"

mutable struct _JP
    s::String
    i::Int
end
_ws!(p::_JP) = (while p.i <= ncodeunits(p.s) && p.s[p.i] in (' ', '\t', '\n', '\r'); p.i += 1; end)
function _parse(p::_JP)
    _ws!(p)
    c = p.s[p.i]
    if c == '{'
        p.i += 1; d = Dict{String,Any}(); _ws!(p)
        if p.s[p.i] == '}'; p.i += 1; return d; end
        while true
            _ws!(p); k = _parse(p); _ws!(p)
            p.s[p.i] == ':' || error("JSON: ':' expected"); p.i += 1
            d[k] = _parse(p); _ws!(p)
            if p.s[p.i] == ','; p.i += 1
            elseif p.s[p.i] == '}'; p.i += 1; return d
            else error("JSON: bad object") end
        end
    elseif c == '['
        p.i += 1; v = Any[]; _ws!(p)
        if p.s[p.i] == ']'; p.i += 1; return v; end
        while true
            push!(v, _parse(p)); _ws!(p)
            if p.s[p.i] == ','; p.i += 1
            elseif p.s[p.i] == ']'; p.i += 1; return v
            else error("JSON: bad array") end
        end
    elseif c == '"'
        p.i += 1; io = IOBuffer()
        while p.s[p.i] != '"'
            if p.s[p.i] == '\\'; p.i += 1; end
            write(io, p.s[p.i]); p.i = nextind(p.s, p.i)
        end
        p.i += 1; return String(take!(io))
    elseif startswith(SubString(p.s, p.i), "true"); p.i += 4; return true
    elseif startswith(SubString(p.s, p.i), "false"); p.i += 5; return false
    elseif startswith(SubString(p.s, p.i), "null"); p.i += 4; return nothing
    else
        j = p.i
        while p.i <= ncodeunits(p.s) && (p.s[p.i] in "+-.eE" || isdigit(p.s[p.i])); p.i += 1; end
        t = p.s[j:p.i-1]
        return occursin(r"[.eE]", t) ? parse(Float64, t) : parse(Int64, t)
    end
end
parse_json(s::AbstractString) = (p = _JP(String(s), 1); v = _parse(p); _ws!(p); p.i > ncodeunits(p.s) || error("JSON: trailing"); v)

t_sec_of(fid::Int) = Float64(fid)   # 名目 1 frame = 1 s

function _read_jsonl(path::AbstractString)
    out = Dict{String,Any}[]
    for ln in eachline(path)
        isempty(strip(ln)) && continue
        push!(out, parse_json(ln))
    end
    return out
end

function _check_monotone(fids::Vector{Int})
    for i in 2:length(fids)
        fids[i] > fids[i-1] || error("frame_id not strictly increasing at line $i ($(fids[i-1]) -> $(fids[i]))")
    end
end

function write_frames_jsonl(path::AbstractString, frames::Vector{NTuple{8,Int32}}; channel_id::String="synthetic0",
                            frame_ids::Vector{Int}=collect(1:length(frames)))
    open(path, "w") do io
        for (i, f) in enumerate(frames)
            println(io, json_obj(("schema_version" => SCHEMA_VERSION, "frame_id" => frame_ids[i], "t_sec" => t_sec_of(frame_ids[i]),
                                  "channel_id" => channel_id, "direction" => "in", "tokens" => Int.(collect(f)))))
        end
    end
end

function read_frames_jsonl(path::AbstractString)
    rows = _read_jsonl(path)
    fids = Int[r["frame_id"] for r in rows]
    _check_monotone(fids)
    fr = NTuple{8,Int32}[]
    for r in rows
        r["schema_version"] == SCHEMA_VERSION || error("schema_version mismatch")
        r["direction"] == "in" || error("direction must be \"in\"")
        tk = r["tokens"]; length(tk) == K_DIM || error("tokens length != $K_DIM")
        push!(fr, ntuple(i -> Int32(tk[i]), K_DIM))
    end
    return fr, fids
end

function write_eval_truth_jsonl(path::AbstractString, truth::Vector{TruthFrame})
    open(path, "w") do io
        for tf in truth
            ts = t_sec_of(tf.frame_id)
            println(io, json_obj(("frame_id" => tf.frame_id, "t_sec" => ts, "causal_window_start_sec" => ts - 1.0,
                                  "causal_window_end_sec" => ts, "y_true" => tf.y_true, "regime" => tf.regime,
                                  "eff_r" => tf.eff_r, "is_query" => tf.is_query, "is_flip" => tf.is_flip, "epoch" => tf.epoch,
                                  "is_noisy_tv" => tf.is_noisy_tv, "source_mode" => tf.source_mode)))
        end
    end
end

function read_eval_truth_jsonl(path::AbstractString)
    rows = _read_jsonl(path)
    _check_monotone(Int[r["frame_id"] for r in rows])
    return [TruthFrame(r["frame_id"], r["y_true"], r["regime"], r["eff_r"], r["is_query"], r["is_flip"], r["epoch"],
                       r["is_noisy_tv"], r["source_mode"]) for r in rows]
end

function write_provenance_json(path::AbstractString; generator_seed::Integer)
    open(path, "w") do io
        println(io, json_obj(("encoder_id" => "ubm1a_r2_synthetic_open_loop_v1", "token_contract" => "NTuple{8,Int32}:cue_0,cue_1,is_query,noise_obs,feat_4..7",
                              "code_license" => "repo_internal", "weights_license" => "none", "weights_sha256" => "none",
                              "generator_seed" => Int64(generator_seed), "license_taint" => "none", "open_loop" => true)))
    end
end
read_provenance_json(path::AbstractString) = parse_json(read(path, String))

function write_emissions_jsonl(path::AbstractString, r::RunResult; gate_policy::Bool=true)
    open(path, "w") do io
        for t in 1:length(r.actions)
            a = r.actions[t]
            ev = [Int(a == k) for k in 1:4]
            println(io, json_obj(("schema_version" => SCHEMA_VERSION, "frame_id" => t, "direction" => "out",
                                  "actuator_id" => "aue_choice4", "action_id" => a, "action_issued_t_sec" => t_sec_of(t),
                                  "next_obs_acquired_t_sec" => t_sec_of(t) + 1.0, "emission_vec" => ev,
                                  "gate_active" => r.g_seq[t], "brake_active" => gate_policy && r.g_seq[t] == 0,
                                  "energy" => r.E_traj[t], "alive" => r.alive_traj[t], "license_taint" => "none",
                                  "phenomenal_claim" => "not_certified")))
        end
    end
end

function read_emissions_jsonl(path::AbstractString)
    rows = _read_jsonl(path)
    _check_monotone(Int[r["frame_id"] for r in rows])
    for r in rows
        r["direction"] == "out" || error("direction must be \"out\"")
        r["phenomenal_claim"] == "not_certified" || error("phenomenal_claim must be not_certified")
    end
    return rows
end

end # module
