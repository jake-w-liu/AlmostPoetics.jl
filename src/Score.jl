function requirestress(s)
    requirecomplete(s)
    check(stressbased(s.language),
          "this alignment needs stress. For Mandarin or Japanese use scorecard(io, brief, scans)")
end

"""Map all ordered notes to consecutive English syllables by dynamic programming.
strengths are accent weights in [0,1]. Each syllable starts on a distinct
note. Up to maxhold notes can share that syllable, including the attack.
A tie favors a fresh attack at the end. Rests belong in the caller's timing."""
function alignnotes(s::Scan,strengths::AbstractVector;maxhold::Int=3)
    requirestress(s)
    m,n = length(s.units),length(strengths)
    check(maxhold>=1 && n>=m && cld(n,m)<=maxhold,"cannot fit $m syllables to $n notes")
    a = [unitvalue(x,"note strength") for x in strengths]
    # A prefix of i syllables uses i attacks plus h holds. There are only
    # n-m holds in the entire line. Keep the previous row of costs and
    # the chosen length of each reachable transition for backtracking.
    holds = n-m
    room = min(holds,maxhold-1)
    # The lower bound counts holds that cannot fit in the suffix. The
    # upper bound counts what this prefix can use, including all its holds.
    low(i) = max(0,holds-(m-i)*room)
    high(i) = min(holds,i*room)
    # Either the total number of holds or the total remaining capacity
    # bounds the range of feasible prefix counts. Only one state ends at n.
    width = 1+min(holds,m*room-holds)
    prev = Vector{Float64}(undef,width)
    row = similar(prev)
    parent = Matrix{Int}(undef,width,m)
    prev[1] = 0
    for i in 1:m
        accented = s.units[i].stress>0
        lo = low(i)
        for h in lo:high(i)
            j = i+h
            best = Inf
            for k in max(1,h+1-high(i-1)):min(maxhold,h+1-low(i-1))
                mismatch = accented ? 1-a[j-k+1] : a[j-k+1]
                loss = prev[h-k+2-low(i-1)] + mismatch + (k-1)*(accented ? 0.10 : 0.65)
                # Two additions per syllable can round equal paths differently.
                # Keep the shorter final hold when costs differ only by roundoff.
                if loss<best && !isapprox(loss,best; rtol=2i*eps(Float64))
                    best = loss
                    parent[h-lo+1,i] = k
                end
            end
            row[h-lo+1] = best
        end
        prev,row = row,prev
    end
    ids = zeros(Int,n)
    j = n
    for i in m:-1:1
        k = parent[j-i+1-low(i),i]
        ids[j-k+1:j] .= i
        j -= k
    end
    (syllable=ids,attack=[true;diff(ids).!=0],loss=prev[1])
end

# Two bars with a final eighth reserved for breath. Pick exactly one onset
# per syllable. Odd grid indices are beats. Beat 1 is preferred, but a
# pickup may land on its second eighth while the stressed word hits beat 2.
function phrasing(s::Scan)
    requirestress(s)
    m = length(s.units)
    grid = 15
    check(m<=grid,"phrase exceeds two-bar grid")
    cost = fill(Inf,m,grid)
    pred = zeros(Int,m,grid)
    ideal = min(2.5,14/m)
    for i in 1:m, t in i:grid
        weight = t%4==1 ? 1.0 : isodd(t) ? 0.8 : 0.1
        accent = s.units[i].stress>0
        loss = accent ? 1-weight : weight
        if i==1
            cost[1,t] = loss + 0.18*(t-1)^2
        else
            for u in i-1:t-1
                d = t-u
                duration = s.units[i-1].stress>0 ? 0.40*max(0,2-d) : 0.68*max(0,d-1) + (i==2 ? 0.40*max(0,d-1) : 0.0)
                v = cost[i-1,u]+loss+0.21*(d-ideal)^2+duration
                if v<cost[i,t]
                    cost[i,t],pred[i,t] = v,u
                end
            end
        end
    end
    t = argmin(cost[end,:].+0.24.*((1:grid).-13).^2)
    onsets = zeros(Int,m)
    for i in m:-1:1
        onsets[i] = t-1
        t = pred[i,t]
    end
    onsets
end

