"""Characterise existing defects and guard their fixes."""

import ctypes as C
from cases import Case, ready
from characterise import preset
from runtime import INDEX, Battle, linear


def cases(module):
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
            assert v.calls[-1][1:] == ("DrawDisabledText", [2, 265, "TEST"]), v.calls[-1]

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
            assert draws == [[0, 2 + (71 - len(text)) // 2, 273, text]], draws
            assert v.game().Runtime.LastScan == 21

        yield Case("menu.original-yes-no", original_question)

    if module == "KBTOWN":
        def clear_amount(v):
            preset(v, True)
            ready(v, v.invoke("TownVisit", keys=[55, 9, 49, 27, 27]))
            blanks = [a for _, n, a in v.calls if n == "DrawText" and a[1] == 45 and not a[3].strip()]
            assert blanks and len(blanks[-1][3]) >= 52 + 6 - 43, blanks

        yield Case("market.clear-six-digits", clear_amount)

        def modes(v):
            preset(v, True)
            ready(v, v.invoke("TownVisit", keys=[55, (80,), (77,), (77,), (75,), (75,), 27, 27]))
            modes = [a[0] for _, n, a in v.calls if n == "DrawText" and a[1] == 20 and a[3].startswith("Купить(")]
            assert modes == [1, 0, 1], modes

        yield Case("market.horizontal", modes)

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
            hints = [a[3] for _, n, a in v.calls if n == "DrawText" and a[2] == 305 and ("Влево" in a[3] or "Вправо" in a[3])]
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
            assert after.Map[0][after.Hero.X][after.Hero.Y] == 1
            assert (after.Hero.X, after.Hero.Y) == (31, 31)

        yield Case("B011.surrounded-ritual-lands-in-blocked-cell", surrounded)
    elif module == "KBWIZARD":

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
