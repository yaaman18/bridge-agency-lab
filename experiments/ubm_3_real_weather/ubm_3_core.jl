# UBM-3 厳密 Int64 遅延海岸生態物理＋3 尺度代謝記憶コア＋全対照・較正器・診断
# 設計正本: discussion/notes/D-UBM-3-REAL-WEATHER-ECOSYSTEM.md (r1.0 §1.2〜§3.3)
# 純計算＋ローカルキャッシュ JSON 読込のみ（外部通信・ソケット・外部コマンドを一切持たない）。乱数は自前 SplitMix64 のみ。
# phenomenal_claim = not_certified 固定。
module UBM3Core

using SHA, Dates, Statistics, LinearAlgebra

const PHENOMENAL_CLAIM = "not_certified"
const SCHEMA_VERSION = "ubm-3/1"
const CACHE_SCHEMA = "ubm-3/cache-1"
const LICENSE = "CC-BY-4.0"
const LICENSE_URL = "https://creativecommons.org/licenses/by/4.0/"
const ATTRIBUTION = "Open-Meteo (ERA5 / national weather services)"
const ROUNDING_RULE = "floor(x*scale+0.5)"
const DEFAULT_CACHE_ROOT = "/Users/yamaguchimitsuyuki/.cache/ubm_3_weather"

# ---------------------------------------------------------------- 固定定数（§2、較正不可）
const TOTAL_E = Int64(200_000)
const E_BODY0 = Int64(2400)
const R_CAP = Int64(1200)
const R_CYCLE = Int64(20)
const C_BASE_REST = Int64(10)
const C_FORAGE = Int64(22)
const C_NOISE = Int64(28)
const COMMIT_DELAY = 2
const SHIFTS = (2, 4, 6)
const ALPHA_CURIOSITY = 4
const N_EVAL = 1500
const GRID = Int64[-8, -4, -2, -1, 0, 1, 2, 4, 8]
const U_ALIVE_MULT = Int64(1_000_000)

const WARMUP = 72
const WIN = 720
const NCITY = 3
const NWIN = 12
const CITY_KEYS = ["miami_beach", "tokyo", "reykjavik"]
const CITY_NAMES = ["Miami Beach, FL", "Tokyo, JP", "Reykjavik, IS"]
const CITY_TZ = ["America/New_York", "Asia/Tokyo", "Atlantic/Reykjavik"]
const SPLIT_HOURS = Dict("dev2023" => 8832, "eval2024" => 8784, "live" => 744)
const SPLIT_START = Dict("dev2023" => "2022-12-29T00:00", "eval2024" => "2024-01-01T00:00")
const SPLIT_END = Dict("dev2023" => "2023-12-31T23:00", "eval2024" => "2024-12-31T23:00")
const DEV_SEED0 = 882614001
const EVAL_SEED0 = 882614101
const DEMO_SEED = 882614299
const SYNTH_SEED = 0x5542_4d33_5359_4e54  # 合成気象（単体試験・デモ用、実気象ではない）

const ACT_DEAD = Int8(0)
const REST = Int8(1)
const SUN = Int8(2)
const WET = Int8(3)
const PROBE = Int8(4)
const ACT_NAMES = ("DEAD", "REST_SHELTER", "FORAGE_SUN", "FORAGE_WET", "PROBE_NOISE")
act_name(a::Integer) = ACT_NAMES[Int(a) + 1]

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

# ---------------------------------------------------------------- §2.1 正規化・§2.3 ストレス
@inline nT(T::Int64) = clamp(fld((T - 200) * 256, 250), -256, 256)
@inline nRH(RH::Int64) = clamp(fld((RH - 50) * 256, 50), -256, 256)
@inline nP(P::Int64) = clamp(fld(P * 256, 50), 0, 256)
@inline nPr(Pr::Int64) = clamp(fld((Pr - 10130) * 256, 200), -256, 256)
@inline nRad(R::Int64) = clamp(fld(R * 256, 800), 0, 256)

@inline rain_stress(P::Int64) = P >= 50 ? Int64(60) : (P >= 15 ? Int64(35) : Int64(0))
@inline heat_stress_sun(T::Int64, RH::Int64, Rad::Int64) =
    (T >= 290 && RH >= 65 && Rad >= 350) ? Int64(35) : ((T >= 270 && Rad >= 500) ? Int64(15) : Int64(0))
@inline heat_stress_wet(T::Int64, RH::Int64) = (T >= 310 && RH >= 75) ? Int64(15) : Int64(0)
@inline cold_stress(T::Int64) = T <= 0 ? Int64(15) : Int64(0)
@inline cost_sun(T, RH, P, Rad) = C_FORAGE + rain_stress(P) + heat_stress_sun(T, RH, Rad) + cold_stress(T)
@inline cost_wet(T, RH, P) = C_FORAGE + rain_stress(P) + heat_stress_wet(T, RH) + cold_stress(T)
@inline harvest_amount(R::Int64) = R > 0 ? max(Int64(1), R >> 4) : Int64(0)
@inline mcost_of(sum_abs::Int64) = (sum_abs + 1023) >> 10

@inline function transfer(src::Int64, dst::Int64, amt::Int64)
    a = min(src, max(Int64(0), amt))
    return (src - a, dst + a, a)
end

# ---------------------------------------------------------------- 気象系列
"1 都市の連続 1h 量子化系列（UTC）。"
struct CitySeries
    key::String
    start_utc::DateTime
    T::Vector{Int64}
    RH::Vector{Int64}
    Prec::Vector{Int64}
    Pres::Vector{Int64}
    Rad::Vector{Int64}
    wcode::Vector{Int64}
end
Base.length(c::CitySeries) = length(c.T)

"分割（dev2023 / eval2024 / live / synthetic）の 3 都市系列。year_start_index は窓 1 の t=1 の添字（助走 72h の直後）。"
struct SplitData
    split::String
    data_kind::String          # ARCHIVE / LIVE / SYNTHETIC / MOCK
    cities::Vector{CitySeries}
    nwin::Int
    n_main::Int
    seed0::Int
    meta::Vector{Dict{String,Any}}
    cache_sha::Vector{String}
end

"窓 1 個分の生の整数列（助走 72h＋本走 n_main）。"
struct RawSeg
    T::Vector{Int64}
    RH::Vector{Int64}
    Prec::Vector{Int64}
    Pres::Vector{Int64}
    Rad::Vector{Int64}
    wcode::Vector{Int64}
    start_utc::DateTime
end
Base.length(s::RawSeg) = length(s.T)
copyseg(s::RawSeg) = RawSeg(copy(s.T), copy(s.RH), copy(s.Prec), copy(s.Pres), copy(s.Rad), copy(s.wcode), s.start_utc)

"窓 w の切出し（助走込み）。範囲外参照は oob に数え、値 0 で埋める（呼び手が oob==0 を表明する）。"
function extract_seg(c::CitySeries, w::Int, n_main::Int, oob::Ref{Int})::RawSeg
    N = WARMUP + n_main
    i0 = (w - 1) * WIN   # 添字 i0+1 .. i0+N
    vs = [zeros(Int64, N) for _ in 1:6]
    src = (c.T, c.RH, c.Prec, c.Pres, c.Rad, c.wcode)
    for k in 1:N
        i = i0 + k
        if i < 1 || i > length(c)
            oob[] += 1
            continue
        end
        for v in 1:6
            vs[v][k] = src[v][i]
        end
    end
    return RawSeg(vs[1], vs[2], vs[3], vs[4], vs[5], vs[6], c.start_utc + Hour(i0))
end

window_seed(sd::SplitData, c::Int, w::Int) = UInt64(sd.seed0 + (c - 1) * sd.nwin + (w - 1))

