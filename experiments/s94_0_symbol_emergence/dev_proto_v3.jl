# S94-0 Dev Prototype v3 (DEV-S94-v3) — Test seeds 949001, 949002 ONLY (eval seeds untouched)
# Frozen dev prediction: experiments/s94_0_symbol_emergence/dev_pred_v3.md
# SHA-256: a79f93a41c45962b93b06c9da8838888b487707b670800292022b018a1a51f1d

include(joinpath(@__DIR__, "dev_proto.jl"))

function init_lm_rand!(p::TrmS94.Params{Float32}, r)
    A = zeros(Float64, size(p.lm))
    TrmS94.fill_rm!(A, TrmS94.tnorm(r, length(p.lm), 1.0 / sqrt(TrmS94.H)))
    p.lm .= Float32.(A)
end

# ----------------------------------------------------------------
# Part A2: 144-scene full-group non-commutative space (4 shapes x 4 rots x 3 row-shifts x 3 col-shifts)
# Guaranteed 144/144 injective by GS-1 (4 disjoint orbits of size 36)
# ----------------------------------------------------------------
function render_scene144(s::Int, t1::Int, dr::Int, dc::Int)::NTuple{9,UInt8}
    grid = zeros(UInt8, 9)
    coords = BASE_SHAPES[s + 1]
    for col in 1:3
        r, c = coords[col]
        r, c = apply_rot(r, c, t1)
        r, c = apply_shift(r, c, dr, dc)
        grid[r * 3 + c + 1] = UInt8(col)
    end
    return NTuple{9,UInt8}(grid)
end
const ALL_Z256 = [(s, t1, dr, dc) for s in 0:3 for t1 in 0:3 for dr in 0:2 for dc in 0:2]
const ALL_SC256 = [render_scene144(z...) for z in ALL_Z256]
const Z256_TR = [i for (i, z) in enumerate(ALL_Z256) if mod(z[1] + z[2] + z[3] + z[4], 4) != 3]
const Z256_HO = [i for (i, z) in enumerate(ALL_Z256) if mod(z[1] + z[2] + z[3] + z[4], 4) == 3]

# Lightweight flexible S/V TRM for Part A supervised ceiling (S=12 V=13 or S=13 V=13)
module TrmFlex
using LinearAlgebra
const C = 4; const H = 32; const NH = 4; const HD = 8; const IM = 64; const NL = 2
const RMS_EPS = 1e-5; const ROPE_BASE = 10000.0
struct Cfg; Hc::Int; Lc::Int; hmax::Int; S::Int; V::Int; nmsg::Int; end

mutable struct Params{T}
    emb::Matrix{T}; wqkv::Vector{Matrix{T}}; wo::Vector{Matrix{T}}; wgu::Vector{Matrix{T}}; wd::Vector{Matrix{T}}
    lm::Matrix{T}; hinit::Vector{T}; linit::Vector{T}
end
Params{T}(V::Int) where {T} = Params{T}(zeros(T, H, V), [zeros(T, 3H, H) for _ in 1:NL], [zeros(T, H, H) for _ in 1:NL],
                                        [zeros(T, 2IM, H) for _ in 1:NL], [zeros(T, H, IM) for _ in 1:NL], zeros(T, C, H), zeros(T, H), zeros(T, H))
plist(p::Params) = Any[p.emb, p.wqkv[1], p.wo[1], p.wgu[1], p.wd[1], p.wqkv[2], p.wo[2], p.wgu[2], p.wd[2], p.lm, p.hinit, p.linit]
zero_params!(p::Params) = (for a in plist(p); fill!(a, 0); end; p)

function tnorm(r, n, σ)
    out = Vector{Float64}(undef, n); i = 0
    while i < n
        u1 = r(); u2 = r(); z = sqrt(-2.0 * log(u1)) * cos(2.0 * pi * u2)
        abs(z) <= 2.0 || continue; i += 1; out[i] = σ * z
    end
    return out
