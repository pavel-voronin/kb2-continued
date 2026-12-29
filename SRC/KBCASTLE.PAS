unit KBCastle;
{$G+,R-,S-,I+,A+}

interface

procedure CastleVisit;

implementation

uses KBVet, KBAdvent, KBBattle, KBSess, KBEcon, KBHud, KBTables, KBUI, KBArt, KBGfx, KBInput, KBFiles, KBTypes, KBState;

procedure CastleVisit;
label DrawCastle;
var
  I: shortint;
  Slot, UnknownLocal: byte;
  Text: string[80];
  ReserveSelected: boolean;
  ActiveRows: array[1..5] of byte;
  UnknownAfterActiveRows: byte;
  ReserveRows: array[1..5] of byte;
  UnknownAfterReserveRows: byte;
  Overflow: TArmyStack;
  OverflowVeteran: boolean;
  OriginalArmy: array[0..4] of TArmyStack;

procedure Audience;
label ChooseReward;
var
  Capacity: word;

procedure DrawAudience(ShowRewards: boolean);
begin
  DialogBegin(DialogMin);
  Text := 'Хозяин земли ' + RulerNames[Game.Campaign.Island] + ' говоpит, что';
  DialogText(false, 0, 0, Text);

  if ShowRewards then
  begin
    DialogText(false, 0, 2, 'Он благодаpит Вас за помощь его землям и пpедлагает:');
    DialogText(false, 0, 3, '1) Золото - $500000');
    DialogText(false, 0, 4, '2) Войско');
    DialogText(false, 0, 5, '3) Часть дpевней каpты');
    DialogText(false, 0, 6, '4) Звание Главного полководца его земель');
  end;
end;

begin
  DrawAudience(Game.Campaign.QuestFlags[Game.Campaign.Island] = 0);
  if Game.Campaign.QuestFlags[Game.Campaign.Island] = 0 then
  begin
    TransmuteDwellings(Game.Campaign.Island);

ChooseReward:
    Game.Runtime.LastScan := MenuSelect(1, 4, 3, 0);

    case Game.Runtime.LastScan of
      49: Game.Campaign.Gold := Game.Campaign.Gold + 500000;
      50: begin
        I := -1;

        repeat
          Inc(I)
        until (Game.Campaign.Army[I].Species < 100) or (I > 4);

        if I < 4 then
        begin
          Capacity := 65535 - Game.Campaign.Army[I].Count;
          if Capacity = 0 then
          begin
            ShowNotice(26);
            DrawAudience(true);
            goto ChooseReward;
          end;

          if Game.Campaign.Army[I].Count < Capacity then
            Capacity := Game.Campaign.Army[I].Count;
          Inc(Game.Campaign.Army[I].Count, Capacity);
        end;
      end;

      51: begin
        if Game.Campaign.WizardVisited[Game.Campaign.Island] and 2 = 0 then Inc(Game.Campaign.MapParts);
          if Game.Campaign.MagicPower <= 250 then Inc(Game.Campaign.MagicPower, 5)
          else Game.Campaign.MagicPower := 255;
          Inc(Game.Campaign.ScrollCapacity, 10);
          RefreshMapParts;
          Game.Campaign.WizardVisited[Game.Campaign.Island] := Game.Campaign.WizardVisited[Game.Campaign.Island] or 2;
      end;

      52: begin
        Inc(Game.Campaign.Leadership, 1000);
        if Game.Campaign.MagicPower <= 247 then Inc(Game.Campaign.MagicPower, 8)
        else Game.Campaign.MagicPower := 255;
        Inc(Game.Campaign.ScrollCapacity, 15);
      end;
    end;

    Inc(Game.Campaign.Income, Game.Campaign.Island * 2000);
    Game.Campaign.QuestFlags[Game.Campaign.Island] := 100;
    RefreshMagic;
    RefreshDwellings;
    RefreshGold;
  end
  else if Game.Campaign.WizardVisited[Game.Campaign.Island] and 1 > 0 then
  begin
    Str(Game.Campaign.QuestFlags[Game.Campaign.Island], Text);

    case Game.Campaign.QuestFlags[Game.Campaign.Island] of
      1: Text := 'Вы должны взять ' + Text + ' замок';
      2..4: Text := 'Вы должны взять ' + Text + ' замкa';
      5: Text := 'Вы должны взять ' + Text + ' замков';
    else
    begin
      Game.Campaign.QuestFlags[Game.Campaign.Island] := 100;
      Text := 'Их Величество очень обижено и не желает больше Вас видеть!' end;
    end;

    DialogText(false, 0, 2, Text);
    DialogText(false, 25, 2, 'из числа пpедлагаемых по контpак-');
    DialogText(false, 0, 3, 'ту в гоpодах его Земли.');
    Game.Runtime.LastScan := ReadScanCode;
  end
  else
  begin
    Game.Campaign.WizardVisited[Game.Campaign.Island] := Game.Campaign.WizardVisited[Game.Campaign.Island] or 1;
    DialogText(false, 0, 2, 'он pад пpиветствовать Вас на своей Земле и надеется, что');
    DialogText(false, 0, 3, 'это знакомтво будет плодотвоpным для обеих стоpон.');
    DialogText(false, 0, 5, 'Некотоpые хозяева замков вынашивают коваpные планы захва-');
    DialogText(false, 0, 6, 'та его Земли. Если это пpоизойдет,  хаос и мpак  надолго');
    DialogText(false, 0, 7, 'воцаpят в его стpане.Хозяин Земли надеется на Вашу помощь.');
    Game.Runtime.LastScan := ReadScanCode;
  end;

  Game.Runtime.LastScan := 27;
