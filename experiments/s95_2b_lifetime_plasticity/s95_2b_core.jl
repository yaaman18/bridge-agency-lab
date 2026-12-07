# S95-2b (Phase 2b-2, CONT_LIN30 + pair-start-fixed Antithetic 3-factor lifetime plasticity) core: the exact-integer
# plasticity primitives, the 7-file + new-species startup contract check, and two bit-identical engines on the unchanged
# s95_2_core.jl / s95_0_core.jl.
# Spec: discussion/notes/D-S95-2b-LIFETIME-PLASTICITY.md (r2.1) §1, §2; species: species_aue_2d_p2b_plast.toml.
#
#   run_plast_episode!(buf, env, name, W_gen, n_cost, vision_mode, plast_mode; ...)      in-place (one SimBuf reused)
#   run_plast_deepcopy_ref(env, name, W_gen, n_cost, vision_mode, plast_mode; ...)      reference (deepcopy every step)
# plast_mode in (:live, :yoked_mod, :pert_only, :off). Every physics, Port, upkeep and settlement routine is the frozen
# S950Core one, called unchanged; :off is the S95-2 engine (same bits, checked by dev_check.jl).
#
# Hook added beyond the spec's argument list: upkeep_override_fn(s, B_pre_kc_exact) -> BigFloat replaces the 2400-bit
# B_pre_kc value fed to upkeep_paid_full_exact only (the physics is untouched). Needed for NC-P22 (1): core/matter.jl:107
# leaves every live cell with B >= THETA_EXIST = 0.2 after step!, so B_pre_kc < KC_LIFE * n_cost (<= 0.124) cannot happen
# together with alive_post, and FadedOnUpkeepShortfall is unreachable without a synthetic value.

module S952bCore

using SHA
using TOML

include(joinpath(@__DIR__, "..", "s95_2_spatial_cont", "s95_2_core.jl"))   # unchanged (sha256 checked by verify_contracts!)
using .S952Core
import .S952Core: SC, Lin30, lin_idx, validate_lin30, validate_lin30_any, eval_lin30, draw_row_from, W_ZERO, W_REF_TRACK,
                  N_PARAMS, N_OUT, N_IN, W_MAX

export S952Core, SC, Lin30, lin_idx, eval_lin30, W_ZERO, W_REF_TRACK, N_COST_PLAST, N_COST_NOCTL, K_HALF, K_PAIR, N_PAIRS,
       PLAST_END, A_PERT, M_QSCALE, M_DEADBAND, ETA_STEP, FADE_NUM, FADE_DEN, OPS_STEP_PLAST, OPS_PER_STEP,
       eval_lin30_vec, eval_lin30_pert, quantize_dm, sum_live_B, exsum_live_B, upkeep_paid_full_exact, fade_toward_gen!,
       fade_toward_gen, pair_update_delta, mod_from_diff, classify_post, draw_plast_pair, yoked_mod_shift,
       row_flippable_counts, verify_contracts!, check_plast_fields, PlastStep, PlastEpResult, run_plast_episode!,
       run_plast_deepcopy_ref

# ================================================================ constants (§2.2, §2.3; == dev_predictions.toml)
const N_COST_PLAST = 8
const N_COST_NOCTL = 4
const K_HALF = 9
const K_PAIR = 18
const N_PAIRS = 55
const PLAST_END = K_PAIR * N_PAIRS          # 990: steps 990..999 are unperturbed and never update
const A_PERT = Int64(64)
const M_QSCALE = 65536
const M_DEADBAND = Int64(1024)
const ETA_STEP = Int64(18)
const FADE_NUM = 7
const FADE_DEN = 8
const OPS_STEP_PLAST = 100
const OPS_PER_STEP = 10000
const PLAST_MODES = (:live, :yoked_mod, :pert_only, :off)