end
function fill_rm!(W, vals)
    no, ni = size(W); for o in 1:no, i in 1:ni; W[o, i] = vals[(o - 1) * ni + i]; end; W
end
function init_params!(p::Params{Float32}, V::Int, r)
    zero_params!(p)
    E = zeros(Float64, V, H); fill_rm!(E, tnorm(r, V * H, 1 / sqrt(H))); p.emb .= Float32.(permutedims(E))
    for l in 1:NL
        for (W, din) in ((p.wqkv[l], H), (p.wo[l], H), (p.wgu[l], H), (p.wd[l], IM))
            A = zeros(Float64, size(W)); fill_rm!(A, tnorm(r, length(W), 1 / sqrt(din))); W .= Float32.(A)
        end
    end
    p.hinit .= Float32.(tnorm(r, H, 0.02)); p.linit .= Float32.(tnorm(r, H, 0.02))
    return p
end

function rope_tables(S::Int)
    inv_freq = [1.0f0 / Float32(ROPE_BASE)^(Float32(2k) / Float32(HD)) for k in 0:(HD ÷ 2 - 1)]
    cs = Matrix{Float32}(undef, S, HD); sn = Matrix{Float32}(undef, S, HD)
    for t in 0:S-1, k in 1:HD÷2
        ang = Float32(t) * inv_freq[k]; c = cos(ang); s = sin(ang)
        cs[t+1, k] = c; cs[t+1, k+HD÷2] = c; sn[t+1, k] = s; sn[t+1, k+HD÷2] = s
    end
    return cs, sn
end

mutable struct BlockBuf{T}
    x::Matrix{T}; qkv::Matrix{T}; q::Array{T,4}; k::Array{T,4}; v::Array{T,4}; P::Array{T,4}; O::Array{T,4}
    o::Matrix{T}; t::Matrix{T}; r1::Vector{T}; h1::Matrix{T}; gu::Matrix{T}; a::Matrix{T}; m::Matrix{T}; r2::Vector{T}; out::Matrix{T}
end
function BlockBuf{T}(S::Int, B::Int) where {T}
    N = S * B
    BlockBuf{T}(zeros(T, H, N), zeros(T, 3H, N), zeros(T, S, HD, NH, B), zeros(T, S, HD, NH, B), zeros(T, S, HD, NH, B),
                zeros(T, S, S, NH, B), zeros(T, S, HD, NH, B), zeros(T, H, N), zeros(T, H, N), zeros(T, N), zeros(T, H, N),
                zeros(T, 2IM, N), zeros(T, IM, N), zeros(T, H, N), zeros(T, N), zeros(T, H, N))
end

mutable struct Work{T}
    S::Int; B::Int; cs::Matrix{T}; sn::Matrix{T}
    gr::Vector{Vector{BlockBuf{T}}}
    emb::Matrix{T}; zH::Matrix{T}; zL::Matrix{T}; zH0::Matrix{T}; zL0::Matrix{T}; inj::Matrix{T}
    d1::Matrix{T}; d2::Matrix{T}; dh1::Matrix{T}; dgu::Matrix{T}; da::Matrix{T}; dov::Matrix{T}
    dO::Array{T,4}; dQ::Array{T,4}; dK::Array{T,4}; dV::Array{T,4}; dP::Matrix{T}; dqkv::Matrix{T}
    dzH::Matrix{T}; dzH0::Matrix{T}; dzL::Matrix{T}; dh0::Matrix{T}; demb::Matrix{T}; tmp::Matrix{T}
    gguT::Vector{Matrix{T}}; logits::Matrix{T}