end;

procedure SiegeBattle;
var
  PreviousGold: longint;

begin
  PreviousGold := Game.Campaign.Gold;
  Battle(@Game.Campaign.Castles[Game.Campaign.Island, Slot].Species, @Game.Campaign.Castles[Game.Campaign.Island,
    Slot].Counts, 0);
  Game.Veterans.Castles[Game.Campaign.Island, Slot] := EnemyVeterans;

  if Game.Runtime.BattleResult = 2 then DefeatReport
  else
  begin
    Game.Campaign.Map[Game.Campaign.Island, Game.Campaign.Castles[Game.Campaign.Island, Slot].X,
    Game.Campaign.Castles[Game.Campaign.Island, Slot].Y] := 18;
    Game.Campaign.Castles[Game.Campaign.Island, Slot].Owned := true;
    Inc(Game.Campaign.Income, IslandIncomeFactors[Game.Campaign.Island] * 20);

    if Game.Campaign.WizardVisited[Game.Campaign.Island] and 1 = 0 then
    Inc(Game.Campaign.QuestFlags[Game.Campaign.Island]);
    if (Slot = 1) and (Game.Campaign.WizardVisited[Game.Campaign.Island] and 2 = 0) then
    begin
      Game.Campaign.WizardVisited[Game.Campaign.Island] := Game.Campaign.WizardVisited[Game.Campaign.Island] or 2;
      Inc(Game.Campaign.MapParts);
    end;

    VictoryReport(Slot, 2);
    if (Game.Campaign.ContractIsland < 6) and (Game.Campaign.Contracts[Game.Campaign.ContractIsland,
    Game.Campaign.ContractSlot].Island = Game.Campaign.Island)
      and (Game.Campaign.Contracts[Game.Campaign.ContractIsland, Game.Campaign.ContractSlot].Slot = Slot) then
    begin
      Game.Campaign.Contracts[Game.Campaign.ContractIsland, Game.Campaign.ContractSlot].Island := 100;

      if Game.Campaign.QuestFlags[Game.Campaign.ContractIsland] > 0 then
    Dec(Game.Campaign.QuestFlags[Game.Campaign.ContractIsland]);
      Game.Campaign.Gold := Game.Campaign.Gold + (Game.Campaign.Gold - PreviousGold) div 10;
      Game.Campaign.ContractIsland := 100;
    end;
  end;

  RestoreControls;
end;

procedure ToggleGarrison;
begin
  ReserveSelected := not ReserveSelected;
  DialogText(SelectionHighlights[not ReserveSelected], 3, 2, ArmyCaption);
  DialogText(SelectionHighlights[ReserveSelected], 42, 2, 'ОХРАНА ЗАМКА');
end;

procedure DrawGarrison;
var
  J: byte;

