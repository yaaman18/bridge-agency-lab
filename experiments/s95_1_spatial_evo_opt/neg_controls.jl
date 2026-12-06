# S95-1 negative controls NC-S1..NC-S18 (spec §5.1): every tampered input must be refused / detected, every clean twin must
# pass. Uses only the synthetic seed 959998 (and the data-only owner label 0 in the registry fixtures). Writes
# out/neg_controls.out with the script_sha256 line (run=, nc=, core=) that GS-0 checks.
#
#   julia -t 12 experiments/s95_1_spatial_evo_opt/neg_controls.jl

include(joinpath(@__DIR__, "s95_1_run.jl"))
using .S951Run
using SHA
using Printf
const R = S951Run
const SC = R.SC

R.MODE[] = :nc
const SEED = R.SMOKE_SEED
const OTHER = 0                          # a data-only owner seed label (never run)
const LINES = String[]
say(x) = (push!(LINES, x); println(x))
const RESULTS = Pair{String,Bool}[]
function nc(f, name::String, what::String)
    ok = try
        f()
    catch e
        say("  $name exception: " * first(sprint(showerror, e), 300)); false
    end
    push!(RESULTS, name => ok === true)
    say(@sprintf("%-7s %s : %s", name, ok === true ? "PASS" : "FAIL", what))
end
# true iff f() throws an error whose message contains pat
function caught(f, pat::AbstractString)
    try
        f(); return false
    catch e
        msg = sprint(showerror, e)
        occursin(pat, msg) || say("    (caught, but message \"$(first(msg, 160))\" lacks \"$pat\")")
        return occursin(pat, msg)
    end
end

const LIVE = "REF14_LIVE_MUT"; const OFFA = "REF14_OFF_MUT"; const YOKA = "REF14_YOKED_MUT"; const NOMA = "REF14_LIVE_NOMUT"
env0 = R.genv(SEED, 0)
buf = SC.SimBuf()
gen0(arm, circ, vis; slot = 1, yk = nothing, probe = :none, is_mut = R.ARM_DEF[arm][2]) =
    R.Ind(SEED, 0, slot, arm, is_mut, copy(circ), vis, yk, nothing, probe)

say("== S95-1 negative controls (synthetic seed $SEED), threads = $(Threads.nthreads()), julia $VERSION")
say("phenomenal_claim = not_certified")

# ---------------------------------------------------------------- NC-S1
nc("NC-S1", "1-bit tamper found (core deepcopy reference vs the S95-1 in-place engine, per-step digests)") do
    ok = true
    for (name, circ) in (("NOCTL", SC.CIRCUIT_NOCTL), ("REF_TRACK", SC.REF_TRACK))
        dref = Vector{UInt8}[]; din = Vector{UInt8}[]
        SC.run_episode_deepcopy_ref(env0, SC.Arm(name, circ, :live);
                                    obs = (s, w, inp, out, sp) -> push!(dref, SHA.digest!(SC.digest_step!(SHA.SHA256_CTX(), s, w, inp, out, sp))))
        R.live!(buf, env0, gen0(NOMA, circ, :live);
                obs = (s, w, inp, out, sp) -> push!(din, SHA.digest!(SC.digest_step!(SHA.SHA256_CTX(), s, w, inp, out, sp))))
        clean = dref == din && length(din) > 100
        dt = Vector{UInt8}[]
        R.live!(buf, env0, gen0(NOMA, circ, :live); tamper = :flip_bit,
                obs = (s, w, inp, out, sp) -> push!(dt, SHA.digest!(SC.digest_step!(SHA.SHA256_CTX(), s, w, inp, out, sp))))
        k = findfirst(j -> j > length(dt) || dt[j] != dref[j], 1:length(dref))
        say(@sprintf("    %-9s clean bit-identical %s (%d steps); flipped bit at step 100 found at step %s", name, clean, length(din),
                     k === nothing ? "none" : string(k - 1)))
        ok &= clean && k == 101
    end
    ok
end

# ---------------------------------------------------------------- NC-S2
fx = Ref{Any}(nothing)
R.live!(buf, env0, gen0(LIVE, SC.CIRCUIT_NOCTL, :live); on_settle = (a...) -> (fx[] === nothing && (fx[] = a)))
nc("NC-S2", "2400-bit settlement tamper (port +2^-40, carrier cell_B, non-lex-min triple) refused") do
    preA, preB, preC, pp, w, rec, np, child = fx[]
    clean = R.verify_settlement_mut(preA, preB, preC, pp, w, rec, np, child) === :ok
    w2 = deepcopy(w); w2.port.reservoir += 2.0^-40
    t1 = caught(() -> R.verify_settlement_mut(preA, preB, preC, pp, w2, rec, np, child), "SETTLE-8")
    cb = (rec.cell_B[1] + 2.0^-40, rec.cell_B[2], rec.cell_B[3])
    rec2 = SC.SporeRec(rec.step, rec.S, rec.cell_rel, cb, rec.billed, rec.charged)
    t2 = caught(() -> R.verify_settlement_mut(preA, preB, preC, pp, w, rec2, np, child), "SETTLE-5")
    comp = only([c for c in SC.ref_components(preC, w.nb4) if rec.S[1] in c])
    alt = last(sort(collect(SC.ref_triples(w.nb4, comp))))
    alt == rec.S && error("fixture: no other triple")
    rec3 = SC.SporeRec(rec.step, alt, SC.rel_coords(alt), (preB[alt[1]], preB[alt[2]], preB[alt[3]]), rec.billed, rec.charged)
    t3 = caught(() -> R.verify_settlement_mut(preA, preB, preC, pp, w, rec3, np, child), "SETTLE-1")
    say("    fixture cut $(rec.S) (step $(rec.step), billed $(rec.billed)): clean $clean, port $t1, carrier $t2, non-lex-min $alt $t3")
    clean && t1 && t2 && t3
end

# ---------------------------------------------------------------- registry / snapshot fixtures
r_live = R.live!(buf, env0, gen0(LIVE, SC.CIRCUIT_NOCTL, :live))
length(r_live.spores) >= 8 || error("fixture: Gen 0 individual has < 8 spores")
bigcopy = R.bigcopy
bank3 = sort(vcat(r_live.spores, [R.live!(buf, env0, gen0(LIVE, SC.CIRCUIT_NOCTL, :live; slot = k)).spores for k in 2:3]...); by = R.spore_id)
respore(sp; seed = sp.seed, arm = sp.arm, gen = sp.gen, seq = sp.seq, slot = sp.slot, circuit = sp.circuit) =
    R.Spore(seed, arm, gen, slot, seq, sp.rec, circuit, sp.kind, sp.tag, sp.n_parent)
donor0 = SC.make_donor(env0; buf = SC.SimBuf())
donor1 = SC.make_donor(R.genv(SEED, 1); buf = SC.SimBuf())
DONORS = Dict((SEED, 0) => donor0, (SEED, 1) => donor1)

# ---------------------------------------------------------------- NC-S3
nc("NC-S3", "SporeRegistry refuses double germination, unregistered, other arm (all 12 ordered pairs of the 4 arms), same generation, same arm other seed") do
    reg = R.Registry([SEED, OTHER], R.ARMS)
    sps = r_live.spores
    for sp in sps; R.register!(reg, sp); end
    other_seed = respore(sps[3]; seed = OTHER); R.register!(reg, other_seed)
    same_gen = respore(sps[4]; gen = 1, seq = 900); R.register!(reg, same_gen)
    clean = R.consume!(reg, sps[1], SEED, LIVE, 0) === sps[1]
    c1 = caught(() -> R.consume!(reg, sps[1], SEED, LIVE, 0), "REG-DOUBLE")
    c2 = caught(() -> R.consume!(reg, respore(sps[5]; seq = 777), SEED, LIVE, 0), "REG-UNREGISTERED")
    # other arm: a spore owned by arm a presented to the consumer arm b, for every ordered pair a != b of the 4 arms
    c3 = true; j = 0
    for a in R.ARMS, b in R.ARMS
        a == b && continue
        j += 1; sp = respore(sps[2]; arm = a, seq = 2000 + j); R.register!(reg, sp)
        c3 &= caught(() -> R.consume!(reg, sp, SEED, b, 0), "REG-ARM")
    end
    c4 = caught(() -> R.consume!(reg, same_gen, SEED, LIVE, 0), "REG-GEN")       # a bank_1 spore germinating from bank_0
    c5 = caught(() -> R.consume!(reg, other_seed, SEED, LIVE, 0), "REG-SEED")
    c6 = caught(() -> R.register!(reg, sps[6]), "REG-DUP")
    tam = respore(sps[6]; circuit = R.Circuit())
    c7 = caught(() -> R.consume!(reg, tam, SEED, LIVE, 0), "REG-CONTENT")
    # retirement: consumed ids stay as tombstones, unconsumed retired spores are gone, a retired generation takes no new spore
    R.retire!(reg, SEED, LIVE, 0)
    c8 = caught(() -> R.consume!(reg, sps[1], SEED, LIVE, 0), "REG-DOUBLE")
    c9 = caught(() -> R.consume!(reg, sps[7], SEED, LIVE, 0), "REG-UNREGISTERED")
    c10 = caught(() -> R.register!(reg, respore(sps[8]; seq = 5000)), "REG-RETIRED")
    say("    clean consume $clean; double $c1, unregistered $c2, other arm (12 ordered pairs) $c3, same generation $c4, same arm other seed $c5 (also: re-register $c6, altered content $c7; after retirement: double $c8, unconsumed $c9, new spore of a retired generation $c10)")
    clean && c1 && c2 && c3 && c4 && c5 && c6 && c7 && c8 && c9 && c10
