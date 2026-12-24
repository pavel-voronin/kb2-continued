unit KBBRes;
{$G+,R-,S-,I+,A+}

interface

uses KBBType;

procedure ReserveMenu(var Combat: TBattleState);
function ControlledCount(Species: byte): word;
procedure CheckLeadership(var Combat: TBattleState);
procedure UncontrolledTurn(var Combat: TBattleState);
procedure MarkPlayerUnits(var Combat: TBattleState);

implementation

uses KBVet, KBState, KBTables, KBUI, KBArt, KBGfx, KBFiles, KBInput, KBBDmg, KBBDraw, KBBMagic, KBPlayer;

procedure ReserveMenu(var Combat: TBattleState);

const
  ReserveCaption = #129#142#133#130#142#137' '#144#133#135#133#144#130;
  ListSuffix = ') ';

var
  ReserveState: TReserveState;
  Changed: boolean;

procedure DrawReserve;
var
  I: byte;

begin
  DialogBegin(DialogMin);
  DrawArmyCaption(ReserveState.ReserveMode, 0, ReserveCaption);
  ReserveState.Count := 0;

  for I := 0 to 4 do
    if Game.Runtime.BattleField[0, I] > 111 then
    begin
      Inc(ReserveState.Count);
      ReserveState.ActiveSlots[ReserveState.Count] := (Game.Runtime.BattleField[0, I] - 112) div 3;
      Str(ReserveState.Count, ReserveState.Text);
      ReserveState.Text := ReserveState.Text + ListSuffix +
        TroopName(Combat.Player[ReserveState.ActiveSlots[ReserveState.Count]].Species,
          PlayerVeteran(ReserveState.ActiveSlots[ReserveState.Count]));
      ArmyStack(false, ReserveState.Count, ReserveState.Count + 1, ReserveState.Text,
        Combat.Player[ReserveState.ActiveSlots[ReserveState.Count]].Count);
    end;

  ReserveState.Count := 0;
  for I := 5 to 9 do
    if Combat.Player[I].Species < 100 then
    begin
      Inc(ReserveState.Count);
      ReserveState.ReserveSlots[ReserveState.Count] := I;
      Str(ReserveState.Count, ReserveState.Text);
      ReserveState.Text := ReserveState.Text + ListSuffix + TroopName(Combat.Player[I].Species, PlayerVeteran(I));
      ArmyStack(true, ReserveState.Count, ReserveState.Count + 1, ReserveState.Text,
        Combat.Player[I].Count);
    end;
end;

procedure ChangeReserve;
label
  Finished;

var
  Y, Slot, Bit: byte;

begin
  Val(Chr(Game.Runtime.LastScan), ReserveState.Count, Game.Runtime.BattleTextColumn);
  if ReserveState.ReserveMode then
  begin
    if Combat.Player[ReserveState.ReserveSlots[ReserveState.Count]].Species < 100 then
      for Slot := 0 to 4 do
        if Combat.Player[Slot].Species = 100 then
        begin
          Y := 0;

          while (Y < 5) and (Game.Runtime.BattleField[0, Y] > 0) do Inc(Y);
          if Y = 5 then goto Finished;
          Bit := 1 shl (ReserveState.ReserveSlots[ReserveState.Count] - 5);
          Combat.CanMove[Slot] := Combat.ReserveSpent and Bit = 0;
          Combat.ReserveSpent := Combat.ReserveSpent and not Bit;
          MoveVeteran(ReserveState.ReserveSlots[ReserveState.Count], Slot);
          Combat.Player[Slot] := Combat.Player[ReserveState.ReserveSlots[ReserveState.Count]];
          Game.Runtime.BattleField[0, Y] := Slot * 3 + 112;
          Game.Runtime.BattleDistances[0, Y] := Combat.Player[Slot].Count;
          Combat.Player[ReserveState.ReserveSlots[ReserveState.Count]].Species := 100;
          Changed := true;
          goto Finished;
        end;
  end
  else
  begin
    if Combat.Player[ReserveState.ActiveSlots[ReserveState.Count]].Species < 100 then
      for Slot := 5 to 9 do
        if Combat.Player[Slot].Species = 100 then
        begin
          FindUnitCell(ReserveState.ActiveSlots[ReserveState.Count], 112, ReserveState.FieldX, Y);
          Game.Runtime.BattleField[ReserveState.FieldX, Y] := 0;
          Game.Runtime.BattleDistances[ReserveState.FieldX, Y] := 0;
          if not Combat.CanMove[ReserveState.ActiveSlots[ReserveState.Count]] then
            Combat.ReserveSpent := Combat.ReserveSpent or (1 shl (Slot - 5));
          MoveVeteran(ReserveState.ActiveSlots[ReserveState.Count], Slot);
          Combat.Player[Slot] := Combat.Player[ReserveState.ActiveSlots[ReserveState.Count]];
          Combat.Player[ReserveState.ActiveSlots[ReserveState.Count]].Species := 100;
          Combat.Uncontrolled[ReserveState.ActiveSlots[ReserveState.Count]] := false;
          Changed := true;
          goto Finished;
        end;
  end;

Finished:
  DrawReserve;
end;

procedure RebuildReserve;
var
  Slot, Y: byte;
