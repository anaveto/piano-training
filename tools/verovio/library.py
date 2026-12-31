"""The verovio of pip for the programs of tools/: `from library import library`, with this folder in sys.path.
Many broken files end the whole program inside Verovio, which no `except` catches, and macOS then shows "Python quit unexpectedly".
With this such an end is an exit that says on which line it was."""
import ctypes, faulthandler, signal


def library():
    import verovio
    c = ctypes.CDLL(None)
    c.signal.argtypes, c.signal.restype = [ctypes.c_int, ctypes.c_void_p], ctypes.c_void_p
    faulthandler.disable()
    for one in (signal.SIGILL, signal.SIGTRAP, signal.SIGABRT, signal.SIGFPE, signal.SIGBUS, signal.SIGSEGV):
        c.signal(one, ctypes.cast(c._exit, ctypes.c_void_p))
    faulthandler.enable()   # writes the trace, then goes on to the exit
    return verovio
