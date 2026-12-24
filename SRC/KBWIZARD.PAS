unit KBWizard;
{$G+,R-,S-,I+,A+}

interface

procedure WizardVisit;

implementation

uses KBVet, KBAdvent, KBWorld, KBEcon, KBHud, KBReport, KBTables, KBUI, KBGfx, KBInput, KBState;

procedure WizardVisit;

const
  WizardCaption = 'ВОЛШЕБНИК';
  GoldCaption = 'Деньги: $';
  WorkersMenuItem = '1) Увеличить pаботников';
  MagicPowerMenuItem = '2) Увеличить волшебную силу. ($5000)';
  IslandTravelMenuItem = '3) Пеpеместить на дpугой континент. ($5000)';
  CastleHintMenuItem = '4) Где находится замок по контpакту? ($1000)';
  SpellHintMenuItem = '4) Спpосить о заклинании.';
  TornadoMenuItem = '5) Дать СМЕРЧ. ($10000)';

var
  WorkersNeeded, DwellingsNeeded: boolean;
  Available: set of 1..6;
  I, Offer: word;

procedure HireWorkers;

const
  HireWorkersCaption = 'ВОЛШЕБНИК: Увеличение pаботников';
  GoldCaption = 'Золото: $';
  CarpentersMenuItem = '1) Плотники : $500';
  WoodcuttersMenuItem = '2) Лесоpубы : $1000';
  DiggersMenuItem = '3) Землекопы: $500';
  StonecuttersMenuItem = '4) Камнетесы: $2000';

procedure Hire(var Workers: word; Price: word);
var
  Quantity: byte;
begin
  if Workers = 65535 then Exit;
  if PaymentFailed(Price) then Exit;
  Quantity := Game.Campaign.MagicPower;
  if Quantity = 0 then Quantity := 1;
  if 65535 - Workers < Quantity then Workers := 65535
  else Inc(Workers, Quantity);
end;

begin
  DialogBegin(DialogMin);
  DialogText(false, 0, 0, HireWorkersCaption);
  DialogText(false, 40, 0, GoldCaption);
  Str(Game.Campaign.Gold, Game.Runtime.TextBuffer);
  DialogText(false, 49, 0, Game.Runtime.TextBuffer);
  MenuItem(1, true, CarpentersMenuItem);
  MenuItem(2, true, WoodcuttersMenuItem);
  MenuItem(3, true, DiggersMenuItem);
  MenuItem(4, true, StonecuttersMenuItem);

  Game.Runtime.LastScan := MenuSelect(1, 4, 2, MenuCancel);
  case Game.Runtime.LastScan of
    49: Hire(Game.Campaign.Carpenters, 500);
    50: Hire(Game.Campaign.Woodcutters, 1000);
    51: Hire(Game.Campaign.Diggers, 500);
    52: Hire(Game.Campaign.Stonecutters, 2000);
  end;
end;

procedure WizardContractBoard;

const
  ContractCaption = 'ЗАМОК ПО КОНТРАКТУ';
  IslandCaption = 'Континент:';
  XCaption = 'Кооpдината по X:';
  YCaption = 'Кооpдината по Y:';

begin
  if Game.Campaign.ContractIsland < 6 then
  begin
    if PaymentFailed(1000) then Exit;
    DialogBegin(DialogMin);
    DialogText(false, 0, 0, ContractCaption);
    DialogText(false, 0, 2, IslandCaption);
    DialogText(false, 0, 4, XCaption);
    DialogText(false, 0, 5, YCaption);
    DrawIslandName(Game.Campaign.Contracts[Game.Campaign.ContractIsland, Game.Campaign.ContractSlot].Island, 11, 2, false);
    Str(Game.Campaign.Castles[Game.Campaign.Contracts[Game.Campaign.ContractIsland,
    Game.Campaign.ContractSlot].Island,
      Game.Campaign.Contracts[Game.Campaign.ContractIsland, Game.Campaign.ContractSlot].Slot].X: 2,
    Game.Runtime.TextBuffer);
    DialogText(false, 17, 4, Game.Runtime.TextBuffer);
    Str(Game.Campaign.Castles[Game.Campaign.Contracts[Game.Campaign.ContractIsland,
    Game.Campaign.ContractSlot].Island,
      Game.Campaign.Contracts[Game.Campaign.ContractIsland, Game.Campaign.ContractSlot].Slot].Y: 2,
    Game.Runtime.TextBuffer);
    DialogText(false, 17, 5, Game.Runtime.TextBuffer);
    HeaderPrompt(5);

    repeat
      Game.Runtime.LastScan := ReadScanCode
    until Game.Runtime.LastScan = 1;
  end
  else ShowNotice(8);
