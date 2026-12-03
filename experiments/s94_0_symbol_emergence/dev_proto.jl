# S94-0 Dev Prototype v1 (DEV-S94-v1) — Test seeds 949001, 949002 ONLY (eval seeds 940001..940016 untouched)
# Frozen dev prediction: experiments/s94_0_symbol_emergence/dev_pred_v1.md
# SHA-256: aff22e8188e1b9690184240898fc608ce13c3928da9131257cc827c952b6025c

using SHA
using Printf
using LinearAlgebra
using Statistics

const S94D = @__DIR__
const LAB94 = normpath(joinpath(S94D, "..", ".."))
include(joinpath(LAB94, "core", "jsmath.jl"))
BLAS.set_num_threads(1)

function derive_u32(tag::AbstractString, parts...)::UInt32
    d = sha256(tag * ":" * join(string.(parts), ":"))
    return UInt32(d[1]) | (UInt32(d[2]) << 8) | (UInt32(d[3]) << 16) | (UInt32(d[4]) << 24)
end
mrng(tag, parts...) = Mulberry(Int64(derive_u32(tag, parts...)))

# ================================================================
# 1. Non-commutative 64-scene space on 3x3 torus (S94-2 / GS-1)
# ================================================================
const BASE_SHAPES = (
    ((0, 0), (0, 1), (1, 0)),
    ((0, 0), (0, 1), (1, 1)),
    ((0, 0), (0, 1), (1, 2)),
    ((0, 0), (0, 1), (2, 1)),
)
const SHIFTS = ((0, 0), (0, 1), (1, 0), (1, 1))

@inline rot90(r::Int, c::Int) = (c, 2 - r)
function apply_rot(r::Int, c::Int, k::Int)
    for _ in 1:k
        r, c = rot90(r, c)
    end
    return (r, c)
end
@inline apply_shift(r::Int, c::Int, dr::Int, dc::Int) = (mod(r + dr, 3), mod(c + dc, 3))

function render_scene(s::Int, t1::Int, t2::Int; reverse_order::Bool = false)::NTuple{9,UInt8}
    grid = zeros(UInt8, 9)
    dr, dc = SHIFTS[t2 + 1]
    coords = BASE_SHAPES[s + 1]
    for col in 1:3
        r, c = coords[col]
        if !reverse_order
            r, c = apply_rot(r, c, t1)
            r, c = apply_shift(r, c, dr, dc)
        else
            r, c = apply_shift(r, c, dr, dc)
            r, c = apply_rot(r, c, t1)
        end
        grid[r * 3 + c + 1] = UInt8(col)
    end
    return NTuple{9,UInt8}(grid)
end

const ALL_Z = [(s, t1, t2) for s in 0:3 for t1 in 0:3 for t2 in 0:3]
const ALL_SCENES = [render_scene(z[1], z[2], z[3]) for z in ALL_Z]
const Z_TR_IDX = [i for (i, z) in enumerate(ALL_Z) if mod(z[1] + z[2] + z[3], 4) != 3]
const Z_HO_IDX = [i for (i, z) in enumerate(ALL_Z) if mod(z[1] + z[2] + z[3], 4) == 3]

function verify_gs1()
    println("=== GS-1 Canonical Verification (Julia) ===")
    orbits = [Set{NTuple{9,UInt8}}() for _ in 1:4]
    for s in 0:3
        for t1 in 0:3, dr in 0:2, dc in 0:2
            grid = zeros(UInt8, 9)
            for col in 1:3
                r, c = BASE_SHAPES[s + 1][col]
                r, c = apply_rot(r, c, t1)
                r, c = apply_shift(r, c, dr, dc)
                grid[r * 3 + c + 1] = UInt8(col)
            end
            push!(orbits[s + 1], NTuple{9,UInt8}(grid))
        end
    end
    osizes = [length(o) for o in orbits]
    disjoint = length(union(orbits...)) == sum(osizes)
    inj64 = length(Set(ALL_SCENES))
    noncomm = count(i -> ALL_SCENES[i] != render_scene(ALL_Z[i][1], ALL_Z[i][2], ALL_Z[i][3]; reverse_order = true), 1:64)
    tr_ok = length(Z_TR_IDX) == 48 && length(Z_HO_IDX) == 16
    uni_ok = all(count(i -> ALL_Z[i][d] == v, Z_TR_IDX) == 12 && count(i -> ALL_Z[i][d] == v, Z_HO_IDX) == 4 for d in 1:3, v in 0:3)
    pair_ok = all(count(i -> ALL_Z[i][d1] == v1 && ALL_Z[i][d2] == v2, Z_TR_IDX) == 3 &&
                  count(i -> ALL_Z[i][d1] == v1 && ALL_Z[i][d2] == v2, Z_HO_IDX) == 1
                  for (d1, d2) in ((1, 2), (2, 3), (1, 3)), v1 in 0:3, v2 in 0:3)
    println("  orbit_sizes = $osizes (all 36: $(all(==(36), osizes))), pairwise_disjoint = $disjoint")
    println("  injective_64 = $inj64/64, noncomm_witnesses = $noncomm/64")
    println("  split = $(length(Z_TR_IDX))/$(length(Z_HO_IDX)), single_uniform = $uni_ok, pair_uniform = $pair_ok")
    @assert all(==(36), osizes) && disjoint && inj64 == 64 && noncomm == 36 && tr_ok && uni_ok && pair_ok
    println("  GS-1: PASS"); flush(stdout)
end

# ================================================================
# 2. TrmS94 (TrmC0 math: S=12, V=5, C=4, H=32, NH=4, HD=8, IM=64, NL=2)
# ================================================================
module TrmS94
using LinearAlgebra

