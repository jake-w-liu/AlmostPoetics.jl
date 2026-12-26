# ARPAbet English with numerical vowel stress. A pronunciation is a list of
# syllables, each retaining its phones. No heuristic counts for missing words.
struct Syllable
    phones::String
    stress::Int
end
struct Reading
    units::Vector{Syllable}
    rime::Vector{String}
end
const Lexicon = Dict{String,Vector{Reading}}
const vowels = Set(split("AA AE AH AO AW AY EH ER EY IH IY OW OY UH UW"))
const consonants = Set(split("B CH D DH F G HH JH K L M N NG P R S SH T TH V W Y Z ZH"))
wordkey(text) = lowercase(replace(text,'’'=>'\'', '‘'=>'\'', 'ʼ'=>'\''))
isvowel(p) = endswith(p, r"[012]$")
bare(p) = replace(p, r"[012]$"=>"")
function pronunciation(s)
    ps = split(uppercase(s))
    for p in ps
        check(isvowel(p) ? bare(p) in vowels : p in consonants, "invalid ARPAbet phone $p")
    end
    nuclei = findall(isvowel, ps)
    check(!isempty(nuclei), "pronunciation has no vowel: $s")
    # One intervening consonant goes to the next onset by default. This is a guide
    # for note alignment, not a phonemizer. Preserve every phone.
    cuts = [1; [max(nuclei[i-1]+1, nuclei[i]-1) for i in 2:length(nuclei)]; length(ps)+1]
    units = [Syllable(join(ps[cuts[i]:cuts[i+1]-1]," "), Int(last(ps[n])-'0'))
             for (i,n) in enumerate(nuclei)]
    n = findlast(i -> !endswith(ps[i],"0"), nuclei)
    start = nuclei[something(n, length(nuclei))]
    Reading(units, bare.(ps[start:end]))
end

"""Load CMU-style entries from an IO or path. Variants keep file order.
The optional overlay replaces all readings for matching words. To load a
speech dictionary that includes non-syllabic sounds, pass an IO stream as
`unpitched`. Valid consonant-only entries from the dictionary and overlay go
to that stream with line numbers local to each input. The default is strict.
Invalid phone symbols always raise an error.
"""
function lexicon(io::IO; overlay=nothing, unpitched::Union{Nothing,IO}=nothing)
    d = Lexicon()
    for (n,raw) in enumerate(eachline(io))
        line = strip(first(split(raw, '#'; limit=2)))
        (isempty(line) || startswith(line, ";;;")) && continue
        x = split(line; limit=2)
        check(length(x)==2, "dictionary line $n needs a word and phones")
        word = replace(wordkey(first(x)), r"\(\d+\)$"=>"")
        check(!isempty(word), "empty word on dictionary line $n")
        if !isnothing(unpitched)
            phones = split(uppercase(last(x)))
            if !isempty(phones) && all(in(consonants),phones)
                println(unpitched, n, '\t', line)
                continue
            end
        end
        reading = try
            pronunciation(last(x))
        catch e
            e isa ArgumentError || rethrow()
            throw(ArgumentError("dictionary line $n ($word): $(e.msg)"))
        end
        push!(get!(d, word, Reading[]), reading)
    end
    check(!isempty(d), "empty dictionary")
    isnothing(overlay) || merge!(d,lexicon(overlay; unpitched))
    d
end
lexicon(path::AbstractString; kw...) = open(io -> lexicon(io; kw...),path)

"""Choose a 1-based reading for this lexicon, without changing other words."""
function prefer!(d::Lexicon, word::AbstractString, i::Integer)
    w = wordkey(word)
    check(haskey(d,w) && 1 <= i <= length(d[w]), "unknown word or variant $w/$i")
    d[w] = [d[w][i]]
    d
end

"""Normalize case, English apostrophes and hyphens. Retain digits and non-English
words in the token stream so they are reported as unknown, never silently lost."""
function tokenize(line::AbstractString)
    s = wordkey(line)
    [String(m.match) for m in eachmatch(r"[\p{L}\p{M}\p{N}]+(?:'[\p{L}\p{M}\p{N}]+)*",s)]
end

struct Unit
    word::String
    token::Int
    part::Int
    phones::String
    stress::Int
end
struct Scan
    text::String
    words::Vector{String}
    unknown::Vector{String}
    variants::Dict{Int,Int}
    units::Vector{Unit}
    count::Union{Missing,Int}
    rime::Vector{String}
end

"""Analyze one line. A word with variants requires a token-index => reading-index
choice. If any word remains unresolved, no partial count, alignment or rhyme is returned."""
function scanline(d::Lexicon, line::AbstractString; choices=Dict{Int,Int}())
    words = tokenize(line)
    check(!isempty(words), "line contains no words")
    for (i,k) in choices
        check(i isa Integer && k isa Integer && 1<=i<=length(words) &&
              haskey(d,words[i]) && 1<=k<=length(d[words[i]]), "invalid reading $i=>$k")
    end
    missingwords = unique(filter(w -> !haskey(d,w),words))
    variants = Dict(i=>length(d[w]) for (i,w) in enumerate(words)
                    if haskey(d,w) && length(d[w])>1 && !haskey(choices,i))
    if !isempty(missingwords) || !isempty(variants)
        return Scan(line,words,missingwords,variants,Unit[],missing,String[])
    end
    rr = [d[w][get(choices,i,1)] for (i,w) in enumerate(words)]
    units = Unit[Unit(words[i],i,k,u.phones,u.stress)
                 for (i,r) in enumerate(rr) for (k,u) in enumerate(r.units)]
    Scan(line,words,missingwords,variants,units,length(units),last(rr).rime)
end
function requirecomplete(s::Scan)
    check(!ismissing(s.count), "$(s.text) | unknown $(s.unknown), ambiguous tokens $(s.variants)")
    s
end

"""Classify stress-stripped endings. Same last word is repetition. Slant
requires a shared vowel or a shared final consonant after a different vowel."""
function rhymekind(a::Scan, b::Scan)
    requirecomplete(a)
    requirecomplete(b)
    last(a.words)==last(b.words) && return :repeat
    a.rime==b.rime && return :perfect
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
