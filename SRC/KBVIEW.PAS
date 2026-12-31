unit KBView;
{$G+,R-,S-,I+,A+}

interface

procedure DrawAdventureField;
procedure RestoreFieldBuffer(WasBuffered: boolean);

implementation

uses KBState, KBGfx, KBUI{$IFDEF LAPLAND}, LapGfx{$ENDIF};

var
  Buffered: array[-3..3, -3..3] of integer;
  BufferedHeading, BufferedShip: boolean;

const
  FieldTop = 19 * 80;

procedure CopyField(Source, Target: word);
begin
  { EGA write mode 1 copies all four planes with each byte. }
  asm
    push ds
    mov ax, $a000
    mov es, ax
    mov ds, ax
    mov dx, $3c4
    mov ax, $0f02
    out dx, ax
    mov dx, $3ce
    mov ax, $0105
    out dx, ax
    mov di, Target
    mov si, Source
    mov bx, 327
  @Line:
    mov cx, 65
    rep movsb
    add di, 15
    add si, 15
    dec bx
    jne @Line
    mov ax, 5
    out dx, ax
    pop ds
  end;
end;

procedure RestoreFieldBuffer(WasBuffered: boolean);
begin
  { Town and status replace the back page but leave the field on screen. }
  if WasBuffered then
  begin
    CopyField(FieldTop, BackPage + FieldTop);
    FieldBuffered := True;
  end;
end;

