unit KBMap;
{$G+,R-,S-,I+,A+}

interface

uses KBTypes;

type
  TMapRow = array[0..65] of byte;
  TMapRows = array[0..65] of TMapRow;
  TMapPlaces = record
    Towns, Castles: array[1..5] of TPosition;
    Dwellings: array[0..7] of TPosition;
    QuestionCount: byte;
    Questions: array[1..18] of record
      Pos: TPosition;
      Wing, Ink: byte
    end
  end;

procedure PlaceMapNames(Island: byte; const Rows: TMapRows; var Places: TMapPlaces);

procedure ResetMapView;

procedure MapVisit(Island: byte);

implementation

uses KBReport, KBTables, KBUI, KBGfx, KBInput, Crt, KBState{$IFDEF LAPLAND}, LapState, LapText{$ENDIF};

const
  UnknownName = '?';
  Crown = #1;
  NameHeight = 9;
  LetterStep = 6;
  {$IFDEF LAPLAND}
  LapOffset = 33 - 18;  { Center of the overview minus center of Lapland. }
  {$ENDIF}

var
  RevealAll, ShowNames: boolean;

procedure ResetMapView;
begin
  RevealAll := false;
  ShowNames := false;
end;

procedure KnownNames(Island: byte; var TownsKnown, CastlesKnown: byte);

function Visited(const Journal: array of TContract): byte;
var
  K, Mask: byte;
begin
  Mask := 0;
  for K := 0 to High(Journal) do
  begin
    if Journal[K].Island = 0 then Break;
    if Journal[K].Island = Island then Mask := Mask or (1 shl (Journal[K].Slot - 1));
  end;
  Visited := Mask;
end;

begin
  {$IFDEF LAPLAND}
  if InLapland then
  begin
    TownsKnown := Ord(LapTownKnown);
    CastlesKnown := Ord(LapCastleKnown) or Game.Campaign.VisitedGarrisons[Island];
    Exit;
  end;
  {$ENDIF}
  { Space changes the visible area. Owning the chart supplies the names in either view. }
  if Game.Campaign.Flags.LocalMapOwned[Island] then
  begin
    TownsKnown := $1F;
    CastlesKnown := $1F;
  end
  else
  begin
    TownsKnown := Visited(Game.Campaign.VisitedTowns);
    CastlesKnown := Visited(Game.Campaign.VisitedCastles) or Game.Campaign.VisitedGarrisons[Island];
  end;
end;

function NameWidth(const S: string): byte;
begin
  { Leave two pixels between the crown and the name. }
  NameWidth := Length(S) * LetterStep + 1 + Ord(S[1] = Crown);
end;

procedure PlaceMapNames(Island: byte; const Rows: TMapRows; var Places: TMapPlaces);
type
  TBlock = record
    L, T, R, B: integer
  end;

