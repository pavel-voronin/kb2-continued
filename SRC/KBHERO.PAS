unit KBHero;
{$G+,R-,S-,I+,A+}

interface

procedure DismissArmy;
procedure SearchRitualSpell;
procedure HeroStatus;
procedure RitualSpellReport;
procedure CastTornado;
procedure CargoReport;
procedure CurrentContract;
procedure SeaVoyage;

implementation

uses {$IFDEF LAPLAND}LapState, LapText, KBLap, LapGfx, {$ENDIF}KBTitles, KBVet, KBView, KBAdvent, KBRandom, KBSess,
    KBWorld, KBReport, KBMotion, KBTables, KBUI, KBGfx, KBInput, KBFiles, KBState;

procedure FirstSeriesEnding;
begin
  DialogBegin(DialogMin);
  DialogMessage('äéçÖñ èÖêÇéâ ëÖêàà');
  Game.Runtime.LastScan := ReadScanCode;
  CleanupGame;
  Halt;
end;

procedure DismissArmy;
var
  Rows: array[boolean, 1..5] of byte;
  Count: array[boolean] of byte;
  I: byte;
  Reserve: boolean;

begin
  DialogBegin(DialogMin);
  HeaderPrompt(24);
  DialogTitle('- ìÇéãúçÖçàÖ Ç áÄèÄë -');
  Count[false] := 0;
  Count[true] := 0;
  for I := 0 to 9 do
    if Game.Campaign.Army[I].Species < 100 then
    begin
      Reserve := I >= 5;
      Inc(Count[Reserve]);
      Rows[Reserve, Count[Reserve]] := I;
      Str(Count[Reserve], Game.Runtime.TextBuffer);
      ArmyItem(Reserve, Count[Reserve], Count[Reserve] + 3,
        Game.Runtime.TextBuffer + ') ' + TroopName(Game.Campaign.Army[I].Species, PlayerVeteran(I)));
    end;

  if Count[false] + Count[true] > 0 then
  begin
    Reserve := Count[false] = 0;
    repeat
      DrawArmyCaption(Reserve, 2, 'ÅéÖÇéâ êÖáÖêÇ');
      Game.Runtime.LastScan := ArmyChoice(Reserve, 4);
      if Game.Runtime.LastScan = 9 then Reserve := not Reserve;
    until Game.Runtime.LastScan <> 9;
    if Game.Runtime.LastScan <> 27 then
    begin
      I := Rows[Reserve, Game.Runtime.LastScan - 48];
      ClearArmySlot(I);
      if Count[false] + Count[true] = 1 then Game.Campaign.Flags.ArmyAvailable := false;
    end;
  end
  else
  begin
    DialogMessage('Ä „¢Æ´Ï≠Ô‚Ï ≠•™Æ£Æ.');
    Game.Runtime.LastScan := ReadScanCode;
  end;
  HeaderPrompt(0);
end;

procedure SearchRitualSpell;
label
  LandingFound;

var
  I, J: shortint;
  Species, X, Y, Tile: byte;

begin
  if (Game.Campaign.Island = Game.Campaign.HiddenSpellIsland) and (Game.World.GenerationX =
    Game.Campaign.HiddenSpellPosition.X)
    and (Game.World.GenerationY = Game.Campaign.HiddenSpellPosition.Y) then
  begin
    Tile := Game.Campaign.Map[Game.Campaign.Island, Game.World.GenerationX, Game.World.GenerationY];
    if Game.Runtime.HeroOnShip then
    begin
      if not (Tile in [4, 48..63]) then Exit;
      if not NearestTile(Game.Campaign.Island, Game.World.GenerationX, Game.World.GenerationY, X, Y, ShipSpace) then Exit;
      goto LandingFound;
    end;
    if not (Tile in [0, 4, 32..47]) then Exit;
    for I := -1 to 1 do
      for J := -1 to 1 do
      begin
        X := Game.World.GenerationX + I;
        Y := Game.World.GenerationY + J;
        if ((I <> 0) or (J <> 0)) and (Game.Campaign.Map[Game.Campaign.Island, X, Y] = 0) then goto LandingFound;
      end;
    if not NearestTile(Game.Campaign.Island, Game.World.GenerationX, Game.World.GenerationY, X, Y, ShiftGrass) then Exit;
