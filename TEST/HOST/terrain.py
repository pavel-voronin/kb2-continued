"""Map changes by workers, mountain regrowth and the initial save."""

from cases import Case, ready


def cases(module):
    if module == "KBSTART":
        def new_game(v):
            v.fixture()
            v.scans.extend([28, 28])
            ready(v, v.invoke("StartupMenu"))
            assert [a for _, n, a in v.calls if n == "WriteCampaign"] == [[0]]

        yield Case("startup.before-roamers", new_game)

        def first_load(v):
            g = v.fixture()
            g.Campaign.Map[0][0][0] = 63
            v.set_game(g)
            v.real.update({"PrepareSave", "WriteCampaign", "ReadCampaign"})
            v.scans.extend([28, 28, 28])
            ready(v, v.invoke("StartupMenu"))
            assert "KB2.DAT" in v.disk
            ready(v, v.invoke("StartupMenu"))
            assert bytes(v.game().Campaign.Map) == bytes(g.Campaign.Map)

        yield Case("startup.first-load-keeps-border", first_load)

    if module == "KBWORKER":
        for site in ("dwelling", "underground", "castle", "owned-castle", "stone", "spell", "open", "edge"):
            def dig(v, site=site):
                g = v.fixture()
                c = g.Campaign
                c.Diggers = 1
                c.Map[0][30][28] = 48
                if site == "dwelling":
                    d = c.Dwellings[0][7]
                    d.X, d.Y, d.Species = 30, 29, 24
                elif site == "underground":
                    tunnel = c.Underground[0][1]
                    tunnel.X, tunnel.Y = 29, 29
                    c.Map[0][29][29] = 11
                elif site in ("castle", "owned-castle"):
                    castle = c.Castles[0][4]
                    castle.X, castle.Y = 30, 28
                    c.Map[0][30][28] = 2 if site == "castle" else 18
                elif site == "stone":
                    c.Map[0][30][28] = 22
                elif site == "edge":
                    c.Hero.Y = 1
                elif site == "spell":
                    c.HiddenSpellIsland = 1
                    c.HiddenSpellPosition.X, c.HiddenSpellPosition.Y = 30, 29
                v.set_game(g)
                ready(v, v.invoke("WorkersMenu", 1, keys=[51, (72,)]))
                after = v.game().Campaign
                allowed = site in ("open", "dwelling", "spell")
                if allowed:
                    c.Map[0][30][29], c.Map[0][30][28] = 49, 50
                assert bytes(after.Map) == bytes(c.Map), after.Map[0][30][29]
                assert after.Diggers == int(not allowed)
                assert [args for _, name, args in v.calls if name == "HeaderPrompt"][-1] == [0]

            yield Case(f"dig.{site}", dig)

        def dig_by_ship(v):
            g = v.fixture()
            c = g.Campaign
            c.Diggers = 1
            c.Flags.ShipOwned = True
            c.ShipIsland, c.Ship.X, c.Ship.Y, c.ShipBackground = 1, 29, 29, 55
            c.Map[0][29][29] = 14
            v.set_game(g)
            ready(v, v.invoke("WorkersMenu", 1, keys=[51, (72,)]))
            b = v.game().Campaign
            assert (b.Map[0][29][29], b.Map[0][30][29], b.ShipBackground) == (14, 52, 63)
            assert [a for _, n, a in v.calls if n == "ComposeTile"] == [[63]]

        yield Case("dig.beside-moored-ship", dig_by_ship)

    if module == "KBVISIT":
        for actor, event in ((5, "ArmyReport"), (12, "WizardVisit"), (28, "BlackMage")):
            def arrival(v, actor=actor, event=event):
                g = v.fixture()
                g.Campaign.Map[0][30][30] = actor
                g.Runtime.LastScan = 22
                if actor == 5:
                    p = g.Campaign.WanderingArmies[0][0]
                    p.Counts[0] = 20
                else:
                    p = g.World.WizardPosition if actor == 12 else g.World.MagePosition
                p.X, p.Y = 30, 30
                v.set_game(g)
                v.real.update({"ClearArrival", "PrepareRoamerStep", "ApplyRoamerStep"})

                def answer(vm, args):
                    state = vm.game()
                    assert (state.World.GenerationX, state.World.GenerationY) == (30, 29)
                    assert state.Campaign.Map[0][30][29] == actor
                    state.Runtime.LastScan = 77
                    vm.set_game(state)
                    return 1

                v.responses[event] = answer
                ready(v, v.invoke("ArrivalEncounter"))
                after = v.game()
                assert [n for _, n, _ in v.calls if n == event] == [event]
                assert after.Runtime.LastScan == 22
                assert (after.World.GenerationX, after.World.GenerationY) == (30, 30)
                assert after.Campaign.Map[0][30][30] == 0
                assert after.Campaign.Map[0][30][29] == (0 if actor == 5 else actor)

            yield Case(f"arrival.restore-command-{actor}", arrival)

        for reason in ("hero", "target", "other-island", "army-item"):
            def occupied(v, reason=reason):
                g = v.fixture()
                c = g.Campaign
                c.Island = 1 if reason == "other-island" else 5
                g.Runtime.RegrowthPosition.X, g.Runtime.RegrowthPosition.Y = 30, 29
                g.Runtime.RegrowthCountdown = 1
                if reason in ("hero", "other-island"):
                    c.Hero.Y = 29
                if reason in ("target", "other-island"):
                    g.World.GenerationY = 29
                if reason == "army-item":
                    a = c.WanderingArmies[4][20]
                    a.X, a.Y = 30, 29
                    c.Map[4][30][29] = 5
                    v.cpu.mem_write(v.addresses[5][0] + 104, bytes([9]))
                v.set_game(g)
                ready(v, v.invoke("RegrowMountain"))
                after = v.game()
                if reason == "other-island":
                    assert after.Campaign.Map[4][30][29] == 80
                    assert after.Runtime.RegrowthCountdown == 0
                else:
                    assert bytes(after.Campaign) == bytes(c)
                    assert after.Runtime.RegrowthCountdown == 1
                    if reason == "army-item":
                        assert v.read(v.addresses[5][0] + 104, 1) == bytes([9])

            yield Case(f"regrow.defer-{reason}", occupied)

        for tile in (0, 4, 12, 23, 28, 48, 14, 5):
            def regrow(v, tile=tile):
                g = v.fixture()
                c = g.Campaign
                c.Island = 5
                c.Map[4][30][29] = tile
                g.Runtime.RegrowthPosition.X, g.Runtime.RegrowthPosition.Y = 30, 29
                g.Runtime.RegrowthCountdown = 1
                if tile == 14:
                    c.Flags.ShipOwned = True
                    c.ShipIsland, c.Ship.X, c.Ship.Y, c.ShipBackground = 5, 30, 29, 48
                elif tile == 5:
                    a = c.WanderingArmies[4][20]
                    a.X, a.Y = 30, 29
                elif tile in (12, 28):
                    p = g.World.WizardPosition if tile == 12 else g.World.MagePosition
                    p.X, p.Y = 30, 29
                elif tile == 23:
                    c.HiddenSpellIsland = 5
                    c.HiddenSpellPosition.X, c.HiddenSpellPosition.Y = 30, 29
                v.set_game(g)
                v.real.add("AbandonShip")
                ready(v, v.invoke("RegrowMountain"))
                after = v.game()
                if tile in (12, 23, 28):
                    assert bytes(after.Campaign) == bytes(c)
                    assert after.Runtime.RegrowthCountdown == 1
                    assert after.Runtime.RegrowthPosition.X == 30
                else:
                    assert after.Campaign.Map[4][30][29] == 80
                    assert after.Runtime.RegrowthPosition.X == 100
                    assert not after.Campaign.Flags.ShipOwned
                    assert after.Campaign.WanderingArmies[4][20].X == 255

            yield Case(f"regrow.tile-{tile}", regrow)

    if module == "KBAPP":
        def flooded_mountain(v, sand=False, parked=False):
            g = v.fixture()
            c = g.Campaign
            c.Island, c.ExtraDays = 5, 20
            c.Stonecutters, c.Diggers, c.Carpenters = 2, 2, 1
            c.Hero.X, c.Hero.Y = 29, 28
            g.Runtime.HeroOnShip = c.Flags.ShipOwned = True
            m = c.Map[4]
            # Water west of the mountain already has three connections.
            m[28][28], m[29][28], m[30][28] = 56, 55, 80
            m[29][27], m[29][29], m[30][27], m[30][29] = 58, 57, 52, 52
            m[31][28] = 32 if sand else 48
            for x in range(5):
                for y in range(5):
                    m[x][y] = 63 - 8 * (x == 4) - 2 * (y == 4)
            m[5][4] = 80
            g.World.WizardPosition.X, g.World.WizardPosition.Y = 20, 20
            g.World.MagePosition.X, g.World.MagePosition.Y = 22, 22
            m[20][20], m[22][22] = 12, 28
            v.set_game(g)
            v.real.update({"WorkersMenu", "SeaVoyage", "EnterIsland", "PlaceRoamingObject", "MoveRoamer",
                           "LeaveMageTile", "RegrowMountain", "AdvanceNearbyRoamers", "LocateViewportBuffer",
                           "FindWanderingArmy", "PrepareRoamerStep", "ApplyRoamerStep", "EncounterLanding",
                           "PlaceShip", "BoardShip", "BoardShipAt", "AbandonShip"})

            def command(scan, keys=()):
                v.scans.append(scan)
                ready(v, v.invoke("WaitForCommand", keys=keys))
                for name in ("DispatchCommand", "UpdateHeroFacing", "ResolveMovement", "AdvanceAdventureTime"):
                    ready(v, v.invoke(name))
                return v.game()

            def banks(state):
                tiles = state.Campaign.Map[4]
                return tiles[29][28], tiles[30][27], tiles[30][29], tiles[31][28]

            # Cut and dig east. Either build a bridge and sail or repeat the work.
            answers = [49, (77,), 53, 52, (77,)] if sand else [52, (77,), 51, (77,), 53]
            cut = command(17, [52, (77,), 51, (77,), *answers, 27])
            assert cut.Campaign.Map[4][30][28] == 0 and cut.Runtime.RegrowthCountdown == 5
            dug = command(17)
            assert dug.Campaign.Map[4][30][28] == (55 if sand else 63)
            assert banks(dug) == (63, 54, 53, 32 if sand else 52)
            if sand:
                assert command(17).Campaign.Map[4][30][28] == 4
                voyage = command(49).Campaign
                assert (voyage.Hero.X, voyage.Hero.Y, voyage.Map[4][30][28]) == (3, 3, 40)
                command(33)
                first = command(33)
                command(81)
                second = command(17)
                assert second.Campaign.Map[4][5][4] == 0 and second.Campaign.Stonecutters == 0
                for _ in range(5):
                    last = command(33)
                # A pending first mountain must not block the next timer.
                result = (first.Campaign.Map[4][30][28], first.Runtime.RegrowthPosition.X,
                          first.Runtime.RegrowthCountdown, second.Runtime.RegrowthPosition.X,
                          second.Runtime.RegrowthCountdown, last.Campaign.Map[4][5][4])
                assert result == (80, 100, 0, 5, 5, 80), result
                assert banks(first) == (55, 52, 52, 32)
                assert last.Runtime.RegrowthCountdown == 0 and last.Runtime.RegrowthPosition.X == 100
                return

            wait = command(71 if parked else 33)
            if parked:
                assert not wait.Runtime.HeroOnShip and wait.Campaign.ShipBackground == 63
            for _ in range(3):
                first = command(33)
            assert first.Campaign.Map[4][30][28] == 80 and first.Runtime.RegrowthCountdown == 0
            aboard = command(81) if parked else first
            assert aboard.Runtime.HeroOnShip and aboard.Campaign.Flags.ShipOwned
            assert command(17).Campaign.Map[4][30][28] == 0
            again = command(17)
            voyage = command(49).Campaign
            # A duplicate east bit changes water 63 to forest 71 and disables N.
            result = (banks(aboard), banks(again), voyage.Hero.X, voyage.Hero.Y)
            assert result == ((55, 52, 52, 48), (63, 54, 53, 52), 3, 3), result
            assert again.Campaign.Map[4][30][28] == 63 and again.Campaign.Diggers == 0
            if parked:
                assert first.Campaign.Map[4][29][28] == 14 and first.Campaign.ShipBackground == 55
                assert not first.Runtime.HeroOnShip and first.Campaign.Flags.ShipOwned

        yield Case("regrow.sand-next-mountain", lambda v: flooded_mountain(v, sand=True))
        yield Case("regrow.dig-twice-voyage", flooded_mountain)
        yield Case("regrow.dig-twice-parked-ship", lambda v: flooded_mountain(v, parked=True))

        def flooded_dwelling(v, hidden):
            g = v.fixture()
            c = g.Campaign
            c.Difficulty, c.Diggers, c.MagicPower, c.WizardRelations[0] = 3, 2, 2, 1
            for island in c.Dwellings:
                for d in island:
                    d.Species = 24
            d = c.Dwellings[0][7]
            d.X, d.Y, d.Species = 30, 29 if hidden else 39, 17
            m = c.Map[0]
            # Keep one existing connection beyond each of the four banks.
            m[30][27], m[30][28] = 50, 49
            m[28][29], m[29][29] = 56, 52
            m[31][29], m[32][29] = 56, 52
            m[30][31] = 48
            g.World.WizardPosition.X, g.World.WizardPosition.Y = 28, 31
            g.World.MagePosition.X, g.World.MagePosition.Y = 15, 15
            m[28][31], m[15][15] = 12, 28
            m[29][31], m[28][32] = 64, 64
            v.set_game(g)
            # The wizard tries south and east, both blocked, until the visit.
            v.cpu.mem_write(v.addresses[2][0], (23).to_bytes(4, "little"))
            common = {"RefreshDwellings", "RevealDwelling", "MoveRoamer", "PlaceRoamingObject",
                      "LeaveMageTile", "RevealNearbyTiles", "LocateViewportBuffer"}
            v.real.update(common | {"WorkersMenu", "WizardVisit", "PaymentFailed", "EncounterLanding",
                                    "AdvanceNearbyRoamers", "PrepareSave", "WriteCampaign"})

            def command(scan, keys=()):
                v.scans.append(scan)
                ready(v, v.invoke("WaitForCommand", keys=keys))
                for name in ("DispatchCommand", "UpdateHeroFacing", "ResolveMovement", "AdvanceAdventureTime"):
                    ready(v, v.invoke(name))
                return v.game().Campaign

            # Compare all five maps, except the two moving actors.
            m[28][31], m[15][15] = 0, 0

            def check():
                state = v.game()
                actual = state.Campaign
                for code, p in ((12, state.World.WizardPosition), (28, state.World.MagePosition)):
                    assert actual.Map[0][p.X][p.Y] == code
                    actual.Map[0][p.X][p.Y] = 0
                assert bytes(actual.Map) == bytes(c.Map)
                assert bytes(actual.Dwellings) == bytes(c.Dwellings)

            first = command(17, [51, (72,), 51, (77,), 50, 27])
            assert first.Diggers == 1 and first.Map[0][30][29] == 61
            m[30][29], m[30][28], m[29][29], m[31][29] = 61, 51, 60, 60
            check()
            # Walk west and dig the ground the hero just left.
            moved = command(75)
            assert (moved.Hero.X, moved.Hero.Y) == (29, 30)
            second = command(17)
            assert second.Diggers == 0 and second.Map[0][30][29] == 63
            m[30][29], m[30][30], m[30][31] = 63, 51, 49
            check()
            visit = command(79)
            assert visit.MagicPower == 3 and visit.Gold == c.Gold - 5000
            assert (visit.Hero.X, visit.Hero.Y) == (29, 30)
            m[d.X][d.Y] = 8
            if hidden:
                m[30][28], m[30][30], m[29][29], m[31][29] = 49, 50, 52, 56
            check()
            command(31)
            saved = v.disk["KB2.DAT"]

            # Loading runs RefreshDwellings a second time on the restored banks.
            v.fixture()
            v.disk["KB2.DAT"] = saved
            v.real.update(common | {"StartupMenu", "ReadCampaign", "PrepareLoadedCampaign"})
            v.scans.extend([28, 68, 21, 49])
            ready(v, v.invoke("RunGame", keys=[27]))
            check()

        yield Case("dig.dwelling-all-banks-after-save", lambda v: flooded_dwelling(v, True))
        yield Case("dig.open-all-banks-after-save", lambda v: flooded_dwelling(v, False))

        for item in (0, 9, 10):
            def dwelling_army(v, item=item):
                g = v.fixture()
                c = g.Campaign
                c.Island, c.Difficulty, c.EnemyGrace = 5, 3, 3
                c.MagicPower, c.WizardRelations[4], c.Stonecutters = 2, 1, 1
                c.Hero.X, c.Hero.Y = 29, 28
                g.World.WizardPosition.X, g.World.WizardPosition.Y = 28, 27
                g.World.MagePosition.X, g.World.MagePosition.Y = 15, 15
                m = c.Map[4]
                m[28][27], m[15][15], m[30][28] = 12, 28, 80
                for island in c.Dwellings:
                    for d in island:
                        d.Species = 24
                d = c.Dwellings[4][0]
                d.Species, d.X, d.Y = 17, 30, 29
                for slot, (x, y) in enumerate(((30, 29), (40, 40))):
                    a = c.WanderingArmies[4][slot]
                    a.X, a.Y, a.Counts[0] = x, y, 10
                    a.Species[:] = [0, 100, 100, 100, 100]
                    m[x][y] = 5
                v.set_game(g)
                # Keep a second known army on a treasure as a control.
                items = bytes(84) + bytes([item, 10]) + bytes(19)
                v.cpu.mem_write(v.addresses[5][0], items)
                v.cpu.mem_write(v.addresses[9][0] + 12, bytes([2]))
                # On the fifth command the wizard appears north of the hero.
                v.cpu.mem_write(v.addresses[2][0], (15022).to_bytes(4, "little"))
                common = {"RefreshDwellings", "RevealDwelling", "MoveRoamer", "PlaceRoamingObject",
                          "LeaveMageTile", "FindWanderingArmy", "RevealNearbyTiles", "LocateViewportBuffer"}
                v.real.update(common | {"WorkersMenu", "WizardVisit", "PaymentFailed", "RegrowMountain",
                                        "AdvanceNearbyRoamers", "PrepareRoamerStep", "ApplyRoamerStep",
                                        "PrepareSave", "WriteCampaign"})

                def command(scan, keys=()):
                    v.scans.append(scan)
                    ready(v, v.invoke("WaitForCommand", keys=keys))
                    for name in ("DispatchCommand", "UpdateHeroFacing", "ResolveMovement", "AdvanceAdventureTime"):
                        ready(v, v.invoke(name))
                    return v.game()

                # Change only the reference map below. The VM runs the entire sequence.
                m[28][27], m[15][15] = 0, 0
                army = c.WanderingArmies[4][0]

                def check(known):
                    state = v.game()
                    actual = state.Campaign
                    assert (actual.Island, actual.Hero.X, actual.Hero.Y) == (5, 29, 28)
                    for actor, p in ((12, state.World.WizardPosition), (28, state.World.MagePosition)):
                        assert actual.Map[4][p.X][p.Y] == actor
                        actual.Map[4][p.X][p.Y] = 0
                    assert bytes(actual.Map) == bytes(c.Map)
                    assert bytes(actual.WanderingArmies) == bytes(c.WanderingArmies)
                    assert v.read(v.addresses[5][0], 105) == items
                    assert v.read(v.addresses[9][0], 15) == bytes(12) + bytes([known, 0, 0])

                cut = command(17, [52, (77,), 50, 27])
                assert cut.Campaign.Stonecutters == 0 and cut.Runtime.RegrowthCountdown == 5
                m[30][28] = 0
                check(3)
                for _ in range(3):
                    command(33)
                visit = command(72)
                assert visit.Campaign.MagicPower == 3 and visit.Campaign.Gold == c.Gold - 5000
                assert visit.Runtime.RegrowthCountdown == 1
                m[30][29], m[30][28], army.Y = 8, 5, 28
                check(3)
                turn = command(33)
                if not item:
                    m[30][28], army.X = 80, 255
                known = 3 if item else 2
                assert turn.Runtime.RegrowthCountdown == int(bool(item))
                assert turn.Runtime.RegrowthPosition.X == (30 if item else 100)
                check(known)
                command(31)
                check(known)
                saved = v.disk["KB2.DAT"]

                # Continue the saved game in a fresh session, end the week and exit.
                v.fixture()
                v.disk["KB2.DAT"] = saved
                v.real.update(common | {"StartupMenu", "ReadCampaign", "PrepareLoadedCampaign",
                                        "EndWeek", "RelocateArmy"})
                # Select the fifth island and five nonempty stacks for the reinforcement.
                v.cpu.mem_write(v.addresses[2][0], (30).to_bytes(4, "little"))
                weeks = []

                def field(vm, args):
                    weeks.append(vm.game().Campaign.Weeks)
                    if len(weeks) == 2:
                        new = c.WanderingArmies[4][2 if item else 0]
                        m[56][22], new.X, new.Y = 5, 56, 22
                        new.Species[:] = [4, 10, 1, 0, 10]
                        new.Counts[:] = [142, 16, 125, 500, 16]
                    check(known)
                    return 0

                v.responses["DrawAdventureField"] = field
                v.scans.extend([28, 18, 1, 1, 68, 21, 49])
                ready(v, v.invoke("RunGame", keys=[27]))
                assert weeks == [100, 99]

            yield Case(f"regrow.revealed-army-save-reinforce-{item}", dwelling_army)

        for actor, item in ((12, 0), (28, 0), (23, 0), (5, 9), (5, 10)):
            def release(v, actor=actor, item=item):
                g = v.fixture()
                c = g.Campaign
                c.Island, c.Difficulty = 5, 3
                g.Runtime.RegrowthCountdown = 1
                g.Runtime.RegrowthPosition.X, g.Runtime.RegrowthPosition.Y = 30, 29
                c.Map[4][30][29] = actor
                for code, p, far in ((12, g.World.WizardPosition, 15), (28, g.World.MagePosition, 20)):
                    p.X, p.Y = (30, 29) if actor == code else (far, far)
                    c.Map[4][p.X][p.Y] = code
                if actor in (12, 28):
                    # Keep the visitor in place until the player opens the dialog.
                    for x in (29, 30, 31):
                        for y in (28, 29, 30):
                            if (x, y) not in ((30, 29), (30, 30)):
                                c.Map[4][x][y] = 64
                if actor == 23:
                    c.HiddenSpellIsland = 5
                    c.HiddenSpellPosition.X, c.HiddenSpellPosition.Y = 30, 29
                if item:
                    army = c.WanderingArmies[4][20]
                    army.X, army.Y, army.Counts[0] = 30, 29, 3
                    v.cpu.mem_write(v.addresses[5][0] + 104, bytes([item]))
                v.set_game(g)
                v.real.update({"RegrowMountain", "RitualGuardianVisit", "WizardVisit", "BlackMage",
                               "MoveRoamer", "LeaveMageTile", "PlaceRoamingObject", "EncounterLanding",
                               "AdvanceNearbyRoamers", "ApplyRoamerStep", "PrepareRoamerStep",
                               "LocateViewportBuffer", "FindWanderingArmy"})

                def command(scan, answer=()):
                    v.scans.append(scan)
                    v.scans.extend(answer)
                    ready(v, v.invoke("WaitForCommand", keys=[27]))
                    for name in ("DispatchCommand", "ResolveMovement", "AdvanceAdventureTime"):
                        ready(v, v.invoke(name))
                    return v.game()

                first = command(33)
                assert first.Campaign.Map[4][30][29] == actor and first.Runtime.RegrowthCountdown == 1
                if item:
                    # The army follows the hero and uncovers the item.
                    moved = command(80)
                    assert moved.Campaign.Hero.Y == 31 and moved.Campaign.WanderingArmies[4][20].Y == 30
                    assert v.read(v.addresses[5][0] + 104, 1) == bytes(1)
                else:
                    moved = command(72, {12: (), 28: (1,), 23: (21,)}[actor])
                assert moved.Campaign.Map[4][30][29] == item
                last = command(33)
                assert last.Campaign.Map[4][30][29] == (item or 80)
                assert last.Runtime.RegrowthCountdown == int(bool(item))

            yield Case(f"regrow.after-encounter-{actor}-{item}", release)
