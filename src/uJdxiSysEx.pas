unit uJdxiSysEx;

{$IFDEF FPC}
  {$MODE Delphi}
{$ENDIF}

{ De SysEx van de Roland JD-Xi (MIDI Implementation 1.00, mei 2015): model-ID 00 00 00 0E,
  adressen en groottes van vier bytes. De berichten zelf (RQ1, DT1, checksum) komen uit
  uRolandSysEx; hier staan de blokken van de parameterkaart (blz. 8) met hun adres en grootte,
  het in nibbles verdelen van waarden die meer dan 7 bits nodig hebben, en het herkennen van de
  Identity Reply. Geen UI en geen MIDI-poorten.

  Adressen zijn zoals in uRolandSysEx een Integer met 7 bits per adresbyte, dus 18 00 02 03 is
  ($18 shl 21) or (2 shl 7) or 3. Een offset uit de tabellen ("01 0D") telt op dezelfde manier
  mee: 1 * 128 + $0D. }

interface

uses
{$IFDEF FPC}
  SysUtils,
{$ELSE}
  System.SysUtils,
{$ENDIF}
  uRolandSysEx, uMidiMessages;

type
  { Het soort blok: bepaalt welke parametertabel erbij hoort. }
  TJdxiBlockKind = (
    jbSystemCommon, jbSystemController,
    jbProgramCommon, jbVocalEffect, jbEffect1, jbEffect2, jbDelay, jbReverb,
    jbPart, jbZone, jbController,
    jbSnCommon, jbSnPartial, jbSnModify,
    jbAnalog,
    jbDrumCommon, jbDrumPartial);

  { Een blok van de parameterkaart zoals de JD-Xi het met een RQ1 als geheel teruggeeft. }
  TJdxiBlock = record
    Kind: TJdxiBlockKind;
    Address: Integer;          // beginadres (7 bits per byte)
    Size: Integer;             // aantal bytes
    Name: string;              // voor het scherm en het logboek
  end;

const
  JDXI_DEVICE_DEFAULT = $10;   // 17 in de handleiding (dev 10H - 1FH, 7FH)

  { Indexen in de bloktabel (JdxiBlock). }
  JDXI_BLK_SYS_COMMON = 0;
  JDXI_BLK_SYS_CONTROLLER = 1;
  JDXI_BLK_PRG_COMMON = 2;
  JDXI_BLK_PRG_VOCAL = 3;
  JDXI_BLK_PRG_EFX1 = 4;
  JDXI_BLK_PRG_EFX2 = 5;
  JDXI_BLK_PRG_DELAY = 6;
  JDXI_BLK_PRG_REVERB = 7;
  JDXI_BLK_PRG_PART = 8;       // 4 delen: digital 1, digital 2, analog, drums
  JDXI_BLK_PRG_ZONE = 12;      // 4 zones, zelfde volgorde
  JDXI_BLK_PRG_CONTROLLER = 16;
  JDXI_BLK_DIG_COMMON = 17;    // per digital synth 5 blokken: common, partial 1..3, modify
  JDXI_DIG_BLOCKS = 5;
  JDXI_DIG_PARTIAL = 1;        // relatief binnen de 5
  JDXI_DIG_MODIFY = 4;
  JDXI_BLK_ANALOG = 27;
  JDXI_BLK_DRUM_COMMON = 28;
  JDXI_BLK_DRUM_PARTIAL = 29;  // toets 36 .. 72
  JDXI_DRUM_FIRST_KEY = 36;
  JDXI_DRUM_KEYS = 37;
  JDXI_BLOCK_COUNT = JDXI_BLK_DRUM_PARTIAL + JDXI_DRUM_KEYS;

  { De vier delen (parts) van een programma. }
  JDXI_PART_NAMES: array[0..3] of string = ('DIGITAL 1', 'DIGITAL 2', 'ANALOG', 'DRUMS');

{ Het JD-Xi-profiel voor uRolandSysEx. }
function JdxiProfile: TRolandProfile;
{ Het blok met nummer AIndex (0 .. JDXI_BLOCK_COUNT - 1). }
function JdxiBlock(AIndex: Integer): TJdxiBlock;
{ Het eerste blok van digital synth APart (0 of 1). }
function JdxiDigitalBlock(APart: Integer): Integer;
{ Het blok waar AAddress in valt, of -1. }
function JdxiFindBlock(AAddress: Integer): Integer;
{ Het adres als vier hexbytes ('18 00 02 03'). }
function JdxiAddressText(AAddress: Integer): string;

{ Waarde AValue als ACount nibbles (4 bits per byte, hoogste eerst), zoals de "#"-adressen. }
function JdxiToNibbles(AValue, ACount: Integer): TBytes;
{ ACount nibbles vanaf AIndex terug naar een waarde. }
function JdxiFromNibbles(const AData: array of Byte; AIndex, ACount: Integer): Integer;

