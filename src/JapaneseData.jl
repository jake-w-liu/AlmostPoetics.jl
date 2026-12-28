# Optional, explicitly installed reader. No package build hook, network request
# or user-supplied shell fragment runs when a project is read.
const japanese_provider = "fugashi-1.5.2+unidic-lite-1.0.8"
japanese_python() = joinpath(homedir(), ".local", "share", "AlmostPoetics",
                            "ja-unidic", "bin", "python")

function unidic_rows(request, python)
    check(python isa AbstractString && isvalid(python) && !occursin('\0',python) &&
          isabspath(python) && isfile(python),
          "Japanese reader unavailable. Run sh data/japanese/install.sh in AlmostPoetics.jl")
    program = joinpath(@__DIR__, "..", "data", "japanese", "propose.py")
    out, errors = IOBuffer(), IOBuffer()
    cmd = Cmd([String(python), "-I", "-X", "utf8", program])
    try
        run(pipeline(cmd; stdin=seekstart(request), stdout=out, stderr=errors))
    catch e
        e isa Union{ProcessFailedException,Base.IOError} || rethrow()
        detail = strip(String(take!(errors)))
        throw(ArgumentError("Japanese reader failed. Check data/japanese/install.sh. $detail"))
    end
    seekstart(out)
    check(readline(out)==japanese_provider,"unexpected Japanese reader identifier")
    out
end

function unidic_reading(word, row, literal=word)
    fields = split(row,'\t'; keepempty=true)
    check(length(fields)==3 && fields[1]==word, "invalid Japanese reader response")
    _,status,pron = fields
    if status in ("inferred","mixed","ruby") && !isempty(pron)
        try
            return String(status),kanareading(pron)
        catch err
            err isa ArgumentError && status=="inferred" || rethrow()
            # A dictionary reading outside the supported kana set is unresolved.
        end
    else
        check(status=="unknown" && isempty(pron),"invalid Japanese reading status")
    end
    # If UniDic cannot cover the whole segment, preserve any ruby inside
    # the literal kana fallback. An unmarked unknown kanji stays unresolved.
    if occursin(r"\A[ぁ-ゔァ-ヴー]+\z",literal)
        return (literal==word ? "literal" : "mixed"),kanareading(literal)
    end
    "unknown",nothing
end

function japanese_dictionary(d)
    buf=IOBuffer()
    for key in sort!(collect(keys(d)))
        for r in d[key]
            println(buf, key, '\t', join(u.phones for u in r.units))
        end
    end
    String(take!(buf))
end

"""
    japaneseproposals(lines; overrides=japanese(), python=...)

Infer modern Japanese readings locally using the optional pinned UniDic reader.
Pass one string or an iterable of lines. Each line is analyzed in context.
Returns a Japanese lexicon, its editable dictionary text, a TSV report with
one row per segment, and the provider ID. Editorial overrides replace all
inferences for their keys. Conflicting readings remain alternatives. Unknown
segments stay unresolved, so scanline cannot report a misleading partial count.
"""
function japaneseproposals(lines; overrides=japanese(), python=japanese_python())
    japanese_batch(lines,overrides,python,false)
end

"""
    japaneseruby(lines; overrides=japanese(), python=...)

Use explicit full-width Aozora notation, e.g. "｜瞳《め》を閉じる".
Return the same fields as japaneseproposals plus the unmarked lines, including
blank lines. Only characters enclosed in an explicit span are supplied.
"""
function japaneseruby(lines; overrides=japanese(), python=japanese_python())
    japanese_batch(lines,overrides,python,true)
end

const rubyspan = r"｜([\p{L}\p{M}\p{N}]+)《([ぁ-ゔァ-ヴー]+)》"

function rubyline(raw)
    buf=IOBuffer()
    marks=String[]
    pos=firstindex(raw)
    n=0
    for m in eachmatch(rubyspan,raw)
        prefix=SubString(raw,pos,prevind(raw,m.offset))
        check(!occursin(r"[｜《》]",prefix),"malformed Japanese ruby markup")
        word,pron=m.captures
        kanareading(pron)
        print(buf,prefix,word)
        n+=length(prefix)
        push!(marks,"$n:$(n+length(word)):$pron")
        n+=length(word)
        pos=m.offset+ncodeunits(m.match)
    end
    tail=SubString(raw,pos)
    check(!occursin(r"[｜《》]",tail),"malformed Japanese ruby markup")
    print(buf,tail)
    String(take!(buf)),join(marks," ")
end

function japanese_batch(lines,overrides,python,ruby)
    check(overrides isa Lexicon{:japanese},"expected a Japanese override dictionary")
    items=Tuple{Int,Int,String,String}[]
    plain=String[]
    input=IOBuffer()
    collection=lines isa AbstractString ? (lines,) : lines
    check(applicable(iterate,collection),"expected a Japanese manuscript or lines")
    for (i,line) in enumerate(collection)
        check(line isa AbstractString && isvalid(line) && !occursin(r"[\0\r\n\t]",line),
              "Japanese input $i must be one UTF-8 line without tabs or NUL")
        text,marks=ruby ? rubyline(line) : (line,"")
        ruby && push!(plain,text)
        words=tokens(:japanese,text)
        isempty(words) && continue
        println(input, wordkey(text), '\t', marks, '\t', join(words,'\t'))
        # Spelling and supplied reading each occupy one uninterrupted span,
        # so substituting the reading leaves the segment boundaries intact.
        literal=isempty(marks) ? words : tokens(:japanese,replace(line,rubyspan=>s"\2"))
        for (k,w) in enumerate(words)
            push!(items,(i,k,w,literal[k]))
        end
    end
    check(!isempty(items),"Japanese input has no reading segments")
    rows=unidic_rows(input,python)
    d=deepcopy(overrides)
    unknown=Set{String}()
    report=IOBuffer()
    println(report,"line\tsegment\ttext\tstatus\tpronunciation")
    for (i,k,word,literal) in items
        row=readline(rows)
        if haskey(overrides,word)
            check(startswith(row,word*"\t"),"Japanese reader lost alignment")
            status,pron="override",join(readings(d,word)," / ")
        else
            status,r=unidic_reading(word,row,literal)
            if isnothing(r)
                push!(unknown,word)
                pron=""
            else
                options=get!(d,word,valtype(d)())
                any(x->x.units==r.units, options) || push!(options,r)
                pron=readingtext(r)
            end
        end
        println(report,join((i,k,word,status,pron),'\t'))
    end
    check(eof(rows),"unexpected Japanese reader output")
    # A lexicon is keyed by spelling, not by occurrence. Any unresolved context
    # prevents a known occurrence from silently filling in a different context.
    for word in unknown
        delete!(d,word)
    end
    result=(;lexicon=d,dictionary=japanese_dictionary(d),report=String(take!(report)),
            provider=japanese_provider)
    ruby ? (;result...,lines=plain) : result
end

"""Build a local Japanese lexicon for a manuscript. See japaneseproposals for review files."""
japaneselexicon(lines; kw...) = japaneseproposals(lines; kw...).lexicon
