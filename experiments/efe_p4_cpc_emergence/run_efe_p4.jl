using SHA, InteractiveUtils, Random
include("efe_p4_core.jl")
import .P4 as C
using .P4: P,M,S,G,world,observe,LocalObs,agent,episode,cycle!,Stats,site,splitid
const ROOT=@__DIR__
const FILES=[normpath(joinpath(ROOT,"../..",C.cfg["spec"])),joinpath.(ROOT,["efe_p4_core.jl","run_efe_p4.jl","efe_p4_predictions.toml"])...]
digest(f)=bytes2hex(open(sha256,f))
band(k)=getproperty(S,k).+(0:S.count-1)
function u1()
    b=world()
    C.release!(b,1,P.R_full)
    for _ in 1:P.T
        C.diffuse!(b)
        @assert minimum(b.R)>=0 && C.energy(b)==P.E_env+2P.E_init
    end
    @assert C.C1==1.59 && C.C2==0.65 && C.SPEED==1.
    println("U1 conservation=0 steps=",P.T," speed=",C.SPEED)
end
function u2()
    far=near=residual=0.
    independent=correct=0
    for v in shuffle(Xoshiro(S.wave),1:16)
        ref=LocalObs[]
        for j in 1:9
            b=world()
            heard=seen=(0,0)
            series=LocalObs[]
            peak=0.
            for u in 1:P.T
                t=u-P.speak+1
                pos,h=u<P.travel ? (Tuple(P.source),C.environment(j,u)) :
                    P.speak<=u<P.choose ? (Tuple(P.talk),C.pulse(splitid(v,4),t)) : ((1,1),0.)
                C.wave!(b,pos,h)
                o=observe(b,b.l)
                push!(series,o)
                C.step_body!(b,b.l,Tuple(P.wait))
                raw=abs(b.W[P.wait...])
                if u<P.speak
                    far=max(far,raw)
                    @assert o.w_here===0.
                    seen=C.sense(seen,u,observe(b,b.s))
                elseif u<P.choose
                    peak=max(peak,raw)
                    mod1(t,P.block)==P.read_delay+1 && (heard=C.decode(heard,cld(t,P.block),o))
                end
            end
            near=j==1 && isempty(ref) && near==0 ? peak : min(peak,near)
            residual=max(residual,maximum(abs,b.W),maximum(abs,b.prev))
            j==1 && (ref=series)
            same=map(===,ref,series)
            all(same) || println("mismatch ",(j,v,findall(!,same)))
            independent+=all(same)
            correct+=heard==splitid(v,4) && seen==splitid(j)
        end
    end
    println("U2 seed=",S.wave," near_min=",near," far_max=",far," residual=",residual," independent=",independent," decode=",correct,"/144")
    0<far<G.C2_far && near>G.C2_near && residual<G.C2_residual && independent==G.C2_independent && correct/144==G.C2_decode
end
function u2b()
    for q in (P.R_solo,P.R_late),j in 1:9
        b=world()
        C.reset!(b.s,site(j))
        C.release!(b,j,q)
        for _ in P.release:P.T
            @assert !C.joined(observe(b,b.s))
            C.diffuse!(b)
        end
    end
    o=[episode(i,:ORACLE_PAIR) for i in band(:budget)]
    r=[episode(i,:RANDOM_PAIR) for i in band(:budget)]
    no,nr=count(x->x.finished,o),count(x->x.finished,r)
    println("U2b oracle=",no," random=",nr," full=",sum(x->x.full,o)," sites=",count_ones(reduce(|,getfield.(o,:sites)))," damage=",extrema(x->x.damage,r)," solo/late false positives=0")
    @assert all(x->!x.finished || (x.sites==511 && x.full==P.cycles),o)
    @assert P.hazard_membrane_dmg == -1
    no>=G.C2_oracle && nr<=G.C2_random
