unit KBWorld;
{$G+,R-,S-,I+,A+}

interface

uses KBTypes;

type
  TSpaceKind = (AnyGrass, SafeGrass, ShiftGrass, ShipSpace);

procedure ForgetDiscovery;

function NearestTile(Island, CX, CY: byte; var NX, NY: byte; Kind: TSpaceKind): boolean;

function DwellingReady(Species: byte): boolean;

function ExitAt(Island, X, Y: byte): boolean;

function RandomLand(Island, Code: byte; var NX, NY: byte): boolean;

procedure PlaceRoamingObject(Island, Code: byte; var P: TPosition);

procedure LeaveMageTile(Island: byte; var Position: TPosition);

procedure EnterIsland(Island: byte);

procedure RelocateArmy(Island, Slot: byte);

function FindWanderingArmy(Island, X, Y: byte): shortint;

procedure DisconnectShore(Island, X, Y: byte);
function FloodTile(Island, X, Y: byte): byte;

implementation

uses {$IFDEF LAPLAND}LapState, {$ENDIF}KBState, KBMusic, KBMap, KBGfx;

procedure ForgetDiscovery;
begin
  {$IFDEF LAPLAND}ForgetNorth;{$ENDIF}
  FillChar(Game.Campaign.Flags.Discovery, SizeOf(Game.Campaign.Flags.Discovery), 0);
  FillChar(KnownArmies, SizeOf(KnownArmies), 0);
  FillChar(Game.Campaign.VisitedCastles, SizeOf(Game.Campaign.VisitedCastles), 0);
  FillChar(Game.Campaign.VisitedTowns, SizeOf(Game.Campaign.VisitedTowns), 0);
  FillChar(Game.Campaign.VisitedGarrisons, SizeOf(Game.Campaign.VisitedGarrisons), 0);
  FillChar(Game.Campaign.VisitedDwellings, SizeOf(Game.Campaign.VisitedDwellings), 0);
end;

function DwellingReady(Species: byte): boolean;
begin
  case Species of
    10..14: DwellingReady := Game.Campaign.MagicPower >= 1;
    15..19: DwellingReady := Game.Campaign.MagicPower >= 3;
    20..21: DwellingReady := Game.Campaign.MagicPower >= 5;
    22..24: DwellingReady := Game.Campaign.MagicPower >= 11;
  else DwellingReady := true;
  end;
end;

function DwellingAt(Island, X, Y: byte; AllSites: boolean): boolean;
var
  I: byte;
begin
  for I := 0 to 7 do
    if (Game.Campaign.Dwellings[Island, I].X = X) and (Game.Campaign.Dwellings[Island, I].Y = Y) then
    begin
      DwellingAt := AllSites or DwellingReady(Game.Campaign.Dwellings[Island, I].Species);
      Exit;
    end;
  DwellingAt := false;
end;

function ExitAt(Island, X, Y: byte): boolean;
var
  I: byte;
begin
  ExitAt := true;
  for I := 1 to 2 do
    if (Game.Campaign.Underground[Island, I].X + 1 = X) and (Game.Campaign.Underground[Island, I].Y = Y) then Exit;
  ExitAt := false;
end;

function FreeLand(Island, X, Y: byte): boolean;
begin
  FreeLand := (Game.Campaign.Map[Island, X, Y] = 0) and
    ((Island <> Game.Campaign.Island) or (X <> Game.Campaign.Hero.X) or (Y <> Game.Campaign.Hero.Y)) and
    ((Island <> Game.Campaign.HiddenSpellIsland) or (X <> Game.Campaign.HiddenSpellPosition.X) or
      (Y <> Game.Campaign.HiddenSpellPosition.Y)) and
    not ExitAt(Island, X, Y);
end;

{ При сдвиге заняты лишь те места, где жилища уже открываются. }
function TileFits(Island, X, Y: byte; Kind: TSpaceKind): boolean;
begin
  if Kind = ShipSpace then
    TileFits := (X in [2..63]) and (Y in [2..63]) and
      (Game.Campaign.Map[Island, X, Y] in [4, 48..63]) and
      ((Island <> Game.Campaign.Island) or (X <> Game.Campaign.Hero.X) or (Y <> Game.Campaign.Hero.Y)) and
      ((Island <> 5) or (X <> Game.Runtime.RegrowthPosition.X) or (Y <> Game.Runtime.RegrowthPosition.Y)) and
      not DwellingAt(Island, X, Y, false)
  else TileFits := (Game.Campaign.Map[Island, X, Y] = 0) and
    ((Kind = AnyGrass) or (FreeLand(Island, X, Y) and not DwellingAt(Island, X, Y, Kind = SafeGrass)));
end;

function NearestTile(Island, CX, CY: byte; var NX, NY: byte; Kind: TSpaceKind): boolean;
var
  X, Y, Direction, Span, I: integer;

begin
  { Спираль по часовой стрелке. Две стороны каждой длины, до края карты 66 на 66. }
  X := CX;
  Y := CY;
  Direction := -1;
  for Span := 1 to 130 do
  begin
    for I := 1 to 2 * Span do
    begin
      if I <= Span then Inc(Y, Direction) else Dec(X, Direction);
      if (X >= 0) and (X <= 65) and (Y >= 0) and (Y <= 65) and TileFits(Island, X, Y, Kind) then
      begin
        NX := X;
        NY := Y;
        NearestTile := true;
        Exit;
      end;
    end;
    Direction := -Direction;
  end;
  NearestTile := false;
