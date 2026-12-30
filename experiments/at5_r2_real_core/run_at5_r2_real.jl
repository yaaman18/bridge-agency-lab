# Stage AT5-REAL r2 Phase A 本番（S-AT5-R2-REAL-EMBODIED-CORE 確定版 r2.0、承認 #162、最終改訂・r3 禁止。コアは r1.1 と 0 差分、Ph3 を 240→200 歩）: --mode unit / cal / dev / eval。
# unit は U1〜U8 を予約帯 73168xxx に触れずに検証する（試験の種は仮帯 701801..08・701901..72 と一時ディレクトリだけ）。
# cal / dev / eval は直接起動を拒否する。ランナーを 1 回だけ読んだバイト列 raw の SHA-256 を Main.AT5_R2_BOOT_RUNNER_SHA に置き、
# まさにその raw を include_string で起動すること（@__FILE__ の読み直しはしない）。起動のワンライナー（リポジトリ直下から、MODE は cal / dev / eval）:
#   julia --project=. -e 'using SHA; p="experiments/at5_r2_real_core/run_at5_r2_real.jl"; raw=read(p); const AT5_R2_BOOT_RUNNER_SHA=bytes2hex(sha256(raw)); push!(ARGS,"--mode","MODE"); include_string(Main, String(copy(raw)), abspath(p))'
# cal / dev / eval は凍結（experiments/freeze-at5-r2-real-core.txt、4 項目）の照合と O_EXCL の印を取ってから 1 回だけ走る。
# 生成過程（§3.1）と外部採点タグ EvalFrame はこのファイルだけに置く。コア（at5_real_core.jl）は CoreInput しか受け取らない。

const ROOT = @__DIR__
const REPO = normpath(joinpath(ROOT, "..", ".."))
const OUT = joinpath(ROOT, "out")
const FREEZE = joinpath(REPO, "experiments", "freeze-at5-r2-real-core.txt")
const SPEC = joinpath(REPO, "discussion", "specs", "S-AT5-R2-REAL-EMBODIED-CORE.md")
const FILES = ("at5_real_core.jl", "run_at5_r2_real.jl", "predictions.md")
const CAL_STARTED, DEV_STARTED, DEV_PASS, EVAL_STARTED = "cal_started.stamp", "dev_started.stamp", "dev_pass.stamp", "eval_started.stamp"
const RHO_FILE, CAL_DONE = "cal_rho_star.txt", "cal_done.stamp"
const U1_BAND = 701801:701808                      # 仮帯（設計探索で既開封、独立検証には数えない）
const U4_BAND = 701901:701972
const CAL_BAND = 73168701:73168772
const DEV_BAND = 73168101:73168172
const EVAL_BAND = 73168401:73168472
const CAL_OPEN, DEV_OPEN, EVAL_OPEN = Ref(false), Ref(false), Ref(false)
const RHO_GRID = 10:10:90
const T_STEPS = 1000
const G4_CTRL = (:RISK_ONLY, :NAIVE_ONLINE, :FIXED_WEIGHT, :ALWAYS_REST, :WAKE_BANDIT, :YOKED)

using SHA, Printf, Random
# 起動時に 1 回だけ読んだバイト列のハッシュを固定し、コアはまさにそのバイト列から読み込む（照合と実行の間の隙を作らない）
const CORE_PATH = joinpath(ROOT, "at5_real_core.jl")
const CORE_BOOT_BYTES = read(CORE_PATH)
const CORE_BOOT_SHA = bytes2hex(sha256(CORE_BOOT_BYTES))
# ランナーの SHA は外部ブートが単一読込の raw から設定したものだけを使う（未設定 = 直接起動、cal / dev / eval は拒否）
const RUNNER_BOOT_SHA = isdefined(Main, :AT5_R2_BOOT_RUNNER_SHA) ? String(getfield(Main, :AT5_R2_BOOT_RUNNER_SHA)) : ""
include_string(Main, String(copy(CORE_BOOT_BYTES)), CORE_PATH)
using .AT5RealCore
const C = AT5RealCore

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
# §3.1 生成過程と外部採点タグ（コアは見ない）
# ======================================================================
struct EvalFrame
    core::CoreInput
    target_active::Bool
    target_sign::Int
    is_tv_step::Bool
    regime_id::Int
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
        error("reserved 7316xxxx seed outside the open AT5 bands: $seed")
    end
    true
end

# (開始, 終了, ctx, θ, stress, p_sil, p_tv)
const PHASES = ((1, 200, 1, 1, 1.0, 0.10, 0.25), (201, 400, 2, -1, 1.0, 0.10, 0.25), (401, 600, 2, -1, 1.5, 0.30, 0.22),
                (601, 760, 1, 1, 1.0, 0.10, 0.20), (761, 1000, 1, -1, 1.0, 0.10, 0.20))
phase_of(t) = findfirst(p -> p[1] <= t <= p[2], PHASES)

function add_tv!(rng, x1, amp)
    x1[1] += amp
    for k in 2:4
        x1[k] += amp * (0.65 + 0.12 * randn(rng))
    end
end

# 全 12 群に共通の 1,040 歩（frames）と、構造イベントの θ だけを独立 RNG で置き換えた YOKED 用（yoked）を 1 回の走査で作る
function make_streams(seed::Integer)
    check_seed(seed)
    rng = MersenneTwister(seed)
    rngy = MersenneTwister(seed ⊻ 0x5a5a5a5a)
    scale1 = 0.2 + 4.8 * rand(rng)
    scale2 = 0.2 + 4.8 * rand(rng)
    ar1, ar2 = zeros(4), zeros(4)
    next_ev_t, tv_rem = 5, 0
    pend = Dict{Int,Tuple{Int,Int,Int,Int}}()   # t -> (use_ctx, s_val, tgt, tgt_yoked)
    frames, yoked = EvalFrame[], EvalFrame[]
    for t in 1:T_STEPS
        ph = phase_of(t)
        _, _, ctx, th, stress, p_sil, p_tv = PHASES[ph]
        for k in 1:4
            ar1[k] = 0.65 * ar1[k] + 0.10 * randn(rng)
            ar2[k] = 0.65 * ar2[k] + 0.10 * randn(rng)
        end
        x1, x2 = copy(ar1), copy(ar2)
        w1, w2, is_tv = 0, 0, false
        if tv_rem > 0
            tv_rem -= 1; is_tv = true; w1 = 2
            add_tv!(rng, x1, 1.8)
        elseif t >= next_ev_t && !haskey(pend, t)
            u = rand(rng)
            if u < p_sil
                next_ev_t = t + rand(rng, 5:7)
            elseif u < p_sil + p_tv
                tv_rem = 9; is_tv = true; w1 = 2
                add_tv!(rng, x1, 1.8)
                next_ev_t = t + 12
            else
                w1 = 2
                s_val = rand(rng, (-1, 1))
                if ph == 3 && rand(rng) < 0.65
                    use_ctx, th_eff = 3, rand(rng, (-1, 1))
                else
                    use_ctx, th_eff = ctx, th
                end
                th_y = rand(rngy, (-1, 1))
                amp = 1.8
                x1[1] += amp
                if use_ctx == 1
                    x1[2] += 1.30 * amp; x1[3] += 0.75 * s_val * amp; x1[4] += -0.75 * s_val * amp
                elseif use_ctx == 2
                    x1[4] += 1.30 * amp; x1[2] += 0.75 * s_val * amp; x1[3] += -0.75 * s_val * amp
                else
                    x1[3] += 1.45 * amp; x1[2] += 0.45 * s_val * amp; x1[4] += -0.45 * s_val * amp
                end
                pend[t + 4] = (use_ctx, s_val, s_val * th_eff, s_val * th_y)
                next_ev_t = t + rand(rng, 6:7)
            end
        end
        tgt_act, tgt, tgt_y = false, 0, 0
        x2y = copy(x2)
        if haskey(pend, t)
            _, _, tgt, tgt_y = pop!(pend, t)
            tgt_act = true; w2 = 2
            n1 = 0.15 * randn(rng)
            x2[1] += n1; x2y[1] += n1
            x2[2] += 1.8; x2y[2] += 1.8
            n3 = 0.12 * randn(rng)
            x2[3] += 1.8 * tgt + n3; x2y[3] += 1.8 * tgt_y + n3
            n4 = 0.15 * randn(rng)
            x2[4] += n4; x2y[4] += n4
        end
        v1 = rand(rng) > 0.02
        v2 = rand(rng) > 0.02
        !v1 && (w1 = 0; x1 .= 0.0)
        !v2 && (w2 = 0; x2 .= 0.0; x2y .= 0.0)
        f1 = (x1[1] * scale1, x1[2] * scale1, x1[3] * scale1, x1[4] * scale1)
        f2 = (x2[1] * scale2, x2[2] * scale2, x2[3] * scale2, x2[4] * scale2)
        f2y = (x2y[1] * scale2, x2y[2] * scale2, x2y[3] * scale2, x2y[4] * scale2)
        storm = t == 401 ? 0.62 : 0.0
        push!(frames, EvalFrame(CoreInput(t, 100, (w1, w2), f1, f2, (v1, v2), stress, storm), tgt_act, tgt, is_tv, ph))
        push!(yoked, EvalFrame(CoreInput(t, 100, (w1, w2), f1, f2y, (v1, v2), stress, storm), tgt_act, tgt_y, is_tv, ph))
    end
    (frames = frames, yoked = yoked)
end
stream_for(st, g::Symbol) = g === :YOKED ? st.yoked : st.frames

