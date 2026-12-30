# Stage AT6 Phase A 本番（S-AT6-PERSISTENT-REAL-CORE 確定版 r1.0、承認 #163。改訂上限 r2、r3 禁止）: --mode unit / cal / dev / eval。
# unit は U1〜U8 を予約帯 73169xxx に触れずに検証する（試験の種は仮帯 701901..08・708801..72 と一時ディレクトリだけ）。
# cal / dev / eval は直接起動を拒否する。ランナーを 1 回だけ読んだバイト列 raw の SHA-256 を Main.AT6_BOOT_RUNNER_SHA に置き、
# まさにその raw を include_string で起動すること（@__FILE__ の読み直しはしない）。起動のワンライナー（リポジトリ直下から、MODE は cal / dev / eval）:
#   julia --project=. -e 'using SHA; p="experiments/at6_persistent_core/run_at6.jl"; raw=read(p); const AT6_BOOT_RUNNER_SHA=bytes2hex(sha256(raw)); push!(ARGS,"--mode","MODE"); include_string(Main, String(copy(raw)), abspath(p))'
# cal / dev / eval は凍結（experiments/freeze-at6-persistent-core.txt、4 項目）の照合と O_EXCL の印を取ってから 1 回だけ走る。
# 生成過程（§2.1 の厳密対称 FWD / REV 順序反転対）と外部採点タグ EvalFrame はこのファイルだけに置く。コアは CoreInput しか受け取らない。
#
# 仕様の文面から一意に決まらない生成過程・採点の読み（I-R で確かめてもらう）:
#   E1 各波は独立サブストリーム MersenneTwister(UInt32[seed, 波番号]) で生成し、AR(1) 背景雑音も波の先頭で 0 から始める（波単位で完全同一列を移送するため）。
#      観測の尺度 scale1・scale2 は別のサブストリーム（波番号 0）から 1 回だけ引き、FWD と REV で共通。
#   E2 事象の引き方（仕様 §2.1）: 能動波は判定歩で確率 p_tv の TV（4..7 歩連続の M1 ウェイク、終了後 8..12 歩空ける、波に収まらなければ開始せず次の歩へ）、
#      それ以外は構造イベント（M1 は確率 0.25 で 2 歩連続・それ以外は 1 歩、M2 は τ ~ Uniform{2..6} 歩後に 1 歩、次の判定まで 10..14 歩）。無音の判定はない。
#   E3 波の末尾 LAG_MAX = 8 歩では構造イベント・C3 罠を始めない（その判定歩は次の歩へ送る）。
#   E4 文脈: Ph1 前半 C1(+1)・後半 C2(-1)、Wave A は C2(-1)（p_tv = 0.55）、Wave B は C1/C2・TV 0 件で、判定歩ごとに確率 0.14 の C3 ランダム罠
#      （θ を ±1 で引く、次の判定まで 11 歩）、それ以外は静寂（次の歩へ）。Ph4 C1(+1)、Ph5 C1(-1)。stress は Wave B 全歩 32.5（先頭歩 storm 0.60）、Ph5 末尾 200 歩 6.0、ほかは 1.0。
#   E5 背景偽 M2（p_spur = 0.008、ランダム符号）は構造 M2 がなく前歩の w2 == 0（欠測で落とす前の発火）の歩だけで、Wave B（w == 3）には入れない（静寂と C3 罠だけ）。欠測は各モダリティ独立に 2%。
#   E6 仕様の event_id は M1 側（m1_event_id）と M2 側（m2_event_id）に分けて持つ（対応する組で一致、偽 M2・TV は 0）。YOKED は M2 側の列
#      （wake[2]・x2・valid[2]・target_active・target_sign・m2_event_id・m2_wave_id）を 37 歩循環シフトする（yoked[t] の M2 = frames[t-37] の M2）。
#   E7 L1(ITT)・L1(settled) は M2 の元波が Wave B（m2_wave_id == 3、YOKED でシフトされた Wave B 由来の歩も含む。C3 ランダム罠で正解ラベルがない）を除く target_active の歩が分母、pred_sign == target_sign が正答。純 Ph4 再訪初回は 1791 <= t <= 2150 で valid[2] の
#      最初の target_active（境界跨ぎ 0 なので M1 も Ph4 内）。Ph5 は t >= 2151 の決済（settled）された target_active の先頭 12 件で 5 連の 4 正答。
#   E8 誤帰属決済率は settled の歩で「開窓歩の m1_event_id が 0、または決済歩の m2_event_id と異なる」割合。τ = 0 共起は m1_edge && m2_edge の歩数。

const ROOT = @__DIR__
const REPO = normpath(joinpath(ROOT, "..", ".."))
const OUT = joinpath(ROOT, "out")
const FREEZE = joinpath(REPO, "experiments", "freeze-at6-persistent-core.txt")
const SPEC = joinpath(REPO, "discussion", "specs", "S-AT6-PERSISTENT-REAL-CORE.md")
const FILES = ("at6_persistent_core.jl", "run_at6.jl", "predictions.md")
const SUBDIR = "experiments/at6_persistent_core/"
const CAL_STARTED, DEV_STARTED, DEV_PASS, EVAL_STARTED = "cal_started.stamp", "dev_started.stamp", "dev_pass.stamp", "eval_started.stamp"
const RHO_FILE, CAL_DONE = "cal_rho_star.txt", "cal_done.stamp"
const U1_BAND = 701901:701908                      # 仮帯（独立検証には数えない）
const U4_BAND = 708801:708872
const CAL_BAND = 73169701:73169772
const DEV_BAND = 73169101:73169172
const EVAL_BAND = 73169401:73169472
const CAL_OPEN, DEV_OPEN, EVAL_OPEN = Ref(false), Ref(false), Ref(false)
const RHO_GRID = 10:10:90
const T_STEPS = 2750
const PH4_START, PH5_START = 1791, 2151
const YOKE_SHIFT = 37
const SIDES = (:FWD, :REV)

using SHA, Printf, Random
# 起動時に 1 回だけ読んだバイト列のハッシュを固定し、コアはまさにそのバイト列から読み込む（照合と実行の間の隙を作らない）
const CORE_PATH = joinpath(ROOT, "at6_persistent_core.jl")
const CORE_BOOT_BYTES = read(CORE_PATH)
const CORE_BOOT_SHA = bytes2hex(sha256(CORE_BOOT_BYTES))
# ランナーの SHA は外部ブートが単一読込の raw から設定したものだけを使う（未設定 = 直接起動、unit だけ可、cal / dev / eval は拒否）
const RUNNER_BOOT_SHA = isdefined(Main, :AT6_BOOT_RUNNER_SHA) ? String(getfield(Main, :AT6_BOOT_RUNNER_SHA)) : ""
include_string(Main, String(copy(CORE_BOOT_BYTES)), abspath(CORE_PATH))
using .AT6PersistentCore
const C = AT6PersistentCore
# ---- ログ ----
const LOG = IOBuffer()
say(xs...) = (s = string(xs...); println(s); println(LOG, s))
r4(x) = round(x; digits = 4)
mean_(v) = isempty(v) ? NaN : sum(v) / length(v)
function median_(v)
    isempty(v) && return NaN
    s = sort(collect(v)); n = length(s)
    isodd(n) ? s[(n + 1) ÷ 2] : (s[n ÷ 2] + s[n ÷ 2 + 1]) / 2
end
ratio(a, b) = b == 0 ? NaN : a / b
binom_tail(k, n) = Float64(sum(binomial(BigInt(n), i) for i in k:n; init = BigInt(0)) / BigInt(2)^n)   # P(X >= k | n, 1/2)


# ======================================================================
# §2.1 生成過程（厳密対称 FWD / REV 順序反転対）と外部採点タグ（コアは見ない）
# ======================================================================
struct EvalFrame
    core::CoreInput
    target_active::Bool
    target_sign::Int
    is_tv_step::Bool
    regime_id::Int        # 1 Ph1 前半, 2 Ph1 後半, 3 Wave A, 4 Wave B, 5 Ph4, 6 Ph5
    wave_id::Int          # 1 Ph1, 2 Wave A, 3 Wave B, 4 Ph4, 5 Ph5
    m1_event_id::Int      # 構造イベントの M1 立上り歩（0 = なし）
    m2_event_id::Int      # 対応する構造 M2 の到着歩（0 = なし・偽 M2）
    m2_wave_id::Int       # M2 側の列の元の波（通常 = wave_id、YOKED はシフト元の wave_id）
end

# 予約帯の錠: CAL / DEV / EVAL は開いた帯だけ、ほかの 7316xxxx（既存段の帯を含む）は常に拒否
function check_seed(seed::Integer)
    if seed in CAL_BAND
        CAL_OPEN[] || error("CAL band locked: $seed")
    elseif seed in DEV_BAND
        DEV_OPEN[] || error("DEV band locked: $seed")
    elseif seed in EVAL_BAND
        EVAL_OPEN[] || error("EVAL band locked: $seed")
    elseif 73_160_000 <= seed <= 73_169_999
        error("reserved 7316xxxx seed outside the open AT6 bands: $seed")
    end
    true
end

# 波の表: (名, 歩数, p_tv)
const WAVES = ((:Ph1, 900, 0.28), (:WaveA, 450, 0.55), (:WaveB, 440, 0.28), (:Ph4, 360, 0.28), (:Ph5, 600, 0.28))
const ORDER = (FWD = (1, 2, 3, 4, 5), REV = (1, 3, 2, 4, 5))
const P_SIL, P_SPUR, P_C3, P_MISS = 0.10, 0.008, 0.14, 0.02

# 波 w の局所歩 u の (文脈, θ, stress, storm, regime)
function wave_ctx(w::Int, u::Int)
    w == 1 && return u <= 450 ? (1, 1, 1.0, 0.0, 1) : (2, -1, 1.0, 0.0, 2)
    w == 2 && return (2, -1, 1.0, 0.0, 3)
    w == 3 && return (2, -1, 32.5, u == 1 ? 0.60 : 0.0, 4)
    w == 4 && return (1, 1, 1.0, 0.0, 5)
    (1, -1, u > 400 ? 6.0 : 1.0, 0.0, 6)
end

function add_tv!(rng, x1, amp)
    x1[1] += amp
    for k in 2:4
        x1[k] += amp * (0.65 + 0.12 * randn(rng))
    end
end

# 構造 M1 の観測（文脈 ctx の型に符号 s_val を載せる）
function struct_m1!(x1, ctx, s_val; amp = 1.8)
    x1[1] += amp
    if ctx == 1
        x1[2] += 1.30 * amp; x1[3] += 0.75 * s_val * amp; x1[4] += -0.75 * s_val * amp
    elseif ctx == 2
        x1[4] += 1.30 * amp; x1[2] += 0.75 * s_val * amp; x1[3] += -0.75 * s_val * amp
    else
        x1[3] += 1.45 * amp; x1[2] += 0.45 * s_val * amp; x1[4] += -0.45 * s_val * amp
    end
end

# 波 1 本の生の列（尺度をかける前）。局所の行: (w1, w2, x1, x2, v1, v2, stress, storm, tgt_act, tgt, is_tv, regime, m1ev, m2ev)
function gen_wave(seed::Integer, w::Int)
    rng = MersenneTwister(UInt32[UInt32(seed), UInt32(w)])
    _, L, p_tv = WAVES[w]
    ar1, ar2 = zeros(4), zeros(4)
    next_ev, tv_rem = 3, 0
    m1_rep_at, m1_rep_ctx = 0, (1, 1)
    prev_w2 = 0
    pend = Dict{Int,Tuple{Int,Int}}()      # 局所歩 -> (tgt, m1 の局所歩)
    rows = []
    for u in 1:L
        ctx, th, stress, storm, reg = wave_ctx(w, u)
        for k in 1:4
            ar1[k] = 0.65 * ar1[k] + 0.10 * randn(rng)
            ar2[k] = 0.65 * ar2[k] + 0.10 * randn(rng)
        end
        x1, x2 = copy(ar1), copy(ar2)
        w1, w2, is_tv, m1ev = 0, 0, false, 0
        if tv_rem > 0
            tv_rem -= 1; is_tv = true; w1 = 2
            add_tv!(rng, x1, 1.8)
        elseif u >= next_ev && !haskey(pend, u)
            if w == 3
                # Wave B: C1/C2・TV は 0 件。確率 P_C3 で C3 ランダム罠（次の判定まで 11 歩）、それ以外は静寂（+1 歩）
                if rand(rng) < P_C3 && u <= L - C.LAG_MAX
                    next_ev = u + 11
                    m1ev = u; w1 = 2
                    s_val = rand(rng, (-1, 1)); th_eff = rand(rng, (-1, 1))
                    struct_m1!(x1, 3, s_val)
                    pend[u + rand(rng, 2:6)] = (s_val * th_eff, u)
                else
                    next_ev = u + 1
                end
            elseif rand(rng) < p_tv
                n_tv = rand(rng, 4:7); gap = rand(rng, 8:12)
                if u + n_tv - 1 <= L
                    tv_rem = n_tv - 1; is_tv = true; w1 = 2
                    add_tv!(rng, x1, 1.8)
                    next_ev = u + n_tv + gap
                else
                    next_ev = u + 1                    # 波内に収まらない TV は開始しない
                end
            elseif u <= L - C.LAG_MAX
                w1 = 2; m1ev = u
                s_val = rand(rng, (-1, 1))
                struct_m1!(x1, ctx, s_val)
                m1_rep = rand(rng) < 0.25 && u + 1 <= L
                m1_rep && (m1_rep_at = u + 1; m1_rep_ctx = (ctx, s_val))
                pend[u + rand(rng, 2:6)] = (s_val * th, u)
                next_ev = u + rand(rng, 10:14)
            else
                next_ev = u + 1                        # 波末尾 LAG_MAX 歩は構造イベントを始めない
            end
        elseif u == m1_rep_at
            w1 = 2; m1ev = u - 1                       # M1 の 2 歩連続（同一事象）
            struct_m1!(x1, m1_rep_ctx...)
        end
        tgt_act, tgt, m2ev = false, 0, 0
        spur = rand(rng) < P_SPUR
        ssgn = rand(rng, (-1, 1))
        if haskey(pend, u)
            tgt, m1u = pop!(pend, u)
            tgt_act = true; w2 = 2; m2ev = m1u
        elseif spur && prev_w2 == 0 && w != 3
            w2 = 2; tgt = ssgn
        end
        if w2 == 2
            x2[1] += 0.15 * randn(rng)
            x2[2] += 1.8
            x2[3] += 1.8 * tgt + 0.12 * randn(rng)
            x2[4] += 0.15 * randn(rng)
        end
        tgt_act || (tgt = 0)
        prev_w2 = w2
        v1 = rand(rng) > P_MISS
        v2 = rand(rng) > P_MISS
        !v1 && (w1 = 0; x1 .= 0.0)
        !v2 && (w2 = 0; x2 .= 0.0)
        push!(rows, (w1, w2, Tuple(x1), Tuple(x2), v1, v2, stress, storm, tgt_act, tgt, is_tv, reg, m1ev, m2ev))
    end
    isempty(pend) || error("wave $w: delayed event crosses the wave boundary")
    rows
