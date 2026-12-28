const survivalgraphs=Ref(0)
const constrained=Ref(0)
const witnesses=Ref(0)
const manyties=Ref(0)
const maxattempts=Ref(0)
const budgets=Ref(0)
# Both readings of a link are audited. With fixed copies an order must carry the
# whole edge set onto itself. With shared copies the two lines at each linked
# pair of positions must be a pair of lines that some link joins in the source.
function preserving(p,orders,links)
    preserving(p,orders,links,:fixed)
    preserving(p,orders,links,:shared)
end
function preserving(p,orders,links,copies)
    survivalgraphs[]+=1
    source=Set(links)
    partners=Set{Tuple{Int,Int}}()
    for (i,j) in links
        push!(partners,(p.lines[i],p.lines[j]),(p.lines[j],p.lines[i]))
    end
    valid=Vector{Int}[]
    for o in orders
        kept=copies===:fixed ? Set(minmax(o[i],o[j]) for (i,j) in links)==source :
             all(((i,j),)->(p.lines[o[i]],p.lines[o[j]]) in partners,links)
        kept && push!(valid,o)
        @assert kept==linkskept(p,links,o;copies)
    end
    costs=Dict{Tuple{Int,Int},Int}()
    optimal=typemax(Int)
    tied=0
    for v in valid
        d=sum(v.!=eachindex(v))
        moved=false
        for i in p.returns
            v[i-1]==i-1 && continue
            moved=true
            pair=(i,v[i-1])
            costs[pair]=min(get(costs,pair,typemax(Int)),d)
        end
        if moved && d<=optimal
            if d<optimal
                tied=0
                optimal=d
            end
            tied+=1
        end
    end
    est=linkorders(p,(i=>j for (i,j) in vcat(reverse.(links),links));copies)
    @assert est.count==length(valid) (p,est,valid,links)
    @assert est.options==costs (p,est,costs,links)
    maxattempts[]=max(maxattempts[],est.attempts)
    constrained[]+=length(valid)<length(orders)
    if isempty(costs)
        @assert est.witness===nothing
    else
        @assert est.witness in valid && sum(est.witness.!=eachindex(est.witness))==optimal
        @assert any(i->est.witness[i-1]!=i-1,p.returns)
        witnesses[]+=1
        manyties[]+=tied>1
    end
    for ((i,j),cost) in costs
        chosen=linkorders(p,links;target=i=>j,copies)
        @assert chosen.witness in valid
        @assert chosen.witness[i-1]==j && sum(chosen.witness.!=eachindex(chosen.witness))==cost
        @assert chosen.options==costs && chosen.count==length(valid)
    end
    if est.attempts>1
        budgets[]+=1
        r=linkorders(p,links; budget=est.attempts,copies)
        @assert r.count==est.count && r.options==est.options && r.attempts==est.attempts
        err=try
            linkorders(p,links; budget=est.attempts-1,copies)
            nothing
        catch x
            x
        end
        @assert err isa ArgumentError && occursin("exceeded",err.msg)
    else
        # Groups that no link touches are counted in closed form, without placements.
        @assert est.attempts==0
    end
end

# Place four donors in six slots. Only positions 4 and 12 remain to fill
# with sources 8 and 10. Both possible permutations move all six lines.
# Test every simple undirected graph on those lines, including graphs with
# isolated vertices. Compute the surviving orders by transporting whole sets.
function jointgraphs()
    p=returnplan([1,2,1,3,1,4,1,5,1,6,1,7,1])
    requests=[3=>4,7=>12,9=>6,11=>2]
    orders=[collect(1:13),collect(1:13)]
    orders[1][2:2:12]=[4,8,12,6,2,10]
    orders[2][2:2:12]=[4,10,12,6,2,8]
    edges=[(i,j) for i in 2:2:12 for j in i+2:2:12]
    counts=zeros(Int,3)
    for mask in 0:(2^length(edges)-1)
        links=Set(e for (j,e) in enumerate(edges) if !iszero(mask & (1<<(j-1))))
        valid=filter(o->Set(minmax(o[i],o[j]) for (i,j) in links)==links,orders)
        result=linkassignment(p,links,requests)
        @assert isnothing(result)==isempty(valid)
        if !isnothing(result)
            @assert result.completions==result.minima==length(valid)
            @assert result.changed==6 && result.order in valid
        end
        counts[length(valid)+1]+=1
    end
    (;tested=sum(counts),impossible=counts[1],unique=counts[2],tied=counts[3])
end
