#!/usr/bin/env python3
"""Loads DCTLsearch into the running Resolve Studio. --test opens the test socket (/tmp/dctlsearch-app.sock)."""
import glob, os, subprocess, sys
here = os.path.dirname(os.path.abspath(__file__))
libs = sorted(glob.glob(os.path.join(here, "build", "DCTLsearch-*.dylib")), key=os.path.getmtime)
if not libs: sys.exit("Library missing: run build.sh first")
sock = "/tmp/dctlsearch-app.sock" if "--test" in sys.argv else ""
lua = ('local ffi = ffi or (require and require("ffi")) '
       'ffi.cdef[[const char *getprogname(void); int DCTLsearchAppStart(const char *);]] '
       f'if ffi.string(ffi.C.getprogname()) == "Resolve" then ffi.load([==[{libs[-1]}]==]).DCTLsearchAppStart([==[{sock}]==]) end')
env = dict(os.environ, PYTHONPATH="/Library/Application Support/Blackmagic Design/DaVinci Resolve/Developer/Scripting/Modules",
           PYTHONDONTWRITEBYTECODE="1", DCTLS_LUA=lua)
code = ("import os, sys, DaVinciResolveScript as d\nr = d.scriptapp('Resolve')\n"
        "if not r: sys.exit('Resolve Studio is not answering: open it and try again')\nr.Fusion().Execute(os.environ['DCTLS_LUA'])")
python = "/Applications/DaVinci Resolve/DaVinci Resolve.app/Contents/Applications/ResolvePython"
result = subprocess.run([python, "-c", code], env=env)
if result.returncode == 0: print("DCTLsearch loaded: the magnifying glass is on the DCTL List row.")
sys.exit(result.returncode)
