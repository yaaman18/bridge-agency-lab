using SHA, Sockets, Random
const CORE = joinpath(@__DIR__, "..", "efe_p1r3_physics", "efe_p1_core.jl")
const EXPECTED = "82a9a2fe0948dd55ecfeb62cee3d88b0a9c6a07d737832a73fd7dc72792f37e1"
@assert bytes2hex(sha256(read(CORE))) == EXPECTED
include(CORE)
using .EFEP1Core
const C = EFEP1Core
pushfirst!(LOAD_PATH, normpath(joinpath(@__DIR__, "../..")))
import JSON
popfirst!(LOAD_PATH)
const PAGE = read(joinpath(@__DIR__, "ui", "index.html"), String)
const LAST = P.t_cyc * P.n_cyc
const DEFAULT = 73120901
const RIGHTS = GROUPS[1:7]

struct HumanPulse
    step_idx::Int
    i::Int
    j::Int
    amp::Float64
end

mutable struct Column
    kind::Symbol
    b::World
    a::Union{Agent,Oracle}
    reference::Union{Nothing,World}
    action::Int
    completed::Int
end
mutable struct Session
    seed::Int
    right::Symbol
    cols::Vector{Column}
    t::Int
    intervened::Bool
    events::Vector{HumanPulse}
    cursor::Int
end
function Session(seed=DEFAULT, right=:REFLEX_WAVE)
    kinds = (:CUE_1BIT_MEM, :CUE_1BIT_MEM_RESET, right)
    Session(seed,right,[Column(k,World(seed),policy(k,seed),nothing,IDLE,0)
                        for k in kinds],0,false,HumanPulse[],1)
end

# Same source locations as the live body. Keep a pulse-free wave component
# for the cycle-end decay check even when a pulse arrives on the final tick.
function demo_step!(c,u)
    b,a,ref = c.b,c.a,c.reference::World
    if u == 1
        b.i0,b.j0 = C.cell(b.x),C.cell(b.y)
        b.x,b.y = Float64(b.i0),Float64(b.j0)
        b.vx,b.vy = 0.0,0.0
        b.g = C.side!(b.rng)
    end
    target = C.site(b,b.g)
    if u <= P.wave_cue_steps
        for w in (b,ref)
            w.W[target,b.j0] += P.wave_cue_amp
        end
    elseif u == P.u_release
        for w in (b,ref)
            w.W[b.i0,b.j0] += P.wave_go_amp
        end
        @assert b.E_env >= P.r_pulse
        b.E_env -= P.r_pulse
        b.R[target,b.j0] += P.r_pulse
    end
    step_wave!(ref)
    step_wave!(b)
    diffuse!(b)
    obs = observe(b)
    action = b.alive ? (a isa Oracle ? act_oracle!(a,obs,b.g) : act!(a,obs)) : IDLE
    if u == P.u_tether_end && a isa Agent && a.kind == :CUE_1BIT_MEM_RESET
        resetcue!(a)
    end
    step_body!(b,action,C.paid(a),u >= P.u_release)
    if u == P.t_cyc
        @assert peak(ref) < 1e-14
        b.E_env += C.sum_int64(b.R)
        fill!(b.R,0)
    end
    @assert abs(energy(b)-C.E0) == G.cons_err_max == 0
    @assert minimum(b.R) >= 0 && all(isfinite,b.W) && all(isfinite,b.W_prev)
    action
end

function advance!(s,n)
    for t in s.t+1:min(LAST,s.t+n)
        u = mod1(t,P.t_cyc)
        while s.cursor <= length(s.events) && s.events[s.cursor].step_idx == t
            e = s.events[s.cursor]
            for c in s.cols
                s.intervened || (c.reference = deepcopy(c.b))
                c.b.W[e.i,e.j] += e.amp
            end
            s.intervened = true
            s.cursor += 1
        end
        for c in s.cols
            c.action = s.intervened ? demo_step!(c,u) : C.step!(c.b,c.a,u)
            u == P.t_cyc && c.b.alive && (c.completed += 1)
        end
        s.t = t
    end
end

function digest(b)
    io = IOBuffer()
    for v in (b.R,b.W,b.W_prev,b.E_env,b.E_body,b.E_diss,b.membrane,
              b.alive,b.x,b.y,b.vx,b.vy)
        write(io,v)
    end
    bytes2hex(sha256(take!(io)))
end
hashes(s) = [digest(c.b) for c in s.cols]
err(b) = abs(energy(b)-C.E0)
function verify(s)
    r = Session(s.seed,s.right)
    append!(r.events,s.events)
    advance!(r,s.t)
    live_sha,replay_sha = hashes(s),hashes(r)
    (;ok=true,matched=live_sha==replay_sha,live_sha,replay_sha,
      cons_err_max=maximum(err(c.b) for c in (s.cols...,r.cols...)),
      event_count=length(s.events),t=s.t)
