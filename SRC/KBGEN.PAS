unit KBGen;
{$G+,R-,S-,I+,A+}

interface

procedure PrepareCampaign(Level: byte);
procedure GenerateWorld(Level: byte);
procedure PlaceInitialHero(Level: byte);

implementation

uses KBRandom, KBTables, Crt, KBState, KBTitles, KBTypes;

var
  PairSeed: longint;

procedure FillIsland(Island, Terrain: byte);
begin
  asm
    mov ax, ds
    mov es, ax
    mov al, Island
    dec al
    xor ah, ah
    mov dx, $1104
    mov cx, dx
    mul dx
    lea di, Game.Campaign.Map
    add di, ax
    mov al, Terrain
    mov ah, al
    shr cx, 1
    rep stosw
  end;
end;

procedure PrepareCampaign(Level: byte);
var
  I: byte;

begin
  PairSeed := RandSeed;
  FillChar(ArmyItems, SizeOf(ArmyItems), 0);
  FillChar(KnownArmies, SizeOf(KnownArmies), 0);
  MageItem := 0;
  FillIsland(1, 0);
  FillIsland(2, 48);
  FillIsland(3, 64);
  FillIsland(4, 80);
  FillIsland(5, 80);
  FillChar(Game.Campaign.WanderingArmies, SizeOf(Game.Campaign.WanderingArmies), 100);
  FillChar(Game.Campaign.Army, SizeOf(Game.Campaign.Army), 100);
  FillChar(Game.Campaign.Scrolls, SizeOf(Game.Campaign.Scrolls), 0);
  FillChar(Game.Campaign.Flags.Discovery, SizeOf(Game.Campaign.Flags.Discovery), 0);
  FillChar(Game.Campaign.Flags.LocalMapOwned, SizeOf(Game.Campaign.Flags.LocalMapOwned), 0);
  FillChar(Game.Campaign.WizardRelations, SizeOf(Game.Campaign.WizardRelations), 0);
  FillChar(Game.Campaign.WizardVisited, SizeOf(Game.Campaign.WizardVisited), 0);
  FillChar(Game.Campaign.Cargo, SizeOf(Game.Campaign.Cargo), 0);
  FillChar(Game.Campaign.CargoMaxPrices, SizeOf(Game.Campaign.CargoMaxPrices), 0);
  FillChar(Game.Campaign.VisitedCastles, SizeOf(Game.Campaign.VisitedCastles), 0);
  FillChar(Game.Campaign.VisitedTowns, SizeOf(Game.Campaign.VisitedTowns), 0);
  FillChar(Game.Campaign.VisitedGarrisons, SizeOf(Game.Campaign.VisitedGarrisons), 0);
  FillChar(Game.Campaign.VisitedDwellings, SizeOf(Game.Campaign.VisitedDwellings), 0);
  FillChar(Game.Campaign.QuestFlags, SizeOf(Game.Campaign.QuestFlags), 3);
  FillChar(Game.Campaign.Flags.SpellAvailable, SizeOf(Game.Campaign.Flags.SpellAvailable), 0);
  FillChar(Game.Campaign.Flags.SpellUsed, SizeOf(Game.Campaign.Flags.SpellUsed), 0);
  Game.Campaign.Mutants[25].Name := 'åìêãÄçíõ1';
  Game.Campaign.Mutants[26].Name := 'åìêãÄçíõ2';
  Game.Campaign.Mutants[27].Name := 'åìêãÄçíõ3';
  Game.Campaign.Mutants[28].Name := 'åìêãÄçíõ4';
  Game.Campaign.Mutants[29].Name := 'åìêãÄçíõ5';

  for I := 0 to 27 do
  begin
    Game.World.TownNamePool[I] := I;
    Game.World.CastleNamePool[I] := I;
  end;

  for I := 0 to 7 do Game.World.SpellColorPool[I] := I;
  for I := 2 to 5 do Game.Campaign.Relics[I].Owned := false;
  Game.Campaign.Relics[2].Artwork := 26;
  Game.Campaign.Relics[3].Artwork := 25;
  Game.Campaign.Relics[4].Artwork := 24;
  Game.Campaign.Relics[5].Artwork := 27;
  Game.Campaign.HighestVisitedIsland := 1;
  Game.Campaign.UnlockedIslands := 1;
  Game.Campaign.ContractIsland := 100;
  Game.Campaign.HiddenSpellIsland := 100;
  Game.Campaign.RitualStoneIsland := 100;
  Game.Campaign.DamageBonus := 0;
  FillChar(Game.Veterans, SizeOf(Game.Veterans), 0);
  ResetTitles;
  Game.Campaign.LeadershipBonus := 0;

  case Level of
    0: begin
      Game.Campaign.Carpenters := 4;
      Game.Campaign.Woodcutters := 6;
      Game.Campaign.Diggers := 0;
      Game.Campaign.Stonecutters := 3;
      Game.Campaign.Difficulty := 6;
      Game.Campaign.MagicPower := 1;
      Game.Campaign.Gold := 20000;
      Game.Campaign.ScrollCapacity := 4;
    end;

    1: begin
      Game.Campaign.Carpenters := 4;
      Game.Campaign.Woodcutters := 4;
      Game.Campaign.Diggers := 0;
      Game.Campaign.Stonecutters := 2;
      Game.Campaign.Difficulty := 5;
      Game.Campaign.MagicPower := 1;
      Game.Campaign.Gold := 15000;
      Game.Campaign.ScrollCapacity := 3;
    end;

    2: begin
      Game.Campaign.Carpenters := 2;
      Game.Campaign.Woodcutters := 3;
      Game.Campaign.Diggers := 0;
      Game.Campaign.Stonecutters := 0;
      Game.Campaign.Difficulty := 4;
      Game.Campaign.MagicPower := 0;
      Game.Campaign.Gold := 10000;
      Game.Campaign.ScrollCapacity := 2;
    end;

    3: begin
      Game.Campaign.Carpenters := 2;
      Game.Campaign.Woodcutters := 2;
      Game.Campaign.Diggers := 0;
      Game.Campaign.Stonecutters := 0;
      Game.Campaign.Difficulty := 3;
      Game.Campaign.MagicPower := 0;
      Game.Campaign.RitualPower := 0;
      Game.Campaign.Gold := 0;
      Game.Campaign.ScrollCapacity := 2;
    end;
  end;

  Game.Campaign.ExtraDays := 0;
  Game.Campaign.Flags.ShipOwned := false;
  Game.Campaign.Flags.SiegeEngineOwned := false;
  Game.Campaign.Flags.ArmyAvailable := false;
  Game.Campaign.Flags.InstructionsShown := false;

  for I := 1 to 4 do
  begin
    Game.World.GenerationX := Random(20);

    if Game.World.GenerationX < 10 then Game.Campaign.Flags.PaperChartPresent[I] := false
    else Game.Campaign.Flags.PaperChartPresent[I] := true;
  end;

  Game.Campaign.Flags.PaperChartPresent[5] := false;
  Game.Campaign.SceneIsland := 1;
  Game.Campaign.ShipHeading := 1;
  RandomizeGame;

  for I := 0 to 7 do
  begin
    repeat
      Game.World.GenerationX := Random(79) div 10;
    until Game.World.SpellColorPool[Game.World.GenerationX] <> 255;
    Game.Campaign.SpellColors[I] := Game.World.GenerationX;
    Game.World.SpellColorPool[Game.World.GenerationX] := 255;
  end;

  Game.Campaign.Island := 1;
  Game.Campaign.Weeks := InitialWeekLimits[Level];
  Game.Campaign.Days := 200;
  Game.Campaign.Income := 500;
  Game.Campaign.Leadership := 50;
  Game.Campaign.EnemyGrace := 40;
  Game.Campaign.MapParts := 0;
  Game.Campaign.TornadoCharges := 0;
  Game.Campaign.Flags.Heading := true;
