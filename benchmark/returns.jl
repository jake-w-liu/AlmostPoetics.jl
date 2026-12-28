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
