# S94-0 negative controls NC-S1..NC-S11 (spec discussion/specs/S94-0-draft-symbol-emergence.md r2 §4.2).
# One fault per NC, injected alone into an otherwise valid setup; each NC first runs its normal control (fault off -> must pass), then
# the faulted control, which must be rejected with the NC's own reason (the error message prefix). Models are built on the test seeds
# 949001..949004 only (EVAL_ALLOWED[] stays false; NC-S9 checks the evaluation seed 940001 is refused).
# out/neg_controls.out: line 1 = the script_sha256 line, then NC-S1..NC-S11 once each, then one summary line.
# usage: julia --project=. -t 12 experiments/s94_0_symbol_emergence/neg_controls.jl

include(joinpath(@__DIR__, "s94_0_run.jl"))

"normal control must pass; the faulted control must throw with an error starting with `pre` (and satisfy `post` when given)"
function run_nc(id::String, desc::String, pre::String, f_ok, f_bad; post = () -> true, reset = () -> nothing)
    t0 = time()
    try
        f_ok()
    catch e
        reset()
        return (id = id, status = "NORMAL_CONTROL_FAILED", detail = "$(desc) :: normal control threw: $(emsg(e)) ($(round(time() - t0; digits = 2))s)")
    end
    reset()
    try
        x = f_bad()
        reset()
        return (id = id, status = "ACCEPTED_UNEXPECTEDLY", detail = "$(desc) :: faulted control did NOT fail (returned $(first(repr(x), 200))) ($(round(time() - t0; digits = 2))s)")
    catch e
        reset()
        m = emsg(e)
        startswith(m, pre) || return (id = id, status = "REJECTED_WRONG_REASON", detail = "$(desc) :: expected prefix $(repr(pre)), got: $m ($(round(time() - t0; digits = 2))s)")
        post() || return (id = id, status = "REJECTED_WRONG_REASON", detail = "$(desc) :: prefix ok but the post-condition failed: $m ($(round(time() - t0; digits = 2))s)")
        return (id = id, status = "REJECTED_AS_EXPECTED", detail = "$(desc) :: $(first(m, 300)) ($(round(time() - t0; digits = 2))s)")
    end
end
function reset_hooks()
    TS.MUT[] = :none; LEAK_X[] = false; YOKE_LEAK[] = false; LEDGER_OVERFLOW[] = false; L2_LEAK[] = false; EVAL_ALLOWED[] = false
end
with_hook(f, h::Base.RefValue) = (h[] = true; try; f(); finally; h[] = false; end)

function main_nc()
    t_all = time()
    reset_hooks()
    cases = Any[]
    say(c) = (push!(cases, c); println("$(c.id): $(c.status) :: $(first(c.detail, 200))"); flush(stdout))
    # sequential: the hooks are module-level Ref flags
    say(run_nc("NC-S1", "freeze-s94-0.txt tampered (one hex digit of line 1 changed)", "FROZEN:",
               () -> sc_freeze(; tamper = false), () -> sc_freeze(; tamper = true)))
    say(run_nc("NC-S2", "core/jsmath.jl SHA mismatch (tampered copy, one byte appended)", "UNCHANGED: SHA-256 of core/jsmath.jl",
               () -> sc_unchanged("core/jsmath.jl"; tamper = false), () -> sc_unchanged("core/jsmath.jl"; tamper = true)))
    say(run_nc("NC-S3", "experiments/c0_trm/TrmC0.jl SHA mismatch (tampered copy, one byte appended)", "UNCHANGED: SHA-256 of experiments/c0_trm/TrmC0.jl",
               () -> sc_unchanged("experiments/c0_trm/TrmC0.jl"; tamper = false), () -> sc_unchanged("experiments/c0_trm/TrmC0.jl"; tamper = true)))
    say(run_nc("NC-S4", "TrmS94.MUT[] = :sign (RMS-norm backward sign flip) caught by GS-2 (CFG_TRM)", "GS-2:",
               () -> (gs2_one(TS.CFG_TRM); gs2_one(TS.CFG_1X1); true), () -> gs2_one(TS.CFG_TRM; corrupt = true);
               post = () -> passes("gates.gs2_mut_min_rel_l2", G2_LAST[]), reset = reset_hooks))
    say(run_nc("NC-S5", "LEAK_X[] = true (undisclosed X_t reaches the listener's response) caught by GS-3a", "GS-3a:",
               () -> gate_gs3a(), () -> with_hook(gate_gs3a, LEAK_X); reset = reset_hooks))
    say(run_nc("NC-S6", "YOKE_LEAK[] = true (the current live message reaches the Yoked listener) caught by GS-3b", "GS-3b:",
               () -> gate_gs3b(), () -> with_hook(gate_gs3b, YOKE_LEAK); reset = reset_hooks))
    say(run_nc("NC-S7", "LEDGER_OVERFLOW[] = true (each agent's ledger B_TOTAL + 1 bytes) caught by GS-4", "GS-4: ledger",
               () -> gate_gs4(), () -> with_hook(gate_gs4, LEDGER_OVERFLOW); reset = reset_hooks))
    say(run_nc("NC-S8", "L2_LEAK[] = true (Layer 2 writes its error back into the listener) caught by GS-4", "GS-4: Layer 2",
               () -> gate_gs4(), () -> with_hook(gate_gs4, L2_LEAK); reset = reset_hooks))
    say(run_nc("NC-S9", "smoke-mode model build on the evaluation seed 940001 caught by check_seed", "seed 940001: models of evaluation seeds are built under run only",
               () -> sc_seed(949003), () -> sc_seed(940001); reset = reset_hooks))
    say(run_nc("NC-S10", "-t 2 (isolated /tmp copy, CLI) rejected before any gate; -t 12 threadcheck accepted", "THREADS:",
               () -> cli_t12_ok(),
               () -> (c = cli_threads(); c.rejected ? error("THREADS: -t 2 rejected (exit $(c.code), $(c.dir)): " *
                                                             first(strip(join(filter(l -> occursin("threads", l), split(c.out, '\n')), " ")), 200)) : c.out)))
    say(run_nc("NC-S11", "tampered smoke.fingerprint (each field in turn, and smoke_out_sha256): can_reuse_gs6 == false", "GS-6 reuse:",
               () -> sc_fingerprint(; tamper = false), () -> sc_fingerprint(; tamper = true)))
    reset_hooks()

    io = IOBuffer()
    println(io, script_sha_line())
    for c in cases
        println(io, "$(c.id): $(c.status) :: $(c.detail)")
    end
    n_rej = count(c -> c.status == "REJECTED_AS_EXPECTED", cases)
    n_acc = count(c -> c.status == "ACCEPTED_UNEXPECTEDLY", cases)
    println(io, @sprintf("summary: %d/%d REJECTED_AS_EXPECTED, %d ACCEPTED_UNEXPECTEDLY, elapsed %.2f s (S94-0 spec r2 §4.2; test seeds only; phenomenal_claim = :not_certified)",
                         n_rej, length(cases), n_acc, time() - t_all))
    txt = String(take!(io))
    print(stdout, txt); flush(stdout)
    write_out(NC_PATH, txt)
    n_rej == length(cases) || exit(1)
end

if abspath(PROGRAM_FILE) == abspath(@__FILE__)
    main_nc()
end
