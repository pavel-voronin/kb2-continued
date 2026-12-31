unit KBMagic;
{$G+,R-,S-,I+,A+}

interface

procedure AdventureMagic;

implementation

uses {$IFDEF LAPLAND}
    LapMagic, LapState, KBView,
    {$ENDIF}KBVet, KBWorld, KBTables, KBUI, KBArt, KBGfx, KBInput, KBFiles, Crt, KBState, KBVisit;

procedure CastTimeStop;
var
  Days: word;

begin
  if Game.World.TimeStopAccumulated < 500 then
  begin
    Days := Game.Campaign.MagicPower * 10 + 1;

    if Game.World.TimeStopAccumulated + Days > 500 then
    begin
      Game.Campaign.ExtraDays := Game.Campaign.ExtraDays + 500 - Game.World.TimeStopAccumulated;
      Game.World.TimeStopAccumulated := 500;
    end
    else
    begin
      Inc(Game.Campaign.ExtraDays, Days);
      Inc(Game.World.TimeStopAccumulated, Days);
    end;

    DrawText(false, 64, 8, '„Hˆ:      ');
    Game.Runtime.MagicCastSucceeded := true;
    Str(Game.Campaign.ExtraDays, Game.Runtime.TextBuffer);
    DrawText(false, 68, 8, Game.Runtime.TextBuffer);
    Dec(Game.Campaign.Scrolls[0]);
  end
  else ShowNotice(22);
end;

procedure CastleTeleport;
label
  Finished;

var
  Count, Cursor: byte;

begin
  {$IFDEF LAPLAND}
  if InLapland or LapCastleKnown then
  begin
    LapTeleport(true);
    Exit
  end;
  {$ENDIF}
  Count := 0;
  Cursor := 0;
  DialogBegin(DialogMin);
  HeaderPrompt(12);

  while (Game.Campaign.VisitedCastles[Count].Island > 0) and (Count < 26) do
  begin
    DialogText(false, Count div 9 * 11, Count mod 9,
      CastleNames[Game.Campaign.Castles[Game.Campaign.VisitedCastles[Count].Island,
    Game.Campaign.VisitedCastles[Count].Slot].Name]);
    Inc(Count);
  end;

  if Count = 0 then
  begin
    ShowNotice(2);
    goto Finished
  end
  else Dec(Count);
    repeat
      MenuBrowse(Cursor, Count, 11, CastleNames[Game.Campaign.Castles[Game.Campaign.VisitedCastles[Cursor].Island,
    Game.Campaign.VisitedCastles[Cursor].Slot].Name]);
      if Game.Runtime.LastScan = 28 then
      begin
          Dec(Game.Campaign.Scrolls[2]);
          Game.Runtime.MagicCastSucceeded := true;
          EnterIsland(Game.Campaign.VisitedCastles[Cursor].Island);
          Game.Campaign.Hero.X := Game.Campaign.Castles[Game.Campaign.VisitedCastles[Cursor].Island,
    Game.Campaign.VisitedCastles[Cursor].Slot].X;
          Game.Campaign.Hero.Y := Game.Campaign.Castles[Game.Campaign.VisitedCastles[Cursor].Island,
    Game.Campaign.VisitedCastles[Cursor].Slot].Y + 1;
      end;
    until (Game.Runtime.LastScan = 1) or (Game.Runtime.LastScan = 28);
Finished:
  HeaderPrompt(0);
end;

procedure TownTeleport;
label
  Finished;

var
  Count, Cursor, Island, X, Y: byte;

function Landing: boolean;
var
  DX, DY: shortint;
begin
  Landing := true;
  for DX := -1 to 1 do
    for DY := -1 to 1 do
      if Game.Campaign.Map[Island, Game.World.GenerationX + DX, Game.World.GenerationY + DY] = 0 then
      begin
        X := Game.World.GenerationX + DX;
        Y := Game.World.GenerationY + DY;
        Exit;
      end;
  Landing := NearestTile(Island, Game.World.GenerationX, Game.World.GenerationY, X, Y, SafeGrass);
end;

