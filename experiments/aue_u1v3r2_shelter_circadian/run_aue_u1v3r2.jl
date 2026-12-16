using Statistics, SHA, TOML, InteractiveUtils
include("aue_u1v3r2_core.jl")
const ROOT=@__DIR__
const FILES=(joinpath(ROOT,"../../discussion/specs/S-AUE-U1v3r2-SHELTER-CIRCADIAN.md"),
    joinpath(ROOT,"aue_u1v3r2_core.jl"),joinpath(ROOT,"run_aue_u1v3r2.jl"),
    joinpath(ROOT,"aue_u1v3r2_predictions.toml"))
const CONFIG=TOML.parsefile(FILES[4])
const CAL=73136901:73136932
const DEV=73136301:73136332
const EVAL=73136201:73136232
# aue_u1v2* の旧帯と v3 の消費済み dev 帯。v3r2 の全帯と非重複であることを U5 で確かめる。
const OLD_BANDS=(73125101:73125132,73125201:73125232,73125301:73125332,73125901:73125932,73136101:73136132)
# r1.0 bands (unit only, dev/eval unopened): new bands must avoid them too.
const R10_BANDS=(73126901:73126932,73126101:73126132,73126201:73126232)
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
    for p=0:239
        b=birth(12345,p)
        ref=birth(12345,0)
        if harvest(p)
            ref.R[16+6*(2ref.z-3),16]=3800
            ref.env-=3800
            for _=1:p-34
                diffuse!(ref)
            end
        end
        @assert ref.R==b.R && ref.env==b.env && energy(b)==TOTAL
        phase=p
        for t=2:2640
            if harvest(phase)
                diffuse!(ref)
            end
            for _=1:(t==1440 ? 120 : 1)
                phase=mod(phase+1,240)
                if phase==0
                    rand(ref.rng)>=.75 && (ref.z=3-ref.z)
                elseif phase==34
                    @assert all(iszero,ref.R)
                    pulse=t<2400 ? 3800 : 3100
                    ref.R[16+6*(2ref.z-3),16]=pulse
                    ref.env-=pulse
                elseif phase==94
                    ref.env+=sum(ref.R)
                    fill!(ref.R,0)
                end
            end
            advance!(b,t)
            @assert b.phase==phase && ref.z==b.z && ref.R==b.R && ref.env==b.env
            @assert energy(b)==TOTAL && minimum(b.R)>=0
        end
        @assert rand(copy(ref.rng),UInt64)==rand(copy(b.rng),UInt64)
        if p==33
            f=birth(12345,p)
            advance!(f,2400)
            @assert sum(f.R)==3100 && energy(f)==TOTAL
        end
    end
    # Three boundaries in one jump: 230 -> 350 crosses 0, 34 and 94 in order.
    f=birth(12345,230)
    env=f.env
    z=f.z
    flip=rand(copy(f.rng))>=.75
    advance!(f,1440)
    @assert f.phase==110 && all(iszero,f.R) && f.env==env && energy(f)==TOTAL
    @assert f.z==(flip ? 3-z : z)
    b=birth(12345)
    for t=1:3600
        move!(b,DIRS[2+mod(div(t,117),4)])
        auditprop(b)
    end
    println("U1 phases=240 jump=120 triple=230->350 contamination=0 conservation=0 proprioception=0/3600")
end
function u1c()
    b=birth(12345,0)
    a=Agent(group=:UNIFIED)
    velocity!(a,observe(b))
    errors=zeros(3)
    for k in (1,3,2,4,5,1,5), mode in (:travel,:hold,:stay)
        u,v=TARGETS[k]
        state=(b.dx,b.dy,b.vx,b.vy)
        recovered=(b.dx,b.dy,a.velx,a.vely)
        estimate=mode==:travel ? travel_exact(recovered...,u,v) :
            mode==:hold ? hold_exact(recovered...,u,v,6) : stay_exact(recovered...,24)
        path=mode==:travel ? travel_exact(state...,u,v) :
            mode==:hold ? hold_exact(state...,u,v,6) : stay_exact(state...,24)
        d=f=r=0
        while d<(mode==:travel ? 80 : mode==:hold ? 6 : 24)
            mode==:travel && arrived(observe(b),k) && break
            dir=mode==:stay ? STILL : steer(b.dx,b.dy,b.vx,b.vy,u,v)
            r+=sqdist(b.x-16,b.y-16,5)>2.25
            f+=dir!=STILL
            d+=1
            move!(b,dir)
            velocity!(a,observe(b))
        end
        last=(r,b.dx,b.dy,b.vx,b.vy)
        @assert path===(mode==:travel ? (d,f,last...) : mode==:hold ? (f,last...) : last)
        n=length(path)-4
        @assert estimate[1:n]==path[1:n]
        j=mode==:travel ? 1 : mode==:stay ? 2 : 3
        errors[j]=max(errors[j],maximum(abs,estimate[n+1:end].-last[2:end]))
    end
    println("U1c true errors=0 velocity! steps/thrusts/outside errors=0 travel/stay/hold max state errors=",errors)
