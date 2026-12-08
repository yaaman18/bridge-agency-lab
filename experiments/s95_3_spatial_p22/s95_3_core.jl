# S95-3 (Phase 2 redesign R2: P2-2 energy-paid conserved main-component translation M1 + strict EROSION = 0.02,
# INIT_OFFSET = 1) core: the isolated P22 environment, the 1-site conserved move with its independent 2400-bit gate, the
# 9-file + 2 new contract startup check, and two bit-identical engines on the unchanged s95_2b_core.jl / s95_0_core.jl.
# Spec: discussion/notes/D-S95-3-SPATIAL-REDESIGN.md (r1.1) §2, §3; Lean: formal/SpatialMoveConserved.lean;
# contracts: port_mapping_contract_p22.toml, species_aue_2d_p22.toml.
#
#   run_p22_episode!(buf, env, name, W_gen, n_cost, vision_mode, plast_mode; ...)      in-place (one P22 SimBuf reused)
#   run_p22_deepcopy_ref(env, name, W_gen, n_cost, vision_mode, plast_mode; ...)      reference (deepcopy every step)
# One step: head sensing -> control c -> (vx, vy) -> B_pre -> SC.step!(w, sources, SC.NOCTL) -> move_main_comp_conserved!
# -> SC.kc_upkeep! -> B_mid -> spore cut + 2400-bit settlement -> plasticity pair update -> conservation and diagnostics.
#
# Interpretation points fixed here (to be reviewed before freeze-s95-3-dev.txt):
#   (j1) coordinates: site(x, y) = y W + x + 1 (s95_0_core.jl:60-61); E = (+1, 0), W = (-1, 0), S = (0, +1), N = (0, -1)
#        (s95_0_core.jl:57 DIRS = core/matter.jl nb4 order; sector4 puts dx > 0 in E, dy > 0 in S). torus_shift_site(i, 1, 0)
#        == w.nb4[1, i] etc. is checked by dev_check.jl.
#   (j2) a step s is patch-static iff s >= 1 and centers[s + 1] == centers[s] (for make_env_p22: s % T_MOVE != 0). A pair of
#        steps (t - 1, t) enters N_consec_moves iff t is patch-static and both t - 1 and t carried out a move.
#   (j3) q256(B) is the largest u >= 0 with Float64 B - u/256 >= THETA_EXIST, bf(B) - bf(u/256) >= bf(THETA_EXIST) and
#        bf(B - u/256) == bf(B) - bf(u/256) (2400 bits).
#   (j4) the plasticity upkeep test (upkeep_paid_full_exact) reads the live B right before SC.kc_upkeep!, i.e. after the move.
#   (j5) the donor (YOKED-2D / YOKED-MOVE) records the commanded (vx, vy) of each head (not the realized move); a death restarts
#        the donor at the next head on a fresh P22 world (3 initial cells around (12, 12), RESERVOIR 2000.0, the same step's patch).
#   (j6) YOKED-MOVE and RAND-WALK replace (vx, vy) only (move_override_seq); the controller still runs and plasticity is :off.

module S953Core

using SHA
using TOML

include(joinpath(@__DIR__, "..", "s95_2b_lifetime_plasticity", "s95_2b_core.jl"))   # unchanged (sha256 checked below)
using .S952bCore
import .S952bCore: SC, S952Core, Lin30, lin_idx, eval_lin30, W_ZERO, N_PARAMS, N_OUT, N_IN, W_MAX, eval_lin30_vec,
                   eval_lin30_pert, quantize_dm, sum_live_B, exsum_live_B, upkeep_paid_full_exact, fade_toward_gen!,
                   fade_toward_gen, pair_update_delta, mod_from_diff, classify_post, draw_plast_pair, PlastStep, PlastEpResult,
                   K_HALF, K_PAIR, N_PAIRS, PLAST_END, A_PERT, OPS_STEP_PLAST, OPS_PER_STEP
const PB = S952bCore

export S952bCore, S952Core, SC, PB, Lin30, lin_idx, eval_lin30, W_ZERO, W_REF_TRACK_P22, EROSION_P22, INIT_OFFSET_P22,
       MOVE_COST_CELL, N_COST_CONT, N_COST_PLAST, N_COST_NOCTL, TAG, patch_centers_p22, make_env_p22, make_world_p22, P22Buf,
       patch_static, ctl_to_vel, find_main_component, torus_shift_site, q256, port_exact_256, two_pass_alloc, MoveRec,
       same_move, move_main_comp_conserved!, verify_move_settlement, MoveStats, P22Result, run_p22_episode!,
       run_p22_deepcopy_ref, run_r1_p21_in_p22_env!, build_p22_donor_seq, yoked_shift_p22, eval_immediate_reversal,
       reversal_count, verify_contracts!, check_p22_mapping_fields, check_p22_species_fields, size_bucket

# ================================================================ constants (§2.2, §2.3; == dev_predictions.toml [p22_params])
const EROSION_P22 = 0.02
const INIT_OFFSET_P22 = 1
const MOVE_COST_NUM = 1
const MOVE_COST_DEN = 256
const MOVE_COST_CELL = 1.0 / 256.0
const N_COST_CONT = 6
const N_COST_PLAST = 8
const N_COST_NOCTL = 4
const TAG = "S95-3"
const SPECIES_ID_P22 = "AUE-2D-Spatial-P22-MoveConserved"

const SHA_CORE_MATTER = PB.SHA_CORE_MATTER
const SHA_CORE_JSMATH = PB.SHA_CORE_JSMATH
const SHA_S95_0_CORE = PB.SHA_S95_0_CORE
const SHA_PORT_CONTRACT = PB.SHA_PORT_CONTRACT
const SHA_SPECIES_V1 = PB.SHA_SPECIES_V1
const SHA_S95_2_CORE = PB.SHA_S95_2_CORE
const SHA_SPECIES_P2B = PB.SHA_SPECIES_P2B
const SHA_S95_2B_CORE = "f5b3e4f74147833405c82fb3458ac11c571241ce4de98303c7b8c7b43261ab29"
const SHA_SPECIES_PLAST = "d6e521f1f1e01e5dfac0a7be4879197327d4f392b77f92b1a4078779ca21ab33"
const SHA_MAPPING_P22 = "9435f039fea583e0883d2a14dc512a9af654fe19db29b9890d96fa4e2e34ebf4"
const SHA_SPECIES_P22 = "d65b93452bed96a4cf7a06ad62db6b352e4fe2fa0c109270c454c7c082d194b8"

