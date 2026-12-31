unit KBMusic;
{$G+,R-,S-,I+,A+}

interface

procedure PlayTone(Cue, Frequency: word);
procedure RestTone;
procedure EndTone;

procedure SyncMusic;
procedure SetTownMusic(Active: boolean);
procedure SetBattleMusic(Active: boolean);

implementation

uses {$IFDEF LAPLAND}LapState, {$ENDIF}Crt, Dos, KBState;

const
  OPLStatus = $388;
  OPLRate = 49716;
  NoVoice = 9;
  { The map and town scores use voices 0..4. }
  FirstFree = 5;
  OperatorOffset: array[0..8] of byte = (0, 1, 2, 8, 9, 10, 16, 17, 18);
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
  TTheme = (Silent, MapTheme, TownTheme, BattleTheme{$IFDEF LAPLAND}, SnowTheme, FinaleTheme, JoyTheme{$ENDIF});
  TTrack = array[0..BattleSize-1] of byte;
  PTrack = ^TTrack;

var
  Card: (Unknown, Speaker, OPL2, OPL3);
  EffectPort: word;
  FirstVoice, Voices: byte;
  { OPL2 can lend a battle voice or pause the score for a larger effect. }
  Borrowed: byte;
  Paused: boolean;
  MapCursor: word;
  MapWait, MapFraction: longint;
  MusicRegs, MapRegs: array[0..255] of byte;
  Track: PTrack;
  InBattle, InTown, Playing: boolean;
  Selected: TTheme;
  TrackSize, LoopStart: word;
  TrackSamples: longint;
  Cursor, BIOSTicks: word;
  SamplesToEvent, Fraction: longint;
  OldTimer, OldExit: pointer;

{ AdLib requires six status reads after the address and 35 after the data. }
{ Keep the IRQ from changing the register between the two OUTs. }
procedure WritePort(Base: word; Reg, Value: byte); assembler;
asm
  pushf
  cli
  mov dx, Base
  mov al, Reg
  out dx, al
  cmp dx, OPLStatus
  jne @SecondBank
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
  jmp @Done
@SecondBank:
  { Only the faster YMF262 has this bank. }
  inc dx
  mov al, Value
  out dx, al
  dec dx
  in al, dx
  in al, dx
@Done:
  popf
end;

procedure WriteOPL(Reg, Value: byte);
begin
  WritePort(OPLStatus, Reg, Value)
end;

function HasAdLib: boolean;
var
  Before, After: byte;
begin
  if Card <> Unknown then
  begin
    HasAdLib := Card <> Speaker;
    Exit;
  end;
  WriteOPL($04, $60);
  WriteOPL($04, $80);
  Before := Port[OPLStatus];
  WriteOPL($02, $FF);
  WriteOPL($04, $21);
  Delay(1);
  After := Port[OPLStatus] and $E0;
  WriteOPL($04, $60);
  WriteOPL($04, $80);
  Card := Speaker;
  if (Before and $E0 = 0) and (After = $C0) then
    if Before and 6 = 0 then
    begin
      Card := OPL3;
      EffectPort := OPLStatus + 2;
      WritePort(EffectPort, 5, 1);
    end
    else Card := OPL2;
  HasAdLib := Card <> Speaker;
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
  {$IFDEF LAPLAND}
  if Selected = SnowTheme then
  begin
    TrackSize := 1689;
    TrackSamples := 1411201;
    Assign(Source, 'MUSIC\LAPSNOW.MUS');
  end
  else if Selected = FinaleTheme then
  begin
    TrackSize := 1689;
    TrackSamples := 705600;
    Assign(Source, 'MUSIC\LAPWIN.MUS');
  end
  else if Selected = JoyTheme then
  begin
    TrackSize := 2054;
    TrackSamples := 1764000;
    Assign(Source, 'MUSIC\LAPJOY.MUS');
  end
  else
  {$ENDIF}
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

