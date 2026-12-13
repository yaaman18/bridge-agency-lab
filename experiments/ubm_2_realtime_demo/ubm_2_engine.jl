# UBM-2 同期3カラムエンジン（INTACT / MEM_RESET / YOKED）
# 設計正本: discussion/notes/D-UBM-2-REALTIME-DEMO.md (r1.2)
# 凍結済み UBM1bCore を 1 バイト無変更で include し、厳密 Int64 保存則と因果的人間入力を保証する。
# 乱数は UBM1bCore.SplitMix64 のみ使用（Random 不使用）。phenomenal_claim = not_certified。
module UBM2Engine

using SHA

include(joinpath(@__DIR__, "..", "ubm_1b_real_multidim", "ubm_1b_core.jl"))
using .UBM1bCore
const U = UBM1bCore

const SCHEMA_VERSION = "ubm-2/1"
const PHENOMENAL_CLAIM = "not_certified"
const _SYNTH_POOL_SALT = UInt64(0x2B2B_594E_7400_0001)
const _DRAW_SALT = UInt64(0x1B1B_EE60_D2A1_0001)
const YOKED_SEED_OFFSET = Int64(1_000_000)

"次未開始ブロック番号（t は完了歩数 0..2304）。t=0→1, 1..72→2, 2232→32, 2233..2304→33(>N_BLOCKS)。"
next_block(t::Int)::Int = cld(t, U.BLOCK_LEN) + 1

struct HumanCue
    regime::Int
    margin::Int32
    ood_spike::Bool
    seq::Int
end

struct ColumnRuntime
    name::String
    cfg::U.AueConfig
    st::U.AueState
    hits::Vector{Int}
    forages::Vector{Int}
    idles::Vector{Int}
    queries::Vector{Int}
    probes::Int
    cons_err_max::Int64
    neg_pool_events::Int
    E_hist::Vector{Int64}
    act_hist::Vector{Int}
    last_act::Int
    last_hv::Bool
    events::Vector{String}
end

function ColumnRuntime(name::String, cfg::U.AueConfig)
    return ColumnRuntime(name, cfg, U.AueState(), [0, 0, 0], [0, 0, 0], [0, 0, 0], [0, 0, 0],
                         0, Int64(0), 0, Int64[U.E_BODY0], Int[], U.ACT_IDLE, false, String[])
end

mutable struct ColumnBox
    rt::ColumnRuntime
end

mutable struct RealBundleCache
    available::Bool
    path::String
    sha256::String
    sha_ok::Bool
    eval_pools::Union{Nothing, Tuple{Vector{U.WinFeat}, Vector{U.WinFeat}}}
    s002_pools::Union{Nothing, Tuple{Vector{U.WinFeat}, Vector{U.WinFeat}}}
    dev_pools::Union{Nothing, Tuple{Vector{U.WinFeat}, Vector{U.WinFeat}}}
    acc_eval_30::Tuple{Int,Int}
    acc_s002::Tuple{Int,Int}
    acc_calib_18::Tuple{Int,Int}
end

function _to_win(r)
    return U.WinFeat(String(r["key"]), Int(r["y"]), Int(r["y_hat"]),
                     Int32(r["feat4"]), Int32(r["feat5"]), Int32(r["feat6"]), Int32(r["feat7"]))
end

function _pools_of(rows)
    return (U.WinFeat[_to_win(r) for r in rows if Int(r["y"]) == 0],
            U.WinFeat[_to_win(r) for r in rows if Int(r["y"]) == 1])
end

