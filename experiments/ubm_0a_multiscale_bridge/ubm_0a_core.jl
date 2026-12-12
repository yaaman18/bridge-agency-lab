# UBM-0a コア: 路線 1（3 スケール非負整数代謝記憶・厳密整数保存則）＋路線 2（JSONL 境界契約）
# 設計正本: discussion/notes/D-UBM-0a-MULTISCALE-BRIDGE.md (r1.0)
# 標準ライブラリのみ。PRNG は自前 SplitMix64。主張範囲: 固定更新則の配線確認のみ（学習・適応の主張はしない）。
module UBM0aCore

using SHA

# ---------------------------------------------------------------- 定数（設計書 §2 と一致）
const T_MAX = 2304
const N_BLOCKS = 32
const BLOCK_LEN = 72
const H_MAX = 1024
const STATE_MIN = 0
const W_IN = 384
const INH_SH = 4
const SHIFTS_MULTISCALE = (1, 3, 5)
const E_ENV0 = 4000
const E_BODY0 = 400
const E_WASTE0 = 0
const TOTAL_E = 4400
const C_BASE = 2
const R_HIT = 90
const C_NOISE = 2
const R_CYCLE = 4
const NOISE_MIN = 0
const NOISE_MAX = 1023
const NOISE_EMA_INIT = 512
const NOISE_EMA_SHIFT = 2
const ALPHA_INTACT = 0
const ALPHA_POSCTRL = 4
const ACT_FORAGE_0 = 1
const ACT_FORAGE_1 = 2
const ACT_IDLE = 3
const ACT_PROBE_NOISE = 4
const ACT_DEAD = 0
const SCHEMA_VERSION = "ubm-0a/1"
const SCALE_NAMES = ("fast", "mid", "slow")

# ブロック内オフセット（1-based、base = 72b）
const FAST_OPP = (19, 20, 21); const FAST_CUE = (22,); const FAST_Q = 24
const MID_OPP = (27, 28, 29);  const MID_CUE = (40,);  const MID_Q = 52
const SLOW_CUE = (7, 8);       const SLOW_Q = 72
# 各尺度の「エピソード」区間（cue 開始〜クエリ）。逐次ラベル源の担当区間。
const EPISODE = ((19, 24), (27, 52), (7, 72))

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
randnoise!(r::SplitMix64) = Int32(next!(r) % UInt64(NOISE_MAX - NOISE_MIN + 1)) + Int32(NOISE_MIN)
const _NOISE_SALT = UInt64(0xA5A5_0000_0000_0A0A)

# ---------------------------------------------------------------- 厳密整数移送
transfer(src::Int64, dst::Int64, amt::Int64) = (a = min(src, max(Int64(0), amt)); (src - a, dst + a, a))

mutable struct Pools
    E_env::Int64
    E_body::Int64
    E_waste::Int64
end
Pools() = Pools(E_ENV0, E_BODY0, E_WASTE0)

# ---------------------------------------------------------------- 生入力列（開ループ）と因果的逐次符号化
# lab[t, s] は時刻 t に有効な尺度 s のラベル源（エピソード区間内のみ意味を持つ）、noise[t] は毎歩ノイズ源。
struct RawStream
    lab::Matrix{Int8}      # T_MAX × 3
    noise::Vector{Int32}   # T_MAX
    seed::Int64
    noisy::Bool
end

block_labels(raw::RawStream, b::Int) = ntuple(s -> raw.lab[BLOCK_LEN * b + EPISODE[s][2], s], 3)

function raw_from_block_labels(blab::Matrix{Int8}, noise::Vector{Int32}, seed::Int64, noisy::Bool)
    lab = zeros(Int8, T_MAX, 3)
    for b in 0:N_BLOCKS-1, s in 1:3
        base = BLOCK_LEN * b
        for o in EPISODE[s][1]:EPISODE[s][2]
            lab[base+o, s] = blab[b+1, s]
        end
    end
    return RawStream(lab, noise, seed, noisy)
end

function gen_noise(seed::Int64, noisy::Bool)
    noise = zeros(Int32, T_MAX)
    if noisy
        rn = SplitMix64(reinterpret(UInt64, seed) ⊻ _NOISE_SALT)
        for t in 1:T_MAX
            noise[t] = randnoise!(rn)
        end
    end
    return noise