procedure MusicWrite(Reg, Value: byte);
begin
  if Card = OPL3 then
  begin
    if Reg in [$C0..$C8] then Value := Value or $30;
  end;
  MusicRegs[Reg] := Value;
  if Card = OPL2 then
  begin
    if Borrowed <> NoVoice then
    begin
      if (Reg >= $A0) and (Reg < $D0) then
      begin
        if Reg and 15 = Borrowed then Exit;
      end
      else if (Reg and 31 = OperatorOffset[Borrowed]) or
        (Reg and 31 = OperatorOffset[Borrowed]+3) then Exit;
    end
    { Ignore key-off for the spare voices at the map loop boundary. }
    else if (Reg >= $B0+FirstVoice) and (Reg < $B0+FirstVoice+Voices) then Exit;
  end;
  WriteOPL(Reg, Value);
end;

procedure PlayEvents;
var
  Offset: word;
begin
  while SamplesToEvent <= 0 do
  begin
    if Cursor = TrackSize then Cursor := LoopStart;
    Offset := NextCommand(Cursor);
    if Track^[Offset] = $5A then MusicWrite(Track^[Offset+1], Track^[Offset+2])
    else Inc(SamplesToEvent, WaitSamples(Offset));
  end;
end;

procedure MusicTimer; interrupt;
begin
  if Playing and not Paused then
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
  end;
  if Playing then Inc(BIOSTicks);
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
var
  Channel: byte;
begin
  if not Playing then Exit;
  asm cli end;
  Playing := false;
  SetTimer(0);
  asm sti end;
  SetIntVec(TimerVector, OldTimer);
  if (Selected in [MapTheme{$IFDEF LAPLAND}, SnowTheme{$ENDIF}]) and (InTown or InBattle) then
  begin
    MapCursor := Cursor;
    MapWait := SamplesToEvent;
    MapFraction := Fraction;
    MapRegs := MusicRegs;
  end;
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

procedure RestoreVoice(Channel: byte);
const
  Groups: array[1..5] of byte = ($20, $40, $60, $80, $E0);
var
  I, Reg: byte;
begin
  for I := 1 to 5 do
  begin
    Reg := Groups[I]+OperatorOffset[Channel];
    WriteOPL(Reg, MusicRegs[Reg]);
    WriteOPL(Reg+3, MusicRegs[Reg+3]);
  end;
  WriteOPL($C0+Channel, MusicRegs[$C0+Channel]);
  WriteOPL($A0+Channel, MusicRegs[$A0+Channel]);
  WriteOPL($B0+Channel, MusicRegs[$B0+Channel]);
end;

procedure StartMusic(EnteringBattle: boolean);
var
  Channel: byte;
begin
  GetIntVec(TimerVector, OldTimer);
  SetIntVec(TimerVector, @MusicTimer);
  BIOSTicks := 0;
  if (Selected in [MapTheme{$IFDEF LAPLAND}, SnowTheme{$ENDIF}]) and (MapCursor <> 0) then
  begin
    Cursor := MapCursor;
    MapCursor := 0;
    SamplesToEvent := MapWait;
    Fraction := MapFraction;
    MusicRegs := MapRegs;
    for Channel := 0 to FirstFree-1 do RestoreVoice(Channel);
  end
  else
  begin
    FillChar(MusicRegs, SizeOf(MusicRegs), 0);
    { H restarts the loop without replaying the entry. }
    if EnteringBattle then Cursor := TrackStart
    else Cursor := LoopStart;
    SamplesToEvent := 0;
    Fraction := 0;
    PlayEvents;
  end;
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
    {$IFDEF LAPLAND}
    else if InLapland then
    begin
      if LapAssault and (Game.Runtime.BattleResult = 1) then Wanted := FinaleTheme
      else if LapWon then Wanted := JoyTheme
      else Wanted := SnowTheme;
    end
    {$ENDIF}
    else if InTown then Wanted := TownTheme
    else if Game.Campaign.Island = 1 then Wanted := MapTheme;

  {$IFDEF LAPLAND}if Wanted = FinaleTheme then MapCursor := 0;{$ENDIF}
  if Wanted = Silent then MapCursor := 0;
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

