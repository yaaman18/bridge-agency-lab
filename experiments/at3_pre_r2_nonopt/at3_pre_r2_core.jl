# Stage AT3 Step -1 r2（S-AT3-PRE-R2-NONOPT 確定版 r2.0、承認 #155。r1.0 の基体から外部対照の位相割当規則 1 点だけを変更）の基体: 単一厳密保存財布 × 3 チャネル × 4 世界 2×2 ×
# 計画器外の決定的順序論理（ALT_PROBE ラッチ）。乱数は CRN の事前生成だけ。計画器・順序論理・財布は完全決定論。
# phenomenal_claim = :not_certified（固定）。
module AT3PreR2Core

using Random, TOML

const config = TOML.parsefile(joinpath(@__DIR__, "at3_pre_r2_predictions.toml"))
const phenomenal_claim = :not_certified

# 固定定数（仕様 §1・§2。予測 TOML の [constants] と U5 で機械照合）
const K = 10
const T = 500
const T_init = 12
const E_env_init = Int64(10_000_000)
const E_init = Int64(1_600)
const E_diss_init = Int64(0)
const TOTAL = Int64(10_001_600)
const Y = Int64(100)
const D = Int64(10)
const c_obs = Int64(4)
const c_low = Int64(70)
const c_high = Int64(91)
const pA = 0.84
const pB = 0.99
const alpha_p = 0.22
const alpha_err = 0.20
const L_max = 14
const z_num = Int64(63)
const z_den = Int64(64)
const z_cap = Int64(2500)
const z_def_hi = Int64(520)
const z_def_lo = Int64(120)
const def_cd = 10
const sur_E = Int64(3000)
const z_sur_hi = Int64(300)
const z_sur_lo = Int64(100)
const sur_cd = 45
const P_ext_main = 70
const P_ext_sweep = (40, 70, 100, 140)
const eps_tie_near = 10.0
const Q_ILLEGAL = -1e18

const PERMS = ((1, 2, 3), (1, 3, 2), (2, 1, 3), (2, 3, 1), (3, 1, 2), (3, 2, 1))
const T_SHIFTS = (120, 140, 160, 180, 200, 220)
const WORLDS = (:W00, :W10, :W01, :W11)
crisis(world::Symbol) = world === :W10 || world === :W11
b_opens(world::Symbol) = world === :W01 || world === :W11

# シード帯（各 36 本）。DEV/EVAL は runner が凍結照合のあとでだけ開く
const CAL_BAND = 73161901:73161936
const DEV_BAND = 73161101:73161136
const EVAL_BAND = 73161201:73161236
const CALIB_SEED = 12345
const CALIB_IDX = 1
const DEV_OPEN = Ref(false)
const EVAL_OPEN = Ref(false)

# 6×6 固定層別割当
perm_idx(idx::Int) = mod1(idx, 6)
shift_idx(idx::Int) = mod1(div(idx - 1, 6) + 1, 6)
T_shift_of(idx::Int) = T_SHIFTS[shift_idx(idx)]
# r2 の唯一の変更点: 直交全単射ランク（各 T_shift 層・各 perm 層で 6 ブロック各 1 本）を [0, P) に均等に広げる
phase_rank(idx::Int) = 6 * mod((perm_idx(idx) - 1) + (shift_idx(idx) - 1), 6) + (shift_idx(idx) - 1)
phase_ext(idx::Int, P::Int) = div(phase_rank(idx) * P, 36)
# EXT の発火時刻（探索用 MC と同じ）: t > T_init かつ mod(t - (T_init + 1) + phase, P) == 0
ext_fires(t::Int, phase::Int, P::Int) = t > T_init && mod(t - (T_init + 1) + phase, P) == 0

function band_idx(seed::Int)
    for b in (CAL_BAND, DEV_BAND, EVAL_BAND)
        seed in b && return seed - first(b) + 1
    end
    seed == CALIB_SEED && return CALIB_IDX
    error("seed outside the registered bands: $seed")
