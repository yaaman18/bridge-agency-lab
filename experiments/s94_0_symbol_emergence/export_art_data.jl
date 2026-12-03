# Read-only Media-Art Exhibition Data Exporter (Test seeds 949001-949002 ONLY; eval seeds untouched)
# Extracts real internal continuous dynamics from TrmS94:
#   1. 4-stage recursive trajectory (L1 -> L2 -> L3 -> H) intermediate cell probability distributions & latent energy
#   2. Real cross-modal attention weights from 3 sound tokens -> 9 light cells (averaged over 4 heads, final layer)
#   3. Final Layer-2 continuous probability field P(c | m, cell) for both A (Obverter terrain) & B (listener)
# Outputs: experiments/s94_0_symbol_emergence/viewer/s94_art_data.js
# phenomenal_claim = :not_certified (fixed, read-only visualization export)

include(joinpath(@__DIR__, "dev_proto_v5.jl"))

# Capture real internal recursive dynamics (L1, L2, ..., Lc, H) and sound->light attention weights for all 64 messages
function extract_internal_dynamics(ag::NeuralAgent)
    w = ag.w64; p = ag.p; cfg = ag.cfg
    TrmS94.embed!(w, p, ALL_M_TOK)
    TrmS94.init_carry!(w, p)

    # Helper: project a (H, 12*64) hidden matrix through p.lm -> (64, 9, 4) probs and (64, 9) latent L2 energy
    function stage_snapshot(Z::Matrix{Float32})
        mul!(w.logits, p.lm, Z)
        probs = Vector{Vector{Vector{Float64}}}(undef, 64)
        norms = Vector{Vector{Float64}}(undef, 64)
        for m in 1:64
            base = 12 * (m - 1)
            ps = Vector{Vector{Float64}}(undef, 9)
            ns = Vector{Float64}(undef, 9)
            for cell in 1:9
                col = base + 3 + cell
                l1 = Float64(w.logits[1, col]); l2 = Float64(w.logits[2, col])
                l3 = Float64(w.logits[3, col]); l4 = Float64(w.logits[4, col])
                mx = max(max(l1, l2), max(l3, l4))
                e1 = exp(l1 - mx); e2 = exp(l2 - mx); e3 = exp(l3 - mx); e4 = exp(l4 - mx)
                s = e1 + e2 + e3 + e4
                ps[cell] = [round(e1/s, digits=3), round(e2/s, digits=3), round(e3/s, digits=3), round(e4/s, digits=3)]
                # Latent norm (energy) of cell hidden vector
                acc = 0.0
                for k in 1:TrmS94.H; v = Float64(Z[k, col]); acc += v * v; end
                ns[cell] = round(sqrt(acc / TrmS94.H), digits=3)
            end
            probs[m] = ps; norms[m] = ns
        end
        return (probs = probs, norms = norms)
    end

    stages = Any[]
    # Run L cycles capturing each intermediate zL
    for c in 1:cfg.Lc
        w.inj .= w.zH .+ w.emb
        TrmS94.llevel_ng!(w.zL, w, p, w.zL, w.inj)
        push!(stages, stage_snapshot(w.zL))
    end
    # Final H update
    TrmS94.llevel_ng!(w.zH, w, p, w.zH, w.zL)
    push!(stages, stage_snapshot(w.zH))

    # Extract sound (keys 1..3) -> light (queries 4..12) attention weights from final block_fwd! in w.ng.P
    # Note: in TrmS94.block_fwd!, Pm[j, i] is attention weight of query i attending to key j (sum over j = 1)
    attn = Vector{Vector{Vector{Float64}}}(undef, 64)
    for m in 1:64
        cells_a = Vector{Vector{Float64}}(undef, 9)
        for cell in 1:9
            q_pos = 3 + cell
            ws = zeros(Float64, 3)
            for h in 1:TrmS94.NH, k_pos in 1:3
                ws[k_pos] += Float64(w.ng.P[k_pos, q_pos, h, m]) / TrmS94.NH
            end
            # Normalize relative weight across the 3 sound positions (also keep total strength)
            tot = ws[1] + ws[2] + ws[3]
            cells_a[cell] = [round(ws[1], digits=3), round(ws[2], digits=3), round(ws[3], digits=3), round(tot, digits=3)]
        end
        attn[m] = cells_a
    end
    return (stages = stages, attn = attn)
end

