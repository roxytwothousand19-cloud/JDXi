program TestJdxi;

{$MODE Delphi}
{$APPTYPE CONSOLE}

{ Controleert de JD-Xi-SysEx, de parametertabel, het model en de sessie zonder apparaat, met de
  voorbeelden uit de MIDI Implementation. }

uses
{$IFDEF UNIX}
  cthreads,
{$ENDIF}
  SysUtils, uRolandSysEx, uJdxiSysEx, uJdxiParams, uJdxiSound, uJdxiSession;

type
  { De sessie met een verbinding die alleen onthoudt wat er verstuurd wordt. }
  TFakeSession = class(TJdxiSession)
  protected
    procedure Transmit(const AMsg: TBytes); override;
    function IsConnected: Boolean; override;
  public
    Sent: array of TBytes;
    Online: Boolean;
    function LastSent: string;
  end;

var
  Passed: Integer = 0;
  Failed: Integer = 0;

procedure TFakeSession.Transmit(const AMsg: TBytes);
begin
  SetLength(Sent, Length(Sent) + 1);
  Sent[High(Sent)] := Copy(AMsg);
end;

function TFakeSession.IsConnected: Boolean;
begin
  Result := Online;
end;

procedure Check(ACondition: Boolean; const AName: string);
begin
  if ACondition then
    Inc(Passed)
  else
  begin
    Inc(Failed);
    WriteLn('MISLUKT: ', AName);
  end;
end;

function Hex(const ABytes: TBytes): string;
var
  lI: Integer;
begin
  Result := '';
  for lI := 0 to High(ABytes) do
  begin
    if lI > 0 then
      Result := Result + ' ';
    Result := Result + IntToHex(ABytes[lI], 2);
  end;
end;

function TFakeSession.LastSent: string;
begin
  if Length(Sent) = 0 then
    Result := ''
  else
    Result := Hex(Sent[High(Sent)]);
end;

procedure CheckBytes(const AActual: TBytes; const AExpected: string; const AName: string);
begin
  Check(Hex(AActual) = AExpected, AName + ': ' + Hex(AActual) + ' <> ' + AExpected);
end;

function Bytes(const AValues: array of Byte): TBytes;
var
  lI: Integer;
begin
  Result := nil;
  SetLength(Result, Length(AValues));
  for lI := 0 to High(AValues) do
    Result[lI] := AValues[lI];
end;

function Param(AKind: TJdxiBlockKind; AOffset: Integer): Integer;
begin
  Result := JdxiParamIndex(AKind, AOffset);
  Check(Result >= 0, Format('parameter %d op offset %x bestaat', [Ord(AKind), AOffset]));
end;

{ Het voorbeeld van blz. 16: Effect 1 Reverb Send Level van het programma op 100. }
procedure TestManualExample;
var
  lAddress: Integer;
  lData: TBytes;
begin
  lAddress := JdxiBlock(JDXI_BLK_PRG_EFX1).Address + 3;
  Check(JdxiAddressText(lAddress) = '18 00 02 03', 'adres reverb send EFX1');
  CheckBytes(BuildJdxiWrite($10, lAddress, [100]),
    'F0 41 10 00 00 00 0E 12 18 00 02 03 64 7F F7', 'DT1 blz. 16');
  Check(ParseJdxiWrite(BuildJdxiWrite($10, lAddress, [100]), lAddress, lData) and
    (lAddress = JdxiBlock(JDXI_BLK_PRG_EFX1).Address + 3) and (Hex(lData) = '64'), 'DT1 terug lezen');
  // RQ1 voor Program Common: adres 18 00 00 00, grootte 00 00 00 1F
  CheckBytes(BuildJdxiBlockRequest($10, JDXI_BLK_PRG_COMMON),
    'F0 41 10 00 00 00 0E 11 18 00 00 00 00 00 00 1F 49 F7', 'RQ1 program common');
end;

procedure TestBlocks;
var
  lI: Integer;
  lBlock, lNext: TJdxiBlock;
