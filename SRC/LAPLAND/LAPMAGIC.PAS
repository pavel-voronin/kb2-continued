unit LapMagic;
{$G+,R-,S-,I+,A+}

interface

procedure LapTeleport(ToCastle: boolean);

implementation

uses KBState, KBTypes, KBTables, KBWorld, KBUI, KBView, KBLap, LapText, LapState;

{ Для меню добавляем одну строку после обычных мест. Оба журнала
  кампании остаются в исходном формате даже при всех 25 посещенных местах. }
procedure LapTeleport(ToCastle: boolean);
var
  Places: array[0..25] of TContract;
  Count, Cursor, Island, Slot, X, Y, TX, TY: byte;
  North, OtherLand, CanLand: boolean;

  function Caption(Index: byte): string;
  begin
    with Places[Index] do
      if Island = 7 then
      begin
        if ToCastle then Caption := LapCastleName else Caption := LapTownName
      end
      else if InLapland and (Island = 4) then
      begin
        if ToCastle then Caption := CastleNames[Lap^.Land.Forts[Slot].Name]
        else Caption := TownNames[Lap^.Land.Towns[Slot].Name]
      end
      else if ToCastle then Caption := CastleNames[Game.Campaign.Castles[Island, Slot].Name]
      else Caption := TownNames[Game.Campaign.Towns[Island, Slot].Name]
  end;

  function Landing: boolean;
  var
    DX, DY: shortint;
  begin
    Landing := true;
    for DX := -1 to 1 do
      for DY := -1 to 1 do
        if Game.Campaign.Map[Island, TX + DX, TY + DY] = 0 then
        begin
          X := TX + DX;
          Y := TY + DY;
          Exit
        end;
    Landing := NearestTile(Island, TX, TY, X, Y, SafeGrass)
  end;

begin
  if ToCastle then
  begin
    HeaderPrompt(12);
    Move(Game.Campaign.VisitedCastles, Places, SizeOf(Places))
  end
  else
  begin
    HeaderPrompt(13);
    Move(Game.Campaign.VisitedTowns, Places, SizeOf(Places))
  end;
  Count := 0;
  while (Count < 25) and (Places[Count].Island <> 0) do Inc(Count);
  if not Lap^.Closed and ((ToCastle and Lap^.CastleKnown) or (not ToCastle and Lap^.TownKnown)) then
  begin
    Places[Count].Island := 7;
    Places[Count].Slot := 1;
    Inc(Count)
  end;
  if Count = 0 then
  begin
    if ToCastle then ShowNotice(2) else ShowNotice(4);
    Exit
  end;
  if Count < DialogMin then
  begin
    DrawAdventureField;
    LapDialog(0, Count - 1)
  end
  else DialogBegin(DialogMin);
  for Cursor := 0 to Count - 1 do
    DialogText(false, Cursor div 9 * 11, Cursor mod 9, Caption(Cursor));
  Cursor := 0;
  repeat
    MenuBrowse(Cursor, Count - 1, 11, Caption(Cursor))
  until Game.Runtime.LastScan in [1, 28];
  if Game.Runtime.LastScan = 1 then Exit;
  Island := Places[Cursor].Island;
  Slot := Places[Cursor].Slot;
  North := Island = 7;
  if North then Island := 4;
  { Проверка до расхода свитка и до закрытия обратного пути.
    В слоте 4 временно показываем целевую сторону перехода. }
  OtherLand := (Island = 4) and (North <> InLapland);
  if OtherLand then SwapLand;
  if ToCastle then
  begin
    X := Game.Campaign.Castles[Island, Slot].X;
    Y := Game.Campaign.Castles[Island, Slot].Y + 1;
    CanLand := true
  end
  else
  begin
    TX := Game.Campaign.Towns[Island, Slot].X;
    TY := Game.Campaign.Towns[Island, Slot].Y;
    CanLand := Landing
  end;
  if OtherLand then SwapLand;
  if not CanLand then Exit;
  if North then ArriveNorth(false)
  else
  begin
    LeaveNorth;
    EnterIsland(Island);
    if not ToCastle and not Landing then
      case Game.Campaign.Map[Island, X, Y] of
        12: Game.Campaign.Map[Island, X, Y] := 0;
        28: LeaveMageTile(Island, Game.World.MagePosition)
      end
  end;
  if ToCastle then Dec(Game.Campaign.Scrolls[2]) else Dec(Game.Campaign.Scrolls[3]);
  Game.Campaign.Hero.X := X;
  Game.Campaign.Hero.Y := Y;
  Game.World.GenerationX := X;
  Game.World.GenerationY := Y;
  Game.Runtime.MagicCastSucceeded := true
end;

end.