function extract_tabl_dynamics(ag::TablAgent)
    lp = ensure_logP!(ag)
    probs = Vector{Vector{Vector{Float64}}}(undef, 64)
    norms = Vector{Vector{Float64}}(undef, 64)
    attn = Vector{Vector{Vector{Float64}}}(undef, 64)
    for m in 1:64
        ps = Vector{Vector{Float64}}(undef, 9)
        ns = fill(1.0, 9)
        ca = [[0.333, 0.333, 0.333, 1.0] for _ in 1:9]
        for cell in 1:9
            p = [exp(lp[c, cell, m]) for c in 1:4]; s = sum(p)
            ps[cell] = [round(p[c]/s, digits=3) for c in 1:4]
        end
        probs[m] = ps; norms[m] = ns; attn[m] = ca
    end
    return (stages = [(probs = probs, norms = norms)], attn = attn)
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
        for (i, v) in enumerate(x); i > 1 && print(io, ','); to_json(io, v); end
        print(io, ']')
    elseif x isa NamedTuple
        print(io, '{')
        for (i, k) in enumerate(keys(x)); i > 1 && print(io, ','); print(io, '"', String(k), "\":"); to_json(io, getfield(x, k)); end
        print(io, '}')
    else
        error("Unsupported JSON type: $(typeof(x))")
    end
end

function build_art_model(label::String, kind::Symbol, seed::Int; T::Int = 6000, bg_collapse::Bool = false)
    t0 = time()
    r = run_obv_v5(kind, SC_C1, seed; T = T, bg_collapse = bg_collapse)
    dynA = kind === :TABL ? extract_tabl_dynamics(r.A) : extract_internal_dynamics(r.A)
    dynB = kind === :TABL ? extract_tabl_dynamics(r.B) : extract_internal_dynamics(r.B)
    @printf("  art-exported %-22s (%.1fs) TR=%.3f HO=%.3f TopSim=%+.2f stages=%d\n",
            label, time() - t0, r.tr.exact, r.ho.exact, r.ts, length(dynB.stages))
    flush(stdout)
    return (
        label = label, kind = String(kind), seed = seed, T = T, bg_collapse = bg_collapse,
        metrics = (
            tr_ex = round(r.tr.exact, digits=4), ho_ex = round(r.ho.exact, digits=4),
            ho_px = round(r.ho.pix, digits=4), iv_1at = round(r.iv.one_attr, digits=4),
            topsim = round(r.ts, digits=4), uniq = round(r.tr.uniq, digits=2), hm = round(r.tr.Hm, digits=3),
        ),
        pA = dynA.stages[end].probs,
        stagesB = dynB.stages,
        attnB = dynB.attn,
        stagesA = dynA.stages,
        attnA = dynA.attn,
    )
end

function main_art_export()
    println("=== Exporting S94-0 Media-Art Internal Continuous Dynamics (Test seeds 949001-949002 ONLY) ===")
    jobs = [
        ("TRM_949001_BG_ESC", :TRM,  949001, 6000, true),
        ("TRM_949001",        :TRM,  949001, 4000, false),
        ("1X1_949001",        :ONE,  949001, 4000, false),
        ("TABL_949001",       :TABL, 949001, 4000, false),
    ]
    out = Vector{Any}(undef, length(jobs))
    Threads.@threads for i in eachindex(jobs)
        lbl, k, sd, T, bg = jobs[i]
        out[i] = build_art_model(lbl, k, sd; T = T, bg_collapse = bg)
    end
    vdir = joinpath(@__DIR__, "viewer")
    mkpath(vdir)
    js_path = joinpath(vdir, "s94_art_data.js")
    payload = (
        meta = (
            title = "AUE-1st S94-0 Synesthetic Resonance — Media Art Exhibition (Read-Only)",
            phenomenal_claim = "not_certified",
            read_only = true,
            eval_seeds_touched = false,
        ),
        scenes = [collect(Int.(sc)) for sc in SC_C1],
        z_coords = [collect(z) for z in ALL_Z],
        train_idx = [i - 1 for i in Z_TR_IDX],
        heldout_idx = [i - 1 for i in Z_HO_IDX],
        models = out,
    )
    open(js_path, "w") do io
        print(io, "window.S94_ART = ")
        to_json(io, payload)
        println(io, ";")
    end
    println("Wrote $js_path ($(round(filesize(js_path)/1024, digits=1)) KB)")
end

main_art_export()