end;

procedure SelectRiverStart;
begin
  Game.World.GenerationChoice := Random(50);
  if Game.World.GenerationChoice < 12 then
  begin
    Game.World.GenerationX := 5;
    Game.World.GenerationY := Random(65);
  end
  else if Game.World.GenerationChoice < 25 then
  begin
    Game.World.GenerationX := Random(65);
    Game.World.GenerationY := 65;
  end
  else if Game.World.GenerationChoice < 37 then
  begin
    Game.World.GenerationX := 65;
    Game.World.GenerationY := Random(65);
  end
  else
  begin
    Game.World.GenerationX := Random(65);
    Game.World.GenerationY := 5;
  end;
end;

procedure CarveRiver(Level: byte);
label
  RetryTarget;

var
  AlternateX: boolean;
  Budget: word;
  TargetX, TargetY, Major, Minor, Error, StepX, StepY, DiagonalX, DiagonalY: integer;
  SavedMinor, DiagonalIncrement, StraightIncrement: integer;
begin
  AlternateX := true;
  Budget := RiverBudgets[Level, Game.World.GenerationIsland];

  while Budget > 2 do
  begin
  RetryTarget:
    TargetX := Random(65);
    TargetY := Random(65);

    if (Abs(TargetX - Game.World.GenerationX) > 15) or (Abs(TargetY - Game.World.GenerationY) > 15) then goto
    RetryTarget;
    Minor := TargetY - Game.World.GenerationY;
    if Minor < 0 then
    begin
      StepY := -1;
      Minor := -Minor;
    end
    else StepY := 1;
    DiagonalY := StepY;
    Major := TargetX - Game.World.GenerationX;

    if Major < 0 then
    begin
      StepX := -1;
      Major := -Major;
    end
    else StepX := 1;
    DiagonalX := StepX;

    if Major < Minor then
    begin
      StepX := 0;
      Error := Major;
      Major := Minor;
      Minor := Error;
    end
    else StepY := 0;
    SavedMinor := Minor;
    DiagonalIncrement := Minor * 2;
    StraightIncrement := DiagonalIncrement;
    DiagonalIncrement := DiagonalIncrement - Major;
    Error := DiagonalIncrement;
    DiagonalIncrement := DiagonalIncrement - Major;
    Inc(Major);

    while (Budget > 2) and (Major > 0) do
    begin
      if Game.World.GenerationX < 5 then Game.World.GenerationX := 5;

      if Game.World.GenerationY < 5 then Game.World.GenerationY := 5;
      if Game.World.GenerationX > 64 then Game.World.GenerationX := 64;
      if Game.World.GenerationY > 64 then Game.World.GenerationY := 64;
      Game.Campaign.Map[Game.World.GenerationIsland, Game.World.GenerationX, Game.World.GenerationY] := 48;
      Game.Campaign.Map[Game.World.GenerationIsland, Game.World.GenerationX + 1, Game.World.GenerationY] := 48;
      Game.Campaign.Map[Game.World.GenerationIsland, Game.World.GenerationX, Game.World.GenerationY + 1] := 48;

      if Error < 0 then
      begin
        Game.World.GenerationX := Game.World.GenerationX + StepX;
        Game.World.GenerationY := Game.World.GenerationY + StepY;
        Error := Error + StraightIncrement;
      end
      else
      begin
        if AlternateX then Game.World.GenerationX := Game.World.GenerationX + DiagonalX
        else
        begin
          Game.World.GenerationY := Game.World.GenerationY + DiagonalY;
          Error := Error + DiagonalIncrement;
        end;

        AlternateX := not AlternateX;
      end;

      Dec(Budget, 3);
      Dec(Major);
    end;

    Game.World.GenerationX := TargetX;
    Game.World.GenerationY := TargetY;
  end;
end;

procedure ScatterGrass(Level: byte);
var
  Count: word;

begin
  Count := GrassAttempts[Level, Game.World.GenerationIsland];
  while Count > 0 do
  begin
    Game.World.GenerationX := Random(65);
    Game.World.GenerationY := Random(65);
    Game.Campaign.Map[Game.World.GenerationIsland, Game.World.GenerationX, Game.World.GenerationY] := 0;
    Dec(Count);
  end;
end;

procedure ScatterForest(Level: byte);
var
  Count: word;

begin
  Count := ForestAttempts[Level, Game.World.GenerationIsland];
  while Count > 0 do
  begin
    Game.World.GenerationX := Random(65);
    Game.World.GenerationY := Random(65);
    Game.Campaign.Map[Game.World.GenerationIsland, Game.World.GenerationX, Game.World.GenerationY] := 64;
    Dec(Count);
  end;
end;

procedure ScatterMountains(Level: byte);
var
  Count: word;

begin
  Count := MountainAttempts[Level, Game.World.GenerationIsland];
  while Count > 0 do
  begin
    Game.World.GenerationX := Random(65);
    Game.World.GenerationY := Random(65);
    Game.Campaign.Map[Game.World.GenerationIsland, Game.World.GenerationX, Game.World.GenerationY] := 80;
    Dec(Count);
  end;
end;

procedure ScatterSand(Level: byte);
var
  Count: word;

begin
  Count := SandAttempts[Level, Game.World.GenerationIsland];
  while Count > 0 do
  begin
    Game.World.GenerationX := Random(65);
    Game.World.GenerationY := Random(65);
    Game.Campaign.Map[Game.World.GenerationIsland, Game.World.GenerationX, Game.World.GenerationY] := 32;
    Dec(Count);
  end;
end;

procedure PaintDesertRim;
var
  X, Y: byte;

