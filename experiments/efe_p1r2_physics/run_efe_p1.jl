using SHA, InteractiveUtils, Test
include("efe_p1_core.jl")
using .EFEP1Core

const ROOT = @__DIR__
const FILES = ("efe_p1_core.jl","run_efe_p1.jl","efe_p1_predictions.toml")
const OUT = joinpath(ROOT,"out")
const STAMP = joinpath(OUT,"dev_pass.stamp")
const UNIT_SEED = 0
const R1_CORE_SHA = "8d641c68b7cc42d89fa11c58a4a2ba0f1f0106ba0e4dd38a98819ff0af9ef60f"
digest(data) = bytes2hex(sha256(data))
const loaded = Dict(f=>digest(read(joinpath(ROOT,f))) for f in FILES)
@assert loaded["efe_p1_core.jl"] == R1_CORE_SHA "efe_p1_core.jl must match r1 bit-for-bit"

# Accept shasum -a 256 paths relative to the lab, experiments, or this folder.
function check_manifest(data,expected)
    seen = Set{String}()
    for line in eachline(IOBuffer(data))
        m = match(r"^([0-9a-f]{64}) [ *](.+)$",line)
        isnothing(m) && error("invalid freeze line")
        hash,path = m.captures
        name = basename(path)
        haskey(expected,name) && !(name in seen) || error("unexpected or duplicate file")
        path in (name,"./"*name,"efe_p1r2_physics/"*name,"experiments/efe_p1r2_physics/"*name,
                 joinpath(ROOT,name)) || error("invalid freeze path")
        hash == expected[name] || error("SHA-256 mismatch for $name")
        push!(seen,name)
    end
    length(seen) == length(expected) || error("incomplete freeze")
    return digest(data)
end
function authorize(mode,path; stamp=STAMP)
    mode in ("dev","eval") || error("invalid mode")
    isempty(path) && error("--freeze required")
    basename(path) == "freeze-efe-p1r2.txt" && isfile(path) || error("missing freeze")
    hash = check_manifest(read(path,String),loaded)
    for f in FILES
        digest(read(joinpath(ROOT,f))) == loaded[f] || error("source changed")
    end
    mode == "eval" && check_stamp(hash,stamp)
    return hash
end
function check_stamp(hash,path)
    isfile(path) || error("dev has not passed")
    verify_stamp(hash,read(path,String))
end
function verify_stamp(hash,data)
    data == hash*"\n" || error("dev stamp mismatch")
    return nothing
end

function audit()
    src = read(joinpath(ROOT,FILES[1]),String)
    @assert !occursin(r"@fastmath|\b(muladd|fma|sum|sum!|reward\w*)\b|報酬"i,src)
    policies = split(split(src,"# BEGIN POLICIES")[2],"# END POLICIES")[1]
    @assert !occursin(r"\bworld\b|phase_u|target_dir\s*="i,policies)
    @assert !ismutabletype(LocalObs) && isbitstype(LocalObs)
    @assert fieldnames(LocalObs) == (:r_here,:r_l,:r_r,:r_u,:r_d,
        :w_here,:w_l,:w_r,:w_u,:w_d,:vx,:vy,:e_body,:membrane)
    @assert !applicable(act!,policy(:REFLEX_IDLE,0),observe(World(0)),World(0))
    for (f,args) in ((step_wave!,Tuple{World}),(step_body!,Tuple{World,Int,Bool,Bool}),
                     (diffuse!,Tuple{World}),(observe,Tuple{World}),
                     (EFEP1Core.intake!,Tuple{World}),(EFEP1Core.distance2,Tuple{World,Int,Int}),
                     (EFEP1Core.quantize,Tuple{Float64}),(step!,Tuple{World,Agent,Int}),
                     (step!,Tuple{World,Oracle,Int}))
        io = IOBuffer()
        code_llvm(io,f,args;debuginfo=:none,optimize=true)
        ir = String(take!(io))
        @assert occursin("define ",ir)
        @assert !occursin(r"\b(fma|fmuladd|contract|fast)\b|vfm(add|sub)"i,ir) f
    end
end

function record!(buf,b,a,u,action)
    write(buf,u,action,b.R,b.W,b.W_prev,b.E_env,b.E_body,b.E_diss,b.membrane,
          b.alive,b.x,b.y,b.vx,b.vy,b.i0,b.j0,b.g,b.rng.state)
    if a isa Agent
        write(buf,a.rng.state,a.cue,a.launched)
    end
end

function episode(k,seed; trace=false)
    b,a = World(seed),policy(k,seed)
    buf = IOBuffer()
    ctx = SHA.SHA2_256_CTX()
    completed = reacquired = 0
    residual = 0.0
    for cycle in 1:P.n_cyc
        for u in 1:P.t_cyc
            action = step!(b,a,u)
            if u == P.u_tether_end
                residual = max(residual,peak(b))
                if k == :CUE_1BIT_MEM_RESET
                    @assert a.cue == IDLE
                end
            elseif u >= P.u_release && k == :CUE_1BIT_MEM_RESET && a.cue != IDLE
                reacquired += 1
            end
            if trace
                record!(buf,b,a,u,action)
                SHA.update!(ctx,take!(buf))
            end
        end
        b.alive && (completed += 1)
        # Continue field dynamics through the full horizon after death.
    end
    return (;completed,reacquired,residual,sha=bytes2hex(SHA.digest!(ctx)))