const S = 12; const V = 5; const C = 4; const H = 32; const NH = 4; const HD = 8; const IM = 64; const NL = 2
const RMS_EPS = 1e-5
const ROPE_BASE = 10000.0

struct Cfg; Hc::Int; Lc::Int; hmax::Int; end
const CFG_TRM = Cfg(1, 3, 1)
const CFG_1X1 = Cfg(1, 1, 1)

mutable struct Params{T}
    emb::Matrix{T}; wqkv::Vector{Matrix{T}}; wo::Vector{Matrix{T}}; wgu::Vector{Matrix{T}}; wd::Vector{Matrix{T}}
    lm::Matrix{T}; hinit::Vector{T}; linit::Vector{T}
end
Params{T}() where {T} = Params{T}(zeros(T, H, V), [zeros(T, 3H, H) for _ in 1:NL], [zeros(T, H, H) for _ in 1:NL],
                                  [zeros(T, 2IM, H) for _ in 1:NL], [zeros(T, H, IM) for _ in 1:NL], zeros(T, C, H), zeros(T, H), zeros(T, H))
plist(p::Params) = Any[p.emb, p.wqkv[1], p.wo[1], p.wgu[1], p.wd[1], p.wqkv[2], p.wo[2], p.wgu[2], p.wd[2], p.lm, p.hinit, p.linit]
nparams(p::Params) = sum(length, plist(p))
zero_params!(p::Params) = (for a in plist(p); fill!(a, 0); end; p)

function tnorm(r, n, σ)
    out = Vector{Float64}(undef, n); i = 0
    while i < n
        u1 = r(); u2 = r()
        z = sqrt(-2.0 * log(u1)) * cos(2.0 * pi * u2)
        abs(z) <= 2.0 || continue
        i += 1; out[i] = σ * z
    end
    return out
end
function fill_rm!(W::AbstractMatrix, vals)
    no, ni = size(W)
    for o in 1:no, i in 1:ni; W[o, i] = vals[(o - 1) * ni + i]; end
    return W
end
function init_params!(p::Params{Float32}, r; bg_collapse::Bool = false)
    zero_params!(p)
    E = zeros(Float64, V, H); fill_rm!(E, tnorm(r, V * H, 1 / sqrt(H))); p.emb .= Float32.(permutedims(E))
    for l in 1:NL
        for (W, din) in ((p.wqkv[l], H), (p.wo[l], H), (p.wgu[l], H), (p.wd[l], IM))
            A = zeros(Float64, size(W)); fill_rm!(A, tnorm(r, length(W), 1 / sqrt(din))); W .= Float32.(A)
        end
    end
    p.hinit .= Float32.(tnorm(r, H, 0.02)); p.linit .= Float32.(tnorm(r, H, 0.02))
    if bg_collapse
        p.lm[1, :] .= 0.6f0
        p.lm[2:4, :] .= -0.2f0
    end
    return p
end

function rope_tables()
    inv_freq = [1.0f0 / Float32(ROPE_BASE)^(Float32(2k) / Float32(HD)) for k in 0:(HD ÷ 2 - 1)]
    cs = Matrix{Float32}(undef, S, HD); sn = Matrix{Float32}(undef, S, HD)
    for t in 0:S-1, k in 1:HD÷2
        ang = Float32(t) * inv_freq[k]; c = cos(ang); s = sin(ang)
        cs[t+1, k] = c; cs[t+1, k+HD÷2] = c; sn[t+1, k] = s; sn[t+1, k+HD÷2] = s
    end
    return cs, sn
end
const ROPE = rope_tables()

mutable struct BlockBuf{T}
    x::Matrix{T}; qkv::Matrix{T}; q::Array{T,4}; k::Array{T,4}; v::Array{T,4}; P::Array{T,4}; O::Array{T,4}
    o::Matrix{T}; t::Matrix{T}; r1::Vector{T}; h1::Matrix{T}; gu::Matrix{T}; a::Matrix{T}; m::Matrix{T}; r2::Vector{T}; out::Matrix{T}
end
function BlockBuf{T}(B) where {T}
    N = S * B
    return BlockBuf{T}(zeros(T, H, N), zeros(T, 3H, N), zeros(T, S, HD, NH, B), zeros(T, S, HD, NH, B), zeros(T, S, HD, NH, B),
                       zeros(T, S, S, NH, B), zeros(T, S, HD, NH, B), zeros(T, H, N), zeros(T, H, N), zeros(T, N), zeros(T, H, N),
                       zeros(T, 2IM, N), zeros(T, IM, N), zeros(T, H, N), zeros(T, N), zeros(T, H, N))
end

mutable struct Work{T}
    B::Int
    cs::Matrix{T}; sn::Matrix{T}
    ng::BlockBuf{T}
    gr::Vector{Vector{BlockBuf{T}}}
    emb::Matrix{T}; zH::Matrix{T}; zL::Matrix{T}; zH0::Matrix{T}; zL0::Matrix{T}; inj::Matrix{T}
    d1::Matrix{T}; d2::Matrix{T}; dh1::Matrix{T}; dgu::Matrix{T}; da::Matrix{T}; dov::Matrix{T}
    dO::Array{T,4}; dQ::Array{T,4}; dK::Array{T,4}; dV::Array{T,4}; dP::Matrix{T}; dqkv::Matrix{T}
    dzH::Matrix{T}; dzH0::Matrix{T}; dzL::Matrix{T}; dh0::Matrix{T}; demb::Matrix{T}; tmp::Matrix{T}
    gguT::Vector{Matrix{T}}
    logits::Matrix{T}
