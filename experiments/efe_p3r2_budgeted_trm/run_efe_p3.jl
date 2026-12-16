using SHA, InteractiveUtils
include("efe_p3_core.jl")
using .EFEP3Core
const C=EFEP3Core
const ROOT=@__DIR__
const FILES=("efe_p3_core.jl","run_efe_p3.jl","efe_p3_predictions.toml")
const SPEC=normpath(joinpath(ROOT,"../..",C.config["meta"]["spec"]))
digest(path)=bytes2hex(open(sha256,path))
function verify_manifest(body)
    found=Set{String}()
    for line in split(body,'\n')
        isempty(strip(line)) && continue
        startswith(strip(line),"#") && continue
        m=match(r"^([a-fA-F0-9]{64})\s+\*?(.+)$",line)
        isnothing(m) && error("invalid SHA-256 line")
        name=basename(m[2])
        name in found && error("duplicate entry")
        path=name in FILES ? joinpath(ROOT,name) : name==basename(SPEC) ? SPEC : error("unknown entry")
        any(base -> normpath(joinpath(base,m[2]))==path,
            (ROOT,dirname(ROOT),dirname(dirname(ROOT)))) || error("path mismatch")
        lowercase(m[1])==digest(path) || error("digest mismatch: $name")
        push!(found,name)
    end
    all(in(found),FILES) && basename(SPEC) in found || error("incomplete freeze")
    bytes2hex(sha256(body))
end
function verify(path)
    basename(path)==C.config["meta"]["freeze"] || error("wrong freeze filename")
    verify_manifest(read(path,String))
end
function require_pass(hash,stamp)
    stamp==hash*"\n" || error("dev pass required")
end
function exclusive(path,hash)
    fs=Base.Filesystem
    io=fs.open(path,fs.JL_O_WRONLY | fs.JL_O_CREAT | fs.JL_O_EXCL,0o600)
    try
        write(io,hash*"\n")
    finally
        close(io)
    end
end
function rejects(f)
    try
        f()
    catch err
        err isa ErrorException || rethrow()
        return true
    end
    false
end

function u1()
    @assert isbitstype(LocalObs)
    @assert fieldnames(LocalObs)==(:r_here,:r_l,:r_r,:r_u,:r_d,:w_here,:w_l,:w_r,
        :w_u,:w_d,:vx,:vy,:dx_prop,:dy_prop,:e_body,:membrane)
    @assert fieldtypes(LocalObs)==(ntuple(_->Int64,5)...,ntuple(_->Float64,9)...,Int64,Int64)
    source=read(joinpath(ROOT,FILES[1]),String)
    policies=split(split(source,"# BEGIN POLICIES")[2],"# END POLICIES")[1]
    @assert !occursin(r"\b(World|step!|step_body!|step_wave!|observe|distance2|reward)\s*[\(\.:]?",policies)
    @assert !occursin(r"@fastmath|\b(muladd|fma|sum|reward)\s*\(",source)
    @assert length(P.cycles)==length(unique(P.cycles))==6
    for p in P.cycles
        orbit=Int[]
        i=1
        for _ in 1:6
            push!(orbit,i)
            i=p[i]
        end
        @assert length(unique(orbit))==6 && i==1
    end
    @assert M.transition==36 && M.head==4 && M.per_round==M.transition+M.head==40
    @assert M.mac_limit==M.kmax*M.per_round==(9+6)*M.hidden==120
    @assert C.BURN==5 && F.h_plan==2
    V=Vector{Float64}
    W=Matrix{Float64}
    B=Vector{C.Example}
    Q=NTuple{2,Float64}
    checks=((step_wave!,Tuple{World,Int}),(step_body!,Tuple{World,Int,Bool}),
        (observe,Tuple{World}),(C.diffuse!,Tuple{World}),(act!,Tuple{Agent,LocalObs}),
        (C.steer,Tuple{LocalObs,Int}),(I_epi,Tuple{Q,Int}),(Risk_int,Tuple{Agent,LocalObs,Int}),
        (C.survival,Tuple{Agent,LocalObs,Int}),(C.infer!,Tuple{Agent,Int}),
        (C.features,Tuple{V,V,Int,Bool}),(C.uncertainty,Tuple{Audit,Symbol,W,V}),
        (C.product,Tuple{Audit,Symbol,W,V}),(C.mac!,Tuple{Audit,Symbol,Float64,Float64,Float64}),
        (C.outer!,Tuple{Audit,W,V,V}),(C.mlp,Tuple{Audit,Symbol,Vector{W},Int,Int}),
        (C.bptt!,Tuple{Audit,Vector{W},Vector{W},W,B,Bool}),
        (C.mlp_grad!,Tuple{Audit,Vector{W},Vector{W},B}),
        (C.adam!,Tuple{Audit,W,W,W,W,Int,Int,Bool}),(train!,Tuple{Agent}),
        (C.perceive!,Tuple{Agent,LocalObs}),(plan!,Tuple{Agent,LocalObs}),
        (C.soft,Tuple{V}),(C.transition,Tuple{W}))
    for (fn,types) in checks
        ir=sprint(io->code_llvm(io,fn,types;raw=true,debuginfo=:none))
        @assert !occursin(r"llvm\.(?:fma|fmuladd)\.|\b(?:contract|fast|reassoc)\b",ir) fn
    end
    for j in 1:6
        b=World(seeds.calib_seed)
        b.g=j
        b.dx_prop,b.dy_prop=Float64.(C.SITES[j])
        i,l=C.site(b,j)
        b.x,b.y=Float64(i),Float64(l)
        a=policy(:TRM_ADAPT,seeds.calib_seed)
        C.perceive!(a,observe(b))
        @assert a.label==0
        b.R[i,l]=P.r_pulse
        b.E_env-=P.r_pulse
        C.perceive!(a,observe(b))
        @assert a.label==b.g
        C.diffuse!(b)
        step_body!(b,IDLE,true)
        @assert energy(b)==C.E0
    end
    println("U1 orbits=6x6 local_labels=6/6 conservation_error=0 LLVM_flags=0/",length(checks),
        " external_reward=0 lookahead_step=0 MAC=120/120")