end;

procedure IslandTravel;
const
  WizardCaption = 'ВОЛШЕБНИК';
  PlainsMenuItem = '1) Рaвнолесье';
  SwamplandMenuItem = '2) Заболотия';
  TaigaMenuItem = '3) Тайгания';
  AlpineMenuItem = '4) Альпия';
  DesertMenuItem = '5) Сахаpия';

var
  Island: byte;

begin
  DialogBegin(DialogMin);
  DialogTitle(WizardCaption);
  MenuItem(1, true, PlainsMenuItem);
  MenuItem(2, true, SwamplandMenuItem);

  if Game.Campaign.UnlockedIslands > 1 then MenuItem(3, true, TaigaMenuItem);
  if Game.Campaign.UnlockedIslands > 2 then MenuItem(4, true, AlpineMenuItem);
  if Game.Campaign.UnlockedIslands > 3 then MenuItem(5, true, DesertMenuItem);
  Game.Runtime.LastScan := MenuSelect(1, 0, 2, MenuCancel);

  if Game.Runtime.LastScan = 27 then Exit;
  Val(Chr(Game.Runtime.LastScan), Island, Game.World.GenerationLimit);
  if PaymentFailed(5000) then Exit;
  if Game.Campaign.Flags.ShipOwned then Game.Campaign.ShipIsland := Game.Campaign.Island;
  EnterIsland(Island);

  if Game.Campaign.UnlockedIslands + 1 = Island then Game.Campaign.UnlockedIslands := Island;
  RandomHeroLanding;
  if Game.Campaign.HighestVisitedIsland < Game.Campaign.Island then Game.Campaign.HighestVisitedIsland :=
    Game.Campaign.Island;
end;

procedure InstructionPage(Spell: byte);

const
  SpellCaption = ' заклинание';
  RitualEntryLine1 = 'Чтобы выполнить заклинание, нужно найти РИТУАЛЬНЫЙ КА-';
  RitualEntryLine2 = 'МЕНЬ и войти в него стpого с южной стоpоны. Пpи этом же-';
  RitualEntryLine3 = 'лательно иметь: чашу, жезл, кинжал и пентакль. Их можно';
  RitualEntryLine4 = 'найти в гоpодах, о котоpых упоминают ГОВОРЯЩИЕ КАМНИ.';
  RequiredPowerCaption = 'Необходимая волшебная сила:';
  SpiritSummoningLine1 = 'Дух РИТУАЛЬНОГО КАМНЯ каждую неделю вселяется в новый';
  SpiritSummoningLine2 = 'ГОВОРЯЩИЙ КАМЕНЬ. Используя это заклинание, можно выз-';
  SpiritSummoningLine3 = 'звать этот Дух в самый севеpный ГОВОРЯЩИЙ КАМЕНЬ Cаха-';
  SpiritSummoningLine4 = 'pии до конца недели, если с Тобой будет 100 жемчужин.';

var
  Title: string[25];

begin
  DialogBegin(14);
  Title := Game.Runtime.SpellTitles[Spell] + SpellCaption;
  DialogTitle(Title);
  Game.Campaign.Flags.SpellUsed[Spell] := true;
  DialogText(false, 0, 2, SpellEffects[Spell]);

  if Spell < 7 then
  begin
    DialogText(false, 0, 4, RitualEntryLine1);
    DialogText(false, 0, 5, RitualEntryLine2);
    DialogText(false, 0, 7, RitualEntryLine3);
    DialogText(false, 0, 8, RitualEntryLine4);
    DialogText(false, 0, 10, RequiredPowerCaption);
    Str(RitualCosts[Spell], Title);
    DialogText(false, 28, 10, Title);
  end
  else
  begin
    DialogText(false, 2, 4, SpiritSummoningLine1);
    DialogText(false, 2, 5, SpiritSummoningLine2);
    DialogText(false, 2, 7, SpiritSummoningLine3);
    DialogText(false, 2, 8, SpiritSummoningLine4);
  end;
