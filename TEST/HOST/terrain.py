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
