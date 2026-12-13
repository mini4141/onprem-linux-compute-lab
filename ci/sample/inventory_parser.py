"""Tiny sample project for the CI farm: parse an INI-style host inventory."""


def parse(text):
    """Return {group: [hosts]} from lines like '[group]' and 'host'."""
    groups, current = {}, None
    for raw in text.splitlines():
        line = raw.split("#", 1)[0].strip()
        if not line:
            continue
        if line.startswith("[") and line.endswith("]"):
            current = line[1:-1]
            groups.setdefault(current, [])
        elif current is not None:
            groups[current].append(line.split()[0])
    return groups