end;

procedure InstructionIntro(Basic: boolean);

const
  WizardGreetingLine1 = 'Рыцаpь, Твоя волшебная  сила выpосла и  тепеpь я могу на-';
  WizardGreetingLine2 = 'зывать Тебя Mагом. Ты ищешь путь в далекую стpану, называ-';
  WizardGreetingLine3 = 'емую Mальгpимией. Это нелегко,  но еще тpуднее будет найти';
  WizardGreetingLine4 = 'там Темный замок, чтобы сpазиться со злым Ундином - пове-';
  WizardGreetingLine5 = 'лителем Мальгpимии. Ундин  окpужил себя  тpойной  охpаной,';
  WizardGreetingLine6 = 'pасставил ловушки и лабиpинты,  и еще ни один смельчак не';
  WizardGreetingLine7 = 'возвpащался оттуда.';
  WorkshopIntroLine1 = 'Но я помогу Тебе.  Твоих волшебных сил достаточно,  чтобы';
  WorkshopIntroLine2 = 'начать создавать новых воинов, котоpых Ты можешь наделить';
  WorkshopIntroLine3 = 'лучшими качествами своих бойцов с помощью заклинаний.';
  WorkshopIntroLine4 = 'ГОВОРЯЩИЕ КАМНИ укажут, где искать заклинания.  Я же научу';
  WorkshopIntroLine5 = 'Тебя использовать их.';
  MutantCreationLine1 = 'Используя заклинания, Ты можешь "констpуиpовать" до 5 ви-';
  MutantCreationLine2 = 'дов новых воинов, объединяя pазличные качества Твоих бой-';
  MutantCreationLine3 = 'цов: сила удаpа, возможность летать и дp. - в создаваемых';
  MutantCreationLine4 = 'воинах. Напpимеp, можно 10 телам кpестьян дать силу удаpа';
  MutantCreationLine5 = '100 змей  и защиту  100 pыцаpей.  Создание воинов  всегда';
  MutantCreationLine6 = 'должно начинаться с выбоpа их тел, а затем уже можно  на-';
  MutantCreationLine7 = 'делить эти тела pазличными качествами,  каждое из котоpых';
  MutantCreationLine8 = 'тpебует некотоpой волшебной силы.Величина оставшейся пос-';
  MutantCreationLine9 = 'ле создания новых бойцов волшебной силы pавна  количеству';
  MutantCreationLine10 = 'недель, в течение котоpого эти воины жизнеспособны.';

begin
  DialogBegin(14);
  Game.Campaign.Flags.InstructionsShown := true;

  if Basic then
  begin
    DialogText(false, 0, 0, WizardGreetingLine1);
    DialogText(false, 0, 1, WizardGreetingLine2);
    DialogText(false, 0, 2, WizardGreetingLine3);
    DialogText(false, 0, 3, WizardGreetingLine4);
    DialogText(false, 0, 4, WizardGreetingLine5);
    DialogText(false, 0, 5, WizardGreetingLine6);
    DialogText(false, 0, 6, WizardGreetingLine7);
    DialogText(false, 0, 7, WorkshopIntroLine1);
    DialogText(false, 0, 8, WorkshopIntroLine2);
    DialogText(false, 0, 9, WorkshopIntroLine3);
    DialogText(false, 0, 10, WorkshopIntroLine4);
    DialogText(false, 0, 11, WorkshopIntroLine5);
  end
  else
  begin
    DialogText(false, 0, 1, MutantCreationLine1);
    DialogText(false, 0, 2, MutantCreationLine2);
    DialogText(false, 0, 3, MutantCreationLine3);
    DialogText(false, 0, 4, MutantCreationLine4);
    DialogText(false, 0, 5, MutantCreationLine5);
    DialogText(false, 0, 6, MutantCreationLine6);
    DialogText(false, 0, 7, MutantCreationLine7);
    DialogText(false, 0, 8, MutantCreationLine8);
    DialogText(false, 0, 9, MutantCreationLine9);
    DialogText(false, 0, 10, MutantCreationLine10);
  end;
end;

