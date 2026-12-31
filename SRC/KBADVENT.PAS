unit KBAdvent;
{$G+,R-,S-,I+,A+}

interface

uses KBTypes;

function CountRitualSpells: byte;

procedure PlaceHiddenSpell;

procedure RandomHeroLanding;

procedure AbandonShip;

procedure TransmuteDwellings(Island: byte);

procedure RefreshRoamingArmyArt;

procedure RefreshDwellings;

procedure MoveRoamer(Island, Tile: byte; var Position: TPosition);

procedure EncounterLanding;

implementation

uses {$IFDEF LAPLAND}
    LapState,
    {$ENDIF}KBTown, KBFiles, KBGfx, KBTables, KBWorld, KBSound, Crt, KBState;

function CountRitualSpells: byte;
var
  I, Count: byte;

begin
  Count := 0;
  for I := 0 to 7 do if Game.Campaign.Flags.SpellAvailable[I] then Inc(Count);
  CountRitualSpells := Count;
end;

procedure PlaceHiddenSpell;
var
  Island: byte;
begin
  {$IFDEF LAPLAND}if InLapland then Exit;{$ENDIF}
  if CountRitualSpells < 8 then
  begin
    Island := Random(49) div 10 + 1;
    if not RandomLand(Island, 23, Game.Campaign.HiddenSpellPosition.X, Game.Campaign.HiddenSpellPosition.Y) then Exit;
    Game.Campaign.HiddenSpellIsland := Island;
    repeat
      Game.Campaign.HiddenSpellEffect := Random(79) div 10
    until not Game.Campaign.Flags.SpellAvailable[Game.Campaign.HiddenSpellEffect];
  end;
end;

procedure RandomHeroLanding;
begin
  RandomLand(Game.Campaign.Island, 0, byte(Game.Campaign.Hero.X), byte(Game.Campaign.Hero.Y));
end;

procedure AbandonShip;
begin
  {$IFDEF LAPLAND}if ForgetFarShip then Exit;{$ENDIF}
  if Game.Campaign.Map[Game.Campaign.ShipIsland, Game.Campaign.Ship.X, Game.Campaign.Ship.Y] = 14 then
    Game.Campaign.Map[Game.Campaign.ShipIsland, Game.Campaign.Ship.X, Game.Campaign.Ship.Y] :=
      Game.Campaign.ShipBackground;
  Game.Campaign.Flags.ShipOwned := false;
end;

procedure RevealDwelling(Island, X, Y, Species: byte);
var
  Tile, NX, NY: byte;
  Slot: shortint;
  HeroHere: boolean;

  procedure RestoreShore;
  begin
    if (Tile = 14) or (HeroHere and Game.Runtime.HeroOnShip) then
    begin
      if not NearestTile(Island, X, Y, NX, NY, ShipSpace) then Exit;
    end
    else if HeroHere then
      if not NearestTile(Island, X, Y, NX, NY, ShiftGrass) then Exit;

    DisconnectShore(Island, X, Y);

    if Tile = 14 then
    begin
      Game.Campaign.Ship.X := NX;
      Game.Campaign.Ship.Y := NY;
      Game.Campaign.ShipBackground := Game.Campaign.Map[Island, NX, NY];
      Game.Campaign.Map[Island, NX, NY] := 14;
      ComposeTile(Game.Campaign.ShipBackground);
    end
    else if HeroHere then
    begin
      Game.Campaign.Hero.X := NX;
      Game.Campaign.Hero.Y := NY;
    end;
    Game.Campaign.Map[Island, X, Y] := 8;
  end;

begin
  if not DwellingReady(Species) then Exit;

  Tile := Game.Campaign.Map[Island, X, Y];
  HeroHere := (Island = Game.Campaign.Island) and (Game.Campaign.Hero.X = X) and (Game.Campaign.Hero.Y = Y);
  if Tile in [4, 14, 32..63] then
  begin
    RestoreShore;
    Exit;
  end;
  if not (Tile in [0, 5, 9, 10, 12, 28]) then Exit;
  if Tile = 5 then
  begin
    Slot := FindWanderingArmy(Island, X, Y);
    if Slot < 0 then Exit;
  end;
  if Tile <> 0 then
  begin
    if not NearestTile(Island, X, Y, NX, NY, ShiftGrass) then Exit;
    Game.Campaign.Map[Island, NX, NY] := Tile;
  end;

  if HeroHere then
    if not NearestTile(Island, X, Y, byte(Game.Campaign.Hero.X), byte(Game.Campaign.Hero.Y), ShiftGrass) then
    begin
      if Tile <> 0 then Game.Campaign.Map[Island, NX, NY] := 0;
      Exit;
    end;

  { Предмет под армией или магом переезжает вместе с ними. }
  case Tile of
    5: begin
      Game.Campaign.WanderingArmies[Island, Slot].X := NX;
      Game.Campaign.WanderingArmies[Island, Slot].Y := NY;
    end;
    12: begin
      Game.World.WizardPosition.X := NX;
      Game.World.WizardPosition.Y := NY;
    end;
    28: begin
      Game.World.MagePosition.X := NX;
      Game.World.MagePosition.Y := NY;
    end;
  end;
  Game.Campaign.Map[Island, X, Y] := 8;
