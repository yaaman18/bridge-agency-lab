# S95-2 negative controls NC-S1..NC-S18 (spec §5.1): every tampered input must be refused / detected, every clean twin must pass.
# Uses only the synthetic seed 959997 (and the data-only owner label 0 in the registry fixtures). Writes out/neg_controls.out in
# the fixed form: exactly 18 lines NC-S<k>\t<PASS|FAIL>\t<summary> (k = 1..18 once each) and the last line ALL_18_NC_PASS (or
# NC_FAIL); the NC-S11 summary carries the script_sha256 line (run=, nc=, core=) that GS-0 checks. Details go to stdout.
# Temporary files (contract TOML tampers, lock races) live in mktempdir() directories that are removed at once.
#
#   julia --project=. -t 12 experiments/s95_2_spatial_cont/neg_controls.jl

include(joinpath(@__DIR__, "s95_2_run.jl"))
using .S952Run
using SHA
using Printf
const R = S952Run
const SC = R.SC
const C2 = R.S952Core

R.MODE[] = :nc
const SEED = R.SMOKE_SEED
const OTHER = 0                          # a data-only owner seed label (never run)
say(x) = (println(x); flush(stdout))
const RESULTS = Tuple{Int,Bool,String}[]
clean1(s) = replace(s, r"[\t\r\n]+" => " ")
function nc(f, k::Int, what::String)
    t0 = time()
    ok, detail = try
        f()
    catch e
        say("  NC-S$k exception: " * first(sprint(showerror, e), 400)); (false, "exception: " * first(sprint(showerror, e), 200))
    end
    ok = ok === true
    push!(RESULTS, (k, ok, clean1(what * " | " * detail)))
    say(@sprintf("NC-S%-2d %s (%.1f s) : %s", k, ok ? "PASS" : "FAIL", time() - t0, what))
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
tf(b) = b ? "ok" : "NO"

const LIVE = "CONT_LIVE_MUT"; const OFFA = "CONT_OFF_MUT"; const YOKA = "CONT_YOKED_MUT"; const NOMA = "CONT_LIVE_NOMUT"
env0 = R.genv(SEED, 0)
buf = SC.SimBuf()
gen0(arm, W, vis; slot = 1, yk = nothing, probe = :none, is_mut = R.ARM_DEF[arm][2], n_cost = R.cost_of(arm)) =
    R.Ind(SEED, 0, slot, arm, is_mut, W, n_cost, vis, yk, nothing, probe)
setw(W, pairs...) = (v = collect(W); for (o, j, x) in pairs; v[R.lin_idx(o, j)] = Int16(x); end; Tuple(v)::R.Lin30)
const W_REF_NORET = setw(R.W_REF_TRACK, (5, 6, 0))
all_inputs() = [Tuple((k >> (b - 1)) & 1 for b in 1:5)::NTuple{5,Int} for k in 0:31]
stepdig(v) = (s, w, inp, out, sp) -> push!(v, SHA.digest!(SC.digest_step!(SHA.SHA256_CTX(), s, w, inp, out, sp)))

say("== S95-2 negative controls (synthetic seed $SEED), threads = $(Threads.nthreads()), julia $VERSION")
say("phenomenal_claim = not_certified")

# ---------------------------------------------------------------- NC-S1
nc(1, "s95_2_core.jl / s95_0_core.jl inherited unchanged: in-place live! == core in-place == core deepcopy per step (W=0, W_REF_TRACK, c=6); W_ZERO (c=4) == CIRCUIT_NOCTL on 32 inputs and per-step trajectory; 1-bit tamper found") do
    shas = R.sha_file(R.CORE_FILE) == "82f13606a0476c81b11a9994c8ec53f817ba6701f8e067fcaf94920a04beb8e9" &&
           R.relsha("experiments/s95_0_spatial_2d/s95_0_core.jl") == "a169a87b4be43a794a77f9ead4c11bcf23375dcb5293dab3077e5c68070858db"
    ok = shas; det = String[]
    for (name, W) in (("W_ZERO", R.W_ZERO), ("W_REF_TRACK", R.W_REF_TRACK))
        dref = Vector{UInt8}[]; dcore = Vector{UInt8}[]; din = Vector{UInt8}[]; dt = Vector{UInt8}[]
        C2.run_cont_deepcopy_ref(env0, name, W, 6, :live; obs = stepdig(dref))
        C2.run_cont_episode!(SC.SimBuf(), env0, name, W, 6, :live; obs = stepdig(dcore))
        R.live!(buf, env0, gen0(NOMA, W, :live); obs = stepdig(din))
        R.live!(buf, env0, gen0(NOMA, W, :live); tamper = :flip_bit, obs = stepdig(dt))
        clean = dref == dcore && dref == din && length(din) > 100
        k = findfirst(j -> j > length(dt) || dt[j] != dref[j], 1:length(dref))
        say(@sprintf("    %-11s c=6 clean bit-identical (3 engines) %s (%d steps); flipped bit at step 100 found at step %s", name, clean, length(din),
                     k === nothing ? "none" : string(k - 1)))
        push!(det, "$name c6 $(length(din)) steps identical $(tf(clean)), tamper at $(k === nothing ? "none" : k - 1)")
        ok &= clean && k == 101
    end
    xb = zeros(Int, 14)
    eq32 = all(R.eval_lin30(R.W_ZERO, x) == SC.eval_circuit!(xb, SC.CIRCUIT_NOCTL, x) for x in all_inputs())
    dn = Vector{UInt8}[]; dnr = Vector{UInt8}[]; dw = Vector{UInt8}[]
    SC.run_episode!(SC.SimBuf(), env0, SC.Arm("NOCTL", SC.CIRCUIT_NOCTL, :live); obs = stepdig(dn))
    SC.run_episode_deepcopy_ref(env0, SC.Arm("NOCTL", SC.CIRCUIT_NOCTL, :live); obs = stepdig(dnr))
    R.live!(buf, env0, R.Ind(SEED, 0, 1, "REEVAL_NOCTL_C4", false, R.W_ZERO, 4, :live, nothing, nothing, :none); obs = stepdig(dw))
    traj = dn == dw && dnr == dw && length(dw) > 100
    say("    W_ZERO == CIRCUIT_NOCTL on all 32 inputs $eq32; W_ZERO c=4 per-step digests == CIRCUIT_NOCTL (core in-place and deepcopy) over the whole life ($(length(dw)) steps) $traj; core sha256 unchanged $shas")
    # (r13) the audited donor run == the frozen make_donor (in-place and deepcopy reference), restarts included
    dsame = all(0:1) do g
        env = R.genv(SEED, g); da, la = R.run_donor_audited!(SC.SimBuf(), env)
        R.same_donor(da, SC.make_donor(env; buf = SC.SimBuf())) && R.same_donor(da, SC.make_donor(env)) && length(la) == 1 + da.restarts
    end
    say("    run_donor_audited! (g 0, 1) == core in-place make_donor == core deepcopy make_donor (vis_rec, restarts, final_digest, spores) $dsame")
    (ok && eq32 && traj && dsame, join(det, "; ") * "; W_ZERO==CIRCUIT_NOCTL 32 inputs $(tf(eq32)), c4 trajectory $(length(dw)) steps $(tf(traj)); audited donor == core $(tf(dsame)); core shas $(tf(shas))")
end

# ---------------------------------------------------------------- NC-S2
fx = Dict{Int,Any}()
R.live!(buf, env0, gen0(NOMA, R.W_ZERO, :live); on_settle = (a...) -> (haskey(fx, 6) || (fx[6] = a)))
R.live!(buf, env0, R.Ind(SEED, 0, 1, "REEVAL_NOCTL_C4", false, R.W_ZERO, 4, :live, nothing, nothing, :none);
        on_settle = (a...) -> (haskey(fx, 4) || (fx[4] = a)))
nc(2, "2400-bit settlement tamper (port +2^-40, carrier cell_B, non-lex-min triple) refused by SC.verify_settlement at n_cost 6 and 4") do
    ok = true; det = String[]
    for c in (6, 4)
        preA, preB, preC, pp, w, rec, nc_ = fx[c]
        nc_ == c || error("fixture cost")
        clean = SC.verify_settlement(preA, preB, preC, pp, w, rec, c) === :ok
        w2 = deepcopy(w); w2.port.reservoir += 2.0^-40
        t1 = caught(() -> SC.verify_settlement(preA, preB, preC, pp, w2, rec, c), "SETTLE-8")
        rec2 = SC.SporeRec(rec.step, rec.S, rec.cell_rel, (rec.cell_B[1] + 2.0^-40, rec.cell_B[2], rec.cell_B[3]), rec.billed, rec.charged)
        t2 = caught(() -> SC.verify_settlement(preA, preB, preC, pp, w, rec2, c), "SETTLE-5")
        comp = only([cc for cc in SC.ref_components(preC, w.nb4) if rec.S[1] in cc])
        alt = last(sort(collect(SC.ref_triples(w.nb4, comp))))
        alt == rec.S && error("fixture: no other triple")
        rec3 = SC.SporeRec(rec.step, alt, SC.rel_coords(alt), (preB[alt[1]], preB[alt[2]], preB[alt[3]]), rec.billed, rec.charged)
        t3 = caught(() -> SC.verify_settlement(preA, preB, preC, pp, w, rec3, c), "SETTLE-1")
        say("    n_cost $c: fixture cut $(rec.S) (step $(rec.step), billed $(rec.billed)): clean $clean, port +2^-40 $t1, carrier $t2, non-lex-min $alt $t3")
        push!(det, "c$c clean $(tf(clean)) port $(tf(t1)) carrier $(tf(t2)) non-lex-min $(tf(t3))")
        ok &= clean && t1 && t2 && t3
    end
    (ok, join(det, "; "))
end

# ---------------------------------------------------------------- registry / snapshot fixtures
r_live = R.live!(buf, env0, gen0(LIVE, R.W_ZERO, :live))
length(r_live.spores) >= 8 || error("fixture: Gen 0 individual has < 8 spores")
const bigcopy = R.bigcopy
bank3 = sort(vcat(r_live.spores, [R.live!(buf, env0, gen0(LIVE, R.W_ZERO, :live; slot = k)).spores for k in 2:3]...); by = R.spore_id)
respore(sp; seed = sp.seed, arm = sp.arm, gen = sp.gen, seq = sp.seq, slot = sp.slot, W = sp.W) =
    R.Spore(seed, arm, gen, slot, seq, sp.rec, W, sp.mutated, sp.row, sp.n_cost)
donor0 = SC.make_donor(env0; buf = SC.SimBuf())
donor1 = SC.make_donor(R.genv(SEED, 1); buf = SC.SimBuf())
DONORS = Dict((SEED, 0) => donor0, (SEED, 1) => donor1)

