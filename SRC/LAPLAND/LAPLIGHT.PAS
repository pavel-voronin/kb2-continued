unit LapLight;
{$G+,R-,S-,I+,A+}

interface

procedure AwaitVictoryKey;

implementation

uses Crt, KBState, KBInput, KBGfx;

const
  Pitch = 12;
  Height = 52;
  PlaneSize = Pitch * Height;

type
  { One 96 x 52 patch, in native EGA plane order. }
  TPatch = array[0..3, 0..PlaneSize - 1] of byte;
  TRocket = record
    Left, Width, CenterX, CenterY, Radius, Delay, Period, Body, Tip, Spark: byte;
  end;

const
  { Left and Width are byte columns. Centers are local to the patch. }
  Rockets: array[0..3] of TRocket = (
    (Left: 6; Width:12; CenterX:48; CenterY:24; Radius:43; Delay: 0; Period:47; Body:12; Tip:14; Spark:15),
    (Left:24; Width: 9; CenterX:31; CenterY:28; Radius:30; Delay:12; Period:57; Body:11; Tip:15; Spark: 9),
    (Left:48; Width: 9; CenterX:32; CenterY:23; Radius:34; Delay: 6; Period:51; Body:13; Tip:15; Spark:12),
    (Left:63; Width:12; CenterX:50; CenterY:24; Radius:43; Delay:19; Period:63; Body:14; Tip:12; Spark:15));

{ Only the back page is visible at this point. Never borrow the map page. }
procedure Transfer(var Image: TPatch; Address: word; W, H: byte; ReadBack: boolean);
var
  Plane, Row: byte;
  I, Dest: word;
begin
  for Plane := 0 to 3 do
  begin
    if ReadBack then
    begin
      PortW[$3CE] := (word(Plane) shl 8) or 4;
      Dest := Address;
      I := 0;
      for Row := 1 to H do
      begin
        Move(Mem[$A000:Dest], Image[Plane,I], W);
        Inc(Dest, 80);
        Inc(I, Pitch)
      end
    end
    else
    begin
      { Copy a whole plane in one pass. The next patch reuses the same
        drawing buffer, including when only nine bytes per row are visible. }
      PortW[$3C4] := ($100 shl Plane) or 2;
      I := Plane * PlaneSize;
      asm
        push ds
        mov ax, $A000
        mov es, ax
        mov di, Address
        lds si, Image
        add si, I
        xor bx, bx
        mov bl, W
        mov dl, H
        cld
      @Scan:
        mov cx, bx
        rep movsb
        add di, 80
        sub di, bx
        add si, Pitch
        sub si, bx
        dec dl
        jnz @Scan
        pop ds
      end
    end
  end;
  PortW[$3C4] := $0F02;
  if ReadBack then PortW[$3CE] := 4
end;

procedure Firework(var Sky: TPatch; Index, Age, Cycle: byte);
const
  { Radial velocities at the two EGA pixel scales. }
  DX: array[0..19] of integer = (64,61,52,38,20,0,-20,-38,-52,-61,-64,-61,-52,-38,-20,0,20,38,52,61);
  DY: array[0..19] of integer = (0,14,26,36,42,44,42,36,26,14,0,-14,-26,-36,-42,-44,-42,-36,-26,-14);
  { Distance at age J, in 256ths of the range. With drag the
    outward velocity retains 7/8 of its value each tick. }
  Travel: array[0..29] of byte = (
    0,32,60,85,106,125,141,155,168,179,189,197,204,211,217,
    221,226,230,233,236,238,240,242,244,246,247,248,249,250,251);