const SHA_CORE_MATTER = "00e14d20a41e9d647ec5901b0cc4ae4f9fd8d7276d7013efdc5a76ad3c9c73ca"
const SHA_CORE_JSMATH = "65cc0230ada6e88d91a527d30dc9660fb6da265cd4e3cd7bc0e7aebb109090b1"
const SHA_S95_0_CORE = "a169a87b4be43a794a77f9ead4c11bcf23375dcb5293dab3077e5c68070858db"
const SHA_PORT_CONTRACT = "c6e0cc6b70d884d223104334fd2cf1cedfe949ae0fb64f416272c52383bf79ee"
const SHA_SPECIES_V1 = "1be930510f5e630a725a2ebe275a6716f79c05a334138b8bb7dffd17718f4b4a"
const SHA_S95_2_CORE = "82f13606a0476c81b11a9994c8ec53f817ba6701f8e067fcaf94920a04beb8e9"
const SHA_SPECIES_P2B = "2260cd702f6093c1578e26bbee6adc79b0e1bbd005bdbe1c79eba00e0ef3696b"
const SPECIES_ID_PLAST = "AUE-2D-Spatial-P21-ContLin30-Plast3F"

const LAB = normpath(joinpath(@__DIR__, "..", ".."))
const PATH_CORE_MATTER = joinpath(LAB, "core", "matter.jl")
const PATH_CORE_JSMATH = joinpath(LAB, "core", "jsmath.jl")
const PATH_S95_0_CORE = joinpath(LAB, "experiments", "s95_0_spatial_2d", "s95_0_core.jl")
const PATH_PORT_CONTRACT = joinpath(LAB, "experiments", "s95_0_spatial_2d", "port_mapping_contract.toml")
const PATH_SPECIES_V1 = joinpath(LAB, "experiments", "s95_0_spatial_2d", "species_aue_2d.toml")
const PATH_S95_2_CORE = joinpath(LAB, "experiments", "s95_2_spatial_cont", "s95_2_core.jl")
const PATH_SPECIES_P2B = joinpath(LAB, "experiments", "s95_2_spatial_cont", "species_aue_2d_p2b.toml")
const PATH_SPECIES_PLAST = joinpath(@__DIR__, "species_aue_2d_p2b_plast.toml")
const UNCHANGED = ((PATH_CORE_MATTER, SHA_CORE_MATTER), (PATH_CORE_JSMATH, SHA_CORE_JSMATH), (PATH_S95_0_CORE, SHA_S95_0_CORE),
                   (PATH_PORT_CONTRACT, SHA_PORT_CONTRACT), (PATH_SPECIES_V1, SHA_SPECIES_V1), (PATH_S95_2_CORE, SHA_S95_2_CORE),
                   (PATH_SPECIES_P2B, SHA_SPECIES_P2B))

# ================================================================ the startup contract check (§2.1)
const CONTRACTS_OK = Ref(false)
sha_file(p) = bytes2hex(open(sha256, p))
# The field checks of the new species, on a parsed Dict (tamper tests call this on edited copies, no file is written).
function check_plast_fields(t::AbstractDict, v1::AbstractDict)
    get(t, "species_id", nothing) == SPECIES_ID_PLAST || error("CONTRACT: species_id $(get(t, "species_id", nothing))")
    get(t, "spec_version", nothing) == "0.3.0" || error("CONTRACT: spec_version")
    get(t, "derived_from", nothing) == S952Core.SPECIES_ID_P2B || error("CONTRACT: derived_from")
    get(t, "derived_from_sha256", nothing) == SHA_SPECIES_P2B || error("CONTRACT: derived_from_sha256")
    get(t, "mapping_spec_hash", nothing) == SHA_PORT_CONTRACT == v1["mapping_spec_hash"] || error("CONTRACT: mapping_spec_hash")
    get(t, "allowed_organ_types", nothing) == ["spatial_cont_lin30_plast3f"] || error("CONTRACT: allowed_organ_types")
    get(t, "phenomenal_claim", nothing) == "not_certified" || error("CONTRACT: phenomenal_claim")
    for k in ("ports", "budget", "dormancy", "substrate", "individual_boundary", "phenomenal_claim")
        haskey(t, k) && get(t, k, nothing) == v1[k] || error("CONTRACT: $k differs from species_aue_2d.toml")
    end
    get(t["budget"], "ops_per_step", nothing) == OPS_PER_STEP || error("CONTRACT: ops_per_step != $OPS_PER_STEP")
    OPS_STEP_PLAST <= OPS_PER_STEP || error("CONTRACT: OPS_STEP_PLAST > ops_per_step")
    return true
