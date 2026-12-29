"""
    returnassignment(plan, requests)

For each pair `return_position => predecessor_source_position`, impose the
requested lead-in. Return one minimum-change `order`, the number of positions
`changed`, the exact number of legal `completions` and the number of `minima`.
Incompatible requests give `nothing`. Malformed indices and non-returns raise
ArgumentError. Duplicate requests agree or conflict just as separate constraints
would. The empty assignment admits every legal order.
"""
function returnassignment(p::ReturnPlan, requests)
    check(applicable(iterate,requests),"expected an iterable of return => source pairs")
    n = length(p.lines)
    # A requested arc points from a gap's last position to its donor's.
    # Keep requested gaps separate from donors, including requests for a
    # gap to retain its current passage. Store the arcs in the output vector.
    order = taken = requested = assigned = nothing
    feasible = true
    count = 0
    for request in requests
        check(request isa Pair{Int,Int},"expected a pair of Int indices")
        i,s = request
        g = returngroup(p,i)
        1<=s<=n || throw(ArgumentError("invalid source position $s"))
        # Validate every request, even after the first conflict. Fully fixed
        # positions and groups of size one impose no new constraint.
        feasible || continue
        if g==0 || length(p.groups[g])==1
            feasible = s==i-1
            continue
        elseif s==n || p.groupat[s+1]!=g
            feasible = false
            continue
        end
        if isnothing(order)
            order = collect(1:n)
            taken = falses(n)
            requested = falses(n)
            assigned = zeros(Int,length(p.groups))
        end
        if requested[i-1] || taken[s]
            feasible = requested[i-1] && order[i-1]==s
        else
            order[i-1] = s
            taken[s] = true
            requested[i-1] = true
            assigned[g] += 1
            count += 1
        end
    end
    feasible || return nothing
    if isnothing(order)
        return (;order=collect(1:n),changed=0,completions=p.count,minima=big(1))
    end
    completions = p.count
    if count<=16
        for (g,k) in enumerate(assigned), j in 0:k-1
            completions = div(completions,length(p.groups[g])-j)
        end
    else
        completions = big(1)
        for (g,k) in enumerate(assigned)
            free = length(p.groups[g])-k
            free>1 && (completions *= factorial(big(free)))
        end
    end
    # Close each open path on itself. The free ends of all paths within
    # a group can also be paired by any bijection at the same minimum cost.
    paths = fill!(assigned,0)
    i = findfirst(requested)
    while !isnothing(i)
        if !taken[i]
            stop = i
            while requested[stop]
                stop = order[stop]
            end
            paths[p.groupat[i+1]] += 1
            order[stop] = i
            requested[stop] = true
        end
        i = findnext(requested,i+1)
    end
    changed = 0
    i = findfirst(requested)
    while !isnothing(i)
        source = order[i]
        if source!=i
            run = p.runat[i+1]
            order[run] = p.runat[source+1]
            changed += length(run)
        end
        i = findnext(requested,i+1)
    end
    minima = big(1)
    for k in paths
        k>1 && (minima *= factorial(big(k)))
    end
    (;order,changed,completions,minima)
end

