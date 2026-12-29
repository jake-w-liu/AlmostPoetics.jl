using Test, AlmostPoetics

@testset "Joint requests and exact ties" begin
    p=returnplan([1,2,1,3,1,4,1,5,1])
    @test returnassignment(p,Pair[]).completions==24
    a=returnassignment(p,[3=>4,5=>6,3=>4])
    @test a.changed==3 && a.minima==1 && a.completions==2
    @test a.order[2:2:8]==[4,6,2,8]
    @test returnassignment(p,[3=>4,5=>2]).changed==2
    b=returnassignment(p,[3=>4,7=>8])
    @test (b.changed,b.minima,b.completions)==(4,2,2)
    @test isnothing(returnassignment(p,[3=>4,5=>4]))
    @test isnothing(returnassignment(p,[3=>2,3=>4]))
    @test_throws ArgumentError returnassignment(p,[2=>1])
    @test_throws ArgumentError returnassignment(p,[3=>0])
    @test_throws ArgumentError returnassignment(p,[3=>4,5=>4,10=>4])
    q=returnplan(vcat([[1,i] for i in 2:21]...,[1]))
    for k in (15,16,17,19)
        result=returnassignment(q,[2*i+1=>2*i+2 for i in 1:k])
        @test result.changed==k+1 && result.completions==factorial(20-k)
    end
end