end
function u1d()
    cfg=CONFIG["U1d"]
    @assert cfg["oracle_start_e"]==1000 && cfg["camp_start_e"]==4800 && cfg["peek_start_e"]==4800
    for g in (:ORACLE,:CAMP_PROBE,:SHELTER_PEEK)
        ledger=zeros(Int,7,2)
        start_e=cfg[g==:ORACLE ? "oracle_start_e" : g==:CAMP_PROBE ? "camp_start_e" : "peek_start_e"]
        result=simulate(12345,g;initial=0,ledger,start_e)
        @assert result.life==480
        prev=start_e
        for j=1:2
            net=ledger[1,j]-sum(ledger[2:6,j])
            @assert net==ledger[7,j]-prev
            mean_net=(ledger[7,j]-start_e)/j
            println("U1d ",g," cycle=",j," intake/base/expose/move/mem/circ/end=",ledger[:,j]," intake_rate=",ledger[1,j]/3800," net=",net," mean=",mean_net)
            prev=ledger[7,j]
            if g==:ORACLE
                predicted=cfg["oracle_intake"]
                println("U1d ORACLE cycle=",j," intake=",ledger[1,j]," predicted=",predicted," match=",ledger[1,j]==predicted)
                @assert net>=100
            else
                # CAMP_PROBE と SHELTER_PEEK は各周期とも赤字。
                @assert net<0
            end
        end
    end
    # UNIFIED の摂取率感度（提案 A）。診断のみで合否に入れない。
    ledger=zeros(Int,7,2)
    simulate(12345,:UNIFIED;initial=0,ledger)
    prev=4800
    for j=1:2
        net=ledger[1,j]-sum(ledger[2:6,j])
        @assert net==ledger[7,j]-prev
        prev=ledger[7,j]
        rate=ledger[1,j]/3800
        bands=CONFIG["U1d"]["unified_net"]
        near=argmin(k->abs(rate-parse(Float64,k)),collect(keys(bands)))
        lo,hi=bands[near]
        println("U1d UNIFIED cycle=",j," ledger=",ledger[:,j]," intake_rate=",rate," net=",net,
                " nearest=",near," predicted_net=",(lo,hi)," match=",lo<=net<=hi)
    end
end
function u2()
    b=birth(12345,0)
    peak=0.
    good=0
    for t=1:240
        t>1 && advance!(b,t)
        wave!(b)
        @assert all(isfinite,b.W)
        peak=max(peak,maximum(abs,b.W))
        y=signal(b.W[16,16+TARGETS[b.s][2]])
        @assert observe(b).w_here===0.0
        good+=t<=30 && y==b.m*pol(b.z)
    end
    @assert good==30 && maximum(abs,b.W)<1.
    println("U2 seed=12345 peak=$peak structured=$good/30 shield=0 tail=",maximum(abs,b.W))
end
function u2b()
    counts=map((:ORACLE,:CAMP_PROBE,:SHELTER_PEEK,:BLIND_HARVEST,:RANDOM)) do g
        results=[simulate(s,g) for s in CAL]
        n=count(x->x.completed,results)
        println("U2b ",g," ",n,"/32 mean_life=",mean(x->x.life,results))
        n
    end
    ok=counts[1]>=28 && counts[2]<=4 && counts[3]<=4 && counts[4]<=10 && counts[5]<=4
    ok || error("U2b FAIL 設計差し戻し。unit PASS 予測は外れ")
end
function slowmi(q,k,d)
    for _=1:d
        r=zeros(8,240)
        for i=1:8
            r[i,:].=.001*(sum(q[i,:])+sum(q[partner(i),:]))/480
        end
        for j=1:240,i=1:8
            v=q[i,j]
            if j==240
                r[i,1]+=.999*v*.75
                r[partner(i),1]+=.999*v*.25
            else
                r[i,j+1]+=.999*v
            end
        end
        q=r
    end
    ans=0.
    for y=1:9
        ls=[p>=234 ? .75*L[row(p,i,k),y]+.25*L[row(p,partner(i),k),y] :
             L[row(p,i,k),y] for i=1:8,p=0:239]
        py=sum(q.*ls)
        ans+=sum(q.*ls.*log.(ls./py))
    end
    ans,q
