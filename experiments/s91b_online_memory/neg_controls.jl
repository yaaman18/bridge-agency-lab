# S91b negative controls NC-M1..NC-M9 (discussion/specs/S91b-draft-online-memory.md r2 §5; 14 cases).
# Each case runs one gate of s91b_run.jl (or, for NC-M2c, the bed on a Phase-2-only fixture) with one injection and must fail
# there with the intended exception type and message fragment; any other outcome (pass, another type, another message) fails.
# Records the SHA-256 of the 4 new files and the 3 unchanged includes ("sha256 <name> <hex>", nc_log_check format) and writes
# the log to out/neg_controls.out. Fixtures use only the test seeds 919201..919210 (through the gates); no environment drive on
# the outcome seeds 910201..910248. phenomenal_claim = :not_certified (fixed).
# usage: julia --project=. [-t 8] experiments/s91b_online_memory/neg_controls.jl

include(joinpath(@__DIR__, "s91b_run.jl"))

# NC-M1c: the AUE-B adapter with one step dropped (step `at` returns the input state unadvanced; output and cost from a copy).
struct SkipStepB <: AbstractSpeciesAdapter
    inner::AbstractSpeciesAdapter
    at::Int
end
AUESeamBed.species_spec(w::SkipStepB) = species_spec(w.inner)
AUESeamBed.state_digest(w::SkipStepB, st) = state_digest(w.inner, st)
function AUESeamBed.step_species(w::SkipStepB, st, si::StampedInput, b::Budget)
    si.step == w.at || return step_species(w.inner, st, si, b)
    _, out, c, alive, sp = step_species(w.inner, deepcopy(st), si, b)
    return (st, out, c, alive, sp)
end

# NC-M2c: kept == 0 by construction (C2, empty memory, Phase 1 of P2Only has no pending write).
function nc_scalar_inflate()
    ad = mkad(:C2; inject_scalar_inflate = true)
    st = recap(AM.make_s91b_initial_state(tseed(919202), mkad(:C2)), ad)
    chk(isempty(st.M.slots), "NC-M2c fixture: memory not empty")
    run_species!(P2Only(ad), "nc-m2c", st, p2in(st))
    return true
end

quiet(g; kw...) = () -> g(; io = devnull, kw...)

# NC-M7a: Phase 2 writes outside the settlement set: the circuit (sub-case, must be rejected first) and a TabL array (the case).
const PH2MSG = "Phase 2 wrote outside {body balances, port, memory}"
function nc_phase2_tamper()
    ok, m = expect_throw(MemoryAccountingViolation, quiet(gate_gbm5; inj = (inject_phase2_tamper = true,)); want = PH2MSG)
    ok || error("NC-M7a circuit sub-case not rejected by digest_excl_settle: $m")
    gate_gbm5(; io = devnull, inj = (inject_phase2_tabl = true,))
end

const NCCASES = (
    ("NC-M1a", "GB-M1", MemoryAccountingViolation, "memory surplus bytes not zero", quiet(gate_gbm1; inj = (inject_c0b9_surplus = true,))),
    ("NC-M1b", "GB-M1", ErrorException, "memory read on C_spec = 0", quiet(gate_gbm1; inj = (inject_c0_ctx = true,))),
    ("NC-M1c", "4-seam", ErrorException, "AUE-B per-step digests differ from direct NestingCPCC",
     quiet(gate_4seam; aueb_wrap = a -> SkipStepB(a, 60))),
    ("NC-M2a", "bed_mem (GB-M5 run)", MemoryAccountingViolation, "(fictitious payment)", quiet(gate_gbm5; inj = (inject_fake_paid = true,))),
    ("NC-M2b", "bed_mem (GB-M5 run)", MemoryAccountingViolation, "reported port delta", quiet(gate_gbm5; inj = (inject_fake_port_delta = true,))),
    ("NC-M2c", "bed_mem (P2Only, kept 0)", MemoryAccountingViolation, "memory_upkeep_paid 1.0 !== verified 0.0", nc_scalar_inflate),
    ("NC-M3", "GB-M4", ErrorException, "!= S90 definition", quiet(gate_gbm4; inj = (inject_leak_nw = true,))),
    ("NC-M4", "bed_mem (GB-M5)", MemoryAccountingViolation, "(unpaid holding)", quiet(gate_gbm5; inj = (inject_free_hold = true,))),
    ("NC-M5", "GB-M6", ErrorException, "GB-M6: executed patch", quiet(gate_gbm6; inj = (route_det = true,))),
    ("NC-M6", "bed_mem is_alive (GB-M5 run)", MemoryAccountingViolation, "alive judgement false disagrees with body cells",
     quiet(gate_gbm5; inj = (inject_false_death = true,))),
    ("NC-M7a", "bed_mem digest_excl_settle (GB-M5 run; TabL array, after the circuit sub-case)", MemoryAccountingViolation, PH2MSG, nc_phase2_tamper),
    ("NC-M7b", "bed_mem digest_excl_settle (GB-M5 run)", MemoryAccountingViolation, PH2MSG, quiet(gate_gbm5; inj = (inject_pending_tamper = true,))),
    ("NC-M8", "bed_mem mem_pre == mem_init (GB-M6 run)", MemoryAccountingViolation, "Phase 1 wrote the memory bytes (early write)",
     quiet(gate_gbm6; inj = (inject_phase1_write = true,))),
    ("NC-M9", "GB-M6 (production Phase 1 M -> K, trajectory reconstruction)", ErrorException, "GB-M6: M -> K",
     quiet(gate_gbm6; inj = (inject_m_to_k_leak = true,))),
)

function nc91b()
    t0 = time(); io = IOBuffer()
    tee(s) = (println(io, s); println(s); flush(stdout))
    frozen91b()
    tee("frozen91b: OK (experiments/freeze-s91b.txt 2 entries; bed_mem.jl, mem_core.jl, core/one_life.jl unchanged)")
    for (name, path) in NCFILES91B
        tee("sha256 $name $(bytes2hex(open(sha256, path)))")
    end
    nfail = 0
    for (case, gate, T, want, f) in NCCASES
        t1 = time()
        ok, m = expect_throw(T, f; want = want)
        got = replace(first(m, 160), '\n' => ' ')
        tee(@sprintf("%s gate=%s expected=%s containing %s got: %s => %s (%.0f s)", case, gate, nameof(T), repr(want), got, ok ? "ok" : "FAIL", time() - t1))
        ok || (nfail += 1)
    end
    tee(@sprintf("time: %.0f s, threads %d", time() - t0, Threads.nthreads()))
    length(NCCASES) == 14 || error("expected 14 cases")
    if nfail > 0
        tee("negative controls: $nfail of $(length(NCCASES)) did not fail at their intended gates")
        write(joinpath(OUT91, "neg_controls.out"), String(take!(io))); exit(1)
    end
    tee(NCLAST91B)
    write(joinpath(OUT91, "neg_controls.out"), String(take!(io)))
end

if abspath(PROGRAM_FILE) == @__FILE__
    nc91b()
end
