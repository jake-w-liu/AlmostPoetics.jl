# ARPAbet English with numerical vowel stress. A pronunciation is a list of
# syllables, each retaining its phones. No heuristic counts for missing words.
const vowels = Set(split("AA AE AH AO AW AY EH ER EY IH IY OW OY UH UW"))
const consonants = Set(split("B CH D DH F G HH JH K L M N NG P R S SH T TH V W Y Z ZH"))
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
    units = [Syllable(join(ps[cuts[i]:cuts[i+1]-1]," "), Int(last(ps[n])-'0'),nothing)
             for (i,n) in enumerate(nuclei)]
    n = findlast(i -> !endswith(ps[i],"0"), nuclei)
    start = nuclei[something(n, length(nuclei))]
    Reading{:english}(units, bare.(ps[start:end]))
end

function englishentries(io::IO, unpitched)
    d = Lexicon{:english}()
    skipped = false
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
                skipped = true
                continue
            end
        end
        reading = try
            pronunciation(last(x))
        catch e
            e isa ArgumentError || rethrow()
            throw(ArgumentError("dictionary line $n ($word): $(e.msg)"))
        end
        push!(get!(d, word, valtype(d)()), reading)
    end
    check(!isempty(d) || skipped, "empty dictionary")
    d
end
englishentries(path::AbstractString, unpitched) = open(io -> englishentries(io,unpitched),path)

"""Load CMU-style entries from an IO or path. Variants keep file order.
The optional overlay replaces all readings for matching words. To load a
speech dictionary that includes non-syllabic sounds, pass an IO stream as
`unpitched`. Valid consonant-only entries from the dictionary and overlay go
to that stream with line numbers local to each input. The combined dictionary
needs at least one syllabic reading. The default is strict.
Invalid phone symbols always raise an error.
"""
function lexicon(src::Union{IO,AbstractString}; overlay=nothing, unpitched::Union{Nothing,IO}=nothing)
    d = englishentries(src,unpitched)
    isnothing(overlay) || merge!(d,englishentries(overlay,unpitched))
    check(!isempty(d), "empty dictionary")
    d
end