{ Each row describes one FM pair: two multipliers and two attenuations. }
const
  Layers: array[0..97, 0..3] of byte = (
    { 0: Victory }
    (2, 1, 34, 8), (2, 3, 21, 28), (2, 5, 15, 47), (2, 1, 49, 49),
    (2, 1, 35, 8), (2, 3, 22, 31), (2, 9, 21, 54), (2, 7, 26, 61),
    (2, 1, 36, 8), (2, 3, 22, 33), (2, 9, 21, 60), (2, 5, 47, 63),
    (2, 1, 38, 9), (2, 3, 23, 39), (12, 3, 22, 44), (2, 1, 30, 61),
    (2, 1, 39, 9), (2, 3, 24, 41), (12, 3, 22, 46), (6, 1, 53, 53),
    (2, 1, 40, 9), (2, 5, 32, 44), (12, 5, 26, 56),
    { 23: Pay }
    (2, 1, 33, 8), (2, 3, 20, 26), (2, 5, 15, 43), (2, 9, 15, 51),
    (6, 1, 40, 46), (2, 15, 15, 59), (8, 3, 43, 59), (2, 1, 33, 8),
    (2, 3, 20, 27), (2, 5, 15, 47), (2, 9, 16, 53), (2, 15, 16, 60),
    (2, 5, 62, 63), (2, 1, 32, 8), (2, 3, 19, 26), (2, 9, 16, 42),
    (8, 5, 37, 42), (2, 15, 15, 54), (4, 3, 20, 56), (12, 5, 41, 62),
    (2, 1, 31, 8), (2, 3, 18, 24), (2, 9, 16, 36), (8, 5, 40, 41),
    (2, 15, 15, 47), (10, 9, 43, 58), (8, 15, 23, 62),
    { 50: Defeat }
    (2, 1, 31, 7), (2, 3, 19, 22), (2, 9, 16, 49), (4, 7, 18, 41),
    (8, 9, 27, 42), (8, 5, 22, 50), (6, 9, 32, 50), (2, 1, 30, 8),
    (2, 3, 18, 23), (2, 9, 16, 34), (2, 15, 15, 46), (8, 5, 29, 41),
    (6, 15, 19, 49), (6, 7, 18, 51),
    { 64: Treasure }
    (2, 1, 34, 8), (2, 3, 21, 28), (2, 5, 15, 47), (2, 9, 15, 63),
    { 68: Purchase }
    (2, 1, 33, 8), (2, 3, 20, 26), (2, 5, 15, 44), (2, 9, 16, 56),
    (4, 7, 16, 59), (4, 5, 15, 59),
    { 74: Hit }
    (2, 1, 56, 9),
    { 75: Obstacle }
    (2, 1, 31, 7), (2, 3, 19, 22), (2, 9, 17, 42), (4, 7, 18, 38),
    (8, 9, 27, 41), (10, 1, 28, 47), (8, 5, 21, 51),
    { 82: Step }
    (2, 1, 36, 9), (2, 3, 22, 33), (2, 9, 22, 53),
    { 85: Dwelling }
    (2, 1, 35, 10), (1, 2, 47, 37), (2, 3, 35, 23), (1, 4, 47, 35),
    (2, 5, 38, 31), (2, 6, 51, 44), (1, 7, 50, 45), (1, 8, 60, 51),
    { 93: Passage }
    (2, 1, 30, 8), (2, 3, 20, 22), (2, 5, 15, 31),
    { 96: Fall, OPL3 and OPL2 }
    (1, 1, 63, 12), (2, 1, 32, 10));
  Discovery = 85;
  Sweep = 93;
  FallOPL3 = 96;
  FallOPL2 = 97;
  { Carrier levels at 5 ms intervals. }
  DiscoveryLevels: array[1..104, 0..7] of byte = (
    (11, 40, 27, 37, 30, 41, 41, 49), (11, 40, 27, 37, 30, 40, 41, 49),
    (12, 40, 28, 36, 30, 40, 41, 49), (12, 39, 28, 35, 29, 39, 42, 50),
    (13, 39, 28, 35, 29, 39, 42, 50), (13, 39, 28, 34, 29, 39, 42, 50),
    (14, 39, 28, 33, 29, 39, 43, 51), (14, 38, 27, 33, 29, 39, 43, 51),
    (14, 38, 27, 32, 29, 39, 43, 51), (15, 37, 27, 32, 29, 39, 44, 52),
    (15, 37, 27, 31, 29, 39, 44, 52), (15, 36, 27, 30, 29, 39, 45, 52),
    (15, 35, 27, 30, 29, 39, 45, 52), (15, 35, 26, 29, 29, 39, 46, 53),
    (15, 34, 26, 29, 29, 40, 46, 53), (15, 33, 26, 29, 29, 40, 47, 53),
    (15, 32, 26, 28, 30, 40, 47, 53), (15, 31, 26, 28, 30, 41, 48, 53),
    (15, 31, 26, 28, 31, 41, 48, 52), (14, 30, 26, 28, 31, 41, 48, 52),
    (14, 29, 26, 28, 32, 42, 48, 52), (14, 28, 26, 28, 32, 42, 49, 52),
    (13, 27, 26, 28, 33, 42, 49, 51), (13, 27, 26, 28, 33, 42, 49, 51),
    (13, 26, 26, 28, 34, 43, 49, 51), (12, 25, 26, 28, 35, 43, 49, 50),
    (12, 24, 27, 28, 35, 43, 49, 50), (11, 24, 27, 28, 36, 43, 49, 49),
    (11, 23, 27, 29, 36, 43, 49, 48), (11, 23, 28, 29, 37, 43, 48, 48),
    (10, 22, 29, 29, 38, 43, 48, 47), (10, 22, 29, 30, 38, 43, 48, 47),
    (10, 22, 30, 30, 39, 42, 47, 46), (10, 21, 30, 30, 39, 42, 47, 45),
    (9, 21, 31, 31, 39, 42, 47, 45), (9, 21, 32, 31, 40, 42, 46, 44),
    (9, 21, 33, 31, 40, 41, 46, 44), (9, 21, 33, 31, 40, 41, 45, 43),
    (9, 21, 34, 31, 40, 40, 45, 43), (9, 21, 35, 32, 40, 40, 44, 42),
    (10, 21, 36, 32, 40, 39, 44, 42), (10, 21, 36, 32, 40, 38, 43, 42),
    (10, 21, 37, 32, 40, 38, 43, 41), (10, 21, 38, 32, 40, 37, 42, 41),
    (11, 21, 38, 32, 40, 36, 42, 41), (11, 21, 39, 31, 40, 36, 42, 41),
    (12, 21, 40, 31, 39, 35, 42, 41), (12, 22, 40, 31, 39, 35, 41, 41),
    (13, 22, 41, 30, 39, 34, 41, 41), (13, 22, 41, 30, 38, 33, 41, 41),
    (14, 22, 41, 30, 38, 33, 41, 41), (14, 22, 42, 29, 38, 32, 41, 42),
    (15, 22, 42, 29, 37, 32, 41, 42), (15, 22, 42, 28, 37, 32, 41, 42),
    (16, 22, 42, 27, 37, 31, 41, 43), (17, 21, 42, 27, 36, 31, 42, 43),
    (17, 21, 42, 26, 36, 31, 42, 43), (18, 21, 42, 26, 36, 31, 42, 44),
    (18, 21, 42, 25, 36, 30, 43, 44), (18, 20, 42, 24, 36, 30, 43, 44),
    (19, 20, 42, 24, 35, 31, 44, 45), (19, 20, 41, 24, 35, 31, 44, 46),
    (20, 20, 40, 24, 35, 32, 44, 46), (20, 20, 39, 24, 35, 33, 45, 47),
    (20, 20, 39, 24, 35, 34, 45, 47), (20, 19, 38, 24, 34, 34, 46, 48),
    (20, 19, 37, 25, 34, 35, 46, 48), (21, 19, 36, 25, 35, 36, 47, 49),
    (21, 18, 36, 25, 35, 37, 47, 49), (21, 18, 35, 26, 35, 38, 48, 49),
    (21, 18, 35, 26, 35, 39, 48, 50), (21, 18, 34, 27, 36, 40, 49, 50),
    (21, 17, 34, 27, 36, 41, 49, 50), (21, 17, 33, 28, 36, 42, 49, 50),
    (20, 17, 33, 29, 37, 43, 50, 50), (20, 17, 33, 30, 37, 44, 50, 51),
    (20, 17, 32, 31, 38, 45, 50, 51), (20, 17, 32, 32, 38, 46, 50, 51),
    (20, 17, 32, 33, 39, 47, 50, 51), (20, 17, 33, 34, 40, 48, 51, 51),
    (21, 17, 33, 35, 40, 49, 51, 51), (21, 18, 33, 37, 41, 50, 51, 51),
    (21, 18, 34, 38, 42, 51, 51, 52), (21, 19, 34, 39, 43, 52, 51, 52),
    (22, 20, 35, 41, 43, 53, 52, 52), (22, 20, 36, 42, 44, 54, 52, 53),
    (23, 21, 36, 44, 45, 55, 52, 53), (24, 23, 37, 46, 46, 57, 52, 54),
    (25, 24, 39, 48, 47, 58, 53, 54), (26, 25, 40, 50, 48, 59, 53, 55),
    (27, 27, 41, 51, 49, 60, 54, 56), (29, 29, 43, 53, 50, 61, 55, 58),
    (31, 31, 44, 56, 51, 63, 56, 59), (33, 33, 46, 58, 52, 63, 57, 61),
    (35, 35, 48, 60, 54, 63, 58, 62), (37, 38, 50, 63, 55, 63, 60, 63),
    (40, 40, 52, 63, 57, 63, 61, 63), (43, 43, 54, 63, 59, 63, 63, 63),
    (46, 46, 57, 63, 61, 63, 63, 63), (49, 50, 60, 63, 63, 63, 63, 63),
    (53, 53, 63, 63, 63, 63, 63, 63), (57, 57, 63, 63, 63, 63, 63, 63),
    (61, 61, 63, 63, 63, 63, 63, 63), (63, 63, 63, 63, 63, 63, 63, 63));
  EffectLevel = 22;
  { Frame pitches follow the speaker's half-periods. The PIT finishes the
    current pulse before switching pitch. The first 10 Hz frame is silent. }
  FallPitch: array[2..15] of byte =
    (20, 25, 36, 48, 57, 67, 78, 87, 98, 109, 118, 128, 139, 150);

