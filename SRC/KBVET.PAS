unit KBVet;
{$G+,R-,S-,I+,A+}

interface

uses KBTypes;

const
  VeteranInk = 11;
  VeteranPercent = 20;
  TrainingMessage = ' стали ~Bветеранами~F!';
  DamageMessage = 'Урон отряда увеличен на 20%.';

function TroopName(Species: byte; Trained: boolean): string;

function Veteran(Mask: word; Slot: byte): boolean;
function PlayerVeteran(Slot: byte): boolean;
procedure SetVeteran(var Mask: byte; Slot: byte; Value: boolean);
procedure SetPlayerVeteran(Slot: byte; Value: boolean);
procedure MoveVeteran(Source, Dest: byte);

procedure NewArmyStack(Slot, Species: byte; Count: word);
procedure RestoreArmyStack(Slot: byte; var Stack: TArmyStack; Trained: boolean);
procedure ClearArmySlot(Slot: byte);
procedure MoveArmyStack(Source, Dest: byte);
function ArmySlots: word;
function ControlledCount(Species: byte): word;
function Recruits: word;
function TrainVeterans: byte;
function TroopPower(Base: longint; Trained: boolean): longint;

implementation

uses KBState, KBTables;

function TroopName(Species: byte; Trained: boolean): string;
begin
  if Trained then TroopName := '~B' + CreatureDefinitions[Species].Name + '~-'
  else TroopName := CreatureDefinitions[Species].Name;
end;

function PlayerVeteran(Slot: byte): boolean;
begin
  PlayerVeteran := Game.Veterans.Player and (1 shl Slot) <> 0;
end;

{ Только для нового отряда. Пополнение сохраняет статус. }
procedure NewArmyStack(Slot, Species: byte; Count: word);
begin
  Game.Campaign.Army[Slot].Species := Species;
  Game.Campaign.Army[Slot].Count := Count;
  SetPlayerVeteran(Slot, false);
  Game.Campaign.Flags.ArmyAvailable := true;
end;

procedure RestoreArmyStack(Slot: byte; var Stack: TArmyStack; Trained: boolean);
begin
  Game.Campaign.Army[Slot] := Stack;
  SetPlayerVeteran(Slot, Trained);
  Stack.Species := 100;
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
  if Value then Game.Veterans.Player := Game.Veterans.Player or (1 shl Slot)
  else Game.Veterans.Player := Game.Veterans.Player and not (1 shl Slot);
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

function ControlledCount(Species: byte): word;
var
  Limit: longint;
begin
  Limit := (Game.Campaign.Leadership + Game.Campaign.LeadershipBonus) div
    CreatureDefinitions[Species].Defense;
  if Limit > 65535 then Limit := 65535;
  ControlledCount := Limit;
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
  TrainVeterans := 100;
  if Mask = 0 then Exit;
  Count := 0;
  for I := 0 to 9 do
    if Mask and (1 shl I) <> 0 then
    begin
      Slots[Count] := I;
      Inc(Count);
    end;
  I := Slots[Random(Count)];
  SetPlayerVeteran(I, true);
  TrainVeterans := Game.Campaign.Army[I].Species;
end;

function TroopPower(Base: longint; Trained: boolean): longint;
begin
  if Trained then Inc(Base, Base div (100 div VeteranPercent));
  TroopPower := Base;
end;

end.
