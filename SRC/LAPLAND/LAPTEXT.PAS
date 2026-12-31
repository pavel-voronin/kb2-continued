unit LapText;
{$G+,R-,S-,I+,A+}

interface

const
  LapTownName = 'Звонцы';
  LapCastleName = 'Полночь';
  LapCaption = 'ЛАПЛАНДИЯ';
  LapDestination = '7) Лапландия';
  LapDefeatLine = 'Вы проиграли в этой битве и оказались у Звонцов.';

procedure VisitSnowStone;
procedure ReadWish(Number: byte);
procedure LapChallenge;
procedure LapPeace;
procedure LapPetition;
procedure LapVictory;

implementation

uses KBState, KBGfx, KBUI, KBInput, KBFiles, LapState, LapGfx, LapLight;

procedure Line(Row: byte; const S: string);
begin
  DialogText(false, DialogCenter, Row, S)
end;

procedure Accept;
begin
  HeaderPrompt(6);
  Game.Runtime.LastScan := ReadScanCode;
  Game.Runtime.LastScan := 48;
  HeaderPrompt(0)
end;

procedure VisitSnowStone;
begin
  if Lap^.HasChart then LapDialog(3, 4)
  else LapDialog(0, 7);
  if not Lap^.HasChart then
  begin
    Lap^.HasChart := true;
    Line(0, 'Карта новогодней звезды');
    Line(2, 'Барон Стужа украл звезду с главной елки Лапландии');
    Line(3, 'и спрятал ее в замке Полночь.');
    Line(4, 'Без звезды Новый год не наступит!');
    Line(6, 'Жители Лапландии прислали Вам карту.');
    Line(7, 'На корабле нажмите "N" и выберите Лапландию.')
  end
  else if LapWon then
  begin
    Line(3, 'Звезда снова сияет над Лапландией!');
    Line(4, 'С Новым годом, Спаситель Нового Года!')
  end
  else
  begin
    Line(3, 'В Звонцах ждут Вас, Рыцарь!');
    Line(4, 'Барон Стужа прячет звезду в замке Полночь.')
  end;
  Accept
end;

procedure ReadWish(Number: byte);
begin
  LapDialog(3, 4 + Ord(Number = 3));
  case Number of
    1: begin
      Line(3, 'Я хотел загадать на Новый год новые санки.');
      Line(4, 'А теперь хочу, чтобы Новый год все-таки наступил.')
    end;
    2: begin
      Line(3, 'Пусть в новом году отец вернется из плавания.');
      Line(4, 'Зажгись, звезда! Покажи ему дорогу домой!')
    end;
    3: begin
      Line(3, 'В новом году я хочу стать звонарем.');
      Line(4, 'Рыцарь, верни нам полночь!');
      Line(5, 'Я разбужу всю Лапландию!')
    end
  end;
  Accept
end;

procedure LapPetition;
begin
  DialogBegin(DialogMin);
  if LapWon then
  begin
    Line(3, 'Спасибо, Рыцарь!');
    Line(4, 'Вы вернули нам Новый год!')
  end
  else
  begin
    Line(3, 'Рыцарь, спасите нас!');
    Line(4, 'Барон Стужа похитил новогоднюю звезду.');
    Line(5, 'Верните ее, пока не стало слишком поздно!')
  end;
  Accept
end;

procedure LapChallenge;
begin
  LapDialog(0, 5);
  Line(0, 'Замок Полночь');
  Line(2, 'Барон Стужа');
  Line(3, 'Пока звезда у меня, Новый год не наступит!');
  Ask(5, 'Штурмовать замок? (Y-да/N-нет)')
end;

procedure LapPeace;
begin
  LapDialog(0, 3);
  Line(0, 'Замок Полночь');
  Line(2, 'Над башней сияет новогодняя звезда.');
  Line(3, 'Люди ликуют. Вы - молодец!');
  Accept
end;

procedure LapVictory;
var
  Page: word;
  Kept: boolean;

  procedure Center(Y: word; const S: string);
  begin
    DrawColorText((80 - Length(S)) div 2, Y, $1F, S)
  end;

begin
  Page := Game.Runtime.PicturePage;
  Game.Runtime.PicturePage := BackPage;
  Game.Runtime.PictureFileName := 'LAPWIN.PIC';
  Kept := LoadLapScreen;
  if not Kept then LoadScreenPicture;
  DrawScreenFrame;
  DrawText(false, 2, 8, 'Esc-выход');
  Center(316, 'Новый год спасен!');
  Center(326, 'От Равнолесья до Сахарии зажглись праздничные елки.');
  Center(336, 'С Новым годом, Рыцарь!');
  SetVideoPage(1);
  AwaitVictoryKey;
  SetVideoPage(0);
  Game.Runtime.PicturePage := Page;
  Game.Runtime.TownPictureLoaded := false;
  if not Kept then LoadResourceFile(Game.Runtime.PictureBanks[4], Game.Runtime.IslandPictureFileName)
end;

end.
