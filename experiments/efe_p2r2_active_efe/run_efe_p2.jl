using SHA, InteractiveUtils
include("efe_p2_core.jl")
using .EFEP2Core
const C=EFEP2Core
const ROOT=@__DIR__
const FILES=("efe_p2_core.jl","run_efe_p2.jl","efe_p2_predictions.toml")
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
    basename(path)=="freeze-efe-p2r2.txt" || error("wrong freeze filename")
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
    for (fn,types) in ((step_wave!,Tuple{World,Int}),(step_body!,Tuple{World,Int,Bool}),
            (observe,Tuple{World}),(C.diffuse!,Tuple{World}),(act!,Tuple{Agent,LocalObs}),
            (Risk_int,Tuple{Agent,LocalObs,Int}),(I_epi,Tuple{C.Q8,Int}),
            (C.survival,Tuple{C.Q8,Tuple{Bool,Bool},Float64,Float64,Int,Int,Int,Int,Int}))
        ir=sprint(io -> code_llvm(io,fn,types;raw=true,debuginfo=:none))
        @assert !occursin(r"llvm\.(?:fma|fmuladd)\.|\b(?:contract|fast|reassoc)\b",ir)
    end
    b=World(0)
    a=policy(:DARK_ROOM_IDLE,0)
    for u in 1:P.t_cyc
        step!(b,a,u)
        @assert energy(b)==C.E0 && b.E_body==P.e_body_init-u*C.BURN
    end
    @assert b.E_env==P.e_env_init && maximum(b.R)==0
    println("U1 conservation_error=0 LLVM_flags=0 external_reward=0 lookahead_step=0")
end
function u2()
    b=World(seeds.calib_seed)
    C.begin_cycle!(b)
    info=Int[]
    noise=Int[]
    center=0.0
    for u in 1:P.u_explore_end
        step_wave!(b,u)
        center=max(center,abs(b.W[b.i0,b.j0]))
        for (seq,k) in ((info,b.s),(noise,3-b.s))
            v=C.quantize(b.W[b.i0,C.probe(b,k)])
            push!(seq,abs(v)>P.probe_obs_thresh ? Int(sign(v)) : 0)
        end
    end
    gap=P.probe_obs_gap
    function agreement(seq)
        idx=1:length(seq)-gap
        count(i -> seq[i] != 0 && seq[i]==seq[i+gap],idx)/length(idx)
    end
    im,nm=agreement(info),agreement(noise)
    println("U2 calib_info_match=$im calib_noise_match=$nm calib_center_max=$center")
    @assert im>=G.calib_info_match_min && nm<G.calib_noise_match_max && center<G.calib_center_max
end
function memory_checks()
    # Drive only the sensory interface, with no episode or latent labels.
    sample(y,w,r,x,e)=LocalObs(r,0,0,0,0,w,0.,0.,0.,0.,0.,0.,x,y,e,P.membrane_max)
    probe=sample(P.probe_dist,P.probe_amp,0,0,P.e_body_init)
    found=sample(0,0.,1,-P.site_dist,P.e_body_init)
    low=sample(0,0.,0,0,P.e_forget_thresh-1)
    for kind in (:EFE_INTACT,:RISK_ONLY,:MEM_RESET,:PASSIVE,:CURIOSITY_ERR)
        a=policy(kind,1)
        prior=a.q
        a.choice=PROBE_N
        for t in 1:P.probe_obs_gap
            C.perceive!(a,probe)
            @assert a.q===prior
        end
        C.perceive!(a,probe)
        @assert a.seen[1] && a.q===C.normalize(C.joint(prior,PROBE_N,(1,1)))
        expected=C.marginal(C.result(a.q,1))
        C.perceive!(a,found)
        @assert a.outcome && a.ep===expected
        C.anchor!(a)
        saved=kind==:MEM_RESET ? C.PRIOR : expected
        @assert a.ep===saved && a.q===C.expand(saved)
        C.perceive!(a,low)
        @assert a.ep===ntuple(i->0.95*saved[i]+0.05*0.25,4)
    end
    center=sample(0,0.,0,0,P.e_body_init)
    for h in F.h_plan_grid
        a=policy(:EFE_INTACT,0,F.eps_base,h)
        @assert Risk_int(a,center,GO_L)==Risk_int(a,center,GO_R)>0
        @assert Risk_int(a,center,PROBE_N)>Risk_int(a,center,STAY)
        act!(a,center)
        @assert a.choice in (PROBE_N,PROBE_S)
        risk=policy(:RISK_ONLY,0,F.eps_base,h)
        @assert act!(risk,center)==IDLE && risk.choice==STAY
    end
