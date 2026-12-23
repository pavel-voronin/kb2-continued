unit KBSaveUI;
{$G+,R-,S-,I+,A+}

interface

function NamedSaveFailed: boolean;

implementation

uses KBSave, KBUI, KBGfx, KBInput, KBState;

function NamedSaveFailed: boolean;
var
  PreviousFileName: string[12];

begin
  DialogBegin(DialogMin);
  DialogText(false, DialogCenter, 2, 'Введите имя файла (8 символов):');
  NamedSaveFailed := false;
  PreviousFileName := Game.Runtime.DataFileName;
  Game.Runtime.DataFileName := DialogInput(DialogCenter, DialogMiddle, 8, false);

  if (Game.Runtime.LastScan = 27) or (Game.Runtime.DataFileName = '') then
  begin
  end
  else
  begin
    Game.Runtime.DataFileName := Game.Runtime.DataFileName + '.KB2';
    PrepareSave;
    if not WriteCampaign(true) then
    begin
      Game.Runtime.DataFileName := PreviousFileName;
      ShowNotice(25);
      NamedSaveFailed := true;
    end;
  end;
end;
end.