@testset "Preserving linked sections" begin
    p=returnplan([1,2,3,4,1,5,3,6,1,7,3,8])
    edges=[2=>4,6=>8,10=>12]
    a=linkretention(p,edges)
    @test a.lost==2 && all(==(1//3),values(a.retention))
    b=linkorders(p,edges)
    @test b.count==2 && b.options==Dict((5,8)=>4,(7,2)=>4,(9,4)=>4)
    @test b.witness==[1,6,3,8,5,2,7,4,9,10,11,12]
    @test linkorders(p,[]).count==p.count==12
    @test_throws ArgumentError linkorders(p,edges;budget=1)
    @test_throws ArgumentError linkorders(p,edges;budget=true)
    @test_throws ArgumentError linkretention(p,[(2,2)])
    @test_throws ArgumentError linkretention(p,[(0,3)])
    @test linkorders(returnplan(["a"]),[]).count==1
    q=returnplan([1,2,3,1,4,5,1])
    @test linkretention(q,[(2,3),(5,6),(3,2)]).lost==0
    @test linkretention(q,[(2,3),(5,6)];independent=true).lost==1
    @test linkretention(q,[(2,5)]).lost==0
    @test linkretention(q,[(2,5)];independent=true).lost==1//2
end

@testset "Witness for a specific linked edit" begin
    x=[1,2,1,3,1,4,1,5,1,6,1,7]
    edges=[(2,4),(6,8),(10,12)]
    p=returnplan(x)
    allopts=linkorders(p,edges)
    @test allopts.count==8 && allopts.options[3,4]==2 && allopts.options[3,6]==4
    for ((i,j),cost) in allopts.options
        r=linkorders(p,edges;target=i=>j)
        @test r.count==allopts.count && r.options==allopts.options
        @test r.witness[i-1]==j && count(r.witness.!=eachindex(x))==cost
        @test Set(minmax(r.witness[a],r.witness[b]) for (a,b) in edges)==Set(edges)
    end
    @test linkorders(p,edges;target=3=>2).witness==collect(1:12)
    @test linkorders(p,edges;target=3=>10).witness===nothing
    @test_throws ArgumentError linkorders(p,edges;target=1=>2)
    @test_throws ArgumentError linkorders(p,edges;target=3=>13)
    @test_throws ArgumentError linkorders(p,edges;target=(3,6))
end

@testset "Simultaneous lead-ins with protected links" begin
    # The fixed end pins the third couplet. Either ordering of the first two
    # and either orientation inside each gives 2 * 2 * 2 orders.
    p=returnplan([1,2,1,3,1,4,1,5,1,6,1,7])
    edges=[(2,4),(6,8),(10,12)]
    @test linkassignment(p,edges,()).completions==8
    a=linkassignment(p,edges,(r for r in [3=>4,7=>8,3=>4]))
    @test (a.completions,a.minima,a.changed)==(1,1,4)
    @test a.order==[1,4,3,2,5,8,7,6,9,10,11,12]
    @test all(r->linkassignment(p,edges,[r])!==nothing,[3=>4,5=>6])
    @test linkassignment(p,edges,[3=>4,5=>6])===nothing
    @test linkassignment(p,edges,[3=>4,3=>2])===nothing
    @test linkassignment(p,edges,[3=>4,7=>4])===nothing
    @test linkassignment(p,edges,[3=>10])===nothing
    @test linkassignment(p,edges,[3=>2]).changed==0
    @test linkassignment(p,edges,[3=>6]).minima==2
    @test linkassignment(p,[],[3=>4,7=>8];budget=1)==returnassignment(p,[3=>4,7=>8])
    @test_throws ArgumentError linkassignment(p,edges,[3=>4];budget=1)
    @test_throws ArgumentError linkassignment(p,[],[];budget=0)
    @test_throws ArgumentError linkassignment(p,[(1,1)],[3=>4,3=>2])
    @test_throws ArgumentError linkassignment(p,edges,[3=>4,3=>2,1=>2])
    @test_throws ArgumentError linkassignment(p,edges,[3=>0])
    @test_throws ArgumentError linkassignment(p,edges,[(3,4)])
    @test_throws ArgumentError linkassignment(p,edges,nothing)
    q=returnplan([1,1,2,3,1,4,5,1])
    @test linkassignment(q,[(3,4),(6,7)],[2=>1,5=>7,8=>4]).changed==4
    @test linkassignment(q,[(3,4),(6,7)],[2=>7])===nothing
    @test linkassignment(q,[(3,4),(6,7)],[5=>6])===nothing
end

@testset "Links are tested on the text" begin
    # Positions 3, 5 and 7 hold one repeated line. The lines at 4 and 6 each
    # rhyme with the copy that follows. Exchanging them puts each beside the
    # same words again, so the text keeps both rhymes. Tying every copy to its
    # own position rejects the exchange.
    p=returnplan([1,2,9,3,9,4,9])
    links=[(4,5),(6,7)]
    swapped=[1,2,3,6,5,4,7]
    @test linkskept(p,links,collect(1:7)) && linkskept(p,links,swapped)
    @test !linkskept(p,links,swapped;copies=:fixed)
    a=linkorders(p,links)
    @test a.count==2 && a.options==Dict((5,6)=>2,(7,4)=>2) && a.witness==swapped
    b=linkorders(p,links;copies=:fixed)
    @test b.count==1 && isempty(b.options) && isnothing(b.witness)
    c=linkassignment(p,links,[5=>6])
    @test (c.order,c.changed,c.completions,c.minima)==(swapped,2,1,1)
    @test linkassignment(p,links,[5=>6];copies=:fixed)===nothing
    # A partner is not inherited the other way round. The line at 6 has no
    # recorded partner here, so it cannot take the place of the line at 4.
    @test !linkskept(p,[(4,5)],swapped) && linkorders(p,[(4,5)]).count==1
    # A link to a line that stays elsewhere pins the run.
    @test !linkskept(p,[(2,4)],swapped) && linkorders(p,[(2,4)]).count==1
    @test_throws ArgumentError linkskept(p,links,[1,2,3])
    @test_throws ArgumentError linkskept(p,links,[1,1,3,4,5,6,7])
    @test_throws ArgumentError linkskept(p,links,swapped;copies=:other)
    @test_throws ArgumentError linkorders(p,links;copies=:other)
    @test_throws ArgumentError linkassignment(p,links,[5=>6];copies=:other)
end

@testset "Independent parts of a linked search" begin
    # Two refrains, each with two single lines between its copies.
    x=[1,2,9,3,9,4,9,5,8,6,8,7,8]
    p=returnplan(x)
    own=[(4,5),(6,7),(10,11),(12,13)]
    a=linkorders(p,own)
    @test a.count==4 && a.options==Dict((5,6)=>2,(7,4)=>2,(11,12)=>2,(13,10)=>2)
    # A group of two unconstrained runs takes 2 + 2 placements. Two parts take 8,
    # where one search through all four slots would take 2 + 2 + 4 + 4.
    @test a.attempts==8
    # One link across the two groups ties them to their places.
    @test linkorders(p,vcat(own,[(4,10)])).count==1
    # Two parallel links let the groups move only together, at twice the cost.
    b=linkorders(p,vcat(own,[(4,10),(6,12)]))
    @test b.count==2 && b.options==Dict((5,6)=>4,(7,4)=>4,(11,12)=>4,(13,10)=>4)
    @test b.witness==[1,2,3,6,5,4,7,8,9,12,11,10,13]
    @test linkassignment(p,own,[5=>6,13=>10]).changed==4
    @test linkassignment(p,own,[5=>6]).completions==2
    @test linkassignment(p,vcat(own,[(4,10),(6,12)]),[5=>6]).order==b.witness
    @test linkassignment(p,vcat(own,[(4,10)]),[5=>6])===nothing
    # A group without links is counted in closed form beside a linked one.
    # Positions 8, 10, ..., 32 hold a second refrain with twelve single lines between its copies.
    y=vcat([1,2,9,3,9,4,9],reduce(vcat,[[8,i] for i in 20:31]),[8])
    q=returnplan(y)
    free=linkorders(q,[(4,5),(6,7)])
    @test free.count==2 * factorial(big(12)) && free.attempts==4
    @test free.options[10,11]==2 && free.options[5,6]==2 && length(free.options)==2+12*11
    r=linkassignment(q,[(4,5),(6,7)],[5=>6,10=>11])
    @test (r.changed,r.completions,r.minima)==(4,factorial(big(11)),1)
    @test r.order[[4,6,9,11]]==[6,4,11,9]
    @test linkorders(q,[(4,5),(6,7)];target=10=>13).witness[9]==13
    @test linkorders(q,[(4,5),(6,7)];target=10=>6).witness===nothing
    @test linkorders(q,[(4,5),(6,7)];target=10=>9).witness==collect(1:32)
    # Sixteen stanzas, each with two lines between three copies of its own refrain.
    # Every line rhymes with the copy after it, so all 2^16 texts keep the rhymes.
    # The stanzas are independent parts of four placements each.
    z=Int[1]
    for k in 1:16
        append!(z,[100+k,200+k,100+k,300+k,100+k])
    end
    push!(z,2)
    stanzas=returnplan(z)
    own=[(5*k-2+d,5*k-1+d) for k in 1:16 for d in (0,2)]
    all16=linkorders(stanzas,own)
    @test all16.count==big(2)^16 && all16.attempts==64 && length(all16.options)==32
    @test linkorders(stanzas,own;copies=:fixed).count==1
end

@testset "Linked search against direct enumeration" begin
    function arrangements(items)
        length(items)<=1 && return [copy(items)]
        out=Vector{eltype(items)}[]
        for i in eachindex(items), rest in arrangements(vcat(items[1:i-1],items[i+1:end]))
            push!(out,vcat([items[i]],rest))
        end
        out
    end
    # Every assignment of runs within their groups, tested as a finished text.
    function direct(x,links,requests;shared=true)
        p=returnplan(x)
        name=shared ? x : collect(eachindex(x))
        partners=Set{Tuple{Int,Int}}()
        for (i,j) in links
            push!(partners,(name[i],name[j]),(name[j],name[i]))
        end
        movable=[g for g in p.groups if length(g)>1]
        orders=[collect(eachindex(x))]
        for g in movable
            next=Vector{Int}[]
            for o in orders, donors in arrangements(collect(1:length(g)))
                q=copy(o)
                for (k,d) in enumerate(donors)
                    q[g[k]]=g[d]
                end
                push!(next,q)
            end
            orders=next
        end
        count=0; costs=Dict{Tuple{Int,Int},Int}(); met=Int[]
        for o in orders
            all(((i,j),)->(name[o[i]],name[o[j]]) in partners,links) || continue
            count+=1
            moved=sum(o.!=eachindex(x))
            for i in p.returns
                o[i-1]==i-1 || (costs[i,o[i-1]]=min(get(costs,(i,o[i-1]),moved),moved))
            end
            all(((i,s),)->o[i-1]==s,requests) && push!(met,moved)
        end
        (;count,costs,met)
    end
    seed=UInt32(184)
    next!()=(seed=seed*UInt32(1664525)+UInt32(1013904223); Int(seed>>16))   # small generator, no extra package
    cases=0; differing=0
    while cases<300
        n=6+next!()%9
        x=[1+next!()%(2+next!()%4)<=2 ? 1+next!()%2 : 10+k for k in 1:n]
        p=returnplan(x)
        1<p.count<=720 || continue
        links=Tuple{Int,Int}[]
        for _ in 1:(1+next!()%6)
            i,j=1+next!()%n,1+next!()%n
            i==j || push!(links,minmax(i,j))
        end
        unique!(links)
        isempty(links) && continue
        cases+=1
        for shared in (true,false)
            copies=shared ? :shared : :fixed
            want=direct(x,links,();shared)
            got=linkorders(p,links;copies)
            @test got.count==want.count
            @test got.options==want.costs
            @test isnothing(got.witness)==isempty(want.costs)
            isnothing(got.witness) || @test linkskept(p,links,got.witness;copies) &&
                                             sum(got.witness.!=eachindex(x))==minimum(values(want.costs))
            for ((i,j),cost) in want.costs
                w=linkorders(p,links;target=i=>j,copies).witness
                @test w[i-1]==j && sum(w.!=eachindex(x))==cost && linkskept(p,links,w;copies)
            end
            # Two requests at once, feasible or not.
            length(p.returns)>=2 || continue
            i,k=p.returns[1+next!()%length(p.returns)],p.returns[1+next!()%length(p.returns)]
            s,t=predecessors(p,i),predecessors(p,k)
            requests=[i=>s[1+next!()%length(s)],k=>t[1+next!()%length(t)]]
            joint=direct(x,links,requests;shared)
            result=linkassignment(p,links,requests;copies)
            if isempty(joint.met)
                @test isnothing(result)
            else
                @test result.changed==minimum(joint.met) && result.completions==length(joint.met)
                @test result.minima==Base.count(==(minimum(joint.met)),joint.met)
                @test linkskept(p,links,result.order;copies) && all(((a,b),)->result.order[a-1]==b,requests)
                @test sum(result.order.!=eachindex(x))==result.changed
            end
        end
        differing+=direct(x,links,()).count!=direct(x,links,();shared=false).count
    end
    @test differing>10    # the two rules are told apart by these cases
end

@testset "A return whose predecessor is fixed" begin
    # The first two lines coincide. An independent exchange is still
    # available further on, but cannot change the lead-in to return 2.
    p=returnplan([1,1,2,1,3,1])
    kept=linkorders(p,[];target=2=>1)
    @test kept.count==2 && kept.witness==collect(1:6)
    @test linkorders(p,[];target=2=>3).witness===nothing
end

@testset "Open ends, fixed donors and streaming requests" begin
    p=returnplan([1,1,2,3,1,4,5,1,6,7,1,8,9,1])
    # Four two-line passages on the same refrain. Two disjoint paths
    # force all four passages to move and admit two minimum completions.
    requests=[2=>1,5=>7,11=>13,5=>7]
    result=returnassignment(p,(r for r in requests))
    @test result.order==[1,2,6,7,5,3,4,8,12,13,11,9,10,14]
    @test (result.changed,result.completions,result.minima)==(8,2,2)
    @test returnassignment(p,reverse(requests))==result
    # The cycle closes one terminal before its start in the source.
    reversepath=returnassignment(p,[11=>7,8=>4])
    @test reversepath.order==[1,2,9,10,5,3,4,8,6,7,11,12,13,14]
    @test (reversepath.changed,reversepath.completions,reversepath.minima)==(6,2,1)
    @test isnothing(returnassignment(p,[5=>4,8=>4]))
    @test isnothing(returnassignment(p,[8=>4,5=>4]))
    @test isnothing(returnassignment(p,[2=>7,8=>4]))
    @test_throws ArgumentError returnassignment(p,(r for r in [5=>4,8=>4,11=>15]))
    @test_throws ArgumentError returnassignment(p,Any[2=>7,5=>4,(8,4)])
    f=returnplan([1,2,1,1])
    @test returnassignment(f,[3=>2,4=>3])==returnassignment(f,Pair[])
    @test isnothing(returnassignment(f,[3=>3]))
    # Paths in two distinct groups must close within their own groups.
    s=returnplan([1,2,1,3,1,4,1,5,1,6,1,7,1,8,1,9,1];labels=collect(1:17) .> 9)
    t=returnassignment(s,[3=>4,7=>8,11=>12,15=>16])
    @test (t.changed,t.completions,t.minima)==(8,4,4)
    @test t.order[2:2:end]==[4,2,8,6,12,10,16,14]
end