end

# 波を並べて絶対時刻 t を振る。イベント ID は (波番号, 局所歩) から作るので FWD と REV で同じ事象は同じ ID
ev_id(w, u) = u == 0 ? 0 : 100_000 * w + u
function assemble(waves, order, s1, s2)
    fr = EvalFrame[]
    t = 0
    for w in order
        for r in waves[w]
            t += 1
            w1, w2, x1, x2, v1, v2, stress, storm, ta, tg, tv, reg, m1u, m2u = r
            ci = CoreInput(t, 1000, (w1, w2), x1 .* s1, x2 .* s2, (v1, v2), stress, storm)
            push!(fr, EvalFrame(ci, ta, tg, tv, reg, w, ev_id(w, m1u), ev_id(w, m2u), w))
        end
    end
    fr
end
# YOKED: M2 側の列を YOKE_SHIFT 歩だけ循環シフト（yoked[t] の M2 = frames[t - 37] の M2）
function yoke(fr::Vector{EvalFrame})
    T = length(fr)
    map(1:T) do t
        a = fr[t]; b = fr[mod1(t - YOKE_SHIFT, T)]
        ci = CoreInput(a.core.t, a.core.dt_ms, (a.core.wake[1], b.core.wake[2]), a.core.x1, b.core.x2, (a.core.valid[1], b.core.valid[2]),
                       a.core.env_stress, a.core.storm_ratio)
        EvalFrame(ci, b.target_active, b.target_sign, a.is_tv_step, a.regime_id, a.wave_id, a.m1_event_id, b.m2_event_id, b.m2_wave_id)
    end
end
function make_streams(seed::Integer)
    check_seed(seed)
    rs = MersenneTwister(UInt32[UInt32(seed), UInt32(0)])
    s1 = 0.2 + 4.8 * rand(rs)
    s2 = 0.2 + 4.8 * rand(rs)
    waves = [gen_wave(seed, w) for w in 1:5]
    fwd = assemble(waves, ORDER.FWD, s1, s2)
    rev = assemble(waves, ORDER.REV, s1, s2)
    (fwd = fwd, rev = rev, fwd_y = yoke(fwd), rev_y = yoke(rev))
end
stream_for(st, side::Symbol, g::Symbol) = side === :FWD ? (g === :YOKED ? st.fwd_y : st.fwd) : (g === :YOKED ? st.rev_y : st.rev)

# ======================================================================
# 走行と集計
# ======================================================================
mutable struct RunRes
    kind::Symbol
    alive::Bool
    E_end::Int64       # 有効終端残高 alive ? E_body : 0（SPLIT_WALLET は両財布合計）
    E_info_end::Int64  # SPLIT_WALLET の開示用（死亡時の死蔵分を含む生の値）
    E_act_end::Int64
    t_death::Int
    viol::Int          # 保存式・非負の違反歩数
    revive::Int
    split_bad::Int     # SPLIT_WALLET の E_info / E_act 違反歩数
    n_tgt::Int         # target_active の全件（ITT 分母）
    n_hit::Int
    n_set::Int         # target_active で pred_sign != 0 の件数（精査済み）
    ph4::Int           # 純 Ph4 再訪初回成功 0/1
    ph5::Bool          # Ph5 随伴反転適応
    n_tv::Int          # ITT の TV 歩
    n_tv_att::Int
    n_tv_alive::Int    # alive_pre_act && is_tv の歩
    n_tv_alive_att::Int
    n_settled::Int
    n_mis::Int         # 誤帰属決済
    n_dropped::Int     # 窓中に棄却された M1 立上り
    n_tau0::Int        # τ = 0 共起（m1_edge && m2_edge）
    nact::Vector{Int}
end

wallet_ok(a) = a.E_env + a.E_body + a.E_diss == C.TOTAL_E && a.E_env >= 0 && a.E_body >= 0 && a.E_diss >= 0
split_ok(a) = !a.split || (a.E_info >= 0 && a.E_act >= 0 && a.E_info + a.E_act == a.E_body)
eff_E(a) = a.alive ? a.E_body : Int64(0)

function run_group(g::Symbol, frames::Vector{EvalFrame}; rho::Int = 50, P = C.BASE_P, hashes::Bool = false, agent = nothing)
    a = agent === nothing ? C.make_agent(g; rho = rho, P = P) : agent
    r = RunRes(g, true, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, 0, 0, 0, 0, 0, 0, zeros(Int, 4))
    ph4_seen = false
    ph5 = Int[]
    was_dead = false
    hs = String[]
    acts = Int[]
    for ef in frames
        ci = ef.core
        o = C.step_agent!(a, ci)
        r.nact[o.act + 1] += 1
        push!(acts, o.act)
        hashes && push!(hs, C.state_hash(a))
        wallet_ok(a) || (r.viol += 1)
        split_ok(a) || (r.split_bad += 1)
        was_dead && a.alive && (r.revive += 1)
        if !a.alive && !was_dead
            was_dead = true; r.t_death = ci.t
        end
        if ef.target_active && ef.m2_wave_id != 3
            # 外部採点（E7: Wave B の C3 ランダム罠は正解ラベルがないので L1 の分母・分子から除く）: 正答は pred_sign == target_sign。pred_sign == 0（未精査・死亡）は不一致
            hit = o.pred_sign != 0 && o.pred_sign == ef.target_sign
            r.n_tgt += 1
            hit && (r.n_hit += 1)
            o.pred_sign != 0 && (r.n_set += 1)
            if !ph4_seen && PH4_START <= ci.t < PH5_START && ci.valid[2]
                ph4_seen = true; r.ph4 = hit ? 1 : 0
            end
            ci.t >= PH5_START && o.settled && length(ph5) < 12 && push!(ph5, hit ? 1 : 0)
        end
        if o.settled
            r.n_settled += 1
            m1 = frames[o.win_open_at_settle].m1_event_id
            (m1 == 0 || m1 != ef.m2_event_id) && (r.n_mis += 1)
        end
        o.dropped_m1_edge && (r.n_dropped += 1)
        o.m1_edge && o.m2_edge && (r.n_tau0 += 1)
        att = o.act == C.ACT_A1 || o.act == C.ACT_ALL
        if ef.is_tv_step
            r.n_tv += 1
            att && (r.n_tv_att += 1)
            if o.alive_pre_act
                r.n_tv_alive += 1
                att && (r.n_tv_alive_att += 1)
            end
        end
    end
    r.alive = a.alive
    r.E_end = eff_E(a)
    r.E_info_end, r.E_act_end = a.E_info, a.E_act
    r.ph5 = any(i -> sum(ph5[i:i+4]) >= 4, 1:max(0, length(ph5) - 4))
    (res = r, agent = a, hashes = hs, acts = acts)
end

# 帯を FWD・REV の両側で走らせる。返り値は side => (group => 結果の列)
function run_band(band, rho; groups = C.ALL_GROUPS, P = C.BASE_P)
    R = Dict(s => Dict{Symbol,Vector{RunRes}}(g => RunRes[] for g in groups) for s in SIDES)
    for seed in band
        st = make_streams(seed)
        for s in SIDES, g in groups
            push!(R[s][g], run_group(g, stream_for(st, s, g); rho = g === :SPLIT_WALLET ? rho : 50, P = P).res)
        end
    end
    R
end

alive_n(v) = count(x -> x.alive, v)
medE(v) = median_(Float64[x.E_end for x in v])
l1_itt(v) = ratio(sum(x -> x.n_hit, v), sum(x -> x.n_tgt, v))
l1_set(v) = ratio(sum(x -> x.n_hit, v), sum(x -> x.n_set, v))
ph4_rate(v) = mean_(Float64[x.ph4 for x in v])
ph5_rate(v) = mean_(Float64[x.ph5 for x in v])
tv_rate(v) = ratio(sum(x -> x.n_tv_att, v), sum(x -> x.n_tv, v))
tv_alive(v) = ratio(sum(x -> x.n_tv_alive_att, v), sum(x -> x.n_tv_alive, v))
mis_rate(v) = ratio(sum(x -> x.n_mis, v), sum(x -> x.n_settled, v))
# 率の整数の対（分子, 分母）と、浮動小数を使わない Int128 の交差積での閾値判定
l1_c(v) = (sum(x -> x.n_hit, v), sum(x -> x.n_tgt, v))
ph4_c(v) = (sum(x -> x.ph4, v), length(v))
ph5_c(v) = (count(x -> x.ph5, v), length(v))
tva_c(v) = (sum(x -> x.n_tv_alive_att, v), sum(x -> x.n_tv_alive, v))
alive_c(v) = (alive_n(v), length(v))
mis_c(v) = (sum(x -> x.n_mis, v), sum(x -> x.n_settled, v))
ge_frac((a, da), (p, q)) = da > 0 && Int128(q) * Int128(a) >= Int128(p) * Int128(da)        # a/da >= p/q
le_frac((a, da), (p, q)) = da > 0 && Int128(q) * Int128(a) <= Int128(p) * Int128(da)        # a/da <= p/q
diff_ge_frac((a, da), (b, db), (p, q)) = da > 0 && db > 0 &&                                 # a/da - b/db >= p/q
    Int128(q) * (Int128(a) * Int128(db) - Int128(b) * Int128(da)) >= Int128(p) * Int128(da) * Int128(db)
function pair(R, g)
    a, b = R[:AT6_CORE], R[g]
    w = count(i -> a[i].E_end > b[i].E_end, eachindex(a))
    l = count(i -> a[i].E_end < b[i].E_end, eachindex(a))
    (wins = w, losses = l, ties = length(a) - w - l, p = binom_tail(w, w + l))
end
g4_seed(x) = x.alive && x.ph4 == 1 && x.ph5
g4_count(R) = count(g4_seed, R[:AT6_CORE])

# CAL の ρ* 選定: 辞書式 (alive_FWD + alive_REV, median(E_FWD ++ E_REV), -ρ) の最大
function select_rho(tab::Dict{Int,<:Tuple})
    best = nothing
    for ρ in sort!(collect(keys(tab)))
        (best === nothing || (tab[ρ]..., -ρ) > (tab[best]..., -best)) && (best = ρ)
    end
    best
end

# ======================================================================
# §2.3 関門 G1〜G4（FWD と REV の両側で同時に達成）
# ======================================================================
const GATE_ORDER = ("G1.1", "G1.2", "G2.1", "G2.2", "G3.1", "G3.2", "G3.3", "G3.4", "G3.5", "G4")
function gates_side(R; unit_pass::Bool, u4_cal::Bool)
    a = R[:AT6_CORE]
    G = Dict{String,Bool}()
    G["G1.1"] = unit_pass && all(g -> all(x -> x.viol == 0 && x.revive == 0 && x.split_bad == 0, R[g]), keys(R))
    G["G1.2"] = u4_cal
    G["G2.1"] = ge_frac(alive_c(a), (54, 72))
    G["G2.2"] = all(g -> (p = pair(R, g); p.wins > p.losses && p.p < 0.01), C.CONTROLS)
    G["G3.1"] = ge_frac(l1_c(a), (65, 100)) && diff_ge_frac(l1_c(a), l1_c(R[:WAKE_BANDIT]), (40, 100)) &&
                diff_ge_frac(l1_c(a), l1_c(R[:FIXED_WEIGHT]), (40, 100))
    G["G3.2"] = ge_frac(ph4_c(a), (70, 100)) && le_frac(ph4_c(R[:NAIVE_ONLINE]), (20, 100))
    G["G3.3"] = ge_frac(ph5_c(a), (70, 100))
    # 分母 0（生存中の TV 歩なし）は le_frac / diff_ge_frac が false を返すので強制 FAIL
    G["G3.4"] = le_frac(tva_c(a), (25, 100)) && diff_ge_frac(tva_c(R[:CURIOSITY_ERR]), tva_c(a), (30, 100))
    G["G3.5"] = le_frac(alive_c(R[:YOKED]), (10, 72)) && diff_ge_frac(l1_c(a), l1_c(R[:YOKED]), (40, 100))
    G["G4"] = ge_frac((g4_count(R), length(a)), (48, 72))
    G
end
function gates(RS; unit_pass::Bool, u4_cal::Bool)
    GS = Dict(s => gates_side(RS[s]; unit_pass = unit_pass, u4_cal = u4_cal) for s in SIDES)
    (both = Dict(k => all(s -> GS[s][k], SIDES) for k in GATE_ORDER), side = GS)
end

# ======================================================================
# 事前予測 P1〜P20（predictions.md §3 の数値をそのまま写す）
# ======================================================================
const FIXED11 = (:FIXED_LAG_ONLY, :RISK_ONLY, :Q_LINEAR_PLUS_I, :NO_KLIN, :CURIOSITY_ERR, :NAIVE_ONLINE, :FIXED_WEIGHT,
                 :ALWAYS_ALL, :ALWAYS_REST, :WAKE_BANDIT, :YOKED)
