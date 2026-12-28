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