function load_real_bundle(path::AbstractString, expected_sha256::AbstractString; strict::Bool=false)::RealBundleCache
    if !isfile(path)
        strict && error("Real EEG bundle missing: $path")
        return RealBundleCache(false, String(path), "", false, nothing, nothing, nothing, (0, 0), (0, 0), (0, 0))
    end
    got_sha = bytes2hex(open(sha256, path))
    sha_ok = (got_sha == expected_sha256)
    if strict && !sha_ok
        error("Real EEG bundle SHA-256 mismatch: expected=$expected_sha256 got=$got_sha")
    end
    if !sha_ok
        return RealBundleCache(false, String(path), got_sha, false, nothing, nothing, nothing, (0, 0), (0, 0), (0, 0))
    end
    b = U.parse_json(read(path, String))
    ae = (Int(b["acc_eval_30"][1]), Int(b["acc_eval_30"][2]))
    as2 = (Int(b["acc_s002"][1]), Int(b["acc_s002"][2]))
    ac = (Int(b["acc_calib_18"][1]), Int(b["acc_calib_18"][2]))
    return RealBundleCache(true, String(path), got_sha, true,
                           _pools_of(b["eval"]), _pools_of(b["s002"]), _pools_of(b["calib"]),
                           ae, as2, ac)
end

"外部資産なしで決定論再現可能な連続マージン合成プール（SplitMix64 のみ）。"
function build_synthetic_pools(seed::Integer; n_per_class::Int=25, n_flip_per_class::Int=3,
                               margin_min::Int=180, margin_max::Int=480, orth_abs_max::Int=200)
    r = U.SplitMix64(reinterpret(UInt64, Int64(seed)) ⊻ _SYNTH_POOL_SALT)
    span_m = UInt64(margin_max - margin_min + 1)
    span_o = UInt64(2 * orth_abs_max + 1)
    p0 = U.WinFeat[]; p1 = U.WinFeat[]
    for cls in 0:1
        for i in 1:n_per_class
            flip = i <= n_flip_per_class
            yh = flip ? (1 - cls) : cls
            mag = Int32(margin_min + Int(U.next!(r) % span_m))
            if flip
                mag = Int32(max(U.W_MIN, mag ÷ 2))
            end
            f4 = yh == 1 ? mag : Int32(-mag)
            f5 = Int32(Int(U.next!(r) % span_o) - orth_abs_max)
            f6 = Int32(Int(U.next!(r) % span_o) - orth_abs_max)
            f7 = Int32(Int(U.next!(r) % span_o) - orth_abs_max)
            wf = U.WinFeat("synth_c$(cls)_$(i)", cls, yh, f4, f5, f6, f7)
            cls == 0 ? push!(p0, wf) : push!(p1, wf)
        end
    end
    return (p0, p1)
end

function draw_wins(blab::Matrix{Int8}, pools, seed::Integer)
    r = U.SplitMix64(reinterpret(UInt64, Int64(seed)) ⊻ _DRAW_SALT)
    ws = Matrix{U.WinFeat}(undef, U.N_BLOCKS, 3)
    for b in 1:U.N_BLOCKS, s in 1:3
        P = pools[blab[b, s] + 1]
        ws[b, s] = P[Int(U.next!(r) % UInt64(length(P))) + 1]
    end
    return ws
end

mutable struct DemoSession
    requested_source::String
    actual_source::String
    seed::Int64
    use_brake::Bool
    noisy::Bool
    blab::Matrix{Int8}
    base_wins::Matrix{U.WinFeat}
    active_wins::Matrix{U.WinFeat}
    yoked_wins::Matrix{U.WinFeat}
    noise::Vector{Int32}
    frames::Vector{NTuple{8,Int32}}
    yoked_frames::Vector{NTuple{8,Int32}}
    truth::Vector{U.TruthFrame}
    applied_frames::Vector{NTuple{8,Int32}}
    applied_yoked_frames::Vector{NTuple{8,Int32}}
    applied_truth::Vector{U.TruthFrame}
    pending_cues::Dict{Tuple{Int,Int}, HumanCue}
    applied_cues::Dict{Tuple{Int,Int}, HumanCue}
    cue_seq::Int
    intact::ColumnBox
    mem_reset::ColumnBox
    yoked::ColumnBox
    t::Int
    last_token::NTuple{8,Int32}
    last_yoked_token::NTuple{8,Int32}
    last_truth::Union{Nothing, U.TruthFrame}
    known_eval_acc::Tuple{Int,Int}
    known_s002_acc::Tuple{Int,Int}
