using Test, AlmostPoetics
@testset "Japanese morae and German syllables" begin
    jp = japanese(IOBuffer("今日 きょう\n空 そら\n空 から"))
    s = scanline(jp,"今日、きって")
    @test s.count==5
    @test getproperty.(s.units,:phones)==["きょ","う","き","っ","て"]
    @test scanline(jp,"キャット、コーヒー、ほん").count==9
    @test getproperty.(scanline(jp,"カーテン").units,:phones)==["か","ー","て","ん"]
    @test ismissing(scanline(jp,"明日").count)
    @test scanline(jp,"空").variants==Dict(1=>2)
    @test scanline(jp,"空";choices=Dict(1=>2)).count==2
    @test_throws ArgumentError scanline(jp,"ゃ")
    @test_throws ArgumentError scanline(jp,"ーあ")
    @test_throws ArgumentError japanese(IOBuffer("空 そら\n空 ソラ"))
    @test_throws ArgumentError japanese(IOBuffer("雨 あme"))
    @test_throws ArgumentError rhymekind(s,s)
    de = german(IOBuffer("Fenster fɛns1 tɐ0 | ɛnstɐ\nNacht naxt1 | axt\nWacht vaxt1 | axt\nStraße ʃtʁaː1 sə0 | aːsə\nTür tyːɐ̯1 | yːɐ̯"))
    @test readings(de,"Fenster")==["fɛns1 tɐ0"]
    @test scanline(de,"FENSTER, Straße! Tür").count==5
    @test getproperty.(scanline(de,"Fenster").units,:stress)==[1,0]
    @test rhymekind(scanline(de,"Nacht"),scanline(de,"Wacht"))==:perfect
    @test ismissing(scanline(de,"Straße, Wasser").count)
    @test alignnotes(scanline(de,"Fenster"),[1.0,0.0]).loss==0
    for line in ("","Abend","Abend aː bnt | a","Abend aː1 |","Abend aː3 | a","Abend aː1 | a | a")
        @test_throws ArgumentError german(IOBuffer(line))
    end
    cfg = Dict{String,Any}("title"=>"夜", "line_syllables"=>[2], "scheme"=>".",
       "rhyme"=>"none","semantic_jump"=>0.4,"emotional_coherence"=>0.5,
       "motif_recurrence"=>0.0,"abstraction"=>0.0,"arc"=>[[0.5]])
    header = "slot\tid\ttext\timage\tmood\ttheme\tabstraction\tmotif\treason\n"
    pool(d,line)=readpool(IOBuffer(header*"1\ta\t$line\t1\t0.1\t1\t0\t-\tplace"),d)
    r = review(cfg,pool(jp,"今日"))
    @test occursin("morae\tkana",r["analysis-1.tsv"])
    @test occursin("slot\tmora\tword",r["score-1.tsv"])
    @test endswith(r["score-1.tsv"],"\tう\n")
    @test !occursin("nothing",r["score-1.tsv"])
    stresscfg=merge(cfg,Dict("stress"=>["10"]))
    @test occursin("phones\tstress",review(stresscfg,pool(de,"Fenster"))["score-1.tsv"])
    @test_throws ArgumentError review(stresscfg,pool(jp,"今日"))
    @test_throws ArgumentError review(merge(cfg,Dict("tones"=>["21"])),pool(jp,"今日"))
    @test_throws ArgumentError review(merge(cfg,Dict("stress"=>["01"])),pool(de,"Fenster"))
    @test_throws ArgumentError review(merge(cfg,Dict("forbidden"=>["今日"])),pool(jp,"今日"))
end

@testset "End-to-start repetition" begin
    @test only(relaylinks(["A wet coat.","Wet coat, dry hands."])) ==
        (from=1,to=2,width=2,shared="wet coat")
    @test only(relaylinks(["我拾起影子","影子替我回家"];unit=:character)).shared=="影子"
    @test only(relaylinks(["水のなか","なかには月"];unit=:character)).width==2
    @test only(relaylinks(["An der Tür.","Tür aus Licht."])).shared=="tür"
    @test isempty(relaylinks(["ring","sing"]))
    @test isempty(relaylinks(["a b","b c"];minimum=2))
    @test_throws ArgumentError relaylinks(["..."])
    @test_throws ArgumentError relaylinks(["a"];unit=:mood)
    @test_throws ArgumentError relaylinks(["a"];minimum=0)
end
