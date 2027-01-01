program WorldScenario;
{ Генерация, сохранение, загрузка и повторная запись четырёх кампаний. }
{$G+,R-,S-,I+,A+}
{$M 16384,0,655360}

uses KBGen, KBRandom, Crt, KBTypes, KBState, KBTables, KBWorld, KBAdvent, KBStart, KBSave, KBTown, KBLoad, KBMotion, KBMap;

{ Stage 0: generated. Stage 1: hero placed. Stage 2: all dwellings revealed. Stage 3: with covered items. }
procedure CheckWorld(Stage: byte; Seed: longint; Level: byte);
var
  Island, I, J, X, Y, T, Steps: byte;
  DX, DY: shortint;
  Dock: boolean;
  Counts: array[0..95] of word;
  Sites: array[0..65, 0..65] of byte;

  procedure Require(Condition: boolean; Id: byte);
  var F: text;
  begin
    if Condition then Exit;
    Assign(F, 'OCCUPY.ERR');
    Rewrite(F);
    WriteLn(F, 'check=', Id, ' seed=', Seed, ' level=', Level, ' stage=', Stage,
      ' island=', Island, ' x=', X, ' y=', Y);
    Close(F);
    Halt(Id);
  end;

  { Use the game layout with all objects visible. Check its rectangles independently. }
  procedure CheckNames;
  var
    Rows: TMapRows;
    Chart, All: TMapPlaces;
    Printed: array[1..18] of record L, T, R, B: integer end;
    Count, J, Visited, Col, Row: byte;
    Owned: boolean;

    procedure CheckName(Pos: TPosition; AX, AY, Wing: byte; const S: string);
    var
      L, T, R, B, A, K: integer;

      function ClearOf(Left, Top, Right, Bottom, Gap: integer): boolean;
      begin
        ClearOf := (R + Gap <= Left) or (B + Gap <= Top) or
          (Right + Gap <= L) or (Bottom + Gap <= T);
      end;

    begin
      X := AX;
      Y := AY;
      L := Pos.X;
      T := Pos.Y;
      R := L + Length(S) * 6 + 1;
      if (Wing = 4) and (J = 1) then Inc(R, 7);  { Crown and gap. }
      B := T + 9;
      Require((L > 0) and (T > 0) and (R < 264) and (B < 198), 50);
      Require(ClearOf(X * 4 - Wing, Y * 3, X * 4 + 4 + Wing, Y * 3 + 3, 2), 51);
      with Game.Campaign.Hero do Require(ClearOf(X * 4, Y * 3, X * 4 + 4, Y * 3 + 3, 1), 52);
      Require(ClearOf(128, 2, 136, 10, 1) and ClearOf(128, 188, 136, 196, 1) and
        ClearOf(256, 100, 264, 108, 1), 53);
      for A := (L - 1) div 4 to R div 4 do
        for K := (T - 1) div 3 to B div 3 do
          Require(not (Game.Campaign.Map[Island, A, K] in [1..31]), 54);
      for K := 1 to Count do
        with Printed[K] do Require(ClearOf(L, T, R, B, 2), 55);
      Inc(Count);
      Printed[Count].L := L;
      Printed[Count].T := T;
      Printed[Count].R := R;
      Printed[Count].B := B;
    end;

  begin
    for Col := 0 to 65 do
      for Row := 0 to 65 do Rows[Row, Col] := Game.Campaign.Map[Island, Col, Row];
    Owned := Game.Campaign.Flags.LocalMapOwned[Island];
    Visited := Game.Campaign.VisitedDwellings[Island];
    Game.Campaign.Flags.LocalMapOwned[Island] := true;
    Game.Campaign.VisitedDwellings[Island] := 0;
    PlaceMapNames(Island, Rows, Chart);
    Game.Campaign.VisitedDwellings[Island] := 255;
    PlaceMapNames(Island, Rows, All);
    Game.Campaign.Flags.LocalMapOwned[Island] := Owned;
    Game.Campaign.VisitedDwellings[Island] := Visited;

    Count := 0;
    for J := 1 to 5 do
    begin
      with Game.Campaign.Towns[Island, J] do CheckName(All.Towns[J], X, Y, 0, TownNames[Name]);
      with Game.Campaign.Castles[Island, J] do CheckName(All.Castles[J], X, Y, 4, CastleNames[Name]);
      with Chart.Towns[J] do Require((X = All.Towns[J].X) and (Y = All.Towns[J].Y), 56);
      with Chart.Castles[J] do Require((X = All.Castles[J].X) and (Y = All.Castles[J].Y), 57);
    end;
    for J := 0 to 7 do
    begin
      with Game.Campaign.Dwellings[Island, J] do CheckName(All.Dwellings[J], X, Y, 0, CreatureDefinitions[Species].Name);
      Require(Chart.Dwellings[J].X = 0, 58);
    end;
    Require(Chart.QuestionCount = 8, 59);
    Count := 10;  { Keep the shared town and castle rectangles. }
    for J := 0 to 7 do
      with Game.Campaign.Dwellings[Island, J] do CheckName(Chart.Questions[J + 1].Pos, X, Y, 0, '?');
  end;

  function Distance(Town, Castle: byte): byte;
  var
    A, B: byte;
  begin
    with Game.Campaign.Towns[Island, Town] do
    begin
      A := Abs(Integer(X) - Game.Campaign.Castles[Island, Castle].X);
      B := Abs(Integer(Y) - Game.Campaign.Castles[Island, Castle].Y);
    end;
    if A > B then Distance := A else Distance := B;
  end;

  procedure Reserve(AX, AY: byte);
  begin
    X := AX;
    Y := AY;
    Require((X >= 2) and (X <= 63) and (Y >= 2) and (Y <= 63), 21);
    Require(Sites[X, Y] = 0, 22);
    Sites[X, Y] := 1;
  end;