# ---------------------------------------------------------------- 対照の感覚入力の置換（§3.1）
date_adj(w::Int) = isodd(w) ? w + 1 : w - 1
date_half(w::Int) = mod1(w + 6, NWIN)
city_shift1(c::Int) = (2, 3, 1)[c]     # Miami<-Tokyo, Tokyo<-Reykjavik, Reykjavik<-Miami
city_shift2(c::Int) = (3, 1, 2)[c]     # Miami<-Reykjavik, Tokyo<-Miami, Reykjavik<-Tokyo

function obs_source(map::Symbol, c::Int, w::Int)::Tuple{Int,Int}
    map === :self && return (c, w)
    map === :date_adj && return (c, date_adj(w))
    map === :date_half && return (c, date_half(w))
    map === :city1 && return (city_shift1(c), w)
    map === :city2 && return (city_shift2(c), w)
    error("unknown obs map $map")
end

# ---------------------------------------------------------------- 窓の前計算（環境は env、感覚は obs、いずれも因果的）
struct WindowData
    n_main::Int
    N::Int
    env::RawSeg
    xP::Vector{Int64}
    xRad::Vector{Int64}
    Pmid::Vector{Int64}
    Pslow::Vector{Int64}
    Radmid::Vector{Int64}
    Dryslow::Vector{Int64}
    csun::Vector{Int64}
    cwet::Vector{Int64}
    ox::Matrix{Int64}      # 5×N 正規化感覚（T,RH,P,Pr,Rad）
    hk::Matrix{Int64}      # 15×N EMA 更新後の h（行 (s-1)*5+c）
    noise::Vector{Int64}   # n_main
    pred_err::Vector{Int64}
    seed::UInt64
    noisy::Bool
end

function build_window(env::RawSeg, obs::RawSeg, seed::UInt64, noisy::Bool)::WindowData
    N = length(env)
    length(obs) == N || error("env/obs length mismatch")
    n_main = N - WARMUP
    xP = [nP(env.Prec[k]) for k in 1:N]
    xRad = [nRad(env.Rad[k]) for k in 1:N]
    Pmid = zeros(Int64, N); Pslow = zeros(Int64, N); Radmid = zeros(Int64, N); Dry = zeros(Int64, N)
    # 過去 72h リングバッファ（現歩投入前＝k-72..k-1、未充填スロットは 0）
    @inbounds for k in 1:N
        s1 = Int64(0); s2 = Int64(0); s3 = Int64(0)
        for j in (k - 24):(k - 6)
            j >= 1 && (s1 += xP[j])
        end
        for j in (k - 72):(k - 25)
            j >= 1 && (s2 += xP[j])
        end
        for j in (k - 24):(k - 1)
            j >= 1 && (s3 += xRad[j])
        end
        Pmid[k] = fld(s1, 19); Pslow[k] = fld(s2, 48); Radmid[k] = fld(s3, 24); Dry[k] = 256 - Pslow[k]
    end
    csun = [cost_sun(env.T[k], env.RH[k], env.Prec[k], env.Rad[k]) for k in 1:N]
    cwet = [cost_wet(env.T[k], env.RH[k], env.Prec[k]) for k in 1:N]
    ox = zeros(Int64, 5, N)
    hk = zeros(Int64, 15, N)
    h = zeros(Int64, 15)
    @inbounds for k in 1:N
        ox[1, k] = nT(obs.T[k]); ox[2, k] = nRH(obs.RH[k]); ox[3, k] = nP(obs.Prec[k])
        ox[4, k] = nPr(obs.Pres[k]); ox[5, k] = nRad(obs.Rad[k])
        for s in 1:3, c in 1:5
            i = (s - 1) * 5 + c
            h[i] = clamp(h[i] + fld(ox[c, k] - h[i], 1 << SHIFTS[s]), -256, 256)
            hk[i, k] = h[i]
        end
    end
    noise = zeros(Int64, n_main); perr = zeros(Int64, n_main)
    rng = SplitMix64(seed)
    ema = Int64(0)
    for t in 1:n_main
        nz = noisy ? Int64(next!(rng) >> 54) : Int64(0)
        noise[t] = nz
        perr[t] = abs(nz - ema)
        ema += fld(nz - ema, 4)
    end
    return WindowData(n_main, N, env, xP, xRad, Pmid, Pslow, Radmid, Dry, csun, cwet, ox, hk, noise, perr, seed, noisy)
end

# ---------------------------------------------------------------- 群の仕様
struct GroupSpec
    feat::Symbol       # :intact / :memreset / :lag1 / :none
    mask::Int          # 切除尺度（0 なし、1 fast、2 mid、3 slow）
    cost::Symbol       # :own / :equal / :zero
    policy::Symbol     # :linear / :fixed / :oracle
    fixed::Int8
    alpha::Int
    obs_map::Symbol
    noisy::Bool
    wkey::Symbol       # :intact / :lag1 / :memreset / :none
end

const GROUP_ORDER = [
    "INTACT", "MEM_RESET", "BEST_LAG1_LINEAR", "BEST_LAG1_LINEAR_FREE",
    "ALWAYS_SUN", "ALWAYS_WET", "ALWAYS_REST",
    "YOKED_DATE_ADJ", "YOKED_DATE_HALF", "YOKED_CITY_SHIFT1", "YOKED_CITY_SHIFT2",
    "NO_FAST_EQUAL", "NO_MID_EQUAL", "NO_SLOW_EQUAL", "NO_FAST_SAVED", "NO_MID_SAVED", "NO_SLOW_SAVED",
    "CURIOSITY_EXT", "ORACLE",
]
const GROUPS = Dict{String,GroupSpec}(
    "INTACT" => GroupSpec(:intact, 0, :own, :linear, REST, 0, :self, false, :intact),
    "MEM_RESET" => GroupSpec(:memreset, 0, :own, :linear, REST, 0, :self, false, :memreset),
    "BEST_LAG1_LINEAR" => GroupSpec(:lag1, 0, :own, :linear, REST, 0, :self, false, :lag1),
    "BEST_LAG1_LINEAR_FREE" => GroupSpec(:lag1, 0, :zero, :linear, REST, 0, :self, false, :lag1),
    "ALWAYS_SUN" => GroupSpec(:none, 0, :zero, :fixed, SUN, 0, :self, false, :none),
    "ALWAYS_WET" => GroupSpec(:none, 0, :zero, :fixed, WET, 0, :self, false, :none),
    "ALWAYS_REST" => GroupSpec(:none, 0, :zero, :fixed, REST, 0, :self, false, :none),
    "YOKED_DATE_ADJ" => GroupSpec(:intact, 0, :own, :linear, REST, 0, :date_adj, false, :intact),
    "YOKED_DATE_HALF" => GroupSpec(:intact, 0, :own, :linear, REST, 0, :date_half, false, :intact),
    "YOKED_CITY_SHIFT1" => GroupSpec(:intact, 0, :own, :linear, REST, 0, :city1, false, :intact),
    "YOKED_CITY_SHIFT2" => GroupSpec(:intact, 0, :own, :linear, REST, 0, :city2, false, :intact),
    "NO_FAST_EQUAL" => GroupSpec(:intact, 1, :equal, :linear, REST, 0, :self, false, :intact),
    "NO_MID_EQUAL" => GroupSpec(:intact, 2, :equal, :linear, REST, 0, :self, false, :intact),
    "NO_SLOW_EQUAL" => GroupSpec(:intact, 3, :equal, :linear, REST, 0, :self, false, :intact),
    "NO_FAST_SAVED" => GroupSpec(:intact, 1, :own, :linear, REST, 0, :self, false, :intact),
    "NO_MID_SAVED" => GroupSpec(:intact, 2, :own, :linear, REST, 0, :self, false, :intact),
    "NO_SLOW_SAVED" => GroupSpec(:intact, 3, :own, :linear, REST, 0, :self, false, :intact),
    "CURIOSITY_EXT" => GroupSpec(:intact, 0, :own, :linear, REST, ALPHA_CURIOSITY, :self, true, :intact),
    "ORACLE" => GroupSpec(:none, 0, :zero, :oracle, REST, 0, :self, false, :none),
)
const PRIMARY_CONTROLS = ["MEM_RESET", "BEST_LAG1_LINEAR", "ALWAYS_SUN", "ALWAYS_WET",
                          "YOKED_DATE_ADJ", "YOKED_CITY_SHIFT1", "YOKED_CITY_SHIFT2"]
