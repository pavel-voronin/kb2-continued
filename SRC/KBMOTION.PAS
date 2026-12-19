unit KBMotion;
{ Движение армий рядом с героем и открытие карты. }
{$G+,R-,S-,I+,A+}

interface

procedure AdvanceNearbyRoamers(FromX, FromY: byte);
procedure RevealNearbyTiles;

implementation

uses KBState;

procedure LocateViewportBuffer(X, Y: byte); assembler;
asm
  mov ax, ds
  mov es, ax
  mov al, byte ptr Game.Campaign.Island
  dec al
  xor ah, ah
  mov dx, $1104
  mul dx
  add di, ax
  mov word ptr Game.Runtime.IslandBufferOffset, di
  mov al, X
  dec al
  dec al
  mov byte ptr Game.Runtime.ViewportLeftX, al
  mov cl, $42
  mul cl
  add di, ax
  mov al, Y
  dec al
  dec al
  mov byte ptr Game.Runtime.ViewportTopY, al
  xor ah, ah
  add di, ax
  mov word ptr Game.Runtime.ViewportBufferOffset, di
end;

function PursuitStep(Slot: byte; InView: boolean; var NX, NY: byte): boolean;
const
  { В памяти отряда X = 0 без цели, старший бит отмечает потерю из виду. }
  Searching = 255;
  LostSight = $80;
  CoordMask = $7F;
var
  Island, X, Y, TX, TY: byte;
  DX, DY: integer;

  function Clear(A, B: byte): boolean;
  begin
    Clear := not (Game.Campaign.Map[Island, A, B] in [1..3, 7, 8, 11, 18, 64..95]);
  end;

  function Visible(A, B: byte): boolean;
  var
    I, J, MX, MY: integer;
  begin
    I := Abs(Integer(A) - X);
    J := Abs(Integer(B) - Y);
    MX := (Integer(X) + A) div 2;
    MY := (Integer(Y) + B) div 2;
    Visible := false;
    if (I > 2) or (J > 2) then Exit;
    if (I < 2) and (J < 2) then Visible := true
    else if (I = 2) and (J = 2) then
      { На дальней диагонали обзор закрывают и углы препятствий. }
      Visible := Clear(MX, MY) and Clear(X, MY) and Clear(MX, Y)
        and Clear(A, MY) and Clear(MX, B)
    else if I = 2 then Visible := Clear(MX, Y) or Clear(MX, B)
    else Visible := Clear(X, MY) or Clear(A, MY);
  end;

  function FreeTile(A, B: byte): boolean;
  begin
    FreeTile := Game.Campaign.Map[Island, A, B] in [0, 9, 10];
  end;

  procedure Detour;
  var
    AX, AY, BX, BY: byte;
  begin
    { Два обхода по сторонам от прямого пути. }
    if (DX = 0) or (DY = 0) then
    begin
      AX := NX - DY div 2;
      AY := NY + DX div 2;
      BX := NX + DY div 2;
      BY := NY - DX div 2;
    end
    else
    begin
      AX := X + (DX - DY) div 4;
      AY := Y + (DY + DX) div 4;
      BX := X + (DX + DY) div 4;
      BY := Y + (DY - DX) div 4;
    end;
    if FreeTile(BX, BY) and
       (not FreeTile(AX, AY) or
        ((BX = PursuitOrigin.X) and (BY = PursuitOrigin.Y) and
         (LastSeen[Island, Slot].X < LostSight))) then
    begin
      NX := BX;
      NY := BY;
    end
    else
    begin
      NX := AX;
      NY := AY;
    end;
  end;

