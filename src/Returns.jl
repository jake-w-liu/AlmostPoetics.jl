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
    exchange(plan, a, b; offsets=nothing)

Exchange the runs that contain positions `a` and `b`. Both must belong to one
group. Without `offsets` every line of the two runs moves, and all adjacent
pairs are kept. With `offsets`, only the lines at these places within the runs
trade places, 1 being the first line of a run. Such a partial exchange keeps
the repeated lines, the endpoints and the label of each position. It breaks
adjacent pairs wherever a line that moved meets one that stayed. Returns an
index permutation. Count what it breaks with `pairchanges`.
"""
function exchange(p::ReturnPlan,a::Int,b::Int;offsets=nothing)
    r,s = runof(p,a),runof(p,b)
    check(r!=s,"positions $a and $b lie in the same run")
    check(p.groupat[last(r)+1]==p.groupat[last(s)+1],"positions $a and $b lie in different groups")
    places = isnothing(offsets) ? collect(eachindex(r)) : collect(offsets)
    check(!isempty(places) && all(k->k isa Int && 1<=k<=length(r),places) && allunique(places),
          "offsets must be distinct places between 1 and $(length(r))")
    order = collect(eachindex(p.lines))
    for k in places
        order[r[k]],order[s[k]] = s[k],r[k]
    end
    order
end

# The run that contains a position. Its group is stored at the anchor behind it.
function runof(p::ReturnPlan,i::Int)
    check(1<=i<=length(p.lines),"invalid position $i")
    for k in i+1:length(p.lines)
        isempty(p.runat[k]) && continue
        check(i in p.runat[k],"position $i lies in no run")
        return p.runat[k]
    end
    check(false,"position $i lies in no run")
end

"""
    pairchanges(plan, order)

Count the adjacent pairs of lines in the text `plan.lines[order]` that the
source does not contain, with multiplicity. A pair that the source contains
twice may occur twice. The result is zero exactly when all ordered adjacent
pair counts are kept.
"""
function pairchanges(p::ReturnPlan,order)
    check(order isa AbstractVector{Int} && length(order)==length(p.lines) && isperm(order),
          "expected a permutation of the positions")
    spare = Dict{Tuple{Int,Int},Int}()
    for i in 2:length(order)
        pair = (p.lines[i-1],p.lines[i])
        spare[pair] = get(spare,pair,0)+1
    end
    missing = 0
    for i in 2:length(order)
        pair = (p.lines[order[i-1]],p.lines[order[i]])
        left = get(spare,pair,0)
        left==0 ? (missing += 1) : (spare[pair] = left-1)
    end
    missing
end

"""
    keptwindow(plan, a, b; between=nothing)

Exchange the two runs that contain positions `a` and `b` as wholes, and return
the largest `w` for which every window of `w` neighboring lines occurs as often
as in the source. Both runs must belong to one group, so every pair of
neighbors is kept and the result is at least 2 unless `between` forbids it.

Windows of `w` lines keep their counts exactly when the two runs agree in the
`w-1` lines before them and in the `w-1` lines after them. In `X A p B Y X A q B Y`
the runs `p` and `q` agree in two lines on either side, so the result is 3.
A score that adds one term for each window of `w` lines, such as a model that
reads `w-1` lines back, gives the exchanged text the value of the source.

`between[i]` may name what stands between positions `i` and `i+1`, such as a
stanza break. It keeps its place when lines move and belongs to every window
that spans it.
"""
function keptwindow(p::ReturnPlan,a::Int,b::Int;between=nothing)
    r,s = runof(p,a),runof(p,b)
    check(r!=s,"positions $a and $b lie in the same run")
    check(p.groupat[last(r)+1]==p.groupat[last(s)+1],"positions $a and $b lie in different groups")
    n = length(p.lines)
    if !isnothing(between)
        check(between isa AbstractVector && length(between)==n-1 && !any(ismissing,between),
              "provide one nonmissing entry between each two neighboring lines")
        Base.require_one_based_indexing(between)
    end
    same(i,j) = isnothing(between) || between[i]==between[j]    # what follows positions i and j
    # Inside the runs the lines move and the entries of `between` stay.
    all(k->same(r[k],s[k]),1:length(r)-1) || return 1
    width = 1
    while true
        i,j = first(r)-width,first(s)-width        # the line `width` places before each run
        u,v = last(r)+width,last(s)+width          # and the line `width` places after it
        (min(i,j)>=1 && max(u,v)<=n) || break
        (p.lines[i]==p.lines[j] && same(i,j) && p.lines[u]==p.lines[v] && same(u-1,v-1)) || break
        width += 1
    end
    width
end

"""
    linedepths(plan, a, b; between=nothing)

