using Statistics, SHA, TOML, InteractiveUtils
include("aue_u1r2_core.jl")
const ROOT=@__DIR__
const FILES=(joinpath(ROOT,"../../discussion/specs/S-AUE-U1-UNIFIED-SINGLE.md"),
    joinpath(ROOT,"aue_u1r2_core.jl"),joinpath(ROOT,"run_aue_u1r2.jl"),
    joinpath(ROOT,"aue_u1r2_predictions.toml"))
const CONFIG=TOML.parsefile(FILES[4])
const CAL=73124901:73124932
const DEV=73124301:73124332
const EVAL=73124201:73124232
const DEVSTAMP=joinpath(ROOT,"dev_pass.stamp")
const LOCK=joinpath(ROOT,"eval_started.stamp")
const GRID=collect(10:10:90)
const EXT=[1,5,95,99]
hashes()=join((bytes2hex(open(sha256,f)) for f in FILES),",")
function freezehash(io)
    found=Dict{String,String}()
    for line in eachline(io)
        m=match(r"^([0-9a-f]{64}) [ *](.+)$",line)
        m===nothing && return nothing
        digest,path=m.captures
        name=basename(path)
        name in basename.(FILES) && !haskey(found,name) || return nothing
        found[name]=digest
    end
    length(found)==length(FILES) || return nothing
    join((found[basename(f)] for f in FILES),",")
end
function verifyfreeze(path,h)
    @assert open(freezehash,path)==h==hashes() "凍結記録と実ファイルが不一致"
end
function permitted(h,expected,stamp,locked)
    locked && return false
    parts=split(strip(stamp)," ")
    length(parts)==2 && h==expected==parts[1] && tryparse(Int,parts[2]) in [GRID;EXT] &&
        !(tryparse(Int,parts[2]) in (1,99))
end
function exclusive(path,content)
    fs=Base.Filesystem
    f=fs.open(path,fs.JL_O_WRONLY|fs.JL_O_CREAT|fs.JL_O_EXCL,0o600)
    try
        write(f,content)
    finally
        close(f)
    end
end

function u1()
    # Independent reference: single-tick event traversal, diffusion once per real step.
    for p=0:179
        b=birth(12345,p)
        ref=birth(12345,0)
        if harvest(p)
            ref.R[16+8*(2ref.z-3),16]=2200
            ref.env-=2200
            for _=1:p-60
                diffuse!(ref)
            end
        end
        @assert ref.R==b.R && ref.env==b.env && energy(b)==TOTAL
        phase=p
        for t=2:1441
            if harvest(phase)
                diffuse!(ref)
            end
            for _=1:(t==1440 ? 90 : 1)
                phase=mod(phase+1,180)
                if phase==0
                    ref.z=rand(ref.rng,1:2)
                elseif phase==60
                    @assert all(iszero,ref.R)
                    ref.R[16+8*(2ref.z-3),16]=2200
                    ref.env-=2200
                elseif phase==120
                    ref.env+=sum(ref.R)
                    fill!(ref.R,0)
                end
            end
            advance!(b,t)
            @assert b.phase==phase && ref.z==b.z && ref.R==b.R && ref.env==b.env
            @assert energy(b)==TOTAL && minimum(b.R)>=0
        end
        @assert rand(copy(ref.rng),UInt64)==rand(copy(b.rng),UInt64)
        if p==59
            f=birth(12345,p)
            advance!(f,2160)
            @assert sum(f.R)==1450 && energy(f)==TOTAL
        end
    end
    b=birth(12345)
    for t=1:3600
        move!(b,DIRS[2+mod(div(t,117),4)])
        auditprop(b)
    end
    println("U1 phases=180 jump=90 contamination=0 conservation=0 proprioception=0/3600")
end
function u2()
    b=birth(12345,0)
    peak=0.
    good=0
    for t=1:180
        t>1 && advance!(b,t)
        wave!(b)
        @assert all(isfinite,b.W)
        peak=max(peak,maximum(abs,b.W))
        y=signal(b.W[16,16+TARGETS[b.s][2]])
        good+=t<=60 && y==b.m*pol(b.z)
    end
    @assert good==60 && maximum(abs,b.W)<1.
    println("U2 seed=12345 peak=$peak structured=$good/60 tail=",maximum(abs,b.W))
