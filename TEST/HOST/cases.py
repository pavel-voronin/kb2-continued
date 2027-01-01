"""Unit cases. Expected behaviour is asserted independently of coverage."""

from dataclasses import dataclass
import ctypes as C
import struct
from runtime import linear, Creature, Battle, INDEX


@dataclass
class Case:
    name: str
    run: object
    identity: str = ""


def ready(vm, result):
    assert result[1] == {"kind": "ready"}, result
    return result[0]


def call_music_handler(vm, handler, ticks=None):
    # Run the installed far callback at real-mode addresses. An IRQ handler
    # expects FLAGS as well as CS:IP, whereas ExitProc returns with RETF.
    saved = {name: vm.r(name) for name in ("cs", "ip", "ax", "cx")}
    await_unit_host = bytes.fromhex("b8 40 f1 cd f0")
    if ticks is None:
        call = bytes.fromhex("2e ff 1e 0a 00")
    else:
        call = b"\xb9" + struct.pack("<H", ticks) + bytes.fromhex(
            "9c fa 2e ff 1e 11 00 e2 f7"
        )
    thunk = call + await_unit_host + handler
    vm.cpu.mem_write(0x700, thunk)
    vm.cpu.ctl_remove_cache(0x700, 0x700 + len(thunk))
    vm.w("cs", 0x70)
    vm.w("ip", 0)
    try:
        assert vm.execute(instructions=40_000_000, seconds=45) == {"kind": "ready"}
    finally:
        for name, value in saved.items():
            vm.w(name, value)


