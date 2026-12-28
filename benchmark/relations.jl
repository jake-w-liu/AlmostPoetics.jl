using AlmostPoetics, Random
function swaps(f,o,v,at)
    at>length(v) && return f(o)
    i=v[at]
    for q in at:length(v)
        j=v[q]
        o[i],o[j]=o[j],o[i]
        swaps(f,o,v,at+1)
        o[i],o[j]=o[j],o[i]
    end
end
function truth(x,labels)
    n=length(x)
    pinned=[i==1||i==n||count(==(x[i]),x)>1 for i in eachindex(x)]
    free=findall(!,pinned)
    target=sort([(x[i],x[i+1]) for i in 1:n-1])
    orders=Vector{Int}[]
    swaps(collect(1:n),free,1) do o
        if labels!==nothing && labels[o]!=labels
            return
        end
        if sort([(x[o[i]],x[o[i+1]]) for i in 1:n-1])==target
            push!(orders,copy(o))
        end
    end
    return orders
end
const configs=Ref(0)
const tests=Ref(0)
const succeeds=Ref(0)
const graphs=Ref(0)
const edges=Ref(0)
const mutableconfigs=Ref(0)
const multiple=Ref(0)
const maxorders=Ref(0)
const rng=Xoshiro(456689015)
function assignment(p, orders,requests)
    tests[]+=1
    a=returnassignment(p,requests)
    best=typemax(Int)
    total=0
    minimum_count=0
    example=0
    for o in orders
        all(r->o[r.first-1]==r.second,requests)||continue
        total+=1
        d=count(i->i!=o[i],eachindex(o))
        if d<best
            best=d
            minimum_count=0
        end
        if d==best
            minimum_count+=1
            if a!==nothing && o==a.order
                example=d
            end
        end
    end
    if total==0
        @assert a===nothing (requests,a,p,orders)
    else
        succeeds[]+=1
        multiple[]+=minimum_count>1
        @assert a!==nothing && best==a.changed==example && total==a.completions && minimum_count==a.minima && a.order in orders && all(r->a.order[r.first-1]==r.second,requests) (requests,a,p,orders)
    end
end
include("graphcheck.jl")
function graph(p,orders,links)
    preserving(p,orders,links)
    graphs[]+=1; edges[]+=length(links)
    # Duplicate and reverse to check set semantics.
    es=vcat(links,reverse.(links),links)
    actual=linkretention(p,es)
    ind=linkretention(p,(i=>j for (i,j) in es);independent=true)
    @assert length(actual.retention)==length(ind.retention)==length(links)
    L=Set(links)
    a=b=0//1
    for e in links
        i,j=e
        preserved=count(o->minmax(o[i],o[j]) in L,orders)//length(orders)
        left=zeros(Int,length(first(orders)))
        right=similar(left)
        fill!(right,0)
        for o in orders
            left[o[i]]+=1
            right[o[j]]+=1
        end
        draws=sum(left[a]*right[b]+left[b]*right[a] for (a,b) in L)
        indep=draws//length(orders)^2
        @assert actual.retention[e]==preserved (e,orders,L,actual)
        @assert ind.retention[e]==indep (e,orders,L,ind)
        a+=1-preserved
        b+=1-indep
    end
    @assert a==actual.lost && b==ind.lost
end
function challenge(x,labels,bigcase=false)
    configs[]+=1
    p=returnplan(x;labels)
    n=length(x)
    expected_positions=[i for i in 2:n if x[i] in x[1:i-1]]
    @assert p.returns==expected_positions
    orders=truth(x,labels)
    @assert p.count==length(orders)
    maxorders[]=max(maxorders[],length(orders))
    mutableconfigs[]+=length(orders)>1
    assignment(p,orders,Pair{Int,Int}[])
    for i in expected_positions
        @assert sort!(unique([o[i-1] for o in orders]))==predecessors(p,i)
        for s in eachindex(x)
            assignment(p,orders,[i=>s])
        end
    end
    if !bigcase
        for i in expected_positions,j in expected_positions
            i<=j || continue
            for s in eachindex(x),t in eachindex(x)
                assignment(p,orders,[i=>s,j=>t])
            end
        end
    end
    if !isempty(expected_positions)
        for _ in 1:(bigcase ? 200 : 4)
            chosen=rand(rng,expected_positions,rand(rng,1:n+1))
            donor=rand(rng,orders)
            assignment(p,orders,[i=>donor[i-1] for i in chosen])
            assignment(p,orders,[i=>rand(rng,orders)[i-1] for i in chosen])
        end
    end
    allpairs=[(i,j) for i in 1:n for j in (i+1):n]
    preserving(p,orders,Tuple{Int,Int}[])
    graph(p,orders,allpairs)
    for _ in 1:(bigcase ? 5 : 1)
        graph(p,orders,filter(e->rand(rng,Bool),allpairs))
    end
end
function explore(x,n)
    if length(x)==n
        challenge(x,nothing)
        challenge(x,isodd.(1:n))
        return
    end
    for k in 1:(maximum(x)+1)
        push!(x,k)
        explore(x,n)
        pop!(x)
    end
end
stats()=(@show configs[] tests[] succeeds[] multiple[] graphs[] edges[] mutableconfigs[] maxorders[]; flush(stdout))
println("exhaustive")
@time for n in 1:8
    explore([1],n)
    stats()
end
println("randomized")
@time for t in 1:120
    n=rand(rng,1:7)
    w=rand(rng,1:div(7,n))
    z=rand(rng,1:4)
    mixed=[1]
    for j in 1:n
        append!(mixed,100 .+ collect(((j-1)*w+1):j*w))
        push!(mixed,rand(rng,1:z))
    end
    challenge(mixed,t%3==0 ? rand(rng,1:2,length(mixed)) : nothing,true)
end
for x in [[1,2,3,1,4,5,1,6,7,1],[1,2,1,3,1,4,1,5,1,6,1],[1,2,1,3,1,4,5,4,6,4,7,4],[1,2,1,3,1,4,5,4,6,4,7,4,8,4],[1,2,1,3,1,4,1,5,1,6,7,6,8,6,9,6,10,6]]
    challenge(x,nothing,true)
end
stats()

@show survivalgraphs[] constrained[] witnesses[] manyties[] maxattempts[] budgets[]

@show jointgraphs()
