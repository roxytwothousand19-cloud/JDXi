unit uJdxiSound;

{$IFDEF FPC}
  {$MODE Delphi}
{$ENDIF}

{ Alles wat de editor van de JD-Xi weet: per blok van de parameterkaart (uJdxiSysEx) de bytes zoals
  ze in het geheugen van de JD-Xi staan. Een waarde van het apparaat komt binnen via SetFromDevice
  (niet terugsturen), een waarde van de gebruiker via SetFromUser (meldt OnUserChange met het adres
  en de bytes, zodat de sessie ze kan versturen). Geen UI en geen MIDI. }

interface

uses
{$IFDEF FPC}
  SysUtils,
{$ELSE}
  System.SysUtils,
{$ENDIF}
  uJdxiSysEx, uJdxiParams;

type
  { De gebruiker heeft een parameter veranderd: AData moet naar AAddress. }
  TJdxiWriteEvent = procedure(Sender: TObject; AAddress: Integer; const AData: TBytes) of object;

  TJdxiSound = class
  private
    FData: array[0..JDXI_BLOCK_COUNT - 1] of TBytes;
    FKnown: array[0..JDXI_BLOCK_COUNT - 1] of Boolean;
    FRevision: Integer;
    FOnUserChange: TJdxiWriteEvent;
    procedure Store(ABlock: Integer; const AParam: TJdxiParam; AValue: Integer);
    function GetKnown(ABlock: Integer): Boolean;
  public
    constructor Create;
    { Zet alle blokken op de beginwaarden van hun parameters; niets is dan "bekend". }
    procedure Init;
    { De ruwe waarde van parameter AParam (index in uJdxiParams) in blok ABlock. }
    function Value(ABlock, AParam: Integer): Integer;
    { Hetzelfde, met de offset in het blok; 0 als daar geen parameter staat. }
    function ValueAt(ABlock, AOffset: Integer): Integer;
    { Bytes van het apparaat (of uit een bestand) vanaf AAddress. Wat buiten de bekende blokken
      valt wordt overgeslagen. Geeft het aantal bewaarde bytes. }
    function SetFromDevice(AAddress: Integer; const AData: TBytes): Integer;
    { Een waarde van de gebruiker: opslaan en, als hij veranderd is, OnUserChange melden. }
    procedure SetFromUser(ABlock, AParam, AValue: Integer);
    { De naam (12 tekens) in blok ABlock, zonder spaties aan het eind. }
    function NameOf(ABlock: Integer): string;
    { Zet de naam als wijziging van de gebruiker (aangevuld met spaties). }
    procedure SetNameFromUser(ABlock: Integer; const AName: string);
    { De bytes van blok ABlock. }
    function BlockData(ABlock: Integer): TBytes;
    { Blok ABlock heeft data van het apparaat of uit een bestand gekregen, of de gebruiker heeft
      er iets in veranderd. Alleen bekende blokken worden bewaard en teruggestuurd. }
    property Known[ABlock: Integer]: Boolean read GetKnown;
    { Telt op bij elke verandering; de UI vergelijkt en tekent dan opnieuw. }
    property Revision: Integer read FRevision;
    property OnUserChange: TJdxiWriteEvent read FOnUserChange write FOnUserChange;
  end;

implementation

constructor TJdxiSound.Create;
begin
  inherited Create;
  Init;
end;

procedure TJdxiSound.Init;
var
  lB, lI: Integer;
  lBlock: TJdxiBlock;
  lParam: TJdxiParam;
begin
  for lB := 0 to JDXI_BLOCK_COUNT - 1 do
  begin
    lBlock := JdxiBlock(lB);
    FData[lB] := nil;
    SetLength(FData[lB], lBlock.Size);
    FillChar(FData[lB][0], lBlock.Size, 0);
    FKnown[lB] := False;
  end;
  for lI := 0 to JdxiParamCount - 1 do
  begin
    lParam := JdxiParamAt(lI);
    for lB := 0 to JDXI_BLOCK_COUNT - 1 do
      if JdxiBlock(lB).Kind = lParam.Block then
        Store(lB, lParam, JdxiDefault(lParam));
  end;
  Inc(FRevision);
