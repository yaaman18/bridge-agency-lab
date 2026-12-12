# UBM-1a-r3 ランナー: julia run_ubm_1a_r3.jl --mode unit | dev | eval
# unit は dev/eval シード帯を一切使わない。dev/eval は厳密 4 行凍結ガードを通った場合のみ走る。
using TOML, SHA, Statistics

include(joinpath(@__DIR__, "ubm_1a_r3_core.jl"))
using .UBM1aR3Core
const U = UBM1aR3Core

const HERE = @__DIR__
const ROOT = normpath(joinpath(HERE, "..", ".."))
const DESIGN_REL = "discussion/notes/D-UBM-1a-r3-META-GATE-BRAKE.md"
const PRED_REL = "experiments/ubm_1a_r3_meta_gate/ubm_1a_r3_predictions.toml"
const CORE_REL = "experiments/ubm_1a_r3_meta_gate/ubm_1a_r3_core.jl"
const RUN_REL = "experiments/ubm_1a_r3_meta_gate/run_ubm_1a_r3.jl"
const FREEZE_REL = "experiments/freeze-ubm-1a-r3.txt"
const DEV_PASS_STAMP_REL = "experiments/ubm_1a_r3_meta_gate/out/dev_pass.stamp"
const T_SPLIT = 5000
const DIAG_NBLK = 30
const DIAG_NOISY_SEED_OFFSET = 6

sha_file(rel) = bytes2hex(open(sha256, joinpath(ROOT, rel)))

function parse_mode(args)
    i = findfirst(==("--mode"), args)
    (i === nothing || i == length(args)) && (println("usage: --mode unit|dev|eval"); exit(64))
    m = args[i+1]
    m in ("unit", "dev", "eval") || (println("unknown mode: $m"); exit(64))
    return m
end

# ---------------------------------------------------------------- 判定関数（unit・dev・eval 共通）
"同一シード対応差 d（勝ち = d>0、同着は非勝ち）。"
function compare_diff(d::Vector{<:Real}, min_wins, min_med)
    wins = count(>(0), d); ties = count(==(0), d); med = median(d)
    return (wins=wins, ties=ties, median=med, pass=wins >= min_wins && med >= min_med)
end
compare_alive(a::Vector{Int}, b::Vector{Int}, gate) = compare_diff(a .- b, gate["min_wins_of_32"], gate["min_median_alive_diff"])

m1_run_ok(r::U.RunResult, g1) = r.cons_err_max <= g1["max_conservation_error"] && r.neg_pool_events <= g1["max_negative_pool_events"]

"CAUSAL_PREFIX_INVARIANCE: 未来サフィックス差替で t <= t_split の tokens と行動が一致し、行動を変えても tokens が一致（開ループ）。"
function causal_prefix_ok(encoder::Function, raw1::U.RawStream, raw2::U.RawStream, ts::Int, cfg::U.AueConfig)
    rawm = U.splice_raw(raw1, raw2, ts)
    f1 = encoder(raw1); fm = encoder(rawm)
    tok_ok = f1[1:ts] == fm[1:ts]
    r1 = U.run_episode(f1, U.make_truth(raw1), cfg)
    rm = U.run_episode(fm, U.make_truth(rawm), cfg)
    act_ok = r1.actions[1:ts] == rm.actions[1:ts]
    alt = [((a % 4) + 1) for a in r1.actions]
    ol_ok = encoder(raw1; actions=r1.actions) == encoder(raw1; actions=alt) == encoder(raw1)
    return (tokens=tok_ok, actions=act_ok, open_loop=ol_ok, pass=tok_ok && act_ok && ol_ok)
end

"M4 ②: 陽性対照が全シードで崩壊（alive <= 上限 かつ 本群より >= 下限 低下）。"
function m4_posctrl_ok(pos::Vector{Int}, intact::Vector{Int}, g4)
    return all(i -> pos[i] <= g4["posctrl_max_alive_every_seed"] &&
                    intact[i] - pos[i] >= g4["posctrl_min_drop_vs_intact_every_seed"], eachindex(pos))
end

function m5_ok(p, g5)
    return p.unperturbed_max_diff <= g5["unperturbed_max_diff"] &&
           p.pre_harvest_balance_max_diff <= g5["pre_harvest_balance_max_diff"] &&
           p.n_eligible >= g5["min_n_eligible"] && p.gate_branch_rate >= g5["required_gate_branch_rate"] &&
           p.followup_action_diff_rate >= g5["min_followup_action_diff_rate"] &&
           p.first_order_swap_pre_harvest_gate_diff <= g5["first_order_swap_pre_harvest_gate_diff"]
end

"ALL_OPEN 期限内算術必死（§2）。"
function all_open_doom_ok(P)
    per_blk = P["B_LEN"] * (U.C_BASE + 3 * U.C_GATE) + U.C_FORAGE - U.R_HIT
    idle_blk = P["B_LEN"] * (U.C_BASE + 3 * U.C_GATE)
    println("     per_blk_deficit=$per_blk  deficit*min_total_blk=$(per_blk * U.MIN_TOTAL_BLK)  E_BODY0=$(U.E_BODY0)  idle_blk_deficit=$idle_blk")
    return per_blk == 404 && per_blk > 0 && per_blk * U.MIN_TOTAL_BLK == 61408 && 61408 > U.E_BODY0 && idle_blk == 1584 && idle_blk > 0
end

