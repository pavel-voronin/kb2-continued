unit KBRandom;
{$G+,R-,S-,A+}

interface

procedure RandomizeGame;
procedure UseRandomSeed(Seed: longint);
function RandomLong(Limit: LongInt): LongInt;

implementation

var
  FixedSeed: boolean;

procedure RandomizeGame;
begin
  if not FixedSeed then Randomize;
end;

procedure UseRandomSeed(Seed: longint);
begin
  FixedSeed := true;
  RandSeed := Seed;
end;

function RandomLong(Limit: LongInt): LongInt;
var
  SeedLo, SeedHi, LimitLo, LimitHi: Word;
  CrossLeft, CrossRight, Carry: LongInt;
begin
  if Limit <= 65535 then RandomLong := Random(Word(Limit))
  else
  begin
    Carry := Random(1); { Один шаг штатного генератора. }
    SeedLo := Word(RandSeed);
    SeedHi := Word(RandSeed shr 16);
    LimitLo := Word(Limit);
    LimitHi := Word(Limit shr 16);
    CrossLeft := LongInt(SeedHi) * LimitLo;
    CrossRight := LongInt(SeedLo) * LimitHi;
    Carry := ((LongInt(SeedLo) * LimitLo) shr 16) +
      LongInt(Word(CrossLeft)) + Word(CrossRight);
    RandomLong := LongInt(SeedHi) * LimitHi + (CrossLeft shr 16) +
      (CrossRight shr 16) + (Carry shr 16);
  end;
end;

procedure UseClockSeed;
begin
  FixedSeed := false;
  Randomize;
end;

begin
  FixedSeed := false;
end.
