# S95-0 (P2-1) core: the 24x24 moving-patch environment, the 4-sector vision Port, the 14-node U_63 circuit, the P2-1 Ctl
# mapping, the per-step KC upkeep and the connected 3-cell spore settlement (2400-bit), on the unchanged core/matter.jl.
# Spec: discussion/notes/D-S95-0-SPATIAL-2D.md (r1.1) §2-§5; contract: port_mapping_contract.toml, species_aue_2d.toml.
#
# Two engines with the same arithmetic in the same order:
#   run_episode!(buf, env, arm)            the in-place engine (one World and all work arrays kept in a SimBuf, reused)
#   run_episode_deepcopy_ref(env, arm)     the reference (deepcopy of the World every step, fresh allocations, Set-based spore
#                                          selection as in experiments/s92_common/spore_bed_common.jl)
# GS-INPLACE (dev_check.jl) checks that both give the same bits at every step.
#
# Interpretation points fixed here (to be reviewed before freeze-s95-0-dev.txt):
#   (i1) the patch rule is the S92 one (find_patch / patch_check): S is a 4-connected triple inside a component of >= 7 cells
#        whose remainder comp \ S is 4-connected with >= K_REM_MIN cells; body_rem (the payers) = every live cell not in S.
#   (i2) the surplus test is part of the candidate rule: the lex-min triple (sorted site indices) that passes (i1) AND whose
#        body_rem pays C_req in whole P_EDGE units (S92 q_units, exact) is cut.
#   (i3) the debit takes whole units from body_rem in ascending site index (S92 took them in descending B).
#   (i4) one settlement attempt per living step, after step! and the KC upkeep; a port boundary (reservoir + m P_EDGE inexact)
#        defers the cut to a later step (S92 :port_boundary_deferred). The cut cells leave the world (no germination in dev).

module S950Core

using SHA
using Printf

const LAB = normpath(joinpath(@__DIR__, "..", ".."))
include(joinpath(LAB, "core", "jsmath.jl"))     # jshypot, jsexp used by matter.jl (core/rand.jl does not exist)
include(joinpath(LAB, "core", "matter.jl"))     # MATTER_DEF, World, make_world, step!, total, port_take!, port_give!, Ctl

export MATTER_DEF, World, make_world, total, derive_u32, Env, make_env, patch_dirs, patch_centers, init_body_sites,
       Arm, YokedInput, Circuit, REF_TRACK, REF_TRACK_NORET, CIRCUIT_NOCTL, STATIC_HOLD, U63, validate_circuit,
       SimBuf, run_episode!, run_episode_deepcopy_ref, make_donor, yoked_shift, SporeRec, EpResult, Metrics,
       digest_step!, world_digest, verify_settlement, q_units_exact, q_units_fast, torus_centroid, torus_delta

# ================================================================ constants (§2, §4; core/matter.jl unchanged)
const MD = MATTER_DEF
const WW = MD.W
const HH = MD.H
const NS = WW * HH
const THETA_EXIST = MD.THETA_EXIST
const RESERVOIR = 2000.0
const T_GEN = 1000
const T_SEG = 250
const T_MOVE = 20
const PATCH_SRC_SCALE = 1.5
const INIT_OFFSET = 2
const R_SENSE = 6
const INTERO_THETA_A = 0.09
const K_CELLS = 3
const K_REM_MIN = 4
const P_EDGE = 1.0 / 128.0
const KC_LIFE = 0.002
const BIGPREC = 2400
const NU63 = 63
const PATCH_AMT = PATCH_SRC_SCALE * MD.SRC     # 0.09 mu/site/step
const B_INIT = 0.6
const TRACK_CHEB = 3.0
const DIRS = ((1, 0), (-1, 0), (0, 1), (0, -1))   # 1 = E, 2 = W, 3 = S, 4 = N (core/matter.jl nb4 order)
const DIR_NAMES = ("E", "W", "S", "N")

xy(i) = ((i - 1) % WW, (i - 1) ÷ WW)
site(x, y) = mod(y, HH) * WW + mod(x, WW) + 1

# derive_u32: the first 4 bytes of SHA-256("<tag>:<part1>:<part2>...") as a little-endian UInt32 (s92_common form).
function derive_u32(tag::AbstractString, parts...)::UInt32
    h = sha256("$(tag):" * join(string.(parts), ":"))
    return UInt32(h[1]) | (UInt32(h[2]) << 8) | (UInt32(h[3]) << 16) | (UInt32(h[4]) << 24)
end

# ================================================================ the moving patch (§2.3)
function patch_dirs(seed::Integer, g::Integer)::NTuple{4,Int}
    d = zeros(Int, 4)
    d[1] = Int(derive_u32("S95-0:patch_dir", seed, g, 0) % 4) + 1
    for k in 1:3
        rest = [x for x in 1:4 if x != d[k]]                        # the 3 other directions, ascending
        d[k+1] = rest[Int(derive_u32("S95-0:patch_dir", seed, g, k) % 3) + 1]
    end
    return (d[1], d[2], d[3], d[4])
end
# centers[s + 1] = (px, py) at step s (after the move of step s), 0-based.
function patch_centers(dirs::NTuple{4,Int})::Vector{NTuple{2,Int}}
    dx0, dy0 = DIRS[dirs[1]]
    px = mod(12 + INIT_OFFSET * dx0, WW); py = mod(12 + INIT_OFFSET * dy0, HH)
    cs = Vector{NTuple{2,Int}}(undef, T_GEN); cs[1] = (px, py); moves = 0
    for s in 1:T_GEN-1
        if s % T_MOVE == 0
            dx, dy = DIRS[dirs[s ÷ T_SEG + 1]]
            px = mod(px + dx, WW); py = mod(py + dy, HH); moves += 1
        end
        cs[s+1] = (px, py)
    end
    moves == 49 || error("PATCH: $moves moves, expected 49")
    return cs