begin
  Check(JdxiAddressText(JdxiBlock(JDXI_BLK_SYS_CONTROLLER).Address) = '02 00 03 00', 'system controller');
  Check(JdxiAddressText(JdxiBlock(JDXI_BLK_PRG_ZONE + 3).Address) = '18 00 33 00', 'zone drums');
  Check(JdxiAddressText(JdxiBlock(JdxiDigitalBlock(0)).Address) = '19 01 00 00', 'digital 1 common');
  Check(JdxiAddressText(JdxiBlock(JdxiDigitalBlock(1) + JDXI_DIG_PARTIAL + 2).Address) = '19 21 22 00',
    'digital 2 partial 3');
  Check(JdxiAddressText(JdxiBlock(JdxiDigitalBlock(1) + JDXI_DIG_MODIFY).Address) = '19 21 50 00',
    'digital 2 modify');
  Check(JdxiAddressText(JdxiBlock(JDXI_BLK_ANALOG).Address) = '19 42 00 00', 'analog');
  Check(JdxiAddressText(JdxiBlock(JDXI_BLK_DRUM_PARTIAL).Address) = '19 70 2E 00', 'drum toets 36');
  Check(JdxiAddressText(JdxiBlock(JDXI_BLK_DRUM_PARTIAL + 1).Address) = '19 70 30 00', 'drum toets 37');
  Check(JdxiAddressText(JdxiBlock(JDXI_BLOCK_COUNT - 1).Address) = '19 70 76 00', 'drum toets 72');
  Check(JdxiBlock(JDXI_BLK_PRG_EFX1).Size = 145, 'grootte effect 1 (01 11)');
  Check(JdxiBlock(JDXI_BLK_DRUM_PARTIAL).Size = 195, 'grootte drum partial (01 43)');
  // geen twee blokken overlappen
  for lI := 0 to JDXI_BLOCK_COUNT - 2 do
  begin
    lBlock := JdxiBlock(lI);
    lNext := JdxiBlock(lI + 1);
    Check((lBlock.Address + lBlock.Size <= lNext.Address) or (lNext.Address + lNext.Size <= lBlock.Address),
      'geen overlap ' + lBlock.Name);
    Check(JdxiFindBlock(lBlock.Address) = lI, 'blok terugvinden ' + lBlock.Name);
    Check(JdxiFindBlock(lBlock.Address + lBlock.Size - 1) = lI, 'laatste byte ' + lBlock.Name);
  end;
  Check(JdxiFindBlock(RolandAddr([$18, 0, 0, $1F])) = -1, 'na program common');
  // een groot blok in DT1's van hooguit 128 bytes, adres loopt door: 18 00 02 00 en 18 00 03 00
  Check(Length(BuildJdxiBlockWrite($10, JDXI_BLK_PRG_EFX1, TJdxiSound.Create.BlockData(JDXI_BLK_PRG_EFX1))) = 2,
    'effect 1 in twee DT1');
  Check(JdxiIsIdentity(Bytes([$F0, $7E, $10, $06, $02, $41, $0E, $03, $00, $00, $00, $03, $00, $00, $F7])),
    'identity reply blz. 6');
  Check(not JdxiIsIdentity(Bytes([$F0, $7E, $10, $06, $02, $41, $0E, $02, $00, $00, $F7])),
    'andere family');
end;

procedure TestNibbles;
begin
  CheckBytes(JdxiToNibbles(1258, 4), '00 04 0E 0A', 'nibbles blz. 15');
  Check(JdxiFromNibbles([$0A, $03, $09, $0D], 0, 4) = 41885, 'uit nibbles blz. 15');
  Check(JdxiFromNibbles(JdxiToNibbles(32768, 4), 0, 4) = 32768, 'heen en terug');
end;

procedure TestParams;
var
  lI, lJ, lEnd: Integer;
  lP, lQ: TJdxiParam;
  lSizes: array[TJdxiBlockKind] of Integer;
  lB: Integer;