{ RQ1 voor een heel blok. }
function BuildJdxiBlockRequest(ADeviceId: Byte; ABlock: Integer): TBytes;
{ DT1 vanaf AAddress. AData mag langer zijn dan 128 bytes niet; zie BuildJdxiBlockWrite. }
function BuildJdxiWrite(ADeviceId: Byte; AAddress: Integer; const AData: array of Byte): TBytes;
{ Een heel blok als DT1-berichten van hooguit 128 bytes (het adres loopt door). }
function BuildJdxiBlockWrite(ADeviceId: Byte; ABlock: Integer; const AData: TBytes): TMidiMessages;
{ Leest een DT1 van de JD-Xi. }
function ParseJdxiWrite(const AMsg: TBytes; out AAddress: Integer; out AData: TBytes): Boolean;
{ True als AReply de Identity Reply van een JD-Xi is (Roland, family 0E 03). }
function JdxiIsIdentity(const AReply: TBytes): Boolean;

implementation

var
  GBlocks: array[0..JDXI_BLOCK_COUNT - 1] of TJdxiBlock;

{ Adres uit vier losse bytes. }
function A4(A, B, C, D: Integer): Integer;
begin
  Result := (A shl 21) or (B shl 14) or (C shl 7) or D;
end;

{ Grootte zoals in de tabel ("00 00 01 43"). }
function S2(AHigh, ALow: Integer): Integer;
begin
  Result := AHigh * 128 + ALow;
end;

procedure SetBlock(AIndex: Integer; AKind: TJdxiBlockKind; AAddress, ASize: Integer;
  const AName: string);
begin
  GBlocks[AIndex].Kind := AKind;
  GBlocks[AIndex].Address := AAddress;
  GBlocks[AIndex].Size := ASize;
  GBlocks[AIndex].Name := AName;
end;

procedure InitBlocks;
const
  cNotes: array[0..11] of string = ('C', 'C#', 'D', 'D#', 'E', 'F', 'F#', 'G', 'G#', 'A', 'A#', 'B');
var
  lI, lBase, lKey: Integer;
begin
  SetBlock(JDXI_BLK_SYS_COMMON, jbSystemCommon, A4($02, 0, 0, 0), $2B, 'System Common');
  SetBlock(JDXI_BLK_SYS_CONTROLLER, jbSystemController, A4($02, 0, 3, 0), $11, 'System Controller');
  SetBlock(JDXI_BLK_PRG_COMMON, jbProgramCommon, A4($18, 0, 0, 0), $1F, 'Program Common');
  SetBlock(JDXI_BLK_PRG_VOCAL, jbVocalEffect, A4($18, 0, 1, 0), $18, 'Program Vocal Effect');
  SetBlock(JDXI_BLK_PRG_EFX1, jbEffect1, A4($18, 0, 2, 0), S2(1, $11), 'Program Effect 1');
  SetBlock(JDXI_BLK_PRG_EFX2, jbEffect2, A4($18, 0, 4, 0), S2(1, $11), 'Program Effect 2');
  SetBlock(JDXI_BLK_PRG_DELAY, jbDelay, A4($18, 0, 6, 0), $64, 'Program Delay');
  SetBlock(JDXI_BLK_PRG_REVERB, jbReverb, A4($18, 0, 8, 0), $63, 'Program Reverb');
  for lI := 0 to 3 do
  begin
    SetBlock(JDXI_BLK_PRG_PART + lI, jbPart, A4($18, 0, $20 + lI, 0), $4C,
      'Program Part ' + JDXI_PART_NAMES[lI]);
    SetBlock(JDXI_BLK_PRG_ZONE + lI, jbZone, A4($18, 0, $30 + lI, 0), $23,
      'Program Zone ' + JDXI_PART_NAMES[lI]);
  end;
  SetBlock(JDXI_BLK_PRG_CONTROLLER, jbController, A4($18, 0, $40, 0), $0C, 'Program Controller');
  for lI := 0 to 1 do
  begin
    lBase := JdxiDigitalBlock(lI);
    // Temporary Tone digital 1/2 op 19 00 / 19 20, SuperNATURAL Synth Tone op offset 01 00 00
    SetBlock(lBase, jbSnCommon, A4($19, $01 + lI * $20, 0, 0), $40,
      'Digital ' + IntToStr(lI + 1) + ' Common');
    SetBlock(lBase + JDXI_DIG_PARTIAL, jbSnPartial, A4($19, $01 + lI * $20, $20, 0), $3D,
      'Digital ' + IntToStr(lI + 1) + ' Partial 1');
    SetBlock(lBase + JDXI_DIG_PARTIAL + 1, jbSnPartial, A4($19, $01 + lI * $20, $21, 0), $3D,
      'Digital ' + IntToStr(lI + 1) + ' Partial 2');
    SetBlock(lBase + JDXI_DIG_PARTIAL + 2, jbSnPartial, A4($19, $01 + lI * $20, $22, 0), $3D,
      'Digital ' + IntToStr(lI + 1) + ' Partial 3');
    SetBlock(lBase + JDXI_DIG_MODIFY, jbSnModify, A4($19, $01 + lI * $20, $50, 0), $25,
      'Digital ' + IntToStr(lI + 1) + ' Modify');
  end;
  // analog: 19 40 00 00 + 02 00 00; drums: 19 60 00 00 + 10 00 00
  SetBlock(JDXI_BLK_ANALOG, jbAnalog, A4($19, $42, 0, 0), $40, 'Analog');
  SetBlock(JDXI_BLK_DRUM_COMMON, jbDrumCommon, A4($19, $70, 0, 0), $12, 'Drum Kit Common');
  for lI := 0 to JDXI_DRUM_KEYS - 1 do
  begin
    lKey := JDXI_DRUM_FIRST_KEY + lI;
    SetBlock(JDXI_BLK_DRUM_PARTIAL + lI, jbDrumPartial, A4($19, $70, $2E + 2 * lI, 0), S2(1, $43),
      Format('Drum Partial %d (%s%d)', [lKey, cNotes[lKey mod 12], lKey div 12 - 1]));
  end;
