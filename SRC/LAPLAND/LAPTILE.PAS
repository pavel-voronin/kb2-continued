unit LapTile;
{$G+,R-,S-,I+,A+}

interface

const
  LapSubjectOne = 'LAPOBJ1.PIC';
  LapSubjectTwo = 'LAPOBJ2.PIC';
  LapDesert = 'LAPSAND.PIC';
  LapWater = 'LAPWATER.PIC';
  LapWood = 'LAPWOOD.PIC';
  LapMountain = 'LAPMOUNT.PIC';
  LapEnemy = 'LAPENEMY.PIC';

type
  TPlane = array[0..359] of word;
  TTile = record
    Intensity, Red, Green, Blue: TPlane;
  end;
  PTile = ^TTile;
  TBank = array[0..15] of TTile;
  PBank = ^TBank;

procedure Dot(Picture: PTile; X, Y, Ink: byte);

implementation

procedure Dot(Picture: PTile; X, Y, Ink: byte);
var
  P: ^byte;
  Mask, Plane: byte;
begin
  P := Ptr(Seg(Picture^), Ofs(Picture^) + Y * 12 + X shr 3);
  Mask := $80 shr (X and 7);
  for Plane := 1 to 4 do
  begin
    if Ink and 8 <> 0 then P^ := P^ or Mask else P^ := P^ and not Mask;
    Ink := Ink shl 1;
    Inc(P, 720);
  end;
end;

end.