Exchange the two runs that contain positions `a` and `b` as wholes, and compare
each line of the new text with a copy of the same line in the source. Both runs
must belong to one group.

A line that moved is its own copy at its old position. Behind the two runs the
lines agree for some distance, and there the copy of a line behind one run is
the equal line behind the other run, which follows the same run in the source.
Every other line is its own copy. Each position of the source is the copy of
exactly one position of the new text.

Returns `(;copy, depth)` with one entry for each position and a last entry for
the end of the text, whose copy is the end of the source. `depth[i]` counts the
lines directly before position `i` of the new text that equal the lines
directly before `copy[i]` in the source. It is `nothing` where the whole
preceding text is the same, as it is before the first run. A score that adds
one term per line and reads `k` lines back gives a line of depth `k` or more
the term of its copy, so only lines of smaller depth can change its value.
The smallest depth is `keptwindow(plan, a, b; between) - 1`.
`linedepths(plan, order; between)` does the same for any reordered text.

`between[i]` may name what stands between positions `i` and `i+1`, such as a
stanza break. It keeps its place when lines move, and the lines on its two
sides agree only if it agrees as well. The entry before a line counts with that
line, so a line whose copy follows a different entry has depth 0.
"""
function linedepths(p::ReturnPlan,a::Int,b::Int;between=nothing)
    r,s = runof(p,a),runof(p,b)
    check(r!=s,"positions $a and $b lie in the same run")
    check(p.groupat[last(r)+1]==p.groupat[last(s)+1],"positions $a and $b lie in different groups")
    first(r)>first(s) && ((r,s) = (s,r))
    n = length(p.lines)
    if !isnothing(between)
        check(between isa AbstractVector && length(between)==n-1 && !any(ismissing,between),
              "provide one nonmissing entry between each two neighboring lines")
        Base.require_one_based_indexing(between)
    end
    # What follows position i of the new text and position j of the source. Nothing follows the last line,
    # and the two are compared there only for the end of the text, where i and j are both n.
    same(i,j) = isnothing(between) || (i==n)==(j==n) && (i==n || between[i]==between[j])
    order = collect(1:n)
    for k in eachindex(r)
        order[r[k]],order[s[k]] = s[k],r[k]
    end
    from = copy(order)
    for t in 1:n                                   # the lines behind the two runs, as far as they agree
        u,v = last(r)+t,last(s)+t
        (u<first(s) && v<=n && p.lines[u]==p.lines[v] && same(u-1,v-1)) || break
        from[u],from[v] = v,u
    end
    push!(from,n+1)
    depth = Vector{Union{Nothing,Int}}(nothing,n+1)
    for i in first(r):n+1
        j,d = from[i],0
        while i-d>1 && j-d>1 && p.lines[order[i-d-1]]==p.lines[j-d-1] && same(i-d-1,j-d-1)
            d += 1
        end
        depth[i] = (i-d==1 && j-d==1) ? nothing : d
    end
    (;copy=from,depth)
end

"""
    linedepths(plan, order; between=nothing)

Compare each line of the text `plan.lines[order]` with a copy of the same line
in the source, for any permutation `order` of the positions. The text may break
pairs of neighboring lines, as a partial exchange does.

The lines before the first change are their own copies. Among the other lines,
those that agree furthest back are paired first: of all pairs of a line of the
new text and an equal line of the source that are both still free, the pair with
the most agreeing lines directly before it is taken, until every line has a
copy. Of several pairs that agree equally far, a line and the equal line at the
same position come first, then the pair with the earliest position in the source
and, for this position, the earliest in the new text. Each position of the
source is the copy of exactly one position of the new text.

No other one-to-one choice of copies gives more lines a depth of `k` or more,
for any `k`. Without `between`, as many lines after the first have depth 0 as
`pairchanges(plan, order)` counts. Two orders that give the same text have the
same result. For a whole exchange it is that of `linedepths(plan, a, b; between)`.

