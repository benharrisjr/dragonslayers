#!/usr/bin/env python3
"""Stretches the dungeon scenes so that every room is at least MIN_ACROSS by MIN_DEEP.

Rooms are kept narrower than the view (PlayerCamera), so their side walls are on the screen, but
not so small that a fight has no room to move. This pulls a scene out like a rubber sheet --
along x and along z separately -- until every Room* floor is at least that big (halls are left
as narrow as they are drawn, unless a room beside them pulls them along), moving the walls,
pillars, braziers and markers with the floors. What stood close to a wall stays that close to it. A doorway that would have been pulled
as wide as its hall is walled back in to the width it had.

Safe to run again: a scene whose floors are already big enough is left as it is.

    python3 tools/resize_dungeons.py [--check] scenes/dungeons/*.tscn
"""
import math
import re
import sys

## The least floor of a room, across and deep (PlayerCamera.ROOM_LEAST has the same numbers).
MIN_ACROSS = 12.0
MIN_DEEP = 10.0
## The floors are tiled in 2 m squares.
GRID = 2.0
## Things this close to the edge of a floor keep their distance from it.
NEAR_WALL = 1.5
WALL_THICK = 0.6
## No doorway is left narrower than this, if it has the room to be wider.
DOOR = 3.4

NODE = re.compile(r'^\[node name="([^"]*)" type="([^"]*)" parent="([^"]*)"')
TRANSFORM = re.compile(r'^transform = Transform3D\(([^)]*)\)$', re.M)
SIZE = re.compile(r'^size = Vector3\(([^)]*)\)$', re.M)
MOVED = (".", "Geometry", "Decor", "Spots")


def number(value):
    value = round(value, 4)
    return str(int(value)) if value == int(value) else repr(value)


class Axis:
    """One direction of the sheet: where each old coordinate goes."""

    def __init__(self, spans, enforced, least):
        self.marks = sorted({edge for span in spans for edge in span})
        old = [b - a for a, b in zip(self.marks, self.marks[1:])]
        new = list(old)
        for low, high in sorted(enforced, key=lambda span: span[1] - span[0]):
            inside = [i for i, mark in enumerate(self.marks[:-1]) if low <= mark < high]
            length = sum(new[i] for i in inside)
            if length >= least - 1e-6:
                continue
            for i in inside:
                new[i] = max(new[i], math.ceil(new[i] * least / length / GRID - 1e-6) * GRID)
        self.changed = new != old
        ## About the middle, so a dungeon grows both ways from where it was.
        middle = (self.marks[0] + self.marks[-1]) * 0.5
        start = round((middle - sum(new) * 0.5) / GRID) * GRID
        self.to = [start]
        for length in new:
            self.to.append(self.to[-1] + length)

    def at(self, value, near=NEAR_WALL):
        """Where `value` goes: by its nearest edge if within `near` of one, else in proportion."""
        best = min(range(len(self.marks)), key=lambda i: abs(self.marks[i] - value))
        gap = abs(self.marks[best] - value)
        if gap < near or value <= self.marks[0] or value >= self.marks[-1]:
            return self.to[best] + value - self.marks[best]
        for i in range(len(self.marks) - 1):
            a, b = self.marks[i], self.marks[i + 1]
            if a <= value <= b:
                return self.to[i] + (value - a) / (b - a) * (self.to[i + 1] - self.to[i])
        raise ValueError(value)


def openings(areas, walls):
    """Every doorway where two floors meet edge to edge: (across_x, line, from, to, wall line)."""
    found = []
    for a in range(len(areas)):
        for b in range(a + 1, len(areas)):
            for across_x in (True, False):
                one, two = areas[a], areas[b]
                ## Rects are (x0, z0, x1, z1); `u` is the way across, `v` along the edge.
                u, v = (0, 1) if across_x else (1, 0)
                if abs(one[u + 2] - two[u]) < 0.1:
                    line = one[u + 2]
                elif abs(two[u + 2] - one[u]) < 0.1:
                    line = two[u + 2]
                else:
                    continue
                low, high = max(one[v], two[v]), min(one[v + 2], two[v + 2])
                if high - low < 1.0:
                    continue
                blocked = []
                thin = None
                for wall in walls:
                    if wall[u] - 0.05 <= line <= wall[u + 2] + 0.05:
                        blocked.append((wall[v], wall[v + 2]))
                        if wall[u + 2] - wall[u] <= WALL_THICK + 0.01:
                            thin = (wall[u] + wall[u + 2]) * 0.5
                free, at = [], low
                for start, end in sorted(blocked):
                    if start > at:
                        free.append((at, min(start, high)))
                    at = max(at, end)
                if at < high:
                    free.append((at, high))
                free = [gap for gap in free if gap[1] - gap[0] >= 1.0]
                if free:
                    gap = max(free, key=lambda gap: gap[1] - gap[0])
                    found.append((across_x, line, gap[0], gap[1], line if thin is None else thin))
    return found