# ---------------------------------------------------------------- NC-S3
nc(3, "SporeRegistry refuses double germination, unregistered, other arm (12 ordered pairs of the 4 arms), same generation, same arm other seed, retired generation") do
    reg = R.Registry([SEED, OTHER], R.ARMS)
    sps = r_live.spores
    for sp in sps; R.register!(reg, sp); end
    other_seed = respore(sps[3]; seed = OTHER); R.register!(reg, other_seed)
    same_gen = respore(sps[4]; gen = 1, seq = 900); R.register!(reg, same_gen)
    clean = R.consume!(reg, sps[1], SEED, LIVE, 0) === sps[1]
    c1 = caught(() -> R.consume!(reg, sps[1], SEED, LIVE, 0), "REG-DOUBLE")
    c2 = caught(() -> R.consume!(reg, respore(sps[5]; seq = 777), SEED, LIVE, 0), "REG-UNREGISTERED")
    c3 = true; j = 0
    for a in R.ARMS, b in R.ARMS
        a == b && continue
        j += 1; sp = respore(sps[2]; arm = a, seq = 2000 + j); R.register!(reg, sp)
        c3 &= caught(() -> R.consume!(reg, sp, SEED, b, 0), "REG-ARM")
    end
    c4 = caught(() -> R.consume!(reg, same_gen, SEED, LIVE, 0), "REG-GEN")       # a bank_1 spore germinating from bank_0
    c5 = caught(() -> R.consume!(reg, other_seed, SEED, LIVE, 0), "REG-SEED")
    c6 = caught(() -> R.register!(reg, sps[6]), "REG-DUP")
    c7 = caught(() -> R.consume!(reg, respore(sps[6]; W = R.W_REF_TRACK), SEED, LIVE, 0), "REG-CONTENT")
    R.retire!(reg, SEED, LIVE, 0)
    c8 = caught(() -> R.consume!(reg, sps[1], SEED, LIVE, 0), "REG-DOUBLE")
    c9 = caught(() -> R.consume!(reg, sps[7], SEED, LIVE, 0), "REG-UNREGISTERED")
    c10 = caught(() -> R.register!(reg, respore(sps[8]; seq = 5000)), "REG-RETIRED")
    d = "clean $(tf(clean)); double $(tf(c1)), unregistered $(tf(c2)), other arm x12 $(tf(c3)), same generation $(tf(c4)), other seed $(tf(c5)), re-register $(tf(c6)), altered W $(tf(c7)); retired: double $(tf(c8)), unconsumed $(tf(c9)), new spore $(tf(c10))"
    say("    " * d)
    (clean && c1 && c2 && c3 && c4 && c5 && c6 && c7 && c8 && c9 && c10, d)
end

# ---------------------------------------------------------------- NC-S4
nc(4, "CONT_LIN30 boundaries: length 29/31, non-Lin30 types, |W| = 1025 refused (also inside live! on all 4 arms); +1024 / -1024 clamp under mutation; z = -1, 0, +1 on all 5 outputs") do
    r = true
    r &= caught(() -> R.validate_lin30_any(Tuple(zeros(Int16, 29))), "LIN30") && caught(() -> R.validate_lin30_any(Tuple(zeros(Int16, 31))), "LIN30")
    r &= caught(() -> R.validate_lin30_any(zeros(Int16, 30)), "LIN30") && caught(() -> R.validate_lin30_any(Tuple(zeros(Int32, 30))), "LIN30")
    r &= caught(() -> R.Ind(SEED, 0, 1, NOMA, false, Tuple(zeros(Int16, 29)), 6, :live, nothing, nothing, :none), "")   # the Ind field is a Lin30
    rng = true
    for bad in (1025, -1025), k in (1, 15, 30)
        Wb = setw(R.W_ZERO, (div(k - 1, 6) + 1, mod(k - 1, 6) + 1, bad))
        rng &= caught(() -> R.validate_lin30(Wb), "LIN30")
    end
    Wbad = setw(R.W_ZERO, (3, 4, 1025))
    arms4 = all(a -> (vm = R.ARM_DEF[a][1]; yk = vm === :yoked ? R.yoked_of(DONORS, SEED, 0, 1) : nothing;
                      caught(() -> R.live!(buf, env0, gen0(a, Wbad, vm; yk = yk)), "LIN30")), R.ARMS)
    # clamp through the mutation: all +1024 and all -1024 parents, forced mutations, deltas recomputed by hand
    wmax = ntuple(_ -> Int16(1024), 30); wmin = ntuple(_ -> Int16(-1024), 30)
    cl = true; npos_hi = 0; nneg_hi = 0; npos_lo = 0; nneg_lo = 0
    for slot in 1:40
        for (P, hi) in ((wmax, true), (wmin, false))
            ch, mut, o = R.mutate_lin30(P, SEED, 0, slot, 1; force = true)
            cl &= mut && R.validate_lin30(ch)
            for j in 1:6
                d = sum(C2.draw_u33_from(att -> SC.derive_u32("S95-2:mut_val", SEED, 0, slot, 1, o, j, m, att))[1] for m in 1:4)
                want = clamp((hi ? 1024 : -1024) + d, -1024, 1024)
                cl &= Int(ch[R.lin_idx(o, j)]) == want
                hi ? (d > 0 ? (npos_hi += 1) : d < 0 && (nneg_hi += 1)) : (d < 0 ? (nneg_lo += 1) : d > 0 && (npos_lo += 1))
            end
        end
    end
    cl &= C2.apply_delta(Int16(1024), 5) == 1024 && C2.apply_delta(Int16(-1024), -5) == -1024 && C2.apply_delta(Int16(1000), 64) == 1024
    cl &= npos_hi > 0 && nneg_lo > 0
    zok = true
    for o in 1:5, z in -1:1
        exp = o <= 4 ? Int(z >= 0) : Int(z > 0)
        v = zeros(Int16, 30); v[R.lin_idx(o, 6)] = Int16(z)
        y = R.eval_lin30(Tuple(v), (0, 0, 0, 0, 0))
        zok &= y[o] == exp
        for oo in 1:5; oo == o || (zok &= y[oo] == (oo <= 4 ? 1 : 0)); end
        v = zeros(Int16, 30); v[R.lin_idx(o, 6)] = Int16(-1024); v[R.lin_idx(o, o)] = Int16(1024 + min(z, 0))
        z == 1 && (v[R.lin_idx(o, 6)] = Int16(-1023))
        zok &= R.eval_lin30(Tuple(v), ntuple(k -> Int(k == o), 5))[o] == exp
    end
    d = "malformed refused $(tf(r)), |W|=1025 refused $(tf(rng)), live! on 4 arms refused $(tf(arms4)); clamp at +1024 (positive deltas $npos_hi) / -1024 (negative deltas $nneg_lo) exact $(tf(cl)); z=-1/0/+1 x 5 outputs (ctl_1..4 = 0,1,1; ctl_5 = 0,0,1) $(tf(zok))"
    say("    " * d)
    (r && rng && arms4 && cl && zok, d)
end

# ---------------------------------------------------------------- NC-S5 / NC-S6
nc(5, "OFF block probe NC: T_unique from the pre-block own vision, n_probe_nc > 0 and difference 0; leaky block, n = 0 and difference >= 1 -> INVALID") do
    tot_n = 0; tot_d = 0; leak_d = 0
    for W in (R.W_REF_TRACK, W_REF_NORET), slot in 1:3
        r = R.live!(buf, env0, gen0(OFFA, W, :off; slot = slot, probe = :off_nc, is_mut = false))
        tot_n += r.probe.n; tot_d += r.probe.nflip
        rl = R.live!(buf, env0, gen0(OFFA, W, :off; slot = slot, probe = :off_nc, is_mut = false); tamper = :block_leak)
        leak_d += rl.probe.nflip
    end
    v = R.probe_nc_verdict(tot_n, tot_d)
    d = "n_probe_nc $tot_n difference $tot_d -> $v; leaky block difference $leak_d -> $(R.probe_nc_verdict(tot_n, leak_d)); n=0 -> $(R.probe_nc_verdict(0, 0)); difference 1 -> $(R.probe_nc_verdict(tot_n, 1))"
    say("    " * d)
    (v === :PASS && R.probe_nc_verdict(tot_n, leak_d) === :INVALID && R.probe_nc_verdict(0, 0) === :INVALID && R.probe_nc_verdict(tot_n, 1) === :INVALID, d)
end
nc(6, "Gen 0 W = 0 probe NC with LIVE vision: n_probe_nc > 0 and difference 0; vision weights smuggled in, n = 0 and difference >= 1 -> INVALID") do
    tot_n = 0; tot_d = 0; tam_d = 0
    for slot in 1:3
        r = R.live!(buf, env0, gen0(NOMA, R.W_ZERO, :live; slot = slot, probe = :gen0_nc))
        tot_n += r.probe.n; tot_d += r.probe.nflip
        rt = R.live!(buf, env0, gen0(NOMA, R.W_REF_TRACK, :live; slot = slot, probe = :gen0_nc))
        tam_d += rt.probe.nflip
    end
    v = R.probe_nc_verdict(tot_n, tot_d)
    d = "n_probe_nc $tot_n difference $tot_d -> $v; W_REF_TRACK smuggled difference $tam_d -> $(R.probe_nc_verdict(tot_n, tam_d)); n=0 -> $(R.probe_nc_verdict(0, 0)); difference 1 -> $(R.probe_nc_verdict(tot_n, 1))"
    say("    " * d)
    (v === :PASS && R.probe_nc_verdict(tot_n, tam_d) === :INVALID && R.probe_nc_verdict(0, 0) === :INVALID && R.probe_nc_verdict(tot_n, 1) === :INVALID, d)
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
length(bank3) > R.N_REEVAL || error("fixture: bank3 has only $(length(bank3)) spores")
REG1, SNAPS, BOOK = snap_fixture(BANKS)
reeval_viol(c, tamper) = sum(x.input_viol for x in R.run_reeval(SEED, c, SNAPS[R.expected_arm_src(c)], BOOK, 1, DONORS; tamper = tamper).inds)

# ---------------------------------------------------------------- NC-S7 / NC-S8
nc(7, "OFF own-vision leak detected by the input audit (CONT_OFF_MUT / REEVAL_OFF / EVOLVED_OFF)") do
    rc = R.live!(buf, env0, gen0(OFFA, W_REF_NORET, :off))
    rl = R.live!(buf, env0, gen0(OFFA, W_REF_NORET, :off); tamper = :off_leak)
    lin = rc.input_viol == 0 && rl.input_viol > 0
    re = Dict(c => (reeval_viol(c, :none), reeval_viol(c, :off_leak)) for c in ("REEVAL_OFF", "EVOLVED_OFF"))
    reok = all(v -> v[1] == 0 && v[2] > 0, values(re))
    d = "CONT_OFF_MUT clean/leak $(rc.input_viol)/$(rl.input_viol); REEVAL_OFF $(re["REEVAL_OFF"]); EVOLVED_OFF $(re["EVOLVED_OFF"])"
    say("    " * d)
    (lin && reok, d)