procedure EffectWrite(Reg, Value: byte);
begin
  WritePort(EffectPort, Reg, Value);
end;

procedure RestTone;
var
  I: integer;
begin
  if Card = Speaker then NoSound
  else for I := FirstVoice to FirstVoice+Voices-1 do
    EffectWrite($B0+I, 0);
  Voices := 0;
end;

procedure EndTone;
var
  I: byte;
begin
  RestTone;
  if Borrowed <> NoVoice then
  begin
    asm cli end;
    RestoreVoice(Borrowed);
    Borrowed := NoVoice;
    asm sti end;
  end;
  if Paused then
  begin
    for I := 0 to 8 do RestoreVoice(I);
    Paused := false;
  end;
end;

procedure Reserve(Count: byte);
var
  I: byte;
begin
  FirstVoice := 0;
  if (Card = OPL2) and Playing then
    if (Selected <> BattleTheme) and (Count <= 9-FirstFree) then FirstVoice := FirstFree
    else if Count = 1 then
    begin
      { Keep the score running. The IRQ tracks any new notes for this voice. }
      asm cli end;
      I := 8;
      while (I > 0) and (MusicRegs[$B0+I] and $20 <> 0) do Dec(I);
      Borrowed := I;
      FirstVoice := I;
      asm sti end;
      WriteOPL($B0+I, 0);
    end
    else if not Paused then
    begin
      Paused := true;
      for I := 0 to 8 do WriteOPL($B0+I, 0);
    end;
  Voices := Count;
