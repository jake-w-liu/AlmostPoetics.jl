using Test, AlmostPoetics
@testset "One chosen return" begin
    text = split("A B A C A D E A")
    p = returnplan(text)
    @test p.count==2
    @test p.returns==[3,5,8]
    @test predecessors(p,3)==predecessors(p,5)==[2,4]
    @test predecessors(p,8)==[7]
    edit = returnedit(p,3,4)
    @test edit.changed==2
    @test text[edit.order]==split("A C A B A D E A")
    @test_throws ArgumentError returnedit(p,8,2)
    @test returnplan(text;labels=[1,1,1,2,1,1,1,1]).count==1
end

@testset "Boundaries, labels and minimum movement" begin
    @test returnplan(["one"]).count == 1
    @test returnplan([1,1,1]).returns == [2,3]
    @test predecessors(returnplan([1,1,1]),3) == [2]
    @test returnplan([1,2,3,1]).count == 1
    x = [9,1,2,3,4,1,5,6,4,1,7,8,4,10]
    p = returnplan(x)
    @test p.count==6
    @test predecessors(p,9)==[4,8,12]
    @test returnedit(p,9,8).changed==0
    @test returnedit(p,9,4).changed==4
    @test predecessors(p,10)==[9]
    @test x[returnedit(p,9,4).order]==[9,1,5,6,4,1,2,3,4,1,7,8,4,10]
    labels = string.([9,0,1,2,0,0,2,1,0,0,1,2,0,9])
    @test returnplan(x;labels).count==2
    @test predecessors(returnplan(x;labels),9)==[8]
    # Two independent groups have two and three runs, respectively.
    y = [1,2,1,3,1,4,5,4,6,4,7,4]
    @test returnplan(y).count == 12
    z = Int[1]
    for a in 2:1001
        append!(z,[a,1])
    end
    @test returnplan(z).count==factorial(big(1000))
    for invalid in ([],[""],[0,1],[true,false],["x",1],[1,missing])
        @test_throws ArgumentError returnplan(invalid)
    end
    @test_throws ArgumentError returnplan(x;labels=[1,2])
    @test_throws ArgumentError returnplan([1,2];labels=[1,missing])
    for pos in (-1,0,1,2,length(x)+1)
        @test_throws ArgumentError predecessors(p,pos)
    end
    @test_throws ArgumentError returnedit(p,9,7)
end

@testset "Editorial contrast" begin
    p = returnplan([1,2,1,3,1,4,1,1])
    im = [[1,1],[1,0],[1,1],[0,1],[1,1],[-1,0],[1,1],[1,1]]
    c = returncontrast(p,3,im)
    @test c.source==6 && c.distance==2 && c.changed==2
    @test returncontrast(p,8,im)===nothing
    @test returncontrast(p,5,im).source==2
    @test_throws ArgumentError returncontrast(p,3,im[2:end])
    for bad in ([1],[NaN,1],[0,0],missing)
        vals = Any[im...]
        vals[1]=bad
        @test_throws ArgumentError returncontrast(p,3,vals)
    end
end

@testset "Check an edit against all possible sources" begin
    for x in ([1,2,1,3,1,1], [1,2,4,1,3,5,1,6,1], [1,1,1], [7,1,3,1,4,1,9])
        p = returnplan(x)
        for i in p.returns, j in [0:length(x)+1;typemax(Int)]
            if j in predecessors(p,i)
                edit = returnedit(p,i,j)
                @test edit.order[i-1]==j && edit.changed==count(x.!=x[edit.order])
            else
                @test_throws ArgumentError returnedit(p,i,j)
            end
        end
    end
    @test_throws ArgumentError returnedit(returnplan([1,2,1]),1,0)
end

@testset "Longest overlap agrees with exhaustive suffix comparison" begin
    words=[join(chars) for n in 1:5 for chars in Iterators.product(ntuple(_->('雨','傘'),n)...)]
    function agrees(a,b)
        actual=relaylinks([a,b];unit=:character)
        expected=maximum(k for k in 0:min(length(a),length(b)) if last(a,k)==first(b,k))
        isempty(actual) ? expected==0 : (only(actual).width==expected && only(actual).shared==first(b,expected))
    end
    @test all(agrees(a,b) for a in words for b in words)
    @test isempty(relaylinks(["a"^10_000*"b","a"^10_000];unit=:character))
    @test only(relaylinks(["a b a b a","a b a b b"];minimum=3)).width==3
    @test isempty(relaylinks(["a b a b a","a b a b b"];minimum=4))
end