const LAB = normpath(joinpath(@__DIR__, "..", ".."))
const PATH_S95_2B_CORE = joinpath(LAB, "experiments", "s95_2b_lifetime_plasticity", "s95_2b_core.jl")
const PATH_SPECIES_PLAST = joinpath(LAB, "experiments", "s95_2b_lifetime_plasticity", "species_aue_2d_p2b_plast.toml")
const PATH_MAPPING_P22 = joinpath(@__DIR__, "port_mapping_contract_p22.toml")
const PATH_SPECIES_P22 = joinpath(@__DIR__, "species_aue_2d_p22.toml")
const UNCHANGED = ((PB.PATH_CORE_MATTER, SHA_CORE_MATTER), (PB.PATH_CORE_JSMATH, SHA_CORE_JSMATH),
                   (PB.PATH_S95_0_CORE, SHA_S95_0_CORE), (PB.PATH_PORT_CONTRACT, SHA_PORT_CONTRACT),
                   (PB.PATH_SPECIES_V1, SHA_SPECIES_V1), (PB.PATH_S95_2_CORE, SHA_S95_2_CORE),
                   (PB.PATH_SPECIES_P2B, SHA_SPECIES_P2B), (PATH_S95_2B_CORE, SHA_S95_2B_CORE),
                   (PATH_SPECIES_PLAST, SHA_SPECIES_PLAST))

# ================================================================ the startup contract check (§2.1)
const CONTRACTS_OK = Ref(false)
sha_file(p) = bytes2hex(open(sha256, p))
# The field checks of the new mapping contract, on a parsed Dict (tamper tests call this on edited copies).
function check_p22_mapping_fields(t::AbstractDict, old::AbstractDict)
    get(t, "schema", nothing) == "aue_2d_port_mapping_p22_v1" || error("CONTRACT: mapping schema")
    get(t, "species_id", nothing) == SPECIES_ID_P22 || error("CONTRACT: mapping species_id")
    get(t, "derived_from_mapping", nothing) == "experiments/s95_0_spatial_2d/port_mapping_contract.toml" ||
        error("CONTRACT: derived_from_mapping")
    get(t, "derived_from_mapping_sha256", nothing) == SHA_PORT_CONTRACT || error("CONTRACT: derived_from_mapping_sha256")
    get(t, "phenomenal_claim", nothing) == "not_certified" || error("CONTRACT: mapping phenomenal_claim")
    get(t, "read_timing", nothing) == old["read_timing"] == "step_head_before_matter_step" || error("CONTRACT: read_timing")
    (haskey(t, "inputs") && t["inputs"] == old["inputs"]) || error("CONTRACT: mapping inputs differ from the P2-1 contract")
    (haskey(t, "outputs") && t["outputs"] == old["outputs"]) || error("CONTRACT: mapping outputs differ from the P2-1 contract")
    m = get(t, "ctl_mapping_p22", nothing)
    m isa AbstractDict || error("CONTRACT: ctl_mapping_p22 missing")
    expect = Dict{String,Any}("matter_step_ctl" => "SC.NOCTL", "ctl_5_role" => "brake_hold_zero_velocity",
                              "vx_formula" => "ctl_5 == 1 ? 0 : (ctl_E - ctl_W)", "vy_formula" => "ctl_5 == 1 ? 0 : (ctl_S - ctl_N)",
                              "execution_order" => "after_matter_step_before_kc_upkeep",
                              "target_component" => "largest_4_connected_component_tiebreak_min_site_index",
                              "boundary_condition" => "torus_24x24_periodic_mod_24", "move_cost_cell_per_l1_num" => MOVE_COST_NUM,
                              "move_cost_cell_per_l1_den" => MOVE_COST_DEN, "settlement_precision_bits" => SC.BIGPREC,
                              "on_collision_or_shortfall_or_port_inexact" => "identity_zero_debit")
    Dict{String,Any}(m) == expect || error("CONTRACT: ctl_mapping_p22 fields")
    sort(collect(keys(t))) == sort(["schema", "species_id", "derived_from_mapping", "derived_from_mapping_sha256",
                                    "phenomenal_claim", "read_timing", "inputs", "outputs", "ctl_mapping_p22"]) ||
        error("CONTRACT: mapping top-level keys")
    return true
end
# The field checks of the new species, on a parsed Dict.
function check_p22_species_fields(t::AbstractDict, v1::AbstractDict; mapping_sha::String = SHA_MAPPING_P22)
    get(t, "species_id", nothing) == SPECIES_ID_P22 || error("CONTRACT: species_id $(get(t, "species_id", nothing))")
    get(t, "spec_version", nothing) == "0.4.0" || error("CONTRACT: spec_version")
    get(t, "derived_from", nothing) == PB.SPECIES_ID_PLAST || error("CONTRACT: derived_from")
    get(t, "derived_from_sha256", nothing) == SHA_SPECIES_PLAST || error("CONTRACT: derived_from_sha256")
    get(t, "mapping_spec_hash", nothing) == SHA_MAPPING_P22 == mapping_sha || error("CONTRACT: mapping_spec_hash")
    get(t, "allowed_organ_types", nothing) == ["spatial_p22_cont_lin30", "spatial_p22_cont_lin30_plast3f"] ||
        error("CONTRACT: allowed_organ_types")
    get(t, "phenomenal_claim", nothing) == "not_certified" || error("CONTRACT: phenomenal_claim")
    for k in ("ports", "budget", "dormancy", "substrate", "individual_boundary", "phenomenal_claim")
        haskey(t, k) && get(t, k, nothing) == v1[k] || error("CONTRACT: $k differs from species_aue_2d.toml")
    end
    get(t["budget"], "ops_per_step", nothing) == OPS_PER_STEP || error("CONTRACT: ops_per_step != $OPS_PER_STEP")
    return true
end
function verify_contracts!(; mapping_path::String = PATH_MAPPING_P22, species_path::String = PATH_SPECIES_P22,
                           expected_mapping_sha::String = SHA_MAPPING_P22, expected_species_sha::String = SHA_SPECIES_P22)
    CONTRACTS_OK[] = false
    for (p, h) in UNCHANGED
        sha_file(p) == h || error("CONTRACT: sha256($(relpath(p, LAB))) != $h")
    end
    PB.verify_contracts!(; expected_plast_sha = SHA_SPECIES_PLAST, plast_path = PATH_SPECIES_PLAST)   # S95-2 / S95-2b fields
    ms = sha_file(mapping_path)
    ms == expected_mapping_sha == SHA_MAPPING_P22 || error("CONTRACT: sha256(port_mapping_contract_p22.toml) $ms != $SHA_MAPPING_P22")
    ss = sha_file(species_path)
    ss == expected_species_sha == SHA_SPECIES_P22 || error("CONTRACT: sha256(species_aue_2d_p22.toml) $ss != $SHA_SPECIES_P22")
    check_p22_mapping_fields(TOML.parsefile(mapping_path), TOML.parsefile(PB.PATH_PORT_CONTRACT))
    check_p22_species_fields(TOML.parsefile(species_path), TOML.parsefile(PB.PATH_SPECIES_V1); mapping_sha = ms)
    CONTRACTS_OK[] = true
    return true
