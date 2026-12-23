unit KBEcon;
{$G+,R-,S-,I+,A+}

interface

const
  HireColumn = 47;

function PaymentFailed(Cost: longint): boolean;
function ReadQuantity(var Quantity: longint): boolean;
procedure BuyQuantity(Capacity, Price: word; var Destination, Stock: word);
procedure BuyByteQuantity(Capacity, Price: word; var Destination: word; var Stock: byte);

implementation

uses KBHud, KBUI, KBGfx, KBSound, KBInput, KBState, KBRandom;

function PaymentFailed(Cost: longint): boolean;
var
  Page: word;

begin
  if Game.Campaign.Gold >= Cost then
  begin
    Game.Campaign.Gold := Game.Campaign.Gold - Cost;
    PaymentFailed := false;
    Page := Game.Runtime.PicturePage;
    Game.Runtime.PicturePage := 0;
    RefreshGold;
    Game.Runtime.PicturePage := Page;
  end
  else
  begin
    PaymentFailed := true;
    ShowNotice(1);
  end;
end;

function ReadQuantity(var Quantity: longint): boolean;

const
  Caption = 'C'#170#174#171#236#170#174'?';

var
  Column: byte;

begin
  HeaderPrompt(7);
  if Game.Runtime.PicturePage = FieldOrigin then Column := HireColumn else Column := 52;
  DialogText(false, Column - Length(Caption) - 1, DialogFooter, Caption);
  Game.Runtime.QuantityText := DialogInput(Column, DialogFooter, 6, true);
  ReadQuantity := Game.Runtime.LastScan <> 27;
  Val(Game.Runtime.QuantityText, Quantity, Game.World.GenerationCount);
end;

procedure BuyQuantity(Capacity, Price: word; var Destination, Stock: word);
var
  Quantity, Cost: longint;

begin
  if ReadQuantity(Quantity) then
    if Stock >= Quantity then
      if Capacity >= Quantity then
      begin
        if Game.Campaign.Gold > 5000 then Cost := Price * Quantity
        else Cost := RandomLong(Price * Quantity);

        if PaymentFailed(Cost) then Game.Runtime.LastScan := 27
        else
        begin
          Game.Runtime.CueFrequency := Cost div 10;
          PlayCue(4);
          Destination := Destination + Quantity;
          Stock := Stock - Quantity;
        end;
      end;
end;

procedure BuyByteQuantity(Capacity, Price: word; var Destination: word; var Stock: byte);
var
  Temporary: word;

begin
  Temporary := Stock;
  BuyQuantity(Capacity, Price, Destination, Temporary);
  Stock := Temporary;
end;
end.
