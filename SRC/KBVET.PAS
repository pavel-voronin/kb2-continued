unit KBVet;
{$G+,R-,S-,I+,A+}

interface

const
  VeteranInk = 11;
  VeteranPercent = 20;
  TrainingMessage = ' стали ~Bветеранами~F!';
  DamageMessage = 'Урон отряда увеличен на 20%.';

function TroopName(Species: byte; Trained: boolean): string;

function Veteran(Mask: word; Slot: byte): boolean;
function PlayerVeteran(Slot: byte): boolean;
procedure ClearArmySlot(Slot: byte);
procedure MoveArmyStack(Source, Dest: byte);
procedure SetVeteran(var Mask: byte; Slot: byte; Value: boolean);
procedure SetPlayerVeteran(Slot: byte; Value: boolean);
procedure MoveVeteran(Source, Dest: byte);
function ArmySlots: word;
function Recruits: word;
function TrainVeterans: byte;
function VeteranDamage(Damage: longint): longint;

implementation

uses KBState, KBTables;

function TroopName(Species: byte; Trained: boolean): string;
begin
  if Trained then TroopName := '~B' + CreatureDefinitions[Species].Name + '~-'
  else TroopName := CreatureDefinitions[Species].Name;
end;

function PlayerVeteran(Slot: byte): boolean;
begin
  PlayerVeteran := Veteran(Game.Veterans.Player, Slot);
end;

procedure ClearArmySlot(Slot: byte);
begin
  Game.Campaign.Army[Slot].Species := 100;
  SetPlayerVeteran(Slot, false);
end;

procedure MoveArmyStack(Source, Dest: byte);
begin
  Game.Campaign.Army[Dest] := Game.Campaign.Army[Source];
  Game.Campaign.Army[Source].Species := 100;
  MoveVeteran(Source, Dest);
end;

function Veteran(Mask: word; Slot: byte): boolean;
begin
  Veteran := Mask and (1 shl Slot) <> 0;
end;

procedure SetVeteran(var Mask: byte; Slot: byte; Value: boolean);
begin
  Mask := (Mask and not (1 shl Slot)) or (Ord(Value) shl Slot);
end;

procedure SetPlayerVeteran(Slot: byte; Value: boolean);
begin
  Game.Veterans.Player := (Game.Veterans.Player and not (1 shl Slot)) or
    (Word(Ord(Value)) shl Slot);
end;

procedure MoveVeteran(Source, Dest: byte);
begin
  SetPlayerVeteran(Dest, PlayerVeteran(Source));
  SetPlayerVeteran(Source, false);
end;

function ArmySlots: word;
var
  I, Mask: word;
begin
  Mask := 0;
  for I := 0 to 9 do
    if (Game.Campaign.Army[I].Species < 100) and (Game.Campaign.Army[I].Count > 0) then
      Mask := Mask or (1 shl I);
  ArmySlots := Mask;
end;

function Recruits: word;
begin
  Recruits := ArmySlots and not Game.Veterans.Player;
end;

function TrainVeterans: byte;
var
  I, Count: byte;
  Mask: word;
  Slots: array[0..9] of byte;
begin
  Mask := Recruits;
  Count := 0;
  for I := 0 to 9 do
    if Veteran(Mask, I) then
    begin
      Slots[Count] := I;
      Inc(Count);
    end;
  TrainVeterans := 100;
  if Count > 0 then
  begin
    I := Slots[Random(Count)];
    SetPlayerVeteran(I, true);
    TrainVeterans := Game.Campaign.Army[I].Species;
  end;
end;

function VeteranDamage(Damage: longint): longint;
begin
  VeteranDamage := Damage + Damage div (100 div VeteranPercent);
end;

end.
