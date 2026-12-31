unit KBUI;
{$G+,R-,S-,I+,A+}

interface

const
  ArmyCaption = #129#142#133#130#142#137#32#144#128#145#151#133#146;
  DialogMin = 9;
  DialogCenter = 255;
  DialogMiddle = 254;
  DialogFooter = 253;
  MenuCancel = 1;
  MenuTab = 2;
  MenuScan = 4;
  MenuOnce = 8;
  MenuTreasure = 128;

procedure ArmyItem(Peer: boolean; Number, Row: byte; const Text: string);
procedure ArmyStack(Peer: boolean; Number, Row: byte; const Text: string; Count: word);
function ArmyChoice(Peer: boolean; Row: byte): byte;
procedure Ask(Row: byte; const Question: string);

procedure DialogBegin(Rows: byte);
{$IFDEF LAPLAND}procedure LapDialog(First, Last: byte);{$ENDIF}
procedure DialogClose;
procedure DialogText(Selected: boolean; Column, Row: byte; const Text: string);
procedure DrawMarkedText(X: byte; Y: word; const Text: string);
procedure DialogMarkedText(Column, Row: byte; const Text: string);
procedure DialogTitle(const Text: string);
procedure DialogMessage(const Text: string);
procedure DialogValue(Row: byte; const Caption, Value: string);
function DialogInput(Column, Row, Limit: byte; Numeric: boolean): string;
procedure MenuItem(Number: byte; Enabled: boolean; const Text: string);
procedure PictureChoice(var Cursor: byte; First, Last, Column, Row: byte; const Text: string);
procedure MenuBrowse(var Cursor: byte; Last, Width: byte; const Text: string);
procedure MenuMove(var Cursor: byte; First, Last, Step: byte);
procedure MenuSpan(Column, Width: byte);
function MenuSelect(First, Last, Row, Options: byte): byte;

procedure DrawDialog(X1, Y1, X2, Y2: word);
procedure DrawTime;
procedure HeaderPrompt(Prompt: byte);
procedure ShowNotice(Notice: byte);
procedure DrawArmyCaption(SelectPeer: boolean; Row: word; const PeerCaption: string);

implementation

uses KBState, KBGfx, KBTables, KBInput, Crt, KBHud, KBSess, KBSound{$IFDEF LAPLAND}, LapState, LapFlake{$ENDIF};

const
  DaysCaption = #132#72#136#58;
  WeeksCaption = #141#133#132#133#139#136#58;

procedure DrawDialog(X1, Y1, X2, Y2: word);
begin
  ClearRectangle(X1, Y1, X2, Y2);
  if (X1 = 8) and (X2 = 632) then
  begin
    X1 := 4;
    X2 := 635;
    DrawLine(6, Y1, 6, Y2, 0);
    DrawLine(7, Y1, 7, Y2, 0);
    DrawLine(632, Y1, 632, Y2, 0);
  end;
  { The EGA clear loop writes whole words. Cover an odd last column. }
  if (X2 - X1) and 15 = 8 then ClearRectangle(X2 - 16, Y1, X2, Y2);
  DrawLine(X1, Y1, X2 - 1, Y1, 15);
  DrawLine(X1, Y2, X2 - 1, Y2, 15);
  DrawLine(X1, Y1, X1, Y2, 15);
  DrawLine(X2 - 1, Y1, X2 - 1, Y2, 15);
  DrawLine(X1 + 1, Y1 + 1, X2 - 2, Y1 + 1, 7);
  DrawLine(X1 + 1, Y2 - 1, X2 - 2, Y2 - 1, 7);
  DrawLine(X1 + 1, Y1 + 1, X1 + 1, Y2 - 1, 7);
  DrawLine(X2 - 2, Y1 + 1, X2 - 2, Y2 - 1, 7);
end;

const
  DialogRows: byte = DialogMin;
  {$IFDEF LAPLAND}DialogExact = 128;{$ENDIF}
  EgaDigits: string[16] = '0123456789ABCDEF';
  DialogWidth = 78;
  TextWidth = DialogWidth - 2;
  DialogY: word = 256;
  MenuDisabled: word = 0;
  MenuLast: byte = 0;
  MenuQuestion = 16;
  MenuLeft = 32;
  MenuRight = 64;
  MenuColumns = MenuLeft + MenuRight;
  MenuRow: byte = 1;
  MenuColumn: byte = 0;
  MenuWidth: byte = 0;
  ArmyColumn: array[boolean] of byte = (1, 40);
  ArmyMask: array[boolean] of byte = (0, 0);


  PanelGold: longint = 0;
  PanelParts: byte = 0;