Returns `(;copy, depth)` as described there, with a last entry for the end of
the text. `depth[i]` is `nothing` where the whole preceding text is the same.
Entries of `between` are compared with `==`. The work can grow with the square
of the number of lines.
"""
function linedepths(p::ReturnPlan,order;between=nothing)
    n = length(p.lines)
    check(order isa AbstractVector{Int} && length(order)==n,"expected a permutation of the positions")
    Base.require_one_based_indexing(order)
    check(isperm(order),"expected a permutation of the positions")
    if !isnothing(between)
        check(between isa AbstractVector && length(between)==n-1 && !any(ismissing,between),
              "provide one nonmissing entry between each two neighboring lines")
        Base.require_one_based_indexing(between)
    end
    x = p.lines
    new = x[order]
    # What follows position i of the new text and position j of the source, as in the method above.
    same(i,j) = isnothing(between) || (i==n)==(j==n) && (i==n || between[i]==between[j])
    from = collect(1:n+1)
    depth = Vector{Union{Nothing,Int}}(nothing,n+1)
    start = something(findfirst(i->new[i]!=x[i],1:n),n+1)     # the first position with another line
    start>n && return (;copy=from,depth)
    # Before `start` every line is its own copy. The other positions are paired line by line.
    ours,theirs = Dict{Int,Vector{Int}}(),Dict{Int,Vector{Int}}()
    for i in start:n
        push!(get!(ours,new[i],Int[]),i)
        push!(get!(theirs,x[i],Int[]),i)
    end
    for (line,N) in ours
        left,right = pairlines!(from,depth,new,x,same,N,theirs[line],0)
        @assert isempty(left) && isempty(right)
    end
    left,right = pairlines!(from,depth,new,x,same,[n+1],[n+1],0)      # the end of the text
    @assert isempty(left) && isempty(right)
    (;copy=from,depth)
end

# Pair the positions `N` of the new text with the positions `S` of the source. All of them hold the same
# line and agree in the `k` places before it, and no two of them have the whole preceding text in common.
# Positions that also agree in the place before these are paired among themselves first. Those that stay
# over agree in exactly `k` places with every position of the other side and are paired at this level.
# Returns the positions without a partner, which all belong to one side.
function pairlines!(from,depth,new,x,same,N::Vector{Int},S::Vector{Int},k::Int)
    waiting = Tuple{Int,Vector{Int},Vector{Int}}[]      # levels whose positions wait for those left over further back
    while !isempty(N) && !isempty(S)
        if length(N)==1 && length(S)==1
            i,j,d = N[1],S[1],k
            while i-d>1 && j-d>1 && new[i-d-1]==x[j-d-1] && same(i-d-1,j-d-1)
                d += 1
            end
            @assert !(i-d==1 && j-d==1)
            from[i],depth[i] = j,d
            N,S = Int[],Int[]
            break
        end
        # Divide the positions by the line `k+1` places before them and by what follows that line. A part
        # holds the place of this neighbor for its first member, and its members of N and of S.
        parts = Tuple{Int,Vector{Int},Vector{Int}}[]
        index = Dict{Int,Vector{Int}}()
        restN,restS = Int[],Int[]
        for (side,group) in ((true,N),(false,S)), i in group
            q = i-k-1                                   # the neighbor, in the new text for N and in the source for S
            q<1 && (push!(side ? restN : restS,i); continue)
            line = side ? new[q] : x[q]
            found = 0
            for t in get!(index,line,Int[])
                same(q,parts[t][1]) && (found = t; break)       # entries of `between` stay in place
            end
            if found==0
                push!(parts,(q,Int[],Int[]))
                found = length(parts)
                push!(index[line],found)
            end
            push!(side ? parts[found][2] : parts[found][3],i)
        end
        # The largest part is continued in this loop and the others by calls, so that calls nest only as deep
        # as the logarithm of the number of positions.
        most,widest = 0,0
        for (t,(_,A,B)) in enumerate(parts)
            size = min(length(A),length(B))
            size>most && ((most,widest) = (size,t))
        end
        for (t,(_,A,B)) in enumerate(parts)
            t==widest && continue
            left,right = pairlines!(from,depth,new,x,same,A,B,k+1)
            append!(restN,left)
            append!(restS,right)
        end
        (isempty(restN) && isempty(restS)) || push!(waiting,(k,restN,restS))
        if widest==0
            N,S = Int[],Int[]
            break
        end
        N,S,k = parts[widest][2],parts[widest][3],k+1
    end
    # Back through the levels. The positions left over at a level agree in exactly that many places.
    for (level,restN,restS) in Iterators.reverse(waiting)
        append!(restN,N)
        append!(restS,S)
        sort!(restN)
        sort!(restS)
        here = intersect(restN,restS)                   # a line and the equal line at the same position
        for i in here
            from[i],depth[i] = i,level
        end
        setdiff!(restN,here)
        setdiff!(restS,here)
        m = min(length(restN),length(restS))
        for t in 1:m
            from[restN[t]],depth[restN[t]] = restS[t],level
        end
        N,S = restN[m+1:end],restS[m+1:end]
    end
    N,S
end

"""
    pairorders(lines)