end
trajectory() = digest(join((episode(k,s;trace=true).sha for s in 0:2 for k in GROUPS),"\n"))

function snapshot(b,a)
    return (b.x,b.y,b.vx,b.vy,b.E_body,b.membrane,b.alive,b.E_env,b.E_diss,
            b.rng.state,a isa Agent ? a.rng.state : nothing,observe(b))
end
function symmetry()
    arrival = residual = 0.0
    for k in GROUPS
        pairs = [(World(UNIT_SEED),policy(k,UNIT_SEED)) for _ in 1:2]
        for u in 1:P.u_tether_end
            for (dir,(b,a)) in enumerate(pairs)
                step!(b,a,u;force=dir)
                @test energy(b) == P.e_body_init + P.e_env_init
                @test minimum(b.R) >= 0 && isfinite(peak(b))
                @test b.vx === b.vy === 0.0
                if u == 10
                    o = observe(b)
                    delta = o.w_l-o.w_r
                    @test (dir == LEFT ? delta : -delta) > 0.01
                    arrival = abs(delta)
                    if k in (:CUE_1BIT_MEM,:CUE_1BIT_MEM_RESET)
                        @test a.cue == dir
                    end
                end
            end
        end
        @test snapshot(pairs[1]...) === snapshot(pairs[2]...)
        for (dir,(b,a)) in enumerate(pairs)
            residual = max(residual,peak(b))
            @test 0 < peak(b) < G.wave_u60_max_abs
            @test all(x -> x === 0.0,waves(observe(b)))
            if k == :CUE_1BIT_MEM_RESET
                @test a.cue == IDLE
                for u in P.u_release:P.t_cyc
                    @test step!(b,a,u) == IDLE
                    @test a.cue == IDLE
                end
                @test peak(b) < 1e-14
            elseif k == :CUE_1BIT_MEM
                @test step!(b,a,P.u_release) == dir
            end
        end
    end
    return (;arrival,residual)
end
function blanket()
    b = World(UNIT_SEED)
    for u in 1:P.u_release
        step!(b,policy(:REFLEX_IDLE,0),u)
        fixed = observe(b)
        changed = deepcopy(b)
        fill!(changed.R,typemax(Int64))
        fill!(changed.W,-1e100)
        i,j = EFEP1Core.cell(b.x),EFEP1Core.cell(b.y)
        for (di,dj) in ((0,0),(-1,0),(1,0),(0,-1),(0,1))
            x,y = EFEP1Core.wrap(i+di),EFEP1Core.wrap(j+dj)
            changed.R[x,y],changed.W[x,y] = b.R[x,y],b.W[x,y]
        end
        regenerated = observe(changed)
        @test regenerated === fixed
        for k in GROUPS
            k == :ORACLE && continue
            a = policy(k,UNIT_SEED)
            other = deepcopy(a)
            spatial = deepcopy(a)
            before = act!(a,fixed)
            r,w = b.R,b.W
            b.R,b.W = fill(typemax(Int64),size(r)),fill(-1e100,size(w))
            @test before == act!(other,fixed)
            @test (a.cue,a.launched,a.rng.state) == (other.cue,other.launched,other.rng.state)
            b.R,b.W = r,w
            @test act!(spatial,regenerated) === before
            @test (spatial.kind,spatial.cue,spatial.launched,spatial.rng.state) ===
                  (a.kind,a.cue,a.launched,a.rng.state)
        end
    end
end
function negatives()
    lines = [loaded[f]*"  "*f*"\n" for f in FILES]
    valid = join(lines)
    h = check_manifest(valid,loaded)
    for mode in ("dev","eval")
        @test_throws ErrorException authorize(mode,"")
        @test_throws ErrorException authorize(mode,joinpath(ROOT,FILES[1]))
    end
    @test_throws ErrorException check_manifest(replace(valid,loaded[FILES[1]]=>"0"^64),loaded)
    @test_throws ErrorException check_manifest(join(lines[2:end]),loaded)
    @test_throws ErrorException check_manifest(valid*lines[1],loaded)
    @test_throws ErrorException check_stamp(h,"")
    @test_throws ErrorException verify_stamp(h,"0"^64*"\n")
    @test isnothing(verify_stamp(h,h*"\n"))
end
function prediction(k,mode)
    name = replace(lowercase(string(k)),"cue_1bit_mem"=>"cue1bit")
    return get(predictions,"pred_$(name)_complete_$mode",nothing)