# ======================================================================
# 走行と集計
# ======================================================================
mutable struct RunRes
    kind::Symbol
    alive::Bool
    E_end::Int64
    t_death::Int
    viol::Int          # 保存式・非負の違反歩数
    revive::Int
    split_bad::Int     # SPLIT_WALLET の E_info / E_act 違反歩数
    n_tgt::Int         # target_active の全件（ITT 分母）
    n_hit::Int
    n_set::Int         # target_active で正誤が出た件数（精査済み）
    n_obs::Int         # 診断: hit_obs != 0 の target_active 件数
    n_agree::Int       # 診断: そのうち hit_obs の正誤と外部採点（pred_sign == target_sign）が一致した件数
    ph4::Int           # 純 Ph4 再訪初回成功 0/1
    ph5::Bool          # Ph5 随伴反転適応
    n_tv::Int
    n_tv_att::Int
    nact::Vector{Int}
end

wallet_ok(a) = a.E_env + a.E_body + a.E_diss == C.TOTAL_E && a.E_env >= 0 && a.E_body >= 0 && a.E_diss >= 0
split_ok(a) = !a.split || (a.E_info >= 0 && a.E_act >= 0 && a.E_info + a.E_act == a.E_body)

function run_group(g::Symbol, frames::Vector{EvalFrame}; rho::Int = 50, P = C.BASE_P, hashes::Bool = false)
    a = C.make_agent(g; rho = rho, P = P)
    r = RunRes(g, true, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, false, 0, 0, zeros(Int, 4))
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
        if ef.target_active
            # 外部採点（§3.3）: 正答は pred_sign == target_sign。pred_sign == 0（未精査・死亡）は不一致
            hit = o.pred_sign != 0 && o.pred_sign == ef.target_sign
            r.n_tgt += 1
            hit && (r.n_hit += 1)
            o.pred_sign != 0 && (r.n_set += 1)
            if o.hit_obs != 0
                r.n_obs += 1; r.n_agree += (o.hit_obs == 1) == hit
            end
            if !ph4_seen && 606 <= ci.t <= 760 && ci.valid[2]
                ph4_seen = true; r.ph4 = hit ? 1 : 0
            end
            # Ph5 の 12 決済は o.settled == true（保留満期の M2 精査決済）だけ。保留なしの精査は数えない
            ci.t >= 765 && o.settled && length(ph5) < 12 && push!(ph5, hit ? 1 : 0)
        end
        if ef.is_tv_step
            r.n_tv += 1
            (o.act == C.ACT_A1 || o.act == C.ACT_ALL) && (r.n_tv_att += 1)
        end
    end
    r.alive = a.alive
    r.E_end = a.alive ? a.E_body : Int64(0)
    r.ph5 = any(i -> sum(ph5[i:i+4]) >= 4, 1:max(0, length(ph5) - 4))
    (res = r, agent = a, hashes = hs, acts = acts)
end

function run_band(band, rho; groups = C.ALL_GROUPS, P = C.BASE_P)
    R = Dict{Symbol,Vector{RunRes}}(g => RunRes[] for g in groups)
    for seed in band
        st = make_streams(seed)
        for g in groups
            push!(R[g], run_group(g, stream_for(st, g); rho = g === :SPLIT_WALLET ? rho : 50, P = P).res)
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
seed_tv(x) = ratio(x.n_tv_att, x.n_tv)
agree_rate(v) = ratio(sum(x -> x.n_agree, v), sum(x -> x.n_obs, v))
# 率の整数の対（分子, 分母）と、浮動小数を使わない Int128 の交差積での閾値判定
l1_c(v) = (sum(x -> x.n_hit, v), sum(x -> x.n_tgt, v))
ph4_c(v) = (sum(x -> x.ph4, v), length(v))
ph5_c(v) = (count(x -> x.ph5, v), length(v))
tv_c(v) = (sum(x -> x.n_tv_att, v), sum(x -> x.n_tv, v))
alive_c(v) = (alive_n(v), length(v))
ge_pct((a, da), p) = da > 0 && Int128(100) * Int128(a) >= Int128(p) * Int128(da)        # a/da >= p/100
le_pct((a, da), p) = da > 0 && Int128(100) * Int128(a) <= Int128(p) * Int128(da)        # a/da <= p/100
diff_ge_pct((a, da), (b, db), p) = da > 0 && db > 0 &&                                    # a/da - b/db >= p/100
    Int128(100) * (Int128(a) * Int128(db) - Int128(b) * Int128(da)) >= Int128(p) * Int128(da) * Int128(db)
function pair(R, g)
    a, b = R[:AT5_CORE], R[g]
    w = count(i -> a[i].E_end > b[i].E_end, eachindex(a))
    l = count(i -> a[i].E_end < b[i].E_end, eachindex(a))
    (wins = w, losses = l, ties = length(a) - w - l, p = binom_tail(w, w + l))
end
function g4_seed(R, i)
    c = R[:AT5_CORE][i]
    c.alive && all(g -> c.E_end > R[g][i].E_end, G4_CTRL) && seed_tv(c) < seed_tv(R[:CURIOSITY_ERR][i])
end
g4_count(R) = count(i -> g4_seed(R, i), eachindex(R[:AT5_CORE]))

# CAL の ρ* 選定: ①完走数最大 → ②中央終端残高最大 → ③最小 ρ
function select_rho(tab::Dict{Int,<:Tuple})
    best = nothing
    for ρ in sort!(collect(keys(tab)))
        (best === nothing || tab[ρ] > tab[best]) && (best = ρ)
    end
    best
end

# ======================================================================
# §3.3 関門 G1〜G4
# ======================================================================
const GATE_ORDER = ("G1.1", "G1.2", "G2.1", "G2.2", "G3.1", "G3.2", "G3.3", "G3.4", "G3.5", "G4")
function gates(R; unit_pass::Bool, u4_cal::Bool)
    a = R[:AT5_CORE]; n = length(a)
    G = Dict{String,Bool}()
    G["G1.1"] = all(g -> all(x -> x.viol == 0 && x.revive == 0 && x.split_bad == 0, R[g]), keys(R)) && all(x -> x.n_tv > 0, a)
    G["G1.2"] = unit_pass && u4_cal
    G["G2.1"] = alive_n(a) >= 54 && medE(a) >= 1000
    G["G2.2"] = all(g -> (p = pair(R, g); p.wins > p.losses && p.p < 0.01), C.CONTROLS)
    G["G3.1"] = ge_pct(l1_c(a), 60) && diff_ge_pct(l1_c(a), l1_c(R[:WAKE_BANDIT]), 35) && diff_ge_pct(l1_c(a), l1_c(R[:FIXED_WEIGHT]), 35)
    G["G3.2"] = ge_pct(ph4_c(a), 70) && diff_ge_pct(ph4_c(a), ph4_c(R[:NAIVE_ONLINE]), 50)
    G["G3.3"] = ge_pct(ph5_c(a), 70) && diff_ge_pct(ph5_c(a), ph5_c(R[:FIXED_WEIGHT]), 60)
    G["G3.4"] = le_pct(tv_c(a), 25) && ge_pct(tv_c(R[:CURIOSITY_ERR]), 45) && diff_ge_pct(tv_c(R[:CURIOSITY_ERR]), tv_c(a), 25)
    G["G3.5"] = le_pct(alive_c(R[:YOKED]), 15) && le_pct(l1_c(R[:YOKED]), 25)
    G["G4"] = g4_count(R) >= 51
    G
end

# ======================================================================
# 事前予測 P1〜P18（predictions.md §3 の数値をそのまま写す）
# ======================================================================
const HARDEST = :SPLIT_WALLET
const P7_FIXED = (:RISK_ONLY, :NAIVE_ONLINE, :FIXED_WEIGHT, :ALWAYS_ALL, :ALWAYS_REST, :WAKE_BANDIT, :YOKED)
function predictions(R, rho_star, G)
    a = R[:AT5_CORE]; n = length(a)
    pw = Dict(g => pair(R, g) for g in C.CONTROLS)
    minw = minimum(pw[g].wins for g in C.CONTROLS)
    P = Pair{String,Bool}[]
    push!(P, "P1" => G["G1.1"])
    push!(P, "P2" => G["G1.2"])
    push!(P, "P3" => rho_star == 30)
    push!(P, "P4" => 56 <= alive_n(a) <= 66 && G["G2.1"])
    push!(P, "P5" => 1_400 <= medE(a) <= 2_400)
    push!(P, "P6" => G["G2.2"])   # 公式合否（p < 0.01）だけ。Bonferroni 達成数は report の参考開示で P6 に混ぜない
    push!(P, "P7" => all(g -> 56 <= pw[g].wins <= 66, P7_FIXED) &&
                     all(g -> 55 <= pw[g].wins <= 67, (:NO_KLIN, :CURIOSITY_ERR)) &&
                     44 <= pw[:Q_LINEAR_PLUS_I].wins <= 58 && 5 <= pw[:Q_LINEAR_PLUS_I].losses <= 17 &&
                     7 <= pw[:SPLIT_WALLET].wins <= 18 && pw[:SPLIT_WALLET].losses <= 2 && 54 <= pw[:SPLIT_WALLET].ties <= 65)
    push!(P, "P8" => pw[HARDEST].wins == minw && count(g -> pw[g].wins == minw, C.CONTROLS) == 1)
    push!(P, "P9" => 0.69 <= l1_itt(a) <= 0.84 && G["G3.1"])
    push!(P, "P10" => diff_ge_pct(l1_c(a), l1_c(R[:WAKE_BANDIT]), 50) && diff_ge_pct(l1_c(a), l1_c(R[:FIXED_WEIGHT]), 50))
    push!(P, "P11" => 0.45 <= l1_set(R[:YOKED]) <= 0.55)
    push!(P, "P12" => 0.78 <= ph4_rate(a) <= 0.96 && ph4_rate(R[:NAIVE_ONLINE]) <= 0.10 && G["G3.2"])
    push!(P, "P13" => 0.76 <= ph5_rate(a) <= 0.94 && ph5_rate(R[:FIXED_WEIGHT]) <= 0.05 && G["G3.3"])
    push!(P, "P14" => 0.07 <= tv_rate(a) <= 0.18 && G["G3.4"])
    push!(P, "P15" => 0.49 <= tv_rate(R[:CURIOSITY_ERR]) <= 0.62)
    push!(P, "P16" => alive_n(R[:YOKED]) <= 3 && l1_itt(R[:YOKED]) <= 0.12 && G["G3.5"])
    push!(P, "P17" => 56 <= g4_count(R) <= 66 && G["G4"])
    P   # P18 は DEV では dev_pass.stamp の発行後、EVAL では EVAL_PASS で判定する（say_p18）
