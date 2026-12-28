@testset "Melody first" begin
    d = lexicon(IOBuffer("a AH0\nnew N UW1\nwind W IH1 N D\nhigh HH AY1\nwater W AO1 T ER0\nin IH0 N\nsky S K AY1\n"))
    # A pickup, a held vowel, a rest, then a shorter line and a reprise.
    header = "phrase\tslot\tbeat\tduration\tmidi\tsyllable\tstress\n"
    raw = header * join([
        "1\t1\t-0.5\t0.5\t61\t1\t0",
        "1\t1\t0\t1\t64\t2\t?",
        "1\t1\t1\t1\t63\t2\t-",
        "2\t2\t2.5\t0.5\t64\t1\t?",
        "2\t2\t3\t0.5\t66\t2\t0",
        "2\t2\t3.5\t1.5\t68\t3\t1",
        "3\t1\t5.5\t0.5\t61\t1\t?",
        "3\t1\t6\t2\t64\t2\t1"],'\n') * "\n"
    score(s=raw) = readmelody(IOBuffer(s))
    m = score()
    @test m.stress == ["01","?01"]
    @test m.slots == [1,2,1]
    @test score(replace(raw,"\n"=>"\r\n")).notes == m.notes
    @test score(header*"1\t1\t0.1\t0.2\t0\t1\t1\n1\t1\t0.3\t1\t127\t1\t-").stress==["1"]
    for bad in ("",header,raw*"\n", replace(raw,"beat"=>"bar"),raw*"1\t2",
                replace(raw,"3\t1\t6"=>"4\t1\t6"),replace(raw,"2\t2\t2.5"=>"2\t3\t2.5"),
                replace(raw,"2\t2\t3.5"=>"2\t1\t3.5"),replace(raw,"-0.5"=>"NaN"),
                replace(raw,"-0.5"=>"Inf"),replace(raw,"-0.5"=>"error"),
                replace(raw,"0.5\t61"=>"0\t61"),replace(raw,"61"=>"128"),
                replace(raw,"0.5\t61"=>"Inf\t61"),replace(raw,"61"=>"-1"),
                replace(raw,"64\t2\t?"=>"64\t4\t?"),replace(raw,"64\t2\t?"=>"64\t1\t1"),
                replace(raw,"61\t1\t0"=>"61\t1\t-"),replace(raw,"63\t2\t-"=>"63\t1\t-"),
                replace(raw,"\t1\t1\t63"=>"\t1.1\t0.9\t63"),
                replace(raw,"2.5"=>"1.5"),replace(raw,"64\t2\t1"=>"64\t2\t2"),
                replace(raw,"61\t1\t?"=>"61\t1\t1"),raw*"3\t1\t8\t1\t60\t3\t0")
        @test_throws ArgumentError score(bad)
    end
    rawcfg = Dict{String,Any}("title"=>"Wind","semantic_jump"=>0.4,
        "emotional_coherence"=>0.5,"motif_recurrence"=>0.3,"abstraction"=>0.3,
        "scheme"=>"..","rhyme"=>"none","arc"=>[[0.5]])
    bycount = merge(rawcfg,Dict("line_syllables"=>[2,3]))
    @test_throws ArgumentError readbrief(rawcfg)
    @test readbrief(bycount).counts == [2,3]
    @test readbrief(rawcfg;melody=m).counts == [2,3]
    @test readbrief(merge(bycount,Dict("stress"=>["?1","1??"]));melody=m).stress == ["01","101"]
    @test_throws ArgumentError readbrief(merge(bycount,Dict("stress"=>["00",""]));melody=m)
    @test_throws ArgumentError readbrief(merge(bycount,Dict("syllables"=>[1,2])))
    @test_throws ArgumentError readbrief(merge(bycount,Dict("stress"=>["111",""])))
    @test_throws ArgumentError readbrief(merge(rawcfg,Dict("scheme"=>"."));melody=m)
    @test_throws ArgumentError readbrief(merge(rawcfg,Dict("line_syllables"=>[2,4]));melody=m)
    for bad in (Int[],[0,3],[2,-1],[2],[2,3,4],Any[true,3],[2.,3.],["2","3"],nothing,missing)
        @test_throws ArgumentError readbrief(merge(rawcfg,Dict("line_syllables"=>bad)))
    end
    rows = ["1\ta\ta wind","1\tb\tnew wind","1\tc\ta new wind",
            "2\td\twater high","2\te\thigh sky","2\tf\thigh new sky"]
    pool = readpool(IOBuffer(AlmostPoetics.header*"\n"*join([r*"\t1,0\t0.5\t1\t0\t-\tchange" for r in rows],"\n")),d)
    b = readbrief(rawcfg;melody=m)
    @test length(compose(readbrief(bycount),pool;beam=nothing,top=9)) == 4
    best = only(compose(b,pool))
    @test [c.id for c in best.lines] == ["a","d"]
    @test statistics(b,best).loss ≈ best.loss
    @test_throws ArgumentError compose(b,pool[2:end])
    grammar = Dict("words"=>Dict("wind"=>["wind","new wind","sky"],"top"=>["high","a"]),
            "rule"=>[Dict("slot"=>1,"label"=>"noun","template"=>"a {wind}"),
                     Dict("slot"=>2,"label"=>"level","template"=>"water {top}")])
    @test [v.scan.text for v in variations(b,d,grammar)] == ["a wind","a sky","water high"]
    @test length(variations(readbrief(bycount),d,grammar)) == 4
    @test_throws ArgumentError variations(readbrief(merge(rawcfg,Dict("line_syllables"=>[1,3]))),d,grammar)
    suite=review(rawcfg,pool;melody=m)
    @test !haskey(suite,"score.tsv")
    @test suite["draft-1.txt"]=="a wind\nwater high\na wind\n"
    scans=scanline.(Ref(d),readlyrics(IOBuffer(suite["draft-1.txt"])))
    @test sprint(scorecard,b,scans[1:2]) == suite["score-1.tsv"]
    @test review(rawcfg,pool,scans;melody=m)["score.tsv"] == suite["score-1.tsv"]
    @test_throws ArgumentError scorecard(IOBuffer(),b,[scans[1:2];scanline(d,"a sky")])
    @test_throws ArgumentError scorecard(IOBuffer(),b,[scanline(d,"a high wind"),scans[2]])
    @test_throws ArgumentError scorecard(IOBuffer(),b,[scanline(d,"high wind"),scans[2]])
    @test_throws ArgumentError scorecard(IOBuffer(),b,scans[1:1])
    @test_throws ArgumentError scorecard(IOBuffer(),b,[scans[1],scanline(d,"unknown")])
    table = [split(row,'\t') for row in readlines(IOBuffer(suite["score-1.tsv"]))[2:end]]
    @test [parse.(Float64,r[1:6]) for r in table] == [parse.(Float64,split(x,'\t')[1:6]) for x in readlines(IOBuffer(raw))[2:end]]
    @test [r[7] for r in table] == ["1","1","0","1","1","1","1","1"]
    @test [r[8] for r in table] == ["a","wind","wind","water","water","high","a","wind"]
    @test length(readlines(IOBuffer(sprint(io -> experiment(io,rawcfg,pool;melody=m)))))==7
    long = readbrief(merge(rawcfg,Dict("scheme"=>".","line_syllables"=>[16])))
    @test length(readlines(IOBuffer(sprint(scorecard,long,[scanline(d,join(fill("new",16)," "))]))))==17

    @testset "Range manuscripts and two-bar output" begin
        ranged = merge(rawcfg,Dict("syllables"=>[2,3]))
        # Legacy manuscripts may include refrains without an explicit melody.
        @test sprint(scorecard,readbrief(ranged),scans) == sprint(scorecard,scans)
        shaped = merge(ranged,Dict("stress"=>["01","?01"]))
        @test review(shaped,pool,scans[1:2])["score.tsv"] == sprint(scorecard,scans[1:2])
        @test_throws ArgumentError review(shaped,pool,[scanline(d,"new wind"),scans[2]])
        @test_throws ArgumentError scorecard(IOBuffer(),readbrief(shaped),scans[1:1])
        banned = merge(ranged,Dict("forbidden"=>["high sky"]))
        @test_throws ArgumentError review(banned,pool,[scans[1],scanline(d,"HIGH, sky!")])
    end

    @testset "Grammar validation" begin
        invalid = deepcopy(grammar)
        invalid["words"]["unused\n"] = ["new"]
        @test_throws ArgumentError variations(b,d,invalid)
        anchored = deepcopy(grammar)
        rhymed = readbrief(merge(rawcfg,Dict("rhyme"=>"perfect","scheme"=>"AA"));melody=m)
        anchored["rule"][1]["anchor"] = 3
        @test_throws ArgumentError variations(rhymed,d,anchored)
        anchored["rule"][1]["anchor"] = "high"
        @test first(variations(rhymed,d,anchored)).scan.text == "a sky"
    end

    @testset "Streaming audits and cross-song reuse" begin
        songs = Dict("one"=>["New wind","unknown"],"two"=>["new WIND!","a sky"])
        streams = Dict(name=>eachline(IOBuffer(join(lines,'\n'))) for (name,lines) in songs)
        reference = IOBuffer()
        result = albumcheck(reference,songs,d;meter=3:4)
        @test length(result)==5
        @test startswith(last(result),"line reused across songs: new wind ")
        streamed = IOBuffer()
        @test albumcheck(streamed,streams,d;meter=3:4)==result
        @test take!(streamed)==take!(reference)
        @test isempty(albumcheck(devnull,Dict("a"=>["a sky","A sky!"]),d;meter=2:2))
        @test repeats(Dict(1=>["a sky"],2=>["A sky!"])) == Dict("a sky"=>[(1,1),(2,1)])
        fields = split("one\ttwo",'\t')
        @test albumcheck(devnull,Dict(k=>songs[k] for k in fields),d;meter=3:4)==result
        @test_throws ArgumentError albumcheck(devnull,Dict("empty"=>eachline(IOBuffer())),d)
        out = IOBuffer()
        @test audit(out,["new\twind\r\na sky"],d)==0
        rows = readlines(seekstart(out))
        @test length(rows)==2 && length(split(last(rows),'\t'))==6 && !occursin('\r',last(rows))
        @test isopen(out)
    end
end