var
  RowEnd: array[0..33] of byte;
  AnswerColumn: array[1..2] of byte;

procedure DialogClose;
var
  Rebuild: boolean;
  Skip: byte;
begin
  if PanelCovered > 12 then RedrawControls
  else if PanelCovered <> 0 then
  begin
    Game.Runtime.PicturePage := 0;
    Rebuild := (PanelGold <> Game.Campaign.Gold) or
      (PanelParts <> Game.Campaign.MapParts);
    if not Rebuild then
    begin
      { Dialog top is 312 - 8 * rows. Restore the whole animated
        gold icon when it may have changed above the dialog. }
      Skip := 0;
      if PanelGold <= 999999 then Skip := 100 - 8 * PanelCovered;
      Rebuild := not CopyVideo(PanelSlot, false, Skip);
    end;
    if Rebuild then
    begin
      ClearRectangle(616, 216, 632, 345);
      ClearRectangle(528, 332, 624, 345);
      DrawLine(633, 216, 633, 345, 0);
      DrawLine(634, 216, 634, 345, 0);
      { Row 215 is above the tallest partial overlay. Copy its divider
        byte to all four EGA planes through the write mode 1 latches. }
      asm
        mov ax, $a000
        mov es, ax
        mov dx, $3c4
        mov ax, $0f02
        out dx, ax
        mov dx, $3ce
        mov ax, $0105
        out dx, ax
        mov di, 215 * 80 + 65
        mov al, es:[di]
        mov cx, 130
      @Divider:
        add di, 80
        mov es:[di], al
        loop @Divider
        mov ax, 5
        out dx, ax
      end;
      RefreshGold;
      RefreshMapParts;
      PanelGold := Game.Campaign.Gold;
      PanelParts := Game.Campaign.MapParts;
      SaveVideo(PanelSlot, 212 * 80 + 65, 15, 134);
    end;
    PanelCovered := 0;
  end;
end;

procedure DialogBegin(Rows: byte);
var
  Page, Bottom, Padding: word;
begin
  Page := Game.Runtime.PicturePage;
  {$IFDEF LAPLAND}
  if Rows and DialogExact <> 0 then Dec(Rows, DialogExact) else
  {$ENDIF}
  if Rows < DialogMin then Rows := DialogMin;
  if Rows > 34 then Rows := 34;
  DialogRows := Rows;
  MenuDisabled := 0;
  MenuLast := 0;
  MenuColumn := 0;
  MenuWidth := 0;
  FillChar(RowEnd, SizeOf(RowEnd), 0);
  FillChar(ArmyMask, SizeOf(ArmyMask), 0);
  MenuRow := 1;
  Bottom := 345;
  { Keep the town border fixed when a submenu replaces the eighth item. }
  if (Page = BackPage) and (Rows = DialogMin) then Padding := 20
  else Padding := 16;
  if (Page = FieldOrigin) and (Rows > PanelCovered) then PanelCovered := Rows;
  DialogY := Bottom - 1 - Padding - Rows * 8;
  Game.Runtime.PicturePage := Page and BackPage;
  DrawDialog(8, DialogY - Padding, (DialogWidth + 1) * 8, Bottom);
  Game.Runtime.PicturePage := Page;
end;

{$IFDEF LAPLAND}
{ Keep the original line numbers when removing unused rows at either end. }
procedure LapDialog(First, Last: byte);
begin
  DialogBegin(DialogExact + Last - First + 1);
  Dec(DialogY, First * 8);
  DialogRows := Last + 1
end;
{$ENDIF}

function FitDialog(var Column, Row: byte; N: byte): byte;
begin
  if Row = DialogFooter then Row := DialogRows - 1
  else if Row = DialogMiddle then Row := DialogRows shr 1;
  if Column = DialogCenter then
    if N < TextWidth then Column := (TextWidth - N) shr 1
    else Column := 0;
  if (N = 0) or (Row >= DialogRows) or (Column >= TextWidth) then N := 0
  else
  begin
    if N > TextWidth - Column then N := TextWidth - Column;
    if Column + N > RowEnd[Row] then RowEnd[Row] := Column + N;
  end;
  FitDialog := N;
