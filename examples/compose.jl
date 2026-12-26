using AlmostPoetics, TOML

# A short call returns in a different bar. The closing phrase settles on
# the tonic. The repeated call can carry different words.
plan = TOML.parse("""
tonic = 60
range = [55, 69]
chords = [1, 5, 1, 5, 1, 5, 1]
phrases = [
  { bar = 1, figure = "call", slot = 1 },
  { bar = 3, figure = "call", slot = 2 },
  { bar = 6, figure = "close", slot = 3 },
]

[figures.call]
lengths = [3, 1, 4, 4]
contour = "++-"
anchors = { 1 = 1 }
stress = "1?11"
cadence = "half"

[figures.close]
lengths = [3, 1, 4, 6]
contour = "--+"
anchors = { 4 = 1 }
stress = "1?1-"
cadence = "tonic"
""")
standalone = abspath(PROGRAM_FILE) == @__FILE__
if standalone
    length(ARGS) <= 1 || throw(ArgumentError("usage: compose.jl [plan.toml]"))
    isempty(ARGS) || (plan = TOML.parsefile(only(ARGS)))
end
song = buildmelody(plan)
if standalone
    print(song.tsv)
    print(stderr, song.report)
end
