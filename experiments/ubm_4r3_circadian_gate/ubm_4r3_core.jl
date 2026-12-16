# UBM-4r3（レベル 1 最終改訂：REAL-L1-FINAL）コア: RealSensorFrame・厳密 Int64 記憶コア＋概日共鳴コーム・閉形式リッジ・2 層評価
# 設計正本: discussion/notes/D-UBM-4r3-CIRCADIAN-GATE.md (r1.0 §0〜§2)、定数と関門は ubm_4r3_predictions.toml（読むだけ）
# r2（experiments/ubm_4r2_circadian_l1/ubm_4r2_core.jl）からの差分: 本群 INTACT を 17 特徴（r2 CIRCADIAN_ONLY と同じ列、保持 53）に、
# 推論時のみの非負チャネル暗期ゼロゲート（C[Rad, p_Δ] == 0 => ŷ_Rad = 0、NONNEG_ZERO_GATE_TARGETS）を INTACT・YOKED・FULL_37_GATED と
# 副対照 BEST_LAGK_DIURNAL_FIR_GATED（同位相生ラグ 2 本がともに 0）にだけ付ける。訓練標本・リッジ解・公式 mcost 式・層 2 の式は変えない
# （NO_DARK_GATE が r2 CIRCADIAN_ONLY を厳密再現）。主要対照 PERSISTENCE・DIURNAL_PERSIST・MEM_RESET・BEST_LAG1_LINEAR はゲートなし。
# 仮想要素ゼロ（架空の資源プール・架空ダメージ表・仮想ノイズ経路を持たない）。採点者は現実の未来値そのもの。
# 乱数を使わない（合成気象は SplitMix64 の決定論列で、単体試験とオフラインデモ専用、実気象ではない）。
# 外部通信・外部コマンドを一切持たない。phenomenal_claim = not_certified 固定。
module UBM4r3Core

using SHA, Dates, Statistics, LinearAlgebra

const PHENOMENAL_CLAIM = "not_certified"
const SCHEMA_VERSION = "ubm-4r3/1"
const CACHE_SCHEMA = "ubm-3/cache-1"   # キャッシュは UBM-3 と共有（同一形式・読取専用）
const LICENSE = "CC-BY-4.0"
const LICENSE_URL = "https://creativecommons.org/licenses/by/4.0/"
const ATTRIBUTION = "Open-Meteo (ERA5 / national weather services)"
const ROUNDING_RULE = "floor(x*scale+0.5)"
const DEFAULT_CACHE_ROOT = "/Users/yamaguchimitsuyuki/.cache/ubm_3_weather"
const ARCHIVE_DATA_TYPE = "ERA5 Reanalysis"
const LIVE_DATA_TYPE = "Live Operational Model"
const SYNTH_DATA_TYPE = "SYNTHETIC (not real weather)"

# ---------------------------------------------------------------- 固定定数（§2・§3、較正不可）
const TOTAL_E = Int64(200_000)
const E_BODY0 = Int64(2400)
const R_CYCLE = Int64(20)
const C_BASE = Int64(20)
const R_MAX_0 = Int64(40)
const SHIFTS = (2, 4, 6)
const CASC_SHIFT = 2
const FIR_LAGS = (1, 3, 6, 12, 24)
const CIRC_PERIOD = 24
const CIRC_SHIFT = 1                    # sh_circ = 1（半減期厳密 1.0 日、関門の対象）
const CIRC_SHIFT_SENS_REF = 2           # 関門外の感度参考のみ
const DIURNAL_FIR_EXTRA_LAGS = (18, 22, 48)
const RING72 = 72                       # T・Rad の正規化値の過去 72h リング（FIR 48h ラグと SYM 保持費の計上用）
const RIDGE_LAMBDA = 100.0
const Q_SHIFT = 10
const Q_SCALE = Int64(1024)
const W_CLAMP = Int64(1_000_000)
const U_ALIVE_MULT = Int64(1_000_000)
const GRID_R_NUM = (85, 100, 115)
const GRID_S_NUM = (85, 100, 115)
const CENTER = (2, 2)                   # 格子の中心 (r_num, s_num) = (100, 100) の添字
const INTERCEPT = Int64(256)

const WARMUP = 72
const WIN = 720
const TAIL = 24
const NCITY = 3
const NWIN = 12
const HORIZONS = (2, 6, 24)
const VAR_NAMES = ("T_d1", "Rad", "Pres_d1", "Prec_d1")   # 1:2 が主ターゲット、3:4 は副評価
const NTGT = 12
tidx(v::Int, hi::Int) = (v - 1) * 3 + hi
const CITY_KEYS = ["miami_beach", "tokyo", "reykjavik"]
const CITY_NAMES = ["Miami Beach, FL", "Tokyo, JP", "Reykjavik, IS"]
const CITY_TZ = ["America/New_York", "Asia/Tokyo", "Atlantic/Reykjavik"]
const SPLIT_HOURS = Dict("dev2023" => 8832, "eval2024" => 8784, "live" => 744)
const SPLIT_START = Dict("dev2023" => "2022-12-29T00:00", "eval2024" => "2024-01-01T00:00")
const SPLIT_END = Dict("dev2023" => "2023-12-31T23:00", "eval2024" => "2024-12-31T23:00")
const DEV_SEED0 = 882617001
const EVAL_SEED0 = 882617101
const DEMO_SEED = 882617299
const SYNTH_SEED = UInt64(882617299)   # 合成気象（単体試験・デモ用、実気象ではない）

# ---------------------------------------------------------------- SplitMix64（合成気象専用）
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

"分割の 3 都市系列。窓 w の助走先頭は添字 (w-1)*WIN+1、本走 t=1 は (w-1)*WIN+WARMUP+1。"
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
data_type_label(sd::SplitData) = sd.split == "live" ? LIVE_DATA_TYPE :
                                 sd.split == "synthetic" ? SYNTH_DATA_TYPE : ARCHIVE_DATA_TYPE

"窓 1 個分の生の整数列（助走 72h＋本走 n_main＋採点余白 24h）。"
struct RawSeg
    T::Vector{Int64}
    RH::Vector{Int64}
    Prec::Vector{Int64}
    Pres::Vector{Int64}
    Rad::Vector{Int64}
    start_utc::DateTime
end
Base.length(s::RawSeg) = length(s.T)
copyseg(s::RawSeg) = RawSeg(copy(s.T), copy(s.RH), copy(s.Prec), copy(s.Pres), copy(s.Rad), s.start_utc)
"ターゲット変数 v（1=T_d1, 2=Rad, 3=Pres_d1, 4=Prec_d1）の列。"
@inline segvar(s::RawSeg, v::Int) = v == 1 ? s.T : v == 2 ? s.Rad : v == 3 ? s.Pres : s.Prec
main_start_index(w::Int) = (w - 1) * WIN + WARMUP + 1

"窓 w の切出し（助走・本走・余白込み）。範囲外参照は oob に数え値 0 で埋める（呼び手が oob==0 を表明）。"
function extract_seg(c::CitySeries, w::Int, n_main::Int, oob::Ref{Int})::RawSeg
    N = WARMUP + n_main + TAIL
    i0 = (w - 1) * WIN
    vs = [zeros(Int64, N) for _ in 1:5]
    src = (c.T, c.RH, c.Prec, c.Pres, c.Rad)
    for k in 1:N
        i = i0 + k
        if i < 1 || i > length(c)
            oob[] += 1
            continue
        end
        for v in 1:5
            vs[v][k] = src[v][i]
        end
    end
    return RawSeg(vs[1], vs[2], vs[3], vs[4], vs[5], c.start_utc + Hour(i0))
end

"全窓の切出し。segs[c][w]。"
function segs_of(sd::SplitData)
    oob = Ref(0)
    segs = [[extract_seg(sd.cities[c], w, sd.n_main, oob) for w in 1:sd.nwin] for c in 1:NCITY]
    return segs, oob[]
end

# ---------------------------------------------------------------- §2.1 RealSensorFrame（疎結合ポート契約）
struct RealSensorFrame
    values::Vector{Int64}      # 予測器へ渡すのはこの配列のみ（5 要素）
    units::Vector{String}
    scales::Vector{Int64}
    missing_mask::Vector{Bool}
    dt_sec::Int64
    available_at_utc::String   # 監査・UI 専用（予測器へ非供給）