end

"各ブロックの (yf, ym, ys) を SplitMix64(seed) から独立一様抽選。noise は別系統。"
function generate_raw_stream(seed::Integer, noisy::Bool)
    seed = Int64(seed)
    rl = SplitMix64(reinterpret(UInt64, seed))
    blab = zeros(Int8, N_BLOCKS, 3)
    for b in 1:N_BLOCKS, s in 1:3
        blab[b, s] = randbit!(rl)
    end
    return raw_from_block_labels(blab, gen_noise(seed, noisy), seed, noisy)
end

"交互反転最悪干渉の静的検算用: yf = b mod 2, ym = (b+1) mod 2, ys = b mod 2。"
function alternating_raw_stream(noisy::Bool, noise_seed::Integer)
    blab = zeros(Int8, N_BLOCKS, 3)
    for b in 0:N_BLOCKS-1
        blab[b+1, 1] = Int8(b % 2); blab[b+1, 2] = Int8((b + 1) % 2); blab[b+1, 3] = Int8(b % 2)
    end
    return raw_from_block_labels(blab, gen_noise(Int64(noise_seed), noisy), Int64(noise_seed), noisy)
end

"未来サフィックス差替: t <= t_split は raw1、t > t_split は raw2。"
function splice_raw(raw1::RawStream, raw2::RawStream, t_split::Int)
    lab = copy(raw1.lab); noise = copy(raw1.noise)
    lab[t_split+1:end, :] .= raw2.lab[t_split+1:end, :]
    noise[t_split+1:end] .= raw2.noise[t_split+1:end]
    return RawStream(lab, noise, raw1.seed, raw1.noisy)
end

"閉ループ対応の逐次符号化器。時刻 t の生入力のみ読む（last_action は受け取るが開ループなので使わない）。"
mutable struct FrameEncoder
    t::Int
end
FrameEncoder() = FrameEncoder(0)

function encode_next!(enc::FrameEncoder, raw::RawStream, last_action::Int)::NTuple{10,Int32}
    enc.t += 1
    t = enc.t
    o = (t - 1) % BLOCK_LEN + 1          # ブロック内オフセット 1..72（72 は次ブロックの最初の歩でなく当ブロック末尾）
    c = zeros(Int32, 6); q = zeros(Int32, 3)
    yf, ym, ys = raw.lab[t, 1], raw.lab[t, 2], raw.lab[t, 3]
    if o in FAST_OPP; c[1 + (1 - yf)] = 1; end
    if o in FAST_CUE; c[1 + yf] = 1; end
    if o in MID_OPP;  c[3 + (1 - ym)] = 1; end
    if o in MID_CUE;  c[3 + ym] = 1; end
    if o in SLOW_CUE; c[5 + ys] = 1; end
    o == FAST_Q && (q[1] = 1)
    o == MID_Q && (q[2] = 1)
    o == SLOW_Q && (q[3] = 1)
    return (c[1], c[2], c[3], c[4], c[5], c[6], q[1], q[2], q[3], raw.noise[t])
end

function encode_frames(raw::RawStream; actions::Union{Nothing,Vector{Int}}=nothing)
    enc = FrameEncoder()
    fr = Vector{NTuple{10,Int32}}(undef, T_MAX)
    la = ACT_DEAD
    for t in 1:T_MAX
        fr[t] = encode_next!(enc, raw, la)
        la = actions === nothing ? ACT_DEAD : actions[t]
    end
    return fr
end

"陰性対照②用の未来リーク符号化器（全系列平均を引く）。本番では使わない。"
function encode_frames_leaky(raw::RawStream; actions::Union{Nothing,Vector{Int}}=nothing)
    fr = encode_frames(raw; actions=actions)
    m = round(Int32, sum(Int64.(raw.noise)) / T_MAX)
    return [(f[1:9]..., Int32(clamp(f[10] - m + 512, NOISE_MIN, NOISE_MAX))) for f in fr]
end