end

function select_pools(source::AbstractString, seed::Integer, bundle::RealBundleCache)
    if source == "real_eeg_s001_eval"
        if bundle.available && bundle.eval_pools !== nothing
            return "real_eeg_s001_eval", bundle.eval_pools
        end
        return "synthetic_fallback", build_synthetic_pools(seed)
    elseif source == "real_eeg_s002"
        if bundle.available && bundle.s002_pools !== nothing
            return "real_eeg_s002", bundle.s002_pools
        end
        return "synthetic_fallback", build_synthetic_pools(seed)
    elseif source == "real_eeg_s001_dev"
        if bundle.available && bundle.dev_pools !== nothing
            return "real_eeg_s001_dev", bundle.dev_pools
        end
        return "synthetic_fallback", build_synthetic_pools(seed)
    elseif source == "human_interactive"
        return "human_interactive", build_synthetic_pools(seed)
    else
        return "synthetic", build_synthetic_pools(seed)
    end
end

function create_session(; source::AbstractString="real_eeg_s001_eval",
                        seed::Integer=882613101,
                        use_brake::Bool=false,
                        noisy::Bool=false,
                        bundle::RealBundleCache=RealBundleCache(false, "", "", false, nothing, nothing, nothing, (0, 0), (0, 0), (0, 0)),
                        tamper_cons_at::Int=0)::DemoSession
    actual_src, pools = select_pools(source, seed, bundle)
    s64 = Int64(seed)
    blab = U.generate_block_labels(s64)
    base_wins = draw_wins(blab, pools, s64)
    active_wins = copy(base_wins)
    yblab = U.generate_block_labels(s64 + YOKED_SEED_OFFSET)
    yoked_wins = draw_wins(yblab, pools, s64 + YOKED_SEED_OFFSET)
    noise = U.gen_noise(s64, noisy)
    frames = U.encode_frames_from_wins(active_wins, noise)
    yoked_frames = U.encode_frames_from_wins(yoked_wins, noise)
    truth = U.make_truth(blab, noisy; source_mode=actual_src)

    cfg_i = U.AueConfig(; mode=:normal, feat_mode=:full, use_brake=use_brake, tamper_cons_at=tamper_cons_at)
    cfg_m = U.AueConfig(; mode=:mem_reset, feat_mode=:full, use_brake=use_brake)
    cfg_y = U.AueConfig(; mode=:normal, feat_mode=:full, use_brake=use_brake)

    return DemoSession(
        String(source), actual_src, s64, use_brake, noisy,
        blab, base_wins, active_wins, yoked_wins, noise,
        frames, yoked_frames, truth,
        NTuple{8,Int32}[], NTuple{8,Int32}[], U.TruthFrame[],
        Dict{Tuple{Int,Int}, HumanCue}(), Dict{Tuple{Int,Int}, HumanCue}(), 0,
        ColumnBox(ColumnRuntime("INTACT", cfg_i)),
        ColumnBox(ColumnRuntime("MEM_RESET", cfg_m)),
        ColumnBox(ColumnRuntime("YOKED", cfg_y)),
        0,
        (Int32(0), Int32(0), Int32(0), Int32(0), Int32(0), Int32(0), Int32(0), Int32(0)),
        (Int32(0), Int32(0), Int32(0), Int32(0), Int32(0), Int32(0), Int32(0), Int32(0)),
        nothing,
        bundle.acc_eval_30, bundle.acc_s002
    )
end

function _parse_scale_indices(scale::AbstractString)
    scale == "all"  && return (1, 2, 3)
    scale == "fast" && return (1,)
    scale == "mid"  && return (2,)
    scale == "slow" && return (3,)
    return nothing
end