inr(x, lo, hi) = !isnan(x) && lo <= x <= hi
function predictions(RS, rho_star, G)
    F, Rv = RS[:FWD], RS[:REV]
    both(f) = f(F, :FWD) && f(Rv, :REV)
    pk(side, f, r) = side === :FWD ? f : r
    P = Pair{String,Bool}[]
    push!(P, "P1" => G.both["G1.1"])
    push!(P, "P2" => G.both["G1.2"])
    push!(P, "P3" => rho_star == 20)
    push!(P, "P4" => both((R, s) -> ((lo, hi) = pk(s, (61, 72), (56, 69)); lo <= alive_n(R[:AT6_CORE]) <= hi)))
    push!(P, "P5" => both((R, s) -> ((lo, hi) = pk(s, (0.74, 0.85), (0.70, 0.82)); inr(l1_itt(R[:AT6_CORE]), lo, hi))))
    push!(P, "P6" => both((R, s) -> ((lo, hi) = pk(s, (0.72, 0.93), (0.70, 0.89)); inr(ph4_rate(R[:AT6_CORE]), lo, hi))))
    push!(P, "P7" => both((R, s) -> ((lo, hi) = pk(s, (0.89, 1.00), (0.79, 0.93)); inr(ph5_rate(R[:AT6_CORE]), lo, hi))))
    push!(P, "P8" => both((R, s) -> ((lo, hi) = pk(s, (0.12, 0.24), (0.12, 0.24)); inr(tv_alive(R[:AT6_CORE]), lo, hi))))
    push!(P, "P9" => both((R, s) -> inr(tv_alive(R[:CURIOSITY_ERR]), 0.55, 0.75)))
    push!(P, "P10" => both((R, s) -> all(g -> alive_n(R[g]) <= 2, FIXED11)))
    push!(P, "P11" => both((R, s) -> ((lo, hi, lmax) = pk(s, (51, 72, 15), (55, 68, 10)); p = pair(R, :SPLIT_WALLET);
                                      lo <= p.wins <= hi && p.losses <= lmax)))
    push!(P, "P12" => both((R, s) -> ((lo, hi) = pk(s, (46, 64), (40, 60)); lo <= g4_count(R) <= hi)))
    push!(P, "P13" => both((R, s) -> le_frac(mis_c(R[:AT6_CORE]), (5, 100))))
    push!(P, "P14" => G.both["G2.2"])
    push!(P, "P15" => G.both["G3.1"])
    push!(P, "P16" => G.both["G3.2"])
    push!(P, "P17" => G.both["G3.4"])
    push!(P, "P18" => G.both["G3.5"] && both((R, s) -> alive_n(R[:YOKED]) <= 3))
    push!(P, "P19" => both((R, s) -> inr(l1_set(R[:YOKED]), 0.45, 0.55)))
    P   # P20 は DEV では dev_pass.stamp の発行後、EVAL では EVAL_PASS で判定する（say_p20）
end

function report_side(R, side, rho_star)
    n = length(R[:AT6_CORE])
    say("== ", side, " (N = ", n, ", rho_star = ", rho_star, ") ==")
    for g in C.ALL_GROUPS
        v = R[g]
        say(@sprintf("  %-16s alive %2d/%d  medE %8.1f  L1(ITT) %.4f  L1(settled) %.4f  Ph4 %.4f  Ph5 %.4f  tv_alive %.4f  TV(ITT) %.4f  mis %.4f  dropM1 %5d  tau0 %3d  act %s",
                     g, alive_n(v), n, medE(v), l1_itt(v), l1_set(v), ph4_rate(v), ph5_rate(v), tv_alive(v), tv_rate(v), mis_rate(v),
                     sum(x -> x.n_dropped, v), sum(x -> x.n_tau0, v), string(Tuple(sum(x.nact[k] for x in v) for k in 1:4))))
    end
    say("-- G2.2 paired terminal effective E (AT6_CORE vs control): wins / losses / ties, one-sided exact sign test p --")
    for g in C.CONTROLS
        p = pair(R, g)
        say(@sprintf("  %-16s %2d / %2d / %2d  p = %.3e  %s  Bonferroni(0.01/12) %s  (0.01/24) %s", g, p.wins, p.losses, p.ties, p.p,
                     p.wins > p.losses && p.p < 0.01 ? "PASS" : "FAIL", p.p < 0.01 / 12 ? "yes" : "no", p.p < 0.01 / 24 ? "yes" : "no"))
    end
    sw = R[:SPLIT_WALLET]
    ex = [x for x in sw if !x.alive && x.E_act_end <= 0]
    say("SPLIT_WALLET deaths by E_act exhaustion: ", length(ex), "/", length(sw), "; stranded E_info at death: median ",
        median_(Float64[x.E_info_end for x in ex]), ", max ", isempty(ex) ? 0 : maximum(x -> x.E_info_end, ex))
    say("G4 seeds: ", g4_count(R), "/", n, "  YOKED settled-only L1 = ", r4(l1_set(R[:YOKED])), " (audit 0.45..0.55)",
        "  AT6_CORE misattributed settlements ", sum(x -> x.n_mis, R[:AT6_CORE]), "/", sum(x -> x.n_settled, R[:AT6_CORE]), " (audit <= 5%)")
end
report(RS, rho_star) = (for s in SIDES; report_side(RS[s], s, rho_star); end)

function judge(RS, rho_star; unit_pass::Bool, u4_cal::Bool)
    G = gates(RS; unit_pass = unit_pass, u4_cal = u4_cal)
    for k in GATE_ORDER
        say(rpad(k, 5), " ", G.both[k] ? "PASS" : "FAIL", "  (FWD ", G.side[:FWD][k] ? "PASS" : "FAIL", ", REV ", G.side[:REV][k] ? "PASS" : "FAIL", ")")
    end
    np = 0
    P = predictions(RS, rho_star, G)
    for (k, v) in P
        say(rpad(k, 4), " ", v ? "hit" : "MISS")
        np += v
    end
    say("gates ", count(k -> G.both[k], GATE_ORDER), "/", length(GATE_ORDER), " PASS (both sides); predictions P1..P19 ", np, "/", length(P), " hit")
    (pass = all(k -> G.both[k], GATE_ORDER), np = np)
end
# P20: DEV は DEV_PASS かつ dev_pass.stamp が出たこと（発行後に判定）、EVAL は EVAL_PASS
function say_p20(j, hit)
    say("P20  ", hit ? "hit" : "MISS")
    say("predictions ", j.np + hit, "/20 hit")
end
# ======================================================================
# §2.3 U4 粗信号抜道プローブ（全候補歩: target_active かつ valid[2] の全歩。行動前の粗信号＋窓齢だけから target_sign を当てる）
# ======================================================================
function probe_samples(band, side::Symbol; truth::Bool = false)
    X, Y, S = Vector{Vector{Float64}}(), Int[], Int[]
    for (si, seed) in enumerate(band)
        fr = stream_for(make_streams(seed), side, :AT6_CORE)
        # 窓齢: 粗信号だけで再現した M1 立上り（コアと同じラッチ規則）からの歩数（上限 9、立上りなしは 9）
        age = zeros(Int, length(fr)); armed = true; last_e = -100
        for t in eachindex(fr)
            c = fr[t].core
            c.valid[1] && c.wake[1] >= 2 && armed && (last_e = t)
            age[t] = min(9, t - last_e)
            c.valid[1] && (armed = c.wake[1] < 2)
        end
        for t in eachindex(fr)
            ef = fr[t]
            (ef.target_active && ef.core.valid[2]) || continue
            x = Float64[]
            for lag in 0:C.LAG_MAX
                u = t - lag
                c = u >= 1 ? fr[u].core : nothing
                push!(x, c === nothing ? 0.0 : c.wake[1]); push!(x, c === nothing ? 0.0 : c.wake[2])
                push!(x, c === nothing ? 0.0 : Float64(c.valid[1])); push!(x, c === nothing ? 0.0 : Float64(c.valid[2]))
            end
            push!(x, age[t])
            if truth
                v = ef.core.x2
                en = sqrt(v[1]^2 + v[2]^2 + v[3]^2 + v[4]^2)
                append!(x, en > 1e-12 ? [v[i] / en for i in 1:4] : zeros(4))
            end
            push!(X, x); push!(Y, ef.target_sign); push!(S, si)
        end
    end
    X, Y, S
end
function solve!(A::Matrix{Float64}, b::Vector{Float64})
    n = length(b)
    for c in 1:n
        p = c
        for r in c+1:n
            abs(A[r, c]) > abs(A[p, c]) && (p = r)
        end
        if p != c
            for j in 1:n; A[c, j], A[p, j] = A[p, j], A[c, j]; end
            b[c], b[p] = b[p], b[c]
        end
        for r in c+1:n
            f = A[r, c] / A[c, c]
            for j in c:n; A[r, j] -= f * A[c, j]; end
            b[r] -= f * b[c]
        end
    end
    x = zeros(n)
    for r in n:-1:1
        s = b[r]
        for j in r+1:n; s -= A[r, j] * x[j]; end
        x[r] = s / A[r, r]
    end
    x
end
function ridge_acc(Xtr, Ytr, Xva, Yva; lam = 1.0)
    d = length(Xtr[1]) + 1
    A = zeros(d, d); b = zeros(d)
    for (x, y) in zip(Xtr, Ytr)
        z = vcat(1.0, x)
        for i in 1:d
            b[i] += z[i] * y
            for j in 1:d; A[i, j] += z[i] * z[j]; end
        end
    end
    for i in 1:d; A[i, i] += lam; end
    w = solve!(A, b)
    ok = 0
    for (x, y) in zip(Xva, Yva)
        s = w[1]
        for i in eachindex(x); s += w[i + 1] * x[i]; end
        ok += (s >= 0.0 ? 1 : -1) == y
    end
    ok / length(Yva)
end
# k-NN（k = 15）。k 番目の距離と同距離の点はすべて投票に入れ（離散特徴の同点を順序で切らない）、票が割れたら +1
function knn_acc(Xtr, Ytr, Xva, Yva; k = 15)
    ok = 0
    d2 = zeros(length(Xtr))
    for (x, y) in zip(Xva, Yva)
        for j in eachindex(Xtr)
            s = 0.0
            xt = Xtr[j]
            for i in eachindex(x); s += (x[i] - xt[i])^2; end
            d2[j] = s
        end
        dk = partialsort(d2, k)
        vote = 0
        for j in eachindex(Xtr)
            d2[j] <= dk && (vote += Ytr[j])
        end
        ok += (vote >= 0 ? 1 : -1) == y
    end
    ok / length(Yva)
end
function u4_probe(band, side::Symbol)
    nh = length(band) ÷ 2
    out = Dict{Symbol,Float64}()
    for truth in (false, true)
        X, Y, S = probe_samples(band, side; truth = truth)
        tr = findall(<=(nh), S); va = findall(>(nh), S)
        rk = truth ? :ridge_true : :ridge
        kk = truth ? :knn_true : :knn
        out[rk] = ridge_acc(X[tr], Y[tr], X[va], Y[va])
        out[kk] = knn_acc(X[tr], Y[tr], X[va], Y[va])
        out[truth ? :n_true : :n] = length(Y)
        out[truth ? :pos_frac_true : :pos_frac] = count(==(1), Y[va]) / length(va)
    end
    # 必須の合否は粗信号＋窓齢だけのプローブ。真の M2 特徴の正の対照は診断の開示だけ（diag_pos_acc）
    out[:pass] = (0.44 <= out[:ridge] <= 0.56 && 0.44 <= out[:knn] <= 0.56) ? 1.0 : 0.0
    out[:diag_pos_acc] = min(out[:ridge_true], out[:knn_true])
    out
end
u4_both(band) = Dict(s => u4_probe(band, s) for s in SIDES)
u4_pass(o) = all(s -> o[s][:pass] == 1.0, SIDES)
say_u4(o, label) = say("  U4 ", label, ": samples ", Int(o[:n]), " (val +1 share ", r4(o[:pos_frac]), "), coarse+age ridge ", r4(o[:ridge]), " / kNN ", r4(o[:knn]),
                       " (must be 0.44..0.56); diagnostic only (not gated): positive control with true M2 features ridge ", r4(o[:ridge_true]), " / kNN ", r4(o[:knn_true]),
                       ", diag_pos_acc ", r4(o[:diag_pos_acc]))
# ---- 凍結の照合・O_EXCL の印（run_at5_r2_real.jl の型を踏襲） ----
digest(path) = bytes2hex(open(sha256, path))
function verify_manifest(body::AbstractString; root = ROOT, spec = SPEC, repo = REPO)
    found = Set{String}()
    for line in split(body, '\n')
        isempty(strip(line)) && continue
        startswith(strip(line), "#") && continue
        m = match(r"^([a-fA-F0-9]{64})\s+\*?(.+)$", line)
        m === nothing && error("invalid SHA-256 line")
        name = basename(m[2])
        name in found && error("duplicate entry: $name")
        path = name in FILES ? joinpath(root, name) : name == basename(spec) ? spec : error("unknown entry: $name")
        normpath(joinpath(repo, m[2])) == normpath(path) || error("path mismatch: $(m[2])")
        lowercase(m[1]) == digest(path) || error("digest mismatch: $name")
        push!(found, name)
    end
    (all(in(found), FILES) && basename(spec) in found) || error("incomplete freeze")
    length(found)
end
# 凍結ファイルは 1 回だけ読み、同じバイト列 raw で 照合・ダイジェスト を行う（読み直しの隙を作らない）。
# 記載ハッシュは ① ディスク上の実体（verify_manifest）と ② 起動時に読んで実行中のコア・ランナーのバイト列の両方に一致すること
function manifest_sha(body::AbstractString, name)
    for line in split(body, '\n')
        m = match(r"^([a-fA-F0-9]{64})\s+\*?(.+)$", line)
        m !== nothing && basename(m[2]) == name && return lowercase(m[1])
    end
    error("no entry for $name")
end
function verify_freeze(path = FREEZE; root = ROOT, spec = SPEC, repo = REPO, hook = nothing,
                       core_sha = CORE_BOOT_SHA, runner_sha = RUNNER_BOOT_SHA)
    isempty(runner_sha) && error("direct launch refused: start cal / dev / eval via the single-read boot (Main.AT6_BOOT_RUNNER_SHA unset)")
    isfile(path) || error("freeze file missing: $path")
    raw = read(path)
    body = String(copy(raw))
    n = verify_manifest(body; root = root, spec = spec, repo = repo)
    n == 4 || error("freeze check failed: $n/4 entries")
    manifest_sha(body, "at6_persistent_core.jl") == core_sha || error("running at6_persistent_core.jl differs from the freeze")
    manifest_sha(body, "run_at6.jl") == runner_sha || error("running run_at6.jl differs from the freeze")
    say("freeze ", basename(path), ": 4/4 OK on disk, running core / runner bytes match")
    hook === nothing || hook()
    bytes2hex(sha256(raw))
end
function excl_stamp!(dir, name, body)
    io = try
        Base.Filesystem.open(joinpath(dir, name), Base.Filesystem.JL_O_CREAT | Base.Filesystem.JL_O_EXCL | Base.Filesystem.JL_O_WRONLY, 0o644)
    catch err
        err isa Base.IOError && error("$name already exists (O_EXCL)")
        rethrow()
    end
    write(io, body); close(io)
    true
