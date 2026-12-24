unit KBEvents;
{$G+,R-,S-,I+,A+}

interface

procedure BlackMage;

procedure TalkingStoneVisit;

implementation

uses KBVet, KBView, KBHud, KBReport, KBFiles, KBUI, KBInput, KBGfx, KBTables, KBWorld, KBAdvent, KBTypes, KBState;

type
  TWorkshopState = packed record
    AttackTotal, DefenseTotal: longint;
    Creature: TCreatureDefinition;
    Spells: array[0..7] of byte;
    MutantUsed: array[25..29] of boolean;
    UnknownAfterMutantFlags: byte;
    Number: string[6];
    LastEffect: shortint;
    DonorCursor: byte;
    ArmySlot, NewSpecies, DonorSpecies, Effect, Discount, ArmyCount, Row, Spell, Cursor: byte;
  end;

procedure BlackMage;

const
  MageCaption = 'ЧЕРНЫЙ КОЛДУН';
  PowerLostMessage = 'Уменьшил Вашу волшебную силу.';
  IslandTravelMessage = 'Пеpенес Вас на дpугой континент.';
  TeleportMessage = 'Пеpенес Вас в дpугое место.';
  WorkersLostMessage = 'Забpал Ваших pаботников.';
  GoldLostMessage = 'Забpал Ваше золото.';
  LeadershipLostMessage = 'Уменьшил Ваш автоpитет.';
  ShipSunkMessage = 'Потопил Ваш коpабль.';
  ChartLostMessage = 'Забpал каpту Земли.';
  DiscoveryLostMessage = 'Заставил Вас все забыть.';
  TimeLostMessage = 'Уменьшил отведенное Вам вpемя.';
  ScrollsLostMessage = 'Забpал Ваши волшебства.';
  ArmyLostMessage = 'Забpал Вашу аpмию.';

var
  Event: byte;
  Temporary: word;

begin
  DialogBegin(DialogMin);
  HeaderPrompt(5);
  DialogTitle(MageCaption);
  Event := Random(119) div 10;

  case Event of
    0: DialogMessage(PowerLostMessage);
    1: DialogMessage(IslandTravelMessage);
    2: DialogMessage(TeleportMessage);
    3: DialogMessage(WorkersLostMessage);
    4: DialogMessage(GoldLostMessage);
    5: DialogMessage(LeadershipLostMessage);
    6: DialogMessage(ShipSunkMessage);
    7: DialogMessage(ChartLostMessage);
    8: DialogMessage(DiscoveryLostMessage);
    9: DialogMessage(TimeLostMessage);
    10: DialogMessage(ScrollsLostMessage);
    11: DialogMessage(ArmyLostMessage);
  end;

  case Event of
    0: if Game.Campaign.MagicPower > 0 then Dec(Game.Campaign.MagicPower);
    1: begin
      EnterIsland(0);
      RandomHeroLanding
    end;

    2: RandomHeroLanding;
    3: begin
      Game.Campaign.Carpenters := 0;
      Game.Campaign.Woodcutters := 0;
      Game.Campaign.Diggers := 0;
      Game.Campaign.Stonecutters := 0
    end;

    4: begin
      Game.Campaign.Gold := 0;
      RefreshGold
    end;

    5: if Game.Campaign.Leadership > 65535 then Game.Campaign.Leadership := Random(65535)
      else
      begin
        Temporary := Game.Campaign.Leadership;
        Game.Campaign.Leadership := Random(Temporary)
      end;

    6: if Game.Campaign.Flags.ShipOwned then AbandonShip;
    7: Game.Campaign.Flags.LocalMapOwned[Game.Campaign.Island] := false;
    8: ForgetDiscovery;
    9: begin
      Event := Random(11);
      Game.Campaign.ExtraDays := 0;

      if Event < Game.Campaign.Weeks then Dec(Game.Campaign.Weeks, Event)
      else Game.Campaign.Weeks := 1;
    end;

    10: for Event := 0 to 13 do Game.Campaign.Scrolls[Event] := 0;
    11: begin
      Game.Veterans.Player := 0;
      for Event := 0 to 9 do Game.Campaign.Army[Event].Species := 100;
      Game.Campaign.Flags.ArmyAvailable := false;
    end;
  end;

  repeat
    Game.Runtime.LastScan := ReadScanCode
  until Game.Runtime.LastScan = 1;
  HeaderPrompt(0);
  byte(Game.World.MageAge) := Game.Campaign.Difficulty + 1;
  MoveRoamer(Game.Campaign.Island, 28, Game.World.MagePosition);
