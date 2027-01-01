"""Generator boundary fixtures without rerunning completed campaign tests."""

import struct
from cases import Case, ready
from runtime import INDEX


def check_island(c, island, level):
    world = c.Map[island]

    def positions(tile):
        return {(x, y) for x, col in enumerate(world) for y, t in enumerate(col) if t == tile}

    def locations(records):
        coords = {(r.X, r.Y) for r in records}
        assert len(coords) == len(records), (level, island, "duplicate", coords)
        return coords

    dwellings = locations(c.Dwellings[island])
    visible = set()
    for d in c.Dwellings[island]:
        if d.Species < 10:
            visible.add((d.X, d.Y))
        else:
            assert world[d.X][d.Y] in (0, 9), (level, island, "hidden", d.X, d.Y)
    assert visible == positions(8)
    assert locations(c.WanderingArmies[island]) == positions(5), (level, island, "armies")
    assert len(positions(10)) == 30, (level, island, "treasures")
    assert len(positions(9)) == 2
    entrances = locations(c.Underground[island])
    assert entrances == positions(11)
    exits = {(x + 1, y) for x, y in entrances}
    for x, y in exits:
        assert world[x][y] == 0 and (x, y) not in dwellings
    stones = positions(22)
    assert len(stones) == 6, (level, island, "stones")
    for x, y in stones:
        assert world[x][y + 1] not in (1, 2, 3, 7, 8, 11, 22)
        assert (x, y + 1) not in dwellings
    towns = locations(c.Towns[island])
    assert towns == positions(7)
    for x, y in towns:
        assert any(
            48 <= world[a][b] <= 63
            for a in range(x - 1, x + 2)
            for b in range(y - 1, y + 2)
        ), (level, island, "no berth", x, y)

    def distance(town, castle):
        return max(abs(town.X - castle.X), abs(town.Y - castle.Y))

    for i, (town, castle) in enumerate(zip(c.Towns[island], c.Castles[island])):
        steps = distance(town, castle)
        assert steps >= 5, (level, island, i, steps)
        for j in range(5):
            if i != j:
                assert steps < distance(town, c.Castles[island][j]), (level, island, i, j, "town")
                assert steps < distance(c.Towns[island][j], castle), (level, island, i, j, "castle")
    castles = locations(c.Castles[island])
    assert castles == positions(2)
    for slot, castle in enumerate(c.Castles[island]):
        x, y = castle.X, castle.Y
        guard = c.WanderingArmies[island][slot]
        assert (guard.X, guard.Y) == (x, y + 1)
        assert [world[a][y] for a in range(x - 1, x + 2)] == [1, 2, 3]
        for a in (x - 1, x + 1):
            t = world[a][y + 1]
            assert t in (0, 9) or 48 <= t <= 63
            assert (a, y + 1) not in dwellings | exits


def check_start(before, after, level):
    x, y = after.Hero.X, after.Hero.Y
    assert after.Map[0][x][y] == 0, (level, "start", x, y, after.Map[0][x][y])
    if level == 1:
        old, guard = before.WanderingArmies[0][0], after.WanderingArmies[0][0]
        assert (x, y) == (old.X, old.Y)
        assert before.Map[0][guard.X][guard.Y] == 0
        assert after.Map[0][guard.X][guard.Y] == 5
        assert all((guard.X, guard.Y) != (d.X, d.Y) for d in after.Dwellings[0])
        assert all((guard.X, guard.Y) != (p.X + 1, p.Y) for p in after.Underground[0])
        before.Map[0][x][y] = 0
        before.Map[0][guard.X][guard.Y] = 5
        old.X, old.Y = guard.X, guard.Y
    before.Hero.X, before.Hero.Y = x, y
    assert bytes(before) == bytes(after)


def world_point(routine, statement=""):
    return next(
        p["id"]
        for p in INDEX["points"]
        if p["file"] == "KBGEN.PAS"
        and p["routine"] == f"GenerateWorld.{routine}"
        and p["kind"] == ("statement" if statement else "routine")
        and p["source"].startswith(statement)
    )


