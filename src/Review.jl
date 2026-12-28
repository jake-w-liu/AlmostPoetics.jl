"""Rank drafts before a manuscript exists, or also check an existing manuscript.
The optional melody controls both search and score export. Drafts follow performance
order, while each analysis lists the unique lyric slots."""
review(config::AbstractDict,pool,scans=nothing;kw...) = reviewrun(config,pool,scans;kw...).outputs

function reviewrun(config,pool,scans;beam=128,top=3,melody=nothing,budget=nothing)
    brief = readbrief(config;melody)
    outputs = Dict{String,String}()
    if !isnothing(scans)
        check(isempty(pool) || all(s->s.language==first(pool).scan.language,scans),
              "manuscript and candidate pool must use the same language")
        outputs["score.tsv"] = sprint(scorecard,brief,scans)
    end
    order = isnothing(melody) ? (1:length(brief.scheme)) : melody.slots
    listing=IOBuffer()
    search = draftsearch(brief,pool;beam,top,budget)
    for (i,p) in enumerate(search.paths)
        println(listing,"Draft $i  ",statistics(brief,p))
        outputs["draft-$i.txt"] = join((p.lines[k].scan.text for k in order),"\n")*"\n"
        outputs["analysis-$i.tsv"] = sprint(songreport,brief,p)
        outputs["score-$i.tsv"] = sprint(scorecard,brief,[c.scan for c in p.lines])
    end
    outputs["summary.txt"]=String(take!(listing))
    (;outputs,search)
end

"""Controlled sweep on the supplied pool. Use allpaths=true only for small
linked tables. Unpruned search is exponential in the number of independent slots."""
function experiment(io,config,pool;allpaths=false,melody=nothing)
    println(io,"jump_target\temotion_weight\tsearch\tloss\tmean_theme\tmean_jump\tjump_error\temotion_error\tmotif_rate\tids")
    for t in (0.15,0.70,0.95), c in (0.0,0.9), beam in (allpaths ? (128,nothing) : (128,))
        b = readbrief(merge(config, Dict("semantic_jump"=>t,"emotional_coherence"=>c));melody)
        path=only(compose(b,pool;beam,top=1))
        s=statistics(b,path)
        println(io, join((t,c,something(beam,"all"),round.(collect(values(s));digits=5)...,
                          join((x.id for x in path.lines),",")), '\t'))
    end
end

"""List each line with its pronunciation issues. The return value is a count
of unresolved lines, so a command-line caller can prevent an invalid export."""
function audit(io,lines,d::Lexicon)
    auditlines((i,s)->nothing,io,lines,d)
end

# Consume even a one-shot manuscript exactly once. Album checks use the
# same scans and line numbers as the printed audit.
function auditlines(onscan,io,lines,d; song=nothing)
    count = 0
    empty = true
    for (i,text) in enumerate(lines)
        if i==1
            empty = false
            isnothing(song) || println(io,"# $song")
            println(io,"line\ttext\t$(countname(language(d)))\t$(feature(language(d)))\trime\tunresolved")
        end
        s=scanline(d,text)
        problems=[s.unknown;["$(s.words[k])@$k ($(s.variants[k]) readings)" for k in sort(collect(keys(s.variants)))]]
        count += !isempty(problems)
        println(io,join((i,replace(text,'\t'=>' ','\r'=>' ','\n'=>' '),s.count,join(readinglabel.(s.units)),
                         join(s.rime," "),join(problems,", ")),'\t'))
        onscan(i,s)
    end
    check(!empty,isnothing(song) ? "empty lyric" : "empty song $song")
    count
end

"""Audit named manuscripts. Refrains within a song are excluded from the
cross-song report. Punctuation and capitalization are ignored when comparing."""
function albumcheck(io::IO,songs::AbstractDict,d::Lexicon;meter=6:8)
    check(!isempty(songs) && !isempty(meter),"missing songs or meter")
    problems=String[]
    index=lineindex(songs)
    for name in sort(collect(keys(songs)))
        auditlines(io,songs[name],d;song=name) do i,s
            if ismissing(s.count) || !(s.count in meter)
                push!(problems,"$name line $i requires review")
            end
            indexline!(index,name,i,s.text)
        end
    end
    shared = [line for (line,uses) in index if !allequal(first(u) for u in uses)]
    for line in sort!(shared)
        push!(problems,"line reused across songs: $line $(index[line])")
    end
    problems
end