end;

procedure DialogText(Selected: boolean; Column, Row: byte; const Text: string);
var
  Page: word;
  N: byte;
begin
  N := FitDialog(Column, Row, Length(Text));
  if N = 0 then Exit;
  Page := Game.Runtime.PicturePage;
  Game.Runtime.PicturePage := Page and BackPage;
  if N < Length(Text) then DrawText(Selected, Column + 2, DialogY + Row * 8, Copy(Text, 1, N))
  else DrawText(Selected, Column + 2, DialogY + Row * 8, Text);
  Game.Runtime.PicturePage := Page;
end;

procedure RenderMarked(Dialog: boolean; Column: byte; Row: word; const Text: string);
var
  Plain: string[80];
  Colors: array[1..80] of byte;
  I, Page: word;
  Attribute, Code, First, N, Width, Line: byte;
  Marker, Next: char;
begin
  if Dialog then Width := TextWidth else Width := 80;
  if (Column >= Width) and not (Dialog and (Column = DialogCenter)) then Exit;
  if (Pos('~', Text) = 0) and (Pos('^', Text) = 0) then
  begin
    if Dialog then DialogText(false, Column, Row, Text)
    else if Text <> '' then DrawText(false, Column, Row, Copy(Text, 1, Width - Column));
    Exit;
  end;

  { ~ ink, ^ background, - resets one component, ~! resets both.
    Double either marker to print it. Unknown sequences stay literal. }
  Attribute := $0F;
  N := 0;
  I := 1;
  while (I <= Length(Text)) and (N < Width) do
  begin
    Marker := Text[I];
    Inc(I);
    if (Marker in ['~', '^']) and (I <= Length(Text)) then
    begin
      Next := Text[I];
      Code := Pos(UpCase(Next), EgaDigits);
      if (Code <> 0) or (Next = '-') or ((Marker = '~') and (Next = '!')) then
      begin
        if Next = '!' then Attribute := $0F
        else if Marker = '~' then
        begin
          if Next = '-' then Code := 16;
          Attribute := (Attribute and $F0) or (Code - 1);
        end
        else
        begin
          if Next = '-' then Code := 1;
          Attribute := (Attribute and $0F) or ((Code - 1) shl 4);
        end;
        Inc(I);
        Marker := #0;
      end
      else if Next = Marker then Inc(I);
    end;
    if Marker <> #0 then
    begin
      Inc(N);
      Plain[N] := Marker;
      Colors[N] := Attribute;
    end;
  end;
  if N = 0 then Exit;
  Page := Game.Runtime.PicturePage;
  if Dialog then
  begin
    Line := Row;
    N := FitDialog(Column, Line, N);
    if N = 0 then Exit;
    Game.Runtime.PicturePage := Page and BackPage;
    Inc(Column, 2);
    Row := DialogY + Line * 8;
  end
  else if N > Width - Column then N := Width - Column;
  Plain[0] := Chr(N);
  I := 1;
  while I <= N do
  begin
    First := I;
    repeat Inc(I) until (I > N) or (Colors[I] <> Colors[First]);
    if Row = 8 then DrawHeader(Column, First - 1, Colors[First], Copy(Plain, First, I - First))
    else DrawColorText(Column + First - 1, Row, Colors[First], Copy(Plain, First, I - First));
  end;
  Game.Runtime.PicturePage := Page;
end;

procedure DrawMarkedText(X: byte; Y: word; const Text: string);
begin
  RenderMarked(false, X, Y, Text);
end;

procedure DialogMarkedText(Column, Row: byte; const Text: string);
begin
  RenderMarked(true, Column, Row, Text);
end;

procedure DialogTitle(const Text: string);
begin
  DialogText(false, DialogCenter, 0, Text);
end;

procedure DialogMessage(const Text: string);
begin
  DialogText(false, DialogCenter, DialogMiddle, Text);
end;

procedure DialogValue(Row: byte; const Caption, Value: string);
begin
  DialogText(false, DialogCenter, Row, Caption + ' ' + Value);
end;

function DialogInput(Column, Row, Limit: byte; Numeric: boolean): string;
var
  Text: string[12];