procedure DrawAdventureField;
const
  { Wide waves. Each strip contains the keep, dark gray and light gray
    bitmaps. The horizontal strip is also used upside down. }
  Hidden = -1;
  Across = 0;
  LeftFog = Across + 3 * 12 * 8;
  RightFog = LeftFog + 3 * 2 * 60;
  Convex = RightFog + 3 * 2 * 60;
  Concave = Convex + 2 * 3 * 2 * 8;
  Fog: array[0..1427] of byte = (
    $FF, $FF, $FF, $FF, $FF, $FF, $FF, $FF, $FF, $FF, $FF, $FF,
    $01, $FF, $FF, $FF, $6B, $6F, $F7, $FF, $FF, $FF, $FD, $15,
    $01, $A0, $FE, $00, $00, $01, $00, $63, $ED, $FF, $40, $00,
    $00, $00, $00, $00, $00, $00, $00, $00, $00, $00, $00, $00,
    $00, $00, $00, $00, $00, $00, $00, $00, $00, $00, $00, $00,
    $00, $00, $00, $00, $00, $00, $00, $00, $00, $00, $00, $00,
    $00, $00, $00, $00, $00, $00, $00, $00, $00, $00, $00, $00,
    $00, $00, $00, $00, $00, $00, $00, $00, $00, $00, $00, $00,
    $00, $00, $00, $00, $00, $00, $00, $00, $00, $00, $00, $00,
    $A6, $00, $00, $00, $94, $90, $00, $00, $00, $00, $00, $A2,
    $FE, $49, $01, $79, $77, $DE, $BC, $94, $12, $00, $A1, $FC,
    $9B, $BF, $6A, $BF, $FE, $9A, $F6, $1A, $FD, $6B, $7D, $DF,
    $40, $F2, $CB, $2F, $82, $AD, $61, $70, $5F, $28, $86, $43,
    $00, $80, $AC, $00, $02, $28, $30, $18, $4C, $94, $07, $12,
    $00, $00, $00, $00, $00, $00, $00, $40, $20, $08, $00, $02,
    $00, $00, $00, $00, $00, $00, $00, $00, $00, $00, $00, $00,
    $00, $00, $00, $00, $00, $00, $00, $00, $00, $00, $00, $00,
    $00, $00, $00, $00, $00, $00, $00, $00, $00, $00, $00, $00,
    $00, $00, $00, $00, $08, $00, $00, $00, $00, $00, $00, $00,
    $00, $00, $00, $00, $01, $00, $08, $20, $00, $00, $00, $00,
    $00, $00, $00, $00, $00, $00, $00, $00, $00, $00, $10, $00,
    $00, $00, $00, $00, $00, $00, $00, $00, $00, $00, $00, $00,
    $00, $00, $00, $00, $00, $00, $00, $00, $00, $00, $00, $00,
    $00, $00, $00, $00, $00, $00, $00, $00, $00, $00, $00, $00,
    $E0, $7F, $E0, $7F, $E0, $7F, $E0, $3F, $E0, $7F, $E0, $7F,
    $E0, $3F, $E0, $3F, $E0, $7F, $E0, $7F, $E0, $7F, $E0, $7F,
    $E0, $FF, $E0, $7F, $E0, $7F, $E0, $FF, $E0, $FF, $E0, $7F,
    $E0, $FF, $E0, $FF, $E0, $FF, $E0, $FF, $E0, $FF, $E0, $FF,
    $E0, $FF, $E0, $FF, $E0, $FF, $E0, $FF, $E0, $FF, $E0, $7F,
    $E0, $7F, $E0, $7F, $E0, $7F, $E0, $7F, $E0, $7F, $E0, $7F,
    $E0, $7F, $E0, $3F, $E0, $7F, $E0, $3F, $E0, $7F, $E0, $3F,
    $E0, $7F, $E0, $3F, $E0, $3F, $E0, $3F, $E0, $7F, $E0, $3F,
    $E0, $7F, $E0, $3F, $E0, $3F, $E0, $3F, $E0, $3F, $E0, $1F,
    $E0, $3F, $E0, $3F, $E0, $1F, $E0, $7F, $E0, $3F, $E0, $7F,
    $05, $00, $03, $80, $01, $80, $03, $80, $01, $80, $06, $00,
    $01, $C0, $03, $00, $01, $00, $03, $80, $03, $80, $01, $00,
    $01, $00, $00, $00, $02, $80, $01, $00, $04, $00, $03, $80,
    $02, $00, $01, $00, $06, $00, $04, $00, $05, $00, $00, $00,
    $03, $00, $0B, $00, $02, $00, $0A, $00, $00, $00, $03, $00,
    $03, $00, $00, $80, $07, $80, $00, $80, $00, $80, $01, $80,
    $00, $80, $01, $C0, $02, $80, $07, $40, $05, $80, $03, $C0,
    $01, $80, $03, $C0, $01, $C0, $00, $80, $00, $00, $03, $C0,
    $00, $80, $00, $C0, $02, $80, $03, $C0, $01, $80, $03, $E0,
    $03, $80, $03, $80, $04, $20, $03, $80, $00, $80, $07, $80,
    $00, $00, $00, $00, $00, $00, $00, $00, $00, $00, $00, $00,
    $00, $00, $00, $00, $00, $00, $00, $00, $00, $00, $00, $00,
    $00, $00, $00, $00, $00, $00, $00, $00, $00, $00, $00, $00,
    $00, $00, $00, $00, $00, $00, $00, $00, $00, $00, $00, $00,
    $00, $00, $00, $00, $00, $00, $00, $00, $00, $00, $00, $00,
    $00, $00, $00, $00, $00, $00, $01, $00, $00, $00, $00, $00,
    $00, $00, $00, $00, $00, $00, $00, $00, $00, $00, $00, $00,
    $00, $00, $00, $00, $00, $00, $00, $00, $00, $80, $00, $00,
    $00, $00, $00, $00, $00, $00, $00, $00, $00, $40, $00, $00,
    $00, $40, $00, $00, $01, $40, $00, $00, $00, $00, $00, $00,
    $FF, $07, $FE, $07, $FF, $07, $FE, $07, $FE, $07, $FE, $07,
    $FE, $07, $FC, $07, $FE, $07, $FE, $07, $FC, $07, $FE, $07,
    $FE, $07, $FE, $07, $FE, $07, $FC, $07, $FC, $07, $FE, $07,
    $FC, $07, $FC, $07, $FC, $07, $FE, $07, $FC, $07, $FE, $07,
    $FE, $07, $FC, $07, $FC, $07, $FE, $07, $FC, $07, $FC, $07,
    $FE, $07, $FE, $07, $FE, $07, $FE, $07, $FE, $07, $FE, $07,
    $FE, $07, $FE, $07, $FE, $07, $FE, $07, $FF, $07, $FF, $07,
    $FE, $07, $FE, $07, $FE, $07, $FF, $07, $FF, $07, $FF, $07,
    $FF, $07, $FF, $07, $FF, $07, $FF, $07, $FF, $07, $FF, $07,
    $FF, $07, $FE, $07, $FF, $07, $FF, $07, $FE, $07, $FE, $07,
    $00, $20, $01, $80, $00, $00, $01, $E0, $00, $C0, $00, $80,
    $01, $C0, $03, $C0, $01, $C0, $01, $C0, $00, $80, $01, $00,
    $00, $A0, $01, $C0, $01, $A0, $03, $C0, $03, $40, $01, $80,
    $01, $60, $01, $A0, $01, $60, $01, $E0, $01, $40, $01, $E0,
    $00, $50, $01, $40, $01, $80, $01, $A0, $03, $A0, $03, $80,
    $01, $C0, $00, $80, $00, $80, $00, $D0, $01, $00, $01, $40,
    $01, $C0, $00, $20, $00, $20, $00, $20, $00, $80, $00, $C0,
    $00, $40, $00, $40, $01, $A0, $00, $80, $00, $C0, $00, $A0,
    $00, $A0, $00, $80, $00, $C0, $00, $00, $00, $C0, $00, $C0,
    $00, $80, $00, $C0, $00, $80, $00, $20, $00, $00, $00, $E0,
    $00, $00, $00, $40, $00, $00, $00, $00, $00, $00, $00, $00,
    $00, $00, $00, $00, $00, $00, $00, $00, $01, $00, $00, $80,
    $00, $00, $00, $00, $00, $00, $00, $00, $00, $80, $00, $00,
    $00, $00, $00, $00, $00, $80, $00, $00, $00, $00, $00, $00,
    $01, $80, $00, $00, $00, $00, $00, $00, $00, $00, $00, $00,
    $00, $00, $00, $00, $00, $00, $00, $00, $00, $00, $00, $00,
    $00, $00, $00, $00, $00, $00, $00, $00, $00, $00, $00, $00,
    $00, $00, $00, $00, $00, $00, $00, $00, $00, $00, $00, $00,
    $00, $00, $00, $00, $00, $00, $00, $00, $00, $00, $00, $00,
    $00, $00, $00, $00, $00, $00, $00, $00, $00, $00, $00, $00,
    { Convex 16x8 and concave 24x18, each with a horizontal reflection. }
    $FF, $FF, $1B, $FF, $01, $FF, $00, $FF, $00, $7F, $00, $FF,
    $00, $3F, $0F, $FF, $00, $00, $A4, $00, $FE, $00, $DF, $00,
    $43, $80, $13, $00, $01, $C0, $00, $00, $00, $00, $00, $00,
    $00, $00, $00, $00, $00, $00, $00, $00, $00, $00, $00, $00,
    $FF, $FF, $FF, $D8, $FF, $80, $FF, $00, $FE, $00, $FF, $00,
    $FC, $00, $FF, $F0, $00, $00, $00, $25, $00, $7F, $00, $FB,
    $01, $C2, $00, $C8, $03, $80, $00, $00, $00, $00, $00, $00,
    $00, $00, $00, $00, $00, $00, $00, $00, $00, $00, $00, $00,
    $C0, $3F, $FF, $C0, $7F, $FF, $C0, $7F, $FF, $C0, $7F, $FF,
    $C0, $1F, $FF, $C0, $1F, $FF, $C0, $1F, $FF, $C0, $1F, $FF,
    $C0, $1F, $FF, $C0, $00, $FF, $C0, $00, $EF, $C0, $00, $00,
    $C0, $00, $00, $C0, $00, $00, $C0, $00, $00, $C0, $00, $00,
    $C0, $00, $00, $C0, $00, $0F, $02, $C0, $00, $03, $80, $00,
    $03, $80, $00, $04, $80, $00, $01, $E0, $00, $02, $20, $00,
    $00, $00, $00, $00, $60, $00, $00, $80, $00, $00, $DD, $00,
    $00, $22, $10, $00, $09, $B9, $00, $04, $EF, $00, $01, $E2,
    $00, $01, $00, $00, $00, $40, $00, $00, $00, $00, $00, $00,
    $00, $00, $00, $00, $00, $00, $00, $00, $00, $00, $00, $00,
    $00, $00, $00, $00, $00, $00, $00, $20, $00, $00, $00, $00,
    $00, $00, $00, $00, $00, $00, $00, $01, $00, $00, $00, $40,
    $00, $00, $00, $00, $00, $00, $00, $00, $00, $00, $00, $00,
    $00, $00, $00, $00, $00, $00, $FF, $FC, $03, $FF, $FE, $03,
    $FF, $FE, $03, $FF, $FE, $03, $FF, $F8, $03, $FF, $F8, $03,
    $FF, $F8, $03, $FF, $F8, $03, $FF, $F8, $03, $FF, $00, $03,
    $F7, $00, $03, $00, $00, $03, $00, $00, $03, $00, $00, $03,
    $00, $00, $03, $00, $00, $03, $00, $00, $03, $F0, $00, $03,
    $00, $03, $40, $00, $01, $C0, $00, $01, $C0, $00, $01, $20,
    $00, $07, $80, $00, $04, $40, $00, $00, $00, $00, $06, $00,
    $00, $01, $00, $00, $BB, $00, $08, $44, $00, $9D, $90, $00,
    $F7, $20, $00, $47, $80, $00, $00, $80, $00, $02, $00, $00,
    $00, $00, $00, $00, $00, $00, $00, $00, $00, $00, $00, $00,
    $00, $00, $00, $00, $00, $00, $00, $00, $00, $00, $00, $00,
    $00, $04, $00, $00, $00, $00, $00, $00, $00, $00, $00, $00,
    $00, $80, $00, $02, $00, $00, $00, $00, $00, $00, $00, $00,
    $00, $00, $00, $00, $00, $00, $00, $00, $00, $00, $00, $00);
