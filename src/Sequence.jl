# Every line has an image vector and independent editorial annotations.
# A theme can be present in a line even when the anchor noun is absent.
struct Candidate
    id::String
    slot::Int
    scan::Scan
    image::Vector{Float64}
    mood::Vector{Float64}
    theme::Float64
    abstractness::Float64
    motif::String
    reason::String
end

struct Brief
    title::String
    lo::Int
    hi::Int
    counts::Union{Nothing,Vector{Int}}
    melody::Union{Nothing,Melody}
    target::Float64
    coherence::Float64
    recurrence::Float64
    abstraction::Float64
    arc::Vector{Vector{Float64}}
    scheme::String
    rhyme::Symbol
    stress::Vector{String}
    tones::Union{Nothing,Vector{String}}
    forbidden::Vector{String}
    requires::Dict{String,Vector{String}}
end

unitvalue(x,name) = (check(x isa Real && !(x isa Bool) && 0<=x<=1,"$name outside [0,1]"); Float64(x))
function mood(v)
    check(v isa AbstractVector && !isempty(v), "expected an emotion vector")
    [unitvalue(x,"emotion") for x in v]
end
function readbrief(raw::AbstractDict; melody::Union{Nothing,Melody}=nothing)
    keys0 = split("title theme emotion motifs tempo meter form syllables line_syllables semantic_jump emotional_coherence motif_recurrence abstraction arc scheme rhyme stress tones forbidden requires")
    extra = setdiff(collect(keys(raw)),keys0)
    check(isempty(extra),"unrecognized brief fields $extra")
    for k in split("title semantic_jump emotional_coherence motif_recurrence abstraction arc scheme rhyme")
        check(haskey(raw,k),"missing brief field $k")
    end
    scheme = raw["scheme"]
    check(scheme isa String && occursin(r"\A[A-Z.]+\z",scheme),"use A–Z or . in scheme")
    style = raw["rhyme"]
    check(style isa AbstractString && style in ("none","slant","perfect"),
          "rhyme must be none, slant or perfect")
    check(style!="none" || all(==('.'),scheme), "use only dots with rhyme=none")
    check(raw["arc"] isa Vector && !isempty(raw["arc"]), "missing emotion arc")
    arc = mood.(raw["arc"])
    check(allequal(length.(arc)), "inconsistent emotion dimensions")
    limits,counts,stress,tones = constraints(raw,length(scheme),melody)
    banned = get(raw,"forbidden",String[])
    check(banned isa Vector && all(x->x isa String && !isempty(tokenize(x)),banned),
          "invalid banned phrase")
    edges = get(raw,"requires",Dict())
    validid(x) = x isa AbstractString && !isempty(strip(x))
    check(edges isa AbstractDict && all(validid(k) && v isa Vector && !isempty(v) &&
          all(validid,v) for (k,v) in edges),"invalid predecessor table")
    t = raw["title"]
    check(t isa String && !isempty(strip(t)), "missing title")
    Brief(t,limits[1],limits[2],counts,melody,unitvalue(raw["semantic_jump"],"jump"),
          unitvalue(raw["emotional_coherence"],"coherence"),
          unitvalue(raw["motif_recurrence"],"recurrence"),
          unitvalue(raw["abstraction"],"abstraction"),arc,scheme,Symbol(style),
          stress,tones,[join(tokenize(x)," ") for x in banned],edges)
end
"""Read a TOML brief. Scheme length determines the number of distinct lyric slots."""
readbrief(src::Union{IO,AbstractString}; kw...) = readbrief(TOML.parse(read(src,String)); kw...)

function normed(v)
    check(!isempty(v) && all(isfinite,v), "non-finite or empty image")
    # Accumulate at least in Float64. Even scaled Float16 squares can sum to Inf.
    scale = maximum(abs ∘ float, v; init=0.0)
    check(scale>0, "zero image vector")
    w = v ./ scale
    w ./ sqrt(sum(abs2,w))
end

"""Cosine distance, including values above 1 for opposed signed embeddings."""
function jump(v::AbstractVector{<:Real}, w::AbstractVector{<:Real})
    check(length(v)==length(w),"image dimensions disagree")
    clamp(1-sum(normed(v).*normed(w)),0.0,2.0)
end
const header = "slot\tid\ttext\timage\tmood\ttheme\tabstraction\tmotif\treason"
numbers(s) = parse.(Float64,strip.(split(s,',')))

