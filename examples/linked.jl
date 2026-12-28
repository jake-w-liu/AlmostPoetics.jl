using AlmostPoetics

# Two repeated lines frame two pairs of alternatives. A solitary exchange
# detaches "stone" from "alone". A coordinated one preserves the pair.
lines = ["Across the bay", "a pocket full of stone", "I hear you say",
         "the ferries drift home alone", "Across the bay", "a pocket full of sand",
         "I hear you say", "the tide redraws the land", "Across the bay"]
p = returnplan(lines; labels=length.(tokenize.(lines)))
edges = [(2,4), (6,8)]
linked = linkorders(p,edges)
@assert p.count==4 && linked.count==2
@assert linked.options[5,8]==4 && returnedit(p,5,8).changed==2
@assert returnassignment(p,[5=>8,7=>2]).order == linked.witness
@assert linkretention(p,edges).lost==1
println("Original and linked alternative")
for (i,j) in enumerate(linked.witness)
    println(i==j ? "  " : "* ",rpad(lines[i],26)," | ",lines[j])
end

# Keeping the first pair together leaves exactly one way to move both.
joint = linkassignment(p,edges,[5=>8,7=>2])
@assert joint.completions == joint.minima == 1 && joint.changed == 4
# Retaining the second pair's first line contradicts moving its partner.
@assert isnothing(linkassignment(p,edges,[5=>8,7=>6]))