end;

procedure TransmuteDwellings(Island: byte);
var
  I, Species, Tier: byte;

begin
  case Game.Campaign.MagicPower of
    0, 1: Exit;
    2..5: Tier := 2;
    6..10: Tier := 3;
    11..20: Tier := 4;
  else Tier := 5;
  end;

  for I := 0 to 7 do
  begin
    Species := WanderingSpeciesBases[Tier] + Random(148) div 10;

    if Species > WanderingSpeciesBases[Tier] + 9 then Dec(Species, 5);
    if Game.Campaign.Dwellings[Island, I].Species <> Species then
      Game.Campaign.VisitedDwellings[Island] := Game.Campaign.VisitedDwellings[Island] and not (1 shl I);
    Game.Campaign.Dwellings[Island, I].Species := Species;
    Game.Campaign.Dwellings[Island, I].Count := WeeklyDwellingCapacities[Species];
  end;
  for I := 0 to 7 do
    with Game.Campaign.Dwellings[Island, I] do RevealDwelling(Island, X, Y, Species);
end;

procedure RefreshRoamingArmyArt;
begin
  if Game.Campaign.EnemyGrace > 0 then CopyRecord(0, 5, 2880, Game.Runtime.CalmArmyPicture,
    Game.Runtime.PictureBanks[0])
  else CopyRecord(0, 5, 2880, Game.Runtime.PictureBanks[13], Game.Runtime.PictureBanks[0]);
end;

procedure RefreshDwellings;
var
  I, Island: byte;
begin
  for Island := 1 to 5 do
    for I := 0 to 7 do
      with Game.Campaign.Dwellings[Island, I] do RevealDwelling(Island, X, Y, Species);
  if Game.Campaign.MagicPower in [1, 3, 5, 11] then PlayCue(5);
end;

procedure MoveRoamer(Island, Tile: byte; var Position: TPosition);
var
  X, Y: byte;

  procedure LeaveTile;
  begin
    if Tile = 28 then LeaveMageTile(Island, Position)
    else Game.Campaign.Map[Island, Position.X, Position.Y] := 0;
  end;

begin
  {$IFDEF LAPLAND}if InLapland then Exit;{$ENDIF}
  if Game.Campaign.Map[Island, Position.X, Position.Y] <> Tile then
  begin
    { При прибытии могло не хватить места. Чужую клетку не освобождаем. }
    if RandomLand(Island, Tile, Position.X, Position.Y) then
      Game.Campaign.Map[Island, Position.X, Position.Y] := Tile;
    Exit;
  end;
  if PRoamingActor(@Position)^.Age > Game.Campaign.Difficulty then
  begin
    PRoamingActor(@Position)^.Age := 0;
    LeaveTile;
    PlaceRoamingObject(Island, Tile, Position);
  end
  else
  begin
    Inc(PRoamingActor(@Position)^.Age);
    X := Position.X;
    Y := Position.Y;
    Game.Runtime.RoamerDirection := Random(79) div 10;

    case Game.Runtime.RoamerDirection of
      0: begin
        Dec(X);
        Dec(Y)
      end;

      1: Dec(Y);
      2: begin
        Inc(X);
        Dec(Y)
      end;

      3: Inc(X);
      4: begin
        Inc(X);
        Inc(Y)
      end;

      5: Inc(Y);
      6: begin
        Dec(X);
        Inc(Y)
      end;

      7: Dec(X);
    end;

    if (Game.Campaign.Map[Island, X, Y] = 0) and
      ((X <> Game.Campaign.Hero.X) or (Y <> Game.Campaign.Hero.Y)) then
    begin
      LeaveTile;
      Game.Campaign.Map[Island, X, Y] := Tile;
      Position.X := X;
      Position.Y := Y;
    end;
  end;
end;

procedure EncounterLanding;
begin
  if Game.Runtime.HeroOnShip then
  begin
    Game.Runtime.HeroOnShip := false;
    PlaceShip(Game.Campaign.Hero.X, Game.Campaign.Hero.Y);

    if Game.Campaign.Flags.Heading xor boolean(Game.Campaign.ShipHeading) then MirrorTileArt(6);
    Game.Campaign.ShipHeading := Ord(Game.Campaign.Flags.Heading);
  end;

  Game.Campaign.Hero.X := Game.World.GenerationX;
  Game.Campaign.Hero.Y := Game.World.GenerationY;
end;

end.
