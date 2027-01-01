using Test, AlmostPoetics

@testset "AlmostPoetics" begin
    include("melody.jl")
    include("composition.jl")
    include("mandarin.jl")
    include("returns.jl")
    include("readings.jl")
    include("project.jl")
    include("german_data.jl")
    include("japanese_data.jl")
    include("providers.jl")
    include("relations.jl")
    include("search.jl")
    @testset "Pronunciation and imagery" begin
        d = lexicon(IOBuffer("turn T ER1 N\nburn B ER1 N\nthe DH AH0"))
        @test scanline(d, "The turn.").count == 2
        @test rhymekind(scanline(d, "turn"), scanline(d, "burn")) == :perfect
        @test scanline(d, "turn again").unknown == ["again"]
        @test jump([1,0], [0,1]) == 1
        @test_throws ArgumentError jump([0,0], [1,0])
    end
    @testset "Dictionary spelling and overrides" begin
        d = lexicon(IOBuffer("DON’T D OW1 N T\ndon't(2) D OW0 N T"))
        @test scanline(d,"Don’t").variants == Dict(1=>2)
        @test only(scanline(prefer!(d,"donʼt",2),"don't").units).stress == 0
        omitted = IOBuffer()
        overlay = IOBuffer("mm M\ndon’t D OW0 N T")
        replaced = lexicon(IOBuffer("don't D OW1 N T"); overlay, unpitched=omitted)
        @test only(scanline(replaced,"DON‘T").units).stress == 0
        @test String(take!(omitted)) == "1\tmm M\n"
        @test_throws ArgumentError lexicon(IOBuffer("go G OW1"); overlay=IOBuffer("mm M\ngo G OW0"))
        @test_throws ArgumentError lexicon(IOBuffer("go G OW1"); overlay=IOBuffer("mm XX\ngo G OW0"), unpitched=omitted)
    end
    @testset "Fresh attacks at equal alignment cost" begin
        s = scanline(lexicon(IOBuffer("go G OW1")), "go go go")
        # Every hold costs the same. Favor the latest fresh attacks.
        @test alignnotes(s,[0.3,0.2,0.2,0.2]).syllable == [1,1,2,3]
        @test alignnotes(s,[0.3,0.2,0.2,0.2-1e-12]).syllable == [1,2,3,3]
    end
    @testset "Alignment against all admissible hold lengths" begin
        d = lexicon(IOBuffer("a AH0\nbee B IY1"))
        # Integer twentieths give exact ties. The last length varies slowest
        # in product order, so the first minimum favors a fresh final attack.
        for m in 1:4, mask in 0:(2^m-1), n in m:3m
            stressed = [isodd(mask >> (i-1)) for i in 1:m]
            s = scanline(d,join(ifelse.(stressed,"bee","a")," "))
            weights = [5*mod(3i+m,5) for i in 1:n]
            best, ids = typemax(Int),Int[]
            for lens in Iterators.product(ntuple(_->1:3,m)...)
                sum(lens)==n || continue
                start = 1
                loss = 0
                for (i,k) in enumerate(lens)
                    loss += stressed[i] ? 20-weights[start]+2*(k-1) : weights[start]+13*(k-1)
                    start += k
                end
                if loss<best
                    best = loss
                    ids = [i for (i,k) in enumerate(lens) for _ in 1:k]
                end
            end
            aligned = alignnotes(s,weights./20)
            @test aligned.loss ≈ best/20
            @test aligned.syllable == ids
            @test cumsum(aligned.attack) == ids
        end
        s = scanline(d,"a bee")
        @test alignnotes(s,[0,1];maxhold=1).loss == 0
        @test alignnotes(s,[0,1];maxhold=typemax(Int)).syllable == [1,2]
        @test_throws ArgumentError alignnotes(s,[0,1,1];maxhold=1)
        @test_throws ArgumentError alignnotes(s,[0,NaN])
    end
    @testset "Writer's connections" begin
        s = Dict("a" => readlyrics(IOBuffer("# title\nA spring\n[Verse]\nA ring\nIt’s gone")),
                 "b" => ["The blue boat"])
        header = "from_song\tfrom_line\tfrom_image\tto_song\tto_line\tto_image\tconnection\n"
        r = "a\t1\tspring\ta\t2\tring\tSound"
        t = "a\t1\tspring\ta\t3\tIT'S gone!\tTime"
        u = "a\t2\tring\tb\t1\tblue boat\tColour"
        readrows(x) = imagetrace(s, IOBuffer(header * x))
        @test [x.kind for x in readrows(join([r,t,u], "\r\n"))] == [:turn, :return, :across]
        @test only(readrows(t)).to_line == 3
        @test only(readrows(u)).connection == "Colour"
        @test_throws ArgumentError imagetrace(s, IOBuffer(r))
        for bad in ("", "a\t1", r*"\textra", r*"\n"*r,
                    r*"\n"*replace(r,"spring"=>"SPRING!"),
                    replace(r,"spring"=>"ring"), replace(r,"spring"=>"..."),
                    replace(r,"spring"=>"A ring"), replace(u,"blue boat"=>"the boat"),
                    replace(r,"1"=>"0"), replace(r,"1"=>"a"), replace(r,"1"=>"99"),
                    replace(r,"Sound"=>" "), replace(u,"b\t"=>"z\t"),
                    "a\t2\tring\ta\t1\tspring\tback", "a\t1\tspring\ta\t1\tspring\tself")
            @test_throws ArgumentError readrows(bad)
        end
    end
    @testset "Vocal motif" begin
        p = [60,61,60,61,60,61]
        b = [-1,0,3,4.125,6,7.25]
        @test motifmatches(p,b,1:2) == [1,3]
        @test motifmatches(p,b,1:2; tolerance=0) == [1]
        @test motifmatches(p,b,5:6) == [3,5]
        @test motifmatches([1,1,1], [0,1,2], 1:2) == [1,2]
        @test motifmatches([127], [0], 1:1) == [1]
        @test motifmatches([60,61,62,63], 1:4, 1:2) == [1]
        @test motifmatches(p[1:4],typemax(UInt64) .- UInt64[5,4,1,0],1:2; tolerance=0) == [1,3]
        @test motifmatches(p[1:4],Int8[-128,-126,125,127],1:2; tolerance=0) == [1,3]
        triplet = [0,1//3,4,4+1//3]
        @test motifmatches(p[1:4],triplet,1:2; tolerance=0) == [1,3]
        triplet[end] -= 1//8
        @test motifmatches(p[1:4],triplet,1:2) == [1,3]
        triplet[end] -= 1//1_000_000
        @test motifmatches(p[1:4],triplet,1:2) == [1]
        for beats in (Int[], [1,2], [1,2,3,4,5,Inf], [0,1,2,3,4,NaN], [1,1,2,3,4,5], reverse(b))
            @test_throws ArgumentError motifmatches(p,beats,1:2)
        end
        for span in (0:2, 2:1, 1:7)
            @test_throws ArgumentError motifmatches(p,b,span)
        end
        for tol in (-0.1, Inf, NaN, true, missing)
            @test_throws ArgumentError motifmatches(p,b,1:2; tolerance=tol)
        end
        for pitch in (128, -1, true, 60.5, missing)
            @test_throws ArgumentError motifmatches([pitch],[0],1:1)
        end
        @test_throws ArgumentError motifmatches(Int[], Float64[], 1:1)
    end
end
