unit uJdxiPage;

{$IFDEF FPC}
  {$MODE Delphi}
{$ENDIF}

{ De basis van de pagina's van de JD-Xi-editor. Een pagina zet panelen met parameters neer; elke
  parameter wordt een knop (getallen) of een stepper (lijsten en tekens) die met het model van de
  sessie verbonden is.

  Een besturing hoort bij een blok. Is Following aan terwijl hij gemaakt wordt, dan schuift zijn blok
  mee met Selection: zo laat dezelfde rij knoppen partial 1, 2 of 3 zien, of een andere drumtoets.
  Een pagina kan subpagina's hebben (AddSubPage) die om beurten zichtbaar zijn; ze krijgen dezelfde
  Selection. }

interface

uses
{$IFDEF FPC}
  Classes, SysUtils,
{$ELSE}
  System.Classes, System.SysUtils,
{$ENDIF}
  uStylePage, uStyleKnob, uStyleStepper, uJdxiSysEx, uJdxiParams, uJdxiSession;

const
  JDXI_PAGE_WIDTH = 980;
  JDXI_PAGE_HEIGHT = 530;
  JDXI_PANEL_HEIGHT = 122;          // een paneel met een rij knoppen
  JDXI_ROW_PITCH = 130;             // van paneel tot paneel onder elkaar
  JDXI_GAP = 8;

  { Maten voor AddParamPanel }
  JDXI_STEPPER_WIDE = 168;
  JDXI_STEPPER_NARROW = 156;      // zelfde waardevak als WIDE, korter opschrift
  JDXI_KNOB_PITCH = 70;
  JDXI_KNOB_COMPACT = 58;

