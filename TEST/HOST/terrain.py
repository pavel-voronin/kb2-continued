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

    if module == "KBAPP":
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
