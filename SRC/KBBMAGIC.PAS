unit KBBMagic;
{$G+,R-,S-,I+,A+}

interface

uses KBBType;

procedure CopyBattleBorder(Save: boolean);
procedure RedrawLowerRows;
procedure SelectSpellTarget(var Combat: TBattleState; Spell: byte; ConsumeScroll: boolean);
procedure MagicMenu(var Combat: TBattleState);

implementation

uses KBState, KBTables, KBUI, KBGfx, KBInput, Crt, KBBDmg, KBBDraw;

procedure RedrawLowerRows;
var
  Y, X: byte;

begin
  for Y := 3 to 4 do
    for X := 0 to 5 do
      case Game.Runtime.BattleField[X, Y] of
        32..44, 112..124: begin
          DrawTile(BattleCellOffsets[Y * 6 + X], 0, Game.Runtime.BattleField[X, Y]);
          DrawCellCount(X, Y);
        end;
      else DrawPictureTile(BattleCellOffsets[Y * 6 + X], Game.Runtime.BattleField[X, Y]);
      end;
  if Game.Runtime.PicturePage = BattlePage then CopyBattleBorder(false);
end;

procedure SelectSpellTarget(var Combat: TBattleState; Spell: byte; ConsumeScroll: boolean);
var
  X, Y: byte;

procedure TeleportUnit;
begin
  if Combat.TeleportSelected then
    case Game.Runtime.BattleField[X, Y] of
      112, 115, 118, 121, 124: begin
        HeaderPrompt(17);
        Combat.TeleportX := X;
        Combat.TeleportY := Y;
        Game.Runtime.LastScan := 48;
      end;
    else Game.Runtime.LastScan := 48;
    end
  else if Game.Runtime.BattleField[X, Y] = 0 then
    RelocateUnit(Combat.TeleportX, Combat.TeleportY, X, Y)
  else
  begin
    Combat.TeleportSelected := not ConsumeScroll;
    Game.Runtime.LastScan := 48;
  end;
end;

procedure MultiplyUnit;
var
  Slot: byte;
  MaxHitPoints: longint;

begin
  Slot := (Game.Runtime.BattleField[X, Y] - 112) div 3;
  MaxHitPoints := LongInt(65535) *
    CreatureDefinitions[Combat.Player[Slot].Species].Defense;
  if (Game.Campaign.MagicPower = 0) or
    (Combat.Player[Slot].HitPoints >= MaxHitPoints) then Exit;

  Inc(Combat.Player[Slot].HitPoints, Game.Campaign.MagicPower * 30);
  if Combat.Player[Slot].HitPoints > MaxHitPoints then
    Combat.Player[Slot].HitPoints := MaxHitPoints;
  Game.Runtime.BattleTextColumn := Combat.Player[Slot].HitPoints div
    CreatureDefinitions[Combat.Player[Slot].Species].Defense;
  if Combat.Player[Slot].HitPoints mod CreatureDefinitions[Combat.Player[Slot].Species].Defense > 0 then
    Inc(Game.Runtime.BattleTextColumn);
  Game.Runtime.BattleDistances[X, Y] := Game.Runtime.BattleTextColumn;
  Combat.Player[Slot].Count := Game.Runtime.BattleTextColumn;
  Combat.Player[Slot].AttackPower :=
    LongInt(CreatureDefinitions[Combat.Player[Slot].Species].Attack) * Combat.Player[Slot].Count;
  DrawCellCount(X, Y);
  if ConsumeScroll and (Game.Campaign.Scrolls[Spell] > 0) then Dec(Game.Campaign.Scrolls[Spell]);
end;

procedure DamageUnit(Factor: byte);
var
  Slot: byte;

begin
  Slot := (Game.Runtime.BattleField[X, Y] - 32) div 3;
  AnimateImpact(X, Y);
  Game.Runtime.BattleTextColumn := ApplyDamage(Combat.Enemy[Slot].Species, Game.Campaign.MagicPower * Factor,
    Combat.Enemy[Slot].HitPoints);

  if Game.Runtime.BattleTextColumn > 0 then ReportEnemyLoss(Combat, Slot, X, Y);
end;

procedure ResurrectUnit;
var
  Slot: byte;
  NewHitPoints, NewCount: longint;