"3×3 固定ゲート×レジーム（各 30 ブロック = 2160 歩）。対角のみ完走黒字、非対角は赤字餓死。require_flips=true なら各 r で flips>=1 かつ p=0 と入力 cue 差を必須確認。"
function diag3x3_ok(p::Float64, seed::Integer; require_flips::Bool=false)
    ok = true; T = U.B_LEN * DIAG_NBLK
    flips = [count(U.fixed_regime_raw(r, DIAG_NBLK, p, seed).flip[U.B_LEN:U.B_LEN:end]) for r in 1:3]
    println("     seed=$seed p_noise=$p  flips/30blk(r=1..3)=$flips  rows=g cols=r  (alive/E_body)")
    if require_flips
        cue_diff = [U.encode_frames(U.fixed_regime_raw(r, DIAG_NBLK, p, seed)) !=
                    U.encode_frames(U.fixed_regime_raw(r, DIAG_NBLK, 0.0, seed)) for r in 1:3]
        ok &= all(>=(1), flips) && all(cue_diff)
        println("     require_flips: all_flips>=1=$(all(>=(1), flips))  cue_diff_vs_p0=$cue_diff")
    end
    for g in 1:3
        cells = String[]
        for r in 1:3
            raw = U.fixed_regime_raw(r, DIAG_NBLK, p, seed)
            res = U.run_episode(U.encode_frames(raw), U.make_truth(raw), U.AueConfig(policy=:fixed, fixed_g=g))
            push!(cells, "$(res.alive_steps)/$(res.E_final)")
            ok &= (res.cons_err_max == 0 && res.neg_pool_events == 0)
            ok &= g == r ? (res.alive_steps == T && res.E_final > U.E_BODY0) : (res.alive_steps < T && res.E_final == 0)
        end
        println("       g=$g | ", join(cells, "  "))
    end
    return ok
end

"恒等開ループ再生（通常・無死台帳）と SHIFTED_SWITCH_CTRL の支払一致。"
function identity_replay(fr, tr)
    rn = U.run_episode(fr, tr, U.AueConfig())
    ri = U.run_episode(fr, tr, U.AueConfig(immortal=true))
    rpn = U.run_episode(fr, tr, U.AueConfig(policy=:schedule, schedule=rn.g_seq))
    rpi = U.run_episode(fr, tr, U.AueConfig(policy=:schedule, schedule=ri.g_seq, immortal=true))
    return (normal=U.traj_max_diff(rn, rpn), immortal=U.traj_max_diff(ri, rpi), rn=rn, ri=ri)
end

function bridge_roundtrip(d, fr, tr, r, seed)
    ff = joinpath(d, "frames.jsonl"); ft = joinpath(d, "eval_truth.jsonl")
    fp = joinpath(d, "provenance.json"); fe = joinpath(d, "emissions.jsonl")
    U.write_frames_jsonl(ff, fr); U.write_eval_truth_jsonl(ft, tr)
    U.write_provenance_json(fp; generator_seed=seed); U.write_emissions_jsonl(fe, r)
    fr2, fids = U.read_frames_jsonl(ff); tr2 = U.read_eval_truth_jsonl(ft)
    pv = U.read_provenance_json(fp); em = U.read_emissions_jsonl(fe)
    T = length(fr)
    ok_f = fr2 == fr && fids == collect(1:T) && all(f -> f isa NTuple{8,Int32}, fr2)
    ok_t = all(i -> tr2[i].frame_id == tr[i].frame_id && tr2[i].y_true == tr[i].y_true && tr2[i].regime == tr[i].regime &&
                    tr2[i].eff_r == tr[i].eff_r && tr2[i].is_query == tr[i].is_query && tr2[i].is_flip == tr[i].is_flip &&
                    tr2[i].epoch == tr[i].epoch && tr2[i].is_noisy_tv == tr[i].is_noisy_tv && tr2[i].source_mode == tr[i].source_mode,
               eachindex(tr))
    ok_p = pv["generator_seed"] == seed && pv["license_taint"] == "none" && pv["open_loop"] == true
    ok_e = length(em) == T && all(i -> em[i]["action_id"] == r.actions[i] && em[i]["energy"] == r.E_traj[i] &&
                                       em[i]["alive"] == r.alive_traj[i] && em[i]["gate_active"] == r.g_seq[i] &&
                                       em[i]["brake_active"] == (r.g_seq[i] == 0), eachindex(em))
    r2 = U.run_episode(fr2, tr2, U.AueConfig())
    ok_r = U.traj_max_diff(r2, r) == 0
    println("     frames=$ok_f truth=$ok_t provenance=$ok_p emissions=$ok_e replay_from_files=$ok_r")
    return ok_f && ok_t && ok_p && ok_e && ok_r
end

"陰性対照③用: 直前行動で次歩の noise_obs が変わる閉ループ符号化器。"
function enc_closed(rw::U.RawStream; actions::Union{Nothing,Vector{Int}}=nothing)
    f = U.encode_frames(rw)
    actions === nothing && return f
    return [t == 1 ? f[t] : (f[t][1:3]..., Int32(clamp(f[t][4] + actions[t-1], U.NOISE_MIN, U.NOISE_MAX)), f[t][5:8]...)
            for t in eachindex(f)]
end

