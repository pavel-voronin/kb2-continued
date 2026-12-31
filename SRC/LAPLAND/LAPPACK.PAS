program LapPack;
{$G+,R-,S-,I+,A+}
{ Produce winter versions of the original tile banks after RSPACK. }

uses LapTile;

var
  Bank: PBank;

{ Use the original grass texture. Each word covers 16 pixels. }
procedure Snow(Id: byte; Picture: PTile);
const
  Flecks: array[0..15] of word = (
    $8210,$0440,$3082,$2100,$0190,$4822,$1204,$4018,
    $0820,$2041,$8408,$00C2,$2880,$0104,$4210,$1028);
var
  Edge: TPlane;
  I: integer;
  Grass, Shade, Ice, Light, Mask, Cap, Ridge: word;
begin
  with Picture^ do
  begin
    { In woods and mountains, distinguish the ground from the dark green
      foliage and shadows. Keep the outlines and follow the original ridges. }
    if Id >= 64 then
      for I := 0 to 359 do Edge[I] := Intensity[I] and Green[I];
    for I := 0 to 359 do
    begin
      Mask := Flecks[I and 15];
      Light := Intensity[I] and Green[I] and not Red[I];
      Shade := Green[I] and not (Red[I] or Blue[I] or Intensity[I]);
      Ice := Light and Blue[I];
      Grass := Light or Shade;
      if (Id in [5,23]) and (I >= 342) then Mask := Mask or Shade;
      Cap := 0;
      if Id >= 64 then
      begin
        Grass := Light;
        if I >= 6 then Grass := Grass or Edge[I - 6];
        if I < 354 then Grass := Grass or Edge[I + 6];
        Grass := Light or (Shade and (Grass or (Grass shr 1) or (Grass shl 1)));
        if I >= 60 then Ridge := Edge[I - 60] or Edge[I - 54]
        else if Odd(Id) then Ridge := 0 else Ridge := $FFFF;
        Cap := Red[I] and Green[I] and Blue[I];
        if Id < 80 then
        begin
          Cap := Cap or (Shade and Ridge);
          if I < 354 then Cap := Cap or (Shade and Intensity[I + 6] and not Green[I + 6]);
        end
        else
        begin
          Cap := Cap or (Red[I] and Green[I] and Ridge);
          if I < 348 then Cap := Cap or (Red[I] and Green[I] and Intensity[I + 6] and Intensity[I + 12]);
        end;
        if (Id >= 80) or ((I >= 288) and (Id and 2 = 0)) then
        begin
          Mask := Mask or (Shade and not Grass);
          Grass := Grass or Shade;
        end;
      end;
      if Id in [32..47] then
        Cap := Red[I] and Green[I] and (Mask or (Mask shr 1));
      Intensity[I] := (Intensity[I] or Grass or Cap) and not (Shade and Grass and Mask);
      Red[I] := Red[I] or Cap or (Grass and not (Ice and (Mask or (Ice shr 1))));
      Blue[I] := Blue[I] or Grass or Cap;
    end;
  end;
end;

{ LAPFORT contains the three adjacent castle tiles and the closed gate. }
procedure ReadTiles(Name: string; First, Count, Total: byte; Picture: PTile);
var
  F: file;
  ReadCount: word;
begin
  Assign(F, 'LAPLAND\' + Name);
  Reset(F, SizeOf(TTile));
  if IOResult <> 0 then Halt(1);
  if FileSize(F) <> Total then Halt(1);
  Seek(F, First);
  BlockRead(F, Picture^, Count, ReadCount);
  if ReadCount <> Count then Halt(1);
  Close(F);
end;

procedure Pack(Source, Target: string; First, Count: byte);
var
  F: file;
  I, Id: byte;
  Picture: PTile;
begin
  Assign(F, 'DIST\' + Source);
  Reset(F, SizeOf(TTile));
  if FileSize(F) <> Count then Halt(1);
  BlockRead(F, Bank^, Count);
  Close(F);
  for I := 0 to Count - 1 do
  begin
    Id := First + I;
    if Target = LapEnemy then Id := 5;
    Picture := @Bank^[I];
    if Id in [0,5,9,11,12,22,23,28,32..95] then Snow(Id, Picture);
  end;
  if Target = LapSubjectOne then
  begin
    ReadTiles('LAPFORT.PIC', 0, 3, 4, @Bank^[1]);
    ReadTiles('LAPCITY.PIC', 0, 1, 1, @Bank^[7]);
    ReadTiles('LAPDWELL.PIC', 0, 1, 1, @Bank^[8]);
    ReadTiles('LAPCHEST.PIC', 0, 1, 1, @Bank^[10]);
  end;
  if Target = LapSubjectTwo then ReadTiles('LAPFORT.PIC', 3, 1, 4, @Bank^[2]);
  Assign(F, 'DIST\' + Target);
  Rewrite(F, SizeOf(TTile));
  BlockWrite(F, Bank^, Count);
  Close(F);
end;

begin
  New(Bank);
  Pack('SUBJECT1.PIC', LapSubjectOne, 0, 16);
  Pack('SUBJECT2.PIC', LapSubjectTwo, 16, 13);
  Pack('DESERT.PIC', LapDesert, 32, 16);
  Pack('WATER.PIC', LapWater, 48, 16);
  Pack('WOOD.PIC', LapWood, 64, 16);
  Pack('MOUNTAIN.PIC', LapMountain, 80, 16);
  Pack('ENEMY.PIC', LapEnemy, 5, 2);
  Dispose(Bank);
end.
