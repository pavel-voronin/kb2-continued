unit LapFort;
{$G+,R-,S-,I+,A+}

interface

procedure PrepareFort;
procedure VisitFort;

implementation

uses KBState, KBMusic, KBMotion, KBUI, KBBattle, KBSess, LapState, LapText, LapWorld;

procedure PrepareFort;
begin
  with Game.Campaign.Castles[4, 1] do
  begin
    Species[0] := 5;
    Species[1] := 13;
    Species[2] := 19;
    Species[3] := 21;
    Species[4] := 23;
    if Game.Campaign.Difficulty >= 5 then
    begin
      Counts[0] := 280;
      Counts[1] := 250;
      Counts[2] := 40;
      Counts[3] := 22;
    end
    else
    begin
      Counts[0] := 560;
      Counts[1] := 500;
      Counts[2] := 80;
      Counts[3] := 47;
    end;
    Counts[4] := 1;
  end;
end;

procedure VisitFort;
var
  Slot: byte;
begin
  if Game.World.GenerationY > Game.Campaign.Hero.Y then Exit;
  Lap^.CastleKnown := true;
  if Game.Campaign.Castles[4, 1].Owned then
  begin
    LapPeace;
    Exit;
  end;
  LapChallenge;
  if Game.Runtime.LastScan <> 21 then Exit;
  if not Game.Campaign.Flags.SiegeEngineOwned then
  begin
    ShowNotice(7);
    Exit;
  end;
  if not Game.Campaign.Flags.ArmyAvailable then GameOver;

  EnemyVeterans := Game.Veterans.Castles[4, 1];
  LapAssault := true;
  Battle(@Game.Campaign.Castles[4, 1].Species, @Game.Campaign.Castles[4, 1].Counts, 0);
  Game.Veterans.Castles[4, 1] := EnemyVeterans;
  if Game.Runtime.BattleResult = 2 then DefeatReport
  else
  begin
    with Game.Campaign.Castles[4, 1] do
    begin
      Game.Campaign.Map[4, X, Y] := 18;
      Owned := true;
      FillChar(Species, SizeOf(Species), 100);
      FillChar(Counts, SizeOf(Counts), 0);
    end;
    Game.Veterans.Castles[4, 1] := 0;
    for Slot := 0 to LapHostiles - 1 do RemoveWanderingArmy(4, Slot);
    VictoryReport(1, 2);
    WinLapland;
  end;
  LapAssault := false;
  SyncMusic;
  RestoreControls;
end;

end.