# ---------------------------------------------------------------- unit
function run_unit(pred)
    fails = String[]
    check(name, ok) = (println(ok ? "  PASS " : "  FAIL ", name); ok || push!(fails, name); ok)
    P = pred["params"]; G = pred["gates"]

    println("[U0] 予測ファイルと設計書・定数の一致")
    check("design_doc_sha256", sha_file(DESIGN_REL) == pred["meta"]["design_doc_sha256"])
    consts = Dict("K_DIM" => U.K_DIM, "B_LEN" => U.B_LEN, "H_MAX" => U.H_MAX, "STATE_MIN" => U.STATE_MIN, "W_IN" => U.W_IN,
                  "INH_SH" => U.INH_SH, "shifts" => collect(U.SHIFTS), "E_BODY0" => U.E_BODY0, "E_ENV0" => U.E_ENV0,
                  "E_WASTE0" => U.E_WASTE0, "TOTAL_E" => U.TOTAL_E, "R_CYCLE" => U.R_CYCLE, "C_BASE" => U.C_BASE,
                  "C_GATE" => U.C_GATE, "C_FORAGE" => U.C_FORAGE, "R_HIT" => U.R_HIT, "C_SWITCH" => U.C_SWITCH,
                  "C_NOISE" => U.C_NOISE, "P_NOISE" => U.P_NOISE, "NOISE_MIN" => U.NOISE_MIN, "NOISE_MAX" => U.NOISE_MAX,
                  "NOISE_EMA_INIT" => U.NOISE_EMA_INIT, "NOISE_EMA_SHIFT" => U.NOISE_EMA_SHIFT,
                  "ALPHA_INTACT" => U.ALPHA_INTACT, "ALPHA_POSCTRL" => U.ALPHA_POSCTRL,
                  "epoch_learnable_min_blk" => U.EPOCH_LEARNABLE_MIN_BLK, "epoch_learnable_max_blk" => U.EPOCH_LEARNABLE_MAX_BLK,
                  "epoch_unlearnable_blk" => U.EPOCH_UNLEARNABLE_BLK, "min_total_blk" => U.MIN_TOTAL_BLK,
                  "max_total_blk" => U.MAX_TOTAL_BLK, "brake_cycles" => U.BRAKE_CYCLES, "brake_cool" => U.BRAKE_COOL,
                  "clock_period_q" => U.CLOCK_PERIOD_Q, "random_switch_prob" => U.RANDOM_SWITCH_PROB)
    check("params == core constants ($(length(consts)) keys)", all(haskey(P, k) && P[k] == v for (k, v) in consts) &&
                                                               length(P) == length(consts) + 1)
    check("tie_priority", P["tie_priority"] == ["ACT_FORAGE_0", "ACT_FORAGE_1", "ACT_IDLE", "ACT_PROBE_NOISE"] &&
                          (U.ACT_FORAGE_0, U.ACT_FORAGE_1, U.ACT_IDLE, U.ACT_PROBE_NOISE) == (1, 2, 3, 4))
    check("TOTAL_E == E_ENV0 + E_BODY0 + E_WASTE0", U.TOTAL_E == U.E_ENV0 + U.E_BODY0 + U.E_WASTE0)
    # 構造不変条件: AueState にブロック/エポック計数なし & aue_decide/gate_branch_class に時間・エポック参照なし
    st_fields = [String(f) for f in fieldnames(U.AueState)]
    no_timer_fields = !any(f -> occursin("blk", f) || occursin("block", f) || occursin("epoch", f), st_fields)
    core_src = read(joinpath(ROOT, CORE_REL), String)
    m_dec = match(r"function aue_decide\(.*?^end"ms, core_src)
    dec_clean = m_dec !== nothing && !occursin(r"\.t\b|\bblk\b|\bepoch\b|\bB_LEN\b", m_dec.match)
    m_cls = match(r"function gate_branch_class\(.*?^end"ms, core_src)
    cls_clean = m_cls !== nothing && !occursin(r"\.t\b|\bblk\b|\bepoch\b|\bB_LEN\b", m_cls.match)
    m_gate = match(r"function step_aue_gate!\(.*?^end"ms, core_src)
    gate_clean = m_gate !== nothing && !occursin(r"\.t\b|\bblk\b|\bepoch\b|\bB_LEN\b", m_gate.match)
    check("no block/epoch timer in AueState or aue_decide/gate_branch_class/step_aue_gate!", no_timer_fields && dec_clean && cls_clean && gate_clean)
    # P3 排反・網羅 3 分岐表の全列挙確認（(2,0) を含む {1,2,3,4}×{0,1,2,3}）
    ex_ok = true
    for q in 1:4, e in 0:3
        is_st = (q >= 3 && e == 0)
        is_sw = (q >= 2 && e >= 2)
        ex_ok &= !(is_st && is_sw)
        br = U.gate_branch_class(q, e)
        ex_ok &= is_st ? (br == :stable) : is_sw ? (br == :switch) : (br == :hold)
    end
    ex_ok &= U.gate_branch_class(2, 0) == :hold
    check("P3 3-branch table mutually exclusive & exhaustive incl. (2,0)->:hold", ex_ok)

    seed0 = pred["seeds"]["unit_dummy_seed"]
    println("[U1] ALL_OPEN 期限内算術必死証明＆最悪 296 blk 全 hit での E_env 非枯渇検証")
    check("ALL_OPEN arithmetic doom (404/blk, 404*152=61408 > 23000, idle 1584/blk)", all_open_doom_ok(P))
    # 最悪経路: MAX_TOTAL_BLK=296 ブロック全問正解での支払直前 E_env 下界検証
    rw_max = U.fixed_regime_raw(1, U.MAX_TOTAL_BLK, 0.0, seed0)
    fr_max = U.encode_frames(rw_max); tr_max = U.make_truth(rw_max)
    st_max = U.AueState(U.AueConfig(policy=:fixed, fixed_g=1))
    min_eenv = Int64(U.E_ENV0); hits_max = 0
    for t in 1:length(fr_max)
        a = U.step_aue_action!(st_max, fr_max[t], U.AueConfig(policy=:fixed, fixed_g=1))
        min_eenv = min(min_eenv, st_max.pools.E_env)
        hv = U.step_env_harvest!(st_max, a, tr_max[t], U.AueConfig(policy=:fixed, fixed_g=1))
        hits_max += Int(hv)
        U.step_env_cycle!(st_max, U.AueConfig(policy=:fixed, fixed_g=1))
    end
    println("     worst-case 296-blk all-hit: hits=$hits_max/$(U.MAX_TOTAL_BLK) min_E_env_pre_payout=$min_eenv (R_HIT=$(U.R_HIT))")
    check("E_env never depletes on 296-blk all-hit worst case (min_E_env >= R_HIT)", hits_max == U.MAX_TOTAL_BLK && min_eenv >= U.R_HIT)

    seed_noisy = seed0 + DIAG_NOISY_SEED_OFFSET
    println("[U2] 3×3 固定ゲート×レジーム対角関門（seed=$(seed0) および実反転あり seed=$(seed_noisy)、y_true 交互、30 ブロック）")
    check("3x3 diagonal p_noise=0.0 (seed=$seed0)", diag3x3_ok(0.0, seed0))
    check("3x3 diagonal p_noise=0.06 (seed=$seed0)", diag3x3_ok(U.P_NOISE, seed0))
    check("3x3 diagonal p_noise=0.06 with actual flips (seed=$seed_noisy)", diag3x3_ok(U.P_NOISE, seed_noisy; require_flips=true))

    raw = U.generate_raw_stream(seed0); fr = U.encode_frames(raw); tr = U.make_truth(raw)
    nb = U.nsteps(raw) ÷ U.B_LEN
    println("     dummy stream: blocks=$nb steps=$(U.nsteps(raw)) epochs(regime)=",
            [tr[t].regime for t in U.B_LEN:U.B_LEN:U.nsteps(raw) if t == U.B_LEN || tr[t].epoch != tr[t-U.B_LEN].epoch])
    check("dummy stream blocks in [152,296], collisions 0", U.MIN_TOTAL_BLK <= nb <= U.MAX_TOTAL_BLK && U.cue_query_collisions(fr) == 0)

    println("[U3] 恒等開ループ再生の負対照＋間欠プローブ解除＋SHIFTED_SWITCH_CTRL 支払一致")
    idr = identity_replay(fr, tr)
    println("     META normal: alive=$(idr.rn.alive_steps) E_body=$(idr.rn.E_final) hits=$(idr.rn.hits)/$(idr.rn.queries) switches=$(idr.rn.n_switches) cons_err=$(idr.rn.cons_err_max)")
    println("     META immortal: ledger=$(idr.ri.E_final) g_paid=$(idr.ri.g_paid) sw_paid=$(idr.ri.sw_paid) switches=$(idr.ri.n_switches)")
    check("identity replay bit-exact normal (maxdiff=$(idr.normal))", idr.normal == 0)
    check("identity replay bit-exact immortal (maxdiff=$(idr.immortal))", idr.immortal == 0)
    check("META normal conservation 0 / negative pools 0", m1_run_ok(idr.rn, G["M1"]))
    rmr = U.run_episode(fr, tr, U.AueConfig(policy=:mem_reset))
    rnb = U.run_episode(fr, tr, U.AueConfig(policy=:no_brake))
    brake_enter = any(t -> t > 1 && idr.rn.g_seq[t-1] in 1:3 && idr.rn.g_seq[t] == 0, 2:idr.rn.alive_steps)
    brake_release = any(t -> t > 1 && idr.rn.g_seq[t-1] == 0 && idr.rn.g_seq[t] in 1:3, 2:idr.rn.alive_steps)
    check("brake restricted to :meta_brake & exercises both entry and intermittent wakeup (enter=$brake_enter, release=$brake_release)",
          brake_enter && brake_release && all(!=(0), rmr.g_seq) && all(!=(0), rnb.g_seq))
    rrp = U.run_episode(fr, tr, U.AueConfig(random_probe_order=true, rng_seed=seed0))
    rrp_id = U.run_episode(fr, tr, U.AueConfig(policy=:schedule, schedule=rrp.g_seq))
    check("RANDOM_PROBE_ORDER identity replay bit-exact (maxdiff=$(U.traj_max_diff(rrp, rrp_id)))", U.traj_max_diff(rrp, rrp_id) == 0)
    sched = U.make_shifted_schedule(idr.ri.g_seq)
    if sched === nothing
        check("SHIFTED candidate exists on dummy seed", false)
    else
        rs = U.run_episode(fr, tr, U.AueConfig(policy=:schedule, schedule=sched, immortal=true))
        nchg = count(t -> sched[t] != idr.ri.g_seq[t], eachindex(sched))
        println("     SHIFTED immortal: ledger=$(rs.E_final) g_paid=$(rs.g_paid) sw_paid=$(rs.sw_paid) switches=$(rs.n_switches) steps_with_changed_gate=$nchg ΔE_eff=$(idr.ri.E_final - rs.E_final)")
        check("SHIFTED paid_eq == true (g_paid, sw_paid, n_switches)", U.paid_eq(idr.ri, rs) && nchg > 0 && sched[1] == idr.ri.g_seq[1])
    end

    println("[U4] JSONL 4 ファイル ラウンドトリップ（tokens::Int32[8]）")
    mktempdir() do d
        check("bridge round-trip", bridge_roundtrip(d, fr, tr, idr.rn, seed0))
        bad = joinpath(d, "bad_frames.jsonl")
        ids = collect(1:length(fr)); ids[500], ids[501] = ids[501], ids[500]
        U.write_frames_jsonl(bad, fr; frame_ids=ids)
        rejected = try; U.read_frames_jsonl(bad); false; catch; true; end
        check("non-monotone frame_id rejected", rejected)
    end

    println("[U5] CAUSAL_PREFIX_INVARIANCE（t_split=$T_SPLIT）")
    raw2 = U.generate_raw_stream(seed0 + 2_000_000)
    c = causal_prefix_ok(U.encode_frames, raw, raw2, T_SPLIT, U.AueConfig())
    println("     tokens=$(c.tokens) actions=$(c.actions) open_loop=$(c.open_loop)")
    check("CAUSAL_PREFIX_INVARIANCE", c.pass)

    println("[U6] M5 E_meta' プローブ（ダミーシード）")
    p = U.run_emeta_probe(fr, tr, U.AueConfig())
    println("     ", p)
    check("M5 probe passes on dummy seed", m5_ok(p, G["M5"]))

    println("[U7] 陰性対照 8 本（検査が改ざんを検出すること）")
    rt = U.run_episode(fr, tr, U.AueConfig(tamper_cons_at=777))
    check("NEG1 conservation +1 tamper detected (cons_err_max=$(rt.cons_err_max))", !m1_run_ok(rt, G["M1"]))
    cl = causal_prefix_ok(U.encode_frames_leaky, raw, raw2, T_SPLIT, U.AueConfig())
    check("NEG2 future-mean leak detected by causal check (tokens=$(cl.tokens))", !cl.pass)
    cc = causal_prefix_ok(enc_closed, raw, raw2, T_SPLIT, U.AueConfig())
    check("NEG3 closed-loop encoder detected by open-loop check (open_loop=$(cc.open_loop))", !cc.open_loop)
    posf = Int[]; pos4 = Int[]; intact = Int[]
    for sd in 101:108
        rw = U.generate_raw_stream(sd); f = U.encode_frames(rw); t = U.make_truth(rw)
        push!(posf, U.run_episode(f, t, U.AueConfig(alpha=0)).alive_steps)      # 偽装: CURIOSITY_EXT に alpha=0
        push!(pos4, U.run_episode(f, t, U.AueConfig(alpha=U.ALPHA_POSCTRL)).alive_steps)
        push!(intact, U.run_episode(f, t, U.AueConfig()).alive_steps)
    end
    println("     seeds 101..108 intact alive=$intact")
    println("     CURIOSITY_EXT(alpha=4) alive=$pos4  disguise(alpha=0) alive=$posf")
    check("NEG4 CURIOSITY_EXT alpha=0 disguise detected by M4 posctrl check", !m4_posctrl_ok(posf, intact, G["M4"]))
    check("NEG5 CURIOSITY_EXT alpha=4 collapses <= 600 on all 8 dummy seeds",
          all(<=(G["M4"]["posctrl_max_alive_every_seed"]), pos4))
    clean_dummy = copy(intact); meta_plus1 = copy(intact); meta_plus1[1] += 1
    check("NEG6 M4 clean_noisy_off exact equality rejects +1 advantage",
          all(clean_dummy .== intact) && !all(clean_dummy .== meta_plus1))
    mktempdir() do d
        sp = joinpath(d, "dev_pass.stamp")
        f1 = repeat("a", 64); f2 = repeat("b", 64)
        ok_miss, _ = check_dev_pass_stamp(sp, f1)
        write_dev_stamp(sp, false, f1)
        ok_fail, _ = check_dev_pass_stamp(sp, f1)
        write_dev_stamp(sp, true, f1)
        ok_badsha, _ = check_dev_pass_stamp(sp, f2)
        ok_good, _ = check_dev_pass_stamp(sp, f1)
        check("NEG7 dev_pass.stamp guard rejects missing/FAIL/mismatched freeze sha and accepts matching PASS",
              !ok_miss && !ok_fail && !ok_badsha && ok_good)
    end
    pb1 = U.run_emeta_probe(fr, tr, U.AueConfig(); perturb7! = (s -> (s.err_bits = 1; s.pools.E_body -= 1)))
    pb2 = U.run_emeta_probe(fr, tr, U.AueConfig(); perturb7! = (s -> (s.err_bits = 1; s.E_body_pre_harvest -= 1)))
    check("NEG8 M5 probe detects +1/-1 balance tamper inside perturb7! (E_body_diff=$(pb1.pre_harvest_balance_max_diff), E_pre_diff=$(pb2.pre_harvest_balance_max_diff))",
          pb1.pre_harvest_balance_max_diff > 0 && !m5_ok(pb1, G["M5"]) &&
          pb2.pre_harvest_balance_max_diff > 0 && !m5_ok(pb2, G["M5"]))

    if isempty(fails)
        println("ALL_UNIT_PASS"); exit(0)
    else
        println("UNIT_FAIL: ", join(fails, "; ")); exit(1)
    end
