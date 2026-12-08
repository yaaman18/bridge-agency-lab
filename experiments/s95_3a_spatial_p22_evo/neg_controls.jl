# S95-3a negative controls NC-S1..NC-S18 and NC-P22-1..NC-P22-4 (spec §5.1): every tampered input must be refused / detected,
# every clean twin must pass. Uses only the synthetic seed 959988 (and the data-only owner label 0 in the registry fixtures).
# Writes out/neg_controls.out in the fixed form: exactly 23 non-empty lines, NC-<id>\tPASS\t<summary> for the 22 ids (each once)
# and ALL_22_NC_PASS as line 23 (a failing NC is written as NC-<id>\tFAIL\t... and the last line NC_FAIL, which GS-0 refuses);
# the NC-S11 summary carries the script_sha256 line (run=, nc=, core=) that GS-0 checks. Details go to stdout.
# Temporary files (contract TOML tampers, lock races) live in mktempdir() directories that are removed at once.
#
#   julia --project=. experiments/s95_3a_spatial_p22_evo/neg_controls.jl

include(joinpath(@__DIR__, "s95_3a_run.jl"))
using .S953aRun
using SHA
using Printf
using TOML
const R = S953aRun
const SC = R.SC
const C3 = R.C3
const A3 = R.A3
const S2 = R.S2
const PB = A3.PB

R.MODE[] = :nc
const SEED = R.SMOKE_SEED
const OTHER = 0                          # a data-only owner seed label (never run)
say(x) = (println(x); flush(stdout))
const RESULTS = Tuple{String,Bool,String}[]
clean1(s) = replace(s, r"[\t\r\n]+" => " ")
function nc(f, id::String, what::String)
    t0 = time()
    ok, detail = try
        f()
    catch e
        say("  NC-$id exception: " * first(sprint(showerror, e), 400)); (false, "exception: " * first(sprint(showerror, e), 200))
    end
    ok = ok === true
    push!(RESULTS, (id, ok, clean1(what * " | " * detail)))
    say(@sprintf("NC-%-6s %s (%.1f s) : %s", id, ok ? "PASS" : "FAIL", time() - t0, what))
end
# true iff f() throws an error whose message contains pat (a String or a Regex)
function caught(f, pat)
    try
        f(); return false
    catch e
        msg = sprint(showerror, e)
        occursin(pat, msg) || say("    (caught, but message \"$(first(msg, 160))\" lacks \"$pat\")")
        return occursin(pat, msg)
    end
end
tf(b) = b ? "ok" : "NO"

const LIVE = "P22_LIVE_MUT"; const OFFA = "P22_OFF_MUT"; const YOKA = "P22_YOKED_MUT"; const NOMA = "P22_LIVE_NOMUT"
const W_REF = R.W_REF_TRACK_P22
const W0 = R.W_ZERO
env0 = R.genv(SEED, 0)
env1 = R.genv(SEED, 1)
buf = C3.P22Buf()
gen0(arm, W, vis; slot = 1, yk = nothing, probe = :none, is_mut = R.ARM_DEF[arm][2], n_cost = R.cost_of(arm)) =
    R.mkind(SEED, 0, slot, arm, is_mut, W, n_cost, vis, yk, nothing, probe)
setw(W, triples...) = (v = collect(W); for (o, j, x) in triples; v[R.lin_idx(o, j)] = Int16(x); end; Tuple(v)::R.Lin30)
all_inputs() = [Tuple((k >> (b - 1)) & 1 for b in 1:5)::NTuple{5,Int} for k in 0:31]
dstep(s, w, inp, out, sp) = SHA.digest!(SC.digest_step!(SHA.SHA256_CTX(), s, w, inp, out, sp))
function dstep_mv(s, w, inp, out, sp, mv)
    ctx = SHA.SHA256_CTX(); SC.digest_step!(ctx, s, w, inp, out, sp); R.digest_move!(ctx, mv); return SHA.digest!(ctx)
end
obs_live(v) = (s, w, inp, out, sp, mv) -> push!(v, dstep_mv(s, w, inp, out, sp, mv))           # this script's live!
obs_core(v) = (s, w, inp, out, sp, mv, ps) -> push!(v, dstep_mv(s, w, inp, out, sp, mv))       # the frozen P22 engines
obs_p21(v) = (s, w, inp, out, sp) -> push!(v, dstep(s, w, inp, out, sp))                       # the frozen S95-0 engine
obs_live_nomv(v) = (s, w, inp, out, sp, mv) -> push!(v, dstep(s, w, inp, out, sp))
obs_core_nomv(v) = (s, w, inp, out, sp, mv, ps) -> push!(v, dstep(s, w, inp, out, sp))

say("== S95-3a negative controls (synthetic seed $SEED), threads = $(Threads.nthreads()), julia $VERSION")
say("phenomenal_claim = not_certified")

# vision donors of the synthetic seed (g = 0, 1), read off the running worlds
DONORS = Dict((SEED, g) => R.run_donor_audited!(C3.P22Buf(), SEED, g, W_REF, "VISION_DONOR", 0) for g in 0:1)

# ---------------------------------------------------------------- NC-S1
nc("S1", "s95_3a_core.jl / s95_3_core.jl inherited unchanged: live! == frozen run_p22_episode! == frozen run_p22_deepcopy_ref per step (W_ZERO, W_REF_TRACK_P22, c=6; World, inputs, outputs, spores, move records); 1-bit tamper found; W_ZERO (c=4) == CIRCUIT_NOCTL (c=4) on 32 inputs and on the whole P2-2 trajectory; audited donors == frozen builders") do
    shas = R.sha_file(R.CORE_FILE) == R.SHA_S95_3A_CORE && R.sha_file(R.CORE3_FILE) == R.SHA_S95_3_CORE
    ok = shas; det = String[]
    for (name, W) in (("W_ZERO", W0), ("W_REF_TRACK_P22", W_REF))
        dref = Vector{UInt8}[]; dcore = Vector{UInt8}[]; din = Vector{UInt8}[]; dt = Vector{UInt8}[]
        C3.run_p22_deepcopy_ref(env0, name, W, 6, :live, :off; obs = obs_core(dref))
        C3.run_p22_episode!(C3.P22Buf(), env0, name, W, 6, :live, :off; obs = obs_core(dcore))
        R.live!(buf, env0, gen0(NOMA, W, :live); obs = obs_live(din))
        R.live!(buf, env0, gen0(NOMA, W, :live); tamper = :flip_bit, obs = obs_live(dt))
        clean = dref == dcore && dref == din && length(din) > 100
        k = findfirst(j -> j > length(dt) || dt[j] != dref[j], 1:length(dref))
        say(@sprintf("    %-15s c=6 clean bit-identical (3 engines) %s (%d steps); flipped bit at step 100 found at step %s", name, clean, length(din),
                     k === nothing ? "none" : string(k - 1)))
        push!(det, "$name c6 $(length(din)) steps identical $(tf(clean)), tamper at $(k === nothing ? "none" : k - 1)")
        ok &= clean && k == 101
    end
    xb = zeros(Int, 14)
    eq32 = all(R.eval_lin30(W0, x) == SC.eval_circuit!(xb, SC.CIRCUIT_NOCTL, x) for x in all_inputs()) &&
           all(R.ctl_to_vel(R.eval_lin30(W0, x)) == (0, 0) for x in all_inputs())
    dn = Vector{UInt8}[]; dw = Vector{UInt8}[]; dwc = Vector{UInt8}[]; dwr = Vector{UInt8}[]
    rn = SC.run_episode!(C3.P22Buf(), env0, SC.Arm("NOCTL", SC.CIRCUIT_NOCTL, :live); obs = obs_p21(dn))
    rw = R.live!(buf, env0, R.mkind(SEED, 0, 1, "REEVAL_NOCTL_C4", false, W0, 4, :live, nothing, nothing, :none); obs = obs_live_nomv(dw))
    rc = C3.run_p22_episode!(C3.P22Buf(), env0, "W_ZERO_C4", W0, 4, :live, :off; obs = obs_core_nomv(dwc))
    C3.run_p22_deepcopy_ref(env0, "W_ZERO_C4", W0, 4, :live, :off; obs = obs_core_nomv(dwr))
    traj = dn == dw && dwc == dw && dwr == dw && length(dw) > 100 && rn.final_digest == rw.final_digest == rc.pr.ep.final_digest &&
           length(rn.spores) == rw.n_spores && rw.ms.moves == 0
    # all 1,000 heads: both frozen engines in restart (donor) mode on the same P22 world
    dn1 = Vector{UInt8}[]; dc1 = Vector{UInt8}[]
    rn1 = SC.run_episode!(C3.P22Buf(), env0, SC.Arm("NOCTL", SC.CIRCUIT_NOCTL, :live); donor = true, obs = obs_p21(dn1))
    rc1 = C3.run_p22_episode!(C3.P22Buf(), env0, "W_ZERO_C4", W0, 4, :live, :off; donor = true, obs = obs_core_nomv(dc1))
    traj &= length(dn1) == 1000 && dn1 == dc1 && rn1.final_digest == rc1.pr.ep.final_digest && rn1.restarts == rc1.restarts > 0
    say("    W_ZERO == CIRCUIT_NOCTL on all 32 inputs (and vel (0,0)) $eq32; W_ZERO c=4 per-step digests == CIRCUIT_NOCTL c=4 on the P22 world (frozen S95-0 engine on a P22Buf) == frozen P22 in-place / deepcopy == live! over the whole life ($(length(dw)) steps, $(rw.n_spores) spores), and frozen P22 == CIRCUIT_NOCTL over all $(length(dn1)) heads with restarts ($(rn1.restarts)) $traj; core sha256 unchanged $shas")
    dv = all(g -> R.same_as_frozen(DONORS[(SEED, g)], R.build_vision_donor_p22(SEED, g; buf = C3.P22Buf())), 0:1) &&
         R.same_as_frozen(DONORS[(SEED, 0)], R.build_vision_donor_p22(SEED, 0))
    mz = R.run_donor_audited!(C3.P22Buf(), SEED, 0, W0, "SELF_MOVE_DONOR", 1)
    dm = R.same_as_frozen(mz, R.build_self_move_donor_p22(SEED, 0, W0; buf = C3.P22Buf())) &&
         R.same_as_frozen(mz, R.build_self_move_donor_p22(SEED, 0, W0)) && mz.restarts > 0 && length(mz.ledgers) == 1 + mz.restarts
    say("    run_donor_audited! == frozen build_vision_donor_p22 (g 0, 1 in-place; g 0 deepcopy) $dv; self-move donor W_ZERO (restarts $(mz.restarts)) == frozen build_self_move_donor_p22 in-place and deepcopy, 1 + restarts ledger entries $dm")
    (ok && eq32 && traj && dv && dm, join(det, "; ") * "; W_ZERO==CIRCUIT_NOCTL 32 inputs $(tf(eq32)), c4 trajectory $(length(dw)) steps $(tf(traj)); audited vision donors == frozen $(tf(dv)), self-move donor with $(mz.restarts) restarts == frozen $(tf(dm)); core shas $(tf(shas))")
end

# ---------------------------------------------------------------- NC-S2
fx = Dict{Int,Any}()
R.live!(buf, env0, gen0(NOMA, W0, :live); on_settle = (a...) -> (haskey(fx, 6) || (fx[6] = a)))
R.live!(buf, env0, R.mkind(SEED, 0, 1, "REEVAL_NOCTL_C4", false, W0, 4, :live, nothing, nothing, :none);
        on_settle = (a...) -> (haskey(fx, 4) || (fx[4] = a)))
nc("S2", "2400-bit spore settlement tamper (port +2^-40, carrier cell_B, non-lex-min triple) refused by the frozen SC.verify_settlement at n_cost 6 and 4 (P2-2 world)") do
    ok = true; det = String[]
    for c in (6, 4)
        preA, preB, preC, pp, w, rec, nc_ = fx[c]
        nc_ == c || error("fixture cost")
        clean = SC.verify_settlement(preA, preB, preC, pp, w, rec, c) === :ok && w.p.EROSION === 0.02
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
r_live = R.live!(buf, env0, gen0(LIVE, W0, :live))
length(r_live.spores) >= 8 || error("fixture: Gen 0 individual has < 8 spores")
const bigcopy = R.bigcopy
bank3 = sort(vcat(r_live.spores, [R.live!(buf, env0, gen0(LIVE, W0, :live; slot = k)).spores for k in 2:3]...); by = R.spore_id)
respore(sp; seed = sp.seed, arm = sp.arm, gen = sp.gen, seq = sp.seq, slot = sp.slot, W = sp.W) =
    R.Spore(seed, arm, gen, slot, seq, sp.rec, W, sp.mutated, sp.row, sp.n_cost)

# ---------------------------------------------------------------- NC-S3
nc("S3", "SporeRegistry refuses double germination, unregistered, other arm (12 ordered pairs of the 4 arms), same generation, same arm other seed, retired generation") do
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
    c7 = caught(() -> R.consume!(reg, respore(sps[6]; W = W_REF), SEED, LIVE, 0), "REG-CONTENT")
    R.retire!(reg, SEED, LIVE, 0)
    c8 = caught(() -> R.consume!(reg, sps[1], SEED, LIVE, 0), "REG-DOUBLE")
    c9 = caught(() -> R.consume!(reg, sps[7], SEED, LIVE, 0), "REG-UNREGISTERED")
    c10 = caught(() -> R.register!(reg, respore(sps[8]; seq = 5000)), "REG-RETIRED")
    d = "clean $(tf(clean)); double $(tf(c1)), unregistered $(tf(c2)), other arm x12 $(tf(c3)), same generation $(tf(c4)), other seed $(tf(c5)), re-register $(tf(c6)), altered W $(tf(c7)); retired: double $(tf(c8)), unconsumed $(tf(c9)), new spore $(tf(c10))"
    say("    " * d)
    (clean && c1 && c2 && c3 && c4 && c5 && c6 && c7 && c8 && c9 && c10, d)