end

# ---------------------------------------------------------------- NC-S4
nc("NC-S4", "U_63 structure violations and REF14 positive-weight-only violations (a -1 weight on all 4 arms) refused") do
    clean = R.validate_rep(SC.REF_TRACK) && R.validate_rep(SC.CIRCUIT_NOCTL) && R.validate_rep(R.Circuit())
    v1 = caught(() -> R.validate_rep(R.Circuit([(10, 1, 1)])), "not in U_63")
    v2 = caught(() -> R.validate_rep(R.Circuit([(7, 8, 1)])), "not in U_63")            # hidden -> hidden
    v3 = caught(() -> R.validate_rep(R.Circuit([(1, 10, 1), (1, 10, 1)])), "duplicate")
    v4 = caught(() -> R.validate_rep(R.Circuit([(6, 10, 1), (1, 10, 1)])), "ascending")
    v5 = caught(() -> R.validate_rep(R.Circuit([(1, 10, 2)])), "weight")
    v6 = caught(() -> R.validate_rep(R.Circuit([(1, 10, 1), (6, 11, -1)])), "negative weight")
    neg = R.Circuit([(1, 10, -1), (6, 10, 1), (6, 11, 1), (6, 12, 1), (6, 13, 1)])
    arms4 = true
    for a in R.ARMS
        vm = R.ARM_DEF[a][1]
        yk = vm === :yoked ? R.yoked_of(DONORS, SEED, 0, 1) : nothing
        arms4 &= caught(() -> R.live!(buf, env0, gen0(a, neg, vm; yk = yk)), "negative weight")
    end
    # a settled child with a negative weight is refused by the 2400-bit gate
    preA, preB, preC, pp, w, rec, np, child = fx[]
    negchild = sort!(vcat([(e[1], e[2], e[3]) for e in child], [(1, 10, -1)]))
    rec_n = SC.SporeRec(rec.step, rec.S, rec.cell_rel, rec.cell_B, length(negchild), Float64(length(negchild)) * R.P_EDGE)
    sett = caught(() -> R.verify_settlement_mut(preA, preB, preC, pp, w, rec_n, np, negchild), "negative weight")
    # the mutation never leaves U_63 and never adds a negative edge (keys of the Gen 0 slots, seq 1..200, 3 parents)
    okm = true
    for parent in (SC.CIRCUIT_NOCTL, SC.REF_TRACK, R.Circuit()), slot in 1:24, seq in 1:200
        _, ch, _ = R.mutate(copy(parent), true, SEED, 0, slot, seq)
        okm &= R.validate_rep(ch)
    end
    say("    clean $clean; edge outside U63 $v1, hidden->hidden $v2, duplicate $v3, unsorted $v4, weight 2 $v5, negative weight $v6; -1 weight refused on all 4 arms $arms4; negative child at settlement $sett; mutations stay valid REF14 $okm")
    clean && v1 && v2 && v3 && v4 && v5 && v6 && arms4 && sett && okm
end

# ---------------------------------------------------------------- NC-S5 / NC-S6
nc("NC-S5", "OFF block probe NC: T_unique from the pre-block own vision, n_probe_nc > 0 and difference 0; tampered -> INVALID") do
    tot_n = 0; tot_d = 0; leak_d = 0
    for circ in (SC.REF_TRACK, SC.REF_TRACK_NORET), slot in 1:4
        r = R.live!(buf, env0, gen0(OFFA, circ, :off; slot = slot, probe = :off_nc, is_mut = false))
        tot_n += r.probe.n; tot_d += r.probe.nflip
        rl = R.live!(buf, env0, gen0(OFFA, circ, :off; slot = slot, probe = :off_nc, is_mut = false); tamper = :block_leak)
        leak_d += rl.probe.nflip
    end
    v = R.probe_nc_verdict(tot_n, tot_d)
    say("    n_probe_nc $tot_n, difference $tot_d -> $v; leaky block difference $leak_d -> $(R.probe_nc_verdict(tot_n, leak_d)); synthetic n = 0 -> $(R.probe_nc_verdict(0, 0)); synthetic difference 1 -> $(R.probe_nc_verdict(tot_n, 1))")
    v === :PASS && R.probe_nc_verdict(tot_n, leak_d) === :INVALID && R.probe_nc_verdict(0, 0) === :INVALID && R.probe_nc_verdict(tot_n, 1) === :INVALID
end
nc("NC-S6", "Gen 0 no-vision-edge circuit probe NC: n_probe_nc > 0 and difference 0; tampered -> INVALID") do
    tot_n = 0; tot_d = 0; tam_d = 0
    for slot in 1:4
        r = R.live!(buf, env0, gen0(NOMA, SC.CIRCUIT_NOCTL, :live; slot = slot, probe = :gen0_nc))
        tot_n += r.probe.n; tot_d += r.probe.nflip
        rt = R.live!(buf, env0, gen0(NOMA, SC.REF_TRACK, :live; slot = slot, probe = :gen0_nc))   # vision edges smuggled in
        tam_d += rt.probe.nflip
    end
    v = R.probe_nc_verdict(tot_n, tot_d)
    say("    n_probe_nc $tot_n, difference $tot_d -> $v; circuit with vision edges difference $tam_d -> $(R.probe_nc_verdict(tot_n, tam_d)); synthetic n = 0 -> $(R.probe_nc_verdict(0, 0)); synthetic difference 1 -> $(R.probe_nc_verdict(tot_n, 1))")
    v === :PASS && R.probe_nc_verdict(tot_n, tam_d) === :INVALID && R.probe_nc_verdict(0, 0) === :INVALID && R.probe_nc_verdict(tot_n, 1) === :INVALID
end

# snapshot fixture: bank_0 of each of the 4 arms (the same 3 Gen 0 individuals' spores, owner relabelled), re-evaluated at g = 1
function snap_fixture(banks::Dict{String,Vector{R.Spore}})
    reg = R.Registry([SEED], R.ARMS)
    for a in R.ARMS, sp in banks[a]; R.register!(reg, sp); end
    snaps = Dict{String,Vector{R.SnapEntry}}(); book = Dict{Tuple{Int,String},R.SnapExpect}()
    for a in R.ARMS
        snaps[a], book[(SEED, a)] = R.make_snapshot(SEED, a, banks[a], 1, reg)
    end
    return reg, snaps, book
end
BANKS = Dict(a => [respore(sp; arm = a) for sp in bank3] for a in R.ARMS)
REG1, SNAPS, BOOK = snap_fixture(BANKS)
length(bank3) > R.N_REEVAL || error("fixture: bank3 has only $(length(bank3)) spores")
reeval_viol(c, tamper) = sum(x.input_viol for x in R.run_reeval(SEED, c, SNAPS[R.expected_arm_src(c)], BOOK, 1, DONORS; tamper = tamper).inds)

# ---------------------------------------------------------------- NC-S7 / NC-S8
nc("NC-S7", "OFF own-vision leak detected by the input audit (REF14_OFF_MUT / REEVAL_OFF / EVOLVED_OFF)") do
    rc = R.live!(buf, env0, gen0(OFFA, SC.REF_TRACK_NORET, :off))
    rl = R.live!(buf, env0, gen0(OFFA, SC.REF_TRACK_NORET, :off); tamper = :off_leak)
    lin = rc.input_viol == 0 && rl.input_viol > 0
    re = Dict(c => (reeval_viol(c, :none), reeval_viol(c, :off_leak)) for c in ("REEVAL_OFF", "EVOLVED_OFF"))
    reok = all(v -> v[1] == 0 && v[2] > 0, values(re))
    say("    REF14_OFF_MUT clean violations $(rc.input_viol) (steps $(rc.steps)), leak $(rl.input_viol); REEVAL_OFF clean/leak $(re["REEVAL_OFF"]); EVOLVED_OFF clean/leak $(re["EVOLVED_OFF"])")
    lin && reok
end
nc("NC-S8", "YOKED-2D own-vision leak and s_intero replacement detected (REF14_YOKED_MUT / REEVAL_YOKED_2D / EVOLVED_YOKED)") do
    yk = R.yoked_of(DONORS, SEED, 0, 1)
    rc = R.live!(buf, env0, gen0(YOKA, SC.REF_TRACK, :yoked; yk = yk))
    rl = R.live!(buf, env0, gen0(YOKA, SC.REF_TRACK, :yoked; yk = yk); tamper = :yoked_leak)
    ri = R.live!(buf, env0, gen0(YOKA, SC.REF_TRACK, :yoked; yk = yk); tamper = :intero_swap)
    lin = rc.input_viol == 0 && rl.input_viol > 0 && ri.input_viol > 0 && 250 <= yk.shift <= 750
    re = Dict(c => (reeval_viol(c, :none), reeval_viol(c, :yoked_leak), reeval_viol(c, :intero_swap)) for c in ("REEVAL_YOKED_2D", "EVOLVED_YOKED"))
    reok = all(v -> v[1] == 0 && v[2] > 0 && v[3] > 0, values(re))
    say("    REF14_YOKED_MUT shift $(yk.shift); clean violations $(rc.input_viol); own-vision leak $(rl.input_viol); s_intero replaced $(ri.input_viol); REEVAL_YOKED_2D clean/leak/intero $(re["REEVAL_YOKED_2D"]); EVOLVED_YOKED clean/leak/intero $(re["EVOLVED_YOKED"])")
    lin && reok