end;

procedure TalkingStoneVisit;
var
  Event: byte;
  Text: string[50];

procedure TownHint;

const
  TownHintPrefix = 'Нужно найти гоpод ';
  EmptyTownsMessage = 'Здешние гоpода пусты.';

begin
  if Game.Campaign.Island > 1 then
  begin
    Text := TownHintPrefix + TownNames[Game.Campaign.Towns[Game.Campaign.Island, 1].Name];
    DialogMessage(Text);
  end
  else DialogMessage(EmptyTownsMessage);
end;

procedure HiddenSpellHint;

const
  SpellUnavailableMessage = 'Ты не можешь еще владеть заклинаниями.';
  SpellLocationCaption = 'Заклинание спpятано:';
  CuckooMessage = 'Ку-ку.';

begin
  if Game.Campaign.Difficulty = 3 then
  begin
    if Game.Campaign.MagicPower < 10 then DialogMessage(SpellUnavailableMessage)
    else if Game.Campaign.HiddenSpellIsland < 100 then
    begin
      DialogText(false, DialogCenter, 2, SpellLocationCaption);
      DrawIslandName(Game.Campaign.HiddenSpellIsland, DialogCenter, 4, false);
      Inc(Game.Runtime.InstructionCounter, 2);
      Str(Game.Campaign.HiddenSpellPosition.X, Text);
      Str(Game.Campaign.HiddenSpellPosition.Y, Game.Runtime.TextBuffer);
      DialogText(false, DialogCenter, 6, 'X: ' + Text + '    Y: ' + Game.Runtime.TextBuffer);
    end
    else DialogMessage(CuckooMessage);
  end
  else DialogMessage(CuckooMessage);
end;

procedure StoneReport;

const
  StoneCaption = 'ГОВОРЯЩИЙ КАМЕНЬ';
  RitualSpiritMessage = 'Дух РИТУАЛЬНОГО КАМНЯ вызван.';
  GardenMessage = 'Здесь будет гоpод-сад!';
  RestMessage = 'Пpисядь, Рыцаpь, отдохни.';
  UnreadableMessage = 'Надпись неpазбоpчива.';
  ReleaseAnimalsMessage = 'Отпусти животных из своего войска.';
  DoomedPlaceMessage = 'Это гиблое место.';
  PredecessorMessage = 'Здесь покоится Твой пpедшественник.';
  AllegroMessage = 'Вы можете жить на пpоценты: АЛЛЕГРО быстpее инфляции.';
  FindRitualStoneMessage = 'Найди pитуальный камень.';
  StatueMessage = 'I am a fine statue!';
  ComeTomorrowMessage = 'Зайдите завтpа.';

begin
  DialogBegin(DialogMin);
  DialogTitle(StoneCaption);
  if (Game.Campaign.Island = 5) and (Game.Runtime.SpiritStonePosition.X = Game.World.GenerationX) and
    (Game.Runtime.SpiritStonePosition.Y = Game.World.GenerationY) and Game.Campaign.Flags.SpellAvailable[7] and
    (Game.Campaign.Cargo[7] > 99) then
  begin
    DialogMessage(RitualSpiritMessage);
    Game.Campaign.RitualStoneIsland := 5;
    Game.Campaign.RitualStonePosition.X := Game.World.GenerationX;
    Game.Campaign.RitualStonePosition.Y := Game.World.GenerationY;
    Game.Campaign.Cargo[7] := 0;
    Game.Runtime.LastScan := ReadScanCode;
  end
  else
  begin
    if Game.Runtime.WorldMapRedraw = 0 then Event := Random(159) div 10
    else Event := Game.Runtime.InstructionCounter;
    Game.Runtime.InstructionCounter := Event;
    Game.Runtime.WorldMapRedraw := 30;

    case Event of
      0: TownHint;
      1: DialogMessage(GardenMessage);
      2: TownHint;
      3: DialogMessage(RestMessage);
      4: TownHint;
      5: DialogMessage(UnreadableMessage);
      6: HiddenSpellHint;
      7: HiddenSpellHint;
      8: DialogMessage(ReleaseAnimalsMessage);
      9: DialogMessage(DoomedPlaceMessage);
      10: HiddenSpellHint;
      11: DialogMessage(PredecessorMessage);
      12: DialogMessage(AllegroMessage);
      13: DialogMessage(FindRitualStoneMessage);
      14: DialogMessage(StatueMessage);
      15: DialogMessage(ComeTomorrowMessage);
    end;

    HeaderPrompt(6);
    Game.Runtime.LastScan := ReadScanCode;
  end;