end;

function Level(V: word): byte;
begin
  if V+EffectLevel > 63 then Level := 63
  else Level := V+EffectLevel;
end;

procedure Patch(Start, Count: byte);
var
  I, Slot, L: byte;
begin
  if Voices > 0 then RestTone;
  Reserve(Count);
  for I := 0 to Count-1 do
  begin
    Slot := OperatorOffset[FirstVoice+I];
    L := Start+I;
    EffectWrite($20+Slot, 32+Layers[L,0]);
    EffectWrite($23+Slot, 32+Layers[L,1]);
    EffectWrite($40+Slot, Layers[L,2]);
    EffectWrite($43+Slot, Level(Layers[L,3]));
    if Start = Discovery then
    begin
      EffectWrite($60+Slot, $B0);
      EffectWrite($63+Slot, $A0);
      EffectWrite($80+Slot, 11);
      EffectWrite($83+Slot, 10);
    end
    else
    begin
      EffectWrite($60+Slot, $F0);
      if (Start = Sweep) or (Start = FallOPL3) or (Start = FallOPL2) then EffectWrite($63+Slot, $F0)
      else EffectWrite($63+Slot, $D0);
      EffectWrite($80+Slot, 15);
      EffectWrite($83+Slot, 14);
    end;
    EffectWrite($E0+Slot, 0);
    if Start = FallOPL3 then EffectWrite($E3+Slot, 6)
    else EffectWrite($E3+Slot, 0);
    EffectWrite($C0+FirstVoice+I, $30);
  end;
