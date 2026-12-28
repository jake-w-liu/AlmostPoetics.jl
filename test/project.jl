using Test, AlmostPoetics, TOML

@testset "Project files and repeatable results" begin
    example=joinpath(@__DIR__,"..","examples","workshop","project.toml")
    mktempdir() do dir
        output=joinpath(dir,"result")
        files=runproject(example;output=output*"/")
        @test TOML.parse(files["run.toml"])["orders"]=="6"
        @test collect(eachline(IOBuffer(files["edit.txt"])))[2:2:6]==["紙傘","雨水","門口"]
        @test occursin("3\t2\t1\t3\t2\n",files["returns.tsv"])
        @test verifyproject(example,output)
        @test verifyproject(example,output*"/.")
        if Sys.isunix()
            target=joinpath(dir,"link")
            symlink(output,target)
            for suffix in ("","/","/.")
                @test_throws ArgumentError verifyproject(example,target*suffix)
                @test_throws ArgumentError runproject(example;output=target*suffix)
            end
            rm(target)
        end
        @test files==runproject(example)
        @test_throws ArgumentError runproject(example;output)
        @test verifyproject(example,output)
        write(joinpath(output,"unexpected.tmp"),"stale")
        @test_throws ArgumentError verifyproject(example,output)
        rm(joinpath(output,"unexpected.tmp"))
        write(joinpath(output,"edit.txt"),"changed")
        @test_throws ArgumentError verifyproject(example,output)
        @test read(joinpath(output,"edit.txt"),String)=="changed"
        @test_throws ArgumentError runproject(example;output=joinpath(dir,"absent","nested"))
        @test readdir(dir)==["result"]
        # Fail a write after successful staging. Partial output must be removed.
        @test_throws Exception AlmostPoetics.saveproject(["a"=>"ok","absent/x"=>"bad"],joinpath(dir,"partial"))
        @test readdir(dir)==["result"]
    end
end

@testset "Project configuration, multilingual reports and errors" begin
    mktempdir() do dir
        config=joinpath(dir,"test.toml")
        put(name,text)=write(joinpath(dir,name),text)
        put("lines","[Verse]\r\n# Title\r\nかぜ\r\nおと\r\nかぜ\r\nうみ\r\nかぜ\r\n")
        base="format=1\nlanguage=\"japanese\"\nmanuscript=\"lines\"\n"
        write(config,"\ufeff"*base*"labels=\"count\"")
        files=runproject(config)
        @test TOML.parse(files["run.toml"])["orders"]=="2"
        @test occursin("morae\tkana",files["scan.tsv"])
        write(config,base*"labels=\"pattern\"")
        @test TOML.parse(runproject(config)["run.toml"])["orders"]=="1"
        for bad in ("surprise=true","labels=\"other\"","top=3","dictionary=1",
                    "edit=[3,8]","edit=[true,true]","readings.0.1=1",
                    "readings.6.1=1","readings.1.2=1","readings.1.01=1",
                    "readings.1.1=4","overlay=\"x\"","preferred=1")
            write(config,base*bad)
            @test_throws ArgumentError runproject(config;output=joinpath(dir,"bad"))
            @test !ispath(joinpath(dir,"bad"))
        end
        for bad in ("format=2","language=\"german\"","format=1\nlanguage=\"unknown\"",
                    "format=1\nlanguage=\"english\"\nmanuscript=\"lines\"")
            write(config,bad)
            @test_throws ArgumentError runproject(config)
        end
        write(config,base)
        for invalid in ("# Title\n[Chorus]\n","か\tぜ","a\0b",UInt8[0xff])
            put("lines",invalid)
            @test_throws ArgumentError runproject(config)
        end
        put("lines","今日\n明日\n")
        err=try runproject(config); nothing catch exc; exc end
        @test err isa ArgumentError
        @test occursin("今日",err.msg) && occursin("明日",err.msg)
        put("dict","今日 きょう\n明日 あした\n")
        write(config,base*"dictionary=\"dict\"")
        @test occursin("今日\t2",runproject(config)["scan.tsv"])
        put("dict","Regen ʁeː1 ɡn̩0 | eːɡn̩\n")
        put("lines","Regen\n")
        write(config,replace(base,"japanese"=>"german")*"dictionary=\"dict\"")
        @test occursin("Regen\t2\t1 0",runproject(config)["scan.tsv"])
        put("lines","行\n行\n")
        write(config,replace(base,"japanese"=>"mandarin")*"readings.1.1=\"xing2\"\nreadings.2.1=\"hang2\"")
        table=runproject(config)["scan.tsv"]
        @test occursin("xing2",table) && occursin("hang2",table)
    end
