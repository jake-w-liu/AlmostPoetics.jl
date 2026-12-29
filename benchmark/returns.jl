# Run julia --startup-file=no --project=. benchmark/returns.jl
# Minimum of four warmed trials, plus one separate allocation sample per call.
using AlmostPoetics

function measure(f,operation,m)
    f()
    elapsed = minimum(@elapsed(f()) for _ in 1:4)
    println(join((operation,m,elapsed,@allocated(f())),'\t'))
end

function bench(m)
    z=ones(Int,2*m+1)
    z[2:2:end].=2:m+1
    plan=returnplan(z)
    @assert plan.count==factorial(big(m))
    measure(()->returnplan(z),"plan",m)
    measure(()->returnedit(plan,3,4),"edit",m)
    measure(()->predecessors(plan,3),"support",m)
    # Near match at every possible overlap length. No suffix can match.
    x=["a"^(m-1)*"b","a"^m]
    @assert isempty(relaylinks(x;unit=:character))
    measure(()->relaylinks(x;unit=:character),"relay",m)
end
println("operation\tsize\tseconds\tbytes")
foreach(bench,(1000,5000))

# An early exchange followed by a long run of repeated lines, and a passage
# that repeats verbatim. Record wall time and allocated bytes separately.
function repetitions(n)
    x=ones(Int,n)
    x[2]=2
    p=returnplan(x)
    order=collect(1:n)
    order[2],order[3]=3,2
    measure(()->linedepths(p,order),"repeated",n)
    x[4]=3
    q=returnplan(x)
    @assert linedepths(q,2,4).depth[end]==n-4
    measure(()->linedepths(q,2,4),"whole",n)
    y=repeat(1:div(n,2),2)
    @assert pairorders(y)==1
    measure(()->pairorders(y),"forced",n)
end
foreach(repetitions,(1000,4000))