end

# ---------------------------------------------------------------- NC-S9
nc("NC-S9", "b_const edge exemption (KC upkeep or P_EDGE billing) detected") do
    rc = R.live!(buf, env0, gen0(NOMA, SC.CIRCUIT_NOCTL, :live))
    rk = R.live!(buf, env0, gen0(NOMA, SC.CIRCUIT_NOCTL, :live); tamper = :kc_exempt)
    pe = caught(() -> R.live!(buf, env0, gen0(NOMA, SC.CIRCUIT_NOCTL, :live); tamper = :bconst_exempt), "SETTLE-4")
    say("    clean KC violations $(rc.kc_viol); KC exemption violations $(rk.kc_viol); P_EDGE exemption refused $pe")
    rc.kc_viol == 0 && rk.kc_viol > 0 && pe
end

# ---------------------------------------------------------------- NC-S10
nc("NC-S10", "conservative C_req look-ahead deviation (paying n_parent instead of n_parent + 1) refused") do
    b = SC.SimBuf(); w = b.w
    fill!(w.A, 0.0); fill!(w.B, 0.0); fill!(w.C, 0x00)
    w.port.reservoir = SC.RESERVOIR; w.port.inflow = 0.0; w.port.outflow = 0.0
    for x in 5:11; i = SC.site(x, 12); w.B[i] = SC.THETA_EXIST + 1.5 * R.P_EDGE; w.C[i] = 1; end
    ind = R.Ind(SEED, 0, 1, NOMA, false, copy(SC.CIRCUIT_NOCTL), :live, nothing, nothing, :none)
    qs = [SC.q_units_fast(w.B[SC.site(x, 12)]) for x in 5:11]
    w0 = deepcopy(w)
    sp, _ = R.settle!(b, w, ind, 4, 0, 1)
    clean = sp === nothing && w.B == w0.B && w.C == w0.C
    lax = caught(() -> R.settle!(b, w, ind, 4, 0, 1; tamper = :creq_lax), "SETTLE-1")
    say("    7-cell row, q units $(qs): remainder pays 4 = n_parent < C_req 5; conservative rule cuts nothing $clean; lax rule refused $lax")
    clean && lax
end

# ---------------------------------------------------------------- NC-S11
nc("NC-S11", "freeze (s95-1, s95-0-dev, s95-0), [unchanged_refs], params and smoke.fingerprint tampering refused; NC record: 18 single drops, 18 duplicates, all missing, FAIL, extra NC-S19 refused; a required path swapped for a real file (real sha) and an appended contradicting verdict refused") do
    e1 = R.parse_freeze(R.FREEZE_S951); e2 = R.parse_freeze(R.FREEZE_S950_DEV); e3 = R.parse_freeze(R.FREEZE_S950); refs = R.unchanged_refs()
    clean = R.check_entries(e1, 2, "s1") == 2 && R.check_entries(e2, 5, "d") == 5 && R.check_entries(e3, 2, "s0") == 2 &&
            R.check_entries(refs, 9, "u") == 9 && R.check_params()
    flip(h) = (h[1] == 'a' ? 'b' : 'a') * h[2:end]
    t1 = caught(() -> R.check_entries([(flip(e1[1][1]), e1[1][2]), e1[2]], 2, "s1"), "sha mismatch")      # predictions.toml sha
    t1b = caught(() -> R.check_entries([e1[1], (flip(e1[2][1]), e1[2][2])], 2, "s1"), "sha mismatch")     # spec sha
    t1c = caught(() -> R.check_entries(e1[1:1], 2, "s1"), "1 entries")
    t1d = caught(() -> R.check_entries([e1[1], e1[1]], 2, "s1"), "twice")
    t2 = caught(() -> R.check_entries(e2[1:4], 5, "d"), "4 entries")
    t2b = caught(() -> R.check_entries([(flip(e2[4][1]), e2[4][2]); e2[[1:3; 5]]], 5, "d"), "sha mismatch")
    t3 = caught(() -> R.check_entries([(flip(e3[2][1]), e3[2][2]), e3[1]], 2, "s0"), "sha mismatch")
    t4 = caught(() -> R.check_entries([(flip(refs[7][1]), refs[7][2]); refs[[1:6; 8:9]]], 9, "u"), "sha mismatch")
    t5 = caught(() -> R.check_entries([(refs[1][1][1:63], refs[1][2]); refs[2:9]], 9, "u"), "64 hex")
    tp = R.predictions_toml(); tp["params"]["P_DEL"] = 0.20
    t6 = caught(() -> R.check_params(tp), "PARAMS: P_DEL")
    tq = R.predictions_toml(); tq["gates"]["probe_min_contrib_ind"] = 11
    t7 = caught(() -> R.check_params(tq), "PARAMS: probe_min_contrib_ind")
    shas = R.script_shas(); fz = R.freeze_shas(); so = bytes2hex(sha256("synthetic smoke.out"))
    gs = ["GS-$k" => true for k in 0:5]
    txt = R.fingerprint_text(shas, fz, so, gs)
    fclean = R.check_fingerprint(txt, shas, fz, so)
    f1 = caught(() -> R.check_fingerprint(replace(txt, "run=$(shas.run)" => "run=$(flip(shas.run))"), shas, fz, so), "run sha")
    f2 = caught(() -> R.check_fingerprint(txt, shas, fz, flip(so)), "smoke.out sha")
    f3 = caught(() -> R.check_fingerprint(R.fingerprint_text(shas, fz, so, ["GS-$k" => k != 4 for k in 0:5]), shas, fz, so), "not all PASS")
    f4 = caught(() -> R.check_fingerprint(txt, shas, (s951 = flip(fz.s951), s950 = fz.s950, s950dev = fz.s950dev), so), "freeze-s95-1 sha")
    f5 = caught(() -> R.check_fingerprint(txt, shas, (s951 = fz.s951, s950 = flip(fz.s950), s950dev = fz.s950dev), so), "freeze-s95-0 sha")
    f6 = caught(() -> R.check_fingerprint(txt, shas, (s951 = fz.s951, s950 = fz.s950, s950dev = flip(fz.s950dev)), so), "freeze-s95-0-dev sha")
    f7 = caught(() -> R.check_fingerprint(replace(txt, "core=$(shas.core)" => "core=$(flip(shas.core))"), shas, fz, so), "core sha")
    ncl(k) = @sprintf("%-7s %s : %s", "NC-S$k", "PASS", "synthetic")
    tail = "passed 18/18\nscript_sha256 run=$(shas.run) nc=$(shas.nc) core=$(shas.core)\nverdict = ALL_18_NC_PASS\n"
    mkrec(ks) = join([ncl(k) for k in ks], "\n") * "\n" * tail
    rec = mkrec(1:18)
    rclean = R.check_nc_record(rec, shas)
    r1 = caught(() -> R.check_nc_record(replace(rec, "core=$(shas.core)" => "core=$(flip(shas.core))"), shas), "differs")
    r1b = caught(() -> R.check_nc_record(replace(rec, "nc=$(shas.nc)" => "nc=$(flip(shas.nc))"), shas), "differs")
    r2 = caught(() -> R.check_nc_record(replace(rec, "ALL_18_NC_PASS" => "NC_FAIL"), shas), "verdict")
    r3 = all(k -> caught(() -> R.check_nc_record(mkrec(setdiff(1:18, k)), shas), "NC-S$k has 0 PASS lines"), 1:18)   # one line missing
    r4 = all(k -> caught(() -> R.check_nc_record(mkrec(sort([1:18; k])), shas), "NC-S$k has 2 PASS lines"), 1:18)   # one line twice
    r5 = caught(() -> R.check_nc_record(tail, shas), "NC-S1 has 0 PASS lines")                                     # all 18 missing
    r6 = caught(() -> R.check_nc_record(replace(rec, ncl(7) => @sprintf("%-7s %s : %s", "NC-S7", "FAIL", "synthetic")), shas), "NC-S7 has 0")
    r7 = caught(() -> R.check_nc_record(rec * @sprintf("%-7s %s : %s", "NC-S19", "PASS", "synthetic") * "\n", shas), "19 NC result lines")
    r8 = caught(() -> R.check_nc_record(replace(rec, r"(?m)^script_sha256.*\n" => ""), shas), "no script_sha256")
    # I-R r1 P3-2a: a required path replaced by another existing file listed with its real sha (the sha check alone passes it)
    swap(es, j, rel) = [k == j ? (R.relsha(rel), rel) : es[k] for k in 1:length(es)]
    sw1 = swap(e1, findfirst(e -> e[2] == "discussion/specs/S95-1-draft-spatial-evo-opt.md", e1), "discussion/specs/S95-0-draft-spatial-2d.md")
    sw2 = swap(e2, findfirst(e -> e[2] == "experiments/s95_0_spatial_2d/dev_check.jl", e2), "experiments/s95_0_spatial_2d/predictions.toml")
    sw3 = swap(e3, findfirst(e -> e[2] == "discussion/specs/S95-0-draft-spatial-2d.md", e3), "discussion/specs/S95-1-draft-spatial-evo-opt.md")
    p0 = R.check_entries(sw1, 2, "s1") == 2 && R.check_entries(sw2, 5, "d") == 5 && R.check_entries(sw3, 2, "s0") == 2   # real shas
    p1 = R.check_entries(e1, 2, "s1"; paths = R.FREEZE_S951_PATHS) == 2 && R.check_entries(e2, 5, "d"; paths = R.FREEZE_S950_DEV_PATHS) == 5 &&
         R.check_entries(e3, 2, "s0"; paths = R.FREEZE_S950_PATHS) == 2
    p2 = caught(() -> R.check_entries(sw1, 2, "s1"; paths = R.FREEZE_S951_PATHS), "path set differs") &&
         caught(() -> R.check_entries(sw2, 5, "d"; paths = R.FREEZE_S950_DEV_PATHS), "path set differs") &&
         caught(() -> R.check_entries(sw3, 2, "s0"; paths = R.FREEZE_S950_PATHS), "path set differs")
    # I-R r1 P3-2b: a clean record with a contradicting verdict appended (also indented, and the fail label outside a verdict line)
    fl = "NC_" * "FAIL"                                 # never written literally into this record
    v1 = caught(() -> R.check_nc_record(rec * "verdict = $fl\n", shas), "2 verdict lines")
    v2 = caught(() -> R.check_nc_record(rec * "  verdict = $fl\n", shas), "2 verdict lines")
    v3 = caught(() -> R.check_nc_record(rec * "note $fl\n", shas), "contains $fl")
    say("    clean freeze-s95-1/dev/s95-0/refs/params $clean, fingerprint $fclean, NC record $rclean; freeze-s95-1 predictions sha $t1, spec sha $t1b, line dropped $t1c, line duplicated $t1d; dev line dropped $t2, dev sha $t2b; freeze-s95-0 sha $t3; ref sha (s95_0_core.jl) $t4, ref 63 hex $t5; params P_DEL $t6, probe_min_contrib_ind $t7")
    say("    fingerprint run $f1, smoke.out $f2, GS FAIL $f3, freeze-s95-1 $f4, freeze-s95-0 $f5, freeze-s95-0-dev $f6, core $f7; NC record core $r1, nc $r1b, verdict $r2, each NC line missing (18 cases) $r3, each NC line twice (18 cases) $r4, all 18 missing $r5, NC-S7 FAIL $r6, extra NC-S19 $r7, no script_sha256 $r8")
    say("    required path swapped for a real file with its real sha (3 freeze files): sha-only check passes $p0, required sets pass clean $p1, swap refused $p2; clean record + appended contradicting verdict refused $v1, indented $v2, fail label on another line $v3")
    clean && fclean && rclean && t1 && t1b && t1c && t1d && t2 && t2b && t3 && t4 && t5 && t6 && t7 && f1 && f2 && f3 && f4 && f5 && f6 && f7 &&
        r1 && r1b && r2 && r3 && r4 && r5 && r6 && r7 && r8 && p0 && p1 && p2 && v1 && v2 && v3