end
patch_centers(seed::Integer, g::Integer) = patch_centers(patch_dirs(seed, g))
function patch_sites(c::NTuple{2,Int})::NTuple{9,Int}
    v = sort([site(c[1] + dx, c[2] + dy) for dy in -1:1 for dx in -1:1])
    return Tuple(v)
end

struct Env
    seed::Int
    g::Int
    dirs::NTuple{4,Int}
    centers::Vector{NTuple{2,Int}}
    sites::Vector{NTuple{9,Int}}          # the 9 patch sites of step s, ascending (the order of the sources)
end
function make_env(seed::Integer, g::Integer)
    dirs = patch_dirs(seed, g); cs = patch_centers(dirs)
    return Env(Int(seed), Int(g), dirs, cs, [patch_sites(c) for c in cs])
end

# Gen 0 body: 3 cells on the line through (12, 12) orthogonal to d_0.
init_body_sites(d0::Integer) = d0 in (1, 2) ? (site(12, 11), site(12, 12), site(12, 13)) :
                               d0 in (3, 4) ? (site(11, 12), site(12, 12), site(13, 12)) : error("d0 = $d0")
function init_body!(w::World, d0::Integer)
    for i in init_body_sites(d0); w.B[i] = port_take!(w.port, B_INIT); w.C[i] = 1; end
    return w
end

# ================================================================ circuits (§4.1)
const Circuit = Vector{Tuple{Int,Int,Int}}
const U63 = sort(vcat([(u, v) for u in 1:6 for v in 7:9], [(u, v) for u in 7:9 for v in 10:14], [(u, v) for u in 1:6 for v in 10:14]))
const U63SET = Set(U63)
const REF_TRACK = Circuit([(1, 10, 1), (2, 11, 1), (3, 12, 1), (4, 13, 1), (6, 14, 1)])
const REF_TRACK_NORET = Circuit([(1, 10, 1), (2, 11, 1), (3, 12, 1), (4, 13, 1)])
const CIRCUIT_NOCTL = Circuit([(6, 10, 1), (6, 11, 1), (6, 12, 1), (6, 13, 1)])
const STATIC_HOLD = Circuit()
function validate_circuit(c::Circuit)
    length(U63) == NU63 || error("U63: $(length(U63)) edges")
    issorted(c) || error("CIRCUIT: edges not ascending")
    length(unique((u, v) for (u, v, _) in c)) == length(c) || error("CIRCUIT: duplicate edge")
    for (u, v, x) in c
        (u, v) in U63SET || error("CIRCUIT: ($u, $v) not in U_63")
        x in (1, -1) || error("CIRCUIT: weight $x")
    end
    return true
end
# Threshold 1, hidden 7..9 then outputs 10..14 (every in-edge of v comes from a node < v). Returns (ctl_E..ctl_N, ctl_retract).
function eval_circuit!(x::Vector{Int}, c::Circuit, inp::NTuple{5,Int})::NTuple{5,Int}
    for k in 1:5; x[k] = inp[k]; end
    x[6] = 1
    for v in 7:14
        acc = 0
        for (u, vv, wt) in c; vv == v && (acc += wt * x[u]); end
        x[v] = acc >= 1 ? 1 : 0
    end
    return (x[10], x[11], x[12], x[13], x[14])
end

# ================================================================ arms
struct YokedInput
    vis::Vector{NTuple{4,Int}}      # V_donor[s + 1], s = 0..999
    shift::Int
end
struct Arm
    name::String
    circuit::Circuit
    vision::Symbol                  # :live, :off (the 4 vision bits 0), :yoked (V_donor[(s + shift) % 1000])
    yoked::Union{Nothing,YokedInput}
end
Arm(name, c, v) = Arm(name, c, v, nothing)
yoked_shift(seed::Integer, g::Integer, slot::Integer) = 250 + Int(derive_u32("S95-0:yoked_shift", seed, g, slot) % 501)

# ================================================================ geometry, centroid, vision (§3.2)
const CX = [cos(2π * x / 24) for x in 0:23]
const SX = [sin(2π * x / 24) for x in 0:23]
torus_delta(u::Float64, c::Float64) = mod(u - c + 12.0, 24.0) - 12.0
wrap24(v::Float64) = v == 24.0 ? 0.0 : v
# Sector of a nonzero displacement: 1 = E, 2 = W, 3 = S, 4 = N.
@inline function sector4(dx::Float64, dy::Float64)::Int
    adx = abs(dx); ady = abs(dy)
    dx > 0 && adx >= ady && return 1
    dx < 0 && adx >= ady && return 2
    return dy > 0 ? 3 : 4
end
# Cell sector for the Ctl mapping: 0 = center (Chebyshev < 0.5), else sector4.
@inline cell_sector(dx::Float64, dy::Float64)::Int = max(abs(dx), abs(dy)) < 0.5 ? 0 : sector4(dx, dy)

# The circular mean on the torus over the live cells (ascending site index); degenerate axis: the x (y) of the cell with
# the largest B (lowest index on ties).
function torus_centroid(w::World)
    C = w.C; B = w.B
    sxx = 0.0; syx = 0.0; sxy = 0.0; syy = 0.0; ib = 0
    for i in 1:NS
        C[i] == 0 && continue
        x, y = xy(i)
        sxx += CX[x+1]; syx += SX[x+1]; sxy += CX[y+1]; syy += SX[y+1]
        (ib == 0 || B[i] > B[ib]) && (ib = i)
    end
    return (centroid_axis(sxx, syx, ib, 1), centroid_axis(sxy, syy, ib, 2))
end
function centroid_axis(sc::Float64, ss::Float64, ib::Int, ax::Int)
    jshypot(sc, ss) < 1e-12 && return Float64(xy(ib)[ax])
    return wrap24(mod(atan(ss, sc) * 24 / (2π), 24.0))
end