end
function crossyear_error()
    p1,p2=237,3
    prior=(.8,.2)
    worst=0.
    for y in (-1,1)
        a=Agent(group=:UNIFIED,sample=1,gap=1,first=0)
        fill!(a.q,0.)
        ref=zeros(2)
        for z1=1:2,z2=1:2
            joint=prior[z1]*(z1==z2 ? .75 : .25)
            a.q[z2,p2+1]+=joint
            ref[z2]+=joint*L[row(p1,z2,1),pairid(0,y)]
        end
        # The single-symbol phase factor is constant at known phase p2.
        o=LocalObs(0.,3.,Float64(y),0,0,0,0,0,100,4800)
        update!(a,o)
        worst=max(worst,maximum(abs,a.q[1:2,p2+1].-ref./sum(ref)))
    end
    worst
end
function u3()
    err=crossyear_error()
    println("U3 p1=237 p2=3 posterior error=",err)
    @assert err<1e-12
    a=Agent(group=:UNIFIED)
    @assert maximum(abs,sum(L,dims=2).-1)<1e-14
    @assert sum(L[6,pairid(y,0)] for y=-1:1)≈.98
    rng=Xoshiro(12345)
    rand!(rng,a.q)
    normalize!(a.q)
    maxerr=0.
    for k=1:2,d in (0,8,24,239,481,720)
        ref,q=slowmi(a.q,k,d)
        mi=first(probe!(a,a.q,k,(d,0,0,0.,3.,0.,0.),4800,100,(a.info,a.motor)))
        @assert maximum(abs,a.buf.-q)<1e-13
        maxerr=max(maxerr,abs(mi-ref))
    end
    fill!(a.q,0.)
    a.q[1,29]=a.q[2,29]=.5
    mi=first(probe!(a,a.q,1,(0,0,0,0.,3.,0.,0.),4800,100,(a.info,a.motor)))
    maxerr=max(maxerr,abs(mi-first(slowmi(a.q,1,0))))
    tv=first(probe!(a,a.q,2,(0,0,0,0.,-3.,0.,0.),4800,100,(a.info,a.motor)))
    @assert tv===0. && maxerr<1e-12 && mi>0
    # Arrival at ph=0,1 must reach the harvest window [34,93] (old hits=0 trap).
    arrivals=Int[]
    for ph in (0,1)
        a.observed=0
        fill!(a.q,0.)
        a.q[1,ph+1]=a.q[2,ph+1]=.5
        probe!(a,a.q,1,(0,0,0,0.,3.,0.,0.),4800,100,(a.info,a.motor))
        @assert sum(a.hits)>0 ph
        push!(arrivals,sum(a.hits))
    end
    println("U3 ph=0,1 hits=",arrivals)
    a.observed=1
    @assert first(probe!(a,a.q,1,(0,0,0,0.,3.,0.,0.),4800,100,(a.info,a.motor)))===0.
    predict!(a.buf,a.q,1,a.marg)
    alloc=@allocated predict!(a.buf,a.q,1,a.marg)
    a.observed=0
    allocmi=@allocated probe!(a,a.q,1,(8,0,0,0.,3.,0.,0.),4800,100,(a.info,a.motor))
    stay!(a,a.q,0.,0.,0.,0.,4800,100,true)
    allocstay=@allocated stay!(a,a.q,0.,0.,0.,0.,4800,100,true)
    shelter!(a,a.q,0.,3.,0.,0.,4800,100,true)
    allocsh=@allocated shelter!(a,a.q,0.,3.,0.,0.,4800,100,true)
    @assert alloc==allocmi==allocstay==allocsh==0
    println("U3 outcomes=9 max_abs_error=$maxerr phi28=$mi TV=$tv allocations=$alloc/$allocmi/$allocstay/$allocsh")
    for f in (0.05,1.0), tiny in (0.,1e-310)
        fill!(a.q,0.)
        a.q[1,42]=1.
        a.q[3,42]=tiny
        forget!(a,f)
        @assert all(isfinite,a.q) && sum(a.q)≈1.0
        @assert a.q[3,42]≈0.125*f && a.q[4,42]≈0.125*f
    end
    splitagent=Agent(group=:BEST_STATIC_SPLIT,rho=50,info=0,motor=1000)
    testpath=(0,0,0,0.,3.,0.,0.)
    bal=budget(splitagent,(480000,0),0.,3.,0.,0.,1,6)
    @assert bal[1]>0 && bal[2]==0
    @assert last(probe!(splitagent,splitagent.q,1,testpath,4800,100,bal))==0.
    @assert last(probe!(splitagent,splitagent.q,1,testpath,4800,100,(240000,240000)))>0.
    @assert (@allocated probe!(splitagent,splitagent.q,1,testpath,4800,100,bal))==0
    @assert !maintained(splitagent,0.,0.)
    @assert debit!(splitagent,false,false,(1,0),3)==(1,0)
    @assert splitagent.info==0 && splitagent.motor==300
    @assert debit!(splitagent,false,false,(1,0),3)==STILL && splitagent.motor==0
    r=reversal()
    println("U3b ",r)
    @assert r.high==1 && r.low==3 && r.offhigh==3 && r.offlow==3
    a.group=:DECOUPLED_ROT80
    @assert planningbelief!(a,nothing)==circshift(a.q,(0,80))
    a.group=:DECOUPLED_YOKED
    other=fill(1/240,240)
    @assert planningbelief!(a,other)≈sum(a.q,dims=2)*other'
    completed_per_cycle=zeros(Int,5)
    result=simulate(12345,:UNIFIED;initial=0,completed_per_cycle)
    println("M4 seed=12345 steps=",result.life," completed_per_cycle=",completed_per_cycle,
            " median=",median(completed_per_cycle))
    @assert result.life==1200 && median(completed_per_cycle)>=1
    # Fixed reflex threshold: 24 keeps the macro, 25 fires gradient (-1,0).
    for (r,fires) in ((24,false),(25,true))
        b=Agent(group=:UNIFIED,sample=1)
        dir=act!(b,LocalObs(0.,0.,0.,0,r,0,0,0,100,4800))
        @assert fires ? (dir==(-1,0) && b.sample==0) : (dir!=(-1,0) && b.sample==1) r
    end
    println("U3 reflex 24=hold 25=(-1,0) PASS")
    # NO_CIRC_*: true phase alone (harvest vs rest) never changes plan!/act!.
    w1,w2=birth(12345,60),birth(12345,200)
    o=observe(w1)
    @assert o==observe(w2) && w1.phase!=w2.phase
    for g in (:NO_CIRC_SAME_COST,:NO_CIRC_FREE,:NO_CIRC_RISK_ONLY)
        base=Agent(group=g,ate_site=1)
        p1,p2=plan!(deepcopy(base),o),plan!(deepcopy(base),observe(w2))
        d1,d2=act!(deepcopy(base),o),act!(deepcopy(base),observe(w2))
        @assert p1==p2 && d1==d2 g
        fill!(base.q,0.)
        base.q[1,60]=base.q[2,60]=.5
        @assert active_depleted(base,base.q,1) && active_depleted(base,circshift(base.q,(0,120)),1)
        println("U3 P4 ",g," plan=",p1,"/",p2," act=",d1,"/",d2," PASS")
    end
    # Depleted current harvest without a wrap: the target hit is exactly 0.0.
    q=zeros(8,240)
    q[1,40]=q[2,40]=.5
    v=gofuture(q,4800,100,3,(0,0,0),0,true,false)
    # v3r2: hit=0 with poison is exactly 0.0 like a miss (§3.1), so check against the undepleted value instead.
    @assert v===gofuture(q,4800,100,3,(0,0,0),0,true,true)===go(4800,100,0,0,0.,0.)===0.0
    @assert gofuture(q,4800,100,3,(0,0,0),0,false,false)>0.0
    for g in (:NO_CIRC_SAME_COST,:UNIFIED)
        b=Agent(group=g,ate_site=1)
        copyto!(b.q,q)
        probe!(b,b.q,1,(0,0,0,0.,3.,0.,0.),4800,100,(b.info,b.motor))
        @assert sum(b.hits[1,:])===0.0 && sum(b.hazards[1,:])>0 g
        println("U3 depleted ",g," hit=",sum(b.hits[1,:])," haz=",sum(b.hazards[1,:])," PASS")
    end
    # Counterexample: all mass at p=39 (1-indexed col 40) stays in harvest without a wrap by d=40 (39+40=79), so depleted hit is exactly 0.
    b=Agent(group=:UNIFIED,ate_site=1)
    fill!(b.q,0.)
    b.q[1,40]=1.0
    probe!(b,b.q,1,(40,0,0,0.,3.,0.,0.),4800,100,(b.info,b.motor))
    @assert sum(b.hits[1,:])===0.0 && sum(b.hazards[1,:])>0.0
    println("U3 counterexample q[1,40]=1 d=40 hit=",sum(b.hits[1,:])," haz=",sum(b.hazards[1,:])," PASS")
    # Mixed phases with an outbound wrap (d=40): the wrapped harvest returns.
    b=Agent(group=:UNIFIED,ate_site=1)
    fill!(b.q,0.)
    b.q[1,35]=.4
    b.q[1,216]=.6
    probe!(b,b.q,1,(40,0,0,0.,3.,0.,0.),4800,100,(b.info,b.motor))
    println("U3 depleted wrap hit=",sum(b.hits[1,:]))
    @assert sum(b.hits[1,:])>0.40
    @assert isapprox(sum(b.hits[1,:]),0.6*KEEP^40*0.75;atol=1e-12)
    # v3r2 §4 regressions (a)-(f).
    obs(x,y,e)=LocalObs(x,y,0.,0,0,0,0,0,100,e)
    function regagent(cols;ate_site=0)
        r=Agent(group=:UNIFIED,ate_site=ate_site)
        fill!(r.q,0.)
        for (i,c,p) in cols
            r.q[i,c]=p
        end
        r
    end
    # (a) defect 1: rest window, outside (6,0): SHELTER beats STAY and GO.
    regA=[plan!(regagent(((1,101,.5),(2,101,.5))),obs(6.,0.,e)) for e in (1000,1400,1800)]
    println("U3 regA e=1000/1400/1800 plan=",regA)
    @assert regA==[SHELTER,SHELTER,SHELTER]
    # (b) defect 2: harvested this cycle (ate_site=1), outside (-6,0): no double keep penalty.
    regB=plan!(regagent(((1,76,1.),);ate_site=1),obs(-6.,0.,5000))
    println("U3 regB plan=",regB)
    @assert regB==SHELTER
    # (c) inside the shelter, SHELTER is not evaluated: STAY.
    regC=plan!(regagent(((1,151,.5),(2,151,.5))),obs(0.,0.,1500))
    println("U3 regC plan=",regC)
    @assert regC==STAY
    # (d) all candidates tie at the floor: reachable SHELTER wins, unreachable SHELTER is excluded.
    regD=[plan!(regagent(((1,101,1.),)),obs(6.,0.,e)) for e in (900,400)]
    println("U3 regD e=900/400 plan=",regD)
    @assert regD==[SHELTER,STAY]
    # (e) pure poison never beats a miss; poison penalty is monotone in membrane risk.
    miss,pois=go(4800,100,20,400,0.,0.),go(4800,100,20,400,0.,1.)
    hi,lo=go(4800,100,20,400,.5,.5),go(4800,40,20,400,.5,.5)
    println("U3 miss/pois miss=",miss," pois=",pois," m100=",hi," m40=",lo)
    @assert pois===0.0 && pois<=miss && hi>lo>0.0
    # (f) NO_CIRC_*: phase-independent ate_site reset on a probe wave observation.
    r=Agent(group=:NO_CIRC_SAME_COST,ate_site=1,afterfood=true)
    update!(r,LocalObs(0.,3.,1.,0,0,0,0,0,100,4800))
    println("U3 regF NO_CIRC_SAME_COST ate_site=",r.ate_site," afterfood=",r.afterfood)
    @assert r.ate_site==0 && !r.afterfood
    for g in (:NO_CIRC_SAME_COST,:NO_CIRC_FREE,:NO_CIRC_RISK_ONLY)
        base=Agent(group=g,ate_site=1)
        @assert plan!(deepcopy(base),o)==plan!(deepcopy(base),observe(w2)) g
        @assert act!(deepcopy(base),o)==act!(deepcopy(base),observe(w2)) g
    end
    println("U3 regF NO_CIRC_* phase invariance PASS")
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
    path=Tuple{Int,Int,Int,Float64,Float64,Float64,Float64}
    kin=Tuple{Float64,Float64,Float64,Float64,Int,Int}
    rest=Tuple{Agent,mat,Float64,Float64,Float64,Float64,Int,Int,Bool}
    sub=typeof(view(zeros(240,1),:,1))
    for (f,types) in ((wave!,Tuple{World}),(move!,Tuple{World,Tuple{Int,Int}}),
            (steer,kin),(travel_exact,kin),(stay_exact,Tuple{Float64,Float64,Float64,Float64,Int}),
            (hold_exact,Tuple{kin.parameters...,Int}),(trajectory,Tuple{kin.parameters...,Int,Bool,Bool}),
            (velocity!,Tuple{Agent,LocalObs}),(act!,Tuple{Agent,LocalObs,Nothing}),
            (act!,Tuple{Agent,LocalObs,sub}),(act!,Tuple{Agent,LocalObs}),
            (predict!,Tuple{mat,mat,Int,Vector{Float64}}),
            (update!,Tuple{Agent,LocalObs}),(probe!,Tuple{Agent,mat,Int,path,Int,Int,Tuple{Int,Int}}),
            (continuation!,Tuple{rest.parameters...,Tuple{Int,Int},Float64}),
            (budget,Tuple{Agent,Tuple{Int,Int},kin.parameters...}),
            (go,Tuple{Int,Int,Int,Int,Float64,Float64}),
            (lost,Tuple{mat,Int}),(forget!,Tuple{Agent,Float64}),
            (project!,Tuple{Agent,Bool}),(project!,Tuple{Agent}),
            (debit!,Tuple{Agent,Bool,Bool,Tuple{Int,Int},Int}),(diffuse!,Tuple{World}),
            (plan!,Tuple{Agent,LocalObs,Nothing,Bool}),(plan!,Tuple{Agent,LocalObs,sub,Bool}),
            (plan!,Tuple{Agent,LocalObs,sub}),(plan!,Tuple{Agent,LocalObs,Nothing}),(plan!,Tuple{Agent,LocalObs}),
            (affordable,Tuple{Agent,Tuple{Int,Int},Float64,Float64,Float64,Float64,Int,Int}),
            (information,Tuple{Vector{Float64}}),
            (stay!,rest),(shelter!,rest),(rest!,Tuple{rest.parameters...,Bool}),
            (gofuture,Tuple{mat,Int,Int,Int,path,Int}),
            (gofuture,Tuple{mat,Int,Int,Int,path,Int,Bool,Bool}),
            (gofuture,Tuple{mat,Int,Int,Int,Tuple{Int,Int,Int},Int,Bool,Bool}),
            (active_depleted,Tuple{Agent,mat,Int}),
            (inshelter_stable,Tuple{Float64,Float64,Float64,Float64}),
            (observe,Tuple{World}),(intake!,Tuple{World}),(advance!,Tuple{World,Int}),
            (recover!,Tuple{World}),(release!,Tuple{World,Int}),
            (planningbelief!,Tuple{Agent,Nothing}),
            (planningbelief!,Tuple{Agent,sub}),
            (marginal!,Tuple{Vector{Float64},mat}),(normalize!,Tuple{mat}),(phases!,Tuple{Vector{Float64},mat}),
            (keep,Tuple{mat,Int}),(maintained,Tuple{Agent,Float64,Float64}),(curiosity,Tuple{Agent}),
            (mix,Tuple{Int}),(like,Tuple{Int,Int}),
            (simulate,Tuple{Int,Symbol}),(control,Tuple{Symbol,World,LocalObs,Xoshiro,Agent,Int}),
            (reserve,Tuple{Int,Int}),(reserve,Tuple{Int,Float64}),(varcost,Tuple{Int,Int}),
            (varcost,Tuple{Float64,Float64}),(outside,Tuple{Float64,Float64}),
            (sqdist,Tuple{Float64,Float64,Int}),(wrap,Tuple{Float64}),(cell,Tuple{Float64}),
            (auditprop,Tuple{World}),(birth,Tuple{Int}),(birth,Tuple{Int,Int}),(birth,Tuple{Int,Nothing}),(energy,Tuple{World}),
            (physical,Tuple{Int,Int,fieldtype(Agent,:rho),Int}),(arrived,Tuple{LocalObs,Int}),
            (near,Tuple{LocalObs,Int}),(signal,Tuple{Float64}),(gradient,Tuple{LocalObs}),
            (resources,Tuple{LocalObs}),(row,Tuple{Int,Int,Int}),(miclass,Tuple{Int,Int,Int}),
            (pol,Tuple{Int}),(harvest,Tuple{Int}),(source,Tuple{Int}),(meaning,Tuple{Int}),
            (site,Tuple{Int}),(partner,Tuple{Int}),(nocirc,Tuple{Symbol}),(riskonly,Tuple{Symbol}),
            (pairid,Tuple{Int,Int}),(likelihoods,Tuple{}),(reversal,Tuple{}))
        llvm=sprint(io->code_llvm(io,f,types;debuginfo=:none))
        @assert !occursin(forbidden,llvm) f
    end
    # Keyword body of simulate, specialised as actually called (default/YOKED/UNIFIED/SHA/U1d/M4/dev ledger).
    body=Base.bodyfunction(which(simulate,Tuple{Int,Symbol}))
    order=(:rho,:donor,:record,:trace,:diagnostic,:initial,:completed_per_cycle,:ledger,:start_e)
    @assert Tuple(Base.method_argnames(only(methods(body)))[2:10])==order
    S=typeof(simulate)
    for kw in (Tuple{Int,Nothing,Nothing,Nothing,Bool,Nothing,Nothing,Nothing,Int,S,Int,Symbol},
            Tuple{Int,mat,Nothing,Nothing,Bool,Nothing,Nothing,Nothing,Int,S,Int,Symbol},
            Tuple{Int,Nothing,mat,Nothing,Bool,Nothing,Nothing,Nothing,Int,S,Int,Symbol},
            Tuple{Int,Nothing,Nothing,IOBuffer,Bool,Nothing,Nothing,Nothing,Int,S,Int,Symbol},
            Tuple{Int,Nothing,Nothing,Nothing,Bool,Int,Nothing,Matrix{Int},Int,S,Int,Symbol},
            Tuple{Int,Nothing,Nothing,Nothing,Bool,Int,Vector{Int},Nothing,Int,S,Int,Symbol},
            Tuple{Int,Nothing,Nothing,Nothing,Bool,Nothing,Nothing,Matrix{Int},Int,S,Int,Symbol})
        @assert hasmethod(body,kw) kw
        llvm=sprint(io->code_llvm(io,body,kw;debuginfo=:none))
        @assert !occursin(forbidden,llvm) kw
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
    for peak in (10,90,50,80)
        visited=Int[]
        score=r->begin
            push!(visited,r)
            (life=-abs(r-peak),completed=0)
        end
        @assert first(selectrho(score))==peak
        @assert visited==(peak in (10,90) ? [GRID;EXT] : GRID)
    end
    println("U5 rho extension 10/90 only PASS")
    # Exactly 10% reduction must pass (Float64 gives 1-0.9<0.10).
    edge=famine_drop([(normal_total=10,famine_total=15)])
    @assert edge isa Rational{Int64} && edge==1//10 && edge>=1//10
    @assert famine_drop([(normal_total=10,famine_total=16)])<1//10
    @assert famine_drop([(normal_total=10,famine_total=15),(normal_total=0,famine_total=3)])==1//20
    @assert famine_drop([])===nothing
    println("U5 famine drop exact 1//10 boundary PASS")
    sets=[band .+ offset for band in (CAL,DEV,EVAL,OLD_BANDS...,12345:12345) for offset in (0,1000,5000,6000)]
    # r1.0 bands overlap v2 +1000 by construction, so check them against the new bands only.
    @assert all(isdisjoint(band.+o,old.+p) for band in (CAL,DEV,EVAL), old in R10_BANDS, o in (0,1000,5000,6000), p in (0,1000,5000,6000))
    @assert CONFIG["seeds"]["sha"]==collect(CAL[1:3])
    @assert CONFIG["seeds"]["dev"]==[first(DEV),last(DEV)] && CONFIG["seeds"]["eval"]==[first(EVAL),last(EVAL)]
    sd=CONFIG["seeds"]
    @assert sd["calibration"]==[first(CAL),last(CAL)]
    @assert sd["old_bands"]==[[first(b),last(b)] for b in OLD_BANDS] && sd["r1_0_bands"]==[[first(b),last(b)] for b in R10_BANDS]
    @assert sd["donor"]==1000 && sd["control_rng"]==5000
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
    # Exercise O_EXCL against an existing path without creating a test file.
    for path in FILES[2:3]
        refused=false
        try
            exclusive(path,"")
        catch ex
            refused=ex isa Base.IOError && ex.code==Base.UV_EEXIST
        end
        @assert refused
    end
    @assert CONFIG["phenomenal_claim"]=="not_certified"
    println("U5 disjoint PASS eval rejection PASS SHA256(spec,core,run,predictions)=",h)
