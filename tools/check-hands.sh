#!/bin/zsh
# Every exercise is for the piano, and two hands can play it as it is printed: tools/sight-reading/hands.py over the music files of the app. Without such files nothing is checked.
cd ${0:h}/..; files=(PianoTraining/*.scores(N))
(( $#files )) && exec python3 -I tools/sight-reading/hands.py $files || echo "ok   no music files"
