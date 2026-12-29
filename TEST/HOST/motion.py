"""Original pursuit directions, contact and map occupancy."""

from cases import Case, ready


def cases(module):
    if module != "KBMOTION":
        return
    for item, full in ((10, False), (10, True), (0, False)):
        def foreign_army(v, item=item, full=full):
            g = v.fixture()
            if full:
                for col in g.Campaign.Map[0]:
                    col[:] = [64] * 66
            g.Campaign.Map[0][30][30] = 8
            a = g.Campaign.WanderingArmies[0][20]
            a.X = a.Y = 30
            v.set_game(g)
            addr = v.addresses[5][0] + 20
            v.cpu.mem_write(addr, bytes([item]))
            ready(v, v.invoke("RemoveWanderingArmy", 1, 20, instructions=8_000_000, seconds=10))
            if not full:
                a.X = 255
                g.Campaign.Map[0][30][29] = item
            assert bytes(v.game().Campaign) == bytes(g.Campaign)
            assert v.read(addr, 1) == bytes([item if full else 0])

        yield Case(f"occupancy.departed-army-{item}.full-{full}", foreign_army)

    def scout(v):
        g = v.fixture()
        g.Campaign.Island = 5
        for slot, x, y in ((0, 28, 28), (20, 32, 32), (6, 33, 30)):
            a = g.Campaign.WanderingArmies[4][slot]
            a.X, a.Y = x, y
            g.Campaign.Map[4][x][y] = 5
        v.set_game(g)
        addr = v.addresses[9][0]
        ready(v, v.invoke("RevealNearbyTiles"))
        known = bytes(12) + bytes([1, 0, 16])
        assert v.read(addr, 15) == known
        ready(v, v.invoke("AdvanceNearbyRoamers", 30, 30))
        assert v.game().Campaign.Map[4][29][29] == 5
        assert v.read(addr, 15) == known
        ready(v, v.invoke("RemoveWanderingArmy", 5, 20))
        assert v.read(addr, 15) == bytes(12) + bytes([1, 0, 0])

    yield Case("scout.follows-army-until-removal", scout)

    def occupied_exit(v):
        g = v.fixture()
        m = g.Campaign.Map[0]
        for x in range(28, 33):
            for y in range(28, 33):
                m[x][y] = 64
        m[30][30], m[30][29], m[31][29], m[31][30] = 5, 10, 12, 28
        m[29][28], m[32][30] = 0, 0
        a = g.Campaign.WanderingArmies[0][20]
        a.X, a.Y = 30, 30
        v.set_game(g)
        v.cpu.mem_write(v.addresses[5][0] + 20, bytes([9]))
        assert ready(v, v.invoke("ClearArrival")) == 5
        after = v.game()
        moved = after.Campaign.WanderingArmies[0][20]
        assert (moved.X, moved.Y) == (29, 28)
        assert (after.World.GenerationX, after.World.GenerationY) == (29, 28)
        m[30][30], m[29][28] = 9, 5
        assert bytes(after.Campaign.Map) == bytes(g.Campaign.Map)
        assert v.read(v.addresses[5][0] + 20, 1) == bytes(1)

    yield Case("arrival.full-first-ring", occupied_exit)

    for target in ((2, 6), None):
        def border(v, target=target):
            g = v.fixture()
            g.Campaign.Hero.X = g.Campaign.Hero.Y = 2
            m = g.Campaign.Map[0]
            for col in m:
                col[:] = [64] * 66
            m[2][2] = 12
            g.World.WizardPosition.X = g.World.WizardPosition.Y = 2
            if target:
                m[target[0]][target[1]] = 0
            v.set_game(g)
            result = ready(v, v.invoke("ClearArrival", instructions=8_000_000, seconds=10))
            after = v.game()
            if target:
                assert result == 12
                assert (after.World.WizardPosition.X, after.World.WizardPosition.Y) == target
                m[2][2], m[target[0]][target[1]] = 0, 12
                assert bytes(after.Campaign.Map) == bytes(g.Campaign.Map)
            else:
                assert result == 0 and bytes(after.Campaign) == bytes(g.Campaign)

        yield Case(f"arrival.border-{'open' if target else 'full'}", border)

    def stale_guard(v):
        g = v.fixture()
        g.Campaign.Map[0][30][30] = 5
        v.set_game(g)
        assert ready(v, v.invoke("ClearArrival")) == 0
        assert v.game().Campaign.Map[0][30][30] == 0

    yield Case("arrival.missing-army", stale_guard)

    def origin(v):
        g = v.fixture()
        g.Campaign.Hero.X, g.Campaign.Hero.Y = 31, 29
        g.World.GenerationX, g.World.GenerationY = 31, 29
        v.set_game(g)
        ready(v, v.invoke("AdvanceNearbyRoamers", 30, 30))
        view = v.game().Runtime
        assert (view.ViewportLeftX, view.ViewportTopY) == (28, 28)
        ready(v, v.invoke("RevealNearbyTiles"))
        view = v.game().Runtime
        assert (view.ViewportLeftX, view.ViewportTopY) == (29, 27)

    yield Case("pursuit.start-and-reveal-end", origin)

    for destination in (9, 10):

        def collectible(v, destination=destination):
            g = v.fixture()
            g.Campaign.Map[0][28][28] = 5
            g.Campaign.Map[0][29][29] = destination
            g.Campaign.WanderingArmies[0][0].X = 28
            g.Campaign.WanderingArmies[0][0].Y = 28
            v.set_game(g)
            ready(v, v.invoke("AdvanceNearbyRoamers", g.Campaign.Hero.X, g.Campaign.Hero.Y))
            after = v.game().Campaign
            assert after.Map[0][29][29] == 5 and after.Map[0][28][28] == 0
            assert (after.WanderingArmies[0][0].X, after.WanderingArmies[0][0].Y) == (
                29,
                29,
            )

            g = v.game()
            g.World.GenerationX = 31
            v.set_game(g)
            ready(v, v.invoke("AdvanceNearbyRoamers", g.Campaign.Hero.X, g.Campaign.Hero.Y))
            assert v.game().Campaign.Map[0][29][29] == destination, "army erased item"

        yield Case(f"movement.restores-collectible-{destination}", collectible)

        def mage(v, destination=destination):
            g = v.fixture()
            g.World.MagePosition.X = g.World.MagePosition.Y = 28
            g.Campaign.Map[0][28][28] = 28
            g.Campaign.Map[0][29][29] = destination
            v.set_game(g)
            ready(v, v.invoke("AdvanceNearbyRoamers", g.Campaign.Hero.X, g.Campaign.Hero.Y))
            assert v.game().Campaign.Map[0][29][29] == 28
            g = v.game()
            g.World.GenerationX = 31
            v.set_game(g)
            ready(v, v.invoke("AdvanceNearbyRoamers", g.Campaign.Hero.X, g.Campaign.Hero.Y))
            assert v.game().Campaign.Map[0][29][29] == destination, "mage erased item"

        yield Case(f"movement.mage-restores-{destination}", mage)
    for grace, late_row in ((0, False), (1, True)):

        def scan(v, grace=grace, late_row=late_row):
            g = v.fixture()
            y = 32 if late_row else 28
            g.Campaign.Map[0][28][y] = 5
            g.Campaign.EnemyGrace = grace
            g.Campaign.WanderingArmies[0][1].X = 28
            g.Campaign.WanderingArmies[0][1].Y = y
            v.set_game(g)
            ready(v, v.invoke("AdvanceNearbyRoamers", g.Campaign.Hero.X, g.Campaign.Hero.Y))
            after = v.game().Campaign
            assert after.WanderingArmies[0][1].X == (28 if grace else 29)
            assert after.WanderingArmies[0][1].Y == (y if grace else 29)

        yield Case(f"scan.skip-wrong-x.grace-{grace}.late-row-{late_row}", scan)
    for island in (1, 5):

        def reveal(v, island=island):
            g = v.fixture()
            g.Campaign.Island = island
            v.set_game(g)
            ready(v, v.invoke("RevealNearbyTiles"))
            flags = v.game().Campaign.Flags.Discovery
            for i in range(5):
                for x in range(27, 34):
                    for y in range(27, 34):
                        assert flags[i][x][y] == int(
                            i == island - 1 and 28 <= x <= 32 and 28 <= y <= 32
                        )

        yield Case(f"reveal.island-{island}", reveal)
    for tile in (5, 28):
        for dx in range(-2, 3):
            for dy in range(-2, 3):
                if dx == dy == 0:
                    continue
                for blocked in (False, True):
                    if blocked and max(abs(dx), abs(dy)) < 2:
                        continue

                    def move(v, tile=tile, dx=dx, dy=dy, blocked=blocked):
                        g = v.fixture()
                        x, y = 30 + dx, 30 + dy
                        tx = x - (dx > 0) + (dx < 0)
                        ty = y - (dy > 0) + (dy < 0)
                        g.Runtime.WorldMapRedraw = 30
                        g.Campaign.Map[0][x][y] = tile
                        if tile == 5:
                            g.Campaign.WanderingArmies[0][0].X = x
                            g.Campaign.WanderingArmies[0][0].Y = 255
                            g.Campaign.WanderingArmies[0][1].X = x
                            g.Campaign.WanderingArmies[0][1].Y = y
                        else:
                            g.World.MagePosition.X = x
                            g.World.MagePosition.Y = y
                        if (tx, ty) == (30, 30):
                            tx, ty = x, y
                        if blocked:
                            g.Campaign.Map[0][tx][ty] = 7
                        v.set_game(g)
                        ready(v, v.invoke("AdvanceNearbyRoamers", g.Campaign.Hero.X, g.Campaign.Hero.Y))
                        after = v.game()
                        c = after.Campaign
                        position = (
                            c.WanderingArmies[0][1]
                            if tile == 5
                            else after.World.MagePosition
                        )
                        assert (position.X, position.Y) == (
                            (x, y) if blocked else (tx, ty)
                        )
                        assert c.Map[0][position.X][position.Y] == tile
                        assert after.Runtime.WorldMapRedraw == 29
                        assert all(
                            c.Map[0][a][b] not in (254, 255)
                            for a in range(28, 33)
                            for b in range(28, 33)
                        )

                    yield Case(
                        f"move.tile-{tile}.dx-{dx}.dy-{dy}.blocked-{blocked}", move
                    )

    def grace(v):
        g = v.fixture()
        g.Campaign.EnemyGrace = 1
        g.Campaign.Map[0][28][28] = 5
        g.Campaign.WanderingArmies[0][0].X = 28
        g.Campaign.WanderingArmies[0][0].Y = 28
        v.set_game(g)
        ready(v, v.invoke("AdvanceNearbyRoamers", g.Campaign.Hero.X, g.Campaign.Hero.Y))
        after = v.game().Campaign
        assert after.EnemyGrace == 0 and after.Map[0][28][28] == 5
        assert (after.WanderingArmies[0][0].X, after.WanderingArmies[0][0].Y) == (
            28,
            28,
        )

    yield Case("enemy-grace.postpones-one-army", grace)

    def pursue(v, g, x, y):
        g.World.GenerationX, g.World.GenerationY = x, y
        v.set_game(g)
        ready(v, v.invoke("AdvanceNearbyRoamers", g.Campaign.Hero.X, g.Campaign.Hero.Y))
        g = v.game()
        g.Campaign.Hero.X, g.Campaign.Hero.Y = x, y
        return g

    def setup(v, x, y):
        g = v.fixture()
        a = g.Campaign.WanderingArmies[0][0]
        a.X, a.Y = x, y
        g.Campaign.Map[0][x][y] = 5
        return g

    def check(g, x, y):
        a = g.Campaign.WanderingArmies[0][0]
        assert (a.X, a.Y) == (x, y), (a.X, a.Y, x, y)
        assert g.Campaign.Map[0][x][y] == 5

    def corner(v):
        g = setup(v, 31, 28)
        g = pursue(v, g, 31, 30)
        check(g, 30, 29)
        g = pursue(v, g, 32, 30)
        check(g, 31, 30)

    yield Case("movement.two-steps-east", corner)

    def outside(v):
        g = setup(v, 27, 31)
        g = pursue(v, g, 29, 31)
        check(g, 27, 31)
        g = pursue(v, g, 28, 31)
        check(g, 28, 31)
        g.Campaign.Hero.X = 20
        check(pursue(v, g, 19, 30), 28, 31)

    yield Case("movement.only-in-starting-window", outside)

    def forget(v):
        g = setup(v, 32, 30)
        g = pursue(v, g, 29, 30)
        check(g, 31, 30)
        g.Campaign.Hero.X = 20
        check(pursue(v, g, 19, 30), 31, 30)

    yield Case("movement.no-tracking-after-teleport", forget)

    def absent(v):
        g = v.fixture()
        g.Campaign.Map[0][29][29] = 5
        after = pursue(v, g, 30, 30)
        assert after.Campaign.Map[0][29][29] == 5
        assert after.Campaign.Map[0][30][30] == 0

    yield Case("movement.no-army-slot", absent)

    def priority(v):
        g = setup(v, 30, 29)
        a = g.Campaign.WanderingArmies[0][20]
        a.X, a.Y = 29, 31
        g.Campaign.Map[0][29][31] = 5
        g = pursue(v, g, 29, 30)
        check(g, 30, 29)
        a = g.Campaign.WanderingArmies[0][20]
        assert (a.X, a.Y) == (29, 30)
        assert g.Campaign.Map[0][29][31] == 0 and g.Campaign.Map[0][29][30] == 5

    yield Case("movement.first-column-claims-target", priority)

    def approach(v):
        g = setup(v, 29, 29)
        a = g.Campaign.WanderingArmies[0][1]
        a.X, a.Y = 32, 30
        g.Campaign.Map[0][32][30] = 5
        g = pursue(v, g, 31, 30)
        check(g, 29, 29)
        assert g.Campaign.Map[0][30][30] == 0 and g.Campaign.Map[0][31][30] == 5

    yield Case("movement.rear-army-approach", approach)

    def queue(v):
        g = setup(v, 31, 30)
        a = g.Campaign.WanderingArmies[0][1]
        a.X, a.Y = 32, 30
        g.Campaign.Map[0][32][30] = 5
        g = pursue(v, g, 29, 30)
        check(g, 30, 30)
        assert g.Campaign.Map[0][31][30] == 5 and g.Campaign.Map[0][32][30] == 0

    yield Case("movement.second-army-follows-first", queue)

    def grace(v):
        g = setup(v, 29, 30)
        g.Campaign.EnemyGrace = 1
        a = g.Campaign.WanderingArmies[0][1]
        a.X, a.Y = 31, 30
        g.Campaign.Map[0][31][30] = 5
        g = pursue(v, g, 30, 30)
        check(g, 29, 30)
        assert g.Campaign.EnemyGrace == 0 and g.Campaign.Map[0][30][30] == 0
        assert g.Campaign.WanderingArmies[0][1].X == 31
        assert (g.World.GenerationX, g.World.GenerationY) == (31, 30)

    yield Case("movement.grace-per-army", grace)

    for terrain in (1, 2, 3, 7, 8, 11, 18, 22, 32, 47, 48, 63, 64, 80):
        def blocked(v, terrain=terrain):
            g = setup(v, 28, 30)
            g.Campaign.Map[0][29][30] = terrain
            g = pursue(v, g, 30, 30)
            check(g, 28, 30)
            assert g.Campaign.Map[0][29][30] == terrain

        yield Case(f"movement.no-detour-{terrain}", blocked)

    def sailing(v):
        g = setup(v, 28, 30)
        g.Runtime.HeroOnShip = True
        g.Campaign.Map[0][30][30] = 48
        g.Campaign.Map[0][30][31] = 63
        seed = (16).to_bytes(4, "little")
        v.cpu.mem_write(v.addresses[2][0], seed)
        check(pursue(v, g, 30, 31), 29, 30)
        assert v.read(v.addresses[2][0], 4) == seed

    yield Case("movement.ship-no-random-roll", sailing)

    def all_steps(v):
        for x in range(28, 33):
            for y in range(28, 33):
                if (x, y) == (30, 30):
                    continue
                for tx in range(29, 32):
                    for ty in range(29, 32):
                        g = setup(v, x, y)
                        if max(abs(tx - x), abs(ty - y)) <= 1:
                            target = (tx, ty)
                        else:
                            target = (x + (x < 30) - (x > 30), y + (y < 30) - (y > 30))
                        if target == (30, 30) and (tx, ty) == target:
                            target = (x, y)
                        check(pursue(v, g, tx, ty), *target)

    yield Case("movement.all-directions-and-wait", all_steps)