end;

procedure Pitch(Frequency: word);
var
  I, Block: byte;
  Number: word;
  Scaled: longint;
begin
  { Use the lowest block that fits the rounded 10-bit F-number. }
  if Frequency > 6208 then Frequency := 6208;
  Scaled := longint(Frequency) shl 13;
  Block := 7;
  while (Block > 0) and (Scaled*2 < LongInt(OPLRate)*1024 - OPLRate div 2) do
  begin
    Scaled := Scaled*2;
    Dec(Block);
  end;
  Number := (Scaled+OPLRate div 2) div OPLRate;
  for I := FirstVoice to FirstVoice+Voices-1 do
    EffectWrite($A0+I, Lo(Number));
  for I := FirstVoice to FirstVoice+Voices-1 do
    EffectWrite($B0+I, $20+Block*4+Hi(Number));
end;

procedure OpenDwelling;
var
  I, J, V, ModLevel: byte;
  Previous: array[0..7] of byte;
begin
  Patch(Discovery, 8);
  Pitch(494);
  for I := 0 to 7 do Previous[I] := Level(Layers[Discovery+I,3]);
  ModLevel := 0;
  for J := 1 to 104 do
  begin
    if KeyPressed then Exit;
    Delay(5);
    for I := 0 to 7 do
    begin
      V := Level(DiscoveryLevels[J,I]);
      if V <> Previous[I] then
      begin
        EffectWrite($43+OperatorOffset[I], V);
        Previous[I] := V;
      end;
    end;
    { Reduce modulation by five steps over the same envelope. }
    V := (J*5+52) div 104;
    if V <> ModLevel then
    begin
      ModLevel := V;
      for I := 0 to 7 do
        EffectWrite($40+OperatorOffset[I], Layers[Discovery+I,2]+ModLevel);
    end;
  end;
end;

procedure PlayTone(Cue, Frequency: word);
var
  I: integer;
begin
  if not HasAdLib then
  begin
    if Cue = 5 then
      for I := 500 downto 10 do
      begin
        if KeyPressed then Exit;
        Sound(I);
        Delay(2);
        NoSound;
      end
    else Sound(Frequency);
    Exit;
  end;
  case Cue of
    0, 2, 7: case Frequency of
      524: Patch(0, 4);
      660: Patch(4, 4);
      784: Patch(8, 4);
      1048: Patch(12, 4);
      1168: Patch(16, 4);
      1320: Patch(20, 3);
      392: Patch(23, 7);
      440: Patch(30, 6);
      330: Patch(36, 7);
      262: Patch(43, 7);
      220: Patch(50, 7);
      175: Patch(57, 7);
    else Exit
    end;
    1: Patch(64, 4);
    4: Patch(68, 6);
    6: Patch(74, 1);
    8: Patch(75, 7);
    9: Patch(82, 3);
    3: begin
      if Voices = 0 then Patch(Sweep, 3);
      EffectWrite($40+OperatorOffset[FirstVoice], 30+(Frequency+62) div 124);
      EffectWrite($43+OperatorOffset[FirstVoice+1], Level(22+(Frequency+50) div 100));
      EffectWrite($43+OperatorOffset[FirstVoice+2], Level(31+(Frequency+31) div 63));
    end;
    5: begin
      OpenDwelling;
      Exit;
    end;
    10: begin
      if Voices = 0 then
        if Card = OPL3 then Patch(FallOPL3, 1)
        else Patch(FallOPL2, 1);
      if (Frequency < 20) or (Frequency > 150) then Exit;
      Frequency := FallPitch[Frequency div 10];
    end;
  else Exit
  end;
  Pitch(Frequency);
end;

begin
  Card := Unknown;
  EffectPort := OPLStatus;
  Paused := false;
  Borrowed := NoVoice;
  Voices := 0;
  FirstVoice := 0;
  Track := nil;
  MapCursor := 0;
  Selected := Silent;
  InBattle := false;
  InTown := false;
  Playing := false;
end.
