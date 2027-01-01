unit LapState;
{$G+,R-,S-,I+,A+}

interface

uses KBTypes;

type
  { Пока герой на севере, обычные процедуры видят зимнюю землю в окне
    Альпии. Перед сохранением и сменой недели возвращаем настоящую Альпию. }
  TLand = packed record
    Cells, Fog: array[0..65, 0..65] of byte;
    Armies: array[0..20] of TWanderingArmy;
    Items: array[0..20] of byte;
    Known: set of 0..20;
    Towns: array[1..5] of TTown;
    Forts: array[1..5] of TCastle;
    Veterans: array[1..5] of byte;
    Houses: array[0..7] of TDwelling;
    Passage: array[1..2] of TSignedPosition;
    Visited, Garrisons: byte;
    Chart: boolean;
  end;
  TLocation = packed record
    Island, Archive: byte;
    Hero, Ship: TSignedPosition;
    ShipIsland, Background, ShipHeading: byte;
    OnShip, Heading: boolean;
  end;
  TLapland = packed record
    Stones: array[1..5] of TPosition;
    HasChart, Created, Here, Won, Closed, TownKnown, CastleKnown, ShipThere: boolean;
    Wishes: byte;
    Home, North: TLocation;
    Land: TLand;
  end;

var
  Lap: ^TLapland;
  LapAssault: boolean;

function InLapland: boolean;
function LapCreated: boolean;
function LapAvailable: boolean;
function LapTownKnown: boolean;
function LapCastleKnown: boolean;
procedure RememberLapTown;
function LapWon: boolean;
function SnowStone(Island, X, Y: byte): boolean;
function ForgetFarShip: boolean;
procedure MarkShip;
procedure WinLapland;
function StoneOrdinal(Island, Ordinal: byte): byte;
procedure ForgetNorth;
procedure ResetLap;
procedure SwapLand;
procedure StorePosition(var P: TLocation);
procedure RestorePosition(var P: TLocation);
procedure BeforeLapSave;
procedure AfterLapSave;
function WriteLapData(var Buffer): word;
procedure ReadLapData(var Buffer; Count: word);
procedure LapWeek;

implementation

uses KBState, KBTables, KBTitles, LapText;

var
  Mounted: boolean;

function InLapland: boolean;
begin
  InLapland := Mounted
end;

function LapCreated: boolean;
begin
  LapCreated := (Lap <> nil) and Lap^.Created
end;

function LapAvailable: boolean;
begin
  LapAvailable := (Lap <> nil) and Lap^.HasChart and not Lap^.Closed
end;

function LapTownKnown: boolean;
begin
  LapTownKnown := (Lap <> nil) and Lap^.TownKnown
end;

function LapCastleKnown: boolean;
begin
  LapCastleKnown := (Lap <> nil) and Lap^.CastleKnown
end;

procedure RememberLapTown;
begin
  Lap^.TownKnown := true
end;

function LapWon: boolean;
begin
  LapWon := (Lap <> nil) and Lap^.Won
end;

procedure ResetLap;
var
  I, X, Y: byte;
  First: TPosition;
begin
  Mounted := false;
  if Lap = nil then New(Lap);
  FillChar(Lap^, SizeOf(Lap^), 0);
  { Как в PrepareLoadedCampaign, резервируем северный камень Сахарии
    для призыва духа. Действующий ритуальный камень тоже оставляем. }
  First.Y := 0;
  for Y := 3 to 65 do
    for X := 3 to 65 do
      if (First.Y = 0) and (Game.Campaign.Map[5, X, Y] = 22) then
      begin
        First.X := X;
        First.Y := Y
      end;
  for I := 1 to 5 do
    for X := 3 to 65 do
      for Y := 3 to 65 do
        if (Game.Campaign.Map[I, X, Y] = 22) and
          ((I <> 5) or (First.X <> X) or (First.Y <> Y)) and
          ((I <> Game.Campaign.RitualStoneIsland) or (X <> Game.Campaign.RitualStonePosition.X) or
           (Y <> Game.Campaign.RitualStonePosition.Y)) then
        begin
          Lap^.Stones[I].X := X;
          Lap^.Stones[I].Y := Y;
        end;