begin
  { A garrison visit reveals the name but does not change teleport destinations. }
  with Game.Campaign do
    VisitedGarrisons[Island] := VisitedGarrisons[Island] or (1 shl (Slot - 1));
  I := 0;
  DialogBegin(10);
  DialogText(false, 0, 0, 'Замок');
  DialogText(false, 7, 0, CastleNames[Game.Campaign.Castles[Game.Campaign.Island, Slot].Name]);
  ToggleGarrison;

  for J := 0 to 4 do
    if Game.Campaign.Army[J].Species < 100 then
    begin
      Inc(I);
      ActiveRows[I] := J;
      Str(I, Game.Runtime.TextBuffer);
      Text := Game.Runtime.TextBuffer + ') ' + TroopName(Game.Campaign.Army[J].Species, PlayerVeteran(J));
      ArmyStack(false, I, I + 3, Text, Game.Campaign.Army[J].Count);
    end;

  I := 0;
  for J := 0 to 4 do
    if Game.Campaign.Castles[Game.Campaign.Island, Slot].Species[J] < 100 then
    begin
      Inc(I);
      ReserveRows[I] := J;
      Str(I, Game.Runtime.TextBuffer);
      Text := Game.Runtime.TextBuffer + ') ' +
        TroopName(Game.Campaign.Castles[Game.Campaign.Island, Slot].Species[J], Veteran(EnemyVeterans, J));
      ArmyStack(true, I, I + 3, Text, Game.Campaign.Castles[Game.Campaign.Island, Slot].Counts[J]);
    end;

  if Overflow.Species < 100 then
  begin
    Text := '6) ' + TroopName(Overflow.Species, OverflowVeteran);
    ArmyStack(true, 6, 9, Text, Overflow.Count);
  end;
end;

procedure TransferGarrison;
label
  Finished, MergeStack, ActiveFree, CastleFree, Redraw, ReplaceCastle;

var
  J: byte;

function MergeCount(var Source, Dest: word): boolean;
var
  Amount: word;
begin
  Amount := 65535 - Dest;
  if Amount = 0 then ShowNotice(27);
  if Amount > Source then Amount := Source;
  Inc(Dest, Amount);
  Dec(Source, Amount);
  MergeCount := Source = 0;
end;

function SwapIfDifferent(ArmyIndex, GuardIndex: byte): boolean;
var
  Trained: boolean;
  Count: word;
begin
  Trained := PlayerVeteran(ArmyIndex);
  SwapIfDifferent := false;
  if Trained = Veteran(EnemyVeterans, GuardIndex) then Exit;
  Count := Game.Campaign.Army[ArmyIndex].Count;
  Game.Campaign.Army[ArmyIndex].Count := Game.Campaign.Castles[Game.Campaign.Island, Slot].Counts[GuardIndex];
  Game.Campaign.Castles[Game.Campaign.Island, Slot].Counts[GuardIndex] := Count;
  SetPlayerVeteran(ArmyIndex, not Trained);
  SetVeteran(EnemyVeterans, GuardIndex, Trained);
  SwapIfDifferent := true;
end;

begin
  Val(Chr(Game.Runtime.LastScan), I, Game.Runtime.AuthorityChange);
  if ReserveSelected then
  begin
    if I = 6 then
    begin
      if Overflow.Species = 100 then
      begin
        ShowNotice(12);
        DrawGarrison;
        goto Finished
      end;
    end
    else if Game.Campaign.Castles[Game.Campaign.Island, Slot].Species[ReserveRows[I]] = 100 then
    begin
      ShowNotice(12);
      DrawGarrison;
      goto Finished;
    end;

    if I <> 6 then
      for J := 0 to 9 do
        if Game.Campaign.Army[J].Species = Game.Campaign.Castles[Game.Campaign.Island, Slot].Species[ReserveRows[I]]
        then goto MergeStack;
    for J := 0 to 4 do if Game.Campaign.Army[J].Species = 100 then goto ActiveFree;
    ShowNotice(10);
    DrawGarrison;
    goto Finished;
MergeStack:
    if SwapIfDifferent(J, ReserveRows[I]) then goto Redraw;
    if not MergeCount(Game.Campaign.Castles[Game.Campaign.Island, Slot].Counts[ReserveRows[I]],
      Game.Campaign.Army[J].Count) then goto Redraw;
    goto ReplaceCastle;
