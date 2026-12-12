# UBM-0a ランナー: julia run_ubm_0a.jl --mode unit | dev | eval
# unit は dev/eval シード帯を一切使わない。dev/eval は凍結検証ガードを通った場合のみ走る。
using TOML, SHA, Statistics

include(joinpath(@__DIR__, "ubm_0a_core.jl"))
using .UBM0aCore
const U = UBM0aCore

const HERE = @__DIR__
const ROOT = normpath(joinpath(HERE, "..", ".."))
const DESIGN_REL = "discussion/notes/D-UBM-0a-MULTISCALE-BRIDGE.md"
const PRED_REL = "experiments/ubm_0a_multiscale_bridge/ubm_0a_predictions.toml"
const CORE_REL = "experiments/ubm_0a_multiscale_bridge/ubm_0a_core.jl"
const RUN_REL = "experiments/ubm_0a_multiscale_bridge/run_ubm_0a.jl"
const FREEZE_REL = "experiments/freeze-ubm-0a.txt"
const T_SPLIT = 1000

sha_file(rel) = bytes2hex(open(sha256, joinpath(ROOT, rel)))

function parse_mode(args)
    i = findfirst(==("--mode"), args)
    (i === nothing || i == length(args)) && (println("usage: --mode unit|dev|eval"); exit(64))
    m = args[i+1]
    m in ("unit", "dev", "eval") || (println("unknown mode: $m"); exit(64))
    return m
end

# ---------------------------------------------------------------- 判定関数（unit・dev・eval 共通）
"同一シード対応差 Δ = a - b。勝ち（Δ>0、同着は非勝ち）数・同着数・中央値差。"
function compare_alive(a::Vector{Int}, b::Vector{Int}, gate)
    d = a .- b
    wins = count(>(0), d); ties = count(==(0), d); med = median(d)
    ok = wins >= gate["min_wins_of_32"] && med >= gate["min_median_alive_diff"]
    return (wins=wins, ties=ties, median=med, pass=ok)
end

g1_run_ok(r::U.RunResult, g1) = r.cons_err_max <= g1["max_conservation_error"] && r.neg_pool_events <= g1["max_negative_pool_events"]

"CAUSAL_PREFIX_INVARIANCE: 未来サフィックス差替で t <= t_split の tokens と行動がビット一致し、行動を変えても tokens が一致。"
function causal_prefix_ok(encoder::Function, raw1::U.RawStream, raw2::U.RawStream, ts::Int, cfg::U.AueConfig)
    rawm = U.splice_raw(raw1, raw2, ts)
    f1 = encoder(raw1); fm = encoder(rawm)
    tok_ok = f1[1:ts] == fm[1:ts]
    r1 = U.run_episode(f1, U.make_truth(raw1), cfg)
    rm = U.run_episode(fm, U.make_truth(rawm), cfg)
    act_ok = r1.actions[1:ts] == rm.actions[1:ts]
    alt = [((r1.actions[t] % 4) + 1) for t in 1:U.T_MAX]      # 別の行動列
    ol_ok = encoder(raw1; actions=r1.actions) == encoder(raw1; actions=alt) == encoder(raw1)
    return (tokens=tok_ok, actions=act_ok, open_loop=ol_ok, pass=tok_ok && act_ok && ol_ok)
end

"G4 ②: 陽性対照が全シードで崩壊（alive <= 上限 かつ 本群より >= 下限 低下）。"
function g4_posctrl_ok(pos::Vector{Int}, intact::Vector{Int}, g4)
    return all(i -> pos[i] <= g4["posctrl_max_alive_every_seed"] &&
                    intact[i] - pos[i] >= g4["posctrl_min_drop_vs_intact_every_seed"], eachindex(pos))
end

