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

        for tile, visit in ((0, "EncounterLanding"), (9, "PaperScrollVisit"), (10, "TreasureVisit")):

            def intercept(v, tile=tile, visit=visit):
                g = v.fixture()
                g.Runtime.LastScan = 72
                g.World.GenerationY = 29
                g.Campaign.Map[0][30][29] = tile
                v.set_game(g)

                def land(vm, args):
                    state = vm.game()
                    state.Campaign.Hero.Y = 29
                    state.Campaign.Map[0][30][29] = 0
                    vm.set_game(state)
                    return 0

                def pursue(vm, args):
                    state = vm.game()
                    assert state.Campaign.Hero.Y == 29, "army moved before hero"
                    assert state.Campaign.Map[0][30][29] == 0
                    state.Campaign.Map[0][30][29] = 5
                    vm.set_game(state)
                    return 0

                v.responses[visit] = land
                v.responses["AdvanceNearbyRoamers"] = pursue
                ready(v, v.invoke("ResolveMovement"))
                assert [n for _, n, _ in v.calls if n in (visit, "WanderingArmyVisit")] == [
                    visit, "WanderingArmyVisit"
                ]
                assert v.game().Campaign.Hero.Y == 29

            yield Case(f"movement.hero-before-army-{tile}", intercept)

        for tile, visit in ((0, "EncounterLanding"), (9, "PaperScrollVisit"), (10, "TreasureVisit")):

            def mage_moves(v, tile=tile, visit=visit):
                g = v.fixture()
                g.Runtime.LastScan = 72
                g.World.GenerationY = 29
                g.Campaign.Map[0][30][29] = 28
                g.Runtime.WorldMapPending = 1
                v.set_game(g)

                def leave(vm, args):
                    state = vm.game()
                    state.Campaign.Map[0][30][29] = tile
                    vm.set_game(state)
                    return 0

                v.responses["MoveRoamer"] = leave
                ready(v, v.invoke("ResolveMovement"))
                calls = [n for _, n, _ in v.calls]
                assert calls.count(visit) == 1, ("missed step after mage left", calls)
                assert calls.index("MoveRoamer") < calls.index(visit)
                assert "BlackMage" not in calls

            yield Case(f"movement.mage-vacates-{tile}", mage_moves)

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
            assert not any(n == "AdvanceNearbyRoamers" for _, n, _ in v.calls)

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
            values=[0],
            scans=[63, 1],
            printer=True,
        )

        def map_rows(v):
            g = preset(v)
            g.Runtime.PicturePage = 802
            colors = [10, 15, 8, 15, 7, 13, 0, 13, 13, 13, 13, 13, 12, 0, 15, 0,
                      0, 0, 7, 0, 0, 0, 13, 1, 0, 0, 0, 0, 12, 0, 0, 0]
            colors += [14] * 16 + [9] * 16 + [2] * 16 + [6] * 16 + [0] * 160
            for x in range(66):
                for y in range(66):
                    g.Campaign.Map[4][x][y] = (x + y * 66) % 256
                    g.Campaign.Flags.Discovery[4][x][y] = (x + y) % 3 != 1
            v.set_game(g)
            v.scans.append(1)
            ready(v, v.invoke("MapVisit", 5))
            assert not v.effects
            assert len(v.ega.port_log) == 66 * 4
            for y in range(66):
                for x in range(66):
                    color = colors[(x + y * 66) % 256] if (x + y) % 3 != 1 else 0
                    for dy in range(3):
                        for dx in range(4):
                            assert v.ega.pixel(120 + x*4 + dx, 72 + y*3 + dy, 802) == color

        yield Case("map.rows-colors-and-hidden-cells", map_rows)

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
