"""Pixel and memory oracles for the original assembly drawing routines."""

from cases import Case, ready
from runtime import linear
import struct
import unicorn as uc


def cases(module):
    if module == "KBUI":
        for page, box, bounds in (
            (803, (8, 230, 584, 320), (8, 240, 632, 341)),
            (803, (8, 230, 488, 320), (8, 240, 632, 341)),
            (802, (8, 230, 488, 321), (8, 240, 520, 341)),
            (802, (8, 210, 488, 320), (8, 220, 520, 341)),
            (802, (104, 24, 392, 254), (104, 24, 392, 254)),
            (32768, (8, 230, 488, 320), (8, 230, 488, 320)),
        ):
            def dialog(v, page=page, box=box, bounds=bounds):
                g = v.fixture()
                g.Runtime.PicturePage = page
                v.set_game(g)
                ready(v, v.invoke("DrawDialog", *box))
                assert v.game().Runtime.PicturePage == page
                assert v.calls[0][1:] == ("ClearRectangle", list(bounds)), v.calls[0]
                x, y, end, bottom = bounds
                assert v.calls[2][2][:4] == [x, bottom, end - 1, bottom]
                assert v.calls[4][2][:4] == [end - 1, y, end - 1, bottom]

            yield Case(f"dialog.bounds.{page}.{box}", dialog)

    if module == "KBVIEW":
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

    def adventure_header(v):
        g = v.fixture()
        g.Runtime.Font[65][:] = bytes([255]) * 8
        for page, y, offset in [(803, 8, 0), (803, 240, 803), (802, 8, 0), (802, 240, 802), (32768, 8, 32768)]:
            g.Runtime.PicturePage = page
            v.set_game(g)
            ready(v, v.invoke("DrawText", False, 2, y, v.string_arg("AA")))
            at = 80 * y + 2 + offset
            assert v.ega.planes[0][at] == 255, (y, at)
            ready(v, v.invoke("ClearRectangle", 16, y, 32, y + 7))
            assert v.ega.planes[0][at] == 0

        g.Runtime.PicturePage = 802
        v.set_game(g)
        ready(v, v.invoke("DrawText", False, 64, 8, v.string_arg("AA")))
        assert v.ega.planes[0][8 * 80 + 68] == 255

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
                    (struct.pack("<H", 3) + b"\x00" + struct.pack("<H", 28000)) * 3
                    + struct.pack("<H", 4)
                    + b"\x00"
                    + struct.pack("<H", 27999)
                    + b"\x04"
                )
            ready(
                v, v.invoke("LoadScreenPicture", instructions=120_000_000, seconds=15)
            )
            for plane in range(4):
                wanted = (
                    bytes([4 - plane]) * 28000
                    if raw
                    else bytes(27999) + bytes([4 if plane == 0 else 0])
                )
                assert v.ega.planes[plane][:28000] == wanted

        yield Case(f"screen.raw-{raw}.literal-tail", screen)

    def invalid_file_handle(v):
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
        try:
            v.invoke("LoadScreenPicture", instructions=120_000_000, seconds=15)
        except KeyError as error:
            assert (
                error.args == (0xFF05,)
                and v.r("bx") == 0xFF05
                and v.r("ax") >> 8 == 0x3F
            ), error
            assert 5 in v.files and 0xFF05 not in v.files
        else:
            raise AssertionError("Expected BH to corrupt the next DOS file handle")

    yield Case("B018.literal-tail-corrupts-next-plane-file-handle", invalid_file_handle)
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

    def disabled_text(v):
        g = v.fixture()
        glyph = bytes((128, 64, 32, 16, 8, 4, 2, 1))
        g.Runtime.Font[65][:] = glyph
        v.set_game(g)
        ready(v, v.invoke("DrawDisabledText", 2, 3, v.string_arg("AA")))
        for index, plane in enumerate(v.ega.planes):
            for row, bits in enumerate(glyph):
                offset = (3 + row) * 80 + 2
                assert plane[offset:offset + 2] == bytes([bits if index == 3 else 0]) * 2
        assert v.ega.gc[1] == 0

    yield Case("text.disabled.dark-gray", disabled_text)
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
            raw = bytes(i % 251 for i in range(2880))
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