end
function u2b()
    counts=map((:ORACLE,:BLIND_HARVEST,:RANDOM)) do g
        results=[simulate(s,g) for s in CAL]
        n=count(x->x.completed,results)
        println("U2b ",g," ",n,"/32 mean_life=",mean(x->x.life,results))
        n
    end
    ok=counts[1]>=28 && counts[2]<=10 && counts[3]<=4
    ok || error("U2b FAIL 設計差し戻し。unit PASS 予測は外れ")
end
function slowmi(q,k,d)
    for _=1:d
        r=zeros(8,180)
        for j=1:180,i=1:8
            v=q[i,j]
            for z in (i,partner(i))
                r[z,:].+=.001*v/360
            end
            if j==180
                r[i,1]+=.999*v/2
                r[partner(i),1]+=.999*v/2
            else
                r[i,j+1]+=.999*v
            end
        end
        q=r
    end
    ans=0.
    for y=1:9
        ls=[p>=174 ? (L[row(p,i,k),y]+L[row(p,partner(i),k),y])/2 :
             L[row(p,i,k),y] for i=1:8,p=0:179]
        py=sum(q.*ls)
        ans+=sum(q.*ls.*log.(ls./py))
    end
    ans,q
end
function u3()
    a=Agent(group=:UNIFIED)
    @assert maximum(abs,sum(L,dims=2).-1)<1e-14
    @assert sum(L[6,pairid(y,0)] for y=-1:1)≈.98
    rng=Xoshiro(12345)
    rand!(rng,a.q)
    normalize!(a.q)
    maxerr=0.
    for k=1:2,d in (0,8,24)
        ref,q=slowmi(a.q,k,d)
        mi=first(probe!(a,a.q,k,d,2600,100))
        @assert maximum(abs,a.buf.-q)<1e-13
        maxerr=max(maxerr,abs(mi-ref))
    end
    fill!(a.q,0.)
    a.q[1,59]=a.q[2,59]=.5
    mi=first(probe!(a,a.q,1,0,2600,100))
    maxerr=max(maxerr,abs(mi-first(slowmi(a.q,1,0))))
    tv=first(probe!(a,a.q,2,0,2600,100))
    @assert tv===0. && maxerr<1e-12 && mi>0
    a.observed=1
    @assert first(probe!(a,a.q,1,0,2600,100))===0.
    predict!(a.buf,a.q,1,a.marg)
    alloc=@allocated predict!(a.buf,a.q,1,a.marg)
    a.observed=0
    allocmi=@allocated probe!(a,a.q,1,8,2600,100)
    stay!(a,a.q,0.,0.,2600,100,true)
    allocstay=@allocated stay!(a,a.q,0.,0.,2600,100,true)
    @assert alloc==allocmi==allocstay==0
    println("U3 outcomes=9 max_abs_error=$maxerr phi58=$mi TV=$tv allocations=$alloc/$allocmi/$allocstay")
    for f in (0.05,1.0), tiny in (0.,1e-310)
        fill!(a.q,0.)
        a.q[1,42]=1.
        a.q[3,42]=tiny
        forget!(a,f)
        @assert all(isfinite,a.q) && sum(a.q)≈1.0
        @assert a.q[3,42]≈0.125*f && a.q[4,42]≈0.125*f
    end
    splitagent=Agent(group=:BEST_STATIC_SPLIT,rho=50,info=0,motor=1000)
    @assert !affordable(splitagent,1,0) && affordable(splitagent,3,1)
    @assert debit!(splitagent,false,false,(1,0))==(1,0)
    @assert splitagent.info==0 && splitagent.motor==300
    @assert debit!(splitagent,false,false,(1,0))==STILL && splitagent.motor==0
    r=reversal()
    println("U3b ",r)
    @assert r.high in (1,2) && r.low in (3,4) && r.offhigh in (3,4) && r.offlow==r.low
    a.group=:DECOUPLED_ROT90
    @assert planningbelief!(a,nothing)==circshift(a.q,(0,90))
    a.group=:DECOUPLED_YOKED
    other=fill(1/180,180)
    @assert planningbelief!(a,other)≈sum(a.q,dims=2)*other'
    completed_per_cycle=zeros(Int,5)
    result=simulate(12345,:UNIFIED;initial=0,completed_per_cycle)
    println("M4 seed=12345 steps=",result.life," completed_per_cycle=",completed_per_cycle,
            " median=",median(completed_per_cycle))
    @assert result.life==900 && median(completed_per_cycle)>=1