var
  Corner: array[-3..4, -3..4] of byte;
  Visible: array[-3..3, -3..3] of boolean;
  Changed: array[-4..4, -4..4] of boolean;
  Tile: integer;
  DX, DY, X, Y: integer;
  Destination: word;
  Picture, Island: byte;

  procedure Strip(Target, Source, PlaneSize: word; Width, Height, Skip: byte;
    Step: integer);
  begin
    { AND all planes with the keep mask, then OR the two gray colors.
      Each video read loads the EGA latches for the following write. }
    asm
      mov ax, $a000
      mov es, ax
      mov dx, $3ce
      mov ax, $0803
      out dx, ax
      mov ax, $0f02
    @Plane:
      mov dx, $3c4
      out dx, ax
      push ax
      lea si, Fog
      add si, Source
      mov di, Target
      xor ch, ch
      mov bl, Height
    @Row:
      mov cl, Width
    @Byte:
      lodsb
      mov ah, es:[di]
      stosb
      loop @Byte
      mov cl, Skip
      add si, cx
      add di, Step
      dec bl
      jne @Row
      mov ax, PlaneSize
      add Source, ax
      pop ax
      cmp ah, 7
      je @Done
      cmp ah, 8
      mov ax, $0702
      je @Plane
      mov dx, $3ce
      mov ax, $1003
      out dx, ax
      mov ax, $0802
      jmp @Plane
    @Done:
      mov dx, $3ce
      mov ax, 3
      out dx, ax
      mov dx, $3c4
      mov ax, $0f02
      out dx, ax
    end;
  end;

  procedure DrawCorners;
  const
    { Bits identify visible tiles NW, NE, SW, SE. A single hidden tile
      gives a convex corner. A single visible tile gives a concave one. }
    Turn: array[0..15] of byte = (0, 6, 5, 0, 8, 0, 0, 2,
      7, 0, 0, 1, 0, 4, 3, 0);
  var
    DX, DY: integer;
    Kind: byte;
    Start, Source: word;
  begin
    FillChar(Corner, SizeOf(Corner), 0);
    for DY := -2 to 3 do
      for DX := -2 to 3 do
      begin
        Kind := Turn[Ord(Visible[DX - 1, DY - 1]) + 2 * Ord(Visible[DX, DY - 1]) +
          4 * Ord(Visible[DX - 1, DY]) + 8 * Ord(Visible[DX, DY])];
        Corner[DX, DY] := Kind;
        if (Kind <> 0) and (Changed[DX - 1, DY - 1] or Changed[DX, DY - 1] or
          Changed[DX - 1, DY] or Changed[DX, DY]) then
        begin
          Start := BackPage + 152 * 80 + 27 + DY * 4800 + DX * 12;
          if Kind <= 4 then
          begin
            Source := Convex + ((Kind - 1) and 1) * 48;
            if Kind <= 2 then Strip(Start - 241, Source, 16, 2, 8, 0, 78)
            else Strip(Start + 159, Source, 16, 2, 8, 0, -82);
          end
          else
          begin
            Source := Concave + ((Kind - 1) and 1) * 162;
            Dec(Start, 1 + ((Kind - 1) and 1));
            if Kind <= 6 then Strip(Start - 960, Source, 54, 3, 18, 0, 77)
            else Strip(Start + 880, Source, 54, 3, 18, 0, -83);
          end;
        end;
      end;
  end;

  procedure DrawFog;
  const
    CutX: array[0..8] of byte = (0, 1, 1, 1, 1, 2, 2, 2, 2);
    CutY: array[0..8] of byte = (0, 5, 5, 5, 5, 12, 12, 12, 12);
  var
    DX, DY: integer;
    Start, Source: word;
    Width, Height, Cut: byte;
  begin
    DrawCorners;
    { Only the outer ring can be hidden. Clip the ends to the field. }
    for DY := -3 to 3 do
      for DX := -3 to 3 do
      begin
        Start := BackPage + 152 * 80 + 27 + DY * 4800 + DX * 12;
        if (DX > -3) and (Visible[DX - 1, DY] <> Visible[DX, DY]) and
          (Changed[DX - 1, DY] or Changed[DX, DY]) then
        begin
          if Visible[DX, DY] then Source := LeftFog else Source := RightFog;
          Height := 60;
          if DY = -3 then Height := 13;
          if DY = 3 then Height := 14;
          if DY = -3 then
          begin
            Inc(Source, 94);
            Inc(Start, 3760);
          end;
          Cut := CutY[Corner[DX, DY]];
          Dec(Height, Cut + CutY[Corner[DX, DY + 1]]);
          Strip(Start - 1 + Cut * 80, Source + Cut * 2, 120, 2, Height, 0, 78);
        end;
        if (DY > -3) and (Visible[DX, DY - 1] <> Visible[DX, DY]) and
          (Changed[DX, DY - 1] or Changed[DX, DY]) then
        begin
          Width := 12;
          Source := Across;
          if Abs(DX) = 3 then Width := 2;
          if DX = -3 then
          begin
            Width := 3;
            Inc(Start, 9);
            Inc(Source, 9);
          end;
          Cut := CutX[Corner[DX, DY]];
          Dec(Width, Cut + CutX[Corner[DX + 1, DY]]);
          Inc(Source, Cut);
          Inc(Start, Cut);
          if Visible[DX, DY] then
            Strip(Start + 160, Source, 96, Width, 8, 12 - Width, -80 - Width)
          else
            Strip(Start - 240, Source, 96, Width, 8, 12 - Width, 80 - Width);
        end;
      end;
  end;

  procedure DrawEdge(Target: word);
  var
    Left, Top, Width, Height: byte;
    Source: word;
    Bank: pointer;
  begin
    { A scanline has 80 bytes. A tile has 12 bytes in each of 60 rows. }
    Left := 0;
    Top := 0;
    Width := 12;
    Height := 60;
    if DX = -3 then Left := 9;
    if DY = -3 then Top := 47;
    if DX = -3 then Width := 3;
    if DX = 3 then Width := 2;
    if DY = -3 then Height := 13;
    if DY = 3 then Height := 14;
    Inc(Target, Top * 80 + Left);
    if not Visible[DX, DY] then
    begin
      if Width = 3 then ClearRectangle(8, Target div 80, 24, Target div 80 + Height - 1);
      ClearRectangle((Target mod 80) * 8, Target div 80,
        (Target mod 80 + Width) * 8, Target div 80 + Height - 1);
      Exit;
    end;

    Inc(Target, BackPage);
    Bank := Game.Runtime.PictureBanks[Picture shr 4];
    Source := (Picture and 15) * 2880 + Top * 12 + Left;
    { Each plane has 60 rows of 12 bytes. The left edge spans three bytes. }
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
    @EdgePlane:
      out dx, ax
      push si
      push di
      mov bl, Height
      cmp Width, 2
      je @NarrowRow
      cmp Width, 3
      jne @WideRow
    @LeftRow:
      movsw
      movsb
      add si, 9
      add di, 77
      dec bl
      jne @LeftRow
      jmp @NextPlane
    @NarrowRow:
      movsw
      add si, 10
      add di, 78
      dec bl
      jne @NarrowRow
      jmp @NextPlane
    @WideRow:
      mov cx, 6
      rep movsw
      add di, 68
      dec bl
      jne @WideRow
    @NextPlane:
      pop di
      pop si
      add si, 720
      shr ah, 1
      jnc @EdgePlane
      pop ds
    end;
  end;