end
function c4()
    result=simulate(12345,:NO_CIRC_SAME_COST;diagnostic=true)
    @assert result.completed || result.physical_death
    b=birth(12345,0)
    b.y=b.odo_y=16-2.49
    b.dy=-2.49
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
    u1c()
    u1d()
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
            donor=zeros(240,3600)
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
        shelter_rate=mean(r->r.shelter_rate,rows),probe_normal=mean(r->r.normal,rows),
        probe_famine=mean(r->r.famine,rows),stay_rate=mean(r->r.stay_rate,rows),max_stay_run=maximum(r->r.max_stay_run,rows),
        rest_flips=mean(r->r.rest_flips,rows),stay_cont_counts=sum(r->r.stay_cont_counts,rows))
    if first(seeds)==first(DEV)
        for key in ("stay_rate","shelter_rate","max_stay_run","rest_flips","probe_normal","probe_famine")
            lo,hi=CONFIG["diagnostics"][key]
            val=getproperty(result,Symbol(key))
            println(g," ",key," actual=",val," predicted=",(lo,hi)," match=",lo<=val<=hi)
        end
    end
    println(g," rho=",rho/100," elapsed=",diagnostic," ",result," lives=",getproperty.(rows,:life))
    (;result...,rows)
end
function selectrho(score)
    table=Dict(r=>score(r) for r in GRID)
    best()=argmax(r->(table[r].life,table[r].completed,-r),collect(keys(table)))
    if best() in (10,90)
        for r in EXT
            table[r]=score(r)
        end
    end
    r=best()
    println("BEST_STATIC_SPLIT selected=",r/100)
    r,table[r]