end
function Work{T}(B, ncalls) where {T}
    N = S * B; z() = zeros(T, H, N); z4() = zeros(T, S, HD, NH, B)
    gr = [[BlockBuf{T}(B) for _ in 1:NL] for _ in 1:ncalls]
    nb = ncalls > 0
    e2() = zeros(T, 0, 0); e4() = zeros(T, 0, 0, 0, 0)
    return Work{T}(B, T.(ROPE[1]), T.(ROPE[2]), BlockBuf{T}(B), gr, z(), z(), z(), z(), z(), z(),
                   nb ? z() : e2(), nb ? z() : e2(), nb ? z() : e2(), nb ? zeros(T, 2IM, N) : e2(), nb ? zeros(T, IM, N) : e2(), nb ? z() : e2(),
                   nb ? z4() : e4(), nb ? z4() : e4(), nb ? z4() : e4(), nb ? z4() : e4(), zeros(T, S, S), nb ? zeros(T, 3H, N) : e2(),
                   z(), z(), z(), z(), z(), z(), [zeros(T, nb ? H : 0, nb ? 2IM : 0) for _ in 1:NL], zeros(T, C, N))
end

@inline function fexp(x::Float32)
    x = clamp(x, -87.0f0, 88.0f0)
    k = round(x * 1.44269504088896341f0)
    r = (x - k * 0.693359375f0) - k * -2.12194440f-4
    z = r * r
    y = (((((1.9875691500f-4 * r + 1.3981999507f-3) * r + 8.3334519073f-3) * r + 4.1665795894f-2) * r +
          1.6666665459f-1) * r + 5.0000001201f-1) * z + r + 1.0f0
    return y * reinterpret(Float32, (unsafe_trunc(Int32, k) + Int32(127)) << 23)
end
@inline fexp(x::Float64) = exp(x)

function rmsnorm!(y, r, a, b)
    T = eltype(y); fh = T(H); e = T(RMS_EPS)
    @inbounds for n in axes(y, 2)
        ss = zero(T)
        for k in 1:H; v = a[k, n] + b[k, n]; y[k, n] = v; ss += v * v; end
        rn = one(T) / sqrt(ss / fh + e); r[n] = rn
        for k in 1:H; y[k, n] *= rn; end
    end
    return y
end

function block_fwd!(w::BlockBuf{T}, p::Params{T}, l::Int, cs, sn) where {T}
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
            @simd for j in 1:S; Pm[j, i] = fexp(Pm[j, i] - mx); end
            z = zero(T)
            @simd for j in 1:S; z += Pm[j, i]; end
            @simd for j in 1:S; Pm[j, i] = Pm[j, i] / z; end
        end
        mul!(view(w.O, :, :, h, b), transpose(Pm), view(w.v, :, :, h, b))
    end
    o3 = reshape(w.o, HD, NH, S, B)
    @inbounds for b in 1:B, s in 1:S, h in 1:NH, d in 1:HD; o3[d, h, s, b] = w.O[s, d, h, b]; end
    mul!(w.t, p.wo[l], w.o)
    rmsnorm!(w.h1, w.r1, w.x, w.t)
    mul!(w.gu, p.wgu[l], w.h1)
    @inbounds for n in axes(w.a, 2)
        @simd for j in 1:IM
            g = w.gu[j, n]
            w.a[j, n] = (g * (one(T) / (one(T) + fexp(-g)))) * w.gu[IM+j, n]
        end
    end
    mul!(w.m, p.wd[l], w.a)
    rmsnorm!(w.out, w.r2, w.h1, w.m)
    return w.out
end

function embed!(w::Work{T}, p::Params{T}, tok::AbstractMatrix{UInt8}) where {T}
    es = sqrt(T(H)); B = w.B
    @inbounds for b in 1:B, s in 1:S
        t = Int(tok[s, b]) + 1; n = s + S * (b - 1)
        for k in 1:H; w.emb[k, n] = es * p.emb[k, t]; end
    end
end

function init_carry!(w::Work{T}, p::Params{T}) where {T}
    @inbounds for n in axes(w.zH, 2), k in 1:H; w.zH[k, n] = p.hinit[k]; w.zL[k, n] = p.linit[k]; end
end

function llevel_ng!(dst, w::Work, p, zin, inj)
    b = w.ng
    b.x .= zin .+ inj
    for l in 1:NL
        block_fwd!(b, p, l, w.cs, w.sn)
        l < NL && copyto!(b.x, b.out)
    end
    copyto!(dst, b.out)
end

function forward_logp!(logP::Array{Float64,3}, w::Work{Float32}, p::Params{Float32}, cfg::Cfg, tok::AbstractMatrix{UInt8})
    embed!(w, p, tok); init_carry!(w, p)
    for _ in 1:cfg.hmax
        for _ in 1:cfg.Hc
            for _ in 1:cfg.Lc
                w.inj .= w.zH .+ w.emb
                llevel_ng!(w.zL, w, p, w.zL, w.inj)
            end
            llevel_ng!(w.zH, w, p, w.zH, w.zL)
        end
    end
    mul!(w.logits, p.lm, w.zH)
    B = w.B
    @inbounds for b in 1:B
        base = S * (b - 1)
        for cell in 1:9
            col = base + 3 + cell
            l1 = Float64(w.logits[1, col]); l2 = Float64(w.logits[2, col])
            l3 = Float64(w.logits[3, col]); l4 = Float64(w.logits[4, col])
            mx = max(max(l1, l2), max(l3, l4))
            lse = mx + log(exp(l1 - mx) + exp(l2 - mx) + exp(l3 - mx) + exp(l4 - mx))
            logP[1, cell, b] = l1 - lse
            logP[2, cell, b] = l2 - lse
            logP[3, cell, b] = l3 - lse
            logP[4, cell, b] = l4 - lse
        end
    end
    return logP
end

