unit KBTown;
{$G+,R-,S-,I+,A+}

interface

procedure PlaceShip(X, Y: byte);
procedure BoardShipAt(X, Y: byte);
procedure TownVisit;

implementation

uses {$IFDEF LAPLAND}
    LapState, LapText, LapGfx,
    {$ENDIF}KBView, KBAdvent, KBEcon, KBHud, KBReport, KBTables, KBUI, KBGfx, KBInput, KBFiles, KBTypes, KBState, KBMusic;

procedure PlaceShip(X, Y: byte);
begin
  {$IFDEF LAPLAND}MarkShip;{$ENDIF}
  Game.Campaign.ShipIsland := Game.Campaign.Island;
  Game.Campaign.Ship.X := X;
  Game.Campaign.Ship.Y := Y;
  Game.Campaign.ShipBackground := Game.Campaign.Map[Game.Campaign.Island, X, Y];
  Game.Campaign.Map[Game.Campaign.Island, X, Y] := 14;
  ComposeTile(Game.Campaign.ShipBackground);
end;

procedure BoardShipAt(X, Y: byte);
var
  OldHeading: boolean;

begin
  Game.Campaign.Hero.X := X;
  Game.Campaign.Hero.Y := Y;
  Game.Runtime.HeroOnShip := true;
  AbandonShip;
  Game.Campaign.Flags.ShipOwned := true;
  OldHeading := Game.Campaign.Flags.Heading;
  Game.Campaign.Flags.Heading := boolean(Game.Campaign.ShipHeading);
  Game.Campaign.ShipHeading := Ord(OldHeading);
end;

procedure TownVisit;

const
  TownPictureName = 'TOWN.PIC';
  TownCaption = 'Гоpод';
  GoldCaption = 'Деньги: $';
  ContractMenuItem = '1) Заключить контpакт';
  CastleMenuItem = '3) Спpосить о замке';
  ScrollMenuPrefix = '4) ';
  PricePrefix = ' ($';
  PriceSuffix = ')';
  SiegeEngineMenuItem = '5) Купить стенобитное оpудие ($3000)';
  SiegeEngineOwnedMenuItem = '*) Стенобитное орудие куплено';
  WorkersMenuItem = '6) Работники';
  GoodsMenuItem = '7) Товаp';
  CastleCaption = 'Замок ';

var
  TownState: TTownVisitState;
  Page: word;
  WasBuffered: boolean;

procedure WorkerMarket;

const
  WorkersCaption = 'РАБОТНИКИ';
  GoldCaption = 'Золото: $';
  CarpentersMenuItem = '1) Плотники ($500):';
  WoodcuttersMenuItem = '2) Лесоpубы ($500):';
  DiggersMenuItem = '3) Землекопы ($800):';
  StonecuttersMenuItem = '4) Камнетесы ($800):';
  BuyAllMenuItem = '5) Купить всех';
  WorkerPrices: array[1..4] of word = (500, 500, 800, 800);

var
  Capacity: array[1..4] of byte;
  Total: longint;

procedure WorkerItem(Number, Index: byte; Workers: word; const Caption: string);
var
  Stock: byte;
begin
  Stock := Game.Campaign.Towns[Game.Campaign.Island, TownState.Slot].Workers[Index];
  MenuItem(Number, true, Caption);
  Str(Stock, Game.Runtime.TextBuffer);
  DialogText(false, 21, Number + 1, Game.Runtime.TextBuffer);
  if Stock > 65535 - Workers then Stock := 65535 - Workers;
  Capacity[Index] := Stock;
  Inc(Total, longint(Stock) * WorkerPrices[Index]);
end;

procedure BuyWorkers(var Workers: word; Index: byte);
begin
  if Workers = 65535 then Exit;
  BuyByteQuantity(Capacity[Index], WorkerPrices[Index], Workers,
    Game.Campaign.Towns[Game.Campaign.Island, TownState.Slot].Workers[Index]);
  HeaderPrompt(2);
end;

procedure TakeWorkers(var Workers: word; Index: byte);
begin
  Inc(Workers, Capacity[Index]);
  Dec(Game.Campaign.Towns[Game.Campaign.Island, TownState.Slot].Workers[Index], Capacity[Index]);