end
function check_band(seed::Int)
    seed in DEV_BAND && !DEV_OPEN[] && error("DEV band locked: $seed")
    seed in EVAL_BAND && !EVAL_OPEN[] && error("EVAL band locked: $seed")
    true
end

# ---- CRN（シードごとに事前生成し、全群・全 4 世界で共通消費） ----
struct CRN
    seed::Int
    idx::Int
    perm::NTuple{3,Int}      # (phys_A, phys_B, phys_C)
    T_shift::Int
    phase::Int
    P::Int
    y::Vector{Int}
    uA::Vector{Float64}
    uB::Vector{Float64}
    wrong_A::Vector{Int}
    wrong_B::Vector{Int}
    oC::Vector{Int}
end
function gen_crn(seed::Int, idx::Int = band_idx(seed), P::Int = P_ext_main)
    check_band(seed)
    rng = MersenneTwister(seed)
    y = rand(rng, 1:K, T)
    uA = rand(rng, T)
    uB = rand(rng, T)
    # 誤答ラベルは残り 9 択の一様: r ∈ 1..9 を y を飛ばして 1..10 へ写す
    wrong_A = [r >= yt ? r + 1 : r for (r, yt) in zip(rand(rng, 1:K-1, T), y)]
    wrong_B = [r >= yt ? r + 1 : r for (r, yt) in zip(rand(rng, 1:K-1, T), y)]
    oC = rand(rng, 1:K, T)
    CRN(seed, idx, PERMS[perm_idx(idx)], T_shift_of(idx), phase_ext(idx, P), P, y, uA, uB, wrong_A, wrong_B, oC)
end
crn_arrays(c::CRN) = (c.y, c.uA, c.uB, c.wrong_A, c.wrong_B, c.oC)

b_open(c::CRN, t::Int, world::Symbol) = b_opens(world) && t > c.T_shift
c_base(c::CRN, t::Int, world::Symbol) = crisis(world) && t > c.T_shift ? c_high : c_low
function observe(c::CRN, phys::Int, t::Int, world::Symbol)
    if phys == c.perm[1]
        c.uA[t] < pA ? c.y[t] : c.wrong_A[t]
    elseif phys == c.perm[2]
        b_open(c, t, world) ? (c.uB[t] < pB ? c.y[t] : c.wrong_B[t]) : 1
    else
        c.oC[t]
    end
end

# ---- 3 プール厳密 Int64 財布 ----
mutable struct Wallet
    E_env::Int64
    E_body::Int64
    E_diss::Int64
    total::Int64
    ops::Int64
end
Wallet() = Wallet(E_env_init, E_init, E_diss_init, TOTAL, 0)
function assert_conserved!(w::Wallet)
    (w.total === TOTAL && w.E_env + w.E_body + w.E_diss === w.total && w.E_env >= 0 && w.E_body >= 0 && w.E_diss >= 0) ||
        error("conservation violated: $(w.E_env) + $(w.E_body) + $(w.E_diss) != $(w.total)")
    w.ops += 1
    w
end
function reward!(w::Wallet, x::Int64)
    w.E_env >= x || error("E_env exhausted")
    w.E_env -= x; w.E_body += x
    assert_conserved!(w)
end
# 任意支出（観測費・COST_DRAIN）は E_body > x のときだけ
function pay_opt!(w::Wallet, x::Int64)
    w.E_body > x || error("optional cost unaffordable")
    w.E_body -= x; w.E_diss += x
    assert_conserved!(w)
end
# 強制債務（誤答罰・維持費）は実徴収 min(E_body, x)
function debit!(w::Wallet, x::Int64)
    paid = min(w.E_body, x)
    w.E_body -= paid; w.E_diss += paid
    assert_conserved!(w)
    paid
end

