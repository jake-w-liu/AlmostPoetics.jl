using Test, AlmostPoetics, TOML

@testset "Propose, correct, and replay" begin
    mktempdir() do dir
        manuscript=joinpath(dir,"lines.txt")
        path=joinpath(dir,"project.toml")
        spec="format=1\nlanguage=\"german\"\nprovider=\"ipa-dict\"\nmanuscript=\"lines.txt\"\n"
        write(path,spec)
        write(manuscript,"Das Fenster weint\nRegen Xyzqaaa\n")
        p=proposeproject(path;output=joinpath(dir,"review"))
        @test occursin("regen\tambiguous",p["proposals.tsv"])
        @test occursin("xyzqaaa\tunknown",p["proposals.tsv"])
        @test_throws ArgumentError runproject(path)
        write(manuscript,"Das Fenster weint\nRegen\n")
        write(path,spec*"readings.2.1=1\n")
        files=runproject(path;output=joinpath(dir,"out"))
        @test verifyproject(path,joinpath(dir,"out"))
        @test haskey(TOML.parse(files["run.toml"])["inputs"],"german")
        @test occursin("weint\t4\t",files["scan.tsv"])
        replay=replace(spec,"provider=\"ipa-dict\""=>"dictionary=\"out/dictionary.txt\"")
        write(path,replay*"readings.2.1=1\n")
        @test runproject(path)["scan.tsv"]==files["scan.tsv"]
        @test_throws ArgumentError proposeproject(path)
        write(path,replace(spec,"ipa-dict"=>"unidic"))
        @test_throws ArgumentError runproject(path)
        if get(ENV,"ALMOSTPOETICS_TEST_JAPANESE","")=="1"
            write(manuscript,"今日は、切手一枚を窓に貼った。\n")
            spec=replace(spec,"german"=>"japanese","ipa-dict"=>"unidic")
            write(path,spec)
            proposal=proposeproject(path)
            f=runproject(path)
            @test proposal["dictionary.txt"]==f["dictionary.txt"]
            @test occursin("。\t17\t",f["scan.tsv"])
            write(path,replace(spec,"provider=\"unidic\""=>"dictionary=\"ja.txt\""))
            write(joinpath(dir,"ja.txt"),f["dictionary.txt"])
            @test runproject(path)["scan.tsv"]==f["scan.tsv"]
        end
    end
end

@testset "Provider reads a pool together with the manuscript" begin
    pool=AlmostPoetics.header*"\n\n1\tA\tEin Baum\t0\t0\t0\t0\tgrove\tleaf\n"
    inputs=Dict("pool"=>pool,"manuscript"=>"Der Wind\n")
    @test AlmostPoetics.projecttexts(inputs)==["Der Wind","Ein Baum"]
    @test AlmostPoetics.projecttexts(Dict("pool"=>pool))==["Ein Baum"]
    @test_throws ArgumentError AlmostPoetics.projecttexts(Dict("pool"=>pool*"2\tB\n"))
end
