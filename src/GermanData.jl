# Versioned derivative of German Wiktionary. See data/german/LICENSE.md.
const GERMAN_DATA_SHA256 = "f755096166e6e0205be285cbce142c2fb941082c38a21edfcdd40c9afd3c29d3"
const GERMAN_DATA_FILE = joinpath(@__DIR__, "..", "data", "german", "dictionary.tsv")

function germanwords(words)
    isnothing(words) && return nothing
    words isa AbstractString && return Set(tokenize(words))
    check(applicable(iterate,words),"expected German text or an iterable of spellings")
    wanted = Set{String}()
    for w in words
        check(w isa AbstractString,"expected German spellings")
        k = wordkey(w)
        check(tokenize(k)==[k],"invalid German spelling $(repr(w))")
        push!(wanted,k)
    end
    wanted
end

# Only parse selected rows. Verify the very bytes being parsed. Each lexicon
# owns its readings so that prefer! and overlays never change other projects.
function germanentries(data::Vector{UInt8}, wanted)
    check(bytes2hex(sha256(data))==GERMAN_DATA_SHA256,
          "German dictionary checksum mismatch. Restore data/german/dictionary.tsv")
    d = Lexicon{:german}()
    for line in eachsplit(String(data),'\n';keepempty=false)
        tab = findfirst(==('\t'),line)
        key = SubString(line,1,prevind(line,tab))
        isnothing(wanted) || key in wanted || continue
        r = germanreading(SubString(line,tab+1))
        push!(get!(valtype(d),d,String(key)),r)
    end
    d
end

"""
    germanlexicon(; words=nothing, overlay=nothing)

Read the bundled German IPA dictionary offline. Pass a string of text or an
iterable of spellings as `words` to materialize just the relevant entries.
A path or IO in the `german` format can add words or replace all readings
for a spelling, even outside that subset. Use `readings` and per-token
`choices` to resolve alternatives. Unresolved lines retain a missing count.

Stress is lexical. An unmarked monosyllable takes primary stress in isolation.
Syllable boundaries and exact rhyme keys are derived. See docs/german.md.
"""
function germanlexicon(; words=nothing, overlay=nothing)
    check(isnothing(overlay) || overlay isa Union{IO,AbstractString},
          "expected German overlay path or IO")
    wanted = germanwords(words)
    check(isfile(GERMAN_DATA_FILE),
          "German dictionary missing. Restore data/german/dictionary.tsv")
    d = germanentries(read(GERMAN_DATA_FILE),wanted)
    isnothing(overlay) || merge!(d,german(overlay))
    d
end