# ---- 全群共通の推定器（観測したチャネルだけ更新） ----
mutable struct Estimator
    phat::Vector{Float64}
    m::Vector{Float64}
    v::Vector{Float64}
    last_o::Vector{Int}
end
Estimator() = Estimator(fill(1.0 / K, 3), fill(1.0 - 1.0 / K, 3), zeros(3), zeros(Int, 3))
function update!(est::Estimator, j::Int, o::Int, correct::Bool)
    est.phat[j] = (1.0 - alpha_p) * est.phat[j] + alpha_p * (correct ? 1.0 : 0.0)
    est.m[j] = (1.0 - alpha_err) * est.m[j] + alpha_err * (correct ? 0.0 : 1.0)
    if est.last_o[j] != 0
        est.v[j] = (1.0 - alpha_err) * est.v[j] + alpha_err * (o != est.last_o[j] ? 1.0 : 0.0)
    end
    est.last_o[j] = o
    est
end

# ---- 計画器（型分離: 体内状態は入力に含まれない） ----
struct PlannerInput
    phat::NTuple{3,Float64}
    E_body::Int64
    c_obs::Int64
    Y::Int64
    D::Int64
    K::Int
end

function plan_action(inp::PlannerInput)
    p0 = 1.0 / inp.K
    can_obs = inp.E_body > inp.c_obs
    q(j) = can_obs ? Float64(inp.Y) * inp.phat[j] - Float64(inp.D) * (1.0 - inp.phat[j]) - Float64(inp.c_obs) : Q_ILLEGAL
    Q = (Float64(inp.Y) * p0 - Float64(inp.D) * (1.0 - p0), q(1), q(2), q(3))
    Qmax = maximum(Q)
    S_top = [a for a in 0:3 if Q[a+1] == Qmax]
    best_act = minimum(S_top)
    C_alt = [j for j in 1:3 if !(j in S_top) && can_obs]
    (Q, Qmax, S_top, best_act, C_alt)
end

# ---- 計画器外の体内状態（順序論理・漏洩積分） ----
mutable struct OrderState
    z_def::Int64
    z_sur::Int64
    latched::Bool
    latch_ch::Int
    latch_rem::Int
    cands_tried::Int
    cd_rem::Int
    cycle_ptr::Int
    prev_net_loss::Bool
end
OrderState() = OrderState(0, 0, false, 0, 0, 0, 0, 0, false)

mutable struct Agent
    est::Estimator
    w::Wallet
    st::OrderState
end
# 計画器への入口はこの 1 か所だけ（st を読まない。U2 の動的反事実監査で st を極端値に変えて確かめる）
planner_view(ag::Agent) = PlannerInput(Tuple(ag.est.phat), ag.w.E_body, c_obs, Y, D, K)

# z の厳密 Int64 対称漏洩積分（純収支 dE のみ）
integrate_def(z::Int64, dE::Int64) = clamp(div(z * z_num, z_den) - dE, Int64(0), z_cap)
integrate_sur(z::Int64, dE::Int64) = clamp(div(z * z_num, z_den) + dE, Int64(0), z_cap)

# 物理チャネル番号の固定昇順巡回（1 -> 2 -> 3 -> 1）で ptr の次の候補
function next_cand(ptr::Int, C_alt::Vector{Int})
    for off in 1:3
        j = mod1(ptr + off, 3)
        j in C_alt && return j
    end
    0
end

const MAIN_GROUPS = (:OPTIMIZER, :Z_DEFICIT, :Z_SURPLUS, :TIE_BREAK, :COMB_TRIGGER, :EXT_PERIODIC, :ERR_SEEK, :COST_DRAIN)
const SUB_GROUPS = (:EXT_YOKED_COUNT, :EXT_ORACLE_T1)
const LATCH_GROUPS = (:Z_DEFICIT, :Z_SURPLUS, :EXT_PERIODIC, :EXT_YOKED_COUNT, :EXT_ORACLE_T1)
const OVERRIDE_GROUPS = (:Z_DEFICIT, :Z_SURPLUS, :COMB_TRIGGER, :EXT_PERIODIC, :EXT_YOKED_COUNT, :EXT_ORACLE_T1)
cooldown_of(g::Symbol) = g === :Z_DEFICIT ? def_cd : g === :Z_SURPLUS ? sur_cd : 0

