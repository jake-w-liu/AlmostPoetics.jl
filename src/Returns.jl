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

# Both counts need dense line identities, frequencies and return positions.
# Counting all orders does not require constructing the groups of movable runs.
function lineids(lines)
    Base.require_one_based_indexing(lines)
    n = length(lines)
    check(n>0, "empty sequence")
    check(all(s->s isa AbstractString && !isempty(strip(s)),lines) ||
          all(s->s isa Integer && !(s isa Bool) && s>0,lines),
          "lines must be nonblank strings or positive integer IDs")
    ids = Dict{eltype(lines),Int}()
    x,freq = Vector{Int}(undef,n),zeros(Int,n)
    returns = Int[]
    for i in eachindex(lines)
        id = get!(ids,lines[i],length(ids)+1)
        x[i] = id
        freq[id] += 1
        freq[id]>1 && push!(returns,i)
    end
    x,freq,returns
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
    x,freq,returns = lineids(lines)
    n = length(x)
    if isnothing(labels)
        mark = nothing
        index = Dict{NTuple{3,Int},Int}()
    else
        check(labels isa AbstractVector && length(labels)==n && !any(ismissing,labels),
              "provide one nonmissing label per line")
        Base.require_one_based_indexing(labels)
        keys = Dict{eltype(labels),Int}()
        mark = [get!(keys,labels[i],length(keys)+1) for i in eachindex(labels)]
        index = Dict{Tuple{Int,Int,Vector{Int}},Int}()
    end
    groups = Vector{UnitRange{Int}}[]
    groupat,runat = zeros(Int,n),fill(1:0,n)
    left = 1
    for right in 2:n
        (right==n || freq[x[right]]>1) || continue
        if right>left+1
            run = (left+1):(right-1)
            # Without labels, equal widths suffice. Avoid a vector of zeros per run.
            key = (x[left],x[right],isnothing(mark) ? length(run) : mark[run])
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
    k<=length(p.returns) && p.returns[k]==i || throw(ArgumentError("position $i is not a return"))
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
        j = from[i]
        # On a stretch with consecutive copies, the previous depth already
        # counts the whole matching suffix. Only rescan at a change of offset.
        if i>first(r) && from[i-1]==j-1
            depth[i] = same(i-1,j-1) ? 1 + (depth[i-1]::Int) : 0
        else
            d = 0
            while i-d>1 && j-d>1 && p.lines[order[i-d-1]]==p.lines[j-d-1] && same(i-d-1,j-d-1)
                d += 1
            end
            depth[i] = d
        end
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
    # On texts with many repeated lines, precompute ranks of the preceding
    # text. For arbitrary labels use == directly, including when it differs
    # from dictionary equality. For a sparse set of repetitions most lines
    # have only one available copy, so there is no need to sort contexts.
    if n-start>=256 && length(p.returns)>=div(n,4) &&
            (isnothing(between) || eltype(between)<:Integer)
        rankedcopies!(from,depth,new,x,between,start)
    else
        # A positive entry gives the sole position in the remaining source.
        # A negative entry indexes a group needing a choice among copies.
        position = zeros(Int,n)
        groups = Tuple{Vector{Int},Vector{Int}}[]
        for i in start:n
            j = position[x[i]]
            if j==0
                position[x[i]] = i
            elseif j>0
                push!(groups,(Int[],[j,i]))
                position[x[i]] = -length(groups)
            else
                push!(groups[-j][2],i)
            end
        end
        for i in start:n
            j = position[new[i]]
            if j<0
                push!(groups[-j][1],i)
            elseif i>start && position[new[i-1]]==j-1
                from[i] = j
                depth[i] = same(i-1,j-1) ? 1 + (depth[i-1]::Int) : 0
            else
                d = 0
                while i-d>1 && j-d>1 && new[i-d-1]==x[j-d-1] && same(i-d-1,j-d-1)
                    d += 1
                end
                from[i],depth[i] = j,d
            end
        end
        for (N,S) in groups
            left,right = pairlines!(from,depth,new,x,same,N,S,0)
            @assert isempty(left) && isempty(right)
        end
    end
    d = 0
    while new[n-d]==x[n-d] && same(n-d,n-d)
        d += 1
    end
    depth[n+1] = d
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
            for t in get!(Vector{Int},index,line)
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
        N,S = pairties!(from,depth,restN,restS,level)
    end
    N,S
end

# Rank the contexts ending at each position, with the nearest line first.
# Positions 1:n are in the source, n+1:2n in the new text. At each doubling
# the two halves give the rank of the longer context. Rank 0 marks the head
# of either text, so no comparison crosses from one text into the other.
function historyranks(x,new,between)
    n = length(x)
    lines = vcat(x,new)
    rank = if isnothing(between)
        lines
    else
        tags = Dict{eltype(between),Int}()
        marks = [get!(tags,m,length(tags)+1) for m in between]
        push!(marks,0)
        classes = Dict{Tuple{Int,Int},Int}()
        [get!(classes,(lines[i],marks[mod1(i,n)]),length(classes)+1) for i in eachindex(lines)]
    end
    ranks = [rank]
    width = 1
    keys = Vector{Tuple{Int,Int}}(undef,2n)
    while width<n
        for i in eachindex(rank)
            keys[i] = (rank[i],mod1(i,n)>width ? rank[i-width] : 0)
        end
        indices = sortperm(keys)
        next = similar(rank)
        classes = 0
        for (j,i) in enumerate(indices)
            (j==1 || keys[i]!=keys[indices[j-1]]) && (classes+=1)
            next[i] = classes
        end
        rank = next
        push!(ranks,rank)
        classes==2n && break
        width *= 2
    end
    lines,ranks
