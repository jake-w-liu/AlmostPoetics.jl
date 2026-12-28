# A deliberately narrow writing style. Positions and durations are integer
# eighths up to the point where they enter the public quarter-note TSV.
const major_steps = (0, 2, 4, 5, 7, 9, 11)
tone(tonic, degree) = tonic + 12 * fld(degree-1, 7) + major_steps[mod1(degree,7)]
chordtone(d, root) = mod(d-root,7) in (0,2,4)
inbounds(x, range) = x isa Int && x in range

function planfields(record, required, optional, where)
    check(record isa AbstractDict, "expected table for $where")
    missing = setdiff(required,keys(record))
    extra = setdiff(keys(record),[required;optional])
    check(isempty(missing) && isempty(extra), "$where missing $missing, unrecognized $extra")
end

function planlayout(cfg)
    planfields(cfg,split("tonic range chords figures phrases"),String[],"plan")
    tonic, limits, chords = cfg["tonic"], cfg["range"], cfg["chords"]
    check(inbounds(tonic,0:127),"tonic must be a MIDI note")
    check(limits isa Vector && length(limits)==2 && all(k->inbounds(k,0:127),limits) &&
          first(limits)<last(limits),"invalid vocal range")
    check(chords isa Vector && !isempty(chords) && all(c->inbounds(c,1:7),chords),
          "supply one diatonic triad root per bar")
    figures, phrases = cfg["figures"], cfg["phrases"]
    check(figures isa AbstractDict && phrases isa Vector && !isempty(phrases),"invalid form")
    names = String[]
    starts = Int[]
    stop = -1
    for (i,p) in enumerate(phrases)
        planfields(p,["bar","figure","slot"],String[],"phrase $i")
        name = p["figure"]
        check(name isa String && !isempty(strip(name)) && all(isprint,name) && haskey(figures,name),"unknown figure in phrase $i")
        check(inbounds(p["bar"],eachindex(chords)) && inbounds(p["slot"],1:i),"bad bar or slot in phrase $i")
        f = figures[name]
        planfields(f,split("lengths contour"),split("pickup stress anchors cadence take"),name)
        lengths, shape = f["lengths"], f["contour"]
        # Short motifs bound the search depth. Longer sentences use two phrases.
        check(lengths isa Vector && 3<=length(lengths)<=16 && all(x->inbounds(x,1:32),lengths),
              "$name needs 3–16 note lengths of 1–32 eighths")
        n = length(lengths)
        check(shape isa String && length(shape)==n-1 && all(in("+-=?"),shape),"bad contour for $name")
        pickup = get(f,"pickup",0)
        check(inbounds(pickup,0:7), "invalid pickup in $name")
        check(inbounds(get(f,"take",1),1:typemax(Int)),"invalid take in $name")
        cadence = get(f,"cadence","open")
        check(cadence isa String && cadence in ("open","half","tonic"),"invalid cadence in $name")
        stress = get(f,"stress","?"^n)
        check(stress isa String && length(stress)==n && all(in("01?-"),stress) &&
              first(stress)!='-',"invalid stress or tie in $name")
        anchors = get(f,"anchors",Dict())
        # The full MIDI span fits within eleven major-scale octaves.
        check(anchors isa AbstractDict &&
              all(k isa AbstractString && k in string.(1:n) && inbounds(d,-74:75) for (k,d) in anchors),
              "invalid note index or scale degree in $name")
        start = 8*(p["bar"]-1) - pickup
        check(start>=0 && start>stop,"leave at least an eighth for breath before phrase $i")
        stop = start + sum(lengths)
        check(stop<=8*length(chords),"phrase $i extends past the chord plan")
        push!(starts,start)
        push!(names,name)
    end
    check(Set(names)==Set(keys(figures)),"unused figures")
    check(!allunique(names),"repeat at least one figure")
    check(get(figures[last(names)],"cadence","open")=="tonic","last phrase needs a tonic cadence")
    (;tonic, limits, chords, figures, phrases, names, starts)
end

# A note on a strong beat (including a syncopated sustain) must belong to
# every chord it covers. Short, weak passing and neighbor tones are the
# only exceptions. Check every appearance before selecting a shared figure.
function noteoptions(plan, f, starts)
    lengths = f["lengths"]
    offsets = cumsum(lengths) .- lengths
    anchors = get(f,"anchors",Dict())
    ending = get(f,"cadence","open")
    n = length(lengths)
    scale = [d for d in -74:75 if first(plan.limits)<=tone(plan.tonic,d)<=last(plan.limits)]
    root(t) = plan.chords[1+fld(t,8)]
    for s in starts
        t = s + offsets[end]
        if ending=="tonic"
            # A held note can change harmony between its attack and resolution.
            check(t%8==0 && root(t)==1 && root(t-1)==5 && root(s+offsets[end-1])==5,
                  "tonic cadence needs V to I on the downbeat at eighth $t")
        elseif ending=="half"
            check(root(t)==5 && t%4==0,"half cadence needs V on a strong beat at eighth $t")
        end
    end
    map(eachindex(lengths)) do i
        ons = starts .+ offsets[i]
        touched = unique([root(t+j) for t in ons for j in 0:lengths[i]-1])
        ornament = 1<i<n && lengths[i]==1 && all(isodd,ons)
        pool = Tuple{Int,Bool}[]
        for d in scale
            get(anchors,string(i),d)==d || continue
            if ending=="tonic"
                i==n && mod1(d,7)!=1 && continue
                i==n-1 && !(mod1(d,7) in (2,7)) && continue
            end
            stable = all(r->chordtone(d,r),touched)
            (stable || ornament) && push!(pool,(d,!stable))
        end
        pool
    end