end
function Work{T}(S::Int, B::Int, ncalls::Int) where {T}
    N = S * B; z() = zeros(T, H, N); z4() = zeros(T, S, HD, NH, B)
    cs, sn = rope_tables(S)
    gr = [[BlockBuf{T}(S, B) for _ in 1:NL] for _ in 1:ncalls]
    Work{T}(S, B, T.(cs), T.(sn), gr, z(), z(), z(), z(), z(), z(),
            z(), z(), z(), zeros(T, 2IM, N), zeros(T, IM, N), z(),
            z4(), z4(), z4(), z4(), zeros(T, S, S), zeros(T, 3H, N),
            z(), z(), z(), z(), z(), z(), [zeros(T, H, 2IM) for _ in 1:NL], zeros(T, C, N))
end

@inline fexp(x::Float32) = exp(clamp(x, -87.0f0, 88.0f0))
function rmsnorm!(y, r, a, b)
    T = eltype(y); fh = T(H); e = T(RMS_EPS)
    @inbounds for n in axes(y, 2)
        ss = zero(T)
        for k in 1:H; v = a[k, n] + b[k, n]; y[k, n] = v; ss += v * v; end
        rn = one(T) / sqrt(ss / fh + e); r[n] = rn
        for k in 1:H; y[k, n] *= rn; end
    end
end

function block_fwd!(w::BlockBuf{T}, p::Params{T}, l::Int, cs, sn, S::Int) where {T}
    B = size(w.q, 4); half = HD ÷ 2
    mul!(w.qkv, p.wqkv[l], w.x)
    q4 = reshape(w.qkv, HD, 3NH, S, B)
    @inbounds for b in 1:B, h in 1:NH, d in 1:HD
        dd = d <= half ? d + half : d - half; sg = d <= half ? -one(T) : one(T)
        for s in 1:S
            c = cs[s, d]; sv = sn[s, d]
            w.q[s, d, h, b] = q4[d, h, s, b] * c + (sg * q4[dd, h, s, b]) * sv
            w.k[s, d, h, b] = q4[d, NH+h, s, b] * c + (sg * q4[dd, NH+h, s, b]) * sv
            w.v[s, d, h, b] = q4[d, 2NH+h, s, b]
        end
    end
    scale = one(T) / sqrt(T(HD))
    @inbounds for b in 1:B, h in 1:NH
        Pm = view(w.P, :, :, h, b)
        mul!(Pm, view(w.k, :, :, h, b), transpose(view(w.q, :, :, h, b)))
        for i in 1:S
            mx = typemin(T)
            for j in 1:S; x = Pm[j, i] * scale; Pm[j, i] = x; mx = x > mx ? x : mx; end
            for j in 1:S; Pm[j, i] = fexp(Pm[j, i] - mx); end
            z = zero(T); for j in 1:S; z += Pm[j, i]; end
            for j in 1:S; Pm[j, i] /= z; end
        end
        mul!(view(w.O, :, :, h, b), transpose(Pm), view(w.v, :, :, h, b))
    end
    o3 = reshape(w.o, HD, NH, S, B)
    @inbounds for b in 1:B, s in 1:S, h in 1:NH, d in 1:HD; o3[d, h, s, b] = w.O[s, d, h, b]; end
    mul!(w.t, p.wo[l], w.o); rmsnorm!(w.h1, w.r1, w.x, w.t)
    mul!(w.gu, p.wgu[l], w.h1)
    @inbounds for n in axes(w.a, 2), j in 1:IM
        g = w.gu[j, n]; w.a[j, n] = (g / (one(T) + fexp(-g))) * w.gu[IM+j, n]
    end
    mul!(w.m, p.wd[l], w.a); rmsnorm!(w.out, w.r2, w.h1, w.m)
end

function rms_bwd!(dx, y, r, dy)
    T = eltype(dx); fh = T(H)
    @inbounds for n in axes(dx, 2)
        c = zero(T); for k in 1:H; c += dy[k, n] * y[k, n]; end
        c /= fh; rn = r[n]
        for k in 1:H; dx[k, n] = rn * (dy[k, n] - y[k, n] * c); end
    end
end