begin
  PursuitStep := false;
  Island := Game.Campaign.Island;
  X := Game.Campaign.WanderingArmies[Island, Slot].X;
  Y := Game.Campaign.WanderingArmies[Island, Slot].Y;
  TX := PursuitOrigin.X;
  TY := PursuitOrigin.Y;
  with LastSeen[Island, Slot] do
  begin
    if X = Searching then
    begin
      X := 0;
      Exit;
    end;
    if InView and Visible(Game.World.GenerationX, Game.World.GenerationY) then
    begin
      X := Game.World.GenerationX;
      Y := Game.World.GenerationY;
    end
    else
    begin
      if InView and Visible(TX, TY) then
      begin
        X := TX;
        Y := TY;
      end;
      { Отряд тратит ход на поиски, только если герой скрылся за препятствием. }
      if InView and (X <> 0) and
         (Abs(Integer(Game.World.GenerationX) - Game.Campaign.WanderingArmies[Island, Slot].X) <= 2) and
         (Abs(Integer(Game.World.GenerationY) - Game.Campaign.WanderingArmies[Island, Slot].Y) <= 2) then
        X := X or LostSight;
    end;
    if X = 0 then Exit;
    TX := X and CoordMask;
    TY := Y;
  end;
  DX := Integer(TX) - X;
  DY := Integer(TY) - Y;
  NX := X + Ord(DX > 0) - Ord(DX < 0);
  NY := Y + Ord(DY > 0) - Ord(DY < 0);
  { При равной длине пути предпочтителен прямой шаг. }
  if (Abs(DX) = 2) and (Abs(DY) = 1) and FreeTile(NX, Y) then NY := Y;
  if (Abs(DY) = 2) and (Abs(DX) = 1) and FreeTile(X, NY) then NX := X;
  if ((Abs(DX) = 2) or (Abs(DY) = 2)) and (Abs(DX) <> 1) and (Abs(DY) <> 1) and
     (Game.Campaign.Map[Island, NX, NY] in [22, 32..63]) then Detour;
  { При каждом шаге корабля отряды решают независимо, продолжать ли погоню. }
  if not FreeTile(NX, NY) or
     (Game.Runtime.ShipAbandonBlocked and
      ((Game.World.GenerationX <> PursuitOrigin.X) or
       (Game.World.GenerationY <> PursuitOrigin.Y)) and
      (Game.Campaign.Map[Island, Game.World.GenerationX, Game.World.GenerationY] in [48..63]) and
      (Random(2) = 1)) then
  begin
    LastSeen[Island, Slot].X := 0;
    Exit;
  end;
  if (NX = TX) and (NY = TY) then
    with LastSeen[Island, Slot] do
      if X >= LostSight then X := Searching
      else X := 0;
  PursuitStep := true;
end;

function ArmyDestination: word;
var
  Island, Slot, X, Y, NX, NY: byte;
begin
  Island := Game.Campaign.Island;
  X := Game.Runtime.ViewportLeftX + Game.Runtime.StepX;
  Y := Game.Runtime.ViewportTopY + Game.Runtime.StepY;
  { Если хода нет, занятая исходная клетка не пройдёт проверку. }
  ArmyDestination := Ofs(Game.Campaign.Map[Island, X, Y]);
  for Slot := 0 to 20 do
    if (Game.Campaign.WanderingArmies[Island, Slot].X = X) and
       (Game.Campaign.WanderingArmies[Island, Slot].Y = Y) then
    begin
      if PursuitStep(Slot, true, NX, NY) then
      begin
        Game.Campaign.Map[Island, X, Y] := ArmyItems[Island, Slot];
        ArmyItems[Island, Slot] := Game.Campaign.Map[Island, NX, NY];
        ArmyDestination := Ofs(Game.Campaign.Map[Island, NX, NY]);
      end;
      Exit;
    end;
end;

{ Вне окна отряд может только закончить погоню по памяти. }
procedure FinishPursuit;
var
  Island, Slot, NX, NY: byte;
begin
  Island := Game.Campaign.Island;
  for Slot := 0 to 20 do
    with Game.Campaign.WanderingArmies[Island, Slot] do
      if (X <= 65) and (Y <= 65) and
         ((Abs(Integer(X) - PursuitOrigin.X) > 2) or
          (Abs(Integer(Y) - PursuitOrigin.Y) > 2)) then
      begin
        if Game.Campaign.Map[Island, X, Y] = 255 then
          Game.Campaign.Map[Island, X, Y] := 5
        else if (Game.Campaign.EnemyGrace = 0) and (LastSeen[Island, Slot].X <> 0) and
                PursuitStep(Slot, false, NX, NY) then
        begin
          Game.Campaign.Map[Island, X, Y] := ArmyItems[Island, Slot];
          ArmyItems[Island, Slot] := Game.Campaign.Map[Island, NX, NY];
          Game.Campaign.Map[Island, NX, NY] := 5;
          X := NX;
          Y := NY;
        end;
      end;