end

# ---------------------------------------------------------------- NC-S12
nc("NC-S12", "seed guard (evaluation / reserve / margin / synthetic / S95-0 seeds) and the exclusive start lock (O_CREAT | O_EXCL); main_run with a failing GS-0 leaves no lock and no output") do
    s1 = caught(() -> R.seed_guard(:smoke, 951001), "refused in smoke")
    s2 = caught(() -> R.seed_guard(:smoke, 951016), "refused in smoke")
    s3 = caught(() -> R.seed_guard(:smoke, 959101), "reserve test seed")
    s4 = caught(() -> R.seed_guard(:smoke, 950001), "S95-0 seed")
    s5 = caught(() -> R.seed_guard(:run, 959998), "not an evaluation seed")
    s6 = caught(() -> R.seed_guard(:run, 959108), "reserve test seed")
    s7 = caught(() -> R.seed_guard(:run, 951017), "margin")
    s8 = caught(() -> R.seed_guard(:run, 950016), "S95-0 seed")
    s9 = caught(() -> R.seed_guard(:run, 959999), "S95-0 seed")
    s10 = caught(() -> R.seed_guard(:run, 959004), "S95-0 seed")
    s11 = caught(() -> R.seed_guard(:run, 950020), "S95-0 seed")
    s12 = caught(() -> R.genv(951001, 0), "refused in nc")                      # the guard sits in front of every environment
    ok = R.seed_guard(:smoke, SEED) == SEED && R.seed_guard(:run, 951001) == 951001   # the predicate only; nothing is run
    # the exclusive start record, in temporary directories outside the repository only (never out/s95_1.run.lock)
    prod_before = ispath(R.RUN_LOCK) || ispath(R.RUN_OUT)
    td1 = mktempdir(); lp1 = joinpath(td1, "s95_1.run.lock"); op1 = joinpath(td1, "s95_1.out")
    l0 = R.acquire_run_lock(lp1, op1, R.run_lock_info(R.script_shas())) == lp1 && occursin("pid=$(getpid())", read(lp1, String))
    l1 = caught(() -> R.acquire_run_lock(lp1, op1, "second"), "RUN-LOCK")                       # lock exists -> refused
    l1b = !occursin("second", read(lp1, String))                                                # and left untouched
    td2 = mktempdir(); lp2 = joinpath(td2, "s95_1.run.lock"); op2 = joinpath(td2, "s95_1.out"); write(op2, "x")
    l2 = caught(() -> R.acquire_run_lock(lp2, op2, "x"), "consumed once") && !ispath(lp2)      # s95_1.out exists -> refused
    td3 = mktempdir(); lp3 = joinpath(td3, "s95_1.run.lock"); op3 = joinpath(td3, "s95_1.out")
    t = [Threads.@spawn(try; R.acquire_run_lock(lp3, op3, "task $j"); true; catch e; e isa R.RunLockError || rethrow(); false; end) for j in 1:8]
    l3 = count(fetch.(t)) == 1                                                                  # 8 racing starts: exactly one wins
    l4 = caught(() -> R.acquire_run_lock(R.RUN_LOCK, joinpath(td3, "none.out"), "x"), "--mode run only")   # production path in nc
    # I-R r1 P3-1: main_run with a failing GS-0 (temporary dirs): the error propagates, neither the lock nor the output exists;
    # a GS-0 that passes while a lock appears before acquire_run_lock: refused, the other lock untouched, no output
    td4 = mktempdir(); lp4 = joinpath(td4, "s95_1.run.lock"); op4 = joinpath(td4, "s95_1.out")
    m1 = caught(() -> R.main_run(; lockp = lp4, outp = op4, gs0f = (m; say = println) -> error("GS0-SYNTH: synthetic GS-0 failure")), "GS0-SYNTH")
    m1b = !ispath(lp4) && !ispath(op4) && isempty(readdir(td4))
    td5 = mktempdir(); lp5 = joinpath(td5, "s95_1.run.lock"); op5 = joinpath(td5, "s95_1.out")
    m2 = caught(() -> R.main_run(; lockp = lp5, outp = op5, gs0f = (m; say = println) -> (write(lp5, "other start"); R.script_shas())), "RUN-LOCK")
    m2b = read(lp5, String) == "other start" && !ispath(op5) && readdir(td5) == ["s95_1.run.lock"]
    l5 = !prod_before && !ispath(R.RUN_LOCK) && !ispath(R.RUN_OUT)
    say("    smoke 951001 $s1, smoke 951016 $s2, smoke 959101 $s3, smoke 950001 $s4, run 959998 $s5, run 959108 $s6, run 951017 $s7, run 950016 $s8, run 959999 $s9, run 959004 $s10, run 950020 $s11, env 951001 in nc $s12; allowed pairs $ok")
    say("    start lock (temporary dirs): created with pid $l0; existing lock refused $l1 (untouched $l1b); existing s95_1.out refused $l2; 8 racing starts one winner $l3 (threads $(Threads.nthreads())); production path refused outside run $l4; out/s95_1.run.lock and out/s95_1.out absent $l5")
    say("    main_run (temporary dirs): failing gs0f propagates $m1, no lock / no output $m1b; lock appearing after GS-0 refused $m2, that lock untouched and no output $m2b")
    s1 && s2 && s3 && s4 && s5 && s6 && s7 && s8 && s9 && s10 && s11 && s12 && ok && l0 && l1 && l1b && l2 && l3 && l4 && l5 && m1 && m1b && m2 && m2b
end

