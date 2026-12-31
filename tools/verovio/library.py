"""The verovio of pip for the programs of tools/: `from library import library`, with this folder in sys.path.
Many broken files end the whole program inside Verovio, which no `except` catches, and macOS then shows "Python quit unexpectedly".
With this such an end is an exit that says on which line it was, with the code that a shell gives a crash (128 and the signal)."""
import ctypes, faulthandler, mmap, platform, signal, sys


def library():
    import verovio
    c = ctypes.CDLL(None)
    c.signal.argtypes, c.signal.restype = [ctypes.c_int, ctypes.c_void_p], ctypes.c_void_p
    faulthandler.disable()
    stop = ctypes.cast(c._exit, ctypes.c_void_p).value
    if sys.platform == 'darwin' and platform.machine() == 'arm64':
        # exit(128 + the signal). No function of the system adds the 128, and Python cannot run any more:
        # add w0,w0,#128; mov x16,#1; svc #0x80
        page = library.page = mmap.mmap(-1, mmap.PAGESIZE, mmap.MAP_PRIVATE | mmap.MAP_ANON | 0x800,
                                        mmap.PROT_READ | mmap.PROT_WRITE | mmap.PROT_EXEC)
        stop = ctypes.addressof(ctypes.c_char.from_buffer(page))
        c.pthread_jit_write_protect_np(0)
        page[:12] = bytes.fromhex('00000211 300080d2 011000d4')
        c.pthread_jit_write_protect_np(1)
        c.sys_icache_invalidate(ctypes.c_void_p(stop), ctypes.c_size_t(12))
    for one in (signal.SIGILL, signal.SIGTRAP, signal.SIGABRT, signal.SIGFPE, signal.SIGBUS, signal.SIGSEGV):
        c.signal(one, stop)
    faulthandler.enable()   # writes the trace, then goes on to the exit
    return verovio
