unit KBSave;
{ Сохраняет прежний формат KB2.DAT: флаги упакованы побитово. }
{$G+,R-,S-,I+,A+}

interface

uses KBState;

const
  LegacyFlagBytes = SizeOf(TCampaignFlags);
  LegacyDataBytes = SizeOf(TCampaignState) - LegacyFlagBytes;
  LegacyDataWords = LegacyDataBytes div 2;
  LegacyPackedBytes = (LegacyFlagBytes + 7) div 8;
  LegacySaveBytes = LegacyPackedBytes + LegacyDataBytes;
  ItemBytes = SizeOf(ArmyItems);
  ExtendedSaveBytes = LegacySaveBytes + 4 + ItemBytes;
  { "KB2", версия 1, затем по байту на каждый отряд. }
  ItemSignature = $424B;
  ItemVersion = $0132;
  { "KB2S", version 1: the hero is on the ship. }
  ShipSignature = $5332;
  ShipVersion = 1;
  ShipBytes = 5;
  { KB2V, version 1: hero, wizards and castle garrisons. }
  VeteranHeader: array[1..3] of word = (ItemSignature, $5632, $0501);
  VeteranDataBytes = SizeOf(TVeterans);
  VeteranBytes = SizeOf(VeteranHeader) + VeteranDataBytes;
  { KB2A, version 1: 21 known army slots per island. }
  ArmySignature = $4132;
  ArmyVersion = 1;
  KnownBytes = SizeOf(KnownArmies);
  ArmyBytes = 5 + KnownBytes;

procedure PrepareSave;
function WriteCampaign(StripRoamers: boolean): boolean;
procedure ReadCampaign;

implementation

uses KBTables, KBFiles, KBVet, KBTitles{$IFDEF LAPLAND}, LapState{$ENDIF};

{ Новые секции заканчиваются длиной данных, чтобы прочитать их с конца
  и передать прежнему загрузчику ровно его часть файла. }
const
  TitleSignature = $5432;  { KB2T }
  EventSignature = $5832;  { KB2X }
  SectionVersion = 1;

type
  TSaveBuffer = array[0..46799] of byte;
  TSection = packed record
    Prefix, Kind: word;
    Version: byte;
  end;

procedure PrepareSave;
var
  I: byte;

begin
  Game.Campaign.ArchivedIsland := Game.Campaign.Island;
  Game.Campaign.ArchiveMarker := 0;

  for I := 25 to 29 do Game.Campaign.Mutants[I] := CreatureDefinitions[I];
end;

function WriteCampaign(StripRoamers: boolean): boolean;
var
  Written, SaveVeterans, SaveArmies: boolean;
  Island, Slot: byte;
  WizardCell, MageCell, SaveBytes: word;
  Buffer: ^TSaveBuffer;
{$IFDEF LAPLAND}
  EventBytes: word;
{$ENDIF}

procedure FinishSection(Kind, Count: word);
var
  Section: TSection;

begin
  Section.Prefix := ItemSignature;
  Section.Kind := Kind;
  Section.Version := SectionVersion;
  Move(Section, Buffer^[SaveBytes], SizeOf(Section));
  Inc(SaveBytes, SizeOf(Section) + Count);
  Move(Count, Buffer^[SaveBytes], SizeOf(Count));
  Inc(SaveBytes, SizeOf(Count));
end;

function SavedCell(X, Y: byte): word;
begin
  SavedCell := LegacyPackedBytes + Ofs(Game.Campaign.Map[Game.Campaign.Island, X, Y]) -
    Ofs(Game.Campaign.VisitedCastles);
end;

begin
  Written := false;
{$IFDEF LAPLAND}
  if InLapland then StripRoamers := false;
  BeforeLapSave;
{$ENDIF}
  Game.Campaign.DamageBonus := 0;
  SaveVeterans := (Game.Veterans.Player <> 0) or (Game.Veterans.Wizards <> 0);
  for Island := 1 to 5 do
    for Slot := 1 to 5 do if Game.Veterans.Castles[Island, Slot] <> 0 then SaveVeterans := true;
  SaveArmies := false;
  for Island := 1 to 5 do if KnownArmies[Island] <> [] then SaveArmies := true;
  if StripRoamers then
  begin
    WizardCell := SavedCell(Game.World.WizardPosition.X, Game.World.WizardPosition.Y);
    MageCell := SavedCell(Game.World.MagePosition.X, Game.World.MagePosition.Y);
  end;
  asm
    lea si, Game.Campaign.Flags.Discovery
    lea di, Game.Runtime.PictureBanks
    add di, 16
    mov ax, [di]
    mov bx, [di+2]
    mov es, bx
    mov di, ax
    mov SaveBytes, di
    mov cx, LegacyFlagBytes
    xor bh, bh
    inc bh
    xor ah, ah

@Pack:
    lodsb
    or al, al
    je @Empty
    or ah, bh

