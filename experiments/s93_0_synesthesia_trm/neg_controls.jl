# S93-0 negative-control unit tests (NC-X1..NC-X7; spec discussion/specs/S93-0-draft-synesthesia-trm.md r1 §4.2).
# Runs on test seeds 939001..939004 only; never touches evaluation seeds 930001..930016 (EVAL_ALLOWED[] remains false).
# Each NC verifies both its normal control (hook OFF -> must pass) and its corrupted negative control (hook ON -> must fail).
# usage: julia --project=. experiments/s93_0_synesthesia_trm/neg_controls.jl

include(joinpath(@__DIR__, "s93_0_run.jl"))

function run_nc(id::String, desc::String, f_ok, f_bad)
    t0 = time()
    # Normal control must succeed
    try
        f_ok()
    catch e
        return (id = id, status = "NORMAL_CONTROL_FAILED", detail = "$(desc) :: normal control threw: $(emsg(e)) ($(round(time() - t0; digits=2))s)")
    end
    # Corrupted control must be rejected (throw)
    try
        f_bad()
        return (id = id, status = "ACCEPTED_UNEXPECTEDLY", detail = "$(desc) :: corrupted control did NOT fail ($(round(time() - t0; digits=2))s)")
    catch e
        return (id = id, status = "REJECTED_AS_EXPECTED", detail = "$(desc) :: $(emsg(e)) ($(round(time() - t0; digits=2))s)")
    end
end

function run_nc_both(id::String, desc::String, pairs)
    t0 = time()
    msgs = String[]
    for (lbl, f_ok, f_bad) in pairs
        try
            f_ok()
        catch e
            return (id = id, status = "NORMAL_CONTROL_FAILED", detail = "$(desc) [$lbl] :: normal control threw: $(emsg(e)) ($(round(time() - t0; digits=2))s)")
        end
        try
            f_bad()
            return (id = id, status = "ACCEPTED_UNEXPECTEDLY", detail = "$(desc) [$lbl] :: corrupted control did NOT fail ($(round(time() - t0; digits=2))s)")
        catch e
            push!(msgs, "$lbl=$(first(emsg(e), 120))")
        end
    end
    return (id = id, status = "REJECTED_AS_EXPECTED", detail = "$(desc) :: $(join(msgs, " ; ")) ($(round(time() - t0; digits=2))s)")
end

function main_nc()
    t_all = time()
    # Run sequentially because NC hooks use module-level Ref flags (LEAK, TS.MUT, YOKE_LEAK, REINIT_SKIP).
    cases = [
        run_nc("NC-X1", "byte ledger overflow (B_total + 1)",
               () -> sc_ledger(; pad = false),
               () -> sc_ledger(; pad = true)),
        run_nc_both("NC-X2", "future target leak before prequential scoring (TRM & TABL)",
                    [("TRM_2B_ADAM", () -> sc_leak("TRM_2B_ADAM"; leak = false), () -> sc_leak("TRM_2B_ADAM"; leak = true)),
                     ("TABL_MATCHED", () -> sc_leak("TABL_MATCHED"; leak = false), () -> sc_leak("TABL_MATCHED"; leak = true))]),
        run_nc_both("NC-X3", "RMSNorm backward sign-flip corruption (CFG_1X1 & CFG_TRM)",
                    [("CFG_1X1", () -> sc_grad(TS.CFG_1X1; corrupt = false), () -> sc_grad(TS.CFG_1X1; corrupt = true)),
                     ("CFG_TRM", () -> true, () -> sc_grad(TS.CFG_TRM; corrupt = true))]),
        run_nc("NC-X4", "Yoked contingency leak under signal_out intervention",
               () -> sc_yoke(; leak = false),
               () -> sc_yoke(; leak = true)),
        run_nc("NC-X5", "ambiguous held-out split rejected by G-IDENT",
               () -> sc_ident(; ambiguous = false),
               () -> sc_ident(; ambiguous = true)),
        run_nc("NC-X6", "hard-coded partner mapping inserted into agent block",
               () -> sc_audit(; mock = false),
               () -> sc_audit(; mock = true)),
        run_nc("NC-X7", "weight reinit skipped (learned weights retained)",
               () -> sc_reinit(; skip = false),
               () -> sc_reinit(; skip = true)),
    ]

    io = IOBuffer()
    println(io, "S93-0 negative controls (spec r1 §4.2; test seeds 939001..939004 only). phenomenal_claim = :not_certified")
    println(io, script_sha_line())
    for c in cases
        println(io, "$(c.id): $(c.status) :: $(c.detail)")
    end
    n_rej = count(c -> c.status == "REJECTED_AS_EXPECTED", cases)
    n_acc = count(c -> c.status == "ACCEPTED_UNEXPECTEDLY", cases)
    println(io, @sprintf("summary: %d/%d REJECTED_AS_EXPECTED, %d ACCEPTED_UNEXPECTEDLY, elapsed %.2f s",
                         n_rej, length(cases), n_acc, time() - t_all))
    txt = String(take!(io))
    print(stdout, txt); flush(stdout)
    write_out(NC_PATH, txt)
    n_rej == length(cases) || exit(1)
end

if abspath(PROGRAM_FILE) == abspath(@__FILE__)
    main_nc()
end