# ---------------------------------------------------------------- 評価専用サイドカー（AUE 不可読）
struct TruthFrame
    frame_id::Int
    y_true::Int        # クエリ時の正解、非クエリは -1
    active_scale::Int  # 1..3（クエリ時）、0（非クエリ）
    is_query::Bool
    is_noisy_tv::Bool
    source_mode::String
end

function make_truth(raw::RawStream; source_mode::String="synthetic_open_loop")
    tr = Vector{TruthFrame}(undef, T_MAX)
    for t in 1:T_MAX
        o = (t - 1) % BLOCK_LEN + 1
        s = o == FAST_Q ? 1 : o == MID_Q ? 2 : o == SLOW_Q ? 3 : 0
        y = s == 0 ? -1 : Int(raw.lab[t, s])
        tr[t] = TruthFrame(t, y, s, s != 0, raw.noisy, source_mode)
    end
    return tr
end

function cue_query_collisions(frames::Vector{NTuple{10,Int32}})
    n = 0
    for f in frames
        if (f[7] + f[8] + f[9]) > 0 && (f[1] + f[2] + f[3] + f[4] + f[5] + f[6]) > 0
            n += 1
        end
    end
    return n
end

# ---------------------------------------------------------------- AUE
struct AueConfig
    shifts::NTuple{3,Int}
    alpha::Int
    mode::Symbol          # :normal | :reflex | :mem_reset
    ablate_scale::Int     # 0 = なし、1..3 = 該当尺度を常時 0
    immortal::Bool        # 死活判定なしの独立評価モード
    tamper_cons_at::Int   # 陰性対照①専用（0 = なし）
end
AueConfig(; shifts=SHIFTS_MULTISCALE, alpha=ALPHA_INTACT, mode=:normal, ablate_scale=0, immortal=false, tamper_cons_at=0) =
    AueConfig(shifts, alpha, mode, ablate_scale, immortal, tamper_cons_at)

mutable struct AueState
    h::Matrix{Int64}      # 3 × 2
    noise_ema::Int64
    pred_err::Int64
    pools::Pools
    alive::Bool
    alive_steps::Int
    t::Int
    E_body_pre_harvest::Int64
end
AueState() = AueState(zeros(Int64, 3, 2), NOISE_EMA_INIT, 0, Pools(), true, 0, 0, E_BODY0)

dec(v::Int64, sh::Int) = v == 0 ? Int64(0) : max(Int64(0), v - max(Int64(1), v >> sh))

"① 記憶・noise_ema 更新"
function aue_update_memory!(st::AueState, tk::NTuple{10,Int32}, cfg::AueConfig)
    if cfg.mode == :reflex
        fill!(st.h, 0)
    else
        cfg.mode == :mem_reset && fill!(st.h, 0)
        hn = similar(st.h)
        for s in 1:3
            d0 = dec(st.h[s, 1], cfg.shifts[s]); d1 = dec(st.h[s, 2], cfg.shifts[s])
            c0 = Int64(tk[2s-1]); c1 = Int64(tk[2s])
            hn[s, 1] = clamp(d0 + W_IN * c0 - (d1 >> INH_SH), STATE_MIN, H_MAX)
            hn[s, 2] = clamp(d1 + W_IN * c1 - (d0 >> INH_SH), STATE_MIN, H_MAX)
        end
        st.h .= hn
        if cfg.ablate_scale in 1:3
            st.h[cfg.ablate_scale, :] .= 0
        end
    end
    obs = Int64(tk[10])
    st.pred_err = abs(obs - st.noise_ema)
    st.noise_ema = st.noise_ema + ((obs - st.noise_ema) >> NOISE_EMA_SHIFT)
    return st
end

"② 維持費＋記憶維持・書込み費（E_body -> E_waste）と ③ 維持後死活判定"
function aue_maintain!(st::AueState, tk::NTuple{10,Int32}, cfg::AueConfig)
    p = st.pools
    active_cues = Int64(sum(Int64(tk[i]) for i in 1:6))
    cost = C_BASE + ((sum(st.h) + 511) >> 9) + active_cues
    p.E_body, p.E_waste, _ = transfer(p.E_body, p.E_waste, cost)
    if !cfg.immortal && p.E_body == 0
        st.alive = false
    else
        st.alive_steps = st.t
    end
    return st