function vision(A::Vector{Float64}, cx::Float64, cy::Float64)::NTuple{4,Int}
    s1 = 0.0; s2 = 0.0; s3 = 0.0; s4 = 0.0; n1 = 0; n2 = 0; n3 = 0; n4 = 0
    dxs = ntuple(k -> torus_delta(Float64(k - 1), cx), WW)     # dx depends on x only, dy on y only
    dys = ntuple(k -> torus_delta(Float64(k - 1), cy), HH)
    for y in 0:HH-1                                             # rows then columns = ascending site index
        dy = dys[y+1]; abs(dy) > R_SENSE && continue
        for x in 0:WW-1
            i = y * WW + x + 1; dx = dxs[x+1]
            m = max(abs(dx), abs(dy)); (m < 1 || m > R_SENSE) && continue
            k = sector4(dx, dy)
            if k == 1; s1 += A[i]; n1 += 1
            elseif k == 2; s2 += A[i]; n2 += 1
            elseif k == 3; s3 += A[i]; n3 += 1
            else; s4 += A[i]; n4 += 1
            end
        end
    end
    a1 = s1 / n1; a2 = s2 / n2; a3 = s3 / n3; a4 = s4 / n4
    am = (a1 + a2 + a3 + a4) / 4
    return (Int(a1 > am), Int(a2 > am), Int(a3 > am), Int(a4 > am))
end
function intero(w::World)::Int
    s = 0.0; n = 0
    for i in 1:NS; w.C[i] == 0 && continue; s += w.A[i]; n += 1; end
    return Int(s / n < INTERO_THETA_A)
end
# P2-1 Ctl values of one cell (§3.3); activity is 1.0 (core default when activity === nothing).
@inline function ctl_of(sec::Int, c::NTuple{5,Int})
    md = sec == 0 ? (c[1] | c[2] | c[3] | c[4]) == 1 : c[sec] == 1
    return md, md ? 1.0 : (c[5] == 1 ? 0.0 : 1.0)
end

# ================================================================ 2400-bit settlement arithmetic (S92 form)
# Every value is a BigFloat of precision BIGPREC made and updated through MPFR directly (mpfr_set_d / mpfr_add_d /
# mpfr_sub_d / mpfr_add at 2400 bits): no global setprecision (which is shared across threads in this Julia), and
# every operation must return the ternary value 0 (exact), else the gate fails.
const MP = Base.MPFR
const RN = MP.MPFRRoundNearest
bfz() = BigFloat(; precision = BIGPREC)
@inline exact(t::Int32, what) = t == 0 || error("PREC: inexact 2400-bit $what")
function bf(x::Float64)
    z = bfz(); exact(ccall((:mpfr_set_d, MP.libmpfr), Int32, (Ref{BigFloat}, Cdouble, MP.MPFRRoundingMode), z, x, RN), "set"); z
end
add_d!(z::BigFloat, x::Float64) =
    (exact(ccall((:mpfr_add_d, MP.libmpfr), Int32, (Ref{BigFloat}, Ref{BigFloat}, Cdouble, MP.MPFRRoundingMode), z, z, x, RN), "add"); z)
sub_d!(z::BigFloat, x::Float64) =
    (exact(ccall((:mpfr_sub_d, MP.libmpfr), Int32, (Ref{BigFloat}, Ref{BigFloat}, Cdouble, MP.MPFRRoundingMode), z, z, x, RN), "sub"); z)
add!(z::BigFloat, y::BigFloat) =
    (exact(ccall((:mpfr_add, MP.libmpfr), Int32, (Ref{BigFloat}, Ref{BigFloat}, Ref{BigFloat}, MP.MPFRRoundingMode), z, z, y, RN), "add"); z)
function prec_ok(xs::BigFloat...)
    for x in xs; precision(x) == BIGPREC || error("PREC: a value with precision $(precision(x)) != $BIGPREC"); end
    return true
end
function exsum(xs)
    s = bf(0.0)
    for x in xs; add_d!(s, x); end
    prec_ok(s); return s
end
# Whole P_EDGE units a cell can pay keeping B >= THETA_EXIST (exact at 2400 bits).
function q_units_exact(B::Float64)::Int
    rest(q) = sub_d!(sub_d!(bf(B), THETA_EXIST), Float64(q) * P_EDGE)   # B - THETA_EXIST - q P_EDGE, exact
    rest(0) <= 0 && return 0
    q = max(0, floor(Int, (B - THETA_EXIST) * 128.0))
    while q > 0 && rest(q) < 0; q -= 1; end
    while rest(q + 1) >= 0; q += 1; end
    if q > 0 && (B - Float64(q) * P_EDGE < THETA_EXIST || bf(B - Float64(q) * P_EDGE) < bf(THETA_EXIST))
        q -= 1
    end
    return q
end
# The same in Float64 (B - k P_EDGE is exact for 0 <= k P_EDGE <= B); checked against q_units_exact at every settlement.
function q_units_fast(B::Float64)::Int
    B < THETA_EXIST && return 0
    k = max(0, floor(Int, (B - THETA_EXIST) * 128.0))
    while k > 0 && B - Float64(k) * P_EDGE < THETA_EXIST; k -= 1; end
    while B - Float64(k + 1) * P_EDGE >= THETA_EXIST; k += 1; end
    return k
end
creq_units(n::Integer) = max(Int(n), min(Int(n) + 1, NU63))
creq_set(n::Integer) = n < NU63 ? (Int(n), Int(n) + 1) : (NU63,)
function port_exact(r::Float64, m::Integer)::Bool
    d = sub_d!(bf(r + Float64(m) * P_EDGE), r); prec_ok(d)
    return d == bf(Float64(m) * P_EDGE)                           # m P_EDGE is an exact double (m <= 63)
end

# ================================================================ spore records
struct SporeRec
    step::Int
    S::NTuple{3,Int}
    cell_rel::NTuple{3,NTuple{2,Int}}
    cell_B::NTuple{3,Float64}
    billed::Int
    charged::Float64