end

# ---------------------------------------------------------------- NC-S4
nc("S4", "CONT_LIN30 boundaries: length 29/31, non-Lin30 types, |W| = 1025 refused (also inside live! on all 4 arms); +1024 / -1024 clamp under mutate_lin30_3a; z = -1, 0, +1 on all 5 outputs (ctl_1..4 = 0,1,1; ctl_5 = 0,0,1)") do
    r = true
    r &= caught(() -> S2.validate_lin30_any(Tuple(zeros(Int16, 29))), "LIN30") && caught(() -> S2.validate_lin30_any(Tuple(zeros(Int16, 31))), "LIN30")
    r &= caught(() -> S2.validate_lin30_any(zeros(Int16, 30)), "LIN30") && caught(() -> S2.validate_lin30_any(Tuple(zeros(Int32, 30))), "LIN30")
    r &= caught(() -> R.mkind(SEED, 0, 1, NOMA, false, Tuple(zeros(Int16, 29)), 6, :live, nothing, nothing, :none), "")   # the Ind field is a Lin30
    rng = true
    for bad in (1025, -1025), k in (1, 15, 30)
        Wb = setw(W0, (div(k - 1, 6) + 1, mod(k - 1, 6) + 1, bad))
        rng &= caught(() -> S2.validate_lin30(Wb), "LIN30") && caught(() -> R.mutate_lin30_3a(Wb, SEED, 0, 1, 1; force = true), "LIN30")
    end
    Wbad = setw(W0, (3, 4, 1025))
    arms4 = all(a -> (vm = R.ARM_DEF[a][1]; yk = vm === :yoked ? R.yoked_of(DONORS, SEED, 0, 1) : nothing;
                      caught(() -> R.live!(buf, env0, gen0(a, Wbad, vm; yk = yk)), "LIN30")), R.ARMS)
    wmax = ntuple(_ -> Int16(1024), 30); wmin = ntuple(_ -> Int16(-1024), 30)
    cl = true; npos_hi = 0; nneg_lo = 0
    for slot in 1:40
        for (P, hi) in ((wmax, true), (wmin, false))
            ch, mut, o = R.mutate_lin30_3a(P, SEED, 0, slot, 1; force = true)
            cl &= mut && S2.validate_lin30(ch)
            for j in 1:6
                d = sum(S2.draw_u33_from(att -> SC.derive_u32("S95-3a:mut_val", SEED, 0, slot, 1, o, j, m, att))[1] for m in 1:4)
                want = clamp((hi ? 1024 : -1024) + d, -1024, 1024)
                cl &= Int(ch[R.lin_idx(o, j)]) == want
                hi ? (d > 0 && (npos_hi += 1)) : (d < 0 && (nneg_lo += 1))
            end
        end
    end
    cl &= S2.apply_delta(Int16(1024), 5) == 1024 && S2.apply_delta(Int16(-1024), -5) == -1024 && S2.apply_delta(Int16(1000), 64) == 1024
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
    d = "malformed refused $(tf(r)), |W|=1025 refused (validate and mutate) $(tf(rng)), live! on 4 arms refused $(tf(arms4)); clamp at +1024 (positive deltas $npos_hi) / -1024 (negative deltas $nneg_lo) exact $(tf(cl)); z=-1/0/+1 x 5 outputs $(tf(zok))"
    say("    " * d)
    (r && rng && arms4 && cl && zok, d)
end

# ---------------------------------------------------------------- NC-S5 / NC-S6
const W_REF_I = setw(W_REF, (1, 5, 200))          # a second weight vector: s_intero drives ctl_E as well
nc("S5", "OFF block probe NC: T_unique from the pre-block own vision, n_probe_nc > 0 and difference 0; leaky block, n = 0 and difference >= 1 -> INVALID") do
    tot_n = 0; tot_d = 0; leak_d = 0
    for W in (W_REF, W_REF_I), slot in 1:3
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
nc("S6", "NC_PROBE_CONST_W_ZERO on Gen 0 P22_LIVE_NOMUT trajectories: n > 0, flip 0, delta 0; vision weights smuggled in (flip and delta != 0), empty sample, flip != 0 alone, delta != 0 alone -> INVALID") do
    tot_n = 0; tot_f = 0; tot_dz = 0; tam_f = 0; tam_dz = 0
    for slot in 1:3
        r = R.live!(buf, env0, gen0(NOMA, W0, :live; slot = slot, probe = :const_zero))
        tot_n += r.probe.n; tot_f += r.probe.nflip; tot_dz += r.probe.ndnz + abs(r.probe.dsum)
        rt = R.live!(buf, env0, gen0(NOMA, W_REF, :live; slot = slot, probe = :const_zero))
        tam_f += rt.probe.nflip; tam_dz += rt.probe.ndnz + abs(rt.probe.dsum)
    end
    v(n, f, dz) = R.probe_runtime_ncs(; n_seeds = 1, n_extinct = 0, live_n = 10, live_diff = 0, gen0_live_n = 10, gen0_live_diff = 0,
                                      cz_n = n, cz_flip = f, cz_delta = dz)
    vc = v(tot_n, tot_f, tot_dz); vt = v(tot_n, tam_f, tam_dz); v0 = v(0, 0, 0); vf = v(tot_n, 1, 0); vd = v(tot_n, 0, 1)
    d = "W=0: n_const_zero $tot_n flip $tot_f delta $tot_dz -> $(vc.const_zero ? "PASS" : "INVALID"); W_REF smuggled flip $tam_f delta $tam_dz -> $(vt.invalid); n=0 -> $(v0.invalid); flip 1 -> $(vf.invalid); delta 1 -> $(vd.invalid)"
    say("    " * d)
    (vc.const_zero && isempty(vc.invalid) && tot_n > 0 && tam_f > 0 && tam_dz > 0 && all(x -> x.invalid == ["PROBE_NC_CONST_W_ZERO"], (vt, v0, vf, vd)), d)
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
MDONORS = Dict((SEED, e.slot) => R.run_donor_audited!(C3.P22Buf(), SEED, 1, e.sp.W, "SELF_MOVE_DONOR", e.slot) for e in SNAPS[LIVE])
reeval(c; snaps = SNAPS, book = BOOK, donors = DONORS, md = MDONORS, kw...) =
    R.run_reeval(SEED, c, snaps[R.expected_arm_src(c)], book, 1, donors, md; kw...)
reeval_viol(c, tamper) = sum(x.input_viol for x in reeval(c; tamper = tamper).inds)

# ---------------------------------------------------------------- NC-S7 / NC-S8
nc("S7", "OFF own-vision leak detected by the input audit (P22_OFF_MUT / REEVAL_OFF / EVOLVED_OFF)") do
    rc = R.live!(buf, env0, gen0(OFFA, W_REF, :off))
    rl = R.live!(buf, env0, gen0(OFFA, W_REF, :off); tamper = :off_leak)
    lin = rc.input_viol == 0 && rl.input_viol > 0
    re = Dict(c => (reeval_viol(c, :none), reeval_viol(c, :off_leak)) for c in ("REEVAL_OFF", "EVOLVED_OFF"))
    reok = all(v -> v[1] == 0 && v[2] > 0, values(re))
    d = "P22_OFF_MUT clean/leak $(rc.input_viol)/$(rl.input_viol); REEVAL_OFF $(re["REEVAL_OFF"]); EVOLVED_OFF $(re["EVOLVED_OFF"])"
    say("    " * d)
    (lin && reok, d)
end
nc("S8", "YOKED-2D own-vision leak and s_intero replacement detected (P22_YOKED_MUT / REEVAL_YOKED_2D / EVOLVED_YOKED)") do
    yk = R.yoked_of(DONORS, SEED, 0, 1)
    rc = R.live!(buf, env0, gen0(YOKA, W_REF, :yoked; yk = yk))
    rl = R.live!(buf, env0, gen0(YOKA, W_REF, :yoked; yk = yk); tamper = :yoked_leak)
    ri = R.live!(buf, env0, gen0(YOKA, W_REF, :yoked; yk = yk); tamper = :intero_swap)
    lin = rc.input_viol == 0 && rl.input_viol > 0 && ri.input_viol > 0 && 250 <= yk.shift <= 750
    re = Dict(c => (reeval_viol(c, :none), reeval_viol(c, :yoked_leak), reeval_viol(c, :intero_swap)) for c in ("REEVAL_YOKED_2D", "EVOLVED_YOKED"))
    reok = all(v -> v[1] == 0 && v[2] > 0 && v[3] > 0, values(re))
    d = "P22_YOKED_MUT shift $(yk.shift) clean/leak/intero $(rc.input_viol)/$(rl.input_viol)/$(ri.input_viol); REEVAL_YOKED_2D $(re["REEVAL_YOKED_2D"]); EVOLVED_YOKED $(re["EVOLVED_YOKED"])"
    say("    " * d)
    (lin && reok, d)
end

# ---------------------------------------------------------------- NC-S9
nc("S9", "fixed N_COST_CONT = 6: KC exemption, n_cost = 4 disguise (declared and applied), P_EDGE reduction and a weight-dependent cost detected") do
    rc = R.live!(buf, env0, gen0(NOMA, W0, :live))
    clean = rc.kc_viol == 0 && rc.bill_viol == 0 && rc.n_spores > 0 && rc.classes[:normal] == rc.n_spores
    rk = R.live!(buf, env0, gen0(NOMA, W0, :live); tamper = :kc_exempt)
    r4 = R.live!(buf, env0, gen0(NOMA, W0, :live); tamper = :cost4)
    rp = R.live!(buf, env0, gen0(NOMA, W0, :live); tamper = :pedge_cut)
    rw = R.live!(buf, env0, gen0(NOMA, W0, :live); tamper = :weight_cost)                       # W = 0: cost 0
    Wsmall = setw(W0, (1, 1, 3), (2, 2, 3), (5, 6, -1))                                         # 3 nonzero weights: cost 3
    rs = R.live!(buf, env0, gen0(NOMA, Wsmall, :live); tamper = :weight_cost)
    k1 = rk.kc_viol > 0
    k2 = r4.kc_viol > 0 && r4.bill_viol > 0 && r4.classes[:illegal_bill] > 0
    k3 = rp.bill_viol > 0 && rp.classes[:illegal_bill] > 0 && rp.kc_viol == 0
    k4 = rw.kc_viol > 0 && rs.kc_viol > 0 && rs.bill_viol > 0
    dec = all(a -> (vm = R.ARM_DEF[a][1]; yk = vm === :yoked ? R.yoked_of(DONORS, SEED, 0, 1) : nothing;
                    caught(() -> R.live!(buf, env0, gen0(a, W0, vm; yk = yk, n_cost = 4)), "COST")), R.ARMS) &&
          all(c -> caught(() -> R.live!(buf, env0, R.mkind(SEED, 0, 1, c, false, W0, c == "REEVAL_NOCTL_C4" ? 6 : 4, :live, nothing, nothing, :none)), "COST"),
              R.CONDS) && R.cost_of("REEVAL_NOCTL_C4") == 4 && all(a -> R.cost_of(a) == 6, R.ARMS) && all(n -> R.cost_of(n) == 6, R.DONOR_NAMES) &&
          all(c -> R.cost_of(c) == (c == "REEVAL_NOCTL_C4" ? 4 : 6) == R.REEVAL_DEF[c][4], R.CONDS) && caught(() -> R.cost_of("P22_X"), "COST")
    d = "clean KC/bill violations $(rc.kc_viol)/$(rc.bill_viol) ($(rc.n_spores) spores) $(tf(clean)); KC exemption kc $(rk.kc_viol) $(tf(k1)); n_cost 4 applied kc/bill $(r4.kc_viol)/$(r4.bill_viol) $(tf(k2)); P_EDGE halved bill $(rp.bill_viol) $(tf(k3)); weight-dependent cost (W=0 / 3 weights) kc $(rw.kc_viol)/$(rs.kc_viol) bill $(rw.bill_viol)/$(rs.bill_viol) $(tf(k4)); declared cost 4 (4 arms) / 4-or-6 swap (10 conditions) refused $(tf(dec))"
    say("    " * d)
    (clean && k1 && k2 && k3 && k4 && dec, d)
end