begin
  for Y := 5 to 60 do Game.Campaign.Map[Game.World.GenerationIsland, 5, Y] := 0;
  for Y := 5 to 60 do Game.Campaign.Map[Game.World.GenerationIsland, 60, Y] := 0;

  for X := 6 to 59 do Game.Campaign.Map[Game.World.GenerationIsland, X, 5] := 0;
  for X := 6 to 59 do Game.Campaign.Map[Game.World.GenerationIsland, X, 60] := 0;
  for X := 6 to DesertRimExtent do
    for Y := 6 to 59 do Game.Campaign.Map[Game.World.GenerationIsland, X, Y] := 32;
  for X := 65 - DesertRimExtent to 59 do
    for Y := 6 to 59 do Game.Campaign.Map[Game.World.GenerationIsland, X, Y] := 32;
  for Y := 6 to DesertRimExtent do
    for X := DesertRimExtent to 65 - DesertRimExtent do Game.Campaign.Map[Game.World.GenerationIsland, X, Y] := 32;
  for Y := 65 - DesertRimExtent to 59 do
    for X := DesertRimExtent to 65 - DesertRimExtent do Game.Campaign.Map[Game.World.GenerationIsland, X, Y] := 32;
end;

procedure PaintRiversAndSea(Level: byte);
var
  X, Y: byte;

begin
  SelectRiverStart;
  CarveRiver(Level);

  for X := 0 to 4 do
    for Y := 0 to 65 do Game.Campaign.Map[Game.World.GenerationIsland, X, Y] := 48;
  for X := 65 downto 61 do
    for Y := 0 to 65 do Game.Campaign.Map[Game.World.GenerationIsland, X, Y] := 48;
  for Y := 0 to 4 do
    for X := 5 to 60 do Game.Campaign.Map[Game.World.GenerationIsland, X, Y] := 48;
  for Y := 65 downto 61 do
    for X := 5 to 60 do Game.Campaign.Map[Game.World.GenerationIsland, X, Y] := 48;
end;

procedure FrameTerrain(Base: byte; RemoveIsolated: boolean);
var
  Start: word;

begin
  { Y is contiguous. Scan only the 64 interior cells of each column. }
  Start := Ofs(Game.Campaign.Map[Game.World.GenerationIsland, 1, 1]);
  asm
    push ds
    pop es
    mov di, Start
    mov al, Base
    mov dh, RemoveIsolated
    mov bx, 64
  @column:
    mov cx, 64
  @scan:
    repne scasb
    jne @next
    { DI points past the tile. Test +X, -X, +Y, -Y in that order.
      An unsigned difference below 16 sets carry for the next frame bit. }
    xor ah, ah
    mov dl, [di+65]
    sub dl, al
    cmp dl, 16
    adc ah, ah
    mov dl, [di-67]
    sub dl, al
    cmp dl, 16
    adc ah, ah
    mov dl, [di]
    sub dl, al
    cmp dl, 16
    adc ah, ah
    mov dl, [di-2]
    sub dl, al
    cmp dl, 16
    adc ah, ah
    jnz @keep
    or dh, dh
    jnz @store
  @keep:
    add ah, al
  @store:
    mov [di-1], ah
    jcxz @next
    jmp @scan
  @next:
    add di, 2
    dec bx
    jnz @column
  end;
end;

procedure GenerateContracts;
label
  Found;

var
  NameIndex, RowIsland, RowSlot, FoundIsland, FoundSlot: byte;

begin
  NameIndex := 0;
  for RowIsland := 1 to 5 do
    for RowSlot := 1 to 5 do
    begin
      while Game.World.CastleNamePool[NameIndex] < 255 do Inc(NameIndex);

      for FoundIsland := 1 to 5 do
        for FoundSlot := 1 to 5 do
          if Game.Campaign.Castles[FoundIsland, FoundSlot].Name = NameIndex then goto Found;
    Found:
      Game.Campaign.Contracts[RowIsland, RowSlot].Island := FoundIsland;
      Game.Campaign.Contracts[RowIsland, RowSlot].Slot := FoundSlot;
      Inc(NameIndex);
    end;
end;

procedure GenerateWorld(Level: byte);
type
  TIsland = array[0..65, 0..65] of byte;
  TDistances = array[0..110, 0..255] of byte;
var
  BaseMap: ^TIsland;
  Distances: ^TDistances;
  WorldSeed: longint;
  Reserved: array[0..65] of set of 0..65;

function HasBerth(X, Y, ExceptX, ExceptY: byte): boolean;
var
  I, J: byte;

begin
  HasBerth := true;
  for I := X - 1 to X + 1 do
    for J := Y - 1 to Y + 1 do
      if ((I <> ExceptX) or (J <> ExceptY)) and
        (Game.Campaign.Map[Game.World.GenerationIsland, I, J] = 48) then Exit;
  HasBerth := false;
end;

function CastleFits(CX, CY, Number: byte): boolean;
var
  Index: byte;

begin
  CastleFits := false;
  if not (Game.Campaign.Map[Game.World.GenerationIsland, CX, CY] in [0, 32, 64, 80]) or
    (Game.Campaign.Map[Game.World.GenerationIsland, CX - 1, CY] = 48) or
    (Game.Campaign.Map[Game.World.GenerationIsland, CX + 1, CY] = 48) then Exit;

  for Index := 1 to Number do
    with Game.Campaign.Castles[Game.World.GenerationIsland, Index] do
      if (Abs(Integer(X) - CX) < 5) and
        (Abs(Integer(Y) - CY) < 5) then Exit;
  for Index := 1 to 5 do
    with Game.Campaign.Towns[Game.World.GenerationIsland, Index] do
      if (Abs(Integer(X) - CX) <= 1) and
        ((Y = CY) or (Y = CY + 1)) then Exit;
  CastleFits := true;
end;

{ Keep the first legal roll. Only new conflicts use the nearby search. }
function SelectSite(Kind, Number: byte): boolean;
var
  X, Y, Radius: byte;

function FitsTerrain(X, Y: byte): boolean;
var
  Tile: byte;

begin
  Tile := Game.Campaign.Map[Game.World.GenerationIsland, X, Y];
  case Kind of
    2: FitsTerrain := CastleFits(X, Y, Number);
    5, 11: FitsTerrain := ((Game.World.GenerationIsland = 5) and (Tile = 80)) or
      ((Game.World.GenerationIsland <> 5) and (Tile <> 48));
    8, 22: FitsTerrain := (X >= 5) and (X <= 59) and (Y >= 5) and (Y <= 59) and
      ((Game.World.GenerationIsland <> 5) or (Tile in [0, 80]));
  else
    FitsTerrain := ((Game.World.GenerationIsland = 5) and (Tile = 80)) or
      ((Game.World.GenerationIsland <> 5) and (X >= 5) and (X <= 59) and (Y >= 5) and (Y <= 59) and
      (Tile in [0, 32, 48, 64, 80]));
  end;
end;

function FreeSite(TX, TY: byte): boolean;
var
  I, J, Index: byte;