end
const FRAME_UNITS = ["0.1 degC", "%", "0.1 mm/h", "0.1 hPa", "W/m2"]
const FRAME_SCALES = Int64[10, 1, 10, 10, 1]
# UBM-4r3: 下限 0 の非負チャネルの推論時暗期ゼロゲートの対象（VAR_NAMES の添字。2 = Rad、フレームの 5 番目の値）。
# 気温 T・気圧・降水は一切ゲートしない。ゲートは推論時のみで、訓練標本・リッジ解・記憶・記憶費に関与しない。
const NONNEG_ZERO_GATE_TARGETS = (2,)
const GATE_CIRC_COLS = (35, 36, 37)                  # fi の C[Rad, p_2]・C[Rad, p_6]・C[Rad, p_24]（Δ = 2, 6, 24）
const GATE_FIR_LAGS = ((22, 46), (18, 42), (0, 24))  # Δ ごとの直近 2 日同位相の Rad 生ラグ（24-Δ, 48-Δ）h、0 は現在値
const GATE_FIR_COLS = ((44, 45), (46, 47), (48, 49)) # fi の上記ラグの列（既存 99 保持リング内の参照、追加記憶 0）

function frame_at(s::RawSeg, k::Int)::RealSensorFrame
    return RealSensorFrame(Int64[s.T[k], s.RH[k], s.Prec[k], s.Pres[k], s.Rad[k]], FRAME_UNITS, FRAME_SCALES,
                           falses(5) |> collect, Int64(3600), Dates.format(s.start_utc + Hour(k - 1), "yyyy-mm-ddTHH:MM") * "Z")
end

# データ非依存の固定 Int64 正規化（床除算 fld 統一、§2.1）
@inline nT(T::Int64) = clamp(fld((T - 200) * 256, 250), -256, 256)
@inline nRH(RH::Int64) = clamp(fld((RH - 50) * 256, 50), -256, 256)
@inline nP(P::Int64) = clamp(fld(P * 256, 20), 0, 256)
@inline nPr(Pr::Int64) = clamp(fld((Pr - 10130) * 256, 200), -256, 256)
@inline nRad(R::Int64) = clamp(fld(R * 256, 800), 0, 256)
normalize_values(v::Vector{Int64}) = Int64[nT(v[1]), nRH(v[2]), nP(v[3]), nPr(v[4]), nRad(v[5])]

# ---------------------------------------------------------------- §2.2 記憶コア（IIR 25 保持・FIR 24h リング 120 保持）
mutable struct MemState
    init::Bool
    hf::Vector{Int64}
    hm::Vector{Int64}
    hs::Vector{Int64}
    hc::Vector{Int64}
    xprev::Vector{Int64}
    ring::Vector{Int64}    # 24 スロット × 5、スロット pos-1 が x(t-1)
    pos::Int
    # --- UBM-4r2 追加（r1 の 31 特徴の計算には一切関与しない）
    circ::Matrix{Int64}    # 2 × 24（行 1 = T、行 2 = Rad）、概日共鳴コーム
    sh_circ::Int
    step::Int              # 内部歩数 step_idx（1 始まり、外部時刻は見ない）
    circ_upd::Int          # 減衰更新の回数（step_idx >= 25）
    circ_odd::Int          # fld で切り捨てが起きた回数（差が奇数：真の半分より 0.5 量子下向き）
    circ_bias2::Int64      # Σ (2*C_new - (2*C_old + (x - C_old)))（半量子単位の下向きバイアス、クランプ込み）
    r72::Vector{Int64}     # 72 スロット × 2（T, Rad）、スロット pos72-1 が x(t-1)
    pos72::Int
end
MemState(; sh_circ::Int=CIRC_SHIFT) = MemState(false, zeros(Int64, 5), zeros(Int64, 5), zeros(Int64, 5), zeros(Int64, 5),
                      zeros(Int64, 5), zeros(Int64, 120), 1, zeros(Int64, 2, CIRC_PERIOD), sh_circ, 0, 0, 0, Int64(0),
                      zeros(Int64, 2 * RING72), 1)

"""1 歩分の特徴。fi = r1 INTACT 31 列（31 列目が切片）＋概日 6 列（32:37）＋[r3] T・Rad 生ラグ {18,22,48}h の 6 列（38:43）
＋[r3] FIR ゲート参照の Rad 生ラグ {22,46},{18,42},{0,24}h の 6 列（44:49、学習には使わない）、fl = r1 BEST_LAGK 31 列＋T・Rad 生ラグ
{18,22,48}h の 6 列（32:37）。sums は保持要素の |・| 和:
1 h_fast, 2 h_mid, 3 h_slow, 4 h_casc, 5 x(t-1), 6 ring(5×24), 7 概日 C(2×24), 8 T・Rad 過去 1..48h (96),
9 RH・Prec・Pres 過去 1..24h (72), 10 T・Rad 過去 1..24h (48), 11 T・Rad 過去 1..72h (144),
12 [r3] RH・Prec・Pres の x(t-1) (3)。"""
struct FeatRow
    fi::Vector{Int64}
    fl::Vector{Int64}
    sums::NTuple{12,Int64}
end

@inline _ema(h::Int64, x::Int64, sh::Int) = clamp(h + fld(x - h, Int64(1) << sh), Int64(-256), Int64(256))

"RealSensorFrame の values だけを受けて記憶を 1 歩進め、その歩の特徴を返す（初回は全記憶を x で初期化）。"
function mem_step!(ms::MemState, f::RealSensorFrame)::FeatRow
    any(f.missing_mask) && error("missing value in RealSensorFrame")
    x = normalize_values(f.values)
    if !ms.init
        for j in 1:5
            ms.hf[j] = x[j]; ms.hm[j] = x[j]; ms.hs[j] = x[j]; ms.hc[j] = x[j]; ms.xprev[j] = x[j]
        end
        for s in 0:23, j in 1:5
            ms.ring[s * 5 + j] = x[j]
        end
        ms.init = true
    end
    d1 = Int64[clamp(x[j] - ms.xprev[j], -256, 256) for j in 1:5]
    for j in 1:5
        ms.hf[j] = _ema(ms.hf[j], x[j], SHIFTS[1])
        ms.hm[j] = _ema(ms.hm[j], x[j], SHIFTS[2])
        ms.hs[j] = _ema(ms.hs[j], x[j], SHIFTS[3])
        ms.hc[j] = _ema(ms.hc[j], ms.hf[j], CASC_SHIFT)
    end
    lagv(L) = (s = mod1(ms.pos - L, 24) - 1; Int64[ms.ring[s * 5 + j] for j in 1:5])
    # T・Rad の 72h リング（初回は x で埋める、r1 の ring と同じ流儀）
    if ms.step == 0
        for s in 0:RING72-1
            ms.r72[2s + 1] = x[1]; ms.r72[2s + 2] = x[5]
        end
    end
    lag72(L, u) = ms.r72[2 * (mod1(ms.pos72 - L, RING72) - 1) + u]
    # 概日共鳴コーム: 先に更新し、更新後に未来同位相 3 スロットを読む
    ms.step += 1
    slot = mod(ms.step - 1, CIRC_PERIOD) + 1
    for (u, xv) in ((1, x[1]), (2, x[5]))
        if ms.step <= CIRC_PERIOD
            ms.circ[u, slot] = xv
        else
            old = ms.circ[u, slot]
            new = clamp(old + fld(xv - old, Int64(1) << ms.sh_circ), Int64(-256), Int64(256))
            ms.circ[u, slot] = new
            ms.circ_upd += 1
            isodd(xv - old) && (ms.circ_odd += 1)
            ms.sh_circ == 1 && (ms.circ_bias2 += 2new - (2old + (xv - old)))
        end
    end
    p2 = mod(slot - 1 + 2, CIRC_PERIOD) + 1; p6 = mod(slot - 1 + 6, CIRC_PERIOD) + 1; p24 = slot
    fc = Int64[ms.circ[1, p2], ms.circ[1, p6], ms.circ[1, p24], ms.circ[2, p2], ms.circ[2, p6], ms.circ[2, p24]]
    fd = Int64[lag72(18, 1), lag72(22, 1), lag72(48, 1), lag72(18, 2), lag72(22, 2), lag72(48, 2)]
    fl = vcat(x, lagv(1), lagv(3), lagv(6), lagv(12), lagv(24), INTERCEPT, fd)
    fg = Int64[(L == 0 ? x[5] : lag72(L, 2)) for pr in GATE_FIR_LAGS for L in pr]
    fi = vcat(x, d1, ms.hf, ms.hm, ms.hs, ms.hc, INTERCEPT, fc, fd, fg)
    sa(v) = sum(abs, v)
    r72sum(Lmax) = sum(abs(lag72(L, u)) for L in 1:Lmax for u in 1:2)
    oth = sum(abs(ms.ring[s * 5 + j]) for s in 0:23 for j in 2:4)
    sums = (sa(ms.hf), sa(ms.hm), sa(ms.hs), sa(ms.hc), sa(ms.xprev), sa(ms.ring), sa(ms.circ), r72sum(48), oth,
            r72sum(24), r72sum(72), sum(abs, ms.xprev[2:4]))
    s0 = (ms.pos - 1) * 5
    for j in 1:5
        ms.ring[s0 + j] = x[j]
        ms.xprev[j] = x[j]
    end
    ms.pos = ms.pos % 24 + 1
    ms.r72[2 * (ms.pos72 - 1) + 1] = x[1]; ms.r72[2 * (ms.pos72 - 1) + 2] = x[5]
    ms.pos72 = ms.pos72 % RING72 + 1
    return FeatRow(fi, fl, sums)
