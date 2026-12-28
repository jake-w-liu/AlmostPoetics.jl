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
wordreadings(d::Lexicon,w) = get(d,w,nothing)
readingtext(r::Reading) = join((u.phones for u in r.units)," ")
readingtexts(options) = isnothing(options) ? String[] : readingtext.(options)

"""List the available pronunciations in choice order. Unknown tokens return an empty list."""
readings(d::Lexicon, word::AbstractString) = readingtexts(wordreadings(d,wordkey(word)))

function readingindex(options, w, value)
    if value isa AbstractString
        names = readingtexts(options)
        i = findfirst(==(String(value)), names)
        isnothing(i) && throw(ArgumentError("unknown reading $w/$value, expected one of $names"))
        return i
    end
    check(value isa Integer && !(value isa Bool) && !isnothing(options) && 1<=value<=length(options),
          "unknown word or variant $w/$value")
    Int(value)
end

"""Keep one reading by 1-based index or exact pronunciation in this lexicon."""
function prefer!(d::Lexicon, word::AbstractString, value)
    w = wordkey(word)
    options = wordreadings(d,w)
    i = readingindex(options,w,value)
    d[w] = [options[i]]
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
    check(!isempty(words), "line contains no words")
    options = [wordreadings(d,w) for w in words]
    indices = Dict{Int,Int}()
    for (i,k) in choices
        check(i isa Integer && !(i isa Bool) && 1<=i<=length(words), "invalid token $i")
        indices[i] = readingindex(options[i],words[i],k)
    end
    missingwords = unique!([words[i] for i in eachindex(words) if isnothing(options[i])])
    variants = Dict(i=>length(rs) for (i,rs) in enumerate(options)
                    if !isnothing(rs) && length(rs)>1 && !haskey(indices,i))
    if !isempty(missingwords) || !isempty(variants)
        return Scan(language(d),line,words,missingwords,variants,Unit[],missing,String[])
    end
    rr = [rs[get(indices,i,1)] for (i,rs) in enumerate(options)]
    units = Unit[Unit(words[i],i,k,u.phones,u.stress,u.tone)
                 for (i,r) in enumerate(rr) for (k,u) in enumerate(r.units)]
    Scan(language(d),line,words,missingwords,variants,units,length(units),copy(last(rr).rime))
end
function requirecomplete(s::Scan)
    ismissing(s.count) && throw(ArgumentError(
        "$(s.text) | unknown $(s.unknown), ambiguous tokens $(s.variants)"))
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

# The exported draft and its later import must retain the same lyric slots.
islyric(s) = !isempty(s) && !startswith(s,"#") && !occursin(r"^\[[^\]]+\]$",s)

"""Read a clean lyric. Ignore blank lines, Markdown headings and [section] markers."""
function readlyrics(io::IO)
    [String(s) for s in Iterators.map(strip,eachline(io)) if islyric(s)]
end
readlyrics(path::AbstractString) = open(readlyrics,path)