# ---------------------------------------------------------------- NC-S13
nc("NC-S13", "4 arms forward / reverse order bit-identical; S95-1:mut / S95-1:pick arm-independent; p_mut = 0.16 boundaries (0.08 / 0.16), DEL at 0 edges and ADD at 63 edges -> NONE; a port_exact deferral settles later with emit_seq 1 and the seq-1 child") do
    function gen0_all(order_arms, order_slots, b)
        d = Dict{Tuple{String,Int},R.IndResult}()
        for a in order_arms, slot in order_slots
            vm, im = R.ARM_DEF[a]
            yk = vm === :yoked ? R.yoked_of(DONORS, SEED, 0, slot) : nothing
            d[(a, slot)] = R.live!(b, env0, R.Ind(SEED, 0, slot, a, im, copy(SC.CIRCUIT_NOCTL), vm, yk, nothing, :none))
        end
        return d
    end
    b = SC.SimBuf()
    f = gen0_all(R.ARMS, 1:R.N_POP, b); r = gen0_all(reverse(R.ARMS), R.N_POP:-1:1, b)
    same = all(k -> f[k].digest == r[k].digest, collect(keys(f))) && length(f) == 4 * R.N_POP
    distinct = length(unique(f[(a, 1)].digest for a in R.ARMS)) >= 3
    # the mutation draws of equal keys are equal across the 3 mutating arms, and equal to the arm-free key
    tags = Dict{Tuple{Int,Int},Set{UInt32}}(); kinds = Dict{Tuple{Int,Int},Set{Any}}()
    for a in R.MUT3, slot in 1:R.N_POP, sp in f[(a, slot)].spores
        push!(get!(tags, (slot, sp.seq), Set{UInt32}()), sp.tag)
        push!(get!(kinds, (slot, sp.seq), Set{Any}()), (sp.kind, sp.circuit))
        sp.tag == R.mut_tag(SEED, 0, slot, sp.seq) || error("tag of $(a) differs from the arm-free key")
    end
    common = all(v -> length(v) == 1, values(tags)) && all(v -> length(v) == 1, values(kinds))
    nomut0 = all(slot -> all(sp -> sp.kind === :NONE && sp.tag == 0x00000000, f[(NOMA, slot)].spores), 1:R.N_POP)
    armed(a, slot, seq) = SC.derive_u32("S95-1:mut", SEED, a, 0, slot, seq)
    det = armed(LIVE, 1, 1) != armed(OFFA, 1, 1)
    # the pick of g = 1 from the 3 mutating arms' (identical-content) bank_0: the same ids in the same order
    banks = Dict(a => sort(vcat([f[(a, s)].spores for s in 1:R.N_POP]...); by = R.spore_id) for a in R.MUT3)
    picks = Dict(a => R.pick_spores(banks[a], R.N_POP, slot -> R.pick_tag(SEED, 1, slot)) for a in R.MUT3)
    pick_ok = all(a -> map(R.spore_id, picks[a]) == map(R.spore_id, picks[LIVE]), R.MUT3) &&
              map(R.spore_id, R.pick_spores(reverse(banks[LIVE]), R.N_POP, slot -> R.pick_tag(SEED, 1, slot))) == map(R.spore_id, picks[LIVE]) &&
              length(unique(map(R.spore_id, picks[LIVE]))) == length(picks[LIVE])
    # p_mut boundaries
    bd = R.P_DEL + R.P_ADD == 0.16 && R.mut_kind(prevfloat(0.08)) === :DEL && R.mut_kind(0.08) === :ADD &&
         R.mut_kind(prevfloat(0.16)) === :ADD && R.mut_kind(0.16) === :NONE && R.mut_kind(0.0) === :DEL && R.mut_kind(0.999) === :NONE
    u1(seq) = SC.Mulberry(Int64(R.mut_tag(SEED, 0, 1, seq)))()
    us = [u1(seq) for seq in 1:20000]
    fdel = count(<(0.08), us) / length(us); fadd = count(u -> 0.08 <= u < 0.16, us) / length(us)
    rates = abs(fdel - 0.08) < 0.01 && abs(fadd - 0.08) < 0.01
    # empty parent: DEL -> NONE; full parent (63 edges): ADD -> NONE; 62 edges: ADD gives the one missing pair
    sdel = findfirst(seq -> u1(seq) < 0.08, 1:20000); sadd = findfirst(seq -> 0.08 <= u1(seq) < 0.16, 1:20000)
    full = R.Circuit([(a, b, 1) for (a, b) in SC.U63])
    k0, c0, _ = R.mutate(R.Circuit(), true, SEED, 0, 1, sdel)
    k63, c63, _ = R.mutate(copy(full), true, SEED, 0, 1, sadd)
    miss = full[17]; p62 = [e for e in full if e != miss]
    k62, c62, _ = R.mutate(copy(p62), true, SEED, 0, 1, sadd)
    edge = k0 === :NONE && isempty(c0) && k63 === :NONE && c63 == full && k62 === :ADD && c62 == full
    # a deferral redraws the same emit_seq: the same (kind, child) every time
    rep = all(seq -> R.mutate(copy(SC.CIRCUIT_NOCTL), true, SEED, 0, 3, seq)[1:2] == R.mutate(copy(SC.CIRCUIT_NOCTL), true, SEED, 0, 3, seq)[1:2], 1:300)
    ndef = sum(f[(a, s)].deferred for a in R.ARMS for s in 1:R.N_POP)
    # I-R r1: a real port_exact deferral in a synthetic world (:port_defer_once) and its later settlement through settle!;
    # the slot is one whose emit_seq 1 draws a real mutation (DEL / ADD) and emit_seq 2 a different (kind, child), so an advanced
    # seq would show
    ks = findfirst(k -> R.mutate(copy(SC.CIRCUIT_NOCTL), true, SEED, 0, k, 1)[1] !== :NONE &&
                        R.mutate(copy(SC.CIRCUIT_NOCTL), true, SEED, 0, k, 1)[1:2] != R.mutate(copy(SC.CIRCUIT_NOCTL), true, SEED, 0, k, 2)[1:2], 1:R.N_POP)
    ks === nothing && error("fixture: no slot with distinct emit_seq 1 / 2 draws")
    kd, cd, td = R.mutate(copy(SC.CIRCUIT_NOCTL), true, SEED, 0, ks, 1)
    rc = R.live!(b, env0, gen0(LIVE, SC.CIRCUIT_NOCTL, :live; slot = ks))
    nset = Ref(0)
    rd = R.live!(b, env0, gen0(LIVE, SC.CIRCUIT_NOCTL, :live; slot = ks); tamper = :port_defer_once, on_settle = (_...) -> (nset[] += 1))
    isempty(rd.spores) && error("fixture: no settlement after the deferral")
    sp1 = rd.spores[1]
    pdef = rd.deferred >= 1 && rc.deferred == 0 && count(sp -> sp.seq == 1, rd.spores) == 1 && nset[] == rd.n_spores &&
           sp1.seq == 1 && kd !== :NONE && sp1.circuit == cd && sp1.kind === kd && sp1.tag == td && sp1.tag == R.mut_tag(SEED, 0, ks, 1) &&
           sp1.circuit != R.mutate(copy(SC.CIRCUIT_NOCTL), true, SEED, 0, ks, 2)[2] &&
           !isempty(rc.spores) && sp1.rec.step > rc.spores[1].rec.step
    say(@sprintf("    port deferral (slot %d, :port_defer_once): port_deferred_count %d (clean %d), settlements through settle! %d (on_settle %d), first settled spore seq %d at step %d (clean first cut at step %d), kind %s == mutate(seq=1) %s, child == mutate(seq=1) %s, != mutate(seq=2) %s -> %s",
                 ks, rd.deferred, rc.deferred, rd.n_spores, nset[], sp1.seq, sp1.rec.step, isempty(rc.spores) ? -1 : rc.spores[1].rec.step,
                 sp1.kind, kd, sp1.circuit == cd, sp1.circuit != R.mutate(copy(SC.CIRCUIT_NOCTL), true, SEED, 0, ks, 2)[2], pdef))
    say(@sprintf("    forward == reverse for %d individuals %s (arms distinct %s); %d mutation keys, one tag and one (kind, child) each %s; NOMUT draws nothing %s; arm-keyed tag detected %s; g = 1 pick identical across the 3 mutating arms, order-free and non-replacing %s",
                 length(f), same, distinct, length(tags), common, nomut0, det, pick_ok))
    say(@sprintf("    boundaries 0.08 / 0.16 %s; first-draw rates DEL %.4f ADD %.4f over 20000 keys %s; DEL at 0 edges -> %s, ADD at 63 edges -> %s, ADD at 62 edges -> %s (%s); same key redraw identical %s; port deferrals in the 96 Gen 0 lives %d",
                 bd, fdel, fadd, rates, k0, k63, k62, edge, rep, ndef))
    same && distinct && common && nomut0 && det && pick_ok && bd && rates && edge && rep && pdef
end

