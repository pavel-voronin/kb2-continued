unit LapWorld;
{$G+,R-,S-,I+,A+}

interface

const
  LapSeaX = 18;
  LapSeaY = 32;
  LapPortX = 18;
  LapPortY = 31;
  LapHostiles = 4;

procedure BuildLapland;
procedure VisitLapland(Tile: byte; ForcedBattle: boolean);
procedure LapLanding;

implementation

uses KBState, KBWorld, KBAdvent, KBTables, KBView, KBTown, KBDwell, KBVisit, LapState, LapText, LapFort;

procedure BuildLapland;
const
  Residents: array[0..4] of byte = (1, 9, 10, 19, 22);
var
  X, Y, I, Base: byte;

procedure Row(Y: byte; const Line: string);
var
  X, Slot, Tile: byte;
begin
  for X := 2 to 34 do
  begin
    case Line[X - 1] of
      's': Tile := 32;
      '~': Tile := 48;
      'T': Tile := 64;
      '^': Tile := 80;
      '[': Tile := 1;
      ']': Tile := 3;
      'P': begin
        Tile := 2;
        Game.Campaign.Castles[4, 1].X := X;
        Game.Campaign.Castles[4, 1].Y := Y;
      end;
      'Z': begin
        Tile := 7;
        Game.Campaign.Towns[4, 1].X := X;
        Game.Campaign.Towns[4, 1].Y := Y;
      end;
      'a'..'e': begin
        Tile := 8;
        Slot := Ord(Line[X - 1]) - Ord('a');
        Game.Campaign.Dwellings[4, Slot].X := X;
        Game.Campaign.Dwellings[4, Slot].Y := Y;
        Game.Campaign.Dwellings[4, Slot].Species := Residents[Slot];
        Game.Campaign.Dwellings[4, Slot].Count := WeeklyDwellingCapacities[Residents[Slot]];
      end;
      '0'..'5': begin
        Tile := 5;
        Slot := Ord(Line[X - 1]) - Ord('0');
        Game.Campaign.WanderingArmies[4, Slot].X := X;
        Game.Campaign.WanderingArmies[4, Slot].Y := Y;
      end;
      '?': Tile := 9;
      '$': Tile := 10;
    else Tile := 0;
    end;
    Game.Campaign.Map[4, X, Y] := Tile;
  end;
end;

procedure Guard(Slot, A, B, C: byte; NA, NB, NC: word);
var
  Scale: byte;
begin
  if Game.Campaign.Difficulty >= 5 then Scale := 1 else Scale := 2;
  with Game.Campaign.WanderingArmies[4, Slot] do
  begin
    Species[0] := A;
    Species[1] := B;
    Species[2] := C;
    Counts[0] := NA * Scale;
    Counts[1] := NB * Scale;
    Counts[2] := NC * Scale;
  end;
end;