end
function snapshot(c)
    b = c.b
    # JSON outer index i, inner index j.
    (;kind=string(c.kind),R=collect(eachrow(b.R)),W=collect(eachrow(b.W)),
      b.x,b.y,b.vx,b.vy,e_body=b.E_body,b.membrane,b.alive,cons_err=err(b),
      c.completed,last_action=c.action,cue_state=c.a isa Agent ? c.a.cue : nothing,
      anchor=(b.i0,b.j0),target_g=b.g)
end
function state(s)
    u = s.t == 0 ? 0 : mod1(s.t,P.t_cyc)
    (;ok=true,s.t,s.seed,right=string(s.right),cycle=max(1,cld(s.t,P.t_cyc)),u,
      tethered=u<=P.u_tether_end,s.intervened,event_count=length(s.events),
      pending=length(s.events)-s.cursor+1,terminal=s.t==LAST,
      membrane_max=P.membrane_max,columns=snapshot.(s.cols))
end

struct Reject <: Exception
    status::Int
end
check(ok,status=400) = ok || throw(Reject(status))
struct App
    host::String
    token::String
    session::Base.RefValue{Session}
    lock::ReentrantLock
end
App(port) = App("127.0.0.1:$port",bytes2hex(rand(RandomDevice(),UInt8,32)),
                Ref(Session()),ReentrantLock())

# Only flat objects with known ASCII keys and scalar values are accepted.
function params(body)
    body = strip(body)
    isempty(body) && return Dict{String,Any}()
    check(startswith(body,"{") && endswith(body,"}"))
    d = Dict{String,Any}()
    inside = strip(chop(body;head=1,tail=1))
    isempty(inside) && return d
    for pair in split(inside,',')
        m = match(r"^\s*\"([a-z]+)\"\s*:\s*(\"[A-Z_]+\"|-?(?:0|[1-9][0-9]*)(?:\.[0-9]+)?(?:[eE][+-]?[0-9]+)?)\s*$",pair)
        check(m !== nothing)
        k,v = m.captures
        check(!haskey(d,k))
        d[k] = startswith(v,"\"") ? chop(v;head=1,tail=1) :
               occursin(r"[.eE]",v) ? tryparse(Float64,v) : tryparse(Int,v)
        check(d[k] !== nothing)
    end
    d
end
function integer(v,lo,hi)
    check(v isa Int && lo <= v <= hi)
    v
end
function api!(app,path,d)
    s = app.session[]
    if path == "/api/reset"
        check(all(k in ("seed","right") for k in keys(d)))
        seed = integer(get(d,"seed",DEFAULT),0,2^53-1)
        idx = findfirst(k->string(k)==get(d,"right","REFLEX_WAVE"),RIGHTS)
        check(idx !== nothing)
        s = app.session[] = Session(seed,RIGHTS[idx])
    elseif path == "/api/step"
        check(length(d)==1)
        advance!(s,integer(get(d,"steps",nothing),1,20))
    elseif path == "/api/pulse"
        check(s.t < LAST && length(d)==3)
        i = integer(get(d,"i",nothing),1,C.N)
        j = integer(get(d,"j",nothing),1,C.N)
        amp = get(d,"amp",nothing)
        check(amp isa Real && -50 <= amp <= 50)
        push!(s.events,HumanPulse(s.t+1,i,j,Float64(amp)))
    elseif path == "/api/replay_verify"
        check(isempty(d))
        return verify(s)
    else
        throw(Reject(404))
    end
    state(s)
end

function request(app,io)
    buf = UInt8[]
    while true
        check(length(buf)<16384)
        push!(buf,read(io,UInt8))
        n = length(buf)
        n>=4 && buf[n]==10 && buf[n-1]==13 && buf[n-2]==10 && buf[n-3]==13 && break
    end
    lines = split(String(buf),"\r\n";keepempty=false)
    check(!isempty(lines))
    parts = split(lines[1],' ')
    check(length(parts)==3 && parts[3]=="HTTP/1.1")
    method,path = parts
    h = Dict{String,String}()
    for line in lines[2:end]
        m = match(r"^([A-Za-z0-9_-]+):[ \t]*([ -~]*)$",line)
        check(m !== nothing)
        key = lowercase(m[1])
        check(!haskey(h,key))
        h[key] = strip(m[2])
    end
    origin = "http://"*app.host
    check(get(h,"host","")==app.host && get(h,"origin",origin)==origin,403)
    check(get(h,"sec-fetch-site","none") in ("none","same-origin"),403)
    check(!haskey(h,"transfer-encoding"))
    len = tryparse(Int,get(h,"content-length","0"))
    check(len !== nothing && 0<=len<=16384)
    if method=="GET"
        check(len==0)
        path=="/" && return ("text/html",replace(PAGE,"__EFEP15_TOKEN__"=>app.token))
        check(path=="/api/state",404)
        return ("application/json",lock(()->JSON.json(state(app.session[])),app.lock))
    end
    check(method=="POST",405)
    check(haskey(h,"origin") && get(h,"x-efep15-token","")==app.token,403)
    bytes = read(io,len)
    check(length(bytes)==len && isvalid(String,bytes))
    d = params(String(bytes))
    ("application/json",lock(()->JSON.json(api!(app,path,d)),app.lock))
