# S94-0 Dev Prototype v4 (DEV-S94-v4) — Test seed 949001 ONLY (eval seeds untouched)
# Frozen dev prediction: experiments/s94_0_symbol_emergence/dev_pred_v4.md
# SHA-256: 732432f7a66d6fb1835fb17b39ec6b6710281f89cbc44747631c7eca2876bcfc

include(joinpath(@__DIR__, "dev_proto.jl"))

function init_lm_rand!(p::TrmS94.Params{Float32}, r)
    A = zeros(Float64, size(p.lm))
    TrmS94.fill_rm!(A, TrmS94.tnorm(r, length(p.lm), 1.0 / sqrt(TrmS94.H)))
    p.lm .= Float32.(A)
end

# 4 asymmetric 3-cell row patterns (all 3 cells distinct -> trivial stabilizer under S_3)
const ROW_P = ((UInt8(1), UInt8(2), UInt8(0)),
               (UInt8(2), UInt8(3), UInt8(0)),
               (UInt8(3), UInt8(1), UInt8(0)),
               (UInt8(1), UInt8(2), UInt8(3)))

# 4 distinct permutations in S_3 (non-commutative: op1 o op3 != op3 o op1)
@inline function op_s3(r::NTuple{3,UInt8}, k::Int)::NTuple{3,UInt8}
    k == 0 ? (r[1], r[2], r[3]) :
    k == 1 ? (r[2], r[3], r[1]) :
    k == 2 ? (r[3], r[1], r[2]) :
             (r[2], r[1], r[3])
end

function render_c1(z1::Int, z2::Int, z3::Int)::NTuple{9,UInt8}
    r0 = ROW_P[z1 + 1]; r1 = ROW_P[z2 + 1]; r2 = ROW_P[z3 + 1]
    return (r0[1], r0[2], r0[3], r1[1], r1[2], r1[3], r2[1], r2[2], r2[3])
end

function render_c2(z1::Int, z2::Int, z3::Int; rev::Bool = false)::NTuple{9,UInt8}
    r0 = ROW_P[z1 + 1]
    if !rev
        r1 = op_s3(r0, z2)
        r2 = op_s3(r1, z3)
    else
        r1 = op_s3(r0, z3)
        r2 = op_s3(r1, z2)
    end
    return (r0[1], r0[2], r0[3], r1[1], r1[2], r1[3], r2[1], r2[2], r2[3])
end

const SC_C1 = [render_c1(z...) for z in ALL_Z]
const SC_C2 = [render_c2(z...) for z in ALL_Z]

function eval_pair_sc(spk, lst, scs::Vector{NTuple{9,UInt8}}, idxs::Vector{Int}; shuffle_m::Bool = false)
    n = length(idxs)
    ms = [emit_obverter(spk, scs[i], 1.0, 0.0; deterministic = true) for i in idxs]
    ms_use = shuffle_m ? [ms[mod(k, n) + 1] for k in 1:n] : ms
    exact = 0; pix = 0; ll = 0.0
    for (k, i) in enumerate(idxs)
        sc = scs[i]; y = listener_draw(lst, ms_use[k])
        exact += (y == sc ? 1 : 0)
        for c in 1:9; pix += (y[c] == sc[c] ? 1 : 0); end
        ll += listener_logp_scene(lst, ms_use[k], sc)
    end
    cnt = Dict{Int,Int}(); for m in ms; cnt[m] = get(cnt, m, 0) + 1; end
    Hm = sum(-(v/n)*log2(v/n) for v in values(cnt))
    return (exact = exact / n, pix = pix / (9n), ll = ll / n, uniq = length(cnt), Hm = Hm)
end

function eval_both_sc(A, B, scs, idxs; shuffle_m::Bool = false)
    r1 = eval_pair_sc(A, B, scs, idxs; shuffle_m = shuffle_m)
    r2 = eval_pair_sc(B, A, scs, idxs; shuffle_m = shuffle_m)
    return (exact = 0.5*(r1.exact+r2.exact), pix = 0.5*(r1.pix+r2.pix), ll = 0.5*(r1.ll+r2.ll), uniq = 0.5*(r1.uniq+r2.uniq), Hm = 0.5*(r1.Hm+r2.Hm))
end

function eval_iv_sc(lst, scs)
    s2z = Dict(scs[i] => ALL_Z[i] for i in 1:64)
    chg = 0; val = 0; one = 0; tot = 0
    for m in 0:63
        y0 = listener_draw(lst, m); z0 = get(s2z, y0, nothing); d0 = msg_digits(m)
        for pos in 1:3, nv in 0:3
            nv == d0[pos] && continue
            d1 = pos == 1 ? (nv, d0[2], d0[3]) : pos == 2 ? (d0[1], nv, d0[3]) : (d0[1], d0[2], nv)
            y1 = listener_draw(lst, (d1[1] << 4) | (d1[2] << 2) | d1[3])
            tot += 1; y1 != y0 && (chg += 1)
            z1 = get(s2z, y1, nothing)
            if z1 !== nothing
                val += 1
                if z0 !== nothing && ((z0[1]!=z1[1]) + (z0[2]!=z1[2]) + (z0[3]!=z1[3]) == 1)
                    one += 1
                end
            end
        end
    end
    return (changed = chg / tot, valid = val / tot, one_attr = one / tot)