function forward_one_draw!(w1::Work{Float32}, p::Params{Float32}, cfg::Cfg, tok1::Matrix{UInt8})::NTuple{9,UInt8}
    embed!(w1, p, tok1); init_carry!(w1, p)
    for _ in 1:cfg.hmax
        for _ in 1:cfg.Hc
            for _ in 1:cfg.Lc
                w1.inj .= w1.zH .+ w1.emb
                llevel_ng!(w1.zL, w1, p, w1.zL, w1.inj)
            end
            llevel_ng!(w1.zH, w1, p, w1.zH, w1.zL)
        end
    end
    mul!(w1.logits, p.lm, w1.zH)
    return ntuple(cell -> begin
        col = 3 + cell
        best_v = 0
        best_l = w1.logits[1, col]
        for v in 1:3
            val = w1.logits[v + 1, col]
            if val > best_l
                best_l = val; best_v = v
            end
        end
        UInt8(best_v)
    end, 9)
end

function round_grad_fwd!(w::Work, p, cfg::Cfg)
    copyto!(w.zH0, w.zH); copyto!(w.zL0, w.zL)
    w.inj .= w.zH0 .+ w.emb
    zin = w.zL0
    for c in 1:cfg.Lc
        bf = w.gr[c]
        bf[1].x .= zin .+ w.inj
        for l in 1:NL
            block_fwd!(bf[l], p, l, w.cs, w.sn)
            l < NL && copyto!(bf[l+1].x, bf[l].out)
        end
        zin = bf[NL].out
    end
    bf = w.gr[cfg.Lc+1]
    bf[1].x .= w.zH0 .+ zin
    for l in 1:NL
        block_fwd!(bf[l], p, l, w.cs, w.sn)
        l < NL && copyto!(bf[l+1].x, bf[l].out)
    end
    copyto!(w.zL, zin); copyto!(w.zH, bf[NL].out)
end

function rms_bwd!(dx, y, r, dy)
    T = eltype(dx); fh = T(H)
    @inbounds for n in axes(dx, 2)
        c = zero(T)
        for k in 1:H; c += dy[k, n] * y[k, n]; end
        c /= fh; rn = r[n]
        for k in 1:H; dx[k, n] = rn * (dy[k, n] - y[k, n] * c); end
    end
    return dx
end

function block_bwd!(dx, w::Work{T}, c::BlockBuf{T}, p::Params{T}, g::Params{T}, l::Int, dout) where {T}
    B = w.B; half = HD ÷ 2; o1 = one(T)
    rms_bwd!(w.d2, c.out, c.r2, dout)
    mul!(g.wd[l], w.d2, transpose(c.a), o1, o1)
    mul!(w.da, transpose(p.wd[l]), w.d2)
    @inbounds for n in axes(w.da, 2)
        @simd for j in 1:IM
            gg = c.gu[j, n]; uu = c.gu[IM+j, n]
            sg = o1 / (o1 + fexp(-gg)); sl = gg * sg; dav = w.da[j, n]
            w.dgu[j, n] = dav * uu * (sg * (o1 + gg * (o1 - sg)))
            w.dgu[IM+j, n] = dav * sl
        end
    end
    mul!(w.gguT[l], c.h1, transpose(w.dgu), o1, o1)
    mul!(w.dh1, transpose(p.wgu[l]), w.dgu)
    w.dh1 .+= w.d2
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
            cc = zero(T)
            for j in 1:S; cc += Pm[j, i] * w.dP[j, i]; end
            for j in 1:S; w.dP[j, i] = Pm[j, i] * (w.dP[j, i] - cc); end
        end
        mul!(view(w.dQ, :, :, h, b), transpose(w.dP), view(c.k, :, :, h, b), scale, zero(T))
        mul!(view(w.dK, :, :, h, b), w.dP, view(c.q, :, :, h, b), scale, zero(T))
    end
    q4 = reshape(w.dqkv, HD, 3NH, S, B)
    @inbounds for b in 1:B, h in 1:NH, d in 1:HD
        for s in 1:S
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
    end
    mul!(g.wqkv[l], w.dqkv, transpose(c.x), o1, o1)
    mul!(dx, transpose(p.wqkv[l]), w.dqkv)
    dx .+= w.d1
    return dx
end

function call_bwd!(dres, w::Work, p, g, bf, dout)
    block_bwd!(w.tmp, w, bf[2], p, g, 2, dout)
    block_bwd!(dres, w, bf[1], p, g, 1, w.tmp)
end

function grad!(g::Params{T}, p::Params{T}, w::Work{T}, cfg::Cfg, tok::AbstractMatrix{UInt8}, tgt::AbstractMatrix{UInt8}) where {T}
    B = w.B
    zero_params!(g)
    for l in 1:NL; fill!(w.gguT[l], zero(T)); end
    fill!(w.demb, zero(T))
    embed!(w, p, tok); init_carry!(w, p)
    round_grad_fwd!(w, p, cfg)
    mul!(w.logits, p.lm, w.zH)
    fill!(w.dzH, zero(T))
    inv_cnt = one(T) / T(9 * B)
    loss = 0.0
    @inbounds for b in 1:B
        base = S * (b - 1)
        for cell in 1:9
            col = base + 3 + cell
            y = Int(tgt[cell, b]) + 1
            l1 = Float64(w.logits[1, col]); l2 = Float64(w.logits[2, col])
            l3 = Float64(w.logits[3, col]); l4 = Float64(w.logits[4, col])
            mx = max(max(l1, l2), max(l3, l4))
            e1 = exp(l1 - mx); e2 = exp(l2 - mx); e3 = exp(l3 - mx); e4 = exp(l4 - mx)
            z = e1 + e2 + e3 + e4
            ps = (e1 / z, e2 / z, e3 / z, e4 / z)
            loss -= log(ps[y])
            for c in 1:4
                dc = T((ps[c] - (c == y ? 1.0 : 0.0))) * inv_cnt
                for k in 1:H
                    g.lm[c, k] += dc * w.zH[k, col]
                    w.dzH[k, col] += p.lm[c, k] * dc
                end
            end
        end
    end
    call_bwd!(w.dzL, w, p, g, w.gr[cfg.Lc+1], w.dzH)
    copyto!(w.dzH0, w.dzL)
    for c in cfg.Lc:-1:1
        call_bwd!(w.dh0, w, p, g, w.gr[c], w.dzL)
        w.dzH0 .+= w.dh0; w.demb .+= w.dh0
        copyto!(w.dzL, w.dh0)
    end
    for l in 1:NL; g.wgu[l] .+= transpose(w.gguT[l]); end
    es = sqrt(T(H))
    @inbounds for b in 1:B, s in 1:S
        t = Int(tok[s, b]) + 1; n = s + S * (b - 1)
        for k in 1:H
            g.emb[k, t] += es * w.demb[k, n]
            g.hinit[k] += w.dzH0[k, n]
            g.linit[k] += w.dzL[k, n]
        end
    end
    return loss / (9 * B)
