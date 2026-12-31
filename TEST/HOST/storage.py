"""Independent bit-stream oracle for the campaign codec."""

import ctypes as C
from cases import Case, ready
from runtime import linear


def cases(module):
    if module == "KBTITLES":
        def permanent_title(v):
            v.fixture()
            assert not ready(v, v.invoke("HasNewYearTitle"))
            for _ in range(2):
                ready(v, v.invoke("AwardNewYear"))
                assert ready(v, v.invoke("HasNewYearTitle"))
            ready(v, v.invoke("ResetTitles"))
            assert not ready(v, v.invoke("HasNewYearTitle"))

        yield Case("title.permanent-until-new-game", permanent_title)

        def latest(v):
            v.fixture()
            mask = next(addr for addr, name in v.symbols if name == "TitleMask")
            for award, value in ((2, 68), (0, 5), (4, 149), (2, 149), (5, 149)):
                ready(v, v.invoke("AwardTitle", award))
                assert v.read(mask, 1) == bytes([value])
            # No artwork or award for an unassigned ID.
            ready(v, v.invoke("DrawBadge", 5, 364))
            assert not any(name == "DrawLine" for _, name, _ in v.calls)

        yield Case("title.most-recent-distinct-award", latest)

    if module == "KBGEN":
        def fresh_game(v):
            v.fixture()
            mask = next(addr for addr, name in v.symbols if name == "TitleMask")
            v.cpu.mem_write(mask, bytes([1]))
            ready(v, v.invoke("PrepareCampaign", 0))
            assert v.read(mask, 1) == bytes(1)

        yield Case("title.new-campaign", fresh_game)

    if module == "KBHERO":
        def status(v):
            g = v.fixture()
            g.Runtime.TownPictureLoaded = True
            v.set_game(g)
            v.real.update(("DrawColorText", "DrawText", "ClearRectangle",
                           "LoadScreenPicture", "DrawScreenFrame", "DrawLine"))
            font = v.disk["KB2.FNT"]
            v.cpu.mem_write(linear(g.Runtime.FontPointer), font)
            mask = next(addr for addr, name in v.symbols if name == "TitleMask")
            def pixel(x, y):
                return v.ega.pixel(x, y, 32768)
            def profile(bits, scans, caption, selected=None):
                v.cpu.mem_write(mask, bytes([bits]))
                v.scans.extend(scans)
                ready(v, v.invoke("HeroStatus", seconds=12))
                assert not v.scans and v.game().Runtime.LastScan == scans[-1]
                assert v.read(mask, 1) == bytes([bits])
                for x in range(244, 485, 30):
                    c = 14 if selected == x else 0
                    assert pixel(x, 215) == c
                    for dx in (-26, 26):
                        for y in (174, 212):
                            assert pixel(x+dx, y) == c
                text = caption.encode("cp866").center(31)
                for y in range(8):
                    row = bytes(font[8 * c + y] for c in text)
                    for plane, data in enumerate(v.ega.planes):
                        start = 32768 + (227 + y) * 80 + 30
                        assert data[start:start+31] == (row if plane else bytes(31))
            profile(0, [1], "")
            assert not any(pixel(x, y) for x in range(211, 520) for y in range(170, 235))
            snow = "СПАСИТЕЛЬ НОВОГО ГОДА"
            for scan in (75, 77, 28, 1):
                profile(1, [scan], snow)
            assert {2, 10, 14, 15} <= {pixel(x,y) for x in range(342,387) for y in range(177,210)}
            assert pixel(330,193) == pixel(398,193) == 15
            # Two and three awards stay centered. A new visit selects the latest again.
            profile(3, [1], snow, 394)
            profile(13, [75, 75, 1], "ЗАЩИТНИК КОРОНЫ", 304)
            profile(13, [77, 77, 1], "ВСАДНИК НЕБЕС", 424)
            profile(13, [1], snow, 364)
            # A full row, with the newest award on the right.
            profile(123, [1], "ВСАДНИК НЕБЕС", 394)
            profile(159, [28, 1], "МАСТЕР КЛИНКА", 484)
            profile(159, [75, 75, 75, 75, 1], "ДРУГ КОРОЛЯ", 244)
            profile(159, [75, 77, 1], "МАСТЕР КЛИНКА", 484)

        yield Case("title.profile-and-selection", status)

    if module != "KBSAVE":
        return
    def roaming_markers(v):
        g = v.fixture()
        g.Campaign.Island = 5
        g.World.WizardPosition.X, g.World.WizardPosition.Y = 20, 21
        g.World.MagePosition.X, g.World.MagePosition.Y = 22, 23
        for land in (0, 4):
            g.Campaign.Map[land][20][21] = 12
            g.Campaign.Map[land][22][23] = 28
        g.Campaign.Map[4][20][22] = 4
        v.set_game(g)
        return bytes(g.Campaign.Map)

    for strip in (False, True):

        def save_markers(v, strip=strip):
            original_map = roaming_markers(v)
            ready(v, v.invoke("PrepareSave"))
            assert bytes(v.game().Campaign.Map) == original_map
            assert ready(v, v.invoke("WriteCampaign", strip)) == 1
            assert bytes(v.game().Campaign.Map) == original_map
            g = v.game()
            if strip:
                g.Campaign.Map[4][20][21] = 0
                g.Campaign.Map[4][22][23] = 0
            ready(v, v.invoke("ReadCampaign"))
            assert bytes(v.game().Campaign.Map) == bytes(g.Campaign.Map)

        yield Case(f"campaign-save.roaming-markers.strip-{strip}", save_markers)

    for wizard, mage in ((63, 63), (12, 23), (14, 28)):
        def save_unplaced(v, wizard=wizard, mage=mage):
            g = v.fixture()
            if wizard != 63:
                g.World.WizardPosition.X, g.World.WizardPosition.Y = 20, 21
                g.World.MagePosition.X, g.World.MagePosition.Y = 22, 23
            m = g.Campaign.Map[0]
            wp, mp = g.World.WizardPosition, g.World.MagePosition
            m[wp.X][wp.Y], m[mp.X][mp.Y] = wizard, mage
            v.set_game(g)
            ready(v, v.invoke("PrepareSave"))
            assert ready(v, v.invoke("WriteCampaign", True)) == 1
            assert bytes(v.game().Campaign.Map) == bytes(g.Campaign.Map)
            ready(v, v.invoke("ReadCampaign"))
            if wizard == 12:
                m[wp.X][wp.Y] = 0
            if mage == 28:
                m[mp.X][mp.Y] = 0
            assert bytes(v.game().Campaign.Map) == bytes(g.Campaign.Map)

        yield Case(f"campaign-save.roaming-ownership.{wizard}-{mage}", save_unplaced)

    for failure in ("create", "short-write", "write", "close"):

        def save_failure(v, failure=failure):
            original_map = roaming_markers(v)
            v.disk.pop("KB2.DAT", None)
            ready(v, v.invoke("PrepareSave"))
            calls = []
            segment = v.r("ds")

            def dos(vm, operation):
                if operation not in (0x3C, 0x40, 0x3E):
                    return False
                calls.append(operation)
                if operation == 0x40:
                    assert vm.r("cx") == 27729
                    assert vm.files[vm.r("bx")][0] == "KB2.DAT"
                if (operation, failure) == (0x40, "short-write"):
                    vm.w("cx", 27728)
                    return False
                if (operation, failure) in (
                    (0x3C, "create"), (0x40, "write"), (0x3E, "close")
                ):
                    vm.carry(True)
                    vm.w("ax", 5)
                    return True
                return False

            v.responses["DOS21"] = dos
            assert ready(v, v.invoke("WriteCampaign", True)) == 0
            assert bytes(v.game().Campaign.Map) == original_map
            assert v.r("ds") == segment
            assert [n for _, n, _ in v.calls].count("LoadResourceFile") == 1
            if failure == "create":
                assert calls == [0x3C]
                assert "KB2.DAT" not in v.disk
            else:
                assert calls == [0x3C, 0x40, 0x3E]
                assert len(v.disk["KB2.DAT"]) == {"short-write": 27728, "write": 0, "close": 27729}[failure]
                if failure != "close":
                    assert not any(f[0] == "KB2.DAT" for f in v.files.values())

        yield Case(f"campaign-save.failure-{failure}", save_failure)

    for label, saved_flag, slots, expected_slots, expected_flag in (
        ("only-zero", True, {0: (0, 0), 9: (29, 0)}, {}, False),
        ("active-survivor", True, {0: (0, 0), 3: (2, 7)}, {3: (2, 7)}, True),
        ("reserve-survivor", False, {1: (0, 0), 9: (29, 4)}, {9: (29, 4)}, True),
        ("empty-with-old-count", True, {2: (100, 7)}, {2: (100, 7)}, False),
    ):
        def load_old_army(v, saved_flag=saved_flag, slots=slots,
                          expected_slots=expected_slots, expected_flag=expected_flag):
            game = v.fixture()
            game.Campaign.Flags.ArmyAvailable = saved_flag
            game.Campaign.Gold = 123456
            for i, (species, count) in slots.items():
                slot = game.Campaign.Army[i]
                slot.Species, slot.Count = species, count
            v.set_game(game)
            assert ready(v, v.invoke("WriteCampaign", False)) == 1
            saved = v.disk["KB2.DAT"]

            v.fixture()
            v.disk["KB2.DAT"] = saved
            ready(v, v.invoke("ReadCampaign"))

            loaded = v.game().Campaign
            actual = [(slot.Species, slot.Count) for slot in loaded.Army]
            assert actual == [expected_slots.get(i, (100, 0)) for i in range(10)], actual
            assert bool(loaded.Flags.ArmyAvailable) == expected_flag, loaded.Flags.ArmyAvailable
            assert loaded.Gold == 123456
            assert v.disk["KB2.DAT"] == saved

        yield Case(f"campaign-load.old-army.{label}", load_old_army)

    def missing_campaign(v):
        game = v.fixture()
        game.Campaign.Army[0].Species = 0
        game.Campaign.Army[0].Count = 2
        v.set_game(game)
        v.disk.pop("KB2.DAT", None)
        ready(v, v.invoke("ReadCampaign"))
        assert bytes(v.game().Campaign) == bytes(game.Campaign)

    yield Case("campaign-load.missing-keeps-army", missing_campaign)

    for pattern in (0, 1, 255, "mixed"):

        def codec(v, pattern=pattern):
            g = v.fixture()
            n = C.sizeof(g.Campaign.Flags)
            flags = bytes(
                (i * 17 % 256 if pattern == "mixed" else pattern) for i in range(n)
            )
            C.memmove(C.addressof(g.Campaign.Flags), flags, n)
            v.set_game(g)
            packed = bytes(
                sum(int(bool(flags[i + j])) << j for j in range(min(8, n - i)))
                for i in range(0, n, 8)
            )
            wanted = packed + bytes(g.Campaign)[n:]
            assert ready(v, v.invoke("WriteCampaign", False)) == 1
            assert v.disk["KB2.DAT"] == wanted
            # Feed the independently encoded stream to the actual reader.
            v.fixture()
            v.disk["KB2.DAT"] = wanted
            ready(v, v.invoke("ReadCampaign"))
            actual = bytes(v.game().Campaign)
            expected_flags = type(g.Campaign.Flags).from_buffer_copy(
                bytes(int(bool(b)) for b in flags)
            )
            expected_flags.ArmyAvailable = False
            assert actual == bytes(expected_flags) + bytes(g.Campaign)[n:]

        yield Case(f"codec.flags-{pattern}", codec)

    def mage_item(v):
        original = roaming_markers(v)
        v.cpu.mem_write(v.addresses[6][0], bytes([10]))
        assert ready(v, v.invoke("WriteCampaign", True)) == 1
        assert len(v.disk["KB2.DAT"]) == 27729
        assert bytes(v.game().Campaign.Map) == original
        ready(v, v.invoke("ReadCampaign"))
        assert v.game().Campaign.Map[4][22][23] == 10
        assert v.read(v.addresses[6][0], 1) == bytes(1)

    yield Case("campaign-save.mage-item", mage_item)

    def covered_items(v):
        g = v.fixture()
        for land, slot in ((0, 0), (4, 20)):
            army = g.Campaign.WanderingArmies[land][slot]
            army.X, army.Y = 30, 31
            g.Campaign.Map[land][30][31] = 5
        v.set_game(g)
        assert ready(v, v.invoke("WriteCampaign", False)) == 1
        base = v.disk["KB2.DAT"]
        extension = b"KB2\x01" + bytes([9]) + bytes(103) + bytes([10])
        v.disk["KB2.DAT"] = base + extension
        ready(v, v.invoke("ReadCampaign"))
        assert ready(v, v.invoke("WriteCampaign", False)) == 1
        assert v.disk["KB2.DAT"] == base + extension, "lost covered items"
        for tail in (b"", extension[:-1], b"BAD!" + extension[4:], b"KB2\x02" + extension[4:], extension[:-1] + b"\xff"):
            v.disk["KB2.DAT"] = base + tail
            ready(v, v.invoke("ReadCampaign"))
            assert ready(v, v.invoke("WriteCampaign", False)) == 1
            assert v.disk["KB2.DAT"] == base

    yield Case("campaign-save.covered-items", covered_items)

    for island in range(1, 6):
        for items in (False, True):
            def ship_save(v, island=island, items=items):
                g = v.fixture()
                g.Campaign.Island = island
                g.Campaign.Flags.ShipOwned = True
                g.Campaign.Flags.Heading = island % 2
                g.Campaign.ShipHeading = (island // 2) % 2
                g.Campaign.Map[island-1][g.Campaign.Hero.X][g.Campaign.Hero.Y] = 48 + 3 * island
                v.set_game(g)
                ready(v, v.invoke("PrepareSave"))
                assert ready(v, v.invoke("WriteCampaign", False)) == 1
                base = v.disk["KB2.DAT"]
                if items:
                    base += b"KB2\x01" + bytes([9]) + bytes(103) + bytes([10])
                v.disk["KB2.DAT"] = base
                ready(v, v.invoke("ReadCampaign"))
                g = v.game()
                g.Runtime.HeroOnShip = True
                v.set_game(g)
                ready(v, v.invoke("PrepareSave"))
                assert ready(v, v.invoke("WriteCampaign", True)) == 1
                saved = base + b"KB2S\x01"
                assert v.disk["KB2.DAT"] == saved, "missing ship extension or changed campaign"
                v.fixture()
                v.disk["KB2.DAT"] = saved
                ready(v, v.invoke("ReadCampaign"))
                assert v.game().Runtime.HeroOnShip
                assert bytes(v.game().Campaign) == bytes(g.Campaign)
                assert ready(v, v.invoke("WriteCampaign", False)) == 1
                assert v.disk["KB2.DAT"] == saved
                for tail in (b"", b"KB2S", b"BAD!\x01", b"KB2X\x01", b"KB2S\x02"):
                    v.disk["KB2.DAT"] = base + tail
                    ready(v, v.invoke("ReadCampaign"))
                    assert not v.game().Runtime.HeroOnShip

            yield Case(f"ship.round-trip.island-{island}.items-{items}", ship_save)

    def veteran_save(v):
        g = v.fixture()
        g.Campaign.Army[9].Species = 5
        g.Campaign.Army[9].Count = 3
        g.Campaign.Army[1].Species = 6
        g.Campaign.Army[1].Count = 4
        g.Veterans.Player = 512
        g.Veterans.Wizards = 16
        g.Veterans.Castles[4][4] = 16
        g.Runtime.HeroOnShip = True
        g.Campaign.Flags.ShipOwned = True
        v.set_game(g)
        v.cpu.mem_write(v.addresses[5][0], bytes([9]))
        assert ready(v, v.invoke("WriteCampaign", False)) == 1
        data = v.disk["KB2.DAT"]
        items = bytes([75,66,50,1,9]) + bytes(104)
        assert data[27729:] == items + b"KB2S\x01KB2V\x01\x05" + bytes([0,2,16]) + bytes(24) + bytes([16])
        blank = v.game()
        blank.Veterans = type(g.Veterans)()
        v.set_game(blank)
        ready(v, v.invoke("ReadCampaign"))
        assert bytes(v.game().Veterans) == bytes(g.Veterans) and v.game().Runtime.HeroOnShip
        assert v.read(v.addresses[5][0], 1) == bytes([9])
        legacy = bytearray(data[:27729])
        offset = len(legacy) - C.sizeof(g.Campaign) + type(g.Campaign).DamageBonus.offset
        legacy[offset:offset+2] = bytes([1,2])
        for seed, mask, extra in ((0, 2, b""), (16, 512, items)):
            v.cpu.mem_write(v.addresses[2][0], seed.to_bytes(4, "little"))
            v.disk["KB2.DAT"] = bytes(legacy) + extra
            ready(v, v.invoke("ReadCampaign"))
            assert v.game().Veterans.Player == mask and v.game().Campaign.DamageBonus == 0
            assert ready(v, v.invoke("WriteCampaign", False)) == 1
            assert v.disk["KB2.DAT"][offset:offset+2] == bytes(2)
            ready(v, v.invoke("ReadCampaign"))
            assert v.game().Veterans.Player == mask
        for tail in (bytes(28), bytes(g.Veterans)):
            v.disk["KB2.DAT"] = bytes(legacy) + data[-34:-28] + tail
            ready(v, v.invoke("ReadCampaign"))
            assert bytes(v.game().Veterans) == tail and v.game().Campaign.DamageBonus == 0

    yield Case("veterans.campaign-and-legacy", veteran_save)

    def sightings(v):
        g = v.fixture()
        g.Campaign.Flags.ShipOwned = True
        g.Campaign.Map[0][17][24] = 9
        v.set_game(g)
        addr = v.addresses[9][0]
        assert ready(v, v.invoke("WriteCampaign", False)) == 1
        base = v.disk["KB2.DAT"]
        masks = bytes([1, 0, 16, 0, 255, 0]) + bytes(8) + bytes([16])
        for extra in (False, True):
            g.Runtime.HeroOnShip = extra
            g.Veterans.Wizards = int(extra)
            v.set_game(g)
            v.cpu.mem_write(v.addresses[5][0], bytes([9 if extra else 0]))
            v.cpu.mem_write(addr, masks)
            assert ready(v, v.invoke("WriteCampaign", False)) == 1
            expected = base
            if extra:
                expected += b"KB2\x01\x09" + bytes(104) + b"KB2S\x01KB2V\x01\x05" + bytes(g.Veterans)
            assert v.disk["KB2.DAT"] == expected + b"KB2A\x01" + masks
            v.cpu.mem_write(addr, bytes(15))
            v.cpu.mem_write(v.addresses[5][0], bytes(105))
            blank = v.game()
            blank.Veterans = type(g.Veterans)()
            blank.Runtime.HeroOnShip = False
            blank.Campaign.Map[0][17][24] = 0
            v.set_game(blank)
            ready(v, v.invoke("ReadCampaign"))
            assert v.read(addr, 15) == masks
            assert v.game().Runtime.HeroOnShip == extra
            assert v.game().Veterans.Wizards == extra
            assert v.read(v.addresses[5][0], 1) == bytes([9 if extra else 0])
            assert v.game().Campaign.Map[0][17][24] == 9
        for suffix in (b"", b"KB2A\x01" + masks[:-1], b"KB2X\x01" + masks, b"KB2A\x02" + masks):
            v.cpu.mem_write(addr, masks)
            v.disk["KB2.DAT"] = base + suffix
            ready(v, v.invoke("ReadCampaign"))
            assert v.read(addr, 15) == bytes(15)
            assert v.game().Campaign.Map[0][17][24] == 9

    yield Case("campaign-save.army-sightings", sightings)

    def titles(v):
        g = v.fixture()
        g.Campaign.Flags.ShipOwned = True
        mask = next(addr for addr, name in v.symbols if name == "TitleMask")
        for extra in (False, True):
            g.Runtime.HeroOnShip = extra
            g.Veterans.Wizards = int(extra)
            v.set_game(g)
            v.cpu.mem_write(v.addresses[5][0], bytes([9 if extra else 0]))
            v.cpu.mem_write(v.addresses[9][0], bytes([1 if extra else 0]) + bytes(14))
            ready(v, v.invoke("PrepareSave"))
            assert ready(v, v.invoke("WriteCampaign", True))
            base = v.disk["KB2.DAT"]
            assert len(base) == (27897 if extra else 27729)
            title = b"KB2T\x01\x01\x01\x00"
            event = b"KB2X\x01" + bytes(12000) + (12000).to_bytes(2, "little")
            v.cpu.mem_write(mask, bytes([1]))
            assert ready(v, v.invoke("WriteCampaign", True))
            awarded = v.disk["KB2.DAT"]
            assert awarded == base + title
            v.cpu.mem_write(mask, bytes([159]))
            assert ready(v, v.invoke("WriteCampaign", True))
            collection = v.disk["KB2.DAT"]
            assert collection == base + title[:5] + bytes([159]) + title[6:]
            for data in (base, awarded, base + event, awarded + event, collection + event, base):
                v.disk["KB2.DAT"] = data
                ready(v, v.invoke("ReadCampaign"))
                assert v.read(mask, 1) == bytes([159 if data.startswith(collection) else data.startswith(awarded)])
                assert ready(v, v.invoke("WriteCampaign", False))
                assert v.disk["KB2.DAT"] == data.removesuffix(event)

    yield Case("campaign-save.titles-and-skipped-event", titles)

    def oversized(v):
        g = v.fixture()
        p = linear(g.Runtime.PictureBanks[0])
        v.cpu.mem_write(p + 46800, b"\xee")
        v.disk["KB2.DAT"] = b"\xaa" * 47500
        ready(v, v.invoke("ReadCampaign"))
        assert v.read(p + 46800, 1) == b"\xaa"

    yield Case("B004.oversized-save-overwrites-buffer-canary", oversized)