end

function agreement(ranks,n,i,j)
    d = 0
    room = min(mod1(i,n),mod1(j,n))-1
    for t in reverse(eachindex(ranks))
        width = 1 << (t-1)
        if d+width<=room && ranks[t][i-1-d]==ranks[t][j-1-d]
            d += width
        end
    end
    d
end

# With the contexts in rank order, all positions with k matching predecessors
# form an interval. Its depth is the least agreement between neighbours.
# Finish each deeper interval before joining it to a shallower one. At a tie
# collect the entire interval before assigning copies, including tied positions.
function rankedcopies!(from,depth,new,x,between,start)
    n = length(x)
    lines,ranks = historyranks(x,new,between)
    history = last(ranks)
    leaves = vcat(start:n,n+start:2n)
    sort!(leaves,by=i->(lines[i],mod1(i,n)==1 ? 0 : history[i-1]))
    stack = Tuple{Int,Vector{Int},Vector{Int}}[]
    a,b = Int[],Int[]
    for t in eachindex(leaves)
        i = leaves[t]
        push!(i>n ? a : b,mod1(i,n))
        d = t==length(leaves) || lines[i]!=lines[leaves[t+1]] ? -1 : agreement(ranks,n,i,leaves[t+1])
        while !isempty(stack) && last(stack)[1]>=d
            level,left,right = pop!(stack)
            length(left)>length(a) && ((a,left) = (left,a))
            length(right)>length(b) && ((b,right) = (right,b))
            append!(a,left)
            append!(b,right)
            if level>d && !isempty(a) && !isempty(b)
                a,b = pairties!(from,depth,a,b,level)
            end
        end
        if d>=0
            push!(stack,(d,a,b))
            a,b = Int[],Int[]
        else
            @assert isempty(a) && isempty(b)
        end
    end
end

# Prefer identical positions, then pair the remaining positions in order.
# Compact both sorted lists in place, keeping only unpaired positions.
function pairties!(from,depth,a,b,level)
    sort!(a)
    sort!(b)
    i,j,na,nb = 1,1,0,0
    while i<=length(a) || j<=length(b)
        if j>length(b) || (i<=length(a) && a[i]<b[j])
            na += 1
            a[na] = a[i]
            i += 1
        elseif i>length(a) || b[j]<a[i]
            nb += 1
            b[nb] = b[j]
            j += 1
        else
            from[a[i]],depth[a[i]] = a[i],level
            i += 1
            j += 1
        end
    end
    m = min(na,nb)
    for t in 1:m
        from[a[t]],depth[a[t]] = b[t],level
    end
    resize!(a,na)
    resize!(b,nb)
    deleteat!(a,1:m)
    deleteat!(b,1:m)
    a,b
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
    x,freq,returns = lineids(lines)
    isempty(returns) && return big(1)
    n = length(x)
    # If every line has only one possible successor, the starting line
    # determines the entire text. Reuse this space for the vertex map.
    vertex = zeros(Int,n)
    for i in 2:n
        successor = vertex[x[i-1]]
        if successor!=0 && successor!=x[i]
            fill!(vertex,0)
            break
        end
        vertex[x[i-1]] = x[i]
        i==n && return big(1)
    end
    # Give each repeated line and both endpoints a vertex in order of appearance.
    vertex[x[1]] = 1
    v = 1
    for id in x
        if vertex[id]==0 && (freq[id]>1 || id==x[n])
            v += 1
            vertex[id] = v
        end
    end
    degree = zeros(Int,v)
    direct = Dict{Tuple{Int,Int},Int}()
    # Self-loops count towards the outdegree, but cannot enter a tree.
    arcs = [Dict{Int,Int}() for _ in 1:v]
    incoming = [Int[] for _ in 1:v]
    a,s = 1,1
    for b in 2:n+1
        t = b>n ? 1 : vertex[x[b]]      # the final arc closes the trail
        t==0 && continue
        degree[s] += 1
        if s!=t
            k = get(arcs[s],t,0)
            k==0 && push!(incoming[t],s)
            arcs[s][t] = k+1
        end
        if b==a+1 && b<=n
            direct[(s,t)] = get(direct,(s,t),0)+1
        end
        a,s = b,t
    end
    total = big(1)
    for d in degree
        d>2 && (total *= factorial(big(d-1)))
    end
    # Each tree towards vertex 1 must choose one outgoing arc at s.
    # With only one target t the choice contributes its multiplicity.
    # Merge s into t, updating only the rows that led to s.
    queue = [i for i in 2:v if length(arcs[i])==1]
    while !isempty(queue)
        i = pop!(queue)
        t,c = only(arcs[i])
        c>1 && (total *= c)
        empty!(arcs[i])
        for r in incoming[i]
            old = length(arcs[r])
            old==0 && continue                   # already contracted into i
            k = pop!(arcs[r],i)
            if r!=t
                weight = get(arcs[r],t,0)
                weight==0 && push!(incoming[t],r)
                arcs[r][t] = weight+k
            end
            r!=1 && old>1 && length(arcs[r])==1 && push!(queue,r)
        end
    end
    # Only the uncontracted vertices need a dense Laplacian minor.
    rest = [i for i in 2:v if !isempty(arcs[i])]
    w = length(rest)
    m = BigInt[i==j ? sum(values(arcs[i])) : -get(arcs[i],j,0) for i in rest, j in rest]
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
        c>1 && (total = div(total,factorial(big(c))))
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
