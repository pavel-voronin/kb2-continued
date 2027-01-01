"""Short orchestration protocols; the game loop is never a playthrough."""

from cases import Case, ready
from characterise import battle, preset, tree, projection
from runtime import INDEX, linear


def cases(module):
    # The normal menu skips absent rows. Exercise the original callers'
    # safeguards separately with a stale selection from the UI boundary.
    if module in ("KBARMY", "KBCASTLE", "KBBRES"):
        for peer in (False, True):
            for number in ((1, 6) if peer and module != "KBBRES" else (1,)):
                def stale(v, peer=peer, number=number):
                    g = preset(v)
                    g.Campaign.Flags.ArmyAvailable = True
                    g.Campaign.Castles[0][0].Owned = True
                    g.Campaign.Castles[0][0].Species[:] = [100] * 5
                    v.set_game(g)
                    steps = iter(([9] if peer != (module == "KBCASTLE") else []) + [48 + number, 27])
                    responses = {"ArmyChoice": lambda vm, args: next(steps)}
                    if module == "KBBRES":
                        combat = battle(v, True)
                        combat.Player[5].Species = 1
                        address = v.alloc(combat)

                        def remove_stack(vm, args):
                            key = next(steps)
                            if key == 49:
                                combat.Player[5 if peer else 0].Species = 100
                                vm.cpu.mem_write(linear(address), bytes(combat))
                                current = vm.game()
                                current.Runtime.BattleField[0][0] = 0
                                vm.set_game(current)
                            return key

                        ready(v, v.invoke("ReserveMenu", address, responses={"ArmyChoice": remove_stack}))
                        assert not any(n == "FindUnitCell" for _, n, _ in v.calls)
                    else:
                        entry = "CastleVisit" if module == "KBCASTLE" else "ArmyOverview"
                        ready(v, v.invoke(entry, keys=[9, 27], responses=responses))
                        assert any(n == "ShowNotice" and a == [12] for _, n, a in v.calls)
                    assert bytes(g.Campaign.Army) == bytes(v.game().Campaign.Army)

                yield Case(f"menu.stale-row.{peer}.{number}", stale)
    if module == "KBTOWN":
        def castle_at_edge(v):
            for x, y in ((2, 2), (63, 63)):
                g = preset(v)
                c = g.Campaign
                c.Castles[0][0].X, c.Castles[0][0].Y = x, y
                c.VisitedGarrisons[0] = 16
                v.set_game(g)
                v.scans.append(28)
                ready(v, v.invoke("TownVisit", keys=[51, 27]))
                for i in range(66):
                    for j in range(66):
                        c.Flags.Discovery[0][i][j] = max(abs(i-x), abs(j-y)) <= 3
                assert bytes(v.game().Campaign.Flags) == bytes(c.Flags)
                assert v.game().Campaign.VisitedGarrisons[0] == 17

        yield Case("town.castle-report-at-edge", castle_at_edge)

        def stale_relic(v):
            g = preset(v)
            steps = iter([56, 27])
            ready(v, v.invoke("TownVisit", responses={"MenuSelect": lambda vm, args: next(steps)}))
            assert bytes(g.Campaign.Relics) == bytes(v.game().Campaign.Relics)
            assert not any(n == "ShowNotice" for _, n, _ in v.calls)

        yield Case("menu.stale-relic", stale_relic)
    if module == "KBHERO":

        def unpopulated_row(v):
            g = preset(v)
            g.Campaign.Army[1].Species = 0
            g.Campaign.Army[1].Count = 3
            g.Campaign.Flags.ArmyAvailable = True
            v.set_game(g)
            entry = next(
                p["id"]
                for p in INDEX["points"]
                if p["file"] == "KBHERO.PAS"
                and p["routine"] == "DismissArmy"
                and p["kind"] == "routine"
            )

            def stack_background(vm):
                ss = vm.r("ss") * 16
                child = vm.r("bp")
                parent = vm.word(ss + child)
                low = child + 8
                assert 10 <= parent - low < 1024
                vm.cpu.mem_write(ss + low, b"\x09" * (parent - low))

            v.entry_probes[entry] = stack_background
            ready(v, v.invoke("DismissArmy", keys=[57]))
            assert (
                v.game().Campaign.Army[1].Species == 0
                and v.game().Campaign.Flags.ArmyAvailable
            )

        yield Case(
            "dismiss.unpopulated-row-with-defined-stack-background", unpopulated_row
        )
    elif module == "KBARMY":
        for available in (False, True):
            def clear_overview(v, available=available):
                g = preset(v)
                g.Runtime.PicturePage = 802
                g.Campaign.Flags.ArmyAvailable = available
                v.set_game(g)
                clears = []

                def capture(vm, args):
                    if args[1] == 19:
                        clears.append((vm.game().Runtime.PicturePage, list(args)))
                    return 0

                v.responses["ClearRectangle"] = capture
                ready(v, v.invoke("ArmyOverview", keys=[9, 27, 27] if available else [27]))
                assert clears == [(0, [8, 19, 520, 345])] * (2 if available else 1), clears
                assert v.game().Runtime.PicturePage == 802
                if available:
                    assert any(n == "DialogClose" for _, n, _ in v.calls)

            yield Case(f"army.clear-field.available-{available}", clear_overview)

        for name, keys, expected in (
            ("return-first", [49, 54], list(range(10))),
            ("return-second", [50, 54], list(range(10))),
            ("escape-with-temporary-stack", [50], list(range(10))),
            ("exchange-with-reserve", [50, 49], [0, 5, 2, 3, 4, 1, 6, 7, 8, 9]),
        ):

            def arrange_full_reserve(v, keys=keys, expected=expected):
                g = preset(v)
                g.Campaign.Flags.ArmyAvailable = True
                for i, stack in enumerate(g.Campaign.Army):
                    stack.Species = i
                    stack.Count = i + 10
                v.set_game(g)

                ready(v, v.invoke("ArmyOverview", keys=[9, *keys, 27, 27]))

                after = v.game()
                stacks = [(stack.Species, stack.Count) for stack in after.Campaign.Army]
                assert stacks == [(i, i + 10) for i in expected], stacks
                assert after.Runtime.ArrangementOverflow.Species == 100

            yield Case(f"army-arrangement.full-reserve.{name}", arrange_full_reserve)
    elif module == "KBSAVEUI":

        def named_save_arrows(v):
            v.set_game(v.fixture())
            ready(v, v.invoke("NamedSaveFailed", keys=[65, (72,), (75,), (77,), (80,), 66, 13]))
            name = bytes(v.game().Runtime.DataFileName)
            assert name[1:1 + name[0]] == b"AB.KB2", name

        yield Case("named-save.ignore-arrows", named_save_arrows)

        def named_write_denied(v):
            g = v.fixture()
            original = bytes(g.Runtime.DataFileName)
            v.set_game(g)
            v.responses["WriteCampaign"] = 0
            assert ready(v, v.invoke("NamedSaveFailed", keys=[65, 13])) == 1
            assert bytes(v.game().Runtime.DataFileName) == original
            assert [a for _, n, a in v.calls if n == "ShowNotice"] == [[25]]

        yield Case("named-save.failure-restores-filename", named_write_denied)
    elif module == "KBLOAD":
        def keep_scrolls(v):
            g = preset(v)
            g.Campaign.Map[0][11][13] = 9
            g.Campaign.Map[0][60][60] = 9
            g.Campaign.Map[0][20][21] = 10
            g.Campaign.Flags.Discovery[0][11][13] = True
            v.set_game(g)
            for _ in range(2):
                ready(v, v.invoke("PrepareLoadedCampaign"))
                assert bytes(v.game().Campaign.Map) == bytes(g.Campaign.Map)
                assert bytes(v.game().Campaign.Flags.Discovery) == bytes(g.Campaign.Flags.Discovery)

        yield Case("load.keeps-scroll-positions", keep_scrolls)

        for heading in (False, True):
            for other in (0, 1):
                def ship_art(v, heading=heading, other=other):
                    g = preset(v)
                    g.Runtime.HeroOnShip = True
                    g.Campaign.Flags.ShipOwned = True
                    g.Campaign.Flags.Heading = heading
                    g.Campaign.ShipHeading = other
                    v.set_game(g)
                    ready(v, v.invoke("PrepareLoadedCampaign"))
                    a = v.game()
                    assert a.Runtime.HeroOnShip and a.Campaign.Flags.Heading == heading
                    assert a.Campaign.ShipHeading == other
                    assert [args for _, n, args in v.calls if n == "MirrorTileArt"] == (
                        ([] if heading else [[15]]) + ([] if other else [[6]])
                    )

                yield Case(f"ship.load-art.{heading}.{other}", ship_art)

    elif module == "KBSTART":

        def named_ship(v):
            g = v.fixture()
            g.Runtime.HeroOnShip = True
            g.Campaign.Flags.ShipOwned = True
            v.set_game(g)
            v.disk["ONE.KB2"] = b""
            v.scans.extend([72, 28, 28])
            ready(v, v.invoke("StartupMenu"))
            assert [a for _, n, a in v.calls if n == "WriteCampaign"] == [[0]]
            assert v.game().Runtime.HeroOnShip
            assert not v.game().Campaign.Flags.Heading and not v.game().Campaign.ShipHeading

        yield Case("startup.named-ship", named_ship)

        def no_save(v):
            v.set_game(v.fixture())
            # Down selects disk. With no named files the same menu opens again.
            v.scans.extend([80, 28, 80, 72, 72, 28, 28])
            ready(v, v.invoke("StartupMenu"))
            assert not any(n == "ReadCampaign" for _, n, _ in v.calls), "read missing KB2.DAT"
            assert any(n == "GenerateWorld" for _, n, _ in v.calls)
            assert [a[2] for _, n, a in v.calls if n == "DrawText" and a[0]][:5] == [80, 90, 90, 80, 90]
            assert any(n == "DrawDisabledText" and a == [65, 70, "Продолжить"] for _, n, a in v.calls)

        yield Case("startup.skip-missing-save", no_save)

        def with_save(v):
            v.set_game(v.fixture())
            v.disk["KB2.DAT"] = bytes(27729)
            v.scans.extend([72, 80, 80, 72, 28, 28])
            ready(v, v.invoke("StartupMenu"))
            assert any(n == "ReadCampaign" for _, n, _ in v.calls)
            assert [a[2] for _, n, a in v.calls if n == "DrawText" and a[0]] == [70, 90, 70, 80, 70]
            assert not any(n == "DrawDisabledText" for _, n, _ in v.calls)

        yield Case("startup.continue-first", with_save)

        def cancel_then_continue(v):
            v.set_game(v.fixture())
            v.disk["KB2.DAT"] = bytes(27729)
            v.scans.extend([80, 28, 72, 1, 72, 28])
            ready(v, v.invoke("StartupMenu"))
            names = [n for _, n, _ in v.calls]
            assert not {"PrepareCampaign", "GenerateWorld", "WriteCampaign"}.intersection(names), "Esc started a new campaign"
            assert names.count("ReadCampaign") == 1
            assert [a[2] for _, n, a in v.calls if n == "DrawText" and a[0]] == [70, 80, 60, 90, 80, 70]

        yield Case("startup.escape-then-continue", cancel_then_continue)

        def cancel_then_retry(v):
            v.set_game(v.fixture())
            v.scans.extend([28, 80, 1, 28, 28])
            ready(v, v.invoke("StartupMenu"))
            assert [a for _, n, a in v.calls if n == "GenerateWorld"] == [[0]]
            assert sum(n == "DrawDisabledText" for _, n, _ in v.calls) == 2

        yield Case("startup.escape-then-retry", cancel_then_retry)

        for named in (False, True):

            def initial_write_denied(v, named=named):
                v.set_game(v.fixture())
                if named:
                    v.disk["ONE.KB2"] = b""
                v.scans.extend([72, 28, 28] if named else [28, 28])
                v.responses["WriteCampaign"] = 0
                ready(v, v.invoke("StartupMenu"))
                assert any(n == ("ReadCampaign" if named else "GenerateWorld") for _, n, _ in v.calls)
                assert [a for _, n, a in v.calls if n == "ShowNotice"] == [[25]]

            yield Case(f"startup.initial-save-failure.named-{named}", initial_write_denied)
    elif module == "KBUI":

        def save_notice(v):
            v.set_game(v.fixture())
            ready(v, v.invoke("ShowNotice", 25))
            assert [a[3] for _, n, a in v.calls if n == "DrawText"] == ["Не удалось сохранить игру."]

        yield Case("notice.save-failure", save_notice)
    elif module == "KBHELP":
        def close_help(v):
            v.set_game(v.fixture())
            ready(v, v.invoke("AdventureHelp", keys=[(72,)]))
            assert v.extended == 0, v.extended

        yield Case("help.consume-whole-arrow", close_help)

        def audio_captions(v):
            g = v.fixture()
            g.Runtime.MusicDisabled = True
            v.set_game(g)
            ready(v, v.invoke("AdventureHelp", keys=[27]))
            captions = [a[3] for _, n, a in v.calls if n == "DrawText"]
            assert "(F) выключить звук" in captions
            assert "(H) включить музыку" in captions

        yield Case("help.independent-audio-captions", audio_captions)
    elif module == "KBAPP":
        def learn_names(v):
            g = v.fixture()
            g.Runtime.PicturePage = 802
            c = g.Campaign
            # The same slot numbers are already known on a different island.
            for journal in (c.VisitedTowns, c.VisitedCastles):
                journal[0].Island, journal[0].Slot = 2, 1
            c.MagicPower, c.QuestFlags[0] = 2, 0
            c.Dwellings[0][7].Species = 0
            c.VisitedDwellings[1] = 128
            c.VisitedGarrisons[1] = 16
            for site, x, y, tile in (
                (c.Towns[0][0], 29, 30, 7), (c.Castles[0][0], 30, 29, 2),
                (c.Castles[0][4], 31, 29, 18), (c.Dwellings[0][7], 31, 30, 8),
                (g.World.MagePosition, 30, 31, 28),
            ):
                site.X, site.Y = x, y
                c.Map[0][x][y] = tile
            c.Castles[0][4].Owned = True
            v.set_game(g)
            v.real.update(("RevealNearbyTiles", "LocateViewportBuffer", "MapVisit", "TownVisit",
                           "CastleVisit", "DwellingVisit", "BlackMage", "ForgetDiscovery",
                           "PaymentFailed", "PrepareSave", "WriteCampaign", "TransmuteDwellings",
                           "RefreshDwellings", "RevealDwelling"))

            def command(scan, *scans, keys=(27,)):
                v.keys.clear()
                v.scans.extend((scan, *scans))
                ready(v, v.invoke("WaitForCommand", keys=keys))
                for name in ("DispatchCommand", "UpdateHeroFacing", "ResolveMovement", "AdvanceAdventureTime"):
                    ready(v, v.invoke(name, instructions=120_000_000, seconds=30))
                assert not v.scans
                after = v.game().Campaign
                assert (after.Hero.X, after.Hero.Y) == (30, 30)
                return after

            def names(*scans):
                v.real.update(e["name"] for owner, e in v.functions.values() if owner == "KBMAP")
                command(50, *scans, 1)
                page = v.game().Runtime.PicturePage
                pixels = [v.ega.pixel(x + 120, y + 72, page) for y in range(198) for x in range(264)]
                return tuple(pixels.count(ink) for ink in (15, 14, 11))

            def mage(event):
                seed = next(s for s in range(1000) if (((s * 134775813 + 1) & 0xffffffff) * 119 >> 32) // 10 == event)
                v.cpu.mem_write(v.addresses[2][0], seed.to_bytes(4, "little"))
                return command(80, 1)

            # Each question mark has nine ink pixels. Both castles are visible.
            unknown = (9, 18, 9)
            assert names(23) == unknown
            assert command(75).VisitedTowns[1].Island == 1
            town, castle, dwelling = names()
            assert town > 9 and (castle, dwelling) == unknown[1:]
            assert command(72, keys=(49, 27)).Flags.LocalMapOwned[0]
            # The chart names the unvisited garrison but not the dwelling.
            chart = names()
            assert chart[0] == town and chart[1] > 18 and chart[2] == 9
            assert names(57) == chart
            assert not mage(7).Flags.LocalMapOwned[0]
            known = names()
            assert known[0] == town and 18 < known[1] < chart[1] and known[2] == 9
            after = command(77)
            assert after.VisitedDwellings[0] == 128 and after.Dwellings[0][7].Count == 40
            assert names()[2] > 9
            # The lord changes the creatures before offering a reward.
            changed = command(72, keys=(50, 49, 27))
            assert changed.Dwellings[0][7].Species >= 5 and changed.Map[0][31][30] == 8
            assert changed.VisitedDwellings[1] == 128 and names()[2] == 9
            command(77)
            assert names()[2] > 9
            forgotten = mage(8)
            assert not any(bytes(forgotten.VisitedDwellings)) and not any(bytes(forgotten.VisitedGarrisons))
            assert names() == unknown
            assert command(73).VisitedGarrisons[0] == 16
            assert not v.game().Campaign.VisitedCastles[0].Island
            command(77)
            learned = names()
            assert learned[0] == 9 and learned[1] > 18 and learned[2] > 9
            command(31, 28)
            saved = v.disk["KB2.DAT"]
            v.fixture()
            v.disk["KB2.DAT"] = saved
            v.real.update(("StartupMenu", "ReadCampaign", "PrepareLoadedCampaign", "MapVisit"))
            v.scans.extend([28, 68, 21, 49])
            ready(v, v.invoke("RunGame", keys=[27]))
            assert v.game().Campaign.VisitedDwellings[0] == 128
            assert v.game().Campaign.VisitedGarrisons[0] == 16
            assert names(23) == learned

        yield Case("map.names-from-visits-purchase-forgetting-and-save", learn_names)

        def ask_castle(v):
            g = v.fixture()
            g.Runtime.PicturePage = 802
            c = g.Campaign
            c.Scrolls[2] = 1
            t, z = c.Towns[0][3], c.Castles[0][3]
            t.X, t.Y, z.X, z.Y = 29, 30, 56, 54
            c.Map[0][29][30] = 7
            c.Map[0][55][54], c.Map[0][56][54], c.Map[0][57][54] = 1, 2, 3
            c.Map[0][56][55] = 5
            c.WanderingArmies[0][3].X, c.WanderingArmies[0][3].Y = 56, 55
            c.Flags.Discovery[0][10][10] = True
            v.set_game(g)
            real = {"TownVisit", "RevealNearbyTiles", "LocateViewportBuffer", "AdventureMagic",
                    "CastleTeleport", "PrepareSave", "WriteCampaign", "ReadCampaign", "PrepareLoadedCampaign",
                    "StartupMenu"}
            real.update(e["name"] for owner, e in v.functions.values() if owner == "KBMAP")
            v.real.update(real)

            def command(scan, *scans, keys=(27,)):
                v.keys.clear()
                v.scans.extend((scan, *scans))
                ready(v, v.invoke("WaitForCommand", keys=keys))
                for name in ("DispatchCommand", "UpdateHeroFacing", "ResolveMovement", "AdvanceAdventureTime"):
                    ready(v, v.invoke(name, instructions=120_000_000, seconds=30))
                assert not v.scans
                return v.game().Campaign

            def check_map(*scans):
                command(50, *scans, 1)
                page = v.game().Runtime.PicturePage
                def pixel(x, y):
                    return v.ega.pixel(120+x, 72+y, page)
                assert pixel(224, 162) == 8 and pixel(224, 165) == 10
                assert sum(pixel(x, y) == 14 for x in range(190, 260) for y in range(145, 162)) > 9

            before = command(75)
            assert not before.Flags.Discovery[0][56][54] and not before.VisitedGarrisons[0]
            expected = before.Flags.Discovery
            for x in range(53, 60):
                for y in range(51, 58):
                    expected[0][x][y] = True
            for _ in range(2):
                after = command(75, 28, keys=(51, 27))
                assert bytes(after.Flags.Discovery) == bytes(expected), "castle report must reveal exactly 7x7"
                assert not any(bytes(after.VisitedCastles)) and not after.Flags.LocalMapOwned[0]
                assert bytes(after.VisitedGarrisons) == bytes([8, 0, 0, 0, 0])
                assert not any(v.read(v.addresses[9][0], 15))
            assert [a[2] for _, n, a in v.calls if n == "ArmyReport"] == ["Замок ГЛАЗГО"] * 2
            check_map(23)
            assert command(22, 4).Scrolls[2] == 1
            assert any(n == "ShowNotice" and a == [2] for _, n, a in v.calls)
            command(31, 28)
            saved = v.disk["KB2.DAT"]
            v.fixture()
            v.disk["KB2.DAT"] = saved
            v.real.update(real)
            v.scans.extend([28, 68, 21, 49])
            ready(v, v.invoke("RunGame", keys=[27]))
            assert bytes(v.game().Campaign.Flags.Discovery) == bytes(expected)
            check_map(23)

        yield Case("map.ask-about-castle-and-save", ask_castle)

        def scout_and_cast(v):
            g = v.fixture()
            g.Runtime.PicturePage = 802
            c = g.Campaign
            c.EnemyGrace = 40
            c.TornadoCharges = 1
            for x in range(66):
                c.Flags.Discovery[0][x][:] = bytes([1]) * 66
            for slot, x in ((0, 28), (20, 32)):
                a = c.WanderingArmies[0][slot]
                a.X, a.Y = x, 28
                c.Map[0][x][28] = 5
            v.set_game(g)
            addr = v.addresses[9][0]
            real = {a: e for a, e in v.functions.items() if e[0] in ("KBMAP", "KBMOTION", "KBWORLD")
                    or e[1]["name"] in ("CastTornado", "EncounterLanding")}
            for a in real:
                del v.functions[a]

            def command(scan):
                v.scans.append(scan)
                if scan == 50:
                    v.scans.append(1)
                ready(v, v.invoke("WaitForCommand", keys=[120]))
                ready(v, v.invoke("DispatchCommand", instructions=120_000_000, seconds=30))
                ready(v, v.invoke("ResolveMovement"))
                ready(v, v.invoke("AdvanceAdventureTime"))

            def color(x, y):
                return v.ega.pixel(120 + 4*x, 72 + 3*y, 802)

            try:
                command(77)
                assert v.game().Campaign.Hero.X == 31
                assert v.read(addr, 3) == bytes([1, 0, 16])
                command(50)
                assert color(28, 28) == color(32, 28) == 13
                command(20)
                moved = v.game().Campaign.WanderingArmies[0][20]
                assert v.game().Campaign.Map[0][moved.X][moved.Y] == 5
                assert v.read(addr, 3) == bytes([1, 0, 0])
                command(50)
                assert color(28, 28) == 13
                assert color(32, 28) == color(moved.X, moved.Y) == 10
            finally:
                v.functions.update(real)

        yield Case("map.scout-walk-away-and-cast-tornado", scout_and_cast)

        def map_before_wizard_step(v):
            preset(v)
            v.scans.append(50)
            ready(v, v.invoke("WaitForCommand", keys=[109]))
            ready(v, v.invoke("DispatchCommand"))
            order = [name for _, name, args in v.calls if name in ("MapVisit", "MoveRoamer")]
            assert order == ["MapVisit", "MoveRoamer"], order

        yield Case("map.shows-wizard-before-step", map_before_wizard_step)

        def audio_keys(v):
            g = v.fixture()
            for scan, effects_off, music_off in (
                (35, False, True), (33, True, True),
                (35, True, False), (33, False, False),
            ):
                g.Runtime.LastScan = scan
                v.set_game(g)
                v.calls.clear()
                ready(v, v.invoke("DispatchCommand"))
                g = v.game()
                assert g.Runtime.SoundDisabled == effects_off
                assert g.Runtime.MusicDisabled == music_off
                assert sum(n == "SyncMusic" for _, n, _ in v.calls) == (scan == 35)

        yield Case("audio.independent-f-and-h", audio_keys)

        for tile, frequency, delay in ((0, 600, 2), (64, 200, 30)):
            for muted in (False, True):

                def movement_sound(v, tile=tile, frequency=frequency, delay=delay, muted=muted):
                    g = v.fixture()
                    g.Runtime.SoundDisabled = not muted
                    g.Runtime.LastScan = 33
                    g.World.GenerationX = 31
                    g.Campaign.Map[0][31][30] = tile
                    v.set_game(g)

                    ready(v, v.invoke("DispatchCommand"))
                    assert v.game().Runtime.SoundDisabled == muted
                    ready(v, v.invoke("ResolveMovement"))

                    expected = [] if muted else [
                        ("PlayTone", [8 if tile == 64 else 9, frequency]), ("EndTone", [])
                    ]
                    assert [(n, a) for u, n, a in v.calls if u == "KBMUSIC"] == expected
                    assert v.effects == [("delay", delay)]
                    result = v.game()
                    assert result.World.GenerationX == (30 if tile == 64 else 31)
                    assert result.Runtime.GoodsMarketAge == (0 if tile == 64 else 1)

                yield Case(f"movement.sound-{frequency}.muted-{muted}", movement_sound)

        for tile, aboard, allowed in (
            (0, True, False),
            (47, True, False),
            (48, True, True),
            (63, True, True),
            (64, True, False),
            (48, False, False),
        ):

            def sea_voyage(v, tile=tile, aboard=aboard, allowed=allowed):
                g = v.fixture()
                g.Runtime.LastScan = 49
                g.Runtime.HeroOnShip = aboard
                g.Campaign.Map[0][g.Campaign.Hero.X][g.Campaign.Hero.Y] = tile
                v.set_game(g)
                ready(v, v.invoke("DispatchCommand"))
                opened = any(name == "SeaVoyage" for _, name, _ in v.calls)
                assert opened == allowed, (opened, allowed)

            yield Case(f"sea-voyage.tile-{tile}.aboard-{aboard}", sea_voyage)

        def ship_saves(v):
            g = v.fixture()
            g.Runtime.LastScan = 31
            g.Runtime.HeroOnShip = True
            g.Campaign.Flags.ShipOwned = True
            v.set_game(g)
            v.responses["WriteCampaign"] = 1
            ready(v, v.invoke("DispatchCommand"))
            assert [a for _, n, a in v.calls if n == "ShowNotice"] == [[23]]
            assert [a for _, n, a in v.calls if n == "WriteCampaign"] == [[1]]

        yield Case("ship.quick-save", ship_saves)

        def quick_write_denied(v):
            g = v.fixture()
            g.Runtime.LastScan = 31
            v.set_game(g)
            v.responses["WriteCampaign"] = 0
            ready(v, v.invoke("DispatchCommand"))
            assert [a for _, n, a in v.calls if n == "ShowNotice"] == [[25]]

        yield Case("quick-save.failure-notice", quick_write_denied)

        for aboard in (False, True):
            def failed_save_blocks_exit(v, aboard=aboard):
                g = v.fixture()
                g.Runtime.HeroOnShip = aboard
                g.Campaign.Flags.ShipOwned = aboard
                v.set_game(g)
                answers = iter((21, 21))

                def notice(vm, args):
                    g = vm.game()
                    g.Runtime.LastScan = next(answers)
                    vm.set_game(g)
                    return 0

                v.responses.update(ShowNotice=notice, NamedSaveFailed=1)
                assert ready(v, v.invoke("ConfirmExit")) == 0
                assert sum(n == "NamedSaveFailed" for _, n, _ in v.calls) == 1

            yield Case(f"exit.failed-named-save-stays-in-game.aboard-{aboard}", failed_save_blocks_exit)

        def loop(v):
            preset(v)
            commands = iter((72, 68, 68))
            answers = iter((0, 1))
            v.mock_own = {
                "WaitForCommand",
                "DispatchCommand",
                "UpdateHeroFacing",
                "ResolveMovement",
                "AdvanceAdventureTime",
                "ConfirmExit",
            }

            def command(vm, args):
                g = vm.game()
                g.Runtime.LastScan = next(commands)
                vm.set_game(g)
                return 0

            v.responses.update(
                WaitForCommand=command, ConfirmExit=lambda vm, args: next(answers)
            )
            before = tree(v.game())
            disk = v.disk.copy()
            tables = v.read(v.addresses[1][0], 540)
            result = v.invoke("RunGame")
            ready(v, result)
            assert sum(name == "WaitForCommand" for _, name, _ in v.calls) == 3
            assert sum(name == "ConfirmExit" for _, name, _ in v.calls) == 2
            return projection(v, before, [], result, disk, tables)

        yield Case("loop.command-then-rejected-exit-then-confirmed-exit", loop)

        def move_on_map(v, scan, x, y):
            g = v.game()
            g.Runtime.LastScan = scan
            g.World.GenerationX, g.World.GenerationY = x, y
            v.set_game(g)
            # Execute the real movement, encounter and victory routines together.
            real = {
                addr: entry for addr, entry in v.functions.items()
                if entry[0] in ("KBMOTION", "KBVISIT", "KBADVENT", "KBSCROLL")
                or entry[1]["name"] in ("VictoryReport", "BoardShipAt", "PlaceShip", "LeaveMageTile",
                                        "PlaceRoamingObject", "FindWanderingArmy")
            }
            for addr in real:
                del v.functions[addr]
            try:
                ready(v, v.invoke("ResolveMovement"))
            finally:
                v.functions.update(real)
            return v.game()

        for lead, rear in ((5, 5), (5, 28), (28, 5)):
            def chain(v, lead=lead, rear=rear):
                g = v.fixture()
                g.Campaign.Map[0][29][30] = 61
                if rear == lead:
                    # Keep the distant mage stationary during all three steps.
                    g.Campaign.Difficulty = 6
                    g.World.MagePosition.X = g.World.MagePosition.Y = 20
                    for x in range(19, 22):
                        for y in range(19, 22):
                            g.Campaign.Map[0][x][y] = 64
                    g.Campaign.Map[0][20][20] = 28
                for i, actor in enumerate((lead, rear)):
                    x = 31 + i
                    g.Campaign.Map[0][x][30] = actor
                    if actor == 28:
                        pos = g.World.MagePosition
                        v.cpu.mem_write(v.addresses[6][0], bytes([9 + i]))
                    else:
                        pos = g.Campaign.WanderingArmies[0][i]
                        v.cpu.mem_write(v.addresses[5][0] + i, bytes([9 + i]))
                    pos.X, pos.Y = x, 30
                v.set_game(g)
                after = move_on_map(v, 75, 29, 30)
                assert bytes(after.Campaign) == bytes(g.Campaign)
                assert bytes(after.World.MagePosition) == bytes(g.World.MagePosition)
                # Walk away. Each item reappears only after its last occupant leaves.
                after = move_on_map(v, 71, 29, 29)
                assert (after.Campaign.Hero.X, after.Campaign.Hero.Y) == (29, 29)
                assert [after.Campaign.Map[0][x][30] for x in (30, 31, 32)] == [lead, rear, 10]
                after = move_on_map(v, 75, 28, 29)
                assert after.Campaign.Map[0][31][30] == 9

            yield Case(f"movement.blocked-chain-{lead}-{rear}", chain)

        def wait_for_enemy(v):
            g = v.fixture()
            g.Campaign.Flags.ArmyAvailable = True
            a = g.Campaign.WanderingArmies[0][20]
            a.X, a.Y = 31, 30
            a.Species[:] = [0, 1, 100, 100, 100]
            g.Campaign.Map[0][31][30] = 5
            v.cpu.mem_write(v.addresses[5][0] + 20, bytes([10]))
            v.set_game(g)
            v.scans.extend([49, 28])
            after = move_on_map(v, 71, 30, 30)
            assert any(name == "Battle" for _, name, _ in v.calls)
            assert after.Campaign.WanderingArmies[0][20].X == 255
            assert after.Campaign.Map[0][30][30] == 0
            assert after.Campaign.Map[0][31][30] == 10

        yield Case("movement.wait-for-attack-over-treasure", wait_for_enemy)

        for tile in (0, 9, 10):
            def intercept(v, tile=tile):
                g = v.fixture()
                g.Runtime.HeroOnShip = g.Campaign.Flags.ShipOwned = True
                g.Campaign.Map[0][30][30] = 61
                g.Campaign.Map[0][30][31] = tile
                g.Campaign.Map[0][31][31] = 5
                a = g.Campaign.WanderingArmies[0][0]
                a.X, a.Y = 31, 31
                a.Species[:] = [0, 1, 100, 100, 100]
                a.Counts[:2] = [20, 20]
                v.set_game(g)
                v.scans.append(49)
                after = move_on_map(v, 80, 30, 31)
                assert after.Runtime.HeroOnShip and after.Campaign.Hero.Y == 30
                assert not any(name == "Battle" for _, name, _ in v.calls)
                assert after.Campaign.Map[0][30][31] == 5
                assert v.read(v.addresses[5][0], 1) == bytes([tile])
                after = move_on_map(v, 71, 29, 29)
                assert not after.Runtime.HeroOnShip and after.Campaign.Map[0][30][30] == 14
                after = move_on_map(v, 71, 28, 28)
                assert after.Campaign.Map[0][30][31] == tile

            yield Case(f"movement.intercept-before-landing-{tile}", intercept)

        for tile in (0, 4, 9, 10, 11, 14, 32, 47, 48, 63, 7, 8, 22):
            def follow(v, tile=tile):
                g = v.fixture()
                g.Campaign.Map[0][29][30] = 5
                a = g.Campaign.WanderingArmies[0][0]
                a.X, a.Y = 29, 30
                g.Campaign.Map[0][31][30] = tile
                g.Campaign.Flags.PaperChartPresent[0] = True
                if tile == 14:
                    g.Campaign.Ship.X, g.Campaign.Ship.Y = 31, 30
                    g.Campaign.Flags.ShipOwned = True
                    g.Campaign.ShipBackground = 61
                if tile == 11:
                    g.Campaign.Underground[0][0].X, g.Campaign.Underground[0][0].Y = 31, 30
                    g.Campaign.Underground[0][1].X, g.Campaign.Underground[0][1].Y = 42, 42
                v.set_game(g)
                v.scans.append(1)
                v.keys.append(49)
                after = move_on_map(v, 77, 31, 30).Campaign
                left = (after.Hero.X, after.Hero.Y) != (30, 30)
                assert after.WanderingArmies[0][0].X == (30 if left else 29)
                assert after.Map[0][30][30] == (5 if left else 0)

            yield Case(f"movement.follows-only-if-hero-leaves-{tile}", follow)

        for tile in (0, 9, 10):
            for seed, age, end in ((5, 0, (29, 29)), (12345, 0, (29, 30)), (5, 7, (10, 11))):
                def mage_step(v, tile=tile, seed=seed, age=age, end=end):
                    g = v.fixture()
                    g.Campaign.Difficulty = 6
                    g.Campaign.Flags.PaperChartPresent[0] = True
                    g.World.MagePosition.X, g.World.MagePosition.Y = 29, 30
                    g.World.MageAge = age
                    g.Campaign.Map[0][29][30] = 28
                    v.cpu.mem_write(v.addresses[6][0], bytes([tile]))
                    for i in (0, 1):
                        a = g.Campaign.WanderingArmies[0][i]
                        a.X, a.Y = 31 + i, 30
                        g.Campaign.Map[0][a.X][a.Y] = 5
                    v.cpu.mem_write(v.addresses[5][0], bytes([9, 10]))
                    v.cpu.mem_write(v.addresses[2][0], seed.to_bytes(4, "little"))
                    v.set_game(g)
                    v.scans.append(1)
                    v.keys.append(49)
                    after = move_on_map(v, 75, 29, 30)
                    c, w = after.Campaign, after.World
                    left = end != (29, 30)
                    assert (w.MagePosition.X, w.MagePosition.Y) == end
                    assert w.MageAge == (0 if age else 1)
                    assert c.Map[0][end[0]][end[1]] == 28
                    assert v.read(v.addresses[6][0], 1) == bytes([0 if left else tile])
                    assert any(n == "BlackMage" for _, n, _ in v.calls) == (not left)
                    assert (c.Hero.X, c.Hero.Y) == (29 if left else 30, 30)
                    assert [c.WanderingArmies[0][i].X for i in (0, 1)] == ([30, 31] if left else [31, 32])
                    assert [c.Map[0][x][30] for x in range(29, 33)] == ([0, 5, 5, 10] if left else [28, 0, 5, 5])
                    assert v.read(v.addresses[5][0], 2) == (bytes([0, 9]) if left else bytes([9, 10]))

                yield Case(f"movement.mage-step-{tile}-{seed}-{age}", mage_step)

        def mage_arrives(v):
            g = v.fixture()
            g.World.MagePosition.X, g.World.MagePosition.Y = 20, 20
            g.Campaign.Map[0][20][20] = 28
            g.World.MageAge = 7
            a = g.Campaign.WanderingArmies[0][0]
            a.X, a.Y = 29, 30
            g.Campaign.Map[0][29][30] = 5
            v.set_game(g)
            # The mage reappears on the grass that the hero selected.
            v.cpu.mem_write(v.addresses[2][0], (2246).to_bytes(4, "little"))
            after = move_on_map(v, 77, 31, 30)
            c = after.Campaign
            assert any(n == "BlackMage" for _, n, _ in v.calls)
            assert c.Map[0][31][30] == 28 and c.Map[0][20][20] == 0
            assert (c.Hero.X, c.Hero.Y) == (30, 30)
            assert c.WanderingArmies[0][0].X == 29
            assert c.Map[0][29][30] == 5 and c.Map[0][30][30] == 0

        yield Case("movement.mage-arrives-before-landing", mage_arrives)

        # A random move can use the last square that the pursuit frees, but not a hidden item.
        for seed, age, tile, target in ((5, 0, 0, 0), (1066, 7, 0, 0), (5, 0, 9, 0), (5, 0, 0, 61)):
            def mage_behind(v, seed=seed, age=age, tile=tile, target=target):
                g = v.fixture()
                g.Campaign.Difficulty = 6
                g.World.MagePosition.X, g.World.MagePosition.Y = 29, 30
                g.World.MageAge = age
                g.Campaign.Map[0][29][30] = 28
                g.Campaign.Map[0][31][30] = target
                a = g.Campaign.WanderingArmies[0][0]
                a.X, a.Y = 29, 29
                g.Campaign.Map[0][29][29] = 5
                v.set_game(g)
                v.cpu.mem_write(v.addresses[5][0], bytes([tile]))
                v.cpu.mem_write(v.addresses[2][0], seed.to_bytes(4, "little"))
                after = move_on_map(v, 77, 31, 30)
                c, w = after.Campaign, after.World
                moved = target == 0 and tile == 0
                assert (c.Hero.X, c.Hero.Y) == (30 if target else 31, 30)
                assert c.WanderingArmies[0][0].X == (29 if target else 30)
                assert (w.MagePosition.X, w.MagePosition.Y) == (29, 29 if moved else 30)
                assert c.Map[0][29][29] == (28 if moved else 5 if target else tile)
                assert c.Map[0][29][30] == (0 if moved else 28)

            yield Case(f"movement.mage-behind-{seed}-{tile}-{target}", mage_behind)

        def map_command(v, scan):
            g = v.game()
            g.Runtime.LastScan = scan
            g.World.GenerationX, g.World.GenerationY = g.Campaign.Hero.X, g.Campaign.Hero.Y
            v.set_game(g)
            real = {
                addr: entry for addr, entry in v.functions.items()
                if entry[0] in ("KBMAGIC", "KBVISIT", "KBMOTION", "KBADVENT", "KBWORLD")
                or entry[1]["name"] in ("VictoryReport", "ArmyReport", "PlaceShip")
            }
            for addr in real:
                del v.functions[addr]
            try:
                for name in ("DispatchCommand", "UpdateHeroFacing", "ResolveMovement", "AdvanceAdventureTime"):
                    ready(v, v.invoke(name))
            finally:
                v.functions.update(real)
            return v.game()

        def arrivals(v):
            g = v.fixture()
            g.Campaign.Flags.ArmyAvailable = True
            g.Campaign.Difficulty = 6
            for i, (x, y) in enumerate(((30, 30), (42, 42))):
                g.Campaign.Underground[0][i].X, g.Campaign.Underground[0][i].Y = x, y
                g.Campaign.Map[0][x][y] = 11
            g.Campaign.Hero.X, g.Campaign.Hero.Y = 31, 31
            g.World.MagePosition.X = g.World.MagePosition.Y = 20
            g.Campaign.Map[0][20][20] = 28
            g.World.WizardPosition.X = g.World.WizardPosition.Y = 15
            g.Campaign.Map[0][15][15] = 12
            return g

        def guard(c, x, y, single=False, land=0):
            a = c.WanderingArmies[land][1]
            a.X, a.Y = x, y
            a.Species[:] = [0, 100 if single else 1, 100, 100, 100]
            a.Counts[:2] = [20, 0 if single else 20]
            c.Map[land][x][y] = 5

        for seed, actor, blocked in ((1661, 12, False), (40644, 28, False), (5166, 12, True)):
            def town_roamer(v, seed=seed, actor=actor, blocked=blocked):
                g = arrivals(v)
                c = g.Campaign
                c.Scrolls[3] = 1
                c.VisitedTowns[0].Island = c.VisitedTowns[0].Slot = 1
                for x in range(66):
                    for y in range(66):
                        if min(x, y, 65 - x, 65 - y) < 5 or (blocked and 7 <= x <= 9 and 7 <= y <= 9):
                            c.Map[0][x][y] = 48
                c.Map[0][8][8] = 7
                c.Map[0][7][9] = 48
                v.set_game(g)
                v.real.add("BlackMage")
                v.scans.extend([5, 28, 1])
                v.cpu.mem_write(v.addresses[2][0], seed.to_bytes(4, "little"))
                after = map_command(v, 22)
                b, w = after.Campaign, after.World
                assert b.Gold == c.Gold and b.Scrolls[3] == 0, (b.Gold, b.Scrolls[3])
                assert not any(n == "WizardVisit" for _, n, _ in v.calls)
                assert (b.Hero.X, b.Hero.Y) == ((8, 6) if blocked else (7, 8)), (b.Hero.X, b.Hero.Y)
                assert b.Map[0][b.Hero.X][b.Hero.Y] == 0 and b.Map[0][7][6 if blocked else 7] == actor
                for tile, p in ((12, w.WizardPosition), (28, w.MagePosition)):
                    assert b.Map[0][p.X][p.Y] == tile and bytes(b.Map[0]).count(tile) == 1
                assert b.Map[0][15][15] == b.Map[0][20][20] == 0

            yield Case(f"arrival.town-roamer-{seed}", town_roamer)

        def return_to_guard(v):
            g = arrivals(v)
            guard(g.Campaign, 33, 31)
            v.set_game(g)
            map_command(v, 72)
            away = map_command(v, 75).Campaign
            assert (away.Hero.X, away.Hero.Y) == (43, 42) and away.Map[0][31][30] == 5
            v.scans.extend([49, 28])
            back = map_command(v, 75).Campaign
            assert (back.Hero.X, back.Hero.Y) == (31, 30)
            assert back.Map[0][31][30] == 0, "army under hero on return"
            calls = [n for _, n, _ in v.calls]
            assert calls.index("DrawAdventureField") < calls.index("Battle")
            assert calls.count("Battle") == 1 and back.WanderingArmies[0][1].X == 255
            assert back.Map[0][31][29] == 0
            assert map_command(v, 77).Campaign.Hero.X == 32

        yield Case("arrival.tunnel-round-trip", return_to_guard)

        for actor, item, encounter in ((5, 9, "Battle"), (5, 10, "Battle"), (12, 0, "WizardVisit"), (28, 10, "BlackMage")):
            def tunnel(v, actor=actor, item=item, encounter=encounter):
                g = arrivals(v)
                c = g.Campaign
                c.Hero.X, c.Hero.Y = 31, 30
                if actor == 5:
                    guard(c, 43, 42)
                    v.cpu.mem_write(v.addresses[5][0] + 1, bytes([item]))
                else:
                    p = g.World.MagePosition if actor == 28 else g.World.WizardPosition
                    c.Map[0][p.X][p.Y] = 0
                    p.X, p.Y = 43, 42
                    c.Map[0][43][42] = actor
                    if actor == 28:
                        v.cpu.mem_write(v.addresses[6][0], bytes([item]))
                        c.Map[0][44][42] = 64  # The random step east fails.
                v.set_game(g)
                v.scans.extend([49, 28])
                after = map_command(v, 75)
                c = after.Campaign
                assert (c.Hero.X, c.Hero.Y) == (43, 42)
                assert c.Map[0][43][42] == item
                calls = [n for _, n, _ in v.calls]
                assert calls.count(encounter) == 1 and calls.index("DrawAdventureField") < calls.index(encounter)
                if actor == 5:
                    assert c.WanderingArmies[0][1].X == 255
                    assert v.read(v.addresses[5][0] + 1, 1) == bytes(1)
                else:
                    p = after.World.MagePosition if actor == 28 else after.World.WizardPosition
                    assert (p.X, p.Y) == (43, 41) and c.Map[0][43][41] == actor
                    assert v.read(v.addresses[6][0], 1) == bytes(1)

            yield Case(f"arrival.tunnel-{actor}-{item}", tunnel)

        for island, answer, single in ((1, 1, False), (1, 28, False), (2, 28, False), (1, 28, True)):
            def castle(v, island=island, answer=answer, single=single):
                g = arrivals(v)
                c = g.Campaign
                c.Scrolls[2] = 1
                c.VisitedCastles[0].Island, c.VisitedCastles[0].Slot = island, 1
                land = island - 1
                c.Castles[land][0].X, c.Castles[land][0].Y = 38, 54
                c.Map[land][38][54] = 2
                guard(c, 38, 55, single, land)
                v.set_game(g)
                v.scans.extend([4, answer, 49, 77])
                after = map_command(v, 22)
                c = after.Campaign
                calls = [n for _, n, _ in v.calls]
                if answer == 1:
                    assert c.Scrolls[2] == 1 and c.Map[land][38][55] == 5
                    assert (c.Hero.X, c.Hero.Y) == (31, 31) and "Battle" not in calls
                    return
                assert c.Island == island and (c.Hero.X, c.Hero.Y) == (38, 55)
                assert c.Scrolls[2] == 0 and c.Days == 199
                assert c.Map[land][38][55] == 0 and c.WanderingArmies[land][1].X == 255
                assert calls.count("Battle") == (0 if single else 1)
                assert calls.count("DrawAdventureField") == 1
                assert after.World.MageAge == 0, "a dialog key gave the mage an extra turn"

            yield Case(f"arrival.castle-{island}-{answer}-{single}", castle)

        # The island is populated again before the teleport places the hero.
        # With RandSeed 12345 the wizard appears at (25,18), the mage at (5,35).
        for x, y, event in ((25, 18, "WizardVisit"), (5, 35, "BlackMage"), (15, 15, None)):
            def repopulate(v, x=x, y=y, event=event):
                g = arrivals(v)
                c = g.Campaign
                c.Scrolls[2] = 1
                c.VisitedCastles[0].Island = c.VisitedCastles[0].Slot = 1
                c.Castles[0][0].X, c.Castles[0][0].Y = x, y - 1
                c.Map[0][x][y - 1] = 2
                v.set_game(g)
                v.scans.extend([4, 28])
                after = map_command(v, 22)
                c = after.Campaign
                assert (c.Hero.X, c.Hero.Y) == (x, y) and c.Map[0][x][y] == 0
                calls = [n for _, n, _ in v.calls if n in ("WizardVisit", "BlackMage", "Battle")]
                assert calls == ([event] if event else [])
                if event:
                    assert c.Map[0][x + 1][y - 1] == (12 if event == "WizardVisit" else 28)

            yield Case(f"arrival.castle-after-placement-{event}", repopulate)

        def travel(v):
            g = v.fixture()
            g.Runtime.LastScan = 72
            g.World.GenerationY = 29
            g.Campaign.Map[0][30][29] = 9
            v.set_game(g)

            def teleport(vm, args):
                g = vm.game()
                g.Campaign.Island = 2
                vm.set_game(g)
                return 0

            v.responses["PaperScrollVisit"] = teleport
            ready(v, v.invoke("ResolveMovement"))
            calls = [n for _, n, _ in v.calls if n in ("AdvanceNearbyRoamers", "PaperScrollVisit")]
            assert calls == ["AdvanceNearbyRoamers", "PaperScrollVisit"]
            assert v.game().Campaign.Island == 2

        yield Case("movement.scroll-changes-island", travel)

        def grace(v):
            g = preset(v)
            g.Runtime.LastScan = 72
            g.Campaign.EnemyGrace = 1
            v.set_game(g)

            def expire(vm, args):
                state = vm.game()
                state.Campaign.EnemyGrace = 0
                vm.set_game(state)
                return 0

            v.responses["AdvanceNearbyRoamers"] = expire
            ready(v, v.invoke("ResolveMovement"))
            assert any(
                name == "CopyRecord" and args[:3] == [0, 5, 2880]
                for _, name, args in v.calls
            )

        yield Case("movement.grace-expiry-refreshes-army-art", grace)
        from matrix import sample

        yield sample(
            module, "WaitForCommand", "idle-below-million", rich=False, idle_polls=3
        )
    elif module == "KBMAP":
        from matrix import sample

        yield sample(
            module,
            "MapVisit",
            "printer-unavailable-local-io-disabled",
            values=[1],
            scans=[63, 1],
        )
        yield sample(
            module,
            "MapVisit",
            "undiscovered-printer-and-unmapped-tile",
            values=[1],
            scans=[63, 1],
            printer=True,
            changes={
                "Campaign.Flags.Discovery.0.30.30": True,
                "Campaign.Map.0.30.30": 16,
            },
        )
        yield sample(
            module,
            "MapVisit",
            "unsupported-island-zero",
            # Island zero reads discovery flags before the array, including the
            # font pointer. Keep the original fixture address for stubbed graphics.
            changes={"Runtime.FontPointer": 0x15080008},
            values=[0],
            scans=[63, 1],
            printer=True,
        )

        def map_rows(v):
            g = preset(v)
            g.Runtime.PicturePage = 802
            colors = [10, 15, 8, 15, 7, 13, 0, 1, 5, 15, 15, 5, 13, 0, 15, 0,
                      0, 0, 7, 0, 0, 0, 8, 1, 0, 0, 0, 0, 13, 0, 0, 0]
            colors += [14] * 16 + [9] * 16 + [2] * 16 + [6] * 16 + [0] * 160
            for x in range(66):
                for y in range(66):
                    g.Campaign.Map[4][x][y] = (x + y * 66) % 256
                    g.Campaign.Flags.Discovery[4][x][y] = (x + y) % 3 != 1
            for full in (False, True):
                g.Campaign.Flags.LocalMapOwned[4] = full
                v.set_game(g)
                v.scans.extend([57, 1])
                ready(v, v.invoke("MapVisit", 5, seconds=15))
                assert not v.effects
                assert len(v.ega.port_log) == 66 * 4 * (3 if full else 1)
                assert bytes(v.game().Campaign.Flags.Discovery) == bytes(g.Campaign.Flags.Discovery)
                for y in range(66):
                    for x in range(66):
                        tile = (x + y * 66) % 256
                        # No actor records back these synthetic tile numbers.
                        color = 10 if tile in (5, 12, 28) else colors[tile]
                        if (x + y) % 3 == 1:
                            if not full:
                                color = 0
                            elif tile in (9, 10):
                                color = 10
                        for dy in range(3):
                            for dx in range(4):
                                pixel = v.ega.pixel(120 + x*4 + dx, 72 + y*3 + dy, 802)
                                assert pixel == color, (full, x, y, tile, pixel, color)

        yield Case("map.rows-colors-and-hidden-cells", map_rows)

        def print_map(v):
            g = preset(v, rich=True)
            tiles = (7, 8, 11, 5, 12, 28, 9, 10, 22, 1, 2, 3, 18, 4, 14, 23, 0, 32, 48, 64, 80)
            for x, tile in enumerate(tiles, 5):
                for y in (5, 60):
                    g.Campaign.Map[0][x][y] = tile
                    g.Campaign.Flags.Discovery[0][x][y] = y == 5
            g.World.WizardPosition.X, g.World.WizardPosition.Y = 28, 32
            g.World.MagePosition.X, g.World.MagePosition.Y = 32, 32
            for x, tile in ((28, 12), (29, 5), (32, 28), (33, 5), (34, 5)):
                g.Campaign.Map[0][x][32] = tile
                g.Campaign.Flags.Discovery[0][x][32] = True
            for slot, x in enumerate((29, 33, 34)):
                a = g.Campaign.WanderingArmies[0][slot]
                a.X, a.Y = x, 32
            v.set_game(g)
            v.cpu.mem_write(v.addresses[9][0], bytes([2]))
            v.cpu.mem_write(v.addresses[5][0] + 2, bytes([9]))
            v.support(65535)
            v.scans.extend([63, 57, 63, 57, 63, 1])
            ready(v, v.invoke("MapVisit", 1, instructions=120_000_000, seconds=60))
            v.support(65534)
            assert bytes(v.game().Campaign.Flags.Discovery) == bytes(g.Campaign.Flags.Discovery)

            # Each ESC K band contains a border, 56 cells of 8 columns and a border.
            _, explored, full, restored = v.disk["LPT1"].split(b"\x07\x0e")
            assert restored == explored
            town = bytes([255] * 8)
            dwelling = bytes([24, 24, 24, 255, 255, 24, 24, 24])
            actor = bytes([126, 6, 14, 126, 14, 6, 126, 0])
            treasure = bytes([65, 99, 54, 28, 28, 54, 99, 65])
            stone = bytes([255, 170, 255, 85] * 2)
            land = bytes([129, 0, 0, 24, 24, 0, 0, 129])
            water = bytes([170, 85] * 4)
            forest = bytes([255, 0, 0, 255, 0, 0, 255, 0])
            mountains = bytes([146] * 8)
            common = town + dwelling * 2 + land * 3
            rest = town * 4 + water * 2 + treasure + land * 2 + water + forest + mountains
            end = 1 + 8 * len(tiles)
            for page, hidden in ((explored, bytes(end - 1)), (full, common + land * 2 + stone + rest)):
                bands = page.split(b"\x1bK\xc2\x01")[1:]
                assert len(bands) == 58
                assert bands[56][1:end] == hidden
                assert bands[1][1:end] == common + treasure * 2 + stone + rest
                row = bands[28]
                for x, expected in ((28, actor), (29, actor), (32, actor), (33, actor), (34, treasure)):
                    start = 1 + 8 * (x - 5)
                    assert row[start:start+8] == expected, (x, row[start:start+8])

        yield Case("map.print-follows-space-and-discovery", print_map)

        def nearby(v):
            g = preset(v, rich=True)
            g.Runtime.PicturePage = 802
            for x, y, tile in ((28, 32, 12), (32, 28, 28), (31, 31, 5)):
                g.Campaign.Map[0][x][y] = tile
                g.Campaign.Flags.Discovery[0][x][y] = True
            g.World.WizardPosition.X, g.World.WizardPosition.Y = 28, 32
            g.World.MagePosition.X, g.World.MagePosition.Y = 32, 28
            a = g.Campaign.WanderingArmies[0][0]
            a.X, a.Y = 31, 31
            v.set_game(g)
            v.cpu.mem_write(v.addresses[6][0], bytes([10]))

            def visit(positions, toggle=False):
                v.scans.extend([57, 1] if toggle else [1])
                ready(v, v.invoke("MapVisit", 1, seconds=20))
                for (x, y), color in positions.items():
                    pixel = v.ega.pixel(120 + 4*x, 72 + 3*y, 802)
                    assert pixel == color, (x, y, pixel, color)

            visit({(28, 32): 13, (32, 28): 13, (31, 31): 13})
            g.Campaign.Hero.X, g.Campaign.Hero.Y = 25, 25
            v.set_game(g)
            visit({(28, 32): 10, (32, 28): 15, (31, 31): 10}, True)
            visit({(28, 32): 10, (32, 28): 15, (31, 31): 10}, True)
            v.cpu.mem_write(v.addresses[9][0], bytes([1]))
            visit({(31, 31): 13})
            g.Campaign.Flags.Discovery[0][32][28] = False
            v.set_game(g)
            visit({(32, 28): 10}, True)

        yield Case("map.actors-inside-and-outside-view", nearby)

        def remember_map(v):
            preset(v, rich=True)

            def visit(*scans):
                v.scans.extend((*scans, 1))
                ready(v, v.invoke("MapVisit", 1, instructions=120_000_000, seconds=30))
                return bytes(v.ega.snapshot())

            explored = visit()
            full = visit(57)
            assert full != explored
            assert visit() == full, "reopening lost the full map"
            assert visit(57) == explored
            assert visit() == explored
            assert visit(57) == full
            ready(v, v.invoke("ResetMapView"))
            assert visit() == explored

        yield Case("map.remembers-space", remember_map)

        def map_names(v):
            g = preset(v)
            g.Runtime.PicturePage = 802
            c = g.Campaign
            c.Hero.X, c.Hero.Y = 7, 42
            tiles = c.Map[0]
            # Several sites compete for space in the lower right corner.
            towns = [(5, 5, 1), (56, 60, 8), (60, 60, 3), (60, 38, 7), (60, 47, 4)]
            castles = [(53, 7, 21), (13, 47, 26), (51, 58, 23), (32, 46, 1), (47, 9, 15)]
            dwellings = [(47, 32, 9), (39, 28, 2), (49, 59, 6), (40, 56, 7),
                         (10, 30, 5), (38, 16, 5), (22, 49, 5), (29, 27, 5)]
            for t, (x, y, name) in zip(c.Towns[0], towns):
                t.X, t.Y, t.Name = x, y, name
                tiles[x][y] = 7
            for z, (x, y, name) in zip(c.Castles[0], castles):
                z.X, z.Y, z.Name = x, y, name
                z.Owned = x == 51
                tiles[x-1][y], tiles[x][y], tiles[x+1][y] = 1, 18 if z.Owned else 2, 3
            for d, (x, y, species) in zip(c.Dwellings[0], dwellings):
                d.X, d.Y, d.Species = x, y, species
                tiles[x][y] = 8
            for x, y in ((49, 55), (56, 55), (5, 1)):
                tiles[x][y] = 22
            c.Flags.Discovery[0][5][5] = True
            c.VisitedTowns[0].Island, c.VisitedTowns[0].Slot = 2, 2
            c.VisitedTowns[1].Island = c.VisitedTowns[1].Slot = 1
            c.VisitedDwellings[0] = 255
            v.set_game(g)

            def visit(*scans, close=1):
                v.scans.extend((*scans, close))
                ready(v, v.invoke("MapVisit", 1, instructions=120_000_000, seconds=30))
                assert v.game().Runtime.LastScan == close
                assert bytes(v.game().Campaign) == bytes(c)
                assert v.ega.gc[1] == 0 and v.ega.gc[8] == 255
                return bytes(v.ega.snapshot())

            def pixel(x, y):
                return v.ega.pixel(120 + x, 72 + y, 802)

            def label(x, y, width, ink, count):
                pixels = [pixel(x+i, y+j) for j in range(9) for i in range(width)]
                assert set(pixels) == {0, ink} and pixels.count(ink) == count, (x, y, pixels.count(ink))
                assert not any(pixels[:width] + pixels[-width:] + pixels[::width] + pixels[width-1::width])

            plain = visit()
            local = visit(23, 57, close=50)
            assert local != plain and visit() == local
            label(1, 4, 49, 15, 145)
            assert not any(pixel(x, y) for x in range(264) for y in range(18, 198))
            assert visit(23) == plain
            # Reveal one unknown site of each kind. Hidden sites must stay blank.
            for x, y, _ in (towns[3], castles[0], dwellings[4]):
                c.Flags.Discovery[0][x][y] = True
            c.VisitedDwellings[0] &= ~(1 << 4)
            v.set_game(g)
            visible = visit()
            visit(23)
            label(1, 4, 49, 15, 145)
            for (x, y, _), ink in ((towns[3], 15), (castles[0], 14), (dwellings[4], 11)):
                left, top = 4*x - 1, 3*y - 11
                label(left, top, 7, ink, 9)
                for j, bits in enumerate((14, 17, 1, 2, 4, 0, 4), 1):
                    for i in range(5):
                        assert pixel(left+1+i, top+j) == (ink if bits & (16 >> i) else 0)
            assert visit(23) == visible
            for x, y, _ in (towns[3], castles[0], dwellings[4]):
                c.Flags.Discovery[0][x][y] = False
            c.VisitedDwellings[0] = 255
            c.Flags.LocalMapOwned[0] = True
            v.set_game(g)
            chart = visit(57)
            named = visit(23, close=50)
            assert visit() == named
            # Only the lord's castle has a crown. Leave two black columns before its name.
            for j, bits in enumerate((4, 21, 21, 31, 31, 0, 31), 11):
                for i in range(5):
                    assert pixel(190+i, j) == (14 if bits & (16 >> i) else 0), ("crown", 190+i, j)
                assert pixel(195, j) == pixel(196, j) == 0
            label(196, 10, 43, 14, 103)
            # Positions and ink counts from the 5 by 7 preview, including mixed
            # Cyrillic and Latin names, a hyphen and the captured castle.
            for ink, bounds in (
                (15, [(1, 20, 49, 145), (202, 185, 49, 140), (224, 169, 37, 95),
                      (214, 119, 49, 114), (214, 130, 49, 128)]),
                (14, [(189, 10, 50, 125), (39, 130, 31, 87), (152, 172, 43, 108),
                      (115, 127, 31, 88), (166, 34, 49, 145)]),
                (11, [(169, 85, 43, 110), (137, 73, 43, 111), (163, 183, 37, 97),
                      (147, 157, 31, 84), (27, 79, 31, 80), (139, 53, 31, 80),
                      (75, 136, 31, 80), (103, 70, 31, 80)]),
            ):
                for x, y, width, count in bounds:
                    label(x, y, width, ink, count)
            for x, y, _ in towns + castles + dwellings:
                assert pixel(4*x, 3*y) == {7: 1, 2: 8, 18: 7, 8: 5}[tiles[x][y]]
            assert visit(57) == local
            # Repeated I and Space presses need one layout per view during this visit.
            placement = next(p["id"] for p in INDEX["points"]
                             if p["file"] == "KBMAP.PAS" and p["routine"] == "PlaceMapNames")
            previous = v.hits[placement]
            assert visit(57, 23, 23, 57, 57) == named
            assert v.hits[placement] - previous == 2
            assert visit(23) == chart
            # A dormant dwelling has a record but no marker, even on a chart.
            tiles[47][32] = 0
            v.set_game(g)
            assert visit(23) != named
            assert pixel(170, 86) == 10
            ready(v, v.invoke("ResetMapView"))
            assert visit() == plain

        yield Case("map.names-and-chart", map_names)

        def map_no_room(v):
            g = preset(v, rich=True)
            g.Runtime.PicturePage = 802
            # No label may hide a bridge, even if no row is free.
            for column in g.Campaign.Map[0]:
                column[:] = bytes([4]) * 66
            g.Campaign.Map[0][8][8] = 7
            g.Campaign.Map[0][8][35] = 8  # Unvisited dwelling, no room even for a question mark.
            v.set_game(g)
            v.scans.extend([57, 1])
            ready(v, v.invoke("MapVisit", 1, seconds=15))
            plain = v.ega.snapshot()
            v.scans.extend([23, 1])
            ready(v, v.invoke("MapVisit", 1, instructions=120_000_000, seconds=30))
            assert v.ega.snapshot() == plain

        yield Case("map.names-no-room", map_no_room)

        def blink(v):
            preset(v)
            polls = 0

            def pressed(vm, args):
                nonlocal polls
                polls += 1
                return int(polls > 26)

            v.responses["BIOSKeyPressed"] = pressed
            v.scans.append(1)
            ready(v, v.invoke("MapVisit", 1, instructions=120_000_000, seconds=30))
            assert polls == 27
            assert v.effects == [("delay", 2)] * 26
            assert [a[-1] for _, n, a in v.calls if n == "DrawLine"][-6:] == [12] * 3 + [4] * 3

        yield Case("map.cursor-blinks-until-key", blink)