const NON_ORACLE = filter(g -> g != "ORACLE", GROUP_ORDER)
feat_dim(feat::Symbol) = feat === :intact ? 11 : feat === :lag1 ? 11 : feat === :memreset ? 6 : 0

# ---------------------------------------------------------------- 方策入力（特徴行列と記憶維持費）
struct PolicyIn
    D::Int
    F::Matrix{Int64}       # D × n_main
    mcost::Vector{Int64}   # n_main
end

@inline hget(wd::WindowData, s::Int, c::Int, k::Int, mask::Int) = s == mask ? Int64(0) : wd.hk[(s - 1) * 5 + c, k]

function policy_inputs(wd::WindowData, gs::GroupSpec)::PolicyIn
    n = wd.n_main
    D = feat_dim(gs.feat)
    F = zeros(Int64, D, n)
    mc = zeros(Int64, n)
    m = gs.mask
    @inbounds for t in 1:n
        k = t + WARMUP
        if gs.feat === :intact
            F[1, t] = hget(wd, 1, 1, k, m); F[2, t] = hget(wd, 1, 2, k, m); F[3, t] = hget(wd, 1, 3, k, m)
            F[4, t] = clamp(hget(wd, 1, 4, k, m) - hget(wd, 2, 4, k, m), -256, 256)
            F[5, t] = hget(wd, 1, 5, k, m)
            F[6, t] = clamp(hget(wd, 2, 3, k, m) - hget(wd, 1, 3, k, m), -256, 256)
            F[7, t] = hget(wd, 2, 5, k, m); F[8, t] = hget(wd, 3, 3, k, m); F[9, t] = hget(wd, 3, 5, k, m)
            F[10, t] = hget(wd, 3, 1, k, m); F[11, t] = 256
            sa_own = Int64(0); sa_full = Int64(0)
            for s in 1:3, c in 1:5
                v = abs(wd.hk[(s - 1) * 5 + c, k])
                sa_full += v
                s != m && (sa_own += v)
            end
            mc[t] = gs.cost === :own ? mcost_of(sa_own) : gs.cost === :equal ? mcost_of(sa_full) : Int64(0)
        elseif gs.feat === :lag1
            sa = Int64(0)
            for c in 1:5
                F[c, t] = wd.ox[c, k]
                F[5 + c, t] = clamp(wd.ox[c, k] - wd.ox[c, k - 1], -256, 256)
                sa += abs(wd.ox[c, k - 1])
            end
            F[11, t] = 256
            mc[t] = gs.cost === :own ? mcost_of(sa) : Int64(0)
        elseif gs.feat === :memreset
            for c in 1:5
                F[c, t] = wd.ox[c, k]
            end
            F[6, t] = 256
            mc[t] = Int64(0)   # h ≡ 0
        end
    end
    return PolicyIn(D, F, mc)
end

# ---------------------------------------------------------------- カラム状態と毎歩の移送
mutable struct ColState
    E_res::Int64
    R_sun::Int64
    R_wet::Int64
    E_body::Int64
    E_waste::Int64
    alive::Bool
    alive_steps::Int
    t::Int
    q1::Int8
    q2::Int8
    cons_err_max::Int64
    neg_pool::Int
    probe_count::Int
    mcost_min::Int64
    mcost_max::Int64
    mcost_zero_steps::Int
    rec::Bool
    act::Vector{Int8}
    dec::Vector{Int8}
    cost::Vector{Int64}
    harv::Vector{Int64}
    mc::Vector{Int64}
    pools::Matrix{Int64}   # 5 × n_main（E_res, R_sun, R_wet, E_body, E_waste）
    alive_hist::Vector{Bool}
    death_t::Int
end

function ColState(n_main::Int; rec::Bool=true)
    m = rec ? n_main : 0
    return ColState(0, 0, 0, 0, 0, true, 0, 0, REST, REST, 0, 0, 0, typemax(Int64), typemin(Int64), 0, rec,
                    zeros(Int8, m), zeros(Int8, m), zeros(Int64, m), zeros(Int64, m), zeros(Int64, m),
                    zeros(Int64, 5, m), falses(m), 0)
end

@inline function check_pools!(st::ColState)
    s = st.E_res + st.R_sun + st.R_wet + st.E_body + st.E_waste
    err = abs(s - TOTAL_E)
    err > st.cons_err_max && (st.cons_err_max = err)
    if st.E_res < 0 || st.R_sun < 0 || st.R_wet < 0 || st.E_body < 0 || st.E_waste < 0
        st.neg_pool += 1
    end
    return err
end

"§2.3 手順 1〜2（環境内ニッチ再生・減衰。E_env 内移送のみ）。"
@inline function env_step!(st::ColState, wd::WindowData, k::Int)
    @inbounds begin
        Pm = wd.Pmid[k]; Ps = wd.Pslow[k]; Rm = wd.Radmid[k]; Ds = wd.Dryslow[k]
        in_wet = min((Pm * 3 + Ps * 2) >> 4, R_CAP - st.R_wet)
        st.E_res, st.R_wet, _ = transfer(st.E_res, st.R_wet, in_wet)
        evap = 12 + (wd.xRad[k] >> 4) + (Ds >> 5)
        st.R_wet, st.E_res, _ = transfer(st.R_wet, st.E_res, evap)
        in_sun = min((Rm * 3 + Ds * 2) >> 4, R_CAP - st.R_sun)
        st.E_res, st.R_sun, _ = transfer(st.E_res, st.R_sun, in_sun)
        wash = 10 + (wd.xP[k] >> 2) + (Pm >> 4)
        st.R_sun, st.E_res, _ = transfer(st.R_sun, st.E_res, wash)
    end
    return nothing
end

"§2.2 助走初期化（u=-71..0：環境のみ。h は前計算 hk に含まれる）。"
function init_state!(st::ColState, wd::WindowData)
    st.E_body = E_BODY0; st.E_waste = 0; st.R_sun = 0; st.R_wet = 0; st.E_res = TOTAL_E - E_BODY0
    st.alive = true; st.alive_steps = 0; st.t = 0; st.q1 = REST; st.q2 = REST
    st.cons_err_max = 0; st.neg_pool = 0; st.probe_count = 0
    st.mcost_min = typemax(Int64); st.mcost_max = typemin(Int64); st.mcost_zero_steps = 0; st.death_t = 0
    if st.rec
        fill!(st.act, 0); fill!(st.dec, 0); fill!(st.cost, 0); fill!(st.harv, 0); fill!(st.mc, 0)
        fill!(st.pools, 0); fill!(st.alive_hist, false)
    end
    for k in 1:WARMUP
        env_step!(st, wd, k)
        check_pools!(st)
    end
    return st
end