end
nc(8, "YOKED-2D own-vision leak and s_intero replacement detected (CONT_YOKED_MUT / REEVAL_YOKED_2D / EVOLVED_YOKED)") do
    yk = R.yoked_of(DONORS, SEED, 0, 1)
    rc = R.live!(buf, env0, gen0(YOKA, R.W_REF_TRACK, :yoked; yk = yk))
    rl = R.live!(buf, env0, gen0(YOKA, R.W_REF_TRACK, :yoked; yk = yk); tamper = :yoked_leak)
    ri = R.live!(buf, env0, gen0(YOKA, R.W_REF_TRACK, :yoked; yk = yk); tamper = :intero_swap)
    lin = rc.input_viol == 0 && rl.input_viol > 0 && ri.input_viol > 0 && 250 <= yk.shift <= 750
    re = Dict(c => (reeval_viol(c, :none), reeval_viol(c, :yoked_leak), reeval_viol(c, :intero_swap)) for c in ("REEVAL_YOKED_2D", "EVOLVED_YOKED"))
    reok = all(v -> v[1] == 0 && v[2] > 0 && v[3] > 0, values(re))
    d = "CONT_YOKED_MUT shift $(yk.shift) clean/leak/intero $(rc.input_viol)/$(rl.input_viol)/$(ri.input_viol); REEVAL_YOKED_2D $(re["REEVAL_YOKED_2D"]); EVOLVED_YOKED $(re["EVOLVED_YOKED"])"
    say("    " * d)
    (lin && reok, d)
end

# ---------------------------------------------------------------- NC-S9
nc(9, "fixed N_COST_CONT = 6: KC exemption, n_cost = 4 disguise (declared and applied), P_EDGE reduction and a weight-dependent cost detected") do
    rc = R.live!(buf, env0, gen0(NOMA, R.W_ZERO, :live))
    clean = rc.kc_viol == 0 && rc.bill_viol == 0 && rc.n_spores > 0 && rc.classes[:normal] == rc.n_spores
    rk = R.live!(buf, env0, gen0(NOMA, R.W_ZERO, :live); tamper = :kc_exempt)
    r4 = R.live!(buf, env0, gen0(NOMA, R.W_ZERO, :live); tamper = :cost4)
    rp = R.live!(buf, env0, gen0(NOMA, R.W_ZERO, :live); tamper = :pedge_cut)
    rw = R.live!(buf, env0, gen0(NOMA, R.W_ZERO, :live); tamper = :weight_cost)                       # W = 0: cost 0
    Wsmall = setw(R.W_ZERO, (1, 1, 3), (2, 2, 3), (5, 6, -1))                                         # 3 nonzero weights: cost 3
    rs = R.live!(buf, env0, gen0(NOMA, Wsmall, :live); tamper = :weight_cost)
    k1 = rk.kc_viol > 0
    k2 = r4.kc_viol > 0 && r4.bill_viol > 0 && r4.classes[:illegal_bill] > 0
    k3 = rp.bill_viol > 0 && rp.classes[:illegal_bill] > 0 && rp.kc_viol == 0
    k4 = rw.kc_viol > 0 && rw.bill_viol > 0 && rs.kc_viol > 0 && rs.bill_viol > 0
    dec = all(a -> caught(() -> R.live!(buf, env0, gen0(a, R.W_ZERO, R.ARM_DEF[a][1] === :yoked ? :live : R.ARM_DEF[a][1]; n_cost = 4)), "COST"),
              [LIVE, OFFA, NOMA]) &&
          all(c -> caught(() -> R.live!(buf, env0, R.Ind(SEED, 0, 1, c, false, R.W_ZERO, c == "REEVAL_NOCTL_C4" ? 6 : 4, :live, nothing, nothing, :none)), "COST"),
              R.REEVALS) && R.cost_of("REEVAL_NOCTL_C4") == 4 && all(a -> R.cost_of(a) == 6, R.ARMS) &&
          all(c -> R.cost_of(c) == (c == "REEVAL_NOCTL_C4" ? 4 : 6) == R.REEVAL_DEF[c][4], R.REEVALS) && caught(() -> R.cost_of("CONT_X"), "COST")
    d = "clean KC/bill violations $(rc.kc_viol)/$(rc.bill_viol) ($(rc.n_spores) spores) $(tf(clean)); KC exemption kc $(rk.kc_viol) $(tf(k1)); n_cost 4 applied kc/bill $(r4.kc_viol)/$(r4.bill_viol) $(tf(k2)); P_EDGE halved bill $(rp.bill_viol) $(tf(k3)); weight-dependent cost (W=0 / 3 weights) kc $(rw.kc_viol)/$(rs.kc_viol) bill $(rw.bill_viol)/$(rs.bill_viol) $(tf(k4)); declared cost 4 (arms) / 4-or-6 swap (8 conditions) refused $(tf(dec))"
    say("    " * d)
    (clean && k1 && k2 && k3 && k4 && dec, d)
end

# ---------------------------------------------------------------- NC-S10
nc(10, "conservative C_req: creq_units(6) = 7 (a lax C_req = 6 cut refused by the 2400-bit gate); 4 seam contracts: species_id, old TOML, mapping_spec_hash, derived_from_sha256 and expected_p2b_sha tampering refused") do
    cq = SC.creq_units(6) == 7 && SC.creq_units(4) == 5 && SC.creq_set(6) == (6, 7)
    b = SC.SimBuf(); w = b.w
    fill!(w.A, 0.0); fill!(w.B, 0.0); fill!(w.C, 0x00)
    w.port.reservoir = SC.RESERVOIR; w.port.inflow = 0.0; w.port.outflow = 0.0
    for x in 5:11
        i = SC.site(x, 12); w.B[i] = SC.THETA_EXIST + (x in (8, 9) ? 2.5 : 1.5) * R.P_EDGE; w.C[i] = 1
    end
    qs = [SC.q_units_fast(w.B[SC.site(x, 12)]) for x in 5:11]
    w0 = deepcopy(w)
    rec0, dfr0 = SC.try_spore!(b, w, 6, 0)                       # the frozen conservative rule: remainder pays 6 < 7, no cut
    clean = rec0 === nothing && !dfr0 && w.B == w0.B && w.C == w0.C
    # the lax rule: C_req = 6 (creq_units(5)) picks a cut, 6 units are billed, the frozen gate refuses it
    S = SC.select_spore!(b, w, 5)
    S === nothing && error("fixture: the lax rule found no cut")
    preA = copy(w.A); preB = copy(w.B); preC = copy(w.C); pp = (w.port.reservoir, w.port.outflow, w.port.inflow)
    cellB = (w.B[S[1]], w.B[S[2]], w.B[S[3]])
    for i in S; w.C[i] = 0x00; w.B[i] = 0.0; end
    left = 6
    for i in 1:SC.NS
        left == 0 && break
        w.C[i] == 0 && continue
        u = min(b.q[i], left); left -= u; w.B[i] -= Float64(u) * R.P_EDGE
    end
    SC.port_give!(w.port, 6 * R.P_EDGE)
    rec = SC.SporeRec(0, S, SC.rel_coords(S), cellB, 6, 6 * R.P_EDGE)
    lax = left == 0 && caught(() -> SC.verify_settlement(preA, preB, preC, pp, w, rec, 6), "SETTLE-1")
    # contracts
    cl = C2.verify_contracts!(; expected_p2b_sha = R.EXPECTED_P2B_SHA)
    orig = read(C2.PATH_SPECIES_P2B, String)
    tam = Dict{String,Bool}()
    mktempdir() do dir
        function try_t(name, txt, pat)
            p = joinpath(dir, "$name.toml"); write(p, txt)
            # the content check alone (expected sha = the tampered file's own) and the full-file sha against the frozen one
            tam[name] = caught(() -> C2.verify_contracts!(; expected_p2b_sha = R.sha_file(p), p2b_path = p), pat) &&
                        caught(() -> C2.verify_contracts!(; expected_p2b_sha = R.EXPECTED_P2B_SHA, p2b_path = p), "sha256(species_aue_2d_p2b.toml)")
        end
        sub(pat, rep) = (occursin(pat, orig) || error("fixture: $pat"); replace(orig, pat => rep))
        try_t("species_id", sub("\"AUE-2D-Spatial-P21-ContLin30\"", "\"AUE-2D-Spatial-P21-ContLin31\""), "species_id")
        try_t("mapping", sub("mapping_spec_hash = \"c6e0", "mapping_spec_hash = \"d6e0"), "mapping_spec_hash")
        try_t("derived", sub("derived_from_sha256 = \"1be9", "derived_from_sha256 = \"2be9"), "derived_from_sha256")
        try_t("organ", sub("[\"spatial_cont_lin30\"]", "[\"spatial_circuit\"]"), "allowed_organ_types")
    end
    old = caught(() -> C2.verify_contracts!(; p2b_path = C2.PATH_SPECIES_V1), "species_id") &&
          caught(() -> C2.verify_contracts!(; expected_p2b_sha = R.EXPECTED_P2B_SHA, p2b_path = C2.PATH_SPECIES_V1), "sha256(species_aue_2d_p2b.toml)")
    badsha = caught(() -> C2.verify_contracts!(; expected_p2b_sha = "0" * R.EXPECTED_P2B_SHA[2:end]), "sha256(species_aue_2d_p2b.toml)")
    restored = C2.verify_contracts!(; expected_p2b_sha = R.EXPECTED_P2B_SHA) && C2.CONTRACTS_OK[]
    d = "creq_units(6)=7, (4)=5 $(tf(cq)); 7-cell row q $(qs): frozen rule cuts nothing $(tf(clean)), lax C_req=6 cut $S refused SETTLE-1 $(tf(lax)); contracts clean $(tf(cl)), tampered $(join(["$k $(tf(v))" for (k, v) in sort(collect(tam))], ", ")), old species_aue_2d.toml $(tf(old)), wrong expected_p2b_sha $(tf(badsha)), restored $(tf(restored))"
    say("    " * d)
    (cq && clean && lax && cl && length(tam) == 4 && all(values(tam)) && old && badsha && restored, d)
end

