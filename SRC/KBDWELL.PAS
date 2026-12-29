unit KBDwell;
{$G+,R-,S-,I+,A+}

interface

procedure DwellingVisit;

implementation

uses KBVet, KBEcon, KBTables, KBUI, KBArt, KBGfx, KBFiles, Crt, KBState;

procedure DwellingVisit;
label
  FreeSlot, ContinueLoop, Finished;

const
  GoldCaption = 'Деньги: $';
  StockPriceCaption = 'Имеется:      Стоимость: $';
  HireCaption = 'Вы можете нанять:';
  MovementCaption = 'Движение:';
  DefenseCaption = 'Защита  :';
  AttackCaption = 'Удаp    :';
  FlightCaption = 'Летает? :';
  YesCaption = 'Да';
  NoCaption = 'Нет';

var
  DwellingIndex, ArmyIndex: shortint;
  Limit: word;

procedure ShowLimit;
var
  Available, Price: word;
  Reason: string[20];
begin
  Available := Limit;
  Reason := ' (Макс. Авторитет)';
  with Game.Campaign.Dwellings[Game.Campaign.Island, DwellingIndex] do
  begin
    Price := CreatureDefinitions[Species].Cost.Price;
    if Count < Available then
    begin
      Available := Count;
      Reason := ' (Макс. Запас)';
    end;
  end;
  { Quote the full price. BuyQuantity can still grant a discount. }
  if (Price <> 0) and (LongInt(Available) * Price > Game.Campaign.Gold) then
  begin
    Available := Game.Campaign.Gold div Price;
    Reason := ' (Макс. Денег)';
  end;
  Str(Available, Game.Runtime.TextBuffer);
  DialogText(false, HireColumn, 5, Game.Runtime.TextBuffer + Reason);
end;

procedure BuyExisting;
begin
  if Game.Campaign.Army[ArmyIndex].Count > Limit then Limit := Game.Campaign.Army[ArmyIndex].Count;
  Limit := Limit - Game.Campaign.Army[ArmyIndex].Count;
  ShowLimit;
  BuyQuantity(Limit, CreatureDefinitions[Game.Campaign.Army[ArmyIndex].Species].Cost.Price,
    Game.Campaign.Army[ArmyIndex].Count,
    Game.Campaign.Dwellings[Game.Campaign.Island, DwellingIndex].Count);
end;

begin
  DwellingIndex := -1;
  repeat
    Inc(DwellingIndex)
  until (Game.Campaign.Dwellings[Game.Campaign.Island, DwellingIndex].X = Game.World.GenerationX) and
    (Game.Campaign.Dwellings[Game.Campaign.Island, DwellingIndex].Y = Game.World.GenerationY);
  with Game.Campaign do
    VisitedDwellings[Island] := VisitedDwellings[Island] or (1 shl DwellingIndex);
  if Game.Campaign.Dwellings[Game.Campaign.Island, DwellingIndex].Species <> Game.Runtime.CachedCreatureId then
    LoadCreatureArt(Game.Campaign.Dwellings[Game.Campaign.Island, DwellingIndex].Species);
  DrawTile(BattleCellOffsets[14],
    Game.Campaign.Map[Game.Campaign.Island, Game.Campaign.Hero.X, Game.Campaign.Hero.Y], 96);

  repeat
    DialogBegin(DialogMin);
    DialogText(false, 0, 0, CreatureDefinitions[Game.Campaign.Dwellings[Game.Campaign.Island,
    DwellingIndex].Species].Name);
    DialogText(false, 40, 0, GoldCaption);
    Str(Game.Campaign.Gold, Game.Runtime.TextBuffer);
    DialogText(false, 49, 0, Game.Runtime.TextBuffer);
    DialogText(false, 0, 2, StockPriceCaption);
    DialogText(false, HireColumn - Length(HireCaption) - 1, 5, HireCaption);
    DialogText(false, 0, 5, MovementCaption);
    DialogText(false, 0, 6, DefenseCaption);
    DialogText(false, 0, 7, AttackCaption);
    DialogText(false, 0, 8, FlightCaption);
    Str(Game.Campaign.Dwellings[Game.Campaign.Island, DwellingIndex].Count, Game.Runtime.TextBuffer);
    DialogText(false, 9, 2, Game.Runtime.TextBuffer);
    Str(CreatureDefinitions[Game.Campaign.Dwellings[Game.Campaign.Island, DwellingIndex].Species].Cost.Price,
    Game.Runtime.TextBuffer);
    DialogText(false, 26, 2, Game.Runtime.TextBuffer);
    Str(CreatureDefinitions[Game.Campaign.Dwellings[Game.Campaign.Island, DwellingIndex].Species].Movement,
    Game.Runtime.TextBuffer);
    DialogText(false, 10, 5, Game.Runtime.TextBuffer);
    Str(CreatureDefinitions[Game.Campaign.Dwellings[Game.Campaign.Island, DwellingIndex].Species].Defense,
    Game.Runtime.TextBuffer);
    DialogText(false, 10, 6, Game.Runtime.TextBuffer);
    Str(CreatureDefinitions[Game.Campaign.Dwellings[Game.Campaign.Island, DwellingIndex].Species].Attack,
    Game.Runtime.TextBuffer);
    DialogText(false, 10, 7, Game.Runtime.TextBuffer);

    if CreatureDefinitions[Game.Campaign.Dwellings[Game.Campaign.Island, DwellingIndex].Species].Flags and 128 =
    128 then
      DialogText(false, 10, 8, YesCaption)
      else DialogText(false, 10, 8, NoCaption);
    Limit := (Game.Campaign.Leadership + Game.Campaign.LeadershipBonus) div
      CreatureDefinitions[Game.Campaign.Dwellings[Game.Campaign.Island, DwellingIndex].Species].Defense;
    for ArmyIndex := 0 to 9 do
      if Game.Campaign.Army[ArmyIndex].Species = Game.Campaign.Dwellings[Game.Campaign.Island,
    DwellingIndex].Species then
      begin
        BuyExisting;
        goto ContinueLoop;
      end;

    for ArmyIndex := 0 to 9 do if Game.Campaign.Army[ArmyIndex].Species = 100 then goto FreeSlot;
    ShowNotice(6);
    goto Finished;
FreeSlot:
    ShowLimit;
    Game.Campaign.Army[ArmyIndex].Count := 0;
    BuyQuantity(Limit, CreatureDefinitions[Game.Campaign.Dwellings[Game.Campaign.Island,
    DwellingIndex].Species].Cost.Price,
      Game.Campaign.Army[ArmyIndex].Count, Game.Campaign.Dwellings[Game.Campaign.Island, DwellingIndex].Count);

    if Game.Runtime.LastScan = 27 then goto Finished;
    if Game.Campaign.Army[ArmyIndex].Count = 0 then goto ContinueLoop;
    if Game.Campaign.EnemyGrace > 0 then CopyRecord(0, 5, 2880, Game.Runtime.PictureBanks[13],
    Game.Runtime.PictureBanks[0]);
    Game.Campaign.EnemyGrace := 0;
    NewArmyStack(ArmyIndex, Game.Campaign.Dwellings[Game.Campaign.Island, DwellingIndex].Species,
      Game.Campaign.Army[ArmyIndex].Count);

    if ArmyIndex < 5 then CopyRecord(0, ArmyIndex, 8640, Game.Runtime.PictureBanks[11],
    Game.Runtime.PictureBanks[10]);
ContinueLoop:
  until Game.Runtime.LastScan = 27;
Finished:
  HeaderPrompt(0);
end;

end.
