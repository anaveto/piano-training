#!/bin/zsh
# All colours come from PianoTraining/Palette.swift: no page uses iPadOS' own strong ones, or white behind it.
cd ${0:h}/../PianoTraining
found=$(grep -nE '(^|[^A-Za-z0-9_)])\.(blue|red|green|orange|yellow|purple|pink|teal|indigo|mint|cyan|white)\b|(^|[^I])Color\.(blue|red|green|orange|yellow|purple|pink|teal|indigo|mint|cyan|white)\b|(^|[^A-Za-z]|UI)Color\(red: *[0-9.]|system(Grouped)?Background|\.borderedProminent|(^|[^A-Za-z.])(Form|List) \{' *.swift | grep -v '^Palette.swift:' | grep -vE '^[^:]*:[0-9]+: *//')
# In a sheet a switch has iPadOS' green unless its form or list sets the colour.
(( $(grep -c 'toggleStyle(SwitchToggleStyle(tint: .on))' Palette.swift) == 2 )) || found+=" Palette.swift: a form or list without the colour of its switches"
[[ -z $found ]] && { echo "ok   no colour from outside the palette"; exit 0 }
echo "BAD  $found"; exit 1
