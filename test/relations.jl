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