"""Read a tab-separated candidate table. Each id is unique. Pass choices by
line id for dictionary variants. Supply embeddings as comma-separated numbers."""
function readpool(io::IO, d::Lexicon; choices=Dict())
    check(readline(io)==header,"expected TSV header $header")
    out = Candidate[]
    ids = Set{String}()
    for (i,line) in enumerate(eachline(io))
        check(!occursin('\r',line),"embedded carriage return in TSV row $(i+1)")
        isempty(strip(line)) && continue
        parts = strip.(split(line,'\t'))
        check(length(parts)==9 && all(!isempty,parts),"TSV row $(i+1) needs nine nonempty fields")
        a,id,s,img,v,t,z,m,r = parts
        slot = tryparse(Int,a)
        check(slot!==nothing && slot>0,"bad slot in row $(i+1)")
        check(!(id in ids),"duplicate line id $id")
        push!(ids,id)
        sc = requirecomplete(scanline(d,s; choices=get(choices,id,Dict{Int,Int}())))
        x = normed(numbers(img))
        y = mood(numbers(v))
        if !isempty(out)
            check(length(x)==length(out[1].image) && length(y)==length(out[1].mood),
                  "inconsistent dimensions in $id")
        end
        push!(out,Candidate(id,slot,sc,x,y,unitvalue(parse(Float64,t),"theme"),
              unitvalue(parse(Float64,z),"abstraction"),m,r))
    end
    check(!isempty(out),"no candidates")
    check(all(in(ids),keys(choices)), "unknown candidate in pronunciation choices")
    out
end
readpool(path::AbstractString,d::Lexicon;kw...) = open(io->readpool(io,d;kw...),path)

function target(b,i)
    t = 1+(i-1)*(length(b.arc)-1)/max(1,length(b.scheme)-1)
    l,h = floor(Int,t),ceil(Int,t)
    b.arc[l] .+ (t-l).*(b.arc[h].-b.arc[l])
end
admissible(b,c) = fits(b,c.slot,c.scan)
function checklanguage(b,lang)
    if !stressbased(lang)
        check(all(s->all(==('?'),s), b.stress),
              "use ? on Japanese or Mandarin attacks and - on holds")
    end
    if lang==:japanese
        check(b.rhyme==:none,"Japanese supports rhyme=none")
    elseif lang!=:english
        check(b.rhyme!=:slant,"slant rhyme is available for English only")
    end
    if lang!=:mandarin
        check(isnothing(b.tones), "tone templates require a Mandarin lexicon")
    end
end
function requirements(b,slot,lang)
    count = isnothing(b.counts) ? "$(b.lo)–$(b.hi)" : string(b.counts[slot])
    template = isnothing(b.tones) ? b.stress[slot] : b.tones[slot]
    "$count $(countname(lang)), $(feature(lang)) $(repr(template))"
end
function fits(b,slot,scan)
    b.lo<=scan.count<=b.hi || return false
    isnothing(b.counts) || b.counts[slot]==scan.count || return false
    template = b.stress[slot]
    isempty(template) || length(template)==scan.count || return false
    if scan.language == :mandarin
        if !isnothing(b.tones)
            t = b.tones[slot]
            isempty(t) || (length(t)==scan.count &&
                all(k=='?' || k-'0'==u.tone for (k,u) in zip(t,scan.units))) || return false
        end
    elseif stressbased(scan.language)
        all(k=='?' || (k=='1')==(u.stress>0) for (k,u) in zip(template,scan.units)) || return false
    end
    line = " "*join(tokenize(scan.text)," ")*" "
    !any(w -> occursin(" "*w*" ",line),b.forbidden)
end
function follows(b,p,c)
    if haskey(b.requires,c.id)
        !isempty(p) && last(p).id in b.requires[c.id] || return false
    end
    key = b.scheme[c.slot]
    for q in p
        q.scan.words==c.scan.words && return false
        if key!='.' && key==b.scheme[q.slot]
            kind = rhymekind(q.scan,c.scan)
            (kind==:perfect || (kind==:slant && b.rhyme==:slant)) || return false
        end
    end
    true
end

# Losses are tunable editing proxies. Unit weights for theme and transition,
# up to two units for the emotional arc. Secondary controls have half weight.
function increments(b,p,c)
    emotion = sum(abs.(c.mood.-target(b,c.slot)))/length(c.mood)
    # readpool already normalized these vectors. Do not normalize in the inner loop.
    distance = isempty(p) ? b.target : clamp(1-sum(a*z for (a,z) in zip(last(p).image,c.image)),0.0,2.0)
    movement = abs(distance-b.target)
    repeated = c.motif!="-" && any(q->q.motif==c.motif,p)
    (theme=1-c.theme, emotion=emotion, jump=movement,
     abstraction=abs(c.abstractness-b.abstraction), repeat=repeated)
