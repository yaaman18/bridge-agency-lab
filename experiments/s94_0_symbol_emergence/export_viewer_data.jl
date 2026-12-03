# Read-only viewer data exporter for S94-0 Dev Prototype (Test seeds 949001, 949002 ONLY; eval seeds untouched)
# Outputs: experiments/s94_0_symbol_emergence/viewer/s94_viewer_data.js
# phenomenal_claim = :not_certified (fixed, read-only visualization export)

include(joinpath(@__DIR__, "dev_proto_v5.jl"))

function round_f(x::Float64)
    return round(x, digits = 4)
end

function probs_matrix(ag)
    lp = ensure_logP!(ag)
    # Return [m=1..64][cell=1..9][c=1..4] probabilities rounded to 3 decimals for compact JS
    out = Vector{Vector{Vector{Float64}}}(undef, 64)
    for m in 1:64
        cells = Vector{Vector{Float64}}(undef, 9)
        for cell in 1:9
            p = [exp(lp[c, cell, m]) for c in 1:4]
            s = sum(p)
            cells[cell] = [round(p[c] / s, digits = 3) for c in 1:4]
        end
        out[m] = cells
    end
    return out
end

function run_with_checkpoints(label::String, kind::Symbol, seed::Int;
                              T::Int = 4000, ckpts::Vector{Int} = [0, 400, 1200, 2500, 4000],
                              bg_collapse::Bool = false)
    t0 = time()
    function mk(tag)
        is = derive_u32(tag * "_I", seed); rs = derive_u32(tag * "_R", seed)
        if kind === :TRM
            ag = make_neural_agent(TrmS94.CFG_TRM, is, rs; lr = 3f-3, ring_cap = 64, batch_sz = 16, upd_every = 4, bg_collapse = bg_collapse)
            !bg_collapse && init_lm_rand!(ag.p, mrng(tag * "_LM", seed)); return ag
        elseif kind === :ONE
            ag = make_neural_agent(TrmS94.CFG_1X1, is, rs; lr = 3f-3, ring_cap = 64, batch_sz = 16, upd_every = 4, bg_collapse = bg_collapse)
            !bg_collapse && init_lm_rand!(ag.p, mrng(tag * "_LM", seed)); return ag
        else
            return make_tabl_agent(rs; bg_collapse = bg_collapse)
        end
    end
    A = mk("S94_0_A"); B = mk("S94_0_B")
    r_env = mrng("S94_0_ENV5", seed)
    ckpt_set = Set(ckpts)
    snaps = Any[]
    function capture(step::Int)
        tr = eval_both_sc(A, B, SC_C1, Z_TR_IDX)
        ho = eval_both_sc(A, B, SC_C1, Z_HO_IDX)
        sh = eval_both_sc(A, B, SC_C1, Z_TR_IDX; shuffle_m = true)
        iv = eval_iv_sc(B, SC_C1)
        ts = eval_topsim_sc(A, SC_C1, Z_TR_IDX)
        push!(snaps, (
            step = step,
            tr_ex = round_f(tr.exact), tr_px = round_f(tr.pix), tr_ll = round_f(tr.ll),
            uniq = round_f(tr.uniq), hm = round_f(tr.Hm),
            ho_ex = round_f(ho.exact), ho_px = round_f(ho.pix), ho_ll = round_f(ho.ll),
            sh_ex = round_f(sh.exact),
            iv_chg = round_f(iv.changed), iv_val = round_f(iv.valid), iv_1at = round_f(iv.one_attr),
            topsim = round_f(ts),
            pA = probs_matrix(A),
            pB = probs_matrix(B),
        ))
    end
    0 in ckpt_set && capture(0)
    for t in 1:T
        idx = Z_TR_IDX[floor(Int, r_env() * 48) + 1]
        X = SC_C1[idx]
        spk, lst = isodd(t) ? (A, B) : (B, A)
        m = emit_obverter(spk, X, 4.0, 0.05; deterministic = false)
        update_agent!(lst, m, X)
        t in ckpt_set && capture(t)
    end
    @printf("  exported %-24s (%.1fs) final TR=%.3f HO=%.3f TopSim=%+.2f\n",
            label, time() - t0, snaps[end].tr_ex, snaps[end].ho_ex, snaps[end].topsim)
    flush(stdout)
    return (label = label, kind = String(kind), seed = seed, bg_collapse = bg_collapse, snaps = snaps)
end

function to_json(io::IO, x)
    if x isa AbstractString
        print(io, '"', replace(replace(x, "\\" => "\\\\"), "\"" => "\\\""), '"')
    elseif x isa Bool
        print(io, x ? "true" : "false")
    elseif x isa Integer
        print(io, x)
    elseif x isa AbstractFloat
        if isfinite(x); print(io, x); else; print(io, "null"); end
    elseif x isa AbstractVector || x isa Tuple
        print(io, '[')
        for (i, v) in enumerate(x)
            i > 1 && print(io, ',')
            to_json(io, v)
        end
        print(io, ']')
    elseif x isa NamedTuple
        print(io, '{')
        ks = keys(x)
        for (i, k) in enumerate(ks)
            i > 1 && print(io, ',')
            print(io, '"', String(k), "\":")
            to_json(io, getfield(x, k))
        end
        print(io, '}')
    else
        error("Unsupported JSON type: $(typeof(x))")
    end
end

function main_export()
    println("=== Exporting S94-0 Viewer Data (Test seeds 949001-949002 ONLY, read-only) ===")
    jobs = [
        ("TRM_949001",        :TRM,  949001, false, 4000),
        ("TRM_949001_BG_ESC", :TRM,  949001, true,  6000),
        ("TRM_949002",        :TRM,  949002, false, 4000),
        ("1X1_949001",        :ONE,  949001, false, 4000),
        ("TABL_949001",       :TABL, 949001, false, 4000),
    ]
    out_models = Vector{Any}(undef, length(jobs))
    Threads.@threads for i in eachindex(jobs)
        lbl, k, sd, bg, T = jobs[i]
        ck = T == 6000 ? [0, 500, 1500, 3000, 6000] : [0, 400, 1200, 2500, 4000]
        out_models[i] = run_with_checkpoints(lbl, k, sd; T = T, ckpts = ck, bg_collapse = bg)
    end
    vdir = joinpath(@__DIR__, "viewer")
    mkpath(vdir)
    js_path = joinpath(vdir, "s94_viewer_data.js")
    payload = (
        meta = (
            title = "AUE-1st S94-0 Synesthetic Symbol-Emergence Studio (Dev Test Seeds 949001-949002)",
            space = "C1 (3x3 3-band compositional scenes, 64/64 injective, 48 train / 16 held-out)",
            phenomenal_claim = "not_certified",
            read_only = true,
            eval_seeds_touched = false,
        ),
        scenes = [collect(Int.(sc)) for sc in SC_C1],
        z_coords = [collect(z) for z in ALL_Z],
        train_idx = [i - 1 for i in Z_TR_IDX],
        heldout_idx = [i - 1 for i in Z_HO_IDX],
        models = out_models,
    )
    open(js_path, "w") do io
        print(io, "window.S94_DATA = ")
        to_json(io, payload)
        println(io, ";")
    end
    sz = filesize(js_path)
    println("Wrote $js_path ($(round(sz / 1024, digits=1)) KB)")
end

main_export()