# ---------------------------------------------------------------- NC-S11
nc(11, "16 freeze files (38 entries) and [unchanged_refs] (14, incl. a 1-byte change of D-S95-2) tampering refused; smoke.fingerprint: environment-only and smoke.out-only tampering refused individually; NC record: 18 single drops, 18 duplicates, all missing, FAIL, format violations, extra NC-S19 refused") do
    clean = R.check_freezes() == 38 && R.check_refs() == 14 && R.check_params()
    flipbyte(v::Vector{UInt8}, k) = (u = copy(v); u[k] ⊻= 0x01; u)
    # (1) a 1-byte change of each file listed in the 16 freeze files and in [unchanged_refs], one at a time
    fz_paths = [p for (_, ps) in R.FREEZES for p in ps]
    f1 = all(fz_paths) do rel
        bytes = read(joinpath(R.LAB, rel))
        caught(() -> R.check_freezes(; shaf = r -> r == rel ? bytes2hex(sha256(flipbyte(bytes, 1 + length(bytes) ÷ 2))) : R.relsha(r)), "$rel sha mismatch")
    end
    f2 = all(R.UNCHANGED_PATHS) do rel
        bytes = read(joinpath(R.LAB, rel))
        caught(() -> R.check_refs(; shaf = r -> r == rel ? bytes2hex(sha256(flipbyte(bytes, length(bytes)))) : R.relsha(r)), "$rel sha mismatch")
    end
    dmd = "discussion/notes/D-S95-2-SPATIAL-CONTINUOUS.md"
    f2d = dmd in R.UNCHANGED_PATHS && caught(() -> R.check_refs(; shaf = r -> r == dmd ? bytes2hex(sha256(flipbyte(read(joinpath(R.LAB, dmd)), 1))) : R.relsha(r)), "sha mismatch")
    # the freeze records themselves: a dropped line, a duplicated line, a flipped sha, a required path swapped for a real file with its real sha
    pf(f) = R.parse_freeze(joinpath(R.LAB, "experiments", f))
    flip(h) = (h[1] == 'a' ? 'b' : 'a') * h[2:end]
    f3 = all(R.FREEZES) do (f, ps)
        es = pf(f)
        drop = caught(() -> R.check_freezes(; parsef = x -> x == f ? es[1:end-1] : pf(x)), "$f has $(length(es) - 1) entries")
        dup = caught(() -> R.check_freezes(; parsef = x -> x == f ? [es[1:end-1]; es[1]] : pf(x)), "twice")
        fl = caught(() -> R.check_freezes(; parsef = x -> x == f ? [(flip(es[1][1]), es[1][2]); es[2:end]] : pf(x)), "sha mismatch")
        other = f == "freeze-s95-2.txt" ? "discussion/specs/S95-1-draft-spatial-evo-opt.md" : "discussion/specs/S95-2-draft-spatial-cont.md"
        sw = caught(() -> R.check_freezes(; parsef = x -> x == f ? [(R.relsha(other), other); es[2:end]] : pf(x)), "path set differs")
        drop && dup && fl && sw
    end
    f4 = caught(() -> R.check_freezes(; parsef = x -> x == "freeze-s95-2.txt" ? Tuple{String,String}[] : pf(x)), "0 entries")
    tp = R.predictions_toml(); tp["gates"]["probe_min_contrib_ind"] = 11
    tq = R.predictions_toml(); tq["params"]["N_COST_CONT"] = 5
    tr = R.predictions_toml(); tr["gates"]["probe_new_key"] = 1
    pa = caught(() -> R.check_params(tp), "probe_min_contrib_ind") && caught(() -> R.check_params(tq), "N_COST_CONT") && caught(() -> R.check_params(tr), "unchecked keys")
    # (2) the fingerprint (synthetic smoke.out / neg_controls.out shas: this record does not exist yet)
    smoke_txt = "synthetic smoke.out\nverdict = SMOKE_PASS\n"
    cur = R.current_fingerprint(bytes2hex(sha256(smoke_txt)); nc_out_sha = bytes2hex(sha256("synthetic neg_controls.out")))
    txt = R.fingerprint_text(cur)
    fclean = R.check_fingerprint(txt, cur) && length(R.FP_KEYS) == 10 && length(split(chomp(txt), '\n')) == 10
    env_only = caught(() -> R.check_fingerprint(replace(txt, "julia_version=$(cur["julia_version"])" => "julia_version=1.10.0"), cur), "julia_version differs")
    cur_t = R.current_fingerprint(bytes2hex(sha256(replace(smoke_txt, "SMOKE_PASS" => "SMOKE_PAS5"))); nc_out_sha = cur["neg_controls_out_sha256"])
    smoke_only = caught(() -> R.check_fingerprint(txt, cur_t), "smoke_out_sha256 differs") && all(k -> cur_t[k] == cur[k], filter(!=("smoke_out_sha256"), R.FP_KEYS))
    each = all(R.FP_KEYS) do k
        v = cur[k]; nv = k in ("julia_version", "arch", "os") ? v * "x" : flip(v)
        caught(() -> R.check_fingerprint(replace(txt, "$k=$v" => "$k=$nv"), cur), "$k differs")
    end
    fl_missing = caught(() -> R.check_fingerprint(join(split(txt, '\n')[2:end], '\n'), cur), "key set")
    fl_extra = caught(() -> R.check_fingerprint(txt * "gs=GS-0:PASS\n", cur), "key set")
    fl_dup = caught(() -> R.check_fingerprint(txt * "arch=$(cur["arch"])\n", cur), "twice")
    # (3) the NC record
    shas = R.script_shas()
    ncl(k) = "NC-S$k\tPASS\t" * (k == 11 ? "synthetic | " * R.script_sha_line(shas) : "synthetic")
    mkrec(ks; last = "ALL_18_NC_PASS") = join([ncl(k) for k in ks], "\n") * "\n" * last * "\n"
    rec = mkrec(1:18)
    rclean = R.check_nc_record(rec, shas) && R.check_nc_record(mkrec(reverse(1:18)), shas)
    r1 = all(k -> caught(() -> R.check_nc_record(mkrec(setdiff(1:18, k)), shas), "18 lines (exactly 19 required)"), 1:18) &&
         all(k -> caught(() -> R.check_nc_record(mkrec(sort([setdiff(1:18, k); k % 18 + 1])), shas), "PASS lines (exactly 1 required)"), 1:18)
    r2 = all(k -> caught(() -> R.check_nc_record(mkrec(sort([1:18; k])), shas), "20 lines"), 1:18)
    r3 = caught(() -> R.check_nc_record("ALL_18_NC_PASS\n", shas), "1 lines")
    r4 = caught(() -> R.check_nc_record(replace(rec, "NC-S7\tPASS" => "NC-S7\tFAIL"), shas), "line 7 does not match")
    r5 = caught(() -> R.check_nc_record(replace(rec, "NC-S7\tPASS\t" => "NC-S7 PASS "), shas), "line 7 does not match") &&
         caught(() -> R.check_nc_record(replace(rec, "NC-S7\tPASS\tsynthetic" => "NC-S7\tPASS\t"), shas), "line 7 does not match") &&
         caught(() -> R.check_nc_record(replace(rec, "NC-S7\t" => "NC-S07\t"), shas), "line 7 does not match") &&
         caught(() -> R.check_nc_record(mkrec(1:18; last = "NC_FAIL"), shas), "last line") &&
         caught(() -> R.check_nc_record(chop(rec), shas), "final newline") &&
         caught(() -> R.check_nc_record(rec * "\n", shas), "lines")
    r6 = caught(() -> R.check_nc_record(replace(mkrec(1:18), ncl(18) => "NC-S19\tPASS\tsynthetic"), shas), "line 18 does not match") &&
         caught(() -> R.check_nc_record(mkrec([1:18; 19]), shas), "20 lines")
    r7 = caught(() -> R.check_nc_record(replace(rec, "core=$(shas.core)" => "core=$(flip(shas.core))"), shas), "script_sha256") &&
         caught(() -> R.check_nc_record(replace(rec, "nc=$(shas.nc)" => "nc=$(flip(shas.nc))"), shas), "script_sha256")
    d1 = "clean freezes 38/refs 14/params $(tf(clean)); 1-byte change of each of the 38 frozen files $(tf(f1)) and the 14 refs $(tf(f2)) (D-S95-2 $(tf(f2d))); per freeze file drop/dup/flip/path swap $(tf(f3)), emptied freeze-s95-2 $(tf(f4)); params tamper $(tf(pa))"
    d2 = "fingerprint clean $(tf(fclean)), julia_version only $(tf(env_only)), smoke.out body only $(tf(smoke_only)), each of 10 keys $(tf(each)), missing/extra/duplicate key $(tf(fl_missing))/$(tf(fl_extra))/$(tf(fl_dup))"
    d3 = "NC record clean $(tf(rclean)), 18 drops $(tf(r1)), 18 duplicates $(tf(r2)), all missing $(tf(r3)), FAIL $(tf(r4)), format violations $(tf(r5)), extra NC-S19 $(tf(r6)), script sha $(tf(r7))"
    say("    " * d1); say("    " * d2); say("    " * d3)
    ok = clean && f1 && f2 && f2d && f3 && f4 && pa && fclean && env_only && smoke_only && each && fl_missing && fl_extra && fl_dup &&
         rclean && r1 && r2 && r3 && r4 && r5 && r6 && r7
    (ok, d1 * "; " * d2 * "; " * d3 * " | " * R.script_sha_line(shas))
end