end

@testset "Score and ranked drafts from the same project" begin
    mktempdir() do dir
        put(name,text)=write(joinpath(dir,name),text)
        config=joinpath(dir,"test.toml")
        put("dict","rain R EY1 N\nrain(2) R EY0 N\n")
        put("lyrics","Rain\nRain\n")
        put("song","phrase\tslot\tbeat\tduration\tmidi\tsyllable\tstress\n1\t1\t0\t1\t60\t1\t1\n2\t1\t2\t1\t62\t1\t1\n")
        put("brief","title='rain'\nscheme='.'\nrhyme='none'\nsemantic_jump=0.5\nemotional_coherence=0.5\nmotif_recurrence=0.0\nabstraction=0.0\narc=[[0.2]]\n")
        put("pool","slot\tid\ttext\timage\tmood\ttheme\tabstraction\tmotif\treason\n1\tr\tRain\t1\t0.2\t1\t0\t-\tweather\n")
        base="format=1\nlanguage='english'\ndictionary='dict'\nbrief='brief'\nmelody='song'\n"
        lyric="manuscript='lyrics'\nreadings.1.1=1\nreadings.2.1=1\n"
        rank="pool='pool'\npool_readings.r.1=1\ntop=1\nbeam=1\n"
        write(config,base*rank)
        @test runproject(config)["draft-1.txt"]=="Rain\nRain\n"
        write(config,base*lyric)
        score=runproject(config)["score.tsv"]
        @test length(readlines(IOBuffer(score)))==3
        write(config,base*lyric*rank)
        out=joinpath(dir,"run")
        result=runproject(config;output=out)
        @test score==result["score.tsv"]==result["score-1.tsv"]
        @test verifyproject(config,out)
        put("lyrics","Rain\nRain\n\n")
        @test_throws ArgumentError verifyproject(config,out)
        write(config,base*lyric*replace(rank,"top=1"=>"top=2"))
        @test_throws ArgumentError runproject(config)
        write(config,base*replace(lyric,"readings.2.1=1"=>"readings.2.1=2"))
        @test_throws ArgumentError runproject(config)
    end
end

@testset "Pool rows cannot split generated reports" begin
    row="slot\tid\ttext\timage\tmood\ttheme\tabstraction\tmotif\treason\r\n1\ta\tあ\t1\t0.5\t1\t0\t-\twhy\r\n"
    @test only(readpool(IOBuffer(row),japanese())).scan.text=="あ"
    for s in (replace(row,"あ"=>"あ\r!"),replace(row,"why"=>"why\r!"))
        @test_throws ArgumentError readpool(IOBuffer(s),japanese())
    end
end

@testset "Candidates survive manuscript parsing" begin
    d = lexicon(IOBuffer("rain R EY1 N"))
    row(w) = AlmostPoetics.header*"\n1\ta\t$w\t1\t0\t1\t0\t-\tweather\n"
    for marker in ("[Rain]", "  # Rain ", "#Rain")
        @test isempty(readlyrics(IOBuffer(marker)))
        @test_throws "TSV row 2" readpool(IOBuffer(row(marker)),d)
        @test_throws "TSV row 2" AlmostPoetics.projecttexts(Dict("pool"=>row(marker)))
    end
    for text in ("Rain", "Rain [rain]", "Rain #")
        candidate = only(readpool(IOBuffer(row(text)),d))
        @test readlyrics(IOBuffer(candidate.scan.text)) == [text]
    end
end