@inline function decide(st::ColState, wd::WindowData, pin::PolicyIn, W::Vector{Int64}, gs::GroupSpec, t::Int)::Int8
    if gs.policy === :fixed
        return gs.fixed
    elseif gs.policy === :oracle
        # 理論上限参照（未来遮断の対象外）：実行時刻 t+2 の真の環境費用と現在の資源残量を見る
        t + 2 > wd.n_main && return REST
        k2 = t + 2 + WARMUP
        s_rest = -C_BASE_REST
        s_sun = harvest_amount(st.R_sun) - wd.csun[k2]
        s_wet = harvest_amount(st.R_wet) - wd.cwet[k2]
        a = REST; b = s_rest
        s_sun > b && (a = SUN; b = s_sun)
        s_wet > b && (a = WET; b = s_wet)
        return a
    end
    D = pin.D
    best_a = REST; best_s = typemin(Int64)
    @inbounds for a in 1:3
        s = Int64(0); base = (a - 1) * D
        for j in 1:D
            s += W[base + j] * pin.F[j, t]
        end
        if a == 1 || s > best_s
            best_s = s; best_a = Int8(a)
        end
    end
    ps = gs.alpha == 0 ? typemin(Int64) : Int64(gs.alpha) * wd.pred_err[t]
    ps > best_s && (best_a = PROBE)
    return best_a
end

"§2.3 本走 1 歩（t=1..n_main）。返り値は実行行動。"
function main_step!(st::ColState, wd::WindowData, pin::PolicyIn, W::Vector{Int64}, gs::GroupSpec, t::Int)::Int8
    k = t + WARMUP
    st.t = t
    env_step!(st, wd, k)                               # 手順 1〜2
    a_exec = ACT_DEAD; paid = Int64(0); got = Int64(0); mc = Int64(0)
    if st.alive
        # (a) EMA は前計算済み（hk / pin.F）。(b) 有償記憶維持費
        mc = pin.mcost[t]
        mc < st.mcost_min && (st.mcost_min = mc)
        mc > st.mcost_max && (st.mcost_max = mc)
        mc == 0 && (st.mcost_zero_steps += 1)
        st.E_body, st.E_waste, mc = transfer(st.E_body, st.E_waste, mc)
        if st.E_body == 0
            st.alive = false; st.death_t = t
        end
        # (c) 2 時間コミット済み行動の実行（生存中のみ）
        if st.alive
            a_exec = st.q1
            @inbounds if a_exec == REST
                st.E_body, st.E_waste, paid = transfer(st.E_body, st.E_waste, C_BASE_REST)
            elseif a_exec == SUN
                st.E_body, st.E_waste, paid = transfer(st.E_body, st.E_waste, wd.csun[k])
                if st.E_body > 0
                    st.R_sun, st.E_body, got = transfer(st.R_sun, st.E_body, harvest_amount(st.R_sun))
                end
            elseif a_exec == WET
                st.E_body, st.E_waste, paid = transfer(st.E_body, st.E_waste, wd.cwet[k])
                if st.E_body > 0
                    st.R_wet, st.E_body, got = transfer(st.R_wet, st.E_body, harvest_amount(st.R_wet))
                end
            elseif a_exec == PROBE
                st.E_body, st.E_waste, paid = transfer(st.E_body, st.E_waste, C_NOISE)
                st.probe_count += 1
            end
            # (d) 死活
            if st.E_body == 0
                st.alive = false; st.death_t = t
            else
                st.alive_steps = t
            end
        end
    end
    # (e) 廃熱還流（全歩）
    st.E_waste, st.E_res, _ = transfer(st.E_waste, st.E_res, R_CYCLE)
    # (f) 次行動決定（生存中のみ、t+2 へコミット）
    d = Int8(0)
    if st.alive
        d = decide(st, wd, pin, W, gs, t)
        st.q1 = st.q2; st.q2 = d
    end
    check_pools!(st)
    if st.rec
        @inbounds begin
            st.act[t] = a_exec; st.dec[t] = d; st.cost[t] = paid; st.harv[t] = got; st.mc[t] = mc
            st.pools[1, t] = st.E_res; st.pools[2, t] = st.R_sun; st.pools[3, t] = st.R_wet
            st.pools[4, t] = st.E_body; st.pools[5, t] = st.E_waste; st.alive_hist[t] = st.alive
        end
    end
    return a_exec
end

function run_window!(st::ColState, wd::WindowData, pin::PolicyIn, W::Vector{Int64}, gs::GroupSpec)
    init_state!(st, wd)
    for t in 1:wd.n_main
        main_step!(st, wd, pin, W, gs, t)
    end
    return st
end

U_score(st::ColState) = Int64(st.alive_steps) * U_ALIVE_MULT + st.E_body

"記録済み状態の決定論ダイジェスト（act/dec/cost/harv/mc/pools/alive）。"
function traj_digest(st::ColState)::String
    io = IOBuffer()
    write(io, st.act, st.dec, st.cost, st.harv, st.mc, vec(st.pools), UInt8.(st.alive_hist))
    write(io, Int64(st.alive_steps), st.E_body, st.cons_err_max, Int64(st.neg_pool))
    return bytes2hex(sha256(take!(io)))
end

# ---------------------------------------------------------------- 重み
struct WeightSet
    intact::Vector{Int64}
    lag1::Vector{Int64}
    memreset::Vector{Int64}
    label::String
end
zero_weights(label::String="UNCALIBRATED_ZERO") = WeightSet(zeros(Int64, 33), zeros(Int64, 33), zeros(Int64, 18), label)
function weights_for(ws::WeightSet, gs::GroupSpec)::Vector{Int64}
    gs.wkey === :intact && return ws.intact
    gs.wkey === :lag1 && return ws.lag1
    gs.wkey === :memreset && return ws.memreset
    return Int64[]
end

# ---------------------------------------------------------------- 窓集合の評価
struct WinRes
    city::Int
    win::Int
    alive::Int
    E_final::Int64
    probe::Int
    cons_err::Int64
    neg_pool::Int
    mcost_min::Int64
    mcost_max::Int64
    mcost_zero::Int
    digest::String
end

function segs_of(sd::SplitData)
    oob = Ref(0)
    segs = [[extract_seg(sd.cities[c], w, sd.n_main, oob) for w in 1:sd.nwin] for c in 1:NCITY]
    return segs, oob[]
end

function run_group(sd::SplitData, segs, gname::String, ws::WeightSet; noisy_override::Union{Nothing,Bool}=nothing,
                   rec::Bool=true)::Vector{WinRes}
    gs = GROUPS[gname]
    W = weights_for(ws, gs)
    noisy = noisy_override === nothing ? gs.noisy : noisy_override
    out = WinRes[]
    st = ColState(sd.n_main; rec=rec)
    for c in 1:NCITY, w in 1:sd.nwin
        oc, ow = sd.nwin == 1 && gs.obs_map in (:date_adj, :date_half) ? (c, w) : obs_source(gs.obs_map, c, w)
        wd = build_window(segs[c][w], segs[oc][ow], window_seed(sd, c, w), noisy)
        pin = policy_inputs(wd, gs)
        run_window!(st, wd, pin, W, gs)
        push!(out, WinRes(c, w, st.alive_steps, st.E_body, st.probe_count, st.cons_err_max, st.neg_pool,
                          st.mcost_min, st.mcost_max, st.mcost_zero_steps, rec ? traj_digest(st) : ""))
    end
    return out
end

evaluate_all(sd::SplitData, segs, ws::WeightSet; groups=GROUP_ORDER) =
    Dict(g => run_group(sd, segs, g, ws) for g in groups)