begin
  {$IFDEF LAPLAND}
  if InLapland or LapTownKnown then
  begin
    LapTeleport(false);
    Exit
  end;
  {$ENDIF}
  Count := 0;
  Cursor := 0;
  DialogBegin(DialogMin);
  HeaderPrompt(13);

  while (Game.Campaign.VisitedTowns[Count].Island > 0) and (Count < 26) do
  begin
    DialogText(false, Count div 9 * 11, Count mod 9,
      TownNames[Game.Campaign.Towns[Game.Campaign.VisitedTowns[Count].Island,
    Game.Campaign.VisitedTowns[Count].Slot].Name]);
    Inc(Count);
  end;

  if Count = 0 then
  begin
    ShowNotice(4);
    goto Finished
  end
  else Dec(Count);
    repeat
      MenuBrowse(Cursor, Count, 11, TownNames[Game.Campaign.Towns[Game.Campaign.VisitedTowns[Cursor].Island,
    Game.Campaign.VisitedTowns[Cursor].Slot].Name]);
      if Game.Runtime.LastScan = 28 then
      begin
          Island := Game.Campaign.VisitedTowns[Cursor].Island;
          with Game.Campaign.Towns[Island, Game.Campaign.VisitedTowns[Cursor].Slot] do
          begin
            Game.World.GenerationX := X;
            Game.World.GenerationY := Y;
          end;
          if not Landing then goto Finished;
          Dec(Game.Campaign.Scrolls[3]);
          Game.Runtime.MagicCastSucceeded := true;
          EnterIsland(Island);
          if not Landing then
            { ®á«¥¤­¥¥ ¬¥áâ® § ­ï« ¢®«è¥¡­¨ª. MoveRoamer ¯®¢â®à¨â à §¬¥é¥­¨¥ ­  á«¥¤ãîé¥¬ å®¤ã. }
            case Game.Campaign.Map[Island, X, Y] of
              12: Game.Campaign.Map[Island, X, Y] := 0;
              28: LeaveMageTile(Island, Game.World.MagePosition);
            end;
          Game.Campaign.Hero.X := X;
          Game.Campaign.Hero.Y := Y;
      end;
    until (Game.Runtime.LastScan = 1) or (Game.Runtime.LastScan = 28);
Finished:
  HeaderPrompt(0);
end;

procedure SummonArmy;
label
  Finished;

var
  Cursor: byte;
  Slot: integer;
  UnknownLocal, Quantity: word;

begin
  DialogBegin(DialogMin);
  HeaderPrompt(14);
  DialogText(false, 48, 0, 'Š®«¨ç¥áâ¢®');

  for Cursor := 0 to SummoningSpeciesLimits[Game.Campaign.Island] do
  begin
    DialogText(false, Cursor div 9 * 11, Cursor mod 9, CreatureDefinitions[Cursor].Name);
  end;

  Cursor := 0;
  repeat
    if Game.Campaign.MapParts < 4 then Quantity := Game.Campaign.MagicPower * 30 div
    CreatureDefinitions[Cursor].Defense
    else Quantity := Game.Campaign.MagicPower * 70 div CreatureDefinitions[Cursor].Defense;
    Str(Quantity, Game.Runtime.TextBuffer);
    DialogText(false, 51, 1, Game.Runtime.TextBuffer);
    MenuBrowse(Cursor, SummoningSpeciesLimits[Game.Campaign.Island], 11, CreatureDefinitions[Cursor].Name);
    DialogText(false, 51, 1, '    ');
    if Game.Runtime.LastScan = 28 then
    begin
        if Quantity = 0 then goto Finished;
        Slot := -1;

        repeat
          Inc(Slot)
        until (Slot > 9) or (Game.Campaign.Army[Slot].Species = Cursor);

        if Slot <= 9 then
        begin
          if Quantity > 65535 - Game.Campaign.Army[Slot].Count then
            Quantity := 65535 - Game.Campaign.Army[Slot].Count;
          if Quantity = 0 then goto Finished;
          Inc(Game.Campaign.Army[Slot].Count, Quantity);
          Game.Campaign.Flags.ArmyAvailable := true;
        end
        else
        begin
          Slot := -1;

          repeat
            Inc(Slot)
          until (Slot > 9) or (Game.Campaign.Army[Slot].Species = 100);

          if Slot > 9 then
          begin
            ShowNotice(6);
            goto Finished
          end;

          NewArmyStack(Slot, Cursor, Quantity);
          if Slot < 5 then
          begin
            LoadCreatureArt(Cursor);
            CopyRecord(0, Slot, 8640, Game.Runtime.PictureBanks[11], Game.Runtime.PictureBanks[10]);
          end;
        end;
        Dec(Game.Campaign.Scrolls[4]);
        Game.Runtime.MagicCastSucceeded := true;
      end;
  until (Game.Runtime.LastScan = 1) or (Game.Runtime.LastScan = 28);