begin
  for lB := 0 to JDXI_BLOCK_COUNT - 1 do
    lSizes[JdxiBlock(lB).Kind] := JdxiBlock(lB).Size;
  for lI := 0 to JdxiParamCount - 1 do
  begin
    lP := JdxiParamAt(lI);
    lEnd := lP.Offset + lP.Size;
    Check(lEnd <= lSizes[lP.Block], Format('%s past in het blok (%d > %d)', [lP.Caption, lEnd, lSizes[lP.Block]]));
    Check(lP.Min <= lP.Max, lP.Caption + ' bereik');
    Check(lP.Scale >= 1, lP.Caption + ' schaal');
    Check((lP.Kind <> jpList) or (Length(lP.Items) = Length(lP.Raws)), lP.Caption + ' lijst');
    Check(JdxiClamp(lP, JdxiDefault(lP)) = JdxiDefault(lP), lP.Caption + ' beginwaarde');
    // geen twee parameters op dezelfde bytes
    for lJ := lI + 1 to JdxiParamCount - 1 do
    begin
      lQ := JdxiParamAt(lJ);
      if lQ.Block = lP.Block then
        Check((lQ.Offset >= lEnd) or (lQ.Offset + lQ.Size <= lP.Offset),
          Format('%s en %s overlappen', [lP.Caption, lQ.Caption]));
    end;
  end;

  lP := JdxiParamAt(Param(jbSnPartial, $03));
  Check((JdxiKnobOfRaw(lP, 40) = -24) and (JdxiKnobOfRaw(lP, 88) = 24), 'OSC pitch -24..+24');
  Check(JdxiValueText(lP, 70) = '+6', 'OSC pitch als tekst');
  lP := JdxiParamAt(Param(jbProgramCommon, JDXI_OFS_PRG_TEMPO));
  Check((lP.Size = 4) and (JdxiKnobOfRaw(lP, 12000) = 120) and (JdxiRawOfKnob(lP, 300) = 30000),
    'tempo in BPM');
  lP := JdxiParamAt(Param(jbEffect2, 0));
  Check((JdxiItemOfRaw(lP, 7) = 3) and (lP.Items[3] = 'RING MOD') and (JdxiRawOfItem(lP, 1) = 5),
    'EFX2 type 0, 5-8');
  Check(JdxiClamp(lP, 3) = 0, 'EFX2 type 3 bestaat niet');
  lP := JdxiParamAt(Param(jbEffect1, JDXI_OFS_EFX_PARAM + 31 * 4));
  Check((lP.Offset = 128 + $0D) and (JdxiKnobOfRaw(lP, 12768) = -20000), 'EFX1 parameter 32 op 01 0D');
  lP := JdxiParamAt(Param(jbDrumPartial, JDXI_OFS_DRUM_WMT + 3 * JDXI_WMT_STRIDE + $0A));
  Check(lP.Offset = 128 + $02, 'WMT4 wave R op 01 02');
  lP := JdxiParamAt(Param(jbDrumPartial, 128 + $42));
  Check(lP.Caption = 'REL LEVEL', 'relative level op 01 42');
  lP := JdxiParamAt(Param(jbPart, $11));
  Check((lP.Size = 2) and (lP.Items[128] = 'TONE'), 'portamento time in twee nibbles');
  lP := JdxiParamAt(Param(jbDrumPartial, $0F));
  Check((lP.Items[60] = 'C4') and (lP.Items[0] = 'C-1') and (lP.Items[127] = 'G9'), 'notennamen C-1..G9');
  Check(JdxiParamIndex(jbSnCommon, $33) = -1, 'gereserveerd adres heeft geen parameter');
end;

procedure TestSound;
var
  lSound: TJdxiSound;
  lData: TBytes;
  lTempo, lCutoff: Integer;
