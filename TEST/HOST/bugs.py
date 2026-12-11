"""Characterise existing defects and guard their fixes."""

import ctypes as C
from cases import Case, ready
from characterise import preset
from runtime import INDEX, Battle, linear


def cases(module):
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