end;

begin
  repeat
    DialogBegin(DialogMin);
    DialogText(false, 0, 0, WorkersCaption);
    DialogText(false, 40, 0, GoldCaption);
    Str(Game.Campaign.Gold, Game.Runtime.TextBuffer);
    DialogText(false, 49, 0, Game.Runtime.TextBuffer);
    Total := 0;
    WorkerItem(1, 1, Game.Campaign.Carpenters, CarpentersMenuItem);
    WorkerItem(2, 2, Game.Campaign.Woodcutters, WoodcuttersMenuItem);
    WorkerItem(3, 4, Game.Campaign.Diggers, DiggersMenuItem);
    WorkerItem(4, 3, Game.Campaign.Stonecutters, StonecuttersMenuItem);
    if Total > 0 then
    begin
      Str(Total, Game.Runtime.TextBuffer);
      MenuItem(5, true, BuyAllMenuItem + PricePrefix + Game.Runtime.TextBuffer + PriceSuffix);
    end;
    Game.Runtime.LastScan := MenuSelect(1, 0, 2, MenuCancel + MenuScan);

    case Game.Runtime.LastScan of
      2: BuyWorkers(Game.Campaign.Carpenters, 1);
      3: BuyWorkers(Game.Campaign.Woodcutters, 2);
      4: BuyWorkers(Game.Campaign.Diggers, 4);
      5: BuyWorkers(Game.Campaign.Stonecutters, 3);
      6: if PaymentFailed(Total) then Game.Runtime.LastScan := 27
      else
      begin
        TakeWorkers(Game.Campaign.Carpenters, 1);
        TakeWorkers(Game.Campaign.Woodcutters, 2);
        TakeWorkers(Game.Campaign.Diggers, 4);
        TakeWorkers(Game.Campaign.Stonecutters, 3);
      end;
    end;
  until Game.Runtime.LastScan = 1;
  HeaderPrompt(2);
  Game.Runtime.LastScan := 48;
end;

procedure BuyShip;
label
  Found;

var
  DX, DY: shortint;
  TownX, TownY, X, Y: byte;

begin
  if Game.Campaign.Flags.ShipOwned then
  begin
    if Game.Runtime.HeroOnShip then ShowNotice(28)
    else AbandonShip;
    Exit;
  end;

  TownX := Game.Campaign.Towns[Game.Campaign.Island, TownState.Slot].X;
  TownY := Game.Campaign.Towns[Game.Campaign.Island, TownState.Slot].Y;
  for DX := -1 to 1 do
    for DY := -1 to 1 do
      if Game.Campaign.Map[Game.Campaign.Island, TownX + DX, TownY + DY] in [48..63] then goto Found;
  for DX := -1 to 1 do
    for DY := -1 to 1 do
      if Game.Campaign.Map[Game.Campaign.Island, TownX + DX, TownY + DY] = 4 then goto Found;
  Exit;

Found:
  if PaymentFailed(ShipPurchasePrice) then Exit;
  X := TownX + DX;
  Y := TownY + DY;
  PlaceShip(X, Y);
  BoardShipAt(X, Y);
end;

procedure BuyScroll(Price: word);

const
  Caption = 'Вы можете eше взять # волшебств:';

var
  I, Count: byte;

begin
  Count := 0;
  for I := 0 to 13 do Inc(Count, Game.Campaign.Scrolls[I]);

  if Count < Game.Campaign.ScrollCapacity then
  begin
    if not PaymentFailed(Price) then
    begin
    Inc(Game.Campaign.Scrolls[Game.Campaign.Towns[Game.Campaign.Island, TownState.Slot].Scroll]);
    Inc(Count);
    Game.World.GenerationCount := Game.Campaign.ScrollCapacity - Count;
    Str(Game.World.GenerationCount, Game.Runtime.TextBuffer);
    DialogBegin(DialogMin);
    DialogMessage(Caption + ' ' + Game.Runtime.TextBuffer);
    Game.Runtime.LastScan := ReadScanCode;
    end;
  end
  else ShowNotice(3);
end;