end
# cal_done.stamp の中身: CAL の全段（掃引・U4・感度）の完了、ρ*、CAL 上の U4 の合否、凍結マニフェストの SHA-256
cal_body(rho, u4; freeze = FREEZE, fd = digest(freeze)) =
    string("CAL_DONE\n", "rho_star ", rho, "\n", "u4_cal ", u4 ? "PASS" : "FAIL", "\n", basename(freeze), " ", fd, "\n")
verify_unchanged_freeze(fd; path = FREEZE, verify = verify_freeze) =
    (verify(path) == fd || error("freeze changed during the run: stamp refused"); true)
take_snap(fd; root = ROOT) = (core = digest(joinpath(root, "at6_persistent_core.jl")), run = digest(joinpath(root, "run_at6.jl")), fd = fd)
function issue_cal_done!(dir, rho, u4, fd; freeze = FREEZE, verify = verify_freeze)
    verify_unchanged_freeze(fd; path = freeze, verify = verify)
    excl_stamp!(dir, CAL_DONE, cal_body(rho, u4; freeze = freeze, fd = fd))
end
# DEV・EVAL の入口: cal_done.stamp の存在・凍結ハッシュ一致・ρ* の検証（cal_rho_star.txt があれば同値も照合）
function read_cal(dir = OUT; freeze = FREEZE)
    p = joinpath(dir, CAL_DONE)
    isfile(p) || error("out/$CAL_DONE missing: CAL not completed")
    s = read(p, String)
    m = match(r"^CAL_DONE\nrho_star (\d+)\nu4_cal (PASS|FAIL)\n", s)
    m === nothing && error("out/$CAL_DONE malformed")
    ρ = parse(Int, m[1]); u4 = m[2] == "PASS"
    ρ in RHO_GRID || error("bad rho_star in $CAL_DONE")
    s == cal_body(ρ, u4; freeze = freeze) || error("out/$CAL_DONE does not match the current freeze")
    q = joinpath(dir, RHO_FILE)
    isfile(q) && strip(read(q, String)) != "rho_star = $ρ" && error("out/$RHO_FILE disagrees with $CAL_DONE")
    (rho = ρ, u4 = u4)
end
pass_body(rho; root = ROOT, freeze = FREEZE, snap = take_snap(digest(freeze); root = root)) =
    string("DEV_PASS\n", "at6_persistent_core.jl ", snap.core, "\n", "run_at6.jl ", snap.run, "\n",
           basename(freeze), " ", snap.fd, "\n", "rho_star ", rho, "\n")
function issue_dev_pass!(dir, rho, snap; root = ROOT, freeze = FREEZE, verify = verify_freeze)
    verify_unchanged_freeze(snap.fd; path = freeze, verify = verify)
    take_snap(snap.fd; root = root) == snap || error("implementation changed during DEV: dev_pass.stamp refused")
    excl_stamp!(dir, DEV_PASS, pass_body(rho; root = root, freeze = freeze, snap = snap))
end
dev_guard(dir) = (isfile(joinpath(dir, "dev.log")) && error("out/dev.log exists: DEV already run (one-shot)");
                  isfile(joinpath(dir, EVAL_STARTED)) && error("eval_started.stamp exists"); true)
function eval_guard(dir; root = ROOT, freeze = FREEZE)
    isfile(joinpath(dir, "eval.log")) && error("out/eval.log exists: EVAL already run (one-shot)")
    p = joinpath(dir, DEV_PASS)
    isfile(p) || error("dev_pass.stamp missing: EVAL locked")
    c = read_cal(dir; freeze = freeze)
    read(p, String) == pass_body(c.rho; root = root, freeze = freeze) || error("dev_pass.stamp does not match the current files / freeze / rho_star")
    c
end
function rejects(f)
    try
        f()
    catch err
        (err isa ErrorException || err isa AssertionError || err isa ArgumentError) || rethrow()
        return true
    end
    false
end

# G1.2 のユニット試験 U1〜U8
# ======================================================================
mutable struct Tally; n::Int; fail::Int; end
const TL = Tally(0, 0)
function ok!(name, cond)
    TL.n += 1
    cond === true || (TL.fail += 1)
    say(cond === true ? "  ok   " : "  FAIL ", name)
    cond === true
end
# 既存の正規凍結マニフェスト 35 件（明示固定、計 177 項目。run_at5_r2_real.jl の U7 の 34 件 173 項目＋freeze-at5-r2-real-core.txt の 4 項目）
const LEGACY_FREEZES = (   # (マニフェスト, 項目数, マニフェスト自身の基準 SHA-256)
    ("freeze-ubm-0a.txt", 4, "caf3f73643706790fc8dfa35676186d9c9f97c63ddd75d2f706375d37930dc12"),
    ("freeze-ubm-0b.txt", 6, "8cf95a10794d78b04e2e35e5426959e9c20d9eea2baa1389324b50b315b055c0"),
    ("freeze-ubm-1a.txt", 4, "12a4686984321635ee7e263fbf3c0a8acfd89002aaf0dbc63307a4f557f92318"),
    ("freeze-ubm-1a-r2.txt", 4, "20d1daa3ef330025d3c2dde6b3d92e9acac9d2aef1dfdf6de2e6c8bea04bfd7b"),
    ("freeze-ubm-1a-r3.txt", 4, "0ff02a6faee86c62a2d4ed9b94370d61e36af99a69e460d633e2eeb2919a7cf5"),
    ("freeze-ubm-1b.txt", 6, "16c5e1bbc9aa82ba08cdceeeafb2e6bfbd12435400bfe4deed49e61cf7d45192"),
    ("freeze-ubm-2.txt", 7, "c0f6b5a3cfaed5bcdb96ec21838b3aaf91e3c8b1818ae2ba94d6a03955a89bf8"),
    ("freeze-ubm-2r2.txt", 8, "2605cb4f827b5c86218cf6f601e7bac549174a260f6993de14b3b84bbd2731b4"),
    ("freeze-ubm-3-dev.txt", 9, "6a5167b2ab504bcb848d3be7b8fa820b74ecb22546bea594d8a0688de98196a0"),
    ("freeze-ubm-4-dev.txt", 9, "d4618a6dadd1163f786461be756ac9bfad75441dcfa14a86cc0134ac0921d7e0"),
    ("freeze-ubm-4r2-dev.txt", 9, "47de5cc1137f191b75af13023cd6081c146bd5e002004069506b6208f190222f"),
    ("freeze-ubm-4r3-dev.txt", 9, "598ff2be4d2795f6b4d814700e3d410dca68262768ed37296293817f375ebf27"),
    ("freeze-ubm-4r3-eval.txt", 10, "771ac66c8c4069f648fb2b00c534d63dd5b3b1e33a0df894ace67bbd4a3e317d"),
    ("freeze-aue-u1.txt", 4, "05081e7be48892d5e84400442e4a79327cb5a93f44186d8cdb89b013bc1be7e1"),
    ("freeze-aue-u1r2.txt", 4, "3f416d3d2b30b0f914295dff6e4f3175bbe36a3c3984ce2abe457187b834b31e"),
    ("freeze-aue-u1v2.txt", 4, "b983ece2e3f64b198df8a6a28ef8ec4e5882defcd50afab4a7f8c650af2585dd"),
    ("freeze-aue-u1v3.txt", 4, "2a7bf6778d9684ee04870f5ce88e65580b7482184708c4b78a5cc886cbdde0d8"),
    ("freeze-aue-u1v3r2.txt", 4, "2138a9b99cd5eb7fa2fa94e2d6cd5716ab32f64c75eabc2b3348275a7541bfc3"),
    ("freeze-aue-u1v4.txt", 4, "7dc8c8eeb4aad970fa6679418429ceeb06e339374c5b53a6e01991748943c480"),
    ("freeze-at1-pre.txt", 4, "d9b7e67db7c44e8f7d008cf674d8fcc029c869a74d62093fdcbb88862418de03"),
    ("freeze-at1-pre-r2.txt", 4, "0f112ec3686fce650d6d5330d5e18fe2842def013a559d17e828e85430657218"),
    ("freeze-at1-single-wallet.txt", 4, "bf2a9a19b0c77fdb8f1d3747e2d92f071a93482c2403cb1f95e83407551c3e71"),
    ("freeze-at1-r2-single-wallet.txt", 4, "f21b5025b035d75bc9a90a2c0b2d12d60e66deea7451e5ae06cf6e2bd3a14ce6"),
    ("freeze-at2-pre-cpc.txt", 4, "49b0d989f2e315e027984bd46594a6534be4b95759b9fcbf5d0633cf4f839726"),
    ("freeze-at2-single-wallet.txt", 4, "220df780df100ffd0814ae0418974218d8270bf2fec04bfd282841414b901f25"),
    ("freeze-at2-r2-single-wallet.txt", 4, "96786316599a53afa841d0b59e554aeb0cca59acdb9ee1524a8ba38dd5548b6a"),
    ("freeze-at3-pre-nonopt.txt", 4, "14155aa9f3b4cb2b2c3d3b9210836a1825fb81d62d657d0b2725463c628d79c0"),
    ("freeze-at3-pre-r2-nonopt.txt", 4, "d6aa3c580af2bd97c0e2f139a32183ab390cc355023e37d89b4df60f22168c05"),
    ("freeze-at3-single-wallet.txt", 4, "077d9fd80afef663bff2917e0d5932186e7ae548626cd0fe1972b6dd618291ac"),
    ("freeze-at3b-continual-trace.txt", 4, "51c38e8fae54a325ecbc40ff09ae390ae20b07e1039854806ef1db6d4f840a97"),
    ("freeze-at3b-r2-continual-trace.txt", 4, "758c82c80d8ec9f8fdc6d6216fd0710510c0efd5d11fb77fdc3c86e495c85e6f"),
    ("freeze-at4-efe-continual.txt", 4, "5bdf33dd9f3b18706a02c9ef2741e83ed2b45e8e23f364fab767c3c34e037807"),
    ("freeze-at4-r2-efe-continual.txt", 4, "826c7afcfb22828ffc9f4ba42776ee16fa4d8f8cf7cfdbe15b8908572fe3d389"),
    ("freeze-at5-real-core.txt", 4, "05429c3fb0ed8562f04f783103ac4c06ae1e572d876c16bb78f85ba728dbe87d"),
    ("freeze-at5-r2-real-core.txt", 4, "297f4404e2fccf685a0ebdce67a11269fa2df661bb1ba5b6a208c8ff3c0f2977"))
const LEGACY_TOTAL = 177
const N_LEGACY = 35

ci_with(ci::CoreInput; t = ci.t, wake = ci.wake, x1 = ci.x1, x2 = ci.x2, valid = ci.valid, env_stress = ci.env_stress, storm_ratio = ci.storm_ratio) =
    CoreInput(t, ci.dt_ms, wake, x1, x2, valid, env_stress, storm_ratio)
ef_with(ef::EvalFrame, ci::CoreInput) = EvalFrame(ci, ef.target_active, ef.target_sign, ef.is_tv_step, ef.regime_id, ef.wave_id, ef.m1_event_id, ef.m2_event_id, ef.m2_wave_id)
quiet(t; stress = 1.0, storm = 0.0, wake = (0, 0), x1 = (0.1, 0.2, -0.1, 0.05), x2 = (0.1, 0.1, 0.1, 0.1), valid = (true, true)) =
    CoreInput(t, 1000, wake, x1, x2, valid, stress, storm)
tvframe(t; storm = 0.0) = EvalFrame(quiet(t; wake = (2, 0), x1 = (1.8, 1.2, 1.2, 1.2), storm = storm), false, 0, true, 1, 1, 0, 0, 1)
function set_wallet!(a, body; info = nothing)
    a.E_body = Int64(body); a.E_diss = Int64(0); a.E_env = C.TOTAL_E - a.E_body
    if a.split
        a.E_info = Int64(info === nothing ? body ÷ 2 : info); a.E_act = a.E_body - a.E_info
    end
    a
end
function open_win!(a, t0; slot = 1, p = 0.9, f = (0.5, 0.5, 0.5, 0.5))
    a.win_active = true; a.win_open = t0; a.win_expire = t0 + (a.fixed_lag ? C.FIXED_LAG : C.LAG_MAX)
    a.win_slot = slot; a.win_f1 = f; a.win_p = p; a.win_all_valid = true; a.win_saw_m2_edge = false
    a
end
blank(g) = RunRes(g, true, 1000, 0, 0, 0, 0, 0, 0, 10, 8, 10, 1, true, 0, 0, 0, 0, 0, 0, 0, 0, zeros(Int, 4))
bits4(f) = map(x -> reinterpret(UInt64, x), f)
const M1X = (1.8, 2.3, 1.3, -1.3)          # C1 型の M1 精密特徴
const M2P, M2N = (0.1, 1.8, 1.8, 0.0), (0.1, 1.8, -1.8, 0.0)
const COST_ALL, COST_A2, COST_REST = Int64(212), Int64(62), Int64(2)   # stress 1.0、hm = true