# ---------------------------------------------------------------- §2.4 同予算決定論座標降下
mutable struct CalibResult
    w::Vector{Int64}
    J::Tuple{Int64,Int64}
    eval_count::Int
    sweeps::Int
    converged::Bool
    updates::Int
end

"較正用の前計算（窓 36 個の WindowData と PolicyIn）。kind は :intact / :lag1 / :memreset。"
function calib_inputs(sd::SplitData, segs, kind::Symbol)
    gname = kind === :intact ? "INTACT" : kind === :lag1 ? "BEST_LAG1_LINEAR" : "MEM_RESET"
    gs = GROUPS[gname]
    wds = WindowData[]; pins = PolicyIn[]
    for c in 1:NCITY, w in 1:sd.nwin
        wd = build_window(segs[c][w], segs[c][w], window_seed(sd, c, w), gs.noisy)
        push!(wds, wd); push!(pins, policy_inputs(wd, gs))
    end
    return gs, wds, pins
end

function eval_J(W::Vector{Int64}, gs::GroupSpec, wds::Vector{WindowData}, pins::Vector{PolicyIn}, st::ColState)
    sa = Int64(0); se = Int64(0)
    @inbounds for i in eachindex(wds)
        run_window!(st, wds[i], pins[i], W, gs)
        sa += st.alive_steps; se += st.E_body
    end
    return (sa, se)
end

"J の辞書式比較（sum_alive 厳密優先、同値時のみ sum_E_body_final）。"
J_better(a::Tuple{Int64,Int64}, b::Tuple{Int64,Int64}) = a[1] > b[1] || (a[1] == b[1] && a[2] > b[2])

function calibrate_weights(gs::GroupSpec, wds::Vector{WindowData}, pins::Vector{PolicyIn}; budget::Int=N_EVAL)::CalibResult
    D = 3 * pins[1].D
    w = zeros(Int64, D)
    st = ColState(wds[1].n_main; rec=false)
    J_best = eval_J(w, gs, wds, pins, st)
    cnt = 1                                    # 初期重み w=0 を第 1 回として算入
    sweeps = 0; updates_total = 0
    budget_hit = cnt >= budget
    converged = false
    while !budget_hit
        sweeps += 1
        upd = 0
        for i in 1:D
            cur = w[i]
            cand_v = cur; cand_J = J_best; have = false
            for v in GRID
                v == cur && continue
                if cnt >= budget
                    budget_hit = true
                    break
                end
                w[i] = v
                J = eval_J(w, gs, wds, pins, st)
                cnt += 1
                if J_better(J, J_best)
                    if !have || J_better(J, cand_J) ||
                       (J == cand_J && (abs(v) < abs(cand_v) || (abs(v) == abs(cand_v) && v < cand_v)))
                        cand_v = v; cand_J = J; have = true
                    end
                end
            end
            if have
                w[i] = cand_v; J_best = cand_J; upd += 1
            else
                w[i] = cur
            end
            budget_hit && break
        end
        updates_total += upd
        if !budget_hit && upd == 0
            converged = true
            break
        end
    end
    return CalibResult(w, J_best, cnt, sweeps, converged, updates_total)
end

function calibrate_kind(sd::SplitData, segs, kind::Symbol; budget::Int=N_EVAL)
    gs, wds, pins = calib_inputs(sd, segs, kind)
    return calibrate_weights(gs, wds, pins; budget=budget)
end

# ---------------------------------------------------------------- §3.2 PRE_DIAG
function intact_feat_row!(X::Matrix{Float64}, r::Int, wd::WindowData, t::Int)
    k = t + WARMUP
    h(s, c) = wd.hk[(s - 1) * 5 + c, k]
    v = (h(1, 1), h(1, 2), h(1, 3), clamp(h(1, 4) - h(2, 4), -256, 256), h(1, 5),
         clamp(h(2, 3) - h(1, 3), -256, 256), h(2, 5), h(3, 3), h(3, 5), h(3, 1), 256)
    for j in 1:11
        X[r, j] = v[j] / 256
    end
end
function lag1_feat_row!(X::Matrix{Float64}, r::Int, wd::WindowData, t::Int)
    k = t + WARMUP
    for c in 1:5
        X[r, c] = wd.ox[c, k] / 256
        X[r, 5 + c] = clamp(wd.ox[c, k] - wd.ox[c, k - 1], -256, 256) / 256
    end
    X[r, 11] = 1.0
end

function ridge_acc(Xtr, ytr, Xte, yte, λ)
    w = (Xtr' * Xtr + λ * I) \ (Xtr' * ytr)
    pred = (Xte * w) .> 0
    return mean(pred .== (yte .> 0))
end

"PRE_DIAG（ALWAYS_REST 下の純気象駆動 R_sun/R_wet、ラベル R_sun(t+2) > R_wet(t+2)、t ∈ 1..n_main-2）。"
function prediag(sd::SplitData, segs; λ::Float64=10.0, minority::Float64=0.05)
    gs = GROUPS["ALWAYS_REST"]
    nb = zeros(Int, 64); np = zeros(Int, 64)
    nt = sd.n_main - 2
    ntr = count(isodd, 1:sd.nwin) * NCITY * nt; nte = count(iseven, 1:sd.nwin) * NCITY * nt
    Xi_tr = zeros(ntr, 11); Xl_tr = zeros(ntr, 11); y_tr = zeros(ntr)
    Xi_te = zeros(nte, 11); Xl_te = zeros(nte, 11); y_te = zeros(nte)
    itr = 0; ite = 0
    st = ColState(sd.n_main; rec=true)
    n_pos = 0; n_tot = 0
    for c in 1:NCITY, w in 1:sd.nwin
        wd = build_window(segs[c][w], segs[c][w], window_seed(sd, c, w), false)
        pin = policy_inputs(wd, gs)
        run_window!(st, wd, pin, Int64[], gs)
        for t in 1:nt
            y = st.pools[2, t + 2] > st.pools[3, t + 2]
            k = t + WARMUP
            b = 0
            for cc in 1:5
                wd.ox[cc, k] > 0 && (b |= 1 << (cc - 1))
            end
            (wd.ox[3, k] - wd.ox[3, k - 1]) > 0 && (b |= 1 << 5)
            nb[b + 1] += 1; y && (np[b + 1] += 1)
            n_tot += 1; y && (n_pos += 1)
            if isodd(w)
                itr += 1; intact_feat_row!(Xi_tr, itr, wd, t); lag1_feat_row!(Xl_tr, itr, wd, t); y_tr[itr] = y ? 1.0 : -1.0
            else
                ite += 1; intact_feat_row!(Xi_te, ite, wd, t); lag1_feat_row!(Xl_te, ite, wd, t); y_te[ite] = y ? 1.0 : -1.0
            end
        end
    end
    aliased(b) = nb[b] > 0 && min(np[b], nb[b] - np[b]) / nb[b] >= minority
    covered = sum((nb[b] for b in 1:64 if aliased(b)); init=0)
    coverage = covered / n_tot
    acc_i = ridge_acc(Xi_tr, y_tr, Xi_te, y_te, λ)
    acc_l = ridge_acc(Xl_tr, y_tr, Xl_te, y_te, λ)
    return (coverage=coverage, acc_intact=acc_i, acc_lag1=acc_l, gap=acc_i - acc_l,
            pos_rate=n_pos / n_tot, n=n_tot, aliased_bins=count(aliased, 1:64))
end

