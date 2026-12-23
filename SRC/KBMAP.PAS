unit KBMap;
{$G+,R-,S-,I+,A+}

interface

procedure ResetMapView;

procedure MapVisit(Island: byte);

implementation

uses KBReport, KBTables, KBUI, KBGfx, KBInput, Crt, KBState;

var
  RevealAll: boolean;

procedure ResetMapView;
begin
  RevealAll := false;
end;

procedure MapVisit(Island: byte);
label
  Render;

const
  XCaption = 'X:';
  YCaption = 'Y:';
  NorthCaption = 'ë';
  SouthCaption = 'û';
  WestCaption = 'á';
  EastCaption = 'B';

  { Tile numbers 0..31, then sand, water, forest and mountains. }
  MapColor: array[0..95] of byte = (
    10,15, 8,15, 7,13, 0,13,13,13,13,13,12, 0,15, 0,
     0, 0, 7, 0, 0, 0,13, 1, 0, 0, 0, 0,12, 0, 0, 0,
    14,14,14,14,14,14,14,14,14,14,14,14,14,14,14,14,
     9, 9, 9, 9, 9, 9, 9, 9, 9, 9, 9, 9, 9, 9, 9, 9,
     2, 2, 2, 2, 2, 2, 2, 2, 2, 2, 2, 2, 2, 2, 2, 2,
     6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6);

var
  X, Y, Index, Target: word;
  Row: array[0..65] of byte;
  ShowAll: boolean;
  Color, I: byte;

procedure PrintMap;

const
  Name1 = 'êAÇçéãÖëúÖ';
  Name2 = 'áÄÅéãéíàü';
  Name3 = 'íÄâÉÄçàü';
  Name4 = 'Äãúèàü';
  Name5 = 'CÄïÄêàü';

var
  X, Y, I, Kind: byte;
  K: word;