# ---------------------------------------------------------------- NC-S12
nc(12, "seed guard (whitelist + every refused interval, smoke / nc / run) and the exclusive start lock (O_CREAT | O_EXCL): existing lock / output refused, 8 racing starts exactly 1 winner; main_run with a failing GS-0 leaves no lock and no output; main_smoke with a failing GS-0 stops before any world and writes nothing") do
    s_smoke = all(s -> caught(() -> R.seed_guard(:smoke, s), "SEED"), [952001, 952016, 959201, 959205, 952017, 959996, 959998, 959999, 951001, 950001, 1600, 2899, 929608])
    s_run = all(s -> caught(() -> R.seed_guard(:run, s), "SEED"), [959997, 959201, 959204, 959205, 959208, 952017, 952024, 959996, 959998, 959999, 951016, 950024, 959001, 959101, 920001, 929101, 1617, 2860])
    s_ivl = all(((r, what),) -> all(s -> caught(() -> R.seed_guard(:run, s), what) && caught(() -> R.seed_guard(:smoke, s), what), (first(r), last(r))), R.REFUSED)
    s_out = caught(() -> R.seed_guard(:run, 952025), "not an evaluation seed") && caught(() -> R.seed_guard(:smoke, 123), "only the synthetic") &&
            caught(() -> R.seed_guard(:other, SEED), "mode")
    s_env = caught(() -> R.genv(952001, 0), "refused in nc")
    allowed = R.seed_guard(:smoke, SEED) == SEED && R.seed_guard(:nc, SEED) == SEED && all(s -> R.seed_guard(:run, s) == s, R.EVAL_SEEDS)  # predicate only
    prod_before = ispath(R.RUN_LOCK) || ispath(R.RUN_OUT)
    l = Dict{String,Bool}()
    mktempdir() do td
        lp1 = joinpath(td, "a.lock"); op1 = joinpath(td, "a.out")
        l["created"] = R.acquire_run_lock(lp1, op1, R.run_lock_info(R.script_shas())) == lp1 && occursin("pid=$(getpid())", read(lp1, String))
        l["existing lock"] = caught(() -> R.acquire_run_lock(lp1, op1, "second"), "RUN-LOCK") && !occursin("second", read(lp1, String))
        lp2 = joinpath(td, "b.lock"); op2 = joinpath(td, "b.out"); write(op2, "x")
        l["existing output"] = caught(() -> R.acquire_run_lock(lp2, op2, "x"), "consumed once") && !ispath(lp2)
        lp3 = joinpath(td, "c.lock"); op3 = joinpath(td, "c.out")
        t = [Threads.@spawn(try; R.acquire_run_lock(lp3, op3, "task $j"); true; catch e; e isa R.RunLockError || rethrow(); false; end) for j in 1:8]
        l["8 racing, 1 winner"] = count(fetch.(t)) == 1 && isfile(lp3)
        l["production path outside run"] = caught(() -> R.acquire_run_lock(R.RUN_LOCK, joinpath(td, "none.out"), "x"), "--mode run only")
        lp4 = joinpath(td, "d.lock"); op4 = joinpath(td, "d.out")
        l["failing GS-0: no lock, no output"] = caught(() -> R.main_run(; lockp = lp4, outp = op4, gs0f = (m; say = println) -> error("GS0-SYNTH: synthetic GS-0 failure")), "GS0-SYNTH") &&
                                                !ispath(lp4) && !ispath(op4)
        lp5 = joinpath(td, "e.lock"); op5 = joinpath(td, "e.out")
        l["lock appearing after GS-0"] = caught(() -> R.main_run(; lockp = lp5, outp = op5, gs0f = (m; say = println) -> (write(lp5, "other start"); R.script_shas())), "RUN-LOCK") &&
                                         read(lp5, String) == "other start" && !ispath(op5)
        lp6 = joinpath(td, "f.lock"); op6 = joinpath(td, "f.out"); write(lp6, "left by a failed run")
        l["leftover lock stops main_run"] = caught(() -> R.main_run(; lockp = lp6, outp = op6, gs0f = (m; say = println) -> R.script_shas()), "already started") && !ispath(op6)
    end
    # main_smoke: a failing GS-0 stops at once; the world generator is never called and out/smoke.* are untouched
    rd(p) = isfile(p) ? read(p) : nothing
    so0 = rd(R.SMOKE_OUT); fp0 = rd(R.SMOKE_FP); ncalls = Ref(0)
    stopped = try
        caught(() -> R.main_smoke(; gs0f = (m; say = println) -> error("GS0-SYNTH: synthetic GS-0 failure"),
                                   runf = (a...; k...) -> (ncalls[] += 1; error("RUNF: world generation reached"))), "GS0-SYNTH")
    finally
        R.MODE[] = :nc
    end
    l["smoke failing GS-0: stop, no world, no write"] = stopped && ncalls[] == 0 && rd(R.SMOKE_OUT) == so0 && rd(R.SMOKE_FP) == fp0
    l["production lock / output untouched"] = !prod_before && !ispath(R.RUN_LOCK) && !ispath(R.RUN_OUT)
    d = "smoke refuses eval/dev/reserve/margin/past $(tf(s_smoke)); run refuses synthetic/dev/reserve/margin/past $(tf(s_run)); every refused interval (both ends, both modes) $(tf(s_ivl)); outside whitelist $(tf(s_out)); env guard $(tf(s_env)); whitelist $(tf(allowed)); lock: " *
        join(["$k $(tf(v))" for (k, v) in sort(collect(l))], ", ") * " (threads $(Threads.nthreads()))"
    say("    " * d)
    (s_smoke && s_run && s_ivl && s_out && s_env && allowed && length(l) == 10 && all(values(l)), d)
end

# ---------------------------------------------------------------- NC-S13
nc(13, "rejection-sampling boundaries (U33 4294967291 / 4294967292..5, U5 4294967294 / 4294967295), every draw restarts at attempt 0; 1-row mutation leaves the other 24 entries; p_mut = top bit; 4 arms forward == reverse, common random numbers; a port deferral does not advance emit_seq; visit-log reversal checks the arm calls and the 8 condition calls even when every slot log of the conditions is empty") do
    sq(a0, a1) = att -> att == 0 ? UInt32(a0) : UInt32(a1)
    b1 = C2.draw_u33_from(sq(4294967291, 0)) == (16, 0) && all(u -> C2.draw_u33_from(sq(u, 32)) == (16, 1), 4294967292:4294967295) &&
         C2.draw_u33_from(sq(0, 1)) == (-16, 0) && C2.draw_u33_from(sq(33, 1)) == (-16, 0)
    b2 = C2.draw_row_from(sq(4294967294, 0)) == (5, 0) && C2.draw_row_from(sq(4294967295, 7)) == (3, 1) && C2.draw_row_from(sq(0, 1)) == (1, 0)
    asked = Int[]
    rec_fn(v) = att -> (push!(asked, att); att == 0 ? UInt32(v) : UInt32(5))
    C2.draw_u33_from(rec_fn(4294967295)); C2.draw_u33_from(rec_fn(3)); C2.draw_row_from(rec_fn(4294967295)); C2.draw_row_from(rec_fn(2))
    b3 = asked == [0, 1, 0, 0, 1, 0]
    # 1-row mutation by hand on 400 keys; the gate is the top bit
    mok = true; gate_ok = true; nmut = 0; rows = zeros(Int, 5)
    for slot in 1:400
        P = slot % 2 == 0 ? R.W_ZERO : R.W_REF_TRACK
        ch, mut, o = R.mutate_lin30(P, SEED, 0, slot, 1)
        gate_ok &= mut == ((SC.derive_u32("S95-2:mut_gate", SEED, 0, slot, 1) >> 31) == 0)
        if mut
            nmut += 1; rows[o] += 1
            mok &= C2.draw_row_from(att -> SC.derive_u32("S95-2:mut_row", SEED, 0, slot, 1, att))[1] == o
            for oo in 1:5, j in 1:6
                if oo == o
                    dd = sum(C2.draw_u33_from(att -> SC.derive_u32("S95-2:mut_val", SEED, 0, slot, 1, o, j, m, att))[1] for m in 1:4)
                    mok &= Int(ch[R.lin_idx(o, j)]) == clamp(Int(P[R.lin_idx(o, j)]) + dd, -1024, 1024)
                else
                    mok &= ch[R.lin_idx(oo, j)] == P[R.lin_idx(oo, j)]
                end
            end
        else
            mok &= ch === P && o == 0
        end
    end
    ug = [SC.derive_u32("S95-2:mut_gate", SEED, 0, 1, s) for s in 1:20000]
    rate = count(u -> (u >> 31) == 0, ug) / length(ug)
    b4 = gate_ok && mok && all(>(0), rows) && abs(rate - 0.5) < 0.02
    # 4 arms x 24 slots at Gen 0, forward and reversed
    function gen0_all(order_arms, order_slots, b)
        d = Dict{Tuple{String,Int},R.IndResult}()
        for a in order_arms, slot in order_slots
            vm, im = R.ARM_DEF[a]
            yk = vm === :yoked ? R.yoked_of(DONORS, SEED, 0, slot) : nothing
            d[(a, slot)] = R.live!(b, env0, R.Ind(SEED, 0, slot, a, im, R.W_ZERO, 6, vm, yk, nothing, :none))
        end
        return d
    end
    b = SC.SimBuf()
    f = gen0_all(R.ARMS, 1:R.N_POP, b); rv = gen0_all(reverse(R.ARMS), R.N_POP:-1:1, b)
    same = all(k -> f[k].digest == rv[k].digest, collect(keys(f))) && length(f) == 4 * R.N_POP
    crn = all(slot -> all(a -> length(f[(a, slot)].spores) == length(f[(LIVE, slot)].spores) &&
                               all(k -> R.same_content(f[(a, slot)].spores[k], f[(LIVE, slot)].spores[k]), 1:length(f[(LIVE, slot)].spores)), R.MUT3), 1:R.N_POP)
    nomut = all(slot -> all(sp -> sp.W === R.W_ZERO && !sp.mutated, f[(NOMA, slot)].spores), 1:R.N_POP)
    armed = SC.derive_u32("S95-2:mut_gate", SEED, LIVE, 0, 1, 1) != SC.derive_u32("S95-2:mut_gate", SEED, OFFA, 0, 1, 1)
    banks = Dict(a => sort(vcat([f[(a, s)].spores for s in 1:R.N_POP]...); by = R.spore_id) for a in R.MUT3)
    picks = Dict(a => R.pick_spores(banks[a], R.N_POP, slot -> R.pick_tag(SEED, 1, slot)) for a in R.MUT3)
    pick_ok = all(a -> map(R.spore_id, picks[a]) == map(R.spore_id, picks[LIVE]), R.MUT3) &&
              map(R.spore_id, R.pick_spores(reverse(banks[LIVE]), R.N_POP, slot -> R.pick_tag(SEED, 1, slot))) == map(R.spore_id, picks[LIVE])
    # a port deferral: emit_seq 1 is drawn only when the deferred spore later settles
    ks = findfirst(k -> (m1 = R.mutate_lin30(R.W_ZERO, SEED, 0, k, 1); m2 = R.mutate_lin30(R.W_ZERO, SEED, 0, k, 2); m1[2] && m1[1] != m2[1]), 1:R.N_POP)
    ks === nothing && error("fixture: no slot with distinct emit_seq 1 / 2 children")
    rc = R.live!(b, env0, gen0(LIVE, R.W_ZERO, :live; slot = ks))
    rd = R.live!(b, env0, gen0(LIVE, R.W_ZERO, :live; slot = ks); tamper = :port_defer_once)
    sp1 = rd.spores[1]
    pdef = rd.deferred == 1 && rc.deferred == 0 && sp1.seq == 1 && sp1.W === R.mutate_lin30(R.W_ZERO, SEED, 0, ks, 1)[1] &&
           sp1.W !== R.mutate_lin30(R.W_ZERO, SEED, 0, ks, 2)[1] && sp1.rec.step > rc.spores[1].rec.step && [sp.seq for sp in rd.spores] == collect(1:rd.n_spores)
    # visit-log reversal (r9): every condition empty (all source arms extinct after Gen 0), so only the call logs carry their order
    lin_f = [(a, 0, k) for a in R.ARMS for k in 1:2]
    vf = R.VisitLog(lin_f, Tuple{String,Int}[], collect(0:2), [(SEED, a) for a in R.ARMS], [(SEED, c) for c in R.REEVALS])
    vr = R.reverse_log(vf)
    vr_cond = R.VisitLog(vr.lin, vr.re, vr.donors, vr.arm_calls, vf.cond_calls)          # 8 conditions left in forward order
    vr_arm = R.VisitLog(vr.lin, vr.re, vr.donors, vf.arm_calls, vr.cond_calls)           # 4 arm calls left in forward order
    vr_don = R.VisitLog(vr.lin, vr.re, vf.donors, vr.arm_calls, vr.cond_calls)           # donor generations left in forward order
    rchk = R.check_reversal(vf, vr, 2)
    brev = rchk.pass && rchk.nre == 0 && rchk.ncond == 8 && !R.check_reversal(vf, vr_cond, 2).pass && !R.check_reversal(vf, vr_arm, 2).pass &&
           !R.check_reversal(vf, vr_don, 2).pass && !R.check_reversal(vf, vf, 2).pass &&
           !R.check_reversal(R.VisitLog(lin_f, Tuple{String,Int}[], collect(0:2), [(SEED, a) for a in R.ARMS], reverse([(SEED, c) for c in R.REEVALS])), vr, 2).pass
    d = "U33 boundaries $(tf(b1)), U5 boundaries $(tf(b2)), attempts restart at 0 $(tf(b3)) $(asked); 400-key hand recompute (other rows unchanged, top-bit gate, rows $(rows)) and gate rate $(round(rate; digits = 4)) $(tf(b4)); 4 arms x 24 forward == reverse $(tf(same)); common random numbers across the 3 mutating arms $(tf(crn)); NOMUT children W=0 $(tf(nomut)); arm-keyed tag differs $(tf(armed)); g=1 pick arm-free $(tf(pick_ok)); deferral (slot $ks): deferred $(rd.deferred), first spore seq $(sp1.seq) at step $(sp1.rec.step) (clean $(rc.spores[1].rec.step)) = mutate(seq 1) $(tf(pdef)); visit-log reversal with empty condition slot logs: clean pass, unreversed conditions / arms / donors, unreversed log, non-canonical forward refused $(tf(brev))"
    say("    " * d)
    (b1 && b2 && b3 && b4 && same && crn && nomut && armed && pick_ok && pdef && brev, d)