end

mutable struct AdamWState
    m::Params{Float32}; v::Params{Float32}; step::Int
end
AdamWState() = AdamWState(Params{Float32}(), Params{Float32}(), 0)

function adamw_step!(p::Params{Float32}, g::Params{Float32}, st::AdamWState; lr::Float32 = 3f-3, wd::Float32 = 1f-2, clip::Float32 = 1.0f0)
    st.step += 1
    gn2 = 0.0f0
    for ga in plist(g)
        @inbounds for x in ga; gn2 += x * x; end
    end
    gn = sqrt(gn2)
    sc = gn > clip ? clip / gn : 1.0f0
    b1 = 0.9f0; b2 = 0.99f0; eps = 1f-8
    bc1 = 1.0f0 - b1^st.step; bc2 = 1.0f0 - b2^st.step
    for (pa, ga, ma, va) in zip(plist(p), plist(g), plist(st.m), plist(st.v))
        @inbounds for i in eachindex(pa)
            gi = ga[i] * sc
            m = b1 * ma[i] + (1.0f0 - b1) * gi
            v = b2 * va[i] + (1.0f0 - b2) * gi * gi
            ma[i] = m; va[i] = v
            pa[i] = pa[i] * (1.0f0 - lr * wd) - lr * (m / bc1) / (sqrt(v / bc2) + eps)
        end
    end
end

function sgd_step!(p::Params{Float32}, g::Params{Float32}; lr::Float32 = 5f-2, clip::Float32 = 1.0f0)
    gn2 = 0.0f0
    for ga in plist(g)
        @inbounds for x in ga; gn2 += x * x; end
    end
    gn = sqrt(gn2)
    sc = gn > clip ? clip / gn : 1.0f0
    for (pa, ga) in zip(plist(p), plist(g))
        @inbounds for i in eachindex(pa); pa[i] -= lr * ga[i] * sc; end
    end
end

end # module TrmS94

function build_all_m_tok()
    tok = fill(UInt8(4), 12, 64)
    for m in 0:63
        tok[1, m + 1] = UInt8((m >> 4) & 3)
        tok[2, m + 1] = UInt8((m >> 2) & 3)
        tok[3, m + 1] = UInt8(m & 3)
    end
    return tok
end
const ALL_M_TOK = build_all_m_tok()
@inline msg_digits(m::Int) = ((m >> 4) & 3, (m >> 2) & 3, m & 3)

# ================================================================
# 3. Agents: Neural (TRM / 1X1) and TABL
# ================================================================
mutable struct NeuralAgent
    cfg::TrmS94.Cfg
    p::TrmS94.Params{Float32}
    g::TrmS94.Params{Float32}
    opt::Symbol
    lr::Float32
    adam::TrmS94.AdamWState
    w1::TrmS94.Work{Float32}
    w64::TrmS94.Work{Float32}
    wb::TrmS94.Work{Float32}
    tok1::Matrix{UInt8}
    logP::Array{Float64,3}
    dirty::Bool
    ring_cap::Int
    ring_len::Int
    ring_pos::Int
    obs_cnt::Int
    upd_every::Int
    ring_m::Vector{UInt8}
    ring_x::Matrix{UInt8}
    batch_sz::Int
    tok_b::Matrix{UInt8}
    tgt_b::Matrix{UInt8}
    rng::Mulberry
end

function make_neural_agent(cfg::TrmS94.Cfg, init_seed::UInt32, rng_seed::UInt32;
                           opt::Symbol = :adamw, lr::Float32 = 3f-3, ring_cap::Int = 256,
                           batch_sz::Int = 16, upd_every::Int = 4, bg_collapse::Bool = false)
    p = TrmS94.Params{Float32}()
    TrmS94.init_params!(p, Mulberry(Int64(init_seed)); bg_collapse = bg_collapse)
    w1 = TrmS94.Work{Float32}(1, 0)
    w64 = TrmS94.Work{Float32}(64, 0)
    wb = TrmS94.Work{Float32}(batch_sz, cfg.Lc + 1)
    tok1 = fill(UInt8(4), 12, 1)
    logP = zeros(Float64, 4, 9, 64)
    tok_b = fill(UInt8(4), 12, batch_sz)
    tgt_b = zeros(UInt8, 9, batch_sz)
    return NeuralAgent(cfg, p, TrmS94.Params{Float32}(), opt, lr, TrmS94.AdamWState(),
                       w1, w64, wb, tok1, logP, true,
                       ring_cap, 0, 0, 0, upd_every, zeros(UInt8, ring_cap), zeros(UInt8, 9, ring_cap),
                       batch_sz, tok_b, tgt_b, Mulberry(Int64(rng_seed)))
