using AlmostPoetics
using TOML

const usage = """
Usage: julia --startup-file=no --project=. bin/poetics.jl COMMAND PROJECT [OUTPUT]
  propose PROJECT OUTPUT   prepare editable readings and list unresolved items
  check   PROJECT          validate inputs and calculate results without writing
  run     PROJECT OUTPUT   publish a complete run in a new directory
  verify  PROJECT OUTPUT   recompute and check every file without modifying it
"""
function main(args)
    if args==["--help"] || args==["-h"]
        print(usage)
        return 0
    elseif length(args)==3 && args[1]=="propose"
        files=proposeproject(args[2];output=args[3])
        print(files["proposals.tsv"])
    elseif length(args)==3 && args[1]=="verify"
        verifyproject(args[2],args[3])
        println("Verified all inputs and outputs.")
    elseif (length(args)==2 && args[1]=="check") || (length(args)==3 && args[1]=="run")
        files=runproject(args[2];output=length(args)==3 ? args[3] : nothing)
        print(files["run.toml"])
    else
        print(stderr,usage)
        return 2
    end
    0
end

try
    exit(main(ARGS))
catch err
    err isa InterruptException && exit(130)
    if err isa Union{ArgumentError,SystemError,Base.IOError,TOML.ParserError}
        print(stderr,"poetics: ")
        showerror(stderr,err)
        println(stderr)
        exit(1)
    end
    rethrow()
end
