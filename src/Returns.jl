# Each run contains only singletons. The two poem endpoints are also fixed,
# so every recorded run has both a left and a right neighbor.
struct ReturnPlan
    lines::Vector{Int}
    returns::Vector{Int}
    groups::Vector{Vector{UnitRange{Int}}}
    groupat::Vector{Int}
    runat::Vector{UnitRange{Int}}
    count::BigInt
end

"""
    returnplan(lines; labels=nothing)

Treat equal strings or positive integer IDs as the same line. Keep the endpoints,
every occurrence of every repeated line, and all ordered adjacent-pair counts.
With labels, each position must retain its label (e.g. length or prosodic shape).
The result counts distinct sequences including the original, and lists the
one-based positions of second and subsequent occurrences. Equality is literal.
"""
function returnplan(lines::AbstractVector; labels=nothing)
    Base.require_one_based_indexing(lines)
    n = length(lines)
    check(n>0, "empty sequence")
    check(all(s->s isa AbstractString && !isempty(strip(s)),lines) ||
          all(s->s isa Integer && !(s isa Bool) && s>0,lines),
          "lines must be nonblank strings or positive integer IDs")
    if !isnothing(labels)
        check(labels isa AbstractVector && length(labels)==n && !any(ismissing,labels),
              "provide one nonmissing label per line")
        Base.require_one_based_indexing(labels)
    end
    ids = Dict{eltype(lines),Int}()
    keys = Dict{isnothing(labels) ? Int : eltype(labels),Int}()
    x,mark = zeros(Int,n),zeros(Int,n)
    freq = zeros(Int,n)
    returns = Int[]
    for i in eachindex(lines)
        id = get!(ids,lines[i],length(ids)+1)
        x[i] = id
        freq[id] += 1
        freq[id]>1 && push!(returns,i)
        if !isnothing(labels)
            mark[i] = get!(keys,labels[i],length(keys)+1)
        end
    end
    index = Dict{Tuple{Int,Int,Vector{Int}},Int}()
    groups = Vector{UnitRange{Int}}[]
    groupat,runat = zeros(Int,n),fill(1:0,n)
    left = 1
    for right in 2:n
        (right==n || freq[x[right]]>1) || continue
        if right>left+1
            run = (left+1):(right-1)
            key = (x[left],x[right],mark[run])
            g = get!(index,key,length(groups)+1)
            g>length(groups) && push!(groups,UnitRange{Int}[])
            push!(groups[g],run)
            groupat[right],runat[right] = g,run
        end
        left = right
    end
    # Avoid allocating every intermediate factorial as a group grows.
    total = big(1)
    for group in groups
        length(group)>1 && (total *= factorial(big(length(group))))
    end
    ReturnPlan(x,returns,groups,groupat,runat,total)
end

function returngroup(p::ReturnPlan,i::Int)
    k = searchsortedfirst(p.returns,i)
    check(k<=length(p.returns) && p.returns[k]==i,"position $i is not a return")
    p.groupat[i]
end

"""Original positions of all lines that can immediately precede the return at i."""
function predecessors(p::ReturnPlan,i::Int)
    g = returngroup(p,i)
    g==0 ? [i-1] : last.(p.groups[g])
end

"""
    returnedit(plan, i, source)

Place the predecessor from original position source immediately before return i.
Return an index permutation and the fewest positions that must change relative
to the source poem. Index into the original lines with the returned order.
"""
function returnedit(p::ReturnPlan,i::Int,source::Int)
    g = returngroup(p,i)
    # The next anchor indexes the group of a source block in constant space.
    valid = source==i-1 || (g!=0 && 1<=source<length(p.lines) && p.groupat[source+1]==g)
    check(valid,"position $source cannot precede return $i")
    order = collect(eachindex(p.lines))
    source==i-1 && return (;order,changed=0)
    a,b = p.runat[i],p.runat[source+1]
    order[a],order[b] = b,a
    (;order,changed=2 * length(a))
end

"""
    returncontrast(plan, i, images)

Pick the admissible predecessor furthest in cosine distance from the original
at return i. Give one image vector per position. A tie favors the earliest
alternative. A fixed return yields nothing. Use position labels on the plan to
protect features such as syllable counts, tone patterns or editorial mood.
"""
function returncontrast(p::ReturnPlan,i::Int,images::AbstractVector)
    opts = predecessors(p,i)
    Base.require_one_based_indexing(images)
    check(length(images)==length(p.lines),"one image vector per position required")
    check(all(v->v isa AbstractVector{<:Real} && length(v)==length(first(images)) &&
          all(isfinite,v) && any(!iszero,v),images),"invalid or inconsistent image vectors")
    length(opts)==1 && return nothing
    filter!(!=(i-1),opts)
    delta,idx = findmax([jump(images[i-1],images[j]) for j in opts])
    source = opts[idx]
    (;source,distance=delta,returnedit(p,i,source)...)
end

"""
    readingprofile(brief, path; order=...)

Report image jumps, deviations from the requested jump, and mean absolute
changes of the supplied mood coordinates across adjacent *performed* lines.
Defaults to the melody's phrase order or distinct slot order without a melody.
Repeated lines retain the annotations of their original slots.
"""
function readingprofile(b::Brief,p::Path;order=isnothing(b.melody) ? collect(eachindex(p.lines)) : b.melody.slots)
    statistics(b,p) # Check the source path against its brief before expanding.
    check(order isa AbstractVector && !isempty(order) &&
          all(i->i isa Integer && !(i isa Bool) && 1<=i<=length(p.lines),order),
          "expected nonempty reading order with valid slot indices")
    lines = [p.lines[i] for i in order]
    distances,changes = Float64[],Float64[]
    for (a,c) in zip(lines,Iterators.drop(lines,1))
        push!(distances,jump(a.image,c.image))
        push!(changes,sum(abs.(a.mood .- c.mood))/length(c.mood))
    end
    denom = max(1,length(distances))
    (;jumps=distances,mood_changes=changes,mean_jump=sum(distances)/denom,
      jump_error=sum(abs.(distances .- b.target))/denom,mean_mood_change=sum(changes)/denom)
end
