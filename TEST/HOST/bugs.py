"""Characterise existing defects and guard their fixes."""

import ctypes as C
from cases import Case, ready
from characterise import preset
from runtime import INDEX, Battle, linear


def cases(module):
    if module == "KBMAP":
        def atlas(v):
            g = preset(v)
            g.Runtime.PicturePage = 802
            v.set_game(g)
            v.scans.extend([1])
            ready(v, v.invoke("MapVisit", 1))
            assert any(n == "DrawDialog" and a == [104, 56, 392, 286] for _, n, a in v.calls)
            labels = [a for _, n, a in v.calls if n == "DrawText"]
            assert [a[1:3] for a in labels[:4]] == [[20, 276], [23, 276], [37, 276], [40, 276]], labels
            assert not any(n == "RestoreControls" for _, n, _ in v.calls)

        yield Case("map.field-window-and-coordinates", atlas)

    if module == "KBDWELL":
        for gold, stock, reason in ((0, 200, "Денег"), (200000, 0, "Запас"), (200000, 200, "Авторитет")):
            def hire(v, gold=gold, stock=stock, reason=reason):
                g = preset(v)
                g.Campaign.Gold = gold
                g.Campaign.Leadership = 50
                g.Campaign.Dwellings[0][0].Count = stock
                v.set_game(g)
                ready(v, v.invoke("DwellingVisit", keys=[27]))
                texts = [a[3] for _, n, a in v.calls if n == "DrawText"]
                count = 25 if reason == "Авторитет" else 0
                assert f"{count} (Макс. {reason})" in texts, texts

            yield Case(f"hire.limit-{gold}-{stock}", hire)

    if module == "KBSESS":
        for result in ("VictoryReport", "DefeatReport"):
            def centered_result(v, result=result):
                g = preset(v)
                g.Runtime.PicturePage = 803
                g.Runtime.BattleValue = 10000
                v.set_game(g)
                args = (0, 2) if result == "VictoryReport" else ()
                ready(v, v.invoke(result, *args))
                lines = [a for _, n, a in v.calls if n == "DrawText"]
                assert [a[2] for a in lines] == [256, 280, 296], lines
                assert all(x == 2 + (76 - len(s)) // 2 for _, x, _, s in lines), lines

            yield Case("centered." + result, centered_result)

    if module == "KBVISIT":
        for seed, prefix in ((6, "Ваше жалование"), (2, "Волшебство ")):
            def found(v, seed=seed, prefix=prefix):
                preset(v, True)
                v.cpu.mem_write(v.addresses[2][0], seed.to_bytes(4, "little"))
                ready(v, v.invoke("TreasureVisit", keys=[27]))
                lines = [a for _, n, a in v.calls if n == "DrawText"]
                assert any(a[3].startswith(prefix) for a in lines), lines
                for _, x, _, text in lines:
                    assert x == 2 + (76 - len(text)) // 2, lines
                if seed == 6:
                    assert lines[-1][3].endswith("($): 500"), lines
                    assert [a[2] for a in lines] == [280, 296], lines

            yield Case(f"treasure.centered-{seed}", found)

    if module == "KBHERO":
        def cargo(v):
            preset(v)
            ready(v, v.invoke("CargoReport", keys=[27]))
            texts = [a for _, n, a in v.calls if n == "DrawText"]
            assert any(a[1] == 18 and a[3] == "#" for a in texts), texts
            assert any(a[1] + len(a[3]) == 35 and "цена" in a[3] for a in texts)

        yield Case("cargo.numeric-headings", cargo)

        for keys in ([9, 49], [(77,), 13]):
            def dismiss(v, keys=keys):
                g = preset(v)
                for i in (2, 8):
                    g.Campaign.Army[i].Species = i
                    g.Campaign.Army[i].Count = 10
                g.Campaign.Flags.ArmyAvailable = True
                v.set_game(g)
                ready(v, v.invoke("DismissArmy", keys=keys))
                a = v.game().Campaign.Army
                assert a[2].Species == 2 and a[8].Species == 100

            yield Case(f"dismiss.reserve-{keys[1]}", dismiss)

    if module == "KBCAL":
        def weekly(v):
            g = preset(v)
            g.Runtime.PicturePage = 802
            v.set_game(g)
            ready(v, v.invoke("EndWeek"))
            calls = [n for _, n, _ in v.calls]
            assert calls.index("RefreshGold") < len(calls) - 1 - calls[::-1].index("DrawDialog")

        yield Case("week.frame-after-gold", weekly)

    if module == "KBMAGIC":
        for space in ("adjacent", "far", "none"):
            def town_arrival(v, space=space):
                g = v.fixture()
                c = g.Campaign
                c.VisitedTowns[0].Island = c.VisitedTowns[0].Slot = 1
                c.Scrolls[3] = 1
                for col in c.Map[0]:
                    col[:] = [63] * 66
                c.Map[0][8][8] = 7
                c.Map[0][9][9] = 10
                c.Map[0][30][30] = 0
                if space != "none":
                    c.Map[0][6][8] = 0
                if space == "adjacent":
                    c.Map[0][7][9] = 0
                v.set_game(g)
                v.scans.extend([5, 28])
                ready(v, v.invoke("AdventureMagic", instructions=30_000_000, seconds=18))
                after = v.game().Campaign
                expected = {"adjacent": (7, 9), "far": (6, 8), "none": (30, 30)}
                assert (after.Hero.X, after.Hero.Y) == expected[space]
                assert after.Scrolls[3] == int(space == "none")
                assert bytes(after.Map) == bytes(c.Map)
                assert any(n == "EnterIsland" for _, n, _ in v.calls) == (space != "none")

            yield Case(f"town.safe-arrival-{space}", town_arrival)

        for spaces in (1, 2):
            def last_land(v, spaces=spaces):
                g = v.fixture()
                c = g.Campaign
                c.VisitedTowns[0].Island, c.VisitedTowns[0].Slot = 2, 1
                c.Scrolls[3] = 1
                for col in c.Map[1]:
                    col[:] = [63] * 66
                c.Map[1][8][16] = 7
                c.Map[1][7][15] = 0
                if spaces == 2:
                    c.Map[1][6][16] = 0
                v.set_game(g)
                v.real.update(name["name"] for owner, name in v.functions.values() if owner == "KBWORLD")
                v.scans.extend([5, 28])
                ready(v, v.invoke("AdventureMagic", instructions=30_000_000, seconds=18))
                b = v.game().Campaign
                assert b.Island == 2 and (b.Hero.X, b.Hero.Y) == (7, 15) and b.Scrolls[3] == 0
                assert b.Map[1][7][15] == 0 and b.Map[1][8][16] == 7
                assert not any(n == "ArrivalEncounter" for _, n, _ in v.calls)
                if spaces == 2:
                    assert b.Map[1][6][16] == 12

            yield Case(f"town.last-land-{spaces}", last_land)

        def same_coordinates(v):
            g = v.fixture()
            c = g.Campaign
            c.VisitedTowns[0].Island, c.VisitedTowns[0].Slot = 2, 1
            c.Scrolls[3] = 1
            for col in c.Map[1]:
                col[:] = [63] * 66
            c.Map[1][8][16] = 7
            # The two tunnel exits can take the roamers. The only other
            # grass has the same coordinates as the hero on the first island.
            for tunnel, y in zip(c.Underground[1], (7, 8)):
                tunnel.X, tunnel.Y = 5, y
                c.Map[1][5][y], c.Map[1][6][y] = 11, 0
            c.Map[1][30][30] = 0
            v.set_game(g)
            v.real.update(name["name"] for owner, name in v.functions.values() if owner == "KBWORLD")
            v.scans.extend([5, 28])
            ready(v, v.invoke("AdventureMagic", instructions=30_000_000, seconds=18))
            b = v.game().Campaign
            assert b.Island == 2 and (b.Hero.X, b.Hero.Y) == (30, 30) and b.Scrolls[3] == 0
            assert b.Map[1][30][30] == 0 and (b.Map[1][6][7], b.Map[1][6][8]) == (12, 28)

        yield Case("town.same-coordinates-on-other-island", same_coordinates)

        def selection(v):
            preset(v, True)
            v.scans.append(1)
            ready(v, v.invoke("AdventureMagic"))
            marks = [a for _, n, a in v.calls if n == "Highlight"]
            assert marks == [[19, 2, 24]] * 2, marks

        yield Case("magic.traveller-only", selection)

    if module == "KBHELP":
        def credits(v):
            preset(v)
            v.scans.extend([57, 28, 75, 77, 1])
            ready(v, v.invoke("Credits"))
            lines = [a[3] for _, n, a in v.calls if n == "DrawText"]
            assert not v.scans and sum("Воронин" in line for line in lines) == 2
            assert lines.count("Игpа КВ2, веpс.1.00") == 2

        yield Case("credits.two-pages", credits)

        def enter(v):
            preset(v)
            v.scans.extend([28, 28, 1])
            ready(v, v.invoke("Credits"))
            assert list(v.scans) == [1]

        yield Case("credits.enter", enter)

    if module == "KBUI":
        def workshop_header(v):
            g = v.fixture()
            g.Runtime.PicturePage = 32768
            v.set_game(g)
            ready(v, v.invoke("HeaderPrompt", 27))
            for _, name, args in v.calls:
                if name == "DrawText":
                    assert args[1] + len(args[3]) <= 48, args
                elif name == "ClearRectangle":
                    assert args[2] <= 48 * 8, args

        yield Case("workshop.header-keeps-power", workshop_header)

        def gray(v):
            v.fixture()
            ready(v, v.invoke("DialogBegin", 9))
            ready(v, v.invoke("MenuItem", 2, False, v.string_arg("TEST")))
            assert v.calls[-1][1:] == ("DrawDisabledText", [2, 280, "TEST"]), v.calls[-1]

            before = len(v.calls)
            ready(v, v.invoke("MenuItem", 8, False, v.string_arg("HIDDEN")))
            assert len(v.calls) == before

        yield Case("menu.disabled-gray", gray)

        def original_question(v):
            v.fixture()
            v.scans.append(28)
            ready(v, v.invoke("ShowNotice", 13))
            text = "Вы хотите уйти в ДОС !? (Y-да/N-нет)"
            draws = [a for _, n, a in v.calls if n == "DrawText"]
            assert draws == [[0, 2 + (76 - len(text)) // 2, 288, text]], draws
            assert v.game().Runtime.LastScan == 21

        yield Case("menu.original-yes-no", original_question)

    if module == "KBTOWN":
        def centered_scroll(v):
            preset(v, True)
            ready(v, v.invoke("TownVisit", keys=[52, 27]))
            texts = [a for _, n, a in v.calls if n == "DrawText"]
            assert any("коpабль (" in a[3] for a in texts)
            assert any("волшебств: " in s and x == 2 + (76 - len(s)) // 2 for _, x, _, s in texts), texts

        yield Case("town.centered-scroll", centered_scroll)

        def clear_amount(v):
            preset(v, True)
            ready(v, v.invoke("TownVisit", keys=[55, 9, 49, 27, 27]))
            blanks = [a for _, n, a in v.calls if n == "DrawText" and a[1] == 45 and not a[3].strip()]
            assert blanks and len(blanks[-1][3]) >= 52 + 6 - 43, blanks

        yield Case("market.clear-six-digits", clear_amount)

        def modes(v):
            preset(v, True)
            ready(v, v.invoke("TownVisit", keys=[55, (80,), (77,), (77,), (75,), (75,), 27, 27]))
            modes = [a[0] for _, n, a in v.calls if n == "DrawText" and a[1] == 20 and a[3].startswith("Купить (")]
            assert modes == [1, 0, 1], modes

        yield Case("market.horizontal", modes)

    if module == "KBWORKER":
        def worker_counts(v):
            g = preset(v)
            g.Runtime.PicturePage = 802
            c = g.Campaign
            c.Carpenters, c.Woodcutters, c.Diggers, c.Stonecutters = 99, 100, 1234, 65535
            v.set_game(g)
            ready(v, v.invoke("WorkersMenu", 1, keys=[(72,), (80,), 27]))
            counts = [a for _, n, a in v.calls if n == "DrawText" and a[1] == 16]
            assert counts == [
                [0, 16, 272, "99"], [0, 16, 280, "100"],
                [0, 16, 288, "1234"], [0, 16, 296, "65535"],
            ], counts
            assert [a for _, n, a in v.calls if n == "Highlight"] == [
                [0, row, 19] for row in (2, 2, 5, 5, 2, 2)
            ]
            assert bytes(v.game().Campaign) == bytes(c)

        yield Case("workers.full-counts-and-highlight", worker_counts)

    if module == "KBWIZARD":
        def pages(v):
            g = preset(v, True)
            g.Campaign.Flags.InstructionsShown = False
            for i in range(8):
                g.Campaign.Flags.SpellAvailable[i] = i in (1, 5, 7)
                g.Campaign.Flags.SpellUsed[i] = False
            v.set_game(g)
            v.responses["CountRitualSpells"] = 3
            v.scans.extend([57, 28, 77, 75, 1])
            ready(v, v.invoke("WizardVisit", keys=[52]))
            used = [i for i in range(8) if v.game().Campaign.Flags.SpellUsed[i]]
            assert used == [1, 5], used
            hints = [a[3] for _, n, a in v.calls if n == "DrawText" and a[2] == 320 and ("Влево" in a[3] or "Вправо" in a[3])]
            assert hints == ["Вправо - вперед"] + ["Влево - назад     Вправо - вперед"] * 3, hints
            assert not v.scans

        yield Case("book.page-turns", pages)

        def limits(v):
            g = preset(v, True)
            g.Campaign.Flags.InstructionsShown = True
            for i in range(8):
                g.Campaign.Flags.SpellAvailable[i] = i == 7
            v.set_game(g)
            v.responses["CountRitualSpells"] = 1
            v.scans.extend([72, 75, 80, 77, 28, 1])
            ready(v, v.invoke("WizardVisit", keys=[52]))
            assert list(v.scans) == [1]
            assert sum(n == "DrawDialog" for _, n, _ in v.calls) == 6

        yield Case("book.first-and-last", limits)

    if module == "KBEVENTS":
        def coordinates(v):
            g = preset(v, True)
            g.Runtime.PicturePage = 802
            g.Runtime.WorldMapRedraw = 1
            g.Runtime.InstructionCounter = 6
            v.set_game(g)
            ready(v, v.invoke("TalkingStoneVisit"))
            lines = [a for _, n, a in v.calls if n == "DrawText"]
            assert any(n == "DrawIslandName" and (a[1] & 255) == 255 for _, n, a in v.calls), v.calls
            assert all(x == 2 + (76 - len(s)) // 2 for _, x, _, s in lines), lines

        yield Case("stone.centered-coordinates", coordinates)

        def mage_window(v):
            g = preset(v)
            g.Runtime.PicturePage = 802
            v.set_game(g)
            v.cpu.mem_write(v.addresses[2][0], bytes(4))
            ready(v, v.invoke("BlackMage"))
            bounds = next(a for _, n, a in v.calls if n == "DrawDialog")
            assert bounds == [8, 240, 632, 345], bounds
            rows = [a[2] for _, n, a in v.calls if n == "DrawText"]
            assert rows == [256, 288], rows

        yield Case("mage.standard-window", mage_window)

        for name, spells, expected_prompts in (
            ("no-spells", (), [11, 0]),
            ("spirit-only", (7,), [30, 0]),
            ("workshop-only", (0,), [0]),
            ("workshop-and-spirit", (0, 7), [0]),
        ):

            def workshop(v, spells=spells, expected_prompts=expected_prompts):
                g = preset(v, True)
                c = g.Campaign
                c.RitualStoneIsland = c.Island = 1
                c.RitualStonePosition.X = g.World.GenerationX = c.Hero.X = 30
                c.RitualStonePosition.Y = g.World.GenerationY = 30
                c.Hero.Y = 31
                c.RitualPower = 100
                for i in range(8):
                    c.Flags.SpellAvailable[i] = i in spells
                v.set_game(g)
                v.responses["CountRitualSpells"] = len(spells)
                v.scans.extend([28, 28, 1] if 0 in spells else [1])

                ready(v, v.invoke("TalkingStoneVisit"))

                prompts = [args[0] for _, n, args in v.calls if n == "HeaderPrompt"]
                assert prompts == expected_prompts, prompts
                after = v.game().Campaign
                if 0 in spells:
                    assert after.Army[0].Species == 25
                    assert after.RitualPower < c.RitualPower
                else:
                    assert bytes(after.Army) == bytes(c.Army)
                    assert after.RitualPower == c.RitualPower

            yield Case(f"B019.workshop-{name}", workshop)

        for effect in range(1, 7):

            def transfer_before_bodies(v, effect=effect):
                g = preset(v, True)
                c = g.Campaign
                c.RitualStoneIsland = c.Island = 1
                c.RitualStonePosition.X = g.World.GenerationX = c.Hero.X = 30
                c.RitualStonePosition.Y = g.World.GenerationY = 30
                c.Hero.Y = 31
                c.RitualPower = 40
                for relic in c.Relics:
                    relic.Owned = False
                for stack in c.Army:
                    stack.Species = 100
                c.Army[0].Species, c.Army[0].Count = 5, 20
                g.Veterans.Player = 1
                v.set_game(g)
                v.responses["CountRitualSpells"] = 8
                # Esc dismisses the warning. A second Esc leaves the workshop.
                v.scans.extend([80] * effect + [28, 28, 1, 1])

                ready(v, v.invoke("TalkingStoneVisit"))

                after = v.game()
                assert bytes(after.Campaign.Army) == bytes(c.Army), (
                    after.Campaign.Army[0].Species, after.Campaign.RitualPower
                )
                assert after.Veterans.Player == 1
                assert after.Campaign.Flags.ArmyAvailable
                assert after.Campaign.RitualPower == 40
                calls = [(name, args) for _, name, args in v.calls]
                warning = calls.index(("HeaderPrompt", [27]))
                assert calls[warning + 1][0] == "ReadScanCode"
                assert not v.scans, v.scans

            yield Case(f"workshop.transfer-before-bodies-{effect}", transfer_before_bodies)

        def unaffordable_second_ritual(v):
            g = preset(v, True)
            c = g.Campaign
            c.RitualStoneIsland = c.Island = 1
            c.RitualStonePosition.X = g.World.GenerationX = c.Hero.X = 30
            c.RitualStonePosition.Y = g.World.GenerationY = 30
            c.Hero.Y = 31
            c.RitualPower = 16
            for relic in c.Relics:
                relic.Owned = False
            for i in range(8):
                c.Flags.SpellAvailable[i] = i == 0
            for stack in c.Army:
                stack.Species = 100
            for stack, species, count in zip(c.Army, (0, 18, 23), (10, 10, 2)):
                stack.Species, stack.Count = species, count
            v.set_game(g)
            v.responses["CountRitualSpells"] = 1
            v.scans.extend([28, 28, 28, 28, 1])

            ready(v, v.invoke("TalkingStoneVisit"))

            after = v.game().Campaign
            army = [(stack.Species, stack.Count) for stack in after.Army[:3]]
            assert army == [(25, 10), (18, 10), (23, 2)], army
            assert after.RitualPower == 1, after.RitualPower

        yield Case("workshop.unaffordable-second-ritual", unaffordable_second_ritual)
    elif module == "KBBATTLE":

        def partial_initialization(v):
            preset(v, True)
            entry = next(
                p["id"]
                for p in INDEX["points"]
                if p["file"] == "KBBATTLE.PAS"
                and p["routine"] == "Battle"
                and p["kind"] == "routine"
            )

            def dirty_stack(vm):
                ss = vm.r("ss") * 16
                parent_bp = vm.word(ss + vm.r("bp"))
                vm.cpu.mem_write(
                    ss + parent_bp - C.sizeof(Battle), b"\xa5" * C.sizeof(Battle)
                )

            v.entry_probes[entry] = dirty_stack
            observed = []

            def inspect(vm, args):
                combat = Battle.from_buffer_copy(
                    vm.read(linear(args[0]), C.sizeof(Battle))
                )
                observed.append(combat.Enemy[5].Species)
                g = vm.game()
                g.Runtime.LastScan = 68
                vm.set_game(g)
                return 0

            enemies = v.alloc(bytes([100]) * 5)
            counts = v.alloc(bytes(10))
            ready(
                v,
                v.invoke(
                    "Battle", enemies, counts, 0, responses={"AwaitCellKey": inspect}
                ),
            )
            assert observed and observed[0] == 165, observed

        yield Case(
            "B008.enemy-reserve-records-retain-stack-bytes", partial_initialization
        )
    elif module == "KBHERO":

        def surrounded(v):
            g = v.fixture()
            c = g.Campaign
            c.HiddenSpellIsland = 1
            c.HiddenSpellPosition.X = 30
            c.HiddenSpellPosition.Y = 30
            for x in range(29, 32):
                for y in range(29, 32):
                    c.Map[0][x][y] = 1
            c.Map[0][30][30] = 0
            v.set_game(g)
            ready(v, v.invoke("SearchRitualSpell"))
            after = v.game().Campaign
            assert after.Map[0][after.Hero.X][after.Hero.Y] == 0
            assert max(abs(after.Hero.X - 30), abs(after.Hero.Y - 30)) == 2
            c.Map[0][30][30] = 23
            assert bytes(after.Map) == bytes(c.Map)

        yield Case("B011.surrounded-ritual-finds-land", surrounded)

        for tile in (0, 9, 10, 14, 23, 48):
            def ritual(v, tile=tile):
                g = v.fixture()
                c = g.Campaign
                c.HiddenSpellIsland = 1
                c.HiddenSpellPosition.X = c.HiddenSpellPosition.Y = 30
                c.Map[0][30][30] = tile
                v.set_game(g)
                ready(v, v.invoke("SearchRitualSpell"))
                after = v.game().Campaign
                if tile == 0:
                    assert (after.Hero.X, after.Hero.Y) == (29, 29)
                    assert after.Map[0][30][30] == 23
                else:
                    assert bytes(after) == bytes(c)
            yield Case(f"ritual.keeps-existing-object-{tile}", ritual)

        def ritual_near_future_site(v):
            # The first grass in the outer ring must work with either hidden site.
            for site in ((29, 28), (41, 41)):
                g = v.fixture()
                c = g.Campaign
                c.MagicPower, c.Island, c.HiddenSpellIsland = 10, 5, 5
                c.HiddenSpellPosition.X = c.HiddenSpellPosition.Y = 30
                d = c.Dwellings[4][0]
                d.Species, d.X, d.Y = 23, *site
                for x in range(29, 32):
                    for y in range(29, 32):
                        if (x, y) != (30, 30):
                            c.Map[4][x][y] = 80
                v.set_game(g)
                ready(v, v.invoke("SearchRitualSpell"))
                b = v.game().Campaign
                assert (b.Hero.X, b.Hero.Y) == (29, 28)
                assert b.Map[4][30][30] == 23

        yield Case("ritual.landing-near-future-site", ritual_near_future_site)

        for tile in (14, 48):
            def no_berth(v, tile=tile):
                g = v.fixture()
                c = g.Campaign
                c.HiddenSpellIsland = c.ShipIsland = 1
                c.HiddenSpellPosition.X = c.HiddenSpellPosition.Y = 30
                g.Runtime.HeroOnShip = c.Flags.ShipOwned = True
                for col in c.Map[0]:
                    col[:] = [64] * 66
                c.Map[0][30][30] = tile
                v.set_game(g)
                ready(v, v.invoke("SearchRitualSpell", instructions=20_000_000, seconds=15))
                assert bytes(v.game().Campaign) == bytes(c)
                assert v.game().Runtime.HeroOnShip

            yield Case(f"ritual.no-berth-{tile}", no_berth)

        def no_landing(v):
            g = v.fixture()
            c = g.Campaign
            c.HiddenSpellIsland = 1
            c.HiddenSpellPosition.X = c.HiddenSpellPosition.Y = 30
            for col in c.Map[0]:
                col[:] = [64] * 66
            c.Map[0][30][30] = 0
            v.set_game(g)
            ready(v, v.invoke("SearchRitualSpell", instructions=30_000_000, seconds=18))
            assert bytes(v.game().Campaign) == bytes(c)

        yield Case("ritual.full-island-keeps-position-and-spell", no_landing)
    elif module == "KBWIZARD":

        def wizard_payment(v):
            g = v.fixture()
            g.Campaign.MagicPower = 255
            g.Campaign.WizardRelations[0] = 5
            v.set_game(g)
            ready(v, v.invoke("WizardVisit", responses={"MenuSelect": 50}))
            assert not any(n == "PaymentFailed" for _, n, _ in v.calls)
            assert v.game().Campaign.MagicPower == 255

        yield Case("wizard.check-payment-independently-of-menu", wizard_payment)

        def maximum_power(v):
            g = v.fixture()
            g.Campaign.MagicPower = 255
            g.Campaign.WizardRelations[0] = 5
            v.set_game(g)
            ready(v, v.invoke("WizardVisit", keys=[50, 27]))
            assert v.game().Campaign.MagicPower == 255
            assert not any(
                name == "PaymentFailed" for _, name, args in v.calls
            )

        yield Case("B013.maximum-power-prevents-purchase", maximum_power)
