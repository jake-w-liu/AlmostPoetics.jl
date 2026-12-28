using AlmostPoetics

# This analysis requires neither a lexicon nor a melody.
lines=["我替你關燈","一杯水","我替你關燈","一扇窗","我替你關燈","門外","還有雪","我替你關燈"]
plan=returnplan(lines;labels=length.(lines))
println(plan.count," versions")
for i in plan.returns
    println(i," ← ",join(lines[predecessors(plan,i)]," / "))
end
alt=returnedit(plan,3,4)
println(join(lines[alt.order],"\n"))
