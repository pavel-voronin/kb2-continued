program MusPack;
{$G+,R+,S+,I+,A-}

{ OPL2 VGM 1.51: 255 common three-byte commands, then a stream
  of dictionary indices. $FF escapes a single literal command. }
const
  MaxEvents = 3831;
  MaxEntries = 512;
type
  TEvent = packed record
    Op: byte;
    Data: word;
  end;
var
  Source, Target: file;
  Header: array[0..31] of longint;
  Events: array[1..MaxEvents] of TEvent;
  Entries: array[0..MaxEntries-1] of TEvent;
  Frequency: array[0..MaxEntries-1] of word;
  Stream: array[0..MaxEvents*4-1] of byte;
  EventCount, Count, I, J, Best, Size: word;
  Samples: longint;
  Last: byte;
  Temp: TEvent;

procedure Invalid(Name: string);
begin
  WriteLn('Unsupported ', Name, '.VGM');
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

procedure AppendTrack(Name: string; Length: word; Duration: longint; Loops: boolean);
var
  LoopOffset, LoopSamples: longint;
begin
  if Loops then
  begin
    LoopOffset := $80-$1C;
    LoopSamples := Duration;
  end
  else
  begin
    LoopOffset := 0;
    LoopSamples := 0;
  end;
  Assign(Source, 'MUSIC\' + Name + '.VGM');
  Reset(Source, 1);
  BlockRead(Source, Header, SizeOf(Header));
  BlockRead(Source, Events[EventCount+1], Length * SizeOf(TEvent));
  BlockRead(Source, Last, 1);
  if not Eof(Source) or (Last <> $66) or (Header[0] <> $206D6756) or
    (Header[1] <> FileSize(Source)-4) or (Header[2] <> $151) or
    (Header[$50 div 4] <> 3579545) or (Header[$34 div 4] <> $80-$34) or
    (Header[6] <> Duration) or
    (Header[$1C div 4] <> LoopOffset) or (Header[8] <> LoopSamples) then Invalid(Name);
  Close(Source);

  Samples := 0;
  for I := EventCount+1 to EventCount+Length do
  begin
    case Events[I].Op of
      $5A: ;
      $61: Inc(Samples, Events[I].Data);
    else Invalid(Name)
    end;
  end;
  if Samples <> Duration then Invalid(Name);
  Inc(EventCount, Length);
end;

procedure PackTrack(Name: string; PackedSize: word);
begin
  Count := 0;
  for I := 1 to EventCount do
  begin
    J := FindEvent(I, Count);
    if J = Count then
    begin
      if Count = MaxEntries then Invalid(Name);
      Entries[J] := Events[I];
      Frequency[J] := 0;
      Inc(Count);
    end;
    Inc(Frequency[J]);
  end;
  { Short tracks may not use every dictionary slot. }
  if Count < 255 then
    FillChar(Entries[Count], (255-Count) * SizeOf(TEvent), 0);

  if Count > 255 then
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
  if Size + 255 * SizeOf(TEvent) <> PackedSize then Invalid(Name);
  Assign(Target, 'DIST\MUSIC\' + Name + '.MUS');
  Rewrite(Target, 1);
  BlockWrite(Target, Entries, 255 * SizeOf(TEvent));
  BlockWrite(Target, Stream, Size);
  Close(Target);
  EventCount := 0;
end;

begin
  EventCount := 0;
  AppendTrack('RAVNOLES', 3699, 6615000, true);
  PackTrack('RAVNOLES', 4605);
  { One dictionary for the one-shot entry and the repeating battle theme. }
  AppendTrack('BATENTRY', 185, 101769, false);
  AppendTrack('ZASTAVA', 3646, 2646000, true);
  PackTrack('ZASTAVA', 4980);
  AppendTrack('TOWN', 889, 882000, true);
  PackTrack('TOWN', 1654);
  {$IFDEF LAPLAND}
  AppendTrack('LAPSNOW', 924, 1411201, true);
  PackTrack('LAPSNOW', 1689);
  AppendTrack('LAPWIN', 924, 705600, true);
  PackTrack('LAPWIN', 1689);
  AppendTrack('LAPJOY', 1289, 1764000, true);
  PackTrack('LAPJOY', 2054);
  {$ENDIF}
end.