end

# synthetic probe statistics: n_j heads, nflip_j, dsum_j for each individual (direction E)
P(n, fl, ds) = (p = R.Probe(); p.n = n; p.nflip = fl; p.dsum = ds; p.nd[1] = n; p.ni[1] = n; p.nflipi[1] = fl; p.dsumi[1] = ds; p)
st(ps; n_ind = max(length(ps), 1)) = R.probe_stat_from(ps, n_ind, 1000 * length(ps))
GOOD = st([P(20, 20, 20) for _ in 1:12])
EXT = R.probe_stat_from(R.Probe[], 0, 0)
SHORT = st([P(10, 10, 10) for _ in 1:12])                           # N_k = 120 < 200, non-extinct

# ---------------------------------------------------------------- NC-S14
nc(14, "exact one-sided Wilcoxon; overall gate: 6 classes, INVALID > HOLD_GEN0_COLLAPSE, E4a/E4b/E4c single misses -> NOCTL_NOT_BEATEN with names; 6 :extinct + 10 valid -> HOLD_NO_SPATIAL_GAIN (not INVALID); non-extinct shortfall 5 -> INVALID") do
    cases = [(collect(1.0:16.0), 1 / 65536), ([1.0, 2, 3, 4, 5], 1 / 32), ([1.0, -1.0], 0.75), ([0.0, 0.0, 3.0], 0.5),
             (zeros(16), 1.0), ([2.0, 2.0, -1.0], 0.25), ([-1.0, -2, -3], 1.0), ([1.0, 1, 1, -1], 5 / 16)]
    ok = all(((d, p),) -> R.wilcoxon_p(d) == p, cases)
    t0 = R.pair_test([fill(1, 11); fill(0, 5)], zeros(Int, 16)); t1 = R.pair_test([fill(-1, 8); fill(1, 8)], zeros(Int, 16))
    t2 = R.pair_test(collect(1:16), zeros(Int, 16)); t3 = R.pair_test([fill(1, 12); fill(-100, 4)], zeros(Int, 16))
    ok &= !t0.pass && !t1.pass && t1.med == 0.0 && t2.pass && !t3.pass && t3.p >= 0.05
    pg_ok = R.probe_gate(fill(GOOD, 16)); pg_ext = R.probe_gate([fill(GOOD, 10); fill(EXT, 6)])
    pg_s5 = R.probe_gate([fill(GOOD, 11); fill(SHORT, 5)]); pg_s4 = R.probe_gate([fill(GOOD, 12); fill(SHORT, 4)])
    pg_fail = R.probe_gate([fill(GOOD, 11); fill(st([P(20, 0, 0) for _ in 1:12]), 5)])
    nind = ["REEVAL_LIVE" => 384, "EVOLVED_OFF" => 380]
    G(; invalid = String[], gen0 = 0, pg = pg_ok, a = true, b = true, c3a = true, c3b = true, c4a = true, c4b = true, c4c = true) =
        R.overall_gate(; invalid = invalid, gen0_empty = gen0, probe_live = pg, e2a = a, e2b = b, e3a = c3a, e3b = c3b, e4a = c4a, e4b = c4b, e4c = c4c, n_ind = nind)
    pn = "; re-evaluated individuals REEVAL_LIVE=384, EVOLVED_OFF=380)"
    g = Dict(
        "pass" => (G(), "PHASE2_SPATIAL_PASS"), "invalid" => (G(; invalid = ["LEDGER"]), "INVALID [LEDGER]"),
        "invalid+collapse" => (G(; invalid = ["DETERMINISM"], gen0 = 16), "INVALID [DETERMINISM]"),
        "shortfall5+collapse" => (G(; pg = pg_s5, gen0 = 4), "INVALID [INSUFFICIENT_PROBE_STEPS]"),
        "shortfall5" => (G(; pg = pg_s5), "INVALID [INSUFFICIENT_PROBE_STEPS]"), "shortfall4" => (G(; pg = pg_s4), "PHASE2_SPATIAL_PASS"),
        "extinct6" => (G(; pg = pg_ext), "HOLD_NO_SPATIAL_GAIN"), "collapse" => (G(; gen0 = 4), "HOLD_GEN0_COLLAPSE"),
        "gen0 3" => (G(; gen0 = 3), "PHASE2_SPATIAL_PASS"), "collapse+fail" => (G(; gen0 = 5, a = false), "HOLD_GEN0_COLLAPSE"),
        "e4a" => (G(; c4a = false), "STAGE_PARTIAL_HOLD [NOCTL_NOT_BEATEN] (failed: E4a" * pn),
        "e4b" => (G(; c4b = false), "STAGE_PARTIAL_HOLD [NOCTL_NOT_BEATEN] (failed: E4b" * pn),
        "e4c" => (G(; c4c = false), "STAGE_PARTIAL_HOLD [NOCTL_NOT_BEATEN] (failed: E4c" * pn),
        "e4abc" => (G(; c4a = false, c4b = false, c4c = false), "STAGE_PARTIAL_HOLD [NOCTL_NOT_BEATEN] (failed: E4a+E4b+E4c" * pn),
        "e3a" => (G(; c3a = false), "STAGE_PARTIAL_HOLD [EVOL_GAP_UNPROVEN] (failed: E3a" * pn),
        "e3b+e4c" => (G(; c3b = false, c4c = false), "STAGE_PARTIAL_HOLD [NOCTL_NOT_BEATEN] (failed: E4c" * pn),
        "e2a" => (G(; a = false), "HOLD_NO_SPATIAL_GAIN"), "e2b" => (G(; b = false), "HOLD_NO_SPATIAL_GAIN"),
        "e2c" => (G(; pg = pg_fail), "HOLD_NO_SPATIAL_GAIN"), "e2a+e3+e4" => (G(; a = false, c3a = false, c4b = false), "HOLD_NO_SPATIAL_GAIN"))
    bad = [k for (k, (got, want)) in g if got != want]
    for k in sort(collect(keys(g))); say(@sprintf("    %-20s -> %s", k, g[k][1])); end
    sep = pg_ext.status === false && pg_ext.n_extinct == 6 && pg_ext.n_short == 0 && pg_s5.status === :INSUFFICIENT && pg_s4.status === true
    jc = R.joint_counts([1.0, 1, 1, -1, 0, 1], [1.0, 1, 1, 1, 1, -1], [true, true, false, true, true, true], [1.0, -1, 1, 1, 1, 1], [1.0, 1, -1, 1, 1, 1])
    d = "Wilcoxon 8 cases + pair tests $(tf(ok)); gate cases $(length(g)), mismatches $(isempty(bad) ? "none" : join(bad, ","))); extinct 6 -> status $(pg_ext.status) (not INVALID), shortfall 5 -> $(pg_s5.status), 4 -> $(pg_s4.status) $(tf(sep)); joint counts $(jc) (expected (2, 1))"
    say("    " * d)
    (ok && isempty(bad) && sep && jc == (2, 1), d)
end