type
  TJdxiOffsets = array of Integer;

  TJdxiParamControl = record
    Block: Integer;          // het blok bij Selection 0
    Follows: Boolean;        // blok + Selection
    Param: Integer;          // index in uJdxiParams
    Knob: TStyleKnob;
    Stepper: TStyleStepper;
  end;

  TJdxiPage = class(TStylePage)
  private
    FSession: TJdxiSession;
    FControls: array of TJdxiParamControl;
    FSubPages: array of TJdxiPage;
    FShown: Integer;
    FSelection: Integer;
    FFollowing: Boolean;
    procedure ControlChange(Sender: TObject);
    procedure AddControlRecord(ABlock, AParam: Integer; AKnob: TStyleKnob; AStepper: TStyleStepper);
    function EffectiveBlock(const AControl: TJdxiParamControl): Integer;
  protected
    { Zet de waarden van alle parameterbesturingen uit het model, zonder iets te versturen. }
    procedure ShowValues; virtual;
  public
    { Zet de besturingen neer; ASession blijft van de aanroeper. }
    procedure Setup(ASession: TJdxiSession); virtual;
    { Het model of de status is veranderd. }
    procedure SessionChanged; virtual;
    { Kiest wat de meeschuivende besturingen tonen (partial, drumtoets), ook op de subpagina's. }
    procedure SetSelection(AValue: Integer); virtual;
    { Een knop voor de parameter op AOffset in blok ABlock. ACompact: smaller, voor volle rijen. }
    function AddParamKnob(ALeft, ATop: Single; ABlock, AOffset: Integer;
      ACompact: Boolean = False): TStyleKnob;
    { Een stepper voor de parameter op AOffset; ATitle leeg = het opschrift van de parameter. }
    function AddParamStepper(ALeft, ATop, AWidth, ATitleWidth: Single; ABlock, AOffset: Integer;
      const ATitle: string = ''; AHeight: Single = 24): TStyleStepper;
    { Een paneel met de parameters AOffsets van blok ABlock: eerst de steppers in kolommen van drie,
      dan de knoppen in een rij. Geeft de breedte van het paneel. }
    function AddParamPanel(ALeft, ATop: Single; const ATitle: string; ABlock: Integer;
      const AOffsets: array of Integer; AStepperWidth: Single = JDXI_STEPPER_WIDE;
      AKnobPitch: Single = JDXI_KNOB_PITCH): Single;
    { Een subpagina op ATop met hoogte AHeight, over de hele breedte. }
    function AddSubPage(ATop, AHeight: Single): TJdxiPage;
    property Session: TJdxiSession read FSession;
    property Selection: Integer read FSelection;
    { Aan: besturingen die nu gemaakt worden schuiven mee met Selection. }
    property Following: Boolean read FFollowing write FFollowing;
  end;

{ Bovenkant van rij ARow (0..3) op een pagina. }
function JdxiRowTop(ARow: Integer): Single;

implementation

const
  cKnobWidth = 66;
  cKnobHeight = 92;
  cCompactWidth = 56;
  cCompactHeight = 88;
  cStepperGap = 8;
  cMargin = 8;

function JdxiRowTop(ARow: Integer): Single;
begin
  Result := JDXI_GAP + ARow * JDXI_ROW_PITCH;
end;

function IsKnob(ABlock, AOffset: Integer): Boolean;
var
  lIndex: Integer;
begin
  lIndex := JdxiParamIndex(JdxiBlock(ABlock).Kind, AOffset);
  if lIndex < 0 then
    raise Exception.CreateFmt('No parameter at offset %x in %s', [AOffset, JdxiBlock(ABlock).Name]);
  Result := JdxiParamAt(lIndex).Kind = jpNumber;
end;

procedure TJdxiPage.Setup(ASession: TJdxiSession);
begin
  FSession := ASession;
  FShown := -1;
end;

function TJdxiPage.AddSubPage(ATop, AHeight: Single): TJdxiPage;
begin
  Result := TJdxiPage.Create(Self);
  AddControl(Result, 0, ATop, Width, AHeight);
  Result.Setup(FSession);
  SetLength(FSubPages, Length(FSubPages) + 1);
  FSubPages[High(FSubPages)] := Result;
end;

procedure TJdxiPage.SessionChanged;
var
  lI: Integer;
begin
  if FShown <> FSession.Sound.Revision then
  begin
    FShown := FSession.Sound.Revision;
    ShowValues;
  end;
  for lI := 0 to High(FSubPages) do
    if FSubPages[lI].Visible then
      FSubPages[lI].SessionChanged;
end;

procedure TJdxiPage.SetSelection(AValue: Integer);
var
  lI: Integer;
begin
  FSelection := AValue;
  FShown := -1;
  for lI := 0 to High(FSubPages) do
    FSubPages[lI].SetSelection(AValue);
  SessionChanged;
end;

function TJdxiPage.EffectiveBlock(const AControl: TJdxiParamControl): Integer;
begin
  Result := AControl.Block;
  if AControl.Follows then
    Inc(Result, FSelection);
end;

procedure TJdxiPage.AddControlRecord(ABlock, AParam: Integer; AKnob: TStyleKnob;
  AStepper: TStyleStepper);
var
  lIndex: Integer;
begin
  lIndex := Length(FControls);
  SetLength(FControls, lIndex + 1);
  FControls[lIndex].Block := ABlock;
  FControls[lIndex].Follows := FFollowing;
  FControls[lIndex].Param := AParam;
  FControls[lIndex].Knob := AKnob;
  FControls[lIndex].Stepper := AStepper;
  if AKnob <> nil then
    AKnob.Tag := lIndex
  else
    AStepper.Tag := lIndex;
end;

function TJdxiPage.AddParamKnob(ALeft, ATop: Single; ABlock, AOffset: Integer;
  ACompact: Boolean): TStyleKnob;
var
  lIndex: Integer;
  lParam: TJdxiParam;
begin
  lIndex := JdxiParamIndex(JdxiBlock(ABlock).Kind, AOffset);
  lParam := JdxiParamAt(lIndex);
  if ACompact then
    Result := AddKnob(ALeft, ATop, cCompactWidth, cCompactHeight, lParam.Caption,
      JdxiKnobOfRaw(lParam, lParam.Min), JdxiKnobOfRaw(lParam, lParam.Max),
      JdxiKnobOfRaw(lParam, JdxiDefault(lParam)), ControlChange)
  else
    Result := AddKnob(ALeft, ATop, cKnobWidth, cKnobHeight, lParam.Caption,
      JdxiKnobOfRaw(lParam, lParam.Min), JdxiKnobOfRaw(lParam, lParam.Max),
      JdxiKnobOfRaw(lParam, JdxiDefault(lParam)), ControlChange);
  Result.ShowPlus := (lParam.Center > lParam.Min) or (lParam.Min < 0);
  AddControlRecord(ABlock, lIndex, Result, nil);
end;

function TJdxiPage.AddParamStepper(ALeft, ATop, AWidth, ATitleWidth: Single; ABlock,
  AOffset: Integer; const ATitle: string; AHeight: Single): TStyleStepper;
var
  lIndex, lI: Integer;
  lParam: TJdxiParam;
  lTitle: string;
begin
  lIndex := JdxiParamIndex(JdxiBlock(ABlock).Kind, AOffset);
  lParam := JdxiParamAt(lIndex);
  lTitle := ATitle;
  if lTitle = '' then
    lTitle := lParam.Caption;
  Result := AddStepper(ALeft, ATop, AWidth, AHeight, lTitle, ATitleWidth, ControlChange);
  if lParam.Kind = jpList then
    for lI := 0 to High(lParam.Items) do
      Result.Items.Add(lParam.Items[lI])
  else
    for lI := lParam.Min to lParam.Max do
      Result.Items.Add(JdxiValueText(lParam, lI));
  AddControlRecord(ABlock, lIndex, nil, Result);
end;

function TJdxiPage.AddParamPanel(ALeft, ATop: Single; const ATitle: string; ABlock: Integer;
  const AOffsets: array of Integer; AStepperWidth, AKnobPitch: Single): Single;
var
  lI, lSteppers, lKnobs: Integer;
  lKnobLeft, lStepperPitch, lTitleWidth: Single;
  lCompact: Boolean;
begin
  lSteppers := 0;
  for lI := 0 to High(AOffsets) do
    if not IsKnob(ABlock, AOffsets[lI]) then
      Inc(lSteppers);
  lKnobs := Length(AOffsets) - lSteppers;
  lCompact := AKnobPitch < JDXI_KNOB_PITCH;
  lStepperPitch := AStepperWidth + cStepperGap;
  if AStepperWidth < JDXI_STEPPER_WIDE then
    lTitleWidth := 62
  else
    lTitleWidth := 74;
  lKnobLeft := ALeft + cMargin + ((lSteppers + 2) div 3) * lStepperPitch;
  Result := lKnobLeft - ALeft + lKnobs * AKnobPitch + cMargin;
  if lKnobs > 0 then
    Result := Result - (AKnobPitch - cKnobWidth) * Ord(not lCompact) -
      (AKnobPitch - cCompactWidth) * Ord(lCompact)
  else
    Result := Result - cStepperGap;
  AddPanel(ALeft, ATop, Result, JDXI_PANEL_HEIGHT, ATitle);

  lSteppers := 0;
  lKnobs := 0;
  for lI := 0 to High(AOffsets) do
    if IsKnob(ABlock, AOffsets[lI]) then
    begin
      AddParamKnob(lKnobLeft + lKnobs * AKnobPitch, ATop + 24 + 4 * Ord(lCompact), ABlock,
        AOffsets[lI], lCompact);
      Inc(lKnobs);
    end
    else
    begin
      AddParamStepper(ALeft + cMargin + (lSteppers div 3) * lStepperPitch,
        ATop + 28 + (lSteppers mod 3) * 30, AStepperWidth, lTitleWidth, ABlock, AOffsets[lI]);
      Inc(lSteppers);
    end;
end;

procedure TJdxiPage.ShowValues;
var
  lI, lRaw, lBlock: Integer;
  lParam: TJdxiParam;
begin
  for lI := 0 to High(FControls) do
  begin
    lParam := JdxiParamAt(FControls[lI].Param);
    lBlock := EffectiveBlock(FControls[lI]);
    lRaw := FSession.Sound.Value(lBlock, FControls[lI].Param);
    if FControls[lI].Knob <> nil then
      FControls[lI].Knob.SetValueSilent(JdxiKnobOfRaw(lParam, lRaw))
    else if lParam.Kind = jpList then
      FControls[lI].Stepper.SetIndexSilent(JdxiItemOfRaw(lParam, lRaw))
    else
      FControls[lI].Stepper.SetIndexSilent(JdxiClamp(lParam, lRaw) - lParam.Min);
  end;
end;

procedure TJdxiPage.ControlChange(Sender: TObject);
var
  lControl: TJdxiParamControl;
  lParam: TJdxiParam;
  lValue: Integer;
begin
  lControl := FControls[TComponent(Sender).Tag];
  lParam := JdxiParamAt(lControl.Param);
  if lControl.Knob <> nil then
    lValue := JdxiRawOfKnob(lParam, lControl.Knob.Value)
  else if lParam.Kind = jpList then
    lValue := JdxiRawOfItem(lParam, lControl.Stepper.ItemIndex)
  else
    lValue := lControl.Stepper.ItemIndex + lParam.Min;
  FSession.Sound.SetFromUser(EffectiveBlock(lControl), lControl.Param, lValue);
  FShown := FSession.Sound.Revision;       // deze besturing staat al goed
end;

end.