end;

procedure Workshop;
var
  WorkshopState: TWorkshopState;
  WasBuffered: boolean;
  Page: word;

procedure EffectRow(Effect: byte; Selected: boolean);
var
  Cost: byte;

begin
  DrawText(Selected, 9, WorkshopState.Row, Game.Runtime.SpellTitles[Effect]);
  Cost := RitualCosts[Effect] - WorkshopState.Discount;
  Str(Cost, WorkshopState.Number);
  DrawText(Selected, 51, WorkshopState.Row, WorkshopState.Number);
end;

procedure DonorEdge(Slot, Color: byte);
var
  Y, Top: word;
begin
  case Slot of
    0: Top := 19;
    4: Top := 332;
  else Exit;
  end;
  for Y := Top to Top + 12 + Ord(Slot = 4) do DrawLine(536, Y, 634, Y, Color);
end;

function PrepareWorkshop: boolean;
label
  FreeSlot, Finished;

var
  I: byte;

begin
  WorkshopState.Discount := 0;
  WorkshopState.Row := 54;
  WorkshopState.LastEffect := -1;
  WorkshopState.ArmyCount := 0;
  Str(Game.Campaign.RitualPower, WorkshopState.Number);
  DrawText(false, 69, 8, WorkshopState.Number);

  for I := 2 to 5 do
    if Game.Campaign.Relics[I].Owned then
    begin
      Inc(WorkshopState.Discount);
      DrawPictureTile(WorkshopRelicPositions[I], Game.Campaign.Relics[I].Artwork);
    end;

  for I := 0 to 4 do
    if Game.Campaign.Army[I].Species < 100 then
    begin
      Inc(WorkshopState.ArmyCount);
      DrawPictureTile(WorkshopArmyPositions[I], I * 3 + 112);
      ClearPicturePlanes(WorkshopArmyPositions[I], 8);
      DonorEdge(I, 2);
    end;

  for I := 0 to 6 do
    if Game.Campaign.Flags.SpellAvailable[I] then
    begin
      Inc(WorkshopState.LastEffect);
      WorkshopState.Spells[WorkshopState.LastEffect] := I;
      EffectRow(I, false);
      Inc(WorkshopState.Row, 10);
    end;

  for I := 0 to 9 do
    if Game.Campaign.Army[I].Species in [25..29] then WorkshopState.MutantUsed[Game.Campaign.Army[I].Species] := true;
  for I := 25 to 29 do if not WorkshopState.MutantUsed[I] then goto FreeSlot;
  HeaderPrompt(10);
  PrepareWorkshop := false;
  Game.Runtime.LastScan := ReadScanCode;
  goto Finished;
FreeSlot:
  WorkshopState.NewSpecies := I;
  PrepareWorkshop := true;
  WorkshopState.Creature.Name := CreatureDefinitions[WorkshopState.NewSpecies].Name;
  DrawText(false, 7, 242, CreatureDefinitions[WorkshopState.NewSpecies].Name);
Finished:
end;

procedure SelectEffect;

const
  Caption = 'Выбеpите заклинание и нажмите Enter  Esc-выход';

begin
  WorkshopState.Cursor := 0;
  WorkshopState.Row := 54;
  DrawText(false, 2, 8, Caption);

  repeat
    EffectRow(WorkshopState.Spells[WorkshopState.Cursor], true);
    Game.Runtime.LastScan := ReadScanCode;
    EffectRow(WorkshopState.Spells[WorkshopState.Cursor], false);

    MenuMove(WorkshopState.Cursor, 0, WorkshopState.LastEffect, 8);
    WorkshopState.Row := 54 + WorkshopState.Cursor * 10;
  until (Game.Runtime.LastScan = 28) or (Game.Runtime.LastScan = 1);
  EffectRow(WorkshopState.Spells[WorkshopState.Cursor], true);
  WorkshopState.Spell := WorkshopState.Cursor;
  WorkshopState.Effect := WorkshopState.Spells[WorkshopState.Cursor];