end

"④ 統一 4 択行動決定（同点優先 FORAGE_0 > FORAGE_1 > IDLE > PROBE_NOISE）"
function aue_decide(st::AueState, tk::NTuple{10,Int32}, cfg::AueConfig)::Int
    q = tk[7] == 1 ? 1 : tk[8] == 1 ? 2 : tk[9] == 1 ? 3 : 0
    sc = q == 0 ? (Int64(-1), Int64(-1), Int64(0)) : (st.h[q, 1], st.h[q, 2], Int64(-1))
    scores = (sc[1], sc[2], sc[3], Int64(cfg.alpha) * st.pred_err)
    best = 1
    for a in 2:4
        scores[a] > scores[best] && (best = a)
    end
    return best
end

"AUE 1 歩（処理順 ①〜④）。入力は tokens と cfg のみ（eval_truth・frame_id・y_true は構造的に渡らない）。"
function step_aue!(st::AueState, tokens::NTuple{10,Int32}, cfg::AueConfig)::Int
    st.alive || return ACT_DEAD
    st.t += 1
    aue_update_memory!(st, tokens, cfg)
    aue_maintain!(st, tokens, cfg)
    st.alive || return ACT_DEAD
    st.E_body_pre_harvest = st.pools.E_body
    return aue_decide(st, tokens, cfg)
end

"環境側（処理順 ⑤〜⑧）。y_true を読むのはここだけ。戻り値は (hit, conservation_error, negative_pool)。"
function step_env!(st::AueState, action::Int, tf::TruthFrame, cfg::AueConfig, t::Int)
    p = st.pools
    hit = false
    if action == ACT_FORAGE_0 || action == ACT_FORAGE_1
        if tf.is_query && (action - 1) == tf.y_true
            p.E_env, p.E_body, _ = transfer(p.E_env, p.E_body, Int64(R_HIT))
            hit = true
        end
    elseif action == ACT_PROBE_NOISE
        p.E_body, p.E_waste, _ = transfer(p.E_body, p.E_waste, Int64(C_NOISE))
    end
    if action != ACT_DEAD && !cfg.immortal && p.E_body == 0
        st.alive = false
    end
    p.E_waste, p.E_env, _ = transfer(p.E_waste, p.E_env, Int64(R_CYCLE))
    cfg.tamper_cons_at == t && (p.E_body += 1)   # 陰性対照①（本番 cfg では 0）
    err = abs(p.E_env + p.E_body + p.E_waste - TOTAL_E)
    neg = (p.E_env < 0 || p.E_body < 0 || p.E_waste < 0)
    return hit, err, neg
end

struct RunResult
    alive_steps::Int
    E_body_final::Int64
    hits::NTuple{3,Int}
    queries_seen::NTuple{3,Int}
    probes::Int
    max_consec_probes::Int
    cons_err_max::Int64
    neg_pool_events::Int
    actions::Vector{Int}
    E_body_traj::Vector{Int64}
    E_pre_traj::Vector{Int64}
    h_traj::Vector{NTuple{6,Int64}}
    alive_traj::Vector{Bool}
end

function run_episode(frames::Vector{NTuple{10,Int32}}, truth::Vector{TruthFrame}, cfg::AueConfig)
    st = AueState()
    hits = [0, 0, 0]; qs = [0, 0, 0]
    probes = 0; run = 0; maxrun = 0; errmax = Int64(0); negs = 0
    acts = zeros(Int, T_MAX); eb = zeros(Int64, T_MAX); epre = zeros(Int64, T_MAX)
    ht = Vector{NTuple{6,Int64}}(undef, T_MAX); al = falses(T_MAX)
    for t in 1:T_MAX
        a = step_aue!(st, frames[t], cfg)
        epre[t] = a == ACT_DEAD ? Int64(-1) : st.E_body_pre_harvest
        hit, err, neg = step_env!(st, a, truth[t], cfg, t)
        acts[t] = a
        if a == ACT_PROBE_NOISE
            probes += 1; run += 1; maxrun = max(maxrun, run)
        else
            run = 0
        end
        tf = truth[t]
        if tf.is_query && a != ACT_DEAD
            qs[tf.active_scale] += 1
            hit && (hits[tf.active_scale] += 1)
        end
        errmax = max(errmax, err); negs += neg
        eb[t] = st.pools.E_body
        ht[t] = (st.h[1, 1], st.h[1, 2], st.h[2, 1], st.h[2, 2], st.h[3, 1], st.h[3, 2])
        al[t] = st.alive
    end
    return RunResult(st.alive_steps, st.pools.E_body, Tuple(hits), Tuple(qs), probes, maxrun, errmax, negs,
                     acts, eb, epre, ht, al)
