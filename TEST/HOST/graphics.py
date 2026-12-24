"""Pixel and memory oracles for the original assembly drawing routines."""

from cases import Case, ready
from runtime import linear
import struct
import unicorn as uc


def cases(module):
    if module == "KBUI":
        def tall_panel(v):
            g = v.fixture()
            g.Runtime.PicturePage = 802
            g.Campaign.MagicPower = 12
            g.Campaign.HiddenSpellIsland = 100
            v.set_game(g)
            # Follow the redraw into the HUD, keeping world placement observable.
            real = {a: e for a, e in v.functions.items() if e[0] in ("KBSESS", "KBHUD")}
            try:
                for address in real:
                    del v.functions[address]
                ready(v, v.invoke("DialogBegin", 14))
                ready(v, v.invoke("DialogClose"))
            finally:
                v.functions.update(real)
            assert not any(n == "PlaceHiddenSpell" for _, n, _ in v.calls)
            assert bytes(v.game().Campaign) == bytes(g.Campaign)

        yield Case("dialog.tall-panel-does-not-place-spell", tall_panel)

        def battle_notice(v):
            g = v.fixture()
            g.Runtime.PicturePage = 803
            v.set_game(g)
            ready(v, v.invoke("ShowNotice", 23))
            text = next(args for _, name, args in v.calls if name == "DrawText")
            assert text[1] == (80 - 14) // 2, text

        yield Case("dialog.center-battle-notice", battle_notice)

        for page, rows, bounds in (
            (803, 0, (8, 240, 632, 345)),
            (803, 5, (8, 240, 632, 345)),
            (802, 3, (8, 240, 632, 345)),
            (802, 7, (8, 240, 632, 345)),
            (32768, 3, (8, 232, 632, 345)),
            (803, 9, (8, 240, 632, 345)),
            (802, 9, (8, 240, 632, 345)),
            (802, 12, (8, 216, 632, 345)),
            (802, None, (104, 56, 392, 286)),
            (0, None, (8, 240, 624, 343)),
            (32768, 9, (8, 232, 632, 345)),
            (32768, 10, (8, 232, 632, 345)),
            (32768, 255, (8, 40, 632, 345)),
        ):
            def dialog(v, page=page, rows=rows, bounds=bounds):
                g = v.fixture()
                g.Runtime.PicturePage = page
                v.set_game(g)
                if rows is None:
                    ready(v, v.invoke("DrawDialog", *bounds))
                else:
                    ready(v, v.invoke("DialogBegin", rows))
                assert v.game().Runtime.PicturePage == page
                assert v.calls[0][1:] == ("ClearRectangle", list(bounds)), v.calls[0]
                # ClearRectangle writes whole 16-pixel words.
                cleared = set()
                for _, name, (left, top, right, bottom) in (c for c in v.calls if c[1] == "ClearRectangle"):
                    assert (top, bottom) == (bounds[1], bounds[3])
                    cleared.update(range(left, left + (right - left) // 16 * 16))
                assert cleared == set(range(bounds[0], bounds[2])), bounds
                x, y, end, bottom = bounds
                lines = [args for _, name, args in v.calls if name == "DrawLine"]
                if rows is not None:
                    assert [line[0] for line in lines[:3]] == [6, 7, 632]
                    x, end, lines = 4, 635, lines[3:]
                assert lines[1][:4] == [x, bottom, end - 1, bottom]
                assert lines[3][:4] == [end - 1, y, end - 1, bottom]

            yield Case(f"dialog.bounds.{page}.{rows}", dialog)

        def close(v):
            g = v.fixture()
            g.Runtime.PicturePage = 802
            v.set_game(g)
            for i, plane in enumerate(v.ega.planes):
                plane[215 * 80 + 65] = (255, 255, 255, 24)[i]
                plane[290 * 80 + 66] = 77 + i
            for rows in (9, 12, 9):
                ready(v, v.invoke("DialogBegin", rows))
            ready(v, v.invoke("DialogClose"))
            assert [n for _, n, _ in v.calls][-2:] == ["RefreshGold", "RefreshMapParts"]
            assert any(n == "ClearRectangle" and a == [528, 332, 624, 345] for _, n, a in v.calls)
            g.Runtime.PicturePage = 802
            v.set_game(g)
            for i, plane in enumerate(v.ega.planes):
                assert all(plane[y * 80 + 65] == (255, 255, 255, 24)[i] for y in range(216, 346))
                plane[290 * 80 + 66] = 0
                plane[239 * 80 + 66] = 50 + i
                plane[240 * 80 + 66] = 50 + i
            ready(v, v.invoke("DialogBegin", 9))
            ready(v, v.invoke("DialogClose"))
            assert [p[290 * 80 + 66] for p in v.ega.planes] == [77, 78, 79, 80]
            assert [p[239 * 80 + 66] for p in v.ega.planes] == [50, 51, 52, 53]
            assert all(p[240 * 80 + 66] == 0 for p in v.ega.planes)
            assert sum(n == "RefreshGold" for _, n, _ in v.calls) == 1
            for field in ("Gold", "MapParts"):
                setattr(g.Campaign, field, getattr(g.Campaign, field) + 1)
                v.set_game(g)
                ready(v, v.invoke("DialogBegin", 9))
                ready(v, v.invoke("DialogClose"))
                assert [n for _, n, _ in v.calls][-2:] == ["RefreshGold", "RefreshMapParts"]
            g.Campaign.Gold = 1000000
            for step in range(2):
                v.set_game(g)
                for p in v.ega.planes:
                    p[212 * 80 + 66] = 1 + step
                ready(v, v.invoke("DialogBegin", 9))
                ready(v, v.invoke("DialogClose"))
                assert all(p[212 * 80 + 66] == 1 for p in v.ega.planes)
            v.set_game(g)
            ready(v, v.invoke("DialogBegin", 13))
            ready(v, v.invoke("DialogClose"))
            assert v.calls[-1][1] == "RedrawControls"

        yield Case("dialog.restore-covered-panel", close)

        def clipped(v):
            v.fixture()
            ready(v, v.invoke("DialogBegin", 9))
            for x, y, text in [(255, 0, "A" * 78), (75, 253, "END"), (0, 9, "X"), (1, 1, "")]:
                ptr = v.string_arg(text)
                ready(v, v.invoke("DialogText", False, x, y, ptr))
                assert v.read(linear(ptr), len(text) + 1) == bytes([len(text)]) + text.encode()
            assert [a for _, n, a in v.calls if n == "DrawText"] == [
                [0, 2, 256, "A" * 76], [0, 77, 320, "E"]
            ]

        yield Case("dialog.clipping-and-empty", clipped)

        def inputs(v):
            v.fixture()
            ready(v, v.invoke("DialogBegin", 9))
            assert ready(v, v.invoke("DialogInput", 255, 254, 8, False, keys=[8, 65, 8, 66, 13])) == "B"
            assert ready(v, v.invoke("DialogInput", 52, 253, 2, True, keys=[65, 48, 53])) == "05"
            assert ready(v, v.invoke("DialogInput", 52, 253, 6, True, keys=[27])) == ""

        yield Case("dialog.edit-name-quantity", inputs)

        def navigation(v):
            g = v.fixture()
            cursor = v.alloc(bytes([0]))
            for scan, step, want in [(72, 9, 0), (75, 9, 0), (77, 9, 9), (77, 9, 9),
                                     (75, 9, 0), (72, 0, 9), (80, 9, 9), (72, 9, 8),
                                     (77, 9, 9), (80, 0, 0)]:
                g.Runtime.LastScan = scan
                v.set_game(g)
                ready(v, v.invoke("MenuMove", cursor, 0, 9, step))
                assert v.read(linear(cursor), 1) == bytes([want])

        yield Case("menu.partial-grid-and-wrap", navigation)

        def invert(v):
            g = v.fixture()
            for page in (802, 803, 32768):
                g.Runtime.PicturePage = page
                v.set_game(g)
                ready(v, v.invoke("DialogBegin", 9))
                start = (page & 32768) + (260 if page == 32768 else 264) * 80 + 4
                for i, plane in enumerate(v.ega.planes):
                    plane[start] = 17 + i
                before = [bytes(p) for p in v.ega.planes]
                for on in (True, False):
                    ready(v, v.invoke("Highlight", 2, 1, 12))
                    for plane, original in zip(v.ega.planes, before):
                        expected = bytearray(original)
                        if on:
                            for y in range(8):
                                for x in range(12):
                                    expected[start + y * 80 + x] ^= 255
                        assert expected == plane
                    assert v.ega.gc[3] == 0
            ready(v, v.invoke("Highlight", 70, 0, 8))
            ready(v, v.invoke("Highlight", 70, 0, 8))
            assert before == [bytes(p) for p in v.ega.planes]

        yield Case("menu.inverse-and-restore", invert)

        def colored_selection(v):
            g = v.fixture()
            g.Runtime.PicturePage = 802
            v.set_game(g)
            ready(v, v.invoke("DialogBegin", 9))
            start = 264 * 80 + 3
            # White, cyan and black invert to black, red and white.
            for plane, bits in zip(v.ega.planes, (0xFC, 0xFC, 0xE0, 0xFC)):
                plane[start] = bits
            before = [bytes(p) for p in v.ega.planes]
            ready(v, v.invoke("Highlight", 1, 1, 19))
            assert [p[start] for p in v.ega.planes] == [0x03, 0x03, 0x1F, 0x03]
            assert v.ega.planes[0][start + 7 * 80 + 18] == 255
            assert v.ega.planes[0][start + 19] == 0
            ready(v, v.invoke("Highlight", 1, 1, 19))
            assert before == [bytes(p) for p in v.ega.planes]
            assert (v.ega.gc[3], v.ega.gc[4], v.ega.seq[2]) == (0, 0, 15)

        yield Case("menu.colored-selection", colored_selection)

        def groups(v):
            v.fixture()
            ready(v, v.invoke("DialogBegin", 10))
            for side, count in [(False, 2), (True, 5)]:
                for i in range(1, count + 1):
                    ready(v, v.invoke("ArmyItem", side, i, 3 + i, v.string_arg(str(i))))
            for side, keys, result in [(True, [(80,)] * 4 + [(75,)], 9),
                                       (False, [(77,)], 9), (True, [13], 50),
                                       (False, [53, 49], 49), (False, [9], 9)]:
                assert ready(v, v.invoke("ArmyChoice", side, 4, keys=keys)) == result
            ready(v, v.invoke("DialogBegin", 10))
            ready(v, v.invoke("ArmyStack", True, 1, 4, v.string_arg("1) ~BXXXXXXXXX~-"), 50000))
            ready(v, v.invoke("ArmyStack", True, 2, 5, v.string_arg("2) X"), 1))
            assert ready(v, v.invoke("ArmyChoice", False, 4)) == 9
            assert ready(v, v.invoke("ArmyChoice", True, 4, keys=[9, 13])) == 49
            ready(v, v.invoke("DialogBegin", 9))
            assert ready(v, v.invoke("MenuSelect", 1, 7, 2, 3, keys=[(80,), 9])) == 9
            assert ready(v, v.invoke("MenuSelect", 1, 7, 2, 3, keys=[13])) == 50

            ready(v, v.invoke("DialogBegin", 9))
            ready(v, v.invoke("MenuItem", 1, False, v.string_arg("X")))
            assert ready(v, v.invoke("MenuSelect", 1, 1, 2, 9, keys=[104])) == 104

        yield Case("menu.columns-and-trade", groups)

        def ask(v):
            v.fixture()
            ready(v, v.invoke("DialogBegin", 9))
            for scans, expected in [([28], 21), ([75, 28], 21), ([77, 77, 28], 49),
                                    ([15, 28], 49), ([21], 21), ([49], 49), ([1], 49),
                                    ([2, 3, 77, 75, 75, 28], 21)]:
                v.scans.extend(scans)
                ready(v, v.invoke("Ask", 253, v.string_arg("OK? (Y-yes/N-no)")))
                assert v.game().Runtime.LastScan == expected and not v.scans

        yield Case("menu.yes-no", ask)

        def choices(v):
            v.fixture()
            ready(v, v.invoke("DialogBegin", 9))
            for i in range(1, 4):
                ready(v, v.invoke("MenuItem", i, i != 2, v.string_arg(str(i))))
            for keys, wanted in [([63, (80,), 13], 51), ([50, 49], 49), ([9], 9), ([27], 27)]:
                assert ready(v, v.invoke("MenuSelect", 1, 0, 2, 3, keys=keys)) == wanted
            assert ready(v, v.invoke("MenuSelect", 1, 3, 2, 9, keys=[50])) == 0
            assert ready(v, v.invoke("MenuSelect", 1, 3, 2, 9, keys=[104])) == 104
            ready(v, v.invoke("DialogBegin", 9))
            assert ready(v, v.invoke("MenuSelect", 1, 7, 2, 1, keys=[48, (72,), 13])) == 55
            ready(v, v.invoke("MenuItem", 1, False, v.string_arg("1")))
            ready(v, v.invoke("MenuItem", 2, True, v.string_arg("2")))
            assert ready(v, v.invoke("MenuSelect", 1, 0, 2, 1, keys=[13])) == 50
            ready(v, v.invoke("DialogBegin", 9))
            v.scans.extend([80, 28, 1])
            assert ready(v, v.invoke("MenuSelect", 1, 3, 2, 5)) == 3
            assert ready(v, v.invoke("MenuSelect", 1, 3, 2, 5)) == 1

        yield Case("menu.keyboard-and-disabled", choices)

        def treasure(v):
            v.fixture()
            ready(v, v.invoke("DialogBegin", 9))
            for i in (1, 2):
                ready(v, v.invoke("MenuItem", i, True, v.string_arg(str(i))))
            for options, cues in ((128, [[1]]), (0, [])):
                start = len(v.calls)
                assert ready(v, v.invoke("MenuSelect", 1, 2, 2, options, keys=[(80,), 13])) == 50
                assert [args for _, name, args in v.calls[start:] if name == "PlayCue"] == cues

        yield Case("menu.treasure-sound-once", treasure)

        def missing_number(v):
            v.fixture()
            ready(v, v.invoke("DialogBegin", 9))
            for i in (1, 2, 6):
                ready(v, v.invoke("MenuItem", i, True, v.string_arg(str(i))))
            assert ready(v, v.invoke("MenuSelect", 1, 0, 2, 1, keys=[51, (72,), 13])) == 54

        yield Case("menu.skip-unavailable-islands", missing_number)

    if module == "KBVIEW":
        def restore_field(v):
            v.fixture()
            expected = []
            for i, plane in enumerate(v.ega.planes):
                plane[:28000] = bytes((x + i) % 251 for x in range(28000))
                plane[32768:60768] = b"X" * 28000
                expected.append(bytearray(plane))
            ready(v, v.invoke("RestoreFieldBuffer", False))
            assert all(p == data for p, data in zip(v.ega.planes, expected))
            ready(v, v.invoke("RestoreFieldBuffer", True))
            for plane, data in zip(v.ega.planes, expected):
                for row in range(19, 346):
                    start = row * 80
                    dest = 32768 + start
                    data[dest:dest + 65] = data[start:start + 65]
                assert plane == data
            assert v.ega.gc[5] == 0

        yield Case("field.restore-after-town-or-status", restore_field)

        def knight(v):
            g = v.fixture()

            def draw(x, heading, tile, ship, expected):
                g.Campaign.Hero.X = x
                g.Campaign.Flags.Heading = heading
                g.Campaign.Map[0][x][30] = tile
                g.Runtime.HeroOnShip = ship
                v.set_game(g)
                start = len(v.calls)
                ready(v, v.invoke("DrawAdventureField"))
                center = [(a[0], a[1] & 255, a[2] & 255) for _, name, a in v.calls[start:]
                          if name == "DrawTile"]
                assert center == ([(152 * 80 + 27, tile, 15 if ship else 6)]
                                  if expected else []), (x, heading, tile, ship, center)

            draw(30, False, 0, False, True)
            draw(31, False, 0, False, False)
            draw(30, True, 0, False, True)
            draw(30, True, 0, False, False)
            draw(30, True, 7, False, True)
            draw(30, True, 0, False, True)
            draw(30, True, 0, True, True)
            draw(30, True, 0, True, True)
            draw(30, True, 0, False, True)
            draw(30, True, 0, False, False)

        yield Case("field.knight-cache", knight)

        def fog(v):
            g = v.fixture()
            v.cpu.mem_write(linear(g.Runtime.PictureBanks[0]), b"\xff" * 2880)
            for x in range(27, 34):
                for y in range(27, 34):
                    g.Campaign.Map[0][x][y] = 0
                    g.Campaign.Flags.Discovery[0][x][y] = (x + y) % 2 == 1
            # The host mocks KBGfx calls. Seed the central 5x5 tiles.
            for plane in v.ega.planes:
                for row in range(32, 332):
                    for page in (0, 32768):
                        start = page + row * 80 + 3
                        plane[start:start + 60] = b"\xff" * 60
            v.set_game(g)
            ready(v, v.invoke("DrawAdventureField"))

            def color(x, y):
                offset = y * 80 + x // 8
                return sum(((p[offset] >> (7 - x % 8)) & 1) << i
                           for i, p in enumerate(v.ega.planes))

            for x, y, dx, dy in [(24, 100, 1, 0), (503, 100, -1, 0),
                                  (130, 32, 0, 1), (130, 331, 0, -1)]:
                # The outside strip is hidden. The field is solid white.
                colors = set()
                for t in range(40):
                    for d in range(-8, 7):
                        c = color(x + dx*d + abs(dy)*t, y + dy*d + abs(dx)*t)
                        if d < 0:
                            assert c in (0, 7, 8), (x, y, d, t, c)
                        elif d >= 3:
                            assert c == 15, (x, y, d, t, c)
                        else:
                            colors.add(c)
                assert 8 in colors and 15 in colors, (x, y, colors)
            assert v.ega.gc[3] == 0

            # A second draw must never erase even one visible fog byte.
            start = 332 * 80 + 15
            expected = [bytes(p[start:start + 12]) for p in v.ega.planes]
            changes = []

            def watch(cpu, access, address, size, value, user):
                if any(p[start:start + 12] != row
                       for p, row in zip(v.ega.planes, expected)):
                    changes.append(address)

            hook = v.cpu.hook_add(uc.UC_HOOK_MEM_WRITE, watch, None,
                                  0xA0000 + start, 0xA0000 + start + 11)
            try:
                ready(v, v.invoke("DrawAdventureField"))
            finally:
                v.cpu.hook_del(hook)
            assert not changes, ("visible fog erased", len(changes))

            # Reveal a bottom tile, then cover it again. A cached strip must
            # not survive on the open side of the new boundary.
            g = v.game()
            g.Campaign.Flags.Discovery[0][29][33] = True
            v.set_game(g)
            ready(v, v.invoke("DrawAdventureField"))
            assert all(color(x, 332) == 15 for x in range(128, 208))
            g.Campaign.Flags.Discovery[0][29][33] = False
            v.set_game(g)
            ready(v, v.invoke("DrawAdventureField"))
            assert [bytes(p[start:start + 12]) for p in v.ega.planes] == expected
            assert v.ega.gc[5] == 0

        yield Case("fog.coverage", fog)

        for inner in (False, True):
            def corners(v, inner=inner):
                g = v.fixture()
                v.cpu.mem_write(linear(g.Runtime.PictureBanks[0]), b"\xff" * 2880)
                for x in range(27, 34):
                    for y in range(27, 34):
                        g.Campaign.Map[0][x][y] = 0
                        g.Campaign.Flags.Discovery[0][x][y] = (
                            not inner and (x in range(28, 33) or y in range(28, 33))
                        )
                for plane in v.ega.planes:
                    for row in range(32, 332):
                        start = 32768 + row * 80 + 3
                        plane[start:start + 60] = b"\xff" * 60
                v.set_game(g)
                ready(v, v.invoke("DrawAdventureField"))
                # Rows run from the water towards the fog, mirrored on each side.
                if inner:
                    pattern = [
                        "######o#oo..............",
                        "######ooo...............",
                        "######ooo...............",
                        "#####o##o...............",
                        "#######oooo.............",
                        "######o###o.............",
                        "##########+.............",
                        "#########oo.............",
                        "########o##.............",
                        "########oo#ooo#o........",
                        "##########o###o+...o....",
                        "############o##oo+ooo##o",
                        "#############o##ooo#oooo",
                        "###############oooo###o#",
                        "###############o########",
                        "#################o######",
                        "########################",
                        "########################",
                    ]
                else:
                    pattern = [
                        "................",
                        "o#o..o..........",
                        "ooooooo.........",
                        "oo#ooooo........",
                        "#o####ooo.......",
                        "###o##oo........",
                        "#######ooo......",
                        "########........",
                    ]
                for left, sx in ((24, 1), (503, -1)):
                    for bottom, sy in ((331, 1), (32, -1)):
                        for y, line in enumerate(pattern, -12 if inner else -3):
                            for x, mark in enumerate(line, -8):
                                color = v.ega.pixel(left + sx * x, bottom + sy * (y + 1))
                                assert color == {".": 15, "o": 8, "+": 7, "#": 0}[mark], (
                                    left, bottom, x, y, color, mark
                                )

            yield Case("fog.concave" if inner else "fog.convex", corners)

    if module != "KBGFX":
        return

    for stem in ("TITL", "TOWN", "CHARM", "STATUS", "YOULOSE"):
        def picture(v, stem=stem):
            from config import WORK
            name = stem + ".PIC"
            data = (WORK / "UNIT/ASSETS/DIST" / name).read_bytes()

            def load(filename, page):
                g = v.fixture()
                g.Runtime.PicturePage = page
                g.Runtime.PictureFileName[:len(filename)+1] = bytes([len(filename)]) + filename.encode()
                v.set_game(g)
                v.disk[filename] = data
                ready(v, v.invoke("LoadScreenPicture", instructions=120_000_000, seconds=30))

            page = 0 if stem == "TITL" else 32768
            load(name, page)
            check_edges(v, page, stem)

            def row(x, y, width):
                return [v.ega.pixel(x + i, y, page) for i in range(width)]

            if stem == "TITL":
                assert row(319, 32, 89) == row(319, 33, 89)
                assert row(8, 20, 16) == [11] * 16
                # Original TITL.PCX, x=459..591 and y=22..158, including the outline.
                from hashlib import sha256
                wing = bytes(c for y in range(26, 79) for c in row(439, y, 63))
                assert sha256(wing).hexdigest() == "ec4db460dc67f8fb9a14be937ff893e4aba14eb331d92ad1445ebdcf354132d4"
                assert row(502, 155, 133) == [15] + [0] * 132
                credits = bytes(c for y in range(19, 156) for c in row(502, y, 133))
                assert sha256(credits).hexdigest() == "8a0bfcfc622cb3450b9420ec341248dbb4c5b74804b91e950bc051c2526d4e8f"
            elif stem == "TOWN":
                assert row(536, 20, 96) == [11] * 96
                assert row(24, 103, 1) == [7]
                assert row(8, 231, 520) == [10] * 520
            elif stem == "CHARM":
                assert 15 in row(467, 5, 117)
                assert row(203, 21, 2) == [9, 9]
                assert row(513, 141, 2) == [9, 9]
            elif stem == "STATUS":
                assert row(4, 20, 5) == [7, 9, 9, 9, 9]
                assert row(9, 20, 196) == row(9, 32, 196)
                assert row(488, 93, 40) == [15] * 40
            else:
                assert 15 in row(8, 5, 230)
                assert row(8, 20, 624) == [9] * 624
                assert row(450, 343, 1) == [1]

        yield Case("frame.original-art." + stem, picture)

    def screen_frame(v):
        g = v.fixture()
        g.Runtime.PicturePage = 0
        v.set_game(g)
        ready(v, v.invoke("DrawScreenFrame"))
        check_edges(v)
        assert all(v.ega.pixel(x, y) == 0 for x in (8, 631) for y in (20, 343))

    def check_edges(v, page=0, stem=None):
        # Original PCX frame at x=4..596, y=3..325, extended to the EGA edges.
        for y in range(350):
            for x in (0, 1, 2, 3, 635, 636, 637, 638, 639):
                white = x < 2 or x >= 638 or y < 2 or y >= 348 or y in (15, 16)
                if stem == "STATUS" and x in (2, 3) and y in (264, 265):
                    white = True
                assert v.ega.pixel(x, y, page) == (15 if white else 7), (stem, x, y)
        for y in (*range(4), *range(13, 19), *range(346, 350)):
            for x in range(4, 635):
                white = y < 2 or y >= 348 or y in (15, 16)
                color = 15 if white else 7
                if stem in ("TOWN", "CHARM", "STATUS") and x in (531, 532) and y in (17, 18, 346, 347):
                    color = 15
                if stem == "STATUS" and x in (200, 201) and y in (17, 18):
                    color = 15
                if stem == "TITL" and (x, y) == (4, 18):
                    color = 0
                assert v.ega.pixel(x, y, page) == color, (stem, x, y)

    yield Case("frame.full-ega", screen_frame)

    def video_pool(v):
        v.fixture()
        def call(name, *args):
            return ready(v, v.invoke(name, *args))

        for i, plane in enumerate(v.ega.planes):
            plane[:28000] = bytes((j + i) % 251 for j in range(28000))
            plane[28000:29856] = b"B" * 1856
            plane[32768:60768] = b"P" * 28000
        before = [bytes(p) for p in v.ega.planes]
        assert not call("CopyVideo", 0, False, 0)
        assert not call("CopyVideo", 4, False, 0)
        assert not call("SaveVideo", 1, 0, 1, 1)
        call("FreeVideo", 1)
        for start, w, h in [(79, 2, 1), (27920, 1, 2), (0, 80, 60), (0, 0, 1)]:
            assert not call("SaveVideo", 4, start, w, h)
        assert all(p == q for p, q in zip(v.ega.planes, before))
        # Fill both tails exactly, including the last byte at $FFFF.
        for slot, start, w, h in [(4, 0, 16, 182), (5, 24, 32, 149)]:
            assert call("SaveVideo", slot, start, w, h)
        assert not call("SaveVideo", 7, 0, 1, 1)
        assert not call("CopyVideo", 7, False, 0)
        assert not call("CopyVideo", 5, False, 149)
        for p, q in zip(v.ega.planes, before):
            assert p[:29856] == q[:29856] and p[32768:60768] == q[32768:60768]
            assert p[65535] == q[148 * 80 + 55]
            p[:28000] = bytes(28000)
        call("FreeVideo", 4)
        assert not call("CopyVideo", 4, False, 0)
        assert call("SaveVideo", 7, 0, 16, 182)
        assert call("CopyVideo", 5, False, 1)
        for p, q in zip(v.ega.planes, before):
            want = bytearray(28000)
            for y in range(1, 149):
                start = y * 80 + 24
                want[start:start + 32] = q[start:start + 32]
            assert p[:28000] == want
        assert v.ega.gc[5] == 0

    yield Case("video.allocate-release-and-overflow", video_pool)

    def copy_band(v):
        v.fixture()
        start, buf = 212 * 80 + 65, 29856
        rows = [slice(y, y + 13) for y in range(start, start + 130 * 80, 80)]
        expected = []
        for i, plane in enumerate(v.ega.planes):
            for y, row in enumerate(rows):
                plane[row] = bytes(range(y + i, y + i + 13))
            want = bytearray(plane)
            want[buf:buf + 1690] = b"".join(plane[row] for row in rows)
            expected.append(want)
        for store in (True, False):
            ready(v, v.invoke("CopyBand", start, buf, 13, 130, store))
            assert v.ega.gc[5] == 0
            for plane, want in zip(v.ega.planes, expected):
                assert plane == want
                if store:
                    for row in rows:
                        plane[row] = bytes(13)

    yield Case("panel.copy-band", copy_band)

    def header_colors(v):
        for page, column, x in ((0, 3, 24), (802, 2, 12), (802, 71, 611), (32768, 69, 595)):
            g = v.fixture()
            g.Runtime.PicturePage = page
            g.Runtime.Font[65][:] = bytes([240]) * 8
            v.set_game(g)
            ready(v, v.invoke("DrawColorText", column, 8, 0x4B, v.string_arg("AA")))
            for y in range(5, 13):
                assert [v.ega.pixel(x + i, y, page & 32768) for i in range(16)] == ([11]*4 + [4]*4)*2
        ready(v, v.invoke("DrawHeader", 2, 1, 11, v.string_arg("A")))
        assert v.ega.pixel(20, 5, 32768) == 11
        ready(v, v.invoke("DrawHeader", 69, 1, 15, v.string_arg("AAAAAAA")))
        ready(v, v.invoke("DrawHeader", 69, 5, 15, v.string_arg("A")))
        ready(v, v.invoke("DrawHeader", 2, 0, 15, v.string_arg("")))
        ready(v, v.invoke("DrawHeader", 79, 1, 15, v.string_arg("A")))
        ready(v, v.invoke("DrawHeader", 79, 0, 15, v.string_arg("AA")))
        ready(v, v.invoke("DrawText", False, 3, 40, v.string_arg("")))
        ready(v, v.invoke("DrawHeader", 79, 0, 15, v.string_arg("")))
        for column, x in ((2, 12), (69, 595)):
            for attr in (0x0B, 0x0F, 0x4B, 0xF1, 0x70):
                for p, plane in enumerate(v.ega.planes):
                    plane[400:1040] = bytes([0x55 if p & 1 else 0xAA]) * 640
                g.Runtime.PicturePage = 0
                v.set_game(g)
                ready(v, v.invoke("DrawHeader", column, 2, attr, v.string_arg("AA")))
                for row in range(5, 13):
                    for dx in range(-8, 24):
                        pixel = x + 16 + dx
                        if 0 <= dx < 16:
                            want = attr & 15 if dx % 8 < 4 else attr >> 4
                        else:
                            want = 10 if pixel & 1 else 5
                        assert v.ega.pixel(pixel, row, 0) == want, (column, attr, dx)
                assert v.ega.gc[8] == 255 and v.ega.gc[3] == v.ega.gc[1] == 0
        ready(v, v.invoke("MaskedGlyphs", 0, 0, v.string_arg("")))

    yield Case("text.header-colors", header_colors)

    def adventure_header(v):
        g = v.fixture()
        g.Runtime.Font[65][:] = bytes([255]) * 8
        for page, y, offset in [(803, 8, 0), (803, 240, 803), (802, 8, 0), (802, 240, 802), (32768, 8, 32768)]:
            g.Runtime.PicturePage = page
            v.set_game(g)
            ready(v, v.invoke("DrawText", False, 2, y, v.string_arg("AA")))
            at = 80 * (5 if y == 8 else y) + 2 + offset
            assert v.ega.planes[0][at] == 255, (y, at)
            if y == 8:
                assert v.ega.planes[0][at-1] == 15 and v.ega.planes[0][at+1] == 240
            ready(v, v.invoke("ClearRectangle", 16, y, 32, y + 7))
            assert v.ega.planes[0][at] == 0
            if y == 8:
                assert v.ega.planes[0][at-1] == 0

        g.Runtime.PicturePage = 802
        v.set_game(g)
        ready(v, v.invoke("DrawText", False, 64, 8, v.string_arg("AA")))
        assert v.ega.planes[0][5 * 80 + 70] == 255
        g.Runtime.PicturePage = 0
        v.set_game(g)
        ready(v, v.invoke("DrawScreenFrame"))
        g.Runtime.PicturePage = 802
        v.set_game(g)
        ready(v, v.invoke("DrawText", False, 71, 8, v.string_arg("AAA")))
        assert all(v.ega.pixel(x, 5) == 15 for x in range(611, 635))
        check_edges(v)
        ready(v, v.invoke("DrawText", False, 3, 8, v.string_arg("A")))
        ready(v, v.invoke("ClearRectangle", 32, 8, 48, 15))
        g.Runtime.PicturePage = 32768
        v.set_game(g)
        ready(v, v.invoke("DrawText", False, 69, 8, v.string_arg("A")))
        assert v.ega.pixel(595, 5, 32768) == 15
        ready(v, v.invoke("DrawText", False, 3, 8, v.string_arg("A")))

    yield Case("adventure.fixed-header-and-centered-dialog", adventure_header)
    for raw in (False, True):

        def screen(v, raw=raw):
            g = v.fixture()
            name = b"UNIT.PIC"
            g.Runtime.PictureFileName[:] = (
                bytes([len(name)])
                + name
                + bytes(len(g.Runtime.PictureFileName) - len(name) - 1)
            )
            v.set_game(g)
            if raw:
                v.disk["UNIT.PIC"] = b"".join(
                    struct.pack("<H", 28000) + bytes([p + 1]) * 28000 for p in range(4)
                )
            else:
                v.disk["UNIT.PIC"] = (
                    struct.pack("<HBHB", 0x8004, 128, 28000, 0) * 3
                    + struct.pack("<HBHB", 0x8008, 128, 27997, 255)
                    + b"\x03\x04\x05\x06"
                )
            ready(
                v, v.invoke("LoadScreenPicture", instructions=120_000_000, seconds=15)
            )
            for plane in range(4):
                wanted = (
                    bytes([4 - plane]) * 28000
                    if raw
                    else (bytes(28000) if plane else b"\xff" * 27997 + b"\x04\x05\x06")
                )
                assert v.ega.planes[plane][:28000] == wanted

        yield Case(f"screen.raw-{raw}.literal-tail", screen)

    def screen_blocks(v):
        g = v.fixture()
        g.Runtime.PictureFileName[:9] = b"\x08UNIT.PIC"
        g.Runtime.PicturePage = 32768
        v.set_game(g)
        data = bytearray()
        for p in range(4):
            blocks = bytes([127]) + bytes(range(127)) + bytes([138, p, 255, 254])
            blocks += struct.pack("<BHB", 128, 27734, 255) + b"\x02\x00\x03"
            data += struct.pack("<H", 0x8000 | len(blocks)) + blocks
        v.disk["UNIT.PIC"] = bytes(data)
        ready(v, v.invoke("LoadScreenPicture", instructions=120_000_000, seconds=15))
        for p, plane in enumerate(v.ega.planes):
            wanted = bytes(range(127)) + bytes([3 - p]) * 10 + b"\xfe" * 127
            wanted += b"\xff" * 27734 + b"\x00\x03"
            assert plane[32768:60768] == wanted

    yield Case("screen.blocks.back-page", screen_blocks)

    def unsupported_plane(v):
        g = v.fixture()
        name = b"UNIT.PIC"
        g.Runtime.PictureFileName[:] = (
            bytes([len(name)])
            + name
            + bytes(len(g.Runtime.PictureFileName) - len(name) - 1)
        )
        v.set_game(g)
        v.disk["UNIT.PIC"] = (
            struct.pack("<H", 4) + b"\x00" + struct.pack("<H", 27999) + b"\x01"
        ) * 4
        ready(v, v.invoke("LoadScreenPicture"))
        assert 5 not in v.files
        assert not any(any(plane[:28000]) for plane in v.ega.planes)

    yield Case("B018.unsupported-plane-closes-file", unsupported_plane)
    for mask in (1, 2, 4, 8):

        def masked(v, mask=mask):
            g = v.fixture()
            v.cpu.mem_write(linear(g.Runtime.PictureBanks[0]), bytes(2880))
            for plane in v.ega.planes:
                plane[:] = b"\x55" * 65536
            ready(v, v.invoke("DrawMaskedTile", 802, 0, mask))
            for p in range(4):
                for y in range(60):
                    assert (
                        v.ega.planes[p][802 + y * 80 : 814 + y * 80]
                        == bytes([255 if mask & (1 << p) else 85]) * 12
                    )

        yield Case(f"masked-tile.plane-{mask}", masked)
    def battle_units(v):
        g = v.fixture()
        g.Runtime.PicturePage = 803
        v.set_game(g)
        v.cpu.mem_write(linear(g.Runtime.PictureBanks[0]), bytes(2880) + b"\xff" * 2880)
        ready(v, v.invoke("DrawTile", 1761, 0, 1))
        assert v.ega.pixel(32, 32) == v.ega.pixel(127, 91) == 15
        assert v.ega.pixel(8, 22) == 0
        ready(v, v.invoke("DrawMaskedTile", 21021, 0, 8))
        assert v.ega.pixel(512, 272) == v.ega.pixel(607, 331) == 8

    yield Case("battle.unit-and-impact-offsets", battle_units)

    def tile_bands(v):
        g = v.fixture()
        g.Runtime.PicturePage = 803
        v.set_game(g)
        # Each row has transparent, opaque and mixed words. Vary both images across bands.
        bg = bytes((37 * i + 11) & 255 for i in range(2880))
        fg = bytearray((13 * i + 17) & 255 for i in range(2880))
        for p in range(4):
            for row in range(60):
                start = p * 720 + row * 12
                fg[start:start + 4] = bytes([255 if p % 2 == 0 else 0] * 2 + [0, 255])
        v.cpu.mem_write(linear(g.Runtime.PictureBanks[0]), bg + bytes(fg))
        ready(v, v.invoke("DrawTile", 1761, 0, 1))
        for i in range(720):
            transparent = fg[i] & ~fg[720 + i] & fg[1440 + i] & ~fg[2160 + i]
            dest = 1761 + 803 + (i // 12) * 80 + i % 12
            for p in range(4):
                at = p * 720 + i
                expected = (bg[at] & transparent) | (fg[at] & ~transparent)
                assert v.ega.planes[3 - p][dest] == expected, (i, p)

    yield Case("tile.transparent-opaque-mixed-bands", tile_bands)

    def tile_origins(v):
        g = v.fixture()
        v.cpu.mem_write(linear(g.Runtime.PictureBanks[0]), bytes(2880) + bytes([255]) * 2880)
        for origin, x, y, page in [(802, 216, 152, 0), (32768, 216, 152, 32768)]:
            g.Runtime.PicturePage = origin
            v.set_game(g)
            ready(v, v.invoke("DrawTile", (y * 80 + x // 8) - (origin & 32767), 0, 1))
            assert v.ega.pixel(x, y, page) == v.ega.pixel(x + 95, y + 59, page) == 15
            assert v.ega.pixel(x - 1, y, page) == 0

    yield Case("tile.field-and-back-page-origins", tile_origins)

    for back in range(16):
        def palette(v, back=back):
            g = v.fixture()
            glyph = bytes((128, 64, 32, 16, 8, 4, 2, 1))
            g.Runtime.Font[49][:] = glyph
            g.Runtime.Font[32][:] = bytes(8)
            v.set_game(g)
            text = v.string_arg("1 1")
            ready(v, v.invoke("DrawColorText", 2, 74, 0, v.string_arg("")))
            for page in (0, 32768):
                g.Runtime.PicturePage = page
                v.set_game(g)
                for ink in range(16):
                    ready(v, v.invoke("DrawColorText", 2, 74, back * 16 + ink, text))
                    assert v.ega.seq[2] == 15
                    for index, plane in enumerate(v.ega.planes):
                        bg = 255 if back & (1 << index) else 0
                        for row, bits in enumerate(glyph):
                            offset = page + (74 + row) * 80 + 2
                            expected = (bits if ink & (1 << index) else 0) | (bg & ~bits)
                            assert plane[offset:offset + 4] == bytes([expected, bg, expected, 0])
        yield Case(f"text.palette.background-{back}", palette)

    def disabled_text(v):
        g = v.fixture()
        glyph = bytes((128, 64, 32, 16, 8, 4, 2, 1))
        g.Runtime.Font[65][:] = glyph
        v.set_game(g)
        ready(v, v.invoke("DrawDisabledText", 2, 3, v.string_arg("AA")))
        for index, plane in enumerate(v.ega.planes):
            for row, bits in enumerate(glyph):
                offset = (3 + row) * 80 + 2
                assert plane[offset:offset + 2] == bytes([bits if index < 3 else 0]) * 2
        assert v.ega.gc[1] == 0

    yield Case("text.disabled.light-gray", disabled_text)
    for highlighted in (False, True):

        def text(v, highlighted=highlighted):
            g = v.fixture()
            g.Runtime.Font[65][:] = bytes((128, 64, 32, 16, 8, 4, 2, 1))
            v.set_game(g)
            ready(v, v.invoke("DrawText", highlighted, 2, 3, v.string_arg("AA")))
            for plane in range(4):
                for row in range(8):
                    for col in (2, 3):
                        assert v.ega.planes[plane][(3 + row) * 80 + col] == (
                            255 if highlighted and plane == 2 else 128 >> row
                        )

        yield Case(f"text.glyph.highlighted-{highlighted}", text)
    for mask in range(16):

        def planes(v, mask=mask):
            g = v.fixture()
            source = b"".join(bytes([31 * (p + 1)]) * 720 for p in range(4))
            v.cpu.mem_write(linear(g.Runtime.PictureBanks[0]), source)
            for p in v.ega.planes:
                p[:] = b"\xff" * 65536
            ready(v, v.invoke("DrawPicturePlanes", 802, 0, mask))
            for plane in range(4):
                assert (
                    v.ega.planes[plane][802:814]
                    == bytes([31 * (4 - plane) if mask & (1 << plane) else 255]) * 12
                )
            ready(v, v.invoke("ClearPicturePlanes", 802, mask))
            for plane in range(4):
                assert (
                    v.ega.planes[plane][802:814]
                    == bytes([0 if mask & (1 << plane) else 255]) * 12
                )

        yield Case(f"planes.select-mask-{mask}", planes)

    def transparent(v):
        g = v.fixture()
        address = linear(g.Runtime.PictureBanks[0])
        terrain = b"".join(
            bytes([255 if 4 & (1 << (3 - p)) else 0]) * 720 for p in range(4)
        )
        sprite = bytearray(2880)
        for p in range(4):
            for y in range(60):
                for x in range(96):
                    if (x % 16) & (1 << (3 - p)):
                        sprite[p * 720 + y * 12 + x // 8] |= 128 >> (x % 8)
        v.cpu.mem_write(address, terrain + bytes(sprite))
        ready(v, v.invoke("DrawTile", 802, 0, 1))
        for y in range(10, 70):
            for x in range(16, 112):
                color = (x - 16) % 16
                assert v.ega.pixel(x, y) == (4 if color == 10 else color), (
                    x,
                    y,
                    v.ega.pixel(x, y),
                )

    yield Case("tile.transparent-color-ten", transparent)
    for color in range(16):
        for coordinates in (
            (1, 1, 3, 1),
            (1, 1, 1, 3),
            (7, 2, 9, 2),
            (19, 3, 2, 3),
            (4, 5, 4, 2),
            (8, 1, 8, 1),
            (8, 2, 17, 2),
        ):

            def line(v, color=color, coordinates=coordinates):
                v.fixture()
                for plane in v.ega.planes:
                    plane[:] = b"\xff" * 65536
                ready(v, v.invoke("DrawLine", *coordinates, color))
                x1, y1, x2, y2 = coordinates
                x1, x2 = sorted((x1, x2))
                y1, y2 = sorted((y1, y2))
                for y in range(max(0, y1 - 1), y2 + 2):
                    for x in range(max(0, x1 - 1), x2 + 2):
                        wanted = color if x1 <= x <= x2 and y1 <= y <= y2 else 15
                        assert v.ega.pixel(x, y) == wanted, (
                            coordinates,
                            color,
                            x,
                            y,
                            wanted,
                            v.ega.pixel(x, y),
                        )

            yield Case(f"line.{color}." + ".".join(map(str, coordinates)), line)
    for width in (0, 1, 15, 16, 17, 31, 32, 48):

        def clear(v, width=width):
            v.fixture()
            for plane in v.ega.planes:
                plane[:] = b"\xff" * 65536
            ready(v, v.invoke("ClearRectangle", 8, 2, 8 + width, 4))
            end = 8 + (width // 16) * 16
            for y in range(1, 6):
                for x in range(0, 64):
                    assert v.ega.pixel(x, y) == (
                        0 if 2 <= y <= 4 and 8 <= x < end else 15
                    )

        yield Case(f"clear.quantized-width.{width}", clear)
    def grass_strip(v):
        g = v.fixture()
        source = bytes(i % 251 for i in range(2880))
        v.cpu.mem_write(linear(g.Runtime.PictureBanks[0]), source)
        destination = 22 * 80 + 73
        expected = [bytearray(plane) for plane in v.ega.planes]
        for p in range(4):
            for y in range(60):
                expected[3 - p][destination + y * 80] = source[p * 720 + y * 12]
        ready(v, v.invoke("DrawGrassStrip", destination))
        for plane, wanted in zip(v.ega.planes, expected):
            assert plane == wanted

    yield Case("grass-strip.first-eight-pixels", grass_strip)

    for picture in (0, 1, 15, 16, 96, 160, 224):

        def portrait(v, picture=picture):
            g = v.fixture()
            bank = picture >> 4
            index = picture & 15
            address = linear(g.Runtime.PictureBanks[bank]) + index * 2880
            source = b"".join(bytes([31 * (i + 1)]) * 720 for i in range(4))
            v.cpu.mem_write(address, source)
            ready(v, v.invoke("DrawPictureTile", 802, picture))
            for p in range(4):
                for y in range(60):
                    assert (
                        v.ega.planes[3 - p][802 + y * 80 : 814 + y * 80]
                        == bytes([31 * (p + 1)]) * 12
                    )

        yield Case(f"portrait.{picture}", portrait)
    for picture in (0, 1, 15, 16, 96):

        def mirror(v, picture=picture):
            g = v.fixture()
            address = (
                linear(g.Runtime.PictureBanks[picture >> 4]) + (picture & 15) * 2880
            )
            raw = bytes(i % 256 for i in range(2880))
            v.cpu.mem_write(address, raw)
            ready(v, v.invoke("MirrorTileArt", picture))
            expected = b"".join(
                bytes(int(f"{b:08b}"[::-1], 2) for b in raw[i : i + 12][::-1])
                for i in range(0, 2880, 12)
            )
            assert v.read(address, 2880) == expected
            ready(v, v.invoke("MirrorTileArt", picture))
            assert v.read(address, 2880) == raw

        yield Case(f"mirror.involution.{picture}", mirror)
    for packet in range(5):

        def store(v, packet=packet):
            g = v.fixture()
            text = b"ARMY5.PIC"
            g.Runtime.ReservePictureFileName[:] = (
                bytes([len(text)])
                + text
                + bytes(len(g.Runtime.ReservePictureFileName) - len(text) - 1)
            )
            v.set_game(g)
            v.disk["ARMY5.PIC"] = b"\xaa" * 43200
            source = bytearray(i % 251 for i in range(8640))
            address = linear(g.Runtime.PictureBanks[10])
            v.cpu.mem_write(address, bytes(source))
            source[2160:2880] = bytes(720)
            ready(v, v.invoke("StoreMutantFrames", packet, 0))
            expected = (
                b"\xaa" * (packet * 8640)
                + bytes(source)
                + b"\xaa" * ((4 - packet) * 8640)
            )
            assert v.disk["ARMY5.PIC"] == expected

        yield Case(f"store-mutant.packet.{packet}", store)
