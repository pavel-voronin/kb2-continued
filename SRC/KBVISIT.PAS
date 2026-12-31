unit KBVisit;
{$G+,R-,S-,I+,A+}

interface

procedure TreasureVisit;
procedure UndergroundVisit;
procedure ArrivalEncounter;
procedure WanderingArmyVisit(ForcedBattle: boolean);
procedure BoardShip;
procedure SandLanding;
procedure RitualGuardianVisit;
procedure RegrowMountain;

implementation

uses {$IFDEF LAPLAND}
    LapState, LapWorld,
    {$ENDIF}KBWorld, KBMotion, KBTown, KBAdvent, KBView, KBBattle, KBSess, KBHud, KBReport, KBTables, KBUI, KBGfx,
    KBInput, KBSound, KBTypes, KBState, KBWizard, KBEvents;

procedure TreasureVisit;
begin
  EncounterLanding;
  Game.Campaign.Map[Game.Campaign.Island, Game.World.GenerationX, Game.World.GenerationY] := 0;
  DrawAdventureField;
  Game.World.GenerationCount := Random(IslandFactors[Game.Campaign.Island]);
  {$IFDEF LAPLAND}
  if InLapland then
    case Game.World.GenerationCount of
      0..7: LapDialog(0, 0);
      8..14: LapDialog(3, 5);
      else LapDialog(0, 3)
    end
  else
  {$ENDIF}
  DialogBegin(DialogMin);

  if Game.World.GenerationCount < 8 then
  begin
    if Game.World.GenerationCount < 3 then
    begin
      DialogMessage('Mаксимальное количество волшебств увеличивается на 1');
      Inc(Game.Campaign.ScrollCapacity);
      Game.Runtime.LastScan := ReadCharCode;
    end
    else
    begin
      Game.Runtime.ActionScratch := Random(139) div 10;
      DialogMessage('Волшебство ' + ScrollNames[shortint(Game.Runtime.ActionScratch)]);
      Inc(Game.Campaign.Scrolls[shortint(Game.Runtime.ActionScratch)]);
      Game.Runtime.LastScan := ReadCharCode;
    end;
  end
  else if Game.World.GenerationCount < 15 then
  begin
    Inc(Game.Campaign.Income, IslandFactors[Game.Campaign.Island] * 10);
    DialogText(false, DialogCenter, 3, 'Вы нашли алмазы и Великодушный Коpоль увеличивает');
    Str(IslandFactors[Game.Campaign.Island] * 10, Game.Runtime.TextBuffer);
    DialogText(false, DialogCenter, 5, 'Ваше жалование на ($): ' + Game.Runtime.TextBuffer);
    PlayCue(2);
    Game.Runtime.LastScan := ReadScanCode;
  end
  else
  begin
    Game.World.GenerationCount := (Game.World.GenerationCount + TreasureGoldBases[Game.Campaign.Island]) * 10;
    Game.World.GenerationLimit := Game.World.GenerationCount div 50;
    Str(Game.World.GenerationCount, Game.Runtime.TextBuffer);
    DialogText(false, 0, 0, 'ЗОЛОТО: $');
    DialogText(false, 9, 0, Game.Runtime.TextBuffer);
    DialogText(false, 0, 2, '1) Увеличить золотой запас');
    DialogText(false, 0, 3, '2) Раздать воинам, повысив свой автоpитет на:');
    Str(Game.World.GenerationLimit, Game.Runtime.TextBuffer);
    DialogText(false, 46, 3, Game.Runtime.TextBuffer);
    Game.Runtime.CueFrequency := Game.World.GenerationCount;
    Game.Runtime.LastScan := MenuSelect(1, 2, 2, MenuTreasure);
    if Game.Runtime.LastScan = 49 then
    begin
      Game.Campaign.Gold := Game.Campaign.Gold + Game.World.GenerationCount;
      RefreshGold
    end
    else Game.Campaign.Leadership := Game.Campaign.Leadership + Game.World.GenerationLimit;
  end;
end;

procedure UndergroundVisit;
begin
  EncounterLanding;
  PlayCue(3);

  if Game.Campaign.Underground[Game.Campaign.Island, 1].X = Game.World.GenerationX then
    if Game.Campaign.Underground[Game.Campaign.Island, 1].Y = Game.World.GenerationY then
    begin
      Game.World.GenerationX := Game.Campaign.Underground[Game.Campaign.Island, 2].X + 1;
      Game.World.GenerationY := Game.Campaign.Underground[Game.Campaign.Island, 2].Y;
    end
    else
    begin
      Game.World.GenerationX := Game.Campaign.Underground[Game.Campaign.Island, 1].X + 1;
      Game.World.GenerationY := Game.Campaign.Underground[Game.Campaign.Island, 1].Y;
    end
  else
  begin
    Game.World.GenerationX := Game.Campaign.Underground[Game.Campaign.Island, 1].X + 1;
    Game.World.GenerationY := Game.Campaign.Underground[Game.Campaign.Island, 1].Y;
  end;
end;

