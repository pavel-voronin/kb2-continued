unit LapGfx;
{$G+,R-,S-,I+,A+}

interface

function LoadLapScreen: boolean;
procedure PrepareLapArt;
procedure LapResource(var Name: string);
function LapPicture(Island, X, Y: byte): byte;

implementation

uses KBState, KBGfx, KBFiles, LapState, LapTile;

const
  Winter: boolean = false;
  Lit: boolean = false;
  StoneReady: boolean = false;
  StonePicture = 29;  { SUBJECT2 has only 13 pictures. }

{ A packed PIC only needs space for its largest stored plane. }
function PlaneBufferSize: word;
var
  Source: file;
  Largest, Size, ReadCount: word;
  I, PreviousMode: byte;
begin
  PlaneBufferSize := ScreenBytes;
  if MaxAvail >= ScreenBytes then Exit;
  Assign(Source, Game.Runtime.PictureFileName);
  PreviousMode := FileMode;
  FileMode := 0;
  {$I-}
  Reset(Source, 1);
  FileMode := PreviousMode;
  if IOResult <> 0 then Exit;
  Largest := 0;
  for I := 1 to 4 do
  begin
    BlockRead(Source, Size, 2, ReadCount);
    if (IOResult <> 0) or (ReadCount <> 2) then
    begin
      Largest := ScreenBytes;
      Break;
    end;
    Size := Size and $7FFF;
    if Size > Largest then Largest := Size;
    if I < 4 then Seek(Source, FilePos(Source) + Size);
  end;
  Close(Source);
  if IOResult = 0 then PlaneBufferSize := Largest;
  {$I+}
end;

{ LoadScreenPicture reads one EGA plane at a time. Keep the snowy
  terrain in its bank instead of rebuilding it on return to the field. }
function LoadLapScreen: boolean;
var
  Forest, Buffer: pointer;
  Size: word;
begin
  LoadLapScreen := false;
  Size := PlaneBufferSize;
  if (Size = 0) or (MaxAvail < Size) then Exit;
  GetMem(Buffer, Size);
  Forest := Game.Runtime.PictureBanks[4];
  Game.Runtime.PictureBanks[4] := Buffer;
  LoadScreenPicture;
  Game.Runtime.PictureBanks[4] := Forest;
  FreeMem(Buffer, Size);
  LoadLapScreen := true
end;

function Tile(Id: byte): PTile;
begin
  Tile := @PBank(Game.Runtime.PictureBanks[Id shr 4])^[Id and 15];
end;

{ A profile, save or battle can borrow a terrain bank. Restore it
  from the same files as on arrival, even during a continent change. }
procedure LapResource(var Name: string);
begin
  if not Winter then Exit;
  with Game.Runtime do
    if Name = IslandPictureFileName then Name := LapWood
    else if Name = BattlePictureFileName then Name := LapDesert
    else if Name = ChartPictureFileName then Name := LapMountain
    else if Name = WaterPictureFileName then Name := LapWater
    else if Name = SubjectOneFileName then Name := LapSubjectOne
    else if Name = SubjectTwoFileName then Name := LapSubjectTwo
    else if Name = EnemyPictureFileName then Name := LapEnemy;
end;

procedure SnowStoneArt;
begin
  LoadResourceFile(Tile(StonePicture), 'LAPSTONE.PIC');
  StoneReady := true;
end;

procedure Star;
const
  Rays: array[0..14] of string[19] = (
    '         o',
    '        oyo',
    '        oyo',
    '       o*yyo',
    '       o*yyo',
    'ooooooo**yyyooooooo',
    ' oy****yyyyyyyyyyo',
    '   oyyyyyyyyyyyo',
    '     oyyyyyyyo',
    '     oyyyyyyyo',
    '    oyyyyyyyyyo',
    '    oyyyoooyyyo',
    '   oyyo     oyyo',
    '   oo         oo',
    '  o             o');
var
  X, Y, Ink: byte;
begin
  for Y := 0 to 14 do
    for X := 1 to Length(Rays[Y]) do
      if Rays[Y][X] <> ' ' then
      begin
        case Rays[Y][X] of
          'o': Ink := 6;
          'y': Ink := 14;
          '*': Ink := 15;
        end;
        Dot(Tile(18), 37 + X, Y, Ink);
        Dot(Tile(2), 37 + X, Y, Ink);
      end;
end;

procedure LoadMapArt;
var
  I: byte;
begin
  with Game.Runtime do
  begin
    { Use the sand bank for the restore. Keep both mounted sprites,
      the ship and their current directions. }
    LoadResourceFile(PictureBanks[2], SubjectOneFileName);
    for I := 0 to 12 do
      if I in [0..3,7..12] then CopyRecord(I, I, SizeOf(TTile), PictureBanks[2], PictureBanks[0]);
    LoadResourceFile(PictureBanks[1], SubjectTwoFileName);
    LoadResourceFile(PictureBanks[2], BattlePictureFileName);
    LoadResourceFile(PictureBanks[3], WaterPictureFileName);
    LoadResourceFile(PictureBanks[4], IslandPictureFileName);
    LoadResourceFile(PictureBanks[5], ChartPictureFileName);
    LoadResourceFile(PictureBanks[13], EnemyPictureFileName);
    CopyRecord(Ord(Game.Campaign.EnemyGrace > 0), 5, SizeOf(TTile), PictureBanks[13], PictureBanks[0]);
  end;
end;

procedure RiderShadow;
var
  I: integer;
  Mask: word;
begin
  { The bottom three rows contain a green shadow, black outlines,
    light gray hooves and transparent green. Swap 2 and 8 in either
    direction, even if the rider has turned around. }
  with Tile(6)^ do
    for I := 342 to 359 do
    begin
      Mask := (Intensity[I] xor Green[I]) and not (Red[I] or Blue[I]);
      Intensity[I] := Intensity[I] xor Mask;
      Green[I] := Green[I] xor Mask;
    end;
end;

procedure PrepareLapArt;
begin
  if Winter <> InLapland then
  begin
    Winter := InLapland;
    Lit := false;
    FieldBuffered := false;
    LoadMapArt;
    RiderShadow;
    if Game.Campaign.Flags.ShipOwned then ComposeTile(Game.Campaign.ShipBackground);
  end;
  if Winter and not Lit and LapWon then
  begin
    Star;
    Lit := true;
    FieldBuffered := false;
  end;
end;

function LapPicture(Island, X, Y: byte): byte;
var
  Id, Slot: byte;
begin
  Id := Game.Campaign.Map[Island, X, Y];
  if (Id = 22) and not Winter and SnowStone(Island, X, Y) then
  begin
    if not StoneReady then SnowStoneArt;
    Id := StonePicture;
  end;
  if (Id = 5) and Winter then
    for Slot := 4 to 5 do
      if (Game.Campaign.WanderingArmies[Island, Slot].X = X) and
        (Game.Campaign.WanderingArmies[Island, Slot].Y = Y) then Id := 23;
  LapPicture := Id;
end;

end.
