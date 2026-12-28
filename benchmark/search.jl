# julia --startup-file=no --project=. benchmark/search.jl
# Every combination is admissible. All choices tie at the same loss.
using AlmostPoetics

function fixture(slots, width)
    names = split("one two three four five six seven eight nine ten")
    d = lexicon(IOBuffer(join(("$word R EY1 N" for word in names), "\n")))
    raw = Dict("title"=>"Search", "scheme"=>"."^slots, "rhyme"=>"none",
        "line_syllables"=>ones(Int,slots), "semantic_jump"=>0.5, "emotional_coherence"=>1,
        "motif_recurrence"=>0.5, "abstraction"=>0.5, "arc"=>[[0],[1]])
    rows = IOBuffer()
    println(rows,AlmostPoetics.header)
    for i in 1:slots, j in 1:width
        println(rows,"$i\t$i-$j\t$(names[i])\t1,0\t0\t1\t0.5\t-\ttie")
    end
    readbrief(raw), readpool(seekstart(rows),d)
end

function measure(slots, width, beam)
    b, pool = fixture(slots,width)
    run() = compose(b,pool;beam,top=3)
    paths = run()
    @assert length(paths)==3 && all(p->p.loss==paths[1].loss,paths)
    @assert [last(p.lines).id for p in paths] == sort(["$slots-$k" for k in 1:width])[1:3]
    allocated = @allocated(run())
    duration = minimum(@elapsed(run()) for _ in 1:4)
    println(join((slots,width,something(beam,"all"),allocated,duration),'\t'))
end
println("slots\twidth\tbeam\tbytes\tseconds")
measure(7,5,nothing)
measure(7,5,128)
measure(8,48,128)
