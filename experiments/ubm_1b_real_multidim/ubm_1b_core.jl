# UBM-1b コア: 8 次元トークン契約（feat_4..7 多次元実 UBM 特徴）× ノイズ耐性厳密 Int64 多時間スケール代謝記憶＋確信度ブレーキ
# 設計正本: discussion/notes/D-UBM-1b-REAL-MULTIDIM-BRIDGE.md (r1.0)
# 標準ライブラリのみ。PRNG は自前 SplitMix64。phenomenal_claim = not_certified。
module UBM1bCore

using SHA

# ---------------------------------------------------------------- 定数（設計書 §2.1 と一致）
const K_DIM = 8
const T_MAX = 2304
const N_BLOCKS = 32
const BLOCK_LEN = 72
const H_MAX = 1024
const STATE_MIN = 0
const W_IN_1BIT = 384
const W_MIN = 64
const W_MAX = 512
const INH_SH = 4
const SHIFTS_MULTISCALE = (1, 3, 5)
const IDLE_THRESH = (36, 28, 56)
const OOD_THRESH = 3000
const E_ENV0 = 40000
const E_BODY0 = 1000
const E_WASTE0 = 0
const TOTAL_E = 41000
const R_CYCLE = 10
const C_BASE = 3
const C_FORAGE = 100
const R_HIT = 260
const C_NOISE = 6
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
const SCHEMA_VERSION = "ubm-1b/1"
const SCALE_NAMES = ("fast", "mid", "slow")

# ブロック内オフセット（1-based、base = 72b、UBM-0a と完全同一・非重複）
const FAST_OPP = (19, 20, 21); const FAST_CUE = (22,); const FAST_Q = 24
const MID_OPP = (27, 28, 29);  const MID_CUE = (40,);  const MID_Q = 52
const SLOW_CUE = (7, 8);       const SLOW_Q = 72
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

# ---------------------------------------------------------------- 窓特徴と真値
struct WinFeat
    key::String
    y::Int
    y_hat::Int
    feat4::Int32
    feat5::Int32
    feat6::Int32
    feat7::Int32
end

struct TruthFrame
    frame_id::Int
    y_true::Int             # クエリ歩は 0/1、非クエリ歩は -1
    query_scale::Int        # 0 = 非クエリ、1..3 = fast/mid/slow
    is_noisy_tv::Bool
    source_mode::String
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

"各ブロック (32 × 3) の正解ラベル列を SplitMix64(seed) で独立一様抽選。"
function generate_block_labels(seed::Integer)
    rl = SplitMix64(reinterpret(UInt64, Int64(seed)))
    blab = zeros(Int8, N_BLOCKS, 3)
    for b in 1:N_BLOCKS, s in 1:3
        blab[b, s] = randbit!(rl)
    end
    return blab
end

"32 × 3 の抽選済み WinFeat 行列から、固定長 8 次元トークン列を因果的に符号化（y_true は参照しない）。
 opp 歩は復号ビットの合成反転（1-y_hat, -feat4, 同一 feat5..7）。"
function encode_frames_from_wins(wins::Matrix{WinFeat}, noise::Vector{Int32})::Vector{NTuple{8,Int32}}
    fr = [(Int32(0), Int32(0), Int32(0), noise[t], Int32(0), Int32(0), Int32(0), Int32(0)) for t in 1:T_MAX]
    for b in 0:N_BLOCKS-1
        base = BLOCK_LEN * b
        # fast (s=1)
        wf = wins[b+1, 1]
        for o in FAST_OPP
            t = base + o; yopp = 1 - wf.y_hat
            fr[t] = (Int32(yopp == 0 ? 1 : 0), Int32(yopp == 1 ? 1 : 0), Int32(0), noise[t],
                     Int32(-wf.feat4), wf.feat5, wf.feat6, wf.feat7)
        end
        for o in FAST_CUE
            t = base + o
            fr[t] = (Int32(wf.y_hat == 0 ? 1 : 0), Int32(wf.y_hat == 1 ? 1 : 0), Int32(0), noise[t],
                     wf.feat4, wf.feat5, wf.feat6, wf.feat7)
        end
        fr[base + FAST_Q] = (Int32(0), Int32(0), Int32(1), noise[base + FAST_Q], Int32(0), Int32(0), Int32(0), Int32(0))
        # mid (s=2)
        wm = wins[b+1, 2]
        for o in MID_OPP
            t = base + o; yopp = 1 - wm.y_hat
            fr[t] = (Int32(yopp == 0 ? 2 : 0), Int32(yopp == 1 ? 2 : 0), Int32(0), noise[t],
                     Int32(-wm.feat4), wm.feat5, wm.feat6, wm.feat7)
        end
        for o in MID_CUE
            t = base + o
            fr[t] = (Int32(wm.y_hat == 0 ? 2 : 0), Int32(wm.y_hat == 1 ? 2 : 0), Int32(0), noise[t],
                     wm.feat4, wm.feat5, wm.feat6, wm.feat7)
        end
        fr[base + MID_Q] = (Int32(0), Int32(0), Int32(2), noise[base + MID_Q], Int32(0), Int32(0), Int32(0), Int32(0))
        # slow (s=3)
        ws = wins[b+1, 3]
        for o in SLOW_CUE
            t = base + o
            fr[t] = (Int32(ws.y_hat == 0 ? 3 : 0), Int32(ws.y_hat == 1 ? 3 : 0), Int32(0), noise[t],
                     ws.feat4, ws.feat5, ws.feat6, ws.feat7)
        end
        fr[base + SLOW_Q] = (Int32(0), Int32(0), Int32(3), noise[base + SLOW_Q], Int32(0), Int32(0), Int32(0), Int32(0))
    end
    return fr