function g5_ok(p, g5)
    return p.unperturbed_max_diff <= g5["unperturbed_max_diff"] &&
           p.pre_harvest_balance_max_diff <= g5["pre_harvest_balance_max_diff"] &&
           p.n_non_tied > 0 && p.target_non_tied_flip_rate >= g5["target_non_tied_flip_rate"] &&
           p.other_scale_immediate_diff <= g5["other_scale_immediate_diff"]
end

acc(r::U.RunResult, s::Int) = 100.0 * r.hits[s] / 32

# ---------------------------------------------------------------- unit
function run_unit(pred)
    fails = String[]
    check(name, ok) = (println(ok ? "  PASS " : "  FAIL ", name); ok || push!(fails, name); ok)
    P = pred["params"]; G = pred["gates"]

    println("[U0] 予測ファイルと設計書・定数の一致")
    check("design_doc_sha256", sha_file(DESIGN_REL) == pred["meta"]["design_doc_sha256"])
    consts = Dict("T_max" => U.T_MAX, "n_blocks" => U.N_BLOCKS, "block_len" => U.BLOCK_LEN, "H_MAX" => U.H_MAX,
                  "state_min" => U.STATE_MIN, "W_IN" => U.W_IN, "INH_SH" => U.INH_SH, "shifts" => collect(U.SHIFTS_MULTISCALE),
                  "E_env0" => U.E_ENV0, "E_body0" => U.E_BODY0, "E_waste0" => U.E_WASTE0, "TOTAL_E" => U.TOTAL_E,
                  "C_BASE" => U.C_BASE, "R_HIT" => U.R_HIT, "C_NOISE" => U.C_NOISE, "R_CYCLE" => U.R_CYCLE,
                  "noise_min" => U.NOISE_MIN, "noise_max" => U.NOISE_MAX, "noise_ema_init" => U.NOISE_EMA_INIT,
                  "noise_ema_shift" => U.NOISE_EMA_SHIFT, "alpha_curiosity_intact" => U.ALPHA_INTACT,
                  "alpha_curiosity_posctrl" => U.ALPHA_POSCTRL)
    check("params == core constants", all(P[k] == v for (k, v) in consts))
    check("tie_priority", P["tie_priority"] == ["ACT_FORAGE_0", "ACT_FORAGE_1", "ACT_IDLE", "ACT_PROBE_NOISE"] &&
                          (U.ACT_FORAGE_0, U.ACT_FORAGE_1, U.ACT_IDLE, U.ACT_PROBE_NOISE) == (1, 2, 3, 4))

    seed0 = pred["seeds"]["unit_dummy_seed"]
    rawc = U.alternating_raw_stream(false, seed0); rawn = U.alternating_raw_stream(true, seed0)
    frc = U.encode_frames(rawc); frn = U.encode_frames(rawn)
    trc = U.make_truth(rawc); trn = U.make_truth(rawn)

    println("[U1] 単一 k 対角表（交互反転、無死読出し、WIN = その尺度 32/32 正答）")
    expect = Dict(1 => (true, false, false), 2 => (false, true, false), 3 => (false, true, false),
                  4 => (false, false, true), 5 => (false, false, true), 6 => (false, false, true))
    println("     k | fast mid slow")
    diag_ok = true
    for k in 1:6
        r = U.run_episode(frc, trc, U.AueConfig(shifts=(k, k, k), immortal=true))
        w = ntuple(s -> r.hits[s] == 32, 3)
        println("     $k |  ", join((x ? "WIN " : " -  " for x in w), " "), "  hits=", r.hits)
        diag_ok &= (count(w) <= 1) && (w == expect[k])
    end
    check("diagonal table (each k wins at most 1 scale; k=1 fast, k=2,3 mid, k=4..6 slow)", diag_ok)

    println("[U2] 2304 歩交互反転最悪干渉検算")
    check("cue_query_collisions == 0 (clean, noisy)", U.cue_query_collisions(frc) == 0 && U.cue_query_collisions(frn) == 0)
    for (lab, fr, tr) in (("clean", frc, trc), ("noisy", frn, trn))
        r = U.run_episode(fr, tr, U.AueConfig())
        println("     MULTISCALE $lab: alive=$(r.alive_steps) E_body=$(r.E_body_final) hits=$(r.hits) probes=$(r.probes) cons_err=$(r.cons_err_max)")
        check("MULTISCALE $lab alive=2304 E_body=437 hits=[32,32,32] probes=0",
              r.alive_steps == 2304 && r.E_body_final == 437 && r.hits == (32, 32, 32) && r.probes == 0 && g1_run_ok(r, G["G1"]))
    end
    rcur = U.run_episode(frn, trn, U.AueConfig(alpha=U.ALPHA_POSCTRL))
    println("     CURIOSITY_EXT noisy: alive=$(rcur.alive_steps) E_body=$(rcur.E_body_final) hits=$(rcur.hits) probes=$(rcur.probes)  (設計書 §2.3: 70/0/[0,0,0]/70)")
    check("CURIOSITY_EXT alive=70 E_body=0 hits=[0,0,0] probes=70",
          rcur.alive_steps == 70 && rcur.E_body_final == 0 && rcur.hits == (0, 0, 0) && rcur.probes == 70)
    design_single = (1062, 308, 185, 118, 101, 90)
    starve = true
    for k in 1:6
        r = U.run_episode(frc, trc, U.AueConfig(shifts=(k, k, k)))
        starve &= r.alive_steps == design_single[k]
        println("     SINGLE k=$k: alive=$(r.alive_steps) (設計書 $(design_single[k]))", r.alive_steps == design_single[k] ? "" : "  ※設計書値と不一致")
    end
    check("SINGLE k=1..6 starve at (1062,308,185,118,101,90)", starve)

    println("[U3] ダミー 64 シード（1001..1064）frame_id 偶奇・ブロック偶奇非依存")
    n1 = zeros(Int, 2, 3); n = zeros(Int, 2, 3); agree = 0; tot = 0; coll = 0; qcount_ok = true
    for sd in 1001:1064
        raw = U.generate_raw_stream(sd, true); fr = U.encode_frames(raw); tr = U.make_truth(raw)
        coll += U.cue_query_collisions(fr)
        qcount_ok &= count(t -> t.is_query, tr) == 96
        for b in 0:31, s in 1:3
            y = U.block_labels(raw, b)[s]
            n[b%2+1, s] += 1; n1[b%2+1, s] += y
            agree += (y == b % 2); tot += 1
        end
    end
    pe = n1[1, :] ./ n[1, :]; po = n1[2, :] ./ n[2, :]
    println("     P(y=1|even block)=", round.(pe; digits=3), "  P(y=1|odd block)=", round.(po; digits=3),
            "  agree(y, b mod 2)=", round(agree / tot; digits=3))
    check("64 dummy seeds: collisions 0 and 96 queries each", coll == 0 && qcount_ok)
    check("label parity independence (|P_even-P_odd|<0.05, |P-0.5|<0.05, |agree-0.5|<0.05)",
          all(abs.(pe .- po) .< 0.05) && all(abs.(vcat(pe, po) .- 0.5) .< 0.05) && abs(agree / tot - 0.5) < 0.05)

    println("[U4] JSONL 4 ファイル ラウンドトリップ")
    raw = U.generate_raw_stream(seed0, true); fr = U.encode_frames(raw); tr = U.make_truth(raw)
    r = U.run_episode(fr, tr, U.AueConfig())
    mktempdir() do d
        check("bridge round-trip", bridge_roundtrip(d, fr, tr, r, seed0))
        bad = joinpath(d, "bad_frames.jsonl")
        ids = collect(1:U.T_MAX); ids[500], ids[501] = ids[501], ids[500]
        U.write_frames_jsonl(bad, fr; frame_ids=ids)
        rejected = try; U.read_frames_jsonl(bad); false; catch; true; end
        check("non-monotone frame_id rejected", rejected)
    end

    println("[U5] CAUSAL_PREFIX_INVARIANCE（t_split=$T_SPLIT）")
    raw2 = U.generate_raw_stream(seed0 + 2_000_000, true)
    c = causal_prefix_ok(U.encode_frames, raw, raw2, T_SPLIT, U.AueConfig())
    println("     tokens=$(c.tokens) actions=$(c.actions) open_loop=$(c.open_loop)")
    check("CAUSAL_PREFIX_INVARIANCE", c.pass)

    println("[U6] G5 E_mem' プローブ（ダミーシード、陽性）")
    p = U.run_emem_probe(fr, tr, U.AueConfig())
    println("     ", p)
    check("G5 probe passes on dummy seed", g5_ok(p, G["G5"]))

    println("[U7] 陰性対照 5 本（検査が改ざんを検出すること）")
    rt = U.run_episode(fr, tr, U.AueConfig(tamper_cons_at=777))
    check("NEG1 conservation +1 tamper detected (cons_err_max=$(rt.cons_err_max))", !g1_run_ok(rt, G["G1"]))
    cl = causal_prefix_ok(U.encode_frames_leaky, raw, raw2, T_SPLIT, U.AueConfig())
    check("NEG2 future-mean leak detected by causal check (tokens=$(cl.tokens))", !cl.pass)
    pa = U.run_emem_probe(fr, tr, U.AueConfig(); perturb=(h, q) -> (h[q, 1] += 512; h))
    check("NEG3 asymmetric perturbation detected by pre-harvest balance (diff=$(pa.pre_harvest_balance_max_diff))",
          !g5_ok(pa, G["G5"]) && pa.pre_harvest_balance_max_diff > G["G5"]["pre_harvest_balance_max_diff"])
    posf = Int[]; intact = Int[]
    for sd in 1001:1004
        rw = U.generate_raw_stream(sd, true); f = U.encode_frames(rw); t = U.make_truth(rw)
        push!(posf, U.run_episode(f, t, U.AueConfig(alpha=0)).alive_steps)      # 偽装: CURIOSITY_EXT に alpha=0
        push!(intact, U.run_episode(f, t, U.AueConfig()).alive_steps)
    end
    check("NEG4 CURIOSITY_EXT alpha=0 disguise detected by G4 posctrl check", !g4_posctrl_ok(posf, intact, G["G4"]))
    function enc_closed(rw::U.RawStream; actions::Union{Nothing,Vector{Int}}=nothing)   # 直前行動で次の tokens[10] が変わる
        f = U.encode_frames(rw)
        actions === nothing && return f
        return [t == 1 ? f[t] : (f[t][1:9]..., Int32(clamp(f[t][10] + actions[t-1], U.NOISE_MIN, U.NOISE_MAX))) for t in eachindex(f)]
    end
    cc = causal_prefix_ok(enc_closed, raw, raw2, T_SPLIT, U.AueConfig())
    check("NEG5 closed-loop encoder detected by open-loop check (open_loop=$(cc.open_loop))", !cc.open_loop)

    if isempty(fails)
        println("ALL_UNIT_PASS"); exit(0)
    else
        println("UNIT_FAIL: ", join(fails, "; ")); exit(1)
    end
