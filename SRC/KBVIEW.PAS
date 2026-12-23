unit KBView;
{$G+,R-,S-,I+,A+}

interface

procedure DrawAdventureField;

implementation

uses KBState, KBGfx;

procedure DrawAdventureField;
var
  DX, DY, X, Y: integer;
  Destination: word;
  Picture, Island: byte;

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
    if DX = -3 then Left := 10;
    if DY = -3 then Top := 50;
    if Abs(DX) = 3 then Width := 2;
    if Abs(DY) = 3 then Height := 10;
    Inc(Target, Top * 80 + Left);
    if (X < 0) or (X > 65) or (Y < 0) or (Y > 65) or
      not Game.Campaign.Flags.Discovery[Island, X, Y] then
    begin
      ClearRectangle((Target mod 80) * 8, Target div 80,
        (Target mod 80 + Width) * 8, Target div 80 + Height - 1);
      Exit;
    end;

    Picture := Game.Campaign.Map[Island, X, Y];
    Bank := Game.Runtime.PictureBanks[Picture shr 4];
    Source := (Picture and 15) * 2880 + Top * 12 + Left;
    { Each plane has 60 rows of 12 bytes. Copy one or six words per row. }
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
      jne @WideRow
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
  Game.Runtime.PicturePage := 0;
  Island := Game.Campaign.Island;
  for DY := -3 to 3 do
    for DX := -3 to 3 do
    begin
      X := Game.Campaign.Hero.X + DX;
      Y := Game.Campaign.Hero.Y + DY;
      { The top left pixel of the central tile is (216, 152). }
      Destination := 152 * 80 + 27 + DY * 4800 + DX * 12;
      if (Abs(DX) = 3) or (Abs(DY) = 3) then DrawEdge(Destination)
      else
      begin
        Picture := Game.Campaign.Map[Island, X, Y];
        if (DX <> 0) or (DY <> 0) then DrawPictureTile(Destination, Picture)
        else if Game.Runtime.HeroOnShip then DrawTile(Destination, Picture, 15)
        else DrawTile(Destination, Picture, 6);
      end;
    end;

  Game.Runtime.PicturePage := FieldPage;
end;

end.
