unit KBSound;
{$G+,R-,S-,A+}

interface

procedure PlayCue(Cue: byte);

implementation

uses Crt, KBState, KBMusic;

procedure PlayCue(Cue: byte);
var
  CueStep: integer;

  { Leave the key in the queue for the active dialog. }
  procedure Tone(Hz: word);
  begin
    if not KeyPressed then PlayTone(Cue, Hz);
  end;

  procedure Pause(MS: word);
  begin
    while MS > 10 do
    begin
      if KeyPressed then Exit;
      Delay(10);
      Dec(MS, 10);
    end;
    if not KeyPressed then Delay(MS);
  end;

  procedure RepeatTone(Frequency, Duration, Gap, Count: word);
  var
    I: word;
  begin
    for I := 1 to Count do
    begin
      if KeyPressed then Exit;
      PlayTone(Cue, Frequency);
      Pause(Duration);
      RestTone;
      Pause(Gap);
    end;
  end;

begin
  if not Game.Runtime.SoundDisabled then
  begin
    case Cue of
      0: begin
        Tone(524);
        Pause(300);
        Tone(660);
        Pause(150);
        Tone(784);
        Pause(150);
        RepeatTone(1048, 60, 15, 8);
        RepeatTone(1168, 60, 15, 8);
        Tone(1320);
        Pause(300);
        Tone(1168);
        Pause(300);
        Tone(1048);
        Pause(150);
        Tone(784);
        Pause(150);
        Tone(1048);
        Pause(150);
      end;

      1: RepeatTone(Game.Runtime.CueFrequency, 40, 10, 5);

      2: begin
        Tone(392);
        Pause(500);
        RepeatTone(440, 240, 10, 2);
        Tone(392);
        Pause(375);
        Tone(330);
        Pause(125);
        Tone(262);
        Pause(240);
      end;

      3: for CueStep := 1 to 50 do
      begin
        Tone(CueStep * 50);
        Pause(2);
      end;

      4: begin
        Tone(Game.Runtime.CueFrequency);
        Pause(100);
      end;

      5: Tone(0);

      6: begin
        Tone(3000);
        Pause(40);
      end;

      7: begin
        RepeatTone(220, 350, 25, 3);
        Tone(175);
        Pause(1500);
      end;
    end;

    EndTone;
  end;
end;

end.