end
torus_i(d, L) = mod(d + L ÷ 2, L) - L ÷ 2
function rel_coords(S::NTuple{3,Int})
    x1, y1 = xy(S[1])
    return Tuple((torus_i(xy(i)[1] - x1, WW), torus_i(xy(i)[2] - y1, HH)) for i in S)::NTuple{3,NTuple{2,Int}}
end
same_rec(a::SporeRec, b::SporeRec) = a.step == b.step && a.S == b.S && a.cell_rel == b.cell_rel &&
    all(k -> a.cell_B[k] === b.cell_B[k], 1:3) && a.billed == b.billed && a.charged === b.charged

# ---------------------------------------------------------------- the reference patch selection (Set-based, S92 form)
function ref_connected(nb4, set)::Bool
    isempty(set) && return false
    inset = Set(set); s0 = first(set); seen = Set([s0]); q = [s0]
    while !isempty(q)
        u = pop!(q)
        for m in 1:4
            v = nb4[m, u]
            (v in inset && !(v in seen)) && (push!(seen, v); push!(q, v))
        end
    end
    return length(seen) == length(inset)
end
function ref_components(C, nb4)
    seen = falses(NS); comps = Vector{Vector{Int}}()
    for i in 1:NS
        (C[i] != 0 && !seen[i]) || continue
        q = [i]; seen[i] = true; comp = Int[]
        while !isempty(q)
            u = pop!(q); push!(comp, u)
            for m in 1:4
                v = nb4[m, u]
                (C[v] != 0 && !seen[v]) && (seen[v] = true; push!(q, v))
            end
        end
        push!(comps, sort(comp))
    end
    return comps
end
function ref_triples(nb4, comp)
    cs = Set(comp); trip = Set{NTuple{3,Int}}()
    for a in comp, m in 1:4
        b = nb4[m, a]; b in cs || continue
        for x in (a, b), m2 in 1:4
            c = nb4[m2, x]
            (c in cs && c != a && c != b) || continue
            v = sort([a, b, c]); push!(trip, (v[1], v[2], v[3]))
        end
    end
    return trip
end
# The lex-min triple passing (i1) and (i2), or nothing. B, C are the state arrays after the KC upkeep.
function select_spore_ref(C, B, nb4, n_edges::Integer)
    need = creq_units(n_edges)
    qtot = 0
    for i in 1:NS; C[i] != 0 && (qtot += q_units_fast(B[i])); end
    cands = Tuple{NTuple{3,Int},Vector{Int}}[]
    for comp in ref_components(C, nb4)
        length(comp) >= K_CELLS + K_REM_MIN || continue
        for t in ref_triples(nb4, comp); push!(cands, (t, comp)); end
    end
    sort!(cands; by = first)
    for (t, comp) in cands
        qtot - q_units_fast(B[t[1]]) - q_units_fast(B[t[2]]) - q_units_fast(B[t[3]]) >= need || continue
        ref_connected(nb4, collect(t)) || continue
        rem = setdiff(comp, collect(t))
        (length(rem) >= K_REM_MIN && ref_connected(nb4, rem)) || continue
        return t
    end
    return nothing
end

# The independent settlement gate (2400-bit), on the pre-state copies and the post-state w.
function verify_settlement(preA, preB, preC, pre_port::NTuple{3,Float64}, w::World, rec::SporeRec, n_edges::Integer)
    S = rec.S; inS = Set(S); nb4 = w.nb4
    S_ref = select_spore_ref(preC, preB, nb4, n_edges)
    S_ref == S || error("SETTLE-1: the cut $(S) is not the independent lex-min patch $(S_ref)")
    comp = only([c for c in ref_components(preC, nb4) if S[1] in c])
    (all(i -> i in comp, S) && length(comp) >= K_CELLS + K_REM_MIN && ref_connected(nb4, collect(S)) &&
     ref_connected(nb4, setdiff(comp, collect(S)))) || error("SETTLE-2: the patch / remainder is not connected inside one component")
    body_rem = [i for i in 1:NS if preC[i] != 0 && !(i in inS)]
    for i in body_rem; q_units_fast(preB[i]) == q_units_exact(preB[i]) || error("SETTLE-3: q_units fast != exact at $i"); end
    need = creq_units(n_edges)
    sum(q_units_exact(preB[i]) for i in body_rem) >= need || error("SETTLE-3: body_rem pays < C_req = $need units")
    rec.billed == n_edges || error("SETTLE-4: billed $(rec.billed) != n_edges $n_edges (no mutation in dev)")
    rec.charged === Float64(rec.billed) * P_EDGE || error("SETTLE-4: charged $(rec.charged)")
    for k in 1:3; rec.cell_B[k] === preB[S[k]] || error("SETTLE-5: carrier $k"); end
    rec.cell_rel == rel_coords(S) || error("SETTLE-5: cell_rel")
    for i in 1:NS
        reinterpret(UInt64, w.A[i]) == reinterpret(UInt64, preA[i]) || error("SETTLE-6: A[$i] changed")
        if i in inS
            (w.C[i] == 0x00 && w.B[i] === 0.0 && preC[i] != 0) || error("SETTLE-6: patch cell $i not cleared")
        else
            w.C[i] == preC[i] || error("SETTLE-6: C[$i] changed")
            (preC[i] != 0 || w.B[i] === preB[i]) || error("SETTLE-6: B[$i] of an empty site changed")
        end
    end
    w.port.inflow === pre_port[3] || error("SETTLE-7: port inflow changed")
    w.port.outflow === pre_port[2] + rec.charged || error("SETTLE-7: outflow")
    expected = bf(Float64(rec.billed) * P_EDGE)                   # billed P_EDGE, an exact double
    debit = bf(0.0)
    for i in body_rem
        bf(w.B[i]) >= bf(THETA_EXIST) || error("SETTLE-8: remaining cell $i at $(w.B[i]) < THETA_EXIST")
        sub_d!(add_d!(debit, preB[i]), w.B[i])
    end
    prec_ok(debit, expected)
    debit == expected || error("SETTLE-8: exact debit $(Float64(debit)) != $(Float64(expected))")
    inc = sub_d!(bf(w.port.reservoir), pre_port[1]); prec_ok(inc)
    inc == expected || error("SETTLE-8: port increase $(Float64(inc)) != $(Float64(expected))")
    lhs = exsum(w.A); add!(lhs, exsum(w.B)); add_d!(lhs, w.port.reservoir); add!(lhs, exsum(rec.cell_B))
    rhs = exsum(preA); add!(rhs, exsum(preB)); add_d!(rhs, pre_port[1])
    prec_ok(lhs, rhs)
    lhs == rhs || error("SETTLE-9: total(w_post) + sum(cell_B) != total(w_pre) (exact difference $(Float64(lhs) - Float64(rhs)))")
    return :ok
