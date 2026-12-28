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

@testset "All orders with the same adjacent pairs" begin
    # A B A C C A and A C C A B A share both ends and all pair counts.
    @test pairorders([1,2,1,3,3,1])==2 && returnplan([1,2,1,3,3,1]).count==1
    @test pairorders(["a"])==1 && pairorders(["a","b"])==1 && pairorders(["a","a","a"])==1
    # Two passages between the same repeated lines: fixing these lines loses nothing.
    @test pairorders([1,2,9,3,9,4,9])==2==returnplan([1,2,9,3,9,4,9]).count
    # Every sequence of up to six lines over three different lines, against all
    # distinct arrangements of its lines.
    function arrangements(x)
        length(x)<=1 && return Set([copy(x)])
        out=Set{Vector{Int}}()
        for v in unique(x)
            i=findfirst(==(v),x)
            for rest in arrangements(vcat(x[1:i-1],x[i+1:end]))
                push!(out,vcat([v],rest))
            end
        end
        out
    end
    pairs(x)=sort!([(x[i-1],x[i]) for i in 2:length(x)])
    cases=0; larger=0
    for n in 1:6, code in 0:3^n-1
        x=[1+div(code,3^(k-1))%3 for k in 1:n]
        want=count(y->y[1]==x[1] && y[end]==x[end] && pairs(y)==pairs(x),arrangements(x))
        got=pairorders(x)
        cases+=1
        larger+=got>returnplan(x).count
        @test got==want>=returnplan(x).count
    end
    @test cases==1092 && larger>50
    # A passage that returns line by line adds no order, however long it is.
    @test pairorders(vcat(9001,1:300,9002,1:300,9003))==1
    @test pairorders(vcat(9001,1:40,9002,1:40,9003,9002,9004))==2
    @test pairorders(vcat(9001,1:30,9002,9003,1:30,9002,9004,1:30,9005))==2
    x=[1,2,3,1,2,4,1,2,5,3,1,2]
    @test pairorders(x)==6 && returnplan(x).count==1
    y=[1,2,3,1,2,4,1,2,3]
    @test pairorders(y)==count(z->z[1]==y[1] && z[end]==y[end] && pairs(z)==pairs(y),arrangements(y))
    @test_throws ArgumentError pairorders(Int[])
end

@testset "Exchanges that break adjacent pairs" begin
    # Two runs of three lines between copies of one refrain: 2 3 4 and 5 6 7.
    x=[1,9,2,3,4,9,5,6,7,9]
    p=returnplan(x)
    @test p.count==2
    full=exchange(p,3,7)
    @test full==[1,2,7,8,9,6,3,4,5,10] && full==returnedit(p,10,5).order
    @test pairchanges(p,full)==0 && pairchanges(p,collect(1:10))==0
    # First lines only: 9 5 3 4 9 and 9 2 6 7 9. The pairs 5 3 and 2 6 are new.
    head=exchange(p,4,8;offsets=[1])
    @test head==[1,2,7,4,5,6,3,8,9,10] && pairchanges(p,head)==2
    # Middle lines only: both neighbours of each moved line are new, four pairs.
    @test pairchanges(p,exchange(p,3,9;offsets=[2]))==4
    # First and last line: the middle line stays between two strangers.
    @test pairchanges(p,exchange(p,3,9;offsets=[1,3]))==4
    @test pairchanges(p,exchange(p,3,9;offsets=[2,3]))==2
    @test exchange(p,3,9;offsets=[3,1,2])==full
    # Every partial exchange keeps the repeated lines and the endpoints in place.
    for places in ([1],[2],[3],[1,2],[1,3],[2,3])
        o=exchange(p,3,7;offsets=places)
        @test o[[1,2,6,10]]==[1,2,6,10] && sum(o.!=1:10)==2 * length(places)
        cuts=count(k->(k in places)!=(k+1 in places),1:2)
        @test pairchanges(p,o)==2 * cuts
    end
    # Pairs are counted with multiplicity. The source 1 2 1 2 3 has the pair
    # 1 2 twice and the pairs 2 1 and 2 3 once.
    q=returnplan([1,2,1,2,3])
    @test pairchanges(q,[1,2,3,4,5])==0
    @test pairchanges(q,[1,4,3,2,5])==0
    @test pairchanges(q,[3,2,5,4,1])==1    # 1 2 3 2 1: only the pair 3 2 is new
    @test pairchanges(q,[2,1,4,3,5])==2    # 2 1 2 1 3: a second 2 1, and 1 3
    @test_throws ArgumentError exchange(p,3,4)
    @test_throws ArgumentError exchange(p,2,7)
    @test_throws ArgumentError exchange(p,3,7;offsets=[4])
    @test_throws ArgumentError exchange(p,3,7;offsets=[1,1])
    @test_throws ArgumentError exchange(p,3,7;offsets=Int[])
    @test_throws ArgumentError exchange(p,10,3)
    @test_throws ArgumentError exchange(returnplan([1,2,3,1,4,1]),2,5)
    @test_throws ArgumentError pairchanges(p,[1,2,3])