procedure GoodsMarket;
var
  Product: byte;
  BuyMode: boolean;
  Spread: word;

procedure SellQuantity(var Cargo: word; var Stock: byte);
var
  Quantity: longint;

begin
  if not ReadQuantity(Quantity) then Game.Runtime.LastScan := 48
  else if Cargo >= Quantity then
  begin
    Game.Campaign.Gold := Game.Runtime.GoodsSellPrices[Product] * Quantity + Game.Campaign.Gold;
    Cargo := Cargo - Quantity;
    if Quantity > 255 - Stock then Stock := 255
    else Stock := Stock + Quantity;
  end;
end;

procedure GoodsTransaction;

const
  GoldBlank = '       ';
  QuantityBlank = '               ';

var
  Capacity, Price: word;

begin
  if BuyMode then
  begin
    Capacity := Game.Runtime.GoodsStock[Product];
    Price := Game.Runtime.GoodsBuyPrices[Product];
    BuyByteQuantity(Capacity, Price, Game.Campaign.Cargo[Product], Game.Runtime.GoodsStock[Product]);

    if Game.Runtime.LastScan = 27 then Exit;
    if (Game.Campaign.Cargo[Product] > 0) and (Game.Campaign.CargoMaxPrices[Product] < Price) then
      Game.Campaign.CargoMaxPrices[Product] := Price;
    Str(Game.Runtime.GoodsStock[Product]: 3, Game.Runtime.TextBuffer);
    DialogText(false, 14, Product + 1, Game.Runtime.TextBuffer);
  end
  else
  begin
    SellQuantity(Game.Campaign.Cargo[Product], Game.Runtime.GoodsStock[Product]);

    if Game.Campaign.Cargo[Product] = 0 then Game.Campaign.CargoMaxPrices[Product] := 0;
    Str(Game.Campaign.Cargo[Product]: 3, Game.Runtime.TextBuffer);
    DialogText(false, 14, Product + 1, Game.Runtime.TextBuffer);
  end;

  DialogText(false, 50, 0, GoldBlank);
  Str(Game.Campaign.Gold, Game.Runtime.TextBuffer);
  DialogText(false, 50, 0, Game.Runtime.TextBuffer);
  DialogText(false, 43, DialogFooter, QuantityBlank);
  HeaderPrompt(3);
end;

procedure GoodsModeCaption(BuySelected, SellSelected: boolean);

const
  BuyCaption = #138#227#175#168#226#236' ('#167#160'#1)';
  SellCaption = #143'p'#174#164#160#226#236' ('#167#160'#1)';
begin
  DialogText(BuySelected, 18, 0, BuyCaption);
  DialogText(SellSelected, 32, 0, SellCaption);
end;

procedure ToggleGoodsMode;
var
  I: byte;

begin
  BuyMode := not BuyMode;
  if BuyMode then
  begin
    GoodsModeCaption(true, false);

    for I := 1 to 7 do
    begin
      Str(Game.Runtime.GoodsStock[I]: 3, Game.Runtime.TextBuffer);
      DialogText(false, 14, I + 1, Game.Runtime.TextBuffer);
    end;
  end
  else
  begin
    GoodsModeCaption(false, true);

    for I := 1 to 7 do
    begin
      Str(Game.Campaign.Cargo[I]: 3, Game.Runtime.TextBuffer);
      DialogText(false, 14, I + 1, Game.Runtime.TextBuffer);
    end;
  end;
end;