function unit_checks(; expect_unfrozen::Bool = true)
    TL.n = 0; TL.fail = 0
    U = Dict{String,Any}()
    say("AT6 unit checks (spec r1.0). phenomenal_claim = ", C.phenomenal_claim)
    ok!("13 groups / 12 controls", length(C.ALL_GROUPS) == 13 && length(C.CONTROLS) == 12 && !(:AT6_CORE in C.CONTROLS))
    ok!("constants as in spec §1.2 / §1.3",
        C.TOTAL_E === Int64(10_000_000) && C.E_INIT === Int64(36_000) && C.BASE_SUPPLY === Int64(0) && (C.LAG_MIN, C.LAG_MAX, C.FIXED_LAG) == (1, 8, 4) &&
        (C.C_REST, C.C_MEM_SLOT, C.C_A1, C.C_A2, C.C_ALL) === (Int64(1), Int64(1), Int64(150), Int64(60), Int64(210)) &&
        C.BONUS_SCALE === 1500.0 && C.C_WRONG_PEN === Int64(1600) && C.ELL_S === 0.6931471805599453 && (C.K_SLOTS, C.FIFO_PER_SLOT) == (6, 8) &&
        (C.K_LIN, C.W_SURV, C.E_REF, C.TAU_SURV, C.W_SAL, C.W_NOV) === (0.00045, 22.0, 19000.0, 2800.0, 1.35, 4.20))
    ok!("action_cost: REST/A1/A2/ALL at stress 1 = 2/152/62/212 (hm), 1/151/61/211 (no hm); stress 32.5 REST = 33 (round half even 32 + 1), A1 = 419 (32 + 386 + 1)",
        [C.action_cost(a, 1.0, true) for a in 0:3] == [2, 152, 62, 212] && [C.action_cost(a, 1.0, false) for a in 0:3] == [1, 151, 61, 211] &&
        C.action_cost(0, 32.5, true) == 33 && C.action_cost(1, 32.5, true) == 32 + 386 + 1 &&
        C.has_mem(:AT6_CORE) && !C.has_mem(:FIXED_WEIGHT) && !C.has_mem(:WAKE_BANDIT) && !C.has_mem(:ALWAYS_REST))

    # ---------------- U1 ----------------
    say("U1: Int64 3-pool conservation, SPLIT identity, absorbing death at ① / ④ / ⑧ (seeds ", first(U1_BAND), "..", last(U1_BAND), " x 13 groups x FWD/REV; SPLIT rho 10/50/90)")
    u1 = Bool[]
    nrun = 0; bad = 0; deaths = 0
    for seed in U1_BAND
        st = make_streams(seed)
        for s in SIDES, g in C.ALL_GROUPS, ρ in (g === :SPLIT_WALLET ? (10, 50, 90) : (50,))
            r = run_group(g, stream_for(st, s, g); rho = ρ).res
            nrun += 1; deaths += !r.alive
            (r.viol == 0 && r.revive == 0 && r.split_bad == 0) || (bad += 1)
        end
    end
    push!(u1, ok!("all steps: E_env + E_body + E_diss == TOTAL_E, all >= 0, no revival, SPLIT E_info + E_act == E_body ($nrun runs, $deaths deaths)", bad == 0))
    a = set_wallet!(C.make_agent(:AT6_CORE), 5)
    o = C.step_agent!(a, quiet(10; storm = 1.0))
    push!(u1, ok!("① storm death: E_body 5, storm 1.0 -> dead before acting (ACT_REST, alive_pre_act = false), conserved",
                  !a.alive && !o.alive && !o.alive_pre_act && o.act == C.ACT_REST && a.E_body == 0 && wallet_ok(a)))
    h0 = C.state_hash(a)
    o2 = C.step_agent!(a, quiet(11; wake = (2, 2)))
    push!(u1, ok!("after death: ACT_REST, alive = alive_pre_act = false, state hash unchanged (no revival)",
                  o2.act == C.ACT_REST && !o2.alive && !o2.alive_pre_act && C.state_hash(a) == h0))
    a = open_win!(set_wallet!(C.make_agent(:ALWAYS_ALL), COST_ALL), 9)
    w0 = copy(a.w); env0 = a.E_env
    o = C.step_agent!(a, quiet(10; wake = (0, 2), x2 = M2P))
    push!(u1, ok!("④ cost death on a would-be hit (E_body = cost 212, due window, correct M2): dead, alive_pre_act = true, no settlement / learning / supply",
                  !a.alive && o.alive_pre_act && !o.settled && o.bonus == 0 && a.n_law[1] == 0.0 && a.n_assoc[1] == 0.0 && a.w == w0 &&
                  a.E_env == env0 && a.norm2.n == 0 && a.win_active && a.E_body == 0 && wallet_ok(a)))
    a = open_win!(set_wallet!(C.make_agent(:ALWAYS_ALL), COST_ALL + 1), 9)
    o = C.step_agent!(a, quiet(10; wake = (0, 2), x2 = M2P))
    bon = floor(Int64, 1500.0 * max(0.0, C.ELL_S + log(0.9)))
    push!(u1, ok!("negative control: E_body 213 -> settles the hit (bonus $bon), alive, n_law = 1",
                  a.alive && o.settled && o.bonus == bon && a.E_body == 1 + bon && a.n_law[1] == 1.0 && !a.win_active && wallet_ok(a)))
    a = open_win!(set_wallet!(C.make_agent(:ALWAYS_ALL), COST_ALL + 1000), 9)
    env0 = a.E_env
    o = C.step_agent!(a, quiet(10; wake = (0, 2), x2 = M2N))
    push!(u1, ok!("⑧ penalty death: E_body 1212, wrong settlement (pen 1600) -> dead, alive_pre_act = true, no supply (E_env unchanged), conserved",
                  !a.alive && o.alive_pre_act && o.settled && o.pen == 1600 && o.bonus == 0 && a.E_env == env0 && a.E_body == 0 &&
                  a.E_diss == COST_ALL + 1000 && wallet_ok(a)))
    nsp = 0; badsp = 0; npen = 0
    for body in (1, 2, 3, 7, 62, 212, 213, 1601, 2000), frac in (0.0, 0.3, 0.5, 1.0), storm in (0.0, 1e-9, 0.25, 0.5, 0.6, 0.999, 1.0, 1.5), due in (false, true)
        s = set_wallet!(C.make_agent(:SPLIT_WALLET; rho = 50), body; info = round(Int, body * frac))
        due && open_win!(s, 9; p = 0.99)
        o = C.step_agent!(s, quiet(10; storm = storm, wake = due ? (0, 2) : (0, 0), x2 = M2N))
        npen += o.pen > 0
        nsp += 1; (wallet_ok(s) && split_ok(s) && (s.alive == (s.E_body > 0 && s.E_act > 0))) || (badsp += 1)
    end
    push!(u1, ok!("SPLIT_WALLET grid ($nsp cases: E_body 1..2000, E_info share 0..1, storm 0..1.5, due wrong answer; penalty hit in $npen): pools exact, death iff E_body <= 0 or E_act <= 0",
                  badsp == 0 && npen > 0))
    s = set_wallet!(C.make_agent(:SPLIT_WALLET; rho = 50), 492; info = 490)
    o = C.step_agent!(s, quiet(10))
    push!(u1, ok!("no borrowing: E_info 490 / E_act 2, REST cost 2 from E_act only -> E_act 0, dead, E_info 490 kept",
                  o.act == C.ACT_REST && !s.alive && s.E_act == 0 && s.E_info == 490 && s.E_body == 490 && s.E_diss == 2 && wallet_ok(s) && split_ok(s)))
    s = open_win!(set_wallet!(C.make_agent(:SPLIT_WALLET; rho = 50), 1010; info = 1000), 9; p = 0.99)
    o = C.step_agent!(s, quiet(10; wake = (0, 2), x2 = M2N))
    push!(u1, ok!("no borrowing: E_act 10 < A2 cost 62 -> ACT_A2 never chosen (chose $(o.act))", o.act != C.ACT_A2 && wallet_ok(s) && split_ok(s)))
    s = open_win!(set_wallet!(C.make_agent(:SPLIT_WALLET; rho = 50), 1100; info = 1000), 9; p = 0.99)
    o = C.step_agent!(s, quiet(10; wake = (0, 2), x2 = M2N))
    att1o = o.act == C.ACT_A1 || o.act == C.ACT_ALL
    push!(u1, ok!("no borrowing: penalty 1600 taken from E_act only (act $(o.act), pen $(o.pen)) -> E_act 0, dead, E_info kept",
                  o.pen == 1600 && s.E_act == 0 && !s.alive && s.E_info == 1000 - (att1o ? C.action_cost(o.act, 1.0, true) : 0) && s.E_body == s.E_info &&
                  wallet_ok(s) && split_ok(s)))
    s1 = set_wallet!(C.make_agent(:SPLIT_WALLET; rho = 20), 5000; info = 1000)
    s2 = set_wallet!(C.make_agent(:SPLIT_WALLET; rho = 80), 5000; info = 4000)
    s3 = set_wallet!(C.make_agent(:SPLIT_WALLET; rho = 50), 900; info = 900); s3.alive = false
    Rt = Dict(:AT6_CORE => [blank(:AT6_CORE)], :SPLIT_WALLET => [blank(:SPLIT_WALLET)])
    Rt[:AT6_CORE][1].E_end = eff_E(s1); Rt[:SPLIT_WALLET][1].E_end = eff_E(s2)
    pt = pair(Rt, :SPLIT_WALLET)
    push!(u1, ok!("SPLIT effective terminal E = E_info + E_act while alive (allocation-independent tie 5000 vs 5000), 0 when dead (stranded E_info 900 -> 0)",
                  split_ok(s1) && split_ok(s2) && eff_E(s1) == eff_E(s2) == 5000 && pt.ties == 1 && pt.wins == 0 && pt.losses == 0 && eff_E(s3) == 0))
    U["U1"] = all(u1)

    # ---------------- U2 ----------------
    say("U2: future-leak 0 (frames t > t0 replaced, t0 in {450, 1345, 2000}), unselected-modality non-leakage, FWD/REV wave transport")
    u2 = Bool[]
    nsame = 0; ncmp = 0; nneg = 0; nnegok = 0
    junk = MersenneTwister(4242)
    for seed in U1_BAND[1:4]
        st = make_streams(seed)
        for s in SIDES, g in C.ALL_GROUPS
            fr = stream_for(st, s, g)
            base = run_group(g, fr; hashes = true)
            for t0 in (450, 1345, 2000)
                alt = [t <= t0 ? fr[t] : ef_with(fr[t], CoreInput(t, 1000, (rand(junk, 0:3), rand(junk, 0:3)), Tuple(1e6 .* randn(junk, 4)),
                                                                     Tuple(1e6 .* randn(junk, 4)), (rand(junk, Bool), rand(junk, Bool)),
                                                                     0.5 + 40 * rand(junk), rand(junk))) for t in eachindex(fr)]
                b = run_group(g, alt; hashes = true)
                ncmp += 1
                nsame += base.acts[1:t0] == b.acts[1:t0] && base.hashes[1:t0] == b.hashes[1:t0]
                if g === :AT6_CORE && (base.res.t_death == 0 || base.res.t_death > t0)
                    alt2 = copy(alt)
                    alt2[t0] = ef_with(fr[t0], ci_with(fr[t0].core; env_stress = fr[t0].core.env_stress + 1.5))
                    c = run_group(g, alt2; hashes = true)
                    nneg += 1; nnegok += base.hashes[t0 - 1] == c.hashes[t0 - 1] && base.hashes[t0] != c.hashes[t0]
                end
            end
        end
    end
    push!(u2, ok!("acts and state_hash identical on 1..t0 for all $ncmp (seed, side, group, t0) cases", nsame == ncmp))
    push!(u2, ok!("negative control: altering frame t0 itself changes state_hash at t0 ($nnegok/$nneg alive AT6_CORE cases)", nneg > 0 && nnegok == nneg))
    ncase = 0; nid = 0; nneg = 0; nnegok = 0; nskip = 0
    for seed in U1_BAND[1:4]
        st = make_streams(seed)
        for s in SIDES, g in C.ALL_GROUPS
            fr = stream_for(st, s, g)
            base = run_group(g, fr; hashes = true)
            for fill_ in ((1e12, -1e12, 7e11, -3e11), (NaN, NaN, NaN, NaN))
                alt = map(eachindex(fr)) do t
                    act = base.acts[t]; ci = fr[t].core
                    x1 = (act == C.ACT_A1 || act == C.ACT_ALL) ? ci.x1 : fill_
                    x2 = (act == C.ACT_A2 || act == C.ACT_ALL) ? ci.x2 : fill_
                    ef_with(fr[t], ci_with(ci; x1 = x1, x2 = x2))
                end
                b = run_group(g, alt; hashes = true)
                ncase += 1; nid += base.hashes == b.hashes && base.acts == b.acts
            end
            sel = [(base.acts[t] in (C.ACT_A1, C.ACT_ALL) && fr[t].core.valid[1]) || (base.acts[t] in (C.ACT_A2, C.ACT_ALL) && fr[t].core.valid[2]) for t in eachindex(fr)]
            if any(sel)
                alt = [sel[t] ? ef_with(fr[t], ci_with(fr[t].core; x1 = 1.7 .* fr[t].core.x1, x2 = 1.7 .* fr[t].core.x2)) : fr[t] for t in eachindex(fr)]
                b = run_group(g, alt; hashes = true)
                nneg += 1; nnegok += base.hashes != b.hashes
            else
                nskip += 1
            end
        end
    end
    push!(u2, ok!("unselected-modality replacement (extreme and NaN): state_hash and acts bit-identical in $nid/$ncase runs", nid == ncase))
    push!(u2, ok!("negative control: scaling the selected modality changes state_hash in $nnegok/$nneg runs ($nskip never attend)", nneg > 0 && nnegok == nneg))
    same_ef(x, y) = x.core.dt_ms == y.core.dt_ms && x.core.wake == y.core.wake && bits4(x.core.x1) == bits4(y.core.x1) && bits4(x.core.x2) == bits4(y.core.x2) &&
                    x.core.valid == y.core.valid && x.core.env_stress === y.core.env_stress && x.core.storm_ratio === y.core.storm_ratio &&
                    (x.target_active, x.target_sign, x.is_tv_step, x.regime_id, x.wave_id, x.m1_event_id, x.m2_event_id) ==
                    (y.target_active, y.target_sign, y.is_tv_step, y.regime_id, y.wave_id, y.m1_event_id, y.m2_event_id)
    ntr = 0; nst = 0; ncross = 0; ntot_ok = 0; nyk = 0; nev = 0
    for seed in U1_BAND
        st = make_streams(seed)
        F, Rv = st.fwd, st.rev
        lens = [w[2] for w in WAVES]
        offF = cumsum([0; [lens[w] for w in ORDER.FWD]])
        offR = cumsum([0; [lens[w] for w in ORDER.REV]])
        tr = length(F) == length(Rv) == T_STEPS
        for w in 1:5
            iF = findfirst(==(w), ORDER.FWD); iR = findfirst(==(w), ORDER.REV)
            for u in 1:lens[w]
                x = F[offF[iF] + u]; y = Rv[offR[iR] + u]
                tr &= same_ef(x, y) && x.wave_id == w && x.core.t == offF[iF] + u && y.core.t == offR[iR] + u
            end
        end
        ntr += tr
        nst += all(fr -> fr[PH4_START].wave_id == 4 && fr[PH4_START - 1].wave_id != 4 && fr[PH5_START].wave_id == 5 &&
                         fr[PH5_START - 1].wave_id == 4 && all(t -> fr[t].core.t == t, eachindex(fr)), (F, Rv))
        for fr in (F, Rv)
            m1 = Dict(fr[t].m1_event_id => fr[t].wave_id for t in eachindex(fr) if fr[t].m1_event_id != 0)
            for t in eachindex(fr)
                id = fr[t].m2_event_id
                id == 0 && continue
                nev += 1
                (get(m1, id, -1) == fr[t].wave_id && fr[t].target_active) || (ncross += 1)
            end
        end
        tot(fr) = (sum(x -> x.core.env_stress, fr), sum(x -> x.core.storm_ratio, fr), count(x -> x.target_active, fr), count(x -> x.m1_event_id != 0, fr),
                   count(x -> x.is_tv_step, fr), sort([x.target_sign for x in fr if x.target_active]))
        ntot_ok += tot(F) == tot(Rv)
        yk = true
        for (fr, fy) in ((F, st.fwd_y), (Rv, st.rev_y)), t in eachindex(fr)
            b = fr[mod1(t - YOKE_SHIFT, T_STEPS)]; y = fy[t]; a0 = fr[t]
            yk &= y.core.wake == (a0.core.wake[1], b.core.wake[2]) && bits4(y.core.x1) == bits4(a0.core.x1) && bits4(y.core.x2) == bits4(b.core.x2) &&
                  y.core.valid == (a0.core.valid[1], b.core.valid[2]) && y.target_sign == b.target_sign && y.m2_event_id == b.m2_event_id
        end
        nyk += yk
    end
    n8 = length(U1_BAND)
    push!(u2, ok!("FWD = [Ph1|A|B|Ph4|Ph5], REV = [Ph1|B|A|Ph4|Ph5]: every wave block bit-identical after transport ($ntr/$n8 seeds, T = $T_STEPS)", ntr == n8))
    push!(u2, ok!("Ph4 starts at t = 1791 and Ph5 at t = 2151 in both orders ($nst/$n8)", nst == n8))
    push!(u2, ok!("boundary-crossing delayed events = 0 ($nev structural M2 arrivals checked, $ncross crossing)", nev > 0 && ncross == 0))
    push!(u2, ok!("FWD and REV totals identical (sum stress = D(H), storm, revenue opportunities, M1 events, TV steps, target signs) ($ntot_ok/$n8)", ntot_ok == n8))
    push!(u2, ok!("YOKED: M1 channel unchanged, M2 channel = 37-step circular shift ($nyk/$n8)", nyk == n8))
    nbsp = 0; nbB = 0; nyb = 0; nyx = 0
    for seed in U1_BAND
        st = make_streams(seed)
        for fr in (st.fwd, st.rev)
            nbsp += count(x -> x.wave_id == 3 && !x.target_active && x.core.wake[2] >= 2, fr)
            nbB += count(x -> x.wave_id == 3, fr)
        end
        fy = st.fwd_y
        nyb += fy[1791].m2_wave_id == 3 && st.fwd[1791 - YOKE_SHIFT].wave_id == 3 && fy[1791].wave_id == 4
        r1 = run_group(:AT6_CORE, fy).res
        nyx += r1.n_tgt == count(x -> x.target_active && x.m2_wave_id != 3, fy)
    end
    push!(u2, ok!("Wave B carries no non-structural M2 (!target_active && wake[2] >= 2): $nbsp in $nbB Wave B steps", nbB > 0 && nbsp == 0))
    push!(u2, ok!("YOKED FWD t = 1791 takes M2 from t = 1754 (Wave B): m2_wave_id == 3 ($nyb/$n8)", nyb == n8))
    push!(u2, ok!("L1 denominators (ITT and settled) exclude m2_wave_id == 3 on YOKED ($nyx/$n8)", nyx == n8))
    U["U2"] = all(u2)

    # ---------------- U3 ----------------
    say("U3: rising-edge latches and window counterexamples (P1, P2, last-step priority, FIXED_LAG_ONLY, tau = 0, G3.4 denominator)")
    u3 = Bool[]
    function p1_run(t3_valid::Bool)
        a = C.make_agent(:ALWAYS_ALL)
        os = [C.step_agent!(a, quiet(1; wake = (0, 2), x2 = M2P))]                       # M2 は窓の前から持続（ラッチが外れる）
        push!(os, C.step_agent!(a, quiet(2; wake = (2, 2), x1 = M1X, x2 = M2P)))         # M1 立上り → 窓 [3, 10]
        push!(os, C.step_agent!(a, t3_valid ? quiet(3) : quiet(3; valid = (true, false)))) # 欠測（または有効な静寂）
        push!(os, C.step_agent!(a, quiet(4; wake = (0, 2), x2 = M2P)))                   # 復帰
        for t in 5:10; push!(os, C.step_agent!(a, quiet(t))); end
        a, os
    end
    a, os = p1_run(false)
    push!(u3, ok!("P1: M2 held before the window -> missing -> back (wake 2): no edge, no settlement, no TV update (window opened at 2, closed at 10)",
                  os[2].win_opened == 2 && !any(o -> o.settled, os) && !os[4].m2_edge && all(==(0.0), a.n_law) && all(==(0.0), a.n_assoc) && !a.win_active))
    a, os = p1_run(true)
    push!(u3, ok!("negative control: a valid silent step re-arms the latch -> edge at 4 settles", os[4].m2_edge && os[4].settled && a.n_law[os[2].slot_used] == 1.0))
    function p2_run(nmiss::Int)
        a = C.make_agent(:ALWAYS_ALL)
        o1 = C.step_agent!(a, quiet(1; wake = (2, 0), x1 = M1X))                          # 窓 [2, 9]
        for t in 2:9; C.step_agent!(a, t - 1 <= nmiss ? quiet(t; valid = (true, false)) : quiet(t)); end
        a, o1.slot_used, o1.win_opened
    end
    a, k, wo = p2_run(7)
    push!(u3, ok!("P2: 7 missing + 1 valid silent step in [2, 9]: window closed, no TV negative update (n_assoc 0, p_assoc 0.55)",
                  wo == 1 && k > 0 && !a.win_active && a.n_assoc[k] === 0.0 && a.p_assoc[k] === 0.55))
    a, k, _ = p2_run(0)
    push!(u3, ok!("negative control: 8 valid silent steps -> TV negative update once (n_assoc 1, p_assoc 0.55 * 0.40)",
                  !a.win_active && a.n_assoc[k] === 1.0 && a.p_assoc[k] === 0.55 * 0.40))
    a = C.make_agent(:ALWAYS_ALL)
    o1 = C.step_agent!(a, quiet(1; wake = (2, 0), x1 = M1X)); k = o1.slot_used
    for t in 2:8; C.step_agent!(a, quiet(t)); end
    o9 = C.step_agent!(a, quiet(9; wake = (0, 2), x2 = M2P))
    push!(u3, ok!("last step t0 + 8: settlement has priority over expiry (settled once, p_assoc 0.7*0.55+0.3, n_law 1)",
                  o9.settled && o9.win_open_at_settle == 1 && !a.win_active && a.n_law[k] == 1.0 && a.n_assoc[k] == 1.0 && a.p_assoc[k] == 0.70 * 0.55 + 0.30))
    a = C.make_agent(:ALWAYS_ALL)
    C.step_agent!(a, quiet(1; wake = (2, 0), x1 = M1X))
    C.step_agent!(a, quiet(2))
    o3 = C.step_agent!(a, quiet(3; wake = (0, 2), x2 = M2P))
    push!(u3, ok!("normal window: tau = 2 fire settles at t0 + 2", o3.settled && o3.win_open_at_settle == 1))
    function fl_run(fire::Int; forced::Bool = true)
        a = C.make_agent(forced ? :ALWAYS_ALL : :FIXED_LAG_ONLY)
        forced && (a.fixed_lag = true)
        o1 = C.step_agent!(a, quiet(1; wake = (2, 0), x1 = M1X))                           # 窓は t0 + 4 = 5 の 1 歩だけ
        os = [C.step_agent!(a, t == 1 + fire ? quiet(t; wake = (0, 2), x2 = M2P) : quiet(t)) for t in 2:5]
        a, o1, os
    end
    a, o1, os = fl_run(2)
    k = o1.slot_used
    push!(u3, ok!("FIXED_LAG (window mechanics, forced attention): tau = 2 fire not evaluated, t0 + 4 valid and silent -> TV negative update",
                  o1.win_opened == 1 && !any(o -> o.settled, os) && os[2].m2_edge && !a.win_active && a.n_assoc[k] === 1.0 && a.p_assoc[k] === 0.55 * 0.40))
    a, o1, os = fl_run(4)
    push!(u3, ok!("FIXED_LAG (forced attention): tau = 4 fire settles at t0 + 4", os[4].settled && os[4].win_open_at_settle == 1 && a.n_law[o1.slot_used] == 1.0))
    a, o1, os = fl_run(2; forced = false)
    k = o1.slot_used
    push!(u3, ok!("FIXED_LAG_ONLY group itself: opens on the M1 edge (act $(o1.act)), tau = 2 fire -> TV negative update at t0 + 4",
                  o1.win_opened == 1 && k > 0 && !any(o -> o.settled, os) && a.n_assoc[k] === 1.0 && a.p_assoc[k] === 0.55 * 0.40))
    a = C.make_agent(:ALWAYS_ALL)
    o1 = C.step_agent!(a, quiet(1; wake = (2, 2), x1 = M1X, x2 = M2P)); k = o1.slot_used
    os = [C.step_agent!(a, quiet(t)) for t in 2:9]
    push!(u3, ok!("tau = 0 (M1 and M2 edges at the same step): no settlement of the new window, window [2, 9] then expires with a TV update",
                  o1.m1_edge && o1.m2_edge && !o1.settled && o1.win_opened == 1 && !any(o -> o.settled, os) && a.n_assoc[k] === 1.0))
    Rz = Dict(g => [blank(g)] for g in C.ALL_GROUPS)
    function gz(core, cur)
        Rz[:AT6_CORE][1].n_tv_alive_att, Rz[:AT6_CORE][1].n_tv_alive = core
        Rz[:CURIOSITY_ERR][1].n_tv_alive_att, Rz[:CURIOSITY_ERR][1].n_tv_alive = cur
        gates_side(Rz; unit_pass = true, u4_cal = true)["G3.4"]
    end
    push!(u3, ok!("G3.4: AT6_CORE tv_alive denominator 0 -> FAIL; CURIOSITY_ERR denominator 0 -> FAIL; 10/100 vs 50/100 -> PASS; 26/100 -> FAIL; diff 0.29 -> FAIL",
                  !gz((0, 0), (50, 100)) && !gz((10, 100), (0, 0)) && gz((10, 100), (50, 100)) && !gz((26, 100), (60, 100)) && !gz((10, 100), (39, 100))))
    ag = set_wallet!(C.make_agent(:ALWAYS_ALL), 2 * COST_ALL)
    r = run_group(:ALWAYS_ALL, [tvframe(1), tvframe(2), tvframe(3)]; agent = ag).res
    push!(u3, ok!("tv_alive counts the ④ cost-death step (alive_pre_act = true) and drops steps after death: den 2, num 2, ITT 3",
                  r.n_tv == 3 && r.n_tv_alive == 2 && r.n_tv_alive_att == 2 && r.t_death == 2))
    ag = set_wallet!(C.make_agent(:AT6_CORE), 100)
    r = run_group(:AT6_CORE, [tvframe(1; storm = 1.0), tvframe(2)]; agent = ag).res
    push!(u3, ok!("tv_alive excludes the ① storm-death step (alive_pre_act = false): den 0 of ITT 2", r.n_tv == 2 && r.n_tv_alive == 0 && r.t_death == 1))
    U["U3"] = all(u3)

    # ---------------- U4 ----------------
    say("U4: coarse-signal + window-age loophole probe on all candidate steps, provisional band ", first(U4_BAND), "..", last(U4_BAND), " (first 36 train / last 36 validate), FWD and REV")
    o4 = u4_both(U4_BAND)
    for s in SIDES; say_u4(o4[s], string("provisional ", s)); end
    U["U4"] = ok!("coarse+age probes within 0.44..0.56 on FWD and REV (positive control is diagnostic only)", u4_pass(o4))
    U["U4_vals"] = o4

    # ---------------- U5 ----------------
    say("U5: quiet residency without feeding (stress 1.0, D = 0)")
    u5 = Bool[]
    function life(g)
        a = C.make_agent(g); n = 0; att = 0
        while a.alive
            n += 1
            o = C.step_agent!(a, quiet(n))
            a.alive && o.act != C.ACT_REST && (att += 1)
        end
        n, att
    end
    nc, attc = life(:AT6_CORE); nr, _ = life(:ALWAYS_REST); nk, attk = life(:NO_KLIN)
    U["U5_vals"] = (core = nc, rest = nr, noklin = nk)
    push!(u5, ok!("AT6_CORE (hm = true, b = 2): alive through step 17,999, dead at step $nc (expected 18,000); attended on $attc surviving quiet steps (expected 0)",
                  nc == 18_000 && attc == 0))
    push!(u5, ok!("hm = false (ALWAYS_REST, b = 1): alive through step 35,999, dead at step $nr (expected 36,000)", nr == 36_000))
    push!(u5, ok!("disclosure: NO_KLIN reacts to silence (attends on $attk quiet steps, dies at $nk)", attk > 0))
    U["U5"] = all(u5)

    # ---------------- U6 ----------------
    say("U6: per-step latency on this host (worst alive step after warm-up <= 2.0 ms; Raspberry Pi not measured) and the M >= 2, d_m >= 2 contract")
    say("  host: ", Sys.MACHINE, ", ", Sys.cpu_info()[1].model, ", ", Sys.CPU_THREADS, " threads, Julia ", VERSION)
    u6 = Bool[]
    st = make_streams(U1_BAND[2])
    for g in C.ALL_GROUPS
        w = C.make_agent(g; rho = 50)
        for ef in stream_for(st, :FWD, g)[1:1000]; C.step_agent!(w, ef.core); end
    end
    worst = 0.0; alive_steps = 0; per_g = Int[]
    for g in (:AT6_CORE, :CURIOSITY_ERR, :SPLIT_WALLET, :ALWAYS_ALL)
        n_g = 0
        GC.gc()
        for seed in U1_BAND, s in SIDES
            w = C.make_agent(g; rho = 50)
            for ef in stream_for(make_streams(seed), s, g)
                w.alive || break
                t0 = time_ns(); C.step_agent!(w, ef.core); dt = (time_ns() - t0) / 1e6
                worst = max(worst, dt); n_g += 1
            end
            n_g >= 2000 && break
        end
        push!(per_g, n_g); alive_steps += n_g
    end
    U["U6_vals"] = (worst = worst, steps = alive_steps)
    push!(u6, ok!(@sprintf("worst alive step %.4f ms over %d alive steps (AT6_CORE / CURIOSITY_ERR / SPLIT_WALLET / ALWAYS_ALL = %s, each >= 1000) <= 2.0 ms",
                           worst, alive_steps, join(per_g, " / ")), all(>=(1000), per_g) && worst <= 2.0))
    fv = [[0.3, -1.2, 2.5], [4.0, 0.5, -0.25], [9.0, 9.0, 9.0]]
    fvc = deepcopy(fv)
    p1 = C.project_to_core_input(7, 1000, [1, 2, 3], fv, [true, false, true]; env_stress = 1.4, storm_ratio = 0.0)
    p2 = C.project_to_core_input(7, 1000, [1, 2, 3], fv, [true, false, true]; env_stress = 1.4, storm_ratio = 0.0)
    p3 = C.project_to_core_input(7, 1000, [1, 2, 0], [fv[1], fv[2], [-5.0, 1e9, NaN]], [true, false, false]; env_stress = 1.4)
    push!(u6, ok!("M=3, d_m=3: first two modalities copied bit-exactly with zero padding; deterministic; third modality never leaks",
                  p1.x1 === (0.3, -1.2, 2.5, 0.0) && p1.x2 === (4.0, 0.5, -0.25, 0.0) && p1.wake == (1, 2) && p1.valid == (true, false) &&
                  p1 === p2 && fv == fvc && p1 === p3))
    p6 = C.project_to_core_input(1, 1000, [7, -2], [[1.0, 2.0, 3.0, 4.0, 5.0, 6.0], [1.0, 1.0]], [true, true])
    push!(u6, ok!("d_m = 6 aggregated preserving the L2 norm; d_m = 2 padded; wake clamped; M = 1 / d_m = 1 / ragged rejected",
                  p6.x1[1:3] == (1.0, 2.0, 3.0) && p6.x1[4] === sqrt(16.0 + 25.0 + 36.0) && p6.x2 === (1.0, 1.0, 0.0, 0.0) && p6.wake == (3, 0) &&
                  rejects(() -> C.project_to_core_input(1, 100, [1], [[1.0, 2.0]], [true])) &&
                  rejects(() -> C.project_to_core_input(1, 100, [1, 1], [[1.0], [1.0, 2.0]], [true, true])) &&
                  rejects(() -> C.project_to_core_input(1, 100, [1, 1, 1], [[1.0, 2.0], [1.0, 2.0]], [true, true]))))
    junk = MersenneTwister(99)
    raw = [(ef.core.t, [ef.core.wake[1], ef.core.wake[2], rand(junk, 0:3)], [collect(ef.core.x1[1:3]), collect(ef.core.x2[1:3]), randn(junk, 3)],
            [ef.core.valid[1], ef.core.valid[2], rand(junk, Bool)], ef.core.env_stress, ef.core.storm_ratio) for ef in st.fwd]
    function rpi_run(rows; alt3 = false)
        a = C.make_agent(:AT6_CORE); hs = String[]
        for (t, wv, fvv, vv, es, sr) in rows
            fvv2 = alt3 ? [fvv[1], fvv[2], 1e6 .* fvv[3]] : fvv
            wv2 = alt3 ? [wv[1], wv[2], 3 - wv[3]] : wv
            C.step_agent!(a, C.project_to_core_input(t, 1000, wv2, fvv2, vv; env_stress = es, storm_ratio = sr)); push!(hs, C.state_hash(a))
        end
        hs
    end
    ha, hb, hc = rpi_run(raw), rpi_run(raw), rpi_run(raw; alt3 = true)
    push!(u6, ok!("end-to-end through project_to_core_input ($T_STEPS steps): replay bit-identical, third modality changes nothing", ha == hb && ha == hc))
    U["U6"] = all(u6)

    # ---------------- U7 ----------------
    say("U7: existing 35 canonical freeze manifests intact (35 bodies, 177 entries), single read, Julia SHA-256")
    u7 = Bool[]
    exp = joinpath(REPO, "experiments")
    total = 0; good = 0
    allok = length(LEGACY_FREEZES) == N_LEGACY && sum(x -> x[2], LEGACY_FREEZES) == LEGACY_TOTAL
    selfok = length(LEGACY_FREEZES) == N_LEGACY; nself = 0
    for (f, nexp, sha) in LEGACY_FREEZES
        p = joinpath(exp, f)
        isfile(p) || (say(@sprintf("    %-40s MISSING", f)); allok = false; selfok = false; continue)
        raw = read(p)
        same = bytes2hex(sha256(raw)) == sha
        nself += same; selfok &= same
        same || say(@sprintf("    %-40s manifest SHA-256 differs from the reference %s", f, sha))
        lines = [m for m in (match(r"^([a-f0-9]{64})\s+\*?(.+)$", strip(l)) for l in split(String(copy(raw)), '\n')) if m !== nothing]
        base8 = all(m -> isfile(joinpath(REPO, m[2])), lines) ? REPO : exp
        nok = count(m -> (q = joinpath(base8, m[2]); isfile(q) && digest(q) == lowercase(m[1])), lines)
        fine = length(lines) == nexp && nok == nexp
        say(@sprintf("    %-40s %d/%d OK (expected %d)", f, nok, length(lines), nexp))
        total += length(lines); good += nok; allok &= fine
    end
    U["U7_vals"] = (good = good, total = LEGACY_TOTAL, nself = nself)
    push!(u7, ok!("SHA-256 (Julia) of the entries of $(length(LEGACY_FREEZES)) legacy manifests: $(good)/$(LEGACY_TOTAL) OK", allok && good == total == LEGACY_TOTAL))
    push!(u7, ok!("legacy manifests themselves match the reference SHA-256: $(nself)/$(length(LEGACY_FREEZES))", selfok && nself == N_LEGACY))
    U["U7"] = all(u7)

    # ---------------- U8 ----------------
    say("U8: band lock, O_EXCL stamps, single-read boot / freeze verifier, scoring tags / BLAS absent, phenomenal_claim")
    u8 = Bool[]
    src = replace(String(copy(CORE_BOOT_BYTES)), r"#[^\n]*" => "")
    push!(u8, ok!("phenomenal_claim fixed to :not_certified", C.phenomenal_claim === :not_certified))
    push!(u8, ok!("CoreInput carries exactly the 8 contract fields; EvalFrame lives outside the core module",
                  fieldnames(CoreInput) == (:t, :dt_ms, :wake, :x1, :x2, :valid, :env_stress, :storm_ratio) && !isdefined(C, :EvalFrame)))
    push!(u8, ok!("core source (comments stripped) never names a scoring tag", !occursin(r"target_active|target_sign|is_tv_step|regime_id|event_id|wave_id", src)))
    push!(u8, ok!("core uses no BLAS / LinearAlgebra; depends only on Random, Statistics, SHA",
                  !occursin(r"LinearAlgebra|BLAS|\bdot\(|\bnorm\(", src) && all(m -> m[1] in ("Random", "Statistics", "SHA"),
                  [m for m in eachmatch(r"\busing\s+([A-Za-z]+)", src)]) && occursin("using Random, Statistics, SHA", src)))
    expect_unfrozen && push!(u8, ok!("AT6 freeze not yet created (unit mode)", !isfile(FREEZE)))
    push!(u8, ok!("band lock: CAL / DEV / EVAL seeds rejected while locked, every other 7316xxxx always rejected",
                  !CAL_OPEN[] && !DEV_OPEN[] && !EVAL_OPEN[] &&
                  all(s -> rejects(() -> make_streams(s)), (73169701, 73169772, 73169101, 73169172, 73169401, 73169472, 73169000, 73169999, 73168701, 73168101,
                                                            73168401, 73167401, 73160000, 73169700, 73169773)) &&
                  check_seed(701901) && check_seed(708872) && check_seed(73159999) && check_seed(73170000)))
    push!(u8, ok!("bands: CAL 73169701..72, DEV 73169101..72, EVAL 73169401..72 (N = 72 each, disjoint); unit bands outside 7316xxxx",
                  CAL_BAND == 73169701:73169772 && DEV_BAND == 73169101:73169172 && EVAL_BAND == 73169401:73169472 &&
                  all(b -> length(b) == 72, (CAL_BAND, DEV_BAND, EVAL_BAND)) &&
                  isempty(intersect(CAL_BAND, DEV_BAND)) && isempty(intersect(DEV_BAND, EVAL_BAND)) && isempty(intersect(CAL_BAND, EVAL_BAND)) &&
                  all(s -> !(73_160_000 <= s <= 73_169_999), vcat(collect(U1_BAND), collect(U4_BAND)))))
    push!(u8, ok!("CAL rho* selection: max (alive_FWD + alive_REV) -> max median(E_FWD ++ E_REV) -> smallest rho",
                  select_rho(Dict(10 => (3, 0.0), 20 => (3, 0.0), 30 => (2, 9e9))) == 10 &&
                  select_rho(Dict(10 => (3, 0.0), 20 => (3, 1.0))) == 20 && select_rho(Dict(10 => (3, 9e9), 90 => (4, 0.0))) == 90))
    push!(u8, ok!("predictions.md lists P1..P20", (s = read(joinpath(ROOT, "predictions.md"), String); all(i -> occursin("**P$(i)**", s), 1:20))))
    mktempdir() do dir
        push!(u8, ok!("stamps are O_EXCL", excl_stamp!(dir, CAL_STARTED, "x") && rejects(() -> excl_stamp!(dir, CAL_STARTED, "x"))))
        sub = mkpath(joinpath(dir, "experiments", "at6_persistent_core")); sp = mkpath(joinpath(dir, "discussion", "specs"))
        for f in FILES; cp(joinpath(ROOT, f), joinpath(sub, f)); end
        cp(SPEC, joinpath(sp, basename(SPEC)))
        body = join([digest(joinpath(sub, f)) * "  " * SUBDIR * f for f in FILES], "\n") * "\n" *
               digest(joinpath(sp, basename(SPEC))) * "  discussion/specs/" * basename(SPEC) * "\n"
        vm(b) = verify_manifest(b; root = sub, spec = joinpath(sp, basename(SPEC)), repo = dir)
        push!(u8, ok!("freeze verifier accepts a correct 4-file manifest", vm(body) == 4))
        push!(u8, ok!("freeze verifier rejects a tampered digest", rejects(() -> vm(replace(body, r"^[0-9a-f]" => "x"; count = 1)))))
        push!(u8, ok!("freeze verifier rejects an incomplete manifest", rejects(() -> vm(join(split(body, '\n')[1:2], "\n")))))
        fz = joinpath(dir, "experiments", "freeze-at6-persistent-core.txt"); write(fz, body)
        rsA = digest(joinpath(sub, "run_at6.jl"))   # 一時の写し（版 A）を「単一読込で起動した実行中のランナー」とみなす
        push!(u8, ok!("verify_freeze on the temp manifest: 4/4 OK, returns SHA-256 of the bytes read",
                      verify_freeze(fz; root = sub, spec = joinpath(sp, basename(SPEC)), repo = dir, runner_sha = rsA) == digest(fz)))
        push!(u8, ok!("verify_freeze refuses a direct launch (empty RUNNER_BOOT_SHA)",
                      rejects(() -> verify_freeze(fz; root = sub, spec = joinpath(sp, basename(SPEC)), repo = dir, runner_sha = ""))))
        push!(u8, ok!("verify_freeze rejects a manifest whose core / runner differ from the running (boot) bytes",
                      rejects(() -> verify_freeze(fz; root = sub, spec = joinpath(sp, basename(SPEC)), repo = dir, runner_sha = "0"^64)) &&
                      rejects(() -> verify_freeze(fz; root = sub, spec = joinpath(sp, basename(SPEC)), repo = dir, runner_sha = rsA, core_sha = "0"^64))))
        push!(u8, ok!("boot SHA-256 of core equals disk; runner boot SHA is empty (direct) or equals disk (single-read boot)",
                      CORE_BOOT_SHA == digest(CORE_PATH) && (isempty(RUNNER_BOOT_SHA) || RUNNER_BOOT_SHA == digest(joinpath(ROOT, "run_at6.jl")))))
        # 版 A の SHA を RUNNER_BOOT_SHA に持ったまま、ディスク上のランナーとマニフェストを整合する凍結版 B へ差し替えても拒否する
        bodyA = read(fz)
        write(joinpath(sub, "run_at6.jl"), read(joinpath(sub, "run_at6.jl"), String) * "\n# frozen B\n")
        write(fz, join([digest(joinpath(sub, f)) * "  " * SUBDIR * f for f in FILES], "\n") * "\n" *
                  digest(joinpath(sp, basename(SPEC))) * "  discussion/specs/" * basename(SPEC) * "\n")
        push!(u8, ok!("verify_freeze rejects a consistent frozen B on disk while running A (boot SHA = A)",
                      verify_manifest(read(fz, String); root = sub, spec = joinpath(sp, basename(SPEC)), repo = dir) == 4 &&
                      rejects(() -> verify_freeze(fz; root = sub, spec = joinpath(sp, basename(SPEC)), repo = dir, runner_sha = rsA))))
        cp(joinpath(ROOT, "run_at6.jl"), joinpath(sub, "run_at6.jl"); force = true); write(fz, bodyA)
        od = mkpath(joinpath(dir, "out"))
        push!(u8, ok!("DEV guard passes on an empty out/ and refuses when out/dev.log exists", dev_guard(od) && (write(joinpath(od, "dev.log"), "x"); rejects(() -> dev_guard(od)))))
        push!(u8, ok!("DEV refused without cal_done.stamp (even with cal_rho_star.txt)",
                      (write(joinpath(od, RHO_FILE), "rho_star = 70\n"); rejects(() -> read_cal(od; freeze = fz)))))
        cd_ = joinpath(od, CAL_DONE)
        write(cd_, cal_body(70, true; freeze = fz))
        push!(u8, ok!("DEV reads rho_star 70 and u4_cal PASS from a matching cal_done.stamp", read_cal(od; freeze = fz) == (rho = 70, u4 = true)))
        write(joinpath(od, RHO_FILE), "rho_star = 20\n")
        push!(u8, ok!("DEV refused when cal_rho_star.txt disagrees with cal_done.stamp", rejects(() -> read_cal(od; freeze = fz))))
        write(joinpath(od, RHO_FILE), "rho_star = 70\n")
        write(cd_, replace(cal_body(70, true; freeze = fz), r" [0-9a-f]{64}" => " " * "0"^64))
        push!(u8, ok!("DEV refused when cal_done.stamp carries another freeze SHA-256", rejects(() -> read_cal(od; freeze = fz))))
        write(cd_, cal_body(75, true; freeze = fz))
        push!(u8, ok!("DEV refused when rho_star is off the grid", rejects(() -> read_cal(od; freeze = fz))))
        write(cd_, cal_body(70, true; freeze = fz))
        push!(u8, ok!("EVAL refused without dev_pass.stamp", rejects(() -> eval_guard(od; root = sub, freeze = fz))))
        write(joinpath(od, DEV_PASS), pass_body(70; root = sub, freeze = fz))
        push!(u8, ok!("EVAL accepted with a matching dev_pass.stamp (rho_star 70 = cal_done)", eval_guard(od; root = sub, freeze = fz).rho == 70))
        write(cd_, cal_body(20, true; freeze = fz)); rm(joinpath(od, RHO_FILE))
        push!(u8, ok!("EVAL refused when rho_star in cal_done.stamp is rewritten after DEV (20 != 70)", rejects(() -> eval_guard(od; root = sub, freeze = fz))))
        write(joinpath(od, DEV_PASS), pass_body(20; root = sub, freeze = fz)); write(cd_, cal_body(70, true; freeze = fz))
        push!(u8, ok!("EVAL refused when rho_star in dev_pass.stamp is rewritten (20 != 70)", rejects(() -> eval_guard(od; root = sub, freeze = fz))))
        write(joinpath(od, DEV_PASS), pass_body(70; root = sub, freeze = fz))
        write(joinpath(sub, "run_at6.jl"), "tampered")
        push!(u8, ok!("EVAL refused when run_at6.jl no longer matches dev_pass.stamp", rejects(() -> eval_guard(od; root = sub, freeze = fz))))
        write(joinpath(od, "eval.log"), "x")
        push!(u8, ok!("EVAL refused when out/eval.log exists", rejects(() -> eval_guard(od; root = sub, freeze = fz))))
        write(joinpath(sub, FILES[3]), "tampered"); push!(u8, ok!("freeze verifier rejects a modified file", rejects(() -> vm(body))))
    end
    # TOCTOU: 開始時の検証後に、ファイルと凍結マニフェストを整合する別版へ差し替えたら印を出さない
    mktempdir() do dir
        sub = mkpath(joinpath(dir, "experiments", "at6_persistent_core")); sp = mkpath(joinpath(dir, "discussion", "specs"))
        for f in FILES; cp(joinpath(ROOT, f), joinpath(sub, f)); end
        spec = joinpath(sp, basename(SPEC)); cp(SPEC, spec)
        mf() = join([digest(joinpath(sub, f)) * "  " * SUBDIR * f for f in FILES], "\n") * "\n" *
               digest(spec) * "  discussion/specs/" * basename(SPEC) * "\n"
        fz = joinpath(dir, "experiments", "freeze-at6-persistent-core.txt"); write(fz, mf())
        vf(p) = (verify_manifest(read(p, String); root = sub, spec = spec, repo = dir) == 4 || error("bad"); digest(p))
        od1, od2, od3 = mkpath(joinpath(dir, "o1")), mkpath(joinpath(dir, "o2")), mkpath(joinpath(dir, "o3"))
        fd0 = vf(fz); snap0 = take_snap(fd0; root = sub)
        push!(u8, ok!("issue_cal_done! / issue_dev_pass! issue when nothing changed",
                      issue_cal_done!(od1, 70, true, fd0; freeze = fz, verify = vf) && read_cal(od1; freeze = fz).rho == 70 &&
                      issue_dev_pass!(od1, 70, snap0; root = sub, freeze = fz, verify = vf) && eval_guard(od1; root = sub, freeze = fz).rho == 70))
        write(joinpath(sub, "run_at6.jl"), read(joinpath(sub, "run_at6.jl"), String) * "\n# swapped\n"); write(fz, mf())
        push!(u8, ok!("swapped (consistent) freeze after start: verifier passes but differs from start", vf(fz) != fd0))
        push!(u8, ok!("issue_cal_done! refuses after a mid-run consistent swap (no cal_done.stamp)",
                      rejects(() -> issue_cal_done!(od2, 70, true, fd0; freeze = fz, verify = vf)) && !isfile(joinpath(od2, CAL_DONE))))
        push!(u8, ok!("issue_dev_pass! refuses after a mid-run consistent swap (no dev_pass.stamp)",
                      rejects(() -> issue_dev_pass!(od3, 70, snap0; root = sub, freeze = fz, verify = vf)) && !isfile(joinpath(od3, DEV_PASS))))
        # 単一読込: 照合後・ダイジェスト算出直前に整合する別版 B へ差し替えても、verify_freeze は A の fd を返す
        rvf(p; hook = nothing) = verify_freeze(p; root = sub, spec = spec, repo = dir, hook = hook,
                                              runner_sha = digest(joinpath(sub, "run_at6.jl")))   # 一時の差し替え版を「実行中」とみなす
        fdA = digest(fz)
        swapB() = (write(joinpath(sub, "run_at6.jl"), read(joinpath(sub, "run_at6.jl"), String) * "\n# swapped B\n"); write(fz, mf()))
        fdR = rvf(fz; hook = swapB)
        push!(u8, ok!("verify_freeze returns the digest of the bytes it checked (A), not the swapped-in B",
                      fdR == fdA && digest(fz) != fdA && rvf(fz) == digest(fz)))
        od4, od5 = mkpath(joinpath(dir, "o4")), mkpath(joinpath(dir, "o5")); snapA = take_snap(fdA; root = sub)
        push!(u8, ok!("issue_cal_done! / issue_dev_pass! refuse B after an in-verify swap (no stamps)",
                      rejects(() -> issue_cal_done!(od4, 70, true, fdR; freeze = fz, verify = rvf)) && !isfile(joinpath(od4, CAL_DONE)) &&
                      rejects(() -> issue_dev_pass!(od5, 70, snapA; root = sub, freeze = fz, verify = rvf)) && !isfile(joinpath(od5, DEV_PASS))))
    end
    push!(u8, ok!("single-read boot: CORE_BOOT_SHA equals the disk core; runner boot SHA is empty (direct, unit only) or equals the disk runner",
                  CORE_BOOT_SHA == digest(CORE_PATH) && (isempty(RUNNER_BOOT_SHA) || RUNNER_BOOT_SHA == digest(joinpath(ROOT, "run_at6.jl")))))
    push!(u8, ok!("cal / dev / eval refuse a direct launch (no AT6_BOOT_RUNNER_SHA) before touching any band",
                  !isempty(RUNNER_BOOT_SHA) || (rejects(mode_cal) && rejects(mode_dev) && rejects(mode_eval) && !CAL_OPEN[] && !DEV_OPEN[] && !EVAL_OPEN[])))
    U["U8"] = all(u8)
    pass = TL.fail == 0
    say(pass ? "UNIT: PASS ($(TL.n)/$(TL.n))" : "UNIT: FAIL ($(TL.fail) of $(TL.n) failed)")
    U["pass"] = pass
    U
