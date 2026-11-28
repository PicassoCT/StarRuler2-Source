#!/usr/bin/env python3
"""Compile the bundled AngelScript runtime and execute production formation scripts."""
from pathlib import Path
import os
import subprocess

HERE = Path(__file__).resolve().parent
ROOT = HERE.parents[1]
BUILD = HERE / ".build"


def run(args, **kwargs):
    subprocess.run([str(arg) for arg in args], check=True, **kwargs)


def main():
    BUILD.mkdir(exist_ok=True)
    compiler = os.environ.get("CXX", "g++")
    run(["make", "-s", "-C", ROOT / "source/angelscript/projects/gnuc",
         "-j" + str(min(os.cpu_count() or 2, 4)), "CXX=" + compiler,
         "CXXFLAGS=-O1 -fPIC -fno-strict-aliasing -DAS_64BIT_PTR",
         "OBJDIR=" + str(BUILD / "as-obj"), "LIBDIR=" + str(BUILD)])
    sources = [HERE / "runner.cpp"] + [ROOT / "source/as_addons/source" / name
              for name in ("scriptarray.cpp", "scriptstdstring.cpp",
                           "scriptstdstring_utils.cpp", "scriptmath.cpp")]
    executable = BUILD / "formation-tests"
    run([compiler, "-std=c++11", "-O1", "-DAS_64BIT_PTR",
         "-I" + str(ROOT / "source/angelscript/include"),
         "-I" + str(ROOT / "source/as_addons/include"),
         "-I" + str(ROOT / "source/util/include"),
         "-I" + str(ROOT / "source/rapidjson/include"), *sources,
         BUILD / "libangelscript.a", "-lpthread", "-o", executable])
    run([executable, ROOT], cwd=ROOT)


if __name__ == "__main__":
    main()
