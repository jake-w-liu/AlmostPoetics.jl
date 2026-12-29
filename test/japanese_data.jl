@testset "Japanese reading protocol" begin
    for bad in (nothing, [], ["、",""], "行\n行", "行\r行", "行\t行", "窓\0", [42], String(UInt8[0xff]))
        @test_throws ArgumentError japaneselexicon(bad)
    end
    @test_throws ArgumentError japaneselexicon("今日"; python="python3")
    @test_throws ArgumentError japaneselexicon("今日"; python=joinpath(@__DIR__,"absent"))
    @test_throws ArgumentError japaneselexicon("窓"; overrides=Dict())
    for bad in ("｜窓", "｜窓《》", "｜窓《漢字》", "｜窓《ゃ》", "｜窓《ー》", "｜窓・雪《ゆき》")
        @test_throws ArgumentError japaneseruby(bad)
    end
    @test AlmostPoetics.rubyline(" 雪、｜瞳《め》に｜瞳《ひとみ》。") ==
          (" 雪、瞳に瞳。","3:4:め 5:6:ひとみ")
    @test AlmostPoetics.rubyline("") == ("","")
    for row in ("", "空\tinferred\tそら", "山\tunknown\tやま", "山\tinferred\t",
                "山\tbogus\t", "山\tunknown\t\t")
        @test_throws ArgumentError AlmostPoetics.unidic_reading("山",row)
    end
    @test AlmostPoetics.unidic_reading("窓","窓\tinferred\t*") == ("unknown",nothing)
    status, r = AlmostPoetics.unidic_reading("キャット","キャット\tunknown\t")
    @test status == "literal"
    @test AlmostPoetics.readingtext(r) == "きゃ っ と"
    status, r = AlmostPoetics.unidic_reading("はゔ","はゔ\tunknown\t","わゔ")
    @test status == "mixed" && AlmostPoetics.readingtext(r) == "わ ゔ"
    @test AlmostPoetics.unidic_reading("は𠮷","は𠮷\tunknown\t","わ𠮷") == ("unknown",nothing)
    d = japanese(IOBuffer("窓 まど\n今日 きょう\n今日 こんにち\n"))
    @test AlmostPoetics.japanese_dictionary(d) == "今日\tきょう\n今日\tこんにち\n窓\tまど\n"
end

if get(ENV,"ALMOSTPOETICS_TEST_JAPANESE","")=="1"
    @testset "Pinned UniDic, editorial alternatives and replay" begin
        line = "今日は、切手一枚を窓に貼った。"
        sources = ["","。",line,"コーヒー、キャベツ。","𠮷刻","山々と風に",line]
        p = japaneseproposals(x for x in sources)
        @test p.provider == "fugashi-1.5.2+unidic-lite-1.0.8"
        @test occursin("3\t1\t今日は\tinferred\tきょ ー わ\n",p.report)
        @test occursin("5\t1\t𠮷刻\tunknown\t\n",p.report)
        for d in (p.lexicon,japanese(IOBuffer(p.dictionary)))
            @test readings(d,"今日は") == ["きょ ー わ"]
            @test scanline(d,line).count == 17
            @test scanline(d,sources[4]).count == 7
            @test scanline(d,sources[6]).count == 8
            @test ismissing(scanline(d,"今日は、𠮷刻").count)
        end
        choices = japanese(IOBuffer("今日 きょう\n今日 こんにち\n𠮷 よし"))
        d = japaneselexicon("今日、𠮷、山"; overrides=choices)
        @test !haskey(choices,"山")
        @test readings(d,"𠮷") == ["よ し"]
        @test scanline(d,"今日").variants == Dict(1=>2)
        @test scanline(d,"今日"; choices=Dict(1=>2)).count == 4
        prefer!(d,"今日",1)
        @test length(readings(choices,"今日")) == 2

        t = japaneseruby(["｜瞳《め》を閉じる。","","　｜土《つち》｜地《ち》。","まだ｜𠮷《よし》よ",
                          "雪、｜今日《こんにち》","｜瞳《め》","｜瞳《ひとみ》",line,"｜𠮷刻《よし》","𠮷刻"])
        @test t.lines == ["瞳を閉じる。","","　土地。","まだ𠮷よ","雪、今日","瞳","瞳",line,"𠮷刻","𠮷刻"]
        @test occursin("1\t1\t瞳を閉じる\tmixed\tめ お と じ る\n",t.report)
        @test occursin("3\t1\t土地\truby\tつ ち ち\n",t.report)
        @test !haskey(t.lexicon,"𠮷刻")
        @test readings(t.lexicon,"瞳") == ["め","ひ と み"]
        @test readings(t.lexicon,"今日は") == readings(p.lexicon,"今日は")
        @test scanline(t.lexicon,t.lines[4]).count == 5
        @test scanline(japanese(IOBuffer(t.dictionary)),"瞳";choices=Dict(1=>1)).count == 1
        @test scanline(t.lexicon,"瞳";choices=Dict(1=>2)).count == 3

        # UniDic has no fallback pronunciation for ゔ. Preserve the supplied
        # reading before it, including multiple marks in a single segment.
        fallback = japaneseruby(["｜は《わ》ゔ、｜花《はな》｜目《め》ゔ", "｜は《わ》𠮷"])
        @test fallback.lines == ["はゔ、花目ゔ", "は𠮷"]
        @test occursin("1\t1\tはゔ\tmixed\tわ ゔ\n",fallback.report)
        for lex in (fallback.lexicon,japanese(IOBuffer(fallback.dictionary)))
            @test readings(lex,"はゔ")==["わ ゔ"]
            @test readings(lex,"花目ゔ")==["は な め ゔ"]
            @test ismissing(scanline(lex,"は𠮷").count)
        end
    end
end

@testset "A failed local reader reports its diagnostic" begin
    if Sys.isunix()
        mktempdir() do dir
            python=joinpath(dir,"reader")
            write(python,"#!/bin/sh\necho missing-dictionary >&2\nexit 9\n")
            chmod(python,0o700)
            result=try
                japaneselexicon("今日";python)
            catch err
                err
            end
            @test result isa ArgumentError
            @test occursin("missing-dictionary",sprint(showerror,result))
        end
    end
end