"""
    linkretention(plan, links; independent=false)

Treat each pair of distinct one-based positions as an undirected link. Under
uniform legal orders, compute the exact probability of still finding a link
at each original pair, and the expected number lost. Links move with their
source positions. Input may contain pairs or 2-tuples. Duplicates are ignored.
The diagnostic `independent=true` draws a donor separately at each endpoint,
ignoring both shared runs and sampling without replacement. Such draws can
be impossible as joint edits.
"""
function linkretention(p::ReturnPlan, links; independent::Bool=false)
    check(applicable(iterate,links),"expected an iterable of position pairs")
    n = length(p.lines)
    # Negative class IDs give each fixed position a separate singleton class.
    classes = collect(-1:-1:-n)
    slots = zeros(Int,n)
    offsets = zeros(Int,n)
    widths = ones(Int,n)
    for (g,runs) in enumerate(p.groups), (slot,run) in enumerate(runs), (k,i) in enumerate(run)
        classes[i],slots[i],offsets[i],widths[i] = g,slot,k,length(runs)
    end
    function key(i,j)
        tied = !independent && classes[i]==classes[j] && slots[i]==slots[j]
        (classes[i],offsets[i],classes[j],offsets[j],Int(tied))
    end
    counts = Dict{NTuple{5,Int},Int}()
    edges = Set{Tuple{Int,Int}}()
    for e in links
        check(e isa Union{Pair{Int,Int},Tuple{Int,Int}},"expected pairs of Int positions")
        i,j = e
        check(1<=i<=n && 1<=j<=n && i!=j,"link must have two distinct valid positions")
        edge = minmax(i,j)
        edge in edges && continue
        push!(edges,edge)
        # Directed counts also cover interchangeable endpoints of one type.
        for k in (key(i,j),key(j,i))
            counts[k] = get(counts,k,0)+1
        end
    end
    retention = Dict{Tuple{Int,Int},Rational{BigInt}}()
    lost = big(0)//1
    for (i,j) in edges
        same = !independent && classes[i]==classes[j]
        choices = same ? (slots[i]==slots[j] ? 1 : widths[j]-1) : widths[j]
        prob = counts[key(i,j)] // (big(widths[i])*choices)
        retention[i,j] = prob
        lost += 1-prob
    end
    (;retention,lost)
end

"""
    linkskept(plan, links, order; copies=:shared)

Test whether the text `plan.lines[order]` keeps every link. A link between two
positions says that the lines standing there rhyme. The text keeps it if the two
lines that now stand at these positions are again a pair that the source links.
A repeated line is the same line wherever it stands, so with `copies=:shared` a
link recorded at one of its copies holds for all of them. `copies=:fixed` ties
each copy to its own position and can reject a text whose rhymes are intact.
Only the links are tested, not the other conditions on a legal order.
"""
function linkskept(p::ReturnPlan,links,order;copies::Symbol=:shared)
    graph = linkgraph(p,links,1)
    check(order isa AbstractVector{Int} && length(order)==length(p.lines) && isperm(order),
          "expected a permutation of the positions")
    key,partners = linkpartners(p,graph,copies)
    all(i->all(j->(key[order[i]],key[order[j]]) in partners,graph[i]),eachindex(graph))
end

"""
    linkorders(plan, links; target=nothing, budget=250_000, copies=:shared)

Count the legal orders whose text keeps every link, as `linkskept` defines it,
and for each *alternative* (return, donor) report its minimum cost in `options`.
`witness` is one least-change order changing a lead-in or `nothing` if none
exists. Set `target = i => j` for a witness specifically placing source j
before return i. An infeasible target gives `nothing` for the witness. The
count and costs still cover all legal orders. The original lead-in is allowed.
Groups of runs that no link connects are searched separately, and a group
without links is counted in closed form. The search within one connected part
is exact and can take factorial time. The limit counts candidate run
placements. Exceeding it raises an error, never a partial answer.
"""
function linkorders(p::ReturnPlan,links;target=nothing,budget=250_000,copies::Symbol=:shared)
    if !isnothing(target)
        check(target isa Pair{Int,Int},"expected target = return => source")
        returngroup(p,first(target))
        check(1<=last(target)<=length(p.lines),"invalid source position")
    end
    searchgraph(p,linkgraph(p,links,budget),target,budget,nothing,copies)
end

