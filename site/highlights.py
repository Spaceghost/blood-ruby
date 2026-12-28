"""Fill in the home page from the measured release, before the browser loads JS."""
import json
from pathlib import Path
import re
from statistics import median


def render(source, root):
    def load(name):
        return json.loads((root / "results" / (name + ".json")).read_bytes())

    batch, spec, pages = map(load, ("batch", "rubyspec", "pages"))
    previous = batch["previous"]
    before = previous["version"].split()[1]
    after = batch["versions"]["blood-ruby"].split()[1]
    shared = spec["summary"]["shared"] - load("rubyspec-v" + before)["summary"]["shared"]

    def fill(match):
        name = match[1]
        style = ""
        if name == "versions":
            value = f"{before} → {after}"
        elif name == "specs":
            value = f"{shared:+,}"
        else:
            if name in ("cpu_ns", "ns"):
                a, b = (pages["summary"][engine][name]["warm"] for engine in ("previous", "blood-ruby"))
            else:
                a = median(previous["samples"][name]["cpu_ms"])
                b = median(batch["samples"][name]["blood-ruby"]["cpu_ms"])
            change = round(100 * (b / a - 1), 1)
            value = f"{change:+.1f}%" if change else "0.0%"
            if change > 0:
                style = ' class="higher"'
        return f'data-highlight="{name}"{style}>' + value.replace("-", "−")

    return re.sub(r'data-highlight="(\w+)">(?=<)', fill, source)


if __name__ == "__main__":
    root = Path(__file__).resolve().parents[1]
    source = (root / "site/public/index.html").read_text()
    (root / "site/dist/index.html").write_text(render(source, root))