end

# ================================================================ the isolated P22 environment (§2.2)
# s95_0_core.jl patch_centers with INIT_OFFSET replaced by INIT_OFFSET_P22 (s95_0_core.jl unchanged).
function patch_centers_p22(dirs::NTuple{4,Int})::Vector{NTuple{2,Int}}
    dx0, dy0 = SC.DIRS[dirs[1]]
    px = mod(12 + INIT_OFFSET_P22 * dx0, SC.WW); py = mod(12 + INIT_OFFSET_P22 * dy0, SC.HH)
    cs = Vector{NTuple{2,Int}}(undef, SC.T_GEN); cs[1] = (px, py); moves = 0
    for s in 1:SC.T_GEN-1
        if s % SC.T_MOVE == 0
            dx, dy = SC.DIRS[dirs[s ÷ SC.T_SEG + 1]]
            px = mod(px + dx, SC.WW); py = mod(py + dy, SC.HH); moves += 1
        end
        cs[s+1] = (px, py)
    end
    moves == 49 || error("PATCH: $moves moves, expected 49")
    return cs
end
function make_env_p22(seed::Integer, g::Integer)
    dirs = SC.patch_dirs(seed, g); cs = patch_centers_p22(dirs)
    return SC.Env(Int(seed), Int(g), dirs, cs, [SC.patch_sites(c) for c in cs])
end
# Step s is patch-static iff the patch of step s is the patch of step s - 1 (s >= 1); for make_env_p22: s % T_MOVE != 0.
patch_static(env::SC.Env, s::Integer) = s >= 1 && env.centers[s+1] == env.centers[s]
make_world_p22(; reservoir = SC.RESERVOIR) = SC.make_world(; reservoir = reservoir, spontaneous = false, EROSION = EROSION_P22)
# The S95-0 SimBuf with its World replaced by a P22 World (SC.reset_world! keeps w.p).
function P22Buf()
    buf = SC.SimBuf()
    buf.w = make_world_p22()
    buf.w.p.EROSION == EROSION_P22 || error("P22: EROSION not set")
    return buf
end
function ref_fresh_p22(d0)
    w = make_world_p22()
    for i in SC.init_body_sites(d0); w.B[i] = SC.port_take!(w.port, SC.B_INIT); w.C[i] = 1; end
    return w
end

# ================================================================ control (§2.3.1)
const W_REF_TRACK_P22 = let v = zeros(Int16, N_PARAMS)
    for d in 1:4; v[lin_idx(d, d)] = Int16(256); v[lin_idx(d, 6)] = Int16(-128); end
    Tuple(v)::Lin30
end
ctl_to_vel(c::NTuple{5,Int})::NTuple{2,Int} = c[5] == 1 ? (0, 0) : (c[1] - c[2], c[3] - c[4])

# ================================================================ geometry (j1)
function torus_shift_site(i::Integer, vx::Integer, vy::Integer)::Int
    x, y = SC.xy(i)
    return SC.site(x + vx, y + vy)                          # site() wraps mod 24 on both axes
end
# 4-connected components of body = {C != 0} on the torus; the main one is the largest, ties to the smallest minimum site.
# Returns (comp_main sorted ascending, n_components).
function find_main_component(w::SC.World)
    C = w.C; seen = falses(SC.NS); best = Int[]; nc = 0
    for i in 1:SC.NS                                          # components are discovered by ascending minimum site
        (C[i] != 0 && !seen[i]) || continue
        nc += 1; comp = [i]; seen[i] = true; head = 1
        while head <= length(comp)
            u = comp[head]; head += 1
            for m in 1:4
                v = w.nb4[m, u]
                (C[v] != 0 && !seen[v]) && (seen[v] = true; push!(comp, v))
            end
        end
        length(comp) > length(best) && (best = comp)          # strict: an equal size keeps the earlier (smaller minimum)
    end
    return (sort!(best), nc)
end
size_bucket(n::Integer) = n <= 4 ? 1 : n <= 8 ? 2 : 3

# ================================================================ 2400-bit move arithmetic (j3)
function q256(B::Float64)::Int
    ok(u) = begin
        d = Float64(u) / 256.0
        rest = SC.sub_d!(SC.sub_d!(SC.bf(B), SC.THETA_EXIST), d)                 # B - THETA - u/256, exact
        rest >= 0 && B - d >= SC.THETA_EXIST && SC.bf(B - d) == SC.sub_d!(SC.bf(B), d)
    end
    ok(0) || return 0
    u = max(0, floor(Int, (B - SC.THETA_EXIST) * 256.0))
    while u > 0 && !ok(u); u -= 1; end
    while ok(u + 1); u += 1; end
    return u
end
function port_exact_256(r::Float64, need_units::Integer)::Bool
    x = Float64(need_units) / 256.0
    d = SC.sub_d!(SC.bf(r + x), r); SC.prec_ok(d)
    return d == SC.bf(x)
end
# The 2-pass allocation over comp (ascending): pass 1 min(q, l1), pass 2 the rest from the lowest site up.
function two_pass_alloc(q::Vector{Int}, l1::Int, need::Int)::Vector{Int}
    u = [min(qk, l1) for qk in q]
    rem = need - sum(u; init = 0)
    rem >= 0 || error("MOVE-ALLOC: pass 1 exceeds need")
    for k in eachindex(q)
        rem == 0 && break
        t = min(q[k] - u[k], rem); u[k] += t; rem -= t
    end
    rem == 0 || error("MOVE-ALLOC: $rem units left")
    return u
end

# ================================================================ the move record and the independent gate (§2.3.2)
struct MoveRec
    status::Symbol            # :idle, :blocked_collision, :blocked_energy, :blocked_port, :moved
    vel::NTuple{2,Int}
    ncomp::Int
    comp::Vector{Int}         # comp_main (ascending)
    u::Vector{Int}            # units paid per comp site (empty unless :moved)
    need::Int                 # l1 |comp_main| (0 when idle)
end
same_move(a::MoveRec, b::MoveRec) = a.status === b.status && a.vel == b.vel && a.ncomp == b.ncomp && a.comp == b.comp &&
                                    a.u == b.u && a.need == b.need