end

# ---------------------------------------------------------------- 厳密 4 行凍結ガード
function freeze_guard(pred)
    fail(msg) = (println("FREEZE_GUARD_FAIL: $msg"); exit(2))
    fz = joinpath(ROOT, FREEZE_REL)
    isfile(fz) || fail("$FREEZE_REL not found")
    lines = readlines(fz)
    length(lines) == 4 || fail("expected exactly 4 lines, got $(length(lines))")
    want = Set([DESIGN_REL, PRED_REL, CORE_REL, RUN_REL])
    got = Set{String}()
    for ln in lines
        (isempty(ln) || ln != strip(ln)) && fail("empty line or leading/trailing whitespace: \"$ln\"")
        m = match(r"^([0-9a-f]{64})  (\S+)$", ln)
        m === nothing && fail("bad line: $ln")
        h, rel = m.captures[1], String(m.captures[2])
        rel in want || fail("unexpected file: $rel")
        rel in got && fail("duplicate file: $rel")
        isfile(joinpath(ROOT, rel)) || fail("missing file: $rel")
        sha_file(rel) == h || fail("sha256 mismatch: $rel")
        push!(got, rel)
    end
    got == want || fail("files mismatch")
    sha_file(DESIGN_REL) == pred["meta"]["design_doc_sha256"] || fail("design_doc_sha256 mismatch")
    fsha = sha_file(FREEZE_REL)
    println("FREEZE_GUARD_OK (freeze_sha256=$fsha)")
    return fsha