ActiveFree:
    if I = 6 then
    begin
      RestoreArmyStack(J, Overflow, OverflowVeteran);
      goto Redraw
    end;
    SetPlayerVeteran(J, Veteran(EnemyVeterans, ReserveRows[I]));
    Game.Campaign.Army[J].Species := Game.Campaign.Castles[Game.Campaign.Island, Slot].Species[ReserveRows[I]];
    Game.Campaign.Army[J].Count := Game.Campaign.Castles[Game.Campaign.Island, Slot].Counts[ReserveRows[I]];
ReplaceCastle:
    SetVeteran(EnemyVeterans, ReserveRows[I], (Overflow.Species < 100) and OverflowVeteran);
    if Overflow.Species < 100 then
    begin
      Game.Campaign.Castles[Game.Campaign.Island, Slot].Species[ReserveRows[I]] := Overflow.Species;
      Game.Campaign.Castles[Game.Campaign.Island, Slot].Counts[ReserveRows[I]] := Overflow.Count;
      Overflow.Species := 100;
    end
    else Game.Campaign.Castles[Game.Campaign.Island, Slot].Species[ReserveRows[I]] := 100;
  end
  else
  begin
    if Game.Campaign.Army[ActiveRows[I]].Species = 100 then
    begin
      ShowNotice(12);
      DrawGarrison;
      goto Finished;
    end;

    for J := 0 to 4 do
      if Game.Campaign.Castles[Game.Campaign.Island, Slot].Species[J] = Game.Campaign.Army[ActiveRows[I]].Species then
      begin
        if SwapIfDifferent(ActiveRows[I], J) then goto Redraw;
        if MergeCount(Game.Campaign.Army[ActiveRows[I]].Count,
          Game.Campaign.Castles[Game.Campaign.Island, Slot].Counts[J]) then ClearArmySlot(ActiveRows[I]);
        goto Redraw;
      end;

    for J := 0 to 4 do if Game.Campaign.Castles[Game.Campaign.Island, Slot].Species[J] = 100 then goto CastleFree;
    if Overflow.Species < 100 then
    begin
      ShowNotice(11);
      DrawGarrison;
      goto Finished;
    end
    else
    begin
      OverflowVeteran := PlayerVeteran(ActiveRows[I]);
      Overflow := Game.Campaign.Army[ActiveRows[I]];
      ClearArmySlot(ActiveRows[I]);
    end;

    goto Redraw;
CastleFree:
    SetVeteran(EnemyVeterans, J, PlayerVeteran(ActiveRows[I]));
    Game.Campaign.Castles[Game.Campaign.Island, Slot].Species[J] := Game.Campaign.Army[ActiveRows[I]].Species;
    Game.Campaign.Castles[Game.Campaign.Island, Slot].Counts[J] := Game.Campaign.Army[ActiveRows[I]].Count;
    ClearArmySlot(ActiveRows[I]);
  end;

Redraw:
  DrawGarrison;
Finished:
end;

procedure GarrisonVisit;
var
  J: byte;

begin
  HeaderPrompt(24);
  ReserveSelected := false;
  OverflowVeteran := false;
  FillChar(Overflow, 3, 100);
  FillChar(ReserveRows, 5, 0);
  FillChar(ActiveRows, 5, 0);

  for J := 0 to 4 do OriginalArmy[J] := Game.Campaign.Army[J];
  DrawGarrison;
  repeat
    Game.Runtime.LastScan := ArmyChoice(ReserveSelected, 4);

    case Game.Runtime.LastScan of
      9: ToggleGarrison;
      49..54: TransferGarrison;
    end;
  until Game.Runtime.LastScan = 27;

  for J := 0 to 4 do
  begin
    if (Overflow.Species < 100) and
      (Game.Campaign.Army[J].Species = 100) then
    begin
      RestoreArmyStack(J, Overflow, OverflowVeteran)
    end;

    if Game.Campaign.Castles[Game.Campaign.Island, Slot].Species[J] in [25..29] then
    begin
      Game.Campaign.Castles[Game.Campaign.Island, Slot].Species[J] := 100;
      SetVeteran(EnemyVeterans, J, false);
    end;

    if (OriginalArmy[J].Species <> Game.Campaign.Army[J].Species) and (Game.Campaign.Army[J].Species < 100) then
    begin
      LoadCreatureArt(Game.Campaign.Army[J].Species);
      CopyRecord(0, J, 8640, Game.Runtime.PictureBanks[11], Game.Runtime.PictureBanks[10]);
    end;
  end;

  Game.Campaign.Flags.ArmyAvailable := ArmySlots <> 0;
  Game.Veterans.Castles[Game.Campaign.Island, Slot] := EnemyVeterans;
  Game.Runtime.LastScan := 48;
  HeaderPrompt(0);