# The independent gate (2400 bits, zero tolerance) on the pre-state copies and the post-state w.
function verify_move_settlement(preA, preB, preC, pre_port::NTuple{3,Float64}, w::SC.World, comp::Vector{Int}, vx::Int, vy::Int,
                                u::Vector{Int}, need::Int)
    l1 = abs(vx) + abs(vy)
    (l1 >= 1 && !isempty(comp) && length(u) == length(comp) && need == l1 * length(comp)) || error("MOVE-0: malformed record")
    # independent recomputation of comp_main, the target set and the allocation (Set / Dict based)
    comps = SC.ref_components(preC, w.nb4)
    mx = maximum(length, comps)
    main = sort(first(sort([c for c in comps if length(c) == mx]; by = minimum)))
    main == comp || error("MOVE-0: comp $(comp) is not the independent main component $(main)")
    tgt = Dict(i => SC.site(SC.xy(i)[1] + vx, SC.xy(i)[2] + vy) for i in comp)
    cset0 = Set(comp)
    others = Set(i for i in 1:SC.NS if preC[i] != 0 && !(i in cset0))
    any(j -> j in others, values(tgt)) && error("MOVE-0: target overlaps another component")
    qd = Dict(i => q256(preB[i]) for i in comp)
    u_ref = Dict{Int,Int}(); rem = need
    for i in comp; u_ref[i] = min(qd[i], l1); rem -= u_ref[i]; end
    for i in comp; t = min(qd[i] - u_ref[i], rem); u_ref[i] += t; rem -= t; end
    rem == 0 || error("MOVE-0: the independent allocation leaves $rem units")
    all(k -> u[k] == u_ref[comp[k]], eachindex(comp)) || error("MOVE-0: allocation $(u) != independent $([u_ref[i] for i in comp])")
    x_need = SC.bf(Float64(need) / 256.0)
    # (1) per-cell debit and (2) the total debit
    debit = SC.bf(0.0)
    for (k, i) in enumerate(comp)
        d = SC.sub_d!(SC.bf(preB[i]), w.B[tgt[i]]); SC.prec_ok(d)
        d == SC.bf(Float64(u[k]) / 256.0) || error("MOVE-1: cell $i debit $(Float64(d)) != u = $(u[k]) / 256")
        SC.add!(debit, d)
    end
    SC.prec_ok(debit, x_need)
    debit == x_need || error("MOVE-2: total debit $(Float64(debit)) != need $need / 256")
    # (3) the port increase
    inc = SC.sub_d!(SC.bf(w.port.reservoir), pre_port[1]); SC.prec_ok(inc)
    inc == x_need || error("MOVE-3: port increase $(Float64(inc)) != need $need / 256")
    w.port.inflow === pre_port[3] || error("MOVE-3: port inflow changed")
    w.port.outflow === pre_port[2] + Float64(need) / 256.0 || error("MOVE-3: port outflow")
    # (4) total matter
    lhs = SC.exsum(w.A); SC.add!(lhs, SC.exsum(w.B)); SC.add_d!(lhs, w.port.reservoir)
    rhs = SC.exsum(preA); SC.add!(rhs, SC.exsum(preB)); SC.add_d!(rhs, pre_port[1])
    SC.prec_ok(lhs, rhs)
    lhs == rhs || error("MOVE-4: total matter changed (exact difference $(Float64(lhs) - Float64(rhs)))")
    # (5) existence of every moved cell
    for i in comp
        (w.C[tgt[i]] == preC[i] && SC.bf(w.B[tgt[i]]) >= SC.bf(SC.THETA_EXIST)) || error("MOVE-5: moved cell $i -> $(tgt[i])")
    end
    # (6) the vacated sites cleared, every other site bit-identical, A bit-identical everywhere
    tset = Set(values(tgt)); cset = Set(comp)
    for j in 1:SC.NS
        reinterpret(UInt64, w.A[j]) == reinterpret(UInt64, preA[j]) || error("MOVE-6: A[$j] changed")
        j in tset && continue
        if j in cset
            (w.C[j] == 0x00 && w.B[j] === 0.0) || error("MOVE-6: vacated site $j not cleared")
        else
            (w.C[j] == preC[j] && reinterpret(UInt64, w.B[j]) == reinterpret(UInt64, preB[j])) || error("MOVE-6: site $j changed")
        end
    end
    return :ok
end

# ================================================================ the move (in place on w; §2.3.2)
# tamper_fn(w, u, comp) (tests only) runs after the move and before the gate.
function move_main_comp_conserved!(w::SC.World, vx::Int, vy::Int; tamper_fn = nothing, verify::Bool = true)
    (vx in (-1, 0, 1) && vy in (-1, 0, 1)) || error("MOVE: velocity ($vx, $vy)")
    comp, nc = find_main_component(w)
    l1 = abs(vx) + abs(vy)
    (l1 == 0 || isempty(comp)) && return MoveRec(:idle, (vx, vy), nc, comp, Int[], 0)
    need = l1 * length(comp)
    inc = falses(SC.NS); for i in comp; inc[i] = true; end
    tg = [torus_shift_site(i, vx, vy) for i in comp]
    for j in tg
        (w.C[j] != 0 && !inc[j]) && return MoveRec(:blocked_collision, (vx, vy), nc, comp, Int[], need)
    end
    q = [q256(w.B[i]) for i in comp]
    sum(q) < need && return MoveRec(:blocked_energy, (vx, vy), nc, comp, Int[], need)
    port_exact_256(w.port.reservoir, need) || return MoveRec(:blocked_port, (vx, vy), nc, comp, Int[], need)
    u = two_pass_alloc(q, l1, need)
    preA = copy(w.A); preB = copy(w.B); preC = copy(w.C); pre_port = (w.port.reservoir, w.port.outflow, w.port.inflow)
    cv = [w.C[i] for i in comp]
    bv = [w.B[i] - Float64(u[k]) / 256.0 for (k, i) in enumerate(comp)]
    SC.port_give!(w.port, Float64(need) / 256.0)
    for i in comp; w.C[i] = 0x00; w.B[i] = 0.0; end
    for k in eachindex(comp); w.C[tg[k]] = cv[k]; w.B[tg[k]] = bv[k]; end
    tamper_fn === nothing || tamper_fn(w, u, comp)
    verify && verify_move_settlement(preA, preB, preC, pre_port, w, comp, vx, vy, u, need)
    return MoveRec(:moved, (vx, vy), nc, comp, u, need)
end

