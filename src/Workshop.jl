# Phrase grammar for drafting original lines. A named field binds once per
# template. Repeating {object} therefore repeats the same chosen word.
const fieldpattern = r"\{([a-z][a-z_0-9]*)\}"

"""Enumerate a bounded, reproducible phrase grammar. Each rule needs a
slot, template and a label. Optional rhyme anchors are complete lines.
Checks every generated pronunciation. A malformed entry cannot vanish as
a rejected rhyme or meter, and an empty result for a rule is reported."""
function variations(b::Brief,d::Lexicon,cfg::AbstractDict; limit::Int=10_000)
    check(limit>0,"positive expansion limit required")
    checklanguage(b,language(d))
    fields=get(cfg,"words",nothing)
    rules=get(cfg,"rule",nothing)
    check(fields isa AbstractDict && rules isa Vector && !isempty(rules),
          "expected [words] and [[rule]]")
    check(isempty(setdiff(keys(cfg),["words","rule"])), "unknown grammar field")
    for (k,v) in fields
        check(k isa AbstractString && occursin(r"\A[a-z][a-z_0-9]*\z",k) &&
              v isa Vector && !isempty(v) &&
              all(x->x isa String && !isempty(tokenize(x)) && !occursin(r"[{}\t\n\r]",x),v),
              "invalid word list $k")
    end
    result=NamedTuple{(:slot,:label,:scan),Tuple{Int,String,Scan}}[]
    seen=Set{Tuple{Int,String}}()
    budget=limit
    for rule in rules
        check(rule isa AbstractDict && all(k->haskey(rule,k),["slot","label","template"]) &&
              isempty(setdiff(keys(rule),["slot","label","template","anchor"])),"invalid rule")
        slot=rule["slot"]
        text=rule["template"]
        label=rule["label"]
        check(slot isa Int && 1<=slot<=length(b.scheme),"bad grammar slot")
        check(text isa String && label isa String && !isempty(strip(label)) &&
              !occursin(r"[\r\n\t]",label*text) &&
              !occursin(r"[{}]",replace(text,fieldpattern=>"")),"bad template")
        names=unique([String(m[1]) for m in eachmatch(fieldpattern,text)])
        check(!isempty(names) && all(k->haskey(fields,k),names),"missing field in $text")
        n=prod(big(length(fields[k])) for k in names)
        check(n<=budget,"grammar exceeds limit of $limit")
        budget-=Int(n)
        anchor = if haskey(rule,"anchor")
            check(b.rhyme!=:none,"anchor supplied for a rhyme-free brief")
            phrase = rule["anchor"]
            check(phrase isa AbstractString && !occursin(r"[\r\n]",phrase),"bad anchor in rule $label")
            requirecomplete(scanline(d,phrase))
        end
        before=length(result)
        for values in Iterators.product((fields[k] for k in names)...)
            mapping=Dict(zip(names,values))
            line=replace(text,fieldpattern=>k->mapping[k[2:end-1]])
            sc=requirecomplete(scanline(d,line))
            key=(slot,join(sc.words," "))
            key in seen && continue
            fits(b,slot,sc) || continue
            if !isnothing(anchor)
                rhyme=rhymekind(sc,anchor)
                (rhyme==:perfect || rhyme==:slant && b.rhyme==:slant) || continue
            end
            push!(seen,key)
            push!(result,(slot=slot,label=label,scan=sc))
        end
        if length(result)==before
            throw(ArgumentError("rule $label has no new admissible lines in slot $slot ($(requirements(b,slot,language(d))))"))
        end
    end
    result
end

function lineindex(songs)
    # Keep string IDs (including fields parsed from TSV) in the original
    # report format, while retaining numeric IDs as numbers.
    id = keytype(songs)<:AbstractString ? String : keytype(songs)
    Dict{String,Vector{Tuple{id,Int}}}()
end
function indexline!(index,name,i,line)
    key=join(tokenize(line)," ")
    check(!isempty(key),"no words in $name line $i")
    push!(get!(valtype(index),index,key),(name,i))
end

"""Return repeated normalized lines and their song and line numbers. The
caller decides whether reuse is a refrain, a motif or an unwanted duplicate."""
function repeats(songs::AbstractDict)
    index=lineindex(songs)
    for name in sort(collect(keys(songs)))
        for (i,line) in enumerate(songs[name])
            indexline!(index,name,i,line)
        end
    end
    filter!(kv->length(last(kv))>1,index)
end