end
"概日コームの現在スロット（直近の mem_step! の slot、未開始は 0）。"
circ_slot(ms::MemState) = ms.step == 0 ? 0 : mod(ms.step - 1, CIRC_PERIOD) + 1

# モデルごとの特徴列（fi/fl の添字）と記憶維持費の対象（sums の添字）
# 切片（値 256）は常に最終列（ridge_fit の非罰則列）。:intact は r2 の :circ_only と同じ列・同じ順（PRE-R2-MATCH）。
# :full37 は r2 の :intact（37 列）、:lagkd17 は共通土台 10＋T・Rad 生ラグ {18,22,48}h 6＋切片（fi の 38:43）。
const MODEL_SRC = Dict(:intact => :fi, :full37 => :fi, :lagkd17 => :fi, :memreset => :fi, :lag1 => :fi, :lagk => :fl)
const MODEL_COLS = Dict(:intact => vcat(1:10, 32:37, 31),
                        :full37 => vcat(1:30, 32:37, 31),
                        :lagkd17 => vcat(1:10, 38:43, 31),
                        :memreset => vcat(1:5, 31),
                        :lag1 => vcat(1:10, 31),
                        :lagk => collect(1:31))
# 保持要素: intact 53 (5+48)、full37 73 (25+48)、lagkd17 99（T・Rad 過去 1..48h 96＋他 3 変数 1h 3）、
# SYM 専用: diurnal_sym 48（T・Rad 過去 24h）、mean3_sym 144（T・Rad 過去 72h）
const MODEL_MSUMS = Dict(:intact => (5, 7), :full37 => (1, 2, 3, 4, 5, 7), :lagkd17 => (8, 12), :memreset => (),
                         :lag1 => (5,), :lagk => (6,), :none => (),
                         :diurnal_sym => (10,), :mean3_sym => (11,))
const RIDGE_MODELS = (:intact, :memreset, :lag1, :lagk, :full37, :lagkd17)
@inline mcost_of(sum_abs::Int64) = (sum_abs + 1023) >> 10
model_mcost(m::Symbol, fr::FeatRow) = mcost_of(Int64(sum((fr.sums[i] for i in MODEL_MSUMS[m]); init=0)))
feat_vec(m::Symbol, fr::FeatRow) = MODEL_SRC[m] === :fl ? fr.fl : fr.fi
"保持要素数（公式 mcost 上限 = mcost_of(256 × 要素数) の検算用）。"
const MODEL_NHELD = Dict(:intact => 53, :full37 => 73, :lagkd17 => 99, :lagk => 120, :lag1 => 5,
                         :memreset => 0, :none => 0, :diurnal_sym => 48, :mean3_sym => 144)

# ---------------------------------------------------------------- 群の仕様
struct GroupSpec
    name::String
    pred::Symbol     # :ridge | :persist | :diurnal | :mean3 | :oracle_peek（陰性対照専用）
    model::Symbol    # リッジのモデル（:none は無較正）
    obs::Symbol      # :self | :date_adj | :city1 | :city2 | :past
    mzero::Bool      # true なら記憶維持費 0（FREE 版・無較正対照）
    gate::Symbol     # [r3] 推論時暗期ゼロゲート :none | :circ（C[Rad, p_Δ] == 0）| :fir（同位相生ラグ 2 本がともに 0）
end
GroupSpec(n, p, m, o, z) = GroupSpec(n, p, m, o, z, :none)
const GROUPS = Dict{String,GroupSpec}(
    "INTACT" => GroupSpec("INTACT", :ridge, :intact, :self, false, :circ),
    "PERSISTENCE" => GroupSpec("PERSISTENCE", :persist, :none, :self, true),
    "DIURNAL_PERSIST" => GroupSpec("DIURNAL_PERSIST", :diurnal, :none, :self, true),
    "MEM_RESET" => GroupSpec("MEM_RESET", :ridge, :memreset, :self, true),
    "BEST_LAG1_LINEAR" => GroupSpec("BEST_LAG1_LINEAR", :ridge, :lag1, :self, false),
    "BEST_LAG1_FREE" => GroupSpec("BEST_LAG1_FREE", :ridge, :lag1, :self, true),
    "YOKED_DATE_ADJ" => GroupSpec("YOKED_DATE_ADJ", :ridge, :intact, :date_adj, false, :circ),
    "BEST_LAGK_LINEAR" => GroupSpec("BEST_LAGK_LINEAR", :ridge, :lagk, :self, false),
    "BEST_LAGK_FREE" => GroupSpec("BEST_LAGK_FREE", :ridge, :lagk, :self, true),
    "YOKED_CITY_SHIFT1" => GroupSpec("YOKED_CITY_SHIFT1", :ridge, :intact, :city1, false, :circ),
    "YOKED_CITY_SHIFT2" => GroupSpec("YOKED_CITY_SHIFT2", :ridge, :intact, :city2, false, :circ),
    "YOKED_PAST" => GroupSpec("YOKED_PAST", :ridge, :intact, :past, false, :circ),
    "ORACLE_PEEK" => GroupSpec("ORACLE_PEEK", :oracle_peek, :none, :self, true),
    "NO_DARK_GATE" => GroupSpec("NO_DARK_GATE", :ridge, :intact, :self, false, :none),
    "FULL_37_GATED" => GroupSpec("FULL_37_GATED", :ridge, :full37, :self, false, :circ),
    "BEST_LAGK_DIURNAL_FIR" => GroupSpec("BEST_LAGK_DIURNAL_FIR", :ridge, :lagkd17, :self, false),
    "BEST_LAGK_DIURNAL_FREE" => GroupSpec("BEST_LAGK_DIURNAL_FREE", :ridge, :lagkd17, :self, true),
    "BEST_LAGK_DIURNAL_FIR_GATED" => GroupSpec("BEST_LAGK_DIURNAL_FIR_GATED", :ridge, :lagkd17, :self, false, :fir),
    "DIURNAL_MEAN3" => GroupSpec("DIURNAL_MEAN3", :mean3, :none, :self, true),
)
const GROUP_ORDER = ["INTACT", "PERSISTENCE", "DIURNAL_PERSIST", "MEM_RESET", "BEST_LAG1_LINEAR", "BEST_LAG1_FREE",
                     "YOKED_DATE_ADJ", "BEST_LAGK_LINEAR", "BEST_LAGK_FREE", "YOKED_CITY_SHIFT1", "YOKED_CITY_SHIFT2",
                     "NO_DARK_GATE", "FULL_37_GATED", "BEST_LAGK_DIURNAL_FIR", "BEST_LAGK_DIURNAL_FREE",
                     "BEST_LAGK_DIURNAL_FIR_GATED", "DIURNAL_MEAN3"]