# ---------------------------------------------------------------- NC-S15
nc(15, "external capital ledger, 2 layers: Gen 0 vs bf(RESERVOIR) (GEN0_TOL = 4 eps) catches +2^-30; the independent recomputation catches +2^-44; donor worlds (start and restarts) in the ledger read off the running world, a tampered donor capital and a capital shift injected at the running donor's restarts caught") do
    es = R.LedgerEntry[]
    for sp in r_live.spores[1:3]
        R.germinate!(buf, sp.rec)
        push!(es, R.LedgerEntry("germ $(R.spore_id(sp))", sp.rec.cell_B, nothing, R.germ_expected(sp.rec), R.exact_total(buf.w)))
    end
    SC.reset_world!(buf, env0.dirs[1])
    push!(es, R.LedgerEntry("gen0", nothing, env0.dirs, R.gen0_ledger(env0), R.exact_total(buf.w)))
    clean = R.verify_ledger(es)[1] == 4
    e = es[1]
    t1 = caught(() -> R.verify_ledger([R.LedgerEntry(e.what, (nextfloat(e.cell_B[1]), e.cell_B[2], e.cell_B[3]), nothing, e.expected, e.actual); es[2:end]]),
                "independent recomputation")
    act = bigcopy(e.actual); SC.add_d!(act, 2.0^-40)
    t2 = caught(() -> R.verify_ledger([R.LedgerEntry(e.what, e.cell_B, nothing, e.expected, act); es[2:end]]), "initial world total")
    g = es[4]; gx = bigcopy(g.expected); SC.add_d!(gx, 2.0^-44)
    inside = abs(R.check_gen0_capital(gx, "+2^-44")) < R.GEN0_TOL
    t3 = caught(() -> R.verify_ledger([es[1:3]; R.LedgerEntry(g.what, nothing, g.gen0, gx, bigcopy(gx))]), "independent recomputation")
    w0 = SC.reset_world!(buf, env0.dirs[1]); z0 = R.exact_total(w0)
    d0 = R.check_gen0_capital(z0, "synthetic Gen 0")
    direct = abs(d0) < 4 * eps(SC.RESERVOIR) && R.GEN0_TOL == 4 * eps(SC.RESERVOIR)
    wp = deepcopy(w0); wp.port.reservoir += 2.0^-30; zp = R.exact_total(wp)
    wb = deepcopy(w0); ib = findfirst(!=(0x00), wb.C); wb.B[ib] += 2.0^-30; zb = R.exact_total(wb)
    p1 = caught(() -> R.check_gen0_capital(zp, "port +2^-30"), "differs from RESERVOIR")
    p2 = caught(() -> R.check_gen0_capital(zb, "B +2^-30"), "differs from RESERVOIR")
    p3 = caught(() -> R.verify_ledger([R.LedgerEntry("gen0 port", nothing, env0.dirs, zp, bigcopy(zp))]), "differs from RESERVOIR")
    p4 = caught(() -> R.verify_ledger([R.LedgerEntry("gen0 B", nothing, env0.dirs, zb, bigcopy(zb))]), "differs from RESERVOIR")
    rg = R.live!(buf, env0, gen0(NOMA, R.W_ZERO, :live))
    au = R.WorldAudit(); R.audit_add!(au, "clean", [rg]); aok = isempty(au.ledger_err) && au.ledger_n == 1 && au.n_gen0 == 1
    rgx = R.IndResult((f === :ledger ? (gx, bigcopy(gx)) : getfield(rg, f) for f in fieldnames(R.IndResult))...)
    au2 = R.WorldAudit(); R.audit_add!(au2, "tampered", [rg, rgx]); abad = occursin("independent recomputation", au2.ledger_err)
    # donor worlds (r11): 1 + restarts Gen 0 entries each
    dl = Dict(k => R.run_donor_audited!(SC.SimBuf(), R.genv(k...))[2] for k in keys(DONORS))
    nwant = sum(1 + DONORS[k].restarts for k in keys(DONORS))
    dclean = R.verify_donor_ledger(dl, DONORS)[1] == nwant
    retamp(k, f) = (v = copy(dl[k]); e1 = v[1]; v[1] = f(e1); merge(dl, Dict(k => v)))
    k0 = (SEED, 0)
    dl_l2 = retamp(k0, e1 -> (z = bigcopy(e1.expected); SC.add_d!(z, 2.0^-44); R.LedgerEntry(e1.what, nothing, e1.gen0, z, bigcopy(z))))
    dl_l1 = retamp(k0, e1 -> (z = bigcopy(e1.actual); SC.add_d!(z, 2.0^-30); R.LedgerEntry(e1.what, nothing, e1.gen0, e1.expected, z)))
    dl_drop = merge(dl, Dict(k0 => dl[k0][1:end-1]))
    dtamp = caught(() -> R.verify_donor_ledger(dl_l2, DONORS), "independent recomputation") &&
            caught(() -> R.verify_donor_ledger(dl_l1, DONORS), "differs from RESERVOIR") &&
            caught(() -> R.verify_donor_ledger(dl_drop, DONORS), "restarts")
    # (r13) a capital shift injected into the running donor world right after its restarts' reset_world!. The reservoir after a
    # reset is in [1024, 2048), 1 ulp = 2^-42 = eps(RESERVOIR): +2^-44 rounds away (checked to be a no-op below), so layer 2 is
    # shown with +2^-42, the smallest representable shift, inside GEN0_TOL.
    run_t = Dict(x => R.run_donor_audited!(SC.SimBuf(), R.genv(SEED, 1); tamper_restart = x) for x in (2.0^-30, 2.0^-42, 2.0^-44))
    rt30 = run_t[2.0^-30]; rt44 = run_t[2.0^-42]
    rclean = R.run_donor_audited!(SC.SimBuf(), R.genv(SEED, 1))
    noop44 = eps(SC.RESERVOIR) == 2.0^-42 && R.same_donor(run_t[2.0^-44][1], rclean[1]) && [e.actual for e in run_t[2.0^-44][2]] == [e.actual for e in rclean[2]]
    rst = rt30[1].restarts > 0 && rt44[1].restarts > 0 && length(rt30[2]) == 1 + rt30[1].restarts && length(rt44[2]) == 1 + rt44[1].restarts
    run_l1 = caught(() -> R.check_gen0_capital(rt30[2][2].actual, "donor restart +2^-30"), "differs from RESERVOIR") &&
             caught(() -> R.verify_donor_ledger(Dict((SEED, 1) => rt30[2]), Dict((SEED, 1) => rt30[1])), "differs from RESERVOIR")
    run_in = abs(R.check_gen0_capital(rt44[2][2].actual, "donor restart +2^-42")) < R.GEN0_TOL
    run_l2 = caught(() -> R.verify_donor_ledger(Dict((SEED, 1) => rt44[2]), Dict((SEED, 1) => rt44[1])), "initial world total")
    run_start = R.verify_ledger(rt44[2][1:1])[1] == 1 && R.verify_ledger(rt30[2][1:1])[1] == 1
    drun = rst && run_l1 && run_in && run_l2 && run_start && noop44
    d = @sprintf("layer 1: Gen 0 exact_total - bf(RESERVOIR) = %.3e within GEN0_TOL %.3e %s, port +2^-30 %s, B +2^-30 %s, self-consistent ledger port/B tamper %s/%s; layer 2: clean %s, carrier +1 ulp %s, world total +2^-40 %s, Gen 0 +2^-44 inside GEN0_TOL %s caught by recomputation %s; batch audit clean %s, tampered flagged %s; donors %d worlds / %d entries (restarts %s) clean %s, donor capital +2^-44 (layer 2) / +2^-30 (layer 1) / dropped restart entry caught %s; running donor (seed, 1) restart reservoir +2^-30 (restarts %d) caught by layer 1 %s, +2^-42 = 1 ulp (restarts %d) inside GEN0_TOL %s caught by layer 2 %s, untampered start entries pass %s, +2^-44 rounds away on the reservoir (run and ledger == clean) %s",
                 d0, R.GEN0_TOL, tf(direct), tf(p1), tf(p2), tf(p3), tf(p4), tf(clean), tf(t1), tf(t2), tf(inside), tf(t3), tf(aok), tf(abad),
                 length(dl), nwant, join([DONORS[k].restarts for k in sort(collect(keys(DONORS)))], "/"), tf(dclean), tf(dtamp),
                 rt30[1].restarts, tf(rst && run_l1), rt44[1].restarts, tf(run_in), tf(run_l2), tf(run_start), tf(noop44))
    say("    " * d)
    (clean && t1 && t2 && inside && t3 && direct && p1 && p2 && p3 && p4 && aok && abad && dclean && dtamp && drun, d)
end

# ---------------------------------------------------------------- NC-S16
nc(16, "germination placement tampering (shift, torus wrap) detected") do
    sp = r_live.spores[1]
    w = R.germinate!(buf, sp.rec); clean = R.verify_germination(w, sp.rec)
    wr = SC.make_world(reservoir = SC.RESERVOIR, spontaneous = false)
    for k in 1:3; i = SC.site(12 + sp.rec.cell_rel[k][1], 12 + sp.rec.cell_rel[k][2]); wr.B[i] = sp.rec.cell_B[k]; wr.C[i] = 1; end
    same_mw = SC.world_digest(wr) == SC.world_digest(w)
    t1 = caught(() -> R.verify_germination(R.germinate!(buf, sp.rec; tamper = :shift), sp.rec), "GERM")
    rw = SC.SporeRec(0, (1, 2, 3), ((0, 0), (1, 0), (2, 0)), (0.5, 0.5, 0.5), 6, 6 * R.P_EDGE)
    cw = R.verify_germination(R.germinate!(buf, rw; anchor = (23, 5)), rw; anchor = (23, 5))
    t2 = caught(() -> R.verify_germination(R.germinate!(buf, rw; anchor = (23, 5), tamper = :nowrap), rw; anchor = (23, 5)), "GERM")
    t3 = caught(() -> R.live!(buf, R.genv(SEED, 1), R.Ind(SEED, 1, 1, LIVE, true, sp.W, 6, :live, nothing, sp, :none); tamper = :shift), "GERM")
    # live! germinates at the centre anchor (12, 12), where a missing wrap places the cells on the same sites (a no-op there); the
    # wrap is therefore tested at the edge anchor (23, 5) above
    t4 = SC.world_digest(R.germinate!(buf, sp.rec; tamper = :nowrap)) == SC.world_digest(R.germinate!(buf, sp.rec))
    d = "clean $(tf(clean)) (== make_world + placement $(tf(same_mw))); shift by 1 $(tf(t1)); across the torus edge clean $(tf(cw)), no wrap $(tf(t2)); inside live! shift $(tf(t3)); no-wrap is a no-op at the centre anchor (12, 12) $(tf(t4))"
    say("    " * d)
    (clean && same_mw && t1 && cw && t2 && t3 && t4, d)
end

# ---------------------------------------------------------------- NC-S17
nc(17, "run_reeval entry on all 8 conditions: whole other-arm snapshot, extra tail entry, tail entry dropped, empty replacement, slot != k (and a foreign / altered spore) refused; legitimate expected_len == 0 accepted; shared env / weights / costs verified") do
    n = length(SNAPS[LIVE])
    fix = n == R.N_REEVAL && all(a -> BOOK[(SEED, a)].expected_len == R.N_REEVAL && BOOK[(SEED, a)].bank_len == length(bank3), R.ARMS)
    tasks = [Threads.@spawn R.run_reeval(SEED, c, SNAPS[R.expected_arm_src(c)], BOOK, 1, DONORS) for c in R.REEVALS]
    rs = fetch.(tasks)
    rclean = all(k -> R.verify_snapshot_use(SNAPS[R.expected_arm_src(R.REEVALS[k])], rs[k].used) && length(rs[k].inds) == n, 1:8)
    shared = R.verify_shared_env(rs, SEED, 1, DONORS)
    shared_bad = caught(() -> R.verify_shared_env(rs, SEED, 1, Dict((SEED, 1) => donor0)), "SHARED-ENV")
    other_arm(c) = R.expected_arm_src(c) == LIVE ? OFFA : LIVE
    per = Dict{String,NTuple{7,Bool}}()
    for c in R.REEVALS
        sn = SNAPS[R.expected_arm_src(c)]; own = BANKS[R.expected_arm_src(c)]
        ids = Set(R.spore_id(e.sp) for e in sn)
        outs = [sp for sp in own if !(R.spore_id(sp) in ids)]
        rr(s) = R.run_reeval(SEED, c, s, BOOK, 1, DONORS)
        a1 = caught(() -> rr(SNAPS[other_arm(c)]), "REEVAL-SRC")                                   # whole other-arm snapshot
        a2 = caught(() -> rr([sn; R.SnapEntry(n + 1, outs[1])]), "expected $n")                     # one extra tail entry
        a3 = caught(() -> rr(sn[1:end-1]), "expected $n")                                           # tail entry dropped
        a4 = caught(() -> rr(R.SnapEntry[]), "got 0 entries, expected $n")                          # empty replacement
        sl = copy(sn); sl[3] = R.SnapEntry(4, sl[3].sp); a5 = caught(() -> rr(sl), "has slot 4")    # slot != k
        fo = copy(sn); fo[end] = R.SnapEntry(n, outs[1]); a6 = caught(() -> rr(fo), "not the fixed snapshot spore")
        al = copy(sn); al[1] = R.SnapEntry(1, respore(sn[1].sp; W = setw(sn[1].sp.W, (1, 1, 7))))
        a7 = caught(() -> rr(al), "not the fixed snapshot spore")                                   # altered child weights
        per[c] = (a1, a2, a3, a4, a5, a6, a7)
    end
    tam = length(per) == 8 && all(v -> all(v), values(per))
    for c in R.REEVALS; say("    $c: other-arm / extra tail / tail dropped / empty / slot != k / foreign / altered W refused $(per[c])"); end
    _, snaps0, book0 = snap_fixture(Dict(a => R.Spore[] for a in R.ARMS))
    ex0 = all(a -> book0[(SEED, a)].expected_len == 0 && isempty(snaps0[a]), R.ARMS)
    acc0 = all(c -> (r = R.run_reeval(SEED, c, R.SnapEntry[], book0, 1, DONORS); r.score == 0 && isempty(r.inds) && R.probe_class(r.probe) === :extinct), R.REEVALS)
    rej0 = all(c -> caught(() -> R.run_reeval(SEED, c, SNAPS[R.expected_arm_src(c)], book0, 1, DONORS), "got $n entries, expected 0"), R.REEVALS)
    nobook = caught(() -> R.run_reeval(SEED, "REEVAL_LIVE", SNAPS[LIVE], Dict{Tuple{Int,String},R.SnapExpect}(), 1, DONORS), "no snapshot")
    wrongg = caught(() -> R.run_reeval(SEED, "REEVAL_ZERO_C6", SNAPS[LIVE], BOOK, 2, DONORS), "REEVAL-SNAP")
    again = caught(() -> R.make_snapshot(SEED, LIVE, BANKS[LIVE], 1, REG1), "REG-DOUBLE")
    srcmap = all(c -> R.expected_arm_src(c) == R.REEVAL_DEF[c][1], R.REEVALS)
    wz = all(k -> (Wo = R.REEVAL_DEF[R.REEVALS[k]][3]; all(i -> rs[k].inds[i].W === (Wo === nothing ? rs[k].used[i].W : R.W_ZERO), eachindex(rs[k].inds))), 1:8)
    d = "fixture bank_0 $(length(bank3)) spores, snapshots of $n $(tf(fix)); clean 8 conditions $(tf(rclean)); shared env $(tf(shared)), other donor detected $(tf(shared_bad)); 8 conditions x (other arm, extra tail, tail dropped, empty, slot != k, foreign, altered W) refused $(tf(tam)); expected_len 0 fixed $(tf(ex0)), empty accepted as :extinct $(tf(acc0)), non-empty refused $(tf(rej0)); no snapshot $(tf(nobook)), wrong g $(tf(wrongg)), second pick $(tf(again)), source table $(tf(srcmap)), W override (ZERO_C6 / NOCTL_C4 = W_ZERO) $(tf(wz))"
    say("    " * d)
    (fix && rclean && shared && shared_bad && tam && ex0 && acc0 && rej0 && nobook && wrongg && again && srcmap && wz, d)