begin
  BuyMode := true;
  DialogBegin(DialogMin);
  HeaderPrompt(3);
  GoodsModeCaption(true, false);
  Str(Game.Campaign.Gold, Game.Runtime.TextBuffer);
  Game.Runtime.TextBuffer := '$' + Game.Runtime.TextBuffer;
  DialogText(false, 49, 0, Game.Runtime.TextBuffer);

  for Product := 1 to 7 do DialogText(false, 3, Product + 1, GoodsNames[Product]);
  if (Game.Runtime.GoodsMarketTown <> TownState.Slot) or (Game.Runtime.GoodsMarketIsland <> Game.Campaign.Island) or
     (Game.Runtime.GoodsMarketAge > 40) then
    for Product := 1 to 7 do
    begin
      Spread := Random(100);

      if Spread < 20 then Spread := 0;
      Game.Runtime.GoodsStock[Product] := Lo(Spread);
      Spread := Random(GoodsTownVariations[Game.Campaign.Island, TownState.Slot]);
      Game.Runtime.GoodsSellPrices[Product] := GoodsBasePrices[Product] - Spread;
      Spread := Random(GoodsTownVariations[Game.Campaign.Island, TownState.Slot]);
      Game.Runtime.GoodsBuyPrices[Product] := Game.Runtime.GoodsSellPrices[Product] + Spread;
    end;

  for Product := 1 to 7 do
  begin
    Str(Product, Game.Runtime.TextBuffer);
    Game.Runtime.TextBuffer := Game.Runtime.TextBuffer + ')';
    DialogText(false, 0, Product + 1, Game.Runtime.TextBuffer);
    Str(Game.Runtime.GoodsStock[Product]: 3, Game.Runtime.TextBuffer);
    DialogText(false, 14, Product + 1, Game.Runtime.TextBuffer);
    Str(Game.Runtime.GoodsBuyPrices[Product]: 3, Game.Runtime.TextBuffer);
    DialogText(false, 23, Product + 1, Game.Runtime.TextBuffer);
    Str(Game.Runtime.GoodsSellPrices[Product]: 3, Game.Runtime.TextBuffer);
    DialogText(false, 37, Product + 1, Game.Runtime.TextBuffer);
  end;

  repeat
    Game.Runtime.LastScan := MenuSelect(1, 7, 2, MenuCancel + MenuTab);
    Val(Chr(Game.Runtime.LastScan), Product, Game.World.GenerationCount);

    case Game.Runtime.LastScan of
      49..55: GoodsTransaction;
      9: ToggleGoodsMode;
      75: if not BuyMode then ToggleGoodsMode;
      77: if BuyMode then ToggleGoodsMode;
    end;
  until Game.Runtime.LastScan = 27;
  Game.Runtime.LastScan := 48;
  HeaderPrompt(2);
  Game.Runtime.GoodsMarketAge := 0;
  Game.Runtime.GoodsMarketTown := TownState.Slot;
  Game.Runtime.GoodsMarketIsland := Game.Campaign.Island;
end;

procedure OfferContract;
label
  Found;

const
  Caption = 'Вы согласны заключить контpакт? (Y-да/N-нет)';

var
  I, Count: byte;

begin
  Count := 0;
  for I := 1 to 5 do
    if Game.Campaign.Contracts[Game.Campaign.Island, I].Island < 100 then
      if not Game.Campaign.Castles[Game.Campaign.Contracts[Game.Campaign.Island, I].Island,
        Game.Campaign.Contracts[Game.Campaign.Island, I].Slot].Owned then Inc(Count);
  if Count = 0 then
  begin
    ShowNotice(14);
    Game.Campaign.QuestFlags[Game.Campaign.Island] := 100;
  end
  else
  begin
    repeat
      if Game.Runtime.CurrentContractOffer > 4 then Game.Runtime.CurrentContractOffer := 1
      else Inc(Game.Runtime.CurrentContractOffer);

      if Game.Campaign.Contracts[Game.Campaign.Island, Game.Runtime.CurrentContractOffer].Island < 100 then
        if not Game.Campaign.Castles[Game.Campaign.Contracts[Game.Campaign.Island,
    Game.Runtime.CurrentContractOffer].Island,
          Game.Campaign.Contracts[Game.Campaign.Island, Game.Runtime.CurrentContractOffer].Slot].Owned then begin
          ContractReport(Game.Campaign.Contracts[Game.Campaign.Island, Game.Runtime.CurrentContractOffer].Island,
    Game.Campaign.Contracts[Game.Campaign.Island,
            Game.Runtime.CurrentContractOffer].Slot);
          goto Found;
        end;
    until false;
Found:
    Ask(DialogFooter, Caption);

    if Game.Runtime.LastScan = 21 then
    begin
      Game.Campaign.ContractIsland := Game.Campaign.Island;
      Game.Campaign.ContractSlot := Game.Runtime.CurrentContractOffer;
      Game.Runtime.PicturePage := PanelOrigin;
      DrawPictureTile(1822, 17);
      Game.Runtime.PicturePage := BackPage;
      ShowNotice(19);
    end;
  end;