procedure WanderingArmyVisit(ForcedBattle: boolean);
const
  ReserveMagicPower: array[0..5] of byte = (0, 2, 5, 10, 20, 35);

var
  Slot, ReserveCount: byte;
  ArmyIndex: shortint;
  Enemy: ^TWanderingArmy;
  HasTroops: boolean;

begin
  HasTroops := false;
  ReserveCount := 0;
  for Slot := 0 to 9 do
    if Game.Campaign.Army[Slot].Species < 100 then
    begin
      HasTroops := true;
      if Slot > 4 then Inc(ReserveCount);
    end;

  ArmyIndex := FindWanderingArmy(Game.Campaign.Island, Game.World.GenerationX, Game.World.GenerationY);
  if ArmyIndex < 0 then
  begin
    Game.Campaign.Map[Game.Campaign.Island, Game.World.GenerationX, Game.World.GenerationY] := 0;
    Exit;
  end;

  Enemy := @Game.Campaign.WanderingArmies[Game.Campaign.Island, ArmyIndex];
  EnemyVeterans := 0;
{$IFDEF LAPLAND}
  { Один уцелевший отряд стражи не предлагает присоединиться. }
  if InLapland and (ArmyIndex < LapHostiles) then
  begin
    if ArmyReport(TReportSpecies(Enemy^.Species), TReportCounts(Enemy^.Counts), '') then;
  end
  else
{$ENDIF}
  if ArmyReport(TReportSpecies(Enemy^.Species), TReportCounts(Enemy^.Counts), ' ') then
  begin
    RemoveWanderingArmy(Game.Campaign.Island, ArmyIndex);
    Exit;
  end;

  if Game.Campaign.MagicPower < ReserveMagicPower[ReserveCount] then
  begin
    DialogBegin(DialogMin);
    DialogMessage('Войско неизвестно!');
  end;

  if (Game.Campaign.EnemyGrace <> 0) and not HasTroops then
  begin
    ShowNotice(9);
    Exit;
  end;

  if ForcedBattle then
  begin
    DialogText(false, DialogCenter, DialogFooter, 'Попался! Готовься к бою (Нажмите любую клавишу)');
    Game.Runtime.LastScan := ReadScanCode;
  end
  else Ask(DialogFooter, 'Дpаться будешь? (Y-да/N-нет)');
  if not ForcedBattle and (Game.Runtime.LastScan <> 21) then Exit;

  if not Game.Campaign.Flags.ArmyAvailable then
  begin
    GameOver;
    Exit;
  end;

  Battle(@Enemy^.Species, @Enemy^.Counts, 10);
  if Game.Runtime.BattleResult = 2 then DefeatReport
  else VictoryReport(ArmyIndex, 5);
  RestoreControls;
end;

procedure ArrivalEncounter;
var
  Actor, Scan: byte;
begin
  Actor := ClearArrival;
  if Actor = 0 then Exit;
  DrawAdventureField;
  { Ответ в окне встречи не должен стать командой движения после заклинания. }
  Scan := Game.Runtime.LastScan;
  case Actor of
    5: WanderingArmyVisit(true);
    12: WizardVisit;
  else BlackMage;
  end;
  Game.Runtime.LastScan := Scan;
  Game.World.GenerationX := Game.Campaign.Hero.X;
  Game.World.GenerationY := Game.Campaign.Hero.Y;
end;

procedure BoardShip;
begin
  BoardShipAt(Game.World.GenerationX, Game.World.GenerationY);
end;

procedure SandLanding;
begin
  EncounterLanding;
  if Game.Campaign.ExtraDays > 0 then
  begin
    Game.Campaign.ExtraDays := 0;
    DrawTime
  end
  else if Game.Campaign.Days > 29 then Dec(Game.Campaign.Days, 29)
  else Game.Campaign.Days := 1;
end;

procedure RitualGuardianVisit;
var
  UnknownLocal: byte;
  Text: string[30];

begin
  EnemyVeterans := 0;
  if ArmyReport(TReportSpecies(Game.Campaign.GuardianSpecies), TReportCounts(Game.Campaign.GuardianCounts), ' ') then;
  Ask(DialogFooter, 'Дpаться будешь? (Y-да/N-нет)');

  if Game.Runtime.LastScan = 21 then
    if Game.Campaign.Flags.ArmyAvailable then
    begin
      Battle(@Game.Campaign.GuardianSpecies, @Game.Campaign.GuardianCounts, 8);

      if Game.Runtime.BattleResult = 2 then
      begin
        Game.Campaign.Map[Game.Campaign.Island, Game.World.GenerationX, Game.World.GenerationY] := 0;
        Game.Campaign.HiddenSpellIsland := 100;
      end
      else
      begin
        DialogBegin(DialogMin);
        Text := 'Вы нашли ' + Game.Runtime.SpellTitles[Game.Campaign.HiddenSpellEffect] + ' заклинание.';
        DialogMessage(Text);
        Game.Campaign.Map[Game.Campaign.Island, Game.World.GenerationX, Game.World.GenerationY] := 0;
        Game.Campaign.Flags.SpellAvailable[Game.Campaign.HiddenSpellEffect] := true;
        Game.Campaign.HiddenSpellIsland := 100;

        if CountRitualSpells = 1 then Game.Campaign.Flags.InstructionsShown := false;
        Game.Runtime.LastScan := ReadScanCode;
      end;

      RestoreControls;
    end
    else
    begin
      Game.Campaign.Map[Game.Campaign.Island, Game.World.GenerationX, Game.World.GenerationY] := 0;
      Game.Campaign.HiddenSpellIsland := 100;
    end;
