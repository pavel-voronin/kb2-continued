unit KBCal;
{$G+,R-,S-,I+,A+}

interface

procedure EndWeek;

implementation

uses {$IFDEF LAPLAND}
    LapState,
    {$ENDIF}KBVet, KBHud, KBState, KBTypes, KBTables, KBUI, KBGfx, KBInput, KBWorld, KBSess;

procedure EndWeek;
var
  Payroll, Largest, Cost: longint;
  Remaining: word;
  I, LargestSlot: byte;
  Text: string[45];

procedure ReinforceEnemy;
label
  FoundSlot, Finished;

var
  I, J, Species, Island: byte;
  Total: longint;
  Enemy: ^TWanderingArmy;
  Previous, Candidate: TWanderingArmy;
  NewArmy, HasTroops: boolean;

begin
  Island := Random(Game.Campaign.UnlockedIslands) + 1;
  if Island > 5 then Island := 5;
  I := Random(5) + 1;

  if I > 5 then I := 5;
  if not Game.Campaign.Castles[Island, I].Owned then
  begin
    NewArmy := false;
    for I := 0 to 20 do
      if Game.Campaign.WanderingArmies[Island, I].X = 255 then
      begin
        Previous := Game.Campaign.WanderingArmies[Island, I];
        RelocateArmy(Island, I);
        if Game.Campaign.WanderingArmies[Island, I].X = 255 then goto Finished;
        NewArmy := true;
        goto FoundSlot
      end;

    for I := 0 to 20 do
      if Game.Campaign.WanderingArmies[Island, I].Species[1] < 100 then
      begin
        Total := Game.Campaign.WanderingArmies[Island, I].Counts[1] *
          CreatureDefinitions[Game.Campaign.WanderingArmies[Island, I].Species[1]].Defense;
        if Game.Campaign.Leadership + Game.Campaign.LeadershipBonus > Total then goto FoundSlot;
      end
      else goto FoundSlot;
    goto Finished;
FoundSlot:
    Enemy := @Game.Campaign.WanderingArmies[Island, I];
    Candidate := Enemy^;
    HasTroops := false;
    for J := 0 to 4 do
    begin
      Species := Random(249) div 10;
      Candidate.Counts[J] := (Game.Campaign.Leadership +
        Game.Campaign.LeadershipBonus) div CreatureDefinitions[Species].Defense;

      if Candidate.Counts[J] = 0 then Candidate.Species[J] := 100
      else if Candidate.Counts[J] > 1 then Candidate.Species[J] := Species;

      if Candidate.Species[J] < 100 then HasTroops := true;
    end;

    if HasTroops then
    begin
      Enemy^ := Candidate;
    end
    else if NewArmy then
    begin
      Game.Campaign.Map[Island, Enemy^.X, Enemy^.Y] := 0;
      Enemy^ := Previous;
    end;
  end;

Finished:
end;

procedure LoseEmptyCastles;
var
  Island, Slot, J, Species: byte;
  Total: longint;

begin
  for Island := 1 to 5 do
    for Slot := 1 to 5 do
      if Game.Campaign.Castles[Island, Slot].Owned then
      begin
        Total := 0;

        for J := 0 to 4 do if Game.Campaign.Castles[Island, Slot].Species[J] < 100 then Inc(Total);
        if Total = 0 then
        begin
          Game.Campaign.Map[Island, Game.Campaign.Castles[Island, Slot].X,
    Game.Campaign.Castles[Island, Slot].Y] := 2;
          Game.Veterans.Castles[Island, Slot] := 0;
          Game.Campaign.Castles[Island, Slot].Owned := false;
          Dec(Game.Campaign.Income, IslandFactors[Island] * 20);
          Total := Game.Campaign.Leadership * 2;

          for J := 0 to 4 do
          begin
            Species := Random(24);
            Game.Campaign.Castles[Island, Slot].Counts[J] := Total div CreatureDefinitions[Species].Defense;

            if Game.Campaign.Castles[Island, Slot].Counts[J] > 0 then Game.Campaign.Castles[Island,
    Slot].Species[J] := Species;
          end;
        end;
      end;
end;

procedure RelocateRitualStone;
label
  FoundStone;

var
  Island, Ordinal, X, Y: byte;

begin
  Island := Random(49) div 10 + 1;
  Ordinal := Random(49) div 10 + 1;
  {$IFDEF LAPLAND}Ordinal := StoneOrdinal(Island, Ordinal);{$ENDIF}

  for X := 3 to 65 do
    for Y := 3 to 65 do
      if Game.Campaign.Map[Island, X, Y] = 22 then
      {$IFDEF LAPLAND}if not SnowStone(Island, X, Y) then{$ENDIF}
      begin
        Dec(Ordinal);

        if Ordinal = 0 then goto FoundStone;
      end;

FoundStone:
  Game.Campaign.RitualStoneIsland := Island;
  Game.Campaign.RitualStonePosition.X := X;
  Game.Campaign.RitualStonePosition.Y := Y;
end;

