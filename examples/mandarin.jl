using AlmostPoetics, TOML

# A poem on the page needs no melody. A and its return must have identical text.
# 高 and 大 are the only difference between the two candidate poems.
function drafts()
    d = mandarin()
    brief = readbrief(IOBuffer("""
    title = "門後"
    line_syllables = [5, 7, 7]
    tones = ["????1", "", "??????5"]
    scheme = "..."
    rhyme = "none"
    semantic_jump = 0.8
    emotional_coherence = 1.0
    motif_recurrence = 0.0
    abstraction = 0.0
    arc = [[0.5]]
    """))
    # Four hand-coded features in order: domestic setting, height, calendar
    # time, and an explicit 我/你 pair. Mood is held fixed for this demonstration.
    lines = IOBuffer("""
    slot\tid\ttext\timage\tmood\ttheme\tabstraction\tmotif\treason
    1\tlamp\t我替你關燈\t1,0,0,1\t0.5\t1\t0\t-\t房間裡的動作
    2\tmark\t門後那條鉛筆線\t1,1,0,0\t0.5\t1\t0\t-\t在門框上量身高
    3\theight\t今天我比你高了\t0,1,1,1\t0.5\t1\t0\t-\t鉛筆線的另一邊
    3\tage\t今天我比你大了\t0,0,1,1\t0.5\t1\t0\t-\t時間越過了你
    """)
    choices = Dict("mark"   => Dict(1=>"men2", 3=>"na4"),
                   "height" => Dict(2=>"tian1", 7=>"le5"),
                   "age"    => Dict(2=>"tian1", 6=>"da4", 7=>"le5"))
    pool = readpool(lines, d; choices)
    brief, compose(brief, pool; beam=nothing, top=2)
end

# This diagnostic does not change compose. Compare adjacent images in the
# actual reading order, including every return. A smaller number means a
# closer match to the chosen target, without judging literary merit.
function jump_error(path, order, target)
    length(order) >= 2 || throw(ArgumentError("need at least two lines"))
    images = [path.lines[i].image for i in order]
    sum(abs(jump(a,b)-target) for (a,b) in zip(images,Iterators.drop(images,1))) / (length(order)-1)
end

function showdrafts(io)
    brief, paths = drafts()
    order = [1,2,3,1]
    for p in paths
        println(io, join((p.lines[i].scan.text for i in order), "\n"))
        println(io, "Distinct lines   ", round(statistics(brief,p).jump_error; digits=4))
        println(io, "With the return  ", round(jump_error(p,order,brief.target); digits=4))
        # A-B-C-A and A-C-B-A traverse the same three pairs in reverse.
        println(io, "Middle swapped   ", round(jump_error(p,reverse(order),brief.target); digits=4))
        println(io)
    end
end

if abspath(PROGRAM_FILE) == @__FILE__
    showdrafts(stdout)
end