Finished:
  HeaderPrompt(0);
end;

procedure GiftScroll;
var
  Cursor: byte;

begin
  DialogBegin(DialogMin);
  HeaderPrompt(15);

  for Cursor := 0 to 13 do
  begin
    DialogText(false, Cursor div 9 * 26, Cursor mod 9, ScrollNames[Cursor]);
  end;

  Cursor := 0;
  repeat
    MenuBrowse(Cursor, 13, 26, ScrollNames[Cursor]);
    if Game.Runtime.LastScan = 28 then
    begin
        Dec(Game.Campaign.Scrolls[6]);
        Inc(Game.Campaign.Scrolls[Cursor]);
        Game.Runtime.MagicCastSucceeded := true;
      end;
  until (Game.Runtime.LastScan = 1) or (Game.Runtime.LastScan = 28);
  HeaderPrompt(0);
end;

procedure AdventureMagic;
label
  Finished, RestoreHeader;

var
  I, X, Y, OldIsland, Total: byte;
  ToCastle: boolean;
  {$IFDEF LAPLAND}WasNorth: boolean;{$ENDIF}

procedure AnimateSpell;
begin
  {$IFDEF LAPLAND}if WasNorth or InLapland then DrawAdventureField else begin{$ENDIF}
  DrawPictureTile(16161, Game.Campaign.Map[OldIsland, Game.Campaign.Hero.X - 2, Game.Campaign.Hero.Y + 1]);
  DrawPictureTile(16173, Game.Campaign.Map[OldIsland, Game.Campaign.Hero.X - 1, Game.Campaign.Hero.Y + 1]);
  DrawPictureTile(16185, Game.Campaign.Map[OldIsland, Game.Campaign.Hero.X, Game.Campaign.Hero.Y + 1]);
  DrawPictureTile(16197, Game.Campaign.Map[OldIsland, Game.Campaign.Hero.X + 1, Game.Campaign.Hero.Y + 1]);
  DrawPictureTile(16209, Game.Campaign.Map[OldIsland, Game.Campaign.Hero.X + 2, Game.Campaign.Hero.Y + 1]);
  DrawPictureTile(20961, Game.Campaign.Map[OldIsland, Game.Campaign.Hero.X - 2, Game.Campaign.Hero.Y + 2]);
  DrawPictureTile(20973, Game.Campaign.Map[OldIsland, Game.Campaign.Hero.X - 1, Game.Campaign.Hero.Y + 2]);
  DrawPictureTile(20985, Game.Campaign.Map[OldIsland, Game.Campaign.Hero.X, Game.Campaign.Hero.Y + 2]);
  DrawPictureTile(20997, Game.Campaign.Map[OldIsland, Game.Campaign.Hero.X + 1, Game.Campaign.Hero.Y + 2]);
  DrawPictureTile(21009, Game.Campaign.Map[OldIsland, Game.Campaign.Hero.X + 2, Game.Campaign.Hero.Y + 2]);
  {$IFDEF LAPLAND}end;{$ENDIF}
  DrawMaskedTile(11385, 6, 1);
  Delay(50);
  DrawMaskedTile(11385, 6, 2);
  Delay(50);
  DrawMaskedTile(11385, 6, 4);
  Delay(50);
  DrawMaskedTile(11385, 6, 8);
  Delay(50);
end;