end

function choosefigure(plan, name, budget)
    f = plan.figures[name]
    starts = plan.starts[findall(==(name),plan.names)]
    options = noteoptions(plan,f,starts)
    n = length(options)
    requested = get(f,"take",1)
    path = Int[]
    unstable = Bool[]
    solutions = Tuple{Int,Vector{Int}}[]
    visited = 0
    function search(cost)
        visited += 1
        check(visited<=budget,"search budget exhausted in $name. Narrow range or add anchors")
        i = length(path)+1
        if i>n
            length(unique(path))>=3 && push!(solutions,(cost,copy(path)))
            return
        end
        for (d,weak) in options[i]
            penalty = weak ? 1 : 0
            if i>1
                prev = last(path)
                step = d-prev
                dir = f["contour"][i-1]
                dir=='?' || dir==(step>0 ? '+' : step<0 ? '-' : '=') || continue
                gap = abs(tone(plan.tonic,d)-tone(plan.tonic,prev))
                gap<=5 || continue
                i==n && gap>=5 && continue
                if i==n && get(f,"cadence","open")=="tonic"
                    abs(step)==1 && !last(unstable) || continue
                end
                # Dissonant notes have stable neighbors a scale step away.
                if weak || last(unstable)
                    abs(step)==1 && !(weak && last(unstable)) || continue
                end
                if i>2
                    before = path[end-1]
                    prev==before==d && continue
                    if abs(tone(plan.tonic,prev)-tone(plan.tonic,before))>=5
                        step == -sign(prev-before) || continue
                    end
                end
                # Editorial preference for stepwise motion, then thirds.
                penalty += step==0 ? 2 : (abs(step)-1)^2
            end
            push!(path,d)
            push!(unstable,weak)
            search(cost+penalty)
            pop!(path)
            pop!(unstable)
        end
    end
    search(0)
    check(length(solutions)>=requested,
          "$name has $(length(solutions)) valid settings, requested take $requested")
    # Stable sorting preserves ascending degree order as a deterministic tie break.
    sort!(solutions;by=first,alg=Base.Sort.MergeSort)
    (;degrees=solutions[requested][2],count=length(solutions),take=requested)
end

"""
    buildmelody(config; budget=250_000)

Realize a TOML dictionary of major-key 4/4 figures and diatonic triads.
Return the parsed melody, its TSV, a note-by-note report and figure choices.
The budget limits visited prefixes per figure. Invalid or exhausted plans throw
an ArgumentError before anything is exported. See examples/compose.jl.
"""
function buildmelody(config::AbstractDict; budget=250_000)
    check(inbounds(budget,1:typemax(Int)),"expected a positive integer search budget")
    plan = planlayout(config)
    chosen = Dict(k=>choosefigure(plan,k,budget) for k in unique(plan.names))
    out, report = IOBuffer(), IOBuffer()
    println(out,melody_header)
    println(report,"phrase\tfigure\tbar\tbeat\tdegree\tmidi\ttriad_root\trole")
    prev = nothing
    for (i,p) in enumerate(plan.phrases)
        name = plan.names[i]
        f = plan.figures[name]
        t = plan.starts[i]
        seq = chosen[name].degrees
        stress = get(f,"stress","?"^length(seq))
        syllable = 0
        for (j,d) in enumerate(seq)
            k = tone(plan.tonic,d)
            check(isnothing(prev) || abs(prev-k)<=5,"leap exceeds a fourth before phrase $i note $j")
            prev = k
            syllable += stress[j]!='-'
            dur = f["lengths"][j]
            println(out,join((i,p["slot"],t/2,dur/2,k,syllable,stress[j]),'\t'))
            bar = 1+fld(t,8)
            r = plan.chords[bar]
            role = chordtone(d,r) ? "chord" : seq[j-1]==seq[j+1] ? "neighbor" : "passing"
            println(report,join((i,name,bar,t/2,d,k,r,role),'\t'))
            t += dur
        end
    end
    tsv = String(take!(out))
    (;melody=readmelody(IOBuffer(tsv)),tsv,report=String(take!(report)),figures=chosen)
end
