# S95-0 negative controls NC-S1..NC-S18 (spec §5.1): every tampered input must be refused / detected, every clean twin must
# pass. Uses only the synthetic seed 959999 (and data-only owner seeds in the registry fixtures). Writes out/neg_controls.out
# with the script_sha256 line (run=, nc=, core=) that GS-0 checks.
#
#   julia experiments/s95_0_spatial_2d/neg_controls.jl

include(joinpath(@__DIR__, "s95_0_run.jl"))
using .S950Run
using SHA
using Printf
const R = S950Run
const SC = R.SC

R.MODE[] = :nc
const SEED = R.SMOKE_SEED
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

env0 = R.genv(SEED, 0)
buf = SC.SimBuf()
gen0(arm, circ, vis; slot = 1, yk = nothing, probe = :none, rep = :SIGNED, is_mut = R.ARM_DEF[arm][3]) =
    R.Ind(SEED, 0, slot, arm, rep, is_mut, copy(circ), vis, yk, nothing, probe)

say("== S95-0 negative controls (synthetic seed $SEED), julia $VERSION")
say("phenomenal_claim = not_certified")

# ---------------------------------------------------------------- NC-S1
nc("NC-S1", "1-bit tamper found (core deepcopy reference vs the run's in-place engine, per-step digests)") do
    ok = true
    for (name, circ) in (("NOCTL", SC.CIRCUIT_NOCTL), ("REF_TRACK", SC.REF_TRACK))
        dref = Vector{UInt8}[]; din = Vector{UInt8}[]
        SC.run_episode_deepcopy_ref(env0, SC.Arm(name, circ, :live);
                                    obs = (s, w, inp, out, sp) -> push!(dref, SHA.digest!(SC.digest_step!(SHA.SHA256_CTX(), s, w, inp, out, sp))))
        R.live!(buf, env0, gen0("SPATIAL_LIVE_NOMUT", circ, :live);
                obs = (s, w, inp, out, sp) -> push!(din, SHA.digest!(SC.digest_step!(SHA.SHA256_CTX(), s, w, inp, out, sp))))
        clean = dref == din && length(din) > 100
        dt = Vector{UInt8}[]
        R.live!(buf, env0, gen0("SPATIAL_LIVE_NOMUT", circ, :live); tamper = :flip_bit,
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
R.live!(buf, env0, gen0("SPATIAL_LIVE_MUT", SC.CIRCUIT_NOCTL, :live);
        on_settle = (a...) -> (fx[] === nothing && (fx[] = a)))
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

# ---------------------------------------------------------------- registry fixtures
r_live = R.live!(buf, env0, gen0("SPATIAL_LIVE_MUT", SC.CIRCUIT_NOCTL, :live))
length(r_live.spores) >= 6 || error("fixture: Gen 0 individual has < 6 spores")
bigcopy(x::BigFloat) = (z = SC.bf(0.0); SC.add!(z, x); z)     # copy(::BigFloat) returns the same object
bank3 = vcat(r_live.spores, [R.live!(buf, env0, gen0("SPATIAL_LIVE_MUT", SC.CIRCUIT_NOCTL, :live; slot = k)).spores for k in 2:3]...)
respore(sp; seed = sp.seed, arm = sp.arm, gen = sp.gen, seq = sp.seq) =
    R.Spore(seed, arm, gen, sp.slot, seq, sp.rec, sp.circuit, sp.kind, sp.tag, sp.n_parent)

# ---------------------------------------------------------------- NC-S3
nc("NC-S3", "SporeRegistry refuses double germination, unregistered, other arm, same generation, same arm other seed") do
    LIVE = "SPATIAL_LIVE_MUT"; OFFA = "SPATIAL_OFF_MUT"
    reg = R.Registry([SEED, 959998], R.ARMS)
    sps = r_live.spores
    for sp in sps; R.register!(reg, sp); end
    other_arm = respore(sps[2]; arm = OFFA); R.register!(reg, other_arm)
    other_seed = respore(sps[3]; seed = 959998); R.register!(reg, other_seed)
    same_gen = respore(sps[4]; gen = 1, seq = 900); R.register!(reg, same_gen)
    clean = R.consume!(reg, sps[1], SEED, LIVE, 0) === sps[1]
    c1 = caught(() -> R.consume!(reg, sps[1], SEED, LIVE, 0), "REG-DOUBLE")
    c2 = caught(() -> R.consume!(reg, respore(sps[5]; seq = 777), SEED, LIVE, 0), "REG-UNREGISTERED")
    c3 = caught(() -> R.consume!(reg, other_arm, SEED, LIVE, 0), "REG-ARM")
    c4 = caught(() -> R.consume!(reg, same_gen, SEED, LIVE, 0), "REG-GEN")       # a bank_1 spore germinating at g = 1
    c5 = caught(() -> R.consume!(reg, other_seed, SEED, LIVE, 0), "REG-SEED")
    c6 = caught(() -> R.register!(reg, sps[6]), "REG-DUP")
    tam = R.Spore(sps[6].seed, sps[6].arm, sps[6].gen, sps[6].slot, sps[6].seq, sps[6].rec, R.Circuit(), sps[6].kind, sps[6].tag, sps[6].n_parent)
    c7 = caught(() -> R.consume!(reg, tam, SEED, LIVE, 0), "REG-CONTENT")
    say("    clean consume $clean; double $c1, unregistered $c2, other arm $c3, same generation $c4, same arm other seed $c5 (also: re-register $c6, altered content $c7)")
    clean && c1 && c2 && c3 && c4 && c5 && c6 && c7
end

# ---------------------------------------------------------------- NC-S4
nc("NC-S4", "U_63 structure violations and a REF14 negative weight refused") do
    clean = R.validate_rep(SC.REF_TRACK, :REF14) && R.validate_rep(R.Circuit([(1, 10, -1), (6, 10, 1)]), :SIGNED)
    v1 = caught(() -> R.validate_rep(R.Circuit([(10, 1, 1)]), :SIGNED), "not in U_63")
    v2 = caught(() -> R.validate_rep(R.Circuit([(7, 8, 1)]), :SIGNED), "not in U_63")            # hidden -> hidden
    v3 = caught(() -> R.validate_rep(R.Circuit([(1, 10, -1), (1, 10, 1)]), :SIGNED), "duplicate")
    v4 = caught(() -> R.validate_rep(R.Circuit([(6, 10, 1), (1, 10, 1)]), :SIGNED), "ascending")
    v5 = caught(() -> R.validate_rep(R.Circuit([(1, 10, 2)]), :SIGNED), "weight")
    v6 = caught(() -> R.validate_rep(R.Circuit([(1, 10, 1), (6, 11, -1)]), :REF14), "negative weight")
    # the mutation never leaves U_63 and REF14 never adds a negative edge (all keys of the Gen 0 slots, seq 1..200)
    okm = true
    for slot in 1:12, seq in 1:200, rep in (:SIGNED, :REF14)
        _, ch, _ = R.mutate(copy(SC.CIRCUIT_NOCTL), rep, true, SEED, 0, slot, seq)
        okm &= R.validate_rep(ch, rep)
    end
    say("    clean $clean; edge outside U63 $v1, hidden->hidden $v2, duplicate $v3, unsorted $v4, weight 2 $v5, REF14 negative $v6; mutations stay valid $okm")
    clean && v1 && v2 && v3 && v4 && v5 && v6 && okm
end

# ---------------------------------------------------------------- NC-S5 / NC-S6
nc("NC-S5", "OFF block probe NC: T_unique from the pre-block own vision, n_probe_nc > 0 and difference 0; tampered -> INVALID") do
    tot_n = 0; tot_d = 0; leak_d = 0
    for circ in (SC.REF_TRACK, SC.REF_TRACK_NORET), slot in 1:4
        r = R.live!(buf, env0, gen0("SPATIAL_OFF_MUT", circ, :off; slot = slot, probe = :off_nc, is_mut = false))
        tot_n += r.probe.n; tot_d += r.probe.nflip
        rl = R.live!(buf, env0, gen0("SPATIAL_OFF_MUT", circ, :off; slot = slot, probe = :off_nc, is_mut = false); tamper = :block_leak)
        leak_d += rl.probe.nflip
    end
    v = R.probe_nc_verdict(tot_n, tot_d)
    say("    n_probe_nc $tot_n, difference $tot_d -> $v; leaky block difference $leak_d -> $(R.probe_nc_verdict(tot_n, leak_d)); synthetic n = 0 -> $(R.probe_nc_verdict(0, 0)); synthetic difference 1 -> $(R.probe_nc_verdict(tot_n, 1))")
    v === :PASS && R.probe_nc_verdict(tot_n, leak_d) === :INVALID && R.probe_nc_verdict(0, 0) === :INVALID && R.probe_nc_verdict(tot_n, 1) === :INVALID
end
nc("NC-S6", "Gen 0 no-vision-edge circuit probe NC: n_probe_nc > 0 and difference 0; tampered -> INVALID") do
    tot_n = 0; tot_d = 0; tam_d = 0
    for slot in 1:4
        r = R.live!(buf, env0, gen0("SPATIAL_LIVE_NOMUT", SC.CIRCUIT_NOCTL, :live; slot = slot, probe = :gen0_nc))
        tot_n += r.probe.n; tot_d += r.probe.nflip
        rt = R.live!(buf, env0, gen0("SPATIAL_LIVE_NOMUT", SC.REF_TRACK, :live; slot = slot, probe = :gen0_nc))   # vision edges smuggled in
        tam_d += rt.probe.nflip
    end
    v = R.probe_nc_verdict(tot_n, tot_d)
    say("    n_probe_nc $tot_n, difference $tot_d -> $v; circuit with vision edges difference $tam_d -> $(R.probe_nc_verdict(tot_n, tam_d)); synthetic n = 0 -> $(R.probe_nc_verdict(0, 0))")
    v === :PASS && R.probe_nc_verdict(tot_n, tam_d) === :INVALID && R.probe_nc_verdict(0, 0) === :INVALID
end

# ---------------------------------------------------------------- NC-S7 / NC-S8
nc("NC-S7", "OFF own-vision leak detected by the input audit") do
    rc = R.live!(buf, env0, gen0("SPATIAL_OFF_MUT", SC.REF_TRACK_NORET, :off))
    rl = R.live!(buf, env0, gen0("SPATIAL_OFF_MUT", SC.REF_TRACK_NORET, :off); tamper = :off_leak)
    say("    clean violations $(rc.input_viol) (steps $(rc.steps)); leak violations $(rl.input_viol) (steps $(rl.steps))")
    rc.input_viol == 0 && rl.input_viol > 0
end
donor0 = SC.make_donor(env0; buf = SC.SimBuf())
nc("NC-S8", "YOKED-2D own-vision leak and s_intero replacement detected by the input audit") do
    yk = R.yoked_of(Dict((SEED, 0) => donor0), SEED, 0, 1)
    rc = R.live!(buf, env0, gen0("SPATIAL_YOKED_MUT", SC.REF_TRACK, :yoked; yk = yk))
    rl = R.live!(buf, env0, gen0("SPATIAL_YOKED_MUT", SC.REF_TRACK, :yoked; yk = yk); tamper = :yoked_leak)
    ri = R.live!(buf, env0, gen0("SPATIAL_YOKED_MUT", SC.REF_TRACK, :yoked; yk = yk); tamper = :intero_swap)
    say("    shift $(yk.shift); clean violations $(rc.input_viol); own-vision leak $(rl.input_viol); s_intero replaced $(ri.input_viol)")
    rc.input_viol == 0 && rl.input_viol > 0 && ri.input_viol > 0 && 250 <= yk.shift <= 750
end

# ---------------------------------------------------------------- NC-S9
nc("NC-S9", "b_const edge exemption (KC upkeep or P_EDGE billing) detected") do
    rc = R.live!(buf, env0, gen0("SPATIAL_LIVE_NOMUT", SC.CIRCUIT_NOCTL, :live))
    rk = R.live!(buf, env0, gen0("SPATIAL_LIVE_NOMUT", SC.CIRCUIT_NOCTL, :live); tamper = :kc_exempt)
    pe = caught(() -> R.live!(buf, env0, gen0("SPATIAL_LIVE_NOMUT", SC.CIRCUIT_NOCTL, :live); tamper = :bconst_exempt), "SETTLE-4")
    say("    clean KC violations $(rc.kc_viol); KC exemption violations $(rk.kc_viol); P_EDGE exemption refused $pe")
    rc.kc_viol == 0 && rk.kc_viol > 0 && pe
end

# ---------------------------------------------------------------- NC-S10
nc("NC-S10", "conservative C_req look-ahead deviation (paying n_parent instead of n_parent + 1) refused") do
    b = SC.SimBuf(); w = b.w
    fill!(w.A, 0.0); fill!(w.B, 0.0); fill!(w.C, 0x00)
    w.port.reservoir = SC.RESERVOIR; w.port.inflow = 0.0; w.port.outflow = 0.0
    for x in 5:11; i = SC.site(x, 12); w.B[i] = SC.THETA_EXIST + 1.5 * R.P_EDGE; w.C[i] = 1; end
    ind = R.Ind(SEED, 0, 1, "SPATIAL_LIVE_NOMUT", :SIGNED, false, copy(SC.CIRCUIT_NOCTL), :live, nothing, nothing, :none)
    qs = [SC.q_units_fast(w.B[SC.site(x, 12)]) for x in 5:11]
    w0 = deepcopy(w)
    sp, _ = R.settle!(b, w, ind, 4, 0, 1)
    clean = sp === nothing && w.B == w0.B && w.C == w0.C
    lax = caught(() -> R.settle!(b, w, ind, 4, 0, 1; tamper = :creq_lax), "SETTLE-1")
    say("    7-cell row, q units $(qs): remainder pays 4 = n_parent < C_req 5; conservative rule cuts nothing $clean; lax rule refused $lax")
    clean && lax
end

# ---------------------------------------------------------------- NC-S11
nc("NC-S11", "freeze, [unchanged_refs] and smoke.fingerprint tampering refused") do
    fz = joinpath(R.LAB, "experiments", "freeze-s95-0.txt"); fzd = joinpath(R.LAB, "experiments", "freeze-s95-0-dev.txt")
    e1 = R.parse_freeze(fz); e2 = R.parse_freeze(fzd); refs = R.unchanged_refs()
    clean = R.check_entries(e1, 2, "f") == 2 && R.check_entries(e2, 5, "d") == 5 && R.check_entries(refs, 9, "u") == 9
    flip(h) = (h[1] == 'a' ? 'b' : 'a') * h[2:end]
    t1 = caught(() -> R.check_entries([(flip(e1[1][1]), e1[1][2]), e1[2]], 2, "f"), "sha mismatch")
    t2 = caught(() -> R.check_entries(e2[1:4], 5, "d"), "4 entries")
    t3 = caught(() -> R.check_entries([(flip(refs[5][1]), refs[5][2]); refs[[1:4; 6:9]]], 9, "u"), "sha mismatch")
    t4 = caught(() -> R.check_entries([(refs[1][1][1:63], refs[1][2]); refs[2:9]], 9, "u"), "64 hex")
    shas = R.script_shas(); fzs = R.sha_file(fz); fzds = R.sha_file(fzd); so = bytes2hex(sha256("synthetic smoke.out"))
    gs = ["GS-$k" => true for k in 0:5]
    txt = R.fingerprint_text(shas, fzs, fzds, so, gs)
    fclean = R.check_fingerprint(txt, shas, fzs, fzds, so)
    f1 = caught(() -> R.check_fingerprint(replace(txt, "run=$(shas.run)" => "run=$(flip(shas.run))"), shas, fzs, fzds, so), "run sha")
    f2 = caught(() -> R.check_fingerprint(txt, shas, fzs, fzds, flip(so)), "smoke.out sha")
    f3 = caught(() -> R.check_fingerprint(R.fingerprint_text(shas, fzs, fzds, so, ["GS-$k" => k != 4 for k in 0:5]), shas, fzs, fzds, so), "not all PASS")
    f4 = caught(() -> R.check_fingerprint(txt, shas, flip(fzs), fzds, so), "freeze-s95-0 sha")
    ncl(k) = @sprintf("%-7s %s : %s", "NC-S$k", "PASS", "synthetic")
    tail = "passed 18/18\nscript_sha256 run=$(shas.run) nc=$(shas.nc) core=$(shas.core)\nverdict = ALL_18_NC_PASS\n"
    mkrec(ks) = join([ncl(k) for k in ks], "\n") * "\n" * tail
    rec = mkrec(1:18)
    rclean = R.check_nc_record(rec, shas)
    r1 = caught(() -> R.check_nc_record(replace(rec, "core=$(shas.core)" => "core=$(flip(shas.core))"), shas), "differs")
    r2 = caught(() -> R.check_nc_record(replace(rec, "ALL_18_NC_PASS" => "NC_FAIL"), shas), "verdict")
    r3 = all(k -> caught(() -> R.check_nc_record(mkrec(setdiff(1:18, k)), shas), "NC-S$k has 0 PASS lines"), 1:18)   # one line missing
    r4 = all(k -> caught(() -> R.check_nc_record(mkrec(sort([1:18; k])), shas), "NC-S$k has 2 PASS lines"), 1:18)   # one line twice
    r5 = caught(() -> R.check_nc_record(tail, shas), "NC-S1 has 0 PASS lines")                                     # all 18 missing
    r6 = caught(() -> R.check_nc_record(replace(rec, ncl(7) => @sprintf("%-7s %s : %s", "NC-S7", "FAIL", "synthetic")), shas), "NC-S7 has 0")
    r7 = caught(() -> R.check_nc_record(rec * @sprintf("%-7s %s : %s", "NC-S19", "PASS", "synthetic") * "\n", shas), "19 NC result lines")
    say("    clean freeze/dev/refs $clean, fingerprint $fclean, NC record $rclean; freeze sha $t1, dev line dropped $t2, ref sha $t3, ref 63 hex $t4; fingerprint run $f1, smoke.out $f2, GS FAIL $f3, freeze $f4; NC record core $r1, verdict $r2, each NC line missing (18 cases) $r3, each NC line twice (18 cases) $r4, all 18 missing $r5, NC-S7 FAIL $r6, extra NC-S19 $r7")
    clean && fclean && rclean && t1 && t2 && t3 && t4 && f1 && f2 && f3 && f4 && r1 && r2 && r3 && r4 && r5 && r6 && r7
end

# ---------------------------------------------------------------- NC-S12
nc("NC-S12", "seed guard (smoke refuses evaluation seeds; run refuses test / dev / margin seeds)") do
    s1 = caught(() -> R.seed_guard(:smoke, 950001), "refused in smoke")
    s2 = caught(() -> R.seed_guard(:smoke, 950016), "refused in smoke")
    s3 = caught(() -> R.seed_guard(:smoke, 959001), "consumed dev")
    s4 = caught(() -> R.seed_guard(:run, 959999), "not an evaluation seed")
    s5 = caught(() -> R.seed_guard(:run, 959005), "reserve dev")
    s6 = caught(() -> R.seed_guard(:run, 959004), "consumed dev")
    s7 = caught(() -> R.seed_guard(:run, 950017), "margin")
    s8 = caught(() -> R.genv(950001, 0), "refused in nc")                    # the guard sits in front of every environment
    ok = R.seed_guard(:smoke, SEED) == SEED && R.seed_guard(:run, 950001) == 950001   # the predicate only; nothing is run
    # the exclusive start record, in temporary directories outside the repository only (never out/s95_0.run.lock)
    prod_before = ispath(R.RUN_LOCK)
    td1 = mktempdir(); lp1 = joinpath(td1, "s95_0.run.lock"); op1 = joinpath(td1, "s95_0.out")
    l0 = R.acquire_run_lock(lp1, op1, R.run_lock_info(R.script_shas())) == lp1 && occursin("pid=$(getpid())", read(lp1, String))
    l1 = caught(() -> R.acquire_run_lock(lp1, op1, "second"), "RUN-LOCK")                       # lock exists -> refused
    l1b = !occursin("second", read(lp1, String))                                                # and left untouched
    td2 = mktempdir(); lp2 = joinpath(td2, "s95_0.run.lock"); op2 = joinpath(td2, "s95_0.out"); write(op2, "x")
    l2 = caught(() -> R.acquire_run_lock(lp2, op2, "x"), "consumed once") && !ispath(lp2)      # s95_0.out exists -> refused
    td3 = mktempdir(); lp3 = joinpath(td3, "s95_0.run.lock"); op3 = joinpath(td3, "s95_0.out")
    t = [Threads.@spawn(try; R.acquire_run_lock(lp3, op3, "task $j"); true; catch e; e isa R.RunLockError || rethrow(); false; end) for j in 1:8]
    l3 = count(fetch.(t)) == 1                                                                  # 8 racing starts: exactly one wins
    l4 = caught(() -> R.acquire_run_lock(R.RUN_LOCK, joinpath(td3, "none.out"), "x"), "--mode run only")   # production path in nc
    l5 = !prod_before && !ispath(R.RUN_LOCK) && !ispath(joinpath(R.OUT, "s95_0.out"))
    say("    smoke 950001 $s1, smoke 950016 $s2, smoke 959001 $s3, run 959999 $s4, run 959005 $s5, run 959004 $s6, run 950017 $s7, env 950001 in nc $s8; allowed pairs $ok")
    say("    start lock (temporary dirs): created with pid $l0; existing lock refused $l1 (untouched $l1b); existing s95_0.out refused $l2; 8 racing starts one winner $l3; production path refused outside run $l4; out/s95_0.run.lock and out/s95_0.out absent $l5")
    s1 && s2 && s3 && s4 && s5 && s6 && s7 && s8 && ok && l0 && l1 && l1b && l2 && l3 && l4 && l5
end

# ---------------------------------------------------------------- NC-S13
nc("NC-S13", "5 arms forward / reverse order bit-identical; common random-number tags (S95-0:mut, S95-0:pick) arm-independent") do
    donors = Dict((SEED, 0) => donor0)
    function gen0_all(order_arms, order_slots, b)
        d = Dict{Tuple{String,Int},R.IndResult}()
        for a in order_arms, slot in order_slots
            rep, vm, im = R.ARM_DEF[a]
            yk = vm === :yoked ? R.yoked_of(donors, SEED, 0, slot) : nothing
            d[(a, slot)] = R.live!(b, env0, R.Ind(SEED, 0, slot, a, rep, im, copy(SC.CIRCUIT_NOCTL), vm, yk, nothing, :none))
        end
        return d
    end
    b = SC.SimBuf()
    f = gen0_all(R.ARMS, 1:12, b); r = gen0_all(reverse(R.ARMS), 12:-1:1, b)
    same = all(k -> f[k].digest == r[k].digest, collect(keys(f)))
    distinct = length(unique(f[(a, 1)].digest for a in R.ARMS)) >= 3
    # the mutation draws of equal keys are equal across all mutating arms (signed and REF14)
    tags = Dict{Tuple{Int,Int},Set{UInt32}}()
    for a in ("SPATIAL_LIVE_MUT", "SPATIAL_OFF_MUT", "SPATIAL_YOKED_MUT", "SPATIAL_REF14_MUT"), slot in 1:12, sp in f[(a, slot)].spores
        push!(get!(tags, (slot, sp.seq), Set{UInt32}()), sp.tag)
        sp.tag == R.mut_tag(SEED, 0, slot, sp.seq) || error("tag of $(a) differs from the arm-free key")
    end
    common = all(v -> length(v) == 1, values(tags))
    # a tag keyed with the arm would differ between arms (the check detects it)
    armed(a, slot, seq) = SC.derive_u32("S95-0:mut", SEED, a, 0, slot, seq)
    det = armed("SPATIAL_LIVE_MUT", 1, 1) != armed("SPATIAL_OFF_MUT", 1, 1)
    bank = sort(vcat([f[("SPATIAL_LIVE_MUT", s)].spores for s in 1:12]...); by = R.spore_id)
    p1 = R.pick_spores(bank, 12, slot -> R.pick_tag(SEED, 1, slot)); p2 = R.pick_spores(reverse(bank), 12, slot -> R.pick_tag(SEED, 1, slot))
    pick_ok = map(R.spore_id, p1) == map(R.spore_id, p2) && length(unique(map(R.spore_id, p1))) == length(p1)
    say("    forward == reverse for 60 individuals $same (arms distinct $distinct); $(length(tags)) mutation keys, one tag each $common; arm-keyed tag detected $det; pick order-free and non-replacing $pick_ok")
    same && distinct && common && det && pick_ok
end

# ---------------------------------------------------------------- NC-S14
nc("NC-S14", "exact one-sided Wilcoxon (all 2^n_nz signs, zeros dropped, average ranks; n_nz = 0 -> p = 1)") do
    cases = [(collect(1.0:16.0), 1 / 65536), ([1.0, 2, 3, 4, 5], 1 / 32), ([1.0, -1.0], 0.75), ([0.0, 0.0, 3.0], 0.5),
             (zeros(16), 1.0), ([2.0, 2.0, -1.0], 0.25), ([-1.0, -2, -3], 1.0), ([1.0, 1, 1, -1], 5 / 16)]
    ok = true
    for (d, p) in cases
        q = R.wilcoxon_p(d); ok &= q == p
        say(@sprintf("    d = %-40s p = %.8f (expected %.8f) %s", first(string(d), 40), q, p, q == p))
    end
    t0 = R.pair_test([fill(1, 8); fill(0, 8)], zeros(Int, 16))           # 8 wins: fails on wins
    t1 = R.pair_test([fill(-1, 8); fill(1, 8)], zeros(Int, 16))          # median 0: not > 0
    t2 = R.pair_test(collect(1:16), zeros(Int, 16))
    say("    pair tests: 8 wins pass $(t0.pass); median-0 pass $(t1.pass) (median $(t1.med)); 16 wins pass $(t2.pass)")
    ok && !t0.pass && !t1.pass && t1.med == 0.0 && t2.pass
end

# ---------------------------------------------------------------- NC-S15
nc("NC-S15", "external capital ledger tampering detected") do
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
    t1 = caught(() -> R.verify_ledger([R.LedgerEntry(e.what, cbt, nothing, e.expected, e.actual); es[2:end]]), "recorded capital")
    act = bigcopy(e.actual); SC.add_d!(act, 2.0^-40)
    t2 = caught(() -> R.verify_ledger([R.LedgerEntry(e.what, e.cell_B, nothing, e.expected, act); es[2:end]]), "initial world total")
    # below the RESERVOIR bound (2^-44 < 4 eps - 2.73e-13), so only the ref_fresh recomputation can catch it
    g = es[4]; gx = bigcopy(g.expected); SC.add_d!(gx, 2.0^-44)
    t3 = caught(() -> R.verify_ledger([es[1:3]; R.LedgerEntry(g.what, nothing, g.gen0, gx, gx)]), "recorded capital")
    dev = Float64(g.expected - big(2000.0))
    # P1: one synthetic Gen 0 world against RESERVOIR itself (not against ref_fresh, which shares the port_take! roundings)
    w0 = SC.reset_world!(buf, env0.dirs[1]); z0 = R.exact_total(w0)
    d0 = R.check_gen0_capital(z0, "synthetic Gen 0")
    direct = abs(d0) < 4 * eps(SC.RESERVOIR) && R.GEN0_TOL == 4 * eps(SC.RESERVOIR)
    wp = deepcopy(w0); wp.port.reservoir += 2.0^-30; zp = R.exact_total(wp)
    wb = deepcopy(w0); ib = findfirst(!=(0x00), wb.C); wb.B[ib] += 2.0^-30; zb = R.exact_total(wb)
    p1 = caught(() -> R.check_gen0_capital(zp, "port +2^-30"), "differs from RESERVOIR")
    p2 = caught(() -> R.check_gen0_capital(zb, "B +2^-30"), "differs from RESERVOIR")
    # the tampered world with a self-consistent record (expected == actual) is refused by the RESERVOIR check of verify_ledger
    p3 = caught(() -> R.verify_ledger([R.LedgerEntry("gen0 port", nothing, env0.dirs, zp, bigcopy(zp))]), "differs from RESERVOIR")
    p4 = caught(() -> R.verify_ledger([R.LedgerEntry("gen0 B", nothing, env0.dirs, zb, bigcopy(zb))]), "differs from RESERVOIR")
    say(@sprintf("    synthetic Gen 0 world: exact_total - RESERVOIR = %.6e (bound 4 eps(RESERVOIR) = %.6e) within %s; port +2^-30 refused %s, B +2^-30 refused %s; ledger with self-consistent port tamper %s, B tamper %s",
                 d0, 4 * eps(SC.RESERVOIR), direct, p1, p2, p3, p4))
    say("    clean 4 worlds $clean (Gen 0 exact capital - RESERVOIR = $(dev)); carrier +1 ulp $t1, world total +2^-40 $t2, Gen 0 capital +2^-44 (inside the RESERVOIR bound, caught by the recomputation) $t3")
    clean && t1 && t2 && t3 && direct && p1 && p2 && p3 && p4
end

# ---------------------------------------------------------------- NC-S16
nc("NC-S16", "germination placement tampering (shift, torus wrap) detected") do
    sp = r_live.spores[1]
    w = R.germinate!(buf, sp.rec); clean = R.verify_germination(w, sp.rec)
    # the same world built from make_world(reservoir = RESERVOIR, spontaneous = false) directly
    wr = SC.make_world(reservoir = SC.RESERVOIR, spontaneous = false)
    for k in 1:3; i = SC.site(12 + sp.rec.cell_rel[k][1], 12 + sp.rec.cell_rel[k][2]); wr.B[i] = sp.rec.cell_B[k]; wr.C[i] = 1; end
    same_mw = SC.world_digest(wr) == SC.world_digest(w)
    t1 = caught(() -> R.verify_germination(R.germinate!(buf, sp.rec; tamper = :shift), sp.rec), "GERM")
    rw = SC.SporeRec(0, (1, 2, 3), ((0, 0), (1, 0), (2, 0)), (0.5, 0.5, 0.5), 0, 0.0)
    cw = R.verify_germination(R.germinate!(buf, rw; anchor = (23, 5)), rw; anchor = (23, 5))
    t2 = caught(() -> R.verify_germination(R.germinate!(buf, rw; anchor = (23, 5), tamper = :nowrap), rw; anchor = (23, 5)), "GERM")
    say("    clean $clean (same as make_world + placement $same_mw); shift by 1 $t1; across the torus edge clean $cw, no wrap $t2")
    clean && same_mw && t1 && cw && t2
end

# ---------------------------------------------------------------- NC-S17
nc("NC-S17", "re-evaluation snapshot mismatch (another spore in a LIVE-group or REF14-group condition) detected") do
    ok = true; snaps = Dict{String,Any}()
    for (arm, conds) in (("SPATIAL_LIVE_MUT", ["REEVAL_LIVE", "REEVAL_OFF", "REEVAL_YOKED_2D", "REEVAL_NOCTL"]),
                         ("SPATIAL_REF14_MUT", ["REEVAL_REF14_LIVE", "REEVAL_REF14_OFF", "REEVAL_REF14_YOKED_2D"]))
        bank = [respore(sp; arm = arm) for sp in bank3]
        reg = R.Registry([SEED], R.ARMS); for sp in bank; R.register!(reg, sp); end
        L = R.Lineage(SEED, arm, [R.GenResult(0, R.IndResult[], bank)], "")
        snap = R.make_snapshot(L, 1, reg)
        outside = [sp for sp in bank if !(R.spore_id(sp) in Set(R.spore_id(e.sp) for e in snap))]
        isempty(outside) && error("fixture: the snapshot took the whole bank")
        for c in conds
            used = [e.sp for e in snap]
            clean = R.verify_snapshot_use(snap, used)
            bad = copy(used); bad[end] = outside[1]
            det = caught(() -> R.verify_snapshot_use(snap, bad), "SNAP")
            short = caught(() -> R.verify_snapshot_use(snap, used[1:end-1]), "SNAP")
            ok &= clean && det && short
        end
        again = caught(() -> R.make_snapshot(L, 1, reg), "REG-DOUBLE")     # the snapshot pick is consumed once
        ok &= again
        snaps[arm] = snap
        say("    $arm: snapshot $(length(snap)) of $(length(bank)) spores; $(length(conds)) conditions clean / foreign spore / missing spore checked; second pick refused $again")
    end
    # P2: run_reeval checks (seed, expected_arm_src(cond), G - 1) of every snapshot spore before anything runs
    offsnap = [R.SnapEntry(e.slot, respore(e.sp; arm = "SPATIAL_OFF_MUT")) for e in snaps["SPATIAL_LIVE_MUT"]]
    srcmap = all(c -> R.expected_arm_src(c) == R.REEVAL_DEF[c][1], R.REEVALS)
    rclean = R.run_reeval(SEED, "REEVAL_LIVE", snaps["SPATIAL_LIVE_MUT"], 1, Dict()).used == [e.sp for e in snaps["SPATIAL_LIVE_MUT"]]
    a1 = all(c -> caught(() -> R.run_reeval(SEED, c, snaps["SPATIAL_REF14_MUT"], 1, Dict()), "REEVAL-SRC"),
             ["REEVAL_LIVE", "REEVAL_OFF", "REEVAL_YOKED_2D", "REEVAL_NOCTL"])                       # whole REF14 snapshot into LIVE group
    a2 = all(c -> caught(() -> R.run_reeval(SEED, c, snaps["SPATIAL_LIVE_MUT"], 1, Dict()), "REEVAL-SRC"),
             ["REEVAL_REF14_LIVE", "REEVAL_REF14_OFF", "REEVAL_REF14_YOKED_2D", "EVOLVED_OFF", "EVOLVED_YOKED", "EVOLVED_NOMUT"])
    a3 = caught(() -> R.run_reeval(SEED, "REEVAL_LIVE", offsnap, 1, Dict()), "REEVAL-SRC")             # whole OFF-arm snapshot
    a4 = caught(() -> R.run_reeval(SEED, "REEVAL_LIVE", snaps["SPATIAL_LIVE_MUT"], 2, Dict()), "REEVAL-SRC")   # wrong G - 1
    a5 = caught(() -> R.run_reeval(959998, "REEVAL_LIVE", snaps["SPATIAL_LIVE_MUT"], 1, Dict()), "REEVAL-SRC") # wrong seed
    mixed = copy(snaps["SPATIAL_LIVE_MUT"]); mixed[end] = R.SnapEntry(mixed[end].slot, respore(mixed[end].sp; arm = "SPATIAL_REF14_MUT"))
    a6 = caught(() -> R.run_reeval(SEED, "REEVAL_LIVE", mixed, 1, Dict()), "REEVAL-SRC")               # one entry of another arm
    say("    run_reeval source check: table == REEVAL_DEF $srcmap; clean REEVAL_LIVE runs $rclean; REF14 snapshot into 4 LIVE-group conditions refused $a1; LIVE snapshot into 3 REF14 + 3 EVOLVED conditions refused $a2; OFF-arm snapshot $a3; wrong generation $a4; wrong seed $a5; one foreign entry $a6")
    ok && srcmap && rclean && a1 && a2 && a3 && a4 && a5 && a6
end

# ---------------------------------------------------------------- NC-S18
nc("NC-S18", "INSUFFICIENT_PROBE_STEPS boundary: 11/16 valid lineages -> INVALID, 12/16 -> normal judgement") do
    mk(nv) = ([fill(100, nv); fill(99, 16 - nv)], fill(0.5, 16), fill(0.5, 16))
    p11 = R.probe_gate(mk(11)...); p12 = R.probe_gate(mk(12)...)
    g11 = R.overall_gate(; invalid = String[], gen0_empty = 0, probe_live = p11, e2a = true, e2b = true, e3a = true, e3b = true)
    g12 = R.overall_gate(; invalid = String[], gen0_empty = 0, probe_live = p12, e2a = true, e2b = true, e3a = true, e3b = true)
    g12b = R.overall_gate(; invalid = String[], gen0_empty = 0, probe_live = p12, e2a = true, e2b = true, e3a = false, e3b = true)
    p12f = R.probe_gate(mk(12)[1], [fill(0.5, 11); fill(0.1, 5)], fill(0.5, 16))
    g12f = R.overall_gate(; invalid = String[], gen0_empty = 0, probe_live = p12f, e2a = true, e2b = true, e3a = true, e3b = true)
    gcol = R.overall_gate(; invalid = String[], gen0_empty = 4, probe_live = p12, e2a = true, e2b = true, e3a = true, e3b = true)
    x11 = R.expr_gate(false, p11, true, true); x12 = R.expr_gate(false, p12, true, true)
    x11s = R.expr_gate(true, p11, true, true); x12s = R.expr_gate(true, p12, true, true)       # P3-1: INSUFFICIENT first
    say("    11 valid -> $(p11[1]) / $g11; 12 valid -> $(p12[1]) / $g12; E3a missing -> $g12b; 11 passing -> $g12f; Gen 0 collapse 4 -> $gcol; REF14 11 valid -> $x11 (main gate untouched), 12 -> $x12; signed_vs_ref = true with REF14 11 valid -> $x11s, 12 valid -> $x12s")
    p11[1] === :INSUFFICIENT && startswith(g11, "INVALID [INSUFFICIENT_PROBE_STEPS") && p12[1] === true && g12 == "PHASE2_SPATIAL_PASS" &&
        g12b == "STAGE_PARTIAL_HOLD [EVOL_GAP_UNPROVEN]" && g12f == "HOLD_NO_SPATIAL_GAIN" && gcol == "HOLD_GEN0_COLLAPSE" &&
        x11 == "REF14_PROBE_INSUFFICIENT" && x12 == "NOT_DETECTED_ADOPT_REF14" && x11s == "REF14_PROBE_INSUFFICIENT" && x12s == "SIGNED_BEATS"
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