begin
  {$I-} Write(Game.Runtime.Lst,#7); {$I+}
  if IOResult = 0 then
  begin
    Write(Game.Runtime.Lst, #14);

    case Island of
      1: WriteLn(Game.Runtime.Lst, Name1);
      2: WriteLn(Game.Runtime.Lst, Name2);
      3: WriteLn(Game.Runtime.Lst, Name3);
      4: WriteLn(Game.Runtime.Lst, Name4);
      5: WriteLn(Game.Runtime.Lst, Name5);
    end;

    WriteLn(Game.Runtime.Lst);
    Write(Game.Runtime.Lst, #27, 'A', #8);
    Write(Game.Runtime.Lst, #27, 'K', #194, #1);

    for K := 1 to 450 do Write(Game.Runtime.Lst, #1);
    WriteLn(Game.Runtime.Lst);
    for Y := 5 to 60 do
    begin
      Write(Game.Runtime.Lst, #27, 'K', #194, #1, #255);

      for X := 5 to 60 do
      begin
        Kind := 8;

        if Game.Campaign.Flags.Discovery[Island, X, Y] or Game.Campaign.Flags.LocalMapOwned[Island] then
          case Game.Campaign.Map[Island, X, Y] of
            0, 32..47: Kind := 1;
            12, 28: Kind := 1;
            14, 4, 48..63: Kind := 3;
            64..79: Kind := 4;
            80..95: Kind := 5;
            1..3: Kind := 2;
            18: Kind := 2;
            7: Kind := 2;
            8: Kind := 6;
            5: Kind := 9;
          else Kind := 7;
          end;

        for I := 0 to 7 do Write(Game.Runtime.Lst, Chr(PrinterColumnPatterns[Kind, I]));
      end;

      WriteLn(Game.Runtime.Lst, #255);
    end;

    Write(Game.Runtime.Lst, #27, 'K', #194, #1);
    for K := 1 to 450 do Write(Game.Runtime.Lst, #128);
    WriteLn(Game.Runtime.Lst);
  end;
end;

procedure DrawMapCursor(Color: byte);
var
  I: byte;

begin
  for I := 0 to 2 do DrawLine(X, Y + I, X + 3, Y + I, Color);
end;

begin
  DrawDialog(104, 56, 392, 286);

  if Game.Campaign.Flags.LocalMapOwned[Island] then HeaderPrompt(4)
  else HeaderPrompt(5);
  DrawLine(105, 70, 391, 70, 15);
  DrawLine(105, 272, 391, 272, 15);
  DrawLine(105, 69, 391, 69, 7);
  DrawLine(105, 71, 391, 71, 7);
  DrawLine(105, 271, 391, 271, 7);
  DrawLine(105, 273, 391, 273, 7);
  DrawIslandName(Island, 26, 60, true);
  DrawText(false, 20, 276, XCaption);
  Str(Game.Campaign.Hero.X, Game.Runtime.TextBuffer);
  DrawText(false, 23, 276, Game.Runtime.TextBuffer);
  DrawText(false, 37, 276, YCaption);
  Str(Game.Campaign.Hero.Y, Game.Runtime.TextBuffer);
  DrawText(false, 40, 276, Game.Runtime.TextBuffer);
Render:
  ShowAll := RevealAll and Game.Campaign.Flags.LocalMapOwned[Island];
  Index := (Island - 1) * 66 * 66;
  Target := Game.Runtime.PicturePage + 72 * 80 + 15;
  for Y := 0 to 65 do
  begin
    { The map is stored by column. Collect one row, then switch the
      EGA plane only four times for all 33 pairs of 4x3 dots. }
    asm
      mov si, Index
      lea di, Row
      lea bx, MapColor
      mov ah, ShowAll
      mov cx, 66
    @Color:
      mov al, byte ptr Game.Campaign.Flags.Discovery[si]
      or al, ah
      jz @Store
      mov al, byte ptr Game.Campaign.Map[si]
      cmp al, 96
      jb @Known
      xor al, al
      jmp @Store
    @Known:
      xlat
    @Store:
      mov ss:[di], al
      inc di
      add si, 66
      loop @Color

      mov ax, $a000
      mov es, ax
      mov dx, $3c4
      mov bl, 8
    @Plane:
      mov ah, bl
      mov al, 2
      out dx, ax
      lea si, Row
      mov di, Target
      mov cx, 33
    @Pair:
      xor al, al
      test ss:[si], bl
      jz @Right
      mov al, $f0
    @Right:
      test ss:[si+1], bl
      jz @Paint
      or al, $0f
    @Paint:
      mov es:[di+80], al
      mov es:[di+160], al
      stosb
      add si, 2
      loop @Pair
      shr bl, 1
      jne @Plane
    end;
    Inc(Index);
    Inc(Target, 240);
  end;

  X := Game.Campaign.Hero.X * 4 + 120;
  Y := Game.Campaign.Hero.Y * 3 + 72;
  DrawText(false, 31, 74, NorthCaption);
  DrawText(false, 31, 260, SouthCaption);
  DrawText(false, 14, 172, WestCaption);
  DrawText(false, 47, 172, EastCaption);

  repeat
    Color := 12;
    repeat
      DrawMapCursor(Color);
      Color := Color xor 8;
      I := 25;
      while (I <> 0) and not BIOSKeyPressed do
      begin
        Delay(2);
        Dec(I);
      end;
    until I <> 0;
    Game.Runtime.LastScan := ReadScanCode;

    if Game.Runtime.LastScan = 63 then
    begin
      PrintMap;
      goto Render
    end;

    if (Game.Runtime.LastScan = 57) and Game.Campaign.Flags.LocalMapOwned[Island] then
    begin
      RevealAll := not RevealAll;
      goto Render;
    end;
  until Game.Runtime.LastScan = 1;
  HeaderPrompt(0);
end;

begin
  ResetMapView;
end.
