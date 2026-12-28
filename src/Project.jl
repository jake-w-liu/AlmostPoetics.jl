# A project is declarative. Resolve all inputs from its directory once and hash
# the bytes actually parsed. No executable content or user-supplied output names.
const projectfields = Set(split("format language provider manuscript dictionary overlay preferred readings labels edit brief melody pool pool_readings top beam budget"))
const projectlanguages = ("english","mandarin","japanese","german")

function projecttext(path, role, hashes)
    check(isfile(path),"$role is not a regular file: $path")
    text = read(path,String)
    check(isvalid(text) && !occursin('\0',text),"$role must be UTF-8 without NUL characters")
    hashes[role] = bytes2hex(sha256(text))
    startswith(text,'\ufeff') ? chop(text;head=1,tail=0) : text
end

function projectinputs(filename)
    hashes = Dict{String,String}()
    raw = TOML.parse(projecttext(filename,"project",hashes))
    extra = sort!(collect(setdiff(keys(raw),projectfields)))
    check(isempty(extra),"unknown project fields $extra")
    check(get(raw,"format",nothing) === 1,"expected format = 1")
    lang = get(raw,"language",nothing)
    check(lang in projectlanguages,"language must be one of $(join(projectlanguages,", "))")
    check(haskey(raw,"manuscript") || haskey(raw,"pool"),"supply a manuscript or candidate pool")
    for (field,required) in (("readings","manuscript"),("edit","manuscript"),
            ("labels","manuscript"),("pool","brief"),("melody","brief"),
            ("pool_readings","pool"),("top","pool"),("beam","pool"),("budget","pool"))
        check(!haskey(raw,field) || haskey(raw,required),"$field requires $required")
    end
    if haskey(raw,"provider")
        check((lang,raw["provider"]) in (("german","ipa-dict"),("japanese","unidic")),
              "expected ipa-dict for German or unidic for Japanese")
    end
    check(!(lang in ("english","german")) || haskey(raw,"provider") || haskey(raw,"dictionary"),"supply a $lang dictionary")
    check(lang!="mandarin" || !haskey(raw,"dictionary"),"Mandarin uses its built-in dictionary and an optional overlay")
    check(!haskey(raw,"overlay") || lang in ("english","mandarin"),"overlay requires English or Mandarin")
    inputs=Dict{String,String}()
    for role in ("manuscript","dictionary","overlay","brief","melody","pool")
        haskey(raw,role) || continue
        name=raw[role]
        check(name isa String && !isempty(strip(name)),"expected a filename for $role")
        inputs[role]=projecttext(abspath(dirname(filename),name),role,hashes)
    end
    raw,inputs,hashes
end

function projectlexicon(raw,inputs,hashes,files,info)
    lang=raw["language"]
    d = if haskey(raw,"provider")
        p=providerresult(raw,inputs,hashes)
        files["dictionary.txt"]=p.dictionary
        files["proposals.tsv"]=p.report
        info["provider"]=p.provider
        p.lexicon
    elseif lang=="mandarin"
        path=joinpath(@__DIR__,"..","data","mandarin.toml")
        groups=TOML.parse(projecttext(path,"mandarin",hashes))
        mandarinlexicon(groups,TOML.parse(get(inputs,"overlay","")))
    elseif lang=="japanese"
        japanese(IOBuffer(get(inputs,"dictionary","")))
    elseif lang=="german"
        german(IOBuffer(inputs["dictionary"]))
    else
        overlay=haskey(inputs,"overlay") ? IOBuffer(inputs["overlay"]) : nothing
        lexicon(IOBuffer(inputs["dictionary"]);overlay)
    end
    preferred=get(raw,"preferred",Dict())
    check(preferred isa AbstractDict,"expected a preferred readings table")
    check(allunique(wordkey.(collect(keys(preferred)))),"duplicate normalized preferred words")
    for (word,value) in preferred
        prefer!(d,word,value)
    end
    d
end