end

function bridge_roundtrip(d, fr, tr, r, seed)
    ff = joinpath(d, "frames.jsonl"); ft = joinpath(d, "eval_truth.jsonl")
    fp = joinpath(d, "provenance.json"); fe = joinpath(d, "emissions.jsonl")
    U.write_frames_jsonl(ff, fr); U.write_eval_truth_jsonl(ft, tr)
    U.write_provenance_json(fp; generator_seed=seed); U.write_emissions_jsonl(fe, r)
    fr2, fids = U.read_frames_jsonl(ff); tr2 = U.read_eval_truth_jsonl(ft)
    pv = U.read_provenance_json(fp); em = U.read_emissions_jsonl(fe)
    ok_f = fr2 == fr && fids == collect(1:U.T_MAX)
    ok_t = all(i -> tr2[i].frame_id == tr[i].frame_id && tr2[i].y_true == tr[i].y_true && tr2[i].active_scale == tr[i].active_scale &&
                    tr2[i].is_query == tr[i].is_query && tr2[i].is_noisy_tv == tr[i].is_noisy_tv && tr2[i].source_mode == tr[i].source_mode,
               eachindex(tr))
    ok_p = pv["generator_seed"] == seed && pv["license_taint"] == "none" && pv["open_loop"] == true
    ok_e = length(em) == U.T_MAX && all(i -> em[i]["action_id"] == r.actions[i] && em[i]["energy"] == r.E_body_traj[i] &&
                                             em[i]["alive"] == r.alive_traj[i], eachindex(em))
    r2 = U.run_episode(fr2, tr2, U.AueConfig())
    ok_r = r2.actions == r.actions && r2.E_body_traj == r.E_body_traj
    println("     frames=$ok_f truth=$ok_t provenance=$ok_p emissions=$ok_e replay_from_files=$ok_r")
    return ok_f && ok_t && ok_p && ok_e && ok_r