function block_bwd!(dx, w::Work{T}, c::BlockBuf{T}, p::Params{T}, g::Params{T}, l::Int, dout) where {T}
    S = w.S; B = w.B; half = HD ÷ 2; o1 = one(T)
    rms_bwd!(w.d2, c.out, c.r2, dout)
    mul!(g.wd[l], w.d2, transpose(c.a), o1, o1)
    mul!(w.da, transpose(p.wd[l]), w.d2)
    @inbounds for n in axes(w.da, 2), j in 1:IM
        gg = c.gu[j, n]; uu = c.gu[IM+j, n]
        sg = o1 / (o1 + fexp(-gg)); sl = gg * sg; dav = w.da[j, n]
        w.dgu[j, n] = dav * uu * (sg * (o1 + gg * (o1 - sg)))
        w.dgu[IM+j, n] = dav * sl
    end
    mul!(w.gguT[l], c.h1, transpose(w.dgu), o1, o1)
    mul!(w.dh1, transpose(p.wgu[l]), w.dgu); w.dh1 .+= w.d2
    rms_bwd!(w.d1, c.h1, c.r1, w.dh1)
    mul!(g.wo[l], w.d1, transpose(c.o), o1, o1)
    mul!(w.dov, transpose(p.wo[l]), w.d1)
    o3 = reshape(w.dov, HD, NH, S, B)
    @inbounds for b in 1:B, h in 1:NH, d in 1:HD, s in 1:S; w.dO[s, d, h, b] = o3[d, h, s, b]; end
    scale = o1 / sqrt(T(HD))
    @inbounds for b in 1:B, h in 1:NH
        Pm = view(c.P, :, :, h, b); dOm = view(w.dO, :, :, h, b)
        mul!(view(w.dV, :, :, h, b), Pm, dOm)
        mul!(w.dP, view(c.v, :, :, h, b), transpose(dOm))
        for i in 1:S
            cc = zero(T); for j in 1:S; cc += Pm[j, i] * w.dP[j, i]; end
            for j in 1:S; w.dP[j, i] = Pm[j, i] * (w.dP[j, i] - cc); end
        end
        mul!(view(w.dQ, :, :, h, b), transpose(w.dP), view(c.k, :, :, h, b), scale, zero(T))
        mul!(view(w.dK, :, :, h, b), w.dP, view(c.q, :, :, h, b), scale, zero(T))
    end
    q4 = reshape(w.dqkv, HD, 3NH, S, B)
    @inbounds for b in 1:B, h in 1:NH, d in 1:HD, s in 1:S
        cv = w.cs[s, d]
        if d <= half
            s2 = w.sn[s, d+half]
            q4[d, h, s, b] = cv * w.dQ[s, d, h, b] + s2 * w.dQ[s, d+half, h, b]
            q4[d, NH+h, s, b] = cv * w.dK[s, d, h, b] + s2 * w.dK[s, d+half, h, b]
        else
            s2 = w.sn[s, d-half]
            q4[d, h, s, b] = cv * w.dQ[s, d, h, b] - s2 * w.dQ[s, d-half, h, b]
            q4[d, NH+h, s, b] = cv * w.dK[s, d, h, b] - s2 * w.dK[s, d-half, h, b]
        end
        q4[d, 2NH+h, s, b] = w.dV[s, d, h, b]
    end
    mul!(g.wqkv[l], w.dqkv, transpose(c.x), o1, o1)
    mul!(dx, transpose(p.wqkv[l]), w.dqkv); dx .+= w.d1
end