function projectindex(s)
    i=tryparse(Int,s)
    check(i!==nothing && i>0 && string(i)==s,"invalid one-based index '$s'")
    i
end

function projectchoices(raw,key)
    rows=get(raw,key,Dict())
    check(rows isa AbstractDict,"$key must be a table of positions")
    choices=Dict{String,Dict{Int,Any}}()
    for (line,row) in rows
        check(row isa AbstractDict && !isempty(row),"empty or invalid choice table for $line")
        choices[line]=Dict(projectindex(k)=>v for (k,v) in row)
    end
    choices
end

function projectscans(d,lines,choices)
    check(!isempty(lines),"manuscript has no lyric lines")
    check(all(k->projectindex(k)<=length(lines),keys(choices)),"reading for nonexistent manuscript line")
    problems=String[]
    scans=Scan[]
    for (i,line) in enumerate(lines)
        check(!occursin(r"[\t\r\n]",line),"line $i contains an embedded tab or line break")
        s = try
            scanline(d,line;choices=get(choices,string(i),Dict{Int,Any}()))
        catch err
            err isa ArgumentError || rethrow()
            throw(ArgumentError("manuscript line $i: $(err.msg)"))
        end
        for word in s.unknown
            push!(problems,"line $i: missing reading for $word")
        end
        for idx in sort!(collect(keys(s.variants)))
            word=s.words[idx]
            push!(problems,"line $i, token $idx ($word): choose $(join(readings(d,word)," / "))")
        end
        push!(scans,s)
    end
    isempty(problems) || throw(ArgumentError(join(problems,"\n")))
    scans
end

function projectlabels(scans,mode)
    check(mode in ("free","count","pattern"),"labels must be free, count or pattern")
    mode=="free" && return nothing
    mode=="count" && return [s.count for s in scans]
    # Preserve actual morae for Japanese. For stress languages keep secondary
    # stress distinct. Lexical tones in Mandarin do not predict performed pitch.
    [readinglabel.(s.units) for s in scans]
end

# Store one row per return and per donor, rather than a potentially quadratic
# list of all donors at every return. Group zero means a fixed neighbor.
function manuscriptfiles!(files,raw,lines,scans)
    p=returnplan(lines;labels=projectlabels(scans,get(raw,"labels","free")))
    table=IOBuffer()
    println(table,"line\ttext\t$(countname(first(scans).language))\t$(feature(first(scans).language))\treading")
    for (i,s) in enumerate(scans)
        println(table,join((i,s.text,s.count,join(readinglabel.(s.units)," "),
                            join((u.phones for u in s.units)," ")),'\t'))
    end
    files["scan.tsv"]=String(take!(table))
    rows=IOBuffer()
    println(rows,"return\toriginal\tgroup\toptions\tmin_changes")
    for i in p.returns
        g=p.groupat[i]
        n=g==0 ? 1 : length(p.groups[g])
        println(rows,join((i,i-1,g,n,n==1 ? 0 : 2*length(p.runat[i])),'\t'))
    end
    files["returns.tsv"]=String(take!(rows))
    donors=IOBuffer()
    println(donors,"group\tfirst\tsource")
    for (g,runs) in enumerate(p.groups), run in runs
        println(donors,join((g,first(run),last(run)),'\t'))
    end
    files["blocks.tsv"]=String(take!(donors))
    links=IOBuffer()
    println(links,"from\tto\twidth\tshared")
    unit=first(scans).language in (:japanese,:mandarin) ? :character : :word
    for link in relaylinks(lines;unit)
        println(links,join(values(link),'\t'))
    end
    files["links.tsv"]=String(take!(links))
    if haskey(raw,"edit")
        request=raw["edit"]
        check(request isa Vector && length(request)==2 && all(x->x isa Int,request),
              "edit must be [return, source]")
        result=returnedit(p,request...)
        files["edit.txt"]=join(lines[result.order],'\n')*"\n"
        files["order.tsv"]="position\tsource\n"*join(("$i\t$j\n" for (i,j) in enumerate(result.order)))
    end
    string(p.count)
end