end
function verify_contracts!(; expected_plast_sha::Union{Nothing,String} = nothing, plast_path::String = PATH_SPECIES_PLAST)
    CONTRACTS_OK[] = false
    for (p, h) in UNCHANGED
        sha_file(p) == h || error("CONTRACT: sha256($(relpath(p, LAB))) != $h")
    end
    S952Core.verify_contracts!(; expected_p2b_sha = SHA_SPECIES_P2B, p2b_path = PATH_SPECIES_P2B)   # S95-2 field checks
    if expected_plast_sha !== nothing
        sha_file(plast_path) == expected_plast_sha || error("CONTRACT: sha256(species_aue_2d_p2b_plast.toml) != $expected_plast_sha")
    end
    check_plast_fields(TOML.parsefile(plast_path), TOML.parsefile(PATH_SPECIES_V1))
    CONTRACTS_OK[] = true
    return true
end

# ================================================================ exact-integer plasticity primitives (§2.3)
# z_o = sum_j W[o, j] x_j in exact Int64, x = (inp..., 1); c_det: ctl_1..4 = Int(z >= 0), ctl_5 = Int(z > 0).
@inline out_of(o::Int, z::Int64) = o <= 4 ? Int(z >= 0) : Int(z > 0)
function eval_lin30_vec(W::Union{AbstractVector{Int16},Lin30}, inp::NTuple{5,Int})
    length(W) == N_PARAMS || error("LIN30: length $(length(W))")
    for k in 1:5; (inp[k] == 0 || inp[k] == 1) || error("LIN30: input $k = $(inp[k]) not in {0, 1}"); end
    x = (inp[1], inp[2], inp[3], inp[4], inp[5], 1)
    z = ntuple(o -> begin
                   acc = Int64(0)
                   for j in 1:N_IN; acc += Int64(W[lin_idx(o, j)]) * Int64(x[j]); end
                   acc
               end, N_OUT)
    return (z, ntuple(o -> out_of(o, z[o]), N_OUT))
end
# Row o_star only gets z + pert_val; returns (c, Δc = c[o_star] - c_det[o_star]).
function eval_lin30_pert(W, inp::NTuple{5,Int}, o_star::Int, pert_val::Integer)
    1 <= o_star <= N_OUT || error("PLAST: o_star $o_star")
    z, cd = eval_lin30_vec(W, inp)
    co = out_of(o_star, z[o_star] + Int64(pert_val))
    c = ntuple(o -> o == o_star ? co : cd[o], N_OUT)
    return (c, co - cd[o_star])
end
quantize_dm(dm::Float64)::Int64 = trunc(Int64, round(clamp(dm, -64.0, 64.0) * 65536.0))
function sum_live_B(w::SC.World)::Float64
    acc = 0.0
    for i in 1:SC.NS; w.C[i] != 0 && (acc += w.B[i]); end
    return acc
end
function exsum_live_B(w::SC.World)::BigFloat
    z = SC.bf(0.0)
    for i in 1:SC.NS; w.C[i] != 0 && SC.add_d!(z, w.B[i]); end
    SC.prec_ok(z)
    return z
end
upkeep_paid_full_exact(B_pre_kc_exact::BigFloat, n_cost::Int)::Bool = (B_pre_kc_exact >= SC.bf(SC.KC_LIFE * n_cost))
@inline fade1(ws::Integer, wg::Integer) = Int16(Int(wg) + div(FADE_NUM * (Int(ws) - Int(wg)), FADE_DEN))
function fade_toward_gen!(W_soma::Vector{Int16}, W_gen::Lin30)
    for k in 1:N_PARAMS; W_soma[k] = fade1(W_soma[k], W_gen[k]); end
    return W_soma
end
fade_toward_gen(W_soma::Lin30, W_gen::Lin30)::Lin30 = ntuple(k -> fade1(W_soma[k], W_gen[k]), N_PARAMS)
pair_update_delta(mod_sign::Int, x0_j::Int, d1::Int, d2::Int)::Int =
    clamp(div(mod_sign * Int(ETA_STEP) * (x0_j * (d1 - d2)), K_HALF), -Int(ETA_STEP), Int(ETA_STEP))