end;

function JdxiProfile: TRolandProfile;
begin
  Result := RolandProfile([$00, $00, $00, $0E], 4);
end;

function JdxiBlock(AIndex: Integer): TJdxiBlock;
begin
  if (AIndex < 0) or (AIndex >= JDXI_BLOCK_COUNT) then
    raise ERolandSysEx.CreateFmt('Block %d does not exist', [AIndex]);
  Result := GBlocks[AIndex];
end;

function JdxiDigitalBlock(APart: Integer): Integer;
begin
  Result := JDXI_BLK_DIG_COMMON + APart * JDXI_DIG_BLOCKS;
end;

function JdxiFindBlock(AAddress: Integer): Integer;
var
  lI: Integer;
begin
  for lI := 0 to JDXI_BLOCK_COUNT - 1 do
    if (AAddress >= GBlocks[lI].Address) and (AAddress < GBlocks[lI].Address + GBlocks[lI].Size) then
      Exit(lI);
  Result := -1;
end;

function JdxiAddressText(AAddress: Integer): string;
var
  lBytes: TBytes;
begin
  lBytes := RolandAddrBytes(AAddress, 4);
  Result := Format('%.2X %.2X %.2X %.2X', [lBytes[0], lBytes[1], lBytes[2], lBytes[3]]);
end;

function JdxiToNibbles(AValue, ACount: Integer): TBytes;
var
  lI: Integer;
begin
  Result := nil;
  SetLength(Result, ACount);
  for lI := ACount - 1 downto 0 do
  begin
    Result[lI] := AValue and $0F;
    AValue := AValue shr 4;
  end;
end;

function JdxiFromNibbles(const AData: array of Byte; AIndex, ACount: Integer): Integer;
var
  lI: Integer;
begin
  Result := 0;
  for lI := 0 to ACount - 1 do
    Result := (Result shl 4) or (AData[AIndex + lI] and $0F);
end;

function BuildJdxiBlockRequest(ADeviceId: Byte; ABlock: Integer): TBytes;
var
  lBlock: TJdxiBlock;
begin
  lBlock := JdxiBlock(ABlock);
  Result := BuildRQ1(JdxiProfile, ADeviceId, lBlock.Address, lBlock.Size);
end;

function BuildJdxiWrite(ADeviceId: Byte; AAddress: Integer; const AData: array of Byte): TBytes;
begin
  Result := BuildDT1(JdxiProfile, ADeviceId, AAddress, AData);
end;

function BuildJdxiBlockWrite(ADeviceId: Byte; ABlock: Integer; const AData: TBytes): TMidiMessages;
var
  lBlock: TJdxiBlock;
  lStart, lCount: Integer;
begin
  lBlock := JdxiBlock(ABlock);
  Result := nil;
  lStart := 0;
  while lStart < Length(AData) do
  begin
    lCount := Length(AData) - lStart;
    if lCount > ROLAND_MAX_DT1_DATA then
      lCount := ROLAND_MAX_DT1_DATA;
    SetLength(Result, Length(Result) + 1);
    Result[High(Result)] := BuildDT1(JdxiProfile, ADeviceId, lBlock.Address + lStart,
      Copy(AData, lStart, lCount));
    Inc(lStart, lCount);
  end;
end;

function ParseJdxiWrite(const AMsg: TBytes; out AAddress: Integer; out AData: TBytes): Boolean;
var
  lDevice: Byte;
begin
  Result := ParseDT1(JdxiProfile, AMsg, lDevice, AAddress, AData);
end;

function JdxiIsIdentity(const AReply: TBytes): Boolean;
begin
  // F0 7E dev 06 02 41 0E 03 00 00 ...
  Result := (Length(AReply) >= 10) and (AReply[0] = $F0) and (AReply[1] = $7E) and
    (AReply[3] = $06) and (AReply[4] = $02) and (AReply[5] = ROLAND_MANUFACTURER_ID) and
    (AReply[6] = $0E) and (AReply[7] = $03);
end;

initialization
  InitBlocks;

end.
