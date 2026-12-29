"""Transaction protocols with explicit successful and cancelled economy doubles."""

import struct
from cases import Case, ready
from characterise import preset, tree, projection
from runtime import linear


def buying(v, args, byte_stock=False):
    capacity, price, destination, stock = args
    seen = sum(
        name == ("BuyByteQuantity" if byte_stock else "BuyQuantity")
        for _, name, _ in v.calls
    )
    g = v.game()
    g.Runtime.LastScan = 13 if seen == 1 and capacity > 0 else 27
    if g.Runtime.LastScan == 13:
        g.Campaign.Gold -= price
    v.set_game(g)
    if g.Runtime.LastScan == 13:
        count = v.word(linear(destination))
        v.cpu.mem_write(linear(destination), struct.pack("<H", count + 1))
        size = 1 if byte_stock else 2
        available = int.from_bytes(v.read(linear(stock), size), "little")
        v.cpu.mem_write(linear(stock), (available - 1).to_bytes(size, "little"))
    return 0


def cases(module):
    if module == "KBMAGIC":
        for label, count, expected, spent in (
            ("new-stack", None, 15, True),
            ("fits", 20, 35, True),
            ("partial", 65521, 65535, True),
            ("full-match", 65535, 65535, False),
            ("full-army", None, None, False),
        ):

            def summon(v, count=count, expected=expected, spent=spent):
                g = preset(v)
                g.Campaign.MagicPower = 1
                g.Campaign.Flags.ArmyAvailable = count is not None or expected is None
                g.Campaign.Scrolls[4] = 1
                if count is not None:
                    g.Campaign.Army[0].Species = 0
                    g.Campaign.Army[0].Count = count
                if expected is None:
                    for i, army in enumerate(g.Campaign.Army, start=1):
                        army.Species = i
                        army.Count = 1
                v.set_game(g)

                v.scans.extend((6, 28))
                ready(v, v.invoke("AdventureMagic"))

                after = v.game()
                army = [(unit.Species, unit.Count) for unit in g.Campaign.Army]
                if expected is not None:
                    army[0] = (0, expected)
                actual = [(unit.Species, unit.Count) for unit in after.Campaign.Army]
                assert actual == army, actual
                assert after.Campaign.Scrolls[4] == 1 - spent, after.Campaign.Scrolls[4]
                assert after.Runtime.MagicCastSucceeded == spent
                assert after.Campaign.Flags.ArmyAvailable

            yield Case(f"summon-army.{label}", summon)

    if module == "KBWIZARD":
        for key, field, price in ((49, "Carpenters", 500), (50, "Woodcutters", 1000),
                                  (51, "Diggers", 500), (52, "Stonecutters", 2000)):
            for count, power, enough in ((0, 0, True), (65534, 0, True),
                                        (65534, 1, True), (65534, 255, True),
                                        (65280, 255, True), (65535, 255, True),
                                        (65535, 0, False), (65534, 255, False)):

                def hire_limit(v, key=key, field=field, price=price,
                               count=count, power=power, enough=enough):
                    g = preset(v)
                    g.Campaign.MagicPower = power
                    g.Campaign.Gold = 10000 if enough else price - 1
                    setattr(g.Campaign, field, count)
                    v.set_game(g)
                    before = {name: getattr(g.Campaign, name) for name in
                              ("Carpenters", "Woodcutters", "Diggers", "Stonecutters")}
                    payments = []

                    def pay(vm, args):
                        assert list(args) == [price]
                        payments.append(price)
                        state = vm.game()
                        if state.Campaign.Gold < price:
                            return 1
                        state.Campaign.Gold -= price
                        vm.set_game(state)
                        return 0

                    v.responses["PaymentFailed"] = pay
                    ready(v, v.invoke("WizardVisit", keys=[49, key]))
                    paid = count < 65535 and enough
                    expected = dict(before)
                    expected[field] = min(65535, count + max(1, power)) if paid else count
                    assert {name: getattr(v.game().Campaign, name) for name in before} == expected
                    assert v.game().Campaign.Gold == g.Campaign.Gold - (price if paid else 0)
                    assert payments == ([price] if count < 65535 else [])

                yield Case(f"worker-hire.{field}.count-{count}.power-{power}.enough-{enough}", hire_limit)
    if module == "KBTOWN":
        for scan, field, stock_index, price in ((2, "Carpenters", 0, 500),
                                               (3, "Woodcutters", 1, 500),
                                               (4, "Diggers", 3, 800),
                                               (5, "Stonecutters", 2, 800)):
            for count, expected_capacity in ((65535, None), (65534, 1), (65530, 3)):

                def town_limit(v, scan=scan, field=field, stock_index=stock_index,
                               price=price, count=count, expected_capacity=expected_capacity):
                    g = preset(v)
                    g.Campaign.Gold = 10000
                    setattr(g.Campaign, field, count)
                    g.Campaign.Towns[0][0].Workers[stock_index] = 3
                    v.set_game(g)
                    purchases = []

                    def buy(vm, args):
                        capacity, cost, destination, stock = args
                        assert (capacity, cost) == (expected_capacity, price)
                        assert vm.word(linear(destination)) == count
                        assert vm.read(linear(stock), 1) == b"\x03"
                        purchases.append(capacity)
                        # Existing quantity buyer accepts one worker within the supplied capacity.
                        vm.cpu.mem_write(linear(destination), struct.pack("<H", count + 1))
                        vm.cpu.mem_write(linear(stock), b"\x02")
                        state = vm.game()
                        state.Campaign.Gold -= price
                        vm.set_game(state)
                        return 0

                    v.responses["BuyByteQuantity"] = buy
                    v.scans.extend([scan, 1])
                    ready(v, v.invoke("TownVisit", keys=[54, 27]))
                    paid = expected_capacity is not None
                    assert purchases == ([expected_capacity] if paid else [])
                    assert getattr(v.game().Campaign, field) == count + int(paid)
                    assert v.game().Campaign.Towns[0][0].Workers[stock_index] == 3 - int(paid)
                    assert v.game().Campaign.Gold == 10000 - (price if paid else 0)

                yield Case(f"town-worker-limit.{field}.count-{count}", town_limit)

        # Town stock stores stonecutters before diggers, unlike the menu.
        fields = ("Carpenters", "Woodcutters", "Stonecutters", "Diggers")
        stock = (2, 3, 1, 2)
        held = (4, 6, 3, 0)
        none = (0, 0, 0, 0)
        for label, supply, owned, gold, scans, quantity, offers, spent, hired in (
            ("exact-repeat", stock, held, 4900, [6, 6, 1], [], [4900, None], 4900, stock),
            ("after-one", stock, held, 5400, [2, 6, 1], [49, 13], [4900, 4400, None], 4900, stock),
            ("after-escape", stock, held, 5400, [2, 6, 1], [27], [4900, 4900, None], 4900, stock),
            ("after-excess", stock, held, 5400, [3, 6, 1], [57, 13], [4900, 4900, None], 4900, stock),
            ("quantity-short", stock, held, 0, [4, 1, 1], [49, 13], [4900, 4900], 0, none),
            ("short", stock, held, 4899, [6, 1, 1], [], [4900, 4900], 0, none),
            ("cancel", stock, held, 5000, [1], [], [4900], 0, none),
            ("empty", none, held, 5000, [6, 1], [], [None], 0, none),
            ("full", stock, (65535,) * 4, 5000, [6, 1], [], [None], 0, none),
            ("limited-enter", (3, 5, 7, 9), (65534, 65535, 65531, 65533), 6000,
             [72, 28, 6, 1], [], [5300, None], 5300, (1, 0, 4, 2)),
            ("large", (255,) * 4, held, 700000, [6, 1], [], [663000, None], 663000, (255,) * 4),
        ):
            def town_all(v, supply=supply, owned=owned, gold=gold, scans=scans,
                         quantity=quantity, offers=offers, spent=spent, hired=hired, fields=fields):
                g = preset(v)
                c = g.Campaign
                c.Island = 3
                town = c.Towns[2][1]
                g.World.GenerationX, g.World.GenerationY = town.X, town.Y
                town.Workers[:] = supply
                c.Gold = gold
                for field, count in zip(fields, owned):
                    setattr(c, field, count)
                v.set_game(g)

                def read_scan(vm, args):
                    assert vm.scans, "Unexpected key request in the worker market"
                    return vm.scans.popleft()

                # Use the real quantity input and payment for both purchase paths.
                economy = {a: e for a, e in v.functions.items() if e[0] == "KBECON"}
                v.input_fallback = None
                v.responses["ReadScanCode"] = read_scan
                v.scans.extend(scans)
                try:
                    for address in economy:
                        del v.functions[address]
                    ready(v, v.invoke("TownVisit", keys=[54, *quantity, 27]))
                finally:
                    v.functions.update(economy)
                assert not v.keys and not v.scans
                rows = []
                market = False
                selected = False
                prompt = None
                for _, name, args in v.calls:
                    if name == "HeaderPrompt":
                        prompt = args[0]
                    elif name == "DrawDialog":
                        market = False
                    elif name == "DrawText" and args[-1] == "РАБОТНИКИ":
                        market = True
                        rows.append(None)
                    elif market and name == "Highlight":
                        selected = not selected
                    elif name == "ReadScanCode":
                        assert market and selected, "Key requested outside the worker selection"
                        assert prompt == 2, ("Worker selection prompt", prompt)
                    elif name == "DrawText" and args[-1].endswith("колько?"):
                        assert prompt == 7, ("Quantity prompt", prompt)
                    elif market and name in ("DrawText", "DrawDisabledText") and args[-2] == 300:
                        assert name == "DrawText" and args[:3] == [0, 2, 300] and rows[-1] is None
                        rows[-1] = args[-1]
                assert rows == [f"5) Купить всех (${cost})" if cost else None for cost in offers], rows
                assert [a for _, n, a in v.calls if n == "ShowNotice"] == (
                    [[1]] if offers[0] and gold < offers[0] else [])
                assert sum(n == "DrawText" and a[-1].endswith("колько?") for _, n, a in v.calls) == bool(quantity)
                after = v.game().Campaign
                assert after.Gold == gold - spent
                assert [getattr(after, f) for f in fields] == [n + q for n, q in zip(owned, hired)]
                town.Workers[:] = [n - q for n, q in zip(supply, hired)]
                assert bytes(after.Towns) == bytes(c.Towns)

            yield Case(f"town-workers-all.{label}", town_all)
    if module == "KBECON":
        for wanted in (1, 2):

            def quantity_limit(v, wanted=wanted):
                g = v.fixture()
                g.Campaign.Gold = 10000
                v.set_game(g)
                destination = v.alloc(struct.pack("<H", 65534))
                stock = v.alloc(b"\x03")
                ready(v, v.invoke("BuyByteQuantity", 1, 500, destination, stock,
                                  keys=[48 + wanted, 13]))
                assert v.word(linear(destination)) == (65535 if wanted == 1 else 65534)
                assert v.read(linear(stock), 1) == (b"\x02" if wanted == 1 else b"\x03")
                assert v.game().Campaign.Gold == (9500 if wanted == 1 else 10000)

            yield Case(f"worker-capacity.quantity-{wanted}", quantity_limit)
    if module == "KBWIZARD":
        for bonus, gold, used in ((0, 100000, 0), (1, 100000, 0), (0, 99999, 0), (0, 100000, 1)):

            def damage_purchase(v, bonus=bonus, gold=gold, used=used):
                g = preset(v)
                g.Veterans.Player = bonus
                g.Campaign.Army[0].Species = 5
                g.Campaign.Army[0].Count = 10
                g.Campaign.Gold = gold
                g.Campaign.WizardRelations[0] = 5
                g.Campaign.WizardVisited[0] = 3
                g.Veterans.Wizards = used
                v.set_game(g)
                payments = []

                def pay(vm, args):
                    assert list(args) == [100000]
                    payments.append(100000)
                    state = vm.game()
                    if state.Campaign.Gold < 100000:
                        return 1
                    state.Campaign.Gold -= 100000
                    vm.set_game(state)
                    return 0

                v.responses["PaymentFailed"] = pay
                seed = next(s for s in range(20000)
                            if (((s * 134775813 + 1) & 0xFFFFFFFF) * 10 >> 32) == 5)
                v.cpu.mem_write(v.addresses[2][0], struct.pack("<I", seed))
                ready(v, v.invoke("WizardVisit", keys=[54]))
                eligible = not used and not bonus
                paid = eligible and gold >= 100000
                after = v.game().Campaign
                assert after.Gold == gold - (100000 if paid else 0)
                assert v.game().Veterans.Player == bonus + int(paid)
                assert after.WizardVisited[0] == 3 and v.game().Veterans.Wizards == (used | int(paid))
                assert payments == ([100000] if eligible else [])

            yield Case(f"training.mask-{bonus}.gold-{gold}.used-{used}", damage_purchase)
    if module == "KBWIZARD":
        for affinity, expected in ((0, 1), (1, 2), (9, 10), (10, 10)):

            def leave_wizard(v, affinity=affinity, expected=expected):
                g = preset(v)
                g.Campaign.WizardRelations[0] = affinity
                v.set_game(g)
                ready(v, v.invoke("WizardVisit", keys=[27]))
                assert v.game().Campaign.WizardRelations[0] == expected

            yield Case(f"wizard-relations.leave-at-{affinity}", leave_wizard)

        for charges, gold, affinity in ((0, 10000, 4), (1, 10000, 4),
                                        (254, 10000, 4), (254, 9999, 4),
                                        (255, 20000, 4), (255, 0, 4),
                                        (254, 20000, 3), (255, 20000, 3)):

            def tornado_purchase(v, charges=charges, gold=gold, affinity=affinity):
                g = preset(v)
                g.Campaign.TornadoCharges = charges
                g.Campaign.Gold = gold
                g.Campaign.WizardRelations[0] = affinity
                v.set_game(g)
                payments = []

                def pay(vm, args):
                    assert list(args) == [10000]
                    payments.append(10000)
                    state = vm.game()
                    if state.Campaign.Gold < 10000:
                        return 1
                    state.Campaign.Gold -= 10000
                    vm.set_game(state)
                    return 0

                v.responses["PaymentFailed"] = pay
                ready(v, v.invoke("WizardVisit", keys=[53]))
                allowed = charges < 255 and affinity > 3
                paid = allowed and gold >= 10000
                after = v.game().Campaign
                assert after.Gold == gold - (10000 if paid else 0)
                assert after.TornadoCharges == charges + int(paid)
                assert after.WizardRelations[0] == affinity + 1
                assert payments == ([10000] if allowed else [])
                assert any(n == "DrawDisabledText" and a[2] ==
                           "*) Запас смерчей достиг максимума"
                           for _, n, a in v.calls) == (charges == 255 and affinity > 3)
                assert any(n == "DrawText" and a[3] == "5) Дать СМЕРЧ. ($10000)"
                           for _, n, a in v.calls) == allowed

            yield Case(f"tornado-purchase.charges-{charges}.gold-{gold}.affinity-{affinity}", tornado_purchase)
    if module == "KBWIZARD":
        for power, gold in ((0, 5000), (1, 5000), (254, 5000),
                            (254, 4999), (255, 5000), (255, 0)):

            def power_purchase(v, power=power, gold=gold):
                g = preset(v)
                g.Campaign.MagicPower = power
                g.Campaign.Gold = gold
                g.Campaign.WizardRelations[0] = 1
                v.set_game(g)
                charges = []

                def pay(vm, args):
                    assert list(args) == [5000]
                    charges.append(5000)
                    state = vm.game()
                    if state.Campaign.Gold < 5000:
                        return 1
                    state.Campaign.Gold -= 5000
                    vm.set_game(state)
                    return 0

                v.responses["PaymentFailed"] = pay
                ready(v, v.invoke("WizardVisit", keys=[50]))
                paid = power < 255 and gold >= 5000
                after = v.game().Campaign
                assert after.Gold == gold - (5000 if paid else 0)
                assert after.MagicPower == power + int(paid)
                assert after.WizardRelations[0] == 2
                assert charges == ([5000] if power < 255 else [])
                assert any(n == "DrawDisabledText" and a[2] ==
                           "*) Волшебная сила достигла максимума"
                           for _, n, a in v.calls) == (power == 255)
                assert any(n == "RefreshMagic" for _, n, _ in v.calls) == paid

            yield Case(f"power-purchase.power-{power}.gold-{gold}", power_purchase)
    if module == "KBCASTLE":
        def veteran_width(v):
            g = preset(v)
            c = g.Campaign.Castles[0][0]
            c.Owned, c.Species[0], c.Counts[0] = True, 0, 50000
            g.Campaign.Flags.ArmyAvailable = True
            g.Campaign.Army[0].Species, g.Campaign.Army[0].Count = 0, 50000
            c.Species[1], c.Counts[1] = 5, 23
            g.Campaign.Army[1].Species, g.Campaign.Army[1].Count = 5, 23
            g.Veterans.Player, g.Veterans.Castles[0][0] = 1, 3
            v.set_game(g)
            ready(v, v.invoke("CastleVisit", keys=[9, 27]))

            def columns(count):
                return {a[1] - 2 for _, n, a in v.calls if n == "DrawText" and a[3] == count}

            colored = [a[3] for _, n, a in v.calls if n == "DrawColorText" and a[2] == 11]
            assert colored == ["КРЕСТЬЯНЕ", "КРЕСТЬЯНЕ", "ЭЛЬФЫ"], colored
            assert not any(n == "DrawText" and a[3].endswith(" *") for _, n, a in v.calls)
            counts = columns("50000")
            assert columns("23") == counts, (columns("23"), counts)
            marks = {(a[0], a[2]) for _, n, a in v.calls if n == "Highlight"}
            assert len(counts) == len(marks) == 2, (counts, marks)
            for col in counts:
                assert any(x <= col and col + 5 <= x + width for x, width in marks), (col, marks)
        yield Case("garrison.veteran-width", veteran_width)

        def last_stack(v):
            g = preset(v)
            for unit in g.Campaign.Army:
                unit.Species = 100
            g.Campaign.Flags.ArmyAvailable = False
            c = g.Campaign.Castles[0][0]
            c.Owned, c.Species[0], c.Counts[0] = True, 5, 20
            v.set_game(g)
            v.cpu.mem_write(v.addresses[7][0], bytes([1]))
            ready(v, v.invoke("CastleVisit", keys=[49, 27]))
            assert v.game().Campaign.Army[0].Count == 20 and v.game().Campaign.Flags.ArmyAvailable
            ready(v, v.invoke("CastleVisit", keys=[9, 49, 27]))
            assert v.game().Campaign.Army[0].Species == 100 and not v.game().Campaign.Flags.ArmyAvailable
        yield Case("garrison.last-stack", last_stack)

        for deposit in (False, True):
            for mismatch, count in ((True, 10), (True, 65535), (False, 10), (False, 65534), (False, 65535)):
                def transfer(v, deposit=deposit, mismatch=mismatch, count=count):
                    g = preset(v)
                    guard = g.Campaign.Castles[0][0]
                    guard.Owned = True
                    guard.Species[0] = g.Campaign.Army[0].Species = 5
                    guard.Counts[0], g.Campaign.Army[0].Count = (count, 5) if deposit else (5, count)
                    g.Veterans.Player = 1
                    v.set_game(g)
                    v.cpu.mem_write(v.addresses[7][0], bytes([int(not mismatch)]))
                    ready(v, v.invoke("CastleVisit", keys=([9] if deposit else []) + [49, 27]))
                    c = v.game().Campaign
                    guard = c.Castles[0][0]
                    moved = min(65535 - count, 5)
                    a = c.Army[0].Count if c.Army[0].Species != 100 else 0
                    b = guard.Counts[0] if guard.Species[0] != 100 else 0
                    if mismatch:
                        assert ((b, a) if deposit else (a, b)) == (5, count)
                        assert guard.Species[0] == c.Army[0].Species == 5
                        assert v.game().Veterans.Player == 0
                        assert v.read(v.addresses[7][0], 1) == bytes([1])
                        assert not any(n == "ShowNotice" for _, n, args in v.calls)
                    else:
                        assert ((b, a) if deposit else (a, b)) == (count + moved, 5 - moved)
                        assert v.game().Veterans.Player == int(a > 0)
                        assert v.read(v.addresses[7][0], 1) == bytes([int(b > 0)])
                yield Case(f"veterans.castle.{deposit}.{mismatch}.{count}", transfer)

        for twice in (False, True):
            def swap_reserve(v, twice=twice):
                g = preset(v)
                guard = g.Campaign.Castles[0][0]
                guard.Owned = True
                guard.Species[:] = [5, 6, 7, 8, 9]
                guard.Counts[:] = [20] * 5
                for i in range(10):
                    g.Campaign.Army[i].Species = 9 if i == 9 else 10 + i
                    g.Campaign.Army[i].Count = 50
                g.Veterans.Player = 1
                v.set_game(g)
                v.cpu.mem_write(v.addresses[7][0], bytes([17]))
                ready(v, v.invoke("CastleVisit", keys=[53, 9, 53, 27] if twice else [53, 27]))
                c = v.game().Campaign
                assert c.Army[9].Count == (50 if twice else 20)
                assert c.Castles[0][0].Counts[4] == (20 if twice else 50)
                assert v.game().Veterans.Player == (1 if twice else 513)
                assert v.read(v.addresses[7][0], 1) == bytes([17 if twice else 1])
            yield Case(f"veterans.full-reserve.swap-twice-{twice}", swap_reserve)

        for amount, key in ((5, 51), (8, 52)):
            for power in (0, 1, 246, 247, 248, 249, 250, 251, 254, 255):

                def power_reward(v, amount=amount, key=key, power=power):
                    g = preset(v)
                    g.Campaign.MagicPower = power
                    g.Campaign.QuestFlags[0] = 0
                    g.Campaign.WizardVisited[0] = 1
                    g.Campaign.MapParts = 0
                    v.set_game(g)
                    ready(v, v.invoke("CastleVisit", keys=[50, key, 27]))
                    after = v.game().Campaign
                    assert after.MagicPower == min(255, power + amount)
                    assert after.Gold == g.Campaign.Gold
                    assert after.ScrollCapacity == g.Campaign.ScrollCapacity + (10 if amount == 5 else 15)
                    assert after.Leadership == g.Campaign.Leadership + (0 if amount == 5 else 1000)
                    assert after.MapParts == int(amount == 5)
                    assert after.QuestFlags[0] == 100
                    assert after.Income == g.Campaign.Income + 2000

                yield Case(f"power-reward.amount-{amount}.power-{power}", power_reward)
    if module == "KBWIZARD":
        for island in (1, 5):
            for missing, gold in [(None, 300000), (None, 0), ("above", 300000)] + [
                    (slot, 200000) for slot in range(8)] + [
                    (7, 199999), ("mixed", 300000), ("mixed", 199999)]:

                def dwelling_restock(v, island=island, missing=missing, gold=gold):
                    g = preset(v, True)
                    g.Campaign.Island = island
                    g.Campaign.Gold = gold
                    species = [0, 1, 5, 10, 15, 19, 22, 24]
                    capacities = [1000, 400, 200, 100, 30, 70, 30, 30]
                    for i, dwelling in enumerate(g.Campaign.Dwellings[island - 1]):
                        dwelling.Species = species[i]
                        dwelling.Count = capacities[i] + int(missing == "above")
                    if isinstance(missing, int):
                        g.Campaign.Dwellings[island - 1][missing].Count -= 1
                    if missing == "mixed":
                        g.Campaign.Dwellings[island - 1][0].Count += 50
                        g.Campaign.Dwellings[island - 1][7].Count -= 1
                    other = 4 if island == 1 else 0
                    for dwelling in g.Campaign.Dwellings[other]:
                        dwelling.Count = 0
                    v.set_game(g)
                    before = [[(d.Species, d.Count) for d in land]
                              for land in g.Campaign.Dwellings]
                    charges = []

                    def pay(vm, args):
                        assert list(args) == [200000]
                        charges.append(200000)
                        state = vm.game()
                        if state.Campaign.Gold < 200000:
                            return 1
                        state.Campaign.Gold -= 200000
                        vm.set_game(state)
                        return 0

                    v.responses["PaymentFailed"] = pay
                    seed = next(s for s in range(20000)
                                if (((s * 134775813 + 1) & 0xFFFFFFFF) * 10 >> 32) == 3)
                    v.cpu.mem_write(v.addresses[2][0], struct.pack("<I", seed))
                    ready(v, v.invoke("WizardVisit", keys=[54]))
                    needed = isinstance(missing, int) or missing == "mixed"
                    paid = needed and gold >= 200000
                    assert charges == ([200000] if needed else [])
                    assert v.game().Campaign.Gold == gold - (200000 if paid else 0)
                    expected = before
                    if paid:
                        expected[island - 1] = list(zip(species, capacities))
                        if missing == "mixed":
                            expected[island - 1][0] = (species[0], capacities[0] + 50)
                    assert [[(d.Species, d.Count) for d in land]
                            for land in v.game().Campaign.Dwellings] == expected
                    assert any(n == "DrawDisabledText" and a[2] ==
                               "*) Воинов во всех жилищах достаточно"
                               for _, n, a in v.calls) == (not needed)

                yield Case(f"dwelling-restock.island-{island}.missing-{missing}.gold-{gold}", dwelling_restock)
        worker_caps = {
            1: [[2, 3, 1, 2], [2, 3, 0, 1], [0, 2, 1, 2], [1, 1, 3, 1], [2, 1, 1, 1]],
            5: [[1, 0, 5, 1], [1, 1, 5, 0], [1, 0, 4, 2], [2, 0, 7, 3], [0, 1, 5, 0]],
        }
        for island, capacities in worker_caps.items():
            deficits = [(i, j) for i, row in enumerate(capacities)
                        for j, count in enumerate(row) if count > 0]
            for missing, gold in [(None, 300000), (None, 0)] + [
                    (cell, 200000) for cell in deficits] + [(deficits[-1], 199999)]:

                def worker_restock(v, island=island, capacities=capacities,
                                   missing=missing, gold=gold):
                    g = preset(v, True)
                    g.Campaign.Island = island
                    g.Campaign.Gold = gold
                    for town, row in zip(g.Campaign.Towns[island - 1], capacities):
                        for j, count in enumerate(row):
                            town.Workers[j] = count
                    if missing is not None:
                        i, j = missing
                        g.Campaign.Towns[island - 1][i].Workers[j] -= 1
                    # Another island is empty: it must neither enable this purchase
                    # nor receive the workers bought for the current island.
                    other = 4 if island == 1 else 0
                    for town in g.Campaign.Towns[other]:
                        for j in range(4):
                            town.Workers[j] = 0
                    v.set_game(g)
                    before = [[list(t.Workers) for t in towns] for towns in g.Campaign.Towns]
                    charges = []

                    def pay(vm, args):
                        assert list(args) == [200000]
                        charges.append(200000)
                        state = vm.game()
                        if state.Campaign.Gold < 200000:
                            return 1
                        state.Campaign.Gold -= 200000
                        vm.set_game(state)
                        return 0

                    v.responses["PaymentFailed"] = pay
                    seed = next(s for s in range(20000)
                                if (((s * 134775813 + 1) & 0xFFFFFFFF) * 10 >> 32) == 2)
                    v.cpu.mem_write(v.addresses[2][0], struct.pack("<I", seed))
                    ready(v, v.invoke("WizardVisit", keys=[54]))
                    paid = missing is not None and gold >= 200000
                    assert charges == ([200000] if missing is not None else [])
                    assert v.game().Campaign.Gold == gold - (200000 if paid else 0)
                    expected = before
                    if paid:
                        expected[island - 1] = capacities
                    assert [[list(t.Workers) for t in towns]
                            for towns in v.game().Campaign.Towns] == expected
                    assert any(n == "DrawDisabledText" and a[2] ==
                               "*) Работников во всех городах достаточно"
                               for _, n, a in v.calls) == (missing is None)

                yield Case(f"worker-restock.island-{island}.missing-{missing}.gold-{gold}", worker_restock)
        for power in (0, 1):
            for offer, owned in ((1, False), (2, False), (2, True),
                                 (3, False), (4, False), (6, False)):

                def other_offer(v, power=power, offer=offer, owned=owned):
                    g = preset(v, True)
                    g.Campaign.MagicPower = power
                    g.Campaign.Gold = 1000000
                    g.Campaign.MapParts = int(owned)
                    g.Campaign.WizardVisited[0] = 3 if owned else 1
                    g.Veterans.Player = 25
                    for town in g.Campaign.Towns[0]:
                        town.Scroll = 13
                        for i in range(4):
                            town.Workers[i] = 0
                    for i, dwelling in enumerate(g.Campaign.Dwellings[0]):
                        dwelling.Species = i
                        dwelling.Count = 0
                    v.set_game(g)
                    charged = []
                    price = {1: 100000, 2: 500000, 3: 200000,
                             4: 200000, 6: 100000}[offer]

                    def pay(vm, args):
                        assert list(args) == [price]
                        charged.append(price)
                        state = vm.game()
                        state.Campaign.Gold -= price
                        vm.set_game(state)
                        return 0

                    v.responses["PaymentFailed"] = pay
                    seed = next(s for s in range(20000)
                                if (((s * 134775813 + 1) & 0xFFFFFFFF) * 10 >> 32) == offer - 1)
                    v.cpu.mem_write(v.addresses[2][0], struct.pack("<I", seed))
                    ready(v, v.invoke("WizardVisit", keys=[54]))
                    after = v.game().Campaign
                    assert charged == ([] if owned else [price])
                    assert after.Gold == 1000000 - (0 if owned else price)
                    assert after.MagicPower == power
                    assert not any(n == "TransmuteDwellings" for _, n, _ in v.calls)
                    assert not any(n == "DrawDisabledText" and a[2] ==
                                   "*) Для изменения воинов нужна волшебная сила 2"
                                   for _, n, a in v.calls)
                    if offer == 1:
                        assert all(0 <= t.Scroll <= 12 for t in after.Towns[0])
                    elif offer == 2:
                        assert after.MapParts == 1
                        assert after.WizardVisited[0] == 3
                        assert any(n == "RefreshMapParts" for _, n, _ in v.calls) == (not owned)
                    elif offer == 3:
                        assert [list(t.Workers) for t in after.Towns[0]] == [
                            [2, 3, 1, 2], [2, 3, 0, 1], [0, 2, 1, 2],
                            [1, 1, 3, 1], [2, 1, 1, 1]]
                    elif offer == 4:
                        assert [d.Species for d in after.Dwellings[0]] == list(range(8))
                        assert [d.Count for d in after.Dwellings[0]] == [
                            1000, 400, 500, 500, 500, 200, 200, 200]
                    elif offer == 6:
                        assert v.game().Veterans.Player in (27, 29) and v.game().Veterans.Wizards == 1 and after.WizardVisited[0] == 1

                yield Case(f"other-offer-{offer}.power-{power}.owned-{owned}", other_offer)
        for used, mask, text in (
            (0, 0, "*) Некого обучать"),
            (0, 512, "*) Все твои воины уже ветераны"),
            (1, 0, "*) Я уже обучал твоих воинов"),
        ):
            def unavailable(v, used=used, mask=mask, text=text):
                g = preset(v)
                c = g.Campaign
                c.WizardRelations[0], g.Veterans.Wizards = 5, used
                c.Gold, g.Veterans.Player = 150000, mask
                for unit in c.Army:
                    unit.Species, unit.Count = 100, 0
                if mask or used:
                    c.Army[9].Species, c.Army[9].Count = 5, 20
                v.set_game(g)
                v.cpu.mem_write(v.addresses[2][0], struct.pack("<I", 16))
                ready(v, v.invoke("WizardVisit", keys=[54]))
                assert any(n == "DrawDisabledText" and a[2] == text for _, n, a in v.calls)
                assert not any(n == "PaymentFailed" for _, n, a in v.calls)
                after = v.game().Campaign
                assert (v.game().Veterans.Player, v.game().Veterans.Wizards, after.Gold) == (mask, used, 150000)
            yield Case(f"training.disabled-{used}-{mask}", unavailable)

        for power, gold in ((0, 500000), (1, 500000), (2, 400000), (2, 399999)):

            def transmute_purchase(v, power=power, gold=gold):
                g = preset(v)
                g.Campaign.MagicPower = power
                g.Campaign.Gold = gold
                g.Campaign.WizardRelations[0] = 5
                v.set_game(g)
                before = bytes(g.Campaign.Dwellings)
                operations = []

                def pay(vm, args):
                    assert list(args) == [400000]
                    operations.append("payment")
                    state = vm.game()
                    if state.Campaign.Gold < 400000:
                        return 1
                    state.Campaign.Gold -= 400000
                    vm.set_game(state)
                    return 0

                def transmute(vm, args):
                    assert list(args) == [1]
                    assert operations == ["payment"]
                    assert vm.game().Campaign.Gold == gold - 400000
                    operations.append("transmute")
                    return 0

                v.responses.update(PaymentFailed=pay, TransmuteDwellings=transmute)
                seed = next(s for s in range(20000)
                            if (((s * 134775813 + 1) & 0xFFFFFFFF) * 10 >> 32) == 4)
                v.cpu.mem_write(v.addresses[2][0], struct.pack("<I", seed))
                ready(v, v.invoke("WizardVisit", keys=[54]))
                paid = power >= 2 and gold >= 400000
                assert v.game().Campaign.Gold == gold - (400000 if paid else 0)
                assert operations == (["payment", "transmute"] if paid else
                                      ["payment"] if power >= 2 else [])
                assert bytes(v.game().Campaign.Dwellings) == before
                assert any(n == "DrawDisabledText" and a[2] ==
                           "*) Для изменения воинов нужна волшебная сила 2"
                           for _, n, a in v.calls) == (power < 2)

            yield Case(f"transmute-purchase.power-{power}.gold-{gold}", transmute_purchase)
        for active, gold in ((False, 2000), (False, 0), (True, 1000), (True, 999)):

            def contract_hint(v, active=active, gold=gold):
                g = preset(v)
                g.Campaign.MagicPower = 1
                g.Campaign.WizardRelations[0] = 3
                g.Campaign.ContractIsland = 1 if active else 100
                g.Campaign.ContractSlot = 1
                g.Campaign.Gold = gold
                v.set_game(g)
                charged = []

                def pay(vm, args):
                    assert list(args) == [1000]
                    charged.append(1000)
                    state = vm.game()
                    if state.Campaign.Gold < 1000:
                        return 1
                    state.Campaign.Gold -= 1000
                    vm.set_game(state)
                    return 0

                v.responses["PaymentFailed"] = pay
                v.scans.extend([1])
                ready(v, v.invoke("WizardVisit", keys=[52]))
                paid = active and gold >= 1000
                assert v.game().Campaign.Gold == gold - (1000 if paid else 0)
                assert charged == ([1000] if active else [])
                assert v.game().Campaign.WizardRelations[0] == 4
                assert any(n == "ShowNotice" and list(a) == [8]
                           for _, n, a in v.calls) == (not active)
                assert any(n == "DrawText" and a[3] == "ЗАМОК ПО КОНТРАКТУ"
                           for _, n, a in v.calls) == paid

            yield Case(f"contract-hint.active-{active}.gold-{gold}", contract_hint)
        for aboard, background in ((False, 49), (True, 51), (True, 4)):
            def travel_ship(v, aboard=aboard, background=background):
                from runtime import UnitVM

                g = preset(v)
                c = g.Campaign
                c.WizardRelations[0] = c.WizardRelations[1] = 2
                c.Flags.ShipOwned = True
                c.Ship.X, c.Ship.Y, c.ShipBackground = 30, 30, background
                g.Runtime.HeroOnShip = aboard
                if aboard:
                    c.Ship.X, c.Ship.Y, c.ShipBackground = 22, 25, 59
                c.Map[0][30][30] = background if aboard else 14
                c.Map[1][30][30] = 10
                if not aboard:
                    c.Hero.X = 31
                g.World.WizardPosition.X = g.World.GenerationX = 31
                g.World.WizardPosition.Y = g.World.GenerationY = 29
                c.Map[0][31][29] = 12
                g.World.MagePosition.X, g.World.MagePosition.Y = 22, 23
                c.Map[0][22][23] = 28
                v.set_game(g)
                v.real.update({"PaymentFailed", "EncounterLanding", "PlaceShip",
                               "EnterIsland", "MoveRoamer", "LeaveMageTile",
                               "PlaceRoamingObject", "RandomHeroLanding"})
                if aboard:
                    ready(v, v.invoke("WizardVisit", keys=[51, 27]))
                    assert v.game().Runtime.HeroOnShip
                    assert v.game().Campaign.Gold == c.Gold
                    assert v.game().Campaign.Map[0][30][30] == background
                for island in (2, 3):
                    ready(v, v.invoke("WizardVisit", keys=[51, 48 + island]))
                    state = v.game()
                    assert state.Campaign.Island == island
                    assert not state.Runtime.HeroOnShip
                    assert state.Campaign.Map[0][30][30] == 14
                    assert state.Campaign.Flags.ShipOwned
                    assert state.Campaign.ShipBackground == background
                    assert state.Campaign.Map[1][30][30] == 10

                save = UnitVM("KBSAVE")
                save.fixture()
                save.set_game(state)
                ready(save, save.invoke("PrepareSave"))
                assert ready(save, save.invoke("WriteCampaign", True)) == 1
                ready(save, save.invoke("ReadCampaign"))
                loaded = save.game()
                town = UnitVM("KBTOWN")
                town.fixture()
                target = loaded.Campaign.Towns[2][0]
                loaded.World.GenerationX, loaded.World.GenerationY = target.X, target.Y
                town.set_game(loaded)
                town.real.add("AbandonShip")
                ready(town, town.invoke("TownVisit", keys=[50, 27]))
                after = town.game().Campaign
                assert not after.Flags.ShipOwned
                assert after.Map[1][30][30] == 10, "sale erased treasure"
                assert after.Map[0][30][30] == background, "ship left on its first island"
                assert after.ShipIsland == 1

            yield Case(f"travel-ship.aboard-{aboard}.tile-{background}", travel_ship)

        for label, keys, gold, attempted, travelled in (
            ("cancel", [51, 27], 20000, False, False),
            ("locked-then-cancel", [51, 53, 27], 20000, False, False),
            ("success", [51, 50], 20000, True, True),
            ("locked-then-success", [51, 53, 50], 5000, True, True),
            ("insufficient", [51, 50], 4999, True, False),
        ):

            def travel(v, keys=keys, gold=gold, attempted=attempted, travelled=travelled):
                g = preset(v)
                g.Campaign.Gold = gold
                g.Campaign.WizardRelations[0] = 2
                g.Campaign.UnlockedIslands = 1
                g.Campaign.HighestVisitedIsland = 1
                g.Campaign.Flags.ShipOwned = True
                g.Campaign.ShipIsland = 5
                v.set_game(g)
                operations = []

                def pay(vm, args):
                    assert list(args) == [5000]
                    assert vm.game().Runtime.LastScan == 50
                    operations.append("payment")
                    state = vm.game()
                    if state.Campaign.Gold < 5000:
                        return 1
                    state.Campaign.Gold -= 5000
                    vm.set_game(state)
                    return 0

                def enter(vm, args):
                    assert list(args) == [2]
                    assert operations == ["payment"]
                    state = vm.game()
                    assert state.Campaign.ShipIsland == 5
                    state.Campaign.Island = 2
                    vm.set_game(state)
                    operations.append("enter")
                    return 0

                def land(vm, args):
                    state = vm.game()
                    state.Campaign.Hero.X = 20
                    state.Campaign.Hero.Y = 21
                    vm.set_game(state)
                    operations.append("land")
                    return 0

                v.responses.update(PaymentFailed=pay, EnterIsland=enter, RandomHeroLanding=land)
                ready(v, v.invoke("WizardVisit", keys=keys))
                after = v.game().Campaign
                assert operations == (["payment", "enter", "land"] if travelled else
                                      ["payment"] if attempted else [])
                assert after.Gold == gold - (5000 if travelled else 0)
                assert after.Island == (2 if travelled else 1)
                assert after.ShipIsland == 5
                assert after.UnlockedIslands == (2 if travelled else 1)
                assert after.HighestVisitedIsland == (2 if travelled else 1)
                assert (after.Hero.X, after.Hero.Y) == (
                    (20, 21) if travelled else (g.Campaign.Hero.X, g.Campaign.Hero.Y))
                if not travelled:
                    assert after.WizardRelations[0] == 3

            yield Case(f"travel-payment.{label}", travel)
    if module in ("KBCASTLE", "KBWIZARD"):
        wizard = module == "KBWIZARD"
        seed = next(s for s in range(20000)
                    if (((s * 134775813 + 1) & 0xFFFFFFFF) * 10 >> 32) == 1)
        for island in (1, 5):
            for mode in ("first-and-repeat", "owned", "insufficient", "other-island"):

                def map_purchase(v, island=island, mode=mode, wizard=wizard, seed=seed):
                    g = preset(v)
                    slot = island - 1
                    price = 500000 if wizard else island * 3000
                    g.Campaign.Island = island
                    g.Campaign.Gold = price - 1 if mode == "insufficient" else price * 3
                    g.Campaign.MapParts = 1 if mode in ("owned", "other-island") else 0
                    g.Campaign.WizardRelations[slot] = 10
                    g.Campaign.QuestFlags[slot] = 1
                    g.Campaign.Castles[slot][0].Owned = False
                    g.World.GenerationX = g.Campaign.Castles[slot][0].X
                    g.World.GenerationY = g.Campaign.Castles[slot][0].Y
                    g.Campaign.Hero.Y = g.World.GenerationY + 1
                    for i in range(5):
                        g.Campaign.Flags.LocalMapOwned[i] = False
                        g.Campaign.WizardVisited[i] = 1
                    owned_slot = slot if mode == "owned" else (slot + 1) % 5
                    if mode in ("owned", "other-island"):
                        g.Campaign.Flags.LocalMapOwned[owned_slot] = True
                        g.Campaign.WizardVisited[owned_slot] |= 2
                    v.set_game(g)
                    charged = []

                    def pay(vm, args):
                        cost, = args
                        charged.append(cost)
                        state = vm.game()
                        if state.Campaign.Gold < cost:
                            return 1
                        state.Campaign.Gold -= cost
                        vm.set_game(state)
                        return 0

                    v.responses["PaymentFailed"] = pay

                    def visit():
                        v.cpu.mem_write(v.addresses[2][0], struct.pack("<I", seed))
                        ready(v, v.invoke("WizardVisit" if wizard else "CastleVisit",
                                          keys=[54] if wizard else [49, 49, 27]))

                    visit()
                    visit()  # Re-enter with the state left by the first visit.
                    bought = mode not in ("owned", "insufficient")
                    expected_owned = mode != "insufficient"
                    after = v.game().Campaign
                    assert after.Gold == g.Campaign.Gold - (price if bought else 0)
                    if wizard:
                        assert bool(after.WizardVisited[slot] & 2) == expected_owned
                        assert after.WizardVisited[slot] & 1
                        assert after.MapParts == g.Campaign.MapParts + int(bought)
                        if expected_owned:
                            assert any(n == "DrawDisabledText" and a[2] ==
                                       "*) Часть древней карты уже получена"
                                       for _, n, a in v.calls)
                    else:
                        assert bool(after.Flags.LocalMapOwned[slot]) == expected_owned
                    attempts = (2 if wizard else 4) if mode == "insufficient" else int(bought)
                    assert charged == [price] * attempts
                    if mode == "other-island":
                        assert after.Flags.LocalMapOwned[owned_slot]
                        assert after.WizardVisited[owned_slot] & 2

                yield Case(f"map-purchase.island-{island}.{mode}", map_purchase)
        if not wizard:

            def castle_map_no_gold(v):
                g = preset(v)
                g.Campaign.Gold = 2999
                v.set_game(g)
                v.real.update({"PaymentFailed", "ShowNotice"})
                # Dismiss two notices with Enter and Esc, then visit the ruler.
                v.scans.extend([28, 1, 1])
                ready(v, v.invoke("CastleVisit", keys=[13, 13, (80,), 13]))

                first = next(i for i, (_, name, _) in enumerate(v.calls) if name == "Highlight")
                menu = v.calls[:first + 1]
                assert menu[-1][2][:2] == [0, 2]
                waits = [i for i, (_, name, _) in enumerate(v.calls) if name == "ReadScanCode"]
                assert len(waits) == 3 and not v.keys and not v.scans
                for i in waits[:2]:
                    assert v.calls[i - 1][1] == "DrawText"
                    assert v.calls[i - 1][2][3] == "У вас не хватает денег на покупку."
                    restored = v.calls[i + 1:i + 1 + len(menu)]
                    assert restored == menu, restored

                after = v.game().Campaign
                assert after.Gold == 2999 and not after.Flags.LocalMapOwned[0]
                assert after.WizardVisited[0] & 1
                assert after.QuestFlags[0] == g.Campaign.QuestFlags[0]

            yield Case("map-purchase.restore-menu-after-notice", castle_map_no_gold)

            def castle_map_reward(v):
                g = preset(v)
                g.Campaign.QuestFlags[0] = 0
                g.Campaign.WizardVisited[0] = 1
                g.Campaign.MapParts = 0
                v.set_game(g)
                ready(v, v.invoke("CastleVisit", keys=[50, 51, 27]))
                assert v.game().Campaign.WizardVisited[0] == 3
                assert v.game().Campaign.MapParts == 1

            yield Case("map-part.castle-reward-sets-ownership", castle_map_reward)

            for count, expected, alternate in (
                (32767, 65534, False),
                (32768, 65535, False),
                (65535, 65535, True),
            ):

                def castle_army_reward(v, count=count, expected=expected, alternate=alternate):
                    g = preset(v)
                    g.Campaign.QuestFlags[0] = 0
                    g.Campaign.Army[0].Species = 0
                    g.Campaign.Army[0].Count = count
                    g.Campaign.Flags.ArmyAvailable = True
                    v.set_game(g)

                    keys = [50, 50, 49, 27] if alternate else [50, 50, 27]
                    ready(v, v.invoke("CastleVisit", keys=keys))

                    if alternate:
                        notice, = (
                            i for i, (_, name, args) in enumerate(v.calls)
                            if name == "ShowNotice" and args == [26]
                        )
                        before, after = (
                            i for i, (_, name, args) in enumerate(v.calls)
                            if name == "DrawText" and args[3] == "2) Войско"
                        )
                        assert before < notice < after

                    after = v.game().Campaign
                    assert after.Army[0].Count == expected, after.Army[0].Count
                    assert after.Army[0].Species == 0
                    assert after.Gold == g.Campaign.Gold + (500000 if alternate else 0)
                    assert after.Income == g.Campaign.Income + 2000
                    assert after.QuestFlags[0] == 100

                yield Case(f"ruler-reward.army-count-{count}", castle_army_reward)

            for label, count, expected, remaining in (
                ("fits", 20, 25, 0),
                ("partial", 65533, 65535, 3),
                ("full", 65535, 65535, 5),
            ):

                def transfer_garrison(v, count=count, expected=expected, remaining=remaining):
                    g = preset(v)
                    g.Campaign.Army[0].Species = 0
                    g.Campaign.Army[0].Count = count
                    castle = g.Campaign.Castles[0][0]
                    castle.Owned = True
                    castle.Species[0] = 0
                    castle.Counts[0] = 5
                    v.set_game(g)

                    ready(v, v.invoke("CastleVisit", keys=[49, 27]))

                    after = v.game().Campaign
                    guard = after.Castles[0][0]
                    assert after.Army[0].Count == expected, after.Army[0].Count
                    assert after.Army[0].Species == 0
                    assert guard.Species[0] == (0 if remaining else 100), guard.Species[0]
                    if remaining:
                        assert guard.Counts[0] == remaining, guard.Counts[0]
                    notices = [args for _, name, args in v.calls if name == "ShowNotice"]
                    assert notices == ([[27]] if count == 65535 else []), notices

                yield Case(f"garrison-transfer.{label}", transfer_garrison)

            for label, garrison, keys, active_expected, guards_expected in (
                ("temporary", [5, 6, 7, 8, 9], [9, 50], (1, 11), [5, 6, 7, 8, 9]),
                ("temporary-row-six", [5, 6, 7, 8, 9], [9, 50, 54], (1, 11), [5, 6, 7, 8, 9]),
                ("exchange", [5, 6, 7, 8, 9], [9, 50, 49], (5, 25), [1, 6, 7, 8, 9]),
                ("free-slot", [5, 6, 7, 8, 100], [9, 50], (100, 11), [5, 6, 7, 8, 1]),
            ):

                def exit_garrison(v, garrison=garrison, keys=keys, label=label,
                                  active_expected=active_expected, guards_expected=guards_expected):
                    g = preset(v)
                    for stack in g.Campaign.Army:
                        stack.Species = 100
                        stack.Count = 0
                    g.Campaign.Army[0].Species, g.Campaign.Army[0].Count = 0, 10
                    g.Campaign.Army[1].Species, g.Campaign.Army[1].Count = 1, 11
                    castle = g.Campaign.Castles[0][0]
                    castle.Owned = True
                    castle.Species[:] = garrison
                    castle.Counts[:] = [25, 26, 27, 28, 29 if garrison[-1] != 100 else 0]
                    v.set_game(g)

                    ready(v, v.invoke("CastleVisit", keys=[*keys, 27]))

                    if label == "temporary":
                        texts = [args for _, name, args in v.calls if name == "DrawText"]
                        rows = [(y, text[:2]) for _, x, y, text in texts if x == 42]
                        expected_rows = [(272 + row * 8, f"{row})") for row in range(1, 6)]
                        assert rows == expected_rows + expected_rows + [(320, "6)")], rows
                        counts = [(y, text) for _, x, y, text in texts if x == 55]
                        expected_counts = [(272 + row * 8, str(24 + row)) for row in range(1, 6)]
                        assert counts == expected_counts + expected_counts + [(320, "11")], counts
                        guard_captions = [(highlight, y) for highlight, x, y, _ in texts if x == 44]
                        assert guard_captions == [(1, 264), (0, 264), (1, 264)], guard_captions
                        army_captions = [(highlight, y) for highlight, x, y, _ in texts if x == 5]
                        assert army_captions == [(0, 264), (1, 264), (0, 264)], army_captions

                    after = v.game().Campaign
                    assert (after.Army[0].Species, after.Army[0].Count) == (0, 10)
                    active = (after.Army[1].Species, after.Army[1].Count)
                    assert active == active_expected, active
                    guard = after.Castles[0][0]
                    assert list(guard.Species) == guards_expected
                    assert list(guard.Counts) == [11 if s == 1 else s + 20 for s in guards_expected]

                yield Case(f"garrison-exit.{label}", exit_garrison)
    if module == "KBUI":

        for label, notice, message in (
            ("ruler-reward.full-army-notice", 26, "Отряд полон. Выберите другую награду."),
            ("garrison-transfer.full-army-notice", 27, "Отряд полон."),
            ("town-ship-sale.disembark-notice", 28, "Придется сначала сойти с корабля"),
        ):

            def show_notice(v, notice=notice, message=message):
                v.fixture()
                v.scans.append(57)
                ready(v, v.invoke("ShowNotice", notice))
                assert v.calls[0][1:] == ("ClearRectangle", [8, 240, 632, 345])
                assert v.calls[-2][1:] == ("DrawText", [0, (80 - len(message)) // 2, 288, message]), v.calls[-2]
                assert v.calls[-1][1] == "ReadScanCode"
                assert v.game().Runtime.LastScan == 57

            yield Case(label, show_notice)
    if module == "KBDWELL":
        for existing in (True, False):
            def enlist(v, existing=existing):
                g = preset(v)
                g.Veterans.Player = 1
                if existing:
                    g.Campaign.Army[0].Species = 0
                    g.Campaign.Army[0].Count = 10
                v.set_game(g)
                v.responses["BuyQuantity"] = buying
                ready(v, v.invoke("DwellingVisit"))
                c = v.game().Campaign
                assert v.game().Veterans.Player == int(existing)
                assert c.Army[0].Count == (11 if existing else 1)
            yield Case(f"recruit.veteran-existing-{existing}", enlist)

        for wanted in (0, 11):

            def recruit_without_purchase(v, wanted=wanted):
                g = preset(v)
                g.Campaign.Dwellings[0][0].Count = 10
                g.Runtime.PicturePage = 10 * 80 + 2
                g.Campaign.EnemyGrace = 7
                v.set_game(g)

                # Run KBEcon in the same game state as DwellingVisit.
                economy = {
                    address: entry
                    for address, entry in v.functions.items()
                    if entry[0] == "KBECON"
                }
                assert any(meta["name"] == "BuyQuantity" for _, meta in economy.values())
                for address in economy:
                    del v.functions[address]
                keys = [ord(digit) for digit in str(wanted)] + [13, 27]
                try:
                    ready(v, v.invoke("DwellingVisit", keys=keys))
                finally:
                    v.functions.update(economy)

                lines = [a for _, n, a in v.calls if n == "DrawText"]
                hire = next(a for a in lines if a[3] == "Вы можете нанять:")
                limit = next(a for a in lines if "(Макс." in a[3])
                prompt = next(a for a in lines if a[3].endswith("колько?"))
                typed = next(a for a in lines if a[2] == prompt[2] and a[3] == str(wanted))
                assert hire[1] + len(hire[3]) == prompt[1] + len(prompt[3]), (hire, prompt)
                assert limit[1] == typed[1] == prompt[1] + len(prompt[3]) + 1, (limit, typed)

                portrait = next(args for _, name, args in v.calls if name == "DrawTile")
                assert portrait[0] + g.Runtime.PicturePage == 152 * 80 + 216 // 8, portrait
                after = v.game().Campaign
                assert after.Army[0].Species == 100, after.Army[0].Species
                assert after.Army[0].Count == 0
                assert not after.Flags.ArmyAvailable
                assert after.EnemyGrace == 7
                assert after.Dwellings[0][0].Count == 10
                assert after.Gold == g.Campaign.Gold

            yield Case(f"recruit.no-purchase.stock-10.quantity-{wanted}", recruit_without_purchase)
        for army in ("empty", "reserve-free", "full", "over-limit"):
            for grace in (0, 1):

                def recruit(v, army=army, grace=grace):
                    g = preset(v)
                    g.Campaign.EnemyGrace = grace
                    if army in ("reserve-free", "full"):
                        for i in range(5 if army == "reserve-free" else 10):
                            g.Campaign.Army[i].Species = i + 1
                            g.Campaign.Army[i].Count = 1
                    if army == "over-limit":
                        g.Campaign.Army[0].Species = 0
                        g.Campaign.Army[0].Count = 10000
                    v.set_game(g)
                    v.responses["BuyQuantity"] = buying
                    before = tree(v.game())
                    disk = v.disk.copy()
                    tables = v.read(v.addresses[1][0], 540)
                    result = v.invoke("DwellingVisit")
                    ready(v, result)
                    after = v.game().Campaign
                    if army in ("empty", "reserve-free"):
                        slot = 5 if army == "reserve-free" else 0
                        assert (
                            after.Army[slot].Species == 0
                            and after.Army[slot].Count == 1
                        )
                        assert (
                            after.Dwellings[0][0].Count == 39 and after.EnemyGrace == 0
                        )
                    elif army == "over-limit":
                        assert after.Army[0].Count == 10000
                    else:
                        assert all(a.Species == i + 1 for i, a in enumerate(after.Army))
                    return projection(v, before, [], result, disk, tables)

                yield Case(f"recruit.{army}.grace-{grace}", recruit)
    elif module == "KBTOWN":
        def town_music(v):
            preset(v)
            ready(v, v.invoke("TownVisit", keys=[104, 72, 27]))
            assert [(name, args) for unit, name, args in v.calls if unit == "KBMUSIC"] == [
                ("SetTownMusic", [1]), ("SyncMusic", []), ("SyncMusic", []),
                ("SetTownMusic", [0]),
            ]

        yield Case("town.music-toggle", town_music)

        def town_arrow(v):
            preset(v)
            ready(v, v.invoke("TownVisit", keys=[(72,), 27]))
            assert not any(name == "SyncMusic" for _, name, _ in v.calls), "Up toggled music"

        yield Case("town.up-does-not-toggle-music", town_arrow)

        def sale_while_aboard(v):
            g = preset(v)
            g.Campaign.Flags.ShipOwned = True
            g.Runtime.HeroOnShip = True
            v.set_game(g)

            ready(v, v.invoke("TownVisit", keys=[50, 27]))

            notices = [args for _, name, args in v.calls if name == "ShowNotice"]
            assert notices == [[28]], notices
            assert all(name != "AbandonShip" for _, name, _ in v.calls)
            after = v.game()
            assert after.Campaign.Flags.ShipOwned and after.Runtime.HeroOnShip
            assert after.Campaign.Gold == g.Campaign.Gold

        yield Case("town-ship-sale.while-aboard", sale_while_aboard)

        for label, tile, gold, bought in (
            ("across-town", 48, 500, True),
            ("road", 4, 500, True),
            ("insufficient-gold", 48, 499, False),
            ("no-site", 0, 500, False),
        ):

            def ship(v, tile=tile, gold=gold, bought=bought):
                g = preset(v)
                c = g.Campaign
                c.Hero.X, c.Hero.Y = 9, 8
                c.Map[0][8][8] = 7
                c.Map[0][7][7] = tile
                c.ShipHeading = 1
                c.Gold = gold
                v.set_game(g)

                def pay(vm, args):
                    assert list(args) == [500]
                    state = vm.game()
                    if state.Campaign.Gold < 500:
                        return 1
                    state.Campaign.Gold -= 500
                    vm.set_game(state)
                    return 0

                def abandon(vm, _):
                    state = vm.game()
                    campaign = state.Campaign
                    position = campaign.Ship
                    assert campaign.Map[0][position.X][position.Y] == 14
                    campaign.Map[0][position.X][position.Y] = campaign.ShipBackground
                    campaign.Flags.ShipOwned = False
                    vm.set_game(state)
                    return 0

                ready(v, v.invoke("TownVisit", keys=[50, 27], responses={
                    "PaymentFailed": pay, "AbandonShip": abandon,
                }))
                state = v.game()
                after = state.Campaign
                expected_position = (7, 7) if bought else (9, 8)
                assert (after.Hero.X, after.Hero.Y) == expected_position, (
                    (after.Hero.X, after.Hero.Y), expected_position
                )
                assert bool(state.Runtime.HeroOnShip) == bought
                assert bool(after.Flags.ShipOwned) == bought
                assert after.Gold == gold - (500 if bought else 0)
                assert bytes(after.Map) == bytes(c.Map)
                assert (state.World.GenerationX, state.World.GenerationY) == (8, 8)
                assert not v.keys
                if bought:
                    assert (after.Ship.X, after.Ship.Y, after.ShipIsland) == (7, 7, 1)
                    assert after.ShipBackground == tile
                    assert after.Flags.Heading and after.ShipHeading == 0

            yield Case(f"town-ship-boarding.{label}", ship)

        for label, owned, gold, presses, expected_gold, expected_owned, payments in (
            ("first-and-repeat", False, 9000, 2, 6000, True, 1),
            ("already-owned", True, 9000, 1, 9000, True, 0),
            ("insufficient-gold", False, 2999, 1, 2999, False, 1),
        ):

            def siege(v, owned=owned, gold=gold, presses=presses,
                      expected_gold=expected_gold, expected_owned=expected_owned,
                      payments=payments):
                g = preset(v)
                g.Campaign.Flags.SiegeEngineOwned = owned
                g.Campaign.Gold = gold
                v.set_game(g)
                charged = []

                def pay(vm, args):
                    cost, = args
                    charged.append(cost)
                    state = vm.game()
                    if state.Campaign.Gold < cost:
                        return 1
                    state.Campaign.Gold -= cost
                    vm.set_game(state)
                    return 0

                v.responses["PaymentFailed"] = pay
                ready(v, v.invoke("TownVisit", keys=[53] * presses + [27]))
                after = v.game().Campaign
                assert after.Gold == expected_gold
                assert bool(after.Flags.SiegeEngineOwned) == expected_owned
                assert charged == [3000] * payments

                def menu_rows(calls):
                    rows = []
                    cleared = False
                    for _, name, args in calls:
                        if name == "DrawDialog" and list(args) == [8, 232, 632, 345]:
                            cleared = True
                        if (name == "DrawText" and list(args[:3]) == [0, 2, 300]) or (
                            name == "DrawDisabledText" and list(args[:2]) == [2, 300]
                        ):
                            assert cleared, "Menu must be cleared before drawing the row"
                            assert (name == "DrawDisabledText") == args[-1].startswith("*)")
                            rows.append(args[-1])
                            cleared = False
                    return rows

                available = "5) Купить стенобитное оpудие ($3000)"
                purchased = "*) Стенобитное орудие куплено"
                assert menu_rows(v.calls) == [purchased if owned else available] + [
                    purchased if expected_owned else available
                ] * presses
                previous_calls = len(v.calls)
                ready(v, v.invoke("TownVisit", keys=[27]))
                assert menu_rows(v.calls[previous_calls:]) == [
                    purchased if expected_owned else available
                ]

            yield Case(f"siege.{label}", siege)
        for cancel, cap in ((False, 0), (True, 0), (False, 1000)):

            def market(v, cancel=cancel, cap=cap):
                g = preset(v, True)
                g.Runtime.GoodsMarketTown = 1
                g.Runtime.GoodsMarketIsland = 1
                g.Runtime.GoodsMarketAge = 0
                g.Runtime.GoodsStock[0] = 10
                g.Runtime.GoodsBuyPrices[0] = 100
                g.Campaign.CargoMaxPrices[0] = cap
                v.set_game(g)
                if not cancel:
                    v.responses["BuyByteQuantity"] = lambda vm, args: buying(
                        vm, args, True
                    )
                before = tree(v.game())
                disk = v.disk.copy()
                tables = v.read(v.addresses[1][0], 540)
                result = v.invoke("TownVisit", keys=[55, 49, 27, 27])
                ready(v, result)
                after = v.game().Campaign
                assert after.Cargo[0] == int(not cancel)
                if not cancel:
                    assert (
                        after.CargoMaxPrices[0] == max(100, cap)
                        and after.Gold == g.Campaign.Gold - 100
                    )
                return projection(v, before, [], result, disk, tables)

            yield Case(f"goods.buy.cancel-{cancel}.prior-price-{cap}", market)
        for amount, expected_stock in ((5, 101), (159, 255), (160, 255)):

            def sell_market_stock(v, amount=amount, expected_stock=expected_stock):
                g = preset(v, True)
                g.Runtime.GoodsMarketTown = 1
                g.Runtime.GoodsMarketIsland = 1
                g.Runtime.GoodsMarketAge = 0
                g.Runtime.GoodsStock[0] = 96
                g.Runtime.GoodsSellPrices[0] = 100
                g.Campaign.Cargo[0] = 160
                g.Campaign.Gold = 50000
                v.set_game(g)

                def read_sale(vm, args):
                    vm.cpu.mem_write(linear(args[0]), struct.pack("<i", amount))
                    return 1

                ready(v, v.invoke("TownVisit", keys=[55, 9, 49, 27, 27],
                                  responses={"ReadQuantity": read_sale}))

                after = v.game()
                assert after.Campaign.Gold == 50000 + amount * 100
                assert after.Campaign.Cargo[0] == 160 - amount
                assert after.Runtime.GoodsStock[0] == expected_stock, after.Runtime.GoodsStock[0]

            yield Case(f"goods.sell.stock-after-{amount}", sell_market_stock)

        from matrix import sample

        yield sample(
            module,
            "TownVisit",
            "cancel-sale",
            keys=[55, 9, 49, 27, 27],
            responses={"ReadQuantity": 0},
            changes={"Campaign.Cargo.0": 5},
        )
        yield sample(
            module, "TownVisit", "toggle-market-twice", keys=[55, 9, 9, 27, 27]
        )
        yield sample(
            module, "TownVisit", "market-small-spread", keys=[55, 27, 27], seed=0
        )
        for failed in (0, 1):
            for key in (50, 52, 53):
                yield sample(
                    module,
                    "TownVisit",
                    f"purchase-{key}.payment-failed-{failed}",
                    keys=[key, 27],
                    changes={"Campaign.Map.0.9.9": 48} if key == 50 else None,
                    responses={"PaymentFailed": failed},
                )
        for tile in (4, 48):
            yield sample(
                module,
                "TownVisit",
                f"ship-placement-tile-{tile}",
                keys=[50, 27],
                changes={f"Campaign.Map.0.7.7": tile},
            )
        yield sample(
            module,
            "TownVisit",
            "offer-all-complete",
            keys=[49, 27],
            changes={f"Campaign.Contracts.0.{i}.Island": 100 for i in range(5)},
        )
        yield sample(
            module,
            "TownVisit",
            "accept-contract-after-wrap",
            keys=[49, 27],
            scans=[21, 28],
            changes={"Runtime.CurrentContractOffer": 5},
        )
        yield sample(
            module,
            "TownVisit",
            "town-cached-and-visited",
            keys=[51, 27],
            scans=[1],
            responses={"ArmyReport": 1},
            changes={
                "Runtime.TownPictureLoaded": True,
                "Campaign.VisitedTowns.0.Island": 1,
                "Campaign.VisitedTowns.0.Slot": 1,
            },
        )