begin
  lSound := TJdxiSound.Create;
  try
    lTempo := Param(jbProgramCommon, JDXI_OFS_PRG_TEMPO);
    lCutoff := Param(jbSnPartial, $0C);
    Check(lSound.Value(JDXI_BLK_PRG_COMMON, lTempo) = 500, 'beginwaarde tempo (Min)');
    Check(lSound.ValueAt(JDXI_BLK_PRG_PART, $0A) = 64, 'beginwaarde pan (midden)');
    Check(not lSound.Known[JDXI_BLK_PRG_COMMON], 'nog niets bekend');

    // een dump van de JD-Xi: naam en level van program common
    lData := Bytes([Ord('M'), Ord('y'), Ord(' '), Ord('P'), Ord('r'), Ord('o'), Ord('g'), 32, 32, 32, 32, 32]);
    Check(lSound.SetFromDevice(JdxiBlock(JDXI_BLK_PRG_COMMON).Address, lData) = 12, 'naam bewaard');
    Check(lSound.NameOf(JDXI_BLK_PRG_COMMON) = 'My Prog', 'naam gelezen');
    Check(lSound.Known[JDXI_BLK_PRG_COMMON], 'program common bekend');
    // tempo 120.00 als nibbles op 00 11
    lSound.SetFromDevice(JdxiBlock(JDXI_BLK_PRG_COMMON).Address + JDXI_OFS_PRG_TEMPO,
      JdxiToNibbles(12000, 4));
    Check(lSound.Value(JDXI_BLK_PRG_COMMON, lTempo) = 12000, 'tempo uit nibbles');
    // data buiten de blokken wordt overgeslagen
    Check(lSound.SetFromDevice(RolandAddr([$18, 0, 0, $1F]), Bytes([1, 2])) = 0, 'buiten de blokken');

    // gebruiker: tempo naar 90 BPM
    lSound.SetFromUser(JDXI_BLK_PRG_COMMON, lTempo, 9000);
    Check(lSound.Value(JDXI_BLK_PRG_COMMON, lTempo) = 9000, 'tempo van de gebruiker');
    // cutoff van digital 2 partial 3
    lSound.SetFromUser(JdxiDigitalBlock(1) + JDXI_DIG_PARTIAL + 2, lCutoff, 200);
    Check(lSound.Value(JdxiDigitalBlock(1) + JDXI_DIG_PARTIAL + 2, lCutoff) = 127, 'begrensd op 127');
    Check(lSound.Value(JdxiDigitalBlock(1) + JDXI_DIG_PARTIAL + 1, lCutoff) = 0, 'andere partial niet');
    Check(lSound.Known[JdxiDigitalBlock(1) + JDXI_DIG_PARTIAL + 2], 'veranderd blok is bekend');

    lSound.SetNameFromUser(JDXI_BLK_ANALOG, 'Bass');
    Check(lSound.NameOf(JDXI_BLK_ANALOG) = 'Bass', 'naam van de gebruiker');
    Check(lSound.ValueAt(JDXI_BLK_ANALOG, $34) = 64, 'analog octave begint op 0 (64)');
  finally
    lSound.Free;
  end;
end;

procedure TestSession;
var
  lSession: TFakeSession;
  lCutoff, lCount, lI: Integer;
  lFile: string;
  lName: TBytes;
