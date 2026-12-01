# S92-2 negative controls (spec r2 §4.3): each injection NC-S1..NC-S8 must be rejected by its gate with the expected reason (the
# error message starts with the gate's tag); every scenario passes without the injection first (non-vacuous). NC-S4 is rejected
# only if both (a) +1e-6 (creation) and (b) -1e-6 (loss) are. Test seeds 929201..929204 only. Writes out/neg_controls.out: one
# script_sha256 line (s92_2_run.jl and this file), the 8 lines "<id> REJECTED_AS_EXPECTED | ACCEPTED_UNEXPECTEDLY | WRONG_REASON
# <gate> :: <message>", the clean scenarios. A non-rejection is recorded before the script stops with an error.
# phenomenal_claim = :not_certified (fixed).
# usage: julia --project=. -t 12 experiments/s92_2_structural_spore/neg_controls.jl

include(joinpath(@__DIR__, "s92_2_run.jl"))

# (id, gate, scenario, injections, expected tag)
const NCS922 = [
    ("NC-S1", "settlement (1) independent expected cost", nc_scenario_settle, [Inj922(free_copy = true)], "SETTLE-1"),
    ("NC-S2", "death gate", nc_scenario_death, [Inj922(post_death_cut = true)], "DEATH-GATE"),
    ("NC-S3", "SporeRegistry", nc_scenario_germ, [Inj922(double_germinate = true)], "REGISTRY"),
    ("NC-S4", "settlement (4) 2400-bit port equality", nc_scenario_settle, [Inj922(port_delta = 1e-6), Inj922(port_delta = -1e-6)], "SETTLE-4"),
    ("NC-S5", "settlement (1) independent expected cost", nc_scenario_settle, [Inj922(dormant_free = true)], "SETTLE-1"),
    ("NC-S6", "germination carrier gate", nc_scenario_germ, [Inj922(no_carrier = true)], "GERM-CARRIER"),
    ("NC-S7", "germination invariant gate", nc_scenario_germ, [Inj922(spontaneous = true)], "GERM-CONSERVE"),
    ("NC-S8", "germination circuit edge gate", nc_scenario_germ, [Inj922(restore_std = true)], "GERM-WIRES"),
]

function main_nc()
    frozen92_2()
    io = IOBuffer()
    say(x...) = (s = string(x...); println(s); flush(stdout); println(io, s))
    t0 = time()
    say("# S92-2 negative controls (spec r2 §4.3); test seeds 929201..929204 only; nthreads $(Threads.nthreads())")
    say(script_sha_line())
    clean = Dict{String,Any}()
    for f in unique([x[3] for x in NCS922])
        clean[string(f)] = f()                    # the scenario passes without the injection
    end
    bad = String[]
    for (id, gname, scen, injs, want) in NCS922
        msgs = String[]; ok = true; accepted = false
        for inj in injs
            try
                scen(; inj = inj)
                push!(msgs, "the scenario passed under the injection"); ok = false; accepted = true
            catch e
                m = emsg(e); push!(msgs, m)
                startswith(m, want * ":") || (ok = false)
            end
        end
        st = ok ? "REJECTED_AS_EXPECTED" : accepted ? "ACCEPTED_UNEXPECTEDLY" : "WRONG_REASON"
        say("$id $st $want ($gname) :: $(join(msgs, " || "))")
        ok || push!(bad, id)
    end
    say("clean scenarios: $(clean)")
    say(@sprintf("elapsed %.1f s", time() - t0))
    write(NC_PATH922, take!(io))
    isempty(bad) || error("negative controls not rejected as expected: $(bad)")
end

main_nc()
