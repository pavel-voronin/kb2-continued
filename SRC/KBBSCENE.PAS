unit KBBScene;
{$G+,R-,S-,I+,A+}

interface

uses KBBType;

procedure PaintBattleTerrain(var Combat: TBattleState; TerrainDensity: byte);
procedure BattleHelp(var Combat: TBattleState);

implementation

uses KBState, KBTables, KBUI, KBGfx, KBInput, Crt, KBBMagic;

procedure PaintBattleTerrain(var Combat: TBattleState; TerrainDensity: byte);
var
  I, Terrain: byte;
  SavedSeed: longint;

  procedure BorderTile(Target: word; Picture, Left, Top, Width, Height: byte);
  var
    Bank: pointer;
    Source: word;
  begin
    { Copy only the visible bytes of each 96 by 60 tile. }
    Bank := Game.Runtime.PictureBanks[Picture shr 4];
    Source := (Picture and 15) * 2880 + Top * 12 + Left;
    asm
      push ds
      mov ax, $a000
      mov es, ax
      mov di, Target
      mov bx, Source
      lds si, Bank
      add si, bx
      mov dx, $3c4
      mov ax, $0802
    @Plane:
      out dx, ax
      push si
      push di
      mov bl, Height
      xor ch, ch
    @Row:
      push si
      push di
      mov cl, Width
      rep movsb
      pop di
      pop si
      add di, 80
      add si, 12
      dec bl
      jne @Row
      pop di
      pop si
      add si, 720
      shr ah, 1
      jnc @Plane
      pop ds
    end;
  end;

  procedure Side(Column, Left, Outward: byte);
  const
    Landscape: array[0..2] of byte = (32, 64, 80);
  var
    Row, Split, First, Second, Frame: byte;
    Tiles: array[0..6] of byte;
  begin
    { Leave grass between obstacles. Use the same neighbor bits as
      FrameTerrain. The outer edge continues beyond the screen. }
    Split := 2 + Random(4);
    First := Random(3);
    Second := (First + 1 + Random(2)) mod 3;
    for Row := 0 to 6 do
    begin
      if Random(4) = 0 then Tiles[Row] := 0
      else if Row < Split then Tiles[Row] := Landscape[First]
      else Tiles[Row] := Landscape[Second];
    end;
    for Row := 0 to 6 do
    begin
      Frame := Tiles[Row];
      if Frame <> 0 then
      begin
        Inc(Frame, Outward);
        if (Row = 0) or (Tiles[Row - 1] = Tiles[Row]) then Inc(Frame, 1);
        if (Row = 6) or (Tiles[Row + 1] = Tiles[Row]) then Inc(Frame, 2);
      end;
      case Row of
        0: BorderTile(19 * 80 + Column, Frame, Left, 47, 4, 13);
        6: BorderTile(332 * 80 + Column, Frame, Left, 0, 4, 14);
      else BorderTile((32 + (Row - 1) * 60) * 80 + Column, Frame, Left, 0, 4, 60);
      end;
    end;
  end;

begin
  Game.Runtime.PicturePage := 0;

  { Paint sand before the enemy sprites replace picture bank 2. }
  SavedSeed := RandSeed;
  Side(0, 8, 4);
  Side(76, 0, 8);
  RandSeed := SavedSeed;
  for I := 0 to 5 do
  begin
    BorderTile(19 * 80 + 4 + I * 12, 0, 0, 47, 12, 13);
    BorderTile(332 * 80 + 4 + I * 12, 0, 0, 0, 12, 14);
  end;
  DrawScreenFrame;
  Game.Runtime.PicturePage := BattleOrigin;
  CopyBattleBorder(true);
  { Боковые колонки заполняются при расстановке отрядов. }
  for I := 0 to 29 do
    if I mod 6 in [1..4] then DrawPictureTile(BattleCellOffsets[I], 0);

  case Game.Campaign.Island of
    1, 3: Terrain := 64;
    2: Terrain := 48;
    4, 5: Terrain := 80;
  end;

  I := Random(TerrainDensity);
  while I > 0 do
  begin
    Combat.Cell := Random(149) div 5;
    DrawPictureTile(BattleCellOffsets[Combat.Cell], Terrain);
    Game.Runtime.BattleField[Combat.Cell mod 6, Combat.Cell div 6] := Terrain;
    Dec(I);
  end;
end;

procedure BattleHelp(var Combat: TBattleState);

const
  ReserveHelp = '(A)  Ввод pезеpва';
  ShowUnitsHelp = '(B)  Показать своих воинов';
  EndTurnHelp = '(E)  Пеpедача хода пpотивнику';
  FlyHelp = '(F)  Пpиказ: лететь';
  MoveHelp = '(M)  Пpиказ: идти';
  NextUnitHelp = '(N)  Куpсоp на следующего воина';
  ShootHelp = '(S)  Пpиказ: стpелять';
  MagicHelp = '(U)  Волшебство';
  FleeHelp = '(F10)  Бежать с поля боя';

begin
  DialogBegin(DialogMin);
  HeaderPrompt(6);
  DialogText(false, 0, 0, ReserveHelp);
  DialogText(false, 0, 1, ShowUnitsHelp);
  DialogText(false, 0, 2, EndTurnHelp);
  DialogText(false, 0, 3, FlyHelp);
  DialogText(false, 0, 4, MoveHelp);
  DialogText(false, 0, 5, NextUnitHelp);
  DialogText(false, 0, 6, ShootHelp);
  DialogText(false, 0, 7, MagicHelp);
  DialogText(false, 0, 8, FleeHelp);
  Game.Runtime.LastScan := ReadScanCode;
  RedrawLowerRows(Combat);
end;

end.