end;

function SnowStone(Island, X, Y: byte): boolean;
begin
  SnowStone := (Lap <> nil) and (Island in [1..5]) and not (Mounted and (Island = 4)) and
    (X <> 0) and (Lap^.Stones[Island].X = X) and (Lap^.Stones[Island].Y = Y)
end;

{ Старые карты иногда содержат меньше шести камней. Выбираем из
  оставшихся после исключения снежного, не меняя число вызовов Random. }
function StoneOrdinal(Island, Ordinal: byte): byte;
var
  X, Y, N: byte;
begin
  N := 0;
  for X := 3 to 65 do
    for Y := 3 to 65 do
      if (Game.Campaign.Map[Island, X, Y] = 22) and not SnowStone(Island, X, Y) then Inc(N);
  if N > 0 then Ordinal := (Ordinal - 1) mod N + 1;
  StoneOrdinal := Ordinal
end;

procedure ForgetNorth;
begin
  if (Lap = nil) or not Lap^.Created then Exit;
  Lap^.TownKnown := false;
  Lap^.CastleKnown := false;
  with Lap^.Land do
  begin
    FillChar(Fog, SizeOf(Fog), 0);
    Known := [];
    Visited := 0;
    Garrisons := 0;
    Chart := false
  end
end;

procedure WinLapland;
begin
  Lap^.Won := true;
  AwardNewYear;
  LapVictory
end;

procedure SwapLand;
type
  TBytes = array[0..9999] of byte;
  PBytes = ^TBytes;

  procedure Exchange(var A, B; Count: word);
  var
    Temp: array[0..255] of byte;
    Offset, Size: word;
  begin
    Offset := 0;
    while Offset < Count do
    begin
      Size := Count - Offset;
      if Size > SizeOf(Temp) then Size := SizeOf(Temp);
      Move(PBytes(@A)^[Offset], Temp, Size);
      Move(PBytes(@B)^[Offset], PBytes(@A)^[Offset], Size);
      Move(Temp, PBytes(@B)^[Offset], Size);
      Inc(Offset, Size)
    end
  end;

begin
  with Lap^.Land do
  begin
    Exchange(Cells, Game.Campaign.Map[4], SizeOf(Cells));
    Exchange(Fog, Game.Campaign.Flags.Discovery[4], SizeOf(Fog));
    Exchange(Armies, Game.Campaign.WanderingArmies[4], SizeOf(Armies));
    Exchange(Items, ArmyItems[4], SizeOf(Items));
    Exchange(Known, KnownArmies[4], SizeOf(Known));
    Exchange(Towns, Game.Campaign.Towns[4], SizeOf(Towns));
    Exchange(Forts, Game.Campaign.Castles[4], SizeOf(Forts));
    Exchange(Veterans, Game.Veterans.Castles[4], SizeOf(Veterans));
    Exchange(Houses, Game.Campaign.Dwellings[4], SizeOf(Houses));
    Exchange(Passage, Game.Campaign.Underground[4], SizeOf(Passage));
    Exchange(Visited, Game.Campaign.VisitedDwellings[4], 1);
    Exchange(Garrisons, Game.Campaign.VisitedGarrisons[4], 1);
    Exchange(Chart, Game.Campaign.Flags.LocalMapOwned[4], 1)
  end;
  { Рыночные цены помнят последний посещенный город. Две земли
    используют один рабочий номер, и при обмене метка следует за ними. }
  case Game.Runtime.GoodsMarketIsland of
    4: Game.Runtime.GoodsMarketIsland := 6;
    6: Game.Runtime.GoodsMarketIsland := 4
  end;
  Mounted := not Mounted
end;

procedure StorePosition(var P: TLocation);
begin
  with Game.Campaign do
  begin
    P.Island := Island;
    P.Archive := ArchivedIsland;
    P.Hero := Hero;
    P.Ship := Ship;
    P.ShipIsland := ShipIsland;
    P.Background := ShipBackground;
    P.ShipHeading := ShipHeading;
    P.OnShip := Game.Runtime.HeroOnShip;
    P.Heading := Flags.Heading;
  end