end;

procedure DonorReport(Slot: byte);

const
  Blank = '         ';
  YesCaption = ' Да';
  NoCaption = 'Нет';

var
  Flags: byte;

begin
  DrawPictureTile(WorkshopArmyPositions[Slot], Slot * 3 + 112);
  DonorEdge(Slot, 10);
  DrawText(false, 45, 242, Blank);
  DrawMarkedText(45, 242, TroopName(Game.Campaign.Army[Slot].Species, PlayerVeteran(Slot)));
  Str(Game.Campaign.Army[Slot].Count: 6, WorkshopState.Number);
  DrawText(false, 56, 258, WorkshopState.Number);
  Str(CreatureDefinitions[Game.Campaign.Army[Slot].Species].Movement: 6, WorkshopState.Number);
  DrawText(false, 56, 268, WorkshopState.Number);
  Flags := CreatureDefinitions[Game.Campaign.Army[Slot].Species].Flags;
  Str((Flags and 96) shr 5: 6, WorkshopState.Number);
  DrawText(false, 56, 278, WorkshopState.Number);
  WorkshopState.AttackTotal := CreatureDefinitions[Game.Campaign.Army[Slot].Species].Attack;
  WorkshopState.AttackTotal := Game.Campaign.Army[Slot].Count * WorkshopState.AttackTotal;

  if WorkshopState.AttackTotal >= 1000000 then WorkshopState.AttackTotal := 999999;
  Str(WorkshopState.AttackTotal: 6, WorkshopState.Number);
  DrawText(false, 56, 288, WorkshopState.Number);
  WorkshopState.DefenseTotal := CreatureDefinitions[Game.Campaign.Army[Slot].Species].Defense;
  WorkshopState.DefenseTotal := Game.Campaign.Army[Slot].Count * WorkshopState.DefenseTotal;

  if WorkshopState.DefenseTotal >= 1000000 then WorkshopState.DefenseTotal := 999999;
  Str(WorkshopState.DefenseTotal: 6, WorkshopState.Number);
  DrawText(false, 56, 298, WorkshopState.Number);

  if Flags >= 128 then DrawText(false, 59, 308, YesCaption)
  else DrawText(false, 59, 308, NoCaption);
  Flags := Flags and 31;
  Str(Flags: 6, WorkshopState.Number);
  DrawText(false, 56, 318, WorkshopState.Number);
end;

procedure SelectDonor;

const
  Caption = 'Выбеpите воина и нажмите Enter       Esc-выход';

begin
  if (WorkshopState.ArmyCount = 0) or (Game.Campaign.RitualPower = 0) then Game.Runtime.LastScan := 2
  else
  begin
    WorkshopState.DonorCursor := 0;
    Game.Runtime.LastScan := 80;
    DrawText(false, 2, 8, Caption);

    repeat
      if Game.Runtime.LastScan = 80 then
      begin
        repeat
          while (WorkshopState.DonorCursor < 5)
            and (Game.Campaign.Army[WorkshopState.DonorCursor].Species = 100) do Inc(WorkshopState.DonorCursor);

          if WorkshopState.DonorCursor = 5 then WorkshopState.DonorCursor := 0;
        until Game.Campaign.Army[WorkshopState.DonorCursor].Species < 100;
      end
      else
      begin
        repeat
          while (WorkshopState.DonorCursor < 255)
            and (Game.Campaign.Army[WorkshopState.DonorCursor].Species = 100) do Dec(WorkshopState.DonorCursor);

          if WorkshopState.DonorCursor = 255 then WorkshopState.DonorCursor := 4;
        until Game.Campaign.Army[WorkshopState.DonorCursor].Species < 100;
      end;

      DonorReport(WorkshopState.DonorCursor);
      Game.Runtime.LastScan := ReadScanCode;
      ClearPicturePlanes(WorkshopArmyPositions[WorkshopState.DonorCursor], 8);
      DonorEdge(WorkshopState.DonorCursor, 2);

      MenuMove(WorkshopState.DonorCursor, 0, 4, 5);
    until (Game.Runtime.LastScan = 28) or (Game.Runtime.LastScan = 1);

    if Game.Runtime.LastScan = 1 then Game.Runtime.LastScan := 2;
  end;