begin
  FreeSite := false;
  if Kind = 2 then
  begin
    for I := TX - 1 to TX + 1 do
      for J := TY to TY + 1 do
        if (J in Reserved[I]) or
          not (Game.Campaign.Map[Game.World.GenerationIsland, I, J] in [0, 32, 48, 64, 80]) or
          ((J = TY) and (Game.Campaign.Map[Game.World.GenerationIsland, I, J - 1] = 22)) then Exit;
    Inc(TY);
  end
  else
  begin
    if not (Game.Campaign.Map[Game.World.GenerationIsland, TX, TY] in [0, 32, 48, 64, 80]) then Exit;
    if Kind = 9 then
    begin
      for Index := 1 to 2 do
        if (Game.Campaign.Underground[Game.World.GenerationIsland, Index].X + 1 = TX) and
          (Game.Campaign.Underground[Game.World.GenerationIsland, Index].Y = TY) then Exit;
    end
    else if TY in Reserved[TX] then Exit;
    if (Kind in [8, 11, 22]) and (Game.Campaign.Map[Game.World.GenerationIsland, TX, TY - 1] = 22) then Exit;
    if (Kind = 22) and (Game.Campaign.Map[Game.World.GenerationIsland, TX, TY + 1] = 22) then Exit;
    if (Kind = 11) and not (Game.Campaign.Map[Game.World.GenerationIsland, TX + 1, TY] in
      [0, 32, 48, 64, 80]) then Exit;
  end;
  if (Kind in [2, 9]) and (Game.Campaign.Map[Game.World.GenerationIsland, TX, TY] = 48) then
    for Index := 1 to 5 do
      with Game.Campaign.Towns[Game.World.GenerationIsland, Index] do
        if (Abs(Integer(X) - TX) <= 1) and (Abs(Integer(Y) - TY) <= 1) and
          not HasBerth(X, Y, TX, TY) then Exit;
  FreeSite := true;
end;

begin
  SelectSite := true;
  if FreeSite(Game.World.GenerationX, Game.World.GenerationY) then Exit;
  for Radius := 1 to 3 do
    for X := Game.World.GenerationX - Radius to Game.World.GenerationX + Radius do
      for Y := Game.World.GenerationY - Radius to Game.World.GenerationY + Radius do
        if ((Abs(Integer(X) - Game.World.GenerationX) = Radius) or
          (Abs(Integer(Y) - Game.World.GenerationY) = Radius)) and FitsTerrain(X, Y) and FreeSite(X, Y) then
        begin
          Game.World.GenerationX := X;
          Game.World.GenerationY := Y;
          Exit;
        end;
  SelectSite := false;
end;

procedure PlaceTown(Number, X, Y: byte);
var
  DX, DY: shortint;
  Island: byte;
begin
  Island := Game.World.GenerationIsland;
  Game.Campaign.Towns[Island, Number].X := X;
  Game.Campaign.Towns[Island, Number].Y := Y;
  Game.Campaign.Map[Island, X, Y] := 7;
  for DX := -1 to 1 do
    for DY := -1 to 1 do
      if Game.Campaign.Map[Island, X + DX, Y + DY] > 48 then
        Game.Campaign.Map[Island, X + DX, Y + DY] := 0;
end;

{ Offset both signed differences by 55. Packed X,Y then indexes a row
  of 256 bytes. A diagonal step costs one move. }
procedure InitDistances;
var
  Row: array[0..111] of byte;
  I, D: integer;
begin
  for I := 0 to 111 do Row[I] := Abs(I - 55);
  for I := 0 to 110 do
  begin
    D := Abs(I - 55);
    Move(Row, Distances^[I, 0], SizeOf(Row));
    FillChar(Distances^[I, 55 - D], 2 * D + 1, D);
  end;
end;

function PairTowns: boolean;
const
  Missing = 99;
type
  TFive = array[1..5] of byte;
  TIndices = array[1..5] of word;
  TCenters = array[1..5] of TPosition;
  TSite = packed record
    Pos: TPosition;
    D: TFive;
    Padding: byte;
    Next: word;
  end;
  TSites = array[1..3136] of TSite;
  TChoices = array[1..3136] of word;
var
  Sites: ^TSites;
  Choices: ^TChoices;
  Centers, Original: TCenters;
  Head, Selected: TIndices;
  Minimum: TFive;
  Island, Slot, Attempt: byte;
  Count: word;
  Seed: longint;

{ Keep the main random sequence independent of retries. }
function Pick(N: word): word;
var
  L, H: longint;
begin
  Seed := Seed xor (Seed shl 13);
  Seed := Seed xor (Seed shr 17);
  Seed := Seed xor (Seed shl 5);
  L := Longint(Word(Seed)) * N;
  H := Longint(Word(Seed shr 16)) * N + (L shr 16);
  Pick := (H shr 16) + 1;
end;

procedure FindCoast;
var
  Land: ^TIsland;
  List: pointer;
  I: byte;
  Found: word;
begin
  { Mark hidden dwellings and tunnel exits before scanning the coast.
    The same buffer holds the final shortlist after this scan. }
  Land := Pointer(Choices);
  List := Sites;
  Move(BaseMap^, Land^, SizeOf(TIsland));
  for I := 0 to 7 do
    with Game.Campaign.Dwellings[Island, I] do Land^[X, Y] := 8;
  for I := 1 to 2 do
    with Game.Campaign.Underground[Island, I] do Land^[X + 1, Y] := 11;
  { Scan (5,5)..(60,60). Require free land, no stone above, and a berth. }
  asm
    les di, List
    xor bx, bx
    mov dl, 5
    push ds
    lds si, Land
    add si, 335
  @column:
    mov dh, 5
  @cell:
    mov al, [si]
    cmp al, 48
    je @skip
    test al, 15
    jnz @skip
    cmp byte ptr [si-1], 22
    je @skip
    cmp byte ptr [si-1], 48
    je @found
    cmp byte ptr [si+1], 48
    je @found
    cmp byte ptr [si-66], 48
    je @found
    cmp byte ptr [si+66], 48
    je @found
    cmp byte ptr [si-65], 48
    je @found
    cmp byte ptr [si-67], 48
    je @found
    cmp byte ptr [si+65], 48
    je @found
    cmp byte ptr [si+67], 48
    jne @skip
  @found:
    mov es:[di], dx
    add di, 10
    inc bx
  @skip:
    inc si
    inc dh
    cmp dh, 61
    jb @cell
    add si, 10
    inc dl
    cmp dl, 61
    jb @column
    pop ds
    mov Found, bx
  end;
  Count := Found;
end;

{ Build one list per castle. Only sites with a unique nearest castle
  at least five steps away qualify. Visit sites backwards to keep map order. }
procedure GroupSites;
var
  List, Table: pointer;
  Castle: TCenters;
  First: TIndices;
  Best: TFive;
  N: word;