# ---------------------------------------------------------------- NC-S10
nc("S10", "conservative C_req: creq_units(6) = 7 (a lax C_req = 6 cut refused by the 2400-bit gate); 13 unchanged sha256 each replaced, port_mapping_contract_p22.toml field tampering, species_aue_2d_p22.toml tampering (organ_type missing, species_id, mapping_spec_hash, spec_version) refused") do
    cq = SC.creq_units(6) == 7 && SC.creq_units(4) == 5 && SC.creq_set(6) == (6, 7)
    b = C3.P22Buf(); w = b.w
    fill!(w.A, 0.0); fill!(w.B, 0.0); fill!(w.C, 0x00)
    w.port.reservoir = SC.RESERVOIR; w.port.inflow = 0.0; w.port.outflow = 0.0
    for x in 5:11
        i = SC.site(x, 12); w.B[i] = SC.THETA_EXIST + (x in (8, 9) ? 2.5 : 1.5) * R.P_EDGE; w.C[i] = 1
    end
    qs = [SC.q_units_fast(w.B[SC.site(x, 12)]) for x in 5:11]
    w0 = deepcopy(w)
    rec0, dfr0 = SC.try_spore!(b, w, 6, 0)                       # the frozen conservative rule: remainder pays 6 < 7, no cut
    clean = rec0 === nothing && !dfr0 && w.B == w0.B && w.C == w0.C
    S = SC.select_spore!(b, w, 5)                                 # the lax rule: C_req = 6 (creq_units(5)) finds a cut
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
    cl = A3.verify_contracts!()
    U = collect(A3.UNCHANGED_13)
    t13 = all(i -> caught(() -> A3.verify_contracts!(; refs = Tuple(k == i ? (U[k][1], "0"^64) : U[k] for k in 1:13)), "CONTRACT"), 1:13) &&
          caught(() -> A3.verify_contracts!(; refs = Tuple(U[1:12])), "CONTRACT")
    old = TOML.parsefile(PB.PATH_PORT_CONTRACT); v1 = TOML.parsefile(PB.PATH_SPECIES_V1)
    morig = read(C3.PATH_MAPPING_P22, String); sorig = read(C3.PATH_SPECIES_P22, String)
    tam = Dict{String,Bool}()
    mktempdir() do dir
        sub(orig, pat, rep) = (occursin(pat, orig) || error("fixture: $pat"); replace(orig, pat => rep; count = 1))
        function try_m(name, txt)
            p = joinpath(dir, "m_$name.toml"); write(p, txt)
            tam["mapping $name"] = caught(() -> C3.check_p22_mapping_fields(TOML.parsefile(p), old), "CONTRACT") &&
                                   caught(() -> C3.verify_contracts!(; mapping_path = p, expected_mapping_sha = R.sha_file(p)), "sha256(port_mapping_contract_p22.toml)")
        end
        function try_s(name, txt, pat)
            p = joinpath(dir, "s_$name.toml"); write(p, txt)
            tam["species $name"] = caught(() -> C3.check_p22_species_fields(TOML.parsefile(p), v1), pat) &&
                                   caught(() -> C3.verify_contracts!(; species_path = p, expected_species_sha = R.sha_file(p)), "sha256(species_aue_2d_p22.toml)")
        end
        try_m("move cost den", sub(morig, "move_cost_cell_per_l1_den = 256", "move_cost_cell_per_l1_den = 128"))
        try_m("brake role", sub(morig, "ctl_5_role = \"brake_hold_zero_velocity\"", "ctl_5_role = \"ignored\""))
        try_m("matter ctl", sub(morig, "matter_step_ctl = \"SC.NOCTL\"", "matter_step_ctl = \"buf.ctl\""))
        try_m("species_id", sub(morig, "species_id = \"AUE-2D-Spatial-P22-MoveConserved\"", "species_id = \"AUE-2D-Spatial-P21-ContLin30\""))
        try_s("organ_type missing", sub(sorig, "allowed_organ_types = [\"spatial_p22_cont_lin30\", \"spatial_p22_cont_lin30_plast3f\"]",
                                       "allowed_organ_types = [\"spatial_p22_cont_lin30_plast3f\"]"), "allowed_organ_types")
        try_s("species_id", sub(sorig, "species_id = \"AUE-2D-Spatial-P22-MoveConserved\"", "species_id = \"AUE-2D-Spatial-P22-MoveConserveX\""), "species_id")
        try_s("mapping_spec_hash", sub(sorig, "mapping_spec_hash = \"9435", "mapping_spec_hash = \"8435"), "mapping_spec_hash")
        try_s("spec_version", sub(sorig, "spec_version = \"0.4.0\"", "spec_version = \"0.3.0\""), "spec_version")
        no_org = TOML.parse(sub(sorig, "\"spatial_p22_cont_lin30\", ", ""))
        tam["organ_type (S953aCore.check_organ_type)"] = caught(() -> A3.check_organ_type(no_org), "CONTRACT") &&
                                                         caught(() -> A3.check_organ_type(Dict{String,Any}()), "CONTRACT")
    end
    badsha = caught(() -> C3.verify_contracts!(; expected_mapping_sha = "0" * C3.SHA_MAPPING_P22[2:end]), "sha256(port_mapping_contract_p22.toml)") &&
             caught(() -> C3.verify_contracts!(; expected_species_sha = "0" * C3.SHA_SPECIES_P22[2:end]), "sha256(species_aue_2d_p22.toml)")
    restored = A3.verify_contracts!() && C3.CONTRACTS_OK[]
    d = "creq_units(6)=7, (4)=5 $(tf(cq)); 7-cell row q $(qs): frozen rule cuts nothing $(tf(clean)), lax C_req=6 cut $S refused SETTLE-1 $(tf(lax)); contracts clean $(tf(cl)); 13 unchanged sha each 0^64 and 12 refs refused $(tf(t13)); tampered $(join(["$k $(tf(v))" for (k, v) in sort(collect(tam))], ", ")); wrong expected mapping / species sha $(tf(badsha)); restored $(tf(restored))"
    say("    " * d)
    (cq && clean && lax && cl && t13 && length(tam) == 9 && all(values(tam)) && badsha && restored, d)
end

# ---------------------------------------------------------------- NC-S11
nc("S11", "20 freeze files (53 entries) and [unchanged_refs] (21) tampering refused; smoke.fingerprint 11 keys: environment-only and smoke.out-only tampering refused individually; NC record: 22 single drops, 22 duplicates, all missing, FAIL, extra non-empty line, format violations, extra NC-P22-5 refused") do
    clean = R.check_freezes() == 53 && R.check_refs() == 21 && R.check_params() && A3.verify_existing_freezes!() == (files = 18, entries = 48)
    flipbyte(v::Vector{UInt8}, k) = (u = copy(v); u[k] ⊻= 0x01; u)
    fz_paths = [p for (_, ps) in R.FREEZES for p in ps]
    f1 = length(fz_paths) == 53 && all(fz_paths) do rel
        bytes = read(joinpath(R.LAB, rel))
        caught(() -> R.check_freezes(; shaf = r -> r == rel ? bytes2hex(sha256(flipbyte(bytes, 1 + length(bytes) ÷ 2))) : R.relsha(r)), "$rel sha mismatch")
    end
    rpaths = first.(R.UNCHANGED_REFS)
    f2 = length(rpaths) == 21 && all(rpaths) do rel
        bytes = read(joinpath(R.LAB, rel))
        caught(() -> R.check_refs(; shaf = r -> r == rel ? bytes2hex(sha256(flipbyte(bytes, length(bytes)))) : R.relsha(r)), "$rel sha mismatch")
    end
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
    f4 = caught(() -> R.check_freezes(; parsef = x -> x == "freeze-s95-3a.txt" ? Tuple{String,String}[] : pf(x)), "freeze-s95-3a.txt has 0 entries") &&
         caught(() -> R.check_freezes(; freezes = R.FREEZES[1:19]), "51 entries in 19 files") &&
         caught(() -> R.check_freezes(; freezes = R.FREEZES[[1:17; 19; 20]]), "47 entries in 19 files")
    tu = R.predictions_toml(); tu["unchanged_refs"]["core/matter.jl"] = "0"^64
    tv = R.predictions_toml(); delete!(tv["unchanged_refs"], "discussion/notes/D-S95-3a-SPATIAL-P22-EVO.md")
    fr = caught(() -> R.check_refs(; t = tu), "code constants") && caught(() -> R.check_refs(; t = tv), "code constants")
    tp = R.predictions_toml(); tp["gates"]["probe_min_contrib_ind"] = 11
    tq = R.predictions_toml(); tq["params"]["N_COST_CONT"] = 5
    tr = R.predictions_toml(); tr["gates"]["probe_new_key"] = 1
    ts = R.predictions_toml(); delete!(ts["predictions"], "E2d")
    tm = R.predictions_toml(); tm["meta"]["phenomenal_claim"] = "certified"
    tt = R.predictions_toml(); tt["params"]["P_MUT_SHIFT_BITS"] = 31
    pa = caught(() -> R.check_params(tp), "probe_min_contrib_ind") && caught(() -> R.check_params(tq), "N_COST_CONT") &&
         caught(() -> R.check_params(tr), "unchecked keys") && caught(() -> R.check_params(ts), "[predictions] labels") &&
         caught(() -> R.check_params(tm), "phenomenal_claim") && caught(() -> R.check_params(tt), "P_MUT_SHIFT_BITS")
    # (2) the fingerprint (synthetic smoke.out / neg_controls.out shas: this record does not exist yet)
    smoke_txt = "synthetic smoke.out\nverdict = SMOKE_PASS\n"
    cur = R.current_fingerprint(bytes2hex(sha256(smoke_txt)); nc_out_sha = bytes2hex(sha256("synthetic neg_controls.out")))
    txt = R.fingerprint_text(cur)
    fclean = R.check_fingerprint(txt, cur) && length(R.FP_KEYS) == 11 && length(split(chomp(txt), '\n')) == 11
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
    shas = R.script_shas(); IDS = R.NC_IDS
    ncl(id) = "NC-$id\tPASS\t" * (id == "S11" ? "synthetic | " * R.script_sha_line(shas) : "synthetic")
    mkrec(ids; last = "ALL_22_NC_PASS") = join([ncl(i) for i in ids], "\n") * "\n" * last * "\n"
    rec = mkrec(IDS)
    chk(t) = R.check_nc_record(t, shas)
    rclean = length(IDS) == 22 && chk(rec) && chk(mkrec(reverse(IDS)))
    r1 = all(k -> caught(() -> chk(mkrec(IDS[setdiff(1:22, k)])), "22 non-empty lines (exactly 23 required)"), 1:22)
    r2 = all(k -> caught(() -> chk(mkrec([IDS[setdiff(1:22, k)]; IDS[k%22+1]])), "PASS lines (exactly 1 required)"), 1:22) &&
         all(k -> caught(() -> chk(mkrec([IDS; IDS[k]])), "24 non-empty lines"), 1:22)
    r3 = caught(() -> chk("ALL_22_NC_PASS\n"), "1 non-empty lines") && caught(() -> chk(""), "0 non-empty lines")
    r4 = caught(() -> chk(replace(rec, "NC-S7\tPASS" => "NC-S7\tFAIL")), "line 7 does not match")
    r5 = caught(() -> chk(rec * "# trailing note\n"), "24 non-empty lines") &&
         caught(() -> chk(replace(rec, "ALL_22_NC_PASS" => "extra line\nALL_22_NC_PASS")), "24 non-empty lines")
    r6 = caught(() -> chk(replace(rec, "NC-S7\tPASS\t" => "NC-S7 PASS ")), "line 7 does not match") &&
         caught(() -> chk(replace(rec, "NC-S7\tPASS\tsynthetic" => "NC-S7\tPASS\t")), "line 7 does not match") &&
         caught(() -> chk(replace(rec, "NC-S7\t" => "NC-S07\t")), "line 7 does not match") &&
         caught(() -> chk(replace(rec, "NC-P22-2\t" => "NC-P2-2\t")), "line 20 does not match") &&
         caught(() -> chk(mkrec(IDS; last = "NC_FAIL")), "line 23 is not") && caught(() -> chk(mkrec(IDS; last = "ALL_18_NC_PASS")), "line 23 is not")
    r7 = caught(() -> chk(replace(rec, "NC-P22-4\tPASS" => "NC-P22-5\tPASS")), "line 22 does not match") &&
         caught(() -> chk(replace(rec, "ALL_22_NC_PASS" => "NC-P22-5\tPASS\tsynthetic\nALL_22_NC_PASS")), "24 non-empty lines") &&
         caught(() -> chk(replace(rec, "NC-S18\tPASS" => "NC-S19\tPASS")), "line 18 does not match")
    r8 = caught(() -> chk(replace(rec, "core=$(shas.core)" => "core=$(flip(shas.core))")), "script_sha256") &&
         caught(() -> chk(replace(rec, "nc=$(shas.nc)" => "nc=$(flip(shas.nc))")), "script_sha256")
    d1 = "clean freezes 53/refs 21/params/existing 18-48 $(tf(clean)); 1-byte change of each of the 53 frozen files $(tf(f1)) and the 21 refs $(tf(f2)); per freeze file drop/dup/flip/path swap (20 files) $(tf(f3)), emptied freeze-s95-3a / 19-file lists $(tf(f4)); [unchanged_refs] != code constants $(tf(fr)); params tamper $(tf(pa))"
    d2 = "fingerprint clean $(tf(fclean)), julia_version only $(tf(env_only)), smoke.out body only $(tf(smoke_only)), each of 11 keys $(tf(each)), missing/extra/duplicate key $(tf(fl_missing))/$(tf(fl_extra))/$(tf(fl_dup))"
    d3 = "NC record clean $(tf(rclean)), 22 drops $(tf(r1)), 22 duplicates (replacing and added) $(tf(r2)), all missing $(tf(r3)), FAIL $(tf(r4)), extra non-empty line $(tf(r5)), format violations $(tf(r6)), NC-P22-5 / NC-S19 $(tf(r7)), script sha $(tf(r8))"
    say("    " * d1); say("    " * d2); say("    " * d3)
    ok = clean && f1 && f2 && f3 && f4 && fr && pa && fclean && env_only && smoke_only && each && fl_missing && fl_extra && fl_dup &&
         rclean && r1 && r2 && r3 && r4 && r5 && r6 && r7 && r8
    (ok, d1 * "; " * d2 * "; " * d3 * " | " * R.script_sha_line(shas))
