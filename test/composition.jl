@testset "Tonal writing" begin
    include(joinpath(@__DIR__,"../examples/compose.jl"))
    table = readmelody(IOBuffer(song.tsv))
    @test table.notes == song.melody.notes
    @test table.stress == ["1?11","1?11","1?1"]
    @test song.tsv == buildmelody(plan).tsv
    @test [n.midi for n in table.notes] == [60,62,64,62,60,62,64,62,62,60,59,60]
    @test count(==("passing"),last.(split.(split(chomp(song.report),'\n'),'\t'))) == 3
    @test song.figures["call"].degrees == [1,2,3,2]
    @test motifmatches(getproperty.(table.notes,:midi),getproperty.(table.notes,:beat),1:4;tolerance=0)==[1,5]
    # Transposition must preserve scale-degree contour for every tonic.
    for shift in -6:6
        p = deepcopy(plan)
        p["tonic"] += shift
        p["range"] .+= shift
        result = buildmelody(p)
        @test getproperty.(result.melody.notes,:midi) == getproperty.(table.notes,:midi) .+ shift
        @test result.figures == song.figures
    end
    @test_throws ArgumentError buildmelody(plan; budget=1)
    @test_throws ArgumentError buildmelody(plan; budget=true)
    for (field,bad) in (("tonic",128),("range",[61,60]),("chords",[0,1]),("phrases",[]),
                        ("range",[0,4]),("key",60),("tonic",0.0),("tonic",false))
        @test_throws ArgumentError buildmelody(merge(plan, Dict(field=>bad)))
    end
    function tweak(action)
        p = deepcopy(plan)
        action(p)
        buildmelody(p)
    end
    # B belongs to V and iii. The last chord under a sustained leading
    # tone must still be V immediately before the resolution.
    held = deepcopy(plan)
    held["figures"]["close"]["lengths"] = [3,1,12,6]
    insert!(held["chords"],7,5)
    @test buildmelody(held).figures == song.figures
    held["chords"][7] = 3
    @test_throws ArgumentError buildmelody(held)
    for change in [
        p->delete!(p,"chords"),
        p->(p["chords"][3]=2), # same pitches must fit the second appearance
        p->(p["chords"][6]=4),
        p->(p["chords"][7]=6),
        p->(p["phrases"][2]["bar"]=2),
        p->(p["phrases"][2]["slot"]=4),
        p->(p["phrases"][2]["figure"]="missing"),
        p->(p["phrases"][end]["bar"]=7),
        p->(p["figures"]["close"]["cadence"]="open"),
        p->(p["figures"]["close"]["lengths"]=[3,1,3,6]),
        p->(p["figures"]["close"]["anchors"]["4"]=3),
        p->(p["figures"]["call"]["anchors"]["3"]=2), # in key but dissonant on beat 3
        p->(p["figures"]["call"]["anchors"]["2"]=4), # weak dissonance by leap
        p->(p["figures"]["call"]["anchors"]["1"]=5),
        p->(p["figures"]["call"]["anchors"]["8"]=1),
        p->(p["figures"]["call"]["anchors"]=Dict(missing=>1)),
        p->(p["figures"]["call"]["lengths"]=[3,1,5,3]), # sustain crosses onto V
        p->(p["figures"]["call"]["lengths"]=[2,2,2,2]),
        p->(p["figures"]["call"]["lengths"]=[3,0,4,4]),
        p->(p["figures"]["call"]["pickup"]=2),
        p->(p["figures"]["call"]["contour"]="+"),
        p->(p["figures"]["call"]["take"]=999),
        p->(p["figures"]["call"]["stress"]="-010"),
        p->(p["figures"]["call"]["extra"]=1)
    ]
        @test_throws ArgumentError tweak(change)
    end
    # An upward perfect fourth is followed by a descending scale step.
    function fixedcall(degrees, lengths, contour)
        p = deepcopy(plan)
        f = p["figures"]["call"]
        f["anchors"] = Dict(string(i)=>d for (i,d) in enumerate(degrees))
        f["lengths"] = lengths
        f["stress"] = "?"^length(degrees)
        f["contour"] = contour
        buildmelody(p)
    end
    leap = fixedcall([-2,1,0,2,0],[4,4,2,2,2],"+-+-")
    @test getproperty.(leap.melody.notes[1:5],:midi)==[55,60,59,62,59]
    @test_throws ArgumentError fixedcall([-2,1,2,0,2],[4,4,2,2,2],"++-+")
    turn = fixedcall([1,2,1,3,2],[3,1,2,2,4],"+-+-")
    @test count(==("neighbor"),last.(split.(split(chomp(turn.report),'\n'),'\t')))==2
    @test_throws ArgumentError tweak(p->(p["figures"]["call"]["cadence"]=missing))
    @test_throws ArgumentError tweak() do p
        name = "bell\tchime"
        p["figures"][name] = pop!(p["figures"],"call")
        for entry in p["phrases"][1:2]
            entry["figure"] = name
        end
    end
    alt = deepcopy(plan)
    alt["figures"]["call"]["contour"]="???"
    delete!(alt["figures"]["call"],"anchors")
    firsttake = buildmelody(alt)
    @test firsttake.figures["call"].count > 1
    alt["figures"]["call"]["take"]=2
    @test buildmelody(alt).tsv != firsttake.tsv
    # Ranks describe a figure locally. Explicitly check the independent
    # whole-song boundary rule when joining distinct and repeated phrases.
    found_invalid_join = false
    found_valid_join = false
    for i in 1:firsttake.figures["call"].count
        alt["figures"]["call"]["take"]=i
        layout = AlmostPoetics.planlayout(alt)
        pick = AlmostPoetics.choosefigure(layout,"call",250_000)
        degrees = pick.degrees
        major = [0,2,4,5,7,9,11]
        midi = [60+major[mod1(d,7)]+12*fld(d-1,7) for d in degrees]
        if abs(midi[1]-midi[end])>5 || abs(62-midi[end])>5
            @test_throws ArgumentError("leap exceeds a fourth before phrase $(abs(midi[1]-midi[end])>5 ? 2 : 3) note 1") buildmelody(alt)
            found_invalid_join = true
            continue
        end
        found_valid_join = true
        trial=buildmelody(alt)
        notes=getproperty.(trial.melody.notes,:midi)
        @test all(abs.(diff(notes)).<=5)
        @test notes[1:4]==notes[5:8]
        @test notes[1]%12 in [0,4,7] && notes[3]%12 in [0,4,7] && notes[4]%12 in [2,7,11]
        @test notes[end]==60
    end
    @test found_valid_join && found_invalid_join