begin
  if Column = DialogCenter then Column := (DialogWidth - 2 - Limit) shr 1;
  Text := '';
  repeat
    Game.Runtime.LastScan := ReadCharCode;
    if Game.Runtime.LastScan = 8 then
    begin
      if Text <> '' then
      begin
        Dec(Text[0]);
        DialogText(false, Column + Length(Text), Row, ' ');
      end;
    end
    else if (Game.Runtime.LastScan >= 48) and (not Numeric or (Game.Runtime.LastScan <= 57)) then
    begin
      Text := Text + Chr(Game.Runtime.LastScan);
      DialogText(false, Column, Row, Text);
    end;
  until (Game.Runtime.LastScan in [13, 27]) or (Length(Text) >= Limit) or (Length(Text) = 12);
  DialogInput := Text;
end;

procedure MenuItem(Number: byte; Enabled: boolean; const Text: string);
var
  Page: word;
begin
  while MenuLast < Number do
  begin
    Inc(MenuLast);
    MenuDisabled := MenuDisabled or (1 shl MenuLast);
  end;
  if Enabled then
  begin
    MenuDisabled := MenuDisabled and not (1 shl Number);
    DialogText(false, 0, Number + 1, Text);
  end
  else
  begin
    MenuDisabled := MenuDisabled or (1 shl Number);
    if (Number + 1 >= DialogRows) or (Text = '') then Exit;
    Page := Game.Runtime.PicturePage;
    Game.Runtime.PicturePage := Page and BackPage;
    DrawDisabledText(2, DialogY + (Number + 1) * 8, Copy(Text, 1, DialogWidth - 2));
    Game.Runtime.PicturePage := Page;
  end;
end;

procedure ArmyItem(Peer: boolean; Number, Row: byte; const Text: string);
begin
  ArmyMask[Peer] := ArmyMask[Peer] or (1 shl Number);
  DialogMarkedText(ArmyColumn[Peer], Row, Text);
end;

procedure ArmyStack(Peer: boolean; Number, Row: byte; const Text: string; Count: word);
begin
  ArmyItem(Peer, Number, Row, Text);
  Str(Count, Game.Runtime.TextBuffer);
  DialogText(false, ArmyColumn[Peer] + 13, Row, Game.Runtime.TextBuffer);
end;

{ XOR each plane with its latch. Repeating this restores the original
  glyphs, including numbers and prices drawn in separate calls. }
procedure Highlight(Column, Row, Width: byte);
var
  Address: word;
begin
  if (Width = 0) or (Row >= DialogRows) or (Column >= DialogWidth - 2) then Exit;
  if Width > DialogWidth - 2 - Column then Width := DialogWidth - 2 - Column;
  Address := (Game.Runtime.PicturePage and BackPage) + (DialogY + Row * 8) * 80 + Column + 2;
  asm
    mov ax, $a000
    mov es, ax
    mov di, Address
    mov dx, $3c4
    mov ax, $0f02
    out dx, ax
    mov dx, $3ce
    mov ax, $1803
    out dx, ax
    mov ah, 8
    xor ch, ch
  @Line:
    push di
    mov cl, Width
  @Cell:
    mov al, es:[di]
    mov byte ptr es:[di], $ff
    inc di
    loop @Cell
    pop di
    add di, 80
    dec ah
    jnz @Line
    mov ax, 3
    out dx, ax
  end;
end;

{ A zero step wraps a list. In a grid clamp to the last row of a
  short column. The next move always starts at the actual selection. }
procedure MenuMove(var Cursor: byte; First, Last, Step: byte);
begin
  case Game.Runtime.LastScan of
    72: if Cursor > First then Dec(Cursor) else if Step = 0 then Cursor := Last;
    80: if Cursor < Last then Inc(Cursor) else if Step = 0 then Cursor := First;
    75: if Cursor >= First + Step then Dec(Cursor, Step);
    77: if (Step > 0) and (Cursor div Step < Last div Step) then
    begin
      Inc(Cursor, Step);
      if Cursor > Last then Cursor := Last;
    end;
  end;
end;

procedure MenuBrowse(var Cursor: byte; Last, Width: byte; const Text: string);
var
  Column, Row: byte;
begin
  Column := Cursor div DialogRows * Width;
  Row := Cursor mod DialogRows;
  Highlight(Column, Row, Length(Text));
  Game.Runtime.LastScan := ReadScanCode;
  Highlight(Column, Row, Length(Text));
  MenuMove(Cursor, 0, Last, DialogRows);
