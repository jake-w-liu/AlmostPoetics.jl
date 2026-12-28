@testset "Bundled German pronunciation proposals" begin
    a = "Im alten Hause; vor mir frei"
    b = "mit lautlos leisem Schritt vorbei."
    d = germanlexicon(words=join([a,b,"Familie Papier Fenster HÄUSER Morgen Regen Weg",
                                "umfahren Melodie Nacht Macht"]," "))
    @test scanline(d,a).count == scanline(d,b).count == 8
    @test rhymekind(scanline(d,a),scanline(d,b)) == :perfect
    @test scanline(d,a).rime == ["aɪ̯"]
    @test readings(d,"Häuser") == ["hɔɪ̯1 zɐ0"]
    @test readings(d,"Familie") == ["fa0 miː1 li̯ə0"]
    @test readings(d,"Fenster") == ["fɛns1 tɐ0"]
    @test readings(d,"Papier") == ["pa0 piːɐ̯1"]
    @test readings(d,"Morgen") == ["mɔʁ1 ɡn̩0","mɔʁ1 ɡŋ̍0"]
    @test readings(d,"Melodie") == ["me2 lo0 diː1"]
    @test rhymekind(scanline(d,"Nacht"),scanline(d,"Macht")) == :perfect
    @test readings(d,"umfahren") == ["ʊm0 faː1 ʁən0","ʊm1 faː2 ʁən0"]
    @test scanline(d,"umfahren";choices=Dict(1=>2)).rime == ["ʊmfaːʁən"]
    s = scanline(d,"Weg Regen Weg Klangschattenxyz")
    @test ismissing(s.count) && isempty(s.units) && isempty(s.rime)
    @test s.unknown == ["klangschattenxyz"]
    @test s.variants == Dict(1=>2,2=>2,3=>2)
    @test scanline(d,"Weg weg"; choices=Dict(1=>"veːk1",2=>"vɛk1")).count == 2
    @test isempty(readings(d,"Sonne")) # filtered out
    prefer!(d,"Regen",2)
    edited = germanlexicon(words=["REGEN","Regen","Macht"],
                          overlay=IOBuffer("Macht maxt1 | reviewed\nMond moːnt1 | oːnt"))
    @test length(edited) == 3
    @test length(readings(edited,"Regen")) == 2
    @test scanline(edited,"Macht").rime == ["reviewed"]
    @test readings(edited,"Mond") == ["moːnt1"]
    @test_throws ArgumentError germanlexicon(words=["two words"])
    @test_throws ArgumentError germanlexicon(words=[1])
    @test_throws ArgumentError germanlexicon(overlay=:auto)
    @test_throws ArgumentError AlmostPoetics.germanentries(UInt8[0x00],nothing)
end
