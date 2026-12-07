# S95-2 (Phase 2b, CONT_LIN30) core: the 30-parameter Int16 q8 linear-threshold controller, its 1-row Irwin-Hall mutation with
# exact rejection sampling, the 4-seam startup contract check, and two engines on the unchanged s95_0_core.jl.
# Spec: discussion/notes/D-S95-2-SPATIAL-CONTINUOUS.md (r1.1) §1, §2; species: species_aue_2d_p2b.toml.
#
#   run_cont_episode!(buf, env, name, W, n_cost, vision_mode)        in-place (one SimBuf reused)
#   run_cont_deepcopy_ref(env, name, W, n_cost, vision_mode)         reference (deepcopy of the World every step)
# Both are the S95-0 engines with eval_circuit! replaced by eval_lin30 and length(circuit) replaced by n_cost; every physics,
# Port, upkeep and settlement routine is the frozen S950Core one, called unchanged.

module S952Core

using SHA
using TOML

include(joinpath(@__DIR__, "..", "s95_0_spatial_2d", "s95_0_core.jl"))   # unchanged (sha256 checked by verify_contracts!)
const SC = S950Core

export SC, Lin30, N_PARAMS, N_OUT, N_IN, W_MAX, Q_SCALE, N_COST_CONT, N_COST_NOCTL, U5_LIMIT, U33_LIMIT, IH_K, IH_HALF_SPAN,
       W_ZERO, W_REF_TRACK, lin_idx, validate_lin30, validate_lin30_any, eval_lin30, draw_row_from, draw_u33_from, apply_delta,
       mutate_lin30, verify_contracts!, run_cont_episode!, run_cont_deepcopy_ref

# ================================================================ constants (§2.2)
const N_PARAMS = 30
const N_OUT = 5
const N_IN = 6
const W_MAX = Int16(1024)
const Q_SCALE = 256
const N_COST_CONT = 6
const N_COST_NOCTL = 4
const U5_LIMIT = UInt32(4294967295)      # 2^32 mod 5 = 1
const U33_LIMIT = UInt32(4294967292)     # 2^32 mod 33 = 4
const IH_K = 4
const IH_HALF_SPAN = 16
const MAX_ATTEMPTS = 64                  # a guard only: 64 rejections in a row has probability <= (4 / 2^32)^64

const SHA_S95_0_CORE = "a169a87b4be43a794a77f9ead4c11bcf23375dcb5293dab3077e5c68070858db"
const SHA_PORT_CONTRACT = "c6e0cc6b70d884d223104334fd2cf1cedfe949ae0fb64f416272c52383bf79ee"
const SHA_SPECIES_V1 = "1be930510f5e630a725a2ebe275a6716f79c05a334138b8bb7dffd17718f4b4a"
const SPECIES_ID_P2B = "AUE-2D-Spatial-P21-ContLin30"

const LAB = normpath(joinpath(@__DIR__, "..", ".."))
const PATH_S95_0_CORE = joinpath(LAB, "experiments", "s95_0_spatial_2d", "s95_0_core.jl")
const PATH_PORT_CONTRACT = joinpath(LAB, "experiments", "s95_0_spatial_2d", "port_mapping_contract.toml")
const PATH_SPECIES_V1 = joinpath(LAB, "experiments", "s95_0_spatial_2d", "species_aue_2d.toml")
const PATH_SPECIES_P2B = joinpath(@__DIR__, "species_aue_2d_p2b.toml")

# ================================================================ the representation
const Lin30 = NTuple{30,Int16}
lin_idx(o::Integer, j::Integer) = (o - 1) * N_IN + j       # row-major, o in 1..5, j in 1..6

const W_ZERO = ntuple(_ -> Int16(0), N_PARAMS)
const W_REF_TRACK = let v = zeros(Int16, N_PARAMS)
    for d in 1:4; v[lin_idx(d, d)] = Int16(256); v[lin_idx(d, 6)] = Int16(-128); end
    v[lin_idx(5, 6)] = Int16(256)
    Tuple(v)::Lin30
end

function validate_lin30(W::Lin30)
    for k in 1:N_PARAMS
        -W_MAX <= W[k] <= W_MAX || error("LIN30: W[$k] = $(W[k]) outside [-1024, 1024]")
    end
    return true