begin
  DialogClose;
  Game.Runtime.PicturePage := BackPage;
  Island := Game.Campaign.Island;
  {$IFDEF LAPLAND}PrepareLapArt;{$ENDIF}
  { The extra row and column on each side absorb marks beyond the field. }
  FillChar(Changed, SizeOf(Changed), Ord(not FieldBuffered));
  { The tile check below also covers a change of ground under the knight. }
  if Game.Runtime.HeroOnShip or BufferedShip or
    (BufferedHeading <> Game.Campaign.Flags.Heading) then Changed[0, 0] := True;
  BufferedHeading := Game.Campaign.Flags.Heading;
  BufferedShip := Game.Runtime.HeroOnShip;
  for DY := -3 to 3 do
    for DX := -3 to 3 do
    begin
      X := Game.Campaign.Hero.X + DX;
      Y := Game.Campaign.Hero.Y + DY;
      Visible[DX, DY] := ((Abs(DX) < 3) and (Abs(DY) < 3)) or
        ((X >= 0) and (X <= 65) and (Y >= 0) and (Y <= 65) and
        Game.Campaign.Flags.Discovery[Island, X, Y]);
      if Visible[DX, DY] then Tile := Game.Campaign.Map[Island, X, Y]
      else Tile := Hidden;
      {$IFDEF LAPLAND}
      if Tile in [5, 22] then Tile := LapPicture(Island, X, Y);
      {$ENDIF}
      { A moving boundary removes old fog from the adjacent tiles. }
      if FieldBuffered and ((Buffered[DX, DY] = Hidden) <> (Tile = Hidden)) then
      begin
        Changed[DX - 1, DY - 1] := True;
        Changed[DX + 1, DY - 1] := True;
        Changed[DX - 1, DY + 1] := True;
        Changed[DX + 1, DY + 1] := True;
        Changed[DX - 1, DY] := True;
        Changed[DX + 1, DY] := True;
        Changed[DX, DY - 1] := True;
        Changed[DX, DY + 1] := True;
      end;
      { Armies, the knight and ships can change art without changing ID. }
      if (Buffered[DX, DY] <> Tile) or (Tile = 5) or (Tile = 6) or
        (Tile = 14) or (Tile = 15) then Changed[DX, DY] := True;
      Buffered[DX, DY] := Tile;
    end;

  for DY := -3 to 3 do
    for DX := -3 to 3 do
      if Changed[DX, DY] then
      begin
        Destination := 152 * 80 + 27 + DY * 4800 + DX * 12;
        Picture := Buffered[DX, DY];
        if (Abs(DX) = 3) or (Abs(DY) = 3) then DrawEdge(Destination)
        else if (DX <> 0) or (DY <> 0) then DrawPictureTile(Destination, Picture)
        else if Game.Runtime.HeroOnShip then DrawTile(Destination, Picture, 15)
        else DrawTile(Destination, Picture, 6);
      end;

  DrawFog;
  { Clip the partial byte on the back page before presenting it. }
  DrawLine(0, 19, 0, 345, 15);
  DrawLine(1, 19, 1, 345, 15);
  DrawLine(2, 19, 2, 345, 7);
  DrawLine(3, 19, 3, 345, 7);
  FieldBuffered := True;
  CopyField(BackPage + FieldTop, FieldTop);
  Game.Runtime.PicturePage := FieldOrigin;
end;

end.