"""Write a two-bar phrase map in eighth notes. A 1 in review marks a
stress/beat mismatch. Each entry gives the following silence in eighths."""
function scorecard(io::IO,scans::AbstractVector{Scan})
    check(!isempty(scans),"empty score")
    grids = phrasing.(scans)
    println(io,"line\tword\ttoken\tpart\tphones\tstress\tonset\tlength\treview\tbreath")
    for (i,(s,starts)) in enumerate(zip(scans,grids))
        for (j,u) in enumerate(s.units)
            start = starts[j]
            stop = j<length(starts) ? starts[j+1] : 15
            bad = (u.stress>0) != iseven(start)
            println(io,join((i,u.word,u.token,u.part,u.phones,u.stress,start,stop-start,
                             Int(bad),j==length(starts) ? 1 : 0),'\t'))
        end
    end
    nothing
end

"""Write the selected annotations, preserving editorial evidence separately from lyrics."""
function songreport(io::IO,b::Brief,p::Path)
    statistics(b,p)
    marker = feature(first(p.lines).scan.language)
    println(io,"slot\tid\ttext\t$(countname(first(p.lines).scan.language))\t$marker\trime\tmotif\tmood\ttheme\tjump\treason")
    for (i,c) in enumerate(p.lines)
        s = c.scan
        j = i==1 ? "" : string(round(jump(p.lines[i-1].image,c.image);digits=4))
        println(io,join((i,c.id,s.text,s.count,join(readinglabel.(s.units)),
                         join(s.rime," "),c.motif,join(c.mood,","),c.theme,j,c.reason),'\t'))
    end
    nothing
end

# A manuscript can list unique lines or include performed repetitions. Check
# every repetition before using the first reading for the slot.
function slotlines(b::Brief, scans)
    n = length(b.scheme)
    order = isnothing(b.melody) ? (1:n) : b.melody.slots
    check(length(scans) in (n,length(order)),
          "expected $n unique lines or $(length(order)) performed lines")
    lines = Scan[]
    for (i,s) in enumerate(scans)
        slot = length(scans)==n ? i : order[i]
        requirecomplete(s)
        check(fits(b,slot,s),
              "line $i fails slot $slot ($(requirements(b,slot,s.language))) or forbidden text")
        if slot>length(lines)
            push!(lines,s)
        else
            prev = lines[slot]
            check(prev.words==s.words && prev.units==s.units,
                  "performed line $i changes words or pronunciation on repeat of slot $slot")
        end
    end
    lines
end

"""
    scorecard(io, brief, scans)

Underlay one line per lyric slot or a manuscript including the repeats.
A melody keeps its original onsets, pitches, note lengths, rests and holds.
With exact counts alone the table lists syllables without inventing timing.
Range-only English briefs retain the two-bar scorecard. Mandarin briefs
without notes list the pinyin and lexical tone of each sung character.
"""
function scorecard(io::IO,b::Brief,scans::AbstractVector{Scan})
    check(!isempty(scans),"empty score")
    lang = first(scans).language
    check(all(s->s.language==lang,scans),"expected one language per manuscript")
    checklanguage(b,lang)
    if isnothing(b.counts) && stressbased(lang)
        # A legacy range-only manuscript can include extra refrains. With no
        # positional stress templates all slots share the same constraints.
        if all(isempty,b.stress)
            check(all(s->fits(b,1,requirecomplete(s)),scans),
                  "manuscript syllable count outside brief range or forbidden text")
        else
            slotlines(b,scans)
        end
        return scorecard(io,scans)
    end
    lines = slotlines(b,scans)
    fields = lang==:mandarin ? "pinyin\ttone" : lang==:japanese ? "kana" : "phones\tstress"
    unitname = lang==:japanese ? "mora" : "syllable"
    output(u) = lang==:japanese ? (u.phones,) : (u.phones,prosody(u))
    if isnothing(b.melody)
        println(io,"slot\t$unitname\tword\ttoken\tpart\t$fields")
        for (slot,s) in enumerate(lines), (i,u) in enumerate(s.units)
            println(io,join((slot,i,u.word,u.token,u.part,output(u)...),'\t'))
        end
        return
    end
    println(io,"phrase\tslot\tbeat\tduration\tmidi\t$unitname\tattack\tword\ttoken\tpart\t$fields")
    for note in b.melody.notes
        u = lines[note.slot].units[note.syllable]
        println(io,join((note.phrase,note.slot,note.beat,note.duration,note.midi,
                         note.syllable,Int(note.stress!='-'),u.word,u.token,u.part,
                         output(u)...),'\t'))
    end
    nothing
end