const SUB_CONTROLS = ["NO_DARK_GATE", "BEST_LAGK_DIURNAL_FIR", "BEST_LAGK_DIURNAL_FIR_GATED", "DIURNAL_MEAN3", "FULL_37_GATED"]
const PRIMARY_CONTROLS = ["PERSISTENCE", "DIURNAL_PERSIST", "MEM_RESET", "BEST_LAG1_LINEAR", "YOKED_DATE_ADJ"]
const GATED_GROUPS = ["INTACT", "YOKED_DATE_ADJ", "YOKED_CITY_SHIFT1", "YOKED_CITY_SHIFT2", "YOKED_PAST", "FULL_37_GATED",
                      "BEST_LAGK_DIURNAL_FIR_GATED"]

"感覚入力の供与元 (都市, 窓)。SHIFT1: Miami<-Tokyo<-Reykjavik<-Miami、SHIFT2: Miami<-Reykjavik<-Tokyo<-Miami。"
function obs_source(map::Symbol, c::Int, w::Int, nwin::Int)::Tuple{Int,Int}
    map === :self && return (c, w)
    if map === :date_adj
        p = isodd(w) ? w + 1 : w - 1
        1 <= p <= nwin || throw(ArgumentError("YOKED_DATE_ADJ partner window out of range"))
        return (c, p)
    end
    map === :city1 && return (mod1(c + 1, NCITY), w)
    map === :city2 && return (mod1(c - 1, NCITY), w)
    if map === :past
        w >= 2 || throw(ArgumentError("YOKED_PAST needs a confirmed past window (w >= 2)"))
        return (c, w - 1)
    end
    throw(ArgumentError("unknown obs map"))
end

# ---------------------------------------------------------------- §3 閉形式リッジ（切片非罰則・元スケールへ戻して Int64 量子化）
struct ModelFit
    W::Matrix{Int64}        # p × 12
    mu::Matrix{Float64}     # p × 12（切片行は 0）
    sigma::Matrix{Float64}  # p × 12（切片行は 1）
    sat::Int
end
struct FitSet
    label::String
    models::Dict{Symbol,ModelFit}
    scale::Vector{Float64}      # 12: 訓練区間 PERSISTENCE の物理 MAE（整数単位）
    scale_int::Vector{Int64}
    e_med::Int64
    n_train::Vector{Int}        # Δ ごとの訓練標本数（3 都市合算）
    sat_total::Int
end

"切片列（最終列、値 256）を非標準化・非罰則とする閉形式リッジ。戻り値は (W_q, μ, σ, sat, w_raw)。"
function ridge_fit(X::Matrix{Float64}, y::Vector{Float64}; λ::Float64=RIDGE_LAMBDA)
    n, p = size(X)
    n >= 1 || error("ridge_fit: no samples")
    mu = zeros(p); sg = ones(p)
    for j in 1:p-1
        s = 0.0
        for i in 1:n; s += X[i, j]; end
        mu[j] = s / n
        v = 0.0
        for i in 1:n; d = X[i, j] - mu[j]; v += d * d; end
        v /= n
        sg[j] = v > 0 ? sqrt(v) : 1.0
    end
    Z = Matrix{Float64}(undef, n, p)
    for j in 1:p-1, i in 1:n
        Z[i, j] = (X[i, j] - mu[j]) / sg[j]
    end
    for i in 1:n; Z[i, p] = X[i, p]; end
    A = zeros(p, p); b = zeros(p)
    for i in 1:n
        yi = y[i]
        for a in 1:p
            za = Z[i, a]
            b[a] += za * yi
            for c in a:p
                A[a, c] += za * Z[i, c]
            end
        end
    end
    for a in 1:p, c in 1:a-1
        A[a, c] = A[c, a]
    end
    for j in 1:p-1
        A[j, j] += λ
    end
    β = try
        cholesky(Symmetric(A)) \ b
    catch
        A \ b
    end
    w = zeros(p)
    for j in 1:p-1
        w[j] = β[j] / sg[j]
    end
    w[p] = β[p] - sum((w[j] * mu[j] for j in 1:p-1); init=0.0) / Float64(X[1, p])
    Wq = zeros(Int64, p); sat = 0
    for j in 1:p
        z = w[j] * Float64(Q_SCALE)
        if !isfinite(z) || abs(z) > Float64(W_CLAMP)
            sat += 1
            Wq[j] = isfinite(z) ? (z > 0 ? W_CLAMP : -W_CLAMP) : Int64(0)
        else
            Wq[j] = clamp(round(Int64, z), -W_CLAMP, W_CLAMP)
        end
    end
    mu[p] = 0.0; sg[p] = 1.0
    return Wq, mu, sg, sat, w
end

@inline function qdot(W::Matrix{Int64}, j::Int, cols::Vector{Int}, f::Vector{Int64})::Int64
    s = Int64(0)
    @inbounds for (a, c) in enumerate(cols)
        s += W[a, j] * f[c]
    end
    return fld(s, Q_SCALE)
end

"""[r3] 推論時暗期ゼロゲートの発火（記憶の読み出しだけ、記憶・記憶費を変えない）。:circ は C[Rad, p_Δ] == 0、
:fir は Δ ごとの直近 2 日同位相の Rad 生ラグ 2 本がともに 0。"""
@inline gate_fires(g::Symbol, fr::FeatRow, hi::Int)::Bool =
    g === :circ ? fr.fi[GATE_CIRC_COLS[hi]] == 0 :
    g === :fir ? (fr.fi[GATE_FIR_COLS[hi][1]] == 0 && fr.fi[GATE_FIR_COLS[hi][2]] == 0) :
    g === :none ? false : throw(ArgumentError("unknown gate"))

"発報（6 主＋6 副ターゲットの整数予測）。obs の k は本走 t の局所添字 WARMUP+t。過去の値しか見ない（ORACLE_PEEK を除く）。"
function predict_at(gs::GroupSpec, fit::FitSet, fr::FeatRow, obs::RawSeg, k::Int)::Vector{Int64}
    out = zeros(Int64, NTGT)
    for v in 1:4, hi in 1:3
        Δ = HORIZONS[hi]; j = tidx(v, hi)
        y = if gs.pred === :persist
            segvar(obs, v)[k]
        elseif gs.pred === :diurnal
            segvar(obs, v)[k + Δ - 24]
        elseif gs.pred === :mean3
            sv = segvar(obs, v)
            fld(sv[k + Δ - 24] + sv[k + Δ - 48] + sv[k + Δ - 72] + 1, 3)
        elseif gs.pred === :oracle_peek
            segvar(obs, v)[k + Δ]
        else
            mf = fit.models[gs.model]
            v in NONNEG_ZERO_GATE_TARGETS && gate_fires(gs.gate, fr, hi) ? Int64(0) :
                qdot(mf.W, j, MODEL_COLS[gs.model], feat_vec(gs.model, fr))
        end
        out[j] = (v == 2 || v == 4) ? max(Int64(0), y) : y
    end
    return out
end
mcost_for(gs::GroupSpec, fr::FeatRow) = gs.mzero ? Int64(0) : model_mcost(gs.model, fr)
"W2-L2-SYM: 全群に保持要素数比例の同一 mcost 式（FREE 版・無較正対照も保持分を払う）。公式 mcost とは別集計。"
sym_model(gs::GroupSpec) = gs.pred === :diurnal ? :diurnal_sym : gs.pred === :mean3 ? :mean3_sym :
                           gs.pred === :ridge ? gs.model : :none
mcost_sym(gs::GroupSpec, fr::FeatRow) = model_mcost(sym_model(gs), fr)
"本走 t の発報が参照する観測添字のうち 1 未満のものの数（DIURNAL_PERSIST / DIURNAL_MEAN3 の範囲外参照の検算）。"
function oob_refs(gs::GroupSpec, k::Int)::Int
    lags = gs.pred === :diurnal ? (24,) : gs.pred === :mean3 ? (24, 48, 72) : ()
    return count(k + Δ - L < 1 for Δ in HORIZONS for L in lags)
end

"感覚列 obs の全歩の特徴（k = 1..WARMUP+n）。"
function window_feats(obs::RawSeg, n::Int; sh_circ::Int=CIRC_SHIFT)::Vector{FeatRow}
    ms = MemState(; sh_circ=sh_circ)
    return [mem_step!(ms, frame_at(obs, k)) for k in 1:WARMUP+n]
end