begin
  List := Sites;
  Table := Distances;
  Castle := Centers;
  N := Count;
  FillChar(Best, SizeOf(Best), Missing);
  FillChar(First, SizeOf(First), 0);
  asm
    les di, List
    imul ax, N, 10
    add di, ax
    push ds
    lds bx, Table
  @site:
    sub di, 10
    mov ax, es:[di]
    add ax, $3737
    add ax, word ptr Table
    xor si, si
    mov dh, 1
    mov cl, 99
  @castle:
    mov bx, ax
    sub bx, word ptr Castle[si]
    mov dl, [bx]
    mov es:[di+2], dl
    cmp dl, cl
    ja @next
    jb @nearer
    xor ch, ch
    jmp @next
  @nearer:
    mov cl, dl
    mov ch, dh
  @next:
    inc di
    add si, 2
    inc dh
    cmp dh, 6
    jb @castle
    sub di, 5
    cmp cl, 5
    jb @skip
    or ch, ch
    jz @skip
    mov bl, ch
    xor bh, bh
    mov si, bx
    cmp cl, byte ptr Best[si-1]
    jae @link
    mov byte ptr Best[si-1], cl
  @link:
    shl si, 1
    mov dx, word ptr First[si-2]
    mov es:[di+8], dx
    mov dx, N
    mov word ptr First[si-2], dx
  @skip:
    dec N
    jnz @site
    pop ds
  end;
  Minimum := Best;
  Head := First;
end;

{ Keep a town strictly farther from every other castle than its own town.
  Increasing one minimum can invalidate another choice, so repeat to stability. }
function Fit: boolean;
var
  I, J, K, Best, Limit, N: word;
  Changed: boolean;
  Bounds: TFive;
  Lower, Origin: word;
  List, Results: pointer;
begin
  Fit := false;
  for I := 1 to 5 do if Minimum[I] = Missing then Exit;
  repeat
    Changed := false;
    for I := 1 to 5 do
    begin
      K := Head[I];
      Best := Missing;
      while K <> 0 do
        with Sites^[K] do
        begin
          if (D[I] < Best) and (D[I] >= Minimum[I]) then
          begin
            J := 1;
            while (J <= 5) and ((J = I) or (D[J] > Minimum[J])) do Inc(J);
            if J > 5 then
            begin
              Best := D[I];
              Selected[I] := K;
              if Best = Minimum[I] then Break;
            end;
          end;
          K := Next;
        end;
      if Best <> Minimum[I] then
      begin
        Changed := true;
        Minimum[I] := Best;
      end;
    end;
    for I := 1 to 5 do if Minimum[I] = Missing then Exit;
  until not Changed;

  { Randomize within ten steps where possible. Keep the previous choice
    eligible and protect the towns already selected for the other castles. }
  for I := 1 to 5 do
  begin
    Limit := 10;
    if Minimum[I] > Limit then Limit := Minimum[I];
    for J := 1 to 5 do
      if (I <> J) and (Sites^[Selected[J]].D[I] <= Limit) then
        Limit := Sites^[Selected[J]].D[I] - 1;
    Bounds := Minimum;
    Bounds[I] := 0;
    K := Head[I];
    Lower := Minimum[I];
    List := Sites;
    Results := Choices;
    { Collect indices with Lower <= D[I] <= Limit and D[J] > Bounds[J]. }
    asm
      les di, Results
      mov ax, K
      mov cl, byte ptr Lower
      mov ch, byte ptr Limit
      mov si, I
      inc si
      push ds
      lds bx, List
      sub bx, 10
      add si, bx
      mov Origin, bx
    @scan:
      imul bx, ax, 10
      cmp [bx+si], ch
      ja @skip
      cmp [bx+si], cl
      jb @skip
      add bx, Origin
      mov dl, [bx+2]
      cmp dl, byte ptr Bounds[0]
      jbe @link
      mov dl, [bx+3]
      cmp dl, byte ptr Bounds[1]
      jbe @link
      mov dl, [bx+4]
      cmp dl, byte ptr Bounds[2]
      jbe @link
      mov dl, [bx+5]
      cmp dl, byte ptr Bounds[3]
      jbe @link
      mov dl, [bx+6]
      cmp dl, byte ptr Bounds[4]
      jbe @link
      stosw
      jmp @link
    @skip:
      add bx, Origin
    @link:
      mov ax, [bx+8]
      or ax, ax
      jnz @scan
      pop ds
      sub di, word ptr Results
      shr di, 1
      mov N, di
    end;
    Selected[I] := Choices^[Pick(N)];
    Minimum[I] := Sites^[Selected[I]].D[I];
  end;
  Fit := true;
end;

{ Move a castle along the same square ring, preserving its depth.
  Try a different castle every third time and restart every twelve tries. }
function MoveCastle(Retry: byte): boolean;
var
  I, J, X, Y, LowEdge, HighEdge, N: integer;
  Failed: TFive;
  Options: array[1..224] of TPosition;

  procedure Check(X, Y: integer);
  var
    K: integer;
  begin
    for K := 1 to 5 do
      if (K <> I) and (Abs(X - Centers[K].X) < 5) and (Abs(Y - Centers[K].Y) < 5) then Exit;
    if (X = Centers[I].X) and (Y = Centers[I].Y) then Exit;
    for K := X - 1 to X + 1 do
      if (Y in Reserved[K]) or (Y + 1 in Reserved[K]) or (BaseMap^[K, Y - 1] = 22) or
        not (BaseMap^[K, Y] in [0, 32, 64, 80]) or
        not (BaseMap^[K, Y + 1] in [0, 32, 48, 64, 80]) then Exit;
    Inc(N);
    Options[N].X := X;
    Options[N].Y := Y;
  end;

begin
  MoveCastle := false;
  if Retry mod 3 = 2 then I := Pick(5)
  else
  begin
    N := 0;
    for J := 1 to 5 do
      if Minimum[J] = Missing then
      begin
        Inc(N);
        Failed[N] := J;
      end;
    I := Failed[Pick(N)];
  end;
  if Retry mod 12 = 11 then Centers := Original;
  LowEdge := Centers[I].X;
  if LowEdge > Centers[I].Y then LowEdge := Centers[I].Y;
  if LowEdge > 65 - Centers[I].X then LowEdge := 65 - Centers[I].X;
  if LowEdge > 65 - Centers[I].Y then LowEdge := 65 - Centers[I].Y;
  HighEdge := 65 - LowEdge;
  N := 0;
  for X := LowEdge to HighEdge do
    if (X = LowEdge) or (X = HighEdge) then
      for Y := LowEdge to HighEdge do Check(X, Y)
    else
    begin
      Check(X, LowEdge);
      Check(X, HighEdge);
    end;
  if N = 0 then Exit;
  Centers[I] := Options[Pick(N)];
  MoveCastle := true;
end;

begin
  PairTowns := false;
  Island := Game.World.GenerationIsland;
  Seed := PairSeed xor (Longint(46645897) * Island);
  if Seed = 0 then Seed := 723243;
  for Slot := 1 to 5 do
    with Game.Campaign.Castles[Island, Slot] do
    begin
      Centers[Slot].X := X;
      Centers[Slot].Y := Y;
    end;
  Original := Centers;
  Sites := Game.Runtime.PictureBanks[2];
  Choices := Game.Runtime.PictureBanks[3];
  FindCoast;
  Attempt := 0;
  GroupSites;
  while not Fit do
  begin
    repeat
      if Attempt = 128 then Exit;
      Inc(Attempt);
    until MoveCastle(Attempt - 1);
    GroupSites;
  end;
  Move(BaseMap^, Game.Campaign.Map[Island], SizeOf(TIsland));
  for Slot := 1 to 5 do
  begin
    with Sites^[Selected[Slot]].Pos do PlaceTown(Slot, X, Y);
    with Game.Campaign.Castles[Island, Slot] do
    begin
      X := Centers[Slot].X;
      Y := Centers[Slot].Y;
      Game.Campaign.Map[Island, X, Y] := 2;
    end;
  end;
  PairTowns := true;