end

# ================================================================ diagnostics (shared by both engines; reads only)
mutable struct Metrics
    steps::Int                 # living step heads
    track::Int                 # heads with Chebyshev(centroid, patch center) <= 3
    contact::Int               # heads with >= 1 body cell on the 3x3 patch
    intero_on::Int
    supplied::Float64          # port_take! of the patch (actual)
    supplied_on_body::Float64  # the part delivered on sites that were body cells at the step head
    requested::Float64
    min_reservoir::Float64
    cells_sum::Int
    final_cells::Int
    rear_frac_sum::Float64     # fraction of body cells behind the centroid (projection on d_k < -0.5)
    cmd_n::Int                 # heads with a nonzero command vector (ctl_E - ctl_W, ctl_S - ctl_N)
    cmd_proj_sum::Float64      # centroid displacement to the next head projected on the unit command vector
    cmd_vec::NTuple{2,Int}     # the command vector of the last head
    seg_proj::Vector{Float64}  # per segment k: unwrapped centroid displacement projected on d_k
    seg_moves::Vector{Int}     # per segment k: patch moves during the living steps of the segment
    crossings::Int             # centroid wraps across the torus boundary
    prev::NTuple{2,Float64}
    has_prev::Bool
    vis_on::NTuple{4,Int}
end
Metrics() = Metrics(0, 0, 0, 0, 0.0, 0.0, 0.0, RESERVOIR, 0, 0, 0.0, 0, 0.0, (0, 0), zeros(4), zeros(Int, 4), 0, (0.0, 0.0), false,
                    (0, 0, 0, 0))
function metrics_head!(m::Metrics, w::World, env::Env, s::Int, cx::Float64, cy::Float64, inp::NTuple{5,Int}, c::NTuple{5,Int})
    if m.has_prev
        dx = torus_delta(cx, m.prev[1]); dy = torus_delta(cy, m.prev[2])
        k = (s - 1) ÷ T_SEG + 1; d = DIRS[env.dirs[k]]
        m.seg_proj[k] += dx * d[1] + dy * d[2]
        abs(cx - m.prev[1]) > 12.0 && (m.crossings += 1)
        abs(cy - m.prev[2]) > 12.0 && (m.crossings += 1)
        cv = m.cmd_vec
        if cv != (0, 0)
            m.cmd_proj_sum += (dx * cv[1] + dy * cv[2]) / sqrt(Float64(cv[1]^2 + cv[2]^2))
        end
    end
    s > 0 && s % T_MOVE == 0 && (m.seg_moves[s÷T_SEG+1] += 1)
    m.steps += 1
    px, py = env.centers[s+1]
    max(abs(torus_delta(Float64(px), cx)), abs(torus_delta(Float64(py), cy))) <= TRACK_CHEB && (m.track += 1)
    ps = env.sites[s+1]
    any(i -> w.C[i] != 0, ps) && (m.contact += 1)
    m.intero_on += inp[5]
    m.vis_on = (m.vis_on[1] + inp[1], m.vis_on[2] + inp[2], m.vis_on[3] + inp[3], m.vis_on[4] + inp[4])
    r = w.port.reservoir
    for i in ps
        t = max(0.0, min(PATCH_AMT, r)); r -= t
        m.supplied += t; m.requested += PATCH_AMT
        w.C[i] != 0 && (m.supplied_on_body += t)
    end
    nb = 0; nr = 0; d = DIRS[env.dirs[s÷T_SEG+1]]
    for i in 1:NS
        w.C[i] == 0 && continue
        nb += 1; x, y = xy(i)
        torus_delta(Float64(x), cx) * d[1] + torus_delta(Float64(y), cy) * d[2] < -0.5 && (nr += 1)
    end
    m.cells_sum += nb; m.final_cells = nb; m.rear_frac_sum += nr / nb
    m.cmd_vec = (c[1] - c[2], c[3] - c[4]); m.cmd_vec != (0, 0) && (m.cmd_n += 1)
    m.prev = (cx, cy); m.has_prev = true
    return m
end
metrics_post!(m::Metrics, w::World) = (m.min_reservoir = min(m.min_reservoir, w.port.reservoir); m)

# ================================================================ step digest (arm-order test, benchmark identity)
function digest_step!(ctx, s::Int, w::World, inp::NTuple{5,Int}, out::NTuple{7,Int}, sp)
    SHA.update!(ctx, reinterpret(UInt8, [Int64(s), Int64.(inp)..., Int64.(out)..., Int64(w.t), Int64(w.born), Int64(w.died)]))
    SHA.update!(ctx, reinterpret(UInt8, w.A)); SHA.update!(ctx, reinterpret(UInt8, w.B)); SHA.update!(ctx, w.C)
    SHA.update!(ctx, reinterpret(UInt8, [w.port.reservoir, w.port.inflow, w.port.outflow]))
    if sp !== nothing
        SHA.update!(ctx, reinterpret(UInt8, [Int64(sp.step), Int64.(sp.S)..., Int64(sp.billed)]))
        SHA.update!(ctx, reinterpret(UInt8, [sp.cell_B..., sp.charged]))
    end
    return ctx