"人間入力を次未開始ブロックへ因果的に登録（後着上書き）。終端超過時は拒否（待ち行列不変）。"
function queue_human_cue!(sess::DemoSession; regime::Int, margin::Int, ood_spike::Bool=false, scale::AbstractString="all")
    (regime == 0 || regime == 1) || return (ok=false, code=400, target_block=0, reason="invalid_regime")
    (64 <= margin <= 512) || return (ok=false, code=400, target_block=0, reason="invalid_margin")
    sidxs = _parse_scale_indices(scale)
    sidxs === nothing && return (ok=false, code=400, target_block=0, reason="invalid_scale")

    tb = next_block(sess.t)
    if tb > U.N_BLOCKS
        return (ok=false, code=409, target_block=tb, reason="block_out_of_range")
    end
    sess.cue_seq += 1
    hc = HumanCue(regime, Int32(margin), ood_spike, sess.cue_seq)
    for s in sidxs
        sess.pending_cues[(tb, s)] = hc
    end
    return (ok=true, code=200, target_block=tb, reason="queued")
end

"ブロック b の先頭歩に入る直前のみ、該当ブロックの予約キューを適用（過去・進行中・yoked_frames は非改変）。"
function _apply_block_cues!(sess::DemoSession, b::Int)
    changed = false
    for s in 1:3
        key = (b, s)
        if haskey(sess.pending_cues, key)
            hc = pop!(sess.pending_cues, key)
            sess.applied_cues[key] = hc
            sess.blab[b, s] = Int8(hc.regime)
            f4 = Int32(hc.regime == 1 ? hc.margin : -hc.margin)
            ov = Int32(hc.ood_spike ? 1200 : 0)
            sess.active_wins[b, s] = U.WinFeat("human_b$(b)_s$(s)_seq$(hc.seq)",
                                               hc.regime, hc.regime, f4, ov, ov, ov)
            changed = true
        end
    end
    changed || return false

    # ブロック b（72 歩）のみ再符号化（対象外尺度は base_wins と同一のまま）
    base = U.BLOCK_LEN * (b - 1)
    for o in 1:U.BLOCK_LEN
        t = base + o
        sess.frames[t] = (Int32(0), Int32(0), Int32(0), sess.noise[t], Int32(0), Int32(0), Int32(0), Int32(0))
    end
    wf = sess.active_wins[b, 1]
    for o in U.FAST_OPP
        t = base + o; yopp = 1 - wf.y_hat
        sess.frames[t] = (Int32(yopp == 0 ? 1 : 0), Int32(yopp == 1 ? 1 : 0), Int32(0), sess.noise[t],
                          Int32(-wf.feat4), wf.feat5, wf.feat6, wf.feat7)
    end
    for o in U.FAST_CUE
        t = base + o
        sess.frames[t] = (Int32(wf.y_hat == 0 ? 1 : 0), Int32(wf.y_hat == 1 ? 1 : 0), Int32(0), sess.noise[t],
                          wf.feat4, wf.feat5, wf.feat6, wf.feat7)
    end
    sess.frames[base + U.FAST_Q] = (Int32(0), Int32(0), Int32(1), sess.noise[base + U.FAST_Q], Int32(0), Int32(0), Int32(0), Int32(0))

    wm = sess.active_wins[b, 2]
    for o in U.MID_OPP
        t = base + o; yopp = 1 - wm.y_hat
        sess.frames[t] = (Int32(yopp == 0 ? 2 : 0), Int32(yopp == 1 ? 2 : 0), Int32(0), sess.noise[t],
                          Int32(-wm.feat4), wm.feat5, wm.feat6, wm.feat7)
    end
    for o in U.MID_CUE
        t = base + o
        sess.frames[t] = (Int32(wm.y_hat == 0 ? 2 : 0), Int32(wm.y_hat == 1 ? 2 : 0), Int32(0), sess.noise[t],
                          wm.feat4, wm.feat5, wm.feat6, wm.feat7)
    end
    sess.frames[base + U.MID_Q] = (Int32(0), Int32(0), Int32(2), sess.noise[base + U.MID_Q], Int32(0), Int32(0), Int32(0), Int32(0))

    ws = sess.active_wins[b, 3]
    for o in U.SLOW_CUE
        t = base + o
        sess.frames[t] = (Int32(ws.y_hat == 0 ? 3 : 0), Int32(ws.y_hat == 1 ? 3 : 0), Int32(0), sess.noise[t],
                          ws.feat4, ws.feat5, ws.feat6, ws.feat7)
    end
    sess.frames[base + U.SLOW_Q] = (Int32(0), Int32(0), Int32(3), sess.noise[base + U.SLOW_Q], Int32(0), Int32(0), Int32(0), Int32(0))

    # ブロック b の truth のみ更新
    for o in 1:U.BLOCK_LEN
        t = base + o
        qs = o == U.FAST_Q ? 1 : o == U.MID_Q ? 2 : o == U.SLOW_Q ? 3 : 0
        yt = qs == 0 ? -1 : Int(sess.blab[b, qs])
        sess.truth[t] = U.TruthFrame(t, yt, qs, sess.noisy, sess.actual_source)
    end
    return true