function fwd_only!(w::Work{Float32}, p::Params{Float32}, cfg::Cfg, tok::Matrix{UInt8})
    S = w.S; B = w.B; es = sqrt(Float32(H))
    @inbounds for b in 1:B, s in 1:S
        t = Int(tok[s, b]) + 1; n = s + S * (b - 1)
        for k in 1:H; w.emb[k, n] = es * p.emb[k, t]; w.zH[k, n] = p.hinit[k]; w.zL[k, n] = p.linit[k]; end
    end
    copyto!(w.zH0, w.zH); copyto!(w.zL0, w.zL)
    w.inj .= w.zH0 .+ w.emb
    zin = w.zL0
    for c in 1:cfg.Lc
        bf = w.gr[c]; bf[1].x .= zin .+ w.inj
        for l in 1:NL
            block_fwd!(bf[l], p, l, w.cs, w.sn, S)
            l < NL && copyto!(bf[l+1].x, bf[l].out)
        end
        zin = bf[NL].out
    end
    bf = w.gr[cfg.Lc+1]; bf[1].x .= w.zH0 .+ zin
    for l in 1:NL
        block_fwd!(bf[l], p, l, w.cs, w.sn, S)
        l < NL && copyto!(bf[l+1].x, bf[l].out)
    end
    copyto!(w.zL, zin); copyto!(w.zH, bf[NL].out)
    mul!(w.logits, p.lm, w.zH)
end

function grad!(g::Params{Float32}, p::Params{Float32}, w::Work{Float32}, cfg::Cfg, tok::Matrix{UInt8}, tgt::Matrix{UInt8})
    S = w.S; B = w.B
    zero_params!(g); for l in 1:NL; fill!(w.gguT[l], 0.0f0); end; fill!(w.demb, 0.0f0)
    fwd_only!(w, p, cfg, tok)
    fill!(w.dzH, 0.0f0); inv_cnt = 1.0f0 / Float32(9 * B)
    @inbounds for b in 1:B
        base = S * (b - 1)
        for cell in 1:9
            col = base + cfg.nmsg + cell; y = Int(tgt[cell, b]) + 1
            l1 = Float64(w.logits[1, col]); l2 = Float64(w.logits[2, col])
            l3 = Float64(w.logits[3, col]); l4 = Float64(w.logits[4, col])
            mx = max(max(l1, l2), max(l3, l4))
            e1 = exp(l1 - mx); e2 = exp(l2 - mx); e3 = exp(l3 - mx); e4 = exp(l4 - mx); z = e1 + e2 + e3 + e4
            ps = (e1/z, e2/z, e3/z, e4/z)
            for c in 1:4
                dc = Float32(ps[c] - (c == y ? 1.0 : 0.0)) * inv_cnt
                for k in 1:H; g.lm[c, k] += dc * w.zH[k, col]; w.dzH[k, col] += p.lm[c, k] * dc; end
            end
        end
    end
    block_bwd!(w.tmp, w, w.gr[cfg.Lc+1][2], p, g, 2, w.dzH)
    block_bwd!(w.dzL, w, w.gr[cfg.Lc+1][1], p, g, 1, w.tmp)
    copyto!(w.dzH0, w.dzL)
    for c in cfg.Lc:-1:1
        block_bwd!(w.tmp, w, w.gr[c][2], p, g, 2, w.dzL)
        block_bwd!(w.dh0, w, w.gr[c][1], p, g, 1, w.tmp)
        w.dzH0 .+= w.dh0; w.demb .+= w.dh0; copyto!(w.dzL, w.dh0)
    end
    for l in 1:NL; g.wgu[l] .+= transpose(w.gguT[l]); end
    es = sqrt(Float32(H))
    @inbounds for b in 1:B, s in 1:S
        t = Int(tok[s, b]) + 1; n = s + S * (b - 1)
        for k in 1:H; g.emb[k, t] += es * w.demb[k, n]; g.hinit[k] += w.dzH0[k, n]; g.linit[k] += w.dzL[k, n]; end
    end
end

