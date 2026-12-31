unit KBStart;
{$G+,R-,S-,I+,A+}

interface

procedure InitializeRuntime;
procedure LoadTitle;
procedure LoadGameArtwork;
procedure StartupMenu;

implementation

uses {$IFDEF LAPLAND}
    LapState, LapFlake,
    {$ENDIF}KBInit, KBLpt, KBGen, KBRandom, Dos, KBState, KBTables, KBFiles, KBGfx, KBInput, KBSave, KBUI;

procedure InitializeRuntime;
begin
  InitializeLegacyState;
  InitializePrinter;
  RandomizeGame;
  Game.Runtime.FontPointer := @Game.Runtime.Font;
  Game.Runtime.DataFileName := 'KB2.DAT';
  Game.Runtime.FontFileName := 'KB2.FNT';
  Game.Runtime.MoneyFileName := 'MONEY.PIC';
  Game.Runtime.WorldMapRedraw := 0;
  Game.Runtime.TownPictureLoaded := true;
  Game.Runtime.WorkerRestockPhase := true;
  Game.Runtime.RegrowthPosition.X := 100;
  Game.Runtime.RegrowthCountdown := 0;
end;

procedure LoadTitle;
begin
  Game.Runtime.PicturePage := BackPage;
  SetVideoPage(0);
  Game.Runtime.PictureFileName := 'TITL.PIC';
  LoadScreenPicture;
  Game.Runtime.PicturePage := 0;
  SetVideoPage(1);
  LoadScreenPicture;
  Game.Runtime.PicturePage := BackPage;
  LoadResourceFile(Game.Runtime.FontPointer, Game.Runtime.FontFileName);
  LoadResourceFile(Game.Runtime.PictureBanks[12], Game.Runtime.MoneyFileName);
end;

procedure LoadGameArtwork;
begin
  LoadResourceFile(Game.Runtime.PictureBanks[0], Game.Runtime.SubjectOneFileName);
  LoadResourceFile(Game.Runtime.PictureBanks[1], Game.Runtime.SubjectTwoFileName);
  LoadResourceFile(Game.Runtime.PictureBanks[2], Game.Runtime.BattlePictureFileName);
  LoadResourceFile(Game.Runtime.PictureBanks[3], Game.Runtime.WaterPictureFileName);
  LoadResourceFile(Game.Runtime.PictureBanks[4], Game.Runtime.IslandPictureFileName);
  LoadResourceFile(Game.Runtime.PictureBanks[5], Game.Runtime.ChartPictureFileName);
  LoadResourceFile(Game.Runtime.PictureBanks[13], Game.Runtime.EnemyPictureFileName);
  CopyRecord(14, 0, 2880, Game.Runtime.PictureBanks[0], Game.Runtime.PictureBanks[14]);
  Game.Runtime.CalmArmyPicture := Game.Runtime.PictureBanks[13];
  asm
    lea bx, Game.Runtime.CalmArmyPicture
    mov ax, [bx]
    add ax, 2880
    mov [bx], ax
  end;
end;

procedure StartupMenu;
label
  MenuAgain, Finished;

var
  FirstChoice, MenuChoice, I: byte;
  SaveFileSearch: SearchRec;
  SaveFileNames: array[0..9] of string[12];
  SaveFileCount: byte;
  {$IFDEF LAPLAND}SnowStarted: boolean;{$ENDIF}

procedure ResetMenuPage;
begin
  SetVideoPage(0);
  Game.Runtime.PictureFileName := 'TOWN.PIC';
  LoadScreenPicture;
  Game.Runtime.PicturePage := 0;
end;

procedure DrawStartupMenu;
var
  I: byte;

begin
  ClearRectangle(504, 23, 632, 152);
  DrawLine(504, 23, 504, 152, 8);
  DrawLine(505, 23, 505, 152, 15);
  if FirstChoice = 1 then DrawDisabledText(65, 70, MainMenu[0]);
  for I := FirstChoice to 2 do
    if I <> MenuChoice then DrawText(false, 65, I * 10 + 70, MainMenu[I]);
  DrawText(false, 2, 8, 'Выбеpите ваpиант загpузки игpы и нажмите "Enter"');
end;

function NewGame: boolean;
var
  MenuChoice, I: byte;