end
validate_lin30_any(W::Lin30) = validate_lin30(W)
validate_lin30_any(W) = error("LIN30: expected NTuple{30,Int16}, got $(typeof(W))" *
                              (W isa Union{Tuple,AbstractVector} ? " of length $(length(W))" : ""))

# ctl_1..4 = Int(z >= 0), ctl_5 = Int(z > 0), z_o = sum_j W[o, j] x_j in exact Int64, x = (inp..., 1).
function eval_lin30(W::Lin30, inp::NTuple{5,Int})::NTuple{5,Int}
    for k in 1:5; (inp[k] == 0 || inp[k] == 1) || error("LIN30: input $k = $(inp[k]) not in {0, 1}"); end
    x = (inp[1], inp[2], inp[3], inp[4], inp[5], 1)
    z = ntuple(o -> begin
                   acc = Int64(0)
                   for j in 1:N_IN; acc += Int64(W[lin_idx(o, j)]) * Int64(x[j]); end
                   acc
               end, N_OUT)
    return (Int(z[1] >= 0), Int(z[2] >= 0), Int(z[3] >= 0), Int(z[4] >= 0), Int(z[5] > 0))
end

# ================================================================ exact rejection sampling and the 1-row mutation (§2.2)
# fn(attempt) gives the UInt32 of draw number attempt = 0, 1, 2, ...; the first accepted draw is returned with its attempt.
function draw_row_from(fn)
    for attempt in 0:MAX_ATTEMPTS-1
        u = UInt32(fn(attempt))
        u < U5_LIMIT && return (Int(u % UInt32(5)) + 1, attempt)
    end
    error("SAMPLER: $MAX_ATTEMPTS rejections in a row (row)")
end
function draw_u33_from(fn)
    for attempt in 0:MAX_ATTEMPTS-1
        u = UInt32(fn(attempt))
        u < U33_LIMIT && return (Int(u % UInt32(33)) - IH_HALF_SPAN, attempt)
    end
    error("SAMPLER: $MAX_ATTEMPTS rejections in a row (u33)")
end
apply_delta(wv::Int16, d::Integer) = Int16(clamp(Int(wv) + Int(d), -Int(W_MAX), Int(W_MAX)))

# Returns (W_child, mutated, o); o = 0 when not mutated. attempt restarts at 0 for mut_row and for every (o, j, m) of mut_val.
function mutate_lin30(W::Lin30, seed, g, slot, emit_seq; force::Bool = false, tag_prefix::String = "S95-2")
    validate_lin30(W)
    if !force
        u_gate = SC.derive_u32("$(tag_prefix):mut_gate", seed, g, slot, emit_seq)
        (u_gate >> 31) != 0 && return (W, false, 0)
    end
    o, _ = draw_row_from(att -> SC.derive_u32("$(tag_prefix):mut_row", seed, g, slot, emit_seq, att))
    v = collect(W)
    for j in 1:N_IN
        d = 0
        for m in 1:IH_K
            u, _ = draw_u33_from(att -> SC.derive_u32("$(tag_prefix):mut_val", seed, g, slot, emit_seq, o, j, m, att))
            d += u
        end
        v[lin_idx(o, j)] = apply_delta(W[lin_idx(o, j)], d)
    end
    child = Tuple(v)::Lin30
    validate_lin30(child)
    for oo in 1:N_OUT, j in 1:N_IN
        oo == o || child[lin_idx(oo, j)] == W[lin_idx(oo, j)] || error("MUTATE: unselected row $oo changed")
    end
    return (child, true, o)
end