end;

procedure TransferSpecies;
begin
  DrawPictureTile(12187, WorkshopState.DonorCursor * 3 + 112);
  WorkshopState.DonorSpecies := Game.Campaign.Army[WorkshopState.DonorCursor].Species;
  WorkshopState.ArmySlot := WorkshopState.DonorCursor;
  Str(Game.Campaign.Army[WorkshopState.DonorCursor].Count: 6, WorkshopState.Number);
  DrawText(false, 19, 258, WorkshopState.Number);
end;

procedure TransferMovement;
begin
  WorkshopState.Creature.Movement :=
    CreatureDefinitions[Game.Campaign.Army[WorkshopState.DonorCursor].Species].Movement;
  Str(WorkshopState.Creature.Movement: 6, WorkshopState.Number);
  DrawText(false, 19, 268, WorkshopState.Number);
end;

procedure TransferAttack;
begin
  WorkshopState.Creature.Attack :=
    CreatureDefinitions[Game.Campaign.Army[WorkshopState.DonorCursor].Species].Attack;
  Str(WorkshopState.AttackTotal: 6, WorkshopState.Number);
  DrawText(false, 19, 288, WorkshopState.Number);
end;

procedure TransferDefense;
begin
  WorkshopState.Creature.Defense :=
    CreatureDefinitions[Game.Campaign.Army[WorkshopState.DonorCursor].Species].Defense;
  Str(WorkshopState.DefenseTotal: 6, WorkshopState.Number);
  DrawText(false, 19, 298, WorkshopState.Number);
end;

procedure TransferRetaliations;
begin
  WorkshopState.Creature.Flags := WorkshopState.Creature.Flags and 159;
  WorkshopState.Creature.Flags := (CreatureDefinitions[Game.Campaign.Army[WorkshopState.DonorCursor].Species].Flags
    and 96)
    or WorkshopState.Creature.Flags;
  Str((WorkshopState.Creature.Flags and 96) shr 5: 6, WorkshopState.Number);
  DrawText(false, 19, 278, WorkshopState.Number);
end;

procedure TransferFlight;
begin
  WorkshopState.Creature.Flags := WorkshopState.Creature.Flags and 127;
  WorkshopState.Creature.Flags := (CreatureDefinitions[Game.Campaign.Army[WorkshopState.DonorCursor].Species].Flags
    and 128)
    or WorkshopState.Creature.Flags;

  if WorkshopState.Creature.Flags >= 128 then DrawText(false, 22, 308, ' Да')
  else DrawText(false, 22, 308, 'Нет');
end;

procedure TransferShots;
begin
  WorkshopState.Creature.Flags := WorkshopState.Creature.Flags and 224;
  WorkshopState.Creature.Flags := (CreatureDefinitions[Game.Campaign.Army[WorkshopState.DonorCursor].Species].Flags
    and 31)
    or WorkshopState.Creature.Flags;
  Str(WorkshopState.Creature.Flags and 31: 6, WorkshopState.Number);
  DrawText(false, 19, 318, WorkshopState.Number);
end;

procedure ApplyEffect;
label
  ConsumeDonor;

begin
  if Game.Campaign.RitualPower + WorkshopState.Discount <= RitualCosts[WorkshopState.Effect] then Exit;

  ClearPicturePlanes(WorkshopArmyPositions[WorkshopState.DonorCursor], 2);
  DonorEdge(WorkshopState.DonorCursor, 0);
  Game.Campaign.RitualPower := Game.Campaign.RitualPower + WorkshopState.Discount -
    RitualCosts[WorkshopState.Effect];
  Dec(WorkshopState.ArmyCount);

  if (WorkshopState.DonorSpecies = 100) and (WorkshopState.Effect > 0) then
  begin
    HeaderPrompt(27);
    goto ConsumeDonor
  end;

  case WorkshopState.Effect of
    0: begin
      TransferSpecies;
      TransferMovement;
      TransferAttack;
      TransferDefense;
         TransferRetaliations;
         TransferFlight;
         TransferShots end;
    1: TransferMovement;
    2: TransferAttack;
    3: TransferDefense;
    4: TransferRetaliations;
    5: TransferFlight;
    6: TransferShots;
  end;