begin
  if Game.Campaign.MagicPower = 0 then
  begin
    ShowNotice(5);
    goto Finished
  end;

  DialogBegin(DialogMin);
  HeaderPrompt(2);
  OldIsland := Game.Campaign.Island;
  {$IFDEF LAPLAND}WasNorth := InLapland;{$ENDIF}
  Game.Runtime.MagicCastSucceeded := false;
  Total := 0;
  DialogText(false, 6, 0, 'Ž‹ŠŽ‚Ž„…–    -     C’€ˆŠ');
  DialogText(false, 4, 2, '’…‹…Ž’       (1) Ž‘’€Ž‚Š€ ‚…Œ…ˆ');
  DialogText(false, 4, 3, '€‡ŒŽ†…ˆ…    (2) CMˆ-ˆ-ˆŽ!');
  DialogText(false, 4, 4, '˜€Ž‚€Ÿ ŒŽ‹ˆŸ (3) ……•Ž„ Š ‡€ŒŠ“');
  DialogText(false, 4, 5, 'ŒŽŽ‡          (4) ……•Ž„ Š ƒŽŽ„“');
  DialogText(false, 4, 6, '„“ˆŠ€        (5) „€’œ €Œˆž');
  DialogText(false, 4, 7, '‚Ž‘Š…˜…ˆ…    (6) Š‚€‡ˆ €‚’Žˆ’…’');
  DialogText(false, 4, 8, 'ˆ”…Š–ˆŸ       (7) „€’œ ‚Ž‹˜…‘’‚Ž');
  DialogText(true, 48, 0, 'Ž¡é¥¥');
  DialogText(true, 46, 1, 'ª®«¨ç¥áâ¢®');

  for I := 0 to 13 do
  begin
    Str(Game.Campaign.Scrolls[I]: 2, Game.Runtime.TextBuffer);
    Inc(Total, Game.Campaign.Scrolls[I]);

    if I < 7 then
    begin
      X := 43;
      Y := I
    end
    else
    begin
      X := 2;
      Y := (I - 7)
    end;

    DialogText(false, X - 2, Y + 2, Game.Runtime.TextBuffer);
  end;

  Str(Total, Game.Runtime.TextBuffer);
  DialogText(true, 50, 3, Game.Runtime.TextBuffer);
  MenuSpan(19, 24);
  Game.Runtime.LastScan := MenuSelect(1, 7, 2, MenuCancel + MenuScan);

  if Game.Runtime.LastScan = 1 then goto RestoreHeader;
  ToCastle := Game.Runtime.LastScan = 4;
  case Game.Runtime.LastScan of
    2: if Game.Campaign.Scrolls[0] > 0 then CastTimeStop
    else ShowNotice(0);
    3: if Game.Campaign.Scrolls[1] > 0 then
    begin
      if Game.Campaign.MagicPower > 5 then Game.Campaign.EnemyGrace := Game.Campaign.MagicPower
      else Game.Campaign.EnemyGrace := Game.Campaign.MagicPower * 3;
      Game.Runtime.MagicCastSucceeded := true;
      Dec(Game.Campaign.Scrolls[1]);
      CopyRecord(0, 5, 2880, Game.Runtime.CalmArmyPicture, Game.Runtime.PictureBanks[0]);
    end
    else ShowNotice(0);
    4: if Game.Campaign.Scrolls[2] > 0 then CastleTeleport
    else ShowNotice(0);
    5: if Game.Campaign.Scrolls[3] > 0 then TownTeleport
    else ShowNotice(0);
    6: if Game.Campaign.Scrolls[4] > 0 then SummonArmy
    else ShowNotice(0);
    7: if Game.Campaign.Scrolls[5] > 0 then
    begin
      Game.Campaign.LeadershipBonus := Game.Campaign.LeadershipBonus + Game.Campaign.MagicPower * 50;
      Game.Runtime.MagicCastSucceeded := true;
      Dec(Game.Campaign.Scrolls[5]);
    end
    else ShowNotice(0);
    8: if Game.Campaign.Scrolls[6] > 0 then GiftScroll
    else ShowNotice(0);
  end;

  if Game.Runtime.MagicCastSucceeded then
  begin
    AnimateSpell;
    if ToCastle then ArrivalEncounter;
  end;
RestoreHeader:
  HeaderPrompt(0);
Finished:
end;
end.
