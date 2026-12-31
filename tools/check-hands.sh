#!/bin/zsh
# Every exercise is for the piano, and two hands can play it as it is printed; in whole pieces each voice stands on its hand's staff; no clef is hidden, doubled or an old one, and time is counted in units that Verovio can hold: tools/sight-reading/hands.py over the music files of the app. Without such files nothing is checked.
cd ${0:h}/..; files=(PianoTraining/*.scores(N) PianoTraining/(Repertoire|Studies|Chorales).pieces(N))
(( $#files )) && exec python3 -I tools/sight-reading/hands.py $files || echo "ok   no music files"
