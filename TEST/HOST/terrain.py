"""Map changes by workers, mountain regrowth and the initial save."""

from cases import Case, ready


def cases(module):
    if module == "KBSTART":
        def new_game(v):
            v.fixture()
            v.scans.extend([28, 28])
            ready(v, v.invoke("StartupMenu"))
            assert [a for _, n, a in v.calls if n == "WriteCampaign"] == [[0]]

        yield Case("startup.before-roamers", new_game)

        def first_load(v):
            g = v.fixture()
            g.Campaign.Map[0][0][0] = 63
            v.set_game(g)
            v.real.update({"PrepareSave", "WriteCampaign", "ReadCampaign"})
            v.scans.extend([28, 28, 28])
            ready(v, v.invoke("StartupMenu"))
            assert "KB2.DAT" in v.disk
            ready(v, v.invoke("StartupMenu"))
            assert bytes(v.game().Campaign.Map) == bytes(g.Campaign.Map)

        yield Case("startup.first-load-keeps-border", first_load)
