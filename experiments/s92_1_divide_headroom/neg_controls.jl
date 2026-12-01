# S92-1 negative controls (spec r2 §3.5): each injection NC-D1..NC-D5 must make its target gate fail with the expected reason;
# the same gate passes without the injection (checked first). Test seeds 929101..929104 only. Writes out/neg_controls.out with the
# SHA-256 of s92_1_run.jl and this file (run checks both and the 5 ids), and the details: NC-D1 the bypass firings and the actual
# births, NC-D5 the allow_div at step 49 flipped by the g[50] replacement. GD-4 is run here without its determinism part (6),
# which smoke runs with -t >= 2. phenomenal_claim = :not_certified (fixed).
# usage: julia --project=. experiments/s92_1_divide_headroom/neg_controls.jl

include(joinpath(@__DIR__, "s92_1_run.jl"))

gd4_nodet(; inj::Inj = NOINJ) = gate_gd4(; inj = inj, det = false)
# (id, target gate, gate, injection, expected substring of the failure)
const NCS921 = [
    ("NC-D1", "GD-3", gate_gd3, Inj(nc_d1_bypass = true), "ALWAYS_NO_DIVIDE born_during_exp"),
    ("NC-D2", "GD-2", gate_gd2, Inj(nonconserving = true), "matter drift"),
    ("NC-D3", "GD-1", gate_gd1, Inj(skip_mcost = true), "differs from S91b"),
    ("NC-D4", "GD-4", gd4_nodet, Inj(env_body_leak = true), "body-independence: ENV_ONLY"),
    ("NC-D5", "GD-4", gd4_nodet, Inj(future_g = true), "non-leak A"),
]

# NC-D1 detail: ALWAYS_NO_DIVIDE with the bypass, GD-3's fixture (929101..929104 x env_depl, env_stat, 300 steps)
function nc_d1_detail()
    rs = [run921(sd, env, RULE_AND; steps = GD_STEPS, inj = Inj(nc_d1_bypass = true)) for sd in tseed.(929101:929104) for env in (:env_depl, :env_stat)]
    fires = sum(r.nc_d1_fires for r in rs); born = sum(r.born_during_exp for r in rs)
    chk(fires >= 1 && born >= 1, "NC-D1: the bypass fired $fires times with $born births (need >= 1 each)")
    chk(all(r -> r.born_during_exp <= r.nc_d1_fires, rs), "NC-D1: a run has more births than bypass firings")
    return (fires = fires, born_during_exp = born, per_run = [("$(r.env) $(r.seed)", r.nc_d1_fires, r.born_during_exp) for r in rs])
end
# NC-D5 detail: env_depl, g[50] (2,1) -> (0,0) (and every s >= 50); the injected allow_div at step 49 must flip in every arm
function nc_d5_detail()
    env = :env_depl; T = 50
    env921(env, T) == (2, 1) || error("NC-D5: env_depl g[50] is $(env921(env, T)), expected (2, 1)")
    alt(s) = s >= T ? (0, 0) : env921(env, s)
    out = Tuple{String,Int,Int}[]
    for sd in tseed.(929101:929104), r in SMOKE_REP
        a = run921(sd, env, r; steps = 100, inj = Inj(future_g = true)); b = run921(sd, env, r; steps = 100, inj = Inj(future_g = true), gsub = alt)
        chk(a.nexec >= T && b.nexec >= T, "NC-D5: $env $sd $(rule_name(r)) died before step $(T-1)")
        chk(a.allow[T] != b.allow[T], "NC-D5: $env $sd $(rule_name(r)) allow_div at step $(T-1) not flipped by the g[$T] replacement")
        push!(out, ("$sd $(r.arm)", a.allow[T], b.allow[T]))
    end
    return (env = env, g50 = "(2,1) -> (0,0)", step49_flipped = length(out), per_run = out)
end

function main_nc()
    frozen92_1()
    io = IOBuffer()
    say(x...) = (s = string(x...); println(s); println(io, s))
    say("# S92-1 negative controls (spec r2 §3.5); test seeds 929101..929104 only; nthreads $(Threads.nthreads())")
    for p in SCRIPTS921; say("script_sha256 $(filesha(p))  $p"); end
    clean = Dict{String,Any}()
    detail = Dict{String,Any}()
    for (id, gname, gate, inj, want) in NCS921
        haskey(clean, gname) || (clean[gname] = gate())          # the gate passes without the injection
        ok = false; msg = ""
        try
            gate(; inj = inj)
            msg = "the gate passed under the injection"
        catch e
            msg = first(replace(sprint(showerror, e), '\n' => ' '), 300)
            ok = startswith(msg, gname * ":") && occursin(want, msg)
        end
        id == "NC-D1" && (detail[id] = nc_d1_detail())
        id == "NC-D5" && (detail[id] = nc_d5_detail())
        say("$id $(ok ? "FAILED_AS_EXPECTED" : "NOT_DETECTED") $gname :: $msg")
        ok || error("negative control $id was not detected by $gname: $msg")
    end
    for id in ("NC-D1", "NC-D5"); say("detail $id: $(detail[id])"); end
    say("clean gates (GD-4 without part 6): $(clean)")
    write(NC_PATH, take!(io))
end

main_nc()