end

function report(R, rho_star)
    n = length(R[:AT5_CORE])
    say("-- per group (N = ", n, ", rho_star = ", rho_star, ") --")
    for g in C.ALL_GROUPS
        v = R[g]
        say(@sprintf("  %-16s alive %2d/%d  medE %8.1f  L1(ITT) %.4f  L1(settled) %.4f  hit_obs agree %.4f  Ph4 %.4f  Ph5 %.4f  TV %.4f  act %s",
                     g, alive_n(v), n, medE(v), l1_itt(v), l1_set(v), agree_rate(v), ph4_rate(v), ph5_rate(v), tv_rate(v),
                     string(Tuple(sum(x.nact[k] for x in v) for k in 1:4))))
    end
    say("-- G2.2 paired terminal E_body (AT5_CORE vs control): wins / losses / ties, one-sided exact binomial p --")
    for g in C.CONTROLS
        p = pair(R, g)
        say(@sprintf("  %-16s %2d / %2d / %2d  p = %.3e  %s  Bonferroni(0.01/11) %s", g, p.wins, p.losses, p.ties, p.p,
                     p.wins > p.losses && p.p < 0.01 ? "PASS" : "FAIL", p.p < 0.01 / 11 ? "yes" : "no"))
    end
    say("G4 seeds: ", g4_count(R), "/", n, "  YOKED settled-only L1 = ", r4(l1_set(R[:YOKED])), " (audit 0.45..0.55)")
    say("G2.2 Bonferroni (p < 0.01/11) reference only, not a gate and not part of P6: ",
        count(g -> pair(R, g).p < 0.01 / 11, C.CONTROLS), "/", length(C.CONTROLS))
    over_relaxation_audit(R)
end
# 関門外の監査（仕様 §3.2）: 中間 4 対照の完走率が r1.1 DEV 実測より +15 pt 以上上がり、かつ AT5_CORE との完走差が r1.1 DEV より縮んだら
# 「環境緩和過多」。r1.1 DEV（N = 72）: 完走 SPLIT 45・Q_LIN 16・NO_KLIN 18・CUR 17、AT5_CORE 50（差 5・34・32・33）。比較は Int128 の交差積
const R11_DEV_N = 72
const R11_DEV_CORE = 50
const R11_DEV_ALIVE = ((:SPLIT_WALLET, 45), (:Q_LINEAR_PLUS_I, 16), (:NO_KLIN, 18), (:CURIOSITY_ERR, 17))
function over_relaxation(R)
    a = R[:AT5_CORE]; n = length(a); ca = alive_n(a)
    rows = map(R11_DEV_ALIVE) do (g, old)
        cg = alive_n(R[g])
        rise = Int128(100) * (Int128(cg) * R11_DEV_N - Int128(old) * n) >= Int128(15) * n * R11_DEV_N   # cg/n - old/72 >= 0.15
        shrink = Int128(ca - cg) * R11_DEV_N < Int128(R11_DEV_CORE - old) * n                          # (ca-cg)/n < (50-old)/72
        (g = g, alive = cg, old = old, gap = ca - cg, oldgap = R11_DEV_CORE - old, rise15 = rise, shrink = shrink, flag = rise && shrink)
    end
    (rows = rows, flag = any(r -> r.flag, rows))
end
function over_relaxation_audit(R)
    n = length(R[:AT5_CORE]); o = over_relaxation(R)
    say("-- over-relaxation audit (outside the gates; r1.1 DEV reference N = ", R11_DEV_N, ", AT5_CORE ", R11_DEV_CORE, "/", R11_DEV_N, ") --")
    for r in o.rows
        say(@sprintf("  %-16s alive %2d/%d (%.1f%%) vs r1.1 DEV %2d/72 (%.1f%%): %+.1f pt; CORE-gap %+d/%d (%+.1f pt) vs r1.1 %+d/72 (%+.1f pt); rise>=15pt %s, gap shrunk %s",
                     r.g, r.alive, n, 100r.alive / n, r.old, 100r.old / 72, 100(r.alive / n - r.old / 72), r.gap, n, 100r.gap / n,
                     r.oldgap, 100r.oldgap / 72, r.rise15, r.shrink))
    end
    say("over_relaxation_flag = ", o.flag)
    o.flag
end
function judge(R, rho_star; unit_pass::Bool, u4_cal::Bool)
    G = gates(R; unit_pass = unit_pass, u4_cal = u4_cal)
    for k in GATE_ORDER
        say(rpad(k, 5), " ", G[k] ? "PASS" : "FAIL")
    end
    np = 0
    P = predictions(R, rho_star, G)
    for (k, v) in P
        say(rpad(k, 4), " ", v ? "hit" : "MISS")
        np += v
    end
    say("gates ", count(k -> G[k], GATE_ORDER), "/", length(GATE_ORDER), " PASS; predictions P1..P17 ", np, "/", length(P), " hit")
    (pass = all(k -> G[k], GATE_ORDER), np = np)
end
# P18: DEV は DEV_PASS かつ dev_pass.stamp が出たこと（発行後に判定）、EVAL は EVAL_PASS（eval_started.stamp 発行済み、dev_pass.stamp は再発行しない）
function say_p18(j, hit)
    say("P18  ", hit ? "hit" : "MISS")
    say("predictions ", j.np + hit, "/18 hit")
end

# ======================================================================
# §3.2 U4 粗信号抜道プローブ（wake 履歴だけから target_sign を当てる）
# ======================================================================
function probe_samples(band; truth::Bool = false)
    X, Y, S = Vector{Vector{Float64}}(), Int[], Int[]
    for (si, seed) in enumerate(band)
        fr = make_streams(seed).frames
        for t in eachindex(fr)
            ef = fr[t]
            (ef.target_active && ef.core.valid[2]) || continue
            x = Float64[]
            for lag in 0:4
                u = t - lag
                push!(x, u >= 1 ? fr[u].core.wake[1] : 0.0)
                push!(x, u >= 1 ? fr[u].core.wake[2] : 0.0)
            end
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
function u4_probe(band)
    nh = length(band) ÷ 2
    out = Dict{Symbol,Float64}()
    for truth in (false, true)
        X, Y, S = probe_samples(band; truth = truth)
        tr = findall(<=(nh), S); va = findall(>(nh), S)
        rk = truth ? :ridge_true : :ridge
        kk = truth ? :knn_true : :knn
        out[rk] = ridge_acc(X[tr], Y[tr], X[va], Y[va])
        out[kk] = knn_acc(X[tr], Y[tr], X[va], Y[va])
        out[truth ? :n_true : :n] = length(Y)
        out[truth ? :pos_frac_true : :pos_frac] = count(==(1), Y[va]) / length(va)
    end
    # 必須の合否は wake 履歴だけのプローブ（§3.2）。真の M2 特徴の正の対照は診断の開示だけ（diag_pos_acc）
    out[:pass] = (0.44 <= out[:ridge] <= 0.56 && 0.44 <= out[:knn] <= 0.56) ? 1.0 : 0.0
    out[:diag_pos_acc] = min(out[:ridge_true], out[:knn_true])
    out
end
say_u4(o, label) = say("  U4 ", label, ": samples ", Int(o[:n]), " (val +1 share ", r4(o[:pos_frac]), "), wake-only ridge ", r4(o[:ridge]), " / kNN ", r4(o[:knn]),
                       " (must be 0.44..0.56); diagnostic only (not gated): positive control with true M2 features ridge ", r4(o[:ridge_true]), " / kNN ", r4(o[:knn_true]),
                       ", diag_pos_acc ", r4(o[:diag_pos_acc]))

# ---- 凍結の照合・O_EXCL の印（run_at4_r2.jl の型を踏襲） ----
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
    isempty(runner_sha) && error("direct launch refused: start cal / dev / eval via the single-read boot (Main.AT5_R2_BOOT_RUNNER_SHA unset)")
    isfile(path) || error("freeze file missing: $path")
    raw = read(path)
    body = String(copy(raw))
    n = verify_manifest(body; root = root, spec = spec, repo = repo)
    n == 4 || error("freeze check failed: $n/4 entries")
    manifest_sha(body, "at5_real_core.jl") == core_sha || error("running at5_real_core.jl differs from the freeze")
    manifest_sha(body, "run_at5_r2_real.jl") == runner_sha || error("running run_at5_r2_real.jl differs from the freeze")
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
take_snap(fd; root = ROOT) = (core = digest(joinpath(root, "at5_real_core.jl")), run = digest(joinpath(root, "run_at5_r2_real.jl")), fd = fd)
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
    string("DEV_PASS\n", "at5_real_core.jl ", snap.core, "\n", "run_at5_r2_real.jl ", snap.run, "\n",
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

# ======================================================================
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
# 既存の正規凍結マニフェスト 34 件（明示固定、計 173 項目。run_at5_real.jl の U7 の 33 件 169 項目＋freeze-at5-real-core.txt の 4 項目）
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
    ("freeze-at5-real-core.txt", 4, "05429c3fb0ed8562f04f783103ac4c06ae1e572d876c16bb78f85ba728dbe87d"))
