# Phrase grammar for drafting original lines. A named field binds once per
# template. Repeating {object} therefore repeats the same chosen word.
const fieldpattern = r"\{([a-z][a-z_0-9]*)\}"

"""Enumerate a bounded, reproducible phrase grammar. Each rule needs a
slot, template and a label. Optional rhyme anchors are full English lines.
Checks every generated pronunciation. A malformed entry cannot vanish as
a rejected rhyme or meter, and an empty result for a rule is reported."""
function variations(b::Brief,d::Lexicon,cfg::AbstractDict; limit::Int=10_000)
    check(limit>0,"positive expansion limit required")
    fields=get(cfg,"words",nothing)
    rules=get(cfg,"rule",nothing)
    check(fields isa AbstractDict && rules isa Vector && !isempty(rules),
          "expected [words] and [[rule]]")
    check(isempty(setdiff(keys(cfg),["words","rule"])), "unknown grammar field")
    for (k,v) in fields
        check(occursin(r"^[a-z][a-z_0-9]*$",k) && v isa Vector && !isempty(v) &&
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
        anchor=haskey(rule,"anchor") ? requirecomplete(scanline(d,rule["anchor"])) : nothing
        if anchor!==nothing
            check(b.rhyme!=:none,"anchor supplied for a rhyme-free brief")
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
            count = isnothing(b.counts) ? "$(b.lo)–$(b.hi)" : string(b.counts[slot])
            throw(ArgumentError("rule $label has no new admissible lines in slot $slot ($count syllables, stress $(repr(b.stress[slot])))"))
        end
    end
    result
end

"""Return repeated normalized lines and their song and line numbers. The
caller decides whether reuse is a refrain, a motif or an unwanted duplicate."""
function repeats(songs::AbstractDict)
    index=Dict{String,Vector{Tuple{String,Int}}}()
    for name in sort(collect(keys(songs)))
        for (i,line) in enumerate(songs[name])
            key=join(tokenize(line)," ")
            check(!isempty(key),"no words in $name line $i")
            push!(get!(index,key,Tuple{String,Int}[]),(name,i))
        end
    end
    filter(kv->length(last(kv))>1,index)
end
