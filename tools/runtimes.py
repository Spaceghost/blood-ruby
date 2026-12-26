"""Common paths for the comparison tools. All interpreters run locally."""

import os
import shutil
import subprocess
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1]
CACHE = Path(os.environ.get("BLOOD_RUBY_CACHE", Path.home() / ".cache/blood-ruby/runtimes"))
RUNTIMES = {
    "blood-ruby": ROOT / "bin/blood-ruby",
    "cruby": CACHE / "ruby/bin/ruby",
    "mruby": CACHE / "mruby-4.1.1/bin/mruby",
    "zruby": CACHE / "zruby/zig-out/bin/zruby",
}


def binary(name):
    variable = name.upper().replace("-", "_")
    path = os.environ.get(variable)
    if not path:
        default = RUNTIMES[name]
        path = str(default) if default.is_file() else default.name
    resolved = shutil.which(path)
    if not resolved:
        raise SystemExit(f"Missing {name}. Set {variable} to its executable or see README.md.")
    return str(Path(resolved).resolve())


def environment():
    env = os.environ.copy()
    for key in ("RUBYOPT", "RUBYLIB", "RUBY_YJIT_ENABLE", "RUBY_ZJIT_ENABLE", "RUBY_DEBUG"):
        env.pop(key, None)
    env.update({"LC_ALL": "C.UTF-8", "TZ": "UTC"})
    return env


def version(exe):
    return subprocess.check_output([exe, "--version"], text=True, env=environment()).strip()