"一括の発報列 P (12 × n) と記憶維持費 mc (n)。"
function window_preds(gs::GroupSpec, fit::FitSet, obs::RawSeg, n::Int; feats::Union{Nothing,Vector{FeatRow}}=nothing,
                      sh_circ::Int=CIRC_SHIFT)
    fe = feats === nothing ? window_feats(obs, n; sh_circ=sh_circ) : feats
    P = zeros(Int64, NTGT, n); mc = zeros(Int64, n); ms = zeros(Int64, n)
    for t in 1:n
        k = WARMUP + t
        P[:, t] = predict_at(gs, fit, fe[k], obs, k)
        mc[t] = mcost_for(gs, fe[k])
        ms[t] = mcost_sym(gs, fe[k])
    end
    return P, mc, ms
end

# ---------------------------------------------------------------- [r3] 暗期ゲートの配線検査と診断
"""ゲート付き群 gg とゲートなし群 gu（同じモデル・同じ感覚列）の配線検査。other = Rad 以外の 9 ターゲットの差の件数（0 が正）、
rad_open = ゲート非発火時の Rad 予測差の件数（0 が正）、fire_nonzero = 発火時に gg の Rad 予測が 0 でない件数（0 が正）、
mc = 公式・SYM 記憶費の差の件数（0 が正）、fires = 発火件数、changed = 発火で予測が変わった件数。"""
function gate_wiring(gg::GroupSpec, gu::GroupSpec, fit::FitSet, segs, windows, n::Int; nwin::Int=NWIN,
                     fire_gate::Symbol=gg.gate)
    (gg.model == gu.model && gg.obs == gu.obs && gg.mzero == gu.mzero) || throw(ArgumentError("gate_wiring needs the same model"))
    other = 0; rad_open = 0; fire_nonzero = 0; mcd = 0; fires = 0; changed = 0; steps = 0
    for c in 1:NCITY, w in windows
        sc, sw = obs_source(gg.obs, c, w, nwin)
        obs = segs[sc][sw]
        fe = window_feats(obs, n)
        Pg, mcg, msg = window_preds(gg, fit, obs, n; feats=fe)
        Pu, mcu, msu = window_preds(gu, fit, obs, n; feats=fe)
        mcd += count(mcg .!= mcu) + count(msg .!= msu)
        for t in 1:n, v in 1:4, hi in 1:3
            j = tidx(v, hi)
            if !(v in NONNEG_ZERO_GATE_TARGETS)
                Pg[j, t] == Pu[j, t] || (other += 1)
                continue
            end
            steps += 1
            if gate_fires(fire_gate, fe[WARMUP + t], hi)   # fire_gate は負の対照用（既定は gg 自身のゲート）
                fires += 1
                Pg[j, t] == 0 || (fire_nonzero += 1)
                Pg[j, t] == Pu[j, t] || (changed += 1)
            else
                Pg[j, t] == Pu[j, t] || (rad_open += 1)
            end
        end
    end
    return (other=other, rad_open=rad_open, fire_nonzero=fire_nonzero, mc=mcd, fires=fires, changed=changed, steps=steps,
            pass=other == 0 && rad_open == 0 && fire_nonzero == 0 && mcd == 0)
end

"""ゲート診断（都市 × Δ、Rad のみ、自己の感覚列）。gg と gu は同じモデルのゲート付き・なし。単位は W/m²。
steps 全歩、fires 発火、leak_n/leak_sum 真値 0 かつ発火の件数と Σ|ŷ_ungated|（漏れ削減利得）、
fz_n/fz_loss 真値 > 0 かつ発火の件数と Σ(|0−y| − |ŷ_ungated−y|)（誤閉鎖損失）、net Σ(|ŷu−y| − |ŷg−y|)（正味改善）、
win_steps/win_fires は発報時刻の UTC 月が 12・1・2 の歩（冬）。flags は発火の Bool 列（都市 × Δ ごと、窓順に連結）。"""
function gate_diag(gg::GroupSpec, gu::GroupSpec, fit::FitSet, segs, windows, n::Int)
    z() = zeros(Int64, NCITY, 3)
    steps = z(); fires = z(); leak_n = z(); leak_sum = z(); fz_n = z(); fz_loss = z(); net = z(); win_steps = z(); win_fires = z()
    flags = [Bool[] for c in 1:NCITY, hi in 1:3]
    for c in 1:NCITY, w in windows
        obs = segs[c][w]
        fe = window_feats(obs, n)
        Pg, _, _ = window_preds(gg, fit, obs, n; feats=fe)
        Pu, _, _ = window_preds(gu, fit, obs, n; feats=fe)
        R = segvar(obs, 2)
        for t in 1:n
            mon = month(obs.start_utc + Hour(WARMUP + t - 1))
            winter = mon == 12 || mon <= 2
            for hi in 1:3
                j = tidx(2, hi); y = R[WARMUP + t + HORIZONS[hi]]
                f = gate_fires(gg.gate, fe[WARMUP + t], hi)
                push!(flags[c, hi], f)
                steps[c, hi] += 1; winter && (win_steps[c, hi] += 1)
                eu = abs(Pu[j, t] - y); eg = abs(Pg[j, t] - y)
                net[c, hi] += eu - eg
                f || continue
                fires[c, hi] += 1; winter && (win_fires[c, hi] += 1)
                if y == 0
                    leak_n[c, hi] += 1; leak_sum[c, hi] += abs(Pu[j, t])
                else
                    fz_n[c, hi] += 1; fz_loss[c, hi] += abs(y) - eu
                end
            end
        end
    end
    return (steps=steps, fires=fires, leak_n=leak_n, leak_sum=leak_sum, fz_n=fz_n, fz_loss=fz_loss, net=net,
            win_steps=win_steps, win_fires=win_fires, flags=flags)
end

# ---------------------------------------------------------------- 訓練（24h 満期リーク厳密除外）
"訓練標本の満期の大域添字（窓 w・本走 t・ホライズン Δ）。"
maturity_index(w::Int, t::Int, Δ::Int) = main_start_index(w) + t - 1 + Δ

"""窓 windows（3 都市）で全リッジ群・scale_train・e_med_pers を求める。満期の大域添字 >= cutoff の標本は
標準化・リッジ・scale_train・e_med_pers のすべてから除外する（cutoff = typemax(Int) で除外なし）。"""
function fit_all(sd::SplitData, segs, windows; cutoff::Int=typemax(Int), λ::Float64=RIDGE_LAMBDA, label::String="FIT",
                 models=RIDGE_MODELS, sh_circ::Int=CIRC_SHIFT)
    n = sd.n_main
    feats = Dict{Tuple{Int,Int},Vector{FeatRow}}()
    for c in 1:NCITY, w in windows
        feats[(c, w)] = window_feats(segs[c][w], n; sh_circ=sh_circ)
    end
    fits = Dict{Symbol,ModelFit}()
    for m in models
        p = length(MODEL_COLS[m])
        fits[m] = ModelFit(zeros(Int64, p, NTGT), zeros(p, NTGT), ones(p, NTGT), 0)
    end
    scale = zeros(Float64, NTGT); ntr = zeros(Int, 3)
    sat_total = 0
    for hi in 1:3
        Δ = HORIZONS[hi]
        rows = Tuple{Int,Int,Int}[]
        for c in 1:NCITY, w in windows, t in 1:n
            maturity_index(w, t, Δ) < cutoff && push!(rows, (c, w, t))
        end
        ntr[hi] = length(rows)
        isempty(rows) && error("fit_all: no training rows for Δ=$Δ")
        Y = zeros(Float64, length(rows), 4)
        for (r, (c, w, t)) in enumerate(rows), v in 1:4
            Y[r, v] = Float64(segvar(segs[c][w], v)[WARMUP + t + Δ])
        end
        for v in 1:4
            s = Int64(0)
            for (c, w, t) in rows
                sv = segvar(segs[c][w], v)
                s += abs(sv[WARMUP + t] - sv[WARMUP + t + Δ])
            end
            scale[tidx(v, hi)] = s / length(rows)
        end
        for m in models
            cols = MODEL_COLS[m]; p = length(cols)
            X = Matrix{Float64}(undef, length(rows), p)
            for (r, (c, w, t)) in enumerate(rows)
                f = feat_vec(m, feats[(c, w)][WARMUP + t])
                for (a, cc) in enumerate(cols)
                    X[r, a] = Float64(f[cc])
                end
            end
            mf = fits[m]
            for v in 1:4
                Wq, mu, sg, sat, _ = ridge_fit(X, Y[:, v]; λ=λ)
                j = tidx(v, hi)
                mf.W[:, j] = Wq; mf.mu[:, j] = mu; mf.sigma[:, j] = sg
                sat_total += sat
            end
        end
    end
    for m in models
        mf = fits[m]
        fits[m] = ModelFit(mf.W, mf.mu, mf.sigma, 0)
    end
    scale_int = Int64[max(Int64(1), round(Int64, s)) for s in scale]
    # e_med_pers: 訓練区間の k_t == 3 の歩（満期の大域添字 < cutoff）での PERSISTENCE の e_t の下側中央値
    es = Int64[]
    for c in 1:NCITY, w in windows, t in 25:n+2
        main_start_index(w) + t - 1 < cutoff || continue
        all(1 <= t - Δ <= n for Δ in HORIZONS) || continue
        e = Int64(0)
        for v in 1:2, hi in 1:3
            sv = segvar(segs[c][w], v)
            e += fld(abs(sv[WARMUP + t - HORIZONS[hi]] - sv[WARMUP + t]) * 256, scale_int[tidx(v, hi)])
        end
        push!(es, e)
    end
    isempty(es) && error("fit_all: no k_t == 3 steps for e_med_pers")
    sort!(es)
    e_med = max(Int64(1), es[cld(length(es), 2)])
    return FitSet(label, fits, scale, scale_int, e_med, ntr, sat_total)