end

function make_truth(blab::Matrix{Int8}, noisy::Bool; source_mode::String="ubm1b_real_eeg")
    tr = Vector{TruthFrame}(undef, T_MAX)
    for t in 1:T_MAX
        o = ((t - 1) % BLOCK_LEN) + 1
        b = ((t - 1) ÷ BLOCK_LEN) + 1
        qs = o == FAST_Q ? 1 : o == MID_Q ? 2 : o == SLOW_Q ? 3 : 0
        yt = qs == 0 ? -1 : Int(blab[b, qs])
        tr[t] = TruthFrame(t, yt, qs, noisy, source_mode)
    end
    return tr
end

function cue_query_collisions(frames::Vector{NTuple{8,Int32}})
    return count(f -> (f[3] > 0) && (f[1] > 0 || f[2] > 0), frames)
end

# ---------------------------------------------------------------- AUE（§2.2）
struct AueConfig
    shifts::NTuple{3,Int}
    alpha::Int
    mode::Symbol          # :normal | :reflex | :mem_reset
    feat_mode::Symbol     # :full | :f4_only | :onebit
    use_brake::Bool       # true: 確信度代謝ブレーキ ON（IDLE_THRESH）、false: OFF
    ablate_scale::Int     # 0 = なし、1..3 = 該当尺度常時 0
    only_scale::Int       # 0 = 全 3 尺度、1..3 = 該当 1 尺度のみ保持（BEST_SINGLE_BRAKE 用）
    immortal::Bool
    tamper_cons_at::Int   # 陰性対照①専用（0 = なし）
end
AueConfig(; shifts=SHIFTS_MULTISCALE, alpha=ALPHA_INTACT, mode=:normal, feat_mode=:full, use_brake=true,
          ablate_scale=0, only_scale=0, immortal=false, tamper_cons_at=0) =
    AueConfig(shifts, alpha, mode, feat_mode, use_brake, ablate_scale, only_scale, immortal, tamper_cons_at)

mutable struct AueState
    h::Matrix{Int64}      # 3 × 2
    noise_ema::Int64
    pred_err::Int64
    pools::Pools
    alive::Bool
    alive_steps::Int
    t::Int
    E_body_pre_harvest::Int64
    ood_triggers::Int
    mem_cost_total::Int64
end
AueState() = AueState(zeros(Int64, 3, 2), NOISE_EMA_INIT, 0, Pools(), true, 0, 0, E_BODY0, 0, 0)

dec(v::Int64, sh::Int) = v == 0 ? Int64(0) : max(Int64(0), v - max(Int64(1), v >> sh))

"有効書込み量 w_eff（y_true 非参照、feat_4..7 のみ使用）。戻り値 (w_eff, ood_triggered)。"
function effective_w_in(tk::NTuple{8,Int32}, feat_mode::Symbol)
    if feat_mode == :onebit
        return Int64(W_IN_1BIT), false
    end
    w_raw = clamp(abs(Int64(tk[5])), Int64(W_MIN), Int64(W_MAX))
    if feat_mode == :f4_only
        return w_raw, false
    end
    ood_l1 = abs(Int64(tk[6])) + abs(Int64(tk[7])) + abs(Int64(tk[8]))
    if ood_l1 > OOD_THRESH
        return (w_raw >> 1), true
    end
    return w_raw, false
end

