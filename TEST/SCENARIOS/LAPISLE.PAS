program LapIsle;
{$G+,R-,S-,I+,A+}
{$M 16384,0,655360}

uses KBState, KBStart, KBArt, KBWorld, KBFiles, KBTables, KBAdvent, KBSess, KBView, KBVet,
  KBRandom, KBGfx, KBMotion, LapState, LapWorld;

const
  Residents: array[0..4] of byte = (1, 9, 10, 19, 22);
  Guards: array[0..4] of byte = (5, 13, 19, 21, 23);
  Sizes: array[boolean, 0..4] of word = ((280, 250, 40, 22, 1), (560, 500, 80, 47, 1));
var
  Level, I, J, Stacks, Water: byte;
  MapFile: file;

procedure Check(OK: boolean; const Message: string);
var
  F: text;
begin
  if OK then Exit;
  Assign(F, 'ISLE.ERR');
  Rewrite(F);
  WriteLn(F, Level, ' ', Message);
  Close(F);
  Halt(1);
end;

procedure CheckShip;
begin
  with Game.Campaign do
  begin
    Check(not Game.Runtime.HeroOnShip and Flags.ShipOwned, 'Ship ownership');
    Check((Ship.X = LapSeaX) and (Ship.Y = LapSeaY) and (ShipIsland = 4), 'Ship position');
    Check((Map[4, Ship.X, Ship.Y] = 14) and (ShipBackground = Water), 'Mooring');
    Check(Map[4, Hero.X, Hero.Y] = 0, 'Dry landing');
  end;
end;

{ Send scan codes to the BIOS queue. The game reads the keys in its own menus. }
procedure Key(Scan, Code: byte); assembler;
asm
  mov ch, Scan
  mov cl, Code
  mov ah, 5
  int $16
end;

procedure Digit(A: byte);
begin
  Key(A + 1, A + 48);
end;

procedure Enter;
begin
  Key(28, 13);
end;

procedure Escape;
begin
  Key(1, 27);
end;

procedure Visit(X, Y: byte);
begin
  DrawAdventureField;
  Game.World.GenerationX := X;
  Game.World.GenerationY := Y;
  VisitLapland(Game.Campaign.Map[4, X, Y], false);
end;

procedure CheckApproach(X, Y, TX, TY: byte);
var
  Forced: boolean;
begin
  with Game.Campaign do
  begin
    Hero.X := X;
    Hero.Y := Y;
    Game.World.GenerationX := TX;
    Game.World.GenerationY := TY;
    Forced := AdvanceNearbyRoamers(X, Y);
    Check((Map[4, TX, TY] = 5) and (FindWanderingArmy(4, TX, TY) = 0), 'Guard intercepts the hero');
    Check((Map[4, 18, 19] = 0) and not Forced, 'Guard leaves the gate');
    Key(49, 110);
    VisitLapland(Map[4, TX, TY], Forced);
    Check((Hero.X = X) and (Hero.Y = Y) and (Map[4, TX, TY] = 5) and not Lap^.CastleKnown, 'Refuse guard');
  end;
end;

procedure CheckVisits;
begin
  with Game.Campaign do
  begin
    Gold := 90000;
    Leadership := 90000;
    ScrollCapacity := 10;
    ContractIsland := 100;
    Hero.X := LapSeaX;
    Hero.Y := LapSeaY;
    Water := Map[4, Hero.X, Hero.Y];
    Flags.ShipOwned := true;
    Game.Runtime.HeroOnShip := true;
    Game.Runtime.PicturePage := FieldOrigin;
    for I := 0 to 9 do ClearArmySlot(I);
    NewArmyStack(0, 23, 20);
    LoadCreatureArt(23);
    CopyRecord(0, 0, 8640, Game.Runtime.PictureBanks[11], Game.Runtime.PictureBanks[10]);
    RestoreControls;

    Digit(1); Enter; Digit(3); Enter; Digit(4); Enter; Digit(5);
    Digit(6); Escape; Digit(7); Escape; Digit(8); Escape;
    Visit(17, 31);
    Check(Lap^.TownKnown and (VisitedTowns[0].Island = 0) and (ContractIsland = 100), 'Town journal');
    Check((Scrolls[10] = 1) and Flags.SiegeEngineOwned and (Gold = 86500), 'Town purchases');
    Check(not Relics[4].Owned and (Game.Runtime.GoodsMarketIsland = 4), 'Town menu');
    SwapLand;
    Check(Game.Runtime.GoodsMarketIsland = 6, 'No market in Alpia shares the prices');
    SwapLand;
    Check(Game.Runtime.GoodsMarketIsland = 4, 'Return to the market');
    Game.World.GenerationX := LapPortX;
    Game.World.GenerationY := LapPortY;
    EncounterLanding;
    Enter;
    Visit(18, 30);
    Check((Map[4, 18, 30] = 0) and (Lap^.Wishes = 1), 'Wish');
    CheckShip;

    Hero.X := 10;
    Hero.Y := 29;
    Digit(3); Enter; Escape;
    Visit(10, 30);
    Check((Army[1].Species = 1) and (Army[1].Count = 3) and (Gold = 86200), 'Hire');
    Hero.X := 8;
    Hero.Y := 27;
    Key(49, 110);
    Visit(8, 26);
    Check((WanderingArmies[4, 5].X = 255) and (Map[4, 8, 26] = 0) and (Army[2].Species = 100), 'Refusal');
    Hero.X := 25;
    Hero.Y := 27;
    UseRandomSeed(20);
    Key(21, 121);
    Visit(25, 26);
    Check((WanderingArmies[4, 4].X = 255) and (Map[4, 25, 26] = 0) and (Army[2].Species = 24), 'Join without snakes');

    Hero.X := 17;
    Hero.Y := 19;
    Key(49, 110);
    Visit(18, 18);
    Check(Lap^.CastleKnown and (VisitedCastles[0].Island = 0) and not LapWon, 'Decline siege');
    UseRandomSeed(18);
    Key(21, 121); Key(68, 0); Enter;
    Visit(18, 18);
    Check(not LapWon and (Game.Runtime.BattleResult = 2) and (Game.Runtime.LastScan = 48), 'F10');
    Check(not Flags.SiegeEngineOwned and not Flags.ArmyAvailable and (EnemyGrace = 40), 'Penalties');
    Check((Hero.X = LapPortX) and (Hero.Y = LapPortY), 'Port after defeat');
    CheckShip;
    Digit(2); Escape;
    Visit(17, 31);
    Check(not Flags.ShipOwned and (Map[4, LapSeaX, LapSeaY] = Water), 'Abandon ship');
    Digit(2); Escape;
    Visit(17, 31);
    Check(Flags.ShipOwned and Game.Runtime.HeroOnShip, 'Buy ship');
  end;