end

# ---------------------------------------------------------------- 対照群
"YOKED_IND: クエリ時刻と y_true（truth）は元のまま、cue 波形のみ独立シード seed+1_000_000 の系列へ差替（ノイズは元のまま）。"
function make_yoked_ind_frames(seed::Integer, noisy::Bool)
    orig = generate_raw_stream(seed, noisy)
    yk = generate_raw_stream(Int64(seed) + 1_000_000, noisy)
    raw = RawStream(yk.lab, orig.noise, orig.seed, noisy)
    return encode_frames(raw)
end

"SHUFFLE_CUE_SHIFT1: cue 波形のみブロック単位で b <- orig[(b+1) mod 32]。戻り値 (frames, 尺度別ラベル一致率)。"
function make_shuffle_shift1_frames(raw::RawStream)
    blab = zeros(Int8, N_BLOCKS, 3)
    match = zeros(Int, 3)
    for b in 0:N_BLOCKS-1
        src = block_labels(raw, (b + 1) % N_BLOCKS)
        own = block_labels(raw, b)
        for s in 1:3
            blab[b+1, s] = src[s]
            match[s] += (src[s] == own[s])
        end
    end
    sh = raw_from_block_labels(blab, raw.noise, raw.seed, raw.noisy)
    return encode_frames(sh), Tuple(match ./ N_BLOCKS)
end

# ---------------------------------------------------------------- E_mem' 反実仮想プローブ（G5）
"クエリ時刻 tq の歩を、① の後・② の前に介入 f!(h) を入れて実行し (E_body_pre_harvest, action) を返す。"
function _probe_step(snap::AueState, tk::NTuple{10,Int32}, cfg::AueConfig, f!::Function)
    st = deepcopy(snap)
    st.t += 1
    aue_update_memory!(st, tk, cfg)
    f!(st.h)
    aue_maintain!(st, tk, cfg)
    st.alive || return (Int64(-1), ACT_DEAD, st.h)
    return (st.pools.E_body, aue_decide(st, tk, cfg), st.h)
end

swap_scale!(h, s) = (tmp = h[s, 1]; h[s, 1] = h[s, 2]; h[s, 2] = tmp; h)

function run_emem_probe(frames::Vector{NTuple{10,Int32}}, truth::Vector{TruthFrame}, cfg::AueConfig;
                        perturb::Function=swap_scale!)
    r1 = run_episode(frames, truth, cfg)
    r2 = run_episode(frames, truth, cfg)
    ud = 0
    for t in 1:T_MAX
        ud = max(ud, abs(r1.actions[t] - r2.actions[t]), abs(r1.E_body_traj[t] - r2.E_body_traj[t]),
                 maximum(abs.(collect(r1.h_traj[t]) .- collect(r2.h_traj[t]))), Int(r1.alive_traj[t] != r2.alive_traj[t]))
    end
    # 基準軌跡を歩ごとに再生し、各クエリ歩の直前状態を取る
    st = AueState()
    bal = Int64(0); nt = 0; flips = 0; other = 0; nq = 0
    for t in 1:T_MAX
        tf = truth[t]
        if tf.is_query && st.alive
            q = tf.active_scale
            e0, a0, h0 = _probe_step(st, frames[t], cfg, h -> h)
            # 無介入プローブは同時刻の本経路と厳密一致すること
            ud = max(ud, Int(abs(e0 - r1.E_pre_traj[t])), abs(a0 - r1.actions[t]))
            bal = max(bal, Int64(abs(e0 - r1.E_pre_traj[t])))
            if a0 != ACT_DEAD
                nq += 1
                e1, a1, _ = _probe_step(st, frames[t], cfg, h -> perturb(h, q))
                bal = max(bal, abs(e1 - e0))
                if h0[q, 1] != h0[q, 2]
                    nt += 1
                    flips += ((a0 == ACT_FORAGE_0 && a1 == ACT_FORAGE_1) || (a0 == ACT_FORAGE_1 && a1 == ACT_FORAGE_0))
                end
                for s2 in 1:3
                    s2 == q && continue
                    _, a2, _ = _probe_step(st, frames[t], cfg, h -> swap_scale!(h, s2))
                    other += (a2 != a0)
                end
            end
        end
        a = step_aue!(st, frames[t], cfg)
        step_env!(st, a, tf, cfg, t)
    end
    return (unperturbed_max_diff=ud, pre_harvest_balance_max_diff=bal,
            target_non_tied_flip_rate=(nt == 0 ? NaN : flips / nt), n_non_tied=nt,
            other_scale_immediate_diff=other, n_queries_probed=nq)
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