end

# ---------------------------------------------------------------- 層 1（無死全発報の純物理 MAE）
struct L1Acc
    abs_sum::Vector{Int64}   # 12
    cnt::Vector{Int64}       # 12
    day_sum::Vector{Int64}   # 3（Rad、Rad(t+Δ) > 0 のみ）
    day_cnt::Vector{Int64}
end
L1Acc() = L1Acc(zeros(Int64, NTGT), zeros(Int64, NTGT), zeros(Int64, 3), zeros(Int64, 3))

"満期歩 t（1..n+24）に満期を迎える全発報を層 1 に加える（生死と無関係）。"
function l1_mature!(a::L1Acc, P::Matrix{Int64}, tgt::RawSeg, t::Int, n::Int)
    for hi in 1:3
        s = t - HORIZONS[hi]
        1 <= s <= n || continue
        for v in 1:4
            j = tidx(v, hi)
            y = segvar(tgt, v)[WARMUP + t]
            a.abs_sum[j] += abs(P[j, s] - y); a.cnt[j] += 1
            if v == 2 && y > 0
                a.day_sum[hi] += abs(P[j, s] - y); a.day_cnt[hi] += 1
            end
        end
    end
    return a
end
function l1_window(P::Matrix{Int64}, tgt::RawSeg, n::Int)::L1Acc
    a = L1Acc()
    for t in 1:n+TAIL
        l1_mature!(a, P, tgt, t, n)
    end
    return a
end
mae(a::L1Acc, j::Int) = a.cnt[j] == 0 ? NaN : a.abs_sum[j] / a.cnt[j]
"統合無次元 MAE: (1/6) Σ_{v∈{T,Rad},Δ} MAE/scale_train。scale 0 や件数 0 は NaN（NA）。"
function s_mae(a::L1Acc, scale::Vector{Float64})::Float64
    s = 0.0
    for v in 1:2, hi in 1:3
        j = tidx(v, hi)
        (scale[j] > 0 && a.cnt[j] > 0) || return NaN
        s += mae(a, j) / scale[j]
    end
    return s / 6
end

# ---------------------------------------------------------------- 層 2（厳密 Int64 3 プール保存則＋有理数均衡）
mutable struct L2State
    E_env::Int64
    E_body::Int64
    E_waste::Int64
    alive::Bool
    alive_steps::Int
    death_t::Int
    cons_err_max::Int64
    neg_pool::Int
    body_viol::Int
    issued::Vector{Bool}
    Q::Matrix{Int64}        # 6 × n、発報時に確定した主ターゲット予測（事後改訂しない）
    hist::Matrix{Int64}     # 3 × (n+24): E_env, E_body, E_waste（各歩の末）
    k_hist::Vector{Int8}
    e_hist::Vector{Int64}
    cost::Vector{Int64}
    harv::Vector{Int64}
    # UBM-4r2 内訳（記録のみ、層 2 の式には関与しない）: 実際に払った基礎費・記憶費と収穫の合計
    base_paid::Int64
    mem_paid::Int64
    harv_total::Int64
end
function L2State(n::Int)
    T = n + TAIL
    return L2State(TOTAL_E - E_BODY0, E_BODY0, Int64(0), true, 0, 0, 0, 0, 0, fill(false, n), zeros(Int64, 6, n),
                   zeros(Int64, 3, T), zeros(Int8, T), zeros(Int64, T), zeros(Int64, T), zeros(Int64, T), 0, 0, 0)
end
"粗利（収穫 − 基礎費）・累積記憶費・純益（E_body − E_BODY0）。純益 == 粗利 − 記憶費 が恒等式。"
gross_gain(st::L2State) = st.harv_total - st.base_paid
mem_cost_total(st::L2State) = st.mem_paid
net_gain(st::L2State) = st.E_body - E_BODY0

@inline r_max_g(r_num::Int64) = fld(R_MAX_0 * r_num, 100)
@inline penalty(e::Int64, s_num::Int64, e_med::Int64) = fld((R_MAX_0 - C_BASE) * s_num * e, 100 * max(Int64(1), e_med))
@inline harvest_of(k::Int64, e::Int64, e_med::Int64, r_num::Int64, s_num::Int64) =
    max(Int64(0), fld(r_max_g(r_num) * k, 3) - penalty(e, s_num, e_med))
@inline upkeep_of(k::Int64, mc::Int64, issuing_phase::Bool) = fld(C_BASE * k, 3) + (issuing_phase ? fld(mc * k, 3) : Int64(0))

function check_pools!(st::L2State)
    err = abs(st.E_env + st.E_body + st.E_waste - TOTAL_E)
    st.cons_err_max = max(st.cons_err_max, err)
    st.neg_pool += (st.E_env < 0) + (st.E_body < 0) + (st.E_waste < 0)
    (0 <= st.E_body <= TOTAL_E) || (st.body_viol += 1)
    return st
end

"層 2 の 1 歩（t = 1..n+24）：発報 → 満期採点 → 維持費＋記憶費 → 収穫 → 死活 → 廃熱還流。"
function l2_step!(st::L2State, t::Int, n::Int, P::Matrix{Int64}, mc::Vector{Int64}, tgt::RawSeg, fit::FitSet,
                  r_num::Int64, s_num::Int64)
    if t <= n && st.alive
        st.issued[t] = true
        for v in 1:2, hi in 1:3
            st.Q[(v - 1) * 3 + hi, t] = P[tidx(v, hi), t]
        end
    end
    k = Int64(0); e = Int64(0)
    for hi in 1:3
        s = t - HORIZONS[hi]
        (1 <= s <= n && st.issued[s]) || continue
        k += 1
        for v in 1:2
            y = segvar(tgt, v)[WARMUP + t]
            e += fld(abs(st.Q[(v - 1) * 3 + hi, s] - y) * 256, fit.scale_int[tidx(v, hi)])
        end
    end
    cost = Int64(0); harv = Int64(0)
    if st.alive && k > 0
        st.E_body, st.E_waste, cost = transfer(st.E_body, st.E_waste, upkeep_of(k, t <= n ? mc[t] : Int64(0), t <= n))
        bp = min(cost, fld(C_BASE * k, 3))
        st.base_paid += bp; st.mem_paid += cost - bp
        if st.E_body == 0
            st.alive = false; st.death_t = t
        end
    end
    if st.alive && k > 0
        st.E_env, st.E_body, harv = transfer(st.E_env, st.E_body, harvest_of(k, e, fit.e_med, r_num, s_num))
        st.harv_total += harv
    end
    st.alive && (st.alive_steps = t)
    st.E_waste, st.E_env, _ = transfer(st.E_waste, st.E_env, R_CYCLE)
    check_pools!(st)
    st.hist[1, t] = st.E_env; st.hist[2, t] = st.E_body; st.hist[3, t] = st.E_waste
    st.k_hist[t] = Int8(k); st.e_hist[t] = e; st.cost[t] = cost; st.harv[t] = harv
    return st
end