end

@testset "Image distances and lyric paths" begin
    # The squared norm of this scaled embedding exceeds floatmax(Float16).
    image = ones(Float16, 2^16)
    @test jump(image,image) == 0
    @test jump(image,-image) == 2

    cfg = Dict{String,Any}("title"=>"Weather", "scheme"=>"...", "rhyme"=>"none",
        "line_syllables"=>[1,1,1], "semantic_jump"=>0.5, "emotional_coherence"=>1,
        "motif_recurrence"=>0.5, "abstraction"=>0.5, "arc"=>[[0],[1]],
        "requires"=>Dict("end"=>["wind"]))
    d = lexicon(IOBuffer("rain R EY1 N\nwind W IH1 N D\nsun S AH1 N\nsnow S N OW1"))
    pool = readpool(IOBuffer(AlmostPoetics.header * "\n" * """
        1\ta\train\t1,0\t0\t0.5\t0.5\tsky\tstart
        1\tb\twind\t0,1\t0\t1\t0.5\t-\tstart
        2\twind\twind\t0,1\t0.5\t1\t0.5\tsky\tturn
        2\tsnow\tsnow\t1,0\t0.5\t1\t0.5\t-\tturn
        3\tend\tsun\t-1,0\t1\t1\t0.5\t-\tclose
        """),d)
    brief = readbrief(cfg)
    # The cheaper opening repeats the only permitted predecessor of the ending.
    @test_throws "earlier pruning=true" compose(brief,pool;beam=1,top=1)
    path = only(compose(brief,pool;beam=nothing))
    @test getproperty.(path.lines,:id) == ["a","wind","end"]
    @test path.loss == 1.5
    @test statistics(brief,path) == (loss=1.5, theme=5/6, mean_jump=1.0,
        jump_error=0.5, emotion_error=0.0, motif_rate=0.5)

    # Rescoring must reject the same dimension mismatch as the original search.
    other = readbrief(merge(cfg,Dict("arc"=>[[0,0,0]])))
    @test_throws ArgumentError compose(other,pool)
    @test_throws ArgumentError statistics(other,path)
    @test_throws ArgumentError readingprofile(other,path)
    @test_throws ArgumentError readbrief(merge(cfg,Dict("rhyme"=>missing)))
    for edges in (Dict(2=>["a"]), Dict(""=>["a"]), Dict("end"=>[" "]))
        @test_throws ArgumentError readbrief(merge(cfg,Dict("requires"=>edges)))
    end
end