mod_from_diff(diff::Int64)::Int = diff > M_DEADBAND ? 1 : diff < -M_DEADBAND ? -1 : 0
# head_c2.rs priority: FrozenOnDeath > FadedOnUpkeepShortfall > SkippedOnBudget > Updated (2 and 3 only when plasticity is on).
function classify_post(alive_post::Bool, plast_on::Bool, upkeep_ok::Bool, budget_ok::Bool)::Symbol
    alive_post || return :frozen_on_death
    plast_on && !upkeep_ok && return :faded_on_upkeep_shortfall
    plast_on && !budget_ok && return :skipped_on_budget
    return :updated
end
function draw_plast_pair(seed, g, slot, p; tag_prefix::String = "S95-2b")
    o_star, _ = draw_row_from(att -> SC.derive_u32("$(tag_prefix):plast_row", seed, g, slot, p, att))
    u = SC.derive_u32("$(tag_prefix):plast_sign", seed, g, slot, p)
    return (o_star, (u >> 31) == 0 ? 1 : -1)
end
yoked_mod_shift(seed, g, slot; tag_prefix::String = "S95-2b")::Int =
    1 + Int(SC.derive_u32("$(tag_prefix):yoked_mod_shift", seed, g, slot) % UInt32(N_PAIRS - 1))
# Per row: how many of the 32 inputs change that row's output under a +64 or a -64 perturbation.
function row_flippable_counts(W::Lin30)::NTuple{5,Int}
    cnt = zeros(Int, N_OUT)
    for k in 0:31
        inp = ntuple(b -> (k >> (b - 1)) & 1, 5)
        z, cd = eval_lin30_vec(W, inp)
        for o in 1:N_OUT
            (out_of(o, z[o] + A_PERT) != cd[o] || out_of(o, z[o] - A_PERT) != cd[o]) && (cnt[o] += 1)
        end
    end
    return Tuple(cnt)
end

# ================================================================ per-step plasticity snapshot and the result
struct PlastStep
    action::Symbol
    W_soma::Lin30                 # after this step's fade / update
    p::Int                        # pair number (-1 outside the pairs or when plasticity is off)
    phase::Int                    # 1, 2 (0 = no perturbation)
    o_star::Int
    sigma::Int
    x0::NTuple{6,Int}
    d1::Int
    d2::Int
    M_1::Int64
    M_2::Int64
    dc::Int
    dm_q::Int64
    c_det::NTuple{5,Int}
    upkeep_ok::Bool
    budget_ok::Bool
    pair_upkeep_ok::Bool
    pair_budget_ok::Bool
    kc_death_step::Int
    mod_sign::Int                 # at a recorded pair end, else 0
    pair_end::Bool
    updated_now::Bool
    fade_count::Int
    skip_budget_count::Int
    update_count::Int
    applied_pairs::Int
    kc_deaths::Int
end
struct PlastEpResult
    ep::SC.EpResult
    W_gen::Lin30
    W_soma_final::Lin30
    mod_seq::Vector{Int}
    pair_diffs::Vector{Int64}
    pair_elig_nz::Vector{Bool}
    pair_ostar::Vector{Int}       # 0 = pair never started
    pair_sigma::Vector{Int}
    applied_pairs::Int
    update_count::Int
    fade_count::Int
    skip_budget_count::Int
    kc_deaths::Int
    last_update_pair::NTuple{5,Int}   # -1 = never updated
    plast_digest::String
end
function plast_digest(W::Lin30, mod_seq, pair_diffs, elig, ostar, sigma, counts::NTuple{5,Int}, last::NTuple{5,Int})
    ctx = SHA.SHA256_CTX()
    SHA.update!(ctx, reinterpret(UInt8, collect(W)))
    SHA.update!(ctx, reinterpret(UInt8, Int64.(vcat(collect(counts), collect(last), mod_seq, ostar, sigma))))
    SHA.update!(ctx, reinterpret(UInt8, pair_diffs)); SHA.update!(ctx, UInt8.(elig))
    return bytes2hex(SHA.digest!(ctx))