# The reference move: Set-based components and a deepcopy of the World; returns (w_new, rec).
function ref_move(w::SC.World, vx::Int, vy::Int)
    comps = SC.ref_components(w.C, w.nb4)
    nc = length(comps)
    comp = Int[]
    for c in comps                                            # ref_components returns them by ascending minimum site
        length(c) > length(comp) && (comp = c)
    end
    l1 = abs(vx) + abs(vy)
    (l1 == 0 || isempty(comp)) && return (w, MoveRec(:idle, (vx, vy), nc, comp, Int[], 0))
    need = l1 * length(comp)
    cs = Set(comp)
    tgt = [SC.site(SC.xy(i)[1] + vx, SC.xy(i)[2] + vy) for i in comp]
    any(j -> w.C[j] != 0 && !(j in cs), tgt) && return (w, MoveRec(:blocked_collision, (vx, vy), nc, comp, Int[], need))
    q = Dict(i => q256(w.B[i]) for i in comp)
    sum(values(q)) < need && return (w, MoveRec(:blocked_energy, (vx, vy), nc, comp, Int[], need))
    port_exact_256(w.port.reservoir, need) || return (w, MoveRec(:blocked_port, (vx, vy), nc, comp, Int[], need))
    ud = Dict{Int,Int}(); rem = need
    for i in comp; ud[i] = min(q[i], l1); rem -= ud[i]; end
    for i in comp; t = min(q[i] - ud[i], rem); ud[i] += t; rem -= t; end
    rem == 0 || error("MOVE-ALLOC: $rem units left (ref)")
    w2 = deepcopy(w)
    for i in comp; w2.C[i] = 0x00; w2.B[i] = 0.0; end
    for (k, i) in enumerate(comp); w2.C[tgt[k]] = w.C[i]; w2.B[tgt[k]] = w.B[i] - Float64(ud[i]) / 256.0; end
    SC.port_give!(w2.port, Float64(need) / 256.0)
    u = [ud[i] for i in comp]
    verify_move_settlement(w.A, w.B, w.C, (w.port.reservoir, w.port.outflow, w.port.inflow), w2, comp, vx, vy, u, need)
    return (w2, MoveRec(:moved, (vx, vy), nc, comp, u, need))
end

# ================================================================ move diagnostics (shared by both engines; reads only)
mutable struct MoveStats
    heads::Int
    cmd::Int                       # heads with (vx, vy) != (0, 0)
    moves::Int
    blocked_collision::Int
    blocked_energy::Int
    blocked_port::Int
    idle::Int
    total_units::Int               # sum of need over the moves (x 1/256 mu)
    multi_comp_steps::Int          # steps with > 1 component after step!
    bucket_cmd::Vector{Int}        # size buckets (<= 4, 5..8, >= 9) of comp_main on commanded steps
    bucket_moved::Vector{Int}
    bucket_coll::Vector{Int}
    bucket_energy::Vector{Int}
    bucket_port::Vector{Int}
    n_consec_moves::Int            # (j2)
    n_rev::Int
    ctl_on::Vector{Int}            # ctl_E, ctl_W, ctl_S, ctl_N, ctl_5 = 1 counts over the heads
    prev_moved::Bool
    prev_vel::NTuple{2,Int}
    prev_s::Int
end
MoveStats() = MoveStats(0, 0, 0, 0, 0, 0, 0, 0, 0, zeros(Int, 3), zeros(Int, 3), zeros(Int, 3), zeros(Int, 3), zeros(Int, 3),
                        0, 0, zeros(Int, 5), false, (0, 0), -2)
function movestats!(ms::MoveStats, env::SC.Env, s::Int, c::NTuple{5,Int}, rec::MoveRec)
    ms.heads += 1
    for k in 1:5; ms.ctl_on[k] += c[k]; end
    rec.ncomp > 1 && (ms.multi_comp_steps += 1)
    moved = rec.status === :moved
    if rec.vel != (0, 0)
        ms.cmd += 1
        if !isempty(rec.comp)
            b = size_bucket(length(rec.comp)); ms.bucket_cmd[b] += 1
            rec.status === :moved && (ms.bucket_moved[b] += 1)
            rec.status === :blocked_collision && (ms.bucket_coll[b] += 1)
            rec.status === :blocked_energy && (ms.bucket_energy[b] += 1)
            rec.status === :blocked_port && (ms.bucket_port[b] += 1)
        end
    end
    rec.status === :idle && (ms.idle += 1)
    rec.status === :blocked_collision && (ms.blocked_collision += 1)
    rec.status === :blocked_energy && (ms.blocked_energy += 1)
    rec.status === :blocked_port && (ms.blocked_port += 1)
    if moved
        ms.moves += 1; ms.total_units += rec.need
        if ms.prev_moved && ms.prev_s == s - 1 && patch_static(env, s)
            ms.n_consec_moves += 1
            rec.vel == (-ms.prev_vel[1], -ms.prev_vel[2]) && (ms.n_rev += 1)
        end
    end
    ms.prev_moved = moved; ms.prev_vel = rec.vel; ms.prev_s = s
    return ms
end
# The immediate reversal rate; N_consec_moves == 0 cannot be evaluated (excluded from the < 0.10 dismissal).
eval_immediate_reversal(n_consec_moves::Integer, n_rev::Integer) =
    n_consec_moves == 0 ? :na_zero_consec_moves : (0 <= n_rev <= n_consec_moves ? n_rev / n_consec_moves : error("REV: $n_rev > $n_consec_moves"))
# The same count from per-step records (s, static, moved, vel), for the hand recomputation in dev_check.jl.
function reversal_count(recs)
    n = 0; r = 0
    for k in 2:length(recs)
        (s0, _, m0, v0) = recs[k-1]; (s1, st1, m1, v1) = recs[k]
        (s1 == s0 + 1 && st1 && m0 && m1) || continue
        n += 1; v1 == (-v0[1], -v0[2]) && (r += 1)
    end
    return (n, r)
end

struct P22Result
    pr::PlastEpResult
    ms::MoveStats
    vel_cmd::Vector{NTuple{2,Int}}      # commanded (vx, vy) of each head (before any override)
    vel_used::Vector{NTuple{2,Int}}     # (vx, vy) passed to the move
    restarts::Int
end
P22Result(pr, ms, vc, vu) = P22Result(pr, ms, vc, vu, pr.ep.restarts)