end
# U-G5 reduction 1-(famine/5)/(normal/3) as an exact Rational{Int64} median.
function famine_drop(pairs)
    isempty(pairs) && return nothing
    s=sort([x.normal_total>0 ? 1-(3*x.famine_total)//(5*x.normal_total) : 0//1 for x in pairs])
    m=length(s)÷2
    isodd(length(s)) ? s[m+1] : (s[m]+s[m+1])//2
end
function gates(data,rho)
    u=data[:UNIFIED]
    beats(g,d,n)=u.life-data[g].life>=d && u.completed-data[g].completed>=n
    interaction(f)=f(u)-f(data[:RISK_ONLY])-f(data[:NO_CIRC_SAME_COST])+f(data[:NO_CIRC_RISK_ONLY])
    raw=interaction(x->x.life)
    logs=interaction(x->x.loglife)
    g2=all(g->beats(g,600,12),(:NO_CIRC_SAME_COST,:NO_CIRC_FREE,:RISK_ONLY,:MEM_RESET)) &&
        raw>=300 && logs>.15
    g3=all(g->beats(g,600,12),(:DECOUPLED_ROT80,:DECOUPLED_YOKED))
    g4=beats(:BEST_STATIC_SPLIT,250,0) && !(rho in (1,99))
    reached=filter(x->x.reached,u.rows)
    alive=isempty(reached) ? Inf : median(getproperty.(reached,:error))
    allerr=median(getproperty.(u.rows,:error))
    acc=isempty(reached) ? 0. : mean(x->x.accuracy,reached)
    pairs=filter(x->x.completed,u.rows)
    diff=[5*x.normal_total-3*x.famine_total for x in pairs]
    drop=famine_drop(pairs)
    p=wilcoxon(diff)
    g5=length(reached)>=16 && alive<=15 && allerr<=25 && acc>=.70 &&
        length(pairs)>=7 && p<.01 && drop!==nothing && drop>=1//10 && beats(:SIMPLE_BASELINE,800,14)
    g6=u.tv<.10 && data[:CURIOSITY_ERR].tv>.25
    println("interaction=",raw," log=",logs," famine completion delta=",u.completed-data[:BEST_STATIC_SPLIT].completed)
    println("reached=",length(reached)," median alive/all=",alive,"/",allerr,
        " accuracy alive/all=",acc,"/",mean(x->x.accuracy,u.rows),
        " pairs=",length(pairs)," reduction=",drop===nothing ? nothing : float(drop)," p=",p)
    # U1, U2b, U3, U3b, U4 and U5 are mandatory before every batch.
    outcomes=(true,g2,g3,g4,g5,g6)
    for (j,ok) in enumerate(outcomes)
        key="U-G$j"
        pred=CONFIG["predictions"][key]
        println(key," actual=",ok," prediction=",pred," match=",pred==ok)
    end
    metrics=(1.,raw,minimum(u.life-data[g].life for g in (:DECOUPLED_ROT80,:DECOUPLED_YOKED)),
             u.life-data[:BEST_STATIC_SPLIT].life,length(reached),u.tv)
    for (i,value) in enumerate(metrics)
        lo,hi=CONFIG["ranges"]["U-G$i"]
        println("U-G",i," metric=",value," range=",(lo,hi)," match=",lo<=value<=hi)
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
        rho,splitresult=selectrho(r->batch(seeds,:BEST_STATIC_SPLIT;rho=r))
    else
        exclusive(LOCK,stamp)
        rho=parse(Int,split(strip(stamp))[2])
        seeds=EVAL
        splitresult=batch(seeds,:BEST_STATIC_SPLIT;rho)
    end
    data=Dict(g=>(g==:BEST_STATIC_SPLIT ? splitresult : batch(seeds,g)) for g in GROUPS)
    if dev
        diag=batch(seeds,:NO_CIRC_SAME_COST;diagnostic=true)
        delta=diag.life-data[:NO_CIRC_SAME_COST].life
        lo,hi=CONFIG["diagnostics"]["elapsed_delta"]
        println("dev elapsed delta=",delta," predicted=",(lo,hi)," match=",lo<=delta<=hi)
        # v3r2 §5: UNIFIED death causes from the ledger (recording only, same trajectory).
        # Starvation: the death step was charged and left e<=0. Otherwise a membrane (poison) death.
        starve=poison=0
        for (seed,row) in zip(seeds,data[:UNIFIED].rows)
            ledger=zeros(Int,7,15)
            r=simulate(seed,:UNIFIED;ledger)
            @assert r.life==row.life && r.completed==row.completed seed
            r.completed && continue
            j=cld(r.life,240)
            sum(@view ledger[2:6,j])>0 && ledger[7,j]<=0 ? (starve+=1) : (poison+=1)
        end
        life=data[:UNIFIED].life
        for (key,val) in (("unified_starve",starve),("unified_poison",poison),("unified_life",life))
            lo,hi=CONFIG["diagnostics"][key]
            println("dev ",key," actual=",val," predicted=",(lo,hi)," match=",lo<=val<=hi)
        end
        retract=starve>=20 || poison>10 || !(data[:UNIFIED].tv<.10 && data[:CURIOSITY_ERR].tv>.25) ||
            life<data[:RISK_ONLY].life
        println("dev two-defect hypothesis ",retract ? "RETRACTED" : "kept",
            " (starve>=20/poison>10/U-G6 FAIL/UNIFIED<RISK_ONLY)")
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