LandingFound:
    if Tile <> 0 then DisconnectShore(Game.Campaign.Island, Game.World.GenerationX, Game.World.GenerationY);
    Game.Campaign.Map[Game.Campaign.Island, Game.World.GenerationX, Game.World.GenerationY] := 23;
    Game.Campaign.Hero.X := X;
    Game.Campaign.Hero.Y := Y;
    RandomizeGame;

    for I := 0 to 4 do
    begin
      Species := Random(249) div 10;
      Game.Campaign.GuardianCounts[I] := Game.Campaign.Leadership div CreatureDefinitions[Species].Defense;

      if Game.Campaign.GuardianCounts[I] > 0 then Game.Campaign.GuardianSpecies[I] := Species
      else Game.Campaign.GuardianSpecies[I] := 100;
    end;
  end
  else ShowNotice(21);
end;

procedure HeroStatus;
var
  I: byte;
  Reloaded: boolean;
  Payroll, Cost: longint;
  Page: word;
  WasBuffered: boolean;

begin
  Page := Game.Runtime.PicturePage;
  WasBuffered := FieldBuffered and (PanelCovered = 0);
  Game.Runtime.PicturePage := BackPage;
  if FieldBuffered or Game.Runtime.TownPictureLoaded then
  begin
    Game.Runtime.PictureFileName := 'STATUS.PIC';
    LoadScreenPicture;
    Game.Runtime.TownPictureLoaded := false;
    Reloaded := true;
  end
  else Reloaded := false;
  SetVideoPage(1);
  HeaderPrompt(6);
  Payroll := 0;

  for I := 2 to 5 do
    if Game.Campaign.Relics[I].Owned then DrawPictureTile(HeroRelicPositions[I], Game.Campaign.Relics[I].Artwork);
  for I := 0 to 9 do
    if Game.Campaign.Army[I].Species < 100 then
    begin
      Cost := CreatureDefinitions[Game.Campaign.Army[I].Species].Cost.Price;
      Cost := Cost * Game.Campaign.Army[I].Count div 20;
      Payroll := Payroll + Cost;
    end;

  Str(Game.Campaign.Leadership + Game.Campaign.LeadershipBonus: 5, Game.Runtime.TextBuffer);
  DrawText(false, 72, 40, Game.Runtime.TextBuffer);
  Str(Game.Campaign.Gold: 8, Game.Runtime.TextBuffer);
  DrawText(false, 69, 60, Game.Runtime.TextBuffer);
  Str(Game.Campaign.Income: 6, Game.Runtime.TextBuffer);
  DrawText(false, 71, 70, Game.Runtime.TextBuffer);
  Str(Payroll: 6, Game.Runtime.TextBuffer);
  DrawText(false, 71, 80, Game.Runtime.TextBuffer);
  Str(Game.Campaign.MagicPower: 3, Game.Runtime.TextBuffer);
  DrawText(false, 74, 100, Game.Runtime.TextBuffer);
  Str(Game.Campaign.ScrollCapacity: 3, Game.Runtime.TextBuffer);
  DrawText(false, 74, 110, Game.Runtime.TextBuffer);
  Str(Game.Campaign.TornadoCharges: 3, Game.Runtime.TextBuffer);
  DrawText(false, 74, 130, Game.Runtime.TextBuffer);
  Str(Game.Campaign.MapParts: 3, Game.Runtime.TextBuffer);
  DrawText(false, 74, 140, Game.Runtime.TextBuffer);
  ShowTitles;
  SetVideoPage(0);

  RestoreFieldBuffer(WasBuffered);
  if Reloaded then LoadResourceFile(Game.Runtime.PictureBanks[4], Game.Runtime.IslandPictureFileName);
  Game.Runtime.PicturePage := Page;