end
function units()
    values = nothing
    @testset "P1 U1-U6" begin
        @test length(GROUPS) == 9
        for k in GROUPS
            @test prediction(k,"dev") isa Integer
        end
        for k in (:ORACLE,:CUE_1BIT_MEM,:CUE_1BIT_MEM_RESET)
            @test prediction(k,"eval") isa Integer
        end
        a = policy(:CUE_1BIT_MEM_RESET,UNIT_SEED)
        a.cue,a.launched = LEFT,true
        resetcue!(a)
        @test a.cue == IDLE && !a.launched
        values = symmetry()
        println("U1/U2 u10_diff=",values.arrival," u60_max=",values.residual)
        audit()
        println("U3 LLVM/source violations=0")
        blanket()
        println("U4 blanket differences=0")
        h = trajectory()
        @test h == trajectory()
        expr = "include("*repr(abspath(@__FILE__))*"); print(trajectory())"
        child = read(`$(Base.julia_cmd()) --startup-file=no -e $expr`,String)
        @test child == h
        println("U5 SHA-256=",h)
        negatives()
    end
    println("U6 reset reacquisition=0, negative checks passed")
    println("ALL_UNIT_PASS")
    return values
end

function evaluate(io,mode,values)
    band = mode == "dev" ? (seeds.dev_start:seeds.dev_end) : (seeds.eval_start:seeds.eval_end)
    @assert length(band) == 32 && (seeds.dev_end < seeds.eval_start || seeds.eval_end < seeds.dev_start)
    counts = Dict{Symbol,Int}()
    means = Dict{Symbol,Float64}()
    reacquired = 0
    residual = 0.0
    for k in GROUPS
        runs = [episode(k,s) for s in band]
        cycles = [r.completed for r in runs]
        counts[k] = count(==(P.n_cyc),cycles)
        means[k] = reduce(+,cycles)/length(band)
        reacquired += reduce(+,(r.reacquired for r in runs))
        residual = max(residual,maximum(r.residual for r in runs))
        pred = prediction(k,mode)
        match = isnothing(pred) ? "unspecified" : string(pred == counts[k])
        println(io,k," complete=",counts[k]," mean_cycles=",means[k]," prediction=",pred,
                " match=",match," cycles=",cycles)
    end
    for (key,x) in (("pred_wave_peak_diff_u10",values.arrival),
                    ("pred_wave_max_abs_u60",residual))
        println(io,key," predicted=",predictions[key]," measured=",x," delta=",x-predictions[key])
    end
    gap = 100.0*(counts[:CUE_1BIT_MEM]-counts[:CUE_1BIT_MEM_RESET])/length(band)
    g1 = residual < G.wave_u60_max_abs # all other G1 conditions fail closed in units/step!
    g2 = all(k -> counts[k] <= G.reflex_max_complete_of_32 &&
                  means[k] <= G.reflex_max_mean_cycles,GROUPS[1:6])
    g3 = counts[:ORACLE] >= G.oracle_min_complete_of_32
    g4 = counts[:CUE_1BIT_MEM] >= G.cue1bit_min_complete_of_32 &&
         counts[:CUE_1BIT_MEM_RESET] <= G.cue1bit_reset_max_complete_of_32 &&
         gap >= G.cue1bit_minus_reset_min_gap_pct && reacquired == 0
    println(io,"G1=$g1 G2=$g2 G3=$g3 G4=$g4 gap_pct=$gap reacquired=$reacquired")
    return g1 && g2 && g3 && g4
end

function main(args)
    usage = "usage: --mode unit | --mode dev|eval --freeze <path>"
    length(args) in (2,4) && args[1] == "--mode" || error(usage)
    mode = args[2]
    if mode == "unit"
        length(args) == 2 || error(usage)
        return units()
    end
    length(args) == 4 && args[3] == "--freeze" || error(usage)
    hash = authorize(mode,args[4])
    mkpath(OUT)
    report = joinpath(OUT,mode*"_report.txt")
    # Exclusive creation reserves this band even if a run is interrupted.
    file = Base.Filesystem.open(report,Base.Filesystem.JL_O_CREAT |
        Base.Filesystem.JL_O_EXCL | Base.Filesystem.JL_O_WRONLY,0o600)
    io = IOBuffer()
    println(io,"mode=$mode freeze_sha256=$hash phenomenal_claim=$phenomenal_claim")
    ok = false
    try
        values = units()
        authorize(mode,args[4]) == hash || error("freeze changed")
        ok = evaluate(io,mode,values)
    catch err
        println(io,"audit failure: ",sprint(showerror,err))
        rethrow()
    finally
        println(io,ok ? "VERDICT: EFE_P1_PASS" : "VERDICT: EFE_P1_FAIL")
        data = String(take!(io))
        close_after_write(file,data)
        print(data)
    end
    ok || exit(1)
    mode == "dev" && write(STAMP,hash*"\n")
end
function close_after_write(file,data)
    try
        write(file,Vector{UInt8}(codeunits(data))) == sizeof(data) || error("short report write")
    finally
        close(file)
    end
end
abspath(PROGRAM_FILE) == abspath(@__FILE__) && main(ARGS)