begin
  for Island := 1 to 5 do
  begin
    FillChar(Counts, SizeOf(Counts), 0);
    FillChar(Sites, SizeOf(Sites), 0);
    for X := 0 to 65 do
      for Y := 0 to 65 do
      begin
        T := Game.Campaign.Map[Island, X, Y];
        Require(T <= 95, 23);
        Inc(Counts[T]);
        if T = 22 then
          Require(not (Game.Campaign.Map[Island, X, Y + 1] in [1..3, 7, 8, 11, 22]), 24);
      end;
    if Stage = 3 then
      for I := 0 to 20 do
      begin
        T := ArmyItems[Island, I];
        Require(T in [0, 9, 10], 48);
        if T <> 0 then Inc(Counts[T]);
      end;
    Require((Counts[22] = 6) and (Counts[10] = 30) and (Counts[9] = 2), 25);
    Require((Counts[5] = 21) and (Counts[11] = 2) and (Counts[7] = 5), 26);
    Require((Counts[1] = 5) and (Counts[2] = 5) and (Counts[3] = 5), 27);
    for I := 0 to 20 do
      with Game.Campaign.WanderingArmies[Island, I] do
      begin
        Reserve(X, Y);
        Require(Game.Campaign.Map[Island, X, Y] = 5, 28);
      end;
    for I := 1 to 2 do
      with Game.Campaign.Underground[Island, I] do
      begin
        Reserve(X, Y);
        Require(Game.Campaign.Map[Island, X, Y] = 11, 29);
        Reserve(X + 1, Y);
        Require(Game.Campaign.Map[Island, X + 1, Y] = 0, 30);
      end;
    for I := 0 to 7 do
      with Game.Campaign.Dwellings[Island, I] do
      begin
        Reserve(X, Y);
        Require(Game.Campaign.Map[Island, X, Y - 1] <> 22, 31);
        T := Game.Campaign.Map[Island, X, Y];
        if (Stage >= 2) or (Species < 10) then
        begin
          Require(T = 8, 32);
          Dec(Counts[8]);
        end
        else Require(T in [0, 9], 33);
      end;
    Require(Counts[8] = 0, 34);
    for I := 1 to 5 do
    begin
      with Game.Campaign.Towns[Island, I] do
      begin
        Reserve(X, Y);
        Require(Game.Campaign.Map[Island, X, Y] = 7, 35);
        Dock := false;
        for DX := -1 to 1 do
          for DY := -1 to 1 do
            if Game.Campaign.Map[Island, X + DX, Y + DY] in [48..63] then Dock := true;
        Require(Dock, 36);
        Steps := Distance(I, I);
        Require(Steps >= 5, 60);
        for J := 1 to 5 do
          if J <> I then
            Require((Steps < Distance(I, J)) and (Steps < Distance(J, I)), 61);
      end;
      with Game.Campaign.Castles[Island, I] do
      begin
        Reserve(X, Y);
        Require((Game.Campaign.Map[Island, X - 1, Y] = 1) and
          (Game.Campaign.Map[Island, X, Y] = 2) and
          (Game.Campaign.Map[Island, X + 1, Y] = 3), 37);
        if (Stage > 0) and (Island = 1) and (I = 1) and (Level = 1) then
          Require((Game.Campaign.Hero.X = X) and (Game.Campaign.Hero.Y = Y + 1), 38)
        else Require((Game.Campaign.WanderingArmies[Island, I - 1].X = X) and
          (Game.Campaign.WanderingArmies[Island, I - 1].Y = Y + 1), 39);
      end;
    end;
    if Stage = 2 then CheckNames;
  end;
  if Stage > 0 then
    Require(Game.Campaign.Map[1, Game.Campaign.Hero.X, Game.Campaign.Hero.Y] = 0, 40);