end;

{ The title picture has a ten-pixel line pitch. }
procedure PictureChoice(var Cursor: byte; First, Last, Column, Row: byte; const Text: string);
begin
  DrawText(true, Column, (Row + Cursor) * 10, Text);
  {$IFDEF LAPLAND}WaitInSnow;{$ENDIF}
  Game.Runtime.LastScan := ReadScanCode;
  DrawText(false, Column, (Row + Cursor) * 10, Text);
  MenuMove(Cursor, First, Last, 0);
end;

procedure MenuSpan(Column, Width: byte);
begin
  MenuColumn := Column;
  MenuWidth := Width;
end;

function MenuSelect(First, Last, Row, Options: byte): byte;
var
  Key, Cursor, Width, I: byte;
  Disabled: word;
  RawKey: boolean;

  procedure Mark(Item: byte);
  begin
    if Options and MenuQuestion <> 0 then
      Highlight(AnswerColumn[Item], Row, Item + 3)
    else if Options and MenuColumns <> 0 then
      Highlight(ArmyColumn[Options and MenuRight <> 0], Row + Item - 1, 19)
    else Highlight(MenuColumn, Row + Item - First, Width);
  end;

  procedure ReadChoice;
  begin
    RawKey := false;
    if Options and MenuScan <> 0 then Key := ReadScanCode
    else
    begin
      Key := Ord(ReadKey);
      if Key = 0 then Key := Ord(ReadKey)
      else if Key in [49..57] then Key := Key - 47
      else if Key = 27 then Key := 1
      else if Key = 9 then Key := 15
      else if Key = 13 then Key := 28
      else if Options and MenuOnce <> 0 then
      begin
        RawKey := true;
        Exit
      end
      else Key := 0;
    end;
    if Options and MenuQuestion <> 0 then
      case Key of
        75: if Cursor = 2 then Key := 72;
        77: if Cursor = 1 then Key := 80;
        15: Key := 80;
        21: Key := 2;
        49: Key := 3;
        2, 3: Key := 0;
      end;
  end;

  procedure MoveChoice;
  var
    Previous: byte;
  begin
    Previous := Cursor;
    repeat
      MenuMove(Cursor, First, Last, 0)
    until (Cursor = Previous) or (Disabled and (1 shl Cursor) = 0);
    if Cursor <> Previous then
    begin
      Mark(Previous);
      Mark(Cursor);
    end;
  end;

begin
  if (Last = 0) and (First = 1) then Last := MenuLast;
  Disabled := MenuDisabled;
  Cursor := First;
  Width := MenuWidth;
  if Options and MenuTab <> 0 then Cursor := MenuRow;
  if Options and MenuColumns <> 0 then
  begin
    Disabled := not ArmyMask[Options and MenuRight <> 0];
    while (Cursor > First) and (Disabled and (1 shl Cursor) <> 0) do Dec(Cursor);
  end
  else if Options and MenuQuestion <> 0 then Cursor := 1
  else if (Width = 0) and (Last >= First) then
    for I := Row to Row + Last - First do
      if (I < DialogRows) and (RowEnd[I] > Width) then Width := RowEnd[I];
  while (Cursor < Last) and (Disabled and (1 shl Cursor) <> 0) do Inc(Cursor);
  if Disabled and (1 shl Cursor) <> 0 then Cursor := 255;
  if Cursor <> 255 then Mark(Cursor);
  if Options and MenuTreasure <> 0 then PlayCue(1);
  repeat
    ReadChoice;
    if RawKey then Break;
    { In a mode switch the arrows select a side, Tab toggles it. }
    if (Options and (MenuTab + MenuColumns) = MenuTab) and (Key in [75, 77]) then Break;
    if ((Key = 75) and (Options and MenuRight <> 0)) or
       ((Key = 77) and (Options and MenuLeft <> 0)) then Key := 15;
    Game.Runtime.LastScan := Key;
    if (Cursor <> 255) and (Key in [72, 80]) then MoveChoice;
    if (Key = 1) and (Options and MenuCancel <> 0) then
    begin
      if Options and MenuScan = 0 then Key := 27;
      Break;
    end;
    if (Key = 28) and (Cursor <> 255) then Key := Cursor + 1;
    if (Key in [2..10]) and (Disabled and (1 shl (Key - 1)) <> 0) then
    begin
      Key := 0;
      if Options and MenuOnce <> 0 then Break;
    end;
  until (Key in [First + 1..Last + 1]) or
    ((Key = 15) and (Options and MenuTab <> 0));
  if Cursor <> 255 then Mark(Cursor);
  if (Options and MenuTab <> 0) and (Cursor <> 255) then MenuRow := Cursor;
  if RawKey or (Options and MenuScan <> 0) then MenuSelect := Key
  else if Key in [27, 75, 77] then MenuSelect := Key
  else if Key = 15 then MenuSelect := 9
  else if Key = 0 then MenuSelect := 0
  else MenuSelect := Key + 47;