var
  Blocks: array[1..4 + 18] of TBlock;
  Count, J: integer;
  TownsKnown, CastlesKnown: byte;

  procedure Question(AX, AY, Extra, InkColor: byte);
  begin
    Inc(Places.QuestionCount);
    with Places.Questions[Places.QuestionCount] do
    begin
      Pos.X := AX;
      Pos.Y := AY;
      Wing := Extra;
      Ink := InkColor;
    end;
  end;

  procedure Block(Left, Top, W, H, Pad: integer);
  begin
    Inc(Count);
    with Blocks[Count] do
    begin
      L := Left - Pad;
      T := Top - Pad;
      R := Left + W + Pad;
      B := Top + H + Pad;
    end;
  end;

  procedure Locate(AX, AY, Wing, W: integer; var Pos: TPosition);
  var
    CX, Top, Left, Right, Middle, Center, Best, K: integer;

    { Jump over the whole obstacle when sliding a name along a row. }
    function Shift(PX, PY: integer; Back: boolean): integer;
    var
      A, B: integer;
    begin
      for A := 1 to Count do
        with Blocks[A] do
          if (PY < B) and (PY + NameHeight > T) and (PX < R) and (PX + W > L) then
          begin
            if Back then Shift := L - W else Shift := R;
            Exit;
          end;

      for B := (PY - 1) div 3 to (PY + NameHeight) div 3 do
        for A := (PX - 1) div 4 to (PX + W) div 4 do
          if Rows[B, A] in [1..31] then
          begin
            if Back then Shift := A * 4 - W - 1 else Shift := A * 4 + 5;
            Exit;
          end;
      Shift := PX;
    end;

    procedure TryRow(PY: integer);
    var
      Base: integer;

      procedure Slide(Back: boolean);
      var
        PX, Next, Cost: integer;
      begin
        PX := Center;
        while (PX > 0) and (PX + W < 264) do
        begin
          Cost := Base + Abs(PX - Center);
          if PX > Right then Inc(Cost, 4 * (PX - Right))
          else if PX + W < Left then Inc(Cost, 4 * (Left - PX - W));
          if Cost >= Best then Exit;
          Next := Shift(PX, PY, Back);
          if Next = PX then
          begin
            Best := Cost;
            Pos.X := PX;
            Pos.Y := PY;
            Exit;
          end;
          PX := Next;
        end;
      end;

    begin
      if (PY < 1) or (PY + NameHeight >= 198) then Exit;
      Base := Abs(PY - Middle);
      if Base > 6 then Inc(Base, 4 * (Base - 6));
      if Base >= Best then Exit;
      Slide(true);
      Slide(false);
    end;

  begin
    Pos.X := 0;
    CX := AX * 4 + 2;
    Top := AY * 3;
    Left := CX - 2 - Wing;
    Right := CX + 2 + Wing;
    Middle := Top - 3;
    Center := CX - W div 2;
    if Center < 1 then Center := 1;
    if Center + W >= 264 then Center := 263 - W;
    Best := MaxInt;
    Block(Left, Top, Right - Left, 3, 2);
    TryRow(Top - NameHeight - 2);
    if Pos.X <> Center then TryRow(Top + 5);
    if Pos.X <> Center then
    begin
      { The closest available row touches an edge of a tile or a label. }
      TryRow(Middle);
      for K := 1 to Count do
      begin
        TryRow(Blocks[K].T - NameHeight);
        TryRow(Blocks[K].B);
      end;
      for K := 0 to 65 do
      begin
        TryRow(K * 3 - NameHeight - 1);
        TryRow(K * 3 + 4);
      end;
    end;
    Dec(Count);
    if Pos.X <> 0 then Block(Pos.X, Pos.Y, W, NameHeight, 2);
  end;

begin
  FillChar(Places, SizeOf(Places), 0);
  Count := 0;
  Block(128, 2, 8, 8, 1);
  Block(128, 188, 8, 8, 1);
  Block(256, 100, 8, 8, 1);
  with Game.Campaign.Hero do Block(X * 4, Y * 3, 4, 3, 1);

  KnownNames(Island, TownsKnown, CastlesKnown);
  for J := 1 to 5 do
    with Game.Campaign.Towns[Island, J] do
      if Rows[Y, X] = 7 then
        if TownsKnown and (1 shl (J - 1)) = 0 then Question(X, Y, 0, 15) else
        {$IFDEF LAPLAND}if InLapland then Locate(X, Y, 0, NameWidth(LapTownName), Places.Towns[J]) else{$ENDIF}
        Locate(X, Y, 0, NameWidth(TownNames[Name]), Places.Towns[J]);
  for J := 1 to 5 do
    with Game.Campaign.Castles[Island, J] do
      if Rows[Y, X] in [2, 18] then
        if CastlesKnown and (1 shl (J - 1)) = 0 then Question(X, Y, 4, 14) else
        {$IFDEF LAPLAND}if InLapland then Locate(X, Y, 4, NameWidth(LapCastleName), Places.Castles[J]) else{$ENDIF}
        if J = 1 then Locate(X, Y, 4, NameWidth(Crown + CastleNames[Name]), Places.Castles[J]) else
        Locate(X, Y, 4, NameWidth(CastleNames[Name]), Places.Castles[J]);
  for J := 0 to 7 do
    with Game.Campaign.Dwellings[Island, J] do
      if Rows[Y, X] = 8 then
        if Game.Campaign.VisitedDwellings[Island] and (1 shl J) = 0 then Question(X, Y, 0, 11) else
        Locate(X, Y, 0, NameWidth(CreatureDefinitions[Species].Name), Places.Dwellings[J]);

  { Keep the positions of known names. Place question marks in the space left. }
  for J := 1 to Places.QuestionCount do
    with Places.Questions[J] do
      Locate(Pos.X, Pos.Y, Wing, NameWidth(UnknownName), Pos);