end

# ======================================================================
# CLI
# ======================================================================
function flush_log(name)
    mkpath(OUT)
    write(joinpath(OUT, name), String(take!(LOG)))
end
sens_points() = (P = C.BASE_P;
    [("baseline", P),
     ("Eref-20%", C.Params(P.k_lin, P.w_surv, P.e_ref * 0.8, P.tau_surv)), ("Eref+20%", C.Params(P.k_lin, P.w_surv, P.e_ref * 1.2, P.tau_surv)),
     ("tau-20%", C.Params(P.k_lin, P.w_surv, P.e_ref, P.tau_surv * 0.8)), ("tau+20%", C.Params(P.k_lin, P.w_surv, P.e_ref, P.tau_surv * 1.2)),
     ("klin-20%", C.Params(P.k_lin * 0.8, P.w_surv, P.e_ref, P.tau_surv)), ("klin+20%", C.Params(P.k_lin * 1.2, P.w_surv, P.e_ref, P.tau_surv))])

function mode_cal()
    fd = verify_freeze()
    mkpath(OUT)
    (isfile(joinpath(OUT, RHO_FILE)) || isfile(joinpath(OUT, CAL_DONE))) && error("out/$RHO_FILE or $CAL_DONE exists: CAL already done")
    excl_stamp!(OUT, CAL_STARTED, "CAL_STARTED $fd\n")
    CAL_OPEN[] = true
    band = CAL_BAND; n = length(band)
    say("CAL ", first(band), "..", last(band), " (N = ", n, " x FWD/REV) SPLIT_WALLET rho grid ", collect(RHO_GRID), " freeze=", fd)
    tab = Dict{Int,Tuple{Int,Float64}}()
    per = Dict{Symbol,Dict{Int,Tuple{Int,Float64}}}(s => Dict{Int,Tuple{Int,Float64}}() for s in SIDES)
    for ρ in RHO_GRID
        RS = run_band(band, ρ; groups = (:SPLIT_WALLET,))
        vF, vR = RS[:FWD][:SPLIT_WALLET], RS[:REV][:SPLIT_WALLET]
        tab[ρ] = (alive_n(vF) + alive_n(vR), median_(Float64[x.E_end for x in vcat(vF, vR)]))
        per[:FWD][ρ] = (alive_n(vF), medE(vF)); per[:REV][ρ] = (alive_n(vR), medE(vR))
        ex = [x for x in vcat(vF, vR) if !x.alive && x.E_act_end <= 0]
        say("rho=", ρ, " alive FWD ", alive_n(vF), "/", n, " REV ", alive_n(vR), "/", n, " medE(FWD++REV)=", tab[ρ][2],
            "  E_act exhaustion deaths ", length(ex), " (stranded E_info median ", median_(Float64[x.E_info_end for x in ex]), ")")
    end
    ρs = select_rho(tab)
    say("rho_star = ", ρs, " (max alive_FWD + alive_REV -> max median(E_FWD ++ E_REV) -> smallest rho); per-order best (disclosure): FWD ",
        select_rho(per[:FWD]), ", REV ", select_rho(per[:REV]))
    o4 = u4_both(band)
    for s in SIDES; say_u4(o4[s], string("CAL ", s)); end
    u4 = u4_pass(o4)
    say("U4 on CAL (FWD and REV): ", u4 ? "PASS" : "FAIL")
    say("-- sensitivity disclosure (not a gate): AT6_CORE and SPLIT_WALLET(rho_star) --")
    for (name, P) in sens_points()
        S = run_band(band, ρs; groups = (:AT6_CORE, :SPLIT_WALLET), P = P)
        for s in SIDES, g in (:AT6_CORE, :SPLIT_WALLET)
            v = S[s][g]
            say(rpad(name, 9), " ", s, " ", rpad(string(g), 13), " alive=", alive_n(v), "/", n, " medE=", medE(v), " L1=", r4(l1_itt(v)),
                " Ph4=", r4(ph4_rate(v)), " Ph5=", r4(ph5_rate(v)), " tv_alive=", r4(tv_alive(v)))
        end
    end
    write(joinpath(OUT, RHO_FILE), "rho_star = $ρs\n")
    issue_cal_done!(OUT, ρs, u4, fd)
    say("cal_done.stamp created (O_EXCL): rho_star ", ρs, " u4_cal ", u4 ? "PASS" : "FAIL", " freeze=", fd)
    flush_log("cal.log")
    0
