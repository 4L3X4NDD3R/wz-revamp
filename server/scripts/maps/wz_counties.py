"""County polygons, copied from server/gamemodes/modules/systems/world/boundaries.pwn.

Keep in sync with that file. The polygons overlap in places (SF airport is in SF
and RC, the Missouri in SF and TR, CML in LV and RC): county_of returns every
county a point is in.
"""
import collections

COUNTIES = {
    "LS": [150, -3000, 3000, -3000, 3000, 300, 875, -424, 894, -601, -23, -1015, -18, -2384, 154, -2574],
    "SF": [-3000, 1850, -1241, 1521, -857, 557, -1032, -80, -1166, -652, -1516, -881, -1914, -1422, -2443, -896,
           -3000, -956],
    "LV": [827, 867, 520, 1984, 624, 3000, 3000, 3000, 3000, 407, 1128, 633],
    "RC": [3000, 530, 827, 867, -967, 442, -1100, 418, -1751, -704, -3000, -800, -3000, -3000, 150, -3000, 40, -1971,
           188, -943, 1147, -624, 1735, -749, 3000, -810],
    "TR": [827, 867, 222, 198, -837, 379, -1413, 1016, -1417, 1416, -3000, 1622, -3000, 3000, 827, 3000],
}
POLYS = {k: list(zip(v[0::2], v[1::2])) for k, v in COUNTIES.items()}

# Anything this high is an interior box, not part of the outside map.
INTERIOR_Z = 500.0


def _inside(poly, x, y):
    res = False
    j = len(poly) - 1
    for i in range(len(poly)):
        xi, yi = poly[i]
        xj, yj = poly[j]
        if (yi > y) != (yj > y) and x < (xj - xi) * (y - yi) / (yj - yi) + xi:
            res = not res
        j = i
    return res


def county_of(x, y):
    return [k for k, p in POLYS.items() if _inside(p, x, y)]


def county_tally(points):
    """Count points per county; "OUT" = outside every county, "INT" = interior height.
    A point in two counties counts for both."""
    tally = collections.Counter()
    for x, y, z in points:
        if z > INTERIOR_Z:
            tally["INT"] += 1
            continue
        cs = county_of(x, y)
        if not cs:
            tally["OUT"] += 1
        for c in cs:
            tally[c] += 1
    return tally