end;

procedure RitualSpellReport;
var
  I, Row: byte;

begin
  if CountRitualSpells > 0 then
  begin
    DialogBegin(10);
    HeaderPrompt(6);
    Row := 0;
    DialogTitle('áÄäãàçÄçàü');

    for I := 0 to 7 do
      if Game.Campaign.Flags.SpellAvailable[I] then
      begin
        DialogText(false, 0, Row + 2, Game.Runtime.SpellTitles[I]);

        if Game.Campaign.Flags.SpellUsed[I] then DialogText(false, 13, Row + 2, SpellEffects[I]);
        Inc(Row);
      end;

    Game.Runtime.LastScan := ReadScanCode;
  end;
end;

procedure CastTornado;
var
  X, Y, Mask, X0, Y0: byte;
  Slot: shortint;

begin
  if Game.Campaign.TornadoCharges > 0 then
  begin
    X0 := Game.Campaign.Hero.X - 2;
    Y0 := Game.Campaign.Hero.Y - 2;
    Dec(Game.Campaign.TornadoCharges);
    Mask := 1;

    repeat
      for X := X0 to X0 + 4 do
        for Y := Y0 to Y0 + 4 do
          {$IFDEF LAPLAND}
          if Game.Campaign.Map[Game.Campaign.Island, X, Y] in [5, 22] then
            DrawMaskedTile(BattleCellOffsets[(Y - Y0) * 6 + (X - X0)], LapPicture(Game.Campaign.Island, X, Y), Mask)
          else
          {$ENDIF}
          DrawMaskedTile(BattleCellOffsets[(Y - Y0) * 6 + (X - X0)],
            Game.Campaign.Map[Game.Campaign.Island, X, Y], Mask);
      Mask := Mask shl 1;
    until Mask = 16;

    for X := X0 to X0 + 4 do
      for Y := Y0 to Y0 + 4 do
        case Game.Campaign.Map[Game.Campaign.Island, X, Y] of
          5: begin
            Slot := FindWanderingArmy(Game.Campaign.Island, X, Y);
            if Slot < 0 then Game.Campaign.Map[Game.Campaign.Island, X, Y] := 0
            else
            begin
              Game.Campaign.Map[Game.Campaign.Island, X, Y] := ArmyItems[Game.Campaign.Island, Slot];
              ArmyItems[Game.Campaign.Island, Slot] := 0;
              RelocateArmy(Game.Campaign.Island, Slot);
            end;
          end;

          28: begin
            byte(Game.World.MageAge) := 0;
            LeaveMageTile(Game.Campaign.Island, Game.World.MagePosition);
            PlaceRoamingObject(Game.Campaign.Island, 28, Game.World.MagePosition);
          end;
        end;
  end
  else ShowNotice(24);
end;

procedure CargoReport;
var
  I: byte;

begin
  DialogBegin(DialogMin);
  HeaderPrompt(6);
  DialogText(false, 16, 0, '#');
  DialogText(false, 18, 0, 'å†™·. Ê•≠† (#1)');

  for I := 1 to 7 do
  begin
    DialogText(false, 3, I + 1, GoodsNames[I]);
    Str(I, Game.Runtime.TextBuffer);
    Game.Runtime.TextBuffer := Game.Runtime.TextBuffer + ')';
    DialogText(false, 0, I + 1, Game.Runtime.TextBuffer);
    Str(Game.Campaign.Cargo[I]: 3, Game.Runtime.TextBuffer);
    DialogText(false, 14, I + 1, Game.Runtime.TextBuffer);
    Str(Game.Campaign.CargoMaxPrices[I]: 3, Game.Runtime.TextBuffer);
    DialogText(false, 30, I + 1, Game.Runtime.TextBuffer);
  end;

  Game.Runtime.LastScan := ReadCharCode;
  HeaderPrompt(0);