end
function compare(mode,actual)
    for (key,pred) in sort(collect(predictions[mode]);by=first)
        v=actual[key]
        if ismissing(v)
            println("prediction $mode $key predicted=$pred actual=missing (donor不足)")
            continue
        end
        println("prediction $mode $key predicted=$pred actual=$v diff=$(v-pred) match=$(v==pred)")
    end
end
function u2()
    b=World(seeds.calib_seed)
    center=0.0
    info=noise=match=n=0
    last_ok=0
    gap=P.probe_obs_gap
    @assert C.band.([1.,1.0001,3.4999,3.5,5.4999,5.5])==[0,1,1,2,2,3]
    for x in 1:6, r in 1:3
        C.begin_cycle!(b)
        b.x0,b.r0=x,r
        seq=zeros(2,P.u_explore_end)
        for u in 1:P.t_cyc
            step_wave!(b,u)
            u>P.u_explore_end && continue
            center=max(center,abs(b.W[b.i0,b.j0]))
            for (j,k) in enumerate((b.s,3-b.s))
                seq[j,u]=C.quantize(b.W[b.i0,C.probe(b,k)])
            end
        end
        # Every arrival for which the four aligned samples fit before shutoff.
        for start in 1:(P.u_explore_end-3gap)
            n+=1
            for j in 1:2
                a=policy(:TRM_ADAPT,seeds.calib_seed)
                for u in start:P.u_explore_end
                    a.elapsed=u-1
                    C.sample!(a,seq[j,u]) && break
                end
                @assert a.points==4
                v=C.decode(a.samples)
                if j==1
                    info+=C.consistent(a.samples)
                    match+=v==(x,r)
                    if start==P.u_explore_end-3gap
                        last_ok+=v==(x,r) && (C.consistent(a.samples) || C.allow_relaxed(a,b.s))
                        v==(x,r) || println("U2 last arrival mismatch x=$x r=$r samples=",a.samples)
                    end
                else
                    noise+=C.consistent(a.samples)
                end
            end
        end
    end
    println("U2 n=$n info=$(info/n) decode=$(match/n) noise=$(noise/n) center=$center")
    println("U2 last_arrival=$last_ok/18 all_arrivals_exact=",match==n)
    @assert info/n>=G.info_min && match/n>=G.decode_min && match==n
    @assert last_ok==18
    @assert noise/n<G.noise_max && center<G.center_max
    match/n