end;

procedure PaintName(PX, PY, Ink: byte; const S: string);
const
  SmallFont: array[128..162, 0..6] of byte = (
    (14,17,17,31,17,17,17) { Ä },
    (31,16,16,30,17,17,30) { Å },
    (30,17,17,30,17,17,30) { Ç },
    (31,16,16,16,16,16,16) { É },
    ( 7, 9, 9, 9, 9,31,17) { Ñ },
    (31,16,16,30,16,16,31) { Ö },
    (21,21,21,14,21,21,21) { Ü },
    (14,17, 1, 6, 1,17,14) { á },
    (17,17,19,21,25,17,17) { à },
    (10, 4,17,19,21,25,17) { â },
    (17,18,20,24,20,18,17) { ä },
    ( 7, 9, 9, 9, 9, 9,17) { ã },
    (17,27,21,21,17,17,17) { å },
    (17,17,17,31,17,17,17) { ç },
    (14,17,17,17,17,17,14) { é },
    (31,17,17,17,17,17,17) { è },
    (30,17,17,30,16,16,16) { ê },
    (14,17,16,16,16,17,14) { ë },
    (31, 4, 4, 4, 4, 4, 4) { í },
    (17,17,17,15, 1,17,14) { ì },
    ( 4,14,21,21,21,14, 4) { î },
    (17,17,10, 4,10,17,17) { ï },
    (18,18,18,18,18,31, 1) { ñ },
    (17,17,17,15, 1, 1, 1) { ó },
    (21,21,21,21,21,21,31) { ò },
    (21,21,21,21,21,31, 1) { ô },
    ( 0, 0, 0, 0, 0, 0, 0) { ö },
    (17,17,17,25,21,21,25) { õ },
    (16,16,16,30,17,17,30) { ú },
    (14,17, 1, 7, 1,17,14) { ù },
    (18,21,21,29,21,21,18) { û },
    (15,17,17,15, 5, 9,17) { ü },
    ( 0, 0, 0,31, 0, 0, 0) { - },
    (14,17, 1, 2, 4, 0, 4) { ? },
    ( 4,21,21,31,31, 0,31) { Crown });
var
  Bits: array[0..8, 0..8] of byte;
  W, Bit, Column, Last, N, Line, C: byte;
  Mask, Offset: word;
  Latch: byte;
begin
  {$IFDEF LAPLAND}
  if InLapland then
  begin
    Inc(PX, LapOffset * 4);
    Inc(PY, LapOffset * 3);
  end;
  {$ENDIF}
  W := NameWidth(S);
  FillChar(Bits, SizeOf(Bits), 0);
  Bit := (PX and 7) + 1;
  for N := 1 to Length(S) do
  begin
    C := Ord(S[N]);
    case S[N] of
      {$IFDEF LAPLAND}
      { The map font has only capitals. Read the mixed-case names in CP866. }
      #160..#175: Dec(C, 32);
      #224..#239: Dec(C, 80);
      {$ENDIF}
      'A': C := Ord('Ä');
      'C': C := Ord('ë');
      'H': C := Ord('ç');
      'K': C := Ord('ä');
      'M': C := Ord('å');
      '-': C := 160;
      UnknownName: C := 161;
      Crown: C := 162;
    end;
    Column := Bit shr 3;
    for Line := 1 to 7 do
    begin
      Mask := Word(SmallFont[C, Line - 1]) shl (11 - (Bit and 7));
      Bits[Line, Column] := Bits[Line, Column] or Hi(Mask);
      Bits[Line, Column + 1] := Lo(Mask);
    end;
    Inc(Bit, LetterStep);
    if S[N] = Crown then Inc(Bit);
  end;

  { Write the bitmap to the ink planes and zero to the other planes.
    The EGA latches preserve the pixels outside the two ends. }
  PortW[$3CE] := (Word(15 xor Ink) shl 8) or 1;
  Last := ((PX and 7) + W - 1) shr 3;
  for Column := 0 to Last do
  begin
    Mask := 255;
    if Column = 0 then Mask := Mask shr (PX and 7);
    if Column = Last then Mask := Mask shl (7 - ((PX + W - 1) and 7));
    PortW[$3CE] := (Mask shl 8) or 8;
    Offset := Game.Runtime.PicturePage + (72 + PY) * 80 + 15 + (PX shr 3) + Column;
    for Line := 0 to NameHeight - 1 do
    begin
      Latch := Mem[$A000:Offset];
      Mem[$A000:Offset] := Bits[Line, Column];
      Inc(Offset, 80);
    end;
  end;
