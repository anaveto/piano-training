#!/usr/bin/env python3
"""follow-log.py FOLDER: prints each line that the app adds to its log file (PianoTraining/Log.swift), within 10 ms.

FOLDER holds the data of the apps of one simulator. What stood in a file before is left out; the file of a new installation or a new day is taken up."""
import glob, os, signal, sys, time

signal.signal(signal.SIGINT, signal.SIG_DFL)
pattern = os.path.join(sys.argv[1], "*/Library/Logs/20[0-9][0-9]-[0-9][0-9]-[0-9][0-9].log")
before = {name: os.path.getsize(name) for name in glob.glob(pattern)}
files, rest, looked = {}, {}, 0
while True:
    if time.monotonic() - looked > 0.2:
        looked = time.monotonic()
        for name in glob.glob(pattern):
            if name not in files:
                files[name] = os.open(name, os.O_RDONLY); os.lseek(files[name], before.get(name, 0), os.SEEK_SET); rest[name] = b""
    for name, file in files.items():
        while new := os.read(file, 1 << 16):
            *lines, rest[name] = (rest[name] + new).split(b"\n")
            # "HH:mm:ss.SSS " before each one; fakepiano knows the app's lines by the mark of the system's log.
            for line in lines: sys.stdout.buffer.write(b"[PianoTraining:app] " + line[13:] + b"\n")
            sys.stdout.buffer.flush()
    time.sleep(0.01)