end;

procedure AdvanceNearbyRoamers(FromX, FromY: byte); assembler;
asm
  mov al, FromX
  mov ah, FromY
  mov word ptr PursuitOrigin, ax
  push bp
  xor al, al
  cmp byte ptr Game.Runtime.WorldMapRedraw, al
  je @BeginRoamerScan
  dec byte ptr Game.Runtime.WorldMapRedraw

@BeginRoamerScan:
  inc al
  mov byte ptr Game.Runtime.WorldMapPending, al
  lea di, Game.Campaign.Map
  mov al, PursuitOrigin.X
  push ax
  mov al, PursuitOrigin.Y
  push ax
  call LocateViewportBuffer
  mov al, 5
  mov cl, 5
  mov ch, $1c

@RoamerColumn:
  mov ah, 5

@RoamerCell:
  cmp byte ptr [di], cl
  je @CheckEnemyGrace
  cmp byte ptr [di], ch
  je @ChooseRoamerDestination
  inc di
  dec ah
  jne @RoamerCell

@NextRoamerColumn:
  add di, $3d
  dec al
  jne @RoamerColumn
  jmp @FinalizeRoamerMarkers

@CheckEnemyGrace:
  cmp byte ptr Game.Campaign.EnemyGrace, 0
  je @ChooseRoamerDestination
  dec byte ptr Game.Campaign.EnemyGrace
  inc di
  dec ah
  or ah, ah
  jne @RoamerCell
  jmp @NextRoamerColumn

@ChooseRoamerDestination:
  inc di
  mov si, $505
  mov bp, ax
  sub si, ax
  mov ax, si
  mov byte ptr Game.Runtime.StepX, al
  mov byte ptr Game.Runtime.StepY, ah
  cmp byte ptr [di-1], cl
  jne @MageDestination
  push cx
  push di
  push bp
  call ArmyDestination
  pop bp
  pop di
  pop cx
  mov bx, ax
  jmp @TestRoamerDestination

@MageDestination:
  mov dx, ax
  xor bx, bx
  inc bl
  inc bl
  inc bh
  add dl, byte ptr Game.Runtime.ViewportLeftX
  add dh, byte ptr Game.Runtime.ViewportTopY
  sub dl, byte ptr Game.World.GenerationX
  jge @AbsoluteHeroDistanceX
  neg dl

@AbsoluteHeroDistanceX:
  cmp dl, bh
  ja @ChooseWindowStep
  sub dh, byte ptr Game.World.GenerationY
  jge @AbsoluteHeroDistanceY
  neg dh

@AbsoluteHeroDistanceY:
  cmp dh, bh
  ja @ChooseWindowStep
  mov bx, word ptr Game.Runtime.IslandBufferOffset
  mov al, byte ptr Game.World.GenerationX
  mov ah, $42
  mul ah
  add bx, ax
  mov al, byte ptr Game.World.GenerationY
  xor ah, ah
  add bx, ax
  jmp @TestRoamerDestination

@ChooseWindowStep:
  cmp al, bl
  jb @StepEastSide
  je @StepVertical
  cmp ah, bl
  jb @StepSouthWest
  ja @StepNorthWest
  mov dx, $ffbd
  jmp @OffsetDestination

@StepSouthWest:
  mov dx, $ffbe
  jmp @OffsetDestination

@StepNorthWest:
  mov dx, $ffbc
  jmp @OffsetDestination

@StepEastSide:
  cmp ah, bl
  jb @StepSouthEast
  ja @StepNorthEast
  mov dx, $41
  jmp @OffsetDestination

@StepSouthEast:
  mov dx, $42
  jmp @OffsetDestination