end

function _act_label(a::Int)::String
    a == U.ACT_FORAGE_0 && return "FORAGE_0"
    a == U.ACT_FORAGE_1 && return "FORAGE_1"
    a == U.ACT_IDLE && return "IDLE"
    a == U.ACT_PROBE_NOISE && return "PROBE_NOISE"
    return "DEAD"
end

function _step_column!(box::ColumnBox, tk::NTuple{8,Int32}, tf::U.TruthFrame, t_step::Int)
    rt = box.rt
    a = U.step_aue_action!(rt.st, tk, rt.cfg)
    hv, err, neg = U.step_env_feedback!(rt.st, a, tf, rt.cfg)
    probes = rt.probes + Int(a == U.ACT_PROBE_NOISE)
    errmax = max(rt.cons_err_max, err)
    negs = rt.neg_pool_events + Int(neg)
    s = tf.query_scale
    if s > 0 && a != U.ACT_DEAD
        rt.queries[s] += 1
        if a == U.ACT_FORAGE_0 || a == U.ACT_FORAGE_1
            rt.forages[s] += 1
            rt.hits[s] += Int(hv)
        elseif a == U.ACT_IDLE
            rt.idles[s] += 1
        end
    end
    push!(rt.E_hist, rt.st.pools.E_body)
    push!(rt.act_hist, a)
    if s > 0
        sname = U.SCALE_NAMES[s]
        outcome = a == U.ACT_DEAD ? "DEAD" :
                  a == U.ACT_IDLE ? "IDLE" :
                  (hv ? "HIT" : "MISS")
        ev = "t=$(t_step) [$(sname)] $(_act_label(a)) -> $(outcome) (y=$(tf.y_true), E=$(rt.st.pools.E_body))"
        push!(rt.events, ev)
        length(rt.events) > 24 && popfirst!(rt.events)
    end
    box.rt = ColumnRuntime(rt.name, rt.cfg, rt.st, rt.hits, rt.forages, rt.idles, rt.queries,
                           probes, errmax, negs, rt.E_hist, rt.act_hist, a, hv, rt.events)
    return a, hv, err, neg
end

"3 カラムを厳密同期で 1 歩進める。"
function step_one!(sess::DemoSession)::Bool
    sess.t >= U.T_MAX && return false
    t_step = sess.t + 1
    if ((t_step - 1) % U.BLOCK_LEN) == 0
        b = ((t_step - 1) ÷ U.BLOCK_LEN) + 1
        _apply_block_cues!(sess, b)
    end
    tk = sess.frames[t_step]
    ytk = sess.yoked_frames[t_step]
    tf = sess.truth[t_step]
    push!(sess.applied_frames, tk)
    push!(sess.applied_yoked_frames, ytk)
    push!(sess.applied_truth, tf)

    _step_column!(sess.intact, tk, tf, t_step)
    _step_column!(sess.mem_reset, tk, tf, t_step)
    _step_column!(sess.yoked, ytk, tf, t_step)

    sess.t = t_step
    sess.last_token = tk
    sess.last_yoked_token = ytk
    sess.last_truth = tf
    return true