end;

procedure GenerateCastles;
label
  RetryCastles, RetrySite;

var
  Number, Index: byte;
  Strength: word;
  Value: longint;
begin
RetryCastles:
  for Number := 1 to 5 do
  begin
  RetrySite:
    Game.World.GenerationX := Random(65);
    Game.World.GenerationY := Random(65);

    if not CastleFits(Game.World.GenerationX, Game.World.GenerationY, Number) then goto RetrySite;
    if not SelectSite(2, Number) then goto RetrySite;
    Game.Campaign.Map[Game.World.GenerationIsland, Game.World.GenerationX, Game.World.GenerationY] := 2;
    Game.Campaign.Castles[Game.World.GenerationIsland, Number].X := Game.World.GenerationX;
    Game.Campaign.Castles[Game.World.GenerationIsland, Number].Y := Game.World.GenerationY;
    Game.Campaign.Castles[Game.World.GenerationIsland, Number].Owned := false;
  end;

  if not PairTowns then
  begin
    { No solution on these rings. Keep the terrain and temporary towns. }
    Move(BaseMap^, Game.Campaign.Map[Game.World.GenerationIsland], SizeOf(TIsland));
    for Number := 1 to 5 do
      with Game.Campaign.Towns[Game.World.GenerationIsland, Number] do PlaceTown(Number, X, Y);
    goto RetryCastles;
  end;

  for Number := 1 to 5 do
  begin
    Game.World.GenerationX := Game.Campaign.Castles[Game.World.GenerationIsland, Number].X;
    Game.World.GenerationY := Game.Campaign.Castles[Game.World.GenerationIsland, Number].Y;

    repeat
      Index := Random(279) div 10
    until Game.World.CastleNamePool[Index] <> 255;
    Game.Campaign.Castles[Game.World.GenerationIsland, Number].Name := Index;
    Game.World.CastleNamePool[Index] := 255;
    Game.Campaign.Map[Game.World.GenerationIsland, Game.World.GenerationX, Game.World.GenerationY + 1] := 5;
    Game.Campaign.WanderingArmies[Game.World.GenerationIsland, Number - 1].X := Game.World.GenerationX;
    Game.Campaign.WanderingArmies[Game.World.GenerationIsland, Number - 1].Y := Game.World.GenerationY + 1;

    if Game.Campaign.Map[Game.World.GenerationIsland, Game.World.GenerationX - 1, Game.World.GenerationY + 1] <> 48
    then
      Game.Campaign.Map[Game.World.GenerationIsland, Game.World.GenerationX - 1, Game.World.GenerationY + 1] := 0;
    if Game.Campaign.Map[Game.World.GenerationIsland, Game.World.GenerationX + 1, Game.World.GenerationY + 1] <> 48
    then
      Game.Campaign.Map[Game.World.GenerationIsland, Game.World.GenerationX + 1, Game.World.GenerationY + 1] := 0;
    Game.Campaign.Map[Game.World.GenerationIsland, Game.World.GenerationX - 1, Game.World.GenerationY] := 1;
    Game.Campaign.Map[Game.World.GenerationIsland, Game.World.GenerationX + 1, Game.World.GenerationY] := 3;
    Game.Campaign.Castles[Game.World.GenerationIsland, Number].Value := 0;

    for Index := 0 to 4 do
    begin
      repeat
        Strength := Random(WanderingArmyBudgets[Level, Game.World.GenerationIsland]) +
                  WanderingArmyBudgets[Level, Game.World.GenerationIsland];
        if (Number = 1) and (Index = 0) then
        begin
          Game.Campaign.Castles[Game.World.GenerationIsland, Number].Species[Index] := 23;
          Game.Campaign.Castles[Game.World.GenerationIsland, Number].Counts[Index] :=
            Game.World.GenerationIsland * GuardianDragonCounts[Level];
        end
        else
        begin
          Game.World.GenerationChoice := Random(24);

          if Game.World.GenerationIsland > 2 then
          begin
            if Game.World.GenerationChoice > 19 then Game.World.GenerationChoice := 19;
            Game.Campaign.Castles[Game.World.GenerationIsland, Number].Species[Index] :=
    Game.World.GenerationChoice + 5;
          end
          else Game.Campaign.Castles[Game.World.GenerationIsland, Number].Species[Index] :=
    Game.World.GenerationChoice;
          Game.Campaign.Castles[Game.World.GenerationIsland, Number].Counts[Index] :=
            Strength div CreatureDefinitions[Game.Campaign.Castles[Game.World.GenerationIsland,
    Number].Species[Index]].Defense;
        end;
      until Game.Campaign.Castles[Game.World.GenerationIsland, Number].Counts[Index] >= 2;

      if Number = 1 then Game.Campaign.Castles[Game.World.GenerationIsland, Number].Counts[Index] :=
        Game.Campaign.Castles[Game.World.GenerationIsland, Number].Counts[Index] * 2;
      Value := CreatureDefinitions[Game.Campaign.Castles[Game.World.GenerationIsland,
    Number].Species[Index]].Cost.Price;
      Value := Value * Game.Campaign.Castles[Game.World.GenerationIsland, Number].Counts[Index];
      Game.Campaign.Castles[Game.World.GenerationIsland, Number].Value :=
    Game.Campaign.Castles[Game.World.GenerationIsland, Number].Value + Value;
    end;
  end;
end;

procedure GenerateTowns;
label
  RetrySite;

var
  Number, NameIndex, OfferIndex, Steps: byte;
  DX, DY: shortint;