function simulate_l2(P::Matrix{Int64}, mc::Vector{Int64}, tgt::RawSeg, n::Int, fit::FitSet, r_num::Int64, s_num::Int64)::L2State
    st = L2State(n)
    for t in 1:n+TAIL
        l2_step!(st, t, n, P, mc, tgt, fit, r_num, s_num)
    end
    return st
end
U_of(st::L2State) = Int64(st.alive_steps) * U_ALIVE_MULT + st.E_body
l2_digest(st::L2State) = bytes2hex(sha256(reinterpret(UInt8, vec(copy(st.hist)))))

"均衡恒等式の検査: 中心 (100,100)・k=3・e=e_med で harvest - C_BASE == 0（不成立の件数を返す）。"
function equilibrium_violations(e_meds)::Int
    return count(em -> harvest_of(Int64(3), Int64(em), Int64(em), Int64(100), Int64(100)) - C_BASE != 0, e_meds)
end

# ---------------------------------------------------------------- 窓集合の評価
struct WinRes
    city::Int
    window::Int
    l1::L1Acc
    smae::Float64
    U::Matrix{Int64}          # 3 × 3（r_num 添字, s_num 添字）
    alive::Matrix{Int}
    ebody::Matrix{Int64}
    death_t::Int              # 中心格子
    cons_err_max::Int64
    neg_pool::Int
    body_viol::Int
    mc_min::Int64
    mc_max::Int64
    digest::String            # 中心格子の層 2 軌跡＋発報列
    # UBM-4r2 追加（公式の判定には使わない別集計）
    U_sym::Matrix{Int64}      # W2-L2-SYM（全群に同一 mcost 式）
    gnm::NTuple{3,Int64}      # 公式・中心格子の (粗利, 記憶費, 純益)
    gnm_sym::NTuple{3,Int64}  # SYM・中心格子の (粗利, 記憶費, 純益)
end

function eval_window(gs::GroupSpec, fit::FitSet, obs::RawSeg, tgt::RawSeg, c::Int, w::Int, n::Int;
                     feats::Union{Nothing,Vector{FeatRow}}=nothing, sh_circ::Int=CIRC_SHIFT)::WinRes
    P, mc, msym = window_preds(gs, fit, obs, n; feats=feats, sh_circ=sh_circ)
    Us = zeros(Int64, 3, 3); gnm = (Int64(0), Int64(0), Int64(0)); gnm_s = gnm
    l1 = l1_window(P, tgt, n)
    U = zeros(Int64, 3, 3); al = zeros(Int, 3, 3); eb = zeros(Int64, 3, 3)
    ce = Int64(0); np = 0; bv = 0; dt = 0; dg = ""
    for (ri, r) in enumerate(GRID_R_NUM), (si, s) in enumerate(GRID_S_NUM)
        st = simulate_l2(P, mc, tgt, n, fit, Int64(r), Int64(s))
        U[ri, si] = U_of(st); al[ri, si] = st.alive_steps; eb[ri, si] = st.E_body
        ce = max(ce, st.cons_err_max); np += st.neg_pool; bv += st.body_viol
        sts = simulate_l2(P, msym, tgt, n, fit, Int64(r), Int64(s))
        Us[ri, si] = U_of(sts)
        if (ri, si) == CENTER
            dt = st.death_t
            dg = bytes2hex(sha256(vcat(reinterpret(UInt8, vec(copy(st.hist))), reinterpret(UInt8, vec(copy(P))))))
            gnm = (gross_gain(st), mem_cost_total(st), net_gain(st))
            gnm_s = (gross_gain(sts), mem_cost_total(sts), net_gain(sts))
        end
    end
    return WinRes(c, w, l1, s_mae(l1, fit.scale), U, al, eb, dt, ce, np, bv, minimum(mc), maximum(mc), dg, Us, gnm, gnm_s)
end

"窓集合（3 都市 × windows）で群を評価。res[g] は (c, w) を都市優先で並べた WinRes 列。"
function evaluate_all(sd::SplitData, segs, fit::FitSet, windows; groups=GROUP_ORDER, sh_circ::Int=CIRC_SHIFT)
    n = sd.n_main
    res = Dict{String,Vector{WinRes}}(g => WinRes[] for g in groups)
    for c in 1:NCITY, w in windows
        self_feats = window_feats(segs[c][w], n; sh_circ=sh_circ)
        for g in groups
            gs = GROUPS[g]
            sc, sw = obs_source(gs.obs, c, w, sd.nwin)
            fe = (sc, sw) == (c, w) ? self_feats : nothing
            push!(res[g], eval_window(gs, fit, segs[sc][sw], segs[c][w], c, w, n; feats=fe, sh_circ=sh_circ))
        end
    end
    return res
end

# ---------------------------------------------------------------- 関門の集計
"層 1 の比較（主判定）。NA（分母 0・昼間件数 0・S_MAE 非有限）は na=true で pass=false。"
function compare_l1(a::Vector{WinRes}, b::Vector{WinRes}; city_min::Int, all_min::Int, comb_max::Float64,
                    t_max::Float64, rad_max::Float64, day_max::Float64)
    nw = length(a)
    na = false
    wins_city = zeros(Int, NCITY); wins = 0
    for i in 1:nw
        (isfinite(a[i].smae) && isfinite(b[i].smae)) || (na = true)
        if a[i].smae < b[i].smae
            wins += 1; wins_city[a[i].city] += 1
        end
    end
    sa = mean(r.smae for r in a); sb = mean(r.smae for r in b)
    comb = (isfinite(sa) && isfinite(sb) && sb > 0) ? sa / sb : NaN
    isfinite(comb) || (na = true)
    function var_ratio(v)
        acc = 0.0
        for hi in 1:3
            j = tidx(v, hi)
            ma = mean(mae(r.l1, j) for r in a); mb = mean(mae(r.l1, j) for r in b)
            (isfinite(ma) && isfinite(mb) && mb > 0) || return NaN
            acc += ma / mb
        end
        return acc / 3
    end
    function day_ratio()
        acc = 0.0
        for hi in 1:3
            ca = sum(r.l1.day_cnt[hi] for r in a); cb = sum(r.l1.day_cnt[hi] for r in b)
            (ca > 0 && cb > 0) || return NaN
            ma = sum(r.l1.day_sum[hi] for r in a) / ca; mb = sum(r.l1.day_sum[hi] for r in b) / cb
            mb > 0 || return NaN
            acc += ma / mb
        end
        return acc / 3
    end
    rT = var_ratio(1); rR = var_ratio(2); rD = day_ratio()
    (isfinite(rT) && isfinite(rR) && isfinite(rD)) || (na = true)
    per_city = nw ÷ NCITY
    pass = !na && all(wins_city .>= city_min) && wins >= all_min && comb <= comb_max && rT < t_max && rR < rad_max && rD < day_max
    return (wins_city=wins_city, wins=wins, n=nw, per_city=per_city, comb=comb, rT=rT, rR=rR, rD=rD, na=na, pass=pass)
end

"層 2 の比較（格子セル (ri, si)）。ΔU > 0 の窓数と中央値。"
function compare_l2(a::Vector{WinRes}, b::Vector{WinRes}; cell=CENTER, min_wins::Int, median_min::Int, sym::Bool=false)
    d = sym ? Int64[a[i].U_sym[cell...] - b[i].U_sym[cell...] for i in eachindex(a)] :
              Int64[a[i].U[cell...] - b[i].U[cell...] for i in eachindex(a)]
    wins = count(>(0), d)
    med = median(Float64.(d))
    return (wins=wins, n=length(d), median=med, pass=wins >= min_wins && med >= median_min)
end

"物理単位の平均 MAE（窓平均）。T・Pres は 0.1 単位を 10 で割り、Prec も 10 で割る。"
function phys_mae(res::Vector{WinRes}, v::Int, hi::Int)
    m = mean(mae(r.l1, tidx(v, hi)) for r in res)
    return v == 2 ? m : m / 10
end
function phys_day_mae(res::Vector{WinRes}, hi::Int)
    c = sum(r.l1.day_cnt[hi] for r in res)
    return c == 0 ? NaN : sum(r.l1.day_sum[hi] for r in res) / c
end

