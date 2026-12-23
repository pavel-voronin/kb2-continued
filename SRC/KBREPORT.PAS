unit KBReport;
{$G+,R-,S-,I+,A+}

interface

uses KBTypes;

procedure ContractReport(Island, Slot: byte);
function ArmyReport(Species: TReportSpecies; Counts: TReportCounts; Caption: string): boolean;
procedure DrawIslandName(Island, X, Y: byte; OnMap: boolean);

implementation

uses KBTables, KBUI, KBArt, KBGfx, KBInput, KBFiles, Crt, KBState;

procedure ContractReport(Island, Slot: byte);

const
  Title = 'Контpакт';
  Target = 'Нужно взять замок:';
  Reward = 'Он оценен по контpакту в: $';

var
  Amount: longint;

begin
  DialogBegin(DialogMin);
  DialogTitle(Title);
  DialogText(false, 0, 2, Target);
  DialogText(false, 19, 2, CastleNames[Game.Campaign.Castles[Island, Slot].Name]);
  Amount := Game.Campaign.Castles[Island, Slot].Value div 100;
  Str(Amount, Game.Runtime.TextBuffer);
  DialogText(false, 0, 4, Reward);
  DialogText(false, 27, 4, Game.Runtime.TextBuffer);
end;

function ArmyReport(Species: TReportSpecies; Counts: TReportCounts; Caption: string): boolean;
label
  Existing, Empty;

const
  FewTroops = ' : Несколько';
  SomeTroops = ' : Немного';
  ManyTroops = ' : Много';
  HordeOfTroops = ' : Толпа';
  ArmyOfTroops = ' : Аpмия';
  JoinOfferCaption = ' ';
  JoinOfferSuffix = ' хотят пpисоединиться к вашему войску.';
  AcceptTroopsPrompt = 'Вы согласны ( Y-да / N-нет ) ?';
  EmptyArmyCaption = 'Войска нет.';

var
  Rows, I: byte;
  UnknownLocal, Quantity: word;

begin
  DialogBegin(DialogMin);
  DialogTitle(Caption);
  Rows := 0;
  I := 0;

  repeat
    if Species[I] < 100 then
    begin
      if Counts[I] < 30 then DialogText(false, 10, Rows + 2, FewTroops)
      else if Counts[I] < 100 then DialogText(false, 10, Rows + 2, SomeTroops)
      else if Counts[I] < 250 then DialogText(false, 10, Rows + 2, ManyTroops)
      else if Counts[I] < 500 then DialogText(false, 10, Rows + 2, HordeOfTroops)
      else DialogText(false, 10, Rows + 2, ArmyOfTroops);
      DialogText(false, 0, Rows + 2, CreatureDefinitions[Species[I]].Name);
      Inc(Rows);
    end;

    Inc(I);
  until I > 4;
  if Rows <= 1 then
  begin
    if Caption = JoinOfferCaption then
    begin
      Rows := Random(SummoningSpeciesLimits[Game.Campaign.Island]);
      ArmyReport := true;
      if Game.Campaign.Leadership >= LongInt(65535) * CreatureDefinitions[Rows].Defense then
        Quantity := 65535
      else Quantity := Game.Campaign.Leadership div CreatureDefinitions[Rows].Defense;

      if Quantity = 0 then Quantity := 10;
      Caption := CreatureDefinitions[Rows].Name + JoinOfferSuffix;
      DialogText(false, 0, 2, Caption);
      DialogText(false, DialogCenter, DialogFooter, AcceptTroopsPrompt);
      Game.Runtime.LastScan := ReadScanCode;
      Game.Campaign.Map[Game.Campaign.Island, Game.World.GenerationX, Game.World.GenerationY] := 0;

      if Game.Runtime.LastScan = 21 then
      begin
        for I := 0 to 9 do if Game.Campaign.Army[I].Species = Rows then goto Existing;

        for I := 0 to 9 do if Game.Campaign.Army[I].Species = 100 then goto Empty;
        ShowNotice(6);
        Exit;
Empty:
        Game.Campaign.Flags.ArmyAvailable := true;
        Game.Campaign.Army[I].Species := Rows;
        Game.Campaign.Army[I].Count := Quantity;

        if I < 5 then
        begin
          LoadCreatureArt(Rows);
          CopyRecord(0, I, 8640, Game.Runtime.PictureBanks[11], Game.Runtime.PictureBanks[10]);
        end;

        Exit;
Existing:
        if Quantity > 65535 - Game.Campaign.Army[I].Count then
          Quantity := 65535 - Game.Campaign.Army[I].Count;
        Inc(Game.Campaign.Army[I].Count, Quantity);
      end;
    end
    else if Rows = 0 then DialogMessage(EmptyArmyCaption);
  end
  else ArmyReport := false;
end;

procedure DrawIslandName(Island, X, Y: byte; OnMap: boolean);

const
  Name1 = 'РAВНОЛЕСЬЕ';
  Name2 = 'ЗАБОЛОТИЯ';
  Name3 = 'ТАЙГАНИЯ';
  Name4 = 'АЛЬПИЯ';
  Name5 = 'CАХАРИЯ';

  procedure PutName(Text: string);
  begin
    if OnMap then DrawText(false, X, Y, Text)
    else DialogText(false, X, Y, Text);
  end;

begin
  case Island of
    1: PutName(Name1);
    2: PutName(Name2);
    3: PutName(Name3);
    4: PutName(Name4);
    5: PutName(Name5);
  end;
end;
end.