begin
  Slot := (Game.Runtime.BattleField[X, Y] - 112) div 3;
  if Combat.Player[Slot].HitPoints >= LongInt(Combat.Player[Slot].InitialCount) *
    CreatureDefinitions[Combat.Player[Slot].Species].Defense then Exit;

  NewHitPoints := Game.Campaign.MagicPower * 50 + Combat.Player[Slot].HitPoints;
  NewCount := NewHitPoints div CreatureDefinitions[Combat.Player[Slot].Species].Defense;
  if NewHitPoints mod CreatureDefinitions[Combat.Player[Slot].Species].Defense > 0 then Inc(NewCount);
  if NewCount <= Combat.Player[Slot].InitialCount then
  begin
    Game.Runtime.BattleTextColumn := NewCount;
    Game.Runtime.BattleDistances[X, Y] := Game.Runtime.BattleTextColumn;
    Combat.Player[Slot].Count := Game.Runtime.BattleTextColumn;
    Combat.Player[Slot].HitPoints := NewHitPoints;
  end
  else
  begin
    Game.Runtime.BattleDistances[X, Y] := Combat.Player[Slot].InitialCount;
    Combat.Player[Slot].Count := Combat.Player[Slot].InitialCount;
    Combat.Player[Slot].HitPoints := LongInt(Combat.Player[Slot].InitialCount) *
      CreatureDefinitions[Combat.Player[Slot].Species].Defense;
  end;

  Combat.Player[Slot].AttackPower :=
    LongInt(CreatureDefinitions[Combat.Player[Slot].Species].Attack) * Combat.Player[Slot].Count;
  DrawCellCount(X, Y);
  if ConsumeScroll and (Game.Campaign.Scrolls[Spell] > 0) then Dec(Game.Campaign.Scrolls[Spell]);
end;

begin
  case Spell of
    7: if Combat.TeleportSelected then HeaderPrompt(17)
    else HeaderPrompt(16);
    8, 12: HeaderPrompt(16);
    9, 10, 11, 13: HeaderPrompt(20);
  end;

  if (Spell <> 8) and (Spell <> 12) and ConsumeScroll and (Game.Campaign.Scrolls[Spell] > 0) then
    Dec(Game.Campaign.Scrolls[Spell]);
  X := Combat.CursorX;
  Y := Combat.CursorY;

  repeat
    AwaitCellKey(Combat, X, Y, 15, 0);
    case Game.Runtime.LastScan of
      71: if (X > 0) and (Y > 0) then
      begin
        Dec(X);
        Dec(Y)
      end;

      72: if Y > 0 then Dec(Y);
      73: if (X < 5) and (Y > 0) then
      begin
        Inc(X);
        Dec(Y)
      end;

      75: if X > 0 then Dec(X);
      77: if X < 5 then Inc(X);
      79: if (X > 0) and (Y < 4) then
      begin
        Dec(X);
        Inc(Y)
      end;

      80: if Y < 4 then Inc(Y);
      81: if (X < 5) and (Y < 4) then
      begin
        Inc(X);
        Inc(Y)
      end;

      28: case Spell of
        7: begin
          Combat.TeleportSelected := not Combat.TeleportSelected;
          TeleportUnit
        end;

        8: case Game.Runtime.BattleField[X, Y] of 112, 115, 118, 121, 124: MultiplyUnit end;
        9: case Game.Runtime.BattleField[X, Y] of 32..44: DamageUnit(80) end;
        10: case Game.Runtime.BattleField[X, Y] of
          32..44: Combat.FrozenEnemySlot := (Game.Runtime.BattleField[X, Y] - 32) div 3;
        end;

        11: case Game.Runtime.BattleField[X, Y] of 32..44: DamageUnit(50) end;
        12: case Game.Runtime.BattleField[X, Y] of 112, 115, 118, 121, 124: ResurrectUnit end;
        13: case Game.Runtime.BattleField[X, Y] of
          32..44: Combat.Poison[(Game.Runtime.BattleField[X, Y] - 32) div 3] := 1;
        end;
      end;
    end;
  until (Game.Runtime.LastScan = 28) or (Game.Runtime.LastScan = 1);
  if ConsumeScroll then Combat.EnemyPhaseFinished := false;