end

function digest(seed)
    io=IOBuffer()
    simulate(seed,:UNIFIED;trace=io)
    bytes2hex(sha256(take!(io)))
end
function u4()
    policy=split(split(read(FILES[2],String),"# POLICY BEGIN")[2],"# POLICY END")[1]
    # Ignore comments and the diagnostic field declaration only, never reads.
    policy=replace(policy,r"(?m)#.*$|^    elapsed::Int=0$"=>"")
    banned=r"\b(World|elapsed|reward|phase|t|observe)\b|\b(step|advance|wave)!|\.(x|y|vx|vy)\b"
    @assert !occursin(banned,policy)
    @assert fieldnames(LocalObs)==(:dx_prop,:dy_prop,:w_here,:r_here,:r_l,:r_r,:r_u,:r_d,:membrane,:e_body)
    forbidden=r"llvm\.(fma|fmuladd)|\b(contract|fast)\b"
    mat=Matrix{Float64}
    for (f,types) in ((wave!,Tuple{World}),(move!,Tuple{World,Tuple{Int,Int}}),
            (steer,Tuple{Float64,Float64,Float64,Float64,Int,Int}),
            (velocity!,Tuple{Agent,LocalObs}),(act!,Tuple{Agent,LocalObs,Nothing}),
            (act!,Tuple{Agent,LocalObs,typeof(view(zeros(180,1),:,1))}),
            (predict!,Tuple{mat,mat,Int,Vector{Float64}}),
            (update!,Tuple{Agent,LocalObs}),(probe!,Tuple{Agent,mat,Int,Int,Int,Int}),
            (plan!,Tuple{Agent,LocalObs,Nothing,Bool}),(information,Tuple{Vector{Float64}}),
            (stay!,Tuple{Agent,mat,Float64,Float64,Int,Int,Bool}),
            (gofuture,Tuple{mat,Float64,Float64,Int,Int,Int,Int}))
        llvm=sprint(io->code_llvm(io,f,types;debuginfo=:none))
        @assert !occursin(forbidden,llvm) f
    end
    seeds=CONFIG["seeds"]["sha"]
    localhash=digest.(seeds)
    project=dirname(Base.active_project())
    script="include("*repr(FILES[3])*"); foreach(s->println(digest(s)),CONFIG[\"seeds\"][\"sha\"])"
    remote=readlines(`$(Base.julia_cmd()) --startup-file=no --project=$project -e $script`)
    @assert remote==localhash && length(unique(remote))==3
    println("U4 blanket=0 FMA/contract/fast=0 SHA-256=3/3 ",join(remote," "))
end
function u5()
    sets=(CAL,DEV,EVAL,12345:12345,DEV .+ 1000,EVAL .+ 1000,
          CAL .+ 5000,DEV .+ 5000,EVAL .+ 5000,(12345+5000):(12345+5000))
    @assert all(isdisjoint(sets[i],sets[j]) for i in eachindex(sets) for j=1:i-1)
    h=hashes()
    manifest=join((d*"  "*f for (d,f) in zip(split(h,","),FILES)),"\n")
    @assert freezehash(IOBuffer(manifest))==h
    @assert freezehash(IOBuffer(manifest*"\n"*first(split(manifest,"\n"))))===nothing
    stamp=h*" 50"
    @assert permitted(h,h,stamp,false) && !permitted(h,h,stamp,true)
    @assert !permitted(h,h,"",false) && !permitted(h,"",stamp,false)
    for i=1:4
        parts=String.(split(h,","))
        bad=replace(manifest,parts[i]=>repeat("0",64))
        @assert freezehash(IOBuffer(bad))!=h
        parts[i]=repeat("0",64)
        @assert !permitted(join(parts,","),h,stamp,false)
    end
    @assert CONFIG["phenomenal_claim"]=="not_certified"
    println("U5 disjoint PASS eval rejection PASS SHA256(spec,core,run,predictions)=",h)