begin
  Game.Campaign.Days := 200;
  Dec(Game.Campaign.Weeks);

  if Game.Campaign.Weeks = 0 then GameOver;
  Str(Game.Campaign.Weeks: 3, Game.Runtime.QuantityText);
  DrawText(false, 71, 8, Game.Runtime.QuantityText);
  Game.Campaign.Gold := Game.Campaign.Gold + Game.Campaign.Income;
  Game.Campaign.RitualPower := Game.Campaign.MagicPower;
  Game.World.TimeStopAccumulated := 0;

  for I := 0 to 9 do
    if Game.Campaign.Army[I].Species in [25..29] then
      if CreatureDefinitions[Game.Campaign.Army[I].Species].Cost.Price and 255 = 1 then
      begin
        ClearArmySlot(I);
      end
      else
      begin
        Remaining := CreatureDefinitions[Game.Campaign.Army[I].Species].Cost.Price and 255;
        Dec(Remaining);
        CreatureDefinitions[Game.Campaign.Army[I].Species].Cost.Price :=
          (CreatureDefinitions[Game.Campaign.Army[I].Species].Cost.Price and $FF00) or Remaining;
      end;

  repeat
    Payroll := 0;
    Largest := 0;
    LargestSlot := 0;

    for I := 0 to 9 do
      if Game.Campaign.Army[I].Species < 25 then
      begin
        Cost := CreatureDefinitions[Game.Campaign.Army[I].Species].Cost.Price;
        Cost := Cost * Game.Campaign.Army[I].Count div 20;

        if Cost > Largest then
        begin
          Largest := Cost;
          LargestSlot := I
        end;

        Payroll := Cost + Payroll;
      end;

    if Payroll > Game.Campaign.Gold then
    begin
      Cost := CreatureDefinitions[Game.Campaign.Army[LargestSlot].Species].Cost.Price;
      Game.Campaign.Gold := Game.Campaign.Gold + Cost * Game.Campaign.Army[LargestSlot].Count div 100;
      Payroll := Payroll - Largest;
      ClearArmySlot(LargestSlot);
    end;
  until Game.Campaign.Gold >= Payroll;
  DialogBegin(DialogMin);
  HeaderPrompt(6);
  DialogTitle('ФИНАНСОВЫЙ ОТЧЕТ ПРОШЕДШЕЙ НЕДЕЛИ');
  DialogText(false, 0, 3, 'Имеется всего ($) :');
  Str(Game.Campaign.Gold, Text);
  DialogText(false, 20, 3, Text);
  DialogText(false, 0, 4, 'Недельная пpибавка:');
  Str(Game.Campaign.Income, Text);
  DialogText(false, 20, 4, Text);
  DialogText(false, 0, 5, 'Расходы на аpмию  :');
  Str(Payroll, Text);
  DialogText(false, 20, 5, Text);
  Game.Campaign.Gold := Game.Campaign.Gold - Payroll;
  LoseEmptyCastles;
  Game.Runtime.LastScan := ReadScanCode;
  RefreshGold;
  Game.Campaign.WeeklySpecies := Random(24);
  Text := CreatureDefinitions[Game.Campaign.WeeklySpecies].Name + ' активизиpуются.';
  DialogBegin(DialogMin);
  HeaderPrompt(6);
  DialogText(false, 0, 0, Text);
  DialogText(false, 0, 2, 'Наступает благопpиятный пеpиод по pасположению звезд для');
  DialogText(false, 0, 3, 'этиx воинов.');
  DialogText(false, 0, 4, 'Все их жилища пеpенаселяются.');

  for I := 1 to 5 do
    for LargestSlot := 0 to 7 do
      if Game.Campaign.Dwellings[I, LargestSlot].Species = Game.Campaign.WeeklySpecies then
        Game.Campaign.Dwellings[I, LargestSlot].Count := WeeklyDwellingCapacities[Game.Campaign.WeeklySpecies];
  Game.Runtime.WorkerRestockPhase := not Game.Runtime.WorkerRestockPhase;

  if Game.Runtime.WorkerRestockPhase then
  begin
    I := Random(4);
    Inc(I);
    LargestSlot := Random(4);
    Inc(LargestSlot);
    Text := 'Гоpод ' + TownNames[Game.Campaign.Towns[LargestSlot, I].Name] + ' заполнился pаботниками.';
    DialogText(false, 0, 6, Text);
    Game.Campaign.Towns[LargestSlot, I].Workers[1] := WorkerCapacities[LargestSlot, I, 0];
    Game.Campaign.Towns[LargestSlot, I].Workers[2] := WorkerCapacities[LargestSlot, I, 1];
    Game.Campaign.Towns[LargestSlot, I].Workers[3] := WorkerCapacities[LargestSlot, I, 2];
    Game.Campaign.Towns[LargestSlot, I].Workers[4] := WorkerCapacities[LargestSlot, I, 3];
  end;

  ReinforceEnemy;
  RelocateRitualStone;
  Game.Campaign.LeadershipBonus := 0;
  Game.Runtime.LastScan := ReadScanCode;
  HeaderPrompt(0);
end;

end.
