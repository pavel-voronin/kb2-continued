unit KBMusic;
{$G+,R-,S-,I+,A+}

interface

procedure SyncMusic;
procedure SetTownMusic(Active: boolean);
procedure SetBattleMusic(Active: boolean);

implementation

uses Crt, Dos, KBState;

const
  OPLStatus = $388;
  TimerVector = 8;
  TimerDivisor = 4096;
  PITFrequency = 1193182;
  VGMSampleRate = 44100;
  SamplesPerTick = (LongInt(TimerDivisor) * VGMSampleRate) div PITFrequency;
  SamplesRemainder = (LongInt(TimerDivisor) * VGMSampleRate) mod PITFrequency;
  BIOSDivider = 65536 div TimerDivisor;

  { 255 three-byte commands followed by indices or $FF and a literal. }
  TrackStart = 255 * 3;
  MapSize = 4605;
  TownSize = 1654;
  BattleSize = 4980;
  EntrySamples = 101769;

type
  TTheme = (Silent, MapTheme, TownTheme, BattleTheme);
  TTrack = array[0..BattleSize-1] of byte;
  PTrack = ^TTrack;

var
  Track: PTrack;
  InBattle, InTown, Playing: boolean;
  Selected: TTheme;
  TrackSize, LoopStart: word;
  TrackSamples: longint;
  Cursor, BIOSTicks: word;
  SamplesToEvent, Fraction: longint;
  OldTimer, OldExit: pointer;

{ AdLib requires six status reads after the address and 35 after the data. }
procedure WriteOPL(Reg, Value: byte); assembler;
asm
  mov dx, OPLStatus
  mov al, Reg
  out dx, al
  mov cx, 6
@AddressDelay:
  in al, dx
  loop @AddressDelay
  inc dx
  mov al, Value
  out dx, al
  dec dx
  mov cx, 35
@DataDelay:
  in al, dx
  loop @DataDelay
end;

function HasAdLib: boolean;
var
  Before, After: byte;
begin
  WriteOPL($04, $60);
  WriteOPL($04, $80);
  Before := Port[OPLStatus] and $E0;
  WriteOPL($02, $FF);
  WriteOPL($04, $21);
  Delay(1);
  After := Port[OPLStatus] and $E0;
  WriteOPL($04, $60);
  WriteOPL($04, $80);
  HasAdLib := (Before = 0) and (After = $C0);
end;

function NextCommand(var Position: word): word;
var
  Code: byte;
begin
  Code := Track^[Position];
  Inc(Position);
  if Code = $FF then
  begin
    NextCommand := Position;
    Inc(Position, 3);
  end
  else NextCommand := word(Code) * 3;
end;

function WaitSamples(Offset: word): word;
begin
  WaitSamples := Track^[Offset+1] or (word(Track^[Offset+2]) shl 8);
end;

function ValidTrack: boolean;
var
  Offset, Position: word;
  Samples: longint;
begin
  ValidTrack := false;
  Position := TrackStart;
  LoopStart := TrackStart;
  Samples := 0;
  while Position < TrackSize do
  begin
    Offset := NextCommand(Position);
    if Position > TrackSize then Exit;
    case Track^[Offset] of
      $5A: ;
      $61: begin
        Inc(Samples, WaitSamples(Offset));
        if (Selected = BattleTheme) and (Samples = EntrySamples) then
          LoopStart := Position;
      end;
    else Exit
    end;
  end;
  ValidTrack := (Samples = TrackSamples) and
    ((Selected <> BattleTheme) or (LoopStart > TrackStart));
end;

procedure LoadTrack;
var
  Source: file;
  Count: word;
  PreviousMode: byte;
begin
  if Selected = BattleTheme then
  begin
    TrackSize := BattleSize;
    TrackSamples := EntrySamples + 2646000;
    Assign(Source, 'MUSIC\ZASTAVA.MUS');
  end
  else if Selected = TownTheme then
  begin
    TrackSize := TownSize;
    TrackSamples := 882000;
    Assign(Source, 'MUSIC\TOWN.MUS');
  end
  else
  begin
    TrackSize := MapSize;
    TrackSamples := 6615000;
    Assign(Source, 'MUSIC\RAVNOLES.MUS');
  end;
  if MaxAvail < TrackSize then Exit;
  {$I-}
  PreviousMode := FileMode;
  FileMode := 0;
  Reset(Source, 1);
  FileMode := PreviousMode;
  {$I+}
  if IOResult <> 0 then Exit;
  GetMem(Track, TrackSize);
  {$I-}
  BlockRead(Source, Track^, TrackSize, Count);
  if IOResult <> 0 then Count := 0;
  Close(Source);
  if IOResult <> 0 then Count := 0;
  {$I+}
  if (Count <> TrackSize) or not ValidTrack or not HasAdLib then
  begin
    FreeMem(Track, TrackSize);
    Track := nil;
  end;