mutable struct AdamW; m::Params{Float32}; v::Params{Float32}; step::Int; end
AdamW(V::Int) = AdamW(Params{Float32}(V), Params{Float32}(V), 0)
function step!(p::Params{Float32}, g::Params{Float32}, st::AdamW; lr::Float32=3f-3, wd::Float32=1f-2, clip::Float32=1f0)
    st.step += 1; gn2 = 0.0f0
    for ga in plist(g); @inbounds for x in ga; gn2 += x*x; end; end
    sc = sqrt(gn2) > clip ? clip / sqrt(gn2) : 1.0f0
    b1 = 0.9f0; b2 = 0.99f0; bc1 = 1f0 - b1^st.step; bc2 = 1f0 - b2^st.step
    for (pa, ga, ma, va) in zip(plist(p), plist(g), plist(st.m), plist(st.v))
        @inbounds for i in eachindex(pa)
            gi = ga[i] * sc
            m = b1*ma[i] + (1f0-b1)*gi; v = b2*va[i] + (1f0-b2)*gi*gi
            ma[i] = m; va[i] = v
            pa[i] = pa[i]*(1f0 - lr*wd) - lr*(m/bc1)/(sqrt(v/bc2) + 1f-8)
        end
    end
end
end # TrmFlex

function run_sup_flex(name::String, Lc::Int, use256::Bool, uniq_q::Bool; steps::Int=800, wd::Float32=1f-2)
    t0 = time()
    nmsg = use256 ? 4 : 3
    S = nmsg + 9; V = uniq_q ? 13 : 5
    cfg = TrmFlex.Cfg(1, Lc, 1, S, V, nmsg)
    p = TrmFlex.Params{Float32}(V); g = TrmFlex.Params{Float32}(V)
    TrmFlex.init_params!(p, V, mrng("S94_0_FLEX_INIT", 949001))
    st = TrmFlex.AdamW(V)
    B = 16; w = TrmFlex.Work{Float32}(S, B, Lc + 1)
    tok = zeros(UInt8, S, B); tgt = zeros(UInt8, 9, B)
    for b in 1:B, c in 1:9; tok[nmsg + c, b] = UInt8(uniq_q ? (3 + c) : 4); end
    tr_idx = use256 ? Z256_TR : Z_TR_IDX
    ho_idx = use256 ? Z256_HO : Z_HO_IDX
    zs = use256 ? ALL_Z256 : ALL_Z
    scs = use256 ? ALL_SC256 : ALL_SCENES
    r = mrng("S94_0_FLEX_DATA", 949001)
    for _ in 1:steps
        for b in 1:B
            i = tr_idx[floor(Int, r() * length(tr_idx)) + 1]
            z = zs[i]; sc = scs[i]
            for d in 1:nmsg; tok[d, b] = UInt8(z[d]); end
            for c in 1:9; tgt[c, b] = sc[c]; end
        end
        TrmFlex.grad!(g, p, w, cfg, tok, tgt)
        TrmFlex.step!(p, g, st; lr=3f-3, wd=wd)
    end
    function ev(idxs)
        n = length(idxs); we = TrmFlex.Work{Float32}(S, n, Lc + 1)
        te = zeros(UInt8, S, n)
        for (b, i) in enumerate(idxs)
            for d in 1:nmsg; te[d, b] = UInt8(zs[i][d]); end
            for c in 1:9; te[nmsg + c, b] = UInt8(uniq_q ? (3 + c) : 4); end
        end
        TrmFlex.fwd_only!(we, p, cfg, te)
        ex = 0; px = 0; ll = 0.0
        for (b, i) in enumerate(idxs)
            sc = scs[i]; base = S * (b - 1); ok = true
            for c in 1:9
                col = base + nmsg + c
                ls = (Float64(we.logits[1, col]), Float64(we.logits[2, col]), Float64(we.logits[3, col]), Float64(we.logits[4, col]))
                bv = 0; bl = ls[1]; for v in 1:3; if ls[v+1] > bl; bl = ls[v+1]; bv = v; end; end
                if bv == Int(sc[c]); px += 1; else; ok = false; end
                mx = maximum(ls); lse = mx + log(sum(exp.(ls .- mx)))
                ll += (ls[Int(sc[c]) + 1] - lse) / log(2.0)
            end
            ok && (ex += 1)
        end
        return (ex = ex / n, px = px / (9n), ll = ll / n)
    end
    tr = ev(tr_idx); ho = ev(ho_idx)
    return @sprintf("  %-28s (%4.1fs) | TR: ex=%.3f px=%.3f ll=%6.2f | HO: ex=%.3f px=%.3f ll=%6.2f",
                    name, time() - t0, tr.ex, tr.px, tr.ll, ho.ex, ho.px, ho.ll)