"① 記憶・noise_ema 更新"
function aue_update_memory!(st::AueState, tk::NTuple{8,Int32}, cfg::AueConfig)
    if cfg.mode == :reflex
        fill!(st.h, 0)
    else
        cfg.mode == :mem_reset && fill!(st.h, 0)
        c0_s = Int(tk[1]); c1_s = Int(tk[2])
        has_cue = (c0_s > 0 || c1_s > 0)
        w_eff = Int64(0)
        if has_cue
            w_eff, ood = effective_w_in(tk, cfg.feat_mode)
            ood && (st.ood_triggers += 1)
        end
        hn = similar(st.h)
        for s in 1:3
            if (cfg.ablate_scale == s) || (cfg.only_scale in 1:3 && cfg.only_scale != s)
                hn[s, 1] = 0; hn[s, 2] = 0
            else
                d0 = dec(st.h[s, 1], cfg.shifts[s]); d1 = dec(st.h[s, 2], cfg.shifts[s])
                c0 = c0_s == s ? Int64(1) : Int64(0)
                c1 = c1_s == s ? Int64(1) : Int64(0)
                hn[s, 1] = clamp(d0 + w_eff * c0 - (d1 >> INH_SH), STATE_MIN, H_MAX)
                hn[s, 2] = clamp(d1 + w_eff * c1 - (d0 >> INH_SH), STATE_MIN, H_MAX)
            end
        end
        st.h .= hn
    end
    obs = Int64(tk[4])
    st.pred_err = abs(obs - st.noise_ema)
    st.noise_ema = st.noise_ema + ((obs - st.noise_ema) >> NOISE_EMA_SHIFT)
    return st
end

"② 維持費＋記憶維持・書込み費（全群同一式）と ③ 維持後死活判定"
function aue_maintain!(st::AueState, tk::NTuple{8,Int32}, cfg::AueConfig)
    p = st.pools
    active_cues = Int64(tk[1] > 0) + Int64(tk[2] > 0)
    mcost = ((sum(st.h) + 511) >> 9) + active_cues
    st.mem_cost_total += mcost
    cost = Int64(C_BASE) + mcost
    p.E_body, p.E_waste, _ = transfer(p.E_body, p.E_waste, cost)
    if !cfg.immortal && p.E_body == 0
        st.alive = false
    else
        st.alive_steps = st.t
    end
    return st
end

"④ 統一 4 択行動決定（同点優先 FORAGE_0 > FORAGE_1 > IDLE > PROBE_NOISE）。確信度代謝ブレーキは h[q,:] のみ参照。"
function aue_decide(st::AueState, tk::NTuple{8,Int32}, cfg::AueConfig)::Int
    q = Int(tk[3])
    sc = if q == 0
        (Int64(-1), Int64(-1), Int64(0))
    elseif cfg.mode == :reflex
        (Int64(0), Int64(0), Int64(-1))
    else
        h0 = st.h[q, 1]; h1 = st.h[q, 2]
        if cfg.use_brake && (max(h0, h1) < IDLE_THRESH[q] || h0 == h1)
            (Int64(-1), Int64(-1), Int64(0))
        else
            (h0, h1, Int64(-1))
        end
    end
    scores = (sc[1], sc[2], sc[3], Int64(cfg.alpha) * st.pred_err)
    best = 1
    for a in 2:4
        scores[a] > scores[best] && (best = a)
    end
    return best
end

"AUE 行動（①〜④）。入力は tokens と cfg のみ（y_true は構造的に渡らない）。"
function step_aue_action!(st::AueState, tk::NTuple{8,Int32}, cfg::AueConfig)::Int
    st.alive || return ACT_DEAD
    st.t += 1
    aue_update_memory!(st, tk, cfg)
    aue_maintain!(st, tk, cfg)
    st.alive || return ACT_DEAD
    st.E_body_pre_harvest = st.pools.E_body
    return aue_decide(st, tk, cfg)
end