var
  CX, CY, I, J, Ray, Range, Tail, T, K, X, Y, Limit: integer;
  VX, VY, LastX, LastY, N, Gap: integer;
  Color: byte;

  procedure Point(PX, PY: integer; Ink: byte);
  var
    B: word;
    M: byte;
  begin
    if (word(PX) >= word(Limit)) or (word(PY) >= Height) then Exit;
    B := PY * Pitch + PX shr 3;
    M := $80 shr (PX and 7);
    if Odd(Ink) then Sky[0,B] := Sky[0,B] or M else Sky[0,B] := Sky[0,B] and not M;
    if Ink and 2 <> 0 then Sky[1,B] := Sky[1,B] or M;
    if Ink and 4 <> 0 then Sky[2,B] := Sky[2,B] or M;
    if Ink and 8 <> 0 then Sky[3,B] := Sky[3,B] or M
  end;

begin
  FillChar(Sky[0], PlaneSize, $FF);
  FillChar(Sky[1], PlaneSize * 3, 0);
  Limit := Rockets[Index].Width * 8;
  { Fixed pinpoints of the original night sky. }
  case Index of
    0: begin Point(21,4,15); Point(80,44,15) end;
    1: begin Point(3,22,15); Point(45,7,15); Point(63,44,15) end;
    2: Point(65,49,15);
    3: begin Point(1,45,15); Point(31,5,15); Point(82,44,15) end
  end;
  CX := Rockets[Index].CenterX;
  CY := Rockets[Index].CenterY;
  with Rockets[Index] do
  begin
    if Age < 12 then
    begin
      { Rise to the burst center, slowing down as the tail shortens. }
      T := 12 - Age;
      Y := CY + (Height - CY - 2) * T * T div 144;
      for J := 0 to T + 6 do
      begin
        X := CX + (1 - 2 * (Index and 1)) * (Y + J - CY) div 4;
        if J = 0 then
        begin
          Point(X, Y - 1, 15);
          Point(X - 1, Y, Tip);
          Point(X + 1, Y, Tip)
        end;
        if J < 3 then Point(X, Y + J, 15)
        else if J <= 7 then Point(X, Y + J, Body)
        else if (J + Age) mod 3 = 0 then Point(X, Y + J, Spark)
      end
    end
    else if Age < 42 then
    begin
      T := Age - 12;
      { Sample earlier positions along each spark's path. The oldest
        part fades first, leaving just the falling tip at the end. }
      Tail := T - 12;
      if T > 17 then Inc(Tail, T - 17);
      if Tail < 1 then Tail := 1;
      for I := 0 to 19 do
      begin
        Ray := (I + Index + Cycle) mod 20;
        if T < 23 + (Ray * 5 + Cycle) mod 7 then
        begin
          Range := Radius - (Ray * 7 + Cycle * 3) mod 6;
          if Odd(I) then Range := Range * 2 div 3;
          VX := Range * DX[Ray] div 64;
          VY := Range * DY[Ray] div 64;
          for J := Tail to T do
          begin
            X := CX + VX * Travel[J] div 256;
            Y := CY + (VY * Travel[J] + 12 * J * J) div 256;
            if (J > Tail) and (T < 23) then
            begin
              { Join successive positions while the trail is still bright. }
              Gap := Abs(X - LastX);
              if Abs(Y - LastY) > Gap then Gap := Abs(Y - LastY);
              for N := 1 to Gap - 1 do
                Point(LastX + (X - LastX) * N div Gap,
                      LastY + (Y - LastY) * N div Gap, Body)
            end;
            Color := Body;
            if (J = T) or ((T < 11) and (J = Tail)) then Color := Tip;
            if (J = T) and ((T + I) mod 4 = 0) then Color := Spark;
            if (T < 23) or (J = T) or Odd(J + Ray) then Point(X, Y, Color);
            LastX := X;
            LastY := Y
          end
        end
      end;
      if T < 16 then
      begin
        if T < 10 then Color := 15 else Color := Tip;
        K := 5 - T div 3;
        for J := -K to K do
        begin
          Point(CX + J, CY, Color);
          Point(CX, CY + J * 3 div 4, Color)
        end
      end
    end;
    Transfer(Sky, BackPage + 19 * 80 + Left, Width, Height, false)
  end
end;

const
  StarOffset = BackPage + 43 * 80 + 36;