# ---------------------------------------------------------------- 関門 W1〜W3（W4 は走査器側）
function delta_stats(a::Vector{WinRes}, b::Vector{WinRes}; idx=eachindex(a))
    dU = [U_alive(a[i]) - U_alive(b[i]) for i in idx]
    wins = count(>(0), dU)
    dal = [a[i].alive - b[i].alive for i in idx]
    both = [i for i in idx if a[i].alive == WIN && b[i].alive == WIN]
    dEb = isempty(both) ? 0.0 : mean(Float64(a[i].E_final - b[i].E_final) for i in both)
    return (wins=wins, n=length(collect(idx)), median_dU=median(Float64.(dU)), mean_dalive=mean(Float64.(dal)),
            n_both_alive=length(both), mean_dE_both=dEb)
end
U_alive(r::WinRes) = Int64(r.alive) * U_ALIVE_MULT + r.E_final

function collapse_ok(ds; min_wins::Int, min_dal::Float64, min_dE::Float64)
    return ds.wins >= min_wins &&
           (ds.mean_dalive >= min_dal || (ds.mean_dalive >= 0.0 && ds.n_both_alive >= 1 && ds.mean_dE_both >= min_dE))
end

"W1（保存則・負残高・範囲外参照・バッチ一致）。未来遮断は future_block_test で別に数える。"
function gate_w1(res::Dict, res2::Dict, oob::Int)
    cons = maximum(maximum(r.cons_err for r in v) for v in values(res))
    neg = sum(sum(r.neg_pool for r in v) for v in values(res))
    diff = 0
    for (g, v) in res
        v2 = res2[g]
        for i in eachindex(v)
            (v[i].digest != v2[i].digest || v[i].alive != v2[i].alive || v[i].E_final != v2[i].E_final) && (diff += 1)
        end
    end
    return (pass=cons == 0 && neg == 0 && diff == 0 && oob == 0, cons_err_max=cons, neg_pool=neg, batch_diff=diff, oob=oob)
end

function gate_w2(res::Dict, pred)
    g = pred["gates"]["w2"]
    rows = []
    ok = true
    miami = 1:NWIN
    for ctl in PRIMARY_CONTROLS
        dm = delta_stats(res["INTACT"], res[ctl]; idx=miami)
        da = delta_stats(res["INTACT"], res[ctl])
        pass_c = dm.wins >= g["miami_min_wins"] && dm.median_dU >= g["median_delta_u_min"] &&
                 da.wins >= g["all_cities_min_wins"] && da.median_dU >= g["median_delta_u_min"]
        ok &= pass_c
        push!(rows, (control=ctl, miami=dm, all=da, pass=pass_c))
    end
    half = delta_stats(res["INTACT"], res["YOKED_DATE_HALF"])
    abl = []
    for nm in ("NO_FAST", "NO_MID", "NO_SLOW")
        de = delta_stats(res["INTACT"], res[nm * "_EQUAL"])
        dsv = delta_stats(res["INTACT"], res[nm * "_SAVED"])
        p = de.mean_dalive >= g["ablation_min_delta_alive"] ||
            (de.mean_dalive >= 0.0 && de.n_both_alive >= g["ablation_min_both_alive_windows"] &&
             de.mean_dE_both >= g["ablation_min_delta_ebody_both_alive"])
        ok &= p
        push!(abl, (scale=nm, equal=de, saved=dsv, pass=p))
    end
    return (pass=ok, rows=rows, ablation=abl, date_half=half)
end

function gate_w3_core(res::Dict, res_noisy_intact::Vector{WinRes}, pred)
    g = pred["gates"]["w3"]
    dc = delta_stats(res["INTACT"], res["CURIOSITY_EXT"])
    cur_ok = collapse_ok(dc; min_wins=Int(g["curiosity_min_wins"]), min_dal=Float64(g["curiosity_min_delta_alive"]),
                         min_dE=Float64(g["curiosity_min_delta_ebody_both_alive"]))
    probe = sum(r.probe for r in res["INTACT"])
    nd = count(i -> res["INTACT"][i].digest != res_noisy_intact[i].digest, eachindex(res["INTACT"]))
    return (pass=cur_ok && probe == 0 && nd == 0, curiosity=dc, curiosity_ok=cur_ok, intact_probe=probe, noisy_diff=nd)
end

"未来遮断試験：t_split 以降の env・obs を極端値へ改変し t < t_split の全記録が一致するかを数える。"
function alter_future(s::RawSeg, t_split::Int)::RawSeg
    s2 = copyseg(s)
    for k in (t_split + WARMUP):length(s2)
        s2.T[k] = 500; s2.RH[k] = 100; s2.Prec[k] = 999; s2.Pres[k] = 9000; s2.Rad[k] = 1200; s2.wcode[k] = 99
    end
    return s2
end

function prefix_equal(a::ColState, b::ColState, t_split::Int)
    r = 1:(t_split - 1)
    return a.act[r] == b.act[r] && a.dec[r] == b.dec[r] && a.cost[r] == b.cost[r] && a.harv[r] == b.harv[r] &&
           a.mc[r] == b.mc[r] && a.pools[:, r] == b.pools[:, r] && a.alive_hist[r] == b.alive_hist[r]
end

function future_block_test(sd::SplitData, segs, ws::WeightSet; groups=GROUP_ORDER, splits=(120, 360, 600),
                           cells=[(c, w) for c in 1:NCITY for w in 1:sd.nwin])
    diffs = Dict{String,Int}(g => 0 for g in groups)
    for g in groups
        gs = GROUPS[g]; W = weights_for(ws, gs)
        for (c, w) in cells
            oc, ow = obs_source(gs.obs_map, c, w)
            seed = window_seed(sd, c, w)
            wd0 = build_window(segs[c][w], segs[oc][ow], seed, gs.noisy)
            st0 = run_window!(ColState(sd.n_main), wd0, policy_inputs(wd0, gs), W, gs)
            for ts in splits
                ts < sd.n_main || continue
                wd1 = build_window(alter_future(segs[c][w], ts), alter_future(segs[oc][ow], ts), seed, gs.noisy)
                pin1 = policy_inputs(wd1, gs)
                pin0 = policy_inputs(wd0, gs)
                st1 = run_window!(ColState(sd.n_main), wd1, pin1, W, gs)
                same = prefix_equal(st0, st1, ts) && pin0.F[:, 1:ts-1] == pin1.F[:, 1:ts-1]
                same || (diffs[g] += 1)
            end
        end
    end
    return diffs
end

# ---------------------------------------------------------------- 標準ライブラリのみの JSON（読込・書出し）
mutable struct _JP
    b::Vector{UInt8}
    i::Int
end
@inline _ws!(p::_JP) = (while p.i <= length(p.b) && p.b[p.i] in (0x20, 0x09, 0x0a, 0x0d); p.i += 1; end)
function _expect!(p::_JP, c::UInt8)
    (p.i <= length(p.b) && p.b[p.i] == c) || error("JSON: expected '$(Char(c))' at $(p.i)")
    p.i += 1
end
function _lit!(p::_JP, s::String)
    n = ncodeunits(s)
    (p.i + n - 1 <= length(p.b) && view(p.b, p.i:p.i+n-1) == codeunits(s)) || error("JSON: bad literal at $(p.i)")
    p.i += n
end
function _hex4(p::_JP)
    p.i + 3 <= length(p.b) || error("JSON: short \\u")
    v = parse(UInt16, String(p.b[p.i:p.i+3]); base=16)
    p.i += 4
    return v