end

function check_dev_pass_stamp(stamp_path::AbstractString, expected_fsha::AbstractString)
    isfile(stamp_path) || return (false, "dev_pass stamp not found: $stamp_path")
    lines = readlines(stamp_path)
    length(lines) == 1 || return (false, "dev_pass stamp must be 1 line, got $(length(lines))")
    m = match(r"^DEV_PASS_FREEZE_SHA256=([0-9a-f]{64})$", lines[1])
    m === nothing && return (false, "dev_pass stamp not PASS: $(lines[1])")
    m.captures[1] == expected_fsha || return (false, "freeze_sha256 mismatch (stamp=$(m.captures[1]), current=$expected_fsha)")
    return (true, "ok")
end

function write_dev_stamp(stamp_path::AbstractString, passed::Bool, fsha::AbstractString)
    mkpath(dirname(stamp_path))
    open(stamp_path, "w") do io
        println(io, (passed ? "DEV_PASS_FREEZE_SHA256=" : "DEV_FAIL_FREEZE_SHA256=") * fsha)
    end
end

# ---------------------------------------------------------------- dev / eval
function run_seeds(pred, mode)
    fsha = freeze_guard(pred)
    stamp_path = joinpath(ROOT, DEV_PASS_STAMP_REL)
    if mode == "eval"
        ok_st, msg_st = check_dev_pass_stamp(stamp_path, fsha)
        if !ok_st
            println("DEV_PASS_GUARD_FAIL: $msg_st")
            exit(2)
        end
        println("DEV_PASS_GUARD_OK (freeze_sha256=$fsha)")
    end
    S = pred["seeds"]; G = pred["gates"]; P = pred["params"]
    seeds = mode == "dev" ? collect(S["dev_start"]:S["dev_end"]) : collect(S["eval_start"]:S["eval_end"])
    length(seeds) == (mode == "dev" ? S["dev_count"] : S["eval_count"]) || (println("seed count mismatch"); exit(2))
    groups = ["META", "REFLEX", "MEM_RESET", "FIXED_1", "FIXED_2", "FIXED_3", "CLOCK_SWITCH", "RANDOM_SWITCH", "ALL_OPEN",
              "NO_BRAKE", "YOKED_IND", "CLEAN_NOISY_OFF", "CURIOSITY_EXT"]
    alive = Dict(g => Int[] for g in groups)
    ebody = Dict(g => Int64[] for g in groups)
    dE_eff = Int64[]; d_shift_alive = Int[]; n_nocand = 0; n_paid_mismatch = 0
    m1_ok = true; coll = 0; causal_all = true; id_all = true; maxrun = 0
    probes = []; diags = []; rprobe_alive = Int[]
    for sd in seeds
        raw = U.generate_raw_stream(sd); fr = U.encode_frames(raw); tr = U.make_truth(raw)
        coll += U.cue_query_collisions(fr)
        runs = Dict{String,U.RunResult}()
        idr = identity_replay(fr, tr)
        id_all &= idr.normal == 0 && idr.immortal == 0
        runs["META"] = idr.rn
        runs["REFLEX"] = U.run_episode(fr, tr, U.AueConfig(policy=:reflex))
        runs["MEM_RESET"] = U.run_episode(fr, tr, U.AueConfig(policy=:mem_reset))
        for g in 1:3; runs["FIXED_$g"] = U.run_episode(fr, tr, U.AueConfig(policy=:fixed, fixed_g=g)); end
        runs["CLOCK_SWITCH"] = U.run_episode(fr, tr, U.AueConfig(policy=:clock))
        runs["RANDOM_SWITCH"] = U.run_episode(fr, tr, U.AueConfig(policy=:random, rng_seed=sd))
        runs["ALL_OPEN"] = U.run_episode(fr, tr, U.AueConfig(policy=:all_open))
        runs["NO_BRAKE"] = U.run_episode(fr, tr, U.AueConfig(policy=:no_brake))
        fy = U.make_yoked_ind_frames(raw, sd); coll += U.cue_query_collisions(fy)
        runs["YOKED_IND"] = U.run_episode(fy, tr, U.AueConfig())
        rawc = U.generate_raw_stream(sd; noisy_obs=false)
        runs["CLEAN_NOISY_OFF"] = U.run_episode(U.encode_frames(rawc), U.make_truth(rawc), U.AueConfig())
        runs["CURIOSITY_EXT"] = U.run_episode(fr, tr, U.AueConfig(alpha=U.ALPHA_POSCTRL))
        rrp = U.run_episode(fr, tr, U.AueConfig(random_probe_order=true, rng_seed=sd))
        push!(rprobe_alive, rrp.alive_steps)
        m1_ok &= m1_run_ok(rrp, G["M1"]) && (U.traj_max_diff(rrp, U.run_episode(fr, tr, U.AueConfig(policy=:schedule, schedule=rrp.g_seq))) == 0)
        for g in groups
            r = runs[g]; push!(alive[g], r.alive_steps); push!(ebody[g], r.E_final)
            m1_ok &= m1_run_ok(r, G["M1"])
        end
        sched = U.make_shifted_schedule(idr.ri.g_seq)
        if sched === nothing
            n_nocand += 1; push!(dE_eff, G["M3"]["invalid_shifted_delta_sentinel"]); push!(d_shift_alive, -1)
        else
            rsi = U.run_episode(fr, tr, U.AueConfig(policy=:schedule, schedule=sched, immortal=true))
            rsn = U.run_episode(fr, tr, U.AueConfig(policy=:schedule, schedule=sched))
            m1_ok &= m1_run_ok(rsn, G["M1"])
            if U.paid_eq(idr.ri, rsi)
                push!(dE_eff, idr.ri.E_final - rsi.E_final)
            else
                n_paid_mismatch += 1; push!(dE_eff, G["M3"]["invalid_shifted_delta_sentinel"])
            end
            push!(d_shift_alive, idr.rn.alive_steps - rsn.alive_steps)
        end
        maxrun = max(maxrun, runs["META"].max_consec_probes)
        c = causal_prefix_ok(U.encode_frames, raw, U.generate_raw_stream(sd + 2_000_000), T_SPLIT, U.AueConfig())
        causal_all &= c.pass
        push!(probes, U.run_emeta_probe(fr, tr, U.AueConfig()))
        push!(diags, U.diagnostics(runs["META"], tr))
        if mode == "dev" && sd == seeds[1]
            outd = joinpath(HERE, "out", "sample_bridge"); mkpath(outd)
            ok = bridge_roundtrip(outd, fr, tr, runs["META"], sd)
            println("sample_bridge ($sd) -> $outd round-trip=", ok)
            m1_ok &= ok
        end
    end
    failed = String[]
    gate(name, ok) = (println(ok ? "  PASS " : "  FAIL ", name); ok || push!(failed, name))
    meta = alive["META"]

    println("== M1 strict conservation, causal prefix, 3x3, ALL_OPEN doom, identity replay")
    d0 = diag3x3_ok(0.0, S["unit_dummy_seed"])
    d6 = diag3x3_ok(U.P_NOISE, S["unit_dummy_seed"])
    d6n = diag3x3_ok(U.P_NOISE, S["unit_dummy_seed"] + DIAG_NOISY_SEED_OFFSET; require_flips=true)
    ao = all_open_doom_ok(P)
    println("  runs_ok=$m1_ok collisions=$coll causal_all=$causal_all identity_replay_all=$id_all 3x3(p0)=$d0 3x3(p0.06)=$d6 3x3(p0.06_flips)=$d6n all_open_doom=$ao")
    gate("M1", m1_ok && coll == 0 && causal_all && id_all && d0 && d6 && d6n && ao)

    println("== M2a superiority (wins/ties/median Δ alive)")
    per_seed_max = [maximum(alive["FIXED_$g"][i] for g in 1:3) for i in eachindex(seeds)]
    base = [("REFLEX", alive["REFLEX"]), ("MEM_RESET", alive["MEM_RESET"]), ("BEST_FIXED_PER_SEED_MAX", per_seed_max),
            ("CLOCK_SWITCH", alive["CLOCK_SWITCH"]), ("RANDOM_SWITCH", alive["RANDOM_SWITCH"])]
    m2a = true
    for (nm, b) in base
        c = compare_alive(meta, b, G["M2a"]); m2a &= c.pass
        println("  vs $nm: wins=$(c.wins)/32 ties=$(c.ties) median=$(c.median) pass=$(c.pass)")
    end
    ca = compare_diff(meta .- alive["ALL_OPEN"], 32, 1)
    println("  [別枠・自明] vs ALL_OPEN: wins=$(ca.wins)/32 median=$(ca.median) all_win=$(ca.wins == 32) ALL_OPEN alive max=$(maximum(alive["ALL_OPEN"]))")
    m2a &= ca.wins == 32
    println("  mean alive: ", join(("$g=$(round(mean(alive[g]); digits=1))" for g in groups), " "))
    println("  final E_body median: ", join(("$g=$(median(ebody[g]))" for g in groups), " "))
    gate("M2a", m2a)

    println("== M2b metabolic brake vs NO_BRAKE")
    cb = compare_alive(meta, alive["NO_BRAKE"], G["M2b"])
    println("  vs NO_BRAKE: wins=$(cb.wins)/32 ties=$(cb.ties) median=$(cb.median) pass=$(cb.pass)",
            cb.pass ? "" : "  -> 代謝ブレーキの寄与は棄却")
    println("  [記述] RANDOM_PROBE_ORDER alive median=$(median(rprobe_alive)) mean=$(round(mean(rprobe_alive); digits=1)) (vs cyclic META median=$(median(meta)), diff median=$(median(meta .- rprobe_alive)))")
    gate("M2b", cb.pass)

    println("== M3 time-shift control & YOKED_IND")
    g3 = G["M3"]
    c1 = compare_diff(dE_eff, g3["min_wins_of_32"], g3["min_median_ledger_diff"])
    c2 = compare_diff(d_shift_alive, g3["min_wins_of_32"], g3["min_median_alive_diff"])
    cy = compare_alive(meta, alive["YOKED_IND"], g3)
    println("  no_candidate=$n_nocand paid_mismatch=$n_paid_mismatch (sentinel ΔE_eff=$(g3["invalid_shifted_delta_sentinel"]))")
    println("  vs SHIFTED ledger ΔE_eff: wins=$(c1.wins)/32 median=$(c1.median) pass=$(c1.pass)")
    println("  vs SHIFTED alive: wins=$(c2.wins)/32 median=$(c2.median) pass=$(c2.pass)")
    println("  vs YOKED_IND: wins=$(cy.wins)/32 ties=$(cy.ties) median=$(cy.median) pass=$(cy.pass)")
    gate("M3", c1.pass && c2.pass && cy.pass)

    println("== M4 NOISY_TV wiring sanity & positive control")
    g4 = G["M4"]
    clean_eq_all = all(alive["CLEAN_NOISY_OFF"] .== meta)
    max_abs_diff = maximum(abs.(alive["CLEAN_NOISY_OFF"] .- meta))
    drop = maximum(alive["CLEAN_NOISY_OFF"] .- meta)
    println("  intact max consecutive probes=$maxrun clean_eq_all=$clean_eq_all max_abs_diff_vs_clean=$max_abs_diff max_alive_drop_vs_clean=$drop")
    println("  CURIOSITY_EXT alive max=$(maximum(alive["CURIOSITY_EXT"])) min drop vs intact=$(minimum(meta .- alive["CURIOSITY_EXT"]))",
            " [記述 C_NOISE=40 理論上限=$(cld(U.E_BODY0, U.C_BASE + U.C_GATE + U.C_NOISE)) vs C_NOISE=20 参照上限=$(cld(U.E_BODY0, U.C_BASE + U.C_GATE + 20))]")
    gate("M4", maxrun <= g4["intact_max_consecutive_probes"] &&
               clean_eq_all && max_abs_diff <= g4["intact_max_alive_drop_vs_clean_noisy_off"] &&
               m4_posctrl_ok(alive["CURIOSITY_EXT"], meta, g4))
    fs = sum(d.false_switches for d in diags); sq = sum(d.stationary_queries for d in diags)
    dl = filter(!isnan, [d.mean_delay_blocks for d in diags])
    println("  [記述] mean tracking delay (blocks, seed mean)=$(isempty(dl) ? NaN : round(mean(dl); digits=2))",
            " reached=$(sum(d.n_reached for d in diags)) censored=$(sum(d.n_censored for d in diags))")
    println("  [記述] stationary false-switch rate=$(sq == 0 ? NaN : round(fs / sq; digits=4)) ($fs/$sq; forecast ",
            pred["pre_registered_forecasts"]["expected_stationary_false_switch_rate"], ")")

    println("== M5 E_meta' probe")
    tot_fu = sum(p.n_followup_diff for p in probes); tot_el = sum(p.n_eligible for p in probes)
    per_seed_fu_ok = count(p -> m5_ok(p, G["M5"]), probes)
    println("  unperturbed_max_diff(max)=$(maximum(p.unperturbed_max_diff for p in probes))",
            " pre_harvest_balance_max_diff(max)=$(maximum(p.pre_harvest_balance_max_diff for p in probes))",
            " n_eligible(min)=$(minimum(p.n_eligible for p in probes))",
            " gate_branch_rate(min)=$(minimum(p.gate_branch_rate for p in probes))",
            " followup_action_diff_rate(min)=$(round(minimum(p.followup_action_diff_rate for p in probes); digits=4))",
            " first_order_swap_pre_harvest_gate_diff(max)=$(maximum(p.first_order_swap_pre_harvest_gate_diff for p in probes))")
    println("  [記述] M5 pass_seeds=$per_seed_fu_ok/32 pooled=$tot_fu/$tot_el ($(round(tot_fu / tot_el; digits=4))) median_rate=$(round(median([p.followup_action_diff_rate for p in probes]); digits=4))")
    println("  [記述] per-seed (n_fu/n_el): ", join(("$(p.n_followup_diff)/$(p.n_eligible)" for p in probes), " "))
    gate("M5", all(p -> m5_ok(p, G["M5"]), probes))

    if mode == "dev"
        write_dev_stamp(stamp_path, isempty(failed), fsha)
        println("DEV_STAMP_WRITTEN: $DEV_PASS_STAMP_REL (passed=$(isempty(failed)))")
    end
    println(isempty(failed) ? "VERDICT: UBM_1A_R3_PASS" : "VERDICT: UBM_1A_R3_FAIL [failed: $(join(failed, ", "))]")
    isempty(failed) || exit(1)
end

function main()
    mode = parse_mode(ARGS)
    pred = TOML.parsefile(joinpath(ROOT, PRED_REL))
    mode == "unit" ? run_unit(pred) : run_seeds(pred, mode)
end

main()