end
function c4()
    result=simulate(12345,:NO_CIRC_SAME_COST;diagnostic=true)
    @assert result.completed || result.physical_death
    b=birth(12345,0)
    b.y=b.odo_y=16-3.49
    b.dy=-3.49
    b.vy=-.002
    a=Agent(group=:UNIFIED,prev_dy=b.dy-b.vy*dt,has_prev=true)
    @assert !arrived(observe(b),2)
    steps=0
    while steps<5 && !arrived(observe(b),2)
        o=observe(b)
        vx,vy=velocity!(a,o)
        move!(b,steer(o.dx_prop,o.dy_prop,vx,vy,TARGETS[2]...))
        steps+=1
    end
    @assert arrived(observe(b),2)
    println("C4 diagnostic PASS life=",result.life," physical_death=",result.physical_death," steer PASS steps=",steps)
end
function unit()
    u1()
    u2()
    u2b()
    u3()
    c4()
    u4()
    u5()
    println("U1〜U5 ALL_UNIT_PASS prediction=",CONFIG["predictions"]["unit"])
end

# Exact one-sided signed ranks, doubled midranks for ties.
function wilcoxon(d)
    a=filter(!iszero,d)
    ranks=[2count(x->abs(x)<abs(y),a)+count(x->abs(x)==abs(y),a)+1 for y in a]
    positive=sum(ranks[a.>0])
    ways=zeros(Int64,sum(ranks)+1)
    ways[1]=1
    for r in ranks
        for j=length(ways):-1:r+1
            ways[j]+=ways[j-r]
        end
    end
    sum(ways[positive+1:end])/2.0^length(a)
end
function batch(seeds,g;rho=0,diagnostic=false)
    function runone(seed)
        donor=nothing
        if g==:DECOUPLED_YOKED
            donor=zeros(180,3600)
            simulate(seed+1000,:UNIFIED;record=donor)
        end
        simulate(seed,g;rho,donor,diagnostic)
    end
    firstrow=runone(first(seeds))
    rows=Vector{typeof(firstrow)}(undef,length(seeds))
    rows[1]=firstrow
    Threads.@threads for j=2:length(rows)
        rows[j]=runone(seeds[j])
    end
    result=(life=mean(r->r.life,rows),completed=count(r->r.completed,rows),
        loglife=mean(r->log(r.life),rows),tv=mean(r->r.noisy,rows),
        stay_rate=mean(r->r.stay_rate,rows),max_stay_run=maximum(r->r.max_stay_run,rows),
        rest_flips=mean(r->r.rest_flips,rows),stay_cont_counts=sum(r->r.stay_cont_counts,rows))
    println(g," rho=",rho/100," elapsed=",diagnostic," ",result," lives=",getproperty.(rows,:life))
    (;result...,rows)
end
function selectrho(seeds)
    table=Dict(r=>batch(seeds,:BEST_STATIC_SPLIT;rho=r) for r in GRID)
    best()=argmax(r->(table[r].life,table[r].completed,-r),collect(keys(table)))
    if best() in (10,90)
        for r in EXT
            table[r]=batch(seeds,:BEST_STATIC_SPLIT;rho=r)
        end
    end
    r=best()
    println("BEST_STATIC_SPLIT selected=",r/100)
    r,table[r]