end

# ---------------------------------------------------------------- NC-S12
nc("S12", "seed guard (whitelist + every refused interval, smoke / nc / run) and the exclusive start lock (O_CREAT | O_EXCL): existing lock / output refused, 8 racing starts exactly 1 winner; main_run with a failing GS-0 leaves no lock and no output; main_smoke with a failing GS-0 stops before any world and writes nothing") do
    s_smoke = all(s -> caught(() -> R.seed_guard(:smoke, s), "SEED"), [956001, 956016, 956017, 956024, 959605, 959608, 959601, 959604, 959989,
                                                                      959997, 959996, 959995, 959999, 952001, 951001, 950001, 953001, 1600, 2899, 929608, 123])
    s_run = all(s -> caught(() -> R.seed_guard(:run, s), "SEED"), [959988, 959605, 959608, 959601, 959604, 959989, 956017, 956024, 959997, 952016,
                                                                  951024, 950024, 953024, 959001, 959101, 920001, 929101, 1617, 2860, 956000, 956025])
    s_ivl = all(((r, what),) -> all(s -> caught(() -> R.seed_guard(:run, s), what) && caught(() -> R.seed_guard(:smoke, s), what), (first(r), last(r))), R.REFUSED)
    s_out = caught(() -> R.seed_guard(:run, 956025), "not an evaluation seed") && caught(() -> R.seed_guard(:smoke, 123), "only the synthetic") &&
            caught(() -> R.seed_guard(:other, SEED), "mode")
    s_env = caught(() -> R.genv(956001, 0), "refused in nc") && caught(() -> R.denv(956001, 0), "refused in nc")
    allowed = R.seed_guard(:smoke, SEED) == SEED && R.seed_guard(:nc, SEED) == SEED && all(s -> R.seed_guard(:run, s) == s, R.EVAL_SEEDS)  # predicate only
    prod_before = ispath(R.RUN_LOCK) || ispath(R.RUN_OUT)
    l = Dict{String,Bool}(); race = "not run"
    mktempdir() do td
        lp1 = joinpath(td, "a.lock"); op1 = joinpath(td, "a.out")
        l["created"] = R.acquire_run_lock(lp1, op1, R.run_lock_info(R.script_shas())) == lp1 && occursin("pid=$(getpid())", read(lp1, String))
        l["existing lock"] = caught(() -> R.acquire_run_lock(lp1, op1, "second"), "RUN-LOCK") && !occursin("second", read(lp1, String))
        lp2 = joinpath(td, "b.lock"); op2 = joinpath(td, "b.out"); write(op2, "x")
        l["existing output"] = caught(() -> R.acquire_run_lock(lp2, op2, "x"), "consumed once") && !ispath(lp2)
        lp3 = joinpath(td, "c.lock"); op3 = joinpath(td, "c.out")
        # true 8-way multi-threaded race: refuse a 1-thread run, start all 8 tasks together behind a barrier, record their thread ids
        Threads.nthreads() >= 8 || error("NC-S12: run neg_controls.jl with -t >= 8 for true 8-way multi-threaded lock race (got $(Threads.nthreads()))")
        ready = Threads.Atomic{Int}(0); go = Threads.Atomic{Bool}(false)
        t = [Threads.@spawn begin
                 Threads.atomic_add!(ready, 1)
                 while !go[]; yield(); end
                 tid = Threads.threadid()
                 won = try; R.acquire_run_lock(lp3, op3, "task $j"); true; catch e; e isa R.RunLockError || rethrow(); false; end
                 (won, tid)
             end for j in 1:8]
        while ready[] < 8; yield(); end
        go[] = true
        res = fetch.(t)
        wins = count(first, res); distinct_tids = length(unique(last.(res)))
        race = "nthreads=$(Threads.nthreads()), distinct_threadids=$distinct_tids, winners=$wins"
        l["8 racing, 1 winner"] = wins == 1 && distinct_tids >= 2 && isfile(lp3)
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
    d = "smoke refuses eval/margin/dev/consumed/past $(tf(s_smoke)); run refuses synthetic/dev/consumed/margin/past $(tf(s_run)); every refused interval (both ends, both modes) $(tf(s_ivl)); outside whitelist $(tf(s_out)); env guards $(tf(s_env)); whitelist $(tf(allowed)); lock: " *
        join(["$k $(tf(v))" for (k, v) in sort(collect(l))], ", ") * " (race: $race)"
    say("    " * d)
    (s_smoke && s_run && s_ivl && s_out && s_env && allowed && length(l) == 10 && all(values(l)), d)
end

# ---------------------------------------------------------------- NC-S13
nc("S13", "p_mut = 1/4 gate ((u >> 30) == 0: 2^30-1 mutates, 2^30 does not), U33 / U5 rejection boundaries, every draw restarts at attempt 0; 1-row mutation leaves the other 4 rows (24 entries); a port deferral does not advance emit_seq; 4 arms forward == reverse, common random numbers; visit-log reversal with empty condition slot logs") do
    sq(a0, a1) = att -> att == 0 ? UInt32(a0) : UInt32(a1)
    b1 = S2.draw_u33_from(sq(4294967291, 0)) == (16, 0) && all(u -> S2.draw_u33_from(sq(u, 32)) == (16, 1), 4294967292:4294967295) &&
         S2.draw_u33_from(sq(0, 1)) == (-16, 0) && S2.draw_u33_from(sq(33, 1)) == (-16, 0) && Int(S2.U33_LIMIT) == 4294967292
    b2 = S2.draw_row_from(sq(4294967294, 0)) == (5, 0) && S2.draw_row_from(sq(4294967295, 7)) == (3, 1) && S2.draw_row_from(sq(0, 1)) == (1, 0) &&
         Int(S2.U5_LIMIT) == 4294967295
    asked = Int[]
    rec_fn(v) = att -> (push!(asked, att); att == 0 ? UInt32(v) : UInt32(5))
    S2.draw_u33_from(rec_fn(4294967295)); S2.draw_u33_from(rec_fn(3)); S2.draw_row_from(rec_fn(4294967295)); S2.draw_row_from(rec_fn(2))
    b3 = asked == [0, 1, 0, 0, 1, 0]
    # the gate: (u >> 30) == 0 exactly; 2^30 - 1 -> 0, 2^30 -> 1; real draws in each region
    gate(k) = SC.derive_u32("S95-3a:mut_gate", SEED, 0, 1, k)
    kin = findfirst(k -> (gate(k) >> 30) == 0, 1:10_000); kmid = findfirst(k -> (gate(k) >> 30) == 1, 1:10_000)
    khi = findfirst(k -> (gate(k) >> 30) >= 2, 1:10_000)
    bg = (UInt32(2^30 - 1) >> A3.P_MUT_SHIFT) == 0 && (UInt32(2^30) >> A3.P_MUT_SHIFT) == 1 &&
         R.mutate_lin30_3a(W_REF, SEED, 0, 1, kin)[2] && !R.mutate_lin30_3a(W_REF, SEED, 0, 1, kmid)[2] && !R.mutate_lin30_3a(W_REF, SEED, 0, 1, khi)[2]
    # 1-row mutation by hand on 400 keys
    mok = true; gate_ok = true; nmut = 0; rows = zeros(Int, 5)
    for slot in 1:400
        P = slot % 2 == 0 ? W0 : W_REF
        ch, mut, o = R.mutate_lin30_3a(P, SEED, 0, slot, 1)
        gate_ok &= mut == ((SC.derive_u32("S95-3a:mut_gate", SEED, 0, slot, 1) >> 30) == 0)
        if mut
            nmut += 1; rows[o] += 1
            mok &= S2.draw_row_from(att -> SC.derive_u32("S95-3a:mut_row", SEED, 0, slot, 1, att))[1] == o
            for oo in 1:5, j in 1:6
                if oo == o
                    dd = sum(S2.draw_u33_from(att -> SC.derive_u32("S95-3a:mut_val", SEED, 0, slot, 1, o, j, m, att))[1] for m in 1:4)
                    mok &= Int(ch[R.lin_idx(o, j)]) == clamp(Int(P[R.lin_idx(o, j)]) + dd, -1024, 1024)
                else
                    mok &= ch[R.lin_idx(oo, j)] == P[R.lin_idx(oo, j)]
                end
            end
        else
            mok &= ch === P && o == 0
        end
    end
    ug = [SC.derive_u32("S95-3a:mut_gate", SEED, 0, 1, s) for s in 1:20000]
    rate = count(u -> (u >> 30) == 0, ug) / length(ug)
    b4 = bg && gate_ok && mok && all(>(0), rows) && abs(rate - 0.25) < 0.02
    # 4 arms x 24 slots at Gen 0, forward and reversed
    function gen0_all(order_arms, order_slots, b)
        d = Dict{Tuple{String,Int},R.IndResult}()
        for a in order_arms, slot in order_slots
            vm, im = R.ARM_DEF[a]
            yk = vm === :yoked ? R.yoked_of(DONORS, SEED, 0, slot) : nothing
            d[(a, slot)] = R.live!(b, env0, R.mkind(SEED, 0, slot, a, im, W0, 6, vm, yk, nothing, :none))
        end
        return d
    end
    b = C3.P22Buf()
    f = gen0_all(R.ARMS, 1:R.N_POP, b); rv = gen0_all(reverse(R.ARMS), R.N_POP:-1:1, b)
    same = all(k -> f[k].digest == rv[k].digest, collect(keys(f))) && length(f) == 4 * R.N_POP
    crn = all(slot -> all(a -> length(f[(a, slot)].spores) == length(f[(LIVE, slot)].spores) &&
                               all(k -> R.same_content(f[(a, slot)].spores[k], f[(LIVE, slot)].spores[k]), 1:length(f[(LIVE, slot)].spores)), R.MUT3), 1:R.N_POP)
    nomut = all(slot -> all(sp -> sp.W === W0 && !sp.mutated, f[(NOMA, slot)].spores), 1:R.N_POP)
    banks = Dict(a => sort(vcat([f[(a, s)].spores for s in 1:R.N_POP]...); by = R.spore_id) for a in R.MUT3)
    picks = Dict(a => R.pick_spores(banks[a], R.N_POP, slot -> R.pick_tag(SEED, 1, slot)) for a in R.MUT3)
    pick_ok = all(a -> map(R.spore_id, picks[a]) == map(R.spore_id, picks[LIVE]), R.MUT3) &&
              map(R.spore_id, R.pick_spores(reverse(banks[LIVE]), R.N_POP, slot -> R.pick_tag(SEED, 1, slot))) == map(R.spore_id, picks[LIVE])
    # the remainder pick by hand: k = tag % |rem| + 1, deleteat!(rem, k)
    rem = sort(banks[LIVE]; by = R.spore_id); hand = NTuple{3,Int}[]
    for slot in 1:R.N_POP; k = Int(R.pick_tag(SEED, 1, slot) % UInt32(length(rem))) + 1; push!(hand, R.spore_id(rem[k])); deleteat!(rem, k); end
    pick_ok &= hand == map(R.spore_id, picks[LIVE])
    # a port deferral: emit_seq 1 is drawn only when the deferred spore later settles
    ks = findfirst(k -> (m1 = R.mutate_lin30_3a(W0, SEED, 0, k, 1); m2 = R.mutate_lin30_3a(W0, SEED, 0, k, 2); m1[2] && m1[1] != m2[1]), 1:200)
    ks === nothing && error("fixture: no slot with distinct emit_seq 1 / 2 children")
    rc = R.live!(b, env0, gen0(LIVE, W0, :live; slot = ks))
    rd = R.live!(b, env0, gen0(LIVE, W0, :live; slot = ks); tamper = :port_defer_once)
    sp1 = rd.spores[1]
    pdef = rd.deferred == 1 && rc.deferred == 0 && sp1.seq == 1 && sp1.W === R.mutate_lin30_3a(W0, SEED, 0, ks, 1)[1] &&
           sp1.W !== R.mutate_lin30_3a(W0, SEED, 0, ks, 2)[1] && sp1.rec.step > rc.spores[1].rec.step && [sp.seq for sp in rd.spores] == collect(1:rd.n_spores)
    # visit-log reversal (r10): every condition empty, so only the call logs carry their order
    lin_f = [(a, 0, k) for a in R.ARMS for k in 1:2]; gc_f = [(a, g) for a in R.ARMS for g in 0:1]
    vf = R.VisitLog(lin_f, gc_f, Tuple{String,Int}[], collect(0:2), Int[], [(SEED, a) for a in R.ARMS], [(SEED, c) for c in R.CONDS])
    vr = R.reverse_log(vf)
    bad(f) = !R.check_reversal(vf, f(vr), 2).pass
    rchk = R.check_reversal(vf, vr, 2)
    brev = rchk.pass && rchk.nre == 0 && rchk.ncond == 10 && rchk.ngen == 8 &&
           bad(v -> R.VisitLog(v.lin, v.gen_calls, v.re, v.donors, v.mdonors, v.arm_calls, vf.cond_calls)) &&
           bad(v -> R.VisitLog(v.lin, v.gen_calls, v.re, v.donors, v.mdonors, vf.arm_calls, v.cond_calls)) &&
           bad(v -> R.VisitLog(v.lin, v.gen_calls, v.re, vf.donors, v.mdonors, v.arm_calls, v.cond_calls)) &&
           bad(v -> R.VisitLog(v.lin, vf.gen_calls, v.re, v.donors, v.mdonors, v.arm_calls, v.cond_calls)) &&
           bad(v -> R.VisitLog(v.lin, reverse(v.gen_calls), v.re, v.donors, v.mdonors, v.arm_calls, v.cond_calls)) && bad(v -> vf) &&
           !R.check_reversal(R.VisitLog(lin_f, gc_f, Tuple{String,Int}[], collect(0:2), Int[], [(SEED, a) for a in R.ARMS], reverse([(SEED, c) for c in R.CONDS])), vr, 2).pass
    vf2 = R.VisitLog(lin_f, gc_f, [(c, k) for c in R.CONDS[1:2] for k in 1:3], collect(0:2), [1, 2, 3], [(SEED, a) for a in R.ARMS], [(SEED, c) for c in R.CONDS])
    vr2 = R.reverse_log(vf2)
    brev &= R.check_reversal(vf2, vr2, 2).pass && vr2.mdonors == [3, 2, 1] && vr2.re[1] == (R.CONDS[2], 3) &&
            !R.check_reversal(vf2, R.VisitLog(vr2.lin, vr2.gen_calls, vr2.re, vr2.donors, vf2.mdonors, vr2.arm_calls, vr2.cond_calls), 2).pass
    d = "U33 boundaries $(tf(b1)), U5 boundaries $(tf(b2)), attempts restart at 0 $(tf(b3)) $(asked); gate (u>>30)==0 (2^30-1 / 2^30, real draws k=$kin/$kmid/$khi) $(tf(bg)); 400-key hand recompute (other rows unchanged, rows $(rows)) and gate rate $(round(rate; digits = 4)) $(tf(b4)); 4 arms x 24 forward == reverse $(tf(same)); common random numbers across the 3 mutating arms $(tf(crn)); NOMUT children W=0 $(tf(nomut)); g=1 remainder pick arm-free and == hand $(tf(pick_ok)); deferral (slot $ks): deferred $(rd.deferred), first spore seq $(sp1.seq) at step $(sp1.rec.step) (clean $(rc.spores[1].rec.step)) = mutate(seq 1) $(tf(pdef)); visit-log reversal (empty conditions, generation calls, self-move donors) $(tf(brev))"
    say("    " * d)
    (b1 && b2 && b3 && b4 && same && crn && nomut && pick_ok && pdef && brev, d)