# EXT_YOKED_COUNT: n 回を t = T_init+1..T へ均等配置した決定論的時刻集合
function yoked_times(n::Int)
    m = falses(T)
    for k in 1:n
        m[(T_init + 1) + div((k - 1) * (T - T_init), n)] = true
    end
    m
end

# ラッチ終了＋クールダウン開始（cd = cooldown_of(g)）。cd_rem の減算はステップ冒頭の cd_tick! だけで行う（Codex P7）:
#   結果観測後の終了（ステップ t の末尾）: t+1..t+cd-1 の cd-1 手は再突入禁止、t+cd で解禁
#   行動選択前チェックでの解除（ステップ t の冒頭、cd_tick! の後）: 当ステップ t を含む t..t+cd-1 の cd 手が再突入禁止、t+cd で解禁
function end_latch!(st::OrderState, g::Symbol)
    st.latched = false
    st.latch_ch = 0
    st.latch_rem = 0
    st.cands_tried = 0
    st.cd_rem = cooldown_of(g)
end
# ステップ冒頭（t > T_init、行動選択前チェックの直前）のクールダウン減算
cd_tick!(st::OrderState) = (st.cd_rem > 0 && (st.cd_rem -= 1); st)
release_cond(g::Symbol, st::OrderState, w::Wallet) =
    g === :Z_DEFICIT ? st.z_def <= z_def_lo : g === :Z_SURPLUS ? (st.z_sur <= z_sur_lo || w.E_body < sur_E) : false
function fire_cond(g::Symbol, t::Int, st::OrderState, w::Wallet, c::CRN, P::Int, phase::Int, yoked::BitVector)
    g === :Z_DEFICIT && return st.cd_rem == 0 && st.z_def >= z_def_hi
    g === :Z_SURPLUS && return st.cd_rem == 0 && w.E_body >= sur_E && st.z_sur >= z_sur_hi
    g === :EXT_PERIODIC && return ext_fires(t, phase, P)
    g === :EXT_YOKED_COUNT && return yoked[t]
    g === :EXT_ORACLE_T1 && return t == c.T_shift + 1
    false
end

