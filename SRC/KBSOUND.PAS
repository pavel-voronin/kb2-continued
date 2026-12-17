unit KBSound;
{$G+,R-,S-,A+}

interface

procedure PlayCue(Cue: byte);

implementation

uses Crt, KBState, KBMusic;

procedure PlayCue(Cue: byte);
var
  CueStep: integer;

  procedure RepeatTone(Frequency, Duration, Gap, Count: word);
  var
    I: word;
  begin
    for I := 1 to Count do
    begin
      PlayTone(Cue, Frequency);
      Delay(Duration);
      RestTone;
      Delay(Gap);
    end;
  end;

begin
  if not Game.Runtime.SoundDisabled then
  begin
    case Cue of
      0: begin
        PlayTone(Cue, 524);
        Delay(300);
        PlayTone(Cue, 660);
        Delay(150);
        PlayTone(Cue, 784);
        Delay(150);
        RepeatTone(1048, 60, 15, 8);
        RepeatTone(1168, 60, 15, 8);
        PlayTone(Cue, 1320);
        Delay(300);
        PlayTone(Cue, 1168);
        Delay(300);
        PlayTone(Cue, 1048);
        Delay(150);
        PlayTone(Cue, 784);
        Delay(150);
        PlayTone(Cue, 1048);
        Delay(150);
      end;

      1: RepeatTone(Game.Runtime.CueFrequency, 40, 10, 5);

      2: begin
        PlayTone(Cue, 392);
        Delay(500);
        RepeatTone(440, 240, 10, 2);
        PlayTone(Cue, 392);
        Delay(375);
        PlayTone(Cue, 330);
        Delay(125);
        PlayTone(Cue, 262);
        Delay(240);
      end;

      3: for CueStep := 1 to 50 do
      begin
        PlayTone(Cue, CueStep * 50);
        Delay(2);
      end;

      4: begin
        PlayTone(Cue, Game.Runtime.CueFrequency);
        Delay(100);
      end;

      5: PlayTone(Cue, 0);

      6: begin
        PlayTone(Cue, 3000);
        Delay(40);
      end;

      7: begin
        RepeatTone(220, 350, 25, 3);
        PlayTone(Cue, 175);
        Delay(1500);
      end;
    end;

    EndTone;
  end;
end;

end.