end

@testset "Windows that a whole exchange keeps" begin
    # How often each run of w neighbouring lines occurs, with what stands between them.
    function windows(lines,order,between,w)
        c=Dict{Any,Int}()
        for i in 1:length(lines)-w+1
            key=(lines[order[i:i+w-1]],isnothing(between) ? nothing : between[i:i+w-2])
            c[key]=get(c,key,0)+1
        end
        c
    end
    # Does keptwindow name exactly the widths, from 2 to the whole text, whose windows keep their counts?
    function agrees(plan,lines,a,b,between)
        w=keptwindow(plan,a,b;between)
        order,same=exchange(plan,a,b),collect(eachindex(lines))
        w==keptwindow(plan,b,a;between) &&
            all(k->(windows(lines,order,between,k)==windows(lines,same,between,k))==(k<=w),2:length(lines))
    end
    # X A p B Y X A q B Y: two lines agree on either side of p and q.
    x=[1,2,7,3,4,1,2,8,3,4]
    p=returnplan(x)
    @test keptwindow(p,3,8)==3 && agrees(p,x,3,8,nothing)
    # A B A C A D E A keeps pairs only: C A D becomes B A D.
    y=[1,2,1,3,1,4,5,1]
    q=returnplan(y)
    @test keptwindow(q,2,4)==2 && agrees(q,y,2,4,nothing)
    # A B p A B q A B: the shortest text whose exchange keeps the windows of three lines.
    short=[1,2,7,1,2,8,1,2]
    @test keptwindow(returnplan(short),3,6)==3 && agrees(returnplan(short),short,3,6,nothing)
    # A run needs the lines on both sides. One that follows the first line has a single line before it.
    @test keptwindow(returnplan([1,2,7,3,4,5,1,2,8,3,4]),3,9)==3
    @test keptwindow(returnplan([2,7,3,4,5,1,2,8,3,4]),2,8)==2
    @test keptwindow(returnplan([1,2,7,3,4,1,2,8,3]),3,8)==2
    # Three lines on either side give windows of four.
    deep=[1,2,3,7,4,5,6,1,2,3,8,4,5,6]
    @test keptwindow(returnplan(deep),4,11)==4 && agrees(returnplan(deep),deep,4,11,nothing)
    # What stands between two positions stays there. A break inside one run only changes even the pairs.
    two=returnplan([9,1,2,9,3,4,9])
    @test keptwindow(two,2,5)==2
    @test keptwindow(two,2,5;between=[0,0,0,0,0,0])==2
    @test keptwindow(two,2,5;between=[0,1,0,0,0,0])==1
    @test keptwindow(two,2,5;between=[0,1,0,0,1,0])==2
    @test keptwindow(two,2,5;between=[1,0,0,0,0,0])==1
    @test keptwindow(two,2,5;between=[1,0,0,1,0,0])==2
    @test keptwindow(two,2,5;between=[1,0,1,1,0,0])==1
    @test keptwindow(p,3,8;between=[0,0,0,0,1,0,0,0,0])==3
    @test keptwindow(p,3,8;between=[1,0,0,0,1,0,0,0,0])==2
    @test keptwindow(p,3,8;between=[1,0,0,0,1,1,0,0,0])==3
    @test keptwindow(p,3,8;between=[0,0,0,1,0,0,0,0,0])==2
    @test keptwindow(p,3,8;between=[0,0,0,1,0,0,0,0,1])==3
    @test keptwindow(p,3,8;between=["","","","","stanza","","","",""])==3
    @test_throws ArgumentError keptwindow(p,3,3)
    @test_throws ArgumentError keptwindow(p,1,8)
    @test_throws ArgumentError keptwindow(p,0,8)
    @test_throws ArgumentError keptwindow(p,3,8;between=[0,0,0])
    @test_throws ArgumentError keptwindow(p,3,8;between=[0,0,0,0,missing,0,0,0,0])
    @test_throws ArgumentError keptwindow(p,3,8;between=0)
    @test_throws ArgumentError keptwindow(returnplan([1,2,3,1,4,1]),2,5)    # runs of two lines and of one
    # Every pattern of equal lines through nine positions, with every pair of runs of one group.
    # Through seven positions also with every choice of breaks between the lines.
    function patterns(visit,n)
        t=ones(Int,n)
        function fill(i,most)
            i>n && return visit(t)
            for v in 1:most+1
                t[i]=v
                fill(i+1,max(most,v))
            end
        end
        fill(2,1)
    end
    pairs=wide=0
    for n in 3:9
        patterns(n) do t
            plan=returnplan(t)
            plan.count==1 && return
            for g in plan.groups, i in eachindex(g), j in i+1:length(g)
                a,b=first(g[i]),last(g[j])
                @test agrees(plan,t,a,b,nothing)
                pairs+=1
                wide+=keptwindow(plan,a,b)>=3
                n<=7 || continue
                for mask in 0:2^(n-1)-1
                    @test agrees(plan,t,a,b,[(mask>>k)&1 for k in 0:n-2])
                end
            end
        end
    end
    # Two lines must agree on either side. A B p A B q A B does it in eight lines, with A and B equal
    # or not. In nine lines a further line stands before it or after it (five patterns each), or three
    # lines separate the runs, as in B C p A B C q A B (five patterns).
    @test pairs==1005 && wide==17
    # Longer texts over few lines, so that long stretches repeat. A fixed sequence of numbers
    # stands in for a random generator.
    state=UInt64(184)
    function pick(k)
        state=state*0x5851f42d4c957f2d+0x14057b7ef767814f
        1+Int((state>>33)%UInt64(k))
    end
    cases=deeper=0
    for trial in 1:3000
        period=pick(4)+1
        n=5+pick(20)
        t=[1+(i-1)%period for i in 1:n]                   # a repeating ground of two to five lines
        pick(3)==1 && (t[pick(n)]=pick(period))           # sometimes disturbed in one place
        fresh=100
        for _ in 1:1+pick(4)                              # with runs of one to three lines that occur once
            i=1+pick(n-2)
            for k in i:min(n-1,i+pick(3)-1)
                t[k]=(fresh+=1)
            end
        end
        marks=pick(2)==1 ? nothing : [pick(4)==1 ? 1 : 0 for _ in 1:n-1]
        plan=returnplan(t)
        for g in plan.groups, i in eachindex(g), j in i+1:length(g)
            a,b=last(g[i]),first(g[j])
            @test agrees(plan,t,a,b,marks)
            cases+=1
            deeper+=keptwindow(plan,a,b;between=marks)>=3
        end
    end
    @test cases>500 && deeper>50
end