end;

procedure RegrowMountain;
var
  Slot: shortint;

begin
  Dec(Game.Runtime.RegrowthCountdown);
  if Game.Runtime.RegrowthCountdown = 0 then
    if ((Game.Campaign.Island = 5) and
      (((Game.Runtime.RegrowthPosition.X = Game.World.GenerationX)
        and (Game.Runtime.RegrowthPosition.Y = Game.World.GenerationY)) or
       ((Game.Runtime.RegrowthPosition.X = Game.Campaign.Hero.X)
        and (Game.Runtime.RegrowthPosition.Y = Game.Campaign.Hero.Y))))
      or not (Game.Campaign.Map[5, Game.Runtime.RegrowthPosition.X, Game.Runtime.RegrowthPosition.Y]
        in [0, 4, 5, 14, 32..63]) then Inc(Game.Runtime.RegrowthCountdown)
    else
    begin
      if Game.Campaign.Map[5, Game.Runtime.RegrowthPosition.X, Game.Runtime.RegrowthPosition.Y] = 14 then AbandonShip;

      if Game.Campaign.Map[5, Game.Runtime.RegrowthPosition.X, Game.Runtime.RegrowthPosition.Y] = 5 then
      begin
        Slot := FindWanderingArmy(5, Game.Runtime.RegrowthPosition.X, Game.Runtime.RegrowthPosition.Y);
        if Slot >= 0 then
        begin
          if ArmyItems[5, Slot] <> 0 then
          begin
            Inc(Game.Runtime.RegrowthCountdown);
            Exit;
          end;
          Game.Campaign.WanderingArmies[5, Slot].X := 255;
          Exclude(KnownArmies[5], Slot);
        end;
      end;

      DisconnectShore(5, Game.Runtime.RegrowthPosition.X, Game.Runtime.RegrowthPosition.Y);
      Game.Runtime.ShoreTile := 80;
      if (Game.Campaign.Map[5, Game.Runtime.RegrowthPosition.X, Game.Runtime.RegrowthPosition.Y - 1] > 79)
        and (Game.Campaign.Map[5, Game.Runtime.RegrowthPosition.X, Game.Runtime.RegrowthPosition.Y - 1] < 96) then
      begin
        Inc(Game.Campaign.Map[5, Game.Runtime.RegrowthPosition.X, Game.Runtime.RegrowthPosition.Y - 1], 2);
        Inc(Game.Runtime.ShoreTile, 1);
      end;

      if (Game.Campaign.Map[5, Game.Runtime.RegrowthPosition.X, Game.Runtime.RegrowthPosition.Y + 1] > 79)
        and (Game.Campaign.Map[5, Game.Runtime.RegrowthPosition.X, Game.Runtime.RegrowthPosition.Y + 1] < 96) then
      begin
        Inc(Game.Campaign.Map[5, Game.Runtime.RegrowthPosition.X, Game.Runtime.RegrowthPosition.Y + 1], 1);
        Inc(Game.Runtime.ShoreTile, 2);
      end;

      if (Game.Campaign.Map[5, Game.Runtime.RegrowthPosition.X - 1, Game.Runtime.RegrowthPosition.Y] > 79)
        and (Game.Campaign.Map[5, Game.Runtime.RegrowthPosition.X - 1, Game.Runtime.RegrowthPosition.Y] < 96) then
      begin
        Inc(Game.Campaign.Map[5, Game.Runtime.RegrowthPosition.X - 1, Game.Runtime.RegrowthPosition.Y], 8);
        Inc(Game.Runtime.ShoreTile, 4);
      end;

      if (Game.Campaign.Map[5, Game.Runtime.RegrowthPosition.X + 1, Game.Runtime.RegrowthPosition.Y] > 79)
        and (Game.Campaign.Map[5, Game.Runtime.RegrowthPosition.X + 1, Game.Runtime.RegrowthPosition.Y] < 96) then
      begin
        Inc(Game.Campaign.Map[5, Game.Runtime.RegrowthPosition.X + 1, Game.Runtime.RegrowthPosition.Y], 4);
        Inc(Game.Runtime.ShoreTile, 8);
      end;

      Game.Campaign.Map[5, Game.Runtime.RegrowthPosition.X, Game.Runtime.RegrowthPosition.Y] :=
    Game.Runtime.ShoreTile;
      Game.Runtime.RegrowthPosition.X := 100;
    end;
end;
end.