end

# synthetic probe statistics: n_j heads, nflip_j, dsum_j for each individual (direction E)
P(n, fl, ds; mm = 0) = (p = R.ProbeInd(); p.n = n; p.nflip = fl; p.dsum = ds; p.n_mismatch = mm; p.nd[1] = n; p.ni[1] = n; p.nflipi[1] = fl; p.dsumi[1] = ds; p)
st(ps; n_ind = length(ps)) = R.probe_stat_from(ps, n_ind, 1000 * length(ps))
GOOD = st([P(20, 20, 20) for _ in 1:12])
EXT = R.probe_stat_from(R.ProbeInd[], 0, 0)
SHORT = st([P(10, 10, 10) for _ in 1:12])                           # N_k = 120 < 200, non-extinct

# ---------------------------------------------------------------- NC-S14
nc("S14", "exact one-sided Wilcoxon (ties dropped, average ranks, n_nz = 0 -> p 1.0); overall gate: all 7 classes in strict priority (INVALID first, E1 failure, PASS, NOCTL_OR_ZERO_NOT_BEATEN, EVOL_GAP_UNPROVEN, MOVE_ONLY_UNPROVEN, HOLD_NO_SPATIAL_GAIN); 6 :extinct + 10 valid -> not INVALID; non-extinct shortfall 5 -> INVALID") do
    cases = [(collect(1.0:16.0), 1 / 65536), ([1.0, 2, 3, 4, 5], 1 / 32), ([1.0, -1.0], 0.75), ([0.0, 0.0, 3.0], 0.5),
             (zeros(16), 1.0), ([2.0, 2.0, -1.0], 0.25), ([-1.0, -2, -3], 1.0), ([1.0, 1, 1, -1], 5 / 16)]
    ok = all(((d, p),) -> R.wilcoxon_p(d) == p, cases)
    t0 = R.pair_test([fill(1, 11); fill(0, 5)], zeros(Int, 16)); t1 = R.pair_test([fill(-1, 8); fill(1, 8)], zeros(Int, 16))
    t2 = R.pair_test(collect(1:16), zeros(Int, 16)); t3 = R.pair_test([fill(1, 12); fill(-100, 4)], zeros(Int, 16))
    ok &= !t0.pass && !t1.pass && t1.med == 0.0 && t2.pass && !t3.pass && t3.p >= 0.05
    pg_ok = R.probe_gate(fill(GOOD, 16)); pg_ext = R.probe_gate([fill(GOOD, 10); fill(EXT, 6)])
    pg_s5 = R.probe_gate([fill(GOOD, 11); fill(SHORT, 5)]); pg_s4 = R.probe_gate([fill(GOOD, 12); fill(SHORT, 4)])
    pg_fail = R.probe_gate([fill(GOOD, 11); fill(st([P(20, 0, 0) for _ in 1:12]), 5)])
    G(; invalid = String[], gen0 = 0, pg = pg_ok, a = true, b = true, c2d = true, c3a = true, c3b = true, c4a = true, c4b = true, c4c = true) =
        R.overall_gate(; invalid = invalid, gen0_empty = gen0, probe_live = pg, e2a = a, e2b = b, e2d = c2d, e3a = c3a, e3b = c3b, e4a = c4a,
                       e4b = c4b, e4c = c4c)[1]
    NZ = "STAGE_PARTIAL_HOLD [NOCTL_OR_ZERO_NOT_BEATEN]"; EG = "STAGE_PARTIAL_HOLD [EVOL_GAP_UNPROVEN]"; MO = "STAGE_PARTIAL_HOLD [MOVE_ONLY_UNPROVEN]"
    g = Dict(
        "pass" => (G(), "PHASE2_SPATIAL_PASS"), "invalid" => (G(; invalid = ["LEDGER"]), "INVALID [LEDGER]"),
        "invalid+collapse+fails" => (G(; invalid = ["DETERMINISM"], gen0 = 16, a = false, c2d = false), "INVALID [DETERMINISM]"),
        "probe NC invalid" => (G(; invalid = ["PROBE_NC_LIVE_EQ_BASE"]), "INVALID [PROBE_NC_LIVE_EQ_BASE]"),
        "shortfall5+collapse" => (G(; pg = pg_s5, gen0 = 4), "INVALID [INSUFFICIENT_PROBE_STEPS]"),
        "shortfall5" => (G(; pg = pg_s5), "INVALID [INSUFFICIENT_PROBE_STEPS]"), "shortfall4" => (G(; pg = pg_s4), "PHASE2_SPATIAL_PASS"),
        "extinct6" => (G(; pg = pg_ext), "HOLD_NO_SPATIAL_GAIN"), "collapse" => (G(; gen0 = 4), "HOLD_GEN0_COLLAPSE"),
        "gen0 3" => (G(; gen0 = 3), "PHASE2_SPATIAL_PASS"), "collapse+fail" => (G(; gen0 = 5, a = false), "HOLD_GEN0_COLLAPSE"),
        "e4a" => (G(; c4a = false), NZ), "e4b" => (G(; c4b = false), NZ), "e4c" => (G(; c4c = false), NZ),
        "e4abc" => (G(; c4a = false, c4b = false, c4c = false), NZ),
        "e3a" => (G(; c3a = false), EG), "e3b" => (G(; c3b = false), EG), "e3b+e4c" => (G(; c3b = false, c4c = false), EG),
        "e2d" => (G(; c2d = false), MO), "e2d+e3a+e4a" => (G(; c2d = false, c3a = false, c4a = false), MO),
        "e2a" => (G(; a = false), "HOLD_NO_SPATIAL_GAIN"), "e2b" => (G(; b = false), "HOLD_NO_SPATIAL_GAIN"),
        "e2c" => (G(; pg = pg_fail), "HOLD_NO_SPATIAL_GAIN"), "e2a+e2d" => (G(; a = false, c2d = false), "HOLD_NO_SPATIAL_GAIN"),
        "e2b+e3+e4" => (G(; b = false, c3a = false, c4b = false), "HOLD_NO_SPATIAL_GAIN"))
    bad = [k for (k, (got, want)) in g if got != want]
    classes = Set(w for (_, w) in values(g))
    n7 = all(c -> any(x -> startswith(x, c), classes), ["INVALID", "HOLD_GEN0_COLLAPSE", "PHASE2_SPATIAL_PASS", NZ, EG, MO, "HOLD_NO_SPATIAL_GAIN"])
    for k in sort(collect(keys(g))); say(@sprintf("    %-24s -> %s", k, g[k][1])); end
    sep = pg_ext.status === false && pg_ext.n_extinct == 6 && pg_ext.n_short == 0 && pg_s5.status === :INSUFFICIENT && pg_s4.status === true
    jc = R.joint_counts([1.0, 1, 1, -1, 0, 1], [1.0, 1, 1, 1, 1, -1], [true, true, false, true, true, true], [1.0, 1, 1, 1, 1, 1],
                        [[1.0, -1, 1, 1, 1, 1], [1.0, 1, 1, 1, 1, 1]])
    jc2 = R.joint_counts([1.0, 1], [1.0, 1], [true, true], [1.0, 0.0], [[1.0, 1.0]])
    d = "Wilcoxon 8 cases + pair tests $(tf(ok)); gate cases $(length(g)) covering the 7 classes $(tf(n7)), mismatches $(isempty(bad) ? "none" : join(bad, ",")); extinct 6 -> status $(pg_ext.status) (not INVALID), shortfall 5 -> $(pg_s5.status), 4 -> $(pg_s4.status) $(tf(sep)); joint counts $(jc) (expected (2, 1)), E2d in n_joint_causal $(jc2) (expected (1, 1))"
    say("    " * d)
    (ok && isempty(bad) && n7 && sep && jc == (2, 1) && jc2 == (1, 1), d)
end

