unit KBMotion;
{ Движение армий рядом с героем и открытие карты. }
{$G+,R-,S-,I+,A+}

interface

type
  TRoamerStep = record
    X, Y, NX, NY, Under: byte;
    Slot: shortint;
  end;

function ClearArrival: byte;
function FindWanderingArmy(Island, X, Y: byte): shortint;
procedure RemoveWanderingArmy(Island, Slot: byte);
function AdvanceNearbyRoamers(FromX, FromY: byte): boolean;
procedure RevealNearbyTiles;

implementation

uses KBState, KBAdvent;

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

function FindWanderingArmy(Island, X, Y: byte): shortint;
var
  I: shortint;

begin
  FindWanderingArmy := -1;
  for I := 0 to 20 do
    if (Game.Campaign.WanderingArmies[Island, I].X = X) and
      (Game.Campaign.WanderingArmies[Island, I].Y = Y) then
    begin
      FindWanderingArmy := I;
      Exit;
    end;
end;

procedure RemoveWanderingArmy(Island, Slot: byte);
begin
  with Game.Campaign.WanderingArmies[Island, Slot] do
  begin
    if X = 255 then Exit;
    Game.Campaign.Map[Island, X, Y] := ArmyItems[Island, Slot];
    ArmyItems[Island, Slot] := 0;
    Exclude(KnownArmies[Island], Slot);
    X := 255;
  end;
end;

function PrepareRoamerStep(Island, Actor: byte; var Step: TRoamerStep): boolean;
begin
  with Step do
    if Actor = 5 then
    begin
      Slot := FindWanderingArmy(Island, X, Y);
      if Slot < 0 then
      begin
        PrepareRoamerStep := false;
        Exit;
      end;
      Under := ArmyItems[Island, Slot];
    end
    else
    begin
      Slot := -1;
      Under := MageItem;
    end;
  PrepareRoamerStep := true;
end;

procedure ApplyRoamerStep(Island: byte; var Step: TRoamerStep);
begin
  with Step do
  begin
    Game.Campaign.Map[Island, X, Y] := Under;
    if Slot < 0 then
    begin
      MageItem := Game.Campaign.Map[Island, NX, NY];
      Game.World.MagePosition.X := NX;
      Game.World.MagePosition.Y := NY;
      Game.Campaign.Map[Island, NX, NY] := 28;
    end
    else
    begin
      ArmyItems[Island, Slot] := Game.Campaign.Map[Island, NX, NY];
      Game.Campaign.WanderingArmies[Island, Slot].X := NX;
      Game.Campaign.WanderingArmies[Island, Slot].Y := NY;
      Game.Campaign.Map[Island, NX, NY] := 5;
    end;
  end;
end;

function ClearArrival: byte;
var
  Island, Actor: byte;
  Step: TRoamerStep;

  function FindSpace: boolean;
  var
    X, Y, Direction, Span, I: integer;
  begin
    { Спираль по часовой стрелке. Две стороны каждой длины, до края карты 66 на 66. }
    X := Step.X;
    Y := Step.Y;
    Direction := -1;
    for Span := 1 to 130 do
    begin
      for I := 1 to 2 * Span do
      begin
        if I <= Span then Inc(Y, Direction) else Dec(X, Direction);
        if (X >= 0) and (X <= 65) and (Y >= 0) and (Y <= 65) and
          (Game.Campaign.Map[Island, X, Y] = 0) then
        begin
          Step.NX := X;
          Step.NY := Y;
          FindSpace := true;
          Exit;
        end;
      end;
      Direction := -Direction;
    end;
    FindSpace := false;
  end;

begin
  ClearArrival := 0;
  Island := Game.Campaign.Island;
  Step.X := Game.Campaign.Hero.X;
  Step.Y := Game.Campaign.Hero.Y;
  Actor := Game.Campaign.Map[Island, Step.X, Step.Y];
  if not (Actor in [5, 12, 28]) then Exit;
  if not FindSpace then Exit;

  if Actor = 12 then
  begin
    Game.Campaign.Map[Island, Step.X, Step.Y] := 0;
    Game.World.WizardPosition.X := Step.NX;
    Game.World.WizardPosition.Y := Step.NY;
    Game.Campaign.Map[Island, Step.NX, Step.NY] := 12;
  end
  else
  begin
    if not PrepareRoamerStep(Island, Actor, Step) then
    begin
      Game.Campaign.Map[Island, Step.X, Step.Y] := 0;
      Exit;
    end;
    ApplyRoamerStep(Island, Step);
  end;
  Game.World.GenerationX := Step.NX;
  Game.World.GenerationY := Step.NY;
  ClearArrival := Actor;
end;

function AdvanceNearbyRoamers(FromX, FromY: byte): boolean;
const
  Waiting = $fe;
  Reserved = $ff;
  OpenTiles = [0, 9, 10];