end
function u2b(decode)
    band=seeds.balance_start:seeds.balance_end
    counts=Int[]
    for k in (:ORACLE,:UNIFORM_6)
        rows=[episode(k,s) for s in band]
        n=count(r->r.complete,rows)
        push!(counts,n)
        println("U2b $k=$n/32 energy_deaths=",count(r->r.remaining==0,rows),
                " membrane_deaths=",count(r->r.membrane==0,rows),
                " started=",sum(r.started for r in rows)," labels=",sum(r.labels for r in rows))
    end
    compare("unit",Dict("decode"=>decode,"oracle"=>counts[1],"uniform"=>counts[2]))
    counts[1]>=G.oracle_min && counts[2]<=G.uniform_max || error("U2b FAIL 設計差し戻し")
end
function u3()
    q=C.PRIOR
    n=I_epi(q,1)
    @assert n===I_epi(q,2)>0 && I_epi((1.,0.),2)===I_epi((0.,1.),1)===0.0
    println("U3 I_N=I_S=$n I_noise=0.0")
    fixed=policy(:TRM_FIXED_K3,seeds.calib_seed)
    stops=fill(-1,2,P.n_cyc)
    for i in 1:2
        fixed.decoded=(i,i)
        C.infer!(fixed,P.e_body_init)
        stops[i,F.late_start]=fixed.k
    end
    late=late_stats([(;stops,started=F.late_start)])
    @assert late.k_late===3.0 && late.k_late_per_cycle===6.0 && late.late_infer_count==2
    println("U3 TRM_FIXED_K3 ",late)
    for k in GROUPS
        a=policy(k,seeds.calib_seed)
        for r in 1:3
            C.anchor!(a,1,nothing)
            a.decoded=(1,r)
            before=a.audit.executed
            C.infer!(a,P.e_body_init)
            actual=a.audit.executed-before
            expected=k in (:NONREC_MATCH,:NONREC_CHEAP) ? 120 :
                min(a.k,r)*36+(k==:TRM_RL_STOP ? 0 : 4a.k)
            @assert actual==expected && a.debit==P.c_rec*a.k
            @assert a.k==(k==:TRM_RL_STOP ? r : k==:TRM_FIXED_K0 ? 0 :
                k in (:TRM_FIXED_K1,:NONREC_CHEAP) ? 1 : 3)
        end
        append!(a.mem.buf,[(1,1,2),(2,2,4),(3,3,6)])
        train!(a)
        m=a.audit
        if k in (:NONREC_MATCH,:NONREC_CHEAP)
            @assert m.optimizer==4*(120+8+6)*M.epochs
            @assert all(b->any(!iszero,b),a.mem.weights[3:4])
        elseif k==:TRM_ADAPT
            rl=policy(:TRM_ADAPT_RL,seeds.calib_seed)
            append!(rl.mem.buf,a.mem.buf)
            train!(rl)
            @assert rl.mem.weights[2]==a.we_rl_shadow && rl.audit.head==a.shadow_audit.head
            a.mem.weights[2].=0
            a.mem.weights[2][1]=-100
            a.we_rl_shadow.=0
            a.decoded=(1,3)
            test=deepcopy(a)
            C.infer!(test,P.e_body_init)
            @assert test.k==1 && test.shadow_k==3 && test.audit.executed-m.executed==40
        end
        @assert m.forward==M.epochs*(k in (:NONREC_MATCH,:NONREC_CHEAP) ? 360 : 216)
        println("U3 $k reserve=$(m.reserved) actual=$(m.executed) charge=$(m.rounds*P.c_rec)",
            " train=$(C.training(m)) forward=$(m.forward) backward=$(m.backward) head=$(m.head) optimizer=$(m.optimizer)")
    end
    for kind in (:TRM_ADAPT,:TRM_ADAPT_RL,:TRM_RL_STOP)
        a=policy(kind,seeds.calib_seed)
        a.decoded=(1,3)
        C.infer!(a,M.guard+P.c_rec)
        @assert a.k==1 && a.debit==P.c_rec
    end
    for r in 1:3
        a=policy(:TRM_ADAPT,seeds.calib_seed)
        w=a.mem.weights
        d=zero.(w)
        C.bptt!(a.audit,d,w,C.transition(w[1]),[(1,r,2)],false)
        function loss()
            z=C.onehot(1,6)
            for t in 1:r
                z=C.product(Audit(),:forward,C.transition(w[1]),z)
            end
            -log(z[2])
        end
        h=1e-5
        err=0.0
        for i in eachindex(w[1])
            x=w[1][i]
            w[1][i]=x+h
            hi=loss()
            w[1][i]=x-h
            lo=loss()
            w[1][i]=x
            err=max(err,abs(d[1][i]-(hi-lo)/(2h)))
        end
        @assert err<1e-7 && maximum(abs,d[1])>0
        println("U3 BPTT r=$r max_error=$err")
    end