# ================================================================ the 4-seam startup contract check (§2.1)
const CONTRACTS_OK = Ref(false)
sha_file(p) = bytes2hex(open(sha256, p))
function verify_contracts!(; expected_p2b_sha::Union{Nothing,String} = nothing, p2b_path::String = PATH_SPECIES_P2B)
    CONTRACTS_OK[] = false
    sha_file(PATH_S95_0_CORE) == SHA_S95_0_CORE || error("CONTRACT: sha256(s95_0_core.jl) != $SHA_S95_0_CORE")
    sha_file(PATH_PORT_CONTRACT) == SHA_PORT_CONTRACT || error("CONTRACT: sha256(port_mapping_contract.toml) != $SHA_PORT_CONTRACT")
    sha_file(PATH_SPECIES_V1) == SHA_SPECIES_V1 || error("CONTRACT: sha256(species_aue_2d.toml) != $SHA_SPECIES_V1")
    if expected_p2b_sha !== nothing
        sha_file(p2b_path) == expected_p2b_sha || error("CONTRACT: sha256(species_aue_2d_p2b.toml) != $expected_p2b_sha")
    end
    t = TOML.parsefile(p2b_path); v1 = TOML.parsefile(PATH_SPECIES_V1)
    get(t, "species_id", nothing) == SPECIES_ID_P2B || error("CONTRACT: species_id $(get(t, "species_id", nothing))")
    get(t, "derived_from", nothing) == "AUE-2D-Spatial-P21" == v1["species_id"] || error("CONTRACT: derived_from")
    get(t, "derived_from_sha256", nothing) == SHA_SPECIES_V1 || error("CONTRACT: derived_from_sha256")
    get(t, "mapping_spec_hash", nothing) == SHA_PORT_CONTRACT == v1["mapping_spec_hash"] || error("CONTRACT: mapping_spec_hash")
    get(t, "allowed_organ_types", nothing) == ["spatial_cont_lin30"] || error("CONTRACT: allowed_organ_types")
    get(t, "phenomenal_claim", nothing) == "not_certified" || error("CONTRACT: phenomenal_claim")
    p = get(t, "ports", Dict())
    get(p, "inputs", nothing) == ["s_E", "s_W", "s_S", "s_N", "s_intero"] || error("CONTRACT: ports.inputs")
    get(p, "outputs", nothing) == ["ctl_E", "ctl_W", "ctl_S", "ctl_N", "ctl_retract", "alive", "constituents"] ||
        error("CONTRACT: ports.outputs")
    b = get(t, "budget", Dict()); d = get(t, "dormancy", Dict())
    for k in ("step_granularity_sec", "ops_per_step", "ops_per_hour")
        x = get(b, k, nothing); (x isa Real && isfinite(x) && x > 0) || error("CONTRACT: budget.$k")
    end
    for k in ("upkeep_rate_per_slot", "max_slots")
        x = get(d, k, nothing); (x isa Real && isfinite(x) && x > 0) || error("CONTRACT: dormancy.$k")
    end
    b["ops_per_step"] >= N_PARAMS || error("CONTRACT: ops_per_step < $N_PARAMS multiply-adds")
    # identical to species_aue_2d.toml (§2.1)
    for k in ("ports", "budget", "dormancy", "substrate", "individual_boundary", "phenomenal_claim")
        get(t, k, nothing) == v1[k] || error("CONTRACT: $k differs from species_aue_2d.toml")
    end
    CONTRACTS_OK[] = true
    return true
end

# ================================================================ engines
check_mode(vision_mode::Symbol, yoked) =
    (vision_mode in (:live, :off, :yoked) || error("ENGINE: vision_mode $vision_mode");
     (vision_mode === :yoked) == (yoked !== nothing) || error("ENGINE: yoked input iff vision_mode === :yoked"))
check_cost(n_cost::Int) = 1 <= n_cost < SC.NU63 || error("ENGINE: n_cost $n_cost")
@inline pick_vis(vision_mode, vis, yoked, s) =
    vision_mode === :live ? vis : vision_mode === :off ? (0, 0, 0, 0) : yoked.vis[mod(s + yoked.shift, SC.T_GEN)+1]
@inline function check_head(inp::NTuple{5,Int}, c::NTuple{5,Int})
    for k in 1:5
        (inp[k] == 0 || inp[k] == 1) || error("PORT: input $k = $(inp[k])")
        (c[k] == 0 || c[k] == 1) || error("PORT: output $k = $(c[k])")
    end
end