begin
  FillChar(Game.Campaign.Map[4], SizeOf(Game.Campaign.Map[4]), 63);
  FillChar(Game.Campaign.Towns[4], SizeOf(Game.Campaign.Towns[4]), 0);
  FillChar(Game.Campaign.Castles[4], SizeOf(Game.Campaign.Castles[4]), 0);
  FillChar(Game.Campaign.Dwellings[4], SizeOf(Game.Campaign.Dwellings[4]), 0);
  FillChar(Game.Campaign.WanderingArmies[4], SizeOf(Game.Campaign.WanderingArmies[4]), 0);
  for I := 0 to 20 do
    with Game.Campaign.WanderingArmies[4, I] do
    begin
      X := 255;
      FillChar(Species, SizeOf(Species), 100);
    end;
  FillChar(ArmyItems[4], SizeOf(ArmyItems[4]), 0);
  KnownArmies[4] := [];
  Game.Campaign.VisitedDwellings[4] := 0;
  Game.Veterans.Castles[4, 1] := 0;

  { От Звонцов на север идет перевал. Западная тропа огибает его у озера. }
  Row( 2, '~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~');
  Row( 3, '~~~~~~~~~~~~~~~^^^~~~~~~~~~~~~~~~');
  Row( 4, '~~~~~~~~~~~~~^^^$^^~~~~~~~~~~~~~~');
  Row( 5, '~~~~~~~~~~~^^^....^^^~~~~~~~~~~~~');
  Row( 6, '~~~~~~~~~~^^..e.^^..^^~~~TT~~~~~~');
  Row( 7, '~~~~~TT~~^^..^^^^^^..^^~TTTTT~~~~');
  Row( 8, '~~~~TTTTTT..^^.....3..^^T...TT~~~');
  Row( 9, '~~~TT...TT.^^..TTT..^....?T..TT~~');
  Row(10, '~~TT..d....^..TTTTT.^^.TTTTT.TT~~');
  Row(11, '~~Ts.TTT..^^.TT...T..^.TTss...T~~');
  Row(12, '~~~ssTTT..^.....$.T..^..s~ss$.~~~');
  Row(13, '~~~~TT...TT..T....TT.^^ss~~s.~~~~');
  Row(14, '~~~~~T.TTT..TTT^^^TT..^.~~~.^^~~~');
  Row(15, '~~~~TT..T..TT^^^^^^^T...~~..^^^~~');
  Row(16, '~~~TTTT...TT^^..^..^^T..~..^^.^^~');
  Row(17, '~~TT..$.TTT^^..^^^..^^T...^^...^~');
  Row(18, '~~T..~~..TT^...[P]...^T.^^^.2..^~');
  Row(19, '~TT.~~~~..TT....0....T..^^..^^.~~');
  Row(20, '~T.?~~~s.TT...^^.^^...TTTT.^^..~~');
  Row(21, '~TT..sssTT...^^^.^^^T..T...^..~~~');
  Row(22, '~~TT.c.TT..TT^^^.^^^TT...^^..~~~~');
  Row(23, '~~~T......TT^^....^^TT..^^..~~~~~');
  Row(24, '~~~~TT.TTTTT.^^..^^^..T^^..TT~~~~');
  Row(25, '~~~TTT..T....^^^.^^^...T..TTTT~~~');
  Row(26, '~~TT..5...TT..^^1^^..T.4.TT$.TT~~');
  Row(27, '~~T..T..TTTTT..^.^..TTT..T...TT~~');
  Row(28, '~~TTsTT...$TT......TTT..TT..bT~~~');
  Row(29, '~~~ssTT..T....T...T....TT..TT~~~~');
  Row(30, '~~~~~T..aT.TT...?...TT....TT~~~~~');
  Row(31, '~~~~~~TT....TTTZ...TTT..TT~~~~~~~');
  Row(32, '~~~~~~~~TTTTT~~~~~~~TTTT~~~~~~~~~');
  Row(33, '~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~');
  Row(34, '~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~~');

  { Стыки берега, леса и гор в том же порядке, что в KBGen.FrameTerrain. }
  for X := 2 to 34 do
    for Y := 2 to 34 do
    begin
      Base := Game.Campaign.Map[4, X, Y];
      if Base in [32, 48, 64, 80] then
      begin
        if Game.Campaign.Map[4, X, Y - 1] and $f0 = Base then Inc(Game.Campaign.Map[4, X, Y], 1);
        if Game.Campaign.Map[4, X, Y + 1] and $f0 = Base then Inc(Game.Campaign.Map[4, X, Y], 2);
        if Game.Campaign.Map[4, X - 1, Y] and $f0 = Base then Inc(Game.Campaign.Map[4, X, Y], 4);
        if Game.Campaign.Map[4, X + 1, Y] and $f0 = Base then Inc(Game.Campaign.Map[4, X, Y], 8);
      end;
    end;

  Game.Campaign.Towns[4, 1].Scroll := 10;
  for I := 1 to 4 do Game.Campaign.Towns[4, 1].Workers[I] := WorkerCapacities[4, 1, I - 1];
  Guard(0, 19, 20, 21, 30, 10, 8);
  Guard(1, 6, 10, 14, 120, 45, 24);
  Guard(2, 2, 8, 16, 130, 55, 12);
  Guard(3, 9, 6, 18, 90, 55, 16);
  PrepareFort;
end;

procedure LapLanding;
var
  X, Y: byte;
begin
  if Game.Runtime.HeroOnShip then EncounterLanding;
  X := LapPortX;
  Y := LapPortY;
  { На причале может быть армия, а землекопы могли прорыть канал. }
  if Game.Campaign.Map[4, X, Y] <> 0 then
    NearestTile(4, LapPortX, LapPortY, X, Y, AnyGrass);
  Game.Campaign.Hero.X := X;
  Game.Campaign.Hero.Y := Y;
end;

procedure VisitLapland(Tile: byte; ForcedBattle: boolean);
begin
  case Tile of
    2, 18: VisitFort;
    5: WanderingArmyVisit(ForcedBattle);
    7: TownVisit;
    8: DwellingVisit;
    9: begin
      EncounterLanding;
      Game.Campaign.Map[4, Game.World.GenerationX, Game.World.GenerationY] := 0;
      DrawAdventureField;
      Inc(Lap^.Wishes);
      ReadWish(Lap^.Wishes);
    end;
    10: TreasureVisit;
  end;
  Game.Runtime.LastScan := 48;
end;

end.