# ---------------------------------------------------------------- NC-S15
nc("S15", "external capital ledger, 2 layers: Gen 0 / germinate_p22! / donor worlds (start and restarts, read off the running world); +2^-30 caught by the direct comparison, +2^-44 (inside GEN0_TOL / self-consistent) caught by the independent recomputation") do
    es = R.LedgerEntry[]
    sps = r_live.spores[1:3]
    for sp in sps
        R.germinate_p22!(buf, sp.rec)
        push!(es, R.LedgerEntry("germ $(R.spore_id(sp))", sp.rec.cell_B, nothing, R.germ_expected(sp.rec), R.exact_total(buf.w)))
    end
    w0 = SC.reset_world!(buf, env0.dirs[1])
    push!(es, R.LedgerEntry("gen0", nothing, env0.dirs[1], R.gen0_ledger(env0), R.exact_total(w0)))
    clean = R.verify_ledger(es)[1] == 4
    e = es[1]
    # germinated world: +2^-30 on the running world's port -> direct comparison (initial world total != capital)
    wg = R.germinate_p22!(buf, sps[1].rec); wg.port.reservoir += 2.0^-30; zg30 = R.exact_total(wg)
    g30 = caught(() -> R.verify_ledger([R.LedgerEntry(e.what, e.cell_B, nothing, e.expected, zg30)]), "initial world total")
    # germinated world: +2^-44 on a carrier, recorded self-consistently -> independent recomputation from cell_B
    wg = R.germinate_p22!(buf, sps[1].rec); ib = findfirst(!=(0x00), wg.C); wg.B[ib] += 2.0^-44; zg44 = R.exact_total(wg)
    g44 = zg44 != e.expected && caught(() -> R.verify_ledger([R.LedgerEntry(e.what, e.cell_B, nothing, zg44, bigcopy(zg44))]), "independent recomputation")
    t1 = caught(() -> R.verify_ledger([R.LedgerEntry(e.what, (nextfloat(e.cell_B[1]), e.cell_B[2], e.cell_B[3]), nothing, e.expected, e.actual); es[2:end]]),
                "independent recomputation")
    act = bigcopy(e.actual); SC.add_d!(act, 2.0^-40)
    t2 = caught(() -> R.verify_ledger([R.LedgerEntry(e.what, e.cell_B, nothing, e.expected, act); es[2:end]]), "initial world total")
    # Gen 0: layer 1 against bf(RESERVOIR) (+2^-30 port / B), layer 2 recomputation (+2^-44 inside GEN0_TOL)
    gq = es[4]; gx = bigcopy(gq.expected); SC.add_d!(gx, 2.0^-44)
    inside = abs(R.check_gen0_capital(gx, "+2^-44")) < R.GEN0_TOL
    t3 = caught(() -> R.verify_ledger([es[1:3]; R.LedgerEntry(gq.what, nothing, gq.gen0, gx, bigcopy(gx))]), "independent recomputation")
    w0 = SC.reset_world!(buf, env0.dirs[1]); z0 = R.exact_total(w0)
    d0 = R.check_gen0_capital(z0, "synthetic Gen 0")
    direct = abs(d0) < 4 * eps(SC.RESERVOIR) && R.GEN0_TOL == 4 * eps(SC.RESERVOIR)
    wp = deepcopy(w0); wp.port.reservoir += 2.0^-30; zp = R.exact_total(wp)
    wb = deepcopy(w0); ib0 = findfirst(!=(0x00), wb.C); wb.B[ib0] += 2.0^-30; zb = R.exact_total(wb)
    p1 = caught(() -> R.check_gen0_capital(zp, "port +2^-30"), "differs from RESERVOIR") && caught(() -> R.check_gen0_capital(zb, "B +2^-30"), "differs from RESERVOIR")
    p2 = caught(() -> R.verify_ledger([R.LedgerEntry("gen0 port", nothing, env0.dirs[1], zp, bigcopy(zp))]), "differs from RESERVOIR") &&
         caught(() -> R.verify_ledger([R.LedgerEntry("gen0 B", nothing, env0.dirs[1], zb, bigcopy(zb))]), "differs from RESERVOIR")
    # batch audits on real worlds (a Gen 0 and a germinated individual)
    rg = R.live!(buf, env0, gen0(NOMA, W0, :live))
    rgm = R.live!(buf, env1, R.mkind(SEED, 1, 1, LIVE, true, sps[1].W, 6, :live, nothing, sps[1], :none))
    au = R.WorldAudit(); R.audit_add!(au, "clean", [rg, rgm]); aok = isempty(au.ledger_err) && au.ledger_n == 2 && au.n_gen0 == 1
    rgx = R.IndResult((f === :ledgers ? [R.LedgerEntry(gq.what, nothing, gq.gen0, gx, bigcopy(gx))] : getfield(rg, f) for f in fieldnames(R.IndResult))...)
    au2 = R.WorldAudit(); R.audit_add!(au2, "tampered", [rgm, rgx]); abad = occursin("independent recomputation", au2.ledger_err)
    # donor worlds: 1 + restarts Gen 0 entries each (r4); the W_ZERO self-move donor dies and restarts
    vd = DONORS[(SEED, 0)]
    mz = R.run_donor_audited!(C3.P22Buf(), SEED, 0, W0, "SELF_MOVE_DONOR", 1)
    dclean = R.verify_donor_ledger(vd)[1] == 1 + vd.restarts && R.verify_donor_ledger(mz)[1] == 1 + mz.restarts && mz.restarts > 0
    retamp(f) = R.IndResult((fn === :ledgers ? f(copy(mz.ledgers)) : getfield(mz, fn) for fn in fieldnames(R.IndResult))...)
    e1 = mz.ledgers[1]
    z44 = bigcopy(e1.expected); SC.add_d!(z44, 2.0^-44)
    z30 = bigcopy(e1.actual); SC.add_d!(z30, 2.0^-30)
    dl2 = caught(() -> R.verify_donor_ledger(retamp(v -> (v[1] = R.LedgerEntry(e1.what, nothing, e1.gen0, z44, bigcopy(z44)); v))), "independent recomputation")
    dl1 = caught(() -> R.verify_donor_ledger(retamp(v -> (v[1] = R.LedgerEntry(e1.what, nothing, e1.gen0, e1.expected, z30); v))), "differs from RESERVOIR")
    ddrop = caught(() -> R.verify_donor_ledger(retamp(v -> v[1:end-1])), "restarts")
    dau = R.WorldAudit(); R.audit_add!(dau, "donor tampered", [retamp(v -> v[1:end-1])]; donor = true); dflag = occursin("restarts", dau.ledger_err)
    # a capital shift injected into the running donor world right after each restart's reset_world! (r4). The reservoir after a
    # reset is in [1024, 2048): 1 ulp = 2^-42 = eps(RESERVOIR), +2^-44 rounds away (a no-op, checked), so layer 2 is shown with +2^-42.
    run_t = Dict(x => R.run_donor_audited!(C3.P22Buf(), SEED, 0, W0, "SELF_MOVE_DONOR", 1; tamper_restart = x) for x in (2.0^-30, 2.0^-42, 2.0^-44))
    rt30 = run_t[2.0^-30]; rt42 = run_t[2.0^-42]
    noop44 = eps(SC.RESERVOIR) == 2.0^-42 && run_t[2.0^-44].digest == mz.digest && [x.actual for x in run_t[2.0^-44].ledgers] == [x.actual for x in mz.ledgers]
    rst = rt30.restarts > 0 && rt42.restarts > 0 && length(rt30.ledgers) == 1 + rt30.restarts && length(rt42.ledgers) == 1 + rt42.restarts
    run_l1 = caught(() -> R.check_gen0_capital(rt30.ledgers[2].actual, "donor restart +2^-30"), "differs from RESERVOIR") &&
             caught(() -> R.verify_donor_ledger(rt30), "differs from RESERVOIR")
    run_in = abs(R.check_gen0_capital(rt42.ledgers[2].actual, "donor restart +2^-42")) < R.GEN0_TOL
    run_l2 = caught(() -> R.verify_donor_ledger(rt42), "initial world total")
    run_start = R.verify_ledger(rt42.ledgers[1:1])[1] == 1 && R.verify_ledger(rt30.ledgers[1:1])[1] == 1
    drun = rst && run_l1 && run_in && run_l2 && run_start && noop44
    d = @sprintf("germinated: clean %s, running world +2^-30 (direct) %s, carrier +2^-44 self-consistent (recomputation) %s, carrier +1 ulp %s, world total +2^-40 %s; Gen 0: exact_total - bf(RESERVOIR) = %.3e within GEN0_TOL %.3e %s, port/B +2^-30 layer 1 %s, self-consistent ledger %s, +2^-44 inside GEN0_TOL %s caught by recomputation %s; batch audit clean %s, tampered flagged %s; donors: vision restarts %d, self-move W_ZERO restarts %d, clean %s, capital +2^-44 (layer 2) %s / +2^-30 (layer 1) %s / dropped restart entry %s (audit %s); running donor restart reservoir +2^-30 (restarts %d) layer 1 %s, +2^-42 = 1 ulp inside GEN0_TOL %s caught by layer 2 %s, start entries pass %s, +2^-44 no-op %s",
                 tf(clean), tf(g30), tf(g44), tf(t1), tf(t2), d0, R.GEN0_TOL, tf(direct), tf(p1), tf(p2), tf(inside), tf(t3), tf(aok), tf(abad),
                 vd.restarts, mz.restarts, tf(dclean), tf(dl2), tf(dl1), tf(ddrop), tf(dflag), rt30.restarts, tf(rst && run_l1), tf(run_in), tf(run_l2),
                 tf(run_start), tf(noop44))
    say("    " * d)
    (clean && g30 && g44 && t1 && t2 && inside && t3 && direct && p1 && p2 && aok && abad && dclean && dl2 && dl1 && ddrop && dflag && drun, d)
end

# ---------------------------------------------------------------- NC-S16
nc("S16", "germinate_p22! placement tampering (anchor shift, missing torus wrap) detected by verify_germination; a non-P22 buffer refused; clean == make_world_p22 + placement") do
    sp = r_live.spores[1]
    w = R.germinate_p22!(buf, sp.rec); clean = R.verify_germination(w, sp.rec)
    wr = C3.make_world_p22()
    for k in 1:3; i = SC.site(12 + sp.rec.cell_rel[k][1], 12 + sp.rec.cell_rel[k][2]); wr.B[i] = sp.rec.cell_B[k]; wr.C[i] = 0x01; end
    same_mw = SC.world_digest(wr) == SC.world_digest(w) && wr.p.EROSION === w.p.EROSION === 0.02
    t1 = caught(() -> R.verify_germination(R.germinate_p22!(buf, sp.rec; tamper = :shift), sp.rec), "GERM")
    rw = SC.SporeRec(0, (1, 2, 3), ((0, 0), (1, 0), (2, 0)), (0.5, 0.5, 0.5), 6, 6 * R.P_EDGE)
    cw = R.verify_germination(R.germinate_p22!(buf, rw; anchor = (23, 5)), rw; anchor = (23, 5))
    t2 = caught(() -> R.verify_germination(R.germinate_p22!(buf, rw; anchor = (23, 5), tamper = :nowrap), rw; anchor = (23, 5)), "GERM")
    t3 = caught(() -> R.live!(buf, env1, R.mkind(SEED, 1, 1, LIVE, true, sp.W, 6, :live, nothing, sp, :none); tamper = :shift), "GERM")
    # live! germinates at the centre anchor (12, 12), where a missing wrap places the cells on the same sites (a no-op there); the
    # wrap is therefore tested at the edge anchor (23, 5) above
    t4 = SC.world_digest(R.germinate_p22!(buf, sp.rec; tamper = :nowrap)) == SC.world_digest(R.germinate_p22!(buf, sp.rec))
    t5 = caught(() -> R.germinate_p22!(SC.SimBuf(), sp.rec), "not a P22 World")
    wd = R.germinate_p22!(buf, sp.rec); wd.A[5] = 2.0^-30
    t6 = caught(() -> R.verify_germination(wd, sp.rec), "GERM: A[5]")
    d = "clean $(tf(clean)) (== make_world_p22 + placement, EROSION 0.02 $(tf(same_mw))); anchor shift by 1 $(tf(t1)); across the torus edge clean $(tf(cw)), no wrap $(tf(t2)); inside live! shift $(tf(t3)); no-wrap is a no-op at the centre anchor $(tf(t4)); non-P22 buffer $(tf(t5)); stray A $(tf(t6))"
    say("    " * d)
    (clean && same_mw && t1 && cw && t2 && t3 && t4 && t5 && t6, d)
end

# ---------------------------------------------------------------- NC-S17
nc("S17", "run_reeval entry on all 9 + 1 conditions: whole other-arm snapshot, extra tail entry, tail entry dropped, empty replacement, slot != k (and a foreign / altered spore) refused; legitimate expected_len == 0 accepted; shared env / donors / move overrides / weights / costs verified") do
    n = length(SNAPS[LIVE])
    fix = n == R.N_REEVAL && all(a -> BOOK[(SEED, a)].expected_len == R.N_REEVAL && BOOK[(SEED, a)].bank_len == length(bank3), R.ARMS)
    tasks = [Threads.@spawn reeval(c) for c in R.CONDS]
    rs = fetch.(tasks)
    rclean = all(k -> R.verify_snapshot_use(SNAPS[R.expected_arm_src(R.CONDS[k])], rs[k].used) && length(rs[k].inds) == n, 1:10)
    shared = R.verify_shared_env(rs, SEED, 1, DONORS, MDONORS)
    shared_bad = caught(() -> R.verify_shared_env(rs, SEED, 1, Dict((SEED, 1) => DONORS[(SEED, 0)]), MDONORS), "SHARED-ENV")
    ks = [e.slot for e in SNAPS[LIVE]]
    kd = findfirst(k -> SNAPS[LIVE][k].sp.W !== SNAPS[LIVE][1].sp.W, 2:length(ks))
    md_sw = kd === nothing ? nothing : merge(MDONORS, Dict((SEED, ks[1]) => MDONORS[(SEED, ks[kd+1])], (SEED, ks[kd+1]) => MDONORS[(SEED, ks[1])]))
    shared_md = md_sw !== nothing && caught(() -> R.verify_shared_env(rs, SEED, 1, DONORS, md_sw), "SHARED-ENV")
    other_arm(c) = R.expected_arm_src(c) == LIVE ? OFFA : LIVE
    per = Dict{String,NTuple{7,Bool}}()
    for c in R.CONDS
        sn = SNAPS[R.expected_arm_src(c)]; own = BANKS[R.expected_arm_src(c)]
        ids = Set(R.spore_id(e.sp) for e in sn)
        outs = [sp for sp in own if !(R.spore_id(sp) in ids)]
        rr(s) = R.run_reeval(SEED, c, s, BOOK, 1, DONORS, MDONORS)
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
    tam = length(per) == 10 && all(v -> all(v), values(per))
    for c in R.CONDS; say("    $c: other-arm / extra tail / tail dropped / empty / slot != k / foreign / altered W refused $(per[c])"); end
    _, snaps0, book0 = snap_fixture(Dict(a => R.Spore[] for a in R.ARMS))
    ex0 = all(a -> book0[(SEED, a)].expected_len == 0 && isempty(snaps0[a]), R.ARMS)
    acc0 = all(c -> (r = R.run_reeval(SEED, c, R.SnapEntry[], book0, 1, DONORS, MDONORS); r.score == 0 && isempty(r.inds) && R.probe_class(r.probe) === :extinct), R.CONDS)
    rej0 = all(c -> caught(() -> R.run_reeval(SEED, c, SNAPS[R.expected_arm_src(c)], book0, 1, DONORS, MDONORS), "got $n entries, expected 0"), R.CONDS)
    nobook = caught(() -> R.run_reeval(SEED, "REEVAL_LIVE", SNAPS[LIVE], Dict{Tuple{Int,String},R.SnapExpect}(), 1, DONORS, MDONORS), "no snapshot")
    wrongg = caught(() -> R.run_reeval(SEED, "REEVAL_ZERO_C6", SNAPS[LIVE], BOOK, 2, DONORS, MDONORS), "REEVAL-SNAP")
    again = caught(() -> R.make_snapshot(SEED, LIVE, BANKS[LIVE], 1, REG1), "REG-DOUBLE")
    srcmap = all(c -> R.expected_arm_src(c) == R.REEVAL_DEF[c][1], R.CONDS) && R.REEVAL_DEF["EVOLVED_OFF_IN_LIVE"][1:2] == (OFFA, :live)
    wz = all(k -> (Wo = R.REEVAL_DEF[R.CONDS[k]][3]; all(i -> rs[k].inds[i].W === (Wo === nothing ? rs[k].used[i].W : W0), eachindex(rs[k].inds))), 1:10)
    d = "fixture bank_0 $(length(bank3)) spores, snapshots of $n $(tf(fix)); clean 10 conditions $(tf(rclean)); shared env $(tf(shared)), other vision donor detected $(tf(shared_bad)), swapped self-move donors detected $(tf(shared_md)); 10 conditions x (other arm, extra tail, tail dropped, empty, slot != k, foreign, altered W) refused $(tf(tam)); expected_len 0 fixed $(tf(ex0)), empty accepted as :extinct $(tf(acc0)), non-empty refused $(tf(rej0)); no snapshot $(tf(nobook)), wrong g $(tf(wrongg)), second pick $(tf(again)), source table $(tf(srcmap)), W override (ZERO_C6 / NOCTL_C4 = W_ZERO) $(tf(wz))"
    say("    " * d)
    (fix && rclean && shared && shared_bad && shared_md && tam && ex0 && acc0 && rej0 && nobook && wrongg && again && srcmap && wz, d)