end
function u3()
    for i in band(:budget)
        seq=C.schedule(i)
        @assert all(k->sort(seq[k:k+5])==sort(M.train),1:6:P.train)
        for role in 1:2
            @assert all(j->count(==(j),seq[role:2:P.train])==3,M.train)
            @assert all(j->count(==(j),seq[P.train+role:2:end])==2,M.unseen)
        end
    end
    for h in (true,false)
        a=agent(S.wave,h)
        @assert a.tables!=agent(S.wave+1,h).tables
        w=C.say(a,1,false)
        p=C.belief(a,w)
        @assert sum(p)≈1 && C.update!(a,1,w,:hit) && C.belief(a,w)[1]>p[1]
        @assert !C.update!(a,1,(0,0),:late)
    end
    println("U3 schedules=32 roles=3/2 prior_expected=5.0")
    a=agent(S.wave,false)
    a.elapsed=P.choose-1
    fcfg=C.F
    function flip(pos,far,close)
        p=zeros(9)
        p[far],p[close]=fcfg.p_far,fcfg.p_near
        action(e,m)=C.choose(a,LocalObs(0.,0,e,m,pos...),p,Int[])
        (argmax(p),action(fcfg.high_e,fcfg.high_m),action(fcfg.low_e,fcfg.low_m))
    end
    f=flip(site(fcfg.near),fcfg.far,fcfg.near)
    normal=flip(P.wait,9,4)
    println("U3b (MAP,high,low) corner=",f," wait=",normal)
    @assert f[1]==f[2]==9 && f[3] in (0,1)
end
function audit()
    code=read(FILES[2],String)
    parts=split(code,"# BEGIN POLICIES")
    @assert length(parts)==2
    sections=split(parts[2],"# END POLICIES")
    @assert length(sections)==2
    policy=sections[1]
    @assert all(name->occursin(name,policy),("say(","belief(","choose(","update!(","joined(","identify(","sense(","drive("))
    @assert !occursin(r"\b(World|Body|step|step_body|wave|observe|reward|truth|success|partner|other|env|speaker|listener|eval|getfield|Main|b|j_true|X|Y)\b",policy)
    @assert !occursin(r"@fastmath|\b(fma|muladd|reward)\b",code)
    @assert !occursin(r"Agent.*Agent",policy)
    A,O,B,D,W=C.Agent,LocalObs,C.World,C.Body,C.PairWord
    checks=((C.wave!,Tuple{B,W,Float64}),(C.diffuse!,Tuple{B}),
        (C.axis,Tuple{Float64,Float64,Float64,Int}),(C.step_body!,Tuple{B,D,W}),
        (C.observe,Tuple{B,D}),(C.quant,Tuple{Float64}),(C.near,Tuple{Float64,Float64,Int}),
        (C.pulse,Tuple{W,Int}),(C.say,Tuple{A,Int,Bool}),(C.belief,Tuple{A,W}),
        (C.posterior,Tuple{Matrix{Float64},Int}),(C.update!,Tuple{A,Int,W,Symbol}),
        (C.choose,Tuple{A,O,Vector{Float64},Vector{Int}}),(C.forget!,Tuple{A,O}),
        (C.sense,Tuple{W,Int,O}),(C.decode,Tuple{W,Int,O}),
        (C.drive,Tuple{O,W}),(C.identify,Tuple{O}),
        (C.step!,Tuple{B,Int,Int,Bool,Bool}),(C.agent,Tuple{Int,Bool}),
        (cycle!,Tuple{B,A,A,Int,Int,Symbol,Xoshiro,Stats,Vector{W}}))
    for (fn,types) in checks
        ir=sprint(io->code_llvm(io,fn,types;raw=true,debuginfo=:none))
        @assert !occursin(r"llvm\.(?:fma|fmuladd)\.|\b(?:contract|fast|reassoc)\b",ir) fn
    end
    println("U4 blanket=0 reward=0 llvm=",length(checks)," forbidden=0")
end
function fingerprints()
    join([bytes2hex(sha256(take!(episode(i,:CPC_COMP).trace))) for i in first(band(:budget),G.C1_sha)],",")
end
function u4()
    audit()
    cmd=`$(Base.julia_cmd()) --project=$(dirname(dirname(ROOT))) $(abspath(@__FILE__)) --mode unit`
    hashes=fingerprints()
    @assert hashes==strip(read(addenv(cmd,"P4_HASH_ONLY"=>"1"),String))
    println("U4 SHA256=",hashes)
end
function unit()
    u1()
    w=u2()
    b=u2b()
    u3()
    u4()
    u5()
    @assert w && b
    println("ALL_UNIT_PASS")