# ================================================================ engines
const PLAST_MODES = (:live, :yoked_mod, :pert_only, :off)
function check_args_p22(W_gen, n_cost, vision_mode, plast_mode, yoked, mod_replay, move_override_seq, donor)
    PB.check_args(W_gen, n_cost, vision_mode, plast_mode, yoked, mod_replay)
    if move_override_seq !== nothing
        (move_override_seq isa Vector{NTuple{2,Int}} && length(move_override_seq) == SC.T_GEN) ||
            error("ENGINE: move_override_seq must be a Vector{NTuple{2,Int}} of length $(SC.T_GEN)")
        all(v -> v[1] in (-1, 0, 1) && v[2] in (-1, 0, 1), move_override_seq) || error("ENGINE: move_override_seq entries")
        plast_mode === :off || error("ENGINE: move_override_seq only with plast_mode :off")
    end
    donor && plast_mode !== :off && error("ENGINE: donor only with plast_mode :off")
    return true
end

function run_p22_episode!(buf::SC.SimBuf, env::SC.Env, name::String, W_gen::Lin30, n_cost::Int, vision_mode::Symbol,
                          plast_mode::Symbol; seed = env.seed, g = env.g, slot = 1, yoked = nothing, mod_replay = nothing,
                          move_override_seq = nothing, donor::Bool = false, force_init_body_fn = nothing, obs = nothing)
    check_args_p22(W_gen, n_cost, vision_mode, plast_mode, yoked, mod_replay, move_override_seq, donor)
    buf.w.p.EROSION == EROSION_P22 || error("ENGINE: the buffer World is not a P22 World (use P22Buf())")
    w = SC.reset_world!(buf, env.dirs[1])
    force_init_body_fn === nothing || force_init_body_fn(w)
    total0 = SC.total(w); exported = 0.0; maxerr = 0.0; deferred = 0; restarts = 0
    m = SC.Metrics(); ms = MoveStats(); spores = SC.SporeRec[]; vis_rec = NTuple{4,Int}[]
    vel_cmd = NTuple{2,Int}[]; vel_used = NTuple{2,Int}[]
    steps = 0
    plast = plast_mode !== :off
    W = collect(W_gen)::Vector{Int16}
    mod_seq = zeros(Int, N_PAIRS); pair_diffs = zeros(Int64, N_PAIRS); elig = zeros(Bool, N_PAIRS)
    ostar_rec = zeros(Int, N_PAIRS); sigma_rec = zeros(Int, N_PAIRS); last_upd = fill(-1, N_OUT)
    applied = 0; n_upd = 0; n_fade = 0; n_skip = 0; kc_deaths = 0
    p = -1; o_star = 0; sigma = 0; x0 = (0, 0, 0, 0, 0, 0); d1 = 0; d2 = 0; M1 = Int64(0); M2 = Int64(0)
    pu = true; pb = true
    for s in 0:SC.T_GEN-1
        nb = 0
        for i in 1:SC.NS; w.C[i] != 0 && (nb += 1); end
        if nb == 0
            donor || break
            w = SC.reset_world!(buf, env.dirs[1]); total0 = SC.total(w); exported = 0.0; restarts += 1
        end
        cx, cy = SC.torus_centroid(w)
        vis = SC.vision(w.A, cx, cy)
        push!(vis_rec, vis)
        vu = S952Core.pick_vis(vision_mode, vis, yoked, s)
        inp = (vu[1], vu[2], vu[3], vu[4], SC.intero(w))
        in_pair = plast && s < PLAST_END
        if in_pair && s % K_PAIR == 0
            p = s ÷ K_PAIR
            x0 = (inp[1], inp[2], inp[3], inp[4], inp[5], 1)
            o_star, sigma = draw_plast_pair(seed, g, slot, p; tag_prefix = TAG)
            ostar_rec[p+1] = o_star; sigma_rec[p+1] = sigma
            d1 = 0; d2 = 0; M1 = Int64(0); M2 = Int64(0); pu = true; pb = true
        end
        _, c_det = eval_lin30_vec(W, inp)
        phase = 0; dc = 0
        if in_pair
            phase = s % K_PAIR < K_HALF ? 1 : 2
            cur_sign = phase == 1 ? sigma : -sigma
            c, dc = eval_lin30_pert(W, inp, o_star, cur_sign * A_PERT)
            phase == 1 ? (d1 += dc) : (d2 += dc)
        else
            c = c_det
        end
        S952Core.check_head(inp, c)
        vc = ctl_to_vel(c); push!(vel_cmd, vc)
        vel = move_override_seq === nothing ? vc : move_override_seq[s+1]; push!(vel_used, vel)
        out = (c[1], c[2], c[3], c[4], c[5], 1, nb == 0 ? count(!=(0x00), w.C) : nb)
        SC.metrics_head!(m, w, env, s, cx, cy, inp, c); steps += 1
        ps = env.sites[s+1]
        for k in 1:9; buf.sources[k] = (ps[k], SC.PATCH_AMT); end
        B_pre = sum_live_B(w)
        SC.step!(w, buf.sources, SC.NOCTL)
        mv = move_main_comp_conserved!(w, vel[1], vel[2])
        B_pre_kc = exsum_live_B(w); died_before_kc = w.died
        SC.kc_upkeep!(w, n_cost)
        alive_post = any(!=(0x00), w.C)
        upkeep_ok = upkeep_paid_full_exact(B_pre_kc, n_cost)
        kd = w.died - died_before_kc; kc_deaths += kd
        budget_ok = OPS_STEP_PLAST <= OPS_PER_STEP
        dm_q = Int64(0)
        if in_pair
            B_mid = sum_live_B(w)
            dm_q = quantize_dm(B_mid - B_pre)
            phase == 1 ? (M1 += dm_q) : (M2 += dm_q)
        end
        sp = nothing
        if alive_post
            sp, dfr = SC.try_spore!(buf, w, n_cost, s)
            dfr && (deferred += 1)
            sp === nothing || (push!(spores, sp); exported += sp.cell_B[1]; exported += sp.cell_B[2]; exported += sp.cell_B[3])
        end
        action = classify_post(alive_post, plast, upkeep_ok, budget_ok)
        if action === :faded_on_upkeep_shortfall
            pu = false; fade_toward_gen!(W, W_gen); n_fade += 1
        elseif action === :skipped_on_budget
            pb = false; n_skip += 1
        end
        mod_sign = 0; pair_end = false; upd_now = false
        if in_pair && s % K_PAIR == K_PAIR - 1 && alive_post
            pair_end = true
            diff = M1 - M2
            mod_sign = plast_mode === :live ? mod_from_diff(diff) : plast_mode === :yoked_mod ? mod_replay[p+1] : 0
            mod_seq[p+1] = mod_sign; pair_diffs[p+1] = diff; elig[p+1] = (d1 - d2 != 0); applied += 1
            if pu && pb && mod_sign != 0
                for j in 1:N_IN
                    k = lin_idx(o_star, j)
                    W[k] = Int16(clamp(Int(W[k]) + pair_update_delta(mod_sign, x0[j], d1, d2), -Int(W_MAX), Int(W_MAX)))
                end
                last_upd[o_star] = p; n_upd += 1; upd_now = true
            end
        end
        err = abs(SC.total(w) + exported - total0); maxerr = max(maxerr, err)
        err < 1e-9 || error("CONSERVATION: |total + exported - total0| = $err at step $s ($name)")
        SC.metrics_post!(m, w)
        movestats!(ms, env, s, c, mv)
        if obs !== nothing
            pst = PlastStep(action, Tuple(W)::Lin30, in_pair ? p : -1, phase, in_pair ? o_star : 0, in_pair ? sigma : 0,
                            in_pair ? x0 : (0, 0, 0, 0, 0, 0), in_pair ? d1 : 0, in_pair ? d2 : 0, in_pair ? M1 : Int64(0),
                            in_pair ? M2 : Int64(0), dc, dm_q, c_det, upkeep_ok, budget_ok, plast ? pu : true, plast ? pb : true,
                            kd, mod_sign, pair_end, upd_now, n_fade, n_skip, n_upd, applied, kc_deaths)
            obs(s, w, inp, out, sp, mv, pst)
        end
    end
    ep = SC.EpResult(name, steps, spores, deferred, vis_rec, maxerr, m, SC.world_digest(w), restarts)
    pr = PB.make_result(ep, W_gen, Tuple(W)::Lin30, mod_seq, pair_diffs, elig, ostar_rec, sigma_rec, applied, n_upd, n_fade,
                        n_skip, kc_deaths, last_upd)
    return P22Result(pr, ms, vel_cmd, vel_used)