{ A narrow reflection crosses the gold. Only 6 -> 14 and 14 -> 15
  change, with the exact original planes restored behind the reflection. }
procedure Shine(var Original, Light: TPatch; Phase: byte);
var
  Row, Col, First, I: integer;
  Gold: byte;
begin
  if Phase > 24 then Exit;
  Light := Original;
  if Phase < 24 then
    for Row := 0 to 40 do
    begin
      First := Phase * 4 - Row div 2 - 8;
      for Col := First div 8 to (First + 7) div 8 do
        if word(Col) < 8 then
        begin
          I := Row * Pitch + Col;
          Gold := Original[1,I] and Original[2,I] and not Original[0,I];
          if Col * 8 <= First then Gold := Gold and ($FF shr (First - Col * 8))
          else Gold := Gold and ($FF shl (Col * 8 - First));
          Light[3,I] := Original[3,I] or Gold;
          Light[0,I] := Original[0,I] or (Gold and Original[3,I])
        end
    end;
  Transfer(Light, StarOffset, 8, 41, false)
end;

procedure Ornaments(Step: word);
const
  X: array[0..19] of word = (320,298,341,279,310,344,268,302,342,373,251,289,323,360,390,234,275,329,372,404);
  Y: array[0..19] of word = (113,128,127,161,164,160,200,198,201,198,241,238,243,239,237,277,275,278,277,276);
  Base: array[0..19] of byte = (4,6,1,4,5,4,1,4,1,6,4,6,4,1,4,6,4,6,5,1);
var
  I, P, Bright: byte;
  A, B: word;
begin
  for I := 0 to 19 do
  begin
    P := (Step + I * 17) mod 48;
    if P <= 8 then
    begin
      A := X[I];
      B := Y[I];
      Bright := Base[I] + 8;
      DrawLine(A - 2, B - 2, A + 3, B - 2, Bright);
      DrawLine(A - 3, B - 1, A + 2, B - 1, Bright);
      DrawLine(A - 2, B + 2, A + 2, B + 2, Base[I]);
      DrawLine(A - 1, B, A + 1, B, Bright);
      if P >= 4 then P := 8 - P;
      DrawLine(A - 2 + P, B - 2, A - 1 + P, B - 2, 15);
      DrawLine(A - 3 + P, B - 1, A - 3 + P, B - 1, 15);
      if P > 0 then DrawLine(A - 2, B + 2, A + 2, B + 2, Bright);
      if P >= 3 then
      begin
        DrawLine(A - 1, B - 1, A + 2, B - 1, 15);
        DrawLine(A, B, A, B, 15)
      end
    end
  end
end;

function Escape: boolean;
begin
  Escape := false;
  if not BIOSKeyPressed then Exit;
  Game.Runtime.LastScan := ReadScanCode;
  Escape := Game.Runtime.LastScan = 1
end;

procedure AwaitVictoryKey;
var
  Star, Work: TPatch;
  Tick, Step, Age: word;
  I: byte;
begin
  Transfer(Star, StarOffset, 8, 41, true);
  Tick := MemW[$40:$6C];
  Step := 0;
  repeat
    if Escape then Exit;
    if Tick <> MemW[$40:$6C] then
    begin
      Tick := MemW[$40:$6C];
      Inc(Step);
      { Hold the illustrated opening frame before the four bursts fall away. }
      if Step >= 10 then
      begin
        { The last spark of the right burst lies one row below its patch. }
        if Step = 10 then DrawLine(554, 71, 554, 71, 1);
        for I := 0 to 3 do
          with Rockets[I] do
            if Step >= 10 + Delay then
            begin
              if Escape then Exit;
              Age := Step - 10 - Delay + Period * 27 div 48;
              Firework(Work, I, (Age mod Period) * 48 div Period, (Age div Period) mod 20)
            end;
        Shine(Star, Work, (Step - 10) mod 53);
        Ornaments(Step - 10)
      end
    end
    else Delay(2)
  until false
end;

end.