end
function _str!(p::_JP)::String
    _expect!(p, UInt8('"'))
    io = IOBuffer()
    while true
        p.i <= length(p.b) || error("JSON: unterminated string")
        c = p.b[p.i]
        if c == UInt8('"')
            p.i += 1
            break
        elseif c == UInt8('\\')
            p.i += 1
            e = p.b[p.i]; p.i += 1
            if e == UInt8('n'); write(io, '\n')
            elseif e == UInt8('t'); write(io, '\t')
            elseif e == UInt8('r'); write(io, '\r')
            elseif e == UInt8('b'); write(io, '\b')
            elseif e == UInt8('f'); write(io, '\f')
            elseif e == UInt8('/'); write(io, '/')
            elseif e == UInt8('\\'); write(io, '\\')
            elseif e == UInt8('"'); write(io, '"')
            elseif e == UInt8('u')
                u = _hex4(p)
                if 0xd800 <= u <= 0xdbff
                    (p.b[p.i] == UInt8('\\') && p.b[p.i+1] == UInt8('u')) || error("JSON: lone surrogate")
                    p.i += 2
                    lo = _hex4(p)
                    write(io, Char(0x10000 + ((UInt32(u) - 0xd800) << 10) + (UInt32(lo) - 0xdc00)))
                else
                    write(io, Char(u))
                end
            else
                error("JSON: bad escape")
            end
        else
            c < 0x20 && error("JSON: control char in string")
            write(io, c); p.i += 1
        end
    end
    return String(take!(io))
end
function _num!(p::_JP)
    j = p.i
    isf = false
    while p.i <= length(p.b)
        c = p.b[p.i]
        if UInt8('0') <= c <= UInt8('9') || c == UInt8('-') || c == UInt8('+')
            p.i += 1
        elseif c == UInt8('.') || c == UInt8('e') || c == UInt8('E')
            isf = true; p.i += 1
        else
            break
        end
    end
    p.i > j || error("JSON: bad value at $j")
    s = String(p.b[j:p.i-1])
    return isf ? parse(Float64, s) : parse(Int64, s)
end
function _val!(p::_JP)
    _ws!(p)
    p.i <= length(p.b) || error("JSON: unexpected end")
    c = p.b[p.i]
    if c == UInt8('{')
        p.i += 1; d = Dict{String,Any}(); _ws!(p)
        if p.b[p.i] == UInt8('}'); p.i += 1; return d; end
        while true
            _ws!(p); k = _str!(p); _ws!(p); _expect!(p, UInt8(':'))
            haskey(d, k) && error("JSON: duplicate key $k")
            d[k] = _val!(p); _ws!(p)
            if p.b[p.i] == UInt8(','); p.i += 1
            elseif p.b[p.i] == UInt8('}'); p.i += 1; return d
            else error("JSON: bad object") end
        end
    elseif c == UInt8('[')
        p.i += 1; v = Any[]; _ws!(p)
        if p.b[p.i] == UInt8(']'); p.i += 1; return v; end
        while true
            push!(v, _val!(p)); _ws!(p)
            if p.b[p.i] == UInt8(','); p.i += 1
            elseif p.b[p.i] == UInt8(']'); p.i += 1; return v
            else error("JSON: bad array") end
        end
    elseif c == UInt8('"')
        return _str!(p)
    elseif c == UInt8('t'); _lit!(p, "true"); return true
    elseif c == UInt8('f'); _lit!(p, "false"); return false
    elseif c == UInt8('n'); _lit!(p, "null"); return nothing
    elseif c == UInt8('N'); _lit!(p, "NaN"); return NaN
    else
        return _num!(p)
    end
end
function parse_json(s::Union{AbstractString,Vector{UInt8}})
    p = _JP(s isa Vector{UInt8} ? s : Vector{UInt8}(codeunits(s)), 1)
    v = _val!(p); _ws!(p)
    p.i > length(p.b) || error("JSON: trailing data")
    return v
end

"既に JSON 化済みの断片。"
struct Raw
    s::String
end
json_str(s::AbstractString) = "\"" * replace(String(s), "\\" => "\\\\", "\"" => "\\\"", "\n" => "\\n", "\r" => "\\r", "\t" => "\\t") * "\""
json_val(x::Bool) = x ? "true" : "false"
json_val(x::Integer) = string(x)
json_val(x::AbstractFloat) = isfinite(x) ? string(Float64(x)) : "null"
json_val(x::AbstractString) = json_str(x)
json_val(x::Symbol) = json_str(String(x))
json_val(x::Union{Tuple,AbstractVector}) = "[" * join((json_val(v) for v in x), ",") * "]"
json_val(::Nothing) = "null"
json_val(x::Raw) = x.s
json_obj(pairs) = "{" * join((json_str(k) * ":" * json_val(v) for (k, v) in pairs), ",") * "}"

# ---------------------------------------------------------------- キャッシュ読込（UTC 連続・欠測 0・再量子化一致・帰属を厳密検証）
const TIME_FMT = dateformat"yyyy-mm-ddTHH:MM"
const QUANT = (("T_d1", "temperature_2m", 10), ("RH", "relative_humidity_2m", 1), ("Prec_d1", "precipitation", 10),
               ("Pres_d1", "surface_pressure", 10), ("Rad", "shortwave_radiation", 1), ("weather_code", "weather_code", 1))
const EXPECTED_UNITS = Dict("time" => "iso8601", "temperature_2m" => "°C", "relative_humidity_2m" => "%",
                            "precipitation" => "mm", "surface_pressure" => "hPa", "shortwave_radiation" => "W/m²",
                            "weather_code" => "wmo code")

struct CacheError <: Exception
    msg::String
end
Base.showerror(io::IO, e::CacheError) = print(io, "CacheError: ", e.msg)
cfail(msg) = throw(CacheError(msg))

function requantize(v, scale::Int)::Int64
    (v === nothing || v isa Bool || !(v isa Real)) && cfail("missing or non-numeric value $(repr(v))")
    f = Float64(v)
    isfinite(f) || cfail("non-finite value")
    return floor(Int64, f * Float64(scale) + 0.5)
end

sha_hex_file(path::AbstractString) = bytes2hex(open(sha256, path))

