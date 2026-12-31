unit KBLap;
{$G+,R-,S-,I+,A+}

interface

procedure ArriveNorth(Sea: boolean);
procedure LeaveNorth;
procedure LimitNorth;
function SeasonalVisit(Previous: byte; ForcedBattle: boolean): boolean;
procedure MainlandContract;
procedure EventWeek;

implementation

uses KBState, KBWorld, KBView, KBGfx, KBMusic, KBMap, KBCal, KBReport, LapWorld, LapState, LapText;

procedure RefreshLand;
begin
  FieldBuffered := false;
  ResetMapView;
  Game.World.GenerationX := Game.Campaign.Hero.X;
  Game.World.GenerationY := Game.Campaign.Hero.Y
end;

procedure ArriveNorth(Sea: boolean);
var
  X, Y: byte;
begin
  if not InLapland then
  begin
    with Game.World.WizardPosition do
      if Game.Campaign.Map[Game.Campaign.Island, X, Y] = 12 then Game.Campaign.Map[Game.Campaign.Island, X, Y] := 0;
    LeaveMageTile(Game.Campaign.Island, Game.World.MagePosition);
    FillChar(Game.World.WizardPosition, SizeOf(Game.World.WizardPosition), 0);
    FillChar(Game.World.MagePosition, SizeOf(Game.World.MagePosition), 0);
    StorePosition(Lap^.Home);
    Lap^.Here := true;
    SwapLand;
    Game.Campaign.Island := 4;
    if not Lap^.Created then
    begin
      BuildLapland;
      Lap^.Created := true
    end;
    if Lap^.ShipThere then
    begin
      Game.Campaign.Ship := Lap^.North.Ship;
      Game.Campaign.ShipIsland := 4;
      Game.Campaign.ShipBackground := Lap^.North.Background
    end;
    SyncMusic
  end;
  if Sea then
  begin
    X := LapSeaX;
    Y := LapSeaY;
    if not (Game.Campaign.Map[4, X, Y] in [48..63]) then
      NearestTile(4, LapSeaX, LapSeaY, X, Y, ShipSpace);
    Game.Campaign.Hero.X := X;
    Game.Campaign.Hero.Y := Y;
    Game.Campaign.ShipIsland := 4;
    Game.Campaign.Ship.X := 0;
    Game.Campaign.Ship.Y := 0;
    Lap^.ShipThere := true
  end;
  RefreshLand
end;

procedure LeaveNorth;
begin
  if not InLapland then Exit;
  StorePosition(Lap^.North);
  SwapLand;
  Lap^.Here := false;
  Game.Campaign.Island := Lap^.Home.Island;
  if Lap^.Won then
  begin
    Lap^.Closed := true;
    Lap^.TownKnown := false;
    Lap^.CastleKnown := false
  end;
  if Game.Runtime.HeroOnShip then Lap^.ShipThere := false
  else if Lap^.ShipThere then
  begin
    { Владение сохраняется. Только явный отказ освобождает место для покупки. }
    Game.Campaign.ShipIsland := Game.Campaign.Island;
    Game.Campaign.Ship.X := 0;
    Game.Campaign.Ship.Y := 0;
    Game.Campaign.ShipBackground := 48
  end;
  RefreshLand
end;

procedure LimitNorth;
begin
  if InLapland and ((Game.World.GenerationX > 34) or (Game.World.GenerationY > 34)) then
  begin
    Game.World.GenerationX := Game.Campaign.Hero.X;
    Game.World.GenerationY := Game.Campaign.Hero.Y
  end
end;

function SeasonalVisit(Previous: byte; ForcedBattle: boolean): boolean;
var
  Tile: byte;
begin
  SeasonalVisit := true;
  Tile := Game.Campaign.Map[Game.Campaign.Island, Game.World.GenerationX, Game.World.GenerationY];
  if InLapland and (Tile in [2, 5, 7, 8, 9, 10, 18]) then
  begin
    if (Tile = 5) and (Previous <> 5) then DrawAdventureField;
    VisitLapland(Tile, ForcedBattle)
  end
  else if (Tile = 22) and SnowStone(Game.Campaign.Island, Game.World.GenerationX, Game.World.GenerationY) then
    VisitSnowStone
  else SeasonalVisit := false
end;

procedure MainlandContract;
begin
  SwapLand;
  with Game.Campaign do
    ContractReport(Contracts[ContractIsland, ContractSlot].Island,
      Contracts[ContractIsland, ContractSlot].Slot);
  SwapLand
end;

procedure EventWeek;
begin
  BeforeLapSave;
  EndWeek;
  LapWeek;
  AfterLapSave
end;

end.
