/// How many of 1,000 pieces have a pattern of Scales and exercises: counted in 6,224 pieces of the app by tools/count-figures.swift and tools/make-figures.py.
let figureUses: [String: Double] = [
    "major:leaps": 599.5, "M:solid": 499.8, "M:run": 380.8, "major:held": 378.2, "m:solid": 346.1, "m:run": 285.2, "major:run": 283.3, "harmonic:held": 274.7, "major:octaves": 269.8,
    "M:broken": 268.0, "major:thirds": 231.8, "harmonic:octaves": 207.6, "m:broken": 204.0, "harmonic:run": 189.4, "maj7:broken": 157.8, "7:run": 134.5, "harmonic:thirds": 133.5,
    "m7:run": 132.6, "m7:broken": 130.5, "major:trills": 113.6, "M:tremolo": 107.2, "maj7:run": 105.9, "major:sixths": 104.4, "7:broken": 102.3, "dim:run": 99.3, "dim:broken": 79.2,
    "m:tremolo": 75.8, "cadence:stride": 73.9, "major:brokenOctaves": 72.3, "harmonic:sixths": 57.8, "harmonic:brokenOctaves": 54.9, "cadenceMinor:stride": 53.3,
    "chromatic:run": 52.1, "m7b5:run": 47.9, "dim7:run": 44.0, "cadence:alberti": 44.0, "cadence:waltz": 43.2, "cadence:walking": 34.1, "cadenceMinor:waltz": 31.7,
    "cadenceMinor:alberti": 27.5, "m7b5:broken": 25.5, "major:turns": 23.8, "cadence:tenths": 22.0, "cadenceMinor:walking": 19.4, "cadenceMinor:tenths": 16.7, "aug:run": 15.3,
    "major:heldOctaves": 13.3, "aug:broken": 12.2, "harmonic:heldOctaves": 11.9, "dim7:broken": 10.8, "harmonic:doubleTrills": 3.4, "major:doubleTrills": 3.2, "wholeTone:run": 0.5]

/// What there are extracts of real pieces for.
let figuresInPieces: Set<String> = ["major:leaps", "M:solid", "M:run", "major:held", "m:solid", "m:run", "major:run", "harmonic:held", "major:octaves", "M:broken", "major:thirds", "harmonic:octaves", "m:broken", "harmonic:run", "maj7:broken", "7:run", "harmonic:thirds", "m7:run", "m7:broken", "major:trills", "M:tremolo", "maj7:run", "major:sixths", "7:broken", "dim:run", "dim:broken", "m:tremolo", "cadence:stride", "major:brokenOctaves", "harmonic:sixths", "harmonic:brokenOctaves", "cadenceMinor:stride", "chromatic:run", "m7b5:run", "dim7:run", "cadence:alberti", "cadence:waltz", "cadence:walking", "cadenceMinor:waltz", "cadenceMinor:alberti", "m7b5:broken", "major:turns", "cadence:tenths", "cadenceMinor:walking", "cadenceMinor:tenths", "aug:run", "major:heldOctaves", "aug:broken", "harmonic:heldOctaves", "dim7:broken", "harmonic:doubleTrills", "major:doubleTrills", "wholeTone:run"]
