program LapSave;
{$G+,R-,S-,I+,A+}
{$M 16384,0,655360}

uses KBState, KBStart, KBGen, KBSave, KBTitles, KBArt
  {$IFDEF LAPLAND}, KBLap, LapState, LapWorld, KBHero, KBSess, KBRandom, KBFiles, KBTables, KBMotion{$ENDIF};

procedure Check(Condition: boolean; const Message: string);
var
  F: text;
begin
  if Condition then Exit;
  Assign(F, 'SAVE.ERR');
  Rewrite(F);
  WriteLn(F, Game.Runtime.DataFileName, ' ', Message);
  Close(F);
  Halt(1)
end;

procedure Save(const Name: string);
begin
  Game.Runtime.DataFileName := Name;
  PrepareSave;
  Check(WriteCampaign(true), 'Write failed')
end;

procedure Load(const Name: string);
begin
  Game.Runtime.DataFileName := Name;
  ReadCampaign
end;

procedure Home(HasTitle: boolean);
begin
  with Game.Campaign do
  begin
    Check((Island = 1) and (ArchivedIsland = 1), 'Home island');
    Check((Hero.X = 3) and (Hero.Y = 3) and (Map[1, 3, 3] in [48..63]), 'Home position');
    Check(Game.Runtime.HeroOnShip and Flags.ShipOwned and (ShipIsland = 1), 'Ship');
    Check((ArmyItems[4, 20] = 9) and (KnownArmies[4] = [0, 20]), 'Armies on Alpia');
    Check((Game.Veterans.Castles[4, 2] = 9) and (Game.Veterans.Player = 1), 'Veterans');
    Check(HasNewYearTitle = HasTitle, 'Title at home')
  end
end;

{$IFDEF LAPLAND}
procedure Key(Code: word);
begin
  asm
    mov ah, 5
    mov cx, Code
    int $16
  end
end;

procedure North(Won: boolean);
begin
  with Game.Campaign do
  begin
    Check(InLapland and Lap^.HasChart and (LapWon = Won), 'Visit');
    Check((Island = 4) and (ArchivedIsland = 4), 'North island');
    Check((Hero.X = LapPortX) and (Hero.Y = LapPortY), 'North position');
    Check(not Game.Runtime.HeroOnShip and Flags.ShipOwned and (ShipIsland = 4) and
      (Ship.X = LapSeaX) and (Ship.Y = LapSeaY) and (Map[4, Ship.X, Ship.Y] = 14), 'Port');
    Check((ArmyItems[4, 20] = 0) and (KnownArmies[4] = []), 'North armies');
    Check((Game.Veterans.Castles[4, 2] = 0) and (Game.Veterans.Player = 1), 'North veterans');
    Check(HasNewYearTitle = Won, 'North title')
  end
end;

procedure CheckWeek;
var
  I: byte;
begin
  with Game.Campaign do
  begin
    RemoveWanderingArmy(4, 0);
    Dwellings[4, 0].Count := 0;
    Dwellings[4, 1].Count := 0;
    UseRandomSeed(2);
    Key($1C0D);
    Key($1C0D);
    EventWeek;
    Check(InLapland and (WeeklySpecies = 1), 'Week on the island');
    Check((Dwellings[4, 0].Count = WeeklyDwellingCapacities[1]) and (Dwellings[4, 1].Count = 0), 'Weekly stock');
    Check(WanderingArmies[4, 0].X = 255, 'No new guards');
    for I := 1 to 5 do
      Check(SnowStone(I, Lap^.Stones[I].X, Lap^.Stones[I].Y) = (I <> 4), 'Stone while in the north');
    BeforeLapSave;
    Check(not SnowStone(RitualStoneIsland, RitualStonePosition.X, RitualStonePosition.Y), 'Spirit location');
    Check(Map[RitualStoneIsland, RitualStonePosition.X, RitualStonePosition.Y] = 22, 'Stone after week');
    AfterLapSave
  end
end;

procedure Seasonal;
var
  I, X, Y, Count: byte;
begin
  UseRandomSeed(12345);
  PrepareCampaign(0);
  GenerateWorld(0);
  PlaceInitialHero(0);
  ResetLap;
  SetGraphicsMode(1);
  LoadResourceFile(Game.Runtime.FontPointer, Game.Runtime.FontFileName);
  LoadGameArtwork;
  Game.Runtime.MusicDisabled := true;
  for I := 1 to 5 do
  begin
    Count := 0;
    for X := 2 to 63 do
      for Y := 2 to 63 do
        if SnowStone(I, X, Y) then
        begin
          Check(Game.Campaign.Map[I, X, Y] = 22, 'Reuse existing stone');
          Inc(Count)
        end;
    Check(Count = 1, 'One stone per continent')
  end;
  Save('STONES.DAT');
  Load('STONES.DAT');
  Check(not Lap^.HasChart and not InLapland, 'Save before chart');
  Game.World.GenerationX := Lap^.Stones[1].X;
  Game.World.GenerationY := Lap^.Stones[1].Y;
  Key($1C0D);
  Check(SeasonalVisit(0, false) and Lap^.HasChart, 'Chart');

  { Start the voyage on a ship with all four older save sections. }
  with Game.Campaign do
  begin
    Hero.X := 3;
    Hero.Y := 3;
    ShipIsland := 1;
    ShipBackground := 48;
    Flags.ShipOwned := true;
    Game.Runtime.HeroOnShip := true;
    ArmyItems[4, 20] := 9;
    KnownArmies[4] := [0, 20];
    Game.Veterans.Castles[4, 2] := 9;
    Game.Veterans.Player := 1
  end;
  Save('CHART.DAT');
  Home(false);
  Key($0837);
  SeaVoyage;
  Check(InLapland, 'Voyage');
  LapLanding;
  Save('NORTH.DAT');
  North(false);
  Game.Runtime.DataFileName := 'BAD\SAVE.DAT';
  Check(not WriteCampaign(true), 'Save error not reported');
  North(false);
  Load('CHART.DAT');
  Home(false);
  Check(not InLapland and Lap^.HasChart and not Lap^.Created, 'Chart without visit');
  Load('NORTH.DAT');
  North(false);
  Save('RELOAD.DAT');
  CheckWeek;
  Load('NORTH.DAT');
  North(false);

  { Test the victory procedure and its screen without playing the battle. }
  Key($1C0D);
  Key($011B);
  WinLapland;
  Check(MemW[$40:$1A] = MemW[$40:$1C], 'Victory closed before Escape');
  Save('WON.DAT');
  North(true);
  Load('NORTH.DAT');
  North(false);
  Load('WON.DAT');
  North(true);
  SetGraphicsMode(0)
end;
{$ENDIF}

begin
  InitializeRuntime;
{$IFDEF LAPLAND}
  Seasonal;
{$ELSE}
  Load('NORTH.DAT');
  Home(false);
  Save('HOME.DAT');
  Load('WON.DAT');
  Home(true);
  Save('TITLE.DAT');
  Load('HOME.DAT');
  Home(false);
  Load('TITLE.DAT');
  Home(true);
  Save('AGAIN.DAT');
  PrepareCampaign(0);
  Check(not HasNewYearTitle, 'New game');
{$ENDIF}
  ReleaseArtwork
end.