end

function ensure_logP!(ag::NeuralAgent)
    if ag.dirty
        TrmS94.forward_logp!(ag.logP, ag.w64, ag.p, ag.cfg, ALL_M_TOK)
        ag.dirty = false
    end
    return ag.logP
end

function listener_draw(ag::NeuralAgent, m::Int)::NTuple{9,UInt8}
    if !ag.dirty
        lp = ag.logP; mi = m + 1
        return ntuple(cell -> begin
            best_v = 0; best_lp = lp[1, cell, mi]
            for v in 1:3
                val = lp[v + 1, cell, mi]
                if val > best_lp; best_lp = val; best_v = v; end
            end
            UInt8(best_v)
        end, 9)
    end
    ag.tok1[1, 1] = UInt8((m >> 4) & 3)
    ag.tok1[2, 1] = UInt8((m >> 2) & 3)
    ag.tok1[3, 1] = UInt8(m & 3)
    return TrmS94.forward_one_draw!(ag.w1, ag.p, ag.cfg, ag.tok1)
end

function update_agent!(ag::NeuralAgent, m::Int, scene::NTuple{9,UInt8})
    ag.ring_pos = (ag.ring_pos % ag.ring_cap) + 1
    ag.ring_m[ag.ring_pos] = UInt8(m)
    @inbounds for i in 1:9; ag.ring_x[i, ag.ring_pos] = scene[i]; end
    if ag.ring_len < ag.ring_cap; ag.ring_len += 1; end
    ag.obs_cnt += 1
    (ag.obs_cnt % ag.upd_every == 0) || return
    B = ag.batch_sz
    @inbounds for b in 1:B
        idx = if b <= ag.upd_every && b <= ag.ring_len
            mod(ag.ring_pos - b, ag.ring_cap) + 1
        else
            floor(Int, ag.rng() * ag.ring_len) + 1
        end
        mi = Int(ag.ring_m[idx])
        ag.tok_b[1, b] = UInt8((mi >> 4) & 3)
        ag.tok_b[2, b] = UInt8((mi >> 2) & 3)
        ag.tok_b[3, b] = UInt8(mi & 3)
        for i in 1:9; ag.tgt_b[i, b] = ag.ring_x[i, idx]; end
    end
    TrmS94.grad!(ag.g, ag.p, ag.wb, ag.cfg, ag.tok_b, ag.tgt_b)
    if ag.opt === :adamw
        TrmS94.adamw_step!(ag.p, ag.g, ag.adam; lr = ag.lr)
    else
        TrmS94.sgd_step!(ag.p, ag.g; lr = ag.lr)
    end
    ag.dirty = true
end

mutable struct TablAgent
    counts::Array{Float64,3}
    decay::Float64
    logP::Array{Float64,3}
    dirty::Bool
    rng::Mulberry
end

function make_tabl_agent(rng_seed::UInt32; decay::Float64 = 0.995, bg_collapse::Bool = false)
    c = fill(0.25, 4, 9, 64)
    if bg_collapse
        c[1, :, :] .= 10.0
        c[2:4, :, :] .= 0.5
    end
    return TablAgent(c, decay, zeros(Float64, 4, 9, 64), true, Mulberry(Int64(rng_seed)))
end

function ensure_logP!(ag::TablAgent)
    if ag.dirty
        @inbounds for m in 1:64, cell in 1:9
            s = ag.counts[1, cell, m] + ag.counts[2, cell, m] + ag.counts[3, cell, m] + ag.counts[4, cell, m]
            for v in 1:4; ag.logP[v, cell, m] = log(ag.counts[v, cell, m] / s); end
        end
        ag.dirty = false
    end
    return ag.logP
end

function listener_draw(ag::TablAgent, m::Int)::NTuple{9,UInt8}
    lp = ensure_logP!(ag); mi = m + 1
    return ntuple(cell -> begin
        best_v = 0; best_lp = lp[1, cell, mi]
        for v in 1:3
            val = lp[v + 1, cell, mi]
            if val > best_lp; best_lp = val; best_v = v; end
        end
        UInt8(best_v)
    end, 9)
end

function update_agent!(ag::TablAgent, m::Int, scene::NTuple{9,UInt8})
    mi = m + 1; d = ag.decay
    @inbounds for cell in 1:9
        for v in 1:4; ag.counts[v, cell, mi] = d * ag.counts[v, cell, mi] + (1.0 - d) * 0.01; end
        ag.counts[Int(scene[cell]) + 1, cell, mi] += 1.0
    end
    ag.dirty = true
end

# ================================================================
# 4. Obverter emission & Evaluation
# ================================================================
function emit_obverter(ag, scene::NTuple{9,UInt8}, β::Float64, ε::Float64; deterministic::Bool = false)::Int
    lp = ensure_logP!(ag)
    best_m = 0; best_u = -Inf
    us = Vector{Float64}(undef, 64)
    @inbounds for m in 0:63
        u = 0.0; mi = m + 1
        for cell in 1:9; u += lp[Int(scene[cell]) + 1, cell, mi]; end
        us[mi] = u
        if u > best_u; best_u = u; best_m = m; end
    end
    deterministic && return best_m
    if ag.rng() < ε
        return floor(Int, ag.rng() * 64)
    end
    mx = best_u * β; z = 0.0
    @inbounds for mi in 1:64
        w = exp(us[mi] * β - mx); us[mi] = w; z += w
    end
    r = ag.rng() * z; acc = 0.0
    @inbounds for m in 0:63
        acc += us[m + 1]
        if r <= acc; return m; end
    end
    return 63
end