end
function world_digest(w::World)
    ctx = SHA.SHA256_CTX()
    SHA.update!(ctx, reinterpret(UInt8, w.A)); SHA.update!(ctx, reinterpret(UInt8, w.B)); SHA.update!(ctx, w.C)
    SHA.update!(ctx, reinterpret(UInt8, [w.port.reservoir, w.port.inflow, w.port.outflow]))
    SHA.update!(ctx, reinterpret(UInt8, [Int64(w.t), Int64(w.born), Int64(w.died)]))
    return bytes2hex(SHA.digest!(ctx))
end

struct EpResult
    arm::String
    steps::Int                       # living step heads (1000 = alive to the end)
    spores::Vector{SporeRec}
    deferred::Int                    # port-boundary deferrals
    vis_rec::Vector{NTuple{4,Int}}   # own vision at each living head
    max_cons_err::Float64
    metrics::Metrics
    final_digest::String
    restarts::Int                    # donor restarts (donor mode only)
end

# ================================================================ the in-place engine
mutable struct SimBuf
    w::World
    x::Vector{Int}
    md::Vector{Bool}
    bv::Vector{Float64}
    sources::Vector{Tuple{Int,Float64}}
    q::Vector{Int}
    comp::Vector{Int}                # component label of a live site (0 none)
    csize::Vector{Int}
    queue::Vector{Int}
    mark::Vector{Int}                # visit stamps for the remainder BFS
    stamp::Int
    cand::Vector{NTuple{3,Int}}
    preA::Vector{Float64}
    preB::Vector{Float64}
    preC::Vector{UInt8}
    ctl::Ctl
end
function SimBuf()
    w = make_world(reservoir = RESERVOIR, spontaneous = false)
    md = zeros(Bool, NS); bv = zeros(NS)
    ctl = Ctl(bind = i -> @inbounds(bv[i]), may_divide = i -> @inbounds(md[i]))
    return SimBuf(w, zeros(Int, 14), md, bv, [(0, 0.0) for _ in 1:9], zeros(Int, NS), zeros(Int, NS), zeros(Int, NS),
                  zeros(Int, NS), zeros(Int, NS), 0, NTuple{3,Int}[], zeros(NS), zeros(NS), zeros(UInt8, NS), ctl)
end
# The world of make_world() with the Gen 0 body, written into the buffer (the scratch arrays P, out, scl, pi, pj, pf are
# fully rewritten by step! before they are read).
function reset_world!(buf::SimBuf, d0::Integer)
    w = buf.w
    fill!(w.A, 0.0); fill!(w.B, 0.0); fill!(w.C, 0x00)
    w.port.reservoir = RESERVOIR; w.port.inflow = 0.0; w.port.outflow = 0.0
    w.t = 0; w.born = 0; w.died = 0
    init_body!(w, d0)
    return w
end

function kc_upkeep!(w::World, n_edges::Int)
    n_edges == 0 && return w
    C = w.C; B = w.B
    nb = 0
    for i in 1:NS; C[i] != 0 && (nb += 1); end
    nb == 0 && return w
    cost = KC_LIFE * n_edges; share = cost / nb; short = 0.0
    for i in 1:NS
        C[i] == 0 && continue
        d = min(B[i], share); B[i] -= d; port_give!(w.port, d)
        d < share && (short += share - d)
    end
    if short > 0.0
        for i in 1:NS
            (C[i] != 0 && B[i] > 0.0) || continue
            d = min(B[i], short); B[i] -= d; port_give!(w.port, d); short -= d
            short <= 0.0 && break
        end
    end
    for i in 1:NS
        if C[i] != 0 && B[i] < THETA_EXIST
            C[i] = 0; w.A[i] += B[i]; B[i] = 0.0; w.died += 1
        end
    end
    return w
end

# Remainder connectivity of comp \ S (labels in buf.comp), BFS with stamps.
function rem_connected(buf::SimBuf, w::World, cid::Int, t::NTuple{3,Int})::Bool
    buf.stamp += 1; st = buf.stamp; mark = buf.mark; comp = buf.comp; q = buf.queue
    for i in t; mark[i] = st; end                                 # S counts as visited (excluded)
    start = 0
    for i in 1:NS; (comp[i] == cid && mark[i] != st) && (start = i; break); end
    start == 0 && return false
    mark[start] = st; q[1] = start; head = 1; tail = 1; seen = 1
    while head <= tail
        u = q[head]; head += 1
        for m in 1:4
            v = w.nb4[m, u]
            (comp[v] == cid && mark[v] != st) || continue
            mark[v] = st; tail += 1; q[tail] = v; seen += 1
        end
    end
    return seen == buf.csize[cid] - K_CELLS
end
function select_spore!(buf::SimBuf, w::World, n_edges::Int)
    C = w.C; B = w.B; comp = buf.comp; q = buf.q; queue = buf.queue
    need = creq_units(n_edges)
    qtot = 0; nlive = 0
    for i in 1:NS
        comp[i] = 0
        C[i] == 0 && continue
        nlive += 1; q[i] = q_units_fast(B[i]); qtot += q[i]
    end
    (nlive < K_CELLS + K_REM_MIN || qtot < need) && return nothing
    nc = 0
    for i in 1:NS                                                 # component labels (BFS)
        (C[i] != 0 && comp[i] == 0) || continue
        nc += 1; comp[i] = nc; queue[1] = i; head = 1; tail = 1
        while head <= tail
            u = queue[head]; head += 1
            for m in 1:4
                v = w.nb4[m, u]
                (C[v] != 0 && comp[v] == 0) || continue
                comp[v] = nc; tail += 1; queue[tail] = v
            end
        end
        buf.csize[nc] = tail
    end
    cand = buf.cand
    for a in 1:NS                                                 # triples by their smallest site a, ascending
        comp[a] == 0 && continue
        cid = comp[a]; buf.csize[cid] >= K_CELLS + K_REM_MIN || continue
        empty!(cand)
        for m in 1:4
            b = w.nb4[m, a]; (comp[b] == cid && b > a) || continue
            for x in (a, b), m2 in 1:4
                c = w.nb4[m2, x]; (comp[c] == cid && c > a && c != b) || continue
                t = b < c ? (a, b, c) : (a, c, b)
                t in cand || push!(cand, t)
            end
        end
        sort!(cand; alg = InsertionSort)
        for t in cand
            qtot - q[t[1]] - q[t[2]] - q[t[3]] >= need || continue
            rem_connected(buf, w, cid, t) && return t
        end
    end
    return nothing