# ---------------------------------------------------------------- NC-S14
nc("NC-S14", "exact one-sided Wilcoxon; overall gate: 6 classes, INVALID > HOLD_GEN0_COLLAPSE, both PARTIAL classes name the failed gates and the re-evaluated individuals") do
    cases = [(collect(1.0:16.0), 1 / 65536), ([1.0, 2, 3, 4, 5], 1 / 32), ([1.0, -1.0], 0.75), ([0.0, 0.0, 3.0], 0.5),
             (zeros(16), 1.0), ([2.0, 2.0, -1.0], 0.25), ([-1.0, -2, -3], 1.0), ([1.0, 1, 1, -1], 5 / 16)]
    ok = true
    for (d, p) in cases
        q = R.wilcoxon_p(d); ok &= q == p
        say(@sprintf("    d = %-40s p = %.8f (expected %.8f) %s", first(string(d), 40), q, p, q == p))
    end
    t0 = R.pair_test([fill(1, 11); fill(0, 5)], zeros(Int, 16))          # 11 wins: fails on wins
    t1 = R.pair_test([fill(-1, 8); fill(1, 8)], zeros(Int, 16))          # median 0: not > 0
    t2 = R.pair_test(collect(1:16), zeros(Int, 16))
    t3 = R.pair_test([fill(1, 12); fill(-100, 4)], zeros(Int, 16))       # 12 wins, median > 0, p large
    say("    pair tests: 11 wins pass $(t0.pass); median-0 pass $(t1.pass) (median $(t1.med)); 16 wins pass $(t2.pass); 12 wins with p = $(round(t3.p; digits = 4)) pass $(t3.pass)")
    ok &= !t0.pass && !t1.pass && t1.med == 0.0 && t2.pass && !t3.pass && t3.p >= 0.05
    pg_ok = (true, 16, 16); pg_ins = (:INSUFFICIENT, 11, 11); pg_fail = (false, 16, 11)
    nind = ["REEVAL_LIVE" => 384, "EVOLVED_OFF" => 380]
    G(; invalid = String[], gen0 = 0, pg = pg_ok, a = true, b = true, c3a = true, c3b = true, c4a = true, c4b = true) =
        R.overall_gate(; invalid = invalid, gen0_empty = gen0, probe_live = pg, e2a = a, e2b = b, e3a = c3a, e3b = c3b, e4a = c4a, e4b = c4b, n_ind = nind)
    g = Dict(
        "pass" => G(), "invalid" => G(; invalid = ["LEDGER"]), "invalid+collapse" => G(; invalid = ["DETERMINISM"], gen0 = 16),
        "insufficient+collapse" => G(; pg = pg_ins, gen0 = 4), "collapse" => G(; gen0 = 4), "gen0 3" => G(; gen0 = 3),
        "collapse+fail" => G(; gen0 = 5, a = false), "e4a" => G(; c4a = false), "e4b" => G(; c4b = false), "e4ab" => G(; c4a = false, c4b = false),
        "e3a" => G(; c3a = false), "e3ab" => G(; c3a = false, c3b = false), "e3b+e4a" => G(; c3b = false, c4a = false),
        "e2a" => G(; a = false), "e2b" => G(; b = false), "e2c" => G(; pg = pg_fail), "e2a+e3" => G(; a = false, c3a = false, c4b = false))
    for k in sort(collect(keys(g))); say(@sprintf("    %-22s -> %s", k, g[k])); end
    pn = "; re-evaluated individuals REEVAL_LIVE=384, EVOLVED_OFF=380)"
    gok = g["pass"] == "PHASE2_SPATIAL_PASS" && g["invalid"] == "INVALID [LEDGER]" && g["invalid+collapse"] == "INVALID [DETERMINISM]" &&
          g["insufficient+collapse"] == "INVALID [INSUFFICIENT_PROBE_STEPS]" && g["collapse"] == "HOLD_GEN0_COLLAPSE" &&
          g["gen0 3"] == "PHASE2_SPATIAL_PASS" && g["collapse+fail"] == "HOLD_GEN0_COLLAPSE" &&
          g["e4a"] == "STAGE_PARTIAL_HOLD [NOCTL_NOT_BEATEN] (failed: E4a" * pn && g["e4b"] == "STAGE_PARTIAL_HOLD [NOCTL_NOT_BEATEN] (failed: E4b" * pn &&
          g["e4ab"] == "STAGE_PARTIAL_HOLD [NOCTL_NOT_BEATEN] (failed: E4a+E4b" * pn &&
          g["e3a"] == "STAGE_PARTIAL_HOLD [EVOL_GAP_UNPROVEN] (failed: E3a" * pn && g["e3ab"] == "STAGE_PARTIAL_HOLD [EVOL_GAP_UNPROVEN] (failed: E3a+E3b" * pn &&
          g["e3b+e4a"] == "STAGE_PARTIAL_HOLD [EVOL_GAP_UNPROVEN] (failed: E3b" * pn &&
          g["e2a"] == "HOLD_NO_SPATIAL_GAIN" && g["e2b"] == "HOLD_NO_SPATIAL_GAIN" && g["e2c"] == "HOLD_NO_SPATIAL_GAIN" && g["e2a+e3"] == "HOLD_NO_SPATIAL_GAIN"
    # same-lineage joint counts
    d2a = [1.0, 1, 1, -1, 0, 1]; d2b = [1.0, 1, 1, 1, 1, -1]; pc = [true, true, false, true, true, true]; d4a = [1.0, -1, 1, 1, 1, 1]
    jc = R.joint_counts(d2a, d2b, pc, d4a)
    say("    joint counts on a 6-lineage fixture: n_joint_causal $(jc[1]) (expected 2), n_joint_all $(jc[2]) (expected 1)")
    ok && gok && jc == (2, 1)
end

# ---------------------------------------------------------------- NC-S15
nc("NC-S15", "external capital ledger, 2 layers: Gen 0 vs bf(RESERVOIR) (GEN0_TOL = 4 eps) catches +2^-30; the independent recomputation catches +2^-44") do
    es = R.LedgerEntry[]
    for sp in r_live.spores[1:3]
        R.germinate!(buf, sp.rec)
        push!(es, R.LedgerEntry("germ $(R.spore_id(sp))", sp.rec.cell_B, nothing, R.germ_expected(sp.rec), R.exact_total(buf.w)))
    end
    SC.reset_world!(buf, env0.dirs[1])
    push!(es, R.LedgerEntry("gen0", nothing, env0.dirs, R.gen0_ledger(env0), R.exact_total(buf.w)))
    clean = R.verify_ledger(es)[1] == 4
    e = es[1]
    cbt = (nextfloat(e.cell_B[1]), e.cell_B[2], e.cell_B[3])
    t1 = caught(() -> R.verify_ledger([R.LedgerEntry(e.what, cbt, nothing, e.expected, e.actual); es[2:end]]), "independent recomputation")
    act = bigcopy(e.actual); SC.add_d!(act, 2.0^-40)
    t2 = caught(() -> R.verify_ledger([R.LedgerEntry(e.what, e.cell_B, nothing, e.expected, act); es[2:end]]), "initial world total")
    # layer 2: +2^-44 is inside the RESERVOIR bound (2^-44 < 4 eps - 2.73e-13), so only the ref_fresh recomputation catches it
    g = es[4]; gx = bigcopy(g.expected); SC.add_d!(gx, 2.0^-44)
    inside = abs(R.check_gen0_capital(gx, "+2^-44")) < R.GEN0_TOL                       # layer 1 alone does not see it
    t3 = caught(() -> R.verify_ledger([es[1:3]; R.LedgerEntry(g.what, nothing, g.gen0, gx, bigcopy(gx))]), "independent recomputation")
    dev = Float64(g.expected - big(2000.0))
    # layer 1: one synthetic Gen 0 world against bf(RESERVOIR) itself (not against ref_fresh, which shares the port_take! roundings)
    w0 = SC.reset_world!(buf, env0.dirs[1]); z0 = R.exact_total(w0)
    d0 = R.check_gen0_capital(z0, "synthetic Gen 0")
    direct = abs(d0) < 4 * eps(SC.RESERVOIR) && R.GEN0_TOL == 4 * eps(SC.RESERVOIR) && d0 != 0.0
    wp = deepcopy(w0); wp.port.reservoir += 2.0^-30; zp = R.exact_total(wp)
    wb = deepcopy(w0); ib = findfirst(!=(0x00), wb.C); wb.B[ib] += 2.0^-30; zb = R.exact_total(wb)
    p1 = caught(() -> R.check_gen0_capital(zp, "port +2^-30"), "differs from RESERVOIR")
    p2 = caught(() -> R.check_gen0_capital(zb, "B +2^-30"), "differs from RESERVOIR")
    # the tampered world with a self-consistent record (expected == actual) is refused by the RESERVOIR layer of verify_ledger
    p3 = caught(() -> R.verify_ledger([R.LedgerEntry("gen0 port", nothing, env0.dirs, zp, bigcopy(zp))]), "differs from RESERVOIR")
    p4 = caught(() -> R.verify_ledger([R.LedgerEntry("gen0 B", nothing, env0.dirs, zb, bigcopy(zb))]), "differs from RESERVOIR")
    # the batch audit used by the lineages records a ledger failure (and the Gen 0 layer throws)
    rg = R.live!(buf, env0, gen0(NOMA, SC.CIRCUIT_NOCTL, :live))
    au = R.WorldAudit(); R.audit_add!(au, "clean", [rg]); aok = isempty(au.ledger_err) && au.ledger_n == 1 && au.n_gen0 == 1
    rgt = R.IndResult((getfield(rg, f) for f in fieldnames(R.IndResult))...)
    rgx = R.IndResult(rg.slot, rg.steps, rg.spores, rg.n_spores, rg.deferred, rg.maxerr, rg.track, rg.intero_on, rg.vis_on, rg.probe,
                      rg.kc_viol, rg.input_viol, rg.classes, (gx, bigcopy(gx)), rg.cap, rg.dirs, rg.env_g, rg.yoke_id, rg.yshift,
                      rg.digest, rg.vis_rec, rg.inp_rec, rg.intero_rec, rg.trace, rg.pre_first, rg.first_cut, rg.circuit, rg.init_kind)
    au2 = R.WorldAudit(); R.audit_add!(au2, "tampered", [rgt, rgx]); abad = occursin("independent recomputation", au2.ledger_err)
    say(@sprintf("    layer 1: synthetic Gen 0 world exact_total - bf(RESERVOIR) = %.6e (GEN0_TOL = 4 eps(RESERVOIR) = %.6e) within %s; port +2^-30 refused %s, B +2^-30 refused %s; ledger with self-consistent port tamper %s, B tamper %s",
                 d0, R.GEN0_TOL, direct, p1, p2, p3, p4))
    say("    layer 2: clean 4 worlds $clean (Gen 0 exact capital - RESERVOIR = $(dev)); carrier +1 ulp $t1, world total +2^-40 $t2, Gen 0 capital +2^-44 inside GEN0_TOL $inside and caught by the recomputation $t3; batch audit clean $aok, +2^-44 record flagged $abad")
    clean && t1 && t2 && inside && t3 && direct && p1 && p2 && p3 && p4 && aok && abad