end

# ---------------------------------------------------------------- 凍結検証ガード
function freeze_guard(pred)
    fail(msg) = (println("FREEZE_GUARD_FAIL: $msg"); exit(2))
    fz = joinpath(ROOT, FREEZE_REL)
    isfile(fz) || fail("$FREEZE_REL not found")
    lines = filter(!isempty, strip.(readlines(fz)))
    length(lines) == 4 || fail("expected 4 lines, got $(length(lines))")
    want = Set([DESIGN_REL, PRED_REL, CORE_REL, RUN_REL])
    got = Set{String}()
    for ln in lines
        parts = split(ln)
        length(parts) == 2 || fail("bad line: $ln")
        h, rel = parts[1], String(parts[2])
        rel in want || fail("unexpected file: $rel")
        isfile(joinpath(ROOT, rel)) || fail("missing file: $rel")
        sha_file(rel) == h || fail("sha256 mismatch: $rel")
        push!(got, rel)
    end
    got == want || fail("files mismatch")
    sha_file(DESIGN_REL) == pred["meta"]["design_doc_sha256"] || fail("design_doc_sha256 mismatch")
    println("FREEZE_GUARD_OK")
end

# ---------------------------------------------------------------- dev / eval
function run_seeds(pred, mode)
    freeze_guard(pred)
    S = pred["seeds"]; G = pred["gates"]
    seeds = mode == "dev" ? collect(S["dev_start"]:S["dev_end"]) : collect(S["eval_start"]:S["eval_end"])
    length(seeds) == (mode == "dev" ? S["dev_count"] : S["eval_count"]) || (println("seed count mismatch"); exit(2))
    groups = ["MULTISCALE", "REFLEX", "MEM_RESET", ["SINGLE_K$k" for k in 1:6]..., "YOKED_IND", "SHUFFLE_CUE_SHIFT1",
              "MULTISCALE_NOISY", "CURIOSITY_EXT"]
    alive = Dict(g => Int[] for g in groups)
    ebody = Dict(g => Int[] for g in groups)
    accs = Dict(g => Vector{NTuple{3,Float64}}() for g in ["MULTISCALE", "MULTISCALE_IMMORTAL", "ABL_IMMORTAL_-fast",
                                                            "ABL_IMMORTAL_-mid", "ABL_IMMORTAL_-slow"])
    g1_ok = true; coll = 0; causal_all = true; imm_q_ok = true; shuffle_match = NTuple{3,Float64}[]
    ms_noisy_maxrun = 0; probes = []
    for sd in seeds
        raw = U.generate_raw_stream(sd, false); rawn = U.generate_raw_stream(sd, true)
        fr = U.encode_frames(raw); tr = U.make_truth(raw)
        frn = U.encode_frames(rawn); trn = U.make_truth(rawn)
        coll += U.cue_query_collisions(fr) + U.cue_query_collisions(frn)
        runs = Dict{String,U.RunResult}()
        runs["MULTISCALE"] = U.run_episode(fr, tr, U.AueConfig())
        runs["REFLEX"] = U.run_episode(fr, tr, U.AueConfig(mode=:reflex))
        runs["MEM_RESET"] = U.run_episode(fr, tr, U.AueConfig(mode=:mem_reset))
        for k in 1:6
            runs["SINGLE_K$k"] = U.run_episode(fr, tr, U.AueConfig(shifts=(k, k, k)))
        end
        runs["YOKED_IND"] = U.run_episode(U.make_yoked_ind_frames(sd, false), tr, U.AueConfig())
        fsh, m = U.make_shuffle_shift1_frames(raw); push!(shuffle_match, m)
        coll += U.cue_query_collisions(fsh)
        runs["SHUFFLE_CUE_SHIFT1"] = U.run_episode(fsh, tr, U.AueConfig())
        runs["MULTISCALE_NOISY"] = U.run_episode(frn, trn, U.AueConfig())
        runs["CURIOSITY_EXT"] = U.run_episode(frn, trn, U.AueConfig(alpha=U.ALPHA_POSCTRL))
        rimm = U.run_episode(fr, tr, U.AueConfig(immortal=true))
        rabl = [U.run_episode(fr, tr, U.AueConfig(immortal=true, ablate_scale=s)) for s in 1:3]
        imm_q_ok &= all(r -> r.queries_seen == (32, 32, 32), (rimm, rabl...))
        for g in groups
            r = runs[g]; push!(alive[g], r.alive_steps); push!(ebody[g], r.E_body_final)
            g1_ok &= g1_run_ok(r, G["G1"])
        end
        for r in (rimm, rabl...); g1_ok &= g1_run_ok(r, G["G1"]); end
        push!(accs["MULTISCALE"], ntuple(s -> acc(runs["MULTISCALE"], s), 3))
        push!(accs["MULTISCALE_IMMORTAL"], ntuple(s -> acc(rimm, s), 3))
        for (s, nm) in enumerate(U.SCALE_NAMES); push!(accs["ABL_IMMORTAL_-$nm"], ntuple(j -> acc(rabl[s], j), 3)); end
        ms_noisy_maxrun = max(ms_noisy_maxrun, runs["MULTISCALE_NOISY"].max_consec_probes)
        c = causal_prefix_ok(U.encode_frames, rawn, U.generate_raw_stream(sd + 2_000_000, true), T_SPLIT, U.AueConfig())
        causal_all &= c.pass
        push!(probes, U.run_emem_probe(fr, tr, U.AueConfig()))
        if mode == "dev" && sd == seeds[1]
            outd = joinpath(HERE, "out", "sample_bridge"); mkpath(outd)
            ok = bridge_roundtrip(outd, fr, tr, runs["MULTISCALE"], sd)
            println("sample_bridge ($sd) -> $outd round-trip=", ok)
            g1_ok &= ok
        end
    end
    failed = String[]
    gate(name, ok) = (println(ok ? "  PASS " : "  FAIL ", name); ok || push!(failed, name))

    println("== G1 strict conservation & causal prefix")
    println("  collisions=$coll causal_all=$causal_all")
    gate("G1", g1_ok && coll == 0 && causal_all)

    println("== G2a multiscale superiority (wins/ties/median Δ alive)")
    ms = alive["MULTISCALE"]
    meank = [mean(alive["SINGLE_K$k"]) for k in 1:6]; kbest = argmax(meank)
    per_seed_max = [maximum(alive["SINGLE_K$k"][i] for k in 1:6) for i in eachindex(seeds)]
    base = [("REFLEX", alive["REFLEX"]), ("MEM_RESET", alive["MEM_RESET"]),
            ("BEST_SINGLE_FIXED_K(k=$kbest)", alive["SINGLE_K$kbest"]), ("BEST_SINGLE_PER_SEED_MAX", per_seed_max)]
    g2a = true
    for (nm, b) in base
        c = compare_alive(ms, b, G["G2"]); g2a &= c.pass
        println("  vs $nm: wins=$(c.wins)/32 ties=$(c.ties) median=$(c.median) pass=$(c.pass)")
    end
    println("  mean alive: ", join(("$g=$(round(mean(alive[g]); digits=1))" for g in groups), " "))
    println("  final E_body median: ", join(("$g=$(median(ebody[g]))" for g in groups), " "))
    println("  MULTISCALE per-scale acc mean (fast,mid,slow): ", round.([mean(a[s] for a in accs["MULTISCALE"]) for s in 1:3]; digits=1))
    gate("G2a", g2a)

    println("== G2b immortal scale ablations")
    g2b = imm_q_ok
    println("  immortal queries_seen == (32,32,32) all seeds: $imm_q_ok")
    for (s, nm) in enumerate(U.SCALE_NAMES)
        ai = mean(a[s] for a in accs["MULTISCALE_IMMORTAL"]); aa = mean(a[s] for a in accs["ABL_IMMORTAL_-$nm"])
        ok = ai - aa >= G["G2"]["immortal_ablation_min_drop_pct"]; g2b &= ok
        println("  -$nm: intact=$(round(ai; digits=1)) ablated=$(round(aa; digits=1)) drop=$(round(ai - aa; digits=1))pt pass=$ok")
    end
    gate("G2b", g2b)

    println("== G3 temporal structure causality")
    sm = [mean(m[s] for m in shuffle_match) for s in 1:3]
    println("  shuffle label match mean (fast,mid,slow)=", round.(sm; digits=3))
    g3 = all(sm .<= G["G3"]["max_mean_label_match_after_shift"])
    for nm in ("YOKED_IND", "SHUFFLE_CUE_SHIFT1")
        c = compare_alive(ms, alive[nm], G["G3"]); g3 &= c.pass
        println("  vs $nm: wins=$(c.wins)/32 ties=$(c.ties) median=$(c.median) pass=$(c.pass)")
    end
    gate("G3", g3)

    println("== G4 NOISY_TV wiring sanity")
    drop = maximum(alive["MULTISCALE"] .- alive["MULTISCALE_NOISY"])
    println("  intact max consecutive probes=$ms_noisy_maxrun max alive drop vs clean=$drop")
    println("  CURIOSITY_EXT alive max=$(maximum(alive["CURIOSITY_EXT"])) min drop vs intact=$(minimum(alive["MULTISCALE_NOISY"] .- alive["CURIOSITY_EXT"]))")
    g4 = ms_noisy_maxrun <= G["G4"]["intact_max_consecutive_probes"] && drop <= G["G4"]["intact_max_alive_drop_vs_clean"] &&
         g4_posctrl_ok(alive["CURIOSITY_EXT"], alive["MULTISCALE_NOISY"], G["G4"])
    gate("G4", g4)

    println("== G5 E_mem' probe")
    println("  unperturbed_max_diff=$(maximum(p.unperturbed_max_diff for p in probes)) pre_harvest_balance_max_diff=$(maximum(p.pre_harvest_balance_max_diff for p in probes))",
            " target_non_tied_flip_rate(min)=$(minimum(p.target_non_tied_flip_rate for p in probes)) other_scale_immediate_diff(sum)=$(sum(p.other_scale_immediate_diff for p in probes))")
    gate("G5", all(p -> g5_ok(p, G["G5"]), probes))

    println(isempty(failed) ? "VERDICT: UBM_0A_PASS" : "VERDICT: UBM_0A_FAIL [failed: $(join(failed, ", "))]")
    isempty(failed) || exit(1)
end

function main()
    mode = parse_mode(ARGS)
    pred = TOML.parsefile(joinpath(ROOT, PRED_REL))
    mode == "unit" ? run_unit(pred) : run_seeds(pred, mode)
end

main()