end
linecost(b,x) = x.theme + 2*b.coherence*x.emotion + x.jump + 0.5*x.abstraction
motifcost(b,hits,n) = 0.5*abs(hits-b.recurrence*max(n-1,0))
struct Path
    lines::Vector{Candidate}
    base::Float64
    hits::Int
    loss::Float64
end
Path() = Path(Candidate[],0.0,0,0.0)
function extend(b,p,c)
    x = increments(b,p.lines,c)
    s = p.base+linecost(b,x)
    n = p.hits+x.repeat
    Path([p.lines;c],s,n,s+motifcost(b,n,c.slot))
end
function checkdimensions(b,c,reference)
    check(length(c.mood)==length(first(b.arc)),"emotion dimension mismatch in $(c.id)")
    check(length(c.image)==length(reference.image),"image dimension mismatch in $(c.id)")
end
function prepare(b,pool)
    n = length(b.scheme)
    groups = [Candidate[] for _ in 1:n]
    check(!isempty(pool),"no candidates")
    lang = first(pool).scan.language
    checklanguage(b,lang)
    check(all(c->c.scan.language==lang,pool), "expected one language per candidate pool")
    check(allunique(c.id for c in pool),"duplicate candidate ids")
    index = Dict(c.id=>c.slot for c in pool)
    for (dest,prev) in b.requires
        check(haskey(index,dest) && all(x->get(index,x,-1)==index[dest]-1,prev),
              "predecessors must be present in the preceding slot for $dest")
    end
    for c in pool
        check(1<=c.slot<=n,"slot $(c.slot) is outside the brief")
        checkdimensions(b,c,first(pool))
        admissible(b,c) && push!(groups[c.slot],c)
    end
    for (i,g) in enumerate(groups)
        if isempty(g)
            throw(ArgumentError("slot $i has no candidates after phrase checks ($(requirements(b,i,lang)))"))
        end
        sort!(g;by=c->c.id)
    end
    groups
end
"""Rank valid lyric paths by increasing loss. beam=nothing enumerates every
feasible path and is intended for small pools. Finite beams can prune solutions.
A failed search reports the first empty slot and whether pruning occurred."""
function compose(b::Brief,pool; beam::Union{Nothing,Int}=128, top::Int=3)
    check(top>0 && (isnothing(beam) || beam>=top), "need 0 < top <= beam")
    paths = [Path()]
    pruned = false
    for (i,g) in enumerate(prepare(b,pool))
        next = Path[]
        for p in paths, c in g
            follows(b,p.lines,c) && push!(next,extend(b,p,c))
        end
        check(!isempty(next), "no path at slot $i (earlier pruning=$pruned). Check rhyme, repetition or beam width")
        if beam!==nothing || i==length(b.scheme)
            sort!(next; by=p->p.loss, alg=Base.Sort.MergeSort)
            if beam!==nothing && length(next)>beam
                resize!(next,beam)
                pruned = true
            end
        end
        paths = next
    end
    first(paths,top)
end
"""Calculate interpretable diagnostics for a complete path, including the
observed jump and mean absolute distance to the editorial emotion targets."""
function statistics(b::Brief,p::Path)
    n = length(p.lines)
    check(n==length(b.scheme),"incomplete path")
    checklanguage(b,first(p.lines).scan.language)
    check(allequal(c.scan.language for c in p.lines),"expected one language per draft")
    prev = Candidate[]
    error = drift = leaps = theme = 0.0
    hits = 0
    for (i,c) in enumerate(p.lines)
        checkdimensions(b,c,first(p.lines))
        check(c.slot==i && admissible(b,c) && follows(b,prev,c),"invalid line at $i")
        x = increments(b,prev,c)
        drift += x.emotion
        error += x.jump
        hits += x.repeat
        theme += c.theme
        isempty(prev) || (leaps += jump(prev[end].image,c.image))
        push!(prev,c)
    end
    (loss=foldl((q,c)->extend(b,q,c),prev;init=Path()).loss, theme=theme/n,
     mean_jump=leaps/max(n-1,1), jump_error=error/max(n-1,1),
     emotion_error=drift/n, motif_rate=hits/max(n-1,1))
end
