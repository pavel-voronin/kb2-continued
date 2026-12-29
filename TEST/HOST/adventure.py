"""Local world effects with independent coordinate and visibility checks."""

import ctypes as C
import struct
from cases import Case, ready
from runtime import Creature, far, linear


def cases(module):
    if module == "KBAPP":
        for free in (0, 1):
            def delayed_actor(v, free=free):
                g = v.fixture()
                c = g.Campaign
                c.Woodcutters = 2
                c.Flags.ShipOwned = g.Runtime.HeroOnShip = True
                g.World.WizardPosition.X, g.World.WizardPosition.Y = 28, 28
                g.World.MagePosition.X, g.World.MagePosition.Y = 29, 28
                c.Map[0][28][28], c.Map[0][29][28], c.Map[0][30][30] = 12, 28, 48
                for col in c.Map[1]:
                    col[:] = [64] * 66
                c.Map[1][3][3], c.Map[1][4][3] = 48, 48
                c.Map[1][28][28], c.Map[1][29][28] = 8, 7
                if free:
                    c.Map[1][21][21] = 0
                g.Runtime.LastScan = 49
                v.set_game(g)
                v.cpu.mem_write(v.addresses[6][0], bytes([9]))
                v.real.update(("SeaVoyage", "EnterIsland", "PlaceRoamingObject", "LeaveMageTile",
                               "MoveRoamer", "AdvanceNearbyRoamers", "LocateViewportBuffer"))
                ready(v, v.invoke("DispatchCommand", keys=[50], instructions=12_000_000, seconds=12))
                after = v.game().Campaign
                assert after.Island == 2 and after.Map[0][28][28] == 0 and after.Map[0][29][28] == 9
                assert after.Map[1][28][28] == 8 and after.Map[1][29][28] == 7
                assert bytes(after.Map[1]).count(12) == free and bytes(after.Map[1]).count(28) == 0
                # Clear enough forest for both actors to reappear.
                v.real.add("WorkersMenu")
                for direction in (80, 72)[:2 - free]:
                    v.scans.append(17)
                    ready(v, v.invoke("WaitForCommand", keys=[50, (direction,)], instructions=5_000_000))
                    ready(v, v.invoke("DispatchCommand"))
                assert v.game().Campaign.Woodcutters == free
                v.scans.append(77)
                ready(v, v.invoke("WaitForCommand", keys=[27], instructions=5_000_000))
                ready(v, v.invoke("DispatchCommand"))
                ready(v, v.invoke("ResolveMovement", instructions=5_000_000))
                g = v.game()
                m = g.Campaign.Map[1]
                assert (g.Campaign.Hero.X, g.Campaign.Hero.Y) == (4, 3)
                assert m[28][28] == 8 and m[29][28] == 7
                for p, tile in ((g.World.WizardPosition, 12), (g.World.MagePosition, 28)):
                    assert bytes(m).count(tile) == 1 and m[p.X][p.Y] == tile

            yield Case(f"occupancy.island-delayed-roamer-{free}", delayed_actor)

    if module == "KBWORLD":
        for island in (1, 5):
            for slot in (0, 20, None):

                def boundary(v, island=island, slot=slot):
                    g = v.fixture()
                    g.Campaign.Island = 5 if island == 1 else 1
                    army = g.Campaign.WanderingArmies[island - 1]
                    army[0].X, army[0].Y = 30, 31
                    other = g.Campaign.WanderingArmies[1 if island == 1 else 0][0]
                    other.X = other.Y = 30
                    if slot is not None:
                        army[slot].X = army[slot].Y = 30
                    v.set_game(g)
                    assert ready(v, v.invoke("FindWanderingArmy", island, 30, 30)) == (
                        -1 if slot is None else slot)
                    assert bytes(v.game().Campaign) == bytes(g.Campaign)

                yield Case(f"army-lookup.boundary.island-{island}.slot-{slot}", boundary)

        for current in (1, 5):
            for island, slot in ((1, 2), (5, 7)):

                def lookup(v, current=current, island=island, slot=slot):
                    g = v.fixture()
                    g.Campaign.Island = current
                    for land, index in ((0, 2), (4, 7)):
                        g.Campaign.WanderingArmies[land][index].X = 30
                        g.Campaign.WanderingArmies[land][index].Y = 30
                    v.set_game(g)
                    assert ready(v, v.invoke("FindWanderingArmy", island, 30, 30)) == slot
                    assert v.game().Campaign.Island == current

                yield Case(f"army-lookup.current-{current}.island-{island}", lookup)

        def foreign_tile(v):
            g = v.fixture()
            g.World.WizardPosition.X, g.World.WizardPosition.Y = 29, 30
            g.World.MagePosition.X, g.World.MagePosition.Y = 30, 31
            g.Campaign.Map[0][29][30], g.Campaign.Map[0][30][31] = 8, 7
            v.set_game(g)
            ready(v, v.invoke("EnterIsland", 2))
            assert bytes(v.game().Campaign.Map[0]) == bytes(g.Campaign.Map[0])

        yield Case("occupancy.departure-preserves-foreign-tiles", foreign_tile)

        def no_wizard_space(v):
            g = v.fixture()
            for col in g.Campaign.Map[0]:
                col[:] = [64] * 66
            v.set_game(g)
            p = v.alloc(bytes((29, 30)))
            ready(v, v.invoke("PlaceRoamingObject", 1, 12, p, instructions=4_000_000))
            assert bytes(v.game().Campaign) == bytes(g.Campaign)
            assert v.read(linear(p), 2) == bytes((29, 30))

        yield Case("occupancy.no-wizard-space", no_wizard_space)

        for free in (False, True):
            def packed(v, free=free):
                g = v.fixture()
                for column in g.Campaign.Map[0]:
                    column[:] = [64] * 66
                if free:
                    g.Campaign.Map[0][3][3] = 0
                v.set_game(g)
                ready(v, v.invoke("RelocateArmy", 1, 20, instructions=4_000_000))
                if free:
                    g.Campaign.Map[0][3][3] = 5
                    a = g.Campaign.WanderingArmies[0][20]
                    a.X = a.Y = 3
                assert bytes(v.game().Campaign) == bytes(g.Campaign)

            yield Case(f"occupancy.random-army.free-{free}", packed)

    if module == "KBHERO":
        for actor, item in ((5, 9), (28, 10)):
            def tornado_full(v, actor=actor, item=item):
                g = v.fixture()
                for column in g.Campaign.Map[0]:
                    column[:] = [64] * 66
                g.Campaign.TornadoCharges = 1
                g.Campaign.Map[0][30][30] = 0
                g.Campaign.Map[0][30][29] = actor
                a = g.Campaign.WanderingArmies[0][20] if actor == 5 else g.World.MagePosition
                a.X, a.Y = 30, 29
                v.set_game(g)
                addr = v.addresses[5][0] + 20 if actor == 5 else v.addresses[6][0]
                v.cpu.mem_write(addr, bytes([item]))
                v.real.update(("FindWanderingArmy", "RelocateArmy", "LeaveMageTile", "PlaceRoamingObject"))
                ready(v, v.invoke("CastTornado", instructions=4_000_000))
                g.Campaign.TornadoCharges = 0
                assert bytes(v.game().Campaign) == bytes(g.Campaign)
                assert v.read(addr, 1) == bytes([item])

            yield Case(f"occupancy.tornado-full.actor-{actor}", tornado_full)

    if module == "KBEVENTS":
        for stat, donor, effect, count, expected in (
            ("Attack", 24, 2, 2499, 400),
            ("Attack", 24, 2, 2500, 400),
            ("Defense", 23, 3, 999, 1000),
            ("Defense", 23, 3, 1000, 1000),
        ):
            for separate in (False, True):

                def workshop_transfer(
                    v, stat=stat, donor=donor, effect=effect,
                    count=count, expected=expected, separate=separate,
                ):
                    g = v.fixture()
                    c = g.Campaign
                    c.Difficulty = 3
                    c.MagicPower = 12
                    c.RitualPower = 100
                    c.RitualStoneIsland = c.Island = 1
                    c.RitualStonePosition.X = g.World.GenerationX = c.Hero.X = 30
                    c.RitualStonePosition.Y = g.World.GenerationY = 30
                    c.Hero.Y = 31
                    for i in range(8):
                        c.Flags.SpellAvailable[i] = i in (0, effect)
                    for unit in c.Army:
                        unit.Species = 100
                    g.Veterans.Player = 3 if separate else 1
                    c.Army[0].Species = 0 if separate else donor
                    c.Army[0].Count = 20 if separate else count
                    if separate:
                        c.Army[1].Species = donor
                        c.Army[1].Count = count
                    v.set_game(g)
                    v.responses["CountRitualSpells"] = 2
                    v.scans.extend([28, 28, 80, 28, 28, 1] if separate else [28, 28, 1])
                    ready(v, v.invoke("TalkingStoneVisit"))
                    after = v.game().Campaign
                    assert v.game().Veterans.Player == 0
                    mutant = after.Army[0].Species
                    assert 25 <= mutant < 30, mutant
                    assert after.Army[0].Count == (20 if separate else count)
                    assert after.Army[1].Species == 100
                    record_size = C.sizeof(Creature)
                    creature = Creature.from_buffer_copy(
                        v.read(v.addresses[1][0] + mutant * record_size, record_size)
                    )
                    value = getattr(creature, stat)
                    assert value == expected, (value, expected)

                mode = "transfer" if separate else "creation"
                yield Case(f"workshop-{stat.lower()}.{mode}.{count}", workshop_transfer)
        return
    if module == "KBWORLD":
        def leave_mage_tile(v):
            g = v.fixture()
            g.Campaign.Map[4][31][29] = 28
            v.set_game(g)
            v.cpu.mem_write(v.addresses[6][0], bytes([9]))
            ready(v, v.invoke("LeaveMageTile", 5, v.alloc(bytes((31, 29)))))
            assert v.game().Campaign.Map[4][31][29] == 9
            assert v.read(v.addresses[6][0], 1) == bytes(1)

        yield Case("mage.restores-scroll-on-own-island", leave_mage_tile)

        def change_island(v):
            g = v.fixture()
            g.World.MagePosition.X, g.World.MagePosition.Y = 31, 29
            g.World.WizardPosition.X, g.World.WizardPosition.Y = 28, 28
            g.Campaign.Map[0][28][28] = 12
            g.Campaign.Map[0][31][29] = 28
            v.set_game(g)
            v.cpu.mem_write(v.addresses[6][0], bytes([10]))
            ready(v, v.invoke("EnterIsland", 2))
            assert v.game().Campaign.Map[0][28][28] == 0
            assert v.game().Campaign.Map[0][31][29] == 10
            assert v.read(v.addresses[6][0], 1) == bytes(1)

        yield Case("mage.leaves-treasure-on-island-change", change_island)
        return
    if module == "KBSESS":
        def victory(v):
            g = v.fixture()
            g.Campaign.Map[0][30][29] = 5
            army = g.Campaign.WanderingArmies[0][20]
            army.X, army.Y = 30, 29
            v.set_game(g)
            v.cpu.mem_write(v.addresses[5][0] + 20, bytes([10]))
            ready(v, v.invoke("VictoryReport", 20, 5))
            assert v.game().Campaign.Map[0][30][29] == 10
            assert v.read(v.addresses[5][0] + 20, 1) == bytes(1)
            assert v.game().Campaign.Hero.Y == 30

        yield Case("army.victory-reveals-treasure", victory)
        return
    if module == "KBVISIT":
        for caught in (False, True):
            def refuse(v, caught=caught):
                g = v.fixture()
                g.Campaign.Flags.ArmyAvailable = True
                g.World.GenerationY = 29
                g.Campaign.Map[0][30][29] = 5
                army = g.Campaign.WanderingArmies[0][0]
                army.X, army.Y = 30, 29
                v.set_game(g)
                v.scans.append(49)
                ready(v, v.invoke("WanderingArmyVisit", caught))
                assert any(n == "Battle" for _, n, _ in v.calls) == caught

            yield Case(f"army.answer-no.caught-{caught}", refuse)

        for item in (9, 10):
            def offer(v, item=item):
                g = v.fixture()
                g.World.GenerationY = 29
                g.Campaign.Map[0][30][29] = 5
                a = g.Campaign.WanderingArmies[0][20]
                a.X, a.Y = 30, 29
                v.set_game(g)
                v.cpu.mem_write(v.addresses[5][0] + 20, bytes([item]))
                def join(vm, args):
                    state = vm.game()
                    state.Campaign.Map[0][30][29] = 0
                    vm.set_game(state)
                    return 1

                ready(v, v.invoke("WanderingArmyVisit", False, responses={"ArmyReport": join}))
                assert v.game().Campaign.Map[0][30][29] == item, "lost item after join offer"
                assert v.game().Campaign.WanderingArmies[0][20].X == 255
                assert v.read(v.addresses[5][0] + 20, 1) == bytes(1)
                assert not any(n == "Battle" for _, n, _ in v.calls)

            yield Case(f"army.offer-reveals-item-{item}", offer)

        for island in (1, 5):
            for slot in (20, None):

                def regrow_boundary(v, current=island, slot=slot):
                    g = v.fixture()
                    g.Campaign.Island = current
                    g.Campaign.Hero.X = g.World.GenerationX = 31
                    g.Campaign.Hero.Y = g.World.GenerationY = 30
                    g.Runtime.RegrowthPosition.X = g.Runtime.RegrowthPosition.Y = 30
                    g.Runtime.RegrowthCountdown = 1
                    g.Campaign.WanderingArmies[4][2].X = 25
                    g.Campaign.WanderingArmies[4][2].Y = 25
                    g.Campaign.Map[4][25][25] = 5
                    g.Campaign.Map[4][30][30] = 5
                    if slot is not None:
                        g.Campaign.WanderingArmies[4][slot].X = 30
                        g.Campaign.WanderingArmies[4][slot].Y = 30
                    v.set_game(g)
                    if slot is not None:
                        g.Campaign.WanderingArmies[4][slot].X = 255
                    g.Campaign.Map[4][30][30] = 80
                    ready(v, v.invoke("RegrowMountain"))
                    after = v.game()
                    assert bytes(after.Campaign) == bytes(g.Campaign)
                    assert after.Runtime.RegrowthCountdown == 0
                    assert after.Runtime.RegrowthPosition.X == 100

                yield Case(f"regrowth.lookup-boundary.hero-{island}.slot-{slot}", regrow_boundary)
        for current in (1, 5):
            def regrow(v, current=current):
                g = v.fixture()
                g.Campaign.Island = current
                g.Runtime.RegrowthPosition.X = 30
                g.Runtime.RegrowthPosition.Y = 30
                g.Runtime.RegrowthCountdown = 1
                g.World.GenerationX = 31
                g.World.GenerationY = 30
                for land, slot, x, y in ((0, 2, 30, 30), (4, 2, 25, 25), (4, 7, 30, 30)):
                    army = g.Campaign.WanderingArmies[land][slot]
                    army.X, army.Y = x, y
                    g.Campaign.Map[land][x][y] = 5
                v.set_game(g)
                g.Campaign.WanderingArmies[4][7].X = 255
                g.Campaign.Map[4][30][30] = 80
                addr = v.addresses[9][0] + 12
                v.cpu.mem_write(addr, bytes([132]))
                ready(v, v.invoke("RegrowMountain"))
                assert v.read(addr, 1) == bytes([4])
                after = v.game()
                assert bytes(after.Campaign.WanderingArmies) == bytes(g.Campaign.WanderingArmies)
                assert bytes(after.Campaign.Map) == bytes(g.Campaign.Map)
                assert after.Campaign.Island == current
                assert after.Runtime.RegrowthCountdown == 0
                assert after.Runtime.RegrowthPosition.X == 100

            yield Case(f"regrowth.army-on-island-5.hero-{current}", regrow)

            for slot in (0, 20, None):

                def visit(v, current=current, slot=slot):
                    g = v.fixture()
                    g.Campaign.Island = current
                    g.Campaign.Map[current - 1][30][30] = 5
                    other = g.Campaign.WanderingArmies[current - 1][1]
                    other.X, other.Y = 31, 30
                    other.Species[0], other.Counts[0] = 0, 10
                    g.Campaign.Map[current - 1][31][30] = 5
                    if slot is not None:
                        army = g.Campaign.WanderingArmies[current - 1][slot]
                        army.X = army.Y = 30
                        army.Species[:] = [2, 3, 100, 100, 100]
                        army.Counts[:] = [37, 42, 0, 0, 0]
                    v.set_game(g)
                    reports = []

                    def report(vm, args):
                        assert slot is not None, "No report for missing army"
                        assert vm.read(linear(args[0]), 5) == bytes(army.Species)
                        assert vm.read(linear(args[1]), 10) == bytes(army.Counts)
                        reports.append(True)
                        return 1

                    v.responses["ArmyReport"] = report
                    ready(v, v.invoke("WanderingArmyVisit", False))
                    assert reports == ([] if slot is None else [True])
                    assert not any(n == "Battle" for _, n, _ in v.calls)
                    g.Campaign.Map[current - 1][30][30] = 0
                    if slot is not None:
                        army.X = 255
                    assert bytes(v.game().Campaign) == bytes(g.Campaign)

                yield Case(f"army-visit.current-island-{current}.slot-{slot}", visit)
        return
    if module == "KBHERO":
        for island in (1, 5):
            for slot in (-1, 0, 20):

                def tornado(v, island=island, slot=slot):
                    g = v.fixture()
                    g.Campaign.Island = island
                    g.Campaign.TornadoCharges = 1
                    g.Campaign.Map[island - 1][29][30] = 5
                    v.set_game(g)
                    queries = []

                    def lookup(vm, args):
                        assert list(args) == [island, 29, 30]
                        queries.append(list(args))
                        return slot

                    v.responses["FindWanderingArmy"] = lookup
                    if slot >= 0:
                        item = v.addresses[5][0] + (island - 1) * 21 + slot
                        v.cpu.mem_write(item, bytes([9]))
                    ready(v, v.invoke("CastTornado"))
                    if slot >= 0:
                        assert v.read(item, 1) == bytes(1)
                    assert queries == [[island, 29, 30]]
                    assert [a for _, n, a in v.calls if n == "RelocateArmy"] == (
                        [] if slot < 0 else [[island, slot]])
                    g.Campaign.Map[island - 1][29][30] = 0 if slot < 0 else 9
                    g.Campaign.TornadoCharges = 0
                    assert bytes(v.game().Campaign) == bytes(g.Campaign)

                yield Case(f"tornado.army-current-island-{island}.slot-{slot}", tornado)
        return
    if module == "KBSCROLL":
        for event, scratch in ((1, 0), (1, 10), (8, None)):

            def paper_wait(v, event=event, scratch=scratch):
                g = v.fixture()
                g.Campaign.Flags.PaperChartPresent[0] = False
                v.set_game(g)
                seed = next(s for s in range(20000)
                            if (((s * 134775813 + 1) & 0xFFFFFFFF) * 149 >> 32) // 10 == event)
                v.cpu.mem_write(v.addresses[2][0], struct.pack("<I", seed))
                reads = []
                visits = []

                def read(vm, args):
                    reads.append(len(reads) + 1)
                    assert len(reads) <= (1 if event == 1 else 2), "Extra key read after wizard"
                    return 28 if event == 1 else (2 if len(reads) == 1 else 1)

                def wizard(vm, args):
                    visits.append(True)
                    state = vm.game()
                    state.Runtime.ActionScratch = scratch
                    state.Runtime.LastScan = 27
                    vm.set_game(state)
                    return 0

                v.responses["ReadScanCode"] = read
                v.responses["WizardVisit"] = wizard
                ready(v, v.invoke("PaperScrollVisit"))
                after = v.game().Campaign
                assert visits == ([True] if event == 1 else [])
                assert len(reads) == (1 if event == 1 else 2)
                assert after.Flags.PaperChartPresent[0]
                assert after.Gold == g.Campaign.Gold * (2 if event == 8 else 1)
                assert any(n == "RefreshGold" for _, n, _ in v.calls)
                assert [a[0] for _, n, a in v.calls if n == "HeaderPrompt"] == (
                    [0] if event == 1 else [5, 0])

            yield Case(f"paper-result-wait.event-{event}.wizard-scratch-{scratch}", paper_wait)
        for bonus, expected in (
            (0, 0),
            (1, 513),
            (513, 513),
        ):

            def paper_damage_bonus(v, bonus=bonus, expected=expected):
                g = v.fixture()
                g.Campaign.Flags.PaperChartPresent[0] = False
                for i in range(10):
                    g.Campaign.Army[i].Species = 100
                for i in ((0, 9) if bonus else ()):
                    g.Campaign.Army[i].Species = 5 + i
                    g.Campaign.Army[i].Count = 5
                g.Veterans.Player = bonus
                v.set_game(g)
                seed = 7  # Random(149) yields 32 and selects paper event 3.
                v.cpu.mem_write(v.addresses[2][0], struct.pack("<I", seed))
                v.responses["ReadScanCode"] = 1
                ready(v, v.invoke("PaperScrollVisit"))
                after = v.game()
                assert after.Runtime.ActionScratch == 3, after.Runtime.ActionScratch
                if bonus == 0:
                    assert any(n == "DrawText" and args[3] == "У вас нет воинов для обучения."
                               for _, n, args in v.calls)
                if bonus == 513:
                    assert any(n == "DrawColorText" and args[3] == "Все ваши отряды уже "
                               for _, n, args in v.calls)
                    assert any(n == "DrawColorText" and args[2:] == [11, "ветераны"] for _, n, args in v.calls)
                assert after.Veterans.Player == expected, (
                    bonus, after.Veterans.Player, expected,
                )

            yield Case(f"paper-damage-bonus.{bonus}", paper_damage_bonus)
        return
    if module != "KBADVENT":
        return
    def foreign_ship(v):
        g = v.fixture()
        g.Campaign.Flags.ShipOwned = True
        g.Campaign.ShipBackground = 51
        g.Campaign.Map[0][25][25] = 8
        v.set_game(g)
        ready(v, v.invoke("AbandonShip"))
        g.Campaign.Flags.ShipOwned = False
        assert bytes(v.game().Campaign) == bytes(g.Campaign)

    yield Case("occupancy.departed-ship", foreign_ship)

    for tile in (12, 28):
        def foreign_roamer(v, tile=tile):
            g = v.fixture()
            g.Campaign.Map[0][28][28] = 8
            v.set_game(g)
            p = v.alloc(bytes((28, 28, 0)))
            v.real.add("LeaveMageTile")
            ready(v, v.invoke("MoveRoamer", 1, tile, p))
            assert v.game().Campaign.Map[0][28][28] == 8

        yield Case(f"occupancy.departed-roamer-{tile}", foreign_roamer)

    for reserved in ("dwelling", "exit", 2, 18, 22, "full"):
        def spell(v, reserved=reserved):
            g = v.fixture()
            c = g.Campaign
            # The standard fixture seed first selects island 2, cell (18, 5).
            if reserved == "dwelling":
                d = c.Dwellings[1][7]
                d.X, d.Y, d.Species = 18, 5, 24
            elif reserved == "exit":
                u = c.Underground[1][1]
                u.X, u.Y = 17, 5
            elif isinstance(reserved, int):
                c.Map[1][18][4] = reserved
            else:
                for col in c.Map[1]:
                    col[:] = [64] * 66
            v.set_game(g)
            ready(v, v.invoke("PlaceHiddenSpell", instructions=4_000_000))
            after = v.game().Campaign
            if reserved == "full":
                assert bytes(after) == bytes(c)
            else:
                assert after.HiddenSpellIsland == 2
                assert (after.HiddenSpellPosition.X, after.HiddenSpellPosition.Y) == (35, 41)

        yield Case(f"occupancy.spell-{reserved}", spell)

    directions = ((-1, -1), (0, -1), (1, -1), (1, 0), (1, 1), (0, 1), (-1, 1), (-1, 0))
    for direction, (dx, dy) in enumerate(directions):
        for blocked in (False, True):

            def roamer(v, direction=direction, dx=dx, dy=dy, blocked=blocked):
                g = v.fixture()
                g.Campaign.Difficulty = 3
                g.Campaign.Map[0][30][30] = 12
                if blocked:
                    g.Campaign.Map[0][30 + dx][30 + dy] = 7
                v.set_game(g)
                p = v.alloc(bytes((30, 30, 0)))
                seed = next(
                    s
                    for s in range(20000)
                    if (((s * 134775813 + 1) & 0xFFFFFFFF) * 79 >> 32) // 10
                    == direction
                )
                v.cpu.mem_write(v.addresses[2][0], struct.pack("<I", seed))
                ready(v, v.invoke("MoveRoamer", 1, 12, p))
                after = v.game().Campaign
                assert v.read(linear(p), 3) == (
                    bytes((30, 30, 1)) if blocked else bytes((30 + dx, 30 + dy, 1))
                )
                assert after.Map[0][30][30] == (12 if blocked else 0)
                if not blocked:
                    assert after.Map[0][30 + dx][30 + dy] == 12

            yield Case(f"roamer.direction-{direction}.blocked-{blocked}", roamer)

    def mage_leaves(v):
        g = v.fixture()
        g.Campaign.Map[0][30][30] = 28
        v.set_game(g)
        p = v.alloc(bytes((30, 30, 255)))
        ready(v, v.invoke("MoveRoamer", 1, 28, p))
        assert [(n, a) for _, n, a in v.calls if n in ("LeaveMageTile", "PlaceRoamingObject")] == [
            ("LeaveMageTile", [1, p]), ("PlaceRoamingObject", [1, 28, p])
        ]

    yield Case("roamer.mage-leaves-before-relocation", mage_leaves)

    def aged(v):
        g = v.fixture()
        g.Campaign.Difficulty = 3
        g.Campaign.Map[0][30][30] = 12
        v.set_game(g)
        p = v.alloc(bytes((30, 30, 4)))
        ready(v, v.invoke("MoveRoamer", 1, 12, p))
        assert (
            v.read(linear(p) + 2, 1) == b"\x00"
            and v.game().Campaign.Map[0][30][30] == 0
        )
        assert any(
            name == "PlaceRoamingObject" and args[:2] == [1, 12]
            for _, name, args in v.calls
        )

    yield Case("roamer.age-expiry", aged)
    for power in (0, 1, 3, 5, 11):
        for protected in (False, True):

            def visibility(v, power=power, protected=protected):
                g = v.fixture()
                g.Campaign.MagicPower = power
                for island in range(5):
                    for i, d in enumerate(g.Campaign.Dwellings[island]):
                        d.Species = 10 + 2 * i
                        g.Campaign.Map[island][d.X][d.Y] = 7 if protected else 0
                v.set_game(g)
                ready(v, v.invoke("RefreshDwellings"))
                after = v.game().Campaign
                for island in range(5):
                    for d in after.Dwellings[island]:
                        visible = (
                            (power > 0 and 9 < d.Species < 15)
                            or (power > 2 and 14 < d.Species < 20)
                            or (power > 4 and 19 < d.Species < 22)
                            or (power > 10 and 21 < d.Species < 25)
                        )
                        assert after.Map[island][d.X][d.Y] == (
                            7 if protected else 8 if visible else 0
                        )

            yield Case(
                f"dwelling-visibility.power-{power}.protected-{protected}", visibility
            )