end
function try_spore!(buf::SimBuf, w::World, n_edges::Int, s::Int)
    S = select_spore!(buf, w, n_edges)
    S === nothing && return (nothing, false)
    all(m -> port_exact(w.port.reservoir, m), creq_set(n_edges)) || return (nothing, true)
    copyto!(buf.preA, w.A); copyto!(buf.preB, w.B); copyto!(buf.preC, w.C)
    pre_port = (w.port.reservoir, w.port.outflow, w.port.inflow)
    cell_B = (w.B[S[1]], w.B[S[2]], w.B[S[3]])
    for i in S; w.C[i] = 0x00; w.B[i] = 0.0; end
    left = n_edges
    for i in 1:NS
        left == 0 && break
        w.C[i] == 0 && continue
        u = min(buf.q[i], left); left -= u
        w.B[i] -= Float64(u) * P_EDGE
    end
    left == 0 || error("SETTLE-0: $left units left undebited")
    charged = Float64(n_edges) * P_EDGE
    port_give!(w.port, charged)
    rec = SporeRec(s, S, rel_coords(S), cell_B, n_edges, charged)
    verify_settlement(buf.preA, buf.preB, buf.preC, pre_port, w, rec, n_edges)
    return (rec, false)
end

function run_episode!(buf::SimBuf, env::Env, arm::Arm; donor::Bool = false, obs = nothing)
    validate_circuit(arm.circuit)
    w = reset_world!(buf, env.dirs[1])
    n_edges = length(arm.circuit); ctl = buf.ctl
    total0 = total(w); exported = 0.0; maxerr = 0.0; deferred = 0; restarts = 0
    m = Metrics(); spores = SporeRec[]; vis_rec = NTuple{4,Int}[]
    steps = 0
    for s in 0:T_GEN-1
        nb = 0
        for i in 1:NS; w.C[i] != 0 && (nb += 1); end
        if nb == 0
            donor || break
            w = reset_world!(buf, env.dirs[1]); total0 = total(w); exported = 0.0; restarts += 1
        end
        cx, cy = torus_centroid(w)
        vis = vision(w.A, cx, cy)
        push!(vis_rec, vis)
        vu = arm.vision === :live ? vis : arm.vision === :off ? (0, 0, 0, 0) : arm.yoked.vis[mod(s + arm.yoked.shift, T_GEN)+1]
        inp = (vu[1], vu[2], vu[3], vu[4], intero(w))
        c = eval_circuit!(buf.x, arm.circuit, inp)
        nbody = 0
        for i in 1:NS
            w.C[i] == 0 && continue
            nbody += 1; x, y = xy(i)
            md, bv = ctl_of(cell_sector(torus_delta(Float64(x), cx), torus_delta(Float64(y), cy)), c)
            buf.md[i] = md; buf.bv[i] = bv
        end
        out = (c[1], c[2], c[3], c[4], c[5], 1, nbody)
        metrics_head!(m, w, env, s, cx, cy, inp, c); steps += 1
        ps = env.sites[s+1]
        for k in 1:9; buf.sources[k] = (ps[k], PATCH_AMT); end
        step!(w, buf.sources, ctl)
        kc_upkeep!(w, n_edges)
        sp = nothing
        if any(!=(0x00), w.C)
            sp, dfr = try_spore!(buf, w, n_edges, s)
            dfr && (deferred += 1)
            sp === nothing || (push!(spores, sp); exported += sp.cell_B[1]; exported += sp.cell_B[2]; exported += sp.cell_B[3])
        end
        err = abs(total(w) + exported - total0); maxerr = max(maxerr, err)
        err < 1e-9 || error("CONSERVATION: |total + exported - total0| = $err at step $s ($(arm.name))")
        metrics_post!(m, w)
        obs === nothing || obs(s, w, inp, out, sp)
    end
    return EpResult(arm.name, steps, spores, deferred, vis_rec, maxerr, m, world_digest(w), restarts)
end

# ================================================================ the deepcopy reference engine
function ref_kc!(w::World, n_edges::Int)
    n_edges == 0 && return w
    body = findall(!=(0x00), w.C)
    isempty(body) && return w
    cost = KC_LIFE * n_edges; share = cost / length(body); short = 0.0
    for i in body
        d = min(w.B[i], share); w.B[i] -= d; port_give!(w.port, d)
        d < share && (short += share - d)
    end
    if short > 0.0
        for i in body
            w.B[i] > 0.0 || continue
            d = min(w.B[i], short); w.B[i] -= d; port_give!(w.port, d); short -= d
            short <= 0.0 && break
        end
    end
    for i in body
        if w.B[i] < THETA_EXIST
            w.C[i] = 0; w.A[i] += w.B[i]; w.B[i] = 0.0; w.died += 1
        end
    end
    return w
end
function ref_centroid(w::World, body::Vector{Int})
    sxx = 0.0; syx = 0.0; sxy = 0.0; syy = 0.0
    for i in body
        x, y = xy(i)
        sxx += cos(2π * x / 24); syx += sin(2π * x / 24); sxy += cos(2π * y / 24); syy += sin(2π * y / 24)
    end
    ib = body[argmax(w.B[body])]                       # argmax returns the first maximum = the lowest site index
    cx = jshypot(sxx, syx) < 1e-12 ? Float64(xy(ib)[1]) : wrap24(mod(atan(syx, sxx) * 24 / (2π), 24.0))
    cy = jshypot(sxy, syy) < 1e-12 ? Float64(xy(ib)[2]) : wrap24(mod(atan(syy, sxy) * 24 / (2π), 24.0))
    return cx, cy
