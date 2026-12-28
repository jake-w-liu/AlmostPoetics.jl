# Both formats keep a reader's decisions explicit. A line with multiple
# readings for the same written token requires the usual per-token choice.
function reviewed(io,lang,parser)
    d = Lexicon{lang}()
    for (row,raw) in enumerate(eachline(io))
        s = strip(first(split(raw,'#';limit=2)))
        isempty(s) && continue
        parts = split(s; limit=2)
        check(length(parts)==2,"expected spelling and reading on row $row")
        key = wordkey(first(parts))
        check(tokens(lang,key)==[key],"invalid spelling on row $row")
        r = parser(last(parts))
        options = get!(d,key,valtype(d)())
        check(all(x->x.units!=r.units,options),"duplicate pronunciation on row $row")
        push!(options,r)
    end
    d
end

"""Read German entries such as 'Fenster fɛns1 tɐ0 | ɛnstɐ'. Supply one
syllable per field, marked unstressed (0), primary (1) or secondary (2).
The final field after the bar is a writer-supplied exact rhyme key."""
function german(io::IO)
    d = reviewed(io,:german, germanreading)
    check(!isempty(d),"empty German dictionary")
    d
end
german(path::AbstractString) = open(german,path)
readingtext(r::Reading{:german}) = join((string(u.phones,u.stress) for u in r.units)," ")

function germanreading(text)
    p = split(text,'|')
    check(length(p)==2 && length(split(last(p)))==1,"expected one German rhyme key")
    syllables = split(first(p))
    check(!isempty(syllables) && all(x->occursin(r"\A[^\s\d|]+[012]\z",x),syllables),
          "expected German syllables with stress 0, 1 or 2")
    units = [Syllable(chop(s),Int(last(s)-'0'),nothing) for s in syllables]
    Reading{:german}(units,[strip(last(p))])
end

# Group small kana into the preceding mora. The long-vowel mark, moraic
# nasal and sokuon each get a position. No word boundaries are inferred.
const smallkana = "ゃゅょぁぃぅぇぉゎ"
hiragana(c::Char) = 'ァ'<=c<='ヶ' ? c-('ァ'-'ぁ') : c
function kanareading(raw)
    units = Syllable[]
    # Only interpolate the whole segment when an attachment fails.
    for ch in raw
        c = hiragana(ch)
        ('ぁ'<=c<='ゔ' || c=='ー') ||
            throw(ArgumentError("expected a full-width kana reading, got $raw"))
        if c in smallkana
            (!isempty(units) && length(last(units).phones)==1 &&
             !(only(last(units).phones) in "っんー")) ||
                throw(ArgumentError("unattached small kana in $raw"))
            base = pop!(units).phones
            push!(units,Syllable(base*c,nothing,nothing))
        else
            if c=='ー' && (isempty(units) || last(units).phones in ("っ","ー"))
                throw(ArgumentError("unattached length mark in $raw"))
            end
            push!(units,Syllable(string(c),nothing,nothing))
        end
    end
    check(!isempty(units),"empty kana reading")
    Reading{:japanese}(units,String[])
end

"""Use full-width kana directly, or supply lines like '今日 きょう'.
Spaces and punctuation delimit reading segments. Annotate an unspaced
kanji phrase as one segment. Kana represent the intended pronunciation."""
japanese(io::IO=IOBuffer()) = reviewed(io,:japanese,kanareading)
japanese(path::AbstractString) = open(japanese,path)

function tokens(lang,line)
    lang==:japanese || return tokenize(line)
    [String(m.match) for m in eachmatch(r"[\p{L}\p{M}\p{N}]+",wordkey(line))]
end

# Consult explicit readings first, without copying or mutating the dictionary.
function wordreadings(d::Lexicon{:japanese},w)
    get(d,w) do
        occursin(r"\A[ぁ-ゔァ-ヴー]+\z",w) ? [kanareading(w)] : nothing
    end
end