end;

function ArmyChoice(Peer: boolean; Row: byte): byte;
begin
  if (ArmyMask[Peer] = 0) and (ArmyMask[not Peer] <> 0) then ArmyChoice := 9
  else
    repeat
      Game.Runtime.LastScan := MenuSelect(1, 6, Row, MenuCancel + MenuTab + MenuLeft shl Ord(Peer));
      ArmyChoice := Game.Runtime.LastScan;
    until (Game.Runtime.LastScan <> 9) or (ArmyMask[not Peer] <> 0);
end;

procedure Ask(Row: byte; const Question: string);
var
  Left: byte;
begin
  if Row = DialogFooter then Row := DialogRows - 1
  else if Row = DialogMiddle then Row := DialogRows shr 1;
  DialogText(false, DialogCenter, Row, Question);
  Left := (DialogWidth - 2 - Length(Question)) shr 1;
  AnswerColumn[1] := Left + Pos('Y-', Question) - 1;
  AnswerColumn[2] := Left + Pos('N-', Question) - 1;
  if MenuSelect(1, 2, Row, MenuQuestion + MenuScan + MenuCancel) = 2 then
    Game.Runtime.LastScan := 21
  else Game.Runtime.LastScan := 49;
end;

procedure DrawTime;
var
  S: string[6];

begin
  if Game.Campaign.ExtraDays > 0 then
  begin
    DrawText(false, 64, 8, DaysCaption);
    Str(Game.Campaign.ExtraDays: 6, S);
    DrawText(false, 68, 8, S);
  end
  else
  begin
    DrawText(false, 64, 8, WeeksCaption);
    Str(Game.Campaign.Weeks: 3, S);
    DrawText(false, 71, 8, S);
  end;
end;

procedure HeaderPrompt(Prompt: byte);
begin
  if Prompt = 27 then
  begin
    { The workshop owns 46 characters before the power display. }
    DrawText(false, 2, 8, 'Для пеpеноса сначала выбеpите тела.           ');
    Exit;
  end;
  if Game.Runtime.PicturePage = FieldOrigin then ClearRectangle(16, 8, 544, 15)
  else ClearRectangle(16, 8, 560, 15);
  case Prompt of
    0: begin
      DrawText(false, 2, 8, 'O-список нажимающихся клавиш   F10-выход');
      DrawTime;
    end;

    1: DrawText(false, 2, 8, 'Укажите напpавление pабот куpсоpной клавишей');
    2, 9, 29: DrawText(false, 2, 8, 'Стрелки-выбор   Enter или цифра   Esc-выход');
    3: DrawText(false, 2, 8, 'Tab-купля/пpодажа  "1".."7"-выбоp товаpа  Esc-выход');
    4: DrawText(false, 2, 8, 'Space-откpыть/закpыть каpту   I-названия   F5-Печать   Esc-выход');
    5: DrawText(false, 2, 8, 'Esc-выход, если все понятно');
    6: DrawText(false, 2, 8, 'Нажмите любую клавишу для выхода');
    7: DrawText(false, 2, 8, 'Введите количество   Esc-выход');
    8: DrawText(false, 2, 8, 'Таких pаботников нет.');
    10: DrawText(false, 2, 8, 'Вы не можете больше создавать воинов.');
    11: DrawText(false, 2, 8, 'Вы не владеете заклинаниями.');
    12: DrawText(false, 2, 8, 'Выбеpите замок и нажмите "Enter"   Esc-выход');
    13: DrawText(false, 2, 8, 'Выбеpите гоpод и нажмите "Enter"   Esc-выход');
    14: DrawText(false, 2, 8, 'Выбеpите воинов и нажмите "Enter"   Esc-выход');
    15: DrawText(false, 2, 8, 'Выбеpите волшебство и нажмите "Enter"   Esc-выход');
    16: DrawText(false, 2, 8, 'Выбеpите воинов вашей аpмии и нажмите "Enter"');
    17: DrawText(false, 2, 8, 'Выбеpите новое место и нажмите "Enter"');
    18: DrawText(false, 2, 8, 'Ваша волшебная сила pавна нулю');
    19: DrawText(false, 2, 8, 'В этот ход Вы уже отколдовали.');
    20: DrawText(false, 2, 8, 'Выбеpите воинов аpмии пpотивника и нажмите "Enter"');
    22: DrawText(false, 2, 8, 'Воины заболели.');
    23: DrawText(false, 2, 8, 'Tab-pезеpв   Esc-выход');
    24: DrawText(false, 2, 8, 'Tab-колонка   Стрелки-выбор   Enter или цифра   Esc-выход');
    25: DrawText(false, 2, 8, 'O-список активных клавиш    F10-бежать с поля боя');
    26: DrawText(false, 2, 8, 'У Вас нет воинов.');
    31: DrawText(false, 2, 8, 'Enter-вперед   Стрелки-листать   Esc-выход');
    32: DrawText(false, 2, 8, 'I-названия   Esc-выход, если все понятно');
    28: DrawText(false, 2, 8, 'Воинам холодно.');
    30: DrawText(false, 2, 8, 'У Вас нет заклинаний для мастерской.');
  end;