end
function handle(app,input,output=input)
    status = 200
    mime,body = try
        request(app,input)
    catch e
        if e isa Reject || e isa EOFError
            status = e isa Reject ? e.status : 400
        else
            rethrow()
        end
        ("application/json",JSON.json((;ok=false,status)))
    end
    print(output,"HTTP/1.1 ",status,status==200 ? " OK" : " Error",
          "\r\nContent-Type: ",mime,"; charset=utf-8\r\nContent-Length: ",sizeof(body),
          "\r\nConnection: close\r\nCache-Control: no-store\r\nX-Frame-Options: DENY",
          "\r\nContent-Security-Policy: default-src 'none'; script-src 'unsafe-inline'; style-src 'unsafe-inline'; connect-src 'self'; frame-ancestors 'none'\r\n\r\n",body)
end
function serve(server,app)
    while isopen(server)
        sock = accept(server)
        @async let client=sock
            timer = Timer(_->close(client),10)
            try
                handle(app,client)
            catch e
                e isa Base.IOError || @error "処理失敗" exception=(e,catch_backtrace())
            finally
                close(timer)
                close(client)
            end
        end
    end
end

# Exercise the same HTTP bytes and handler without an outbound connection.
function probe(app,path,d=(;);token=app.token,host=app.host,origin="http://"*app.host,
               status=200,method="POST",body=JSON.json(d))
    input = IOBuffer("$method $path HTTP/1.1\r\nHost: $host\r\nOrigin: $origin\r\nX-EFEP15-Token: $token\r\nContent-Length: $(sizeof(body))\r\n\r\n$body")
    out = IOBuffer()
    handle(app,input,out)
    head,data = split(String(take!(out)),"\r\n\r\n";limit=2)
    @assert startswith(head,"HTTP/1.1 $status ")
    path=="/" ? data : JSON.parse(data)
end
function unit(app)
    @assert bytes2hex(sha256(read(CORE)))==EXPECTED
    println("U1 PASS")
    s,r = Session(),Session()
    for t in 1:LAST
        advance!(s,1)
        for (c,q) in zip(s.cols,r.cols)
            @assert C.step!(q.b,q.a,mod1(t,P.t_cyc))==c.action
            @assert digest(q.b)==digest(c.b) && err(c.b)==0
        end
    end
    println("U2 PASS")
    probe(app,"/api/reset",(;seed=DEFAULT,right="REFLEX_RAND"))
    step(n) = probe(app,"/api/step",(;steps=n))
    pulse(i,j,amp) = probe(app,"/api/pulse",(;i,j,amp))
    step(20); step(20); step(19)
    pulse(16,16,25.0); pulse(1,32,-50)
    @assert step(1)["intervened"]
    @assert all(c.b.W_prev[1,32] < -49 for c in app.session[].cols)
    for _ in 1:5
        step(19)
    end
    step(4); pulse(32,1,50); step(20)
    v = probe(app,"/api/replay_verify")
    @assert v["matched"] && v["event_count"]==3 && v["cons_err_max"]==0
    @assert collect(v["live_sha"])==hashes(app.session[])
    println("U3 PASS")
    before = JSON.json(state(app.session[])),hashes(app.session[])
    for kw in ((;token="bad"),(;origin="null"),(;host="elsewhere"))
        probe(app,"/api/reset";status=403,kw...)
    end
    for d in ((;i=0,j=1,amp=1),(;i=1,j=33,amp=0),(;i=1,j=1,amp=51))
        probe(app,"/api/pulse",d;status=400)
    end
    probe(app,"/api/step",(;steps=21);status=400)
    probe(app,"/api/reset",(;right="UNKNOWN");status=400)
    probe(app,"/api/reset";body=" "^16385,status=400)
    @assert before==(JSON.json(state(app.session[])),hashes(app.session[]))
    @assert probe(app,"/api/state";method="GET",body="")["t"]==179
    advance!(app.session[],LAST)
    probe(app,"/api/pulse",(;i=1,j=1,amp=1);status=400)
    @assert verify(app.session[]).matched
    println("U4 PASS")
    page = probe(app,"/";method="GET",body="")
    @assert occursin(app.token,page) && occursin("phenomenal_claim = :not_certified",PAGE)
    @assert !occursin(r"innerHTML|://|//|\bcdn\b"i,PAGE)
    println("U5 PASS\nALL_UNIT_PASS")
end

function main(args)
    @assert iseven(length(args))
    opts = Dict(args[i]=>args[i+1] for i in 1:2:length(args))
    mode = get(opts,"--mode","serve")
    @assert mode in ("unit","serve")
    port = mode=="unit" ? 0 : parse(Int,get(opts,"--port","8766"))
    @assert 0<=port<=65535
    server = listen(ip"127.0.0.1",port)
    try
        app = App(last(getsockname(server)))
        if mode=="unit"
            unit(app)
        else
            println("http://",app.host,"/")
            serve(server,app)
        end
    finally
        close(server)
    end
end
main(ARGS)