begin
  if Changed then
  begin
    CheckLeadership(Combat);
    for Y := 0 to 4 do
      if Game.Runtime.BattleField[0, Y] > 111 then
      begin
        ReserveState.Selected := (Game.Runtime.BattleField[0, Y] - 112) div 3;
        LoadCreatureArt(Combat.Player[ReserveState.Selected].Species);
        CopyRecord(0, ReserveState.Selected, 8640, Game.Runtime.PictureBanks[11], Game.Runtime.PictureBanks[10]);
        DrawTile(BattleCellOffsets[Y * 6], 0, Game.Runtime.BattleField[0, Y]);
        DrawCellCount(Combat, 0, Y);
      end
      else if Game.Runtime.BattleField[0, Y] = 0 then
        DrawPictureTile(BattleCellOffsets[Y * 6], 0);
  end;
  { Отряды без контроля остаются на поле. }
  if Combat.PlayerCount = 0 then
  begin
    for Slot := 0 to 4 do
      if Combat.Player[Slot].Species < 100 then Exit;
    Game.Runtime.BattleResult := 2;
  end;
end;

begin
  Changed := false;
  ReserveState.ReserveMode := false;
  DrawReserve;
  HeaderPrompt(24);

  repeat
    Game.Runtime.LastScan := ArmyChoice(ReserveState.ReserveMode, 2);
    case Game.Runtime.LastScan of
      9: begin
        ReserveState.ReserveMode := not ReserveState.ReserveMode;
        DrawArmyCaption(ReserveState.ReserveMode, 0, ReserveCaption);
      end;

      49..53: ChangeReserve;
    end;
  until Game.Runtime.LastScan = 27;
  Game.Runtime.LastScan := 49;
  RebuildReserve;
  RedrawLowerRows(Combat);
end;

function ControlledCount(Species: byte): word;
var
  Limit: longint;
begin
  Limit := (Game.Campaign.Leadership + Game.Campaign.LeadershipBonus) div
    CreatureDefinitions[Species].Defense;
  if Limit > 65535 then Limit := 65535;
  ControlledCount := Limit;
end;

procedure CheckLeadership(var Combat: TBattleState);
var
  Slot, X, Y: byte;
  Lost: boolean;
begin
  Combat.PlayerCount := 0;
  Combat.ReadyPlayerCount := 0;
  for Slot := 0 to 4 do
    if Combat.Player[Slot].Species < 100 then
    begin
      Lost := false;
      if Combat.Player[Slot].Species < 25 then
      begin
        Combat.LeadershipLimit := ControlledCount(Combat.Player[Slot].Species);
        Lost := Combat.Player[Slot].Count > Combat.LeadershipLimit;
      end;
      if Lost then Combat.CanMove[Slot] := false
      else
      begin
        Inc(Combat.PlayerCount);
        if not Combat.CanMove[Slot] then Inc(Combat.ReadyPlayerCount);
      end;
      if Lost <> Combat.Uncontrolled[Slot] then
      begin
        Combat.Uncontrolled[Slot] := Lost;
        FindUnitCell(Slot, 112, X, Y);
        DrawCellCount(Combat, X, Y);
      end;
    end;
end;

procedure UncontrolledTurn(var Combat: TBattleState);
label
  Attack, Next, Move, Step;

const
  DirectionX: array[0..7] of shortint = (-1, 0, 1, 1, 1, 0, -1, -1);
  DirectionY: array[0..7] of shortint = (-1, -1, -1, 0, 1, 1, 1, 0);
  Caption = 'Воины вышли из под контpоля.';

var
  I, Direction, Attempt: byte;
  TX, TY: shortint;
  Slot, X, Y, Movement: byte;

begin
  for Slot := 0 to 4 do
  begin
    if (Combat.Player[Slot].Species < 100) and Combat.Uncontrolled[Slot] then
    begin
        DrawText(false, 2, 8, Caption);
        Combat.CanMove[Slot] := false;
        Movement := CreatureDefinitions[Combat.Player[Slot].Species].Movement;
        FindUnitCell(Slot, 112, X, Y);
Step:
          TX := X;
          TY := Y;

          if FindAdjacent(TX, TY, 111) then goto Attack;
          TX := X;
          TY := Y;

          if FindAdjacent(TX, TY, 31) then goto Attack;
          Direction := Random(8);
          for Attempt := 1 to 8 do
          begin
            Game.Runtime.StepX := DirectionX[Direction];
            Game.Runtime.StepY := DirectionY[Direction];
            TX := X + Game.Runtime.StepX;
            TY := Y + Game.Runtime.StepY;
            if (TX >= 0) and (TX < 6) and (TY >= 0) and (TY < 5) then
              if Game.Runtime.BattleField[TX, TY] = 0 then goto Move;
            Direction := (Direction + 1) mod 8;
          end;
          goto Next;
Move:
          Dec(Movement);

          for I := 1 to 6 do PulseCell(X, Y, I);
          RelocateUnit(Combat, X, Y, TX, TY);
        if Movement > 0 then goto Step
        else goto Next;
    end
    else goto Next;
Attack:
        for I := 1 to 6 do PulseCell(X, Y, I);
        AttackUnit(Combat, X, Y, TX, TY);

        if Game.Runtime.BattleDistances[TX, TY] > 0 then AttackUnit(Combat, TX, TY, X, Y);
Next:
      end;

  Combat.RoundMagicReady := false;
end;

procedure MarkPlayerUnits(var Combat: TBattleState);
var
  Slot, X, Y: byte;

begin
  for Slot := 0 to 4 do
    if Combat.Player[Slot].Species < 100 then
    begin
      FindUnitCell(Slot, 112, X, Y);
      DrawMaskedTile(BattleCellOffsets[Y * 6 + X], Game.Runtime.BattleField[X, Y], 8);
    end;
end;

end.