end;

{ Move one existing army and one existing item onto every hidden dwelling.
  /COVER runs the same check in bulk without disk I/O. }
procedure CheckCoveredDwellings(Level: byte; Seed: longint; Save: boolean;
  var Covered, Charts: longint);
var
  Original: array[1..5, 13..20] of TWanderingArmy;
  Items: array[1..5, 13..20] of byte;
  Island, I, J, Slot, X, Y, Item: byte;
  Cursor: word;
  F: file;

begin
  FillChar(Items, SizeOf(Items), 0);
  for Island := 1 to 5 do
  begin
    Cursor := 0;
    for I := 0 to 7 do
      if Game.Campaign.Dwellings[Island, I].Species >= 10 then
      begin
        X := Game.Campaign.Dwellings[Island, I].X;
        Y := Game.Campaign.Dwellings[Island, I].Y;
        Item := Game.Campaign.Map[Island, X, Y];
        if Item = 0 then
        begin
          while (Cursor < 4356) and (Game.Campaign.Map[Island, Cursor div 66, Cursor mod 66] <> 10) do
            Inc(Cursor);
          if Cursor = 4356 then Halt(42);
          Game.Campaign.Map[Island, Cursor div 66, Cursor mod 66] := 0;
          Item := 10;
        end
        else if Item = 9 then Inc(Charts) else Halt(43);
        Inc(Covered);
        Slot := 13 + I;
        Items[Island, Slot] := Item;
        Original[Island, Slot] := Game.Campaign.WanderingArmies[Island, Slot];
        with Original[Island, Slot] do Game.Campaign.Map[Island, X, Y] := 0;
        Game.Campaign.WanderingArmies[Island, Slot].X := X;
        Game.Campaign.WanderingArmies[Island, Slot].Y := Y;
        Game.Campaign.Map[Island, X, Y] := 5;
        ArmyItems[Island, Slot] := Item;
        Include(KnownArmies[Island], Slot);
      end;
  end;

  Game.Campaign.MagicPower := 11;
  RefreshDwellings;
  CheckWorld(3, Seed, Level);
  if Save then
  begin
    Game.Runtime.DataFileName := 'COVER.DAT';
    PrepareSave;
    if not WriteCampaign(true) then Halt(44);
    FillChar(ArmyItems, SizeOf(ArmyItems), 0);
    FillChar(KnownArmies, SizeOf(KnownArmies), 0);
    FillChar(Game.Campaign.WanderingArmies, SizeOf(Game.Campaign.WanderingArmies), 0);
    ReadCampaign;
    CheckWorld(3, Seed, Level);
    Assign(F, 'COVER.DAT');
    Erase(F);
  end;

  for Island := 1 to 5 do
    for Slot := 13 to 20 do
      if Items[Island, Slot] <> 0 then
      begin
        if (ArmyItems[Island, Slot] <> Items[Island, Slot]) or
           not (Slot in KnownArmies[Island]) then Halt(45);
        X := Game.Campaign.WanderingArmies[Island, Slot].X;
        Y := Game.Campaign.WanderingArmies[Island, Slot].Y;
        for J := 0 to 4 do
          with Game.Campaign.WanderingArmies[Island, Slot] do
            if (Species[J] <> Original[Island, Slot].Species[J]) or
               (Counts[J] <> Original[Island, Slot].Counts[J]) then Halt(46);
        RemoveWanderingArmy(Island, Slot);
        if (Game.Campaign.Map[Island, X, Y] <> Items[Island, Slot]) or
           (ArmyItems[Island, Slot] <> 0) or (Slot in KnownArmies[Island]) or
           (Game.Campaign.WanderingArmies[Island, Slot].X <> 255) then Halt(47);
      end;
