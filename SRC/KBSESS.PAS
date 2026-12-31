unit KBSess;
{$G+,R-,S-,I+,A+}

interface

procedure SetGraphicsMode(GameMode: byte);

procedure RestoreControls;
procedure RedrawControls;

procedure VictoryReport(Slot, Kind: byte);

procedure DefeatReport;

procedure CleanupGame;

procedure GameOver;

implementation

uses {$IFDEF LAPLAND}
    LapState, LapText, LapWorld,
    {$ENDIF}KBMotion, KBHud, KBFiles, KBArt, KBUI, KBInput, KBGfx, KBAdvent, KBSound, Crt, KBState;

procedure SetGraphicsMode(GameMode: byte);
var
  Slot: byte;
begin
  for Slot := PanelSlot to VideoSlots do FreeVideo(Slot);
  if GameMode <> 0 then
    asm
      mov ax, 16;
      int 10h
    end
  else
    asm
      mov ax, 2;
      int 10h
    end;
end;

procedure DrawControls(Redraw: boolean);
var
  I, Color: byte;
begin
  Game.Runtime.PicturePage := 0;
  PanelCovered := 0;
  ClearRectangle(0, 0, 640, 349);
  DrawScreenFrame;
  for I := 0 to 7 do
  begin
    if I in [3, 4] then Color := 15 else Color := 7;
    DrawLine(520 + I, 17, 520 + I, 347, Color);
  end;

  Game.Runtime.PicturePage := PanelOrigin;
  if Game.Campaign.ContractIsland >= 6 then
  begin
    ClearPicturePlanes(1822, 6);
    DrawPicturePlanes(1822, 17, 9);
  end
  else DrawPictureTile(1822, 17);

  if Game.Campaign.Flags.SiegeEngineOwned then DrawPictureTile(6622, 16)
  else
  begin
    ClearPicturePlanes(6622, 7);
    DrawPicturePlanes(6622, 16, 8);
  end;

  Game.Runtime.PicturePage := FieldOrigin;
  HeaderPrompt(0);
  if Redraw then DrawMagic else RefreshMagic;
  RefreshMapParts;
  RefreshGold;
  DrawTime;
end;

procedure RestoreControls;
begin
  DrawControls(false);
end;

procedure RedrawControls;
begin
  DrawControls(true);
end;

procedure VictoryReport(Slot, Kind: byte);
begin
  {$IFDEF LAPLAND}if InLapland then LapDialog(0, 5) else{$ENDIF}
  DialogBegin(DialogMin);
  DialogTitle('П О Б Е Д А !');

  if Kind = 2 then Game.Runtime.AuthorityChange := Random(Game.Runtime.BattleValue div 500) +
    Game.Runtime.BattleValue div 1000
  else Game.Runtime.AuthorityChange := Random(Game.Runtime.BattleValue div 500);
  Str(Game.Runtime.BattleValue, Game.Runtime.TextBuffer);
  Game.Runtime.TextBuffer := Game.Runtime.TextBuffer + '$';
  DialogValue(3, 'B этой битве Вы заpаботали:', Game.Runtime.TextBuffer);
  Str(Game.Runtime.AuthorityChange, Game.Runtime.TextBuffer);
  DialogValue(5, 'Bаш автоpитет повысился на:', Game.Runtime.TextBuffer);
  Inc(Game.Campaign.Gold, Game.Runtime.BattleValue);
  Inc(Game.Campaign.Leadership, Game.Runtime.AuthorityChange);

  if Kind = 5 then RemoveWanderingArmy(Game.Campaign.Island, Slot);

  {$IFDEF LAPLAND}if not LapAssault then {$ENDIF}PlayCue(0);
  Game.Runtime.LastScan := ReadScanCode;
end;

procedure DefeatReport;
var
  UnknownLocal: word;

begin
  Game.Campaign.Flags.ArmyAvailable := false;
  {$IFDEF LAPLAND}if InLapland then LapDialog(0, 5) else{$ENDIF}
  DialogBegin(DialogMin);
  DialogTitle('П О Р А Ж Е Н И Е !');
{$IFDEF LAPLAND}
  if InLapland then
  begin
    DialogText(false, DialogCenter, 3, LapDefeatLine);
    LapLanding;
  end
  else begin
{$ENDIF}
  DialogText(false, DialogCenter, 3, 'Вы пpоигpали в этой битве. И пpотивник загнал Вас неизвестно куда.');
  EncounterLanding;

  if Game.Campaign.Flags.ShipOwned then AbandonShip;
  RandomHeroLanding;
{$IFDEF LAPLAND}
  end;
{$ENDIF}
  Game.Runtime.AuthorityChange := Random(Game.Runtime.BattleValue div 400);
  Game.Campaign.EnemyGrace := 40;
  Str(Game.Runtime.AuthorityChange, Game.Runtime.TextBuffer);
  DialogValue(5, 'Bаш автоpитет уменьшился на:', Game.Runtime.TextBuffer);
  CopyRecord(0, 5, 2880, Game.Runtime.CalmArmyPicture, Game.Runtime.PictureBanks[0]);

  if Game.Runtime.AuthorityChange < Game.Campaign.Leadership then Game.Campaign.Leadership :=
    Game.Campaign.Leadership - Game.Runtime.AuthorityChange
  else Game.Campaign.Leadership := 10;
  Game.Campaign.Flags.SiegeEngineOwned := false;
  PlayCue(7);
  Game.Runtime.LastScan := ReadScanCode;
end;

procedure CleanupGame;
begin
  SetGraphicsMode(0);
  ReleaseArtwork;
end;

procedure GameOver;
begin
  Game.Runtime.PicturePage := BackPage;
  Game.Runtime.PictureFileName := 'YOULOSE.PIC';
  LoadScreenPicture;
  SetVideoPage(1);
  Game.Runtime.LastScan := ReadScanCode;
  SetVideoPage(0);
  CleanupGame;
  Halt;
end;

begin
end.