end

# ---------------------------------------------------------------- NC-S18
nc("S18", "E2c exact boundaries: shortfall 5 (INVALID) vs 4, :extinct not INVALID, N_k 199 vs 200; n_contrib_ind 11 (non-INVALID FAIL) vs 12; 5*dsum == n PASS / n-1 FAIL, 4*nflip == n PASS / n-1 FAIL; both split directions; saturated steps kept in the denominator, s_intero fixed; both probe NCs through the overall verdict ((a) all 16 :extinct -> E0 PASS, HOLD_NO_SPATIAL_GAIN; (b) N_live_total == 0 with a non-extinct lineage -> INVALID; (c) difference >= 1 -> INVALID; (d) const W = 0 empty or flip/delta != 0 -> INVALID)") do
    # (1)
    g5 = R.probe_gate([fill(GOOD, 11); fill(SHORT, 5)]); g4 = R.probe_gate([fill(GOOD, 12); fill(SHORT, 4)])
    gx = R.probe_gate([fill(GOOD, 12); fill(EXT, 4)]); gx6 = R.probe_gate([fill(GOOD, 10); fill(EXT, 6)])
    s199 = st([[P(17, 17, 17) for _ in 1:11]; P(12, 12, 12)]); s200 = st([[P(17, 17, 17) for _ in 1:11]; P(13, 13, 13)])
    zero = R.probe_stat_from([R.ProbeInd() for _ in 1:24], 24, 24000)
    b1 = g5.status === :INSUFFICIENT && g5.n_short == 5 && g4.status === true && g4.n_short == 4 && gx.status === true && gx.n_extinct == 4 &&
         gx6.status === false && gx6.n_extinct == 6 && R.probe_class(EXT) === :extinct && !R.lineage_probe_pass(EXT) &&
         s199.n == 199 && R.probe_class(s199) === :nonextinct_shortfall && !R.lineage_probe_pass(s199) &&
         s200.n == 200 && R.probe_class(s200) === :valid && R.lineage_probe_pass(s200) &&
         zero.q === nothing && occursin("NA [zero_unique_steps]", R.fmt_probe(zero)) && R.probe_class(zero) === :nonextinct_shortfall &&
         R.probe_cause(zero) === :vision_nonunique && R.probe_cause(R.probe_stat_from([R.ProbeInd()], 1, 150)) === :survival_steps
    # (2)
    c11 = st([[P(20, 20, 20) for _ in 1:11]; [R.ProbeInd() for _ in 1:13]]); c12 = st([[P(20, 20, 20) for _ in 1:12]; [R.ProbeInd() for _ in 1:12]])
    g11 = R.probe_gate(fill(c11, 16))
    b2 = c11.n_contrib == 11 && c11.n >= 200 && !R.lineage_probe_pass(c11) && c12.n_contrib == 12 && c12.n_ind == 24 && R.lineage_probe_pass(c12) &&
         g11.status === false && g11.n_short == 0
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
    # (5) through the frozen probe_step_p22 / probe_heads_p22 on synthetic heads (12 individuals x 20 one-hot heads, s_intero alternating)
    hinps = [(ntuple(k -> Int(k == 1 + (t % 4)), 4)..., t % 2) for t in 0:19]
    run_probe(W) = st([R.probe_of(W, [(t, inp, R.ctl_to_vel(R.eval_lin30(W, inp))) for (t, inp) in enumerate(hinps)]) for _ in 1:12])
    Wsat = setw(W0, ((d, d, 1024) for d in 1:4)..., ((d, 6, 1024) for d in 1:4)...)      # every ctl_1..4 on whatever the bit: no flip
    ssat = run_probe(Wsat)
    Wint = setw(W0, ((d, 5, 1024) for d in 1:4)..., ((d, 6, -512) for d in 1:4)...)      # s_intero only
    sint = run_probe(Wint)
    fixed = all(all_inputs()) do inp
        q = R.probe_step_p22(Wint, inp)
        !q.unique || (q.flip == 0 && q.y == q.y_flip && R.unique_vis_dir(inp) == q.d)
    end
    Wx = setw(W0, ((o, 1 + (o % 4), 1) for o in 1:4)..., ((o, 6, -1) for o in 1:4)...)    # ctl_o follows another direction's bit
    sx = run_probe(Wx)
    b5 = ssat.n == 240 && ssat.q[1] == 0 && ssat.q[2] == 0 && !R.lineage_probe_pass(ssat) && sint.n == 240 && sint.q[1] == 0 &&
         sint.ni == (120, 120) && fixed && sx.q[1] == 1 && sx.q[3] == 1 && sx.q[2] < 1 // 5 && sx.q[4] < 1 // 5 && !R.lineage_probe_pass(sx)
    # (6) both runtime probe NCs through judge (16 lineages); the pair tests all on equal scores
    zs = Dict(c => zeros(Int, 16) for c in R.CONDS)
    g0ok = P(300, 0, 0); g0bad = P(300, 0, 0; mm = 1); g0none = R.ProbeInd()
    jv(; probes, gl = g0ok, gc = g0ok, gen0_empty = 0) = R.judge(; invalid_base = String[], gen0_empty = gen0_empty, scores = zs, probes = probes,
                                                                gen0_live = gl, gen0_const = gc)
    ja = jv(; probes = fill(EXT, 16))
    a6 = ja.verdict == "HOLD_NO_SPATIAL_GAIN" && ja.obs["E0"] == "PASS" && ja.obs["E1"] == "PASS" && ja.pnc.mode === :all_extinct_gen0 &&
         isempty(ja.invalid) && ja.obs["E2c"] == "FAIL" && ja.pg.n_extinct == 16
    ja2 = jv(; probes = fill(EXT, 16), gl = g0none)                         # all extinct but Gen 0 P22_LIVE_MUT 0 heads -> INVALID
    ja3 = jv(; probes = fill(EXT, 16), gl = g0bad)                          # all extinct, Gen 0 difference 1 -> INVALID
    ja4 = jv(; probes = fill(EXT, 16), gen0_empty = 16)                     # all extinct with E1 failure -> HOLD_GEN0_COLLAPSE, E0 PASS
    a6 &= startswith(ja2.verdict, "INVALID") && "PROBE_NC_LIVE_EQ_BASE" in ja2.invalid && startswith(ja3.verdict, "INVALID") &&
          ja4.verdict == "HOLD_GEN0_COLLAPSE" && ja4.obs["E0"] == "PASS"
    nz0 = st([R.ProbeInd() for _ in 1:3])                                   # a non-extinct lineage with 0 T_unique heads
    jb = jv(; probes = [fill(EXT, 15); nz0])
    b6 = startswith(jb.verdict, "INVALID") && jb.invalid == ["PROBE_NC_LIVE_EQ_BASE"] && jb.pnc.mode === :reeval_live && jb.obs["E0"] == "FAIL"
    good_mm = st([P(20, 20, 20; mm = k == 1 ? 1 : 0) for k in 1:12])
    jc_ = jv(; probes = [fill(GOOD, 15); good_mm])
    jc0 = jv(; probes = fill(GOOD, 16))
    c6 = startswith(jc_.verdict, "INVALID") && jc_.invalid == ["PROBE_NC_LIVE_EQ_BASE"] && isempty(jc0.invalid) && jc0.pnc.live_eq
    jd1 = jv(; probes = fill(GOOD, 16), gc = g0none); jd2 = jv(; probes = fill(GOOD, 16), gc = P(300, 1, 0)); jd3 = jv(; probes = fill(GOOD, 16), gc = P(300, 1, 1))
    jd4 = jv(; probes = fill(EXT, 16), gc = g0none)
    d6 = all(j -> startswith(j.verdict, "INVALID") && j.invalid == ["PROBE_NC_CONST_W_ZERO"], (jd1, jd2, jd3, jd4))
    d = "(1) shortfall 5 -> $(g5.status), 4 -> $(g4.status), extinct 4 -> $(gx.status), extinct 6 -> $(gx6.status) (not INVALID), N_k 199 -> $(R.probe_class(s199)) / 200 -> pass $(R.lineage_probe_pass(s200)), zero -> NA $(tf(b1)); (2) contrib 11 -> $(R.lineage_probe_pass(c11)) (gate $(g11.status), not INVALID), 12 -> $(R.lineage_probe_pass(c12)) $(tf(b2)); (3) delta 1/5 -> $(R.lineage_probe_pass(dpass)), 4/21 -> $(R.lineage_probe_pass(dfail)), flip 1/4 -> $(R.lineage_probe_pass(fpass)), 5/21 -> $(R.lineage_probe_pass(ffail)) $(tf(b3)); (4) pooled-only -> $(R.lineage_probe_pass(sp3)), ind-only -> $(R.lineage_probe_pass(sp4)) $(tf(b4)); (5) saturated n $(ssat.n) flip $(ssat.q[1]), intero-only flip $(sint.q[1]) (intero 0/1 $(sint.ni)), s_intero kept $(tf(fixed)), cross weights flip $(sx.q[1]) delta $(sx.q[2]) -> $(R.lineage_probe_pass(sx)) $(tf(b5)); (6a) all 16 :extinct -> $(ja.verdict), E0 $(ja.obs["E0"]) ($(ja.pnc.mode)); Gen 0 empty -> $(ja2.verdict), Gen 0 difference -> $(ja3.verdict), with E1 failure -> $(ja4.verdict) $(tf(a6)); (6b) N_live_total 0 -> $(jb.verdict) $(tf(b6)); (6c) difference 1 -> $(jc_.verdict) $(tf(c6)); (6d) const W=0 empty / flip / flip+delta / all extinct + empty -> INVALID $(tf(d6))"
    say("    " * d)
    (b1 && b2 && b3 && b4 && b5 && a6 && b6 && c6 && d6, d)
end

# ---------------------------------------------------------------- NC-P22-1
# a P22 world with a 2 x 2 main component at (10..11, 10..11) and a 1-cell component at (3, 3)
function move_fixture()
    w = C3.make_world_p22()
    for (x, y) in ((10, 10), (11, 10), (10, 11), (11, 11)); i = SC.site(x, y); w.B[i] = SC.port_take!(w.port, 0.5); w.C[i] = 0x01; end
    io = SC.site(3, 3); w.B[io] = SC.port_take!(w.port, 0.5); w.C[io] = 0x01
    return w, io