end
function u3()
    memory_checks()
    a=policy(:EFE_INTACT,0)
    n,s=I_epi(a,PROBE_N),I_epi(a,PROBE_S)
    @assert n===s && n>0
    for k in 1:2
        q=ntuple(i->C.role(i)==k ? 0.25 : 0.0,8)
        @assert I_epi(q,3-k)===0.0 && I_epi(q,k)>0.5
        post=C.normalize(C.joint(a.q,k,(1,1)))
        @assert C.pz(post,1)==C.pz(post,2)
        @assert C.marginal(C.result(post,1))[2k-1]>0.25
    end
    a.seen=(true,false)
    @assert I_epi(a,1)===0.0
    a.off=true
    @assert I_epi(a,2)===0.0
    @assert a.ep===C.PRIOR
    C.select_action!(a,GO_L)
    @assert Int(a.uncertain)==1
    C.select_action!(a,GO_R)
    @assert a.first_go==1 && Int(a.uncertain)==1
    println("U3 I_N=I_S=$n I_noise=0.0")
end
function fingerprint(seed)
    io=IOBuffer()
    episode(:EFE_INTACT,seed;trace=io)
    bytes2hex(sha256(take!(io)))
end
function u4()
    b=World(0)
    d=deepcopy(b)
    for j in axes(d.R,2), i in axes(d.R,1)
        C.distance2(b,i,j)<=1 && continue
        d.R[i,j]=i+j
        d.W[i,j]=i-j
        d.W_prev[i,j]=j
    end
    d.g=3-b.g
    d.s=3-b.s
    d.m=-b.m
    @assert observe(b)===observe(d)
    for kind in GROUPS
        a=policy(kind,0)
        other=deepcopy(a)
        @assert act!(a,observe(b))==act!(other,observe(d))
        for f in fieldnames(Agent)
            if f==:rng
                @assert a.rng.state==other.rng.state
            else
                @assert getfield(a,f)===getfield(other,f)
            end
        end
    end
    hashes=fingerprint.(0:2)
    script="include("*repr(joinpath(ROOT,"run_efe_p2.jl"))*"); foreach(println,fingerprint.(0:2))"
    child=readlines(`$(Base.julia_cmd()) --startup-file=no -e $script`)
    @assert child==hashes && length(unique(hashes))==3
    println("U4 blanket=PASS SHA256=",join(hashes,","))
end
function u5()
    for key in ("intact","risk_only","mem_reset","yoked","passive","curiosity_err","dark_room")
        @assert haskey(predictions,"pred_$(key)_complete_dev")
    end
    for key in ("intact_noisy_stay_dev","intact_info_visit_dev","e5_grid_pass_dev",
                "intact_complete_eval","risk_only_complete_eval","e5_grid_pass_eval")
        @assert haskey(predictions,"pred_"*key)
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
    @assert length(unique(F.eps_grid))==length(unique(F.h_plan_grid))==3
    @assert F.eps_base in F.eps_grid && F.h_plan_base in F.h_plan_grid
    @assert seeds.dev_end-seeds.dev_start==seeds.eval_end-seeds.eval_start==31
    @assert seeds.dev_end<seeds.eval_start || seeds.eval_end<seeds.dev_start
    println("U5 freeze, eval refusal, predictions=PASS")
end
function unit()
    u1()
    u2()
    u3()
    u4()
    u5()
    println("ALL_UNIT_PASS")
end