end;

procedure PlayEvents;
var
  Offset: word;
begin
  while SamplesToEvent <= 0 do
  begin
    if Cursor = TrackSize then Cursor := LoopStart;
    Offset := NextCommand(Cursor);
    if Track^[Offset] = $5A then WriteOPL(Track^[Offset+1], Track^[Offset+2])
    else Inc(SamplesToEvent, WaitSamples(Offset));
  end;
end;

procedure MusicTimer; interrupt;
begin
  if Playing then
  begin
    Dec(SamplesToEvent, SamplesPerTick);
    Inc(Fraction, SamplesRemainder);
    if Fraction >= PITFrequency then
    begin
      Dec(Fraction, PITFrequency);
      Dec(SamplesToEvent);
    end;
    { A negative wait carries the elapsed samples into the next event or loop. }
    PlayEvents;
    Inc(BIOSTicks);
  end;
  if not Playing or (BIOSTicks = BIOSDivider) then
  begin
    BIOSTicks := 0;
    { Chain the original IRQ0 handler at the normal DOS clock rate. }
    asm
      pushf
      call dword ptr OldTimer
    end;
  end
  else Port[$20] := $20;
end;

procedure SetTimer(Divisor: word);
begin
  Port[$43] := $36;
  Port[$40] := Lo(Divisor);
  Port[$40] := Hi(Divisor);
end;

procedure StopMusic;
const
  OperatorOffset: array[0..8] of byte = (0, 1, 2, 8, 9, 10, 16, 17, 18);
var
  Channel: byte;
begin
  if not Playing then Exit;
  asm cli end;
  Playing := false;
  SetTimer(0);
  asm sti end;
  SetIntVec(TimerVector, OldTimer);
  { Silence release tails when leaving the continent or switching sound off. }
  for Channel := 0 to 8 do
  begin
    WriteOPL($80+OperatorOffset[Channel], $0F);
    WriteOPL($83+OperatorOffset[Channel], $0F);
    WriteOPL($B0+Channel, 0);
  end;
  ExitProc := OldExit;
  FreeMem(Track, TrackSize);
  Track := nil;
end;

procedure ExitMusic; far;
begin
  StopMusic;
end;

procedure StartMusic(EnteringBattle: boolean);
begin
  GetIntVec(TimerVector, OldTimer);
  SetIntVec(TimerVector, @MusicTimer);
  { H restarts the loop without replaying the entry. }
  if EnteringBattle then Cursor := TrackStart
  else Cursor := LoopStart;
  BIOSTicks := 0;
  SamplesToEvent := 0;
  Fraction := 0;
  PlayEvents;
  asm cli end;
  SetTimer(TimerDivisor);
  Playing := true;
  asm sti end;
end;

procedure SelectMusic(EnteringBattle: boolean);
var
  Wanted: TTheme;
begin
  Wanted := Silent;
  if not Game.Runtime.MusicDisabled then
    if InBattle then Wanted := BattleTheme
    else if InTown then Wanted := TownTheme
    else if Game.Campaign.Island = 1 then Wanted := MapTheme;

  if Wanted = Selected then Exit;
  StopMusic;
  Selected := Wanted;
  if Selected = Silent then Exit;
  LoadTrack;
  if Track <> nil then
  begin
    OldExit := ExitProc;
    ExitProc := @ExitMusic;
    StartMusic(EnteringBattle);
  end;
end;

procedure SyncMusic;
begin
  SelectMusic(false);
end;

procedure SetTownMusic(Active: boolean);
begin
  InTown := Active;
  SyncMusic;
end;

procedure SetBattleMusic(Active: boolean);
begin
  InBattle := Active;
  SelectMusic(Active);
end;

begin
  Track := nil;
  Selected := Silent;
  InBattle := false;
  InTown := false;
  Playing := false;
end.
