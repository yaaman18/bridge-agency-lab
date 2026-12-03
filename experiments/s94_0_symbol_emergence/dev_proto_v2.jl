# S94-0 Dev Prototype v2 (DEV-S94-v2) — Test seed 949001 ONLY (eval seeds untouched)
# Frozen dev prediction: experiments/s94_0_symbol_emergence/dev_pred_v2.md
# SHA-256: abc3eea9d2fd9dc34cca9c3ae4b8db210318ca0f9f3ca273588025e18a042cd9

include(joinpath(@__DIR__, "dev_proto.jl"))

function init_lm_rand!(p::TrmS94.Params{Float32}, r)
    A = zeros(Float64, size(p.lm))
    TrmS94.fill_rm!(A, TrmS94.tnorm(r, length(p.lm), 1.0 / sqrt(TrmS94.H)))
    p.lm .= Float32.(A)
end

function listener_sample_draw(ag::NeuralAgent, m::Int)::NTuple{9,UInt8}
    lp = ensure_logP!(ag); mi = m + 1
    return ntuple(cell -> begin
        p1 = exp(lp[1, cell, mi]); p2 = exp(lp[2, cell, mi]); p3 = exp(lp[3, cell, mi]); p4 = exp(lp[4, cell, mi])
        r = ag.rng() * (p1 + p2 + p3 + p4)
        r <= p1 ? UInt8(0) : r <= p1 + p2 ? UInt8(1) : r <= p1 + p2 + p3 ? UInt8(2) : UInt8(3)
    end, 9)
end

function run_supervised_ceiling(cfg::TrmS94.Cfg, name::String; steps::Int = 500, lr::Float32 = 3f-3)
    t0 = time()
    ag = make_neural_agent(cfg, derive_u32("S94_0_SUP_INIT", 949001), derive_u32("S94_0_SUP_RNG", 949001);
                           lr = lr, batch_sz = 16)
    r = mrng("S94_0_SUP_DATA", 949001)
    for st in 1:steps
        for b in 1:16
            i = Z_TR_IDX[floor(Int, r() * 48) + 1]
            z = ALL_Z[i]; sc = ALL_SCENES[i]
            ag.tok_b[1, b] = UInt8(z[1]); ag.tok_b[2, b] = UInt8(z[2]); ag.tok_b[3, b] = UInt8(z[3])
            for c in 1:9; ag.tgt_b[c, b] = sc[c]; end
        end
        TrmS94.grad!(ag.g, ag.p, ag.wb, ag.cfg, ag.tok_b, ag.tgt_b)
        TrmS94.adamw_step!(ag.p, ag.g, ag.adam; lr = ag.lr)
    end
    ag.dirty = true
    # Evaluate exact/pix/ll on Z_TR_IDX and Z_HO_IDX with fixed compositional m=(s,t1,t2)
    function ev(idxs)
        ex = 0; px = 0; ll = 0.0
        for i in idxs
            z = ALL_Z[i]; sc = ALL_SCENES[i]
            m = (z[1] << 4) | (z[2] << 2) | z[3]
            y = listener_draw(ag, m)
            ex += (y == sc ? 1 : 0)
            for c in 1:9; px += (y[c] == sc[c] ? 1 : 0); end
            ll += listener_logp_scene(ag, m, sc)
        end
        return (exact = ex / length(idxs), pix = px / (9 * length(idxs)), ll = ll / length(idxs))
    end
    tr = ev(Z_TR_IDX); ho = ev(Z_HO_IDX)
    @printf("  SUP %-18s (%4.1fs) | TR: ex=%.3f px=%.3f ll=%6.2f | HO: ex=%.3f px=%.3f ll=%6.2f\n",
            name, time() - t0, tr.exact, tr.pix, tr.ll, ho.exact, ho.pix, ho.ll)
    flush(stdout)
end