ConsumeDonor:
  ClearArmySlot(WorkshopState.DonorCursor);
  Str(Game.Campaign.RitualPower: 3, WorkshopState.Number);
  DrawText(false, 69, 8, WorkshopState.Number);
end;

begin
  if (Game.Campaign.Difficulty = 3) and (Game.Campaign.MagicPower > 9) then
  begin
    FillChar(WorkshopState.MutantUsed, 5, 0);
    WorkshopState.DonorSpecies := 100;
    Page := Game.Runtime.PicturePage;
    WasBuffered := FieldBuffered and (PanelCovered = 0);
    Game.Runtime.PicturePage := BackPage;
    Game.Runtime.PictureFileName := 'CHARM.PIC';
    LoadScreenPicture;
    SetVideoPage(1);

    if CountRitualSpells = Ord(Game.Campaign.Flags.SpellAvailable[7]) then
    begin
      if Game.Campaign.Flags.SpellAvailable[7] then HeaderPrompt(30)
      else HeaderPrompt(11);
      Game.Runtime.LastScan := ReadScanCode
    end
    else if not PrepareWorkshop then
    begin
      HeaderPrompt(10);
      Game.Runtime.LastScan := ReadScanCode
    end
    else if WorkshopState.ArmyCount = 0 then
    begin
      HeaderPrompt(26);
      Game.Runtime.LastScan := ReadScanCode
    end
    else
    begin
      repeat
        SelectEffect;

        if Game.Runtime.LastScan = 28 then SelectDonor;
        if Game.Runtime.LastScan = 28 then ApplyEffect;
        EffectRow(WorkshopState.Spells[WorkshopState.Spell], false);
      until Game.Runtime.LastScan = 1;

      if WorkshopState.DonorSpecies < 100 then
      begin
        StoreMutantFrames(WorkshopState.NewSpecies - 25, WorkshopState.ArmySlot * 3);
        CreatureDefinitions[WorkshopState.NewSpecies] := WorkshopState.Creature;
        CreatureDefinitions[WorkshopState.NewSpecies].Cost.Price := 0;
        SetPlayerVeteran(WorkshopState.ArmySlot, false);
        Game.Campaign.Army[WorkshopState.ArmySlot].Species := WorkshopState.NewSpecies;
        CreatureDefinitions[WorkshopState.NewSpecies].Cost.Price := WorkshopState.DonorSpecies;
        CreatureDefinitions[WorkshopState.NewSpecies].Cost.Price := CreatureDefinitions[WorkshopState.NewSpecies].
          Cost.Price shl 8;
        CreatureDefinitions[WorkshopState.NewSpecies].Cost.Price := CreatureDefinitions[WorkshopState.NewSpecies].
          Cost.Price or Game.Campaign.RitualPower;
      end;
    end;

    SetVideoPage(0);
    RestoreFieldBuffer(WasBuffered);
    LoadResourceFile(Game.Runtime.PictureBanks[4], Game.Runtime.IslandPictureFileName);
    Game.Runtime.TownPictureLoaded := false;
    Game.Runtime.PicturePage := Page;
  end
  else
  begin
    DialogBegin(DialogMin);
    DialogTitle('РИТУАЛЬНЫЙ КАМЕНЬ');
    DialogMessage('Став более искусным Магом, Ты обpетешь новое качество.');
    Game.Runtime.LastScan := ReadScanCode;
  end;
end;

begin
  if (Game.Campaign.Island = Game.Campaign.RitualStoneIsland) and (Game.World.GenerationX =
    Game.Campaign.RitualStonePosition.X)
    and (Game.World.GenerationY = Game.Campaign.RitualStonePosition.Y) then
    if (Game.Campaign.Hero.X = Game.World.GenerationX) and (Game.Campaign.Hero.Y = Game.World.GenerationY + 1) then
    Workshop
    else StoneReport
  else StoneReport;
  HeaderPrompt(0);
end;

begin
end.