procedure InstructionBook;
var
  Pages: array[0..8] of byte;
  I, Page, Last: byte;

begin
  if Game.Campaign.Difficulty <> 3 then
  begin
    ShowNotice(17);
    Exit;
  end;
  Last := 0;
  if CountRitualSpells <> 0 then
    for I := 0 to 7 do
      if Game.Campaign.Flags.SpellAvailable[I] then
      begin
        Inc(Last);
        Pages[Last] := I;
      end;
  if (Last = 0) and Game.Campaign.Flags.InstructionsShown then
  begin
    ShowNotice(16);
    Exit;
  end;
  Page := Ord(Game.Campaign.Flags.InstructionsShown);
  HeaderPrompt(31);
  repeat
    if Page = 0 then InstructionIntro(Last = 0)
    else InstructionPage(Pages[Page]);
    if Last <> 0 then
      if Page = 0 then DialogText(false, DialogCenter, DialogFooter, 'Вправо - вперед')
      else if Page = Last then DialogText(false, DialogCenter, DialogFooter, 'Влево - назад')
      else DialogText(false, DialogCenter, DialogFooter, 'Влево - назад     Вправо - вперед');
    repeat
      Game.Runtime.LastScan := ReadScanCode
    until Game.Runtime.LastScan in [1, 28, 72, 75, 77, 80];
    case Game.Runtime.LastScan of
      1: Exit;
      28: Inc(Page);
      72, 75: if Page > 0 then Dec(Page);
    else
      if Page < Last then Inc(Page);
    end;
  until Page > Last;
end;

procedure Service(Number: byte; Enabled: boolean; const Caption: string);
begin
  if Enabled then Include(Available, Number);
  MenuItem(Number, Enabled, Caption);
end;