"環境側（⑤〜⑥）。y_true を読むのはここだけ。戻り値 (harvested, cons_err, neg_pool)。"
function step_env_feedback!(st::AueState, act::Int, tf::TruthFrame, cfg::AueConfig)
    p = st.pools
    hv = false
    if act != ACT_DEAD
        if (act == ACT_FORAGE_0 || act == ACT_FORAGE_1) && tf.query_scale > 0
            p.E_body, p.E_waste, _ = transfer(p.E_body, p.E_waste, Int64(C_FORAGE))
            if (cfg.immortal || p.E_body > 0) && (act - 1) == tf.y_true
                p.E_env, p.E_body, a = transfer(p.E_env, p.E_body, Int64(R_HIT))
                hv = a > 0
            end
        elseif act == ACT_PROBE_NOISE
            p.E_body, p.E_waste, _ = transfer(p.E_body, p.E_waste, Int64(C_NOISE))
        end
        !cfg.immortal && p.E_body == 0 && (st.alive = false)
    end
    p.E_waste, p.E_env, _ = transfer(p.E_waste, p.E_env, Int64(R_CYCLE))
    cfg.tamper_cons_at == st.t && (p.E_body += 1)  # 陰性対照①専用
    err = abs(p.E_env + p.E_body + p.E_waste - TOTAL_E)
    neg = (p.E_env < 0 || p.E_body < 0 || p.E_waste < 0)
    return hv, err, neg
end

struct RunResult
    alive_steps::Int
    E_body_final::Int64
    hits_by_scale::NTuple{3,Int}
    forages_by_scale::NTuple{3,Int}
    idles_by_scale::NTuple{3,Int}
    queries_by_scale::NTuple{3,Int}
    probes::Int
    max_consec_probes::Int
    cons_err_max::Int64
    neg_pool_events::Int
    ood_triggers::Int
    mem_cost_total::Int64
    actions::Vector{Int}
    E_traj::Vector{Int64}
    alive_traj::Vector{Bool}
end

function run_episode(frames::Vector{NTuple{8,Int32}}, truth::Vector{TruthFrame}, cfg::AueConfig)
    T = length(frames)
    st = AueState()
    hits = [0, 0, 0]; fgs = [0, 0, 0]; idls = [0, 0, 0]; qs = [0, 0, 0]
    probes = 0; runp = 0; maxrun = 0; errmax = Int64(0); negs = 0
    acts = zeros(Int, T); eb = zeros(Int64, T); al = falses(T)
    for t in 1:T
        a = step_aue_action!(st, frames[t], cfg)
        hv, err, neg = step_env_feedback!(st, a, truth[t], cfg)
        acts[t] = a; eb[t] = st.pools.E_body; al[t] = st.alive
        if a == ACT_PROBE_NOISE
            probes += 1; runp += 1; maxrun = max(maxrun, runp)
        else
            runp = 0
        end
        s = truth[t].query_scale
        if s > 0 && a != ACT_DEAD
            qs[s] += 1
            if a == ACT_FORAGE_0 || a == ACT_FORAGE_1
                fgs[s] += 1; hits[s] += Int(hv)
            elseif a == ACT_IDLE
                idls[s] += 1
            end
        end
        errmax = max(errmax, err); negs += Int(neg)
    end
    return RunResult(st.alive_steps, st.pools.E_body, (hits[1], hits[2], hits[3]),
                     (fgs[1], fgs[2], fgs[3]), (idls[1], idls[2], idls[3]), (qs[1], qs[2], qs[3]),
                     probes, maxrun, errmax, negs, st.ood_triggers, st.mem_cost_total, acts, eb, Vector{Bool}(al))
end

# ---------------------------------------------------------------- B5 E_mem' 反実仮想プローブ（§4）
"全クエリで h[q,1] <-> h[q,2] を入替（保存則の外側・収穫前残高一致）：
 ① 入替前 FORAGE 適格クエリで FORAGE_0 <-> FORAGE_1 反転率 1.0、
 ② 入替前 IDLE 棄権クエリで IDLE -> IDLE 不変（idle_flip_count == 0）、
 ③ 別尺度 h[other,:] 入替で当該クエリ即時差 0。"
