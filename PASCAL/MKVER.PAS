program MakeVersion;
{$B-}

{ DOSBox-X exposes CHANGELOG.md as CHANGE~1.MD. Read only the ASCII heading. }
type
  TChars = set of char;
var
  Log, OutputFile: text;
  Line, Version, Fence: string;
  I: integer;

procedure Fail;
begin
  WriteLn('Invalid or missing version in CHANGELOG.md');
  Halt(1)
end;

procedure ReadLine;
var
  C: char;
begin
  { The checkout can have either LF or CRLF. }
  Line := '';
  while not Eof(Log) do
  begin
    Read(Log, C);
    if C = #10 then Break;
    if (C <> #13) and (Length(Line) < 255) then Line := Line + C
  end;
  I := 1;
  while (I <= 3) and (I <= Length(Line)) and (Line[I] = ' ') do Inc(I);
  Delete(Line, 1, I - 1)
end;

function Take(Chars: TChars): boolean;
var
  Start: integer;
begin
  Start := I;
  while (I <= Length(Line)) and (Line[I] in Chars) do Inc(I);
  Take := I > Start
end;

procedure ReadHeading;
var
  Start, Parts, J: integer;
begin
  I := 3;
  if not Take([' ', #9]) then Fail;
  Start := I;
  Parts := 0;
  repeat
    if not Take(['0'..'9']) then Fail;
    Inc(Parts);
    if (Parts = 3) or (I > Length(Line)) or (Line[I] <> '.') then Break;
    Inc(I)
  until false;
  if (I <= Length(Line)) and (Line[I] = '-') then
    repeat
      Inc(I);
      if not Take(['0'..'9', 'A'..'Z', 'a'..'z']) then Fail
    until (I > Length(Line)) or not (Line[I] in ['.', '-']);
  Version := Copy(Line, Start, I - Start);
  { The dialog has 76 columns, including the 12-character prefix. }
  if (Length(Version) > 64) or not Take([' ', #9]) or (Copy(Line, I, 1) <> '-') then Fail;
  Inc(I);
  if not Take([' ', #9]) or (I + 9 > Length(Line)) then Fail;
  for J := 0 to 9 do
    if J in [4, 7] then
    begin
      if Line[I + J] <> '-' then Fail
    end
    else if not (Line[I + J] in ['0'..'9']) then Fail;
  Inc(I, 10);
  Take([' ', #9]);
  if I <= Length(Line) then Fail
end;

begin
  Assign(Log, '..\CHANGE~1.MD');
  Reset(Log);
  Fence := '';
  Version := '';
  while not Eof(Log) and (Version = '') do
  begin
    ReadLine;
    if Length(Line) < 3 then Continue;
    if Fence <> '' then
    begin
      if Copy(Line, 1, Length(Fence)) = Fence then
      begin
        I := 1;
        Take([Fence[1]]);
        Take([' ', #9]);
        if I > Length(Line) then Fence := ''
      end
    end
    else if (Copy(Line, 1, 3) = '~~~') or (Copy(Line, 1, 3) = '```') then
    begin
      I := 1;
      Take([Line[1]]);
      Fence := Copy(Line, 1, I - 1)
    end
    else if (Copy(Line, 1, 2) = '##') and (Line[3] in [' ', #9]) then ReadHeading
  end;
  Close(Log);
  if Version = '' then Fail;
  Assign(OutputFile, 'KBVER.INC');
  Rewrite(OutputFile);
  WriteLn(OutputFile, 'const GameVersion = ''', Version, ''';');
  Close(OutputFile);
  WriteLn('KB2 ', Version)
end.