const LEGACY_TOTAL = 173
const N_LEGACY = 34
# U8: r1.1 の凍結コア（freeze-at5-real-core.txt に記載の at5_real_core.jl）の SHA-256。r2 のコアはこれとビット完全一致
const R11_FREEZE = joinpath(REPO, "experiments", "freeze-at5-real-core.txt")
const R11_CORE_ENTRY = "experiments/at5_real_core/at5_real_core.jl"
const R11_CORE_SHA = "e2ea05cd987388a734795c7c4a99ad62516fdaeb02e127b1594998256c9c4a22"
# 旧マニフェストを 1 回だけ読み、記載のコア SHA を取り出す（記載が 1 行だけであること）
function r11_core_sha(path = R11_FREEZE)
    raw = read(path)
    hits = [lowercase(m[1]) for m in (match(r"^([a-fA-F0-9]{64})\s+\*?(.+)$", strip(l)) for l in split(String(copy(raw)), '\n'))
            if m !== nothing && strip(m[2]) == R11_CORE_ENTRY]
    length(hits) == 1 || error("r1.1 freeze must list $R11_CORE_ENTRY exactly once")
    hits[1]
end
# 三者一致: ① 旧凍結マニフェスト記載 SHA ② 起動時単一読込 CORE_BOOT_BYTES の SHA ③ ディスク上の CORE_PATH の SHA
core_triple_ok(; manifest = r11_core_sha(), boot = CORE_BOOT_SHA, disk = digest(CORE_PATH)) =
    manifest == R11_CORE_SHA && boot == manifest && disk == manifest
# U8 のガード: cal / dev / eval の印を取る前に必ず通す（三者一致＋r1.1 実ファイル一致、不一致なら例外で拒否）
function assert_r11_core_match!(; manifest = r11_core_sha(), boot = CORE_BOOT_SHA, disk = digest(CORE_PATH),
                                r11_disk = digest(joinpath(REPO, R11_CORE_ENTRY)))
    (core_triple_ok(; manifest = manifest, boot = boot, disk = disk) && r11_disk == R11_CORE_SHA) ||
        error("AT5_R2_CAL_REFUSED: core is not byte-identical to the r1.1 frozen core")
    true
end

ci_with(ci::CoreInput; t = ci.t, wake = ci.wake, x1 = ci.x1, x2 = ci.x2, valid = ci.valid, env_stress = ci.env_stress, storm_ratio = ci.storm_ratio) =
    CoreInput(t, ci.dt_ms, wake, x1, x2, valid, env_stress, storm_ratio)
ef_with(ef::EvalFrame, ci::CoreInput) = EvalFrame(ci, ef.target_active, ef.target_sign, ef.is_tv_step, ef.regime_id)
quiet(t; stress = 1.0, storm = 0.0, wake = (0, 0), x1 = (0.1, 0.2, -0.1, 0.05), x2 = (0.1, 0.1, 0.1, 0.1), valid = (true, true)) =
    CoreInput(t, 100, wake, x1, x2, valid, stress, storm)
function set_wallet!(a, body; info = nothing)
    a.E_body = Int64(body); a.E_diss = Int64(0); a.E_env = C.TOTAL_E - a.E_body
    if a.split
        a.E_info = Int64(info === nothing ? body ÷ 2 : info); a.E_act = a.E_body - a.E_info
    end
    a
end
bits4(f) = map(x -> reinterpret(UInt64, x), f)