end;

procedure MapVisit(Island: byte);
label
  Render;

const
  XCaption = 'X:';
  YCaption = 'Y:';
  NorthCaption = 'ë';
  SouthCaption = 'û';
  WestCaption = 'á';
  EastCaption = 'B';

  { Tile numbers 0..31, then sand, water, forest and mountains. }
  Hidden = 255;
  MapColor: array[0..95] of byte = (
    10,15, 8,15, 7,13, 0, 1, 5,15,15, 5,13, 0,15, 0,
     0, 0, 7, 0, 0, 0, 8, 1, 0, 0, 0, 0,13, 0, 0, 0,
    14,14,14,14,14,14,14,14,14,14,14,14,14,14,14,14,
     9, 9, 9, 9, 9, 9, 9, 9, 9, 9, 9, 9, 9, 9, 9, 9,
     2, 2, 2, 2, 2, 2, 2, 2, 2, 2, 2, 2, 2, 2, 2, 2,
     6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6, 6);

var
  X, Y, Index, Target: word;
  Row: TMapRow;
  Rows: TMapRows;
  Places: array[boolean] of TMapPlaces;
  Positioned: array[boolean] of boolean;
  ShowAll: boolean;
  Color, I: byte;

{ Both the screen and F5 use this row of visible tiles. }
procedure CollectRow(Line: word; var Tiles: TMapRow);
var
  Start: word;
  Full, HasActors: boolean;
  Slot: byte;

  procedure Actor(AX, AY, Code, Under: byte; Known: boolean);
  begin
    if (AY <> Line) or (AX > 65) or (Game.Campaign.Map[Island, AX, AY] <> Code) then Exit;
    if (Abs(Integer(AX) - Game.Campaign.Hero.X) <= 2) and
      (Abs(Integer(AY) - Game.Campaign.Hero.Y) <= 2) then Tiles[AX] := Code
    else if Known and (Tiles[AX] <> Hidden) then Tiles[AX] := Code
    else if Game.Campaign.Flags.Discovery[Island, AX, AY] then Tiles[AX] := Under;
  end;

begin
  Start := Index + Line;
  Full := ShowAll;
  HasActors := false;
  asm
    mov si, Start
    les di, Tiles
    mov ah, Full
    mov cx, 66
  @Tile:
    mov al, byte ptr Game.Campaign.Flags.Discovery[si]
    or al, al
    jnz @Explored
    or ah, ah
    jnz @Chart
    mov al, Hidden
    jmp @Save
  @Chart:
    mov al, byte ptr Game.Campaign.Map[si]
    cmp al, 9
    je @Grass
    cmp al, 10
    je @Grass
    jmp @Visible
  @Explored:
    mov al, byte ptr Game.Campaign.Map[si]
  @Visible:
    cmp al, 96
    jb @Known
    mov al, 16
    jmp @Save
  @Known:
    cmp al, 5
    je @Actor
    cmp al, 12
    je @Actor
    cmp al, 28
    jne @Save
  @Actor:
    mov HasActors, 1
  @Grass:
    xor al, al
  @Save:
    stosb
    add si, 66
    loop @Tile
  end;
  if HasActors then
  begin
    with Game.World.WizardPosition do Actor(X, Y, 12, 0, false);
    with Game.World.MagePosition do Actor(X, Y, 28, MageItem, false);
    for Slot := 0 to 20 do
      with Game.Campaign.WanderingArmies[Island, Slot] do
        if Y = Line then Actor(X, Y, 5, ArmyItems[Island, Slot], Slot in KnownArmies[Island]);
  end;
end;

procedure PrintMap;

const
  Name1 = 'êAÇçéãÖëúÖ';
  Name2 = 'áÄÅéãéíàü';
  Name3 = 'íÄâÉÄçàü';
  Name4 = 'Äãúèàü';
  Name5 = 'CÄïÄêàü';

var
  X, Y, I, Kind, Tile: byte;
  K: word;

