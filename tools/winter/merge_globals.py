"""Copies the working project's [shader_globals] section into another project.godot."""
import os, re, sys
here = open(os.path.join(os.path.dirname(os.path.abspath(__file__)), "..", "..", "project.godot")).read()
there = open(sys.argv[1]).read()
section = re.compile(r"\[shader_globals\].*?(?=\n\[rendering\])", re.S)
open(sys.argv[1], "w").write(section.sub(lambda m: section.search(here).group(0), there))