begin
  Available := [];
  DialogBegin(DialogMin);
  HeaderPrompt(29);
  DialogText(false, 0, 0, WizardCaption);
  DialogText(false, 40, 0, GoldCaption);
  Str(Game.Campaign.Gold, Game.Runtime.TextBuffer);
  DialogText(false, 49, 0, Game.Runtime.TextBuffer);
  Service(1, true, WorkersMenuItem);

  if Game.Campaign.WizardRelations[Game.Campaign.Island] > 0 then
    if Game.Campaign.MagicPower = 255 then
      Service(2, false, '*) Волшебная сила достигла максимума')
    else Service(2, true, MagicPowerMenuItem);
  if Game.Campaign.WizardRelations[Game.Campaign.Island] > 1 then Service(3, true, IslandTravelMenuItem);
  if Game.Campaign.WizardRelations[Game.Campaign.Island] > 2 then
    if Game.Campaign.MagicPower < 10 then Service(4, true, CastleHintMenuItem)
    else Service(4, true, SpellHintMenuItem);
  if Game.Campaign.WizardRelations[Game.Campaign.Island] > 3 then
    if Game.Campaign.TornadoCharges = 255 then
      Service(5, false, '*) Запас смерчей достиг максимума')
    else Service(5, true, TornadoMenuItem);

  if Game.Campaign.WizardRelations[Game.Campaign.Island] > 4 then
  begin
    repeat
      Offer := Random(10);
      Inc(Offer)
    until Offer < 7;
    WorkersNeeded := false;
    if Offer = 3 then
      for I := 1 to 5 do
        if (Game.Campaign.Towns[Game.Campaign.Island, I].Workers[1] < WorkerCapacities[Game.Campaign.Island, I, 0]) or
          (Game.Campaign.Towns[Game.Campaign.Island, I].Workers[2] < WorkerCapacities[Game.Campaign.Island, I, 1]) or
          (Game.Campaign.Towns[Game.Campaign.Island, I].Workers[3] < WorkerCapacities[Game.Campaign.Island, I, 2]) or
          (Game.Campaign.Towns[Game.Campaign.Island, I].Workers[4] < WorkerCapacities[Game.Campaign.Island, I, 3]) then
          WorkersNeeded := true;
    DwellingsNeeded := false;
    if Offer = 4 then
      for I := 0 to 7 do
        if Game.Campaign.Dwellings[Game.Campaign.Island, I].Count <
          WeeklyDwellingCapacities[Game.Campaign.Dwellings[Game.Campaign.Island, I].Species] then
          DwellingsNeeded := true;
    if (Offer = 2) and (Game.Campaign.WizardVisited[Game.Campaign.Island] and 2 <> 0) then
      Service(6, false, '*) Часть древней карты уже получена')
    else if (Offer = 3) and not WorkersNeeded then
      Service(6, false, '*) Работников во всех городах достаточно')
    else if (Offer = 4) and not DwellingsNeeded then
      Service(6, false, '*) Воинов во всех жилищах достаточно')
    else if (Offer = 5) and (Game.Campaign.MagicPower < 2) then
      Service(6, false, '*) Для изменения воинов нужна волшебная сила 2')
    else if (Offer = 6) and Veteran(Game.Veterans.Wizards, Game.Campaign.Island - 1) then
      Service(6, false, '*) Я уже обучал твоих воинов')
    else if (Offer = 6) and (Recruits = 0) then
      if Game.Veterans.Player = 0 then Service(6, false, '*) Некого обучать')
      else Service(6, false, '*) Все твои воины уже ветераны')
    else Service(6, true, WizardNames[Offer]);
  end;

  Game.Runtime.LastScan := MenuSelect(1, 0, 2, MenuCancel + MenuOnce);
  if (Game.Runtime.LastScan in [49..54]) and
    not (Game.Runtime.LastScan - 48 in Available) then Game.Runtime.LastScan := 0;
  case Game.Runtime.LastScan of
    49: HireWorkers;
    50: if not PaymentFailed(5000) then
    begin
      Inc(Game.Campaign.MagicPower);
      RefreshMagic;
      RefreshDwellings;
    end;
    51: IslandTravel;
    52: if Game.Campaign.MagicPower < 10 then WizardContractBoard
      else InstructionBook;
    53: if not PaymentFailed(10000) then Inc(Game.Campaign.TornadoCharges);
    54: if not PaymentFailed(WizardPrices[Offer]) then
        case Offer of
          1: for I := 1 to 5 do Game.Campaign.Towns[Game.Campaign.Island, I].Scroll := Random(13);
          2: begin
            Game.Campaign.WizardVisited[Game.Campaign.Island] := Game.Campaign.WizardVisited[Game.Campaign.Island]
    or 2;
            Inc(Game.Campaign.MapParts);
            RefreshMapParts;
          end;

          3: for I := 1 to 5 do
          begin
            Game.Campaign.Towns[Game.Campaign.Island, I].Workers[1] := WorkerCapacities[Game.Campaign.Island, I, 0];
            Game.Campaign.Towns[Game.Campaign.Island, I].Workers[2] := WorkerCapacities[Game.Campaign.Island, I, 1];
            Game.Campaign.Towns[Game.Campaign.Island, I].Workers[3] := WorkerCapacities[Game.Campaign.Island, I, 2];
            Game.Campaign.Towns[Game.Campaign.Island, I].Workers[4] := WorkerCapacities[Game.Campaign.Island, I, 3];
          end;

          4: for I := 0 to 7 do
            if Game.Campaign.Dwellings[Game.Campaign.Island, I].Count <
              WeeklyDwellingCapacities[Game.Campaign.Dwellings[Game.Campaign.Island, I].Species] then
              Game.Campaign.Dwellings[Game.Campaign.Island, I].Count :=
                WeeklyDwellingCapacities[Game.Campaign.Dwellings[Game.Campaign.Island, I].Species];
          5: TransmuteDwellings(Game.Campaign.Island);
          6: begin
            I := TrainVeterans;
            SetVeteran(Game.Veterans.Wizards, Game.Campaign.Island - 1, true);
            DialogBegin(DialogMin);
            DialogMarkedText(DialogCenter, 2, 'Ваши ' + TroopName(I, true) + TrainingMessage);
            DialogText(false, DialogCenter, 4, DamageMessage);
            Game.Runtime.LastScan := ReadScanCode;
          end;
        end;
  end;

  byte(Game.World.WizardAge) := Game.Campaign.Difficulty + 1;
  MoveRoamer(Game.Campaign.Island, 12, Game.World.WizardPosition);
  if Game.Campaign.WizardRelations[Game.Campaign.Island] < 10 then
    Inc(Game.Campaign.WizardRelations[Game.Campaign.Island]);
  HeaderPrompt(0);
end;

end.