end

# ---------------------------------------------------------------- NC-S16
nc("NC-S16", "germination placement tampering (shift, torus wrap) detected") do
    sp = r_live.spores[1]
    w = R.germinate!(buf, sp.rec); clean = R.verify_germination(w, sp.rec)
    wr = SC.make_world(reservoir = SC.RESERVOIR, spontaneous = false)
    for k in 1:3; i = SC.site(12 + sp.rec.cell_rel[k][1], 12 + sp.rec.cell_rel[k][2]); wr.B[i] = sp.rec.cell_B[k]; wr.C[i] = 1; end
    same_mw = SC.world_digest(wr) == SC.world_digest(w)
    t1 = caught(() -> R.verify_germination(R.germinate!(buf, sp.rec; tamper = :shift), sp.rec), "GERM")
    rw = SC.SporeRec(0, (1, 2, 3), ((0, 0), (1, 0), (2, 0)), (0.5, 0.5, 0.5), 0, 0.0)
    cw = R.verify_germination(R.germinate!(buf, rw; anchor = (23, 5)), rw; anchor = (23, 5))
    t2 = caught(() -> R.verify_germination(R.germinate!(buf, rw; anchor = (23, 5), tamper = :nowrap), rw; anchor = (23, 5)), "GERM")
    t3 = caught(() -> R.live!(buf, R.genv(SEED, 1), R.Ind(SEED, 1, 1, LIVE, true, sp.circuit, :live, nothing, sp, :none); tamper = :shift), "GERM")
    say("    clean $clean (same as make_world + placement $same_mw); shift by 1 $t1; across the torus edge clean $cw, no wrap $t2; shifted germination inside live! refused $t3")
    clean && same_mw && t1 && cw && t2 && t3
end

# ---------------------------------------------------------------- NC-S17
nc("NC-S17", "run_reeval entry: whole other-arm snapshot, extra tail entry, slot != k, foreign entry, tail entry dropped and empty replacement refused on all 7 conditions; only a legitimate expected_len == 0 is accepted; shared env verified; an in-place edge replacement after make_snapshot refused") do
    n = length(SNAPS[LIVE])
    fix = n == R.N_REEVAL && all(a -> BOOK[(SEED, a)].expected_len == R.N_REEVAL && BOOK[(SEED, a)].bank_len == length(bank3), R.ARMS)
    ids = Set(R.spore_id(e.sp) for e in SNAPS[LIVE])
    outside = [sp for sp in BANKS[LIVE] if !(R.spore_id(sp) in ids)]
    isempty(outside) && error("fixture: the snapshot took the whole bank")
    # clean runs of the 7 conditions (parallel), then the shared environment / donor / shift check
    tasks = [Threads.@spawn R.run_reeval(SEED, c, SNAPS[R.expected_arm_src(c)], BOOK, 1, DONORS) for c in R.REEVALS]
    rs = fetch.(tasks)
    rclean = all(k -> R.verify_snapshot_use(SNAPS[R.expected_arm_src(R.REEVALS[k])], rs[k].used) && length(rs[k].inds) == n, 1:7)
    shared = R.verify_shared_env(rs, SEED, 1, DONORS)
    shared_bad = caught(() -> R.verify_shared_env(rs, SEED, 1, Dict((SEED, 1) => donor0)), "SHARED-ENV")
    # the tampered snapshots (refused before anything runs)
    other_arm(c) = R.expected_arm_src(c) == LIVE ? OFFA : LIVE
    per = Dict{String,NTuple{6,Bool}}()
    for c in R.REEVALS
        sn = SNAPS[R.expected_arm_src(c)]; own = BANKS[R.expected_arm_src(c)]
        outs = [sp for sp in own if !(R.spore_id(sp) in Set(R.spore_id(e.sp) for e in sn))]
        run(s) = R.run_reeval(SEED, c, s, BOOK, 1, DONORS)
        a1 = caught(() -> run(SNAPS[other_arm(c)]), "REEVAL-SRC")                                   # whole other-arm snapshot
        a2 = caught(() -> run([sn; R.SnapEntry(n + 1, outs[1])]), "expected $n")                     # one extra tail entry
        sl = copy(sn); sl[3] = R.SnapEntry(4, sl[3].sp); a3 = caught(() -> run(sl), "has slot 4")    # slot != k
        fo = copy(sn); fo[end] = R.SnapEntry(n, outs[1]); a4 = caught(() -> run(fo), "not the fixed snapshot spore")   # same-arm foreign spore
        a5 = caught(() -> run(sn[1:end-1]), "expected $n")                                           # tail entry dropped
        a6 = caught(() -> run(R.SnapEntry[]), "got 0 entries, expected $n")                          # empty replacement
        per[c] = (a1, a2, a3, a4, a5, a6)
    end
    tam = all(v -> all(v), values(per))
    for c in R.REEVALS; say("    $c: other-arm / extra tail / slot != k / foreign / tail dropped / empty refused $(per[c])"); end
    # a legitimately extinct source (bank_{G-1} empty -> expected_len 0): the empty snapshot is accepted on all 7 conditions
    reg0, snaps0, book0 = snap_fixture(Dict(a => R.Spore[] for a in R.ARMS))
    ex0 = all(a -> book0[(SEED, a)].expected_len == 0 && isempty(snaps0[a]), R.ARMS)
    acc0 = all(c -> (r = R.run_reeval(SEED, c, R.SnapEntry[], book0, 1, DONORS); r.score == 0 && isempty(r.inds)), R.REEVALS)
    rej0 = all(c -> caught(() -> R.run_reeval(SEED, c, SNAPS[R.expected_arm_src(c)], book0, 1, DONORS), "got $n entries, expected 0"), R.REEVALS)
    # no fixed snapshot / wrong generation / second pick
    nobook = caught(() -> R.run_reeval(SEED, "REEVAL_LIVE", SNAPS[LIVE], Dict{Tuple{Int,String},R.SnapExpect}(), 1, DONORS), "no snapshot")
    wrongg = caught(() -> R.run_reeval(SEED, "REEVAL_LIVE", SNAPS[LIVE], BOOK, 2, DONORS), "REEVAL-SNAP")
    again = caught(() -> R.make_snapshot(SEED, LIVE, BANKS[LIVE], 1, REG1), "REG-DOUBLE")
    srcmap = all(c -> R.expected_arm_src(c) == R.REEVAL_DEF[c][1], R.REEVALS)
    # I-R r1 P2: after make_snapshot, one edge of the presented snap[1].sp.circuit is replaced in place by another legal
    # positive-weight U_63 edge (own registry, own circuit copies: the shared fixture is untouched)
    banks2 = Dict(a => [respore(sp; arm = a, circuit = copy(sp.circuit)) for sp in bank3] for a in R.ARMS)
    _, snaps2, book2 = snap_fixture(banks2)
    ip_clean = R.verify_reeval_entry(SEED, "REEVAL_LIVE", snaps2[LIVE], book2, 1)
    c1 = snaps2[LIVE][1].sp.circuit; before = copy(c1)
    have = Set((x, y) for (x, y, _) in c1); newe = first(p for p in SC.U63 if !(p in have))
    c1[1] = (newe[1], newe[2], 1); sort!(c1)                                       # in place: the same Vector object
    ip_legal = c1 != before && length(c1) == length(before) && R.validate_rep(c1) && snaps2[LIVE][1].sp.circuit === c1
    ip_kept = book2[(SEED, LIVE)].entries[1].sp.circuit == before                  # the fixed expectation is a deep copy
    ip_ref = all(c -> caught(() -> R.verify_reeval_entry(SEED, c, snaps2[LIVE], book2, 1), "entry 1 is not the fixed snapshot spore"),
                 filter(c -> R.expected_arm_src(c) == LIVE, R.REEVALS))
    ip_run = caught(() -> R.run_reeval(SEED, "REEVAL_LIVE", snaps2[LIVE], book2, 1, DONORS), "REEVAL-SNAP")
    # the same in-place change against an expectation that shares the presented objects (the pre-fix make_snapshot) passes
    exs = book2[(SEED, LIVE)]
    shared_book = Dict((SEED, LIVE) => R.SnapExpect(exs.seed, exs.arm, exs.G, exs.bank_len, exs.expected_len, snaps2[LIVE]))
    ip_ctrl = R.verify_reeval_entry(SEED, "REEVAL_LIVE", snaps2[LIVE], shared_book, 1)
    say("    in-place edge replacement after make_snapshot ($(before[1]) -> $((newe[1], newe[2], 1)) in snap[1] of $LIVE): clean entry $ip_clean, legal REF14 circuit $ip_legal, fixed copy unchanged $ip_kept, refused on the 4 $LIVE conditions $ip_ref, run_reeval refused $ip_run; a shared (not deep-copied) expectation would accept it $ip_ctrl")
    say("    fixture: bank_0 of $(length(bank3)) spores per arm, snapshots of $n (expected_len = min(24, bank) $fix); clean 7 conditions $rclean; shared env / donor / shifts $shared, another donor detected $shared_bad")
    say("    expected_len == 0 (extinct source): fixed $ex0, empty accepted on 7 conditions $acc0, a non-empty snapshot refused on 7 $rej0; no fixed snapshot $nobook; wrong generation $wrongg; second pick refused $again; source table == REEVAL_DEF $srcmap")
    fix && rclean && shared && shared_bad && tam && ex0 && acc0 && rej0 && nobook && wrongg && again && srcmap &&
        ip_clean && ip_legal && ip_kept && ip_ref && ip_run && ip_ctrl