function run_cont_episode!(buf::SC.SimBuf, env::SC.Env, name::String, W::Lin30, n_cost::Int, vision_mode::Symbol;
                           yoked = nothing, obs = nothing)
    validate_lin30(W); check_mode(vision_mode, yoked); check_cost(n_cost)
    w = SC.reset_world!(buf, env.dirs[1])
    ctl = buf.ctl
    total0 = SC.total(w); exported = 0.0; maxerr = 0.0; deferred = 0
    m = SC.Metrics(); spores = SC.SporeRec[]; vis_rec = NTuple{4,Int}[]
    steps = 0
    for s in 0:SC.T_GEN-1
        nb = 0
        for i in 1:SC.NS; w.C[i] != 0 && (nb += 1); end
        nb == 0 && break
        cx, cy = SC.torus_centroid(w)
        vis = SC.vision(w.A, cx, cy)
        push!(vis_rec, vis)
        vu = pick_vis(vision_mode, vis, yoked, s)
        inp = (vu[1], vu[2], vu[3], vu[4], SC.intero(w))
        c = eval_lin30(W, inp)
        check_head(inp, c)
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
        SC.step!(w, buf.sources, ctl)
        SC.kc_upkeep!(w, n_cost)
        sp = nothing
        if any(!=(0x00), w.C)
            sp, dfr = SC.try_spore!(buf, w, n_cost, s)          # select_spore!, port_exact, verify_settlement (2400-bit)
            dfr && (deferred += 1)
            sp === nothing || (push!(spores, sp); exported += sp.cell_B[1]; exported += sp.cell_B[2]; exported += sp.cell_B[3])
        end
        err = abs(SC.total(w) + exported - total0); maxerr = max(maxerr, err)
        err < 1e-9 || error("CONSERVATION: |total + exported - total0| = $err at step $s ($name)")
        SC.metrics_post!(m, w)
        obs === nothing || obs(s, w, inp, out, sp)
    end
    return SC.EpResult(name, steps, spores, deferred, vis_rec, maxerr, m, SC.world_digest(w), 0)
end

function run_cont_deepcopy_ref(env::SC.Env, name::String, W::Lin30, n_cost::Int, vision_mode::Symbol; yoked = nothing, obs = nothing)
    validate_lin30(W); check_mode(vision_mode, yoked); check_cost(n_cost)
    w = SC.ref_fresh(env.dirs[1])
    total0 = SC.total(w); exported = 0.0; maxerr = 0.0; deferred = 0
    m = SC.Metrics(); spores = SC.SporeRec[]; vis_rec = NTuple{4,Int}[]
    steps = 0
    for s in 0:SC.T_GEN-1
        body = findall(!=(0x00), w.C)
        isempty(body) && break
        cx, cy = SC.ref_centroid(w, body)
        vis = SC.ref_vision(w, cx, cy)
        push!(vis_rec, vis)
        vu = pick_vis(vision_mode, vis, yoked, s)
        inp = (vu[1], vu[2], vu[3], vu[4], SC.ref_intero(w, body))
        c = eval_lin30(W, inp)
        check_head(inp, c)
        mdd = Dict{Int,Bool}(); bdd = Dict{Int,Float64}()
        for i in body
            x, y = SC.xy(i)
            mdd[i], bdd[i] = SC.ctl_of(SC.cell_sector(SC.torus_delta(Float64(x), cx), SC.torus_delta(Float64(y), cy)), c)
        end
        ctl = SC.Ctl(bind = i -> bdd[i], may_divide = i -> mdd[i])
        out = (c[1], c[2], c[3], c[4], c[5], 1, length(body))
        SC.metrics_head!(m, w, env, s, cx, cy, inp, c); steps += 1
        sources = [(i, SC.PATCH_AMT) for i in env.sites[s+1]]
        w = deepcopy(w)
        SC.step!(w, sources, ctl)
        SC.ref_kc!(w, n_cost)
        sp = nothing
        if any(!=(0x00), w.C)
            w, sp, dfr = SC.ref_spore(w, n_cost, s)                # select_spore_ref, port_exact, verify_settlement
            dfr && (deferred += 1)
            sp === nothing || (push!(spores, sp); exported += sp.cell_B[1]; exported += sp.cell_B[2]; exported += sp.cell_B[3])
        end
        err = abs(SC.total(w) + exported - total0); maxerr = max(maxerr, err)
        err < 1e-9 || error("CONSERVATION: |total + exported - total0| = $err at step $s ($name, ref)")
        SC.metrics_post!(m, w)
        obs === nothing || obs(s, w, inp, out, sp)
    end
    return SC.EpResult(name, steps, spores, deferred, vis_rec, maxerr, m, SC.world_digest(w), 0)
end

end # module