end;

begin
  SetGraphicsMode(1);
  InitializeRuntime;
  Game.Runtime.TownPictureLoaded := false;
  Game.Runtime.SoundDisabled := true;
  Game.Runtime.MusicDisabled := true;
  LoadTitle;
  LoadGameArtwork;
  ResetLap;
  Game.Campaign.Map[4, 18, 18] := 64;
  SwapLand;
  Game.Campaign.Island := 4;
  Assign(MapFile, 'ISLE.BIN');
  Rewrite(MapFile, 1);
  for Level := 3 to 6 do
  begin
    Game.Campaign.Difficulty := Level;
    BuildLapland;
    with Game.Campaign do
    begin
      Check((Map[4, LapSeaX, LapSeaY] in [48..63]) and (Map[4, LapPortX, LapPortY] = 0), 'Port');
      with Towns[4, 1] do
        Check((Map[4, X, Y] = 7) and (Abs(X - LapSeaX) <= 1) and (Abs(Y - LapSeaY) <= 1), 'Town');
      with Castles[4, 1] do
      begin
        Check((X = 18) and (Y = 18) and (Map[4, X, Y] = 2) and not Owned, 'Castle');
        Check((Map[4, X, Y + 1] = 5) and (FindWanderingArmy(4, X, Y + 1) = 0), 'Guard at castle gate');
        Check(Map[4, 18, 23] = 0, 'Old guard position');
        for I := 0 to 4 do
          Check((Species[I] = Guards[I]) and (Counts[I] = Sizes[Level <= 4, I]), 'Garrison');
      end;
      for I := 0 to 4 do
        with Dwellings[4, I] do
          Check((Map[4, X, Y] = 8) and (Species = Residents[I]) and
            (Count = WeeklyDwellingCapacities[Species]), 'Dwelling');
      for I := 0 to 20 do
        with WanderingArmies[4, I] do
          if I > 5 then Check(X = 255, 'Extra army')
          else
          begin
            Check((Map[4, X, Y] = 5) and (FindWanderingArmy(4, X, Y) = I), 'Army position');
            Stacks := 0;
            for J := 0 to 4 do
              if Species[J] < 100 then
              begin
                Check((Species[J] <> 15) and (Counts[J] > 0), 'Army stack');
                Inc(Stacks);
              end;
            Check((Stacks > 1) = (I < 4), 'Army type');
          end;
      BlockWrite(MapFile, Map[4], SizeOf(Map[4]));
      case Level of
        3: CheckApproach(18, 21, 18, 20);
        4: CheckApproach(16, 18, 17, 19);
        5: CheckApproach(20, 18, 19, 19);
      end;
    end;
  end;
  with Game.Campaign do
  begin
    Hero.X := LapSeaX;
    Hero.Y := LapSeaY;
    Water := Map[4, Hero.X, Hero.Y];
    Flags.ShipOwned := true;
    Game.Runtime.HeroOnShip := true;
    Game.World.GenerationX := LapPortX;
    Game.World.GenerationY := LapPortY;
    LapLanding;
    CheckShip;
    Check((Hero.X = LapPortX) and (Hero.Y = LapPortY), 'Landing at the port');
    Hero.X := 17;
    Hero.Y := 19;
    Map[4, LapPortX, LapPortY] := FloodTile(4, LapPortX, LapPortY);
    Water := Water or 1;
    LapLanding;
    CheckShip;
    Check((Abs(Hero.X - LapPortX) <= 1) and (Abs(Hero.Y - LapPortY) <= 1), 'Flooded port');
    SwapLand;
    Check(Map[4, 18, 18] = 64, 'Alpia');
    SwapLand;
    CheckShip;
  end;
  BuildLapland;
  CheckVisits;
  CleanupGame;
  BlockWrite(MapFile, Level, 1);
  Close(MapFile);
end.