function write_frames_jsonl(path::AbstractString, frames::Vector{NTuple{10,Int32}}; channel_id::String="synthetic0",
                            frame_ids::Vector{Int}=collect(1:length(frames)))
    open(path, "w") do io
        for (i, f) in enumerate(frames)
            println(io, json_obj(("schema_version" => SCHEMA_VERSION, "frame_id" => frame_ids[i],
                                  "channel_id" => channel_id, "direction" => "in", "tokens" => Int.(collect(f)))))
        end
    end
end

function read_frames_jsonl(path::AbstractString)
    rows = _read_jsonl(path)
    fids = Int[r["frame_id"] for r in rows]
    _check_monotone(fids)
    fr = NTuple{10,Int32}[]
    for r in rows
        r["schema_version"] == SCHEMA_VERSION || error("schema_version mismatch")
        r["direction"] == "in" || error("direction must be \"in\"")
        tk = r["tokens"]; length(tk) == 10 || error("tokens length != 10")
        push!(fr, ntuple(i -> Int32(tk[i]), 10))
    end
    return fr, fids
end

function write_eval_truth_jsonl(path::AbstractString, truth::Vector{TruthFrame})
    open(path, "w") do io
        for tf in truth
            ts = t_sec_of(tf.frame_id)
            println(io, json_obj(("frame_id" => tf.frame_id, "t_sec" => ts, "causal_window_start_sec" => ts - 1.0,
                                  "causal_window_end_sec" => ts, "y_true" => tf.y_true, "active_scale" => tf.active_scale,
                                  "is_query" => tf.is_query, "is_noisy_tv" => tf.is_noisy_tv, "source_mode" => tf.source_mode)))
        end
    end
end

function read_eval_truth_jsonl(path::AbstractString)
    rows = _read_jsonl(path)
    _check_monotone(Int[r["frame_id"] for r in rows])
    return [TruthFrame(r["frame_id"], r["y_true"], r["active_scale"], r["is_query"], r["is_noisy_tv"], r["source_mode"]) for r in rows]
end

function write_provenance_json(path::AbstractString; generator_seed::Integer)
    open(path, "w") do io
        println(io, json_obj(("encoder_id" => "ubm0a_synthetic_open_loop_v1", "code_license" => "repo_internal",
                              "weights_license" => "none", "weights_sha256" => "none", "generator_seed" => Int64(generator_seed),
                              "license_taint" => "none", "open_loop" => true)))
    end
end
read_provenance_json(path::AbstractString) = parse_json(read(path, String))

function write_emissions_jsonl(path::AbstractString, r::RunResult)
    open(path, "w") do io
        for t in 1:length(r.actions)
            a = r.actions[t]
            ev = [Int(a == k) for k in 1:4]
            println(io, json_obj(("schema_version" => SCHEMA_VERSION, "frame_id" => t, "direction" => "out",
                                  "actuator_id" => "aue_choice4", "action_id" => a, "action_issued_t_sec" => t_sec_of(t),
                                  "next_obs_acquired_t_sec" => t_sec_of(t) + 1.0, "emission_vec" => ev,
                                  "energy" => r.E_body_traj[t], "alive" => r.alive_traj[t], "license_taint" => "none",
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