@StepNorthEast:
  mov dx, $40
  jmp @OffsetDestination

@StepVertical:
  cmp ah, bl
  jb @StepSouth
  mov dx, $fffe
  jmp @OffsetDestination

@StepSouth:
  xor dx, dx

@OffsetDestination:
  mov bx, di
  add bx, dx

@TestRoamerDestination:
  cmp byte ptr [bx], 0
  je @MarkRoamerDestination
  cmp byte ptr [bx], 9
  je @MarkRoamerDestination
  cmp byte ptr [bx], $a
  je @MarkRoamerDestination
  mov ax, bp
  dec ah
  or ah, ah
  jne @ContinueRoamerScan
  jmp @NextRoamerColumn

@ContinueRoamerScan:
  jmp @RoamerCell

@MarkRoamerDestination:
  mov ax, bx
  sub ax, word ptr Game.Runtime.IslandBufferOffset
  mov dl, $42
  div dl
  mov byte ptr Game.Runtime.RoamerNextX, al
  mov byte ptr Game.Runtime.RoamerNextY, ah
  mov si, di
  dec si
  cmp byte ptr [si], $1c
  jne @MarkArmyDestination
  mov byte ptr Game.Runtime.WorldMapPending, 0
  mov al, byte ptr [bx]
  xchg al, byte ptr MageItem
  mov byte ptr [si], al
  mov byte ptr [bx], $fe
  lea bx, Game.World.MagePosition
  inc bx
  jmp @UpdateRoamerPosition

@MarkArmyDestination:
  mov byte ptr [bx], $ff
  mov al, byte ptr Game.Campaign.Island
  dec al
  xor ah, ah
  mov dx, $165
  mul dx
  lea bx, Game.Campaign.WanderingArmies
  add bx, ax
  mov dx, $11
  mov al, byte ptr Game.Runtime.ViewportLeftX
  add al, byte ptr Game.Runtime.StepX
  mov ah, byte ptr Game.Runtime.ViewportTopY
  add ah, byte ptr Game.Runtime.StepY

@FindArmyX:
  cmp byte ptr [bx], al
  je @FindArmyY
  add bx, dx
  jmp @FindArmyX

@FindArmyY:
  inc bx
  cmp byte ptr [bx], ah
  je @UpdateRoamerPosition
  add bx, dx
  dec bx
  jmp @FindArmyX

@UpdateRoamerPosition:
  mov ax, bp
  dec ah
  dec bx
  mov dl, byte ptr Game.Runtime.RoamerNextX
  mov dh, byte ptr Game.Runtime.RoamerNextY
  mov word ptr [bx], dx
  or ah, ah
  jne @ContinueMovedRoamerScan
  jmp @NextRoamerColumn

@ContinueMovedRoamerScan:
  jmp @RoamerCell

@FinalizeRoamerMarkers:
  mov bx, word ptr Game.Runtime.ViewportBufferOffset
  mov al, 5
  mov cl, $ff
  mov ch, $fe

@MarkerColumn:
  mov ah, 5

@MarkerCell:
  cmp byte ptr [bx], cl
  je @RestoreArmyMarker
  cmp byte ptr [bx], ch
  je @RestoreMageMarker

@NextMarkerCell:
  inc bx
  dec ah
  jne @MarkerCell
  add bx, $3d
  dec al
  jne @MarkerColumn
  jmp @WorldMapDone

@RestoreArmyMarker:
  mov byte ptr [bx], 5
  jmp @NextMarkerCell

@RestoreMageMarker:
  mov byte ptr [bx], $1c
  jmp @NextMarkerCell

@WorldMapDone:
  pop bp
  call FinishPursuit
end;

procedure RevealNearbyTiles; assembler;
asm
  lea di, Game.Campaign.Flags.Discovery
  mov al, Game.Campaign.Hero.X
  push ax
  mov al, Game.Campaign.Hero.Y
  push ax
  call LocateViewportBuffer
  xor al, al
  inc al
  mov ah, 5

@RevealColumn:
  mov cx, 5
  rep stosb
  add di, $3d
  dec ah
  jne @RevealColumn
end;


end.