begin
  NewGame := false;
  MenuChoice := 0;
  DrawText(false, 2, 8, 'Выбеpите уpовень сложности игpы                 ');

  for I := 1 to 3 do DrawText(false, 65, I * 10 + 60, Difficulties[I]);
  repeat
    PictureChoice(MenuChoice, 0, 3, 65, 6, Difficulties[MenuChoice]);
    if Game.Runtime.LastScan = 1 then Exit;
  until Game.Runtime.LastScan = 28;
  NewGame := true;
  ResetMenuPage;
  DrawText(false, 2, 8, 'Подождите пожалуйста, подготавливается новая игpа.');
  PrepareCampaign(MenuChoice);
  GenerateWorld(MenuChoice);
  PlaceInitialHero(MenuChoice);
  {$IFDEF LAPLAND}ResetLap;{$ENDIF}
  PrepareSave;
  if not WriteCampaign(false) then ShowNotice(25);
end;

procedure EnumerateFiles;
label
  Finished;

var
  UnknownLocal: byte;

begin
  FindFirst('*.KB2', 63, SaveFileSearch);
  if DosError = 2 then
  begin
    SaveFileCount := 100;
    goto Finished
  end
  else
  begin
  SaveFileNames[0] := SaveFileSearch.Name;
  SaveFileCount := 0;

  repeat
    Inc(SaveFileCount);
    FindNext(SaveFileSearch);
    SaveFileNames[SaveFileCount] := SaveFileSearch.Name;
  until (SaveFileCount = 9) or (DosError = 18);

  if DosError = 18 then Dec(SaveFileCount);
  end;

Finished:
end;

procedure TrimFileNames;
var
  J: byte;

begin
  for J := 0 to SaveFileCount do SaveFileNames[J] := Copy(SaveFileNames[J], 1, Pos('.', SaveFileNames[J]) - 1);
end;

procedure DrawFileNames;
var
  J: byte;

begin
  for J := 0 to 2 do DrawText(false, 65, J * 10 + 70, '            ');
  for J := 0 to SaveFileCount do DrawText(false, 68, J * 10 + 40, SaveFileNames[J]);
end;

function LoadNamedGame: boolean;
label
  Finished;

begin
  DrawText(false, 2, 8, 'Выбеpите имя файла и нажмите  "Enter"           ');
  EnumerateFiles;

  if SaveFileCount < 100 then TrimFileNames
  else
  begin
    LoadNamedGame := false;
    goto Finished
  end;

  DrawFileNames;
  MenuChoice := 0;
  LoadNamedGame := true;

  repeat
    PictureChoice(MenuChoice, 0, SaveFileCount, 68, 4, SaveFileNames[MenuChoice]);
  until Game.Runtime.LastScan = 28;
  ResetMenuPage;
  Game.Runtime.DataFileName := SaveFileNames[MenuChoice] + '.KB2';
  ReadCampaign;
  if not Game.Runtime.HeroOnShip then
  begin
    Game.Campaign.Flags.Heading := true;
    Game.Campaign.ShipHeading := 1;
  end;
  Game.Runtime.DataFileName := 'KB2.DAT';
  if not WriteCampaign(false) then ShowNotice(25);
Finished:
end;

begin
  FindFirst(Game.Runtime.DataFileName, $27, SaveFileSearch);
  if DosError = 0 then FirstChoice := 0 else FirstChoice := 1;
  MenuChoice := FirstChoice;
  for I := 0 to 9 do SaveFileNames[I] := '';
  {$IFDEF LAPLAND}SnowStarted := false;{$ENDIF}
MenuAgain:
  {$IFDEF LAPLAND}
  if SnowStarted then LoadTitle;
  BeginSnow;
  SnowStarted := true;
  {$ENDIF}
  DrawStartupMenu;

  repeat
    PictureChoice(MenuChoice, FirstChoice, 2, 65, 7, MainMenu[MenuChoice]);
  until Game.Runtime.LastScan = 28;
  {$IFDEF LAPLAND}EndSnow;{$ENDIF}

  case MenuChoice of
    0: begin
      ResetMenuPage;
      ReadCampaign
    end;

    1: if not NewGame then goto MenuAgain;
    2: if LoadNamedGame then goto Finished
    else goto MenuAgain;
  end;

Finished:
end;

end.