ratio(x,n)=n==0 ? NaN : x/n
function aggregate(kind,band,eps,h)
    rows=[episode(kind,s,eps,h) for s in band]
    total(k)=foldl(+, (getproperty(r,k) for r in rows);init=0)
    completed=total(:complete)
    # Pool living steps and started cycles from cycle 4 onward. No
    # completed episodes => uncertain_rate fails closed at 1.0.
    uncertain=foldl(+, (r.uncertain for r in rows if r.complete);init=0)
    stats=(;completed,mean_correct=total(:correct)/length(rows),
           noisy_stay=ratio(total(:noisy),total(:steps)),
           info_visit=ratio(total(:visits),total(:cycles)),
           lr_acc=ratio(total(:hits),total(:choices)),
           uncertain_count=total(:uncertain),
           uncertain_rate=completed==0 ? 1.0 : uncertain/(completed*P.n_cyc),
           live_steps=total(:steps),started_cycles=total(:cycles))
    println(kind," eps=",eps," H=",h," ",stats)
    stats
end
beats(a,b)=a.completed-b.completed>=G.e4_min_complete_gap &&
           a.mean_correct-b.mean_correct>=G.e4_min_mean_correct_gap
function evaluate(band,mode)
    base=Dict(k=>aggregate(k,band,F.eps_base,F.h_plan_base) for k in GROUPS)
    a,r=base[:EFE_INTACT],base[:RISK_ONLY]
    e2=a.noisy_stay<=r.noisy_stay+G.noisy_stay_margin_vs_risk &&
       a.noisy_stay<G.noisy_stay_max && base[:CURIOSITY_ERR].noisy_stay>G.curiosity_noisy_stay_min
    e3=base[:DARK_ROOM_IDLE].completed<=G.dark_room_max_complete &&
       G.risk_only_lr_acc_min<=r.lr_acc<=G.risk_only_lr_acc_max &&
       a.info_visit>=G.info_visit_rate_min && a.completed>=G.intact_min_complete_of_32 &&
       a.mean_correct>=G.intact_min_mean_correct
    e4=all(k->beats(a,base[k]),(:RISK_ONLY,:MEM_RESET,:YOKED,:PASSIVE))
    wins=0
    for eps in F.eps_grid,h in F.h_plan_grid
        pair=(eps,h)==(F.eps_base,F.h_plan_base) ? (a,r) :
            (aggregate(:EFE_INTACT,band,eps,h),aggregate(:RISK_ONLY,band,eps,h))
        win=beats(pair...)
        wins+=win
        println("grid eps=$eps H=$h pass=$win")
    end
    e5=e4 && wins>=G.e5_min_grid_pass_of_9
    actuals=Dict{String,Real}("intact_noisy_stay"=>a.noisy_stay,
        "intact_info_visit"=>a.info_visit,"e5_grid_pass"=>wins)
    for (key,kind) in (("intact",:EFE_INTACT),("risk_only",:RISK_ONLY),
            ("mem_reset",:MEM_RESET),("yoked",:YOKED),("passive",:PASSIVE),
            ("curiosity_err",:CURIOSITY_ERR),("dark_room",:DARK_ROOM_IDLE))
        actuals[key*"_complete"]=base[kind].completed
    end
    for key in sort(collect(keys(predictions)))
        startswith(key,"pred_") && endswith(key,"_"*mode) || continue
        predicted=predictions[key]
        actual=actuals[chop(key;head=5,tail=length(mode)+1)]
        println("$key predicted=$predicted actual=$actual diff=$(actual-predicted) match=$(actual==predicted)")
    end
    println("E1=true E2=$e2 E3=$e3 E4=$e4 E5=$e5 grid=$wins/9")
    a.uncertain_rate>G.m_uncertain_stop_max_rate && println("m 未確定停止率超過、解釈保留")
    e2 && e3 && e4 && e5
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
    exclusive(joinpath(ROOT,mode*"_started.stamp"),hash)
    band=mode=="dev" ? (seeds.dev_start:seeds.dev_end) : (seeds.eval_start:seeds.eval_end)
    if evaluate(band,mode) && verify(path)==hash
        mode=="dev" && exclusive(stamp,hash)
        println("VERDICT: EFE_P2_PASS")
    else
        println("VERDICT: EFE_P2_FAIL")
        exit(1)
    end
end
if abspath(PROGRAM_FILE)==abspath(@__FILE__)
    main(ARGS)
end
