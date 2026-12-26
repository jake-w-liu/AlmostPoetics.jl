using AlmostPoetics, TOML

# Write the tune first. The second syllable of the opening line spans two notes.
melody = readmelody(IOBuffer("""
phrase\tslot\tbeat\tduration\tmidi\tsyllable\tstress
1\t1\t-0.5\t0.5\t60\t1\t0
1\t1\t0\t1.5\t65\t2\t1
1\t1\t1.5\t1.0\t64\t2\t-
2\t2\t3.5\t0.5\t62\t1\t0
2\t2\t4\t1.5\t64\t2\t1
2\t2\t5.5\t0.5\t62\t3\t0
2\t2\t6\t1.0\t60\t4\t1
3\t1\t7.5\t0.5\t60\t1\t0
3\t1\t8\t2.0\t65\t2\t1
"""))
config = TOML.parse("""
title = "High water"
scheme = ".."
rhyme = "none"
semantic_jump = 0.6
emotional_coherence = 0.8
motif_recurrence = 0.3
abstraction = 0.2
arc = [[0.3], [0.7]]
""")
brief = readbrief(config; melody)
dict = lexicon(IOBuffer("""
the DH AH0
tide T AY1 D
water W AO1 T ER0
rain R EY1 N
is IH0 Z
coming K AH1 M IH0 NG
in IH1 N
"""))
grammar = TOML.parse("""
[words]
subject = ["water", "rain", "tide"]
action = ["coming in", "in"]

[[rule]]
slot = 1
label = "visitor"
template = "The {subject}"

[[rule]]
slot = 2
label = "arrival"
template = "is {action}"
""")

# Choose by ear among the surviving lines, then print a row for every note.
choices = variations(brief,dict,grammar)
for v in choices
    println(v.slot, "  ", v.scan.text)
end
chosen = [only(v.scan for v in choices if v.slot == slot && v.scan.text == line)
          for (slot,line) in enumerate(["The tide", "is coming in"])]
scorecard(stdout,brief,chosen)