function run_emem_probe(frames::Vector{NTuple{8,Int32}}, truth::Vector{TruthFrame}, cfg::AueConfig)
    r1 = run_episode(frames, truth, cfg); r2 = run_episode(frames, truth, cfg)
    ud = max(maximum(abs.(r1.actions .- r2.actions)), maximum(abs.(r1.E_traj .- r2.E_traj)),
             Int64(abs(r1.alive_steps - r2.alive_steps)))
    st = AueState()
    n_fg = 0; n_fg_flip = 0; n_idle = 0; n_idle_flip = 0; bal = Int64(0); other_diff = 0
    for t in 1:length(frames)
        tk = frames[t]; tf = truth[t]
        if tf.query_scale > 0 && st.alive
            q = tf.query_scale
            # クエリ歩直前状態を保存し、①〜③（収穫前）を実行
            c = deepcopy(st)
            a_orig = step_aue_action!(c, tk, cfg)
            E_pre_orig = c.E_body_pre_harvest
            if a_orig != ACT_DEAD
                # 対象尺度 h[q,1] <-> h[q,2] 入替（④直前）
                p = deepcopy(st)
                p.t += 1
                aue_update_memory!(p, tk, cfg)
                aue_maintain!(p, tk, cfg)
                (p.h[q, 1], p.h[q, 2]) = (p.h[q, 2], p.h[q, 1])
                p.E_body_pre_harvest = p.pools.E_body
                a_swap = aue_decide(p, tk, cfg)
                bal = max(bal, abs(p.E_body_pre_harvest - E_pre_orig))
                if a_orig == ACT_FORAGE_0 || a_orig == ACT_FORAGE_1
                    n_fg += 1
                    expected = a_orig == ACT_FORAGE_0 ? ACT_FORAGE_1 : ACT_FORAGE_0
                    a_swap == expected && (n_fg_flip += 1)
                elseif a_orig == ACT_IDLE
                    n_idle += 1
                    a_swap != ACT_IDLE && (n_idle_flip += 1)
                end
                # 別尺度入替で当該クエリ即時行動不変
                oq = (q % 3) + 1
                po = deepcopy(st)
                po.t += 1
                aue_update_memory!(po, tk, cfg)
                aue_maintain!(po, tk, cfg)
                (po.h[oq, 1], po.h[oq, 2]) = (po.h[oq, 2], po.h[oq, 1])
                a_oth = aue_decide(po, tk, cfg)
                a_oth != a_orig && (other_diff += 1)
            end
        end
        a = step_aue_action!(st, tk, cfg)
        step_env_feedback!(st, a, tf, cfg)
    end
    return (unperturbed_max_diff=ud, pre_harvest_balance_max_diff=bal, n_forage_eligible=n_fg,
            forage_flip_rate=(n_fg == 0 ? NaN : n_fg_flip / n_fg), n_idle_checked=n_idle,
            idle_flip_count=n_idle_flip, other_scale_immediate_diff=other_diff)
end

# ---------------------------------------------------------------- 最小 JSONL 4 ファイル I/O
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
        fids[i] > fids[i-1] || error("frame_id not strictly increasing at line $i")
    end
end

function write_frames_jsonl(path::AbstractString, frames::Vector{NTuple{8,Int32}};
                            channel_id::String="ubm_xtiny_eeg_multidim", license_taint::String="cc_by_nc_4_0")
    open(path, "w") do io
        for (i, f) in enumerate(frames)
            println(io, json_obj(("schema_version" => SCHEMA_VERSION, "frame_id" => i, "t_sec" => Float64(i),
                                  "channel_id" => channel_id, "direction" => "in", "tokens" => Int.(collect(f)),
                                  "license_taint" => license_taint)))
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
        r["direction"] == "in" || error("direction must be in")
        tk = r["tokens"]; length(tk) == K_DIM || error("tokens length != $K_DIM")
        push!(fr, ntuple(i -> Int32(tk[i]), K_DIM))
    end
    return fr, fids, rows
end

function write_eval_truth_jsonl(path::AbstractString, truth::Vector{TruthFrame})
    open(path, "w") do io
        for tf in truth
            println(io, json_obj(("frame_id" => tf.frame_id, "t_sec" => Float64(tf.frame_id),
                                  "y_true" => tf.y_true, "query_scale" => tf.query_scale,
                                  "is_noisy_tv" => tf.is_noisy_tv, "source_mode" => tf.source_mode)))
        end
    end
end

function write_emissions_jsonl(path::AbstractString, r::RunResult; license_taint::String="cc_by_nc_4_0")
    open(path, "w") do io
        for t in 1:length(r.actions)
            a = r.actions[t]
            ev = [Int(a == k) for k in 1:4]
            println(io, json_obj(("schema_version" => SCHEMA_VERSION, "frame_id" => t, "direction" => "out",
                                  "actuator_id" => "aue_choice4", "action_id" => a, "emission_vec" => ev,
                                  "energy" => r.E_traj[t], "alive" => r.alive_traj[t],
                                  "license_taint" => license_taint, "phenomenal_claim" => "not_certified")))
        end
    end
end

function read_emissions_jsonl(path::AbstractString; expected_taint::String="cc_by_nc_4_0")
    rows = _read_jsonl(path)
    _check_monotone(Int[r["frame_id"] for r in rows])
    for r in rows
        r["direction"] == "out" || error("direction must be out")
        r["license_taint"] == expected_taint || error("license_taint mismatch")
        r["phenomenal_claim"] == "not_certified" || error("phenomenal_claim must be not_certified")
    end
    return rows
end

end # module