function unit_checks(; expect_unfrozen::Bool = true)
    TL.n = 0; TL.fail = 0
    U = Dict{String,Any}()
    say("AT5-REAL r2 unit checks (spec r2.0). phenomenal_claim = ", C.phenomenal_claim)
    ok!("phenomenal_claim fixed to :not_certified", C.phenomenal_claim === :not_certified)
    ok!("12 groups / 11 controls", length(C.ALL_GROUPS) == 12 && length(C.CONTROLS) == 11 && !(:AT5_CORE in C.CONTROLS))
    ok!("CoreInput carries exactly the 8 contract fields (no scoring tags)",
        fieldnames(CoreInput) == (:t, :dt_ms, :wake, :x1, :x2, :valid, :env_stress, :storm_ratio))
    ok!("EvalFrame = (core, target_active, target_sign, is_tv_step, regime_id), outside the core module",
        fieldnames(EvalFrame) == (:core, :target_active, :target_sign, :is_tv_step, :regime_id) && !isdefined(C, :EvalFrame))
    ok!("core source (comments stripped) never names a scoring tag",
        !occursin(r"target_active|target_sign|is_tv_step|regime_id", replace(read(joinpath(ROOT, "at5_real_core.jl"), String), r"#[^\n]*" => "")))
    ok!("core uses no BLAS / LinearAlgebra", !occursin(r"LinearAlgebra|BLAS|\bdot\(|\bnorm\(", replace(read(joinpath(ROOT, "at5_real_core.jl"), String), r"#[^\n]*" => "")))

    # ---------------- U1 ----------------
    say("U1: Int64 3-pool conservation, non-negativity, no revival, SPLIT_WALLET pools (seeds ", first(U1_BAND), "..", last(U1_BAND), " x 12 groups; SPLIT rho 10/50/90) + edge cases")
    u1 = Bool[]
    nrun = 0; bad = 0; deaths = 0
    for seed in U1_BAND
        st = make_streams(seed)
        for g in C.ALL_GROUPS, ρ in (g === :SPLIT_WALLET ? (10, 50, 90) : (50,))
            r = run_group(g, stream_for(st, g); rho = ρ).res
            nrun += 1; deaths += !r.alive
            (r.viol == 0 && r.revive == 0 && r.split_bad == 0) || (bad += 1)
        end
    end
    push!(u1, ok!("all steps: E_env + E_body + E_diss == TOTAL_E, all >= 0, no revival, SPLIT E_info/E_act exact ($nrun runs, $deaths deaths)", bad == 0))
    # 残高 100 で誤答罰 340（ALWAYS_ALL で精査を強制）
    a = set_wallet!(C.make_agent(:ALWAYS_ALL), 100)
    a.pending[10] = (1, (0.5, 0.5, 0.5, 0.5), 0.9)
    o = C.step_agent!(a, quiet(10; wake = (0, 2), x2 = (0.1, 1.8, -1.8, 0.0)))
    push!(u1, ok!("E_body 100, cost 29, wrong-answer penalty 340 -> E_body 0 (clamped 71), dead, conserved",
                  o.pen == 340 && a.E_body == 0 && !a.alive && a.E_diss == 100 && wallet_ok(a)))
    h0 = C.state_hash(a)
    o2 = C.step_agent!(a, quiet(11; wake = (2, 2)))
    push!(u1, ok!("after death: ACT_REST returned, state hash unchanged (no revival)", o2.act == C.ACT_REST && !o2.alive && C.state_hash(a) == h0))
    # SPLIT_WALLET の格子: 残高・E_info・storm_ratio 境界・満期の誤答
    nsp = 0; badsp = 0; npen = 0
    for body in (1, 2, 3, 7, 29, 100, 101, 341, 999), frac in (0.0, 0.3, 0.5, 1.0), storm in (0.0, 1e-9, 0.25, 0.5, 0.72, 0.999, 1.0, 1.5), due in (false, true)
        s = set_wallet!(C.make_agent(:SPLIT_WALLET; rho = 50), body; info = round(Int, body * frac))
        due && (s.pending[10] = (1, (0.5, 0.5, 0.5, 0.5), 0.99))
        o = C.step_agent!(s, quiet(10; storm = storm, wake = due ? (0, 2) : (0, 0), x2 = (0.1, 1.8, -1.8, 0.0)))
        npen += o.pen > 0
        nsp += 1; (wallet_ok(s) && split_ok(s) && (s.alive == (s.E_body > 0 && s.E_act > 0))) || (badsp += 1)
    end
    push!(u1, ok!("SPLIT_WALLET grid ($nsp cases: E_body 1..999 incl. 100, E_info share 0..1, storm_ratio 0..1.5, due wrong answer; penalty hit in $npen): pools exact",
                  badsp == 0 && npen > 0))
    s = set_wallet!(C.make_agent(:SPLIT_WALLET; rho = 50), 101; info = 51)
    C.step_agent!(s, quiet(10; storm = 0.72))
    push!(u1, ok!("storm 0.72 at E_body 101 / E_info 51 / E_act 50 (sd 73, di 37, da 36 -> 14 / 14; only REST affordable, cost 4 from E_act): pools exact",
                  wallet_ok(s) && split_ok(s) && s.E_info == 14 && s.E_act == 10 && s.E_diss == 77 && s.alive))
    # 相互融通禁止: E_act が尽きたら E_info が残っていても借りずに死ぬ（r1.1）
    s = set_wallet!(C.make_agent(:SPLIT_WALLET; rho = 50), 493; info = 490)
    o = C.step_agent!(s, quiet(10))
    push!(u1, ok!("no borrowing: E_info 490 / E_act 3, act cost 4 from E_act only -> E_act 0, dead, E_info 490 kept, conserved",
                  o.act == C.ACT_REST && !s.alive && s.E_act == 0 && s.E_info == 490 && s.E_body == 490 && s.E_diss == 3 &&
                  s.E_env + s.E_body + s.E_diss == C.TOTAL_E && s.E_info + s.E_act == s.E_body))
    s = set_wallet!(C.make_agent(:SPLIT_WALLET; rho = 50), 1010; info = 1000)
    s.pending[10] = (1, (0.5, 0.5, 0.5, 0.5), 0.99)
    o = C.step_agent!(s, quiet(10; wake = (0, 2), x2 = (0.1, 1.8, -1.8, 0.0)))
    push!(u1, ok!("no borrowing: E_act 10 < A2 cost 15 -> ACT_A2 never chosen (chose $(o.act)), E_info untouched unless attending M1",
                  o.act != C.ACT_A2 && (o.act == C.ACT_ALL || s.E_info == 1000) && wallet_ok(s) && split_ok(s)))
    s = set_wallet!(C.make_agent(:SPLIT_WALLET; rho = 50), 1100; info = 1000)
    s.pending[10] = (1, (0.5, 0.5, 0.5, 0.5), 0.99)
    o = C.step_agent!(s, quiet(10; wake = (0, 2), x2 = (0.1, 1.8, -1.8, 0.0)))
    c2 = C.action_cost(o.act, 1.0, true)
    att1o = o.act == C.ACT_A1 || o.act == C.ACT_ALL
    push!(u1, ok!("no borrowing: wrong-answer penalty 340 taken from E_act 100 only (act $(o.act), pen $(o.pen)) -> E_act 0, dead, E_info kept",
                  o.pen == 340 && s.E_act == 0 && !s.alive && s.E_info == 1000 - (att1o ? c2 : 0) && s.E_body == s.E_info &&
                  s.E_diss == 1100 - s.E_body && wallet_ok(s) && split_ok(s)))
    s = set_wallet!(C.make_agent(:AT5_CORE), 500)
    C.step_agent!(s, quiet(10; storm = 1.0))
    push!(u1, ok!("storm_ratio 1.0 dissipates the whole body -> dead, conserved", !s.alive && s.E_body == 0 && s.E_diss == 500 && wallet_ok(s)))
    U["U1"] = all(u1)

    # ---------------- U2 ----------------
    say("U2: prefix truncation (future leak 0): frames t > t0 replaced by random extremes, t0 in {100, 405, 710}")
    u2 = Bool[]
    nsame = 0; ncmp = 0; nneg = 0; nnegok = 0
    junk = MersenneTwister(4242)
    for seed in U1_BAND
        st = make_streams(seed)
        for g in C.ALL_GROUPS
            fr = stream_for(st, g)
            base = run_group(g, fr; hashes = true)
            for t0 in (100, 405, 710)
                alt = [t <= t0 ? fr[t] : ef_with(fr[t], CoreInput(t, 100, (rand(junk, 0:3), rand(junk, 0:3)), Tuple(1e6 .* randn(junk, 4)),
                                                                     Tuple(1e6 .* randn(junk, 4)), (rand(junk, Bool), rand(junk, Bool)),
                                                                     0.5 + 2.5 * rand(junk), rand(junk))) for t in eachindex(fr)]
                b = run_group(g, alt; hashes = true)
                ncmp += 1
                nsame += base.acts[1:t0] == b.acts[1:t0] && base.hashes[1:t0] == b.hashes[1:t0]
                if g === :AT5_CORE && (base.res.t_death == 0 || base.res.t_death >= t0)   # 負の対照: t0 そのものを改変すると t0 の状態が変わる
                    alt2 = copy(alt)
                    alt2[t0] = ef_with(fr[t0], ci_with(fr[t0].core; env_stress = fr[t0].core.env_stress + 0.5))
                    c = run_group(g, alt2; hashes = true)
                    nneg += 1; nnegok += base.hashes[t0 - 1] == c.hashes[t0 - 1] && base.hashes[t0] != c.hashes[t0]
                end
            end
        end
    end
    push!(u2, ok!("acts and state_hash identical on 1..t0 for all $ncmp (seed, group, t0) cases", nsame == ncmp))
    push!(u2, ok!("negative control: altering frame t0 itself changes state_hash at t0 ($nnegok/$nneg alive AT5_CORE cases)", nneg > 0 && nnegok == nneg))
    U["U2"] = all(u2)

    # ---------------- U3 ----------------
    say("U3: counterfactual non-leakage: unselected modality x1 / x2 replaced by extremes and NaN -> state_hash identical every step")
    u3 = Bool[]
    ncase = 0; nid = 0; nneg = 0; nnegok = 0; nskip = 0
    for seed in U1_BAND
        st = make_streams(seed)
        for g in C.ALL_GROUPS
            fr = stream_for(st, g)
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
            # 負の対照: 選んだ側（有効な精査歩）の x を 1.7 倍にすると必ずどこかで不一致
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
    push!(u3, ok!("unselected-modality replacement (extreme and NaN): state_hash and acts bit-identical in $nid/$ncase runs", nid == ncase))
    push!(u3, ok!("negative control: scaling the selected modality changes state_hash in $nnegok/$nneg runs ($nskip runs never attend, e.g. ALWAYS_REST)", nneg > 0 && nnegok == nneg))
    U["U3"] = all(u3)

    # ---------------- U4 ----------------
    say("U4: coarse wake-up loophole probe on provisional band ", first(U4_BAND), "..", last(U4_BAND), " (first 36 train / last 36 validate)")
    o4 = u4_probe(U4_BAND)
    say_u4(o4, "provisional")
    U["U4"] = ok!("wake-only probes within 0.44..0.56 (positive control is diagnostic only)", o4[:pass] == 1.0)

    # ---------------- U5 ----------------
    say("U5: missing vs silent, zero-input guard, exclusive settlement, scale invariance")
    u5 = Bool[]
    f0 = (0.5, 0.5, 0.5, 0.5)
    am = C.make_agent(:AT5_CORE); am.pending[10] = (2, f0, 0.7)
    C.step_agent!(am, quiet(10; valid = (true, false), wake = (0, 0)))
    asl = C.make_agent(:AT5_CORE); asl.pending[10] = (2, f0, 0.7)
    C.step_agent!(asl, quiet(10; valid = (true, true), wake = (0, 0)))
    push!(u5, ok!("missing M2 (valid=false): pending popped, n_assoc / p_assoc untouched",
                  isempty(am.pending) && am.n_assoc[2] === 0.0 && am.p_assoc[2] === 0.55))
    push!(u5, ok!("silent M2 (valid=true, wake=0): n_assoc + 1, p_assoc * 0.40", isempty(asl.pending) && asl.n_assoc[2] === 1.0 && asl.p_assoc[2] === 0.55 * 0.40))
    aa = C.make_agent(:ALWAYS_ALL); aa.last_m1_slot = 3; aa.last_m1_t = 9
    C.step_agent!(aa, quiet(10; valid = (false, true), wake = (2, 0), x1 = (9.0, 9.0, 9.0, 9.0)))
    push!(u5, ok!("missing M1 with wake 2: no normaliser update, no slot, no pending, burst reset", aa.norm1.n == 0 && isempty(aa.pending) && aa.last_m1_slot == 0))
    cn = C.CausalNorm(0, 0.0)
    z1 = C.update_and_norm!(cn, (0.0, 0.0, 0.0, 0.0)); z2 = C.update_and_norm!(cn, (1e-13, 0.0, 0.0, 0.0))
    push!(u5, ok!("zero input (en <= 1e-12): returns zeros, only n increments, rms stays 0, no NaN",
                  z1 === (0.0, 0.0, 0.0, 0.0) && z2 === (0.0, 0.0, 0.0, 0.0) && cn.n == 2 && cn.rms === 0.0))
    for (lab, x2, wantpen) in (("wrong", (0.1, 1.8, -1.8, 0.0), true), ("right", (0.1, 1.8, 1.8, 0.0), false))
        e = C.make_agent(:ALWAYS_ALL); e.pending[10] = (1, f0, 0.9)
        d0 = e.E_diss; b0 = e.E_body
        o = C.step_agent!(e, quiet(10; wake = (0, 2), x2 = x2))
        cost = 29
        bon = floor(Int64, 270.0 * max(0.0, C.ELL_S + log(0.9)))
        good = wantpen ? (o.settled && o.pen == 340 && e.E_diss - d0 == cost + 340 && e.E_diss - d0 != cost + 680 && e.n_law[1] == 1.0) :
                         (o.settled && o.pen == 0 && o.bonus == bon && e.E_body == b0 - cost + bon && e.n_law[1] == 1.0)
        push!(u5, ok!("due settlement ($lab): settled once (n_law = 1, E_diss + $(wantpen ? "cost + 340, not + 680" : "cost only, bonus $bon"))", good))
    end
    e = C.make_agent(:ALWAYS_ALL)
    d0 = e.E_diss
    o = C.step_agent!(e, quiet(10; wake = (0, 2), x2 = (0.1, 1.8, -1.8, 0.0)))
    push!(u5, ok!("negative control: without a due pending the elseif branch fires (pen 340, no SGD settlement)",
                  !o.settled && o.pen == 340 && o.hit_obs == -1 && e.E_diss - d0 == 29 + 340 && e.n_law[1] == 0.0))
    # スケール不変: 2 の冪（128）はビット一致、100.0 は丸めで最大数 ulp
    st = make_streams(first(U1_BAND)); fr = st.frames
    maxd = 0.0; bit128 = true
    for ef in fr
        x = ef.core.x1
        f = C.update_and_norm!(C.CausalNorm(0, 0.0), x)
        f100 = C.update_and_norm!(C.CausalNorm(0, 0.0), 100.0 .* x)
        f128 = C.update_and_norm!(C.CausalNorm(0, 0.0), 128.0 .* x)
        maxd = max(maxd, maximum(abs.(f .- f100)))
        bit128 &= bits4(f) == bits4(f128)
    end
    push!(u5, ok!("normalised features: 128 * x bit-identical, 100.0 * x within 4 eps (max |diff| = $(maxd))", bit128 && maxd <= 4 * eps()))
    # 100.0 倍は実数としては厳密に不変だが、浮動小数点の丸めで正規化特徴が最大 1 ulp ずれる。行動・財布・p_assoc はビット一致、重みは丸め誤差内を確かめる
    nsame100 = 0; nsame128 = 0; ntot = 0; maxdw = 0.0; nwbit = 0
    for seed in U1_BAND
        st = make_streams(seed)
        for g in C.ALL_GROUPS
            fr = stream_for(st, g)
            base = run_group(g, fr)
            r100 = run_group(g, [ef_with(ef, ci_with(ef.core; x1 = 100.0 .* ef.core.x1, x2 = 100.0 .* ef.core.x2)) for ef in fr])
            r128 = run_group(g, [ef_with(ef, ci_with(ef.core; x1 = 128.0 .* ef.core.x1, x2 = 128.0 .* ef.core.x2)) for ef in fr])
            ntot += 1
            same(b, r) = b.acts == r.acts && b.agent.E_body == r.agent.E_body && b.agent.E_diss == r.agent.E_diss &&
                         reinterpret(UInt64, b.agent.p_assoc) == reinterpret(UInt64, r.agent.p_assoc)
            nsame100 += same(base, r100)
            maxdw = max(maxdw, maximum(abs.(base.agent.w .- r100.agent.w)))
            nwbit += reinterpret(UInt64, base.agent.w) == reinterpret(UInt64, r100.agent.w)
            nsame128 += same(base, r128) && reinterpret(UInt64, base.agent.w) == reinterpret(UInt64, r128.agent.w) && base.agent.pending == r128.agent.pending
        end
    end
    push!(u5, ok!("whole runs, x scaled by 100.0: acts / wallet / p_assoc bit-identical in $nsame100/$ntot, final weights within 1e-12 (max |dw| = $(maxdw); bit-identical in $nwbit/$ntot)",
                  nsame100 == ntot && maxdw <= 1e-12))
    push!(u5, ok!("whole runs, x scaled by 128 (power of two): acts / wallet / p_assoc / weights bit-identical in $nsame128/$ntot", nsame128 == ntot))
    U["U5"] = all(u5)

    # ---------------- U6 ----------------
    say("U6: per-step latency on this Mac (worst step after warm-up <= 2.0 ms) and Raspberry Pi (M = 3, d_m = 3) contract")
    u6 = Bool[]
    s1, s2, s3 = make_streams(U1_BAND[2]).frames, make_streams(U1_BAND[3]).frames, make_streams(U1_BAND[4]).frames
    long = vcat([ef.core for ef in s1], [ci_with(ef.core; t = ef.core.t + T_STEPS) for ef in s2], [ci_with(ef.core; t = ef.core.t + 2T_STEPS) for ef in s3])
    for g in C.ALL_GROUPS   # ウォームアップ（JIT）
        w = C.make_agent(g; rho = 50)
        for ci in long[1:1000]; C.step_agent!(w, ci); end
    end
    # r1.1: 計測は生存中の歩（step の前に alive）だけ。死後の即返却の歩は数えない
    # 死ぬ個体があるので、仮帯 U1_BAND・U4_BAND の各シードで新しい個体を走らせ、生存中の歩を群ごとに 1000 歩以上集める
    worst = 0.0; alive_steps = 0; per_g = Int[]
    for g in (:AT5_CORE, :CURIOSITY_ERR, :SPLIT_WALLET, :ALWAYS_ALL)
        n_g = 0
        GC.gc()
        for seed in vcat(collect(U1_BAND), collect(U4_BAND))
            w = C.make_agent(g; rho = 50)
            for ef in stream_for(make_streams(seed), g)
                w.alive || break
                t0 = time_ns(); C.step_agent!(w, ef.core); dt = (time_ns() - t0) / 1e6
                worst = max(worst, dt); n_g += 1
            end
            n_g >= 1000 && break
        end
        push!(per_g, n_g); alive_steps += n_g
    end
    push!(u6, ok!(@sprintf("worst alive step %.4f ms over %d alive steps (AT5_CORE / CURIOSITY_ERR / SPLIT_WALLET / ALWAYS_ALL = %s, each >= 1000) <= 2.0 ms",
                           worst, alive_steps, join(per_g, " / ")), all(>=(1000), per_g) && worst <= 2.0))
    fv = [[0.3, -1.2, 2.5], [4.0, 0.5, -0.25], [9.0, 9.0, 9.0]]
    fvc = deepcopy(fv)
    p1 = C.project_to_core_input(7, 100, [1, 2, 3], fv, [true, false, true]; env_stress = 1.4, storm_ratio = 0.0)
    p2 = C.project_to_core_input(7, 100, [1, 2, 3], fv, [true, false, true]; env_stress = 1.4, storm_ratio = 0.0)
    p3 = C.project_to_core_input(7, 100, [1, 2, 0], [fv[1], fv[2], [-5.0, 1e9, NaN]], [true, false, false]; env_stress = 1.4)
    push!(u6, ok!("M=3, d_m=3: first two modalities copied bit-exactly with zero padding, wake / valid / stress kept",
                  p1.x1 === (0.3, -1.2, 2.5, 0.0) && p1.x2 === (4.0, 0.5, -0.25, 0.0) && p1.wake == (1, 2) && p1.valid == (true, false) && p1.env_stress === 1.4 && p1.t == 7))
    push!(u6, ok!("deterministic (two calls ===), inputs not mutated, third modality never leaks", p1 === p2 && fv == fvc && p1 === p3))
    p6 = C.project_to_core_input(1, 100, [7, -2], [[1.0, 2.0, 3.0, 4.0, 5.0, 6.0], [1.0, 1.0]], [true, true])
    nin = sqrt(sum(abs2, [1.0, 2.0, 3.0, 4.0, 5.0, 6.0])); nout = sqrt(sum(abs2, collect(p6.x1)))
    push!(u6, ok!("d_m = 6 aggregated to (v1, v2, v3, sqrt(v4^2+v5^2+v6^2)) preserving the L2 norm; d_m = 2 padded; wake clamped to 0..3",
                  p6.x1[1:3] == (1.0, 2.0, 3.0) && p6.x1[4] === sqrt(16.0 + 25.0 + 36.0) && abs(nin - nout) <= 1e-12 * nin &&
                  p6.x2 === (1.0, 1.0, 0.0, 0.0) && p6.wake == (3, 0)))
    push!(u6, ok!("contract rejects M = 1, d_m = 1 and ragged wake / valid",
                  rejects(() -> C.project_to_core_input(1, 100, [1], [[1.0, 2.0]], [true])) &&
                  rejects(() -> C.project_to_core_input(1, 100, [1, 1], [[1.0], [1.0, 2.0]], [true, true])) &&
                  rejects(() -> C.project_to_core_input(1, 100, [1, 1, 1], [[1.0, 2.0], [1.0, 2.0]], [true, true]))))
    # 3 モダリティ × 3 次元のセンサ列（合成ストリームの先頭 3 次元＋雑多な第 3 モダリティ）を 2 回、第 3 モダリティを変えて 1 回
    junk = MersenneTwister(99)
    raw = [(ef.core.t, [ef.core.wake[1], ef.core.wake[2], rand(junk, 0:3)], [collect(ef.core.x1[1:3]), collect(ef.core.x2[1:3]), randn(junk, 3)],
            [ef.core.valid[1], ef.core.valid[2], rand(junk, Bool)], ef.core.env_stress, ef.core.storm_ratio) for ef in s1]
    function rpi_run(rows; alt3 = false)
        a = C.make_agent(:AT5_CORE); hs = String[]
        for (t, wv, fvv, vv, es, sr) in rows
            fvv2 = alt3 ? [fvv[1], fvv[2], 1e6 .* fvv[3]] : fvv
            wv2 = alt3 ? [wv[1], wv[2], 3 - wv[3]] : wv
            C.step_agent!(a, C.project_to_core_input(t, 100, wv2, fvv2, vv; env_stress = es, storm_ratio = sr)); push!(hs, C.state_hash(a))
        end
        hs
    end
    ha, hb, hc = rpi_run(raw), rpi_run(raw), rpi_run(raw; alt3 = true)
    push!(u6, ok!("end-to-end through project_to_core_input (1000 steps): replay bit-identical, third modality changes nothing", ha == hb && ha == hc))
    U["U6"] = all(u6)

    # ---------------- U7 ----------------
    say("U7: existing 34 freeze manifests intact (34 bodies, 173 entries), AT5-REAL r2 not yet frozen, band lock, stamps, freeze verifier, one-shot guards")
    u7 = Bool[]
    exp = joinpath(REPO, "experiments")
    total = 0; good = 0
    allok = length(LEGACY_FREEZES) == N_LEGACY && sum(x -> x[2], LEGACY_FREEZES) == LEGACY_TOTAL
    selfok = length(LEGACY_FREEZES) == N_LEGACY; nself = 0
    for (f, nexp, sha) in LEGACY_FREEZES
        p = joinpath(exp, f)
        isfile(p) || (say(@sprintf("    %-40s MISSING", f)); allok = false; selfok = false; continue)
        raw = read(p)                       # 1 回だけ読み、同じ raw で本体 SHA と収録項目の両方を照合する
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
    push!(u7, ok!("SHA-256 (Julia) of the entries of $(length(LEGACY_FREEZES)) legacy manifests: $(good)/$(LEGACY_TOTAL) OK", allok && good == total == LEGACY_TOTAL))
    push!(u7, ok!("legacy manifests themselves match the reference SHA-256: $(nself)/$(length(LEGACY_FREEZES))", selfok && nself == N_LEGACY))
    expect_unfrozen && push!(u7, ok!("AT5-REAL r2 freeze not yet created (unit mode)", !isfile(FREEZE)))
    push!(u7, ok!("band lock: CAL / DEV / EVAL seeds rejected while locked, other 7316xxxx (incl. consumed 73167xxx) always rejected",
                  !CAL_OPEN[] && !DEV_OPEN[] && !EVAL_OPEN[] &&
                  all(s -> rejects(() -> make_streams(s)), (73168701, 73168772, 73168101, 73168172, 73168401, 73168472, 73168000, 73168999, 73167701, 73167101, 73167401, 73167472, 73166101, 73165401, 73160000, 73169999)) &&
                  check_seed(701801) && check_seed(73159999)))
    push!(u7, ok!("bands: CAL 73168701..72, DEV 73168101..72, EVAL 73168401..72 (N = 72 each, disjoint); unit bands outside 7316xxxx",
                  CAL_BAND == 73168701:73168772 && DEV_BAND == 73168101:73168172 && EVAL_BAND == 73168401:73168472 &&
                  all(b -> length(b) == 72, (CAL_BAND, DEV_BAND, EVAL_BAND)) &&
                  isempty(intersect(CAL_BAND, DEV_BAND)) && isempty(intersect(DEV_BAND, EVAL_BAND)) && isempty(intersect(CAL_BAND, EVAL_BAND)) &&
                  all(s -> !(73_160_000 <= s <= 73_169_999), vcat(collect(U1_BAND), collect(U4_BAND)))))
    push!(u7, ok!("CAL rho* selection: max alive -> max median E -> smallest rho",
                  select_rho(Dict(10 => (3, 0.0), 20 => (3, 0.0), 30 => (2, 9e9))) == 10 &&
                  select_rho(Dict(10 => (3, 0.0), 20 => (3, 1.0))) == 20 && select_rho(Dict(10 => (3, 9e9), 90 => (4, 0.0))) == 90))
    push!(u7, ok!("predictions.md lists P1..P18", (s = read(joinpath(ROOT, "predictions.md"), String); all(i -> occursin("**P$(i)**", s), 1:18))))
    mktempdir() do dir
        push!(u7, ok!("stamps are O_EXCL", excl_stamp!(dir, CAL_STARTED, "x") && rejects(() -> excl_stamp!(dir, CAL_STARTED, "x"))))
        sub = mkpath(joinpath(dir, "experiments", "at5_r2_real_core")); sp = mkpath(joinpath(dir, "discussion", "specs"))
        for f in FILES; cp(joinpath(ROOT, f), joinpath(sub, f)); end
        cp(SPEC, joinpath(sp, basename(SPEC)))
        body = join([digest(joinpath(sub, f)) * "  experiments/at5_r2_real_core/" * f for f in FILES], "\n") * "\n" *
               digest(joinpath(sp, basename(SPEC))) * "  discussion/specs/" * basename(SPEC) * "\n"
        vm(b) = verify_manifest(b; root = sub, spec = joinpath(sp, basename(SPEC)), repo = dir)
        push!(u7, ok!("freeze verifier accepts a correct 4-file manifest", vm(body) == 4))
        push!(u7, ok!("freeze verifier rejects a tampered digest", rejects(() -> vm(replace(body, r"^[0-9a-f]" => "x"; count = 1)))))
        push!(u7, ok!("freeze verifier rejects an incomplete manifest", rejects(() -> vm(join(split(body, '\n')[1:2], "\n")))))
        fz = joinpath(dir, "experiments", "freeze-at5-real-core.txt"); write(fz, body)
        rsA = digest(joinpath(sub, "run_at5_r2_real.jl"))   # 一時の写し（版 A）を「単一読込で起動した実行中のランナー」とみなす
        push!(u7, ok!("verify_freeze on the temp manifest: 4/4 OK, returns SHA-256 of the bytes read",
                      verify_freeze(fz; root = sub, spec = joinpath(sp, basename(SPEC)), repo = dir, runner_sha = rsA) == digest(fz)))
        push!(u7, ok!("verify_freeze refuses a direct launch (empty RUNNER_BOOT_SHA)",
                      rejects(() -> verify_freeze(fz; root = sub, spec = joinpath(sp, basename(SPEC)), repo = dir, runner_sha = ""))))
        push!(u7, ok!("verify_freeze rejects a manifest whose core / runner differ from the running (boot) bytes",
                      rejects(() -> verify_freeze(fz; root = sub, spec = joinpath(sp, basename(SPEC)), repo = dir, runner_sha = "0"^64)) &&
                      rejects(() -> verify_freeze(fz; root = sub, spec = joinpath(sp, basename(SPEC)), repo = dir, runner_sha = rsA, core_sha = "0"^64))))
        push!(u7, ok!("boot SHA-256 of core equals disk; runner boot SHA is empty (direct) or equals disk (single-read boot)",
                      CORE_BOOT_SHA == digest(CORE_PATH) && (isempty(RUNNER_BOOT_SHA) || RUNNER_BOOT_SHA == digest(joinpath(ROOT, "run_at5_r2_real.jl")))))
        # 版 A の SHA を RUNNER_BOOT_SHA に持ったまま、ディスク上のランナーとマニフェストを整合する凍結版 B へ差し替えても拒否する
        bodyA = read(fz)
        write(joinpath(sub, "run_at5_r2_real.jl"), read(joinpath(sub, "run_at5_r2_real.jl"), String) * "\n# frozen B\n")
        write(fz, join([digest(joinpath(sub, f)) * "  experiments/at5_r2_real_core/" * f for f in FILES], "\n") * "\n" *
                  digest(joinpath(sp, basename(SPEC))) * "  discussion/specs/" * basename(SPEC) * "\n")
        push!(u7, ok!("verify_freeze rejects a consistent frozen B on disk while running A (boot SHA = A)",
                      verify_manifest(read(fz, String); root = sub, spec = joinpath(sp, basename(SPEC)), repo = dir) == 4 &&
                      rejects(() -> verify_freeze(fz; root = sub, spec = joinpath(sp, basename(SPEC)), repo = dir, runner_sha = rsA))))
        cp(joinpath(ROOT, "run_at5_r2_real.jl"), joinpath(sub, "run_at5_r2_real.jl"); force = true); write(fz, bodyA)
        od = mkpath(joinpath(dir, "out"))
        push!(u7, ok!("DEV guard passes on an empty out/ and refuses when out/dev.log exists", dev_guard(od) && (write(joinpath(od, "dev.log"), "x"); rejects(() -> dev_guard(od)))))
        push!(u7, ok!("DEV refused without cal_done.stamp (even with cal_rho_star.txt)",
                      (write(joinpath(od, RHO_FILE), "rho_star = 70\n"); rejects(() -> read_cal(od; freeze = fz)))))
        cd_ = joinpath(od, CAL_DONE)
        write(cd_, cal_body(70, true; freeze = fz))
        push!(u7, ok!("DEV reads rho_star 70 and u4_cal PASS from a matching cal_done.stamp", read_cal(od; freeze = fz) == (rho = 70, u4 = true)))
        write(joinpath(od, RHO_FILE), "rho_star = 20\n")
        push!(u7, ok!("DEV refused when cal_rho_star.txt disagrees with cal_done.stamp", rejects(() -> read_cal(od; freeze = fz))))
        write(joinpath(od, RHO_FILE), "rho_star = 70\n")
        write(cd_, replace(cal_body(70, true; freeze = fz), r" [0-9a-f]{64}" => " " * "0"^64))
        push!(u7, ok!("DEV refused when cal_done.stamp carries another freeze SHA-256", rejects(() -> read_cal(od; freeze = fz))))
        write(cd_, cal_body(75, true; freeze = fz))
        push!(u7, ok!("DEV refused when rho_star is off the grid", rejects(() -> read_cal(od; freeze = fz))))
        write(cd_, cal_body(70, true; freeze = fz))
        push!(u7, ok!("EVAL refused without dev_pass.stamp", rejects(() -> eval_guard(od; root = sub, freeze = fz))))
        write(joinpath(od, DEV_PASS), pass_body(70; root = sub, freeze = fz))
        push!(u7, ok!("EVAL accepted with a matching dev_pass.stamp (rho_star 70 = cal_done)", eval_guard(od; root = sub, freeze = fz).rho == 70))
        write(cd_, cal_body(20, true; freeze = fz)); rm(joinpath(od, RHO_FILE))
        push!(u7, ok!("EVAL refused when rho_star in cal_done.stamp is rewritten after DEV (20 != 70)", rejects(() -> eval_guard(od; root = sub, freeze = fz))))
        write(joinpath(od, DEV_PASS), pass_body(20; root = sub, freeze = fz)); write(cd_, cal_body(70, true; freeze = fz))
        push!(u7, ok!("EVAL refused when rho_star in dev_pass.stamp is rewritten (20 != 70)", rejects(() -> eval_guard(od; root = sub, freeze = fz))))
        write(joinpath(od, DEV_PASS), pass_body(70; root = sub, freeze = fz))
        write(joinpath(sub, "run_at5_r2_real.jl"), "tampered")
        push!(u7, ok!("EVAL refused when run_at5_r2_real.jl no longer matches dev_pass.stamp", rejects(() -> eval_guard(od; root = sub, freeze = fz))))
        write(joinpath(od, "eval.log"), "x")
        push!(u7, ok!("EVAL refused when out/eval.log exists", rejects(() -> eval_guard(od; root = sub, freeze = fz))))
        write(joinpath(sub, FILES[3]), "tampered"); push!(u7, ok!("freeze verifier rejects a modified file", rejects(() -> vm(body))))
    end
    # TOCTOU: 開始時の検証後に、ファイルと凍結マニフェストを整合する別版へ差し替えたら印を出さない
    mktempdir() do dir
        sub = mkpath(joinpath(dir, "experiments", "at5_r2_real_core")); sp = mkpath(joinpath(dir, "discussion", "specs"))
        for f in FILES; cp(joinpath(ROOT, f), joinpath(sub, f)); end
        spec = joinpath(sp, basename(SPEC)); cp(SPEC, spec)
        mf() = join([digest(joinpath(sub, f)) * "  experiments/at5_r2_real_core/" * f for f in FILES], "\n") * "\n" *
               digest(spec) * "  discussion/specs/" * basename(SPEC) * "\n"
        fz = joinpath(dir, "experiments", "freeze-at5-real-core.txt"); write(fz, mf())
        vf(p) = (verify_manifest(read(p, String); root = sub, spec = spec, repo = dir) == 4 || error("bad"); digest(p))
        od1, od2, od3 = mkpath(joinpath(dir, "o1")), mkpath(joinpath(dir, "o2")), mkpath(joinpath(dir, "o3"))
        fd0 = vf(fz); snap0 = take_snap(fd0; root = sub)
        push!(u7, ok!("issue_cal_done! / issue_dev_pass! issue when nothing changed",
                      issue_cal_done!(od1, 70, true, fd0; freeze = fz, verify = vf) && read_cal(od1; freeze = fz).rho == 70 &&
                      issue_dev_pass!(od1, 70, snap0; root = sub, freeze = fz, verify = vf) && eval_guard(od1; root = sub, freeze = fz).rho == 70))
        write(joinpath(sub, "run_at5_r2_real.jl"), read(joinpath(sub, "run_at5_r2_real.jl"), String) * "\n# swapped\n"); write(fz, mf())
        push!(u7, ok!("swapped (consistent) freeze after start: verifier passes but differs from start", vf(fz) != fd0))
        push!(u7, ok!("issue_cal_done! refuses after a mid-run consistent swap (no cal_done.stamp)",
                      rejects(() -> issue_cal_done!(od2, 70, true, fd0; freeze = fz, verify = vf)) && !isfile(joinpath(od2, CAL_DONE))))
        push!(u7, ok!("issue_dev_pass! refuses after a mid-run consistent swap (no dev_pass.stamp)",
                      rejects(() -> issue_dev_pass!(od3, 70, snap0; root = sub, freeze = fz, verify = vf)) && !isfile(joinpath(od3, DEV_PASS))))
        # 単一読込: 照合後・ダイジェスト算出直前に整合する別版 B へ差し替えても、verify_freeze は A の fd を返す
        rvf(p; hook = nothing) = verify_freeze(p; root = sub, spec = spec, repo = dir, hook = hook,
                                              runner_sha = digest(joinpath(sub, "run_at5_r2_real.jl")))   # 一時の差し替え版を「実行中」とみなす
        fdA = digest(fz)
        swapB() = (write(joinpath(sub, "run_at5_r2_real.jl"), read(joinpath(sub, "run_at5_r2_real.jl"), String) * "\n# swapped B\n"); write(fz, mf()))
        fdR = rvf(fz; hook = swapB)
        push!(u7, ok!("verify_freeze returns the digest of the bytes it checked (A), not the swapped-in B",
                      fdR == fdA && digest(fz) != fdA && rvf(fz) == digest(fz)))
        od4, od5 = mkpath(joinpath(dir, "o4")), mkpath(joinpath(dir, "o5")); snapA = take_snap(fdA; root = sub)
        push!(u7, ok!("issue_cal_done! / issue_dev_pass! refuse B after an in-verify swap (no stamps)",
                      rejects(() -> issue_cal_done!(od4, 70, true, fdR; freeze = fz, verify = rvf)) && !isfile(joinpath(od4, CAL_DONE)) &&
                      rejects(() -> issue_dev_pass!(od5, 70, snapA; root = sub, freeze = fz, verify = rvf)) && !isfile(joinpath(od5, DEV_PASS))))
    end
    U["U7"] = all(u7)

    # ---------------- U8 ----------------
    say("U8: core is byte-identical to the r1.1 frozen core (freeze-at5-real-core.txt entry = CORE_BOOT_BYTES = disk CORE_PATH)")
    u8 = Bool[]
    m11 = try r11_core_sha() catch; "" end
    push!(u8, ok!("r1.1 freeze lists $R11_CORE_ENTRY once with SHA-256 $R11_CORE_SHA", m11 == R11_CORE_SHA))
    push!(u8, ok!("three-way match: manifest $(m11[1:min(end, 12)])... = CORE_BOOT_SHA $(CORE_BOOT_SHA[1:12])... = disk $(digest(CORE_PATH)[1:12])...",
                  core_triple_ok(; manifest = m11)))
    push!(u8, ok!("r1.1 core on disk is still the frozen bytes", digest(joinpath(REPO, R11_CORE_ENTRY)) == R11_CORE_SHA))
    mktempdir() do dir
        q = joinpath(dir, "at5_real_core.jl"); b = copy(CORE_BOOT_BYTES); b[end ÷ 2] ⊻= 0x01; write(q, b)
        push!(u8, ok!("counterexample: a 1-byte-modified temp copy breaks the match (disk and boot sides)",
                      digest(q) != R11_CORE_SHA && !core_triple_ok(; manifest = m11, disk = digest(q)) &&
                      !core_triple_ok(; manifest = m11, boot = bytes2hex(sha256(b)))))
        fz = joinpath(dir, "freeze.txt")
        write(fz, digest(q) * "  " * R11_CORE_ENTRY * "\n")
        push!(u8, ok!("counterexample: a manifest listing another core SHA is rejected", !core_triple_ok(; manifest = r11_core_sha(fz))))
        write(fz, R11_CORE_SHA * "  " * R11_CORE_ENTRY * "\n" * R11_CORE_SHA * "  " * R11_CORE_ENTRY * "\n")
        push!(u8, ok!("counterexample: a manifest listing the core twice is refused", rejects(() -> r11_core_sha(fz))))
        push!(u8, ok!("mode_cal guard assert_r11_core_match! passes on the frozen core, refuses a 1-byte-modified core and another SHA",
                      assert_r11_core_match!() &&
                      rejects(() -> assert_r11_core_match!(; disk = digest(q))) &&
                      rejects(() -> assert_r11_core_match!(; boot = bytes2hex(sha256(b)))) &&
                      rejects(() -> assert_r11_core_match!(; manifest = digest(q))) &&
                      rejects(() -> assert_r11_core_match!(; r11_disk = digest(q)))))
    end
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
    assert_r11_core_match!()
    mkpath(OUT)
    (isfile(joinpath(OUT, RHO_FILE)) || isfile(joinpath(OUT, CAL_DONE))) && error("out/$RHO_FILE or $CAL_DONE exists: CAL already done")
    excl_stamp!(OUT, CAL_STARTED, "CAL_STARTED $fd\n")
    CAL_OPEN[] = true
    band = CAL_BAND; n = length(band)
    say("CAL ", first(band), "..", last(band), " (N = ", n, ") SPLIT_WALLET rho grid ", collect(RHO_GRID), " freeze=", fd)
    tab = Dict{Int,Tuple{Int,Float64}}()
    for ρ in RHO_GRID
        v = run_band(band, ρ; groups = (:SPLIT_WALLET,))[:SPLIT_WALLET]
        tab[ρ] = (alive_n(v), medE(v))
        say("rho=", ρ, " alive=", tab[ρ][1], "/", n, " medE=", tab[ρ][2])
    end
    ρs = select_rho(tab)
    say("rho_star = ", ρs, " (max alive -> max median E_end -> smallest rho)")
    o4 = u4_probe(band)
    say_u4(o4, "CAL")
    u4 = o4[:pass] == 1.0
    say("U4 on CAL: ", u4 ? "PASS" : "FAIL")
    say("-- sensitivity disclosure (not a gate): AT5_CORE and SPLIT_WALLET(rho_star) --")
    for (name, P) in sens_points()
        S = run_band(band, ρs; groups = (:AT5_CORE, :SPLIT_WALLET), P = P)
        for g in (:AT5_CORE, :SPLIT_WALLET)
            v = S[g]
            say(rpad(name, 9), " ", rpad(string(g), 13), " alive=", alive_n(v), "/", n, " medE=", medE(v), " L1=", r4(l1_itt(v)),
                " Ph4=", r4(ph4_rate(v)), " Ph5=", r4(ph5_rate(v)), " TV=", r4(tv_rate(v)))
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
    U["pass"] || (say("VERDICT: AT5_R2_DEV_REFUSED (unit failed, dev_started.stamp not taken)"); flush_log("dev_refused.log"); return 1)
    excl_stamp!(OUT, DEV_STARTED, "DEV_STARTED $fd\n")
    DEV_OPEN[] = true
    say("dev_started.stamp created (O_EXCL). DEV ", first(DEV_BAND), "..", last(DEV_BAND), " rho_star=", c.rho, " u4_cal=", c.u4, " freeze=", fd)
    t0 = time()
    R = run_band(DEV_BAND, c.rho)
    say("DEV runs done in ", r4(time() - t0), " s")
    report(R, c.rho)
    j = judge(R, c.rho; unit_pass = U["pass"], u4_cal = c.u4)
    pass = j.pass
    if pass
        issue_dev_pass!(OUT, c.rho, snap)
        say("VERDICT: AT5_R2_DEV_PASS (dev_pass.stamp issued)")
    else
        say("VERDICT: AT5_R2_DEV_FAIL (dev_pass.stamp NOT issued; EVAL stays sealed)")
    end
    say_p18(j, pass && isfile(joinpath(OUT, DEV_PASS)))
    flush_log("dev.log")
    pass ? 0 : 1