end;

function TJdxiSound.GetKnown(ABlock: Integer): Boolean;
begin
  Result := FKnown[ABlock];
end;

procedure TJdxiSound.Store(ABlock: Integer; const AParam: TJdxiParam; AValue: Integer);
var
  lBytes: TBytes;
  lI: Integer;
begin
  if AParam.Size = 1 then
    FData[ABlock][AParam.Offset] := AValue and $7F
  else
  begin
    lBytes := JdxiToNibbles(AValue, AParam.Size);
    for lI := 0 to AParam.Size - 1 do
      FData[ABlock][AParam.Offset + lI] := lBytes[lI];
  end;
end;

function TJdxiSound.Value(ABlock, AParam: Integer): Integer;
var
  lParam: TJdxiParam;
begin
  lParam := JdxiParamAt(AParam);
  if lParam.Size = 1 then
    Result := FData[ABlock][lParam.Offset]
  else
    Result := JdxiFromNibbles(FData[ABlock], lParam.Offset, lParam.Size);
end;

function TJdxiSound.ValueAt(ABlock, AOffset: Integer): Integer;
var
  lIndex: Integer;
begin
  lIndex := JdxiParamIndex(JdxiBlock(ABlock).Kind, AOffset);
  if lIndex < 0 then
    Result := 0
  else
    Result := Value(ABlock, lIndex);
end;

function TJdxiSound.SetFromDevice(AAddress: Integer; const AData: TBytes): Integer;
var
  lI, lBlock, lOffset: Integer;
  lInfo: TJdxiBlock;
begin
  Result := 0;
  lI := 0;
  while lI < Length(AData) do
  begin
    lBlock := JdxiFindBlock(AAddress + lI);
    if lBlock < 0 then
    begin
      Inc(lI);
      Continue;
    end;
    lInfo := JdxiBlock(lBlock);
    lOffset := AAddress + lI - lInfo.Address;
    while (lI < Length(AData)) and (lOffset < lInfo.Size) do
    begin
      FData[lBlock][lOffset] := AData[lI] and $7F;
      Inc(lI);
      Inc(lOffset);
      Inc(Result);
    end;
    FKnown[lBlock] := True;
  end;
  if Result > 0 then
    Inc(FRevision);
end;

procedure TJdxiSound.SetFromUser(ABlock, AParam, AValue: Integer);
var
  lParam: TJdxiParam;
begin
  lParam := JdxiParamAt(AParam);
  AValue := JdxiClamp(lParam, AValue);
  if Value(ABlock, AParam) = AValue then
    Exit;
  Store(ABlock, lParam, AValue);
  FKnown[ABlock] := True;
  Inc(FRevision);
  if Assigned(FOnUserChange) then
    FOnUserChange(Self, JdxiBlock(ABlock).Address + lParam.Offset,
      Copy(FData[ABlock], lParam.Offset, lParam.Size));
end;

function TJdxiSound.NameOf(ABlock: Integer): string;
var
  lI: Integer;
  lCode: Byte;
begin
  Result := '';
  if Length(FData[ABlock]) < JDXI_NAME_LEN then
    Exit;
  for lI := 0 to JDXI_NAME_LEN - 1 do
  begin
    lCode := FData[ABlock][lI];
    if (lCode >= 32) and (lCode <= 126) then
      Result := Result + Char(lCode)
    else
      Result := Result + ' ';
  end;
  Result := TrimRight(Result);
end;

procedure TJdxiSound.SetNameFromUser(ABlock: Integer; const AName: string);
var
  lI, lCode, lParam: Integer;
begin
  for lI := 0 to JDXI_NAME_LEN - 1 do
  begin
    if lI < Length(AName) then
      lCode := Ord(AName[lI + 1])
    else
      lCode := 32;
    if (lCode < 32) or (lCode > 126) then
      lCode := 32;
    lParam := JdxiParamIndex(JdxiBlock(ABlock).Kind, lI);
    if lParam >= 0 then
      SetFromUser(ABlock, lParam, lCode);
  end;
end;

function TJdxiSound.BlockData(ABlock: Integer): TBytes;
begin
  Result := Copy(FData[ABlock]);
end;

end.