end
function make_result(ep, W_gen, Wf::Lin30, mod_seq, pd, el, os, sg, ap, uc, fc, sc, kd, last)
    last_t = Tuple(last)::NTuple{5,Int}
    return PlastEpResult(ep, W_gen, Wf, mod_seq, pd, el, os, sg, ap, uc, fc, sc, kd, last_t,
                         plast_digest(Wf, mod_seq, pd, el, os, sg, (ap, uc, fc, sc, kd), last_t))
end

# ================================================================ engines
function check_args(W_gen, n_cost::Int, vision_mode::Symbol, plast_mode::Symbol, yoked, mod_replay)
    validate_lin30_any(W_gen)
    S952Core.check_mode(vision_mode, yoked); S952Core.check_cost(n_cost)
    plast_mode in PLAST_MODES || error("ENGINE: plast_mode $plast_mode")
    if plast_mode === :yoked_mod
        mod_replay isa Vector{Int} || error("ENGINE: :yoked_mod needs mod_replay::Vector{Int}")
        length(mod_replay) == N_PAIRS || error("ENGINE: mod_replay length $(length(mod_replay)) != $N_PAIRS")
        all(v -> v in (-1, 0, 1), mod_replay) || error("ENGINE: mod_replay entries must be in {-1, 0, +1}")
    else
        mod_replay === nothing || error("ENGINE: mod_replay only with :yoked_mod")
    end
    return true
end

function run_plast_episode!(buf::SC.SimBuf, env::SC.Env, name::String, W_gen::Lin30, n_cost::Int, vision_mode::Symbol,
                            plast_mode::Symbol; seed = env.seed, g = env.g, slot = 1, yoked = nothing, mod_replay = nothing,
                            has_budget_fn = nothing, force_init_body_fn = nothing, upkeep_override_fn = nothing, obs = nothing,
                            probe_fn = nothing, tag_prefix::String = "S95-2b")
    check_args(W_gen, n_cost, vision_mode, plast_mode, yoked, mod_replay)
    w = SC.reset_world!(buf, env.dirs[1])
    force_init_body_fn === nothing || force_init_body_fn(w)
    ctl = buf.ctl
    total0 = SC.total(w); exported = 0.0; maxerr = 0.0; deferred = 0
    m = SC.Metrics(); spores = SC.SporeRec[]; vis_rec = NTuple{4,Int}[]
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
        nb == 0 && break
        cx, cy = SC.torus_centroid(w)
        vis = SC.vision(w.A, cx, cy)
        push!(vis_rec, vis)
        vu = S952Core.pick_vis(vision_mode, vis, yoked, s)
        inp = (vu[1], vu[2], vu[3], vu[4], SC.intero(w))
        in_pair = plast && s < PLAST_END
        if in_pair && s % K_PAIR == 0
            p = s ÷ K_PAIR
            x0 = (inp[1], inp[2], inp[3], inp[4], inp[5], 1)
            o_star, sigma = draw_plast_pair(seed, g, slot, p; tag_prefix = tag_prefix)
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
        probe_fn === nothing || probe_fn(s, inp, c, c_det, Tuple(W)::Lin30)
        nbody = 0
        for i in 1:SC.NS
            w.C[i] == 0 && continue
            nbody += 1; x, y = SC.xy(i)
            md, bv = SC.ctl_of(SC.cell_sector(SC.torus_delta(Float64(x), cx), SC.torus_delta(Float64(y), cy)), c)
            buf.md[i] = md; buf.bv[i] = bv
        end
        out = (c[1], c[2], c[3], c[4], c[5], 1, nbody)
        SC.metrics_head!(m, w, env, s, cx, cy, inp, c); steps += 1
        ps = env.sites[s+1]
        for k in 1:9; buf.sources[k] = (ps[k], SC.PATCH_AMT); end
        B_pre = sum_live_B(w)
        SC.step!(w, buf.sources, ctl)
        B_pre_kc = exsum_live_B(w); died_before_kc = w.died
        upkeep_override_fn === nothing || (B_pre_kc = upkeep_override_fn(s, B_pre_kc)::BigFloat)
        SC.kc_upkeep!(w, n_cost)
        alive_post = any(!=(0x00), w.C)
        upkeep_ok = upkeep_paid_full_exact(B_pre_kc, n_cost)
        kd = w.died - died_before_kc; kc_deaths += kd
        budget_ok = has_budget_fn === nothing ? (OPS_STEP_PLAST <= OPS_PER_STEP) : Bool(has_budget_fn(s))
        dm_q = Int64(0)
        if in_pair
            B_mid = sum_live_B(w)
            dm_q = quantize_dm(B_mid - B_pre)
            phase == 1 ? (M1 += dm_q) : (M2 += dm_q)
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
        sp = nothing
        if alive_post
            sp, dfr = SC.try_spore!(buf, w, n_cost, s)
            dfr && (deferred += 1)
            sp === nothing || (push!(spores, sp); exported += sp.cell_B[1]; exported += sp.cell_B[2]; exported += sp.cell_B[3])
        end
        err = abs(SC.total(w) + exported - total0); maxerr = max(maxerr, err)
        err < 1e-9 || error("CONSERVATION: |total + exported - total0| = $err at step $s ($name)")
        SC.metrics_post!(m, w)
        if obs !== nothing
            pst = PlastStep(action, Tuple(W)::Lin30, in_pair ? p : -1, phase, in_pair ? o_star : 0, in_pair ? sigma : 0,
                            in_pair ? x0 : (0, 0, 0, 0, 0, 0), in_pair ? d1 : 0, in_pair ? d2 : 0, in_pair ? M1 : Int64(0),
                            in_pair ? M2 : Int64(0), dc, dm_q, c_det, upkeep_ok, budget_ok, plast ? pu : true, plast ? pb : true,
                            kd, mod_sign, pair_end, upd_now, n_fade, n_skip, n_upd, applied, kc_deaths)
            obs(s, w, inp, out, sp, pst)
        end
    end
    ep = SC.EpResult(name, steps, spores, deferred, vis_rec, maxerr, m, SC.world_digest(w), 0)
    return make_result(ep, W_gen, Tuple(W)::Lin30, mod_seq, pair_diffs, elig, ostar_rec, sigma_rec, applied, n_upd, n_fade,
                       n_skip, kc_deaths, last_upd)