function listener_logp_scene(ag, m::Int, scene::NTuple{9,UInt8})::Float64
    lp = ensure_logP!(ag); mi = m + 1; s = 0.0
    @inbounds for cell in 1:9; s += lp[Int(scene[cell]) + 1, cell, mi]; end
    return s / log(2.0)
end

function eval_pair(spk, lst, idxs::Vector{Int}; shuffle_m::Bool = false)
    n = length(idxs)
    ms = [emit_obverter(spk, ALL_SCENES[i], 1.0, 0.0; deterministic = true) for i in idxs]
    ms_use = shuffle_m ? [ms[mod(k, n) + 1] for k in 1:n] : ms
    exact = 0; pix = 0; ll = 0.0
    for (k, i) in enumerate(idxs)
        sc = ALL_SCENES[i]
        y = listener_draw(lst, ms_use[k])
        exact += (y == sc ? 1 : 0)
        for c in 1:9; pix += (y[c] == sc[c] ? 1 : 0); end
        ll += listener_logp_scene(lst, ms_use[k], sc)
    end
    cnt = Dict{Int,Int}()
    for m in ms; cnt[m] = get(cnt, m, 0) + 1; end
    Hm = 0.0
    for v in values(cnt); p = v / n; Hm -= p * log2(p); end
    return (exact = exact / n, pix = pix / (9n), ll = ll / n, uniq = length(cnt), Hm = Hm, ms = ms)
end

function eval_both_dirs(A, B, idxs::Vector{Int}; shuffle_m::Bool = false)
    r1 = eval_pair(A, B, idxs; shuffle_m = shuffle_m)
    r2 = eval_pair(B, A, idxs; shuffle_m = shuffle_m)
    return (exact = 0.5 * (r1.exact + r2.exact), pix = 0.5 * (r1.pix + r2.pix),
            ll = 0.5 * (r1.ll + r2.ll), uniq = 0.5 * (r1.uniq + r2.uniq), Hm = 0.5 * (r1.Hm + r2.Hm))
end

function eval_intervention(lst)
    scene_to_z = Dict(ALL_SCENES[i] => ALL_Z[i] for i in 1:64)
    changed = 0; valid_scene = 0; single_attr_change = 0; total = 0
    for m in 0:63
        y0 = listener_draw(lst, m)
        z0 = get(scene_to_z, y0, nothing)
        d0 = msg_digits(m)
        for pos in 1:3, nv in 0:3
            nv == d0[pos] && continue
            d1 = pos == 1 ? (nv, d0[2], d0[3]) : pos == 2 ? (d0[1], nv, d0[3]) : (d0[1], d0[2], nv)
            m1 = (d1[1] << 4) | (d1[2] << 2) | d1[3]
            y1 = listener_draw(lst, m1)
            total += 1
            if y1 != y0; changed += 1; end
            z1 = get(scene_to_z, y1, nothing)
            if z1 !== nothing
                valid_scene += 1
                if z0 !== nothing
                    diff = (z0[1] != z1[1]) + (z0[2] != z1[2]) + (z0[3] != z1[3])
                    if diff == 1; single_attr_change += 1; end
                end
            end
        end
    end
    return (changed = changed / total, valid = valid_scene / total, one_attr = single_attr_change / total)
end

function eval_topsim(spk, idxs::Vector{Int})
    n = length(idxs)
    ms = [msg_digits(emit_obverter(spk, ALL_SCENES[i], 1.0, 0.0; deterministic = true)) for i in idxs]
    zs = [ALL_Z[i] for i in idxs]
    dm = Float64[]; dz = Float64[]
    for a in 1:n-1, b in a+1:n
        push!(dm, Float64((ms[a][1] != ms[b][1]) + (ms[a][2] != ms[b][2]) + (ms[a][3] != ms[b][3])))
        push!(dz, Float64((zs[a][1] != zs[b][1]) + (zs[a][2] != zs[b][2]) + (zs[a][3] != zs[b][3])))
    end
    (std(dm) == 0 || std(dz) == 0) && return 0.0
    return cor(dm, dz)
end

function run_pair_sim(kind::Symbol, seed::Int; T::Int = 4000, β::Float64 = 2.0, ε::Float64 = 0.05,
                      opt::Symbol = :adamw, lr::Float32 = 3f-3, ring_cap::Int = 256, batch_sz::Int = 16,
                      upd_every::Int = 4, bg_collapse::Bool = false, yoked_stream = nothing)
    t0 = time()
    ia = derive_u32("S94_0_INIT_A", seed); ib = derive_u32("S94_0_INIT_B", seed)
    ra = derive_u32("S94_0_RNG_A", seed); rb = derive_u32("S94_0_RNG_B", seed)
    if kind === :TRM
        A = make_neural_agent(TrmS94.CFG_TRM, ia, ra; opt = opt, lr = lr, ring_cap = ring_cap, batch_sz = batch_sz, upd_every = upd_every, bg_collapse = bg_collapse)
        B = make_neural_agent(TrmS94.CFG_TRM, ib, rb; opt = opt, lr = lr, ring_cap = ring_cap, batch_sz = batch_sz, upd_every = upd_every, bg_collapse = bg_collapse)
    elseif kind === :ONE
        A = make_neural_agent(TrmS94.CFG_1X1, ia, ra; opt = opt, lr = lr, ring_cap = ring_cap, batch_sz = batch_sz, upd_every = upd_every, bg_collapse = bg_collapse)
        B = make_neural_agent(TrmS94.CFG_1X1, ib, rb; opt = opt, lr = lr, ring_cap = ring_cap, batch_sz = batch_sz, upd_every = upd_every, bg_collapse = bg_collapse)
    else
        A = make_tabl_agent(ra; bg_collapse = bg_collapse)
        B = make_tabl_agent(rb; bg_collapse = bg_collapse)
    end
    r_env = mrng("S94_0_ENV", seed)
    t0_tr = eval_both_dirs(A, B, Z_TR_IDX)
    rec_Y = Vector{NTuple{9,UInt8}}(undef, T)
    rec_m = Vector{Int}(undef, T)
    for t in 1:T
        idx = Z_TR_IDX[floor(Int, r_env() * 48) + 1]
        X = ALL_SCENES[idx]
        spk, lst = isodd(t) ? (A, B) : (B, A)
        m = emit_obverter(spk, X, β, ε; deterministic = false)
        Y = yoked_stream === nothing ? listener_draw(lst, m) : yoked_stream.Y[t]
        m_lst = yoked_stream === nothing ? m : yoked_stream.m[t]
        rec_Y[t] = Y; rec_m[t] = m
        update_agent!(spk, m, Y)
        update_agent!(lst, m_lst, X)
    end
    tr = eval_both_dirs(A, B, Z_TR_IDX)
    ho = eval_both_dirs(A, B, Z_HO_IDX)
    sh = eval_both_dirs(A, B, Z_TR_IDX; shuffle_m = true)
    iv = eval_intervention(B)
    ts = eval_topsim(A, Z_TR_IDX)
    return (A = A, B = B, t0_tr = t0_tr, tr = tr, ho = ho, sh = sh, iv = iv, ts = ts, Y = rec_Y, m = rec_m, dt = time() - t0)
