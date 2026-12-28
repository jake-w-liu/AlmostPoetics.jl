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

function poolfields(line,row)
    check(!occursin('\r',line),"embedded carriage return in TSV row $row")
    isempty(strip(line)) && return nothing
    parts = strip.(split(line,'\t'))
    check(length(parts)==9 && all(!isempty,parts),"TSV row $row needs nine nonempty fields")
    check(islyric(parts[3]),"TSV row $row contains a heading or section marker instead of a lyric")
    parts
end

"""Read a tab-separated candidate table. Each id is unique. Pass choices by
line id for dictionary variants. Supply embeddings as comma-separated numbers."""
function readpool(io::IO, d::Lexicon; choices=Dict())
    check(readline(io)==header,"expected TSV header $header")
    out = Candidate[]
    ids = Set{String}()
    for (i,line) in enumerate(eachline(io))
        parts = poolfields(line,i+1)
        isnothing(parts) && continue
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
emotionerror(b,c) = sum(abs.(c.mood.-target(b,c.slot)))/length(c.mood)
function increments(b,p,c,emotion=emotionerror(b,c))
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
function nextscore(b,lines,base,hits,c,emotion)
    x = increments(b,lines,c,emotion)
    s = base+linecost(b,x)
    n = hits+x.repeat
    s,n,s+motifcost(b,n,c.slot)
end
function extend(b,p,c)
    Path([p.lines;c],nextscore(b,p.lines,p.base,p.hits,c,emotionerror(b,c))...)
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
# A stable sort preserves traversal order on ties. Batch the sort so retention
# stays bounded even for a wide slot. Once k paths are known, their worst loss
# is an upper bound on the kth loss, even before the next batch is sorted.
function keepbest!(paths,k)
    sort!(paths;by=p->p.loss,alg=Base.Sort.MergeSort)
    length(paths)>k && resize!(paths,k)
    paths
end

function retain!(paths,k,cutoff,lines,c,base,hits,loss)
    loss < cutoff || return cutoff
    push!(paths,Path([lines;c],base,hits,loss))
    if length(paths)==k || length(paths)-k>=k
        keepbest!(paths,k)
        return last(paths).loss
    end
    cutoff
end

function attempt(n,budget,i)
    if !isnothing(budget) && n>=budget
        throw(ArgumentError("lyric search budget of $budget attempts exhausted at slot $i"))
    end
    Base.Checked.checked_add(n,1)
end

function nochoice(i,pruned)
    throw(ArgumentError("no path at slot $i (earlier pruning=$pruned). Check rhyme, repetition or beam width"))
end

# Iterate the search tree in ID order. Backtracking restores the exact prefix
# sum from the stack instead of subtracting a cost and accumulating roundoff.
function exactdrafts(b,groups,emotions,top,budget)
    n = length(groups)
    paths = Path[]
    lines = Candidate[]
    cursor,bases,hits = ones(Int,n),zeros(n),zeros(Int,n)
    attempts = completed = deepest = 0
    cutoff = Inf
    i = 1
    while i>0
        j = cursor[i]
        if j>length(groups[i])
            cursor[i] = 1
            i -= 1
            i>0 && pop!(lines)
            continue
        end
        cursor[i] += 1
        attempts = attempt(attempts,budget,i)
        c = groups[i][j]
        follows(b,lines,c) || continue
        deepest = max(deepest,i)
        base,h,loss = nextscore(b,lines,bases[i],hits[i],c,emotions[i][j])
        if i==n
            completed += 1
            cutoff = retain!(paths,top,cutoff,lines,c,base,h,loss)
        else
            push!(lines,c)
            i += 1
            bases[i],hits[i] = base,h
        end
    end
    isempty(paths) && nochoice(deepest+1,false)
    (;paths=keepbest!(paths,top),attempts,completed,pruned=false)
end

"""
    draftsearch(brief, pool; beam=128, top=3, budget=nothing)

Rank valid lyric paths and return a named tuple. 'paths' contains at most top
drafts, 'attempts' counts candidate extensions tried after per-line filtering,
'completed' counts complete drafts reached, and 'pruned' records whether an
unfinished prefix was discarded for beam width. Trimming the final report alone
is never pruning. Equal losses keep traversal order.

Use beam=nothing for exhaustive search in candidate ID order. Running time can
grow exponentially. A positive budget bounds attempts in either mode and throws
on exhaustion, without returning partial results.
"""
function draftsearch(b::Brief,pool;beam::Union{Nothing,Int}=128,top::Int=3,budget=nothing)
    check(top>0 && (isnothing(beam) || beam>=top),"need 0 < top <= beam")
    check(isnothing(budget) || (budget isa Int && budget>0),"expected a positive integer search budget")
    groups = prepare(b,pool)
    emotions = [[emotionerror(b,c) for c in group] for group in groups]
    isnothing(beam) && return exactdrafts(b,groups,emotions,top,budget)
    paths = [Path()]
    attempts = completed = 0
    pruned = false
    for (i,g) in enumerate(groups)
        final = i==length(groups)
        cap = final ? top : beam
        next = Path[]
        cutoff = Inf
        accepted = 0
        for p in paths, (j,c) in enumerate(g)
            attempts = attempt(attempts,budget,i)
            follows(b,p.lines,c) || continue
            accepted += 1
            score = nextscore(b,p.lines,p.base,p.hits,c,emotions[i][j])
            cutoff = retain!(next,cap,cutoff,p.lines,c,score...)
        end
        isempty(next) && nochoice(i,pruned)
        pruned |= !final && accepted>beam
        final && (completed=accepted)
        paths = keepbest!(next,cap)
    end
    (;paths,attempts,completed,pruned)
end

"""Return just the ranked paths from draftsearch. With beam=nothing the
search is exhaustive. A finite beam can prune solutions before the last slot."""
compose(b::Brief,pool;kw...) = draftsearch(b,pool;kw...).paths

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