end;

procedure MagicMenu(var Combat: TBattleState);

const
  MagicMenuCaption = '‚Ž‹˜…‘’‚Ž';
  TeleportMenuItem = '1) ’…‹…Ž’';
  MultiplyMenuItem = '2) €‡ŒŽ†…ˆ…';
  LightningMenuItem = '3) ˜€Ž‚€Ÿ ŒŽ‹ˆŸ';
  FreezeMenuItem = '4) ŒŽŽ‡';
  ClubMenuItem = '5) „“ˆŠ€';
  ResurrectMenuItem = '6) ‚Ž‘Š…˜…ˆ…';
  InfectionMenuItem = '7) ˆ”…Š–ˆŸ';

var
  I, X, Y: byte;

begin
  Combat.TeleportSelected := false;
  if Game.Campaign.MagicPower = 0 then HeaderPrompt(18)
  else
  begin
    DrawDialog(8, 230, 488, 320);
    HeaderPrompt(15);
    DrawText(false, 24, 240, MagicMenuCaption);
    DrawText(false, 2, 256, TeleportMenuItem);
    DrawText(false, 2, 264, MultiplyMenuItem);
    DrawText(false, 2, 272, LightningMenuItem);
    DrawText(false, 2, 280, FreezeMenuItem);
    DrawText(false, 2, 288, ClubMenuItem);
    DrawText(false, 2, 296, ResurrectMenuItem);
    DrawText(false, 2, 304, InfectionMenuItem);

    for I := 7 to 13 do
    begin
      Str(Game.Campaign.Scrolls[I]: 3, Game.Runtime.TextBuffer);
      X := 21;
      Y := (I - 7) * 8;
      DrawText(false, X, Y + 256, Game.Runtime.TextBuffer);
    end;

    repeat
      Game.Runtime.LastScan := ReadScanCode
    until (Game.Runtime.LastScan = 1) or (Game.Runtime.LastScan in [2..8]);

    if Game.Runtime.LastScan <> 1 then
    begin
      RedrawLowerRows;

      case Game.Runtime.LastScan of
        2: if Game.Campaign.Scrolls[7] > 0 then SelectSpellTarget(Combat, 7, true)
          else ShowNotice(0);
        3: if Game.Campaign.Scrolls[8] > 0 then SelectSpellTarget(Combat, 8, true)
          else ShowNotice(0);
        4: if Game.Campaign.Scrolls[9] > 0 then SelectSpellTarget(Combat, 9, true)
          else ShowNotice(0);
        5: if Game.Campaign.Scrolls[10] > 0 then SelectSpellTarget(Combat, 10, true)
          else ShowNotice(0);
        6: if Game.Campaign.Scrolls[11] > 0 then SelectSpellTarget(Combat, 11, true)
          else ShowNotice(0);
        7: if Game.Campaign.Scrolls[12] > 0 then SelectSpellTarget(Combat, 12, true)
          else ShowNotice(0);
        8: if Game.Campaign.Scrolls[13] > 0 then SelectSpellTarget(Combat, 13, true)
          else ShowNotice(0);
      end;
    end;

    RedrawLowerRows;
    HeaderPrompt(0);
  end;
end;

procedure CopyBattleBorder(Save: boolean);

  procedure CopyBand(Screen, Buffer: word; Width, Height: byte; Store: boolean);
  begin
    { Write mode 1 copies all four EGA planes. Pack the rows in the
      unused bytes between the screen and the second video page. }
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
      xor ch, ch
      mov bl, Height
      mov si, Screen
      mov di, Buffer
    @Row:
      mov cl, Width
      push si
      cmp Store, 0
      je @Restore
      rep movsb
      jmp @Next
    @Restore:
      xchg si, di
      rep movsb
      xchg si, di
    @Next:
      pop si
      add si, 80
      dec bl
      jne @Row
      mov ax, 5
      out dx, ax
      pop ds
    end;
  end;

begin
  CopyBand(240 * 80 + 1, 28000, 3, 92, Save);
  CopyBand(240 * 80 + 76, 28000 + 3 * 92, 3, 92, Save);
  CopyBand(332 * 80 + 1, 28000 + 6 * 92, 78, 10, Save);
end;

end.