end;

procedure RevealCastle;
var
  Island, Slot: byte;
  I, J: integer;
begin
  Island := Game.Campaign.Island;
  Slot := TownState.Slot;
  { As for a garrison, remember the name without adding a teleport destination. }
  with Game.Campaign do
  begin
    VisitedGarrisons[Island] := VisitedGarrisons[Island] or (1 shl (Slot - 1));
    with Castles[Island, Slot] do
      for I := X - 3 to X + 3 do
        for J := Y - 3 to Y + 3 do
          if (I >= 0) and (I <= 65) and (J >= 0) and (J <= 65) then
            Flags.Discovery[Island, I, J] := true;
  end;
end;

begin
  Page := Game.Runtime.PicturePage;
  WasBuffered := FieldBuffered and (PanelCovered = 0);
  Game.Runtime.PicturePage := BackPage;
  if not FieldBuffered and Game.Runtime.TownPictureLoaded
    {$IFDEF LAPLAND}and (InLapland = (Game.Runtime.PictureFileName = LapTownPicture)){$ENDIF}
    then TownState.LoadedTownArtwork := false
  else
  begin
    {$IFDEF LAPLAND}if InLapland then Game.Runtime.PictureFileName := LapTownPicture else{$ENDIF}
    Game.Runtime.PictureFileName := TownPictureName;
    {$IFDEF LAPLAND}
    if InLapland and LoadLapScreen then
    begin
      Game.Runtime.TownPictureLoaded := true;
      TownState.LoadedTownArtwork := false
    end
    else begin
    {$ENDIF}
    LoadScreenPicture;
    Game.Runtime.TownPictureLoaded := true;
    TownState.LoadedTownArtwork := true;
    {$IFDEF LAPLAND}end;{$ENDIF}
  end;

  SetVideoPage(1);
  SetTownMusic(true);
  TownState.Slot := 0;
  TownState.JournalIndex := -1;

  repeat
    Inc(TownState.Slot)
  until (Game.Campaign.Towns[Game.Campaign.Island, TownState.Slot].X = Game.World.GenerationX) and
    (Game.Campaign.Towns[Game.Campaign.Island, TownState.Slot].Y = Game.World.GenerationY);
{$IFDEF LAPLAND}
  if InLapland then RememberLapTown
  else begin
{$ENDIF}
  repeat
    Inc(TownState.JournalIndex)
  until ((Game.Campaign.VisitedTowns[TownState.JournalIndex].Island = Game.Campaign.Island)
    and (Game.Campaign.VisitedTowns[TownState.JournalIndex].Slot = TownState.Slot)) or (TownState.JournalIndex = 25);

  if TownState.JournalIndex = 25 then
  begin
    TownState.JournalIndex := 0;

    while Game.Campaign.VisitedTowns[TownState.JournalIndex].Island > 0 do Inc(TownState.JournalIndex);
    Game.Campaign.VisitedTowns[TownState.JournalIndex].Island := Game.Campaign.Island;
    Game.Campaign.VisitedTowns[TownState.JournalIndex].Slot := TownState.Slot;
  end;
{$IFDEF LAPLAND}
  end;
{$ENDIF}

  repeat
    if {$IFDEF LAPLAND}not InLapland and {$ENDIF}(Game.Campaign.Island > 1) and (TownState.Slot = 1) then
    begin
      HeaderPrompt(9);
      DialogBegin(10);
    end
    else
    begin
      HeaderPrompt(2);
      DialogBegin(DialogMin);
    end;
    DialogText(false, 0, 0, TownCaption);
{$IFDEF LAPLAND}
    if InLapland then DialogText(false, 7, 0, LapTownName) else
{$ENDIF}
    DialogText(false, 7, 0, TownNames[Game.Campaign.Towns[Game.Campaign.Island, TownState.Slot].Name]);
    DialogText(false, 40, 0, GoldCaption);
    Str(Game.Campaign.Gold, Game.Runtime.TextBuffer);
    DialogText(false, 49, 0, Game.Runtime.TextBuffer);
    MenuItem(1, true, ContractMenuItem);
    MenuItem(2, true, ShipMenuCaptions[Game.Campaign.Flags.ShipOwned]);
    MenuItem(3, true, CastleMenuItem);
    MenuItem(4, true, ScrollMenuPrefix);
    Str(ScrollPrices[Game.Campaign.Towns[Game.Campaign.Island, TownState.Slot].Scroll], TownState.Caption);
    TownState.Caption := ScrollNames[Game.Campaign.Towns[Game.Campaign.Island, TownState.Slot].Scroll] +
    PricePrefix + TownState.Caption +
      PriceSuffix;
    DialogText(false, 3, 5, TownState.Caption);
    if Game.Campaign.Flags.SiegeEngineOwned then
      MenuItem(5, false, SiegeEngineOwnedMenuItem)
    else
      MenuItem(5, true, SiegeEngineMenuItem);
    MenuItem(6, true, WorkersMenuItem);
    MenuItem(7, true, GoodsMenuItem);
    if {$IFDEF LAPLAND}not InLapland and {$ENDIF}(Game.Campaign.Island > 1) and (TownState.Slot = 1) then
    begin
      MenuItem(8, not Game.Campaign.Relics[Game.Campaign.Island].Owned, '8) Ритуальный пpедмет');
      Game.Runtime.LastScan := MenuSelect(1, 8, 2, MenuCancel + MenuOnce);
    end
    else Game.Runtime.LastScan := MenuSelect(1, 7, 2, MenuCancel + MenuOnce);

    case Game.Runtime.LastScan of
      72, 104: begin
        Game.Runtime.MusicDisabled := not Game.Runtime.MusicDisabled;
        SyncMusic;
      end;
      49: {$IFDEF LAPLAND}if InLapland then LapPetition else {$ENDIF}OfferContract;
      50: BuyShip;
      51: begin
        RevealCastle;
{$IFDEF LAPLAND}
        if InLapland then TownState.Caption := CastleCaption + LapCastleName else
{$ENDIF}
        TownState.Caption := CastleCaption + CastleNames[Game.Campaign.Castles[Game.Campaign.Island,
    TownState.Slot].Name];

        EnemyVeterans := Game.Veterans.Castles[Game.Campaign.Island, TownState.Slot];
        if ArmyReport(TReportSpecies(Game.Campaign.Castles[Game.Campaign.Island, TownState.Slot].Species),
          TReportCounts(Game.Campaign.Castles[Game.Campaign.Island, TownState.Slot].Counts), TownState.Caption) then
        begin
        end;

        Game.Runtime.LastScan := ReadScanCode;
      end;

      52: BuyScroll(ScrollPrices[Game.Campaign.Towns[Game.Campaign.Island, TownState.Slot].Scroll]);
      53: if not PaymentFailed(3000) then
      begin
        Game.Runtime.PicturePage := PanelOrigin;
        DrawPictureTile(6622, 16);
        Game.Runtime.PicturePage := BackPage;
        Game.Campaign.Flags.SiegeEngineOwned := true;
      end;

      54: WorkerMarket;
      55: GoodsMarket;
      56: if {$IFDEF LAPLAND}not InLapland and {$ENDIF}(Game.Campaign.Island > 1) and (TownState.Slot = 1) and not
    Game.Campaign.Relics[Game.Campaign.Island].Owned then
      begin
        ShowNotice(18);
        Game.Campaign.Relics[Game.Campaign.Island].Owned := true;
      end;
    end;
  until Game.Runtime.LastScan = 27;
  SetVideoPage(0);
  SetTownMusic(false);

  RestoreFieldBuffer(WasBuffered);
  if TownState.LoadedTownArtwork then
  begin
    LoadResourceFile(Game.Runtime.PictureBanks[4], Game.Runtime.IslandPictureFileName);
    LoadResourceFile(Game.Runtime.PictureBanks[5], Game.Runtime.ChartPictureFileName);
  end;

  Game.Runtime.PicturePage := Page;
  Game.Runtime.LastScan := 48;
  HeaderPrompt(0);
  RefreshGold;
end;

end.