def resize(path, check):
    text = open(path).read()
    blocks = re.split(r'(?m)^(?=\[)', text)
    nodes = []
    for index, block in enumerate(blocks):
        match = NODE.match(block)
        if not match or match.group(3) not in MOVED:
            continue
        ## Not the three that only hold the rest.
        if match.group(3) == "." and match.group(1) in MOVED:
            continue
        transform = TRANSFORM.search(block)
        values = [float(v) for v in transform.group(1).split(",")] if transform else None
        size = SIZE.search(block)
        nodes.append({
            "index": index, "name": match.group(1), "type": match.group(2),
            "at": values[9:] if values else [0.0, 0.0, 0.0], "basis": values[:9] if values else None,
            "size": [float(v) for v in size.group(1).split(",")] if size else None,
        })

    def rect(node):
        x, _, z = node["at"]
        sx, _, sz = node["size"]
        return (x - sx * 0.5, z - sz * 0.5, x + sx * 0.5, z + sz * 0.5)

    boxes = [n for n in nodes if n["type"] == "CSGBox3D"]
    floors = [n for n in boxes if re.match(r"(Room|Hall)\d+(_\d+)?$", n["name"])]
    walls = [n for n in boxes if n not in floors]
    for wall in walls:
        if min(wall["size"][0], wall["size"][2]) > WALL_THICK + 0.01 or wall["size"][1] < 1.5:
            sys.exit("%s: %s is neither a floor nor a wall" % (path, wall["name"]))
    areas = [rect(n) for n in floors]
    ## A room may be several cells (Room<n>_<cell>, side by side with no wall between): it is
    ## the whole room that has to be big enough, not each cell.
    grouped = {}
    for n in floors:
        if n["name"].startswith("Room"):
            x0, z0, x1, z1 = rect(n)
            key = n["name"].split("_")[0]
            have = grouped.get(key, (x0, z0, x1, z1))
            grouped[key] = (min(have[0], x0), min(have[1], z0), max(have[2], x1), max(have[3], z1))
    rooms = list(grouped.values())
    across = Axis([(r[0], r[2]) for r in areas], [(r[0], r[2]) for r in rooms], MIN_ACROSS)
    deep = Axis([(r[1], r[3]) for r in areas], [(r[1], r[3]) for r in rooms], MIN_DEEP)
    if not across.changed and not deep.changed:
        print("%s: big enough already" % path)
        return True
    if check:
        print("%s: has rooms under %g x %g" % (path, MIN_ACROSS, MIN_DEEP))
        return False
    doors = openings(areas, [rect(n) for n in walls])

    for node in nodes:
        if node in boxes:
            x0, z0, x1, z1 = rect(node)
            ## A wall keeps its thickness, and its ends their hold on the corners they reach.
            thin_x = node in walls and node["size"][0] <= WALL_THICK + 0.01
            thin_z = node in walls and not thin_x
            if thin_x:
                middle = across.at(node["at"][0], 0.35)
                x0, x1 = middle - node["size"][0] * 0.5, middle + node["size"][0] * 0.5
            else:
                x0, x1 = across.at(x0, 0.35), across.at(x1, 0.35)
            if thin_z:
                middle = deep.at(node["at"][2], 0.35)
                z0, z1 = middle - node["size"][2] * 0.5, middle + node["size"][2] * 0.5
            else:
                z0, z1 = deep.at(z0, 0.35), deep.at(z1, 0.35)
            node["at"] = [(x0 + x1) * 0.5, node["at"][1], (z0 + z1) * 0.5]
            node["size"] = [x1 - x0, node["size"][1], z1 - z0]
        else:
            node["at"] = [across.at(node["at"][0]), node["at"][1], deep.at(node["at"][2])]

    for node in nodes:
        block = blocks[node["index"]]
        basis = node["basis"] or [1, 0, 0, 0, 1, 0, 0, 0, 1]
        line = "transform = Transform3D(%s)" % ", ".join(number(v) for v in basis + node["at"])
        if TRANSFORM.search(block):
            block = TRANSFORM.sub(line, block, count=1)
        elif any(abs(v) > 1e-6 for v in node["at"]):
            head, rest = block.split("\n", 1)
            block = "%s\n%s\n%s" % (head, line, rest)
        if node["size"]:
            block = SIZE.sub("size = Vector3(%s)" % ", ".join(number(v) for v in node["size"]),
                    block, count=1)
        blocks[node["index"]] = block

    ## Doorways pulled wide are walled back to what they were, about their middles.
    pattern = blocks[walls[0]["index"]]
    height = walls[0]["size"][1]
    level = walls[0]["at"][1]
    added = []
    for across_x, line, low, high, thin in doors:
        along, over = (deep, across) if across_x else (across, deep)
        new_low, new_high = along.at(low, 0.35), along.at(high, 0.35)
        width = max(high - low, DOOR)
        if new_high - new_low < width + 0.5:
            continue
        middle = (new_low + new_high) * 0.5
        for start, end in ((new_low, middle - width * 0.5), (middle + width * 0.5, new_high)):
            centre = (start + end) * 0.5
            where = over.at(thin, 0.35)
            at = [where, level, centre] if across_x else [centre, level, where]
            size = [WALL_THICK, height, end - start] if across_x else [end - start, height, WALL_THICK]
            block = NODE.sub('[node name="WallDoor%d" type="CSGBox3D" parent="Geometry"' % len(added),
                    pattern, count=1)
            block = TRANSFORM.sub("transform = Transform3D(1, 0, 0, 0, 1, 0, 0, 0, 1, %s)"
                    % ", ".join(number(v) for v in at), block, count=1)
            block = SIZE.sub("size = Vector3(%s)" % ", ".join(number(v) for v in size), block, count=1)
            added.append(block if block.endswith("\n\n") else block.rstrip("\n") + "\n\n")
    last = max(n["index"] for n in walls)
    blocks[last] = (blocks[last] if blocks[last].endswith("\n\n") else blocks[last].rstrip("\n") + "\n\n") \
            + "".join(added)
    open(path, "w").write("".join(blocks))
    print("%s: %g x %g -> %g x %g, %d doorways walled in" % (path,
            across.marks[-1] - across.marks[0], deep.marks[-1] - deep.marks[0],
            across.to[-1] - across.to[0], deep.to[-1] - deep.to[0], len(added) // 2))
    return True


if __name__ == "__main__":
    arguments = sys.argv[1:]
    checking = "--check" in arguments
    results = [resize(path, checking) for path in arguments if not path.startswith("--")]
    sys.exit(0 if all(results) else 1)