end
function verify_manifest(body)
    paths=Set{String}()
    for line in split(body,'\n')
        (isempty(strip(line)) || startswith(strip(line),"#")) && continue
        m=match(r"^([0-9a-fA-F]{64})\s+\*?(.+)$",line)
        isnothing(m) && error("bad freeze syntax")
        path=only(filter(f->any(d->normpath(joinpath(d,m[2]))==f,
            (ROOT,dirname(ROOT),dirname(dirname(ROOT)))),FILES))
        path in paths && error("duplicate")
        lowercase(m[1])==digest(path) || error("changed $path")
        push!(paths,path)
    end
    paths==Set(FILES) || error("incomplete freeze")
    bytes2hex(sha256(body))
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
function guard(hash,stamp,started)
    started && error("eval already started")
    stamp==hash*"\n" || error("dev pass required")
    true
end
function rejects(f)
    try
        f()
        false
    catch
        true
    end
end
function u5()
    groups=Any[[S.wave],band(:budget),band(:dev),band(:eval),band(:dev).+S.yoke,band(:eval).+S.yoke]
    @assert all(isdisjoint(groups[i],groups[j]) for i in eachindex(groups) for j in 1:i-1)
    lines=[digest(f)*"  "*f for f in FILES]
    body=join(lines,"\n")
    hash=verify_manifest(body)
    @assert rejects(()->verify_manifest(join(lines[2:end],"\n")))
    @assert rejects(()->verify_manifest(body*"\n"*lines[1]))
    @assert rejects(()->verify_manifest(replace(body,digest(FILES[1])=>"0"^64)))
    @assert guard(hash,hash*"\n",false)
    @assert all(rejects(()->guard(hash,x,y)) for (x,y) in ((nothing,false),("bad",false),(hash*"\n",true)))
    @assert C.cfg["phenomenal_claim"]=="not_certified"
    @assert !gate5(prevfloat(G.C5_hseen),1.,true,1.,1.,0.)
    @assert !gate5(1.,prevfloat(G.C5_htrain),true,1.,1.,0.)
    @assert gate5(G.C5_hseen,G.C5_htrain,true,G.C5_new,G.C5_live,G.C5_hnew)
    @assert Set(keys(C.cfg["predictions"]))==Set("C$i" for i in 1:5)
    println("U5 freeze=4 isdisjoint=PASS eval_refusal=3/3")
end

# One physical trial per fresh reference body, always at evaluation temperature.
function trial(a,d,j,g)
    cycle!(world(),deepcopy(a),deepcopy(d),P.train+1,j,g,Xoshiro(S.wave),Stats())
end
ratio(x,n)=n==0 ? NaN : x/n
function seen(rows,seeds)
    same=cross=n=0
    for i in eachindex(rows)
        pair=rows[i].snap
        next=rows[mod1(i+1,length(rows))].snap
        (isnothing(pair)||isnothing(next)) && continue
        n+=1
        for j in M.train,r in 1:2
            same+=trial(pair[r],pair[3-r],j,:SAME_PAIR_SEEN)==j
            cross+=trial(pair[r],next[3-r],j,:CROSS_DIALECT)==j
        end
    end
    dictionaries=Set(Tuple(C.say(a,j,false) for a in z.snap for j in 1:9) for z in rows if z.snap!==nothing)
    init_dictionaries=Set(Tuple(C.say(a,j,false) for a in (C.agent(2s,false),C.agent(2s+1,false)) for j in 1:9) for s in seeds)
    sa,cr=ratio(same,12n),ratio(cross,12n)
    println("C4 N_pair=",n," common=",(sa,cr)," fixed=",(same/(12S.count),cross/(12S.count))," dictionaries=",length(dictionaries)," init_dictionaries=",length(init_dictionaries))
    n>=G.C4_pairs && sa>=G.C4_same && cr<=G.C4_cross && same-cross>=G.C4_gap*12n && length(dictionaries)>=G.C4_unique
end
function interventions(rows)
    total=base=0
    masks=zeros(Int,2)
    swaps=zeros(Int,2)
    for z in rows
        isnothing(z.snap) && continue
        for r in 1:2,j in M.unseen
            a,d=z.snap[r],z.snap[3-r]
            k=trial(a,d,j,:CPC_COMP)
            total+=1
            base+=k==j
            for t in 1:2
                masks[t]+=trial(a,d,j,(:MASK_SLOT1,:MASK_SLOT2)[t])==j
                v=trial(a,d,j,(:SWAP_SLOT1,:SWAP_SLOT2)[t])
                if k!=0 && v!=0
                    x,y=splitid(k),splitid(v)
                    swaps[t]+=x[t]!=y[t] && x[3-t]==y[3-t]
                end
            end
        end
    end
    println("C5 n=",total," intact=",ratio(base,total)," masks=",masks./total," swaps=",swaps./total)
    total>0 && all(masks .<= G.C5_mask*total) && all(base .- masks .>= G.C5_drop*total) && all(swaps .>= G.C5_swap*total)