end
nc("P22-1", "P2-2 2400-bit move gate: 7 tampers ((1,1)->(0,2) same-total allocation, record-inclusive allocation, port +2^-20, non-target component, A, vacated C not cleared, total -2^-20) refused by the frozen verify_move_settlement; W_ZERO (c=6) frozen engine == P22_LIVE_NOMUT live! on the same germinated body over the whole life") do
    w, io = move_fixture(); tot0 = R.exact_total(w)
    mv = C3.move_main_comp_conserved!(w, 1, 0)
    clean = mv.status === :moved && mv.need == 4 && mv.u == [1, 1, 1, 1] && R.exact_total(w) == tot0 && w.C[SC.site(12, 10)] == 0x01
    tg(i) = C3.torus_shift_site(i, 1, 0)
    tampers = [
        ("(1,1)->(0,2) same total, record kept", (ww, u, comp) -> (ww.B[tg(comp[1])] += 1 / 256; ww.B[tg(comp[2])] -= 1 / 256), "MOVE-1"),
        ("(1,1)->(0,2) with the record", (ww, u, comp) -> (ww.B[tg(comp[1])] += 1 / 256; ww.B[tg(comp[2])] -= 1 / 256; u[1] -= 1; u[2] += 1), "MOVE-0"),
        ("port +2^-20", (ww, u, comp) -> (ww.port.reservoir += 2.0^-20), "MOVE-3"),
        ("non-target component +2^-20", (ww, u, comp) -> (ww.B[io] += 2.0^-20), "MOVE-4"),
        ("A +2^-20", (ww, u, comp) -> (ww.A[SC.site(5, 5)] += 2.0^-20), "MOVE-4"),
        ("vacated C not cleared", (ww, u, comp) -> (for i in comp; any(j -> tg(j) == i, comp) || (ww.C[i] = 0x01); end), "MOVE-6"),
        ("total -2^-20", (ww, u, comp) -> (ww.B[tg(comp[1])] -= 2.0^-20), "MOVE-1")]
    res = Pair{String,Bool}[]
    for (name, f, pat) in tampers
        wt, _ = move_fixture()
        push!(res, name => caught(() -> C3.move_main_comp_conserved!(wt, 1, 0; tamper_fn = f), pat))
    end
    t7 = length(res) == 7 && all(last, res)
    # the same germinated body: frozen run_p22_episode! / run_p22_deepcopy_ref (W_ZERO, c 6, force_init_body_fn = germinate_p22!)
    # == live! of a P22_LIVE_NOMUT individual
    same = true; steps = Int[]
    for sp in r_live.spores[1:3]
        nsp = respore(sp; arm = NOMA, W = W0)
        a = Vector{UInt8}[]; bb = Vector{UInt8}[]; cc = Vector{UInt8}[]
        ra = R.live!(buf, env1, R.mkind(SEED, 1, 1, NOMA, false, W0, 6, :live, nothing, nsp, :none); obs = obs_live(a))
        b1 = C3.P22Buf()
        rb = C3.run_p22_episode!(b1, env1, "W_ZERO_C6", W0, 6, :live, :off; force_init_body_fn = w -> R.germinate_p22!(b1, sp.rec), obs = obs_core(bb))
        rc = C3.run_p22_deepcopy_ref(env1, "W_ZERO_C6", W0, 6, :live, :off;
                                     force_init_body_fn = w -> (tb = SC.SimBuf(); tb.w = w; R.germinate_p22!(tb, sp.rec)), obs = obs_core(cc))
        same &= a == bb && a == cc && !isempty(a) && ra.final_digest == rb.pr.ep.final_digest == rc.pr.ep.final_digest && ra.n_spores == length(rb.pr.ep.spores)
        push!(steps, length(a))
    end
    d = "clean 4-cell move (need 4, u [1,1,1,1], exact total kept) $(tf(clean)); " * join(["$k $(tf(v))" for (k, v) in res], ", ") *
        "; W_ZERO c6 frozen in-place / deepcopy == P22_LIVE_NOMUT live! on 3 germinated bodies (steps $(steps)) $(tf(same))"
    say("    " * d)
    (clean && t7 && same, d)
end

# ---------------------------------------------------------------- NC-P22-2
nc("P22-2", "independent donor environment: tag S95-3a:donor_patch_dir != S95-0:patch_dir (words differ g 0..64, k 0..3); the main environment injected as a donor environment (vision / self-move) refused, the donor environment injected as a receiver environment refused, a self-move donor of another generation refused") do
    seed = SEED
    tags = A3.TAGS_3A[1] == "S95-3a:donor_patch_dir" && A3.TAGS_3A[1] != "S95-0:patch_dir" &&
           all(SC.derive_u32("S95-3a:donor_patch_dir", seed, g, k) != SC.derive_u32("S95-0:patch_dir", seed, g, k) for g in 0:64 for k in 0:3)
    gd = findfirst(g -> R.donor_patch_dirs(seed, g) != SC.patch_dirs(seed, g), 0:64)
    gd === nothing && error("fixture: donor dirs == main dirs for every g")
    gd -= 1
    ndiff = count(g -> R.donor_patch_dirs(seed, g) != SC.patch_dirs(seed, g), 0:64)
    okd = R.run_donor_audited!(C3.P22Buf(), seed, gd, W_REF, "VISION_DONOR", 0)
    clean = okd.dirs == R.donor_patch_dirs(seed, gd) && okd.env_g == gd
    i1 = caught(() -> R.run_donor_audited!(C3.P22Buf(), seed, gd, W_REF, "VISION_DONOR", 0; env = R.genv(seed, gd)), "DONOR-ENV")
    i2 = caught(() -> R.run_donor_audited!(C3.P22Buf(), seed, gd, W0, "SELF_MOVE_DONOR", 1; env = R.genv(seed, gd)), "DONOR-ENV")
    i3 = caught(() -> R.live!(buf, R.denv(seed, gd), R.mkind(seed, gd, 1, LIVE, true, W0, 6, :live, nothing, nothing, :none)), "ENV")
    i4 = caught(() -> R.live!(buf, R.genv(seed, gd), R.mkind(seed, gd + 1, 1, LIVE, true, W0, 6, :live, nothing, nothing, :none)), "LIVE: env")
    e = SNAPS[LIVE][1]
    md0 = R.run_donor_audited!(C3.P22Buf(), seed, 0, e.sp.W, "SELF_MOVE_DONOR", e.slot)          # g 0 instead of G = 1
    i5 = caught(() -> R.run_reeval(seed, "REEVAL_YOKED_MOVE", SNAPS[LIVE], BOOK, 1, DONORS, merge(MDONORS, Dict((seed, e.slot) => md0))), "another environment")
    d = "tags separated $(tf(tags)); donor dirs differ from main dirs in $ndiff/65 generations (first g $gd); clean donor env $(tf(clean)); main env as vision donor $(tf(i1)), as self-move donor $(tf(i2)); donor env as receiver $(tf(i3)); env of another generation $(tf(i4)); self-move donor of g 0 for G = 1 $(tf(i5))"
    say("    " * d)
    (tags && ndiff >= 2 && clean && i1 && i2 && i3 && i4 && i5, d)
end

# ---------------------------------------------------------------- NC-P22-3
nc("P22-3", "REEVAL_YOKED_MOVE self-policy donor: another individual's weights (swapped donor and a donor run on another W), no shift (shift = 0) and an unpaid move on the receiver's body refused") do
    rc = reeval("REEVAL_YOKED_MOVE")
    mv_clean = sum(x.ms.moves for x in rc.inds)
    ks = [e.slot for e in SNAPS[LIVE]]
    kd = findfirst(k -> SNAPS[LIVE][k].sp.W !== SNAPS[LIVE][1].sp.W, 2:length(ks))
    kd === nothing && error("fixture: every snapshot spore has the same weights")
    k2 = ks[kd+1]
    c1a = caught(() -> reeval("REEVAL_YOKED_MOVE"; md = merge(MDONORS, Dict((SEED, ks[1]) => MDONORS[(SEED, k2)]))), "other weights")
    mdw = R.run_donor_audited!(C3.P22Buf(), SEED, 1, SNAPS[LIVE][kd+1].sp.W, "SELF_MOVE_DONOR", ks[1])
    c1b = caught(() -> reeval("REEVAL_YOKED_MOVE"; md = merge(MDONORS, Dict((SEED, ks[1]) => mdw))), "other weights")
    c2 = caught(() -> reeval("REEVAL_YOKED_MOVE"; ym_shift = 0), "shift 0") &&
         caught(() -> reeval("REEVAL_YOKED_MOVE"; ym_shift = R.yoked_shift_3a(SEED, 1, 1) + 1), "YOKED-MOVE: shift")
    # an unpaid move on the receiver's body: a commanded replay of the moving vision donor on a germinated body
    e = SNAPS[LIVE][1]
    seq = R.shifted_vel(DONORS[(SEED, 1)].vel_cmd, R.yoked_shift_3a(SEED, 1, e.slot))
    ind = R.mkind(SEED, 1, e.slot, "REEVAL_YOKED_MOVE", false, e.sp.W, 6, :live, nothing, e.sp, :none; move = seq)
    rpaid = R.live!(buf, env1, ind)
    c3a = rpaid.ms.moves > 0 && caught(() -> R.live!(buf, env1, ind; tamper = :free_move), "MOVE-1")
    c3b = mv_clean > 0 ? caught(() -> reeval("REEVAL_YOKED_MOVE"; tamper = :free_move), "MOVE-1") : true
    d = "clean YOKED_MOVE ($(length(rc.inds)) individuals, $mv_clean moves on the receivers); swapped donor of another individual $(tf(c1a)), donor run on another W $(tf(c1b)); shift 0 / shift + 1 $(tf(c2)); unpaid move on a germinated receiver ($(rpaid.ms.moves) paid moves clean) $(tf(c3a)), inside run_reeval $(mv_clean > 0 ? tf(c3b) : "n/a (no move)")"
    say("    " * d)
    (c1a && c1b && c2 && c3a && c3b, d)
end

# ---------------------------------------------------------------- NC-P22-4
# The brake / axis suite on a probe function pfn(W, inp) -> (unique, d, flip, dir_score, y, y_flip).
function brake_suite(pfn)
    vb = zeros(Int16, 30)
    for o in 1:3; vb[R.lin_idx(o, 6)] = -128; end
    vb[R.lin_idx(4, 6)] = 128                                    # ctl_N always on
    vb[R.lin_idx(5, 1)] = -256; vb[R.lin_idx(5, 6)] = 128        # brake iff the E bit is off
    WB = Tuple(vb)::R.Lin30
    brake = all(i -> (p = pfn(WB, (1, 0, 0, 0, i)); p.d == 1 && p.y == (0, -1) && p.y_flip == (0, 0) && p.flip == 1 && p.dir_score == 0), 0:1) &&
            R.eval_lin30(WB, (1, 0, 0, 0, 0)) == (0, 0, 0, 1, 0) && R.eval_lin30(WB, (0, 0, 0, 0, 0)) == (0, 0, 0, 1, 1)
    vo = zeros(Int16, 30)
    for o in 1:3; vo[R.lin_idx(o, 6)] = -128; end
    vo[R.lin_idx(4, 1)] = 256; vo[R.lin_idx(4, 6)] = -128        # E on -> north, no brake
    WO = Tuple(vo)::R.Lin30
    orth = all(i -> (p = pfn(WO, (1, 0, 0, 0, i)); p.y == (0, -1) && p.y_flip == (0, 0) && p.flip == 1 && p.dir_score == 0), 0:1)
    ins = [x for x in all_inputs() if R.unique_vis_dir(x) > 0]
    axis = all(x -> (p = pfn(W_REF, x); p.flip == 1 && p.dir_score == 1 && p.y == SC.DIRS[p.d] && p.y_flip == (0, 0)), ins)
    va = zeros(Int16, 30)
    for d in 1:4; va[R.lin_idx(d, d)] = -256; va[R.lin_idx(d, 6)] = 128; end
    WA = Tuple(va)::R.Lin30
    anti = all(x -> (p = pfn(WA, x); p.flip == 1 && p.dir_score == -1 && p.y == (-SC.DIRS[p.d][1], -SC.DIRS[p.d][2])), ins)
    return (brake = brake, orth = orth, axis = axis, anti = anti, pass = brake && orth && axis && anti)
end
# A probe that ignores ctl_5 (the implementation error NC-P22-4 must refuse).
function naive_probe(W::R.Lin30, inp::NTuple{5,Int})
    d = R.unique_vis_dir(inp)
    d == 0 && return (unique = false, d = 0, flip = 0, dir_score = 0, y = (0, 0), y_flip = (0, 0))
    v(c) = (c[1] - c[2], c[3] - c[4])
    fi = ntuple(k -> k == d ? 0 : inp[k], 5)
    y = v(R.eval_lin30(W, inp)); yf = v(R.eval_lin30(W, fi))
    return (unique = true, d = d, flip = Int(yf != y), dir_score = sign(-(R.proj_dir(d, yf) - R.proj_dir(d, y))), y = y, y_flip = yf)
end
nc("P22-4", "P2-2 axis-aligned probe with the brake: E bit off turns north (0,-1) into a brake stop (0,0) -> flip 1, dir_score 0; orthogonal response -> 0; axis-aligned tracking +1 and anti-tracking -1 on all 4 axes; a probe that ignores ctl_5 is refused") do
    fz = brake_suite(R.probe_step_p22)
    nv = brake_suite(naive_probe)
    # the frozen probe's y is the engine's commanded velocity (ctl_to_vel with the brake) on every input of these weights
    yeq = all(W -> all(x -> (p = R.probe_step_p22(W, x); !p.unique || p.y == R.ctl_to_vel(R.eval_lin30(W, x))), all_inputs()),
              (W_REF, W0, setw(W0, (5, 6, 1)), setw(W_REF, (5, 1, 300))))
    d = "frozen probe_step_p22: brake $(tf(fz.brake)), orthogonal 0 $(tf(fz.orth)), axis +1 $(tf(fz.axis)), anti -1 $(tf(fz.anti)), y == ctl_to_vel(eval_lin30) $(tf(yeq)); ctl_5-ignoring probe refused (brake $(nv.brake), suite $(nv.pass))"
    say("    " * d)
    (fz.pass && yeq && !nv.pass && !nv.brake, d)
end

# ---------------------------------------------------------------- record
ids = [x[1] for x in RESULTS]
npass = count(x -> x[2], RESULTS)
allp = npass == R.NC_COUNT && length(RESULTS) == R.NC_COUNT && ids == R.NC_IDS
lines = ["NC-$id\t$(ok ? "PASS" : "FAIL")\t$s" for (id, ok, s) in RESULTS]
push!(lines, allp ? "ALL_22_NC_PASS" : "NC_FAIL")
mkpath(R.OUT)
write(R.NC_OUT, join(lines, "\n") * "\n")
say("passed $npass/$(length(RESULTS)); " * R.script_sha_line(R.script_shas()))
say(allp ? "ALL_22_NC_PASS" : "NC_FAIL")
allp && (R.check_nc_record(read(R.NC_OUT, String), R.script_shas()) || error("the record fails its own check"))
exit(allp ? 0 : 1)