Count the distinct sequences that share the first line, the last line and all
ordered adjacent-pair counts of `lines`, wherever the repeated lines stand.
`returnplan` counts the part of this class in which every repeated line keeps
its position, so its count never exceeds this one. `A B A C C A` has two such
sequences, itself and `A C C A B A`, and one order with the repeated lines fixed.

A line that occurs once keeps both neighbors, so a passage of such lines moves as
one labeled edge between two repeated lines. The sequences are the Eulerian trails
of this graph from the first line to the last. The count follows from the number
of spanning trees toward one vertex and the factorials of the out-degrees. Equal
neighbors without a passage between them cannot be told apart and are divided out.

A repeated line that is always followed by the same repeated line has no choice
in a tree. It is merged with that line before the trees are counted, so a passage
that returns line by line adds no work beyond its length.
"""
function pairorders(lines::AbstractVector)
    p = returnplan(lines)
    x,n = p.lines,length(p.lines)
    n==1 && return big(1)
    repeated = falses(n)
    repeated[p.returns] .= true
    for i in p.returns
        repeated[findfirst(==(x[i]),x)] = true
    end
    anchors = [i for i in 1:n if i==1 || i==n || repeated[i]]
    vertex = Dict{Int,Int}()
    for i in anchors
        get!(vertex,x[i],length(vertex)+1)
    end
    v = length(vertex)
    arcs = zeros(Int,v,v)
    direct = Dict{Tuple{Int,Int},Int}()
    for (a,b) in zip(anchors,Iterators.drop(anchors,1))
        s,t = vertex[x[a]],vertex[x[b]]
        arcs[s,t] += 1
        b==a+1 && (direct[(s,t)] = get(direct,(s,t),0)+1)
    end
    # Close the trail with one more arc from the last line to the first.
    arcs[vertex[x[n]],vertex[x[1]]] += 1
    total = big(1)
    for s in 1:v
        total *= factorial(big(sum(arcs[s,:])-1))
    end
    # Spanning trees toward the first vertex. A vertex whose arcs all lead to one
    # other vertex takes one of them in every tree, so it is merged into that
    # vertex first. A passage that a text repeats line by line then costs nothing.
    for s in 1:v
        arcs[s,s] = 0
    end
    alive = trues(v)
    queue = collect(2:v)
    while !isempty(queue)
        s = pop!(queue)
        alive[s] || continue
        targets = findall(!iszero,@view arcs[s,:])
        length(targets)==1 || continue
        t = only(targets)
        total *= arcs[s,t]
        alive[s] = false
        arcs[s,t] = 0
        for r in findall(!iszero,@view arcs[:,s])
            r==t || (arcs[r,t] += arcs[r,s])
            arcs[r,s] = 0
            r==1 || push!(queue,r)
        end
    end
    # The rest is the determinant of the Laplacian without the row and column of
    # the first vertex, by fraction-free elimination.
    rest = [s for s in 2:v if alive[s]]
    w = length(rest)
    m = BigInt[(s==t ? sum(@view arcs[s,:]) : -arcs[s,t]) for s in rest, t in rest]
    last = big(1)
    for k in 1:w
        pivot = findfirst(i->!iszero(m[i,k]),k:w)
        isnothing(pivot) && return big(0)
        if pivot>1
            m[[k,k+pivot-1],:] = m[[k+pivot-1,k],:]
            total = -total
        end
        for i in k+1:w, j in k+1:w
            m[i,j] = div(m[i,j]*m[k,k]-m[i,k]*m[k,j],last)
        end
        last = m[k,k]
    end
    total *= last
    for c in values(direct)
        total = div(total,factorial(big(c)))
    end
    total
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