end

function eval_topsim_sc(spk, scs, idxs)
    n = length(idxs)
    ms = [msg_digits(emit_obverter(spk, scs[i], 1.0, 0.0; deterministic = true)) for i in idxs]
    zs = [ALL_Z[i] for i in idxs]
    dm = Float64[]; dz = Float64[]
    for a in 1:n-1, b in a+1:n
        push!(dm, Float64((ms[a][1]!=ms[b][1]) + (ms[a][2]!=ms[b][2]) + (ms[a][3]!=ms[b][3])))
        push!(dz, Float64((zs[a][1]!=zs[b][1]) + (zs[a][2]!=zs[b][2]) + (zs[a][3]!=zs[b][3])))
    end
    (std(dm) == 0 || std(dz) == 0) && return 0.0
    return cor(dm, dz)
end

function run_sup_sc(name::String, cfg::TrmS94.Cfg, scs::Vector{NTuple{9,UInt8}}; steps::Int = 500, wd::Float32 = 1f-2)
    t0 = time()
    ag = make_neural_agent(cfg, derive_u32("S94_0_SUP4_INIT", 949001), derive_u32("S94_0_SUP4_RNG", 949001); lr = 3f-3, batch_sz = 16)
    r = mrng("S94_0_SUP4_DATA", 949001)
    for _ in 1:steps
        for b in 1:16
            i = Z_TR_IDX[floor(Int, r() * 48) + 1]
            z = ALL_Z[i]; sc = scs[i]
            ag.tok_b[1, b] = UInt8(z[1]); ag.tok_b[2, b] = UInt8(z[2]); ag.tok_b[3, b] = UInt8(z[3])
            for c in 1:9; ag.tgt_b[c, b] = sc[c]; end
        end
        TrmS94.grad!(ag.g, ag.p, ag.wb, ag.cfg, ag.tok_b, ag.tgt_b)
        TrmS94.adamw_step!(ag.p, ag.g, ag.adam; lr = ag.lr, wd = wd)
    end
    ag.dirty = true
    function ev(idxs)
        ex = 0; px = 0; ll = 0.0
        for i in idxs
            z = ALL_Z[i]; sc = scs[i]; m = (z[1] << 4) | (z[2] << 2) | z[3]
            y = listener_draw(ag, m)
            ex += (y == sc ? 1 : 0)
            for c in 1:9; px += (y[c] == sc[c] ? 1 : 0); end
            ll += listener_logp_scene(ag, m, sc)
        end
        return (ex = ex / length(idxs), px = px / (9 * length(idxs)), ll = ll / length(idxs))
    end
    tr = ev(Z_TR_IDX); ho = ev(Z_HO_IDX)
    return @sprintf("  SUP %-22s (%4.1fs) | TR: ex=%.3f px=%.3f ll=%6.2f | HO: ex=%.3f px=%.3f ll=%6.2f",
                    name, time() - t0, tr.ex, tr.px, tr.ll, ho.ex, ho.px, ho.ll)
end

function run_obv_sc(kind::Symbol, scs::Vector{NTuple{9,UInt8}}, seed::Int;
                    T::Int = 3000, n_gen::Int = 1, β::Float64 = 4.0, ε::Float64 = 0.05,
                    ring_cap::Int = 64, upd_every::Int = 4)
    t0 = time()
    function mk(tag, g)
        is = derive_u32(tag * "_I", seed, g); rs = derive_u32(tag * "_R", seed, g)
        if kind === :TRM
            ag = make_neural_agent(TrmS94.CFG_TRM, is, rs; lr = 3f-3, ring_cap = ring_cap, batch_sz = 16, upd_every = upd_every)
            init_lm_rand!(ag.p, mrng(tag * "_LM", seed, g)); return ag
        elseif kind === :ONE
            ag = make_neural_agent(TrmS94.CFG_1X1, is, rs; lr = 3f-3, ring_cap = ring_cap, batch_sz = 16, upd_every = upd_every)
            init_lm_rand!(ag.p, mrng(tag * "_LM", seed, g)); return ag
        else
            return make_tabl_agent(rs)
        end
    end
    A = mk("S94_0_A", 0); B = mk("S94_0_B", 0)
    r_env = mrng("S94_0_ENV4", seed)
    t0_tr = eval_both_sc(A, B, scs, Z_TR_IDX)
    gen_len = T ÷ n_gen
    for g in 1:n_gen
        if g > 1
            # Cultural transmission bottleneck (Iterated Learning, zero reward):
            # Previous learner B becomes teacher A; fresh child B initialized with independent seed
            A = B
            B = mk("S94_0_B", g)
        end
        # If n_gen > 1: first half teacher A -> child B (transmission bottleneck), second half alternating dialogue A <-> B
        t_trans = n_gen > 1 ? (gen_len ÷ 2) : 0
        for s in 1:gen_len
            idx = Z_TR_IDX[floor(Int, r_env() * 48) + 1]
            X = scs[idx]
            if s <= t_trans
                spk, lst = A, B
            else
                spk, lst = isodd(s) ? (A, B) : (B, A)
            end
            m = emit_obverter(spk, X, β, ε; deterministic = false)
            update_agent!(lst, m, X)
        end
    end
    tr = eval_both_sc(A, B, scs, Z_TR_IDX)
    ho = eval_both_sc(A, B, scs, Z_HO_IDX)
    sh = eval_both_sc(A, B, scs, Z_TR_IDX; shuffle_m = true)
    iv = eval_iv_sc(B, scs)
    ts = eval_topsim_sc(A, scs, Z_TR_IDX)
    return (t0_tr = t0_tr, tr = tr, ho = ho, sh = sh, iv = iv, ts = ts, dt = time() - t0)