end

function step_n!(sess::DemoSession, n::Int)::Int
    done = 0
    for _ in 1:n
        step_one!(sess) || break
        done += 1
    end
    return done
end

"セッション全体の完全状態ダイジェスト（3 カラム全状態・待ち行列・適用履歴・乱数源含む）。"
function session_digest(sess::DemoSession)::String
    io = IOBuffer()
    println(io, "v=", SCHEMA_VERSION, "|src=", sess.actual_source, "|seed=", sess.seed,
            "|brake=", sess.use_brake, "|noisy=", sess.noisy, "|t=", sess.t, "|seq=", sess.cue_seq)
    for box in (sess.intact, sess.mem_reset, sess.yoked)
        rt = box.rt
        st = rt.st
        p = st.pools
        println(io, rt.name, "|alive=", st.alive, "|as=", st.alive_steps, "|st_t=", st.t,
                "|E=", p.E_env, ",", p.E_body, ",", p.E_waste,
                "|h=", join(vec(st.h), ","), "|nema=", st.noise_ema, "|perr=", st.pred_err,
                "|ood=", st.ood_triggers, "|mc=", st.mem_cost_total,
                "|hits=", join(rt.hits, ","), "|fgs=", join(rt.forages, ","), "|idls=", join(rt.idles, ","),
                "|err=", rt.cons_err_max, "|neg=", rt.neg_pool_events,
                "|act_hist=", join(rt.act_hist, ","), "|E_hist=", join(rt.E_hist, ","),
                "|events=", join(rt.events, ";"))
    end
    for k in sort!(collect(keys(sess.pending_cues)))
        c = sess.pending_cues[k]
        println(io, "P:", k[1], ":", k[2], "=", c.regime, ",", c.margin, ",", c.ood_spike, ",", c.seq)
    end
    for k in sort!(collect(keys(sess.applied_cues)))
        c = sess.applied_cues[k]
        println(io, "A:", k[1], ":", k[2], "=", c.regime, ",", c.margin, ",", c.ood_spike, ",", c.seq)
    end
    for i in 1:length(sess.applied_frames)
        println(io, "F", i, ":", sess.applied_frames[i], "|Y:", sess.applied_yoked_frames[i],
                "|T:", sess.applied_truth[i].y_true, ",", sess.applied_truth[i].query_scale)
    end
    return bytes2hex(sha256(take!(io)))
end

function _col_json_pairs(box::ColumnBox)
    rt = box.rt
    st = rt.st
    p = st.pools
    # 履歴は UI 描画用に全点（最大 2305 点）を返す
    return (
        "name" => rt.name,
        "alive" => st.alive,
        "alive_steps" => st.alive_steps,
        "E_env" => p.E_env,
        "E_body" => p.E_body,
        "E_waste" => p.E_waste,
        "total_E" => p.E_env + p.E_body + p.E_waste,
        "cons_err_max" => rt.cons_err_max,
        "neg_pool_events" => rt.neg_pool_events,
        "h_fast" => Int64[st.h[1, 1], st.h[1, 2]],
        "h_mid" => Int64[st.h[2, 1], st.h[2, 2]],
        "h_slow" => Int64[st.h[3, 1], st.h[3, 2]],
        "hits" => copy(rt.hits),
        "forages" => copy(rt.forages),
        "idles" => copy(rt.idles),
        "queries" => copy(rt.queries),
        "total_hits" => sum(rt.hits),
        "total_forages" => sum(rt.forages),
        "total_idles" => sum(rt.idles),
        "ood_triggers" => st.ood_triggers,
        "mem_cost_total" => st.mem_cost_total,
        "last_act" => _act_label(rt.last_act),
        "last_hv" => rt.last_hv,
        "E_hist" => copy(rt.E_hist),
        "events" => copy(rt.events),
    )