function w1_core(res::Dict{String,Vector{WinRes}}, res2::Dict{String,Vector{WinRes}}, oob::Int, e_med::Int64)
    ce = maximum(r.cons_err_max for v in values(res) for r in v)
    np = sum(r.neg_pool for v in values(res) for r in v)
    bv = sum(r.body_viol for v in values(res) for r in v)
    bd = 0
    for (g, v) in res
        for (x, y) in zip(v, res2[g])
            (x.digest == y.digest && x.U == y.U && x.l1.abs_sum == y.l1.abs_sum) || (bd += 1)
        end
    end
    eq = equilibrium_violations(vcat(collect(1:10000), [e_med]))
    return (cons_err_max=ce, neg_pool=np, body_viol=bv, batch_diff=bd, oob=oob, eq_viol=eq,
            pass=ce == 0 && np == 0 && bv == 0 && bd == 0 && oob == 0 && eq == 0)
end

# ---------------------------------------------------------------- 未来改変遮断（接頭辞ビット一致）
"本走 t_split より後（局所添字 > WARMUP+t_split）を極端値へ書き換えた写し。"
function alter_future(s::RawSeg, t_split::Int)::RawSeg
    a = copyseg(s)
    for k in WARMUP+t_split+1:length(a)
        a.T[k] = isodd(k) ? 600 : -600; a.RH[k] = isodd(k) ? 0 : 100; a.Prec[k] = 500
        a.Pres[k] = isodd(k) ? 8000 : 11000; a.Rad[k] = isodd(k) ? 1400 : 0
    end
    return a
end

"採点側 target_seg と YOKED の供与側 obs_seg の双方を t_split 以降で改変し、発報・記憶費・層 2 軌跡の接頭辞差を数える。"
function future_prefix_diffs(gs::GroupSpec, fit::FitSet, segs, c::Int, w::Int, n::Int, nwin::Int; t_splits=(120, 360, 600))
    sc, sw = obs_source(gs.obs, c, w, nwin)
    obs = segs[sc][sw]; tgt = segs[c][w]
    P0, mc0 = window_preds(gs, fit, obs, n)
    st0 = simulate_l2(P0, mc0, tgt, n, fit, Int64(100), Int64(100))
    diffs = 0
    for ts in t_splits
        obs2 = alter_future(obs, ts); tgt2 = alter_future(tgt, ts)
        P1, mc1 = window_preds(gs, fit, obs2, n)
        st1 = simulate_l2(P1, mc1, tgt2, n, fit, Int64(100), Int64(100))
        (P1[:, 1:ts] == P0[:, 1:ts] && mc1[1:ts] == mc0[1:ts] && st1.hist[:, 1:ts] == st0.hist[:, 1:ts] &&
         st1.issued[1:ts] == st0.issued[1:ts]) || (diffs += 1)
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
        return SplitData(split, kinds[1], cities, 1, length(cities[1]) - WARMUP - TAIL, DEMO_SEED, metas, shas)
    end
end


"合成気象（単体試験・オフラインデモ用。実気象ではない）。既定は dev2023 と同じ形（8832h、窓 12）。"
function synthetic_split(; hours::Int=8832, seed::UInt64=SYNTH_SEED, t0::DateTime=DateTime(2022, 12, 29))::SplitData
    cities = CitySeries[]
    for ci in 1:NCITY
        rng = SplitMix64(seed + UInt64(ci) * 0x1000)
        T = zeros(Int64, hours); RH = similar(T); P = similar(T); Pr = similar(T); Rd = similar(T); wc = similar(T)
        base = (260, 160, 40)[ci]; amp = (30, 90, 60)[ci]; rp = (12, 10, 16)[ci]
        pres = Int64(10130); rain = 0; front = 0.0
        for i in 1:hours
            u() = Int64(next!(rng) >> 54)       # 0..1023
            ts = t0 + Hour(i - 1)
            doy = dayofyear(ts); hr = hour(ts)
            season = floor(Int64, amp * sin(2π * (doy - 110) / 365))
            diur = floor(Int64, 40 * sin(2π * (hr - 9) / 24))
            front = 0.97 * front + (u() - 511.5) / 64
            if rain > 0
                rain -= 1
            elseif u() < rp
                rain = 2 + Int(u() % 14)
            end
            T[i] = base + season + diur + floor(Int64, front) + (u() % 11) - 5
            RH[i] = clamp(60 + (rain > 0 ? 28 : 0) - diur ÷ 4 + Int64(u() % 11) - 5, 0, 100)
            P[i] = rain > 0 ? Int64(u() % 40) : 0
            pres += Int64(u() % 9) - 4 - (rain > 0 ? 3 : -1) + fld(10130 - pres, 50)
            Pr[i] = pres
            sun = max(0.0, sin(2π * (hr - 6) / 24))
            Rd[i] = floor(Int64, 850 * sun * (rain > 0 ? 0.3 : 1.0) * (0.8 + 0.2 * sin(2π * (doy - 80) / 365)))
            wc[i] = rain > 0 ? 61 : (sun > 0.2 ? 0 : 1)
        end
        push!(cities, CitySeries(CITY_KEYS[ci], t0, T, RH, P, Pr, Rd, wc))
    end
    metas = [Dict{String,Any}("data_kind" => "SYNTHETIC", "license" => "n/a (synthetic)", "fetched_at_utc" => "",
                              "observed_until_utc" => "") for _ in 1:NCITY]
    return SplitData("synthetic", "SYNTHETIC", cities, NWIN, WIN, DEMO_SEED, metas, fill("synthetic", NCITY))
end

# ---------------------------------------------------------------- 固定重み JSON（第 2 凍結の対象）
const WEIGHTS_SCHEMA = "ubm-4r3/weights-1"
function weights_json(fit::FitSet, extra::Vector{Pair{String,Any}}=Pair{String,Any}[])::String
    mods = Pair{String,Any}[]
    for m in RIDGE_MODELS
        mf = fit.models[m]
        push!(mods, String(m) => Raw(json_obj(Pair{String,Any}[
            "W" => [vec(mf.W[:, j]) for j in 1:NTGT],
            "mu" => [vec(mf.mu[:, j]) for j in 1:NTGT],
            "sigma" => [vec(mf.sigma[:, j]) for j in 1:NTGT]])))
    end
    pairs = Pair{String,Any}["schema" => WEIGHTS_SCHEMA, "phenomenal_claim" => PHENOMENAL_CLAIM, "label" => fit.label,
                             "target_order" => ["$(VAR_NAMES[v])@$(HORIZONS[hi])h" for v in 1:4 for hi in 1:3],
                             "scale_train" => fit.scale, "scale_train_int" => fit.scale_int,
                             "e_med_pers" => fit.e_med, "n_train" => fit.n_train, "sat_count" => fit.sat_total,
                             "models" => Raw(json_obj(mods))]
    append!(pairs, extra)
    return json_obj(pairs)
end

function load_weights(path::AbstractString)::Tuple{FitSet,String}
    b = read(path)
    d = parse_json(b)
    d["schema"] == WEIGHTS_SCHEMA || error("weights schema mismatch")
    d["phenomenal_claim"] == PHENOMENAL_CLAIM || error("phenomenal_claim mismatch")
    ints(x, n) = (length(x) == n && all(e -> e isa Int64, x)) ? Int64.(x) : error("bad int vector")
    flts(x, n) = (length(x) == n && all(e -> e isa Real && !(e isa Bool), x)) ? Float64.(x) : error("bad float vector")
    models = Dict{Symbol,ModelFit}()
    for m in RIDGE_MODELS
        md = d["models"][String(m)]
        p = length(MODEL_COLS[m])
        length(md["W"]) == NTGT || error("bad W")
        W = zeros(Int64, p, NTGT); mu = zeros(p, NTGT); sg = ones(p, NTGT)
        for j in 1:NTGT
            W[:, j] = ints(md["W"][j], p); mu[:, j] = flts(md["mu"][j], p); sg[:, j] = flts(md["sigma"][j], p)
            all(abs.(W[:, j]) .<= W_CLAMP) || error("weight out of clamp")
        end
        models[m] = ModelFit(W, mu, sg, 0)
    end
    si = ints(d["scale_train_int"], NTGT)
    all(si .>= 1) || error("scale_train_int must be >= 1")
    em = d["e_med_pers"]
    (em isa Int64 && em >= 1) || error("bad e_med_pers")
    fit = FitSet(String(d["label"]), models, flts(d["scale_train"], NTGT), si, em, Int.(ints(d["n_train"], 3)),
                 Int(d["sat_count"]))
    return fit, bytes2hex(sha256(b))
end

end # module
