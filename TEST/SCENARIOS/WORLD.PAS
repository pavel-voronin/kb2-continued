program WorldScenario;
{ Генерация, сохранение, загрузка и повторная запись четырёх кампаний. }
{$G+,R-,S-,I+,A+}
{$M 16384,0,655360}

uses KBGen, KBRandom, Crt, KBTypes, KBState, KBTables, KBWorld, KBAdvent, KBStart, KBSave, KBTown, KBLoad;

procedure CheckShipSave;
begin
  LoadGameArtwork;
  Game.Campaign.Island := 1;
  Game.Campaign.Map[1, 30, 30] := 48;
  Game.Campaign.Flags.Heading := false;
  Game.Campaign.ShipHeading := 1;
  PlaceShip(30, 30);
  BoardShipAt(30, 30);
  Game.Runtime.DataFileName := 'SHIP.KB2';
  PrepareSave;
  if not WriteCampaign(true) then Halt(10);
  Game.Runtime.HeroOnShip := false;
  Game.Campaign.Hero.X := 0;
  ReadCampaign;
  if not Game.Runtime.HeroOnShip or (Game.Campaign.Hero.X <> 30) or
     (Game.Campaign.Map[1, 30, 30] <> 48) then Halt(11);

  Game.Campaign.Island := 5;
  Game.Campaign.Hero.X := 3;
  Game.Campaign.Hero.Y := 3;
  Game.Campaign.Map[5, 3, 3] := 63;
  Game.Campaign.Map[5, 4, 3] := 32;
  Game.Campaign.Flags.Heading := false;
  Game.Runtime.DataFileName := 'KB2.DAT';
  PrepareSave;
  if not WriteCampaign(true) then Halt(12);
  Game.Runtime.HeroOnShip := false;
  Game.Campaign.Island := 1;
  Game.Campaign.Flags.ShipOwned := false;
  ReadCampaign;
  LoadGameArtwork;
  PrepareLoadedCampaign;
  if not Game.Runtime.HeroOnShip or not Game.Campaign.Flags.ShipOwned or
     (Game.Campaign.Island <> 5) or (Game.Campaign.Hero.X <> 3) or
     (Game.Campaign.Hero.Y <> 3) or Game.Campaign.Flags.Heading or
     (Game.Campaign.ShipHeading <> 0) then Halt(13);
  Game.World.GenerationX := 4;
  Game.World.GenerationY := 3;
  EncounterLanding;
  if Game.Runtime.HeroOnShip or (Game.Campaign.Map[5, 3, 3] <> 14) or
     (Game.Campaign.ShipIsland <> 5) or (Game.Campaign.Hero.X <> 4) then Halt(14);
  PrepareSave;
  if not WriteCampaign(true) then Halt(15);
  BoardShipAt(3, 3);
  ReadCampaign;
  if Game.Runtime.HeroOnShip or (Game.Campaign.Map[5, 3, 3] <> 14) then Halt(16);
  BoardShipAt(3, 3);
  if not Game.Runtime.HeroOnShip or (Game.Campaign.Map[5, 3, 3] <> 63) then Halt(17);
end;

procedure RunRegression;
type
  TBuffer = array[1..512] of byte;
var
  Level: byte;
  OriginalGold: longint;
  TestLog: text;
  Name: string[12];
  SourceFile, CopyFile: file;
  First, Second: TBuffer;
  ReadFirst, ReadSecond, I: word;

begin
  Assign(TestLog, 'REGRESS.LOG');
  Rewrite(TestLog);
{$IFDEF STRUCTURED}
  if (SizeOf(TCampaignFlags) <> 21814) or
     (SizeOf(TCampaignState) <> 46816) or (LegacySaveBytes <> 27729) then Halt(6);
{$ENDIF}
  InitializeRuntime;
  for Level := 0 to 3 do
  begin
    UseRandomSeed(12345 + Level);
    PrepareCampaign(Level);
    GenerateWorld(Level);
    PlaceInitialHero(Level);
    PrepareSave;
    Str(Level, Name);
    Game.Runtime.DataFileName := 'L' + Name + '.DAT';
    if not WriteCampaign(true) then Halt(5);
    OriginalGold := Game.Campaign.Gold;
    Game.Campaign.Gold := -1;
    ReadCampaign;
    if Game.Campaign.Gold <> OriginalGold then Halt(1);
    Game.Runtime.DataFileName := 'R' + Name + '.DAT';
    if not WriteCampaign(false) then Halt(5);
    Assign(SourceFile, 'L' + Name + '.DAT');
    Assign(CopyFile, 'R' + Name + '.DAT');
    Reset(SourceFile, 1);
    Reset(CopyFile, 1);
    if (FileSize(SourceFile) <> LegacySaveBytes + VeteranBytes) or
       (FileSize(CopyFile) <> FileSize(SourceFile)) then Halt(2);
    repeat
      BlockRead(SourceFile, First, SizeOf(First), ReadFirst);
      BlockRead(CopyFile, Second, SizeOf(Second), ReadSecond);
      if ReadFirst <> ReadSecond then Halt(3);
      for I := 1 to ReadFirst do
      begin
        if First[I] <> Second[I] then Halt(4);
      end;
    until ReadFirst = 0;
    Close(SourceFile);
    Close(CopyFile);
    WriteLn(TestLog, 'Level ', Level, ': ', LegacySaveBytes + VeteranBytes, ' bytes, save/load OK');
    if ParamStr(1) <> '/KEEP' then
    begin
      Erase(SourceFile);
      Erase(CopyFile);
    end;
  end;
  CheckShipSave;
  WriteLn(TestLog, 'PASS');
  Close(TestLog);
end;

begin
  RunRegression;
end.