end

function main_v4()
    t_all = time()
    @assert length(Set(SC_C1)) == 64 "C1 must be 64/64 injective"
    @assert length(Set(SC_C2)) == 64 "C2 must be 64/64 injective"
    nc_c2 = count(i -> SC_C2[i] != render_c2(ALL_Z[i]...; rev = true), 1:64)
    nc_row2 = count(i -> SC_C2[i][7:9] != render_c2(ALL_Z[i]...; rev = true)[7:9], 1:64)
    println("=== DEV-S94-v4 (threads=$(Threads.nthreads())) ===")
    println("  C1: 64/64 injective; C2 (S_3 2-stage): 64/64 injective, noncomm_total=$nc_c2/64, noncomm_row2=$nc_row2/64")

    println("\n--- Part A: Fixed Compositional Supervised Ceiling (500 steps, 48 -> 16 zero-shot) ---")
    sup_jobs = [
        () -> run_sup_sc("C1 TRM(1,3,1) wd=0.01", TrmS94.CFG_TRM, SC_C1; steps = 500, wd = 1f-2),
        () -> run_sup_sc("C1 1X1(1,1,1) wd=0.01", TrmS94.CFG_1X1, SC_C1; steps = 500, wd = 1f-2),
        () -> run_sup_sc("C2 TRM(1,3,1) wd=0.01", TrmS94.CFG_TRM, SC_C2; steps = 500, wd = 1f-2),
        () -> run_sup_sc("C2 1X1(1,1,1) wd=0.01", TrmS94.CFG_1X1, SC_C2; steps = 500, wd = 1f-2),
        () -> run_sup_sc("C2 TRM(1,3,1) wd=0.10", TrmS94.CFG_TRM, SC_C2; steps = 500, wd = 1f-1),
        () -> run_sup_sc("C2 1X1(1,1,1) wd=0.10", TrmS94.CFG_1X1, SC_C2; steps = 500, wd = 1f-1),
    ]
    sup_out = Vector{String}(undef, length(sup_jobs))
    Threads.@threads for i in eachindex(sup_jobs); sup_out[i] = sup_jobs[i](); end
    for s in sup_out; println(s); end; flush(stdout)

    println("\n--- Part B: Obverter Emergence (Fixed Pair vs Iterated Learning G=6, T=3000) ---")
    b_jobs = [
        ("C1 TABL fixed",    () -> run_obv_sc(:TABL, SC_C1, 949001; T=3000, n_gen=1)),
        ("C1 TRM  fixed",    () -> run_obv_sc(:TRM,  SC_C1, 949001; T=3000, n_gen=1)),
        ("C1 1X1  fixed",    () -> run_obv_sc(:ONE,  SC_C1, 949001; T=3000, n_gen=1)),
        ("C1 TRM  IL(G=6)",  () -> run_obv_sc(:TRM,  SC_C1, 949001; T=3000, n_gen=6)),
        ("C1 1X1  IL(G=6)",  () -> run_obv_sc(:ONE,  SC_C1, 949001; T=3000, n_gen=6)),
        ("C2 TABL fixed",    () -> run_obv_sc(:TABL, SC_C2, 949001; T=3000, n_gen=1)),
        ("C2 TRM  fixed",    () -> run_obv_sc(:TRM,  SC_C2, 949001; T=3000, n_gen=1)),
        ("C2 1X1  fixed",    () -> run_obv_sc(:ONE,  SC_C2, 949001; T=3000, n_gen=1)),
        ("C2 TRM  IL(G=6)",  () -> run_obv_sc(:TRM,  SC_C2, 949001; T=3000, n_gen=6)),
        ("C2 1X1  IL(G=6)",  () -> run_obv_sc(:ONE,  SC_C2, 949001; T=3000, n_gen=6)),
    ]
    lk = ReentrantLock()
    Threads.@threads for i in eachindex(b_jobs)
        r = b_jobs[i][2]()
        lock(lk) do
            fmt_res(b_jobs[i][1], r)
        end
    end
    @printf("\nTotal DEV-S94-v4 elapsed: %.1f s\n", time() - t_all)
end

main_v4()