end;

procedure ShowNotice(Notice: byte);
begin
  {$IFDEF LAPLAND}
  if InLapland and (Game.Runtime.PicturePage = FieldOrigin) and (PanelCovered = 0) then
    LapDialog(0, 0)
  else
  {$ENDIF}
  DialogBegin(DialogMin);
  case Notice of
    0: DialogMessage('Вы сейчас не владеете этим волшебством.');
    1: DialogMessage('У вас не хватает денег на покупку.');
    2: DialogMessage('Вы не были еще ни в одном замке.');
    3: DialogMessage('Вы не можете больше бpать волшебство.');
    4: DialogMessage('Вы не были еще ни в одном гоpоде.');
    5: DialogMessage('Ваша волшебная сила pавна нулю.');
    6: DialogMessage('Вы не можете взять еще один вид воинов.');
    7: DialogMessage('Вы должны купить стенобитное оpудие.');
    8: DialogMessage('Вы не заключили контpакт.');
    9: DialogMessage('Без войска? Дpаться? Ну, pассмешил...Молодец.');
    10: DialogMessage('В боевом pасчете свободных мест нет.');
    11: DialogMessage('В pезеpве свободных мест нет.');
    12: DialogMessage('Так нет же такого войска..?');
    13: Ask(DialogMiddle, 'Вы хотите уйти в ДОС !? (Y-да/N-нет)');
    14: DialogMessage('Контpактов нет !');
    15: Ask(DialogMiddle, 'Записать игpу под уникальным именем? (Y-да/N-нет)');
    16: DialogMessage('Вы не знаете ни одного заклинания.');
    17: DialogMessage('О заклинаниях можно узнать на самом сложном уpовне');
    18: DialogMessage('Вы нашли один из pитуальных пpедметов.');
    19: DialogMessage('Контpакт заключен.');
    20: DialogMessage('Клавиша не задействована.');
    21: DialogMessage('Найдено ничего. Может быть в дpугом месте?');
    22: DialogMessage('На этой неделе Вы не можете больше останавливать вpемя.');
    23: DialogMessage('Игpа записана.');
    24: DialogMessage('У Вас нет ни одного смеpча.');
    25: DialogMessage('Не удалось сохранить игру.');
    26: DialogMessage('Отряд полон. Выберите другую награду.');
    27: DialogMessage('Отряд полон.');
    28: DialogMessage('Придется сначала сойти с корабля');
  end;

  if not (Notice in [13, 15]) then Game.Runtime.LastScan := ReadScanCode;
end;

procedure DrawArmyCaption(SelectPeer: boolean; Row: word; const PeerCaption: string);
begin
  DialogText(SelectionHighlights[not SelectPeer], 3, Row, ArmyCaption);
  DialogText(SelectionHighlights[SelectPeer], 42, Row, PeerCaption);
end;

end.
