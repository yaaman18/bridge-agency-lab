# S92-0 negative controls (spec r3 §3.5): each injection NC-H1..NC-H5 must make its target gate fail with the expected reason;
# the same gate passes without the injection (checked first). Test seeds 929001..929004 only. Writes out/neg_controls.out with the
# SHA-256 of s92_0_run.jl and this file (run checks both and the 5 ids). phenomenal_claim = :not_certified (fixed).
# usage: julia --project=. -t 4 experiments/s92_0_rest_headroom/neg_controls.jl

include(joinpath(@__DIR__, "s92_0_run.jl"))

# (id, target gate, injection, expected substring of the failure)
const NCS92 = [
    ("NC-H1", "GH-1", gate_gh1, Inj(skip_mcost = true), "GH-1:"),
    ("NC-H2", "GH-3", gate_gh3, Inj(rest_harvest = true), "harvest"),
    ("NC-H3", "GH-2", gate_gh2, Inj(free_A = true), "matter drift"),
    ("NC-H4", "GH-2", gate_gh2, Inj(zero_mcost_port_leak = true), "ZERO_MCOST_REF"),
    ("NC-H5", "GH-3", gate_gh3, Inj(single_bypass = true), "(cand class 1)"),   # class 1 = single patch candidate
]

function main_nc()
    frozen92_0()
    io = IOBuffer()
    say(x...) = (s = string(x...); println(s); println(io, s))
    say("# S92-0 negative controls (spec r3 §3.5); test seeds 929001..929004 only")
    for p in SCRIPTS92; say("script_sha256 $(filesha(p))  $p"); end
    clean = Dict{String,Any}()
    for (id, gname, gate, inj, want) in NCS92
        haskey(clean, gname) || (clean[gname] = gate())          # the gate passes without the injection
        ok = false; msg = ""
        try
            gate(; inj = inj)
            msg = "the gate passed under the injection"
        catch e
            msg = first(replace(sprint(showerror, e), '\n' => ' '), 300)
            ok = startswith(msg, gname * ":") && occursin(want, msg)
        end
        ok && id == "NC-H5" && (ok = clean["GH-3"].single >= 1)  # the single-patch candidate is reached on the fixture
        say("$id $(ok ? "FAILED_AS_EXPECTED" : "NOT_DETECTED") $gname :: $msg")
        ok || error("negative control $id was not detected by $gname: $msg")
    end
    say("clean gates: $(clean)")
    write(NC_PATH, take!(io))
end

main_nc()