end
function summarize(g,rows)
    l=sum(z->z.late,rows)
    n=sum(z->z.novel,rows)
    result=(late=l/(12S.count),live_late=ratio(l,sum(z->z.nl,rows)),
        novel=n/(12S.count),live_novel=ratio(n,sum(z->z.nn,rows)),
        complete=count(z->z.finished,rows),shuffle=ratio(sum(z->z.changed,rows),sum(z->z.received,rows)))
    println(g," ",result)
    result
end
healthy9(seen,late)=seen>=G.C5_hseen && late>=G.C5_htrain
function gate5(seen,late,causal,novel,live,holistic)
    healthy9(seen,late) && causal && novel>=G.C5_new && live>=G.C5_live &&
        holistic<=G.C5_hnew && round(Int,12S.count*(novel-holistic))>=G.C5_gap*12S.count
end
function experiment(seeds)
    controls=(:YOKED_WAVE,:SHUFFLE_WAVE,:NO_COMM,:MEM_RESET)
    rows=Dict{Symbol,Vector{Stats}}()
    for g in (:CPC_COMP,:HOLISTIC_9,controls...)
        rows[g]=[g==:YOKED_WAVE ? episode(i,g,episode(i+S.yoke,:CPC_COMP).tape) : episode(i,g) for i in seeds]
    end
    results=Dict(g=>summarize(g,x) for (g,x) in rows)
    a,h=results[:CPC_COMP],results[:HOLISTIC_9]
    c3=a.late>=G.C3_train && a.complete>=G.C3_alive && results[:SHUFFLE_WAVE].shuffle>=G.C3_shuffle &&
        all(g->round(Int,12S.count*(a.late-results[g].late))>=G.C3_gap*12S.count && a.complete-results[g].complete>=G.C3_margin,controls)
    c4=seen(rows[:CPC_COMP],seeds)
    hr=filter(z->z.snap!==nothing,rows[:HOLISTIC_9])
    hits=0
    for z in hr,r in 1:2,j in M.train
        hits+=trial(z.snap[r],z.snap[3-r],j,:HOLISTIC_9)==j
    end
    hs=ratio(hits,12length(hr))
    healthy=healthy9(hs,h.live_late)
    println("C5 HOLISTIC_9 seen=",hs," fixed=",hits/(12S.count)," survivors=",length(hr)," healthy=",healthy)
    causal=interventions(rows[:CPC_COMP])
    c5=gate5(hs,h.live_late,causal,a.novel,a.live_novel,h.novel)
    (true,true,c3,c4,c5)
end
function verdict(gates)
    for (i,x) in enumerate(gates)
        expected=C.cfg["predictions"]["C$i"]
        println("C$i=",x," predicted=",expected," match=",expected==x)
    end
    println(all(gates) ? "VERDICT: EFE_P4_PASS" : "VERDICT: EFE_P4_FAIL")
    all(gates)
end
function main(args)
    if args==["--mode","unit"]
        if get(ENV,"P4_HASH_ONLY","")=="1"
            print(fingerprints())
        else
            unit()
        end
        return
    end
    length(args)==4 && args[1]=="--mode" && args[2] in ("dev","eval") && args[3]=="--freeze" ||
        error("--mode unit | --mode dev|eval --freeze <path>")
    path=args[4]
    basename(path)==C.cfg["freeze"] || error("wrong manifest")
    check()=verify_manifest(read(path,String))
    hash=check()
    stamp=joinpath(ROOT,"dev_pass.stamp")
    lock=joinpath(ROOT,"eval_started.stamp")
    evaluation=args[2]=="eval"
    evaluation && guard(hash,isfile(stamp) ? read(stamp,String) : nothing,ispath(lock))
    try
        unit()
        @assert check()==hash
        evaluation && exclusive(lock,hash)
        gates=experiment(band(Symbol(args[2])))
        @assert check()==hash
        all(gates) && !evaluation && exclusive(stamp,hash)
        ok=verdict(gates)
        ok || exit(1)
    catch
        println("VERDICT: EFE_P4_FAIL")
        rethrow()
    end
end
main(ARGS)
