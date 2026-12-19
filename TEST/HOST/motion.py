"""Coordinate and marker oracles for the original viewport assembly."""

from cases import Case, ready


def cases(module):
    if module != "KBMOTION":
        return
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
                        if blocked:
                            g.Campaign.Map[0][tx][ty] = 7
                            if tile == 5 and abs(dx) + abs(dy) == 3:
                                g.Campaign.Map[0][tx if abs(dx) == 2 else x][
                                    ty if abs(dy) == 2 else y
                                ] = 7
                        if tile == 5 and abs(dx) + abs(dy) == 3:
                            if abs(dx) == 2:
                                ty = y
                            else:
                                tx = x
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

    def flank(v):
        g = setup(v, 32, 31)
        g.Campaign.Map[0][31][30] = 64
        check(pursue(v, g, 29, 30), 31, 31)

    yield Case("sight.open-flank", flank)

    def hidden(v):
        g = setup(v, 32, 31)
        g.Campaign.Map[0][31][30] = 64
        g.Campaign.Map[0][31][31] = 80
        check(pursue(v, g, 30, 30), 32, 31)

    yield Case("sight.closed-flank", hidden)

    def trail(v):
        g = setup(v, 32, 32)
        g.Campaign.Map[0][30][29] = 3
        g = pursue(v, g, 29, 29)
        check(g, 31, 31)
        g = pursue(v, g, 28, 28)
        check(g, 30, 30)
        g = pursue(v, g, 27, 27)
        check(g, 30, 30)
        g = pursue(v, g, 28, 28)
        check(g, 30, 30)
        g = pursue(v, g, 29, 29)
        check(g, 29, 29)

    yield Case("sight.last-seen-stop-rediscover", trail)

    def outside(v):
        g = setup(v, 32, 30)
        g.Campaign.Map[0][31][30] = 9
        g = pursue(v, g, 29, 30)
        check(g, 31, 30)
        g.Campaign.Hero.X = 20
        g = pursue(v, g, 19, 30)
        check(g, 30, 30)
        assert g.Campaign.Map[0][31][30] == 9

    yield Case("sight.hero-teleports", outside)

    def leave_window(v):
        g = setup(v, 32, 30)
        g = pursue(v, g, 29, 30)
        check(g, 31, 30)
        g.Campaign.Hero.X = 33
        g.Campaign.Map[0][32][30] = 64
        g = pursue(v, g, 34, 30)
        check(g, 30, 30)
        assert g.Campaign.Map[0][31][30] == 0

    yield Case("sight.last-step-outside-window", leave_window)

    def absent(v):
        g = v.fixture()
        g.Campaign.Map[0][29][29] = 5
        assert pursue(v, g, 30, 30).Campaign.Map[0][29][29] == 5

    yield Case("sight.no-army-slot", absent)

    def grace_remaining(v):
        g = setup(v, 32, 30)
        g.Campaign.EnemyGrace = 2
        g = pursue(v, g, 30, 30)
        check(g, 32, 30)
        assert g.Campaign.EnemyGrace == 1

    yield Case("sight.grace-still-active", grace_remaining)

    def escape_south(v):
        g = setup(v, 29, 30)
        g.Campaign.Map[0][29][31] = 80
        g.Campaign.Map[0][30][32] = 80
        g = pursue(v, g, 31, 31)
        check(g, 30, 30)
        g = pursue(v, g, 31, 32)
        check(g, 30, 31)
        assert g.Campaign.Map[0][31][32] == 0

    yield Case("pursuit.southeast-then-south", escape_south)

    def blocked_straight(v):
        g = setup(v, 29, 30)
        g.Campaign.Map[0][30][30] = 64
        g.Campaign.Hero.Y = 31
        check(pursue(v, g, 31, 31), 30, 31)

    yield Case("pursuit.diagonal-around-forest", blocked_straight)

    for cover in (1, 2, 3, 7, 8, 11, 18, 64, 80):
        def search(v, cover=cover):
            g = setup(v, 29, 31)
            g.Campaign.Map[0][30][31] = cover
            g = pursue(v, g, 31, 31)
            check(g, 30, 30)
            g = pursue(v, g, 32, 31)
            check(g, 30, 30)
            g = pursue(v, g, 31, 30)
            check(g, 31, 30)
            assert g.Campaign.Map[0][30][31] == cover

        yield Case(f"pursuit.search-one-turn-behind-cover-{cover}", search)

    def clear_field(v):
        g = setup(v, 28, 30)
        g = pursue(v, g, 29, 29)
        check(g, 29, 29)

    yield Case("pursuit.direct-capture", clear_field)

    for terrain in (22, 32, 47, 48, 63):
        def detour(v, terrain=terrain):
            g = setup(v, 29, 31)
            g.Campaign.Map[0][30][31] = terrain
            g = pursue(v, g, 31, 31)
            check(g, 30, 30)
            g = pursue(v, g, 32, 31)
            check(g, 31, 30)
            assert g.Campaign.Map[0][30][31] == terrain

        yield Case(f"pursuit.detour-{terrain}", detour)

    def other_side(v):
        g = setup(v, 28, 30)
        g.Campaign.Map[0][29][30] = 48
        g.Campaign.Map[0][29][31] = 64
        check(pursue(v, g, 30, 30), 29, 29)

    yield Case("pursuit.only-open-side", other_side)

    def diagonal_sand(v):
        g = setup(v, 28, 28)
        g.Campaign.Map[0][29][29] = 32
        g.Campaign.Map[0][28][29] = 48
        check(pursue(v, g, 30, 30), 29, 28)

    yield Case("pursuit.diagonal-sand", diagonal_sand)

    def mirrored(v):
        g = setup(v, 29, 29)
        g.Campaign.Map[0][30][29] = 48
        check(pursue(v, g, 31, 29), 30, 30)

    yield Case("pursuit.mirrored-detour", mirrored)

    def grace_during_pursuit(v):
        g = setup(v, 28, 30)
        g = pursue(v, g, 30, 30)
        check(g, 29, 30)
        g.Campaign.EnemyGrace = 1
        g = pursue(v, g, 31, 30)
        check(g, 29, 30)
        assert g.Campaign.EnemyGrace == 0

    yield Case("pursuit.grace-during-chase", grace_during_pursuit)

    def stone_between_buildings(v):
        g = setup(v, 28, 30)
        g.Campaign.Map[0][29][30] = 22
        g.Campaign.Map[0][29][29] = 7
        g.Campaign.Map[0][29][31] = 8
        g = pursue(v, g, 30, 30)
        check(g, 28, 30)
        assert g.Campaign.Map[0][29][30] == 22

    yield Case("pursuit.stone-no-open-detour", stone_between_buildings)

    def sailing(v):
        g = setup(v, 28, 30)
        g.Runtime.ShipAbandonBlocked = True
        g.Campaign.Map[0][30][30] = 48
        g.Campaign.Map[0][30][31] = 63
        g.Campaign.Map[0][30][32] = 48
        return g

    def separate_rolls(v):
        g = sailing(v)
        second = g.Campaign.WanderingArmies[0][1]
        second.X, second.Y = 32, 30
        g.Campaign.Map[0][32][30] = 5
        # При зерне 1 выпадают 0 и 1.
        v.cpu.mem_write(v.addresses[2][0], (1).to_bytes(4, "little"))
        g = pursue(v, g, 30, 31)
        check(g, 29, 30)
        second = g.Campaign.WanderingArmies[0][1]
        assert (second.X, second.Y) == (32, 30)
        assert g.Campaign.Map[0][32][30] == 5

    yield Case("pursuit.ship-independent-rolls", separate_rolls)

    def next_step(v):
        g = sailing(v)
        # При зерне 16 выпадают 1 и 0. После пропуска армия может снова пойти.
        v.cpu.mem_write(v.addresses[2][0], (16).to_bytes(4, "little"))
        g = pursue(v, g, 30, 31)
        check(g, 28, 30)
        check(pursue(v, g, 30, 32), 29, 31)

    yield Case("pursuit.ship-next-step", next_step)

    for destination in (0, 32):
        def landing(v, destination=destination):
            g = sailing(v)
            g.Campaign.Map[0][30][31] = destination
            seed = (16).to_bytes(4, "little")
            v.cpu.mem_write(v.addresses[2][0], seed)
            check(pursue(v, g, 30, 31), 29, 30)
            assert v.read(v.addresses[2][0], 4) == seed

        yield Case(f"pursuit.ship-landing-{destination}", landing)