end
function mode_eval()
    fd = verify_freeze()
    c = eval_guard(OUT)
    U = unit_checks(; expect_unfrozen = false)
    U["pass"] || (say("VERDICT: AT5_R2_EVAL_REFUSED (unit failed)"); flush_log("eval_refused.log"); return 1)
    excl_stamp!(OUT, EVAL_STARTED, "EVAL_STARTED $fd\n")
    EVAL_OPEN[] = true
    say("eval_started.stamp created (O_EXCL). EVAL ", first(EVAL_BAND), "..", last(EVAL_BAND), " rho_star=", c.rho, " freeze=", fd)
    R = run_band(EVAL_BAND, c.rho)
    report(R, c.rho)
    j = judge(R, c.rho; unit_pass = U["pass"], u4_cal = c.u4)
    pass = j.pass
    say(pass ? "VERDICT: AT5_R2_EVAL_PASS" : "VERDICT: AT5_R2_EVAL_FAIL")
    say_p18(j, pass && isfile(joinpath(OUT, EVAL_STARTED)))
    flush_log("eval.log")
    pass ? 0 : 1
end
function main(args)
    i = findfirst(==("--mode"), args)
    (i === nothing || i == length(args)) && (println("usage: run_at5_r2_real.jl --mode unit|cal|dev|eval"); return 2)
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