end

# The reference: a fresh deepcopy of the World every step, the body by findall, the move by ref_move (Set / Dict based), W_soma
# an immutable tuple rebuilt on every change, the perturbed row recomputed by hand, the B sums by foldl / SC.exsum.
function run_p22_deepcopy_ref(env::SC.Env, name::String, W_gen::Lin30, n_cost::Int, vision_mode::Symbol, plast_mode::Symbol;
                              seed = env.seed, g = env.g, slot = 1, yoked = nothing, mod_replay = nothing,
                              move_override_seq = nothing, donor::Bool = false, force_init_body_fn = nothing, obs = nothing)
    check_args_p22(W_gen, n_cost, vision_mode, plast_mode, yoked, mod_replay, move_override_seq, donor)
    w = ref_fresh_p22(env.dirs[1])
    force_init_body_fn === nothing || force_init_body_fn(w)
    total0 = SC.total(w); exported = 0.0; maxerr = 0.0; deferred = 0; restarts = 0
    m = SC.Metrics(); ms = MoveStats(); spores = SC.SporeRec[]; vis_rec = NTuple{4,Int}[]
    vel_cmd = NTuple{2,Int}[]; vel_used = NTuple{2,Int}[]
    steps = 0
    plast = plast_mode !== :off
    Ws = W_gen
    mod_seq = zeros(Int, N_PAIRS); pair_diffs = zeros(Int64, N_PAIRS); elig = zeros(Bool, N_PAIRS)
    ostar_rec = zeros(Int, N_PAIRS); sigma_rec = zeros(Int, N_PAIRS); last_upd = fill(-1, N_OUT)
    cnt = Dict(:applied => 0, :upd => 0, :fade => 0, :skip => 0, :kcd => 0)
    pr = Dict{Symbol,Any}(:p => -1, :o => 0, :sigma => 0, :x0 => (0, 0, 0, 0, 0, 0), :d1 => 0, :d2 => 0,
                          :M1 => Int64(0), :M2 => Int64(0), :pu => true, :pb => true)
    for s in 0:SC.T_GEN-1
        body = findall(!=(0x00), w.C)
        if isempty(body)
            donor || break
            w = ref_fresh_p22(env.dirs[1]); total0 = SC.total(w); exported = 0.0; restarts += 1
            body = findall(!=(0x00), w.C)
        end
        cx, cy = SC.ref_centroid(w, body)
        vis = SC.ref_vision(w, cx, cy)
        push!(vis_rec, vis)
        vu = S952Core.pick_vis(vision_mode, vis, yoked, s)
        inp = (vu[1], vu[2], vu[3], vu[4], SC.ref_intero(w, body))
        in_pair = plast && s < K_PAIR * N_PAIRS
        if in_pair && mod(s, K_PAIR) == 0
            pp = div(s, K_PAIR)
            o, sg = draw_plast_pair(seed, g, slot, pp; tag_prefix = TAG)
            pr[:p] = pp; pr[:o] = o; pr[:sigma] = sg; pr[:x0] = (inp..., 1)
            pr[:d1] = 0; pr[:d2] = 0; pr[:M1] = Int64(0); pr[:M2] = Int64(0); pr[:pu] = true; pr[:pb] = true
            ostar_rec[pp+1] = o; sigma_rec[pp+1] = sg
        end
        c_det = eval_lin30(Ws, inp)
        phase = 0; dc = 0
        if in_pair
            phase = mod(s, K_PAIR) <= K_HALF - 1 ? 1 : 2
            o = pr[:o]
            pert = (phase == 1 ? pr[:sigma] : -pr[:sigma]) * 64
            zo = sum(Int64(Ws[lin_idx(o, j)]) * Int64(j <= 5 ? inp[j] : 1) for j in 1:6) + pert
            co = o <= 4 ? (zo >= 0 ? 1 : 0) : (zo > 0 ? 1 : 0)
            c = Tuple(k == o ? co : c_det[k] for k in 1:5)::NTuple{5,Int}
            dc = co - c_det[o]
            phase == 1 ? (pr[:d1] += dc) : (pr[:d2] += dc)
        else
            c = c_det
        end
        S952Core.check_head(inp, c)
        vc = c[5] == 1 ? (0, 0) : (c[1] - c[2], c[3] - c[4]); push!(vel_cmd, vc)
        vel = move_override_seq === nothing ? vc : move_override_seq[s+1]; push!(vel_used, vel)
        out = (c[1], c[2], c[3], c[4], c[5], 1, length(body))
        SC.metrics_head!(m, w, env, s, cx, cy, inp, c); steps += 1
        sources = [(i, SC.PATCH_AMT) for i in env.sites[s+1]]
        B_pre = foldl(+, (w.B[i] for i in findall(!=(0x00), w.C)); init = 0.0)
        w = deepcopy(w)
        SC.step!(w, sources, SC.NOCTL)
        w, mv = ref_move(w, vel[1], vel[2])
        lb = findall(!=(0x00), w.C)
        B_pre_kc = SC.exsum(w.B[lb]); died0 = w.died
        SC.ref_kc!(w, n_cost)
        alive_post = !isempty(findall(!=(0x00), w.C))
        upkeep_ok = B_pre_kc >= SC.bf(SC.KC_LIFE * n_cost)
        kd = w.died - died0; cnt[:kcd] += kd
        budget_ok = OPS_STEP_PLAST <= 10000
        dm_q = Int64(0)
        if in_pair
            B_mid = foldl(+, (w.B[i] for i in findall(!=(0x00), w.C)); init = 0.0)
            dm_q = quantize_dm(B_mid - B_pre)
            phase == 1 ? (pr[:M1] += dm_q) : (pr[:M2] += dm_q)
        end
        sp = nothing
        if alive_post
            w, sp, dfr = SC.ref_spore(w, n_cost, s)
            dfr && (deferred += 1)
            sp === nothing || (push!(spores, sp); exported += sp.cell_B[1]; exported += sp.cell_B[2]; exported += sp.cell_B[3])
        end
        action = !alive_post ? :frozen_on_death : (plast && !upkeep_ok) ? :faded_on_upkeep_shortfall :
                 (plast && !budget_ok) ? :skipped_on_budget : :updated
        if action === :faded_on_upkeep_shortfall
            pr[:pu] = false; Ws = fade_toward_gen(Ws, W_gen); cnt[:fade] += 1
        elseif action === :skipped_on_budget
            pr[:pb] = false; cnt[:skip] += 1
        end
        mod_sign = 0; pair_end = false; upd_now = false
        if in_pair && mod(s, K_PAIR) == K_PAIR - 1 && alive_post
            pair_end = true; pp = pr[:p]
            diff = pr[:M1] - pr[:M2]
            mod_sign = plast_mode === :live ? (diff > 1024 ? 1 : diff < -1024 ? -1 : 0) :
                       plast_mode === :yoked_mod ? mod_replay[pp+1] : 0
            mod_seq[pp+1] = mod_sign; pair_diffs[pp+1] = diff; elig[pp+1] = pr[:d1] != pr[:d2]; cnt[:applied] += 1
            if pr[:pu] && pr[:pb] && mod_sign != 0
                o = pr[:o]; x0 = pr[:x0]
                Ws = ntuple(k -> begin
                                oo = (k - 1) ÷ 6 + 1; j = (k - 1) % 6 + 1
                                oo == o ? Int16(clamp(Int(Ws[k]) + pair_update_delta(mod_sign, x0[j], pr[:d1], pr[:d2]), -1024, 1024)) :
                                          Ws[k]
                            end, N_PARAMS)
                last_upd[o] = pp; cnt[:upd] += 1; upd_now = true
            end
        end
        err = abs(SC.total(w) + exported - total0); maxerr = max(maxerr, err)
        err < 1e-9 || error("CONSERVATION: |total + exported - total0| = $err at step $s ($name, ref)")
        SC.metrics_post!(m, w)
        movestats!(ms, env, s, c, mv)
        if obs !== nothing
            pst = PlastStep(action, Ws, in_pair ? pr[:p] : -1, phase, in_pair ? pr[:o] : 0, in_pair ? pr[:sigma] : 0,
                            in_pair ? pr[:x0] : (0, 0, 0, 0, 0, 0), in_pair ? pr[:d1] : 0, in_pair ? pr[:d2] : 0,
                            in_pair ? pr[:M1] : Int64(0), in_pair ? pr[:M2] : Int64(0), dc, dm_q, c_det, upkeep_ok, budget_ok,
                            plast ? pr[:pu] : true, plast ? pr[:pb] : true, kd, mod_sign, pair_end, upd_now, cnt[:fade],
                            cnt[:skip], cnt[:upd], cnt[:applied], cnt[:kcd])
            obs(s, w, inp, out, sp, mv, pst)
        end
    end
    ep = SC.EpResult(name, steps, spores, deferred, vis_rec, maxerr, m, SC.world_digest(w), restarts)
    res = PB.make_result(ep, W_gen, Ws, mod_seq, pair_diffs, elig, ostar_rec, sigma_rec, cnt[:applied], cnt[:upd], cnt[:fade],
                         cnt[:skip], cnt[:kcd], last_upd)
    return P22Result(res, ms, vel_cmd, vel_used)
