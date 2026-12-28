using Test, AlmostPoetics
include(joinpath(@__DIR__, "..", "examples", "mandarin.jl"))

@testset "Modern Mandarin" begin
    d = mandarin()
    en = lexicon(IOBuffer("rain R EY1 N\nlit L IH1 T"))
    @testset "Offline readings" begin
        # Exercise every key, including characters beyond the BMP. A scanner
        # dropping part of a mixed line must not yield a valid shorter line.
        @test all(k->tokenize(k)==[k],keys(d))
        @test all(v->!isempty(v) && allunique(only(r.units).phones for r in v) && all(r->
            !isempty(only(r.rime)) && only(r.units).tone in 1:5 &&
            isnothing(only(r.units).stress), v), values(d))
        @test tokenize("Aren’t you,小鳥？2026") == ["aren't","you","小","鳥","2026"]
        @test readings(d,"rain") == []
        @test readings(en,"Rain") == ["R EY1 N"]
        @test readings(d,"重") == ["zhong4","chong2"]
        @test readings(d,"樂") == readings(d,"乐")
        @test ismissing(scanline(d,"重來").count)
        @test scanline(d,"重來").variants == Dict(1=>2)
        s = scanline(d,"重，重。"; choices=Dict(1=>"chong2",2=>"zhong4"))
        @test getproperty.(s.units,:tone) == [2,4]
        @test getproperty.(s.units,:token) == [1,2]
        @test scanline(d,"重重"; choices=Dict(1=>2,2=>1)).units == s.units
        @test scanline(d,"我替你关灯").count == 5
        @test scanline(d,"我替你關燈").count == 5
        empty!(scanline(d,"我替你關燈").rime)
        @test scanline(d,"燈").rime == ["eng"]
        @test scanline(d,"我把雨摺好，放進口袋。"; choices=Dict(
            2=>"ba3", 3=>"yu3", 5=>"hao3", 8=>"kou3", 9=>"dai5")).count == 9
        bad = scanline(d,"我2重rain。")
        @test bad.unknown == ["2","rain"]
        @test bad.variants == Dict(3=>2)
        @test ismissing(bad.count) && isempty(bad.rime) && isempty(bad.units)
        for x in (Dict(0=>1), Dict(2=>1), Dict(1=>0), Dict(1=>3), Dict(1=>true),
                  Dict(1=>"chong4"), Dict(1=>"chong"), Dict(1=>""))
            @test_throws ArgumentError scanline(d,"重";choices=x)
        end
        @test_throws ArgumentError scanline(d,"，。")
        @test_throws ArgumentError prefer!(d,"重","chang2")
        for bad in (["zz1"], ["ma0"], ["ma6"], ["ma3","ma3"], String[], "ma3")
            @test_throws ArgumentError mandarin(overlay=Dict("嗎"=>bad))
        end
        @test_throws ArgumentError mandarin(overlay=Dict("你好"=>["ni3"]))
        # A Kangxi radical has Han script but is a symbol the tokenizer drops.
        @test_throws ArgumentError mandarin(overlay=Dict("⼀"=>["yi1"]))
        alt = mandarin(overlay=Dict("綠"=>["lü4","lu4"]))
        @test readings(alt,"綠")==["lü4","lu4"]
        prefer!(alt,"重","chong2")
        @test scanline(alt,"重来").count==2
        @test ismissing(scanline(d,"重来").count)
        @test_throws ArgumentError alignnotes(s,[0.2,0.8])
        @test_throws ArgumentError scorecard(IOBuffer(),[s])
        io = IOBuffer()
        @test audit(io,["我替你關燈","重來"],d)==1
        result = String(take!(io))
        @test occursin("syllables\ttone",result) && occursin("重@1",result)
        @test occursin("34311",result) && !occursin("stress",result)
    end

    @testset "Finals, repeated words and imagery" begin
        for (a,b,kind) in [("魚","旅",:perfect),("魚","書",:none),("詩","時",:perfect),
                          ("詩","四",:none),("詩","米",:none),("米","米",:repeat),
                          ("回","圍",:perfect),("雪","綠",:none),("樂","雪",:perfect)]
            sc = a=="樂" ? scanline(d,a;choices=Dict(1=>"yue4")) : scanline(d,a)
            @test rhymekind(sc,scanline(d,b)) == kind
        end
        @test rhymekind(scanline(d,"行"; choices=Dict(1=>"hang2")),
                        scanline(d,"行"; choices=Dict(1=>"xing2"))) == :none
        @test_throws ArgumentError rhymekind(scanline(d,"魚"),scanline(en,"rain"))
        @test_throws ArgumentError rhymekind(scanline(d,"行"),scanline(d,"行"))
        lines = ["我替你關燈","門後那條鉛筆線","我替你關燈"]
        links = "from_song\tfrom_line\tfrom_image\tto_song\tto_line\tto_image\tconnection\n" *
                "a\t1\t關燈\ta\t3\t關燈\t位置改變"
        @test only(imagetrace(Dict("a"=>lines),IOBuffer(links))).kind == :return
        @test only(values(repeats(Dict("a"=>lines)))) == [("a",1),("a",3)]
    end

    @testset "Tone filtering, search and underlay" begin
        cfg = Dict{String,Any}("title"=>"夜", "syllables"=>[1,3], "scheme"=>"AA",
            "rhyme"=>"perfect", "semantic_jump"=>0.5, "emotional_coherence"=>0.5,
            "motif_recurrence"=>0.0, "abstraction"=>0.0, "arc"=>[[0.5]],
            "tones"=>["?2", "3"])
        melodytext = """
        phrase\tslot\tbeat\tduration\tmidi\tsyllable\tstress
        1\t1\t0\t1\t60\t1\t?
        1\t1\t1\t1\t62\t2\t?
        1\t1\t2\t1\t64\t2\t-
        2\t2\t4\t1\t65\t1\t?
        3\t1\t6\t1\t60\t1\t?
        3\t1\t7\t1\t62\t2\t?
        """
        melody = readmelody(IOBuffer(melodytext))
        b = readbrief(cfg;melody)
        pooltext = """
        slot\tid\ttext\timage\tmood\ttheme\tabstraction\tmotif\treason
        1\tfish\t水魚\t1,0\t0.4\t1\t0\t-\t水
        1\tcold\t水冷\t1,0\t0.4\t1\t0\t-\t水
        2\train\t雨\t0,1\t0.6\t1\t0\t-\t天
        2\tbook\t書\t0,1\t0.6\t1\t0\t-\t紙
        """
        @test_throws ArgumentError readpool(IOBuffer(pooltext),d)
        pool = readpool(IOBuffer(pooltext),d;choices=Dict("rain"=>Dict(1=>"yu3")))
        best = only(compose(b,pool;beam=nothing))
        scans = [c.scan for c in best.lines]
        perf = readingprofile(b,best)
        @test perf.jumps == [1,1]
        @test perf.mood_changes ≈ [0.2,0.2]
        @test perf.mean_mood_change ≈ 0.2
        @test getproperty.(best.lines,:id)==["fish","rain"]
        @test_throws ArgumentError compose(readbrief(merge(cfg,Dict("forbidden"=>["魚"]))),pool)
        out = review(cfg,pool;melody)
        @test out["draft-1.txt"]=="水魚\n雨\n水魚\n"
        @test occursin("syllables\ttone\t",out["analysis-1.tsv"])
        @test occursin("\tpinyin\ttone\n",out["score-1.tsv"])
        @test sprint(scorecard,b,scans[melody.slots])==out["score-1.tsv"]
        rows = split.(readlines(IOBuffer(out["score-1.tsv"]))[2:end],'\t')
        @test getindex.(rows,7)==["1","1","0","1","1","1"]
        @test getindex.(rows,11)==["shui3","yu2","yu2","yu3","shui3","yu2"]
        @test getindex.(rows,12)==["3","2","2","3","3","2"]
        @test occursin("pinyin\ttone",sprint(scorecard,readbrief(cfg),scans))
        @test_throws ArgumentError scorecard(IOBuffer(),readbrief(cfg),reverse(scans))
        @test_throws ArgumentError scorecard(IOBuffer(),b,[scans;scanline(d,"水冷")])
        @test_throws ArgumentError scorecard(IOBuffer(),b,[scans[1],scanline(en,"rain")])
        @test_throws ArgumentError scorecard(IOBuffer(),readbrief(cfg),[scanline(en,"rain")])
        grammar = Dict("words"=>Dict("end"=>["魚","冷"]),
            "rule"=>[Dict("slot"=>1,"label"=>"water","template"=>"水{end}")])
        @test only(variations(b,d,grammar)).scan.text == "水魚"
        @test_throws ArgumentError variations(b,en,grammar)
        for ts in (["??"],["?2","0"],["12","6"], ["","??"],[12,3],["?2","3456"])
            @test_throws ArgumentError readbrief(merge(cfg,Dict("tones"=>ts));melody)
        end
        accented = readmelody(IOBuffer(replace(melodytext,"?"=>"1")))
        @test_throws ArgumentError readbrief(cfg;melody=accented)
        plain = filter(p->first(p)!="tones",cfg)
        @test_throws ArgumentError compose(readbrief(plain;melody=accented),pool)
        @test_throws ArgumentError compose(readbrief(merge(plain,Dict("rhyme"=>"slant"))),pool)
        englishpool = readpool(IOBuffer(replace(pooltext, "fish"=>"other",
            "水魚"=>"rain lit","水冷"=>"lit lit","雨"=>"rain","書"=>"lit")),en)
        @test_throws ArgumentError compose(readbrief(plain),[pool;englishpool[1]])
        @test_throws ArgumentError compose(readbrief(cfg),englishpool)
        @test_throws ArgumentError review(plain,pool,[scanline(en,"rain"),scanline(en,"lit")])
    end

    @testset "A return changes the adjacent images" begin
        b, paths = drafts()
        @test length(paths)==2
        for p in paths
            @test readingprofile(b,p).jump_error ≈ statistics(b,p).jump_error
            forward = readingprofile(b,p;order=[1,2,3,1])
            back = readingprofile(b,p;order=[1,3,2,1])
            @test forward.jumps ≈ reverse(back.jumps)
            @test forward.mean_mood_change == 0
            @test readingprofile(b,p;order=[1]).jump_error == 0
            for invalid in (Int[],[true],[1,4],[1,0])
                @test_throws ArgumentError readingprofile(b,p;order=invalid)
            end
            for target in 0.0:0.05:1.0
                @test sum(abs.(forward.jumps .- target)) ≈ sum(abs.(back.jumps .- target))
            end
        end
        a,z = paths
        @test statistics(b,a).jump_error < statistics(b,z).jump_error
        @test readingprofile(b,a;order=[1,2,3,1]).jump_error >
              readingprofile(b,z;order=[1,2,3,1]).jump_error
        @test occursin("門後那條鉛筆線",sprint(showdrafts))
    end
end