end;

procedure RestorePosition(var P: TLocation);
begin
  with Game.Campaign do
  begin
    Island := P.Island;
    ArchivedIsland := P.Archive;
    Hero := P.Hero;
    Ship := P.Ship;
    ShipIsland := P.ShipIsland;
    ShipBackground := P.Background;
    ShipHeading := P.ShipHeading;
    Game.Runtime.HeroOnShip := P.OnShip;
    Flags.Heading := P.Heading;
  end
end;

procedure MarkShip;
begin
  if Lap <> nil then Lap^.ShipThere := Mounted
end;

function ForgetFarShip: boolean;
begin
  ForgetFarShip := false;
  if (Lap = nil) or (Lap^.ShipThere = Mounted) then Exit;
  if Lap^.ShipThere then
  begin
    with Lap^.North.Ship do
      if Lap^.Land.Cells[X,Y] = 14 then Lap^.Land.Cells[X,Y] := Lap^.North.Background;
    Lap^.ShipThere := false;
  end
  else
    if Game.Campaign.ShipIsland = 4 then
    begin
      with Game.Campaign.Ship do
        if Lap^.Land.Cells[X,Y] = 14 then Lap^.Land.Cells[X,Y] := Game.Campaign.ShipBackground
    end
    else Exit;
  Game.Campaign.Flags.ShipOwned := false;
  ForgetFarShip := true
end;

procedure BeforeLapSave;
var
  X, Y: byte;
begin
  if not Mounted then Exit;
  StorePosition(Lap^.North);
  SwapLand;
  RestorePosition(Lap^.Home);
  with Game.Campaign do
  begin
    ArchivedIsland := Island;
    if Lap^.ShipThere or not Flags.ShipOwned then
    begin
      ShipIsland := Island;
      Ship.X := 0;
      Ship.Y := 0;
      ShipBackground := 48;
    end;
    if Game.Runtime.HeroOnShip and not Flags.ShipOwned then
    begin
      Game.Runtime.HeroOnShip := false;
      for X := 2 to 63 do
        for Y := 2 to 63 do
          if Map[Island,X,Y] in [0,32..47] then
          begin
            Hero.X := X;
            Hero.Y := Y;
            Exit
          end
    end;
  end
end;

procedure AfterLapSave;
begin
  if (Lap = nil) or not Lap^.Here or Mounted then Exit;
  SwapLand;
  RestorePosition(Lap^.North)
end;

function WriteLapData(var Buffer): word;
begin
  WriteLapData := 0;
  if Lap = nil then Exit;
  { Сохраняем выбор камней и до выдачи карты. Иначе после переселения
    духа и загрузки старой партии снежная шапка могла бы переместиться. }
  if not Lap^.HasChart then
  begin
    Move(Lap^.Stones, Buffer, SizeOf(Lap^.Stones));
    WriteLapData := SizeOf(Lap^.Stones);
    Exit
  end;
  Move(Lap^, Buffer, SizeOf(Lap^));
  WriteLapData := SizeOf(Lap^)
end;

procedure ReadLapData(var Buffer; Count: word);
begin
  if Count <> SizeOf(TLapland) then
  begin
    ResetLap;
    if Count = SizeOf(Lap^.Stones) then Move(Buffer, Lap^.Stones, Count)
  end
  else
  begin
    Mounted := false;
    if Lap = nil then New(Lap);
    Move(Buffer, Lap^, Count);
    AfterLapSave
  end
end;

procedure LapWeek;
var
  I: byte;
begin
  if (Lap = nil) or not Lap^.Created or Lap^.Closed then Exit;
  for I := 0 to 4 do
    with Lap^.Land.Houses[I] do
      if Species = Game.Campaign.WeeklySpecies then Count := WeeklyDwellingCapacities[Species]
end;

begin
  Lap := nil;
  LapAssault := false;
  Mounted := false
end.