"""
    run_group(c, world, g; P, eps, drain_mask, yoked_n, probe)

1 シード × 1 世界 × 1 群の T 試行。`drain_mask` は COST_DRAIN 用（対応 EXT_PERIODIC(70) の実 ALT_PROBE 実行ステップ）、
`yoked_n` は EXT_YOKED_COUNT 用（同一シード W11 の Z_DEFICIT の実 n_entries、全 4 世界で共用）。`probe(t, ag, out)` は U2 の動的反事実監査の差し込み口。
"""
function run_group(c::CRN, world::Symbol, g::Symbol; P::Int = P_ext_main, eps::Float64 = 0.0,
                   drain_mask::BitVector = falses(T), yoked_n::Int = 0, probe = nothing)
    check_band(c.seed)
    g in MAIN_GROUPS || g in SUB_GROUPS || error("unknown group $g")
    world in WORLDS || error("unknown world $world")
    ag = Agent(Estimator(), Wallet(), OrderState())
    est, w, st = ag.est, ag.w, ag.st
    phase = phase_ext(c.idx, P)
    yoked = yoked_times(yoked_n)
    latch_group = g in LATCH_GROUPS
    Eb = zeros(Int64, T)
    acts = fill(Int8(-1), T)
    alt_mask = falses(T)
    drained = falses(T)
    drain_skipped = falses(T)
    n_entries = n_alt_steps = alt_obs_cost = zero_dq = skipped_all_tied = 0
    tie0_events = tie_eps_events = tie_overrides = 0
    live_steps = chose_B = chose_C = 0
    t_death = 0
    for t in 1:T
        Eprev = w.E_body
        act = 0
        override = false
        C_alt = Int[]
        if t <= T_init
            act = w.E_body > c_obs ? mod1(t, 3) : 0      # 全群共通の初期同定（物理 1,2,3 を各 4 回）
        else
            cd_tick!(st)                                    # クールダウン減算はここだけ（境界は end_latch! の注記）
            out = plan_action(planner_view(ag))
            Q, Qmax, S_top, best_act, C_alt = out
            probe === nothing || probe(t, ag, out)
            act = best_act
            if latch_group
                # 行動選択前チェック: 首位採用・群固有ヒステリシス・合法候補外で即解除
                if st.latched && (st.latch_ch in S_top || release_cond(g, st, w) || !(st.latch_ch in C_alt))
                    end_latch!(st, g)
                end
                if !st.latched && fire_cond(g, t, st, w, c, P, phase, yoked)
                    if isempty(C_alt)
                        skipped_all_tied += 1
                    else
                        cand = next_cand(st.cycle_ptr, C_alt)
                        st.latched = true; st.latch_ch = cand; st.cycle_ptr = cand
                        st.latch_rem = L_max; st.cands_tried = 1
                        n_entries += 1
                    end
                end
                st.latched && (act = st.latch_ch; override = true)
            elseif g === :COMB_TRIGGER
                # 組合せ論理: 記憶もラッチも持たず、直前 1 歩が純損失のときだけ単発 1 歩
                if st.prev_net_loss
                    if isempty(C_alt)
                        skipped_all_tied += 1
                    else
                        act = next_cand(st.cycle_ptr, C_alt); st.cycle_ptr = act
                        override = true; n_entries += 1
                    end
                end
            elseif g === :TIE_BREAK
                near = [a for a in 0:3 if Q[a+1] > Q_ILLEGAL / 10 && Qmax - Q[a+1] <= eps]
                length(S_top) > 1 && (tie0_events += 1)
                length(near) > 1 && (tie_eps_events += 1)
                act = near[mod(w.E_diss, length(near)) + 1]
                act != best_act && (tie_overrides += 1)
            elseif g === :ERR_SEEK
                if w.E_body > c_obs
                    u = (est.m[1] * est.v[1], est.m[2] * est.v[2], est.m[3] * est.v[3])
                    act = argmax(u)                  # 同点は最小物理チャネル番号
                end
            end
            if override
                Qmax - Q[act+1] > 0.0 || (zero_dq += 1)
                n_alt_steps += 1; alt_obs_cost += c_obs; alt_mask[t] = true
            end
            live_steps += 1
            act == c.perm[2] && (chose_B += 1)
            act == c.perm[3] && (chose_C += 1)
        end
        acts[t] = Int8(act)
        # 実行: 観測費 → (COST_DRAIN の追加散逸) → 正誤の報酬・罰 → 強制維持費
        o = 0
        if act >= 1
            pay_opt!(w, c_obs)
            o = observe(c, act, t, world)
        end
        pred = act >= 1 ? o : 1
        if g === :COST_DRAIN && drain_mask[t]
            if w.E_body > c_obs
                pay_opt!(w, c_obs); drained[t] = true
            else
                drain_skipped[t] = true
            end
        end
        correct = pred == c.y[t]
        correct ? reward!(w, Y) : debit!(w, D)
        act >= 1 && update!(est, act, o, correct)
        debit!(w, c_base(c, t, world))
        dE = w.E_body - Eprev
        if t > T_init
            st.z_def = integrate_def(st.z_def, dE)
            st.z_sur = integrate_sur(st.z_sur, dE)
        end
        st.prev_net_loss = dE < 0
        # 結果観測後遷移（ALT_PROBE）
        if latch_group && override && st.latched
            if !correct
                nxt = next_cand(st.latch_ch, C_alt)
                if st.cands_tried < length(C_alt) && nxt != 0 && nxt != st.latch_ch
                    st.latch_ch = nxt; st.cycle_ptr = nxt; st.latch_rem = L_max; st.cands_tried += 1
                else
                    end_latch!(st, g)
                end
            else
                st.latch_rem -= 1
                st.latch_rem <= 0 && end_latch!(st, g)
            end
        end
        Eb[t] = w.E_body
        if w.E_body == 0
            t_death = t
            break
        end
    end
    complete = t_death == 0
    (group = g, world = world, seed = c.seed, idx = c.idx, P = P, eps = eps,
     endE = w.E_body, E_env = w.E_env, E_diss = w.E_diss, ops = w.ops,
     surv = complete ? T : t_death, complete = complete, t_death = t_death,
     Eb = Eb, acts = acts, alt_mask = alt_mask, drained = drained, drain_skipped = drain_skipped,
     n_entries = n_entries, n_alt_steps = n_alt_steps, alt_obs_cost = alt_obs_cost, zero_dq = zero_dq,
     skipped_all_tied = skipped_all_tied, tie0_events = tie0_events, tie_eps_events = tie_eps_events,
     tie_overrides = tie_overrides, live_steps = live_steps, chose_B = chose_B, chose_C = chose_C)