function projectoutputs(raw,inputs,hashes)
    files=Dict{String,String}()
    scans=nothing
    info=Dict{String,Any}("format"=>1,"language"=>raw["language"],"julia"=>string(VERSION),
                          "package"=>string(pkgversion(@__MODULE__)),"inputs"=>hashes)
    d=projectlexicon(raw,inputs,hashes,files,info)
    if haskey(inputs,"manuscript")
        lines=readlyrics(IOBuffer(inputs["manuscript"]))
        scans=projectscans(d,lines,projectchoices(raw,"readings"))
        info["orders"]=manuscriptfiles!(files,raw,lines,scans)
        info["lines"]=length(scans)
        info["labels"]=get(raw,"labels","free")
    end
    melody=haskey(inputs,"melody") ? readmelody(IOBuffer(inputs["melody"])) : nothing
    if haskey(inputs,"brief")
        config=TOML.parse(inputs["brief"])
        if haskey(inputs,"pool")
            pool=readpool(IOBuffer(inputs["pool"]),d;choices=projectchoices(raw,"pool_readings"))
            top,beam=get(raw,"top",3),get(raw,"beam",128)
            beam=="all" && (beam=nothing)
            check(top isa Int && top>0 && (isnothing(beam) || (beam isa Int && top<=beam)),
                  "expected positive integer top and beam >= top or beam = \"all\"")
            budget = get(raw,"budget",isnothing(beam) ? 250_000 : nothing)
            result = reviewrun(config,pool,scans;top,beam,melody,budget)
            merge!(files,result.outputs)
            stats = result.search
            info["search"] = Dict{String,Any}("beam"=>something(beam,"all"),"top"=>top,
                "attempts"=>stats.attempts,"completed"=>stats.completed,"pruned"=>stats.pruned)
            isnothing(budget) || (info["search"]["budget"]=budget)
        else
            files["score.tsv"]=sprint(scorecard,readbrief(config;melody),scans)
        end
    end
    info["outputs"]=Dict(name=>bytes2hex(sha256(text)) for (name,text) in files)
    files["run.toml"]=sprint(io->TOML.print(io,info;sorted=true))
    files
end

# A trailing separator or /. can otherwise hide a final symlink from islink.
function resultpath(name)
    check(name isa AbstractString && !isempty(strip(name)),"expected an output directory name")
    p=abspath(name)
    isempty(basename(p)) ? dirname(p) : p
end

function saveproject(files,dest)
    parent=dirname(dest)
    check(isdir(parent),"output parent does not exist: $parent")
    check(!ispath(dest) && !islink(dest),"output already exists: $dest")
    stage=mktempdir(parent;cleanup=false)
    try
        for (name,content) in files
            write(joinpath(stage,name),content)
        end
        # Both paths have the same parent. Never request overwrite or delete
        # an existing result. A competing nonempty directory also prevents rename.
        mv(stage,dest)
    finally
        isdir(stage) && rm(stage;recursive=true)
    end
end

"""
    runproject(path; output=nothing)

Validate a UTF-8 TOML project and compute its complete file set in memory.
With an output directory, stage the files beside it and publish only a complete
result. The parent must exist and the destination must be new.
"""
function runproject(path::AbstractString;output=nothing)
    dest=isnothing(output) ? nothing : resultpath(output)
    files=projectoutputs(projectinputs(abspath(path))...)
    isnothing(dest) || saveproject(files,dest)
    files
end

"""
    verifyproject(path, output)

Rerun the project and compare the exact file set and bytes, including input
digests and Julia and package versions. Never modifies the output directory.
"""
function verifyproject(path::AbstractString,output::AbstractString)
    output=resultpath(output)
    check(isdir(output) && !islink(output),"expected an existing result directory")
    files=runproject(path)
    check(Set(readdir(output))==Set(keys(files)),"unexpected or missing output files")
    for (name,text) in files
        f=joinpath(output,name)
        check(!islink(f) && isfile(f) && read(f,String)==text,"result differs: $name")
    end
    true
end