end
function fingerprint(seed;shadow=true)
    io=IOBuffer()
    row=episode(:TRM_ADAPT,seed;trace=io,shadow=shadow)
    @assert row.common==(shadow ? count(>=(0),row.stops) : 0)
    bytes2hex(sha256(take!(io))),row.labels,C.training(row.audit)
end
function u4()
    b=World(seeds.calib_seed)
    d=deepcopy(b)
    d.s=3-b.s
    d.g=6
    d.x0=5
    d.r0=1
    d.cycle=mod1(b.cycle+1,6)
    d.W[1,1]=99.
    d.R[1,1]=99
    @assert observe(b)===observe(d)
    for k in GROUPS
        a=policy(k,seeds.calib_seed)
        other=deepcopy(a)
        @assert act!(a,observe(b))==act!(other,observe(d))
        @assert repr(a)==repr(other)
    end
    a=policy(:TRM_ADAPT,seeds.calib_seed)
    a.mem.q=(0.01,0.99)
    push!(a.mem.buf,(1,1,2))
    train!(a)
    donor=deepcopy(a.mem)
    donor.q=(0.99,0.01)
    for kind in C.INTERVENTIONS
        copy_a=deepcopy(a)
        C.intervene!(copy_a,kind,donor)
        @assert copy_a.mem.buf==a.mem.buf
        @assert copy_a.mem.q==(kind==:ABL_AUE_ZERO ? C.PRIOR : kind==:SWAP_HISTORY ? donor.q : a.mem.q)
        @assert copy_a.mem.weights==(kind==:ABL_HEAD_ZERO ? C.initial(a.kind,a.seed) : a.mem.weights)
    end
    for phase in (:PHASE_EXPLORE,:PHASE_TARGET)
        if phase==:PHASE_TARGET
            a.decoded=(1,1)
            a.elapsed=35
            a.seen[2]=true
        end
        before=repr(a)
        picks=C.counterfactual(a,observe(b),donor)
        ref=deepcopy(a)
        C.decide!(ref,observe(b))
        @assert before==repr(a) && length(picks)==4 && picks[1]==ref.choice
    end
    rows=fingerprint.(seeds.sha_seeds)
    @assert rows==fingerprint.(seeds.sha_seeds;shadow=false)
    hashes=first.(rows)
    script="include("*repr(joinpath(ROOT,FILES[2]))*"); foreach(println,first.(fingerprint.(seeds.sha_seeds)))"
    child=readlines(`$(Base.julia_cmd()) --startup-file=no --project=$(dirname(dirname(ROOT))) -e $script`)
    @assert child==hashes && length(unique(hashes))==3 && sum(r[2] for r in rows)>0
    println("U4 blanket=PASS SHA256=",join(hashes,",")," labels=",getindex.(rows,2)," train=",last.(rows))