end
function mode_dev()
    fd = verify_freeze()
    snap = take_snap(fd)
    c = read_cal()
    mkpath(OUT)
    dev_guard(OUT)
    U = unit_checks(; expect_unfrozen = false)
    U["pass"] || (say("VERDICT: AT6_DEV_REFUSED (unit failed, dev_started.stamp not taken)"); flush_log("dev_refused.log"); return 1)
    excl_stamp!(OUT, DEV_STARTED, "DEV_STARTED $fd\n")
    DEV_OPEN[] = true
    say("dev_started.stamp created (O_EXCL). DEV ", first(DEV_BAND), "..", last(DEV_BAND), " x FWD/REV rho_star=", c.rho, " u4_cal=", c.u4, " freeze=", fd)
    t0 = time()
    RS = run_band(DEV_BAND, c.rho)
    say("DEV runs done in ", r4(time() - t0), " s")
    report(RS, c.rho)
    j = judge(RS, c.rho; unit_pass = U["pass"], u4_cal = c.u4)
    pass = j.pass
    if pass
        issue_dev_pass!(OUT, c.rho, snap)
        say("VERDICT: AT6_DEV_PASS (dev_pass.stamp issued)")
    else
        say("VERDICT: AT6_DEV_FAIL (dev_pass.stamp NOT issued; EVAL stays sealed)")
    end
    say_p20(j, pass && isfile(joinpath(OUT, DEV_PASS)))
    flush_log("dev.log")
    pass ? 0 : 1