end;

function RandomLand(Island, Code: byte; var NX, NY: byte): boolean;
var
  X, Y, I: byte;

  function Available: boolean;
  var
    Tile: byte;
    Valid: boolean;
  begin
    Tile := Game.Campaign.Map[Island, X, Y];
    if Code = 23 then
      Valid := ((Tile = 0) or (Tile > 64)) and not DwellingAt(Island, X, Y, true) and not ExitAt(Island, X, Y) and
        ((Y = 0) or not (Game.Campaign.Map[Island, X, Y - 1] in [2, 18, 22]))
    else Valid := (Tile = 0) and ((Code = 0) or (Island <> Game.Campaign.Island) or
      (X <> Game.Campaign.Hero.X) or (Y <> Game.Campaign.Hero.Y));
    Available := Valid;
    if Valid then
    begin
      NX := X;
      NY := Y;
    end;
  end;

begin
  RandomLand := true;
  for I := 1 to 128 do
  begin
    X := Random(65);
    Y := Random(65);
    if Available then Exit;
  end;
  for X := 0 to 64 do
    for Y := 0 to 64 do
      if Available then Exit;
  RandomLand := false;
end;

procedure PlaceRoamingObject(Island, Code: byte; var P: TPosition);
begin
  if not RandomLand(Island, Code, P.X, P.Y) then
  begin
    if (Code <> 28) or (Island <> Game.Campaign.Island) or
      not (Game.Campaign.Map[Island, P.X, P.Y] in [9, 10]) then Exit;
    MageItem := Game.Campaign.Map[Island, P.X, P.Y];
  end;
  Game.Campaign.Map[Island, P.X, P.Y] := Code;
end;

procedure LeaveMageTile(Island: byte; var Position: TPosition);
begin
  if Game.Campaign.Map[Island, Position.X, Position.Y] <> 28 then Exit;
  Game.Campaign.Map[Island, Position.X, Position.Y] := MageItem;
  MageItem := 0;
end;

procedure EnterIsland(Island: byte);
begin
  with Game.World.WizardPosition do
    if Game.Campaign.Map[Game.Campaign.Island, X, Y] = 12 then Game.Campaign.Map[Game.Campaign.Island, X, Y] := 0;
  LeaveMageTile(Game.Campaign.Island, Game.World.MagePosition);

  if Island = 0 then Island := Random(5) + 1;
  if Island > 5 then Island := 5;
  PlaceRoamingObject(Island, 12, Game.World.WizardPosition);
  PlaceRoamingObject(Island, 28, Game.World.MagePosition);
  if Island <> Game.Campaign.Island then ResetMapView;
  Game.Campaign.Island := Island;
  SyncMusic;
end;

procedure RelocateArmy(Island, Slot: byte);
begin
  if not RandomLand(Island, 5, Game.World.GenerationX, Game.World.GenerationY) then
  begin
    with Game.Campaign.WanderingArmies[Island, Slot] do
      if (X <> 255) and (Game.Campaign.Map[Island, X, Y] in [9, 10]) then
      begin
        ArmyItems[Island, Slot] := Game.Campaign.Map[Island, X, Y];
        Game.Campaign.Map[Island, X, Y] := 5;
      end;
    Exit;
  end;
  Exclude(KnownArmies[Island], Slot);
  Game.Campaign.WanderingArmies[Island, Slot].X := Game.World.GenerationX;
  Game.Campaign.WanderingArmies[Island, Slot].Y := Game.World.GenerationY;
  Game.Campaign.Map[Island, Game.World.GenerationX, Game.World.GenerationY] := 5;
end;

function FindWanderingArmy(Island, X, Y: byte): shortint;
var
  I: shortint;

begin
  FindWanderingArmy := -1;
  for I := 0 to 20 do
    if (Game.Campaign.WanderingArmies[Island, I].X = X) and
      (Game.Campaign.WanderingArmies[Island, I].Y = Y) then
    begin
      FindWanderingArmy := I;
      Exit;
    end;
end;

function UpdateShore(Island, X, Y: byte; Flood: boolean): byte;
var
  Tile: byte;

  procedure Link(var Neighbor: byte; Here, There: byte);
  begin
    if Flood then
    begin
      if not (Neighbor in [48..63]) then Exit;
      Tile := Tile or Here;
      Neighbor := Neighbor or There;
    end
    else if Neighbor in [32..63] then Neighbor := Neighbor and not There;
  end;

  procedure Update(var Neighbor: byte; Here, There: byte);
  begin
    if (Neighbor = 14) and (Game.Campaign.ShipBackground in [48..63]) then
    begin
      Link(Game.Campaign.ShipBackground, Here, There);
      ComposeTile(Game.Campaign.ShipBackground);
    end
    else Link(Neighbor, Here, There);
  end;

begin
  Tile := 48;
  Update(Game.Campaign.Map[Island, X, Y - 1], 1, 2);
  Update(Game.Campaign.Map[Island, X, Y + 1], 2, 1);
  Update(Game.Campaign.Map[Island, X - 1, Y], 4, 8);
  Update(Game.Campaign.Map[Island, X + 1, Y], 8, 4);
  UpdateShore := Tile;
end;

procedure DisconnectShore(Island, X, Y: byte);
begin
  UpdateShore(Island, X, Y, false);
end;

function FloodTile(Island, X, Y: byte): byte;
begin
  FloodTile := UpdateShore(Island, X, Y, true);
end;

end.