end

# ---------------------------------------------------------------- NC-S18
nc("NC-S18", "E2c probe boundaries through the gate functions: valid 11/16 vs 12/16, |T_unique| 199 vs 200, 0 -> NA; contributors 11 vs 12; pooled PASS / ind-mean FAIL; ind-mean PASS / pooled FAIL; flip >= 0.25 with delta < 0.20") do
    P(n, f, d) = (p = R.Probe(); p.n = n; p.nflip = f; p.dsum = d; p.nd[1] = n; p)
    st(ps) = R.probe_stat_from(ps, max(length(ps), 1), 1000 * length(ps))
    good = st([P(20, 20, 20) for _ in 1:12])                                # 240 heads, 12 contributors, all 1.0
    # (1) |T_unique| 199 vs 200, and 0 -> NA
    s199 = st([[P(17, 17, 17) for _ in 1:11]; P(12, 12, 12)]); s200 = st([[P(17, 17, 17) for _ in 1:11]; P(13, 13, 13)])
    zero = R.probe_stat_from([R.Probe() for _ in 1:24], 24, 24000)
    ext = R.probe_stat_from(R.Probe[], 0, 0)
    b1 = s199.n == 199 && !R.probe_valid(s199) && !R.lineage_probe_pass(s199) && s200.n == 200 && R.probe_valid(s200) && R.lineage_probe_pass(s200)
    b1z = zero.n == 0 && zero.q === nothing && isnan(zero.flip_pooled) && isnan(zero.flip_ind) && !R.probe_valid(zero) && !R.lineage_probe_pass(zero) &&
          occursin("NA [zero_unique_steps]", R.fmt_probe(zero)) && R.probe_cause(zero) === :vision_nonunique && R.probe_cause(ext) === :extinct &&
          R.probe_cause(R.probe_stat_from([R.Probe()], 1, 150)) === :survival_steps
    g11 = R.probe_gate([fill(good, 11); fill(s199, 5)]); g12 = R.probe_gate([fill(good, 12); fill(zero, 4)])
    g12z = R.probe_gate([fill(good, 11); s200; fill(zero, 2); fill(ext, 2)])
    gate11 = R.overall_gate(; invalid = String[], gen0_empty = 0, probe_live = g11, e2a = true, e2b = true, e3a = true, e3b = true, e4a = true, e4b = true)
    gate12 = R.overall_gate(; invalid = String[], gen0_empty = 0, probe_live = g12, e2a = true, e2b = true, e3a = true, e3b = true, e4a = true, e4b = true)
    v1 = g11 == (:INSUFFICIENT, 11, 11) && startswith(gate11, "INVALID [INSUFFICIENT_PROBE_STEPS") && g12 == (true, 12, 12) &&
         gate12 == "PHASE2_SPATIAL_PASS" && g12z == (true, 12, 12)
    # (2) contributors 11 vs 12 (non-contributing individuals with n = 0 are left out of the mean)
    c11 = st([[P(20, 20, 20) for _ in 1:11]; [R.Probe() for _ in 1:13]]); c12 = st([[P(20, 20, 20) for _ in 1:12]; [R.Probe() for _ in 1:12]])
    b2 = c11.n_contrib == 11 && c11.n >= 200 && !R.lineage_probe_pass(c11) && c12.n_contrib == 12 && c12.n_ind == 24 && R.lineage_probe_pass(c12) &&
         c12.flip_ind == 1.0
    # (3) pooled PASS, individual mean FAIL: one heavy individual flips, 11 light ones do not
    sp3 = st([P(189, 189, 189); [P(1, 0, 0) for _ in 1:11]])
    b3 = sp3.flip_pooled >= 0.25 && sp3.delta_pooled >= 0.20 && sp3.flip_ind < 0.25 && !R.lineage_probe_pass(sp3)
    # (4) individual mean PASS, pooled FAIL
    sp4 = st([P(189, 0, 0); [P(1, 1, 1) for _ in 1:11]])
    b4 = sp4.flip_ind >= 0.25 && sp4.delta_ind >= 0.20 && sp4.flip_pooled < 0.25 && !R.lineage_probe_pass(sp4)
    # (5) flip >= 0.25 with delta < 0.20 (both pooled and mean); boundary 0.25 / 0.20 itself passes
    sp5 = st([P(20, 5, 3) for _ in 1:12]); sp5b = st([P(20, 5, 4) for _ in 1:12])
    b5 = sp5.q[1] == 1 // 4 && sp5.q[2] == 3 // 20 && sp5.q[4] == 3 // 20 && !R.lineage_probe_pass(sp5) &&
         sp5b.q[2] == 1 // 5 && sp5b.q[4] == 1 // 5 && R.lineage_probe_pass(sp5b)
    # (5') one count below the boundary in the individual mean only: 11 at (5, 4)/20 and 1 at (5, 3)/20 -> delta_ind < 1/5
    sp5c = st([[P(20, 5, 4) for _ in 1:11]; P(20, 5, 3)])
    b5 &= sp5c.q[4] < 1 // 5 && sp5c.q[2] < 1 // 5 && !R.lineage_probe_pass(sp5c)
    # the spec note: 3 of 12 contributors at (1, 1) and 9 at (0, 0) give (0.25, 0.25) both ways and pass
    note = st([[P(20, 20, 20) for _ in 1:3]; [P(20, 0, 0) for _ in 1:9]])
    b6 = note.q[1] == 1 // 4 && note.q[3] == 1 // 4 && R.lineage_probe_pass(note)
    # 12/16 lineages passing but a 13th invalid-free lineage failing only on the ind-mean: still 12 -> PASS, 11 -> FAIL
    g_pf = R.probe_gate([fill(good, 11); fill(sp3, 5)])
    b7 = g_pf == (false, 16, 11)
    say("    (1) 199 -> valid $(R.probe_valid(s199)) pass $(R.lineage_probe_pass(s199)); 200 -> valid $(R.probe_valid(s200)) pass $(R.lineage_probe_pass(s200)); 0 -> $(R.fmt_probe(zero)) (causes zero/extinct/short: $(R.probe_cause(zero))/$(R.probe_cause(ext))) $b1z; 11 valid -> $g11 / $gate11; 12 valid + 4 NA -> $g12 / $gate12; 12 valid + NA + extinct -> $g12z")
    say("    (2) contributors 11 -> $(R.lineage_probe_pass(c11)), 12 (+12 non-contributors) -> $(R.lineage_probe_pass(c12)); (3) pooled $(round(sp3.flip_pooled; digits = 3))/$(round(sp3.delta_pooled; digits = 3)) ind-mean $(round(sp3.flip_ind; digits = 3)) -> $(R.lineage_probe_pass(sp3)); (4) ind-mean $(round(sp4.flip_ind; digits = 3)) pooled $(round(sp4.flip_pooled; digits = 3)) -> $(R.lineage_probe_pass(sp4)); (5) flip 0.25 delta 0.15 -> $(R.lineage_probe_pass(sp5)), delta exactly 0.20 -> $(R.lineage_probe_pass(sp5b)) (Float64 ind-mean $(sp5b.delta_ind), exact $(sp5b.q[4])), delta_ind 1 count short -> $(R.lineage_probe_pass(sp5c)); spec note 3x(1,1)+9x(0,0) -> $(R.lineage_probe_pass(note)); 11 passing of 16 valid -> $g_pf")
    b1 && b1z && v1 && b2 && b3 && b4 && b5 && b6 && b7
end

# ---------------------------------------------------------------- record
npass = count(last, RESULTS)
shas = R.script_shas()
say("passed $npass/$(length(RESULTS))")
say("script_sha256 run=$(shas.run) nc=$(shas.nc) core=$(shas.core)")
allp = npass == 18 && length(RESULTS) == 18
say("verdict = " * (allp ? "ALL_18_NC_PASS" : "NC_FAIL"))
mkpath(R.OUT)
write(joinpath(R.OUT, "neg_controls.out"), join(LINES, "\n") * "\n")
exit(allp ? 0 : 1)