function run_pair_v2(kind::Symbol, seed::Int; T::Int = 2400, β::Float64 = 2.0, ε::Float64 = 0.05,
                     lr::Float32 = 3f-3, ring_cap::Int = 256, batch_sz::Int = 16, upd_every::Int = 4,
                     block_turn::Int = 1, lm_rand::Bool = false, y_sample::Bool = false,
                     bg_collapse::Bool = false, spk_upd::Bool = true)
    t0 = time()
    cfg = kind === :TRM ? TrmS94.CFG_TRM : TrmS94.CFG_1X1
    ia = derive_u32("S94_0_INIT_A", seed); ib = derive_u32("S94_0_INIT_B", seed)
    ra = derive_u32("S94_0_RNG_A", seed); rb = derive_u32("S94_0_RNG_B", seed)
    A = make_neural_agent(cfg, ia, ra; lr = lr, ring_cap = ring_cap, batch_sz = batch_sz, upd_every = upd_every, bg_collapse = bg_collapse)
    B = make_neural_agent(cfg, ib, rb; lr = lr, ring_cap = ring_cap, batch_sz = batch_sz, upd_every = upd_every, bg_collapse = bg_collapse)
    if lm_rand && !bg_collapse
        init_lm_rand!(A.p, mrng("S94_0_LMR_A", seed))
        init_lm_rand!(B.p, mrng("S94_0_LMR_B", seed))
    end
    r_env = mrng("S94_0_ENV", seed)
    t0_tr = eval_both_dirs(A, B, Z_TR_IDX)
    for t in 1:T
        idx = Z_TR_IDX[floor(Int, r_env() * 48) + 1]
        X = ALL_SCENES[idx]
        turn_a = iseven((t - 1) ÷ block_turn)
        spk, lst = turn_a ? (A, B) : (B, A)
        m = emit_obverter(spk, X, β, ε; deterministic = false)
        Y = y_sample ? listener_sample_draw(lst, m) : listener_draw(lst, m)
        spk_upd && update_agent!(spk, m, Y)
        update_agent!(lst, m, X)
    end
    tr = eval_both_dirs(A, B, Z_TR_IDX)
    ho = eval_both_dirs(A, B, Z_HO_IDX)
    sh = eval_both_dirs(A, B, Z_TR_IDX; shuffle_m = true)
    iv = eval_intervention(B)
    ts = eval_topsim(A, Z_TR_IDX)
    return (A = A, B = B, t0_tr = t0_tr, tr = tr, ho = ho, sh = sh, iv = iv, ts = ts, dt = time() - t0)
end

function main_v2()
    t_all = time()
    println("=== DEV-S94-v2 Part A: Fixed Compositional Supervised Ceiling (48 -> 16 zero-shot) ===")
    run_supervised_ceiling(TrmS94.CFG_TRM, "TRM(1,3,1) 500st"; steps = 500)
    run_supervised_ceiling(TrmS94.CFG_1X1, "1X1(1,1,1) 500st"; steps = 500)
    run_supervised_ceiling(TrmS94.CFG_TRM, "TRM(1,3,1) 1000st"; steps = 1000)
    run_supervised_ceiling(TrmS94.CFG_1X1, "1X1(1,1,1) 1000st"; steps = 1000)

    println("\n=== DEV-S94-v2 Part B (threads=$(Threads.nthreads())): Seed 949001 Ablations (T=2400) ===")
    jobs = [
        ("1:TRM lm_rand only",       () -> run_pair_v2(:TRM, 949001; lm_rand = true)),
        ("2:TRM y_sample only",      () -> run_pair_v2(:TRM, 949001; y_sample = true)),
        ("3:TRM lm_rand+y_samp",     () -> run_pair_v2(:TRM, 949001; lm_rand = true, y_sample = true)),
        ("4:TRM +RING64",            () -> run_pair_v2(:TRM, 949001; lm_rand = true, y_sample = true, ring_cap = 64)),
        ("5:TRM +RING64+blk32+b4",   () -> run_pair_v2(:TRM, 949001; lm_rand = true, y_sample = true, ring_cap = 64, block_turn = 32, β = 4.0)),
        ("6:1X1 +RING64+blk32+b4",   () -> run_pair_v2(:ONE, 949001; lm_rand = true, y_sample = true, ring_cap = 64, block_turn = 32, β = 4.0)),
        ("7:TRM bg_col+y_s+R64+b4",  () -> run_pair_v2(:TRM, 949001; bg_collapse = true, y_sample = true, ring_cap = 64, block_turn = 32, β = 4.0)),
        ("8:TRM lr5e-3+R64+blk32+b6",() -> run_pair_v2(:TRM, 949001; lm_rand = true, y_sample = true, ring_cap = 64, block_turn = 32, β = 6.0, lr = 5f-3)),
        ("9:TRM spk_upd=F+R64+b32",  () -> run_pair_v2(:TRM, 949001; lm_rand = true, spk_upd = false, ring_cap = 64, block_turn = 32, β = 4.0)),
    ]
    lk = ReentrantLock()
    Threads.@threads for i in eachindex(jobs)
        r = jobs[i][2]()
        lock(lk) do
            fmt_res(jobs[i][1], r)
        end
    end
    @printf("\nTotal DEV-S94-v2 elapsed: %.1f s\n", time() - t_all)
end

main_v2()