begin
  {$I-} Write(Game.Runtime.Lst,#7); {$I+}
  if IOResult = 0 then
  begin
    Write(Game.Runtime.Lst, #14);

    case Island of
      1: WriteLn(Game.Runtime.Lst, Name1);
      2: WriteLn(Game.Runtime.Lst, Name2);
      3: WriteLn(Game.Runtime.Lst, Name3);
      4: {$IFDEF LAPLAND}if InLapland then WriteLn(Game.Runtime.Lst, LapCaption) else{$ENDIF}
         WriteLn(Game.Runtime.Lst, Name4);
      5: WriteLn(Game.Runtime.Lst, Name5);
    end;

    WriteLn(Game.Runtime.Lst);
    Write(Game.Runtime.Lst, #27, 'A', #8);
    Write(Game.Runtime.Lst, #27, 'K', #194, #1);

    for K := 1 to 450 do Write(Game.Runtime.Lst, #1);
    WriteLn(Game.Runtime.Lst);
    for Y := 5 to 60 do
    begin
      Write(Game.Runtime.Lst, #27, 'K', #194, #1, #255);

      CollectRow(Y, Row);
      for X := 5 to 60 do
      begin
        Tile := Row[X];
        if Tile <> Hidden then
        begin
          case Tile of
            0, 32..47: Kind := 1;
            14, 4, 48..63: Kind := 3;
            64..79: Kind := 4;
            80..95: Kind := 5;
            1..3: Kind := 2;
            18: Kind := 2;
            7: Kind := 2;
            8, 11: Kind := 6;
            5, 12, 28: Kind := 9;
            22: Kind := 8;
          else Kind := 7;
          end;

          for I := 0 to 7 do Write(Game.Runtime.Lst, Chr(PrinterColumnPatterns[Kind, I]));
        end
        else for I := 0 to 7 do Write(Game.Runtime.Lst, #0);
      end;

      WriteLn(Game.Runtime.Lst, #255);
    end;

    Write(Game.Runtime.Lst, #27, 'K', #194, #1);
    for K := 1 to 450 do Write(Game.Runtime.Lst, #128);
    WriteLn(Game.Runtime.Lst);
  end;
end;

procedure DrawMapCursor(Color: byte);
var
  I: byte;

begin
  for I := 0 to 2 do DrawLine(X, Y + I, X + 3, Y + I, Color);
end;

{ Cache the coordinates separately for explored terrain and the chart.
  Reopening the map takes account of new discoveries and moved objects. }
procedure DrawNames;
var
  J: byte;
begin
  if not Positioned[ShowAll] then
  begin
    PlaceMapNames(Island, Rows, Places[ShowAll]);
    Positioned[ShowAll] := true;
  end;
  PortW[$3C4] := $0F02;
  PortW[$3CE] := 0;
  for J := 1 to 5 do
    with Places[ShowAll].Towns[J] do
      if X <> 0 then
        {$IFDEF LAPLAND}if InLapland then PaintName(X, Y, 15, LapTownName) else{$ENDIF}
        PaintName(X, Y, 15, TownNames[Game.Campaign.Towns[Island, J].Name]);
  for J := 1 to 5 do
    with Places[ShowAll].Castles[J] do
      if X <> 0 then
        {$IFDEF LAPLAND}if InLapland then PaintName(X, Y, 14, LapCastleName) else{$ENDIF}
        if J = 1 then PaintName(X, Y, 14, Crown + CastleNames[Game.Campaign.Castles[Island, J].Name]) else
        PaintName(X, Y, 14, CastleNames[Game.Campaign.Castles[Island, J].Name]);
  for J := 0 to 7 do
    with Places[ShowAll].Dwellings[J] do
      if X <> 0 then PaintName(X, Y, 11, CreatureDefinitions[Game.Campaign.Dwellings[Island, J].Species].Name);
  for J := 1 to Places[ShowAll].QuestionCount do
    with Places[ShowAll].Questions[J] do
      if Pos.X <> 0 then PaintName(Pos.X, Pos.Y, Ink, UnknownName);
  PortW[$3CE] := 1;
  PortW[$3CE] := $FF08;
end;

begin
  FillChar(Positioned, SizeOf(Positioned), 0);
  DrawDialog(104, 56, 392, 286);

  if Game.Campaign.Flags.LocalMapOwned[Island] then HeaderPrompt(4)
  else HeaderPrompt(32);
  DrawLine(105, 70, 391, 70, 15);
  DrawLine(105, 272, 391, 272, 15);
  DrawLine(105, 69, 391, 69, 7);
  DrawLine(105, 71, 391, 71, 7);
  DrawLine(105, 271, 391, 271, 7);
  DrawLine(105, 273, 391, 273, 7);
  {$IFDEF LAPLAND}
  if InLapland then
  begin
    MapColor[0] := 7;
    DrawText(false, 26, 60, LapCaption);
  end
  else
  {$ENDIF}
  DrawIslandName(Island, 26, 60, true);
  DrawText(false, 20, 276, XCaption);
  Str(Game.Campaign.Hero.X, Game.Runtime.TextBuffer);
  DrawText(false, 23, 276, Game.Runtime.TextBuffer);
  DrawText(false, 37, 276, YCaption);
  Str(Game.Campaign.Hero.Y, Game.Runtime.TextBuffer);
  DrawText(false, 40, 276, Game.Runtime.TextBuffer);
Render:
  ShowAll := RevealAll and Game.Campaign.Flags.LocalMapOwned[Island];
  Index := (Island - 1) * 66 * 66;
  Target := Game.Runtime.PicturePage + 72 * 80 + 15;
  for Y := 0 to 65 do
  begin
    CollectRow(Y, Row);
    Move(Row, Rows[Y], SizeOf(Row));
    {$IFDEF LAPLAND}
    if InLapland then
    begin
      { Keep Rows in world coordinates for labels. Only the unused ocean
        beyond the 33 by 33 map wraps around to the top and left. }
      Move(Rows[Y, 0], Row[LapOffset], 66 - LapOffset);
      Move(Rows[Y, 66 - LapOffset], Row[0], LapOffset);
      Target := Game.Runtime.PicturePage + 72 * 80 + 15 + (Y + LapOffset) mod 66 * 240;
    end;
    {$ENDIF}
    asm
      lea si, Row
      lea bx, MapColor
      mov cx, 66
    @Color:
      mov al, ss:[si]
      cmp al, Hidden
      jne @PaintTile
      xor al, al
      jmp @Store
    @PaintTile:
      xlat
    @Store:
      mov ss:[si], al
      inc si
      loop @Color

      mov ax, $a000
      mov es, ax
      mov dx, $3c4
      mov bl, 8
    @Plane:
      mov ah, bl
      mov al, 2
      out dx, ax
      lea si, Row
      mov di, Target
      mov cx, 33
    @Pair:
      xor al, al
      test ss:[si], bl
      jz @Right
      mov al, $f0
    @Right:
      test ss:[si+1], bl
      jz @Paint
      or al, $0f
    @Paint:
      mov es:[di+80], al
      mov es:[di+160], al
      stosb
      add si, 2
      loop @Pair
      shr bl, 1
      jne @Plane
    end;
    Inc(Target, 240);
  end;

  X := Game.Campaign.Hero.X * 4 + 120;
  Y := Game.Campaign.Hero.Y * 3 + 72;
  {$IFDEF LAPLAND}
  if InLapland then
  begin
    Inc(X, LapOffset * 4);
    Inc(Y, LapOffset * 3);
  end;
  {$ENDIF}
  DrawText(false, 31, 74, NorthCaption);
  DrawText(false, 31, 260, SouthCaption);
  DrawText(false, 14, 172, WestCaption);
  DrawText(false, 47, 172, EastCaption);
  if ShowNames then DrawNames;

  repeat
    Color := 12;
    repeat
      DrawMapCursor(Color);
      Color := Color xor 8;
      I := 25;
      while (I <> 0) and not BIOSKeyPressed do
      begin
        Delay(2);
        Dec(I);
      end;
    until I <> 0;
    Game.Runtime.LastScan := ReadScanCode;

    if Game.Runtime.LastScan = 23 then
    begin
      ShowNames := not ShowNames;
      if ShowNames then DrawNames else goto Render;
    end;

    if Game.Runtime.LastScan = 63 then
    begin
      PrintMap;
      goto Render
    end;

    if (Game.Runtime.LastScan = 57) and Game.Campaign.Flags.LocalMapOwned[Island] then
    begin
      RevealAll := not RevealAll;
      goto Render;
    end;
  until Game.Runtime.LastScan in [1, 50];
  {$IFDEF LAPLAND}MapColor[0] := 10;{$ENDIF}
  HeaderPrompt(0);
end;

begin
  ResetMapView;
end.
