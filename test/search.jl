using Test, AlmostPoetics, TOML

@testset "Ranked search, ties, work limits and completeness" begin
    # Slow reference. Keep the entire frontier and perform a stable sort at the
    # end of each beam step. Exact search only sorts after the last slot.
    function reference(brief, pool, beam, top)
        paths = [AlmostPoetics.Path()]
        completed = attempts = 0
        pruned = false
        for (i,group) in enumerate(AlmostPoetics.prepare(brief,pool))
            attempts += length(group)*length(paths)
            paths = [AlmostPoetics.extend(brief,p,c) for p in paths for c in group
                     if AlmostPoetics.follows(brief,p.lines,c)]
            if i==length(brief.scheme)
                completed = length(paths)
                sort!(paths;by=p->p.loss,alg=Base.Sort.MergeSort)
            elseif !isnothing(beam)
                sort!(paths;by=p->p.loss,alg=Base.Sort.MergeSort)
                pruned |= length(paths)>beam
                paths=first(paths,beam)
            end
        end
        (;paths=first(paths,top),attempts,completed,pruned)
    end
    summarize(s) = ([(p.loss,p.base,p.hits,[l.id for l in p.lines]) for p in s.paths],
                   s.attempts,s.completed,s.pruned)
    words = split("rain sky sun moon snow sea hill")
    dict = lexicon(IOBuffer(join(("$w R EY1 N" for w in words),"\n")))
    for width in (1,4,7), n in (1,2,4)
        # Vary theme and motif over the tree. Several ties span batch boundaries.
        t = IOBuffer()
        println(t,AlmostPoetics.header)
        for i in 1:n, j in width:-1:1
            k = mod(j+i,3)
            println(t,"$i\t$i-$j\t$(words[i])\t$k,1\t$(k/2)\t$(j%2)\t0.5\t$k\tcase")
        end
        pool = readpool(seekstart(t),dict)
        b = readbrief(Dict("title"=>"Search","scheme"=>"."^n,"rhyme"=>"none",
            "line_syllables"=>ones(Int,n),"semantic_jump"=>0.4,"emotional_coherence"=>0.8,
            "motif_recurrence"=>0.3,"abstraction"=>0.5,"arc"=>[[0.7],[0.2]]))
        for (beam,top) in ((nothing,1),(nothing,9),(1,1),(3,2),(9,9),(128,7))
            expected = reference(b,pool,beam,top)
            count = expected.attempts
            actual = draftsearch(b,pool;beam,top,budget=count)
            @test summarize(actual)==summarize(expected)
            @test [statistics(b,p).loss for p in actual.paths]==[p.loss for p in expected.paths]
            if count>1
                @test_throws "attempts exhausted" compose(b,pool;beam,top,budget=count-1)
            end
            if isnothing(beam)
                @test actual.completed==width^n
                @test actual.attempts==sum(width^i for i in 1:n)
            end
        end
        for limit in (0,-1,true,1.1,missing,"all")
            @test_throws ArgumentError draftsearch(b,pool;budget=limit)
        end
    end
    # Check that the stack depth and traversal order survive failed branches.
    noend = readbrief(Dict("title"=>"Search","scheme"=>"...","rhyme"=>"none",
        "line_syllables"=>[1,1,1],"semantic_jump"=>0.4,"emotional_coherence"=>1,
        "motif_recurrence"=>0.3,"abstraction"=>0.5,"arc"=>[[0.1]]))
    pool=readpool(IOBuffer(AlmostPoetics.header*"\n"*
        join(("$i\t$i-$j\t$(words[j])\t1\t1\t1\t1\t-\tcase\n" for i in 1:3 for j in 1:2))),dict)
    @test_throws "no path at slot 3 (earlier pruning=false)" compose(noend,pool;beam=nothing)
end

@testset "Project search metadata and failure before publication" begin
    mktempdir() do dir
        put(name,data) = write(joinpath(dir,name),data)
        put("words","rain R EY1 N\nsky S K AY1\n")
        put("pool",AlmostPoetics.header*"\n"*
            join(("$i\t$i-$j\t$w\t1\t0.5\t1\t0.5\t-\tcase\n"
                   for (i,w) in enumerate(["rain","sky"]) for j in 1:3)))
        put("brief","title='Weather'\nscheme='..'\nrhyme='none'\nline_syllables=[1,1]\nsemantic_jump=0.4\nemotional_coherence=1\nmotif_recurrence=0\nabstraction=0.5\narc=[[0.5]]\n")
        base="format=1\nlanguage='english'\ndictionary='words'\nbrief='brief'\npool='pool'\ntop=1\n"
        config=joinpath(dir,"project.toml")
        out=joinpath(dir,"out")
        put("project.toml",base*"beam='all'")
        files=runproject(config)
        stats=TOML.parse(files["run.toml"])["search"]
        @test stats==Dict("attempts"=>12,"beam"=>"all","completed"=>9,"pruned"=>false,"top"=>1,"budget"=>250000)
        for bad in ("beam='every'","beam='all'\nbudget=11","budget=0","budget=true","beam='all'\nbudget=2.0")
            put("project.toml",base*bad)
            @test_throws ArgumentError runproject(config;output=out)
            @test !ispath(out)
        end
        put("project.toml",base*"beam=2")
        limited=runproject(config)
        @test TOML.parse(limited["run.toml"])["search"]==Dict("attempts"=>9,"beam"=>2,"completed"=>6,"pruned"=>true,"top"=>1)
        @test limited["draft-1.txt"]==files["draft-1.txt"]
        put("project.toml",base*"beam='all'\nbudget=12")
        runproject(config;output=out)
        @test verifyproject(config,out)
    end
end

@testset "Editable melody and English ranking example" begin
    config = joinpath(@__DIR__,"..","examples","ranking","project.toml")
    files = runproject(config)
    info = TOML.parse(files["run.toml"])
    @test info["search"]["completed"]==8
    @test info["search"]["attempts"]==14
    @test !info["search"]["pruned"]
    @test files["draft-1.txt"]=="At dawn\na button blooms\nbeneath my tongue\nAt dawn\n"
    @test length(readlines(IOBuffer(files["score-1.tsv"])))==14
end
