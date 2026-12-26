using Test, AlmostPoetics

@testset "AlmostPoetics" begin
    include("melody.jl")
    include("composition.jl")
    @testset "Pronunciation and imagery" begin
        d = lexicon(IOBuffer("turn T ER1 N\nburn B ER1 N\nthe DH AH0"))
        @test scanline(d, "The turn.").count == 2
        @test rhymekind(scanline(d, "turn"), scanline(d, "burn")) == :perfect
        @test scanline(d, "turn again").unknown == ["again"]
        @test jump([1,0], [0,1]) == 1
        @test_throws ArgumentError jump([0,0], [1,0])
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