begin
  lSession := TFakeSession.Create;
  try
    lCutoff := Param(jbAnalog, $21);
    lSession.Online := True;

    // een knop gaat als DT1 met het adres van de parameter
    lSession.Sound.SetFromUser(JDXI_BLK_ANALOG, lCutoff, 100);
    lSession.Poll(1000);
    Check(lSession.LastSent = Hex(BuildJdxiWrite($10, RolandAddr([$19, $42, 0, $21]), [100])),
      'cutoff analog als DT1: ' + lSession.LastSent);

    // snel draaien: alleen de laatste waarde van hetzelfde adres
    SetLength(lSession.Sent, 0);
    lSession.Sound.SetFromUser(JDXI_BLK_ANALOG, lCutoff, 10);
    lSession.Sound.SetFromUser(JDXI_BLK_ANALOG, lCutoff, 20);
    lSession.Sound.SetFromUser(JDXI_BLK_ANALOG, lCutoff, 30);
    for lI := 1 to 10 do
      lSession.Poll(2000 + lI * 100);
    Check((Length(lSession.Sent) = 1) and
      (lSession.LastSent = Hex(BuildJdxiWrite($10, RolandAddr([$19, $42, 0, $21]), [30]))),
      'alleen de laatste waarde');

    // alles opvragen: een RQ1 per blok, en het lezen loopt af met de antwoorden
    SetLength(lSession.Sent, 0);
    lSession.RequestAll;
    Check(lSession.ReadLeft = JDXI_BLOCK_COUNT, 'alle blokken gevraagd');
    for lI := 1 to JDXI_BLOCK_COUNT + 5 do
      lSession.Poll(10000 + lI * 30);
    Check(Length(lSession.Sent) = JDXI_BLOCK_COUNT, 'een RQ1 per blok');
    CheckBytes(lSession.Sent[JDXI_BLK_PRG_COMMON], Hex(BuildJdxiBlockRequest($10, JDXI_BLK_PRG_COMMON)),
      'RQ1 program common');
    lName := Bytes([Ord('A'), Ord('B'), Ord('C'), 32, 32, 32, 32, 32, 32, 32, 32, 32]);
    lSession.Receive(BuildJdxiWrite($10, JdxiBlock(JDXI_BLK_PRG_COMMON).Address, lName));
    Check(lSession.Answered and (lSession.ReadLeft = JDXI_BLOCK_COUNT - 1), 'antwoord geteld');
    Check(lSession.Sound.NameOf(JDXI_BLK_PRG_COMMON) = 'ABC', 'naam ontvangen');
    // geen antwoord meer: na de wachttijd stopt het lezen
    lSession.Poll(20000);
    Check(not lSession.Reading and (Pos('No answer', lSession.Status) = 1), 'wachttijd: ' + lSession.Status);

    // identity reply
    lSession.Receive(Bytes([$F0, $7E, $10, $06, $02, $41, $0E, $03, $00, $00, $00, $03, $00, $00, $F7]));
    Check(lSession.Identified, 'JD-Xi herkend');

    // .syx bewaren en weer openen: alleen de bekende blokken
    lFile := GetTempDir + 'testjdxi.syx';
    lSession.SaveSyx(lFile);
    lSession.Sound.Init;
    Check(lSession.Sound.NameOf(JDXI_BLK_PRG_COMMON) = '', 'na init leeg');
    lCount := lSession.LoadSyx(lFile);
    Check((lCount = JdxiBlock(JDXI_BLK_PRG_COMMON).Size + JdxiBlock(JDXI_BLK_ANALOG).Size) and
      (lSession.Sound.NameOf(JDXI_BLK_PRG_COMMON) = 'ABC'), Format('syx terug gelezen (%d bytes)', [lCount]));
    Check(lSession.Sound.ValueAt(JDXI_BLK_ANALOG, $21) = 30, 'cutoff uit .syx (laatste waarde)');
    DeleteFile(lFile);

    // alles terugsturen: program common (1 DT1) en analog (1 DT1)
    SetLength(lSession.Sent, 0);
    Check(lSession.SendAll = 2, 'twee bekende blokken versturen');
    for lI := 1 to 5 do
      lSession.Poll(30000 + lI * 100);
    Check(Length(lSession.Sent) = 2, 'twee DT1');

    // zonder verbinding wordt niets verstuurd
    lSession.Online := False;
    SetLength(lSession.Sent, 0);
    lSession.Sound.SetFromUser(JDXI_BLK_ANALOG, lCutoff, 1);
    lSession.Poll(40000);
    Check((lSession.SendAll = 0) and (Length(lSession.Sent) = 0), 'offline niets versturen');
  finally
    lSession.Free;
  end;
end;

begin
  TestManualExample;
  TestBlocks;
  TestNibbles;
  TestParams;
  TestSound;
  TestSession;
  WriteLn(Passed, ' geslaagd, ', Failed, ' mislukt');
  if Failed > 0 then
    Halt(1);
end.