def cases(module):
    if module != "KBGEN":
        return
    from matrix import sample

    def terrain_frames(v):
        for base in (32, 48, 64, 80):
            for remove in (False, True):
                g = v.fixture()
                g.World.GenerationIsland = 5
                cells = g.Campaign.Map[4]
                for col in cells:
                    col[:] = [0] * 66
                # Include the first and last cells of columns and all four corners.
                for mask in range(16):
                    x, y = 1 + 21 * (mask // 4), 1 + 21 * (mask % 4)
                    cells[x][y] = base
                    for bit, (a, b) in enumerate(((x, y - 1), (x, y + 1), (x - 1, y), (x + 1, y))):
                        if mask & (1 << bit):
                            cells[a][b] = base + 15
                        else:
                            cells[a][b] = base - 1 if bit % 2 else base + 16
                # The border must stay intact even if its cells match the base.
                cells[0][10] = cells[1][10] = cells[1][11] = base
                cells[64][65] = cells[65][64] = base
                v.set_game(g)
                for mask in range(16):
                    x, y = 1 + 21 * (mask // 4), 1 + 21 * (mask % 4)
                    cells[x][y] = 0 if remove and not mask else base + mask
                cells[1][10], cells[1][11] = base + 6, base + 1
                ready(v, v.invoke("FrameTerrain", base, int(remove)))
                assert bytes(v.game().Campaign.Map) == bytes(g.Campaign.Map), (base, remove)

    yield Case("terrain.all-frames-and-border", terrain_frames)

    def fresh_map(v):
        g = v.fixture()
        g.Campaign.VisitedDwellings[:] = [255] * 5
        g.Campaign.VisitedGarrisons[:] = [31] * 5
        v.set_game(g)
        v.cpu.mem_write(v.addresses[9][0], bytes([1]) * 15)
        ready(v, v.invoke("PrepareCampaign", 0))
        assert not any(v.game().Campaign.VisitedDwellings)
        assert not any(v.game().Campaign.VisitedGarrisons)
        assert v.read(v.addresses[9][0], 15) == bytes(15)

    yield Case("new-game.forgets-armies", fresh_map)

    yield sample(module, "PrepareCampaign", "unsupported-level-byte", values=[4])
    yield sample(
        module,
        "PlaceInitialHero",
        "town-with-no-free-neighbour",
        values=[0],
        changes={
            f"Campaign.Map.0.{x}.{y}": 7 for x in range(7, 10) for y in range(7, 10)
        },
    )
    def town_start(v):
        g = v.fixture()
        for x in range(7, 10):
            for y in range(7, 10):
                g.Campaign.Map[0][x][y] = 7
        v.set_game(g)
        ready(v, v.invoke("PlaceInitialHero", 0))
        c = v.game().Campaign
        check_start(g.Campaign, c, 0)
        assert max(abs(c.Hero.X - 8), abs(c.Hero.Y - 8)) == 2

    yield Case("start.nearest-grass-beyond-town", town_start)

    def guard_start(v):
        g = v.fixture()
        c = g.Campaign
        guard = c.WanderingArmies[0][0]
        guard.X, guard.Y = 8, 54
        c.Map[0][8][54] = 5
        d = c.Dwellings[0][0]
        d.Species, d.X, d.Y = 12, 7, 54
        p = c.Underground[0][0]
        p.X, p.Y = 6, 55
        c.Map[0][6][55] = 11
        for x in range(7, 10):
            c.Map[0][x][53] = x - 6
        v.set_game(g)
        ready(v, v.invoke("PlaceInitialHero", 1))
        after = v.game().Campaign
        check_start(c, after, 1)
        guard = after.WanderingArmies[0][0]
        assert max(abs(guard.X - 8), abs(guard.Y - 54)) == 1

    yield Case("start.keeps-first-guard", guard_start)
    def no_grass(v):
        g = v.fixture()
        c = g.Campaign
        for col in c.Map[0]:
            col[:] = [48] * 66
        guard = c.WanderingArmies[0][0]
        guard.X, guard.Y = 8, 54
        c.Map[0][8][54] = 5
        v.set_game(g)
        ready(v, v.invoke("PlaceInitialHero", 1, instructions=40_000_000, seconds=15))
        after = v.game().Campaign
        assert bytes(after) == bytes(c)

    yield Case("start.no-land-keeps-guard", no_grass)

    names = {
        f"Campaign.Castles.{island}.{slot}.Name": 255
        for island in range(5)
        for slot in range(5)
    }
    names.update({f"World.CastleNamePool.{i}": 255 for i in range(25)})
    yield sample(module, "GenerateContracts", "missing-castle-names", changes=names)

    def water_orbit(v):
        v.fixture()
        ready(v, v.invoke("PrepareCampaign", 0))
        steps = []

        def coast(vm):
            g = vm.game()
            for i in range(5, 61):
                g.Campaign.Map[0][i][i] = 48
            vm.set_game(g)
            # Both Random(65) coordinates are 40. The diagonal has only water.
            vm.cpu.mem_write(vm.addresses[2][0], struct.pack("<I", 20))

        def walk(vm):
            w = vm.game().World
            steps.append((w.GenerationX, w.GenerationY))
            if len(steps) > 112 and steps[-1] == steps[0]:
                vm.stop("repeated-orbit")

        v.entry_probes[world_point("GenerateTowns")] = coast
        v.entry_probes[world_point("GenerateTowns", "Game.World.GenerationX := Game.World.GenerationX + DX")] = walk
        v.entry_probes[world_point("GenerateCastles")] = lambda vm: vm.stop("coast-found")
        result = v.invoke("GenerateWorld", 0, instructions=20_000_000, seconds=10)
        assert result[1] == {"kind": "coast-found"}, result
        assert steps[0] == (40, 40) and len(steps) >= 112
        c = v.game().Campaign
        assert all(c.Map[0][t.X][t.Y] == 7 for t in c.Towns[0])

    yield Case("coast.retries-all-water-diagonal", water_orbit)

    def local_exit(v):
        v.fixture()
        ready(v, v.invoke("PrepareCampaign", 0))

        def entrance(vm):
            g = vm.game()
            m = g.Campaign.Map[0]
            # The first roll is (40, 40). Only (37, 37) has a free exit.
            for a in range(37, 44):
                for b in range(37, 44):
                    m[a][b] = 48
            m[40][40], m[41][40] = 0, 10
            m[37][37] = m[44][39] = m[45][39] = 0
            vm.set_game(g)
            vm.cpu.mem_write(vm.addresses[2][0], struct.pack("<I", 20))

        v.entry_probes[world_point("GenerateUnderground")] = entrance
        v.entry_probes[world_point("GenerateDwellings")] = lambda vm: vm.stop("placed")
        result = v.invoke("GenerateWorld", 0, instructions=20_000_000, seconds=10)
        assert result[1] == {"kind": "placed"}, result
        c = v.game().Campaign
        assert c.Map[0][41][40] == 10
        assert [(p.X, p.Y) for p in c.Underground[0]] == [(37, 37), (44, 39)]
        assert c.Map[0][38][37] == c.Map[0][45][39] == 0
        seed = 20
        for _ in range(4):
            seed = (seed * 134775813 + 1) & 0xFFFFFFFF
        assert v.read(v.addresses[2][0], 4) == struct.pack("<I", seed)

    yield Case("sites.radius-three-keeps-next-roll", local_exit)

    def crowded(v):
        v.fixture()
        ready(v, v.invoke("PrepareCampaign", 0))
        attempted = []
        select = world_point("SelectSite")

        def block_first(vm, kind):
            # Leave the old terrain check intact, then occupy all three rings.
            del vm.entry_probes[select]
            g = vm.game()
            c = g.Campaign
            m = c.Map[0]
            x, y = 20, 20
            if kind in (8, 9):
                p = c.Underground[0][0]
                x, y = p.X + 1, p.Y
                assert 5 <= x <= 59 and 5 <= y <= 59
            g.World.GenerationX, g.World.GenerationY = x, y
            for a in range(x - 3, x + 4):
                for b in range(y - 3, y + 4):
                    m[a][b] = 10
            m[x][y] = 0
            if kind == 22:
                m[x][y - 1] = 22
                m[x - 1][y - 1], m[x - 1][y] = 0, 22
            elif kind == 5:
                m[x][y] = 22
            elif kind in (8, 9):
                m[x - 1][y] = 11
            elif kind == 2:
                # The guard would remove the town's only berth.
                c.Towns[0][0].X, c.Towns[0][0].Y = x, y + 2
                for a in range(x - 1, x + 2):
                    m[a][y] = m[a][y + 1] = 0
                m[x][y + 1], m[x][y + 2] = 48, 7
            # For the underground entrance the tile to the right has a chest.
            vm.set_game(g)
            attempted.append((kind, x, y))

        def town(vm):
            g = vm.game()
            m = g.Campaign.Map[0]
            m[40][40], m[41][40], m[41][41] = 48, 22, 0
            vm.set_game(g)
            vm.cpu.mem_write(vm.addresses[2][0], struct.pack("<I", 20))

        def enter(vm, kind):
            if attempted and attempted[-1][0] != 2:
                c = vm.game().Campaign
                k, x, y = attempted[-1]
                assert c.Map[0][x][y] == (22 if k == 5 else 0), (k, x, y)
                if k == 22:
                    assert c.Map[0][x - 1][y - 1] == 0
                if k == 8:
                    assert all((d.X, d.Y) != (x, y) for d in c.Dwellings[0])
                    assert c.Map[0][41][41] != 7
            if kind:
                vm.entry_probes[select] = lambda vm: block_first(vm, kind)
            else:
                vm.stop("all-placed")

        for stage, kind in (
            ("GenerateTalkingStones", 22),
            ("GenerateWanderingArmies", 5),
            ("GenerateUnderground", 11),
            ("GenerateDwellings", 8),
            ("GenerateCastles", 2),
            ("GeneratePaperScrolls", 9),
            ("PaintOuterFrame", 0),
        ):
            v.entry_probes[world_point(stage)] = lambda vm, k=kind: enter(vm, k)

        def temporary_berth(vm):
            # Inspect the temporary town before the final pairing replaces it.
            kind, x, y = attempted[-1]
            assert kind == 2
            cells = vm.game().Campaign.Map[0]
            assert cells[x][y] == 0 and cells[x][y + 1] == 48 and cells[x][y + 2] == 7

        v.entry_probes[world_point("PairTowns")] = temporary_berth
        v.entry_probes[world_point("GenerateTowns")] = town
        result = v.invoke("GenerateWorld", 0, instructions=20_000_000, seconds=10)
        assert result[1] == {"kind": "all-placed"}, result
        assert [kind for kind, _, _ in attempted] == [22, 5, 11, 8, 2, 9]

    yield Case("sites.full-three-rings-retry", crowded)

    def impossible_rings(v):
        v.fixture()
        # Also exercise the nonzero replacement for the first island's local seed.
        v.cpu.mem_write(v.addresses[2][0], struct.pack("<I", 46645897))
        ready(v, v.invoke("PrepareCampaign", 0))
        start = world_point("PairTowns")
        original = []

        def force_conflict(vm):
            del vm.entry_probes[start]
            g = vm.game()
            original.extend((t.Name, t.Scroll) for t in g.Campaign.Towns[0])
            # The innermost ring has only four cells. No five castles can fit.
            for castle in g.Campaign.Castles[0]:
                castle.X = castle.Y = 32
            vm.set_game(g)

        v.entry_probes[start] = force_conflict
        ready(v, v.invoke("GenerateWorld", 0, instructions=100_000_000, seconds=35))
        c = v.game().Campaign
        assert v.hits[start] > 5
        assert original == [(t.Name, t.Scroll) for t in c.Towns[0]]
        check_island(c, 0, 0)

    yield Case("pairs.retry-impossible-rings", impossible_rings)

    def paper_collision(v):
        v.fixture()
        ready(v, v.invoke("PrepareCampaign", 0))
        seen = []
        enter = world_point("GeneratePaperScrolls")
        leave = world_point("PaintOuterFrame")
        retry = next(
            p["id"]
            for p in INDEX["points"]
            if p["file"] == "KBGEN.PAS"
            and p["routine"] == "GenerateWorld.GeneratePaperScrolls"
            and p["kind"] == "branch-false"
            and "Random(Game.World.GenerationCount)" in p["source"]
        )

        def fixture_at_entry(vm):
            g = vm.game()
            seed = struct.unpack("<I", vm.read(vm.addresses[2][0], 4))[0]
            s1 = (seed * 134775813 + 1) & 0xFFFFFFFF
            s2 = (s1 * 134775813 + 1) & 0xFFFFFFFF
            x = (s1 * g.World.GenerationCount >> 32) + 5
            y = (s2 * g.World.GenerationLimit >> 32) + 5
            assert 0 <= x < 66 and 0 <= y < 66
            g.Campaign.Map[g.World.GenerationIsland - 1][x][y] = 7
            vm.set_game(g)
            seen.append((g.World.GenerationIsland - 1, x, y))

        def stop_at_exit(vm):
            if seen:
                vm.stop("isolated-procedure-return")

        v.entry_probes[enter] = fixture_at_entry
        v.entry_probes[leave] = stop_at_exit
        result = v.invoke("GenerateWorld", 0, instructions=120_000_000, seconds=30)
        assert result[1] == {"kind": "isolated-procedure-return"}, result
        assert len(seen) == 1 and v.hits[retry] > 0
        island, x, y = seen[0]
        world = v.game().Campaign.Map[island]
        assert world[x][y] == 7
        assert sum(world[a][b] == 9 for a in range(66) for b in range(66)) == 2

    yield Case("paper-scroll.rejects-occupied-candidate", paper_collision)