end
function gates(data,rho)
    u=data[:UNIFIED]
    beats(g,d,n)=u.life-data[g].life>=d && u.completed-data[g].completed>=n
    interaction(f)=f(u)-f(data[:RISK_ONLY])-f(data[:NO_CIRC_SAME_COST])+f(data[:NO_CIRC_RISK_ONLY])
    raw=interaction(x->x.life)
    logs=interaction(x->x.loglife)
    g2=all(g->beats(g,600,12),(:NO_CIRC_SAME_COST,:NO_CIRC_FREE,:RISK_ONLY,:MEM_RESET)) &&
        raw>=300 && logs>.15
    g3=all(g->beats(g,600,12),(:DECOUPLED_ROT90,:DECOUPLED_YOKED))
    g4=beats(:BEST_STATIC_SPLIT,250,0) && !(rho in (1,99))
    reached=filter(x->x.reached,u.rows)
    alive=isempty(reached) ? Inf : median(getproperty.(reached,:error))
    allerr=median(getproperty.(u.rows,:error))
    acc=isempty(reached) ? 0. : mean(x->x.accuracy,reached)
    pairs=filter(x->x.completed,u.rows)
    diff=[x.normal-x.famine for x in pairs]
    drop=isempty(pairs) ? -Inf : median([x.normal>0 ? 1-x.famine/x.normal : 0. for x in pairs])
    p=wilcoxon(diff)
    g5=length(reached)>=16 && alive<=15 && allerr<=25 && acc>=.70 &&
        length(pairs)>=7 && p<.01 && drop>=.10 && beats(:SIMPLE_BASELINE,800,14)
    g6=u.tv<.10 && data[:CURIOSITY_ERR].tv>.25
    println("interaction=",raw," log=",logs," famine completion delta=",u.completed-data[:BEST_STATIC_SPLIT].completed)
    println("reached=",length(reached)," median alive/all=",alive,"/",allerr,
        " accuracy alive/all=",acc,"/",mean(x->x.accuracy,u.rows),
        " pairs=",length(pairs)," reduction=",drop," p=",p)
    # U1, U2b, U3, U3b, U4 and U5 are mandatory before every batch.
    outcomes=(true,g2,g3,g4,g5,g6)
    for (j,ok) in enumerate(outcomes)
        key="U-G$j"
        pred=CONFIG["predictions"][key]
        println(key," actual=",ok," prediction=",pred," match=",pred==ok)
    end
    println("integration=",all(outcomes)," prediction=",CONFIG["predictions"]["integration"])
    all(outcomes)
end
function main(args)
    @assert length(args) in (2,4) && args[1]=="--mode" && args[2] in ("unit","dev","eval")
    mode=args[2]
    if mode=="unit"
        @assert length(args)==2
        return unit()
    end
    @assert length(args)==4 && args[3]=="--freeze"
    path=args[4]
    h=hashes()
    verifyfreeze(path,h)
    @assert !ispath(LOCK)
    dev=mode=="dev"
    stamp=isfile(DEVSTAMP) ? read(DEVSTAMP,String) : ""
    if dev
        @assert !ispath(DEVSTAMP)
    else
        @assert permitted(h,open(freezehash,path),stamp,ispath(LOCK))
    end
    unit()
    verifyfreeze(path,h)
    if dev
        seeds=DEV
        rho,splitresult=selectrho(seeds)
    else
        exclusive(LOCK,stamp)
        rho=parse(Int,split(strip(stamp))[2])
        seeds=EVAL
        splitresult=batch(seeds,:BEST_STATIC_SPLIT;rho)
    end
    data=Dict(g=>(g==:BEST_STATIC_SPLIT ? splitresult : batch(seeds,g)) for g in GROUPS)
    if dev
        diag=batch(seeds,:NO_CIRC_SAME_COST;diagnostic=true)
        println("dev elapsed delta=",diag.life-data[:NO_CIRC_SAME_COST].life)
    end
    passed=gates(data,rho)
    verifyfreeze(path,h)
    if passed && dev
        exclusive(DEVSTAMP,h*" "*string(rho))
    elseif !dev && !passed
        println("単体統合不成立")
    end
end
abspath(PROGRAM_FILE)==(@__FILE__) && main(ARGS)
