const survivalgraphs=Ref(0)
const constrained=Ref(0)
const witnesses=Ref(0)
const manyties=Ref(0)
const maxattempts=Ref(0)
const budgets=Ref(0)
function preserving(p,orders,links)
    survivalgraphs[]+=1
    # Compare full transported edge sets for each independently generated legal order.
    source=Set(links)
    valid=Vector{Int}[]
    for o in orders
        if Set(minmax(o[i],o[j]) for (i,j) in links)==source
            push!(valid,o)
        end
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
    est=linkorders(p,(i=>j for (i,j) in vcat(reverse.(links),links)))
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
        chosen=linkorders(p,links;target=i=>j)
        @assert chosen.witness in valid
        @assert chosen.witness[i-1]==j && sum(chosen.witness.!=eachindex(chosen.witness))==cost
        @assert chosen.options==costs && chosen.count==length(valid)
    end
    if est.attempts>1
        budgets[]+=1
        r=linkorders(p,links; budget=est.attempts)
        @assert r.count==est.count && r.options==est.options && r.attempts==est.attempts
        err=try
            linkorders(p,links; budget=est.attempts-1)
            nothing
        catch x
            x
        end
        @assert err isa ArgumentError && occursin("exceeded",err.msg)
    else
        @assert est.attempts==0 && length(orders)==1
    end
end