end;

procedure CurrentContract;
begin
  if Game.Campaign.ContractIsland < 6 then
  begin
    {$IFDEF LAPLAND}if InLapland then MainlandContract else{$ENDIF}
    ContractReport(Game.Campaign.Contracts[Game.Campaign.ContractIsland, Game.Campaign.ContractSlot].Island,
      Game.Campaign.Contracts[Game.Campaign.ContractIsland, Game.Campaign.ContractSlot].Slot);
    Game.Runtime.LastScan := ReadCharCode;
  end
  else ShowNotice(8);
end;

procedure SeaVoyage;
label
  Finished;

var
  X, Y, Island: byte;

begin
  DialogBegin(DialogMin);
  MenuItem(1, true, '1) êa¢≠Æ´•·Ï•');

  if Game.Campaign.UnlockedIslands > 1 then MenuItem(2, true, '2) á†°Æ´Æ‚®Ô');
  if Game.Campaign.UnlockedIslands > 2 then MenuItem(3, true, '3) í†©£†≠®Ô');
  if Game.Campaign.UnlockedIslands > 3 then MenuItem(4, true, '4) Ä´ÏØ®Ô');

  if Game.Campaign.UnlockedIslands > 4 then MenuItem(5, true, '5) ë†Â†p®Ô');
  if (Game.Campaign.MapParts > 4) and (Game.Campaign.Difficulty = 3) then MenuItem(6, true, '6) å†´Ï£p®¨®Ô');
  {$IFDEF LAPLAND}
  if LapAvailable then MenuItem(7, true, LapDestination);
  {$ENDIF}
  Game.Runtime.LastScan := MenuSelect(1, 0, 2, MenuCancel);

  if Game.Runtime.LastScan = 27 then goto Finished;
  if (Game.Campaign.MapParts > 4) and (Game.Runtime.LastScan = 54) and (Game.Campaign.Difficulty = 3) then
    FirstSeriesEnding;
  Val(Chr(Game.Runtime.LastScan), Island, Game.World.GenerationLimit);

  {$IFDEF LAPLAND}
  if Island = 7 then
  begin
    ArriveNorth(true);
    if Game.Campaign.ExtraDays = 0 then Game.Campaign.Days := 1;
    goto Finished
  end;
  LeaveNorth;
  {$ENDIF}
  EnterIsland(Island);
  if Island = 5 then
    for X := 3 to 65 do
      for Y := 3 to 65 do
        if Game.Campaign.Map[5, X, Y] = 4 then
        begin
          Game.Runtime.ShoreTile := 32;

          if (Game.Campaign.Map[5, X, Y - 1] > 31) and (Game.Campaign.Map[5, X, Y - 1] < 48) then
    Inc(Game.Runtime.ShoreTile, 1);
          if (Game.Campaign.Map[5, X, Y + 1] > 31) and (Game.Campaign.Map[5, X, Y + 1] < 48) then
    Inc(Game.Runtime.ShoreTile, 2);
          if (Game.Campaign.Map[5, X - 1, Y] > 31) and (Game.Campaign.Map[5, X - 1, Y] < 48) then
    Inc(Game.Runtime.ShoreTile, 4);

          if (Game.Campaign.Map[5, X + 1, Y] > 31) and (Game.Campaign.Map[5, X + 1, Y] < 48) then
    Inc(Game.Runtime.ShoreTile, 8);
          Game.Campaign.Map[5, X, Y] := Game.Runtime.ShoreTile;
        end;

  if Game.Campaign.ExtraDays = 0 then Game.Campaign.Days := 1;
  Game.Campaign.Hero.X := 3;
  Game.Campaign.Hero.Y := 3;
Finished:
end;
end.