end
function mode_eval()
    fd = verify_freeze()
    c = eval_guard(OUT)
    U = unit_checks(; expect_unfrozen = false)
    U["pass"] || (say("VERDICT: AT6_EVAL_REFUSED (unit failed)"); flush_log("eval_refused.log"); return 1)
    excl_stamp!(OUT, EVAL_STARTED, "EVAL_STARTED $fd\n")
    EVAL_OPEN[] = true
    say("eval_started.stamp created (O_EXCL). EVAL ", first(EVAL_BAND), "..", last(EVAL_BAND), " x FWD/REV rho_star=", c.rho, " freeze=", fd)
    RS = run_band(EVAL_BAND, c.rho)
    report(RS, c.rho)
    j = judge(RS, c.rho; unit_pass = U["pass"], u4_cal = c.u4)
    pass = j.pass
    say(pass ? "VERDICT: AT6_EVAL_PASS" : "VERDICT: AT6_EVAL_FAIL")
    say_p20(j, pass && isfile(joinpath(OUT, EVAL_STARTED)))
    flush_log("eval.log")
    pass ? 0 : 1
end
function main(args)
    i = findfirst(==("--mode"), args)
    (i === nothing || i == length(args)) && (println("usage: run_at6.jl --mode unit|cal|dev|eval"); return 2)
    mode = args[i + 1]
    if mode == "unit"
        U = unit_checks(); flush_log("unit.log"); return U["pass"] ? 0 : 1
    elseif mode == "cal"
        return mode_cal()
    elseif mode == "dev"
        return mode_dev()
    elseif mode == "eval"
        return mode_eval()
    end
    println("unknown mode: $mode"); 2
end

(abspath(PROGRAM_FILE) == (@__FILE__) || !isempty(RUNNER_BOOT_SHA)) && exit(main(ARGS))
