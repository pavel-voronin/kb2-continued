"""Local world effects with independent coordinate and visibility checks."""

import ctypes as C
import struct
from cases import Case, ready
from runtime import Creature, far, linear


def cases(module):
    if module == "KBAPP":
        def shore(v, island):
            g = v.fixture()
            c = g.Campaign
            c.Difficulty, c.MagicPower, c.WizardRelations[0] = 6, 2, 2
            for land in c.Dwellings:
                for d in land:
                    d.Species = 24
            d = c.Dwellings[island - 1][0]
            d.X, d.Y, d.Species = 30, 30, 17
            v.real.update({"WorkersMenu", "WizardVisit", "PaymentFailed", "RefreshDwellings", "RevealDwelling",
                           "BoardShip", "BoardShipAt", "EncounterLanding", "PlaceShip", "AbandonShip", "SeaVoyage",
                           "EnterIsland", "PrepareSave", "WriteCampaign", "ReadCampaign", "LeaveMageTile",
                           "PlaceRoamingObject", "MoveRoamer", "AdvanceNearbyRoamers", "LocateViewportBuffer"})
            return g

        def step(v, scan, keys=()):
            v.scans.append(scan)
            ready(v, v.invoke("WaitForCommand", keys=keys))
            for name in ("DispatchCommand", "UpdateHeroFacing", "ResolveMovement", "AdvanceAdventureTime"):
                ready(v, v.invoke(name))
            return v.game()

        def reload(v):
            step(v, 31)
            saved = v.disk["KB2.DAT"]
            v.fixture()
            v.disk["KB2.DAT"] = saved
            v.real.update({"StartupMenu", "ReadCampaign", "PrepareLoadedCampaign", "RefreshDwellings",
                           "RevealDwelling", "PlaceRoamingObject"})
            v.scans.extend([28, 68, 21, 49])
            ready(v, v.invoke("RunGame", keys=[27]))
            return v.game()

        for aboard, tile in ((True, 50), (True, 4), (False, 50), (False, 4)):
            def flooded_ship(v, aboard=aboard, tile=tile):
                land = 1 if aboard else 5
                g = shore(v, land)
                c, m = g.Campaign, g.Campaign.Map[land - 1]
                c.Flags.ShipOwned = True
                g.Runtime.HeroOnShip = aboard
                if aboard:
                    m[30][30] = tile
                else:
                    # The ship and hero have equal coordinates on different islands.
                    c.ShipIsland, c.Ship.X, c.Ship.Y, c.ShipBackground = land, 30, 30, tile
                    m[30][30] = 14
                    c.Map[0][30][31] = 10
                m[30][31] = 49
                g.World.WizardPosition.X, g.World.WizardPosition.Y = 31, 30
                g.World.MagePosition.X, g.World.MagePosition.Y = 15, 15
                c.Map[0][31][30], c.Map[0][15][15] = 12, 28
                c.Map[0][31][31] = 64
                v.set_game(g)
                # The first attempted wizard step is south, into the forest.
                v.cpu.mem_write(v.addresses[2][0], (21).to_bytes(4, "little"))
                state = step(v, 77, [50, 27])
                b = state.Campaign
                assert b.MagicPower == 3 and b.Gold == c.Gold - 5000
                assert b.Map[land - 1][30][30] == 8 and b.Flags.ShipOwned
                assert bool(state.Runtime.HeroOnShip) == aboard
                if aboard:
                    assert (b.Hero.X, b.Hero.Y) == (30, 31)
                    assert b.Map[0][30][31] == 48 and 14 not in bytes(b.Map)
                    state = step(v, 80)
                    assert not state.Runtime.HeroOnShip and state.Campaign.Hero.Y == 32
                else:
                    assert (b.Hero.X, b.Hero.Y) == (30, 30) and b.Map[0][30][31] == 10
                b = state.Campaign
                assert (b.ShipIsland, b.Ship.X, b.Ship.Y, b.ShipBackground) == (land, 30, 31, 48)
                assert b.Map[land - 1][30][31] == 14 and bytes(b.Map).count(14) == 1
                assert [a for _, n, a in v.calls if n == "ComposeTile"][-1] == [48]
                saved = reload(v)
                assert saved.Campaign.Flags.ShipOwned and not saved.Runtime.HeroOnShip
                assert saved.Campaign.ShipBackground == 48 and saved.Campaign.ShipIsland == land
                assert saved.Campaign.Map[land - 1][30][30] == 8 and saved.Campaign.Map[land - 1][30][31] == 14
                if aboard:
                    v.real.update({"BoardShip", "BoardShipAt", "AbandonShip"})
                    boarded = step(v, 72, [27])
                    assert boarded.Runtime.HeroOnShip and boarded.Campaign.Map[0][30][31] == 48
                    assert boarded.Campaign.Map[0][30][30] == 8

            yield Case(f"shore.ship-{aboard}-{tile}", flooded_ship)

        for surface in ("ship", "bridge", "sand"):
            def buried_spell(v, surface=surface):
                # Compare digging at the cache and at an ordinary tile before the search.
                outcomes = []
                for here in (False, True):
                    g = shore(v, 5)
                    c, m = g.Campaign, g.Campaign.Map[4]
                    c.Hero.X, c.Hero.Y = 5, 6
                    c.Island = c.UnlockedIslands = 5
                    c.HiddenSpellIsland, c.HiddenSpellEffect = 5, 4
                    c.HiddenSpellPosition.X, c.HiddenSpellPosition.Y = (5, 5) if here else (39, 39)
                    c.MagicPower, c.Leadership, c.Diggers, c.Carpenters = 10, 1000, 1, 1
                    c.Flags.ArmyAvailable, c.Army[0].Species, c.Army[0].Count = True, 0, 20
                    c.Days = 150
                    m[5][4] = 48
                    if surface == "ship":
                        g.Runtime.HeroOnShip = c.Flags.ShipOwned = True
                        m[5][6] = 48
                    elif surface == "sand":
                        c.Flags.ShipOwned = True
                        c.ShipIsland, c.Ship.X, c.Ship.Y, c.ShipBackground = 5, 4, 6, 48
                        m[4][6], m[3][3], m[4][4] = 14, 48, 48
                    v.set_game(g)
                    v.real.update({"SearchRitualSpell", "RitualGuardianVisit", "ArmyReport", "SandLanding"})
                    dug = step(v, 17, [51, (72,)] + ([27] if surface == "ship" else [])).Campaign
                    outcomes.append((bytes(dug.Map), dug.Diggers, dug.Days))
                assert outcomes[0] == outcomes[1]
                assert dug.Diggers == 0 and dug.Map[4][5][5] == (51 if surface == "ship" else 49)
                if surface == "ship":
                    active = v.real.copy()
                    saved = reload(v)
                    assert saved.Runtime.HeroOnShip and saved.Campaign.Map[4][5][5] == 51
                    v.real.update(active)
                    v.keys.append(27)
                else:
                    keys = [49, (72,), 53, 27] if surface == "sand" else [49, (72,), 27]
                    assert step(v, 17, keys).Campaign.Map[4][5][5] == 4
                if surface == "sand":
                    assert step(v, 75).Runtime.HeroOnShip
                    assert step(v, 49).Campaign.Map[4][5][5] == 32
                    # Sail across the lake and go ashore on the sand.
                    step(v, 81)
                    step(v, 81)
                else:
                    step(v, 72)
                arrived = v.game().Campaign
                assert (arrived.Hero.X, arrived.Hero.Y) == (5, 5)
                assert (arrived.HiddenSpellIsland, arrived.HiddenSpellPosition.X, arrived.HiddenSpellPosition.Y) == (5, 5, 5)
                found = step(v, 46)
                b = found.Campaign
                assert b.Map[4][5][5] == 23 and b.Map[4][5][4] == 48
                assert b.HiddenSpellEffect == 4 and not b.Flags.SpellAvailable[4]
                assert bool(found.Runtime.HeroOnShip) == (surface == "ship")
                if surface == "ship":
                    assert (b.Hero.X, b.Hero.Y) == (5, 4) and b.Map[4][5][6] == 48
                    approach = 80
                else:
                    assert (b.Hero.X, b.Hero.Y) == ((4, 5) if surface == "sand" else (4, 4))
                    approach = 77 if surface == "sand" else 81

                def answer(scan):
                    v.scans.extend([approach, scan])
                    after = step(v, 28, [27]).Campaign
                    v.scans.clear()
                    return after

                refused = answer(49)
                assert refused.Map[4][5][5] == 23 and not refused.Flags.SpellAvailable[4]
                won = answer(21)
                assert won.Flags.SpellAvailable[4] and won.Map[4][5][5] == 0
                assert sum(n == "Battle" for _, n, _ in v.calls) == 1

            yield Case(f"ritual.dig-and-recover-{surface}", buried_spell)

        for bridge in (False, True):
            def bridge_or_sand(v, bridge=bridge):
                g = shore(v, 5)
                c, m = g.Campaign, g.Campaign.Map[4]
                c.Island, c.WizardRelations[4] = 5, 2
                c.Hero.Y, c.Diggers, c.Carpenters = 31, 1, 1
                g.World.WizardPosition.X, g.World.WizardPosition.Y = 31, 30
                g.World.MagePosition.X, g.World.MagePosition.Y = 15, 15
                m[31][30], m[15][15] = 12, 28
                m[30][29], m[31][31], m[32][31] = 48, 64, 64
                if not bridge:
                    c.Flags.ShipOwned = True
                    c.ShipIsland, c.Ship.X, c.Ship.Y, c.ShipBackground = 5, 29, 31, 48
                    m[29][31], m[3][3], m[3][4] = 14, 48, 48
                v.set_game(g)
                # Keep the wizard beside the bridge during construction.
                v.cpu.mem_write(v.addresses[2][0], (2).to_bytes(4, "little"))
                keys = [51, (72,), 49, (72,)] + ([] if bridge else [53]) + [50, 27]
                assert step(v, 17, keys).Campaign.Map[4][30][30] == 49
                assert step(v, 17).Campaign.Map[4][30][30] == 4
                if bridge:
                    assert step(v, 72).Campaign.Hero.Y == 30
                    visit = step(v, 77)
                else:
                    assert step(v, 75).Runtime.HeroOnShip
                    # The wizard reappears at (4, 4) on arrival in the desert.
                    v.cpu.mem_write(v.addresses[2][0], (6082).to_bytes(4, "little"))
                    assert step(v, 49).Campaign.Map[4][30][30] == 32
                    visit = step(v, 81)
                b = visit.Campaign
                assert b.MagicPower == 3 and b.Gold == c.Gold - 5000
                assert b.Map[4][30][30] == 8 and b.Map[4][30][29] == 48
                assert (b.Hero.X, b.Hero.Y) == ((31, 29) if bridge else (3, 3))
                assert bool(visit.Runtime.HeroOnShip) != bridge

            yield Case(f"shore.bridge-or-sand-{bridge}", bridge_or_sand)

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

        for leadership in (0, 10, 1000):
            def guardian(v, leadership=leadership):
                g = v.fixture()
                c = g.Campaign
                c.HiddenSpellIsland = 1
                c.HiddenSpellPosition.X = c.HiddenSpellPosition.Y = 30
                c.HiddenSpellEffect = 4
                c.Flags.ArmyAvailable = True
                c.Army[0].Species, c.Army[0].Count = 0, 10
                c.Leadership = leadership
                v.set_game(g)
                v.real.update(("SearchRitualSpell", "RitualGuardianVisit", "ArmyReport",
                               "RestoreControls", "DrawControls", "RefreshMagic",
                               "PlaceHiddenSpell", "CountRitualSpells", "EncounterLanding"))

                def command(scan, *answers):
                    v.scans.extend((scan, *answers))
                    ready(v, v.invoke("WaitForCommand", keys=[27]))
                    ready(v, v.invoke("DispatchCommand"))
                    ready(v, v.invoke("ResolveMovement"))
                    return v.game().Campaign

                found = command(46)
                assert (found.Hero.X, found.Hero.Y) == (29, 29)
                assert bytes(found.Map).count(23) == 1 and found.Map[0][30][30] == 23
                rows = sum(s < 100 for s in found.GuardianSpecies)
                assert rows == {0: 0, 10: 1, 1000: 5}[leadership], rows
                # Decline each question. The guardian and its reward must remain.
                v.input_fallback = 49
                refused = command(81, 49)
                assert refused.HiddenSpellIsland == 1
                assert (refused.Hero.X, refused.Hero.Y) == (29, 29)
                assert not refused.Flags.SpellAvailable[4]
                assert not any(n == "Battle" for _, n, _ in v.calls)
                if rows <= 1:
                    assert refused.Map[0][30][30] == 0
                    back = command(81)
                    assert (back.Hero.X, back.Hero.Y) == (30, 30)
                    restored = command(46)
                    assert restored.HiddenSpellIsland == 1 and restored.HiddenSpellEffect == 4
                    assert bytes(restored.Map).count(23) == 1 and restored.Map[0][30][30] == 23
                    questions = sum(n == "ReadScanCode" for _, n, _ in v.calls)
                    second = command(81, 49)
                    assert sum(n == "ReadScanCode" for _, n, _ in v.calls) >= questions + 2
                    assert second.HiddenSpellIsland == 1 and second.HiddenSpellEffect == 4
                    assert not second.Flags.SpellAvailable[4]
                    return
                again = command(46)
                assert bytes(again.Map) == bytes(found.Map)
                assert bytes(again.GuardianSpecies) == bytes(found.GuardianSpecies)
                won = command(81, 21, 28)
                assert bool(won.Flags.SpellAvailable[4])
                assert won.Map[0][30][30] == 0 and bytes(won.Map).count(23) == 0
                assert (won.Hero.X, won.Hero.Y) == (29, 29)
                assert 1 <= won.HiddenSpellIsland <= 5 and won.HiddenSpellEffect != 4
                assert sum(n == "Battle" for _, n, _ in v.calls) == int(rows > 0)

            yield Case(f"occupancy.ritual-guardian-{leadership}", guardian)

    if module in ("KBWIZARD", "KBCASTLE"):
        def transmute_visit(v):
            g = v.fixture()
            c = g.Campaign
            c.MagicPower = 2
            c.Gold = 400000
            c.WizardRelations[0] = 5
            c.QuestFlags[0] = 0
            c.VisitedDwellings[0] = 255
            for d in c.Dwellings[0]:
                d.Species = 24
            d.X, d.Y = 30, 29
            g.World.GenerationY = 29
            if module == "KBWIZARD":
                g.World.WizardPosition.X, g.World.WizardPosition.Y = 30, 29
                c.Map[0][30][29] = 12
            else:
                c.Castles[0][0].X, c.Castles[0][0].Y = 31, 29
                c.Map[0][31][29] = 2
                g.World.GenerationX = 31
                c.Map[0][30][29] = 10
            v.set_game(g)
            v.real.update(("PaymentFailed", "TransmuteDwellings", "RevealDwelling", "RefreshDwellings",
                           "MoveRoamer", "PlaceRoamingObject", "FindWanderingArmy"))
            if module == "KBWIZARD":
                # The first draw selects service 5.
                v.cpu.mem_write(v.addresses[2][0], struct.pack("<I", 13))
                ready(v, v.invoke("WizardVisit", keys=[54]))
            else:
                ready(v, v.invoke("CastleVisit", keys=[50, 49, 27]))
            after = v.game()
            c = after.Campaign
            assert c.Gold == (0 if module == "KBWIZARD" else 900000)
            assert all(5 <= d.Species <= 14 and c.Map[0][d.X][d.Y] == 8 for d in c.Dwellings[0])
            assert c.VisitedDwellings[0] == 0
            if module == "KBWIZARD":
                w = after.World.WizardPosition
                assert c.Map[0][w.X][w.Y] == 12 and bytes(c.Map).count(12) == 1
            else:
                assert c.Map[0][30][28] == 10

        yield Case("occupancy.transmute-visit", transmute_visit)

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
                g.Campaign.Hero.X = g.World.GenerationX = 31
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
    def hidden_shore(v, island):
        g = v.fixture()
        c = g.Campaign
        c.MagicPower = 2
        for land in c.Dwellings:
            for d in land:
                d.Species = 24
        d = c.Dwellings[island - 1][0]
        d.X, d.Y, d.Species = 30, 30, 17
        return g

    for tile in (0, 5, 9, 10, 12, 28, 14, 48):
        def future_site(v, tile=tile):
            positions = []
            for north in (False, True):
                g = hidden_shore(v, 5)
                c, m = g.Campaign, g.Campaign.Map[4]
                c.MagicPower, c.Island = 3, 5
                next_site = c.Dwellings[4][1]
                next_site.Species = 20
                next_site.X, next_site.Y = (30, 29) if north else (42, 42)
                m[30][30] = tile
                if tile not in (0, 48):
                    c.Hero.X = 32
                if tile in (14, 48):
                    c.Flags.ShipOwned = True
                    g.Runtime.HeroOnShip = tile == 48
                    m[30][29], m[30][31] = 50, 49
                    if tile == 14:
                        c.ShipIsland, c.Ship.X, c.Ship.Y, c.ShipBackground = 5, 30, 30, 51
                    else:
                        m[30][30] = 51
                if tile in (5, 12, 28):
                    actor = {5: c.WanderingArmies[4][20], 12: g.World.WizardPosition, 28: g.World.MagePosition}[tile]
                    actor.X = actor.Y = 30
                v.set_game(g)
                ready(v, v.invoke("RefreshDwellings"))
                a = v.game()
                b = a.Campaign
                assert b.Map[4][30][30] == 8
                positions.append((bytes(b.Map), bytes(b.Hero), bytes(b.Ship), bytes(b.WanderingArmies),
                                  bytes(a.World.WizardPosition), bytes(a.World.MagePosition)))
            assert positions[0] == positions[1]
            # The second site opens later. It must move the same occupant again.
            assert b.Map[4][30][29] == tile
            b.MagicPower = 5
            v.set_game(a)
            ready(v, v.invoke("RefreshDwellings"))
            a = v.game()
            b = a.Campaign
            assert b.Map[4][30][29] == b.Map[4][30][30] == 8
            y = 31 if tile in (14, 48) else 28
            assert b.Map[4][30][y] == tile
            occupant = {0: b.Hero, 48: b.Hero, 5: b.WanderingArmies[4][20], 12: a.World.WizardPosition,
                        28: a.World.MagePosition, 14: b.Ship}.get(tile)
            if occupant is not None:
                assert (occupant.X, occupant.Y) == (30, y)

        yield Case(f"occupancy.future-site-{tile}", future_site)

    for alternative in (False, True):
        def ship_space(v, alternative=alternative):
            g = hidden_shore(v, 5)
            c, m = g.Campaign, g.Campaign.Map[4]
            c.Island, c.MagicPower = 5, 3
            c.Flags.ShipOwned = g.Runtime.HeroOnShip = True
            m[30][30], m[30][29], m[31][30] = 51, 50, 48
            d = c.Dwellings[4][1]
            # The northern site opens in the same pass, so the ship cannot move there.
            d.X, d.Y, d.Species = 30, 29, 17
            g.Runtime.RegrowthPosition.X, g.Runtime.RegrowthPosition.Y = 31, 30
            g.Runtime.RegrowthCountdown = 2
            m[1][30] = 48
            if alternative:
                m[27][30] = 4
            v.set_game(g)
            ready(v, v.invoke("RefreshDwellings", instructions=12_000_000, seconds=15))
            m[30][29] = 8
            if alternative:
                m[30][30], c.Hero.X = 8, 27
            else:
                m[30][30] = 50
            assert bytes(v.game().Campaign) == bytes(c)
            assert v.game().Runtime.HeroOnShip

        yield Case(f"shore.ship-space-{alternative}", ship_space)

    def moored_by_hero(v):
        g = hidden_shore(v, 1)
        c = g.Campaign
        c.MagicPower, c.Hero.Y = 3, 29
        c.Flags.ShipOwned = True
        c.Ship.X, c.Ship.Y, c.ShipBackground = 30, 30, 50
        c.Map[0][30][29], c.Map[0][30][30], c.Map[0][30][31] = 4, 14, 49
        v.set_game(g)
        ready(v, v.invoke("RefreshDwellings"))
        c.Map[0][30][30], c.Map[0][30][31] = 8, 14
        c.Ship.Y, c.ShipBackground = 31, 48
        assert bytes(v.game().Campaign) == bytes(c)

    yield Case("shore.moored-by-hero-on-bridge", moored_by_hero)

    def moored_neighbor(v):
        g = hidden_shore(v, 1)
        c = g.Campaign
        c.MagicPower, c.Hero.X = 3, 29
        c.Flags.ShipOwned = True
        c.Ship.X, c.Ship.Y, c.ShipBackground = 30, 29, 51
        c.Map[0][30][29], c.Map[0][30][30], c.Map[0][31][30] = 14, 49, 48
        v.set_game(g)
        ready(v, v.invoke("RefreshDwellings"))
        b = v.game().Campaign
        assert b.Map[0][30][30] == 8 and b.Map[0][31][30] == 48
        assert b.Map[0][30][29] == 14 and b.ShipBackground == 49
        assert [a for _, n, a in v.calls if n == "ComposeTile"] == [[49]]
        ready(v, v.invoke("AbandonShip"))
        assert v.game().Campaign.Map[0][30][29] == 49

    yield Case("shore.moored-neighbor", moored_neighbor)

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

    def transmute(v):
        g = v.fixture()
        g.Campaign.MagicPower = 2
        for d in g.Campaign.Dwellings[0]:
            d.Species = 24
        g.Campaign.Map[0][d.X][d.Y] = 9
        v.set_game(g)
        ready(v, v.invoke("TransmuteDwellings", 1))
        c = v.game().Campaign
        assert any(d.Species < 10 for d in c.Dwellings[0])
        assert any(d.Species >= 10 for d in c.Dwellings[0])
        assert all(c.Map[0][d.X][d.Y] == 8 for d in c.Dwellings[0])
        assert c.Map[0][d.X][d.Y - 1] == 9
        assert bytes(c.Map[1]) == bytes(g.Campaign.Map[1])
        assert not any(name == "PlayCue" for _, name, _ in v.calls)

    yield Case("occupancy.transmute-opens-all-tiers", transmute)

    for tile, hero in ((0, True), (9, False), (10, True), (5, False), (12, False), (28, True)):
        def reveal(v, tile=tile, hero=hero):
            g = v.fixture()
            c = g.Campaign
            c.MagicPower = 1
            i = 4 if tile in (5, 9) else 0
            d = c.Dwellings[i][0]
            d.X, d.Y, d.Species = 30, 30, 10
            c.Map[i][30][30] = tile
            if not hero:
                c.Hero.Y = 29
            for dwellings in c.Dwellings:
                for other in dwellings:
                    if other.Species < 10:
                        other.Species = 24
            # Skip a site opening later in this pass, the exit and the hidden spell.
            other = c.Dwellings[i][7]
            other.X, other.Y, other.Species = 31, 29, 10
            c.Underground[i][0].X, c.Underground[i][0].Y = 30, 30
            c.HiddenSpellIsland = i + 1
            c.HiddenSpellPosition.X, c.HiddenSpellPosition.Y = 31, 31
            army = c.WanderingArmies[i][20]
            if tile == 5:
                army.X, army.Y = 30, 30
                army.Species[:] = [1, 6, 10, 100, 100]
                army.Counts[:] = [25, 1, 60, 0, 0]
            if tile in (12, 28):
                p = g.World.WizardPosition if tile == 12 else g.World.MagePosition
                p.X = p.Y = 30
            v.set_game(g)
            item = v.addresses[5][0] + 21 * i + 20 if tile == 5 else v.addresses[6][0]
            if tile in (5, 28):
                v.cpu.mem_write(item, bytes([9]))
            v.cpu.mem_write(v.addresses[9][0] + 14, bytes([16]))
            ready(v, v.invoke("RefreshDwellings"))
            after = v.game()
            c.Map[i][30][30] = c.Map[i][31][29] = 8
            first = (30, 31) if i == 0 and not hero else (30, 29)
            if tile:
                c.Map[i][first[0]][first[1]] = tile
            if tile == 5:
                army.X, army.Y = first
            if tile in (12, 28):
                p.X, p.Y = first
            if hero:
                c.Hero.X, c.Hero.Y = (30, 31) if tile else first
            assert bytes(after.Campaign) == bytes(c)
            assert bytes(after.World) == bytes(g.World)
            assert v.read(v.addresses[9][0] + 14, 1) == bytes([16])
            if tile in (5, 28):
                assert v.read(item, 1) == bytes([9])
            if tile in (12, 28):
                v.real.add("LeaveMageTile")
                pos = p.X, p.Y
                # Move south from the lower cell and north from the upper one.
                v.cpu.mem_write(v.addresses[2][0], struct.pack("<I", 21 if p.Y == 31 else 5))
                ready(v, v.invoke("MoveRoamer", 1, tile, far(v.addresses[0][0] + C.addressof(p) - C.addressof(g))))
                assert v.game().Campaign.Map[i][30][30] == 8
                assert v.game().Campaign.Map[i][pos[0]][pos[1]] == (9 if tile == 28 else 0)

        yield Case(f"occupancy.reveal-{tile}.hero-{hero}", reveal)

    for tile, spare in ((9, True), (9, False), (0, False), (4, False), (5, True)):
        def no_room(v, tile=tile, spare=spare):
            g = v.fixture()
            for island in range(1, 5):
                for d in g.Campaign.Dwellings[island]:
                    g.Campaign.Map[island][d.X][d.Y] = 8
            for col in g.Campaign.Map[0]:
                col[:] = [64] * 66
            g.Campaign.Map[0][30][30] = tile
            if spare:
                g.Campaign.Map[0][30][29] = 0
            d = g.Campaign.Dwellings[0][0]
            d.X, d.Y, d.Species = 30, 30, 10
            v.set_game(g)
            ready(v, v.invoke("RefreshDwellings", instructions=8_000_000, seconds=10))
            assert bytes(v.game().Campaign) == bytes(g.Campaign)

        yield Case(f"occupancy.reveal-blocked-{tile}.spare-{spare}", no_room)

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