begin
  for Number := 1 to 5 do
  begin
  RetrySite:
    Game.World.GenerationX := Random(65);
    Game.World.GenerationY := Random(65);

    if Game.Campaign.Map[Game.World.GenerationIsland, Game.World.GenerationX, Game.World.GenerationY] <> 48 then
    goto RetrySite;
    DX := 1;
    DY := 1;
    Steps := 0;

    while Game.Campaign.Map[Game.World.GenerationIsland, Game.World.GenerationX, Game.World.GenerationY] = 48 do
    begin
      { A reflected diagonal repeats every 2 * 56 steps. }
      if Steps = 112 then goto RetrySite;
      Inc(Steps);
      Game.World.GenerationX := Game.World.GenerationX + DX;
      Game.World.GenerationY := Game.World.GenerationY + DY;

      if Game.World.GenerationX < 5 then
      begin
        Game.World.GenerationX := 5;
        DX := 1
      end;

      if Game.World.GenerationX > 60 then
      begin
        Game.World.GenerationX := 60;
        DX := -1
      end;

      if Game.World.GenerationY > 60 then
      begin
        Game.World.GenerationY := 60;
        DY := -1
      end;

      if Game.World.GenerationY < 5 then
      begin
        Game.World.GenerationY := 5;
        DY := 1
      end;
    end;

    if not (Game.Campaign.Map[Game.World.GenerationIsland, Game.World.GenerationX, Game.World.GenerationY] in [0,
    32, 64, 80]) then goto RetrySite;
    if (Game.World.GenerationY in Reserved[Game.World.GenerationX]) or
      (Game.Campaign.Map[Game.World.GenerationIsland, Game.World.GenerationX, Game.World.GenerationY - 1] = 22)
      or not HasBerth(Game.World.GenerationX, Game.World.GenerationY, 0, 0) then goto RetrySite;
    PlaceTown(Number, Game.World.GenerationX, Game.World.GenerationY);
    Move(WorkerCapacities[Game.World.GenerationIsland, Number],
      Game.Campaign.Towns[Game.World.GenerationIsland, Number].Workers, SizeOf(WorkerCapacities[1, 1]));
    OfferIndex := Random(ScrollChoiceBounds[Game.World.GenerationIsland]) div 10;
    Game.Campaign.Towns[Game.World.GenerationIsland, Number].Scroll := ScrollChoiceOrder[OfferIndex];

    repeat
      NameIndex := Random(279) div 10
    until Game.World.TownNamePool[NameIndex] <> 255;
    Game.Campaign.Towns[Game.World.GenerationIsland, Number].Name := NameIndex;
    Game.World.TownNamePool[NameIndex] := 255;
  end;
end;

procedure GenerateUnderground;
label
  RetrySite;

var
  Number: byte;

begin
  for Number := 1 to 2 do
  begin
  RetrySite:
    if Game.World.GenerationIsland = 5 then
      repeat
        Game.World.GenerationX := Random(65);
        Game.World.GenerationY := Random(65);
      until Game.Campaign.Map[Game.World.GenerationIsland, Game.World.GenerationX, Game.World.GenerationY] = 80
    else
      repeat
        Game.World.GenerationX := Random(65);
        Game.World.GenerationY := Random(65);
      until Game.Campaign.Map[Game.World.GenerationIsland, Game.World.GenerationX, Game.World.GenerationY] <> 48;
    if not SelectSite(11, Number) then goto RetrySite;
    Game.Campaign.Map[Game.World.GenerationIsland, Game.World.GenerationX, Game.World.GenerationY] := 11;
    Game.Campaign.Map[Game.World.GenerationIsland, Game.World.GenerationX + 1, Game.World.GenerationY] := 0;
    Include(Reserved[Game.World.GenerationX + 1], Game.World.GenerationY);
    Game.Campaign.Underground[Game.World.GenerationIsland, Number].X := Game.World.GenerationX;
    Game.Campaign.Underground[Game.World.GenerationIsland, Number].Y := Game.World.GenerationY;
  end;
end;

procedure GenerateDwellings;
label
  RetrySite;

var
  Number, Species: byte;

begin
  for Number := 0 to 7 do
  begin
  RetrySite:
    Game.World.GenerationX := Random(Game.World.GenerationCount);
    Game.World.GenerationY := Random(Game.World.GenerationLimit);
    Inc(Game.World.GenerationX, 5);
    Inc(Game.World.GenerationY, 5);

    if Game.World.GenerationIsland = 5 then
      if not (Game.Campaign.Map[Game.World.GenerationIsland, Game.World.GenerationX, Game.World.GenerationY] in [0,
    80]) then goto RetrySite;
    if not SelectSite(8, Number) then goto RetrySite;
    Include(Reserved[Game.World.GenerationX], Game.World.GenerationY);
    Game.Campaign.Dwellings[Game.World.GenerationIsland, Number].X := Game.World.GenerationX;
    Game.Campaign.Dwellings[Game.World.GenerationIsland, Number].Y := Game.World.GenerationY;
    Species := WanderingSpeciesBases[Game.World.GenerationIsland] + Random(148) div 10;

    if Species > WanderingSpeciesBases[Game.World.GenerationIsland] + 9 then Dec(Species, 5);
    if Species < 10 then Game.Campaign.Map[Game.World.GenerationIsland, Game.World.GenerationX,
    Game.World.GenerationY] := 8
    else Game.Campaign.Map[Game.World.GenerationIsland, Game.World.GenerationX, Game.World.GenerationY] := 0;
    Game.Campaign.Dwellings[Game.World.GenerationIsland, Number].Species := Species;
    Game.Campaign.Dwellings[Game.World.GenerationIsland, Number].Count := WeeklyDwellingCapacities[Species];
  end;
end;

procedure GenerateTalkingStones;
label
  RetrySite;

var
  Number: byte;

begin
  for Number := 0 to 5 do
  begin
  RetrySite:
    Game.World.GenerationX := Random(Game.World.GenerationCount);
    Game.World.GenerationY := Random(Game.World.GenerationLimit);
    Inc(Game.World.GenerationX, 5);
    Inc(Game.World.GenerationY, 5);

    if Game.World.GenerationIsland = 5 then
      if not (Game.Campaign.Map[Game.World.GenerationIsland, Game.World.GenerationX, Game.World.GenerationY] in [0,
    80]) then goto RetrySite;
    if not SelectSite(22, Number) then goto RetrySite;
    Game.Campaign.Map[Game.World.GenerationIsland, Game.World.GenerationX, Game.World.GenerationY] := 22;
  end;
end;

procedure GenerateWanderingArmies;
label
  RetrySite;

var
  Number, Slot, Species: byte;
  Strength: word;
begin
  for Number := 0 to 20 do
  begin
  RetrySite:
    if Game.World.GenerationIsland = 5 then
      repeat
        Game.World.GenerationX := Random(65);
        Game.World.GenerationY := Random(65);
      until Game.Campaign.Map[Game.World.GenerationIsland, Game.World.GenerationX, Game.World.GenerationY] = 80
    else
      repeat
        Game.World.GenerationX := Random(65);
        Game.World.GenerationY := Random(65);
      until Game.Campaign.Map[Game.World.GenerationIsland, Game.World.GenerationX, Game.World.GenerationY] <> 48;
    if Number > 4 then
    begin
      if not SelectSite(5, Number) then goto RetrySite;
      Game.Campaign.Map[Game.World.GenerationIsland, Game.World.GenerationX, Game.World.GenerationY] := 5;
      Game.Campaign.WanderingArmies[Game.World.GenerationIsland, Number].X := Game.World.GenerationX;
      Game.Campaign.WanderingArmies[Game.World.GenerationIsland, Number].Y := Game.World.GenerationY;
    end;

    Strength := Random(WanderingArmyBudgets[Level, Game.World.GenerationIsland]);
    Inc(Strength, 10);
    for Slot := 0 to 2 do
    begin
      Species := WanderingSpeciesBases[Game.World.GenerationIsland] + Random(148) div 10;

      if Species > WanderingSpeciesBases[Game.World.GenerationIsland] + 9 then Dec(Species, 5);
      Game.Campaign.WanderingArmies[Game.World.GenerationIsland, Number].Counts[Slot] := Strength div
    CreatureDefinitions[Species]
        .Defense;
      if Game.Campaign.WanderingArmies[Game.World.GenerationIsland, Number].Counts[Slot] > 2 then
        Game.Campaign.WanderingArmies[Game.World.GenerationIsland, Number].Species[Slot] := Species;
    end;
  end;
