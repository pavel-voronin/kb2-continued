program MusPack;
{$G+,R+,S+,I+,A-}

{ Ravnolesye VGM 1.51: 255 common three-byte commands, then a stream
  of dictionary indices. $FF escapes a single literal command. }
const
  EventCount = 3699;
  MaxEntries = 512;
type
  TEvent = packed record
    Op: byte;
    Data: word;
  end;
var
  Source, Target: file;
  Header: array[0..31] of longint;
  Events: array[1..EventCount] of TEvent;
  Entries: array[0..MaxEntries-1] of TEvent;
  Frequency: array[0..MaxEntries-1] of word;
  Stream: array[0..EventCount*4-1] of byte;
  Count, I, J, Best, Size: word;
  Samples: longint;
  Last: byte;
  Temp: TEvent;

procedure Invalid;
begin
  WriteLn('Unsupported RAVNOLES.VGM');
  Halt(1);
end;

function FindEvent(Index, Limit: word): word;
var
  K: word;
begin
  K := 0;
  while (K < Limit) and ((Events[Index].Op <> Entries[K].Op) or
    (Events[Index].Data <> Entries[K].Data)) do Inc(K);
  FindEvent := K;
end;

begin
  Assign(Source, 'MUSIC\RAVNOLES.VGM');
  Reset(Source, 1);
  BlockRead(Source, Header, SizeOf(Header));
  BlockRead(Source, Events, SizeOf(Events));
  BlockRead(Source, Last, 1);
  if not Eof(Source) or (Last <> $66) or (Header[0] <> $206D6756) or
    (Header[1] <> FileSize(Source)-4) or (Header[2] <> $151) or
    (Header[$50 div 4] <> 3579545) or (Header[$34 div 4] <> $80-$34) or
    (Header[$1C div 4] <> $80-$1C) then Invalid;
  Close(Source);

  Count := 0;
  Samples := 0;
  for I := 1 to EventCount do
  begin
    case Events[I].Op of
      $5A: ;
      $61: Inc(Samples, Events[I].Data);
    else Invalid
    end;
    J := FindEvent(I, Count);
    if J = Count then
    begin
      if Count = MaxEntries then Invalid;
      Entries[J] := Events[I];
      Frequency[J] := 0;
      Inc(Count);
    end;
    Inc(Frequency[J]);
  end;
  if (Count < 255) or (Samples <> 6615000) or
    (Header[6] <> Samples) or (Header[8] <> Samples) then Invalid;

  for I := 0 to 254 do
  begin
    Best := I;
    for J := I+1 to Count-1 do
      if Frequency[J] > Frequency[Best] then Best := J;
    Temp := Entries[I];
    Entries[I] := Entries[Best];
    Entries[Best] := Temp;
    Frequency[Best] := Frequency[I];
  end;

  Size := 0;
  for I := 1 to EventCount do
  begin
    J := FindEvent(I, 255);
    Stream[Size] := J;
    Inc(Size);
    if J = 255 then
    begin
      Move(Events[I], Stream[Size], SizeOf(TEvent));
      Inc(Size, SizeOf(TEvent));
    end;
  end;
  if Size <> 3840 then Invalid;
  Assign(Target, 'DIST\MUSIC\RAVNOLES.MUS');
  Rewrite(Target, 1);
  BlockWrite(Target, Entries, 255 * SizeOf(TEvent));
  BlockWrite(Target, Stream, Size);
  Close(Target);
end.