end
function u5()
    for mode in ("dev","eval")
        @assert all(k->haskey(predictions[mode],string(k)),GROUPS) && haskey(predictions[mode],"late")
    end
    manifest=join((digest(joinpath(ROOT,f))*"  "*f for f in FILES),"\n")
    @assert rejects(()->verify_manifest(manifest))
    manifest*="\n"*digest(SPEC)*"  "*relpath(SPEC,ROOT)
    hash=verify_manifest(manifest)
    @assert rejects(()->verify_manifest(""))
    @assert rejects(()->verify_manifest(repeat("0",64)*manifest[65:end]))
    @assert rejects(()->verify_manifest(manifest*"\n"*manifest))
    @assert rejects(()->require_pass(hash,nothing)) && rejects(()->require_pass(hash,"wrong\n"))
    require_pass(hash,hash*"\n")

    @assert seeds.dev_end-seeds.dev_start==seeds.eval_end-seeds.eval_start==seeds.balance_end-seeds.balance_start==31
    @assert isdisjoint(seeds.dev_start:seeds.dev_end,seeds.eval_start:seeds.eval_end) &&
            isdisjoint(seeds.dev_start:seeds.dev_end,seeds.balance_start:seeds.balance_end) &&
            isdisjoint(seeds.eval_start:seeds.eval_end,seeds.balance_start:seeds.balance_end)
    println("U5 freeze, eval refusal, predictions=PASS")
end
function unit()
    u1()
    u2b(u2())
    u3()
    u4()
    u5()
    println("U1〜U5 ALL_UNIT_PASS")
end

ratio(x,n)=n==0 ? NaN : x/n
function late_stats(rows)
    late_live=sum(max(0,r.started-F.late_start+1) for r in rows)
    rounds=late_infer_count=0
    for r in rows, c in F.late_start:r.started, k in view(r.stops,:,c)
        k<0 && continue
        rounds+=k
        late_infer_count+=1
    end
    (;late_live,late_infer_count,k_late=ratio(rounds,late_infer_count),
      k_late_per_cycle=ratio(rounds,late_live))
end
function aggregate(kind,rows)
    n=length(rows)
    total(k)=sum(getproperty(r,k) for r in rows)
    audit(k)=sum(getproperty(r.audit,k) for r in rows)
    late_n=P.n_cyc-F.late_start+1
    live=total(:started)
    ks=late_stats(rows)
    stats=(;completed=total(:complete),mean_correct=total(:correct)/n,
        correct_total=total(:correct)/(P.n_cyc*n),late=total(:late)/(late_n*n),
        live,ks...,conditional_total=ratio(total(:correct),live),
        conditional_late=ratio(total(:late),ks.late_live),labels=total(:labels),
        noisy_stay=ratio(total(:noisy),total(:steps)),info_visit=ratio(total(:visits),total(:cycles)),
        cost=ratio(audit(:paid),live),
        reserved=audit(:reserved),executed=audit(:executed),charged_rounds=audit(:rounds),
        rec_energy=audit(:paid),forward=audit(:forward),backward=audit(:backward),
        head=audit(:head),optimizer=audit(:optimizer),training=sum(C.training(r.audit) for r in rows))
    println(kind," ",stats)
    stats
end
function donor_for(row,rows)
    for d in rows
        if d.seed != row.seed && d.s != row.s && d.cycle != row.cycle && d.history!==nothing
            return d.history
        end
    end
    nothing
end
function probes(rows,donors)
    both=0
    flips=zeros(Int,3,2)
    for (row,donor) in zip(rows,donors)
        snap=row.snapshots
        haskey(snap,0) && haskey(snap,row.s) || continue
        both+=1
        for (i,key) in enumerate((0,row.s))
            a,o=snap[key]
            picks=C.counterfactual(a,o,donor)
            for j in 1:3
                flips[j,i]+=picks[1]!=picks[j+1]
            end
        end
    end
    rates=flips./both
    println("N12_both=$both PHASE_EXPLORE PHASE_TARGET ",C.INTERVENTIONS," ",rates)
    both>=G.both_min && rates[1,1]>=G.flip_min && rates[1,2]<=G.flip_max &&
        rates[2,1]<=G.flip_max && rates[2,2]>=G.flip_min &&
        rates[3,1]>=G.flip_min && rates[3,2]>=G.flip_min