end;

procedure GeneratePaperScrolls;
label
  RetrySite;

var
  Number: byte;

begin
  for Number := 1 to 2 do
  begin
  RetrySite:
    if Game.World.GenerationIsland = 5 then
      repeat
        Game.World.GenerationX := Random(65);
        Game.World.GenerationY := Random(65);
      until Game.Campaign.Map[Game.World.GenerationIsland, Game.World.GenerationX, Game.World.GenerationY] = 80
    else
      repeat
        Game.World.GenerationX := Random(Game.World.GenerationCount);
        Game.World.GenerationY := Random(Game.World.GenerationLimit);
        Inc(Game.World.GenerationX, 5);
        Inc(Game.World.GenerationY, 5);
      until Game.Campaign.Map[Game.World.GenerationIsland, Game.World.GenerationX, Game.World.GenerationY] in [0,
    32, 48, 64, 80];
    if not SelectSite(9, Number) then goto RetrySite;
    Game.Campaign.Map[Game.World.GenerationIsland, Game.World.GenerationX, Game.World.GenerationY] := 9;
  end;
end;

procedure GenerateTreasures;
var
  Number: byte;

begin
  for Number := 1 to 30 do
  begin
    repeat
      Game.World.GenerationX := Random(Game.World.GenerationCount);
      Game.World.GenerationY := Random(Game.World.GenerationLimit);
      Inc(Game.World.GenerationX, 5);
      Inc(Game.World.GenerationY, 5);
    until Game.Campaign.Map[Game.World.GenerationIsland, Game.World.GenerationX, Game.World.GenerationY] in [0, 32,
    48, 64, 80];
    Game.Campaign.Map[Game.World.GenerationIsland, Game.World.GenerationX, Game.World.GenerationY] := 10;
  end;
end;

procedure PaintOuterFrame;
var
  X, Y: byte;

begin
  for X := 0 to 65 do
  begin
    Game.Campaign.Map[Game.World.GenerationIsland, X, 0] := 63;
    Game.Campaign.Map[Game.World.GenerationIsland, X, 65] := 63;
  end;

  for Y := 0 to 65 do
  begin
    Game.Campaign.Map[Game.World.GenerationIsland, 0, Y] := 63;
    Game.Campaign.Map[Game.World.GenerationIsland, 65, Y] := 63;
  end;
end;

begin
  { Banks 1..4 are free until LoadGameArtwork runs after generation. }
  BaseMap := Game.Runtime.PictureBanks[1];
  Distances := Game.Runtime.PictureBanks[4];
  InitDistances;
  Game.World.GenerationCount := 55;
  Game.World.GenerationLimit := 55;

  for Game.World.GenerationIsland := 1 to 5 do
  begin
    RandomizeGame;

    if Game.World.GenerationIsland > 1 then ScatterGrass(Level);
    if Game.World.GenerationIsland <> 3 then ScatterForest(Level);
    if Game.World.GenerationIsland < 4 then ScatterMountains(Level);

    if Game.World.GenerationIsland = 5 then PaintDesertRim
    else ScatterSand(Level);
    PaintRiversAndSea(Level);
    FillChar(Reserved, SizeOf(Reserved), 0);
    GenerateTalkingStones;
    GenerateWanderingArmies;
    GenerateTreasures;
    GenerateUnderground;
    GenerateDwellings;
    Move(Game.Campaign.Map[Game.World.GenerationIsland], BaseMap^, SizeOf(TIsland));
    GenerateTowns;
    GenerateCastles;
    GeneratePaperScrolls;
    PaintOuterFrame;
    FrameTerrain(48, false);
    FrameTerrain(32, true);

    if Level < 2 then FrameTerrain(64, true)
    else if Game.World.GenerationIsland = 4 then FrameTerrain(64, false)
    else FrameTerrain(64, true);

    if Level < 2 then FrameTerrain(80, true)
    else if Game.World.GenerationIsland in [4, 5] then FrameTerrain(80, false)
    else FrameTerrain(80, true);
  end;

  GenerateContracts;
  { Preserve the original hero position and subsequent random events. }
  WorldSeed := RandSeed;
  if Random(2) = 0 then Game.Veterans.Castles[4, Random(5) + 1] := 1 shl Random(5);
  Game.Veterans.Castles[5, Random(5) + 1] := 1 shl Random(5);
  RandSeed := WorldSeed;
end;

procedure PlaceInitialHero(Level: byte);
var
  I, J, Radius: integer;
  CX, CY: byte;

function StartSpace(X, Y: byte): boolean;
var
  I: byte;

begin
  StartSpace := false;
  if Game.Campaign.Map[1, X, Y] <> 0 then Exit;
  if Level = 1 then
  begin
    for I := 0 to 7 do
      if (Game.Campaign.Dwellings[1, I].X = X) and (Game.Campaign.Dwellings[1, I].Y = Y) then Exit;
    for I := 1 to 2 do
      if (Game.Campaign.Underground[1, I].X + 1 = X) and (Game.Campaign.Underground[1, I].Y = Y) then Exit;
  end;
  StartSpace := true;
end;

begin
  if Level > 1 then
  begin
    repeat
      Game.Campaign.Hero.X := Random(65);
      Game.Campaign.Hero.Y := Random(65);
    until Game.Campaign.Map[1, Game.Campaign.Hero.X, Game.Campaign.Hero.Y] = 0;
    Exit;
  end;
  if Level = 0 then
  begin
    CX := Game.Campaign.Towns[1, 1].X;
    CY := Game.Campaign.Towns[1, 1].Y;
  end
  else
  begin
    CX := Game.Campaign.Castles[1, 1].X;
    CY := Game.Campaign.Castles[1, 1].Y + 1;
  end;

  for Radius := 1 to 60 do
    for I := CX - Radius to CX + Radius do
    begin
      J := CY - Radius;
      while J <= CY + Radius do
      begin
        if (I >= 2) and (I <= 63) and (J >= 2) and (J <= 63) and StartSpace(I, J) then
        begin
          if Level = 0 then
          begin
            Game.Campaign.Hero.X := I;
            Game.Campaign.Hero.Y := J;
          end
          else
          begin
            Game.Campaign.Hero.X := CX;
            Game.Campaign.Hero.Y := CY;
            Game.Campaign.Map[1, CX, CY] := 0;
            Game.Campaign.WanderingArmies[1, 0].X := I;
            Game.Campaign.WanderingArmies[1, 0].Y := J;
            Game.Campaign.Map[1, I, J] := 5;
          end;
          Exit;
        end;
        if Abs(I - CX) = Radius then Inc(J) else Inc(J, Radius * 2);
      end;
    end;
end;
end.