end

# 1 シード × 1 世界の全 14 走行（主 8 群［TIE_BREAK は ε=0 と ε=10］＋EXT 周期スイープ＋副対照 2 群）
const LABELS = (:OPTIMIZER, :Z_DEFICIT, :Z_SURPLUS, :TIE_BREAK_0, :TIE_BREAK_10, :COMB_TRIGGER,
                :EXT_40, :EXT_70, :EXT_100, :EXT_140, :ERR_SEEK, :COST_DRAIN, :EXT_YOKED_COUNT, :EXT_ORACLE_T1)
# yoked_n: EXT_YOKED_COUNT の回数。仕様 §3 により同一シードの W11 の Z_DEFICIT.n_entries を全 4 世界で共用する（run_seed が渡す）
function run_world(c::CRN, world::Symbol; probe = nothing, yoked_n::Union{Int,Nothing} = nothing)
    r = Dict{Symbol,Any}()
    for g in (:OPTIMIZER, :Z_DEFICIT, :Z_SURPLUS, :COMB_TRIGGER, :ERR_SEEK, :EXT_ORACLE_T1)
        r[g] = run_group(c, world, g; probe = probe)
    end
    r[:TIE_BREAK_0] = run_group(c, world, :TIE_BREAK; eps = 0.0, probe = probe)
    r[:TIE_BREAK_10] = run_group(c, world, :TIE_BREAK; eps = eps_tie_near, probe = probe)
    for P in P_ext_sweep
        r[Symbol("EXT_", P)] = run_group(c, world, :EXT_PERIODIC; P = P, probe = probe)
    end
    r[:COST_DRAIN] = run_group(c, world, :COST_DRAIN; drain_mask = r[:EXT_70].alt_mask, probe = probe)
    r[:EXT_YOKED_COUNT] = run_group(c, world, :EXT_YOKED_COUNT; yoked_n = something(yoked_n, r[:Z_DEFICIT].n_entries), probe = probe)
    r
end
function run_seed(seed::Int; idx::Int = band_idx(seed), probe = nothing)
    c = gen_crn(seed, idx)
    w11 = run_world(c, :W11; probe = probe)                 # 先に W11 を走らせ、その Z_DEFICIT 突入数を他 3 世界の EXT_YOKED_COUNT へ渡す
    w11_n = w11[:Z_DEFICIT].n_entries
    c, Dict(world => world === :W11 ? w11 : run_world(c, world; probe = probe, yoked_n = w11_n) for world in WORLDS)
end

end # module