end

function run_pure_obverter(kind::Symbol, seed::Int; T::Int = 4000, β::Float64 = 4.0, ε::Float64 = 0.05,
                           lr::Float32 = 3f-3, ring_cap::Int = 64, batch_sz::Int = 16, upd_every::Int = 4,
                           block_turn::Int = 32, lm_rand::Bool = true, bg_collapse::Bool = false, yoked_stream = nothing)
    t0 = time()
    ia = derive_u32("S94_0_INIT_A", seed); ib = derive_u32("S94_0_INIT_B", seed)
    ra = derive_u32("S94_0_RNG_A", seed); rb = derive_u32("S94_0_RNG_B", seed)
    if kind === :TRM
        A = make_neural_agent(TrmS94.CFG_TRM, ia, ra; lr=lr, ring_cap=ring_cap, batch_sz=batch_sz, upd_every=upd_every, bg_collapse=bg_collapse)
        B = make_neural_agent(TrmS94.CFG_TRM, ib, rb; lr=lr, ring_cap=ring_cap, batch_sz=batch_sz, upd_every=upd_every, bg_collapse=bg_collapse)
        if lm_rand && !bg_collapse
            init_lm_rand!(A.p, mrng("S94_0_LMR_A", seed)); init_lm_rand!(B.p, mrng("S94_0_LMR_B", seed))
        end
    elseif kind === :ONE
        A = make_neural_agent(TrmS94.CFG_1X1, ia, ra; lr=lr, ring_cap=ring_cap, batch_sz=batch_sz, upd_every=upd_every, bg_collapse=bg_collapse)
        B = make_neural_agent(TrmS94.CFG_1X1, ib, rb; lr=lr, ring_cap=ring_cap, batch_sz=batch_sz, upd_every=upd_every, bg_collapse=bg_collapse)
        if lm_rand && !bg_collapse
            init_lm_rand!(A.p, mrng("S94_0_LMR_A", seed)); init_lm_rand!(B.p, mrng("S94_0_LMR_B", seed))
        end
    else
        A = make_tabl_agent(ra; bg_collapse=bg_collapse)
        B = make_tabl_agent(rb; bg_collapse=bg_collapse)
    end
    r_env = mrng("S94_0_ENV", seed)
    t0_tr = eval_both_dirs(A, B, Z_TR_IDX)
    rec_m = Vector{Int}(undef, T)
    for t in 1:T
        idx = Z_TR_IDX[floor(Int, r_env() * 48) + 1]
        X = ALL_SCENES[idx]
        turn_a = iseven((t - 1) ÷ block_turn)
        spk, lst = turn_a ? (A, B) : (B, A)
        m = emit_obverter(spk, X, β, ε; deterministic = false)
        rec_m[t] = m
        m_lst = yoked_stream === nothing ? m : yoked_stream[t]
        # Pure alternating Obverter: listener updates on (m_lst, X); roles alternate every block_turn
        update_agent!(lst, m_lst, X)
    end
    tr = eval_both_dirs(A, B, Z_TR_IDX)
    ho = eval_both_dirs(A, B, Z_HO_IDX)
    sh = eval_both_dirs(A, B, Z_TR_IDX; shuffle_m = true)
    iv = eval_intervention(B)
    ts = eval_topsim(A, Z_TR_IDX)
    return (A = A, B = B, t0_tr = t0_tr, tr = tr, ho = ho, sh = sh, iv = iv, ts = ts, m = rec_m, dt = time() - t0)
end

