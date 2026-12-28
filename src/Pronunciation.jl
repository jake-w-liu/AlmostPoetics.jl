struct Syllable
    phones::String
    stress::Union{Nothing,Int}
    tone::Union{Nothing,Int}
end
struct Reading{L}
    units::Vector{Syllable}
    rime::Vector{String}
end
const Lexicon{L} = Dict{String,Vector{Reading{L}}}
language(::Lexicon{L}) where L = L
wordkey(text) = lowercase(replace(text,'’'=>'\'', '‘'=>'\'', 'ʼ'=>'\''))

"""List the available pronunciations in choice order. Unknown tokens return an empty list."""
function readings(d::Lexicon, word::AbstractString)
    w = wordkey(word)
    haskey(d,w) || return String[]
    if language(d)==:german
        return [join((string(u.phones,u.stress) for u in r.units)," ") for r in d[w]]
    end
    [join((u.phones for u in r.units), " ") for r in d[w]]
end

function readingindex(d, w, value)
    if value isa AbstractString
        i = findfirst(==(String(value)), readings(d,w))
        check(!isnothing(i), "unknown reading $w/$value, expected one of $(readings(d,w))")
        return i
    end
    check(value isa Integer && !(value isa Bool) && haskey(d,w) && 1<=value<=length(d[w]),
          "unknown word or variant $w/$value")
    Int(value)
end

"""Keep one reading by 1-based index or exact pronunciation in this lexicon."""
function prefer!(d::Lexicon, word::AbstractString, value)
    w = wordkey(word)
    i = readingindex(d,w,value)
    d[w] = [d[w][i]]
    d
end

"""Split Han characters individually. Normalize case and English apostrophes.
Keep digits and other scripts visible for dictionary review."""
function tokenize(line::AbstractString)
    s = replace(wordkey(line), r"\p{Han}" => ch -> " $ch ")
    [String(m.match) for m in eachmatch(r"[\p{L}\p{M}\p{N}]+(?:'[\p{L}\p{M}\p{N}]+)*",s)]
end

struct Unit
    word::String
    token::Int
    part::Int
    phones::String
    stress::Union{Nothing,Int}
    tone::Union{Nothing,Int}
end
struct Scan
    language::Symbol
    text::String
    words::Vector{String}
    unknown::Vector{String}
    variants::Dict{Int,Int}
    units::Vector{Unit}
    count::Union{Missing,Int}
    rime::Vector{String}
end

"""Choose each ambiguous token by position and reading index or exact pronunciation.
An unresolved line has no partial count, alignment or rhyme."""
function scanline(d::Lexicon, line::AbstractString; choices=Dict{Int,Int}())
    words = tokens(language(d),line)
    d = withkana(d,words)
    check(!isempty(words), "line contains no words")
    indices = Dict{Int,Int}()
    for (i,k) in choices
        check(i isa Integer && !(i isa Bool) && 1<=i<=length(words), "invalid token $i")
        indices[i] = readingindex(d,words[i],k)
    end
    missingwords = unique(filter(w -> !haskey(d,w),words))
    variants = Dict(i=>length(d[w]) for (i,w) in enumerate(words)
                    if haskey(d,w) && length(d[w])>1 && !haskey(indices,i))
    if !isempty(missingwords) || !isempty(variants)
        return Scan(language(d),line,words,missingwords,variants,Unit[],missing,String[])
    end
    rr = [d[w][get(indices,i,1)] for (i,w) in enumerate(words)]
    units = Unit[Unit(words[i],i,k,u.phones,u.stress,u.tone)
                 for (i,r) in enumerate(rr) for (k,u) in enumerate(r.units)]
    Scan(language(d),line,words,missingwords,variants,units,length(units),copy(last(rr).rime))
end
function requirecomplete(s::Scan)
    check(!ismissing(s.count), "$(s.text) | unknown $(s.unknown), ambiguous tokens $(s.variants)")
    s
end

stressbased(lang) = lang in (:english,:german)
feature(lang) = lang==:mandarin ? "tone" : lang==:japanese ? "kana" : "stress"
countname(lang) = lang==:japanese ? "morae" : "syllables"
readinglabel(u) = isnothing(prosody(u)) ? u.phones : prosody(u)
prosody(u::Unit) = isnothing(u.tone) ? u.stress : u.tone

"""Compare English endings or Mandarin finals without stress or tone.
Mandarin repetition requires the same character and reading. Slant is English only."""
function rhymekind(a::Scan, b::Scan)
    requirecomplete(a)
    requirecomplete(b)
    check(a.language==b.language, "cannot compare rhymes across languages")
    check(a.language!=:japanese,"Japanese rhyme needs separate editorial review")
    if a.language == :mandarin
        x,y = last(a.units),last(b.units)
        x.word==y.word && x.phones==y.phones && return :repeat
        return a.rime==b.rime ? :perfect : :none
    end
    last(a.words)==last(b.words) && return :repeat
    a.rime==b.rime && return :perfect
    a.language==:german && return :none
    shared = first(a.rime)==first(b.rime) ||
             (last(a.rime) in consonants && last(a.rime)==last(b.rime))
    shared ? :slant : :none
end

"""Read a clean lyric. Ignore blank lines, Markdown headings and [section] markers."""
function readlyrics(io::IO)
    [String(strip(x)) for x in eachline(io) if !isempty(strip(x)) &&
         !startswith(strip(x),"#") && !occursin(r"^\s*\[[^\]]+\]\s*$",x)]
end
readlyrics(path::AbstractString) = open(readlyrics,path)