end
function ref_vision(w::World, cx::Float64, cy::Float64)
    sec = [Int[] for _ in 1:4]
    for i in 1:NS
        x, y = xy(i)
        dx = torus_delta(Float64(x), cx); dy = torus_delta(Float64(y), cy)
        1 <= max(abs(dx), abs(dy)) <= R_SENSE || continue
        push!(sec[sector4(dx, dy)], i)
    end
    a = zeros(4)
    for k in 1:4
        s = 0.0
        for i in sec[k]; s += w.A[i]; end
        a[k] = s / length(sec[k])
    end
    am = (a[1] + a[2] + a[3] + a[4]) / 4
    return (Int(a[1] > am), Int(a[2] > am), Int(a[3] > am), Int(a[4] > am))
end
function ref_intero(w::World, body::Vector{Int})
    s = 0.0
    for i in body; s += w.A[i]; end
    return Int(s / length(body) < INTERO_THETA_A)
end
function ref_spore(w::World, n_edges::Int, s::Int)
    S = select_spore_ref(w.C, w.B, w.nb4, n_edges)
    S === nothing && return (w, nothing, false)
    all(m -> port_exact(w.port.reservoir, m), creq_set(n_edges)) || return (w, nothing, true)
    w_cand = deepcopy(w)
    for i in S; w_cand.C[i] = 0x00; w_cand.B[i] = 0.0; end
    left = n_edges
    for i in findall(!=(0x00), w_cand.C)
        left == 0 && break
        u = min(q_units_fast(w.B[i]), left); left -= u
        w_cand.B[i] -= Float64(u) * P_EDGE
    end
    left == 0 || error("SETTLE-0: $left units left undebited")
    charged = Float64(n_edges) * P_EDGE
    port_give!(w_cand.port, charged)
    rec = SporeRec(s, S, rel_coords(S), (w.B[S[1]], w.B[S[2]], w.B[S[3]]), n_edges, charged)
    verify_settlement(w.A, w.B, w.C, (w.port.reservoir, w.port.outflow, w.port.inflow), w_cand, rec, n_edges)
    return (w_cand, rec, false)
end
function ref_fresh(d0)
    w = make_world(reservoir = RESERVOIR, spontaneous = false)
    for i in init_body_sites(d0); w.B[i] = port_take!(w.port, B_INIT); w.C[i] = 1; end
    return w
end

function run_episode_deepcopy_ref(env::Env, arm::Arm; donor::Bool = false, obs = nothing)
    validate_circuit(arm.circuit)
    w = ref_fresh(env.dirs[1])
    n_edges = length(arm.circuit)
    total0 = total(w); exported = 0.0; maxerr = 0.0; deferred = 0; restarts = 0
    m = Metrics(); spores = SporeRec[]; vis_rec = NTuple{4,Int}[]
    steps = 0
    for s in 0:T_GEN-1
        body = findall(!=(0x00), w.C)
        if isempty(body)
            donor || break
            w = ref_fresh(env.dirs[1]); total0 = total(w); exported = 0.0; restarts += 1
            body = findall(!=(0x00), w.C)
        end
        cx, cy = ref_centroid(w, body)
        vis = ref_vision(w, cx, cy)
        push!(vis_rec, vis)
        vu = arm.vision === :live ? vis : arm.vision === :off ? (0, 0, 0, 0) : arm.yoked.vis[mod(s + arm.yoked.shift, T_GEN)+1]
        inp = (vu[1], vu[2], vu[3], vu[4], ref_intero(w, body))
        c = eval_circuit!(zeros(Int, 14), arm.circuit, inp)
        mdd = Dict{Int,Bool}(); bdd = Dict{Int,Float64}()
        for i in body
            x, y = xy(i)
            mdd[i], bdd[i] = ctl_of(cell_sector(torus_delta(Float64(x), cx), torus_delta(Float64(y), cy)), c)
        end
        ctl = Ctl(bind = i -> bdd[i], may_divide = i -> mdd[i])
        out = (c[1], c[2], c[3], c[4], c[5], 1, length(body))
        metrics_head!(m, w, env, s, cx, cy, inp, c); steps += 1
        sources = [(i, PATCH_AMT) for i in env.sites[s+1]]
        w = deepcopy(w)
        step!(w, sources, ctl)
        ref_kc!(w, n_edges)
        sp = nothing
        if any(!=(0x00), w.C)
            w, sp, dfr = ref_spore(w, n_edges, s)
            dfr && (deferred += 1)
            sp === nothing || (push!(spores, sp); exported += sp.cell_B[1]; exported += sp.cell_B[2]; exported += sp.cell_B[3])
        end
        err = abs(total(w) + exported - total0); maxerr = max(maxerr, err)
        err < 1e-9 || error("CONSERVATION: |total + exported - total0| = $err at step $s ($(arm.name), ref)")
        metrics_post!(m, w)
        obs === nothing || obs(s, w, inp, out, sp)
    end
    return EpResult(arm.name, steps, spores, deferred, vis_rec, maxerr, m, world_digest(w), restarts)
end

# The YOKED-2D donor (§3.4): REF_TRACK with its own vision, restarted at the next head after a death; returns V_donor.
function make_donor(env::Env; buf::Union{Nothing,SimBuf} = nothing)
    arm = Arm("DONOR", REF_TRACK, :live)
    r = buf === nothing ? run_episode_deepcopy_ref(env, arm; donor = true) : run_episode!(buf, env, arm; donor = true)
    length(r.vis_rec) == T_GEN || error("DONOR: $(length(r.vis_rec)) heads")
    return r
end

end # module