end

"UI・HTTP API 用の安全な状態 JSON 文字列を生成（生 EDF・重み・128 次元ベクトル・ファイルパスは一切含めない）。"
function state_json(sess::DemoSession; include_hist::Bool=true)::String
    nb = next_block(sess.t)
    cur_blk = sess.t == 0 ? 0 : ((sess.t - 1) ÷ U.BLOCK_LEN) + 1
    blk_off = sess.t == 0 ? 0 : ((sess.t - 1) % U.BLOCK_LEN) + 1
    pend = String[]
    for k in sort!(collect(keys(sess.pending_cues)))
        c = sess.pending_cues[k]
        push!(pend, "B$(k[1]):$(U.SCALE_NAMES[k[2]])=R$(c.regime)/m$(c.margin)$(c.ood_spike ? "/OOD" : "")")
    end
    col_str(box) = begin
        ps = _col_json_pairs(box)
        if !include_hist
            ps = Tuple(p for p in ps if p.first != "E_hist")
        end
        U.json_obj(ps)
    end
    cons_max = max(sess.intact.rt.cons_err_max, sess.mem_reset.rt.cons_err_max, sess.yoked.rt.cons_err_max)
    neg_sum = sess.intact.rt.neg_pool_events + sess.mem_reset.rt.neg_pool_events + sess.yoked.rt.neg_pool_events

    io = IOBuffer()
    print(io, "{")
    print(io, "\"schema_version\":", U.json_val(SCHEMA_VERSION), ",")
    print(io, "\"phenomenal_claim\":", U.json_val(PHENOMENAL_CLAIM), ",")
    print(io, "\"license_isolation\":\"cc_by_nc_outside_repo\",")
    print(io, "\"requested_source\":", U.json_val(sess.requested_source), ",")
    print(io, "\"actual_source\":", U.json_val(sess.actual_source), ",")
    print(io, "\"seed\":", sess.seed, ",")
    print(io, "\"use_brake\":", sess.use_brake ? "true" : "false", ",")
    print(io, "\"unverified_ui_mode\":", sess.use_brake ? "true" : "false", ",")
    print(io, "\"noisy\":", sess.noisy ? "true" : "false", ",")
    print(io, "\"t\":", sess.t, ",")
    print(io, "\"t_max\":", U.T_MAX, ",")
    print(io, "\"block\":", cur_blk, ",")
    print(io, "\"block_offset\":", blk_off, ",")
    print(io, "\"next_human_block\":", nb, ",")
    print(io, "\"can_queue_human\":", nb <= U.N_BLOCKS ? "true" : "false", ",")
    print(io, "\"pending_cues\":", U.json_val(pend), ",")
    print(io, "\"applied_cue_count\":", length(sess.applied_cues), ",")
    print(io, "\"cons_err_max\":", cons_max, ",")
    print(io, "\"neg_pool_events\":", neg_sum, ",")
    print(io, "\"total_E_const\":", U.TOTAL_E, ",")
    print(io, "\"last_token\":", U.json_val(Int[Int(x) for x in sess.last_token]), ",")
    print(io, "\"known_ubm1b_eval_acc\":", U.json_val([sess.known_eval_acc[1], sess.known_eval_acc[2]]), ",")
    print(io, "\"known_ubm1b_s002_acc\":", U.json_val([sess.known_s002_acc[1], sess.known_s002_acc[2]]), ",")
    print(io, "\"columns\":{")
    print(io, "\"intact\":", col_str(sess.intact), ",")
    print(io, "\"mem_reset\":", col_str(sess.mem_reset), ",")
    print(io, "\"yoked\":", col_str(sess.yoked))
    print(io, "}}")
    return String(take!(io))
end

end # module