"""
    linkassignment(plan, links, requests; budget=250_000, copies=:shared)

Impose every requested return => source pair simultaneously while the text
keeps every link, as `linkskept` defines it. As in `returnassignment`, the
result gives a minimum-change index `order`, the number of positions `changed`,
the exact number of `completions` and the number of `minima`. An impossible
combination gives `nothing`. Duplicate requests are allowed. Invalid indices,
malformed links and exhausted budgets raise errors. With no links the direct
assignment calculation suffices. Otherwise the placement budget applies to
the exact search, which can take factorial time within one connected part.
"""
function linkassignment(p::ReturnPlan,links,requests;budget=250_000,copies::Symbol=:shared)
    check(applicable(iterate,requests),"expected an iterable of return => source pairs")
    # Consume generators once. Validate every request, including a trailing
    # malformed request after an earlier conflict.
    pairs = Pair{Int,Int}[]
    for req in requests
        check(req isa Pair{Int,Int},"expected a pair of Int indices")
        push!(pairs,req)
    end
    unconstrained = returnassignment(p,pairs)
    graph = linkgraph(p,links,budget)
    check(copies in (:shared,:fixed),"copies must be :shared or :fixed")
    isnothing(unconstrained) && return nothing
    all(isempty,graph) && return unconstrained
    searchgraph(p,graph,nothing,budget,pairs,copies)
end

function linkgraph(p,links,budget)
    check(budget isa Int && budget>0,"expected a positive Int placement budget")
    # The set of validated edges includes those whose probability is one.
    graph = [Set{Int}() for _ in p.lines]
    for (i,j) in keys(linkretention(p,links).retention)
        push!(graph[i],j)
        push!(graph[j],i)
    end
    graph
end

# Two lines are partners if the source links them. With shared copies a line is
# named by its identity, so every copy of a repeated line carries the partners
# of all copies. With fixed copies a line is named by its position.
function linkpartners(p,graph,copies)
    check(copies in (:shared,:fixed),"copies must be :shared or :fixed")
    key = copies===:shared ? p.lines : collect(eachindex(p.lines))
    partners = Set{Tuple{Int,Int}}()
    for i in eachindex(graph), j in graph[i]
        push!(partners,(key[i],key[j]))
    end
    key,partners
end

function searchgraph(p,graph,target,budget,requests,copies)
    n = length(p.lines)
    key,partners = linkpartners(p,graph,copies)
    # Only groups with several runs can move. A link constrains at most two of
    # them, so groups that no link joins can be searched one after the other.
    home = zeros(Int,n)
    for (g,runs) in enumerate(p.groups)
        length(runs)>1 || continue
        for r in runs
            home[r] .= g
        end
    end
    parent = collect(eachindex(p.groups))
    function root(g)
        while parent[g]!=g
            g = parent[g] = parent[parent[g]]
        end
        g
    end
    linked = falses(length(p.groups))
    for i in 1:n, j in graph[i]
        a,b = home[i],home[j]
        a==0 && continue
        linked[a] = true
        b==0 || root(a)==root(b) || (parent[root(a)] = root(b))
    end
    parts = Dict{Int,Vector{Int}}()
    for g in eachindex(p.groups)
        length(p.groups[g])>1 && push!(get!(parts,root(g),Int[]),g)
    end
    required = isnothing(requests) ? nothing : Dict(i-1=>s for (i,s) in requests)
    order = collect(1:n)
    count = big(1)
    minima = big(1)
    options = Dict{Tuple{Int,Int},Int}()
    witness = nothing
    best = n+1
    attempts = changed = 0
    aim = isnothing(target) ? 0 : home[first(target)-1]
    if !isnothing(target) && aim==0
        # A return behind a fixed line keeps its lead-in in every legal order.
        last(target)==first(target)-1 && (witness = collect(1:n); best = 0)
    end
    for k in sort!(collect(keys(parts)))
        groups = parts[k]
        g = first(groups)
        if length(groups)==1 && !linked[g]
            # No link touches this group, so the closed forms of the unlinked case hold.
            runs = p.groups[g]
            if isnothing(required)
                count *= factorial(big(length(runs)))
                for r in runs
                    i = last(r)+1
                    insorted(i,p.returns) || continue
                    for d in runs
                        d==r && continue
                        options[i,last(d)] = 2 * length(r)
                        if isnothing(target) && 2 * length(r)<best
                            best = 2 * length(r)
                            witness = returnedit(p,i,last(d)).order
                        end
                    end
                end
                if aim==g
                    i,s = target
                    if s==i-1
                        witness = collect(1:n); best = 0
                    elseif 1<=s<n && p.groupat[s+1]==g
                        witness = returnedit(p,i,s).order
                    end
                end
            else
                part = returnassignment(p,[i=>s for (i,s) in requests if p.groupat[i]==g])
                count *= div(part.completions,div(p.count,factorial(big(length(runs)))))
                minima *= part.minima
                changed += part.changed
                for r in runs
                    order[r] = part.order[r]
                end
            end
            continue
        end
        slots = [r for h in groups for r in p.groups[h]]
        found = searchpart!(order,p,graph,key,partners,slots,target,budget-attempts,required,copies===:fixed,
                            (isnothing(requests) ? "linkorders" : "linkassignment")*" exceeded $budget candidate placements")
        attempts += found.attempts
        count *= found.count
        if isnothing(required)
            merge!(options,found.options)
            if !isnothing(found.witness) && (isnothing(target) ? found.best<best : aim in groups)
                best,witness = found.best,found.witness
            end
        else
            found.count==0 && return nothing
            minima *= found.minima
            changed += found.best
            for r in slots
                order[r] = found.witness[r]
            end
        end
    end
    isnothing(required) || return (;order,changed,completions=count,minima)
    (;count,options,witness,attempts)