end
function evaluate(band,mode)
    rows=[episode(:TRM_ADAPT,s) for s in band]
    donors=[donor_for(r,rows) for r in rows]
    have_donors=!any(isnothing,donors)
    have_donors || println("T5 FAIL 有効な異環境の交換履歴が不足、SWAP_HISTORY 評価不能")
    base=Dict(:TRM_ADAPT=>aggregate(:TRM_ADAPT,rows))
    probe_pass=have_donors && probes(rows,donors)
    common=sum(r.common for r in rows)
    agree=sum(r.agree for r in rows)
    for kind in GROUPS[2:end]
        kind==:SWAP_HISTORY && !have_donors && continue
        others=[episode(kind,s;donor=kind==:SWAP_HISTORY ? d : nothing) for (s,d) in zip(band,donors)]
        base[kind]=aggregate(kind,others)
    end
    a,rl,stop,fixed=base[:TRM_ADAPT],base[:TRM_ADAPT_RL],base[:TRM_RL_STOP],base[:TRM_FIXED_K3]
    gap(k)=a.completed-base[k].completed
    diff(k)=a.late-base[k].late
    beats(k,n,l)=gap(k)>=n && diff(k)>=l
    t2=a.noisy_stay<G.noisy_stay_max && a.info_visit>=G.info_visit_min &&
        beats(:TRM_PA_SHUFFLE,G.shuffle_complete,G.shuffle_late)
    t3=all(k->beats(k,G.mlp_complete,G.mlp_late) &&
        a.mean_correct-base[k].mean_correct>=G.mlp_correct,(:NONREC_MATCH,:NONREC_CHEAP))
    t4=all(k->beats(k,G.fixed_complete,G.fixed_late),(:TRM_FIXED_K0,:TRM_FIXED_K1)) &&
        a.k_late<=G.k_max && rl.k_late<=G.rl_max && a.cost<fixed.cost-G.saving &&
        a.completed>=fixed.completed-G.loss_max && common>0
    for k in (:TRM_ADAPT,:TRM_ADAPT_RL)
        delta=base[k].completed-stop.completed
        println("T4(c) $k vs TRM_RL_STOP ΔC=$delta/32 ΔE=$(base[k].cost-stop.cost) energy/cycle")
        delta<G.specific_min && println("$k 決定論的カウンタを超える学習停止ヘッド固有の生存効果は未立証")
    end
    same=ratio(agree,common)
    println("TRM_ADAPT vs TRM_ADAPT_RL (同一決定・影ヘッド) 停止巡数一致率=$(100*same)% ($agree/$common)")
    same>=G.agreement && println("カウンタ非依存の収束読取りの主張を取り下げる")
    t5=probe_pass && all(k->gap(k)>=G.ablation_complete || diff(k)>=G.ablation_late,
        (:ABL_HEAD_ZERO,:SWAP_HISTORY))
    actual=Dict{String,Union{Missing,Real}}(string(k)=>(haskey(base,k) ? base[k].completed : missing) for k in GROUPS)
    actual["late"]=a.late
    compare(mode,actual)
    println("T1=true T2=$t2 T3=$t3 T4=$t4 T5=$t5 phenomenal_claim=$phenomenal_claim")
    println("T3 の範囲は 120 MAC 上限下での重み共有反復合成の帰納的偏りによるオンライン標本効率に限定")
    mode=="eval" && !t3 && println("TRM を過剰装備として棄却")
    t2 && t3 && t4 && t5
end
function main(args)
    args==["--mode","unit"] && return unit()
    length(args)==4 && args[1]=="--mode" && args[2] in ("dev","eval") &&
        args[3]=="--freeze" || error("--mode unit | --mode dev|eval --freeze <path>")
    mode,path=args[2],args[4]
    hash=verify(path)
    stamp=joinpath(ROOT,"dev_pass.stamp")
    if mode=="eval"
        require_pass(hash,isfile(stamp) ? read(stamp,String) : nothing)
    end
    unit()
    @assert verify(path)==hash
    mode=="eval" && exclusive(joinpath(ROOT,"eval_started.stamp"),hash)
    band=mode=="dev" ? (seeds.dev_start:seeds.dev_end) : (seeds.eval_start:seeds.eval_end)
    if evaluate(band,mode) && verify(path)==hash
        mode=="dev" && exclusive(stamp,hash)
        println("VERDICT: EFE_P3_PASS")
    else
        println("VERDICT: EFE_P3_FAIL")
        exit(1)
    end
end
if abspath(PROGRAM_FILE)==abspath(@__FILE__)
    main(ARGS)
end
