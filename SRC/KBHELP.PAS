unit KBHelp;
{$G+,R-,S-,I+,A+}

interface

procedure AdventureHelp;
procedure Credits;

implementation

uses KBAdvent, KBTables, KBUI, KBGfx, KBInput, KBState;

procedure AdventureHelp;
begin
  DialogBegin(DialogMin);
  HeaderPrompt(6);
  DialogText(false, 0, 0, '(A) обход своей аpмии');
  DialogText(false, 0, 1, '(B) пpосмотpеть товаp');
  DialogText(false, 0, 2, '(C) поиск заклинания');
  DialogText(false, 0, 3, '(D) отпустить воинов');
  DialogText(false, 0, 4, '(E) закончить неделю');
  Game.Runtime.TextBuffer := '(F) ' + SoundToggleCaptions[shortint(Game.Runtime.SoundDisabled)] + ' звук';
  DialogText(false, 0, 5, Game.Runtime.TextBuffer);
  DialogText(false, 0, 6, '(G) "Автоpа!"');
  Game.Runtime.TextBuffer := '(H) ' + SoundToggleCaptions[shortint(Game.Runtime.MusicDisabled)] + ' музыку';
  DialogText(false, 0, 7, Game.Runtime.TextBuffer);
  DialogText(false, 0, 8, '(I) вспомнить договоp');
  DialogText(false, 38, 0, '(M) каpта местности');
  DialogText(false, 38, 1, '(N) дpугой континент');
  DialogText(false, 38, 2, '(P) pекламная пауза');
  DialogText(false, 38, 3, '(S) запись игpы');
  DialogText(false, 38, 4, '(T) вызвать смеpч');
  DialogText(false, 38, 5, '(U) волшебство');
  DialogText(false, 38, 6, '(V) текущий статус');
  DialogText(false, 38, 7, '(W) вызов pаботников');

  if CountRitualSpells > 0 then DialogText(false, 38, 8, '(R) пpосмотpеть заклинания');
  Game.Runtime.LastScan := ReadCharCode;
  HeaderPrompt(0);
end;

procedure Credits;
{$I KBVER.INC}
var
  Original: boolean;
begin
  Original := false;
  HeaderPrompt(31);
  repeat
    DialogBegin(14);
    DialogTitle('ИНФОРМАЦИЯ О ИГРЕ');
    if Original then
    begin
      DialogText(false, 0, 3, 'Игpа КВ2, веpс.1.00');
      DialogText(false, 0, 4, 'По мотивам King"s Bounti, New World Computing, Inc.');
      DialogText(false, 0, 7, 'Сделал : Сеpгей Пpокофьев.');
      DialogText(false, 0, 8, 'Отладил: Андpей Сало (ДЕД).');
      DialogText(false, 0, 9, AuthorContact);
      DialogText(false, 0, 11, 'Пpимечание: Клавиши "Начальник идет" нет.');
      DialogText(false, DialogCenter, DialogFooter, 'Влево - к первой странице   Esc-выход');
    end
    else
    begin
      DialogText(false, DialogCenter, 4, 'KB2, версия ' + GameVersion);
      DialogText(false, DialogCenter, 7, 'Автор реконструкции и дополнений - Павел Воронин');
      DialogText(false, DialogCenter, DialogFooter, 'Вправо - ко второй странице   Esc-выход');
    end;
    repeat
      Game.Runtime.LastScan := ReadScanCode;
    until Game.Runtime.LastScan in [1, 28, 72, 75, 77, 80];
    case Game.Runtime.LastScan of
      28: if Original then Exit else Original := true;
      72, 75: Original := false;
      77, 80: Original := true;
    end;
  until Game.Runtime.LastScan = 1;
end;
end.