@Empty:
    rol bh, 1
    jnc @Next
    mov al, ah
    xor ah, ah
    stosb

@Next:
    loop @Pack
    mov al, ah
    stosb
    lea si, Game.Campaign.VisitedCastles
    mov cx, LegacyDataWords
    rep movsw

    cmp StripRoamers, 0
    je @Items
    mov bx, di
    sub bx, LegacySaveBytes
    add bx, WizardCell
    cmp byte ptr es:[bx], 12
    jne @Mage
    mov byte ptr es:[bx], 0
@Mage:
    mov bx, di
    sub bx, LegacySaveBytes
    add bx, MageCell
    cmp byte ptr es:[bx], 28
    jne @Items
    mov al, MageItem
    mov byte ptr es:[bx], al

@Items:
    lea si, ArmyItems
    mov cx, ItemBytes
@CheckItem:
    lodsb
    or al, al
    jne @WriteItems
    loop @CheckItem
    jmp @Ship

@WriteItems:
    mov ax, ItemSignature
    stosw
    mov ax, ItemVersion
    stosw
    lea si, ArmyItems
    mov cx, ItemBytes
    rep movsb

@Ship:
    cmp Game.Runtime.HeroOnShip, 0
    je @Veterans
    mov ax, ItemSignature
    stosw
    mov ax, ShipSignature
    stosw
    mov al, ShipVersion
    stosb

@Veterans:
    cmp SaveVeterans, 0
    je @Armies
    lea si, VeteranHeader
    mov cx, 3
    rep movsw
    lea si, Game.Veterans
    mov cx, VeteranDataBytes
    rep movsb

@Armies:
    cmp SaveArmies, 0
    je @Sections
    mov ax, ItemSignature
    stosw
    mov ax, ArmySignature
    stosw
    mov al, ArmyVersion
    stosb
    lea si, KnownArmies
    mov cx, KnownBytes
    rep movsb

@Sections:
    sub di, SaveBytes
    mov SaveBytes, di
  end;

  Buffer := Game.Runtime.PictureBanks[4];
  if TitleMask <> 0 then
  begin
    Buffer^[SaveBytes + SizeOf(TSection)] := TitleMask;
    FinishSection(TitleSignature, SizeOf(TitleMask));
  end;
{$IFDEF LAPLAND}
  EventBytes := WriteLapData(Buffer^[SaveBytes + SizeOf(TSection)]);
  if EventBytes <> 0 then FinishSection(EventSignature, EventBytes);
{$ENDIF}
  asm
    lea dx, Game.Runtime.DataFileName
    mov bx, dx
    inc dx
    mov al, [bx]
    xor ah, ah
    add bx, ax
    inc bx
    mov al, 0
    mov [bx], al
    xor cx, cx
    mov ah, 3ch
    int 21h
    jc @Finished
    mov bx, ax
    mov cx, SaveBytes
    push ds
    lds dx, dword ptr Game.Runtime.PictureBanks[16]
    mov ah, 40h
    push cx
    int 21h
    pop cx
    jc @Close
    cmp ax, cx
    jne @Close
    mov Written, 1

@Close:
    mov ah, 3eh
    int 21h
    pop ds
    jnc @Finished
    mov Written, 0

@Finished:
  end;

{$IFDEF LAPLAND}
  AfterLapSave;
{$ENDIF}
  WriteCampaign := Written;

  LoadResourceFile(Game.Runtime.PictureBanks[4], Game.Runtime.IslandPictureFileName);
end;

procedure ReadCampaign;
var
  Loaded, Aboard, HasVeterans: boolean;
  BytesRead, EventBytes, EventStart: word;
  I: byte;
  Buffer: ^TSaveBuffer;

function TakeSection(Kind: word): word;
var
  Count, Start: word;
  Section: TSection;

begin
  TakeSection := 0;
  if BytesRead < LegacySaveBytes + SizeOf(Section) + SizeOf(Count) then Exit;
  Move(Buffer^[BytesRead - SizeOf(Count)], Count, SizeOf(Count));
  Start := BytesRead - SizeOf(Section) - SizeOf(Count);
  if Count > Start - LegacySaveBytes then Exit;
  Dec(Start, Count);
  Move(Buffer^[Start], Section, SizeOf(Section));
  if (Section.Prefix = ItemSignature) and (Section.Kind = Kind) and
    (Section.Version = SectionVersion) then
  begin
    BytesRead := Start;
    TakeSection := Count;
  end;
end;

begin
  Loaded := false;
  Aboard := false;
  HasVeterans := false;
  asm
    mov ax, ds
    mov es, ax
    lea dx, Game.Runtime.DataFileName
    mov bx, dx
    inc dx
    mov al, [bx]
    xor ah, ah
    add bx, ax
    inc bx
    mov al, 0
    mov [bx], al
    mov ax, 3d00h
    int 21h
    jc @Finished
    mov bx, ax
    xor cx, cx
    xor dx, dx
    mov ax, 4202h
    int 21h
    mov si, ax
    mov ax, 4200h
    int 21h
    lea di, Game.Runtime.PictureBanks
    mov dx, [di]
    mov cx, [di+2]
    mov ds, cx
    mov ah, 3fh
    mov cx, si
    int 21h
    mov BytesRead, ax
    mov ah, 3eh
    int 21h
    mov ax, es
    mov ds, ax
    mov Loaded, 1