"1 都市のキャッシュを読み、すべての検証を通ったときだけ (CitySeries, meta, sha) を返す。"
function load_city_cache(dir::AbstractString, split::String, ci::Int; allow_mock::Bool=false)
    key = CITY_KEYS[ci]
    jpath = joinpath(dir, key * ".json"); spath = jpath * ".sha256"; rpath = joinpath(dir, key * ".raw.json")
    (isfile(jpath) && isfile(spath) && isfile(rpath)) || cfail("cache files missing for $split/$key")
    jbytes = read(jpath)
    side = strip(read(spath, String))
    bytes2hex(sha256(jbytes)) == side || cfail("sidecar sha256 mismatch for $split/$key")
    doc = parse_json(jbytes)
    meta = doc["meta"]; q = doc["quantized"]
    meta["schema"] == CACHE_SCHEMA || cfail("schema mismatch")
    meta["split"] == split || cfail("split mismatch")
    meta["city_key"] == key || cfail("city mismatch")
    meta["license"] == LICENSE || cfail("license field mismatch")
    meta["license_url"] == LICENSE_URL || cfail("license_url mismatch")
    meta["attribution"] == ATTRIBUTION || cfail("attribution mismatch")
    meta["rounding_rule"] == ROUNDING_RULE || cfail("rounding_rule mismatch")
    meta["phenomenal_claim"] == PHENOMENAL_CLAIM || cfail("phenomenal_claim mismatch")
    is_mock = meta["mock"] === true
    (is_mock && !allow_mock) && cfail("mock cache refused for $split/$key")
    rbytes = read(rpath)
    bytes2hex(sha256(rbytes)) == meta["raw_sha256"] || cfail("raw sha256 mismatch for $split/$key")
    raw = parse_json(rbytes)
    raw["utc_offset_seconds"] == 0 || cfail("utc_offset_seconds != 0")
    for (k, u) in EXPECTED_UNITS
        get(raw["hourly_units"], k, nothing) == u || cfail("unit mismatch for $k")
        get(meta["units"], k, nothing) == u || cfail("meta unit mismatch for $k")
    end
    hourly = raw["hourly"]
    times = hourly["time"]
    n = length(times)
    exp_n = SPLIT_HOURS[split]
    n == exp_n || cfail("length $n != $exp_n")
    Int(meta["n_hours"]) == n || cfail("meta n_hours mismatch")
    t0 = DateTime(times[1], TIME_FMT)
    haskey(SPLIT_START, split) && (times[1] == SPLIT_START[split] || cfail("start mismatch"))
    haskey(SPLIT_END, split) && (times[end] == SPLIT_END[split] || cfail("end mismatch"))
    seen = Set{String}()
    for i in 1:n
        times[i] in seen && cfail("duplicate time $(times[i])")
        push!(seen, times[i])
        DateTime(times[i], TIME_FMT) == t0 + Hour(i - 1) || cfail("non-contiguous time at $i")
    end
    meta["start_utc"] == times[1] || cfail("meta start_utc mismatch")
    vecs = Vector{Vector{Int64}}()
    for (qn, var, sc) in QUANT
        Int(meta["scales"][qn]) == sc || cfail("scale mismatch for $qn")
        rv = hourly[var]; qv = q[qn]
        (length(rv) == n && length(qv) == n) || cfail("length mismatch for $var")
        out = Vector{Int64}(undef, n)
        for i in 1:n
            r = requantize(rv[i], sc)
            (qv[i] isa Int64 && qv[i] == r) || cfail("requantize mismatch $qn[$i]")
            out[i] = r
        end
        push!(vecs, out)
    end
    for i in 1:n
        (0 <= vecs[2][i] <= 100) || cfail("RH out of range")
        vecs[3][i] >= 0 || cfail("negative precipitation")
        vecs[5][i] >= 0 || cfail("negative radiation")
    end
    cs = CitySeries(key, t0, vecs[1], vecs[2], vecs[3], vecs[4], vecs[5], vecs[6])
    return cs, meta, side
end

"分割を読む。eval2024 は窓 1 助走のため dev2023 末尾 72h を連結（dev_sd を渡す）。"
function load_split(cache_root::AbstractString, split::String; allow_mock::Bool=false,
                    dev_sd::Union{Nothing,SplitData}=nothing)::SplitData
    split in ("dev2023", "eval2024", "live") || cfail("unknown split $split")
    dir = joinpath(cache_root, split)
    cities = CitySeries[]; metas = Dict{String,Any}[]; shas = String[]
    for ci in 1:NCITY
        cs, meta, sha = load_city_cache(dir, split, ci; allow_mock=allow_mock)
        push!(cities, cs); push!(metas, meta); push!(shas, sha)
    end
    kinds = unique(m["mock"] === true ? "MOCK" : String(m["data_kind"]) for m in metas)
    length(kinds) == 1 || cfail("mixed data kinds")
    if split == "dev2023"
        return SplitData(split, kinds[1], cities, NWIN, WIN, DEV_SEED0, metas, shas)
    elseif split == "eval2024"
        dev_sd === nothing && cfail("eval2024 requires dev2023 tail (dev_sd)")
        dev_sd.split == "dev2023" || cfail("dev_sd must be dev2023")
        joined = CitySeries[]
        for ci in 1:NCITY
            d = dev_sd.cities[ci]; e = cities[ci]
            nd = length(d)
            d.start_utc + Hour(nd) == e.start_utc || cfail("dev tail not contiguous with eval start")
            r = (nd - WARMUP + 1):nd
            push!(joined, CitySeries(e.key, e.start_utc - Hour(WARMUP), vcat(d.T[r], e.T), vcat(d.RH[r], e.RH),
                                     vcat(d.Prec[r], e.Prec), vcat(d.Pres[r], e.Pres), vcat(d.Rad[r], e.Rad),
                                     vcat(d.wcode[r], e.wcode)))
        end
        return SplitData(split, kinds[1], joined, NWIN, WIN, EVAL_SEED0, metas, shas)
    else
        return SplitData(split, kinds[1], cities, 1, length(cities[1]) - WARMUP, DEMO_SEED, metas, shas)
    end
end

"合成気象（単体試験・オフラインデモ用。実気象ではない）。dev2023 と同じ形（8832h、窓 12）。"
function synthetic_split(; hours::Int=8832, seed::UInt64=SYNTH_SEED)::SplitData
    cities = CitySeries[]
    t0 = DateTime(2022, 12, 29)
    for ci in 1:NCITY
        rng = SplitMix64(seed + UInt64(ci) * 0x1000)
        T = zeros(Int64, hours); RH = similar(T); P = similar(T); Pr = similar(T); Rd = similar(T); wc = similar(T)
        base = (260, 160, 40)[ci]; amp = (30, 90, 60)[ci]; rp = (12, 10, 16)[ci]
        pres = Int64(10130); rain = 0; dry = 0
        for i in 1:hours
            u() = Int64(next!(rng) >> 54)       # 0..1023
            day = (i - 1) ÷ 24; hr = (i - 1) % 24
            season = floor(Int64, amp * sin(2π * (day - 110) / 365))
            diur = floor(Int64, 40 * sin(2π * (hr - 9) / 24))
            if rain > 0
                rain -= 1
            elseif u() < rp
                rain = 2 + Int(u() % 14)
            end
            T[i] = base + season + diur + (u() % 21) - 10
            RH[i] = clamp(60 + (rain > 0 ? 28 : 0) - diur ÷ 4 + Int64(u() % 11) - 5, 0, 100)
            P[i] = rain > 0 ? Int64(u() % 70) : 0
            pres += Int64(u() % 9) - 4 - (rain > 0 ? 3 : -1) + fld(10130 - pres, 50)
            Pr[i] = pres
            sun = max(0.0, sin(2π * (hr - 6) / 24))
            Rd[i] = floor(Int64, 850 * sun * (rain > 0 ? 0.3 : 1.0))
            wc[i] = rain > 0 ? 61 : (sun > 0.2 ? 0 : 1)
        end
        push!(cities, CitySeries(CITY_KEYS[ci], t0, T, RH, P, Pr, Rd, wc))
    end
    metas = [Dict{String,Any}("data_kind" => "SYNTHETIC", "license" => "n/a (synthetic)", "fetched_at_utc" => "",
                              "observed_until_utc" => "") for _ in 1:NCITY]
    return SplitData("synthetic", "SYNTHETIC", cities, NWIN, WIN, DEMO_SEED, metas, fill("synthetic", NCITY))
end

# ---------------------------------------------------------------- 重み JSON
function weights_json(ws::WeightSet, extra::Vector{Pair{String,Any}}=Pair{String,Any}[])::String
    pairs = Pair{String,Any}["schema" => "ubm-3/weights-1", "phenomenal_claim" => PHENOMENAL_CLAIM,
                             "label" => ws.label, "intact" => ws.intact, "lag1" => ws.lag1, "memreset" => ws.memreset]
    append!(pairs, extra)
    return json_obj(pairs)
end
function load_weights(path::AbstractString)::Tuple{WeightSet,String}
    b = read(path)
    d = parse_json(b)
    d["schema"] == "ubm-3/weights-1" || error("weights schema mismatch")
    v(x, n) = (length(x) == n && all(e -> e isa Int64 && e in GRID, x)) ? Int64.(x) : error("bad weight vector")
    ws = WeightSet(v(d["intact"], 33), v(d["lag1"], 33), v(d["memreset"], 18), String(d["label"]))
    return ws, bytes2hex(sha256(b))
end

end # module