end

# Exhaustive search over the runs of one connected part. All other positions
# keep their own lines, and `order` is returned to the identity at the end.
function searchpart!(order,p,graph,key,partners,slots,target,budget,required,degrees,message)
    # Put strongly constrained runs first. Unassigned destinations map to 0.
    sort!(slots;by=r->-sum(i->length(graph[i]),r))
    for r in slots
        order[r] .= 0
    end
    used = falses(length(order))
    choices = zeros(Int,length(slots))
    options = Dict{Tuple{Int,Int},Int}()
    returns = [last(r)+1 for r in slots if insorted(last(r)+1,p.returns)]
    n = length(slots)
    count = big(0)
    minima = big(0)
    best = length(order)+1
    witness = nothing
    attempts = changed = 0
    # Explicit stack, one level per movable slot.
    depth = 1
    while depth>0
        if depth==n+1
            count += 1
            if !isnothing(required)
                if changed<best
                    witness = copy(order)
                    best = changed
                    minima = big(1)
                elseif changed==best
                    minima += 1
                end
                depth -= 1
                continue
            end
            for i in returns
                j = order[i-1]
                j==i-1 && continue
                options[i,j] = min(get(options,(i,j),changed),changed)
                if isnothing(target) && changed<best
                    best = changed
                    witness = copy(order)
                end
            end
            if !isnothing(target) && changed<best && order[first(target)-1]==last(target)
                best = changed
                witness = copy(order)
            end
            depth -= 1
            continue
        end
        r = slots[depth]
        runs = p.groups[p.groupat[last(r)+1]]
        if order[first(r)]!=0
            used[order[first(r)]] = false
            order[first(r)]!=first(r) && (changed-=length(r))
            order[r] .= 0
        end
        k = choices[depth]+1
        while k<=length(runs) && used[first(runs[k])]
            k += 1
        end
        if k>length(runs)
            choices[depth] = 0
            depth -= 1
            continue
        end
        attempts>=budget && throw(ArgumentError(message))
        attempts += 1
        choices[depth] = k
        donor = runs[k]
        # A request constrains the last position of a run. Fixed positions
        # and runs in singleton groups were verified by returnassignment.
        if !isnothing(required) && get(required,last(r),last(donor)) != last(donor)
            continue
        end
        order[r] = donor
        used[first(donor)] = true
        r!=donor && (changed+=length(r))
        # Fixed copies make a legal order a bijection that carries each link to
        # a link, so the number of partners must agree as well.
        all(i->(!degrees || length(graph[i])==length(graph[order[i]])) &&
               all(j->order[j]==0 || (key[order[i]],key[order[j]]) in partners,graph[i]),r) && (depth+=1)
    end
    for r in slots
        order[r] = r
    end
    (;count,options,witness,best,minima,attempts)
end