end

# The reference: a fresh deepcopy of the World every step, the body by findall, W_soma an immutable tuple rebuilt on every
# change, c_det by S952Core.eval_lin30 and the perturbed row recomputed by hand, the B sums by foldl / SC.exsum.
function run_plast_deepcopy_ref(env::SC.Env, name::String, W_gen::Lin30, n_cost::Int, vision_mode::Symbol, plast_mode::Symbol;
                                seed = env.seed, g = env.g, slot = 1, yoked = nothing, mod_replay = nothing,
                                has_budget_fn = nothing, force_init_body_fn = nothing, upkeep_override_fn = nothing,
                                obs = nothing, probe_fn = nothing, tag_prefix::String = "S95-2b")
    check_args(W_gen, n_cost, vision_mode, plast_mode, yoked, mod_replay)
    w = SC.ref_fresh(env.dirs[1])
    force_init_body_fn === nothing || force_init_body_fn(w)
    total0 = SC.total(w); exported = 0.0; maxerr = 0.0; deferred = 0
    m = SC.Metrics(); spores = SC.SporeRec[]; vis_rec = NTuple{4,Int}[]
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
        isempty(body) && break
        cx, cy = SC.ref_centroid(w, body)
        vis = SC.ref_vision(w, cx, cy)
        push!(vis_rec, vis)
        vu = S952Core.pick_vis(vision_mode, vis, yoked, s)
        inp = (vu[1], vu[2], vu[3], vu[4], SC.ref_intero(w, body))
        in_pair = plast && s < K_PAIR * N_PAIRS
        if in_pair && mod(s, K_PAIR) == 0
            pp = div(s, K_PAIR)
            o, sg = draw_plast_pair(seed, g, slot, pp; tag_prefix = tag_prefix)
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
        probe_fn === nothing || probe_fn(s, inp, c, c_det, Ws)
        mdd = Dict{Int,Bool}(); bdd = Dict{Int,Float64}()
        for i in body
            x, y = SC.xy(i)
            mdd[i], bdd[i] = SC.ctl_of(SC.cell_sector(SC.torus_delta(Float64(x), cx), SC.torus_delta(Float64(y), cy)), c)
        end
        ctl = SC.Ctl(bind = i -> bdd[i], may_divide = i -> mdd[i])
        out = (c[1], c[2], c[3], c[4], c[5], 1, length(body))
        SC.metrics_head!(m, w, env, s, cx, cy, inp, c); steps += 1
        sources = [(i, SC.PATCH_AMT) for i in env.sites[s+1]]
        B_pre = foldl(+, (w.B[i] for i in findall(!=(0x00), w.C)); init = 0.0)
        w = deepcopy(w)
        SC.step!(w, sources, ctl)
        lb = findall(!=(0x00), w.C)
        B_pre_kc = SC.exsum(w.B[lb]); died0 = w.died
        upkeep_override_fn === nothing || (B_pre_kc = upkeep_override_fn(s, B_pre_kc)::BigFloat)
        SC.ref_kc!(w, n_cost)
        alive_post = !isempty(findall(!=(0x00), w.C))
        upkeep_ok = B_pre_kc >= SC.bf(SC.KC_LIFE * n_cost)
        kd = w.died - died0; cnt[:kcd] += kd
        budget_ok = has_budget_fn === nothing ? (OPS_STEP_PLAST <= 10000) : Bool(has_budget_fn(s))
        dm_q = Int64(0)
        if in_pair
            B_mid = foldl(+, (w.B[i] for i in findall(!=(0x00), w.C)); init = 0.0)
            dm_q = quantize_dm(B_mid - B_pre)
            phase == 1 ? (pr[:M1] += dm_q) : (pr[:M2] += dm_q)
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
                o = pr[:o]; x0 = pr[:x0]; dd = pr[:d1] - pr[:d2]
                Ws = ntuple(k -> begin
                                oo = (k - 1) ÷ 6 + 1; j = (k - 1) % 6 + 1
                                oo == o ? Int16(clamp(Int(Ws[k]) + pair_update_delta(mod_sign, x0[j], pr[:d1], pr[:d2]), -1024, 1024)) :
                                          Ws[k]
                            end, N_PARAMS)
                last_upd[o] = pp; cnt[:upd] += 1; upd_now = true
            end
        end
        sp = nothing
        if alive_post
            w, sp, dfr = SC.ref_spore(w, n_cost, s)
            dfr && (deferred += 1)
            sp === nothing || (push!(spores, sp); exported += sp.cell_B[1]; exported += sp.cell_B[2]; exported += sp.cell_B[3])
        end
        err = abs(SC.total(w) + exported - total0); maxerr = max(maxerr, err)
        err < 1e-9 || error("CONSERVATION: |total + exported - total0| = $err at step $s ($name, ref)")
        SC.metrics_post!(m, w)
        if obs !== nothing
            pst = PlastStep(action, Ws, in_pair ? pr[:p] : -1, phase, in_pair ? pr[:o] : 0, in_pair ? pr[:sigma] : 0,
                            in_pair ? pr[:x0] : (0, 0, 0, 0, 0, 0), in_pair ? pr[:d1] : 0, in_pair ? pr[:d2] : 0,
                            in_pair ? pr[:M1] : Int64(0), in_pair ? pr[:M2] : Int64(0), dc, dm_q, c_det, upkeep_ok, budget_ok,
                            plast ? pr[:pu] : true, plast ? pr[:pb] : true, kd, mod_sign, pair_end, upd_now, cnt[:fade],
                            cnt[:skip], cnt[:upd], cnt[:applied], cnt[:kcd])
            obs(s, w, inp, out, sp, pst)
        end
    end
    ep = SC.EpResult(name, steps, spores, deferred, vis_rec, maxerr, m, SC.world_digest(w), 0)
    return make_result(ep, W_gen, Ws, mod_seq, pair_diffs, elig, ostar_rec, sigma_rec, cnt[:applied], cnt[:upd], cnt[:fade],
                       cnt[:skip], cnt[:kcd], last_upd)
end
# The spec's argument list starts with buf for both engines; the reference never uses it.
run_plast_deepcopy_ref(::SC.SimBuf, env::SC.Env, args...; kw...) = run_plast_deepcopy_ref(env, args...; kw...)

end # module