var
  { К исходной клетке героя ведет одна цепочка, по шагу с каждого кольца. }
  Steps: array[1..2] of TRoamerStep;
  Island, TX, TY, Count, I: byte;
  View: array[0..4, 0..4] of byte;
  X, Y, Left, Top: byte;

  function Leaving: boolean;
  begin
    Leaving := ((TX <> FromX) or (TY <> FromY)) and
      (Game.Campaign.Map[Island, TX, TY] in [0, 4, 9..11, 14, 32..47]);
  end;

  procedure Plan(AX, AY, Actor: byte);
  var
    Step: TRoamerStep;
  begin
    if (Actor = 5) and (Game.Campaign.EnemyGrace > 0) then
    begin
      Dec(Game.Campaign.EnemyGrace);
      Exit;
    end;
    with Step do
    begin
      X := AX;
      Y := AY;
      { В одном шаге от цели идем на перехват, иначе к исходной клетке героя. }
      if (Abs(Integer(X) - TX) <= 1) and (Abs(Integer(Y) - TY) <= 1) then
      begin
        NX := TX;
        NY := TY;
      end
      else
      begin
        NX := X + Ord(X < FromX) - Ord(X > FromX);
        NY := Y + Ord(Y < FromY) - Ord(Y > FromY);
      end;
      if not (View[NX - Left, NY - Top] in OpenTiles + [Waiting]) then Exit;
      if not PrepareRoamerStep(Island, Actor, Step) then Exit;
      if Actor = 28 then Game.Runtime.WorldMapPending := 0;
      if View[NX - Left, NY - Top] = Waiting then
      begin
        Inc(Count);
        Steps[Count] := Step;
        View[X - Left, Y - Top] := Waiting;
      end
      else
      begin
        ApplyRoamerStep(Island, Step);
        View[X - Left, Y - Top] := 0;
      end;
      View[NX - Left, NY - Top] := Reserved;
    end;
  end;

begin
  Island := Game.Campaign.Island;
  TX := Game.World.GenerationX;
  TY := Game.World.GenerationY;
  Count := 0;
  AdvanceNearbyRoamers := false;
  if Game.Runtime.WorldMapRedraw > 0 then Dec(Game.Runtime.WorldMapRedraw);
  Game.Runtime.WorldMapPending := 1;
  { Исходное окно 5 на 5. Обход по столбцам, по одному шагу на клетку. }
  asm
    lea di, Game.Campaign.Map
    mov al, FromX
    push ax
    mov al, FromY
    push ax
    call LocateViewportBuffer
  end;
  Left := Game.Runtime.ViewportLeftX;
  Top := Game.Runtime.ViewportTopY;
  for X := 0 to 4 do Move(Game.Campaign.Map[Island, Left + X, Top], View[X], 5);
  if View[2, 2] in OpenTiles then View[2, 2] := Waiting;
  for X := 0 to 4 do
    for Y := 0 to 4 do
      if View[X, Y] in [5, 28] then Plan(Left + X, Top + Y, View[X, Y]);
  { При случайном ходе маг видит освобождаемую клетку последнего преследователя.
    Остальные клетки цепочки в любом случае заняты. }
  if Game.Runtime.WorldMapPending <> 0 then
    if (Count > 0) and Leaving then
      with Steps[Count] do
      begin
        Game.Campaign.Map[Island, X, Y] := Under;
        MoveRoamer(Island, 28, Game.World.MagePosition);
        Under := Game.Campaign.Map[Island, X, Y];
        Game.Campaign.Map[Island, X, Y] := 5;
      end
    else MoveRoamer(Island, 28, Game.World.MagePosition);

  { Маг мог освободить или занять выбранную клетку. }
  if Count = 0 then Exit;
  if Leaving then
  begin
    for I := 1 to Count do ApplyRoamerStep(Island, Steps[I]);
    Exit;
  end;
  if (TX = FromX) and (TY = FromY) then
  begin
    { При пропуске хода встреча происходит на клетке нападающего. }
    Game.World.GenerationX := Steps[1].X;
    Game.World.GenerationY := Steps[1].Y;
  end;
  AdvanceNearbyRoamers := Steps[1].Slot >= 0;
end;

procedure RevealNearbyTiles;
var
  Island, Slot: byte;

begin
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
  Island := Game.Campaign.Island;
  for Slot := 0 to 20 do
    with Game.Campaign.WanderingArmies[Island, Slot] do
      if (Abs(Integer(X) - Game.Campaign.Hero.X) <= 2) and
        (Abs(Integer(Y) - Game.Campaign.Hero.Y) <= 2) and
        (Game.Campaign.Map[Island, X, Y] = 5) then Include(KnownArmies[Island], Slot);
end;


end.
