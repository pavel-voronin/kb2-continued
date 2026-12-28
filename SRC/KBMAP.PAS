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
  Hidden = 255;
  MapColor: array[0..95] of byte = (
    10,15, 8,15, 7,13, 0, 1, 5,15,15, 5,13, 0,15, 0,
     0, 0, 7, 0, 0, 0, 8, 1, 0, 0, 0, 0,13, 0, 0, 0,
    14,14,14,14,14,14,14,14,14,14,14,14,14,14,14,14,
     9, 9, 9, 9, 9, 9, 9, 9, 9, 9, 9, 9, 9, 9, 9, 9,
     2, 2, 2, 2, 2, 2, 2, 2, 2, 2, 2, 2, 2, 2, 2, 2,
     6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6);

type
  TMapRow = array[0..65] of byte;

var
  X, Y, Index, Target: word;
  Row: TMapRow;
  ShowAll: boolean;
  Color, I: byte;

{ Both the screen and F5 use this row of visible tiles. }
procedure CollectRow(Line: word; var Tiles: TMapRow);
var
  Start: word;
  Full, HasActors: boolean;
  Slot: byte;

  procedure Actor(AX, AY, Code, Under: byte; Known: boolean);
  begin
    if (AY <> Line) or (AX > 65) or (Game.Campaign.Map[Island, AX, AY] <> Code) then Exit;
    if (Abs(Integer(AX) - Game.Campaign.Hero.X) <= 2) and
      (Abs(Integer(AY) - Game.Campaign.Hero.Y) <= 2) then Tiles[AX] := Code
    else if Known and (Tiles[AX] <> Hidden) then Tiles[AX] := Code
    else if Game.Campaign.Flags.Discovery[Island, AX, AY] then Tiles[AX] := Under;
  end;

begin
  Start := Index + Line;
  Full := ShowAll;
  HasActors := false;
  asm
    mov si, Start
    les di, Tiles
    mov ah, Full
    mov cx, 66
  @Tile:
    mov al, byte ptr Game.Campaign.Flags.Discovery[si]
    or al, al
    jnz @Explored
    or ah, ah
    jnz @Chart
    mov al, Hidden
    jmp @Save
  @Chart:
    mov al, byte ptr Game.Campaign.Map[si]
    cmp al, 9
    je @Grass
    cmp al, 10
    je @Grass
    jmp @Visible
  @Explored:
    mov al, byte ptr Game.Campaign.Map[si]
  @Visible:
    cmp al, 96
    jb @Known
    mov al, 16
    jmp @Save
  @Known:
    cmp al, 5
    je @Actor
    cmp al, 12
    je @Actor
    cmp al, 28
    jne @Save
  @Actor:
    mov HasActors, 1
  @Grass:
    xor al, al
  @Save:
    stosb
    add si, 66
    loop @Tile
  end;
  if HasActors then
  begin
    with Game.World.WizardPosition do Actor(X, Y, 12, 0, false);
    with Game.World.MagePosition do Actor(X, Y, 28, MageItem, false);
    for Slot := 0 to 20 do
      with Game.Campaign.WanderingArmies[Island, Slot] do
        if Y = Line then Actor(X, Y, 5, ArmyItems[Island, Slot], Slot in KnownArmies[Island]);
  end;
end;

procedure PrintMap;

const
  Name1 = 'êAÇçéãÖëúÖ';
  Name2 = 'áÄÅéãéíàü';
  Name3 = 'íÄâÉÄçàü';
  Name4 = 'Äãúèàü';
  Name5 = 'CÄïÄêàü';

var
  X, Y, I, Kind, Tile: byte;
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

      CollectRow(Y, Row);
      for X := 5 to 60 do
      begin
        Tile := Row[X];
        if Tile <> Hidden then
        begin
          case Tile of
            0, 32..47: Kind := 1;
            14, 4, 48..63: Kind := 3;
            64..79: Kind := 4;
            80..95: Kind := 5;
            1..3: Kind := 2;
            18: Kind := 2;
            7: Kind := 2;
            8, 11: Kind := 6;
            5, 12, 28: Kind := 9;
            22: Kind := 8;
          else Kind := 7;
          end;

          for I := 0 to 7 do Write(Game.Runtime.Lst, Chr(PrinterColumnPatterns[Kind, I]));
        end
        else for I := 0 to 7 do Write(Game.Runtime.Lst, #0);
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
    CollectRow(Y, Row);
    asm
      lea si, Row
      lea bx, MapColor
      mov cx, 66
    @Color:
      mov al, ss:[si]
      cmp al, Hidden
      jne @PaintTile
      xor al, al
      jmp @Store
    @PaintTile:
      xlat
    @Store:
      mov ss:[si], al
      inc si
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
