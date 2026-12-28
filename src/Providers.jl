# Providers can propose readings without declaring a complete manuscript valid.
# The materialized dictionary can also be checked and replayed without a provider.
function projecttexts(inputs)
    lines=haskey(inputs,"manuscript") ? String.(readlyrics(IOBuffer(inputs["manuscript"]))) : String[]
    if haskey(inputs,"pool")
        io=IOBuffer(inputs["pool"])
        check(readline(io)==header,"expected TSV header $header")
        for (i,line) in enumerate(eachline(io))
            isempty(strip(line)) && continue
            parts=strip.(split(line,'\t'))
            check(!occursin('\r',line) && length(parts)==9 && all(!isempty,parts),
                  "TSV row $(i+1) needs nine nonempty fields")
            push!(lines,parts[3])
        end
    end
    lines
end

function providerresult(raw,inputs,hashes)
    lines=projecttexts(inputs)
    if raw["provider"]=="unidic"
        overrides=japanese(IOBuffer(get(inputs,"dictionary","")))
        return japaneseproposals(lines;overrides)
    end
    words=Set(w for line in lines for w in tokenize(line))
    prefs=get(raw,"preferred",Dict())
    check(prefs isa AbstractDict,"expected a preferred readings table")
    union!(words,keys(prefs))
    overlay=haskey(inputs,"dictionary") ? IOBuffer(inputs["dictionary"]) : nothing
    d=germanlexicon(;words,overlay)
    hashes["german"]=GERMAN_DATA_SHA256
    dictionary,report=IOBuffer(),IOBuffer()
    for w in sort!(collect(keys(d))), r in d[w]
        println(dictionary,w,'\t',readingtext(r)," | ",only(r.rime))
    end
    println(report,"line\ttoken\ttext\tstatus\tpronunciation")
    for (i,line) in enumerate(lines), (j,w) in enumerate(tokenize(line))
        rs=readings(d,w)
        status=isempty(rs) ? "unknown" : length(rs)>1 ? "ambiguous" : "available"
        println(report,join((i,j,w,status,join(rs," / ")),'\t'))
    end
    (;lexicon=d,dictionary=String(take!(dictionary)),report=String(take!(report)),provider="ipa-dict")
end

"""
    proposeproject(path; output=nothing)

Prepare an editable dictionary and a token/segment report for a project with
provider = "ipa-dict" (German) or "unidic" (Japanese). Report unresolved forms
before enforcing reading choices. No network calls. The optional output
directory must be new. This preliminary step does not certify the project.
"""
function proposeproject(path::AbstractString;output=nothing)
    raw,inputs,hashes=projectinputs(abspath(path))
    check(haskey(raw,"provider"),"propose requires a reading provider")
    proposal=providerresult(raw,inputs,hashes)
    files=Dict("dictionary.txt"=>proposal.dictionary,"proposals.tsv"=>proposal.report)
    isnothing(output) || saveproject(files,resultpath(output))
    files
end