end;

procedure Sweep;
var
  Level: byte;
  Seed, Limit, Covered, Charts: longint;
  Error: integer;
  F: text;
begin
  Val(ParamStr(2), Limit, Error);
  if (Error <> 0) or (Limit < 1) then Halt(41);
  Assign(F, 'SWEEP.LOG');
  Rewrite(F);
  InitializeRuntime;
  Game.Runtime.SoundDisabled := true;
  for Level := 0 to 3 do
  begin
    Covered := 0;
    Charts := 0;
    for Seed := 1 to Limit do
    begin
      FillChar(Game.Campaign, SizeOf(Game.Campaign), 0);
      UseRandomSeed(Seed);
      PrepareCampaign(Level);
      GenerateWorld(Level);
      CheckWorld(0, Seed, Level);
      PlaceInitialHero(Level);
      CheckWorld(1, Seed, Level);
      if ParamStr(1) = '/COVER' then CheckCoveredDwellings(Level, Seed, false, Covered, Charts)
      else
      begin
        Game.Campaign.MagicPower := 11;
        RefreshDwellings;
        CheckWorld(2, Seed, Level);
      end;
    end;
    WriteLn(F, 'PASS level ', Level, ' seeds 1..', Limit);
    if ParamStr(1) = '/COVER' then WriteLn(F, 'covered=', Covered, ' scrolls=', Charts);
    Flush(F);
  end;
  Close(F);
end;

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
  OriginalGold, Covered, Charts: longint;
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
    CheckWorld(0, 12345 + Level, Level);
    PlaceInitialHero(Level);
    CheckWorld(1, 12345 + Level, Level);
    PrepareSave;
    Str(Level, Name);
    Game.Runtime.DataFileName := 'L' + Name + '.DAT';
    if not WriteCampaign(true) then Halt(5);
    OriginalGold := Game.Campaign.Gold;
    Game.Campaign.Gold := -1;
    ReadCampaign;
    CheckWorld(1, 12345 + Level, Level);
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
    Game.Campaign.MagicPower := 11;
    RefreshDwellings;
    CheckWorld(2, 12345 + Level, Level);
    ReadCampaign;
    Covered := 0;
    Charts := 0;
    CheckCoveredDwellings(Level, 12345 + Level, true, Covered, Charts);
    if Covered = 0 then Halt(49);
    Game.Runtime.DataFileName := 'R' + Name + '.DAT';
    ReadCampaign;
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
  if (ParamStr(1) = '/SWEEP') or (ParamStr(1) = '/COVER') then Sweep else RunRegression;
end.