function main_v3()
    t_all = time()
    @assert length(Set(ALL_SC256)) == 144 "144-scene space must be injective!"
    println("=== DEV-S94-v3 (threads=$(Threads.nthreads())) ===")
    println("  144-scene full-group space verified: 144/144 injective, split=$(length(Z256_TR))/$(length(Z256_HO))")

    println("\n--- Part A: Supervised Zero-Shot Ceiling (parallel) ---")
    sup_jobs = [
        () -> run_sup_flex("64  TRM V=13 wd=0.01 800st", 3, false, true; steps=800, wd=1f-2),
        () -> run_sup_flex("64  TRM V=13 wd=0.10 800st", 3, false, true; steps=800, wd=1f-1),
        () -> run_sup_flex("64  1X1 V=13 wd=0.10 800st", 1, false, true; steps=800, wd=1f-1),
        () -> run_sup_flex("144 TRM V=5  wd=0.01 1000st", 3, true, false; steps=1000, wd=1f-2),
        () -> run_sup_flex("144 1X1 V=5  wd=0.01 1000st", 1, true, false; steps=1000, wd=1f-2),
        () -> run_sup_flex("144 TRM V=13 wd=0.01 1000st", 3, true, true; steps=1000, wd=1f-2),
        () -> run_sup_flex("144 1X1 V=13 wd=0.01 1000st", 1, true, true; steps=1000, wd=1f-2),
        () -> run_sup_flex("144 TRM V=13 wd=0.10 1000st", 3, true, true; steps=1000, wd=1f-1),
        () -> run_sup_flex("144 1X1 V=13 wd=0.10 1000st", 1, true, true; steps=1000, wd=1f-1),
    ]
    sup_out = Vector{String}(undef, length(sup_jobs))
    Threads.@threads for i in eachindex(sup_jobs)
        sup_out[i] = sup_jobs[i]()
    end
    for s in sup_out; println(s); end
    flush(stdout)

    println("\n--- Part B: Pure Alternating Obverter (spk_upd=false, T=4000, parallel) ---")
    b_jobs = [
        ("TABL pure 949001",         () -> run_pure_obverter(:TABL, 949001; T=4000)),
        ("TABL bg_col 949001",       () -> run_pure_obverter(:TABL, 949001; T=4000, bg_collapse=true)),
        ("TRM pure 949001",          () -> run_pure_obverter(:TRM,  949001; T=4000)),
        ("TRM pure 949002",          () -> run_pure_obverter(:TRM,  949002; T=4000)),
        ("1X1 pure 949001",          () -> run_pure_obverter(:ONE,  949001; T=4000)),
        ("TRM lm=0 sym 949001",      () -> run_pure_obverter(:TRM,  949001; T=4000, lm_rand=false)),
        ("TRM bg_collapse 949001",   () -> run_pure_obverter(:TRM,  949001; T=4000, bg_collapse=true)),
        ("TRM blk=1 949001",         () -> run_pure_obverter(:TRM,  949001; T=4000, block_turn=1)),
    ]
    b_res = Vector{Any}(undef, length(b_jobs))
    lk = ReentrantLock()
    Threads.@threads for i in eachindex(b_jobs)
        r = b_jobs[i][2]()
        b_res[i] = r
        lock(lk) do
            fmt_res(b_jobs[i][1], r)
        end
    end
    r1 = b_res[3]; r2 = b_res[4]
    cp_tr = 0.5 * (eval_pair(r1.A, r2.B, Z_TR_IDX).exact + eval_pair(r2.A, r1.B, Z_TR_IDX).exact)
    @printf("  Cross-pair TRM(949001x949002): TR exact=%.3f (ratio=%.2f)\n",
            cp_tr, r1.tr.exact > 0 ? cp_tr / r1.tr.exact : NaN)
    r_yok = run_pure_obverter(:TRM, 949001; T=4000, yoked_stream=r2.m)
    fmt_res("TRM Yoked(from 949002)", r_yok)
    @printf("\nTotal DEV-S94-v3 elapsed: %.1f s\n", time() - t_all)
end

main_v3()