end

# ---------------------------------------------------------------- NC-S18
nc(18, "E2c exact boundaries: non-extinct shortfall 5 (INVALID) vs 4, :extinct, N_k 199 vs 200; n_contrib_ind 11 vs 12; 5*dsum == n PASS / n-1 FAIL, 4*nflip == n PASS / n-1 FAIL; both split directions fail; saturated steps kept in the denominator, s_intero fixed, a cross-direction weight flip with delta < 1/5 fails") do
    # (1)
    g5 = R.probe_gate([fill(GOOD, 11); fill(SHORT, 5)]); g4 = R.probe_gate([fill(GOOD, 12); fill(SHORT, 4)])
    gx = R.probe_gate([fill(GOOD, 12); fill(EXT, 4)]); gx6 = R.probe_gate([fill(GOOD, 10); fill(EXT, 6)])
    s199 = st([[P(17, 17, 17) for _ in 1:11]; P(12, 12, 12)]); s200 = st([[P(17, 17, 17) for _ in 1:11]; P(13, 13, 13)])
    zero = R.probe_stat_from([R.Probe() for _ in 1:24], 24, 24000)
    b1 = g5.status === :INSUFFICIENT && g5.n_short == 5 && g4.status === true && g4.n_short == 4 && gx.status === true && gx.n_extinct == 4 &&
         gx6.status === false && gx6.n_extinct == 6 && R.probe_class(EXT) === :extinct && !R.lineage_probe_pass(EXT) &&
         s199.n == 199 && R.probe_class(s199) === :nonextinct_shortfall && !R.lineage_probe_pass(s199) &&
         s200.n == 200 && R.probe_class(s200) === :valid && R.lineage_probe_pass(s200) &&
         zero.q === nothing && occursin("NA [zero_unique_steps]", R.fmt_probe(zero)) && R.probe_class(zero) === :nonextinct_shortfall &&
         R.probe_cause(zero) === :vision_nonunique && R.probe_cause(R.probe_stat_from([R.Probe()], 1, 150)) === :survival_steps
    # (2)
    c11 = st([[P(20, 20, 20) for _ in 1:11]; [R.Probe() for _ in 1:13]]); c12 = st([[P(20, 20, 20) for _ in 1:12]; [R.Probe() for _ in 1:12]])
    b2 = c11.n_contrib == 11 && c11.n >= 200 && !R.lineage_probe_pass(c11) && c12.n_contrib == 12 && c12.n_ind == 24 && R.lineage_probe_pass(c12)
    # (3) exact equalities, both pooled and individual means
    dpass = st([P(20, 20, 4) for _ in 1:12]); dfail = st([P(21, 21, 4) for _ in 1:12])          # 5*4 == 20 / 5*4 == 21 - 1
    fpass = st([P(20, 5, 4) for _ in 1:12]); ffail = st([P(21, 5, 5) for _ in 1:12])            # 4*5 == 20 / 4*5 == 21 - 1
    b3 = dpass.q[2] == 1 // 5 && dpass.q[4] == 1 // 5 && R.lineage_probe_pass(dpass) && dfail.q[2] == 4 // 21 && dfail.q[4] == 4 // 21 &&
         dfail.q[1] == 1 && !R.lineage_probe_pass(dfail) && fpass.q[1] == 1 // 4 && fpass.q[3] == 1 // 4 && R.lineage_probe_pass(fpass) &&
         ffail.q[1] == 5 // 21 && ffail.q[3] == 5 // 21 && ffail.q[2] >= 1 // 5 && !R.lineage_probe_pass(ffail) && dpass.q isa NTuple{4,Rational{BigInt}}
    # (4) both split directions
    sp3 = st([P(189, 189, 189); [P(1, 0, 0) for _ in 1:11]]); sp4 = st([P(189, 0, 0); [P(1, 1, 1) for _ in 1:11]])
    b4 = sp3.q[1] >= 1 // 4 && sp3.q[2] >= 1 // 5 && sp3.q[3] < 1 // 4 && !R.lineage_probe_pass(sp3) &&
         sp4.q[3] >= 1 // 4 && sp4.q[4] >= 1 // 5 && sp4.q[1] < 1 // 4 && !R.lineage_probe_pass(sp4)
    # (5) through the real probe_step on synthetic heads (12 individuals x 20 one-hot heads, s_intero alternating)
    heads = [(ntuple(k -> Int(k == 1 + (t % 4)), 4)..., t % 2) for t in 0:19]
    run_probe(W) = st([(p = R.Probe(); for inp in heads; q = R.probe_step(W, inp); q === nothing || R.probe_add!(p, q[1], inp[5], q[2], q[3]); end; p) for _ in 1:12])
    Wsat = setw(R.W_ZERO, ((d, d, 1024) for d in 1:4)..., ((d, 6, 1024) for d in 1:4)...)      # z = 2048 -> 1024: saturated, no flip
    ssat = run_probe(Wsat)
    Wint = setw(R.W_ZERO, ((d, 5, 1024) for d in 1:4)..., ((d, 6, -512) for d in 1:4)...)      # s_intero only
    sint = run_probe(Wint)
    fixed = all(inp -> (inp[1] + inp[2] + inp[3] + inp[4] != 1) || (d = findfirst(k -> inp[k] == 1, 1:4); fi = R.flip_input(inp, d);
                                                                    fi[d] == 0 && fi[5] == inp[5] && all(k -> k == d || fi[k] == inp[k], 1:4)), all_inputs())
    Wx = setw(R.W_ZERO, ((o, 1 + (o % 4), 1) for o in 1:4)..., ((o, 6, -1) for o in 1:4)...)    # ctl_o follows the next direction's bit
    sx = run_probe(Wx)
    b5 = ssat.n == 240 && ssat.q[1] == 0 && !R.lineage_probe_pass(ssat) && sint.n == 240 && sint.q[1] == 0 && sint.ni == (120, 120) && fixed &&
         sx.q[1] == 1 && sx.q[3] == 1 && sx.q[2] == 0 && sx.q[4] == 0 && sx.q[2] < 1 // 5 && !R.lineage_probe_pass(sx)
    d = "(1) shortfall 5 -> $(g5.status), 4 -> $(g4.status), extinct 4 -> $(gx.status), extinct 6 -> $(gx6.status) (not INVALID), N_k 199 -> $(R.probe_class(s199)) / 200 -> pass $(R.lineage_probe_pass(s200)), zero -> NA $(tf(b1)); (2) contrib 11 -> $(R.lineage_probe_pass(c11)), 12 -> $(R.lineage_probe_pass(c12)) $(tf(b2)); (3) delta 1/5 -> $(R.lineage_probe_pass(dpass)), 4/21 -> $(R.lineage_probe_pass(dfail)), flip 1/4 -> $(R.lineage_probe_pass(fpass)), 5/21 -> $(R.lineage_probe_pass(ffail)) $(tf(b3)); (4) pooled-only -> $(R.lineage_probe_pass(sp3)), ind-only -> $(R.lineage_probe_pass(sp4)) $(tf(b4)); (5) saturated n $(ssat.n) flip $(ssat.q[1]), intero-only flip $(sint.q[1]) (intero 0/1 $(sint.ni)), flip_input keeps s_intero $(tf(fixed)), cross weights flip $(sx.q[1]) delta $(sx.q[2]) -> $(R.lineage_probe_pass(sx)) $(tf(b5))"
    say("    " * d)
    (b1 && b2 && b3 && b4 && b5, d)
end

# ---------------------------------------------------------------- record
npass = count(x -> x[2], RESULTS)
allp = npass == 18 && length(RESULTS) == 18 && sort([x[1] for x in RESULTS]) == collect(1:18)
lines = ["NC-S$k\t$(ok ? "PASS" : "FAIL")\t$s" for (k, ok, s) in RESULTS]
push!(lines, allp ? "ALL_18_NC_PASS" : "NC_FAIL")
mkpath(R.OUT)
write(R.NC_OUT, join(lines, "\n") * "\n")
say("passed $npass/$(length(RESULTS)); " * R.script_sha_line(R.script_shas()))
say(allp ? "ALL_18_NC_PASS" : "NC_FAIL")
allp && (R.check_nc_record(read(R.NC_OUT, String), R.script_shas()) || error("the record fails its own check"))
exit(allp ? 0 : 1)