def music_cases():
    from config import ROOT, WORK

    master = (ROOT / "SRC/MUSIC/RAVNOLES.VGM").read_bytes()
    filename = "RAVNOLES.MUS"
    packed = (WORK / "UNIT/ASSETS/DIST/MUSIC" / filename).read_bytes()
    irq0 = 8 * 4
    for name, payload in (
        ("short-read", packed[:128]),
        ("truncated-literal", packed[:765] + bytes(3839) + b"\xff"),
        ("unsupported-command", b"\x67" * 765 + packed[765:]),
        ("no-adlib", packed),
    ):
        def rejected(v, payload=payload):
            v.fixture()
            v.disk[filename] = payload
            old_vector = v.read(irq0, 4)
            ready(v, v.invoke("SyncMusic"))
            assert v.read(irq0, 4) == old_vector
            assert not any(p == 0x40 for p, _, _ in v.ega.port_log)
            assert not v.files

        yield Case("sync." + name, rejected)

    for function in (0x3F, 0x3E):
        def io_failure(v, function=function):
            v.fixture()
            v.disk[filename] = packed

            def fail(vm, command):
                if command != function:
                    return False
                if command == 0x3E:
                    vm.files.pop(vm.r("bx"))
                vm.w("ax", 5)
                vm.carry(True)
                return True

            ready(v, v.invoke("SyncMusic", responses={"DOS21": fail}))
            assert not v.ega.port_log
            assert not v.files

        yield Case(f"sync.io-error-{function:x}", io_failure)

    def low_memory(v):
        v.fixture()
        symbols = {name: address for address, name in v.symbols}
        v.cpu.mem_write(symbols["HeapEnd"], v.read(symbols["HeapPtr"], 4))
        assert v.support(65533) == 0
        v.disk[filename] = packed
        ready(v, v.invoke("SyncMusic"))
        assert not v.ega.port_log
        assert not v.files

    yield Case("sync.insufficient-memory", low_memory)

    entry = (ROOT / "SRC/MUSIC/BATENTRY.VGM").read_bytes()
    battle = (ROOT / "SRC/MUSIC/ZASTAVA.VGM").read_bytes()
    combat = (WORK / "UNIT/ASSETS/DIST/MUSIC/ZASTAVA.MUS").read_bytes()

    town = (ROOT / "SRC/MUSIC/TOWN.VGM").read_bytes()
    city = (WORK / "UNIT/ASSETS/DIST/MUSIC/TOWN.MUS").read_bytes()

    def install_bios_timer(v):
        old_vector = struct.pack("<HH", 0, 0x74)
        v.cpu.mem_write(irq0, old_vector)
        # Stand-in for the chain target. A separate output identifies BIOS ticks.
        v.cpu.mem_write(0x740, bytes.fromhex("e6 70 cf"))
        return old_vector

    def opl_status(v, opl3=False):
        signature = 0 if opl3 else 6

        def read(port):
            if port != 0x388:
                return 0
            armed = v.ega.port_log[-1:] == [(0x389, 1, 0x21)]
            return signature | (0xC0 if armed else 0)

        return read

    def speaker(v):
        v.fixture()
        ready(v, v.invoke("PlayTone", 6, 3000))
        ready(v, v.invoke("EndTone"))
        assert v.effects == [("delay", 1), ("sound", 3000), ("no-sound", 0)]
        assert not any(p in (0x38A, 0x38B) for p, _, _ in v.ega.port_log)
        v.ega.port_log.clear()
        for cue, frequency in [(8, 200), (9, 600), (10, 10)]:
            v.effects.clear()
            ready(v, v.invoke("PlayTone", cue, frequency))
            ready(v, v.invoke("EndTone"))
            assert v.effects == [("sound", frequency), ("no-sound", 0)]
        v.effects.clear()
        ready(v, v.invoke("PlayTone", 5, 0))
        assert v.effects == [
            event for hz in range(500, 9, -1)
            for event in (("sound", hz), ("delay", 2), ("no-sound", 0))
        ]

        v.effects.clear()
        ready(v, v.invoke("PlayTone", 5, 0, keys=[13]))
        assert not v.effects and v.keys.popleft() == 13
        assert not v.ega.port_log  # No repeated probes or FM writes.

    yield Case("effects.speaker", speaker)

    def map_boundary(v):
        v.fixture()
        # Put the map's channel 7 reset during the step. Fill the remaining
        # commands with waits that preserve the original size and duration.
        remaining = len(packed) - 765 - 2
        wait, extra = divmod(struct.unpack_from("<I", master, 0x20)[0] - 150, remaining)
        commands = b"\x61\x96\x00\x5a\xb7\x00" + struct.pack("<BHBH", 0x61, wait, 0x61, wait+1)
        stream = bytes([0, 1]) + bytes([2]) * (remaining-extra) + bytes([3]) * extra
        v.disk[filename] = commands.ljust(765, b"\0") + stream
        install_bios_timer(v)
        original = v.port_input
        v.port_input = opl_status(v)
        try:
            ready(v, v.invoke("SyncMusic"))
            ready(v, v.invoke("PlayTone", 9, 600))
            v.ega.port_log.clear()
            call_music_handler(v, v.read(irq0, 4), 1)
            assert not any(p == 0x388 for p, _, _ in v.ega.port_log)
            ready(v, v.invoke("EndTone"))
        finally:
            v.port_input = original

    yield Case("effects.map-boundary", map_boundary)

    for opl3 in (False, True):
        def effects(v, opl3=opl3):
            v.fixture()
            v.disk[filename] = packed
            v.disk["ZASTAVA.MUS"] = combat
            install_bios_timer(v)
            original = v.port_input
            base = 0x38A if opl3 else 0x388
            log = v.ega.port_log

            def regs(port):
                data = [x for p, _, x in log if p in (port, port+1)]
                return list(zip(data[::2], data[1::2]))

            def tone(cue, hz, count):
                log.clear()
                ready(v, v.invoke("PlayTone", cue, hz))
                keys = [r for r, x in regs(base) if 0xB0 <= r <= 0xB8 and x & 32]
                assert len(keys) == count, (cue, keys)
                assert not regs(0x388 if opl3 else 0x38A)
                return keys

            v.port_input = opl_status(v, opl3)
            try:
                ready(v, v.invoke("SyncMusic"))
                assert ((5, 1) in regs(0x38A)) == opl3
                if opl3:
                    assert all(x & 48 == 48 for r, x in regs(0x388) if 0xC0 <= r <= 0xC8)
                timer = v.read(irq0, 4)
                # Unknown cue and unsupported note must leave both banks alone.
                for cue in (11, 0):
                    tone(cue, 0, 0)
                    assert not log
                step = tone(9, 600, 3)
                assert step == ([176, 177, 178] if opl3 else [181, 182, 183])
                log.clear()
                call_music_handler(v, timer, 240)
                assert regs(0x388)
                log.clear()
                ready(v, v.invoke("EndTone"))
                assert regs(base) == [(key, 0) for key in step]
                for cue, notes in [
                    (0, [(524, 4), (660, 4), (784, 4), (1048, 4), (1168, 4), (1320, 3)]),
                    (1, [(500, 4)]), (2, [(392, 7), (440, 6), (330, 7), (262, 7)]),
                    (3, [(50, 3), (2500, 3)]), (4, [(65535, 6)]), (5, [(0, 8)]),
                    (7, [(220, 7), (175, 7)]), (8, [(200, 7)]),
                ]:
                    for hz, count in notes:
                        tone(cue, hz, count)
                    if cue == 5:
                        ready(v, v.invoke("EndTone"))
                        v.keys.append(13)
                        tone(5, 0, 8)
                        assert v.keys.popleft() == 13
                    if cue == 2:
                        log.clear()
                        call_music_handler(v, timer, 240)
                        assert bool(regs(0x388)) == opl3
                        assert sum(p == 0x70 for p, _, _ in log) == 15
                    ready(v, v.invoke("EndTone"))
                log.clear()
                call_music_handler(v, timer, 240)
                assert regs(0x388)  # The score resumed on OPL2.
                ready(v, v.invoke("SetBattleMusic", 1))
                call_music_handler(v, timer, 520)  # Voice 8 is busy in the entry.
                for cue, hz in [(6, 3000), (10, 10)]:
                    keys = tone(cue, hz, int(cue != 10))
                    if cue == 10:
                        keys = tone(10, 20, 1)
                        assert tone(10, 140, 1) == keys
                    log.clear()
                    call_music_handler(v, timer, 750)
                    assert regs(0x388)
                    assert not regs(0x38A)
                    if not opl3:
                        assert keys[0] not in dict(regs(0x388))
                    ready(v, v.invoke("EndTone"))
                    assert v.read(irq0, 4) == timer
                assert not any(name == "sound" for name, _ in v.effects)
            finally:
                v.port_input = original

        yield Case("effects.opl" + ("3" if opl3 else "2"), effects, (packed + combat).hex())

    def transitions(v):
        g = v.fixture()
        v.disk[filename] = packed
        v.disk["ZASTAVA.MUS"] = combat
        v.disk["TOWN.MUS"] = city
        old_vector = install_bios_timer(v)
        original_input = v.port_input
        v.port_input = opl_status(v)

        def writes():
            return bytes(x for port, _, x in v.ega.port_log if port in (0x388, 0x389))

        try:
            ready(v, v.invoke("SyncMusic"))
            timer = v.read(irq0, 4)

            def advance(count):
                v.ega.port_log.clear()
                call_music_handler(v, timer, count)
                return writes()

            # Compare both returns with the same uninterrupted map performance.
            registers = {}
            def map_state(data):
                registers.update(zip(data[::2], data[1::2]))
                return {r: value for r, value in registers.items()
                        if 0x20 <= r and not 0xB5 <= r <= 0xBD}

            before_battle = map_state(writes()[12:] + advance(1234))
            middle = advance(765)
            before_town = map_state(middle)
            after = advance(890)
            assert middle and after
            g.Runtime.MusicDisabled = True
            v.set_game(g)
            ready(v, v.invoke("SyncMusic"))
            g.Runtime.MusicDisabled = False
            v.set_game(g)
            ready(v, v.invoke("SyncMusic"))
            advance(1234)

            def check_return(expected):
                data = writes()[9 * 6:]
                restored = dict(zip(data[::2], data[1::2]))
                assert all(restored.get(r) == value for r, value in expected.items()), "map voice state"

            v.ega.port_log.clear()
            ready(v, v.invoke("SetBattleMusic", 1))
            timer = v.read(irq0, 4)
            assert timer != old_vector
            # Skip the map shutdown (card detection is cached).
            start = writes()[9 * 6:]
            def opl_events(track):
                return bytes(
                    x for i in range(128, len(track) - 1, 3) if track[i] == 0x5A
                    for x in track[i+1:i+3]
                )

            def opening(track):
                wait = next(i for i in range(128, len(track), 3) if track[i] == 0x61)
                return opl_events(track)[:(wait - 128) // 3 * 2]

            def ticks(samples):
                return (samples * 1193182 + 44100 * 4096 - 1) // (44100 * 4096)

            assert start == opening(entry)
            loop_start = opening(battle)
            assert loop_start != start
            boundary = ticks(101769)
            v.ega.port_log.clear()
            call_music_handler(v, timer, boundary - 1)
            assert start + writes() == opl_events(entry)
            v.ega.port_log.clear()
            call_music_handler(v, timer, 1)
            assert writes() == loop_start
            call_music_handler(v, timer, ticks(101769 + 2646000) - boundary - 1)
            assert writes() == opl_events(battle)
            v.ega.port_log.clear()
            call_music_handler(v, timer, 1)
            assert writes() == loop_start
            v.ega.port_log.clear()
            ready(v, v.invoke("SetBattleMusic", 0))
            check_return(before_battle)
            # A battle can end before the entry finishes.
            ready(v, v.invoke("SetBattleMusic", 1))
            v.ega.port_log.clear()
            ready(v, v.invoke("SetBattleMusic", 0))
            check_return(before_battle)
            assert advance(765) == middle
            v.ega.port_log.clear()
            ready(v, v.invoke("SetTownMusic", 1))
            assert writes()[9 * 6:] == opening(town)
            v.ega.port_log.clear()
            call_music_handler(v, timer, ticks(882000) - 1)
            assert opening(town) + writes() == opl_events(town)
            v.ega.port_log.clear()
            call_music_handler(v, timer, 1)
            assert writes() == opening(town)
            v.ega.port_log.clear()
            ready(v, v.invoke("SetTownMusic", 0))
            check_return(before_town)
            assert advance(890) == after
            for island in range(2, 6):
                g.Campaign.Island = island
                v.set_game(g)
                ready(v, v.invoke("SyncMusic"))
                assert v.read(irq0, 4) == old_vector
                v.ega.port_log.clear()
                ready(v, v.invoke("SetBattleMusic", 1))
                assert writes() == start
                g.Runtime.MusicDisabled = True
                v.set_game(g)
                ready(v, v.invoke("SyncMusic"))
                assert v.read(irq0, 4) == old_vector
                g.Runtime.MusicDisabled = False
                v.set_game(g)
                v.ega.port_log.clear()
                ready(v, v.invoke("SyncMusic"))
                assert writes() == loop_start
                ready(v, v.invoke("SetBattleMusic", 0))
                assert v.read(irq0, 4) == old_vector
                v.ega.port_log.clear()
                ready(v, v.invoke("SetTownMusic", 1))
                assert writes() == opening(town)
                ready(v, v.invoke("SetTownMusic", 0))
                assert v.read(irq0, 4) == old_vector
        finally:
            v.port_input = original_input

    yield Case("battle-and-town.music-cycle-and-return", transitions, (entry + battle + combat + packed + town + city).hex())

    def loop(v):
        # Compare all writes and waits, including escaped commands.
        stream = iter(packed[765:])
        decoded = bytearray()
        for code in stream:
            if code == 255:
                decoded.extend(next(stream) for _ in range(3))
            else:
                decoded.extend(packed[3 * code:3 * code + 3])
        assert decoded == master[128:-1]
        g = v.fixture()
        g.Runtime.SoundDisabled = True
        v.set_game(g)
        free = v.support(65533)
        v.disk[filename] = packed
        old_vector = install_bios_timer(v)
        exit_proc = next(address for address, name in v.symbols if name == "ExitProc")
        old_exit = v.read(exit_proc, 4)

        original_input = v.port_input
        v.port_input = opl_status(v)
        try:
            ready(v, v.invoke("SyncMusic"))
            timer = v.read(irq0, 4)
            assert timer != old_vector
            ports = len(v.ega.port_log)
            ready(v, v.invoke("SyncMusic"))
            assert v.read(irq0, 4) == timer
            assert len(v.ega.port_log) == ports
            samples = struct.unpack_from("<I", master, 0x20)[0]
            numerator, denominator = samples * 1193182, 44100 * 4096
            ticks = (numerator + denominator - 1) // denominator
            call_music_handler(v, timer, ticks - 1)
            writes = [
                value for port, _, value in v.ega.port_log if port in (0x388, 0x389)
            ]
            expected = bytes(
                value
                for offset in range(128, len(master) - 1, 3)
                if master[offset] == 0x5A
                for value in master[offset + 1:offset + 3]
            )
            assert bytes(writes[12:]) == expected
            assert sum(port == 0x70 for port, _, _ in v.ega.port_log) == (ticks - 1) // 16
            v.ega.port_log.clear()
            call_music_handler(v, timer, 1)
            writes = [
                value for port, _, value in v.ega.port_log if port in (0x388, 0x389)
            ]
            first_wait = next(offset for offset in range(128, len(master), 3)
                              if master[offset] == 0x61)
            assert bytes(writes) == expected[:(first_wait - 128) // 3 * 2]
            assert v.support(65533) < free
            g.Campaign.Island = 2
            v.set_game(g)
            ready(v, v.invoke("SyncMusic"))
            assert v.read(irq0, 4) == old_vector
            assert v.read(exit_proc, 4) == old_exit
            assert v.support(65533) == free
            g.Campaign.Island = 1
            v.set_game(g)
            ready(v, v.invoke("SyncMusic"))
            assert v.read(irq0, 4) == timer
            v.ega.port_log.clear()
            call_music_handler(v, v.read(exit_proc, 4))
            assert v.read(irq0, 4) == old_vector
            assert v.read(exit_proc, 4) == old_exit
            assert [value for port, _, value in v.ega.port_log if port == 0x40] == [0, 0]
            v.ega.port_log.clear()
            call_music_handler(v, timer, 1)
            assert [port for port, _, _ in v.ega.port_log] == [0x70]
            g.Runtime.MusicDisabled = True
            v.set_game(g)
            ready(v, v.invoke("SyncMusic"))
        finally:
            v.port_input = original_input

    yield Case("irq.vgm-cycle-and-dos-teardown", loop, (master + packed).hex())


def cases(module):
    if module == "KBVET":
        def training(v):
            g = v.fixture()
            for i in (0, 4, 9):
                g.Campaign.Army[i].Species = i
                g.Campaign.Army[i].Count = 2
            v.set_game(g)
            assert ready(v, v.invoke("Recruits")) == 529
            assert {ready(v, v.invoke("TrainVeterans")) for _ in range(3)} == {0, 4, 9}
            assert ready(v, v.invoke("TrainVeterans")) == 100
            ready(v, v.invoke("MoveVeteran", 9, 8))
            assert v.game().Veterans.Player == 273
            assert ready(v, v.invoke("TroopPower", 506, False)) == 506
            assert ready(v, v.invoke("TroopPower", 506, True)) == 607
            ready(v, v.invoke("SetVeteran", v.alloc(bytes(1)), 3, 1))
        yield Case("training.once-per-slot", training)

        def controlled_count(v):
            g = v.fixture()
            for base, bonus, limit in ((1000, 0, 500), (2500, 0, 1250), (131000, 72, 65535)):
                g.Campaign.Leadership, g.Campaign.LeadershipBonus = base, bonus
                v.set_game(g)
                assert ready(v, v.invoke("ControlledCount", 0)) == limit
        yield Case("army.control-limit", controlled_count)

        def restore_stack(v):
            g = v.fixture()
            g.Campaign.Flags.ArmyAvailable = False
            g.Veterans.Player = 1 << 9
            v.set_game(g)
            ready(v, v.invoke("NewArmyStack", 9, 10, 23))
            after = v.game()
            assert after.Campaign.Flags.ArmyAvailable and not after.Veterans.Player
            stack = after.Campaign.Army[9]
            assert (stack.Species, stack.Count) == (10, 23)
            overflow = v.alloc(bytes(stack))
            ready(v, v.invoke("ClearArmySlot", 9))
            ready(v, v.invoke("RestoreArmyStack", 4, overflow, True))
            after = v.game()
            assert bytes(after.Campaign.Army[4]) == bytes(stack)
            assert after.Veterans.Player == 1 << 4
            assert v.read(linear(overflow), 1)[0] == 100
        yield Case("army.new-and-restored-stack", restore_stack)
    if module == "KBARMY":
        def overview(v):
            g = v.fixture()
            g.Campaign.Flags.ArmyAvailable = True
            g.Campaign.Army[0].Species = 10
            g.Campaign.Army[0].Count = 23
            g.Veterans.Player = 1
            v.set_game(g)
            ready(v, v.invoke("ArmyOverview", keys=[27]))
            assert [args[2:] for _, n, args in v.calls if n == "DrawColorText"] == [[11, "ДРУИДЫ"], [11, "Ветераны"], [11, "Удаp  :607"]]
        yield Case("veteran.attack-and-caption", overview)

        def arrange(v):
            g = v.fixture()
            g.Campaign.Flags.ArmyAvailable = True
            g.Veterans.Player = 1
            for i in (0, 1):
                g.Campaign.Army[i].Species = i
                g.Campaign.Army[i].Count = 5
            v.set_game(g)
            ready(v, v.invoke("ArmyOverview", keys=[9, 49, 27, 27]))
            assert v.game().Campaign.Army[5].Species == 0
            assert v.game().Veterans.Player == 32
        yield Case("veteran.reserve", arrange)
    if module == "KBHERO":
        def dismiss(v):
            g = v.fixture()
            g.Veterans.Player = 1
            g.Campaign.Army[0].Species = 10
            g.Campaign.Army[0].Count = 5
            v.set_game(g)
            ready(v, v.invoke("DismissArmy", keys=[49]))
            assert not v.game().Veterans.Player
            assert any(n == "DrawColorText" and a[2:] == [11, "ДРУИДЫ"] for _, n, a in v.calls)
        yield Case("veteran.dismiss", dismiss)
    if module == "KBUI":
        def marked(v):
            v.fixture()
            ready(v, v.invoke("DialogBegin", 9))
            for x, y, text in [(255, 254, "A~bBC~F!"), (75, 253, "~4AB"), (0, 9, "X"),
                               (0, 0, "~~~Z~"), (0, 1, "~0" + "X" * 80)]:
                ready(v, v.invoke("DialogMarkedText", x, y, v.string_arg(text)))
            assert [a for _, n, a in v.calls if n == "DrawColorText"] == [
                [38, 288, 15, "A"], [39, 288, 11, "BC"], [41, 288, 15, "!"],
                [77, 320, 4, "A"], [2, 256, 15, "~~Z~"], [2, 264, 0, "X" * 76]]
            ready(v, v.invoke("DialogMarkedText", 255, 2, v.string_arg("~A" + "Z" * 80)))
            assert v.calls[-1][2] == [2, 272, 10, "Z" * 76]
            ready(v, v.invoke("DrawMarkedText", 77, 314, v.string_arg("^4~C1~b234")))
            assert [a for _, n, a in v.calls[-2:]] == [
                [77, 314, 76, "1"], [78, 314, 75, "23"]]
            ready(v, v.invoke("DrawMarkedText", 0, 16, v.string_arg("~B^4A~-B~2^-C^1D~!E^^^Z^")))
            assert [a for _, n, a in v.calls[-5:]] == [
                [0,16,75,"A"], [1,16,79,"B"], [2,16,2,"C"], [3,16,18,"D"], [4,16,15,"E^^Z^"]]
            before = len(v.calls)
            for x, text in [(0, "~B"), (80, "XX"), (1, "")]:
                ready(v, v.invoke("DrawMarkedText", x, 16, v.string_arg(text)))
            ready(v, v.invoke("DialogMarkedText", 0, 9, v.string_arg("~CA")))
            assert len(v.calls) == before
            ready(v, v.invoke("DialogMarkedText", 0, 2, v.string_arg("~C!")))
            assert v.calls[-1][2] == [2, 272, 12, "!"]
            ready(v, v.invoke("DrawMarkedText", 79, 16, v.string_arg("AB")))
            assert v.calls[-1][2] == [0, 79, 16, "A"]
            ready(v, v.invoke("DialogMarkedText", 255, 1, v.string_arg("OK")))
            assert v.calls[-1][2] == [0, 39, 264, "OK"]
            ready(v, v.invoke("DrawMarkedText", 2, 8, v.string_arg("A~BB")))
            assert [a for _, n, a in v.calls[-2:]] == [[2, 0, 15, "A"], [2, 1, 11, "B"]]
        yield Case("dialog.color-markers", marked)
    if module == "KBBDRAW":
        for tile in (112, 32):
            for mask in (0, 1):
                for lost in (0, 1):
                    def numbers(v, tile=tile, mask=mask, lost=lost):
                        g = v.fixture()
                        g.Runtime.BattleField[0][0] = tile
                        g.Runtime.BattleDistances[0][0] = 150
                        g.Veterans.Player = mask
                        v.set_game(g)
                        v.cpu.mem_write(v.addresses[8][0], bytes([mask]))
                        combat = Battle()
                        combat.Uncontrolled[0] = lost
                        ready(v, v.invoke("DrawCellCount", v.alloc(bytes(combat)), 0, 0))
                        attr = (11 if mask else 15) | (64 if tile == 112 and lost else 0)
                        if attr == 15:
                            assert v.calls[-1][1:] == ("DrawText", [0, 10, 74, "150"])
                        else:
                            assert v.calls[-1][1:] == ("DrawColorText", [10, 74, attr, "150"])
                    yield Case(f"cell.veteran.{tile}.{mask}.{lost}", numbers)
    if module == "KBRANDOM":

        def initialization(v):
            points = {
                p["id"]
                for p in INDEX["points"]
                if p["file"] == "KBRANDOM.PAS" and p["routine"] == "$init"
            }
            assert points and points <= v.boot_hits.keys()
            v.reset()
            v.cpu.mem_write(v.addresses[2][0], struct.pack("<i", 12345))
            ready(v, v.invoke("RandomizeGame"))
            assert v.read(v.addresses[2][0], 4) != struct.pack("<i", 12345)

        yield Case("initialization.clock-seed-enabled", initialization)
    if module == "KBECON":
        for function in ("BuyQuantity", "BuyByteQuantity"):

            def cancelled(v, function=function):
                v.fixture()
                dest = v.alloc(b"\x05\x00")
                stock = v.alloc(b"\x0a\x00")
                ready(v, v.invoke(function, 1, 100, dest, stock, keys=[27]))
                assert (
                    v.read(linear(dest), 2) == b"\x05\x00"
                    and v.read(linear(stock), 2) == b"\x0a\x00"
                )

            yield Case(function + ".cancelled-quantity", cancelled)
    if module == "KBINPUT":

        def char_code(v):
            v.fixture()
            assert ready(v, v.invoke("ReadCharCode", keys=[(72,), 104])) == 0
            assert ready(v, v.invoke("ReadCharCode")) == 104

        yield Case("char-code.consume-only-one-key", char_code)

        def pending_key(v):
            v.fixture()
            v.queue.append((72, 0))
            assert ready(v, v.invoke("BIOSKeyPressed")) == 1
            assert ready(v, v.invoke("BIOSKeyPressed")) == 1
            assert ready(v, v.invoke("ReadScanCode")) == 72
            assert ready(v, v.invoke("BIOSKeyPressed")) == 0

        yield Case("bios.peek-does-not-consume-extended-key", pending_key)
    if module == "KBART":

        def artwork(v):
            v.fixture()
            ready(v, v.invoke("AllocateArtwork"))
            g = v.game()
            blocks = (
                (11, 8640),
                (10, 43200),
                (12, 11520),
                (14, 2880),
                (13, 5760),
                (0, 46800),
                (1, 46800),
                (2, 46800),
                (3, 46800),
                (4, 46800),
                (5, 46800),
            )
            ranges = sorted(
                (linear(g.Runtime.PictureBanks[i]), size) for i, size in blocks
            )
            assert sum(size for _, size in ranges) == 352800
            assert all(a + size <= b for (a, size), (b, _) in zip(ranges, ranges[1:]))
            for alias, bank in ((6, 11), (7, 10), (8, 12)):
                assert g.Runtime.PictureBanks[alias] == g.Runtime.PictureBanks[bank]
            ready(v, v.invoke("ReleaseArtwork"))
            ready(v, v.invoke("AllocateArtwork"))
            assert bytes(v.game().Runtime.PictureBanks) == bytes(g.Runtime.PictureBanks)
            ready(v, v.invoke("ReleaseArtwork"))

        yield Case("artwork.allocate-release-no-overlap", artwork)
    if module == "KBBDRAW":
        def toggle(v):
            v.fixture()
            v.scans.extend([35, 35, 77])
            states = []

            def sync(vm, args):
                states.append(bool(vm.game().Runtime.MusicDisabled))
                return 0

            ready(v, v.invoke("AwaitCellKey", v.alloc(bytes(360)), 0, 0, 15, 0,
                              responses={"SyncMusic": sync}))
            assert states == [True, False]
            assert v.game().Runtime.LastScan == 77

        yield Case("battle.music-key-preserves-command", toggle)
        for x in range(6):
            for y in range(5):

                def find(v, x=x, y=y):
                    g = v.fixture()
                    g.Runtime.BattleField[x][y] = 118
                    v.set_game(g)
                    px = v.alloc(b"\xff")
                    py = v.alloc(b"\xff")
                    ready(v, v.invoke("FindUnitCell", 2, 112, px, py))
                    assert v.read(linear(px), 1) == bytes([x]) and v.read(
                        linear(py), 1
                    ) == bytes([y])

                yield Case(f"find-unit.{x}.{y}", find)
    layouts = {
        "KBTYPES": {
            "TDirection": 2,
            "TPosition": 2,
            "TContract": 2,
            "TRelic": 2,
            "TCreatureDefinition": 18,
            "TCreatureCost": 2,
        },
        "KBBTYPE": {
            "TReserveState": 78,
            "TEnemyAIState": 68,
            "TCombatUnit": 15,
            "TBattleState": 360,
        },
        "KBSTATE": {
            "TGameState": 50620,
            "TCampaignState": 46816,
            "TCampaignFlags": 21814,
        },
        "KBTABLES": {"CreatureDefinitions": 540},
    }
    if module in layouts:
        for typ, size in layouts[module].items():

            def layout(v, typ=typ, size=size):
                v.fixture()
                assert ready(v, v.invoke("SizeOf" + typ)) == size

            yield Case("layout." + typ, layout)
    elif module == "KBECON":
        for gold, cost in (
            (0, 0),
            (0, 1),
            (100, 99),
            (100, 100),
            (100, 101),
            (100, -1),
            (9000, 3000),
            (2999, 3000),
            (2147483647, 2147483647),
            (-1, 0),
        ):

            def payment(v, gold=gold, cost=cost):
                g = v.fixture()
                g.Campaign.Gold = gold
                g.Runtime.PicturePage = 32768
                v.set_game(g)
                result = ready(v, v.invoke("PaymentFailed", cost))
                failed = gold < cost
                assert bool(result) == failed
                assert v.game().Campaign.Gold == (
                    gold if failed else C.c_int32(gold - cost).value
                )
                assert v.game().Runtime.PicturePage == 32768
                assert any(
                    n == ("ShowNotice" if failed else "RefreshGold")
                    for _, n, _ in v.calls
                )

            yield Case(f"payment.{gold}.{cost}", payment)
        for text, expected, accepted in (
            ([49, 50, 8, 51, 13], 13, True),
            ([8, 52, 13], 4, True),
            ([27], 0, False),
            ([13], 0, True),
            ([65, 50, 13], 2, True),
            ([49, 50, 51, 52, 53, 54], 123456, True),
        ):

            def quantity(v, text=text, expected=expected, accepted=accepted):
                v.fixture()
                p = v.alloc(struct.pack("<i", 999))
                result = ready(v, v.invoke("ReadQuantity", p, keys=text))
                assert bool(result) == accepted
                assert struct.unpack("<i", v.read(linear(p), 4))[0] == expected

            yield Case("quantity." + ".".join(map(str, text)), quantity)
        for stock, capacity, wanted, gold, price in (
            (10, 10, 3, 10000, 100),
            (2, 10, 3, 10000, 100),
            (10, 2, 3, 10000, 100),
            (10, 10, 3, 10000, 5000),
            (10, 10, 0, 10000, 100),
            (10, 10, 3, 0, 0),
            (10, 10, 3, 5000, 100),
            (255, 255, 254, 100000, 1),
        ):
            for function, stockfmt in (("BuyQuantity", "H"), ("BuyByteQuantity", "B")):

                def buy(
                    v,
                    stock=stock,
                    capacity=capacity,
                    wanted=wanted,
                    gold=gold,
                    price=price,
                    function=function,
                    stockfmt=stockfmt,
                ):
                    g = v.fixture()
                    g.Campaign.Gold = gold
                    v.set_game(g)
                    destination = v.alloc(struct.pack("<H", 7))
                    supply = v.alloc(struct.pack("<" + stockfmt, stock))
                    ready(
                        v,
                        v.invoke(
                            function,
                            capacity,
                            price,
                            destination,
                            supply,
                            keys=[ord(ch) for ch in str(wanted)] + [13],
                        ),
                    )
                    received = (
                        struct.unpack("<H", v.read(linear(destination), 2))[0] - 7
                    )
                    remaining = struct.unpack(
                        "<" + stockfmt,
                        v.read(
                            linear(supply),
                            C.sizeof(C.c_uint16) if stockfmt == "H" else 1,
                        ),
                    )[0]
                    assert received + remaining == stock
                    if (
                        wanted > min(capacity, stock)
                        or gold > 5000
                        and price * wanted > gold
                    ):
                        assert received == 0
                    else:
                        assert received == wanted
                        if gold > 5000:
                            assert v.game().Campaign.Gold == gold - price * wanted
                        else:
                            assert 0 <= gold - v.game().Campaign.Gold <= price * wanted

                yield Case(
                    f"{function}.{stock}.{capacity}.{wanted}.{gold}.{price}", buy
                )
        for name, gold, price, wanted, seed in (
            ("small-total", 5000, 100, 3, 36),
            ("large-total-accepted", 5000, 3000, 22, 1),
            ("large-total-rejected", 5000, 3000, 22, 36),
            ("above-threshold", 5001, 3000, 22, 1),
        ):

            def hire_price(v, gold=gold, price=price, wanted=wanted, seed=seed):
                g = v.fixture()
                g.Campaign.Gold = gold
                v.set_game(g)
                v.cpu.mem_write(v.addresses[2][0], struct.pack("<I", seed))
                destination = v.alloc(struct.pack("<H", 7))
                stock = v.alloc(struct.pack("<H", 50))

                ready(
                    v,
                    v.invoke(
                        "BuyQuantity", 50, price, destination, stock,
                        keys=[ord(ch) for ch in str(wanted)] + [13],
                    ),
                )

                full_price = price * wanted
                if gold <= 5000:
                    seed = (seed * 134775813 + 1) & 0xffffffff
                    cost = (seed * full_price) >> 32
                else:
                    cost = full_price
                bought = wanted if cost <= gold else 0
                expected_gold = gold - cost if cost <= gold else gold
                assert v.game().Campaign.Gold == expected_gold, (
                    v.game().Campaign.Gold, expected_gold
                )
                assert v.read(linear(destination), 2) == struct.pack("<H", 7 + bought)
                assert v.read(linear(stock), 2) == struct.pack("<H", 50 - bought)
                assert v.read(v.addresses[2][0], 4) == struct.pack("<I", seed)

            yield Case(f"B020.hire-price.{name}", hire_price)
    elif module == "KBSOUND":
        def interrupt(v):
            v.fixture()
            for cue in (0, 1, 2, 3, 7):
                ready(v, v.invoke("PlayCue", cue, keys=[13]))
                assert v.keys.popleft() == 13
                assert not v.effects
                assert v.calls[-1][1] == "EndTone"

        yield Case("effects.skip-without-consuming", interrupt)

    elif module == "KBMUSIC":
        for name, island, disabled, expected_attempts in (
            ("missing-track", 1, False, [r"MUSIC\RAVNOLES.MUS"]),
            ("other-continent", 2, False, []),
            ("music-off", 1, True, []),
        ):
            def sync(v, island=island, disabled=disabled, expected_attempts=expected_attempts):
                g = v.fixture()
                g.Campaign.Island = island
                g.Runtime.MusicDisabled = disabled
                v.set_game(g)
                attempts = []

                def dos_call(vm, function):
                    if function == 0x3D:
                        attempts.append(vm.string(vm.r("ds") * 16 + vm.r("dx")))
                    return False

                v.responses["DOS21"] = dos_call
                ready(v, v.invoke("SyncMusic"))
                ready(v, v.invoke("SyncMusic"))
                assert attempts == expected_attempts
                assert bytes(v.game().Campaign) == bytes(g.Campaign)
                assert not v.effects

            yield Case("sync." + name, sync)
        yield from music_cases()
    elif module == "KBWORLD":

        def discovery(v):
            g = v.fixture()
            C.memset(
                C.addressof(g.Campaign.Flags.Discovery),
                1,
                C.sizeof(g.Campaign.Flags.Discovery),
            )
            v.set_game(g)
            v.cpu.mem_write(v.addresses[9][0], bytes([1]) * 15)
            ready(v, v.invoke("ForgetDiscovery"))
            assert not any(bytes(v.game().Campaign.Flags.Discovery))
            assert v.read(v.addresses[9][0], 15) == bytes(15)

        yield Case("discovery.clear", discovery)

        for actor in (5, 12, 28):
            def occupied(v, actor=actor):
                g = v.fixture()
                seed = (12345 * 134775813 + 1) & 0xffffffff
                x = seed * 65 >> 32
                y = ((seed * 134775813 + 1) & 0xffffffff) * 65 >> 32
                g.Campaign.Hero.X, g.Campaign.Hero.Y = x, y
                v.set_game(g)
                if actor == 5:
                    ready(v, v.invoke("RelocateArmy", 1, 0))
                else:
                    ready(v, v.invoke("PlaceRoamingObject", 1, actor, v.alloc(bytes(2))))
                assert v.game().Campaign.Map[0][x][y] == 0, "actor placed on hero"

            yield Case(f"roamer.no-spawn-on-hero-{actor}", occupied)

        for island in range(1, 6):

            def enter(v, island=island):
                g = v.fixture()
                ready(v, v.invoke("EnterIsland", island))
                assert v.game().Campaign.Island == island
                reset = any(name == "ResetMapView" for _, name, _ in v.calls)
                assert reset == (island != g.Campaign.Island)

            yield Case(f"enter.{island}", enter)

            def place(v, island=island):
                v.fixture()
                p = v.alloc(bytes((0, 0)))
                ready(v, v.invoke("PlaceRoamingObject", island, 12, p))
                x, y = v.read(linear(p), 2)
                assert v.game().Campaign.Map[island - 1][x][y] == 12

            yield Case(f"place.{island}", place)

            def relocate(v, island=island):
                v.fixture()
                ready(v, v.invoke("RelocateArmy", island, 0))
                a = v.game().Campaign.WanderingArmies[island - 1][0]
                assert v.game().Campaign.Map[island - 1][a.X][a.Y] == 5

            yield Case(f"relocate.{island}", relocate)
    elif module == "KBRANDOM":
        for limit in (0, 1, 65534, 65535, 65536, 65537, 65600, 34952000, 2147483647):
            for seed in (0, 1, 31, 12345, -1, 32767, 2147483647, -2147483647):

                def long_random(v, limit=limit, seed=seed):
                    v.fixture()
                    ready(v, v.invoke("UseRandomSeed", seed))
                    expected_seed = (seed * 134775813 + 1) & 0xffffffff
                    assert ready(v, v.invoke("RandomLong", limit)) == (expected_seed * limit) >> 32
                    assert int.from_bytes(v.read(v.addresses[2][0], 4), "little") == expected_seed

                yield Case(f"random-long.{limit}.{seed}", long_random)

        for seed in (0, 1, -1, 12345, 2147483647):

            def setseed(v, seed=seed):
                v.fixture()
                ready(v, v.invoke("UseRandomSeed", seed))
                assert struct.unpack("<i", v.read(v.addresses[2][0], 4))[0] == seed
                ready(v, v.invoke("RandomizeGame"))
                assert struct.unpack("<i", v.read(v.addresses[2][0], 4))[0] == seed

            yield Case(f"fixed.{seed}", setseed)

        def clock(v):
            v.fixture()
            ready(v, v.invoke("UseClockSeed"))
            before = v.read(v.addresses[2][0], 4)
            ready(v, v.invoke("RandomizeGame"))
            assert before == v.read(v.addresses[2][0], 4)

        yield Case("clock.fixed-bios-time", clock)
    elif module == "KBFILES":
        for si, di, size in ((0, 0, 0), (0, 0, 1), (1, 2, 7), (3, 1, 16), (0, 0, 511)):

            def copy(v, si=si, di=di, size=size):
                v.fixture()
                source = v.alloc(bytes(i % 256 for i in range(2048)))
                dest = v.alloc(bytes([255]) * 2048)
                ready(v, v.invoke("CopyRecord", si, di, size, source, dest))
                copied = size // 2 * 2
                assert v.read(linear(dest) + di * size, copied) == v.read(
                    linear(source) + si * size, copied
                )
                if size % 2:
                    assert v.read(linear(dest) + di * size + copied, 1) == b"\xff"
                assert v.read(linear(dest), di * size) == bytes([255]) * (di * size)

            yield Case(f"copy.{si}.{di}.{size}", copy)
        for size in (0, 1, 511, 4096):

            def load(v, size=size):
                v.fixture()
                payload = bytes(i % 251 for i in range(size))
                v.disk["UNIT.BIN"] = payload
                buffer = v.alloc(bytes([255]) * (size + 8))
                name = v.string_arg("UNIT.BIN")
                ready(v, v.invoke("LoadResourceFile", buffer, name))
                assert v.read(linear(buffer), size) == payload
                assert v.read(linear(buffer) + size, 8) == bytes([255]) * 8

            yield Case(f"load.{size}", load)
        for packet in range(5):

            def frames(v, packet=packet):
                v.fixture()
                v.disk["UNIT.PIC"] = b"".join(bytes([i]) * 8640 for i in range(5))
                buffer = v.alloc(bytes(8640))
                name = v.string_arg("UNIT.PIC")
                ready(v, v.invoke("LoadCreatureFrames", packet, buffer, name))
                assert v.read(linear(buffer), 8640) == bytes([packet]) * 8640

            yield Case(f"frames.{packet}", frames)
    elif module == "KBBDMG":
        for species in range(30):
            for hp, damage in (
                (0, 0),
                (100, 0),
                (100, 1),
                (100, 100),
                (100, 101),
                (10000, 65535),
            ):

                def damage_case(v, species=species, hp=hp, damage=damage):
                    v.fixture()
                    defs = (Creature * 30).from_buffer_copy(
                        v.read(v.addresses[1][0], 540)
                    )
                    if species >= 25:
                        defs[species] = defs[0]
                        v.cpu.mem_write(v.addresses[1][0], bytes(defs))
                    p = v.alloc(struct.pack("<i", hp))
                    killed = ready(v, v.invoke("ApplyDamage", species, damage, p))
                    after = struct.unpack("<i", v.read(linear(p), 4))[0]
                    assert after == max(0, hp - damage)
                    defense = defs[species].Defense
                    assert killed == (
                        65535
                        if damage >= hp
                        else (hp + defense - 1) // defense
                        - (after + defense - 1) // defense
                    )

                yield Case(f"damage.{species}.{hp}.{damage}", damage_case)
    elif module == "KBADVENT":
        for mask in range(256):

            def count(v, mask=mask):
                g = v.fixture()
                for i in range(8):
                    g.Campaign.Flags.SpellAvailable[i] = bool(mask & (1 << i))
                v.set_game(g)
                assert ready(v, v.invoke("CountRitualSpells")) == mask.bit_count()

            yield Case(f"ritual-count.{mask}", count)
        for mask in (0, 1, 127, 254, 255):

            def hidden(v, mask=mask):
                g = v.fixture()
                for i in range(8):
                    g.Campaign.Flags.SpellAvailable[i] = bool(mask & (1 << i))
                v.set_game(g)
                ready(v, v.invoke("PlaceHiddenSpell"))
                c = v.game().Campaign
                if mask == 255:
                    assert c.HiddenSpellIsland == 100
                else:
                    assert 1 <= c.HiddenSpellIsland <= 5 and not mask & (
                        1 << c.HiddenSpellEffect
                    )
                    assert (
                        c.Map[c.HiddenSpellIsland - 1][c.HiddenSpellPosition.X][
                            c.HiddenSpellPosition.Y
                        ]
                        == 0
                    )

            yield Case(f"hidden.{mask}", hidden)
        for power in (0, 1, 2, 5, 6, 10, 11, 20, 21, 255):

            def transmute(v, power=power):
                g = v.fixture()
                g.Campaign.MagicPower = power
                # With the fixture seed, tier two draws the same species for slot 7.
                g.Campaign.Dwellings[0][7].Species = 6
                g.Campaign.VisitedDwellings[:] = [255, 1, 2, 4, 8]
                old = bytes(g.Campaign.Dwellings)
                v.set_game(g)
                ready(v, v.invoke("TransmuteDwellings", 1))
                d = v.game().Campaign.Dwellings
                same = sum(1 << i for i, site in enumerate(d[0])
                           if site.Species == g.Campaign.Dwellings[0][i].Species)
                if power == 2:
                    assert same == 128
                assert list(v.game().Campaign.VisitedDwellings) == [same, 1, 2, 4, 8]
                if power < 2:
                    assert bytes(d) == old
                else:
                    assert all(0 <= a.Species <= 24 and a.Count > 0 for a in d[0])
                assert bytes(d)[C.sizeof(d[0]) :] == old[C.sizeof(d[0]) :]

            yield Case(f"dwellings.power.{power}", transmute)
        for grace in (0, 1, 40):

            def roaming(v, grace=grace):
                g = v.fixture()
                g.Campaign.EnemyGrace = grace
                v.set_game(g)
                ready(v, v.invoke("RefreshRoamingArmyArt"))
                call = next(args for _, name, args in v.calls if name == "CopyRecord")
                assert call[2] == 2880

            yield Case(f"army-art.{grace}", roaming)

        def abandon(v):
            g = v.fixture()
            g.Campaign.Flags.ShipOwned = True
            g.Campaign.ShipBackground = 51
            g.Campaign.Map[0][25][25] = 14
            v.set_game(g)
            ready(v, v.invoke("AbandonShip"))
            c = v.game().Campaign
            assert not c.Flags.ShipOwned and c.Map[0][25][25] == 51

        yield Case("abandon-ship", abandon)
        for sailing in (False, True):

            def landing(v, sailing=sailing):
                g = v.fixture()
                g.Runtime.HeroOnShip = sailing
                g.World.GenerationX = 20
                g.World.GenerationY = 21
                v.set_game(g)
                ready(v, v.invoke("EncounterLanding"))
                a = v.game()
                assert (a.Campaign.Hero.X, a.Campaign.Hero.Y) == (20, 21)
                assert not a.Runtime.HeroOnShip
                assert any(name == "PlaceShip" for _, name, _ in v.calls) == sailing

            yield Case(f"landing.{sailing}", landing)
    elif module == "KBGEN":
        for level in range(4):

            def generation(v, level=level):
                from generation import check_island, check_start, world_point

                v.fixture()
                original = []

                def remember_sites(vm):
                    g = vm.game()
                    island = g.World.GenerationIsland - 1
                    if level == 1 and island == 4:
                        assert any(t.X == 60 and t.Y == 42 for t in g.Campaign.Towns[4])
                    original.append([(z.X, z.Y) for z in g.Campaign.Castles[island]])

                v.entry_probes[world_point("PairTowns")] = remember_sites
                v.cpu.mem_write(v.addresses[2][0], struct.pack("<I", 12345 + level))
                ready(v, v.invoke("PrepareCampaign", level))
                ready(
                    v,
                    v.invoke(
                        "GenerateWorld", level, instructions=100_000_000, seconds=25
                    ),
                )
                before = v.game().Campaign
                ready(v, v.invoke("PlaceInitialHero", level))
                c = v.game().Campaign
                assert c.Difficulty == 6 - level and 1 <= c.Island <= 5, (
                    "level",
                    level,
                    c.Difficulty,
                    c.Island,
                )
                for island in range(5):
                    assert len({(x.X, x.Y) for x in c.Castles[island]}) == 5, (
                        "castles",
                        level,
                        island,
                    )
                    assert len({(x.X, x.Y) for x in c.Towns[island]}) == 5, (
                        "towns",
                        level,
                        island,
                    )
                    for castle in c.Castles[island]:
                        assert c.Map[island][castle.X][castle.Y] == 2, (
                            "castle-tile",
                            level,
                            island,
                            castle.X,
                            castle.Y,
                            c.Map[island][castle.X][castle.Y],
                        )
                        assert all(n >= 2 for n in castle.Counts), (
                            "garrison",
                            level,
                            island,
                            list(castle.Counts),
                        )
                    for town in c.Towns[island]:
                        assert c.Map[island][town.X][town.Y] == 7, (
                            "town-tile",
                            level,
                            island,
                            town.X,
                            town.Y,
                        )
                assert len(original) == 5
                for island, sites in enumerate(original):
                    for (x, y), z in zip(sites, c.Castles[island]):
                        assert min(x, y, 65 - x, 65 - y) == min(z.X, z.Y, 65 - z.X, 65 - z.Y)
                if level == 2:
                    # The fourth castle moves along the same ring in Saharia.
                    z = c.Castles[4][3]
                    assert original[4][3] == (34, 14) and (z.X, z.Y) == (24, 14)
                assert 0 <= c.Hero.X < 66 and 0 <= c.Hero.Y < 66
                for island in range(5):
                    check_island(before, island, level)
                check_start(before, c, level)

            yield Case(f"world.level.{level}", generation)
