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
    # Vertices are original run ends. Each arc points to the requested donor.
    dest = Dict{Int,Int}()
    used = Dict{Int,Int}()
    assigned = zeros(Int,length(p.groups))
    completions = p.count
    feasible = true
    for request in requests
        check(request isa Pair{Int,Int},"expected a pair of Int indices")
        i,s = request
        g = returngroup(p,i)
        check(1<=s<=length(p.lines),"invalid source position $s")
        if g==0
            feasible &= s==i-1
        elseif s==length(p.lines) || p.groupat[s+1]!=g
            feasible = false
        elseif haskey(dest,i-1) || haskey(used,s)
            feasible &= get(dest,i-1,0)==s
        else
            dest[i-1] = s
            used[s] = i-1
            assigned[g] += 1
        end
    end
    feasible || return nothing
    # Repeated division of a large factorial dominates dense assignments.
    # Keep the sparse case proportional to the number of requested donors.
    if length(used)<=16
        for (g,n) in enumerate(assigned), j in 0:n-1
            completions = div(completions,length(p.groups[g])-j)
        end
    else
        completions = big(1)
        for (g,n) in enumerate(assigned)
            free = length(p.groups[g])-n
            free>1 && (completions *= factorial(big(free)))
        end
    end
    # Each open path has a free terminal and one unused starting block.
    # Close it on itself. All bijections of terminals to starts are minimal.
    paths = zeros(Int,length(p.groups))
    for start in keys(dest)
        haskey(used,start) && continue
        stop = start
        while haskey(dest,stop)
            stop = dest[stop]
        end
        paths[p.groupat[start+1]] += 1
        used[start] = stop
    end
    order = collect(eachindex(p.lines))
    changed = 0
    for (source,target) in used
        target==source && continue
        run = p.runat[target+1]
        order[run] = p.runat[source+1]
        changed += length(run)
    end
    minima = big(1)
    for n in paths
        n>1 && (minima *= factorial(big(n)))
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
    linkorders(plan, links; target=nothing, budget=250_000)

Keep the undirected link graph exactly. Count all surviving orders, and for
each *alternative* (return, donor) report its minimum cost in `options`.
`witness` is one least-change order changing a lead-in or `nothing` if none
exists. Set `target = i => j` for a witness specifically placing source j
before return i. An infeasible target gives `nothing` for the witness. The
count and costs still cover all legal orders. The original lead-in is allowed.
Search is exact, potentially factorial. The limit counts candidate
run placements. Exceeding it raises an error, never a partial answer.
"""
function linkorders(p::ReturnPlan,links;target=nothing,budget=250_000)
    if !isnothing(target)
        check(target isa Pair{Int,Int},"expected target = return => source")
        returngroup(p,first(target))
        check(1<=last(target)<=length(p.lines),"invalid source position")
    end
    searchgraph(p,linkgraph(p,links,budget),target,budget,nothing)
end

"""
    linkassignment(plan, links, requests; budget=250_000)

Impose every requested return => source pair simultaneously while preserving
the entire undirected graph of rhyme partners. As in `returnassignment`, the
result gives a minimum-change index `order`, the number of positions `changed`,
the exact number of `completions` and the number of `minima`. An impossible
combination gives `nothing`. Duplicate requests are allowed. Invalid indices,
malformed links and exhausted budgets raise errors. With no links the direct
assignment calculation suffices. Otherwise the placement budget applies to
the exact search, which can take factorial time.
"""
function linkassignment(p::ReturnPlan,links,requests;budget=250_000)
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
    isnothing(unconstrained) && return nothing
    all(isempty,graph) && return unconstrained
    required = Dict(i-1=>s for (i,s) in pairs)
    searchgraph(p,graph,nothing,budget,required)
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

function searchgraph(p,graph,target,budget,required)
    slots = [r for group in p.groups if length(group)>1 for r in group]
    # Put strongly constrained runs first. Unassigned destinations map to 0.
    sort!(slots;by=r->-sum(i->length(graph[i]),r))
    order = collect(eachindex(p.lines))
    for r in slots
        order[r] .= 0
    end
    used = falses(length(order))
    choices = zeros(Int,length(slots))
    options = Dict{Tuple{Int,Int},Int}()
    n = length(slots)
    count = big(0)
    minima = big(0)
    best = length(order)+1
    witness = nothing
    attempts = changed = 0
    # Explicit stack, one level per movable slot. A bijection that carries
    # each edge to an edge is onto the finite edge set. Nonedges need no scan.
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
            for i in p.returns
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
        if attempts>=budget
            name = isnothing(required) ? "linkorders" : "linkassignment"
            throw(ArgumentError("$name exceeded $budget candidate placements"))
        end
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
        all(i->length(graph[i])==length(graph[order[i]]) &&
               all(j->order[j]==0 || order[j] in graph[order[i]],graph[i]),r) && (depth+=1)
    end
    if !isnothing(required)
        return isnothing(witness) ? nothing :
               (order=witness,changed=best,completions=count,minima=minima)
    end
    (;count,options,witness,attempts)
end