end

function fmt_res(name, r)
    @printf("  %-26s (%5.1fs) | t0=(%.2f/%.2f) | TR: ex=%.3f px=%.3f ll=%6.2f uq=%4.1f Hm=%.2f | HO: ex=%.3f px=%.3f ll=%6.2f | SH: ex=%.3f | IV: chg=%.2f val=%.2f 1at=%.2f | TopSim=%+.2f\n",
            name, r.dt, r.t0_tr.exact, r.t0_tr.pix,
            r.tr.exact, r.tr.pix, r.tr.ll, r.tr.uniq, r.tr.Hm,
            r.ho.exact, r.ho.pix, r.ho.ll, r.sh.exact,
            r.iv.changed, r.iv.valid, r.iv.one_attr, r.ts)
    flush(stdout)
end

function main()
    t_start = time()
    verify_gs1()
    println("\n=== DEV-S94-v1 (threads=$(Threads.nthreads())): Seed 949001 (+ 949002) ===")
    println("  TrmS94 nparams = $(TrmS94.nparams(TrmS94.Params{Float32}()))")

    # Warmup JIT single-threaded to avoid thread-lock contention
    _ = run_pair_sim(:TRM, 949001; T = 8, upd_every = 4)
    _ = run_pair_sim(:TABL, 949001; T = 8)

    jobs = [
        ("TABL       949001 T=4000",  () -> run_pair_sim(:TABL, 949001; T = 4000)),
        ("TABL bg_collapse T=4000",   () -> run_pair_sim(:TABL, 949001; T = 4000, bg_collapse = true)),
        ("1X1(1,1,1) 949001 T=4000",  () -> run_pair_sim(:ONE, 949001; T = 4000, upd_every = 4)),
        ("TRM(1,3,1) 949001 T=4000",  () -> run_pair_sim(:TRM, 949001; T = 4000, upd_every = 4)),
        ("TRM(1,3,1) 949002 T=4000",  () -> run_pair_sim(:TRM, 949002; T = 4000, upd_every = 4)),
        ("TRM bg_collapse  T=4000",   () -> run_pair_sim(:TRM, 949001; T = 4000, upd_every = 4, bg_collapse = true)),
        ("TRM beta=4.0     T=4000",   () -> run_pair_sim(:TRM, 949001; T = 4000, upd_every = 4, β = 4.0)),
        ("TRM beta=1.0     T=4000",   () -> run_pair_sim(:TRM, 949001; T = 4000, upd_every = 4, β = 1.0)),
        ("TRM SGD 5e-2     T=4000",   () -> run_pair_sim(:TRM, 949001; T = 4000, upd_every = 4, opt = :sgd, lr = 5f-2)),
        ("TRM upd8         T=4000",   () -> run_pair_sim(:TRM, 949001; T = 4000, upd_every = 8)),
        ("1X1 upd8         T=4000",   () -> run_pair_sim(:ONE, 949001; T = 4000, upd_every = 8)),
    ]
    res = Vector{Any}(undef, length(jobs))
    lk = ReentrantLock()
    Threads.@threads for i in eachindex(jobs)
        r = jobs[i][2]()
        res[i] = r
        lock(lk) do
            fmt_res(jobs[i][1], r)
        end
    end

    # Cross-pair & Yoked using res[4] (TRM 949001) and res[5] (TRM 949002)
    r1 = res[4]; r2 = res[5]
    cp_tr = 0.5 * (eval_pair(r1.A, r2.B, Z_TR_IDX).exact + eval_pair(r2.A, r1.B, Z_TR_IDX).exact)
    cp_ho = 0.5 * (eval_pair(r1.A, r2.B, Z_HO_IDX).exact + eval_pair(r2.A, r1.B, Z_HO_IDX).exact)
    @printf("  Cross-pair TRM(949001x949002): TR exact=%.3f (ratio=%.2f), HO exact=%.3f\n",
            cp_tr, r1.tr.exact > 0 ? cp_tr / r1.tr.exact : NaN, cp_ho)
    r_yok = run_pair_sim(:TRM, 949001; T = 4000, upd_every = 4, yoked_stream = (Y = r2.Y, m = r2.m))
    fmt_res("TRM Yoked(from 949002)", r_yok)
    @printf("\nTotal elapsed: %.1f s\n", time() - t_start)
end

abspath(PROGRAM_FILE) == abspath(@__FILE__) && main()