end
run_p22_deepcopy_ref(::SC.SimBuf, env::SC.Env, args...; kw...) = run_p22_deepcopy_ref(env, args...; kw...)

# ================================================================ R1 descriptive control, donors, shifts
# R1: the frozen P2-1 Ctl engines on the P22 World (EROSION 0.02) and the P22 env (INIT_OFFSET 1); nothing else changes.
function run_r1_p21_in_p22_env!(buf::SC.SimBuf, env::SC.Env, name::String; W::Union{Nothing,Lin30} = nothing,
                                n_cost::Int = N_COST_PLAST, noctl::Bool = false)
    buf.w.p.EROSION == EROSION_P22 || error("R1: the buffer World is not a P22 World")
    noctl && return SC.run_episode!(buf, env, SC.Arm(name, SC.CIRCUIT_NOCTL, :live))
    return S952Core.run_cont_episode!(buf, env, name, W === nothing ? S952Core.W_REF_TRACK : W, n_cost, :live)
end
# The cross-seed donor (j5): W_REF_TRACK_P22, n_cost 8, own vision, plasticity off, 1000 heads with restarts.
function build_p22_donor_seq(donor_seed::Integer; buf::Union{Nothing,SC.SimBuf} = nothing)
    env = make_env_p22(donor_seed, 0)
    r = buf === nothing ? run_p22_deepcopy_ref(env, "DONOR", W_REF_TRACK_P22, N_COST_PLAST, :live, :off; donor = true) :
                          run_p22_episode!(buf, env, "DONOR", W_REF_TRACK_P22, N_COST_PLAST, :live, :off; donor = true)
    (length(r.pr.ep.vis_rec) == SC.T_GEN && length(r.vel_cmd) == SC.T_GEN) || error("DONOR: $(length(r.vel_cmd)) heads")
    return (vis = r.pr.ep.vis_rec, vel = r.vel_cmd, restarts = r.restarts, res = r)
end
yoked_shift_p22(seed::Integer) = 250 + Int(SC.derive_u32("$(TAG):yoked_shift", seed, 0, 1) % 501)
# The donor's command list replayed with the shift: vel_override[s + 1] = vel_donor[(s + shift) % 1000 + 1].
shifted_vel(vel::Vector{NTuple{2,Int}}, shift::Int) = [vel[mod(s + shift, SC.T_GEN)+1] for s in 0:SC.T_GEN-1]

end # module