@Finished:
  end;

  if not Loaded then Exit;
  Buffer := Game.Runtime.PictureBanks[0];
  EventBytes := TakeSection(EventSignature);
  EventStart := BytesRead + SizeOf(TSection);
  ResetTitles;
  if TakeSection(TitleSignature) = SizeOf(TitleMask) then
    TitleMask := Buffer^[BytesRead + SizeOf(TSection)];
  asm
    mov ax, ds
    mov es, ax
    lds dx, dword ptr Game.Runtime.PictureBanks[0]
    mov si, dx
    lea di, Game.Campaign.Flags.Discovery
    mov cx, LegacyFlagBytes
    inc cx
    xor bh, bh
    inc bh
    jmp @ReadPacked

@Unpack:
    xor ah, ah
    test al, bh
    je @Store
    inc ah

@Store:
    mov es:[di], ah
    inc di
    rol bh, 1
    jnc @Continue

@ReadPacked:
    lodsb

@Continue:
    loop @Unpack
    lea di, Game.Campaign.VisitedCastles
    mov cx, LegacyDataWords
    rep movsw
    lea di, ArmyItems
    mov cx, ItemBytes
    xor al, al
    rep stosb
    lea di, Game.Veterans
    mov cx, VeteranDataBytes
    rep stosb
    lea di, KnownArmies
    mov cx, KnownBytes
    rep stosb
    cmp BytesRead, LegacySaveBytes + ArmyBytes
    jb @ReadVeterans
    push si
    mov si, dx
    add si, BytesRead
    sub si, ArmyBytes
    lodsw
    cmp ax, ItemSignature
    jne @IgnoreArmies
    lodsw
    cmp ax, ArmySignature
    jne @IgnoreArmies
    lodsb
    cmp al, ArmyVersion
    jne @IgnoreArmies
    lea di, KnownArmies
    mov cx, KnownBytes
    rep movsb
    sub BytesRead, ArmyBytes
@IgnoreArmies:
    pop si
@ReadVeterans:
    cmp BytesRead, LegacySaveBytes + VeteranBytes
    jb @OldSections
    push si
    mov si, dx
    add si, BytesRead
    sub si, VeteranBytes
    lea di, VeteranHeader
    mov cx, 3
    repe cmpsw
    jne @IgnoreVeterans
    lea di, Game.Veterans
    mov cx, VeteranDataBytes
    rep movsb
    sub BytesRead, VeteranBytes
    mov HasVeterans, 1
@IgnoreVeterans:
    pop si
@OldSections:
    cmp BytesRead, LegacySaveBytes + ShipBytes
    je @ReadShip
    cmp BytesRead, ExtendedSaveBytes + ShipBytes
    je @ReadItems
    cmp BytesRead, ExtendedSaveBytes
    jne @Loaded
@ReadItems:
    lodsw
    cmp ax, ItemSignature
    jne @Loaded
    lodsw
    cmp ax, ItemVersion
    jne @Loaded
    mov cx, ItemBytes
@ValidateItem:
    lodsb
    or al, al
    je @NextItem
    cmp al, 9
    je @NextItem
    cmp al, 10
    jne @Loaded
@NextItem:
    loop @ValidateItem
    sub si, ItemBytes
    lea di, ArmyItems
    mov cx, ItemBytes
    rep movsb
    cmp BytesRead, ExtendedSaveBytes
    je @Loaded
@ReadShip:
    lodsw
    cmp ax, ItemSignature
    jne @Loaded
    lodsw
    cmp ax, ShipSignature
    jne @Loaded
    lodsb
    cmp al, ShipVersion
    jne @Loaded
    mov Aboard, 1
@Loaded:
    mov ax, es
    mov ds, ax
  end;

  Game.Runtime.HeroOnShip := Aboard and Game.Campaign.Flags.ShipOwned;
  MageItem := 0;
  Game.Campaign.Flags.ArmyAvailable := false;
  for I := 0 to 9 do
    if Game.Campaign.Army[I].Species < 100 then
      if Game.Campaign.Army[I].Count = 0 then
        Game.Campaign.Army[I].Species := 100
      else
        Game.Campaign.Flags.ArmyAvailable := true;
  if not HasVeterans and (Game.Campaign.DamageBonus <> 0) then I := TrainVeterans;
  Game.Campaign.DamageBonus := 0;
{$IFDEF LAPLAND}
  ReadLapData(Buffer^[EventStart], EventBytes);
{$ENDIF}
end;

end.