end;

begin
  if Game.World.GenerationY <= Game.Campaign.Hero.Y then
  begin
    Slot := 0;
    I := -1;

    repeat
      Inc(Slot)
    until (Game.Campaign.Castles[Game.Campaign.Island, Slot].X = Game.World.GenerationX)
      and (Game.Campaign.Castles[Game.Campaign.Island, Slot].Y = Game.World.GenerationY);
    EnemyVeterans := Game.Veterans.Castles[Game.Campaign.Island, Slot];
    if Game.Campaign.Castles[Game.Campaign.Island, Slot].Owned then GarrisonVisit
    else
    begin
      repeat
        Inc(I)
      until ((Game.Campaign.VisitedCastles[I].Island = Game.Campaign.Island) and
    (Game.Campaign.VisitedCastles[I].Slot = Slot))
        or (I = 25);
      if I = 25 then
      begin
        I := 0;

        while Game.Campaign.VisitedCastles[I].Island > 0 do Inc(I);
        Game.Campaign.VisitedCastles[I].Island := Game.Campaign.Island;
        Game.Campaign.VisitedCastles[I].Slot := Slot;
      end;

DrawCastle:
      DialogBegin(DialogMin);
      DialogText(false, 0, 0, 'Замок');
      DialogText(false, 7, 0, CastleNames[Game.Campaign.Castles[Game.Campaign.Island, Slot].Name]);

      if (Slot = 1) and (Game.Campaign.QuestFlags[Game.Campaign.Island] < 10) then
      begin
        DialogText(true, 23, 0, 'Хозяин Земли');

        if Game.Campaign.Flags.LocalMapOwned[Game.Campaign.Island] then MenuItem(1, false,
    '*) Kаpтa земли куплена')
        else
        begin
          Game.Runtime.AuthorityChange := Game.Campaign.Island * 3000;
          Str(Game.Runtime.AuthorityChange, Text);
          Text := '1) Купить каpту земли ($' + Text + ')';
          MenuItem(1, true, Text);
        end;

        MenuItem(2, true, '2) Визит к хозяину земли');
        MenuItem(3, true, '3) Объявить войну хозяину земли');
        repeat
          Game.Runtime.LastScan := MenuSelect(1, 3, 2, MenuCancel);

          case Game.Runtime.LastScan of
            49: if not PaymentFailed(Game.Campaign.Island * 3000) then
            begin
              Game.Campaign.Flags.LocalMapOwned[Game.Campaign.Island] := true;
              MenuItem(1, false, '*) Kаpтa земли куплена        ');
            end
            else goto DrawCastle;

            50: Audience;
            51: begin
              Game.Campaign.QuestFlags[Game.Campaign.Island] := 100;
              Game.Runtime.LastScan := 27
            end;
          end;
        until Game.Runtime.LastScan = 27;
      end
      else
      begin
        I := Random(6);

        case I of
          0: DialogText(false, DialogCenter, 3, 'Деpжись подальше от этого замка, иначе ты покойник !');
          1: DialogText(false, DialogCenter, 3, 'Иди, выкопай себе могилу и тогда пpиходи.');
          2: DialogText(false, DialogCenter, 3, 'Я магистp чеpной магии, а ты пpостой смеpтный.');
          3: DialogText(false, DialogCenter, 3, 'Пpоходи мимо, не задеpживайся. Ты здесь не нужен.');
          4: DialogText(false, DialogCenter, 3, 'Заходи, pыцаpь, мне как pаз нужны pабы.');
          5: DialogText(false, DialogCenter, 3, 'Чужеземец, что ты забыл в моем замке ?');
        end;

        Ask(DialogFooter, 'Обидеться? (Y-да/N-нет)');
        if Game.Runtime.LastScan = 21 then
          if Game.Campaign.Flags.SiegeEngineOwned then
            if not Game.Campaign.Flags.ArmyAvailable then GameOver
            else SiegeBattle
          else ShowNotice(7);
      end;
    end;
  end;
end;

end.
