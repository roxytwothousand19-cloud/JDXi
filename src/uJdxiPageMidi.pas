unit uJdxiPageMidi;

{$IFDEF FPC}
  {$MODE Delphi}
{$ENDIF}

{ De pagina MIDI: de gekozen poort, het device-ID, de knop voor het MIDI-paneel, de
  systeeminstellingen van de JD-Xi en het logboek. De poort kies je op het MIDI-paneel (zoals bij de
  VSR-recorder); JdxiMidiChecks maakt de regels van dat paneel. }

interface

uses
{$IFDEF FPC}
  Classes, SysUtils, uGfxLcl,
{$ELSE}
  System.Classes, System.SysUtils, FMX.Types,
{$ENDIF}
  uStylePage, uStyleStepper, uStyleList, uStylePlatform, uRolandChannel, uRolandMidiCheck, uRolandWatch,
  uJdxiSysEx, uJdxiSession, uJdxiPage;

const
  { De regel van het MIDI-paneel die een Data Request doet (na de vier van RolandWatchChecks). }
  JDXI_CHECK_DATA = 4;

type
  TJdxiMidiPage = class(TJdxiPage)
  private
    FDevice: TStyleStepper;
    FPortText: Integer;
    FShownPort: string;
    FLog: TStyleList;
    FLogRevision: Integer;
    FOnShowChecks: TNotifyEvent;
    procedure DeviceChange(Sender: TObject);
    procedure ChecksClick(Sender: TObject);
    procedure NextPortClick(Sender: TObject);
    procedure ReadClick(Sender: TObject);
    function GetLogLine(Sender: TObject; AIndex: Integer): string;
  public
    procedure Setup(ASession: TJdxiSession); override;
    { Regelmatig aanroepen: werkt de poort en het logboek bij. }
    procedure Tick;
    { De knop MIDI CHECK: de host toont het MIDI-paneel. }
    property OnShowChecks: TNotifyEvent read FOnShowChecks write FOnShowChecks;
  end;

{ De regels van het MIDI-paneel: de vier van de VSR (poort, TX, RX, de JD-Xi antwoordt) en of de
  JD-Xi op een Data Request met het gekozen device-ID antwoordt. }
function JdxiMidiChecks(ASession: TJdxiSession; ANowMs: Int64): TMidiChecks;

implementation

{ De device-ID's in de volgorde van de stepper: 10H..1FH en 7FH. }
function DeviceOfIndex(AIndex: Integer): Integer;
begin
  if AIndex >= 16 then
    Result := $7F
  else
    Result := $10 + AIndex;
end;

function IndexOfDevice(ADevice: Integer): Integer;
begin
  if ADevice = $7F then
    Result := 16
  else
    Result := ADevice - $10;
end;

function JdxiMidiChecks(ASession: TJdxiSession; ANowMs: Int64): TMidiChecks;
begin
  Result := RolandWatchChecks(ASession.Watch, ANowMs, 'JD-Xi',
    'No answer from the JD-Xi. Check the USB cable|and that the JD-Xi is switched on.');
  SetLength(Result, JDXI_CHECK_DATA + 1);
  Result[JDXI_CHECK_DATA].Caption := 'JD-Xi answers SysEx';
  Result[JDXI_CHECK_DATA].Detail := Format('Data Request, device ID %.2XH', [ASession.Settings.DeviceId]);
  Result[JDXI_CHECK_DATA].Fix := 'Same DEVICE ID as on the JD-Xi (MIDI page).|Click here to read the program name.';
  Result[JDXI_CHECK_DATA].Ok := ASession.Connected and ASession.DataAnswered;
  Result[JDXI_CHECK_DATA].Clickable := True;
end;

procedure TJdxiMidiPage.Setup(ASession: TJdxiSession);
var
  lI: Integer;
begin
  inherited Setup(ASession);

  AddPanel(8, 8, 352, 230, 'CONNECTION');
  AddText(22, 36, 90, 24, 'MIDI PORT', 9);
  FPortText := AddText(112, 36, 234, 24, '', 9, TTextAlign.Leading, True);
  FDevice := AddStepper(22, 66, 324, 24, 'DEVICE ID', 90, DeviceChange);
  for lI := 0 to 15 do
    FDevice.Items.Add(Format('%.2XH (%d)', [DeviceOfIndex(lI), DeviceOfIndex(lI) + 1]));
  FDevice.Items.Add('7FH (all)');
  FDevice.SetIndexSilent(IndexOfDevice(Session.Settings.DeviceId));
  AddButton(22, 104, 100, 28, 'MIDI CHECK', ChecksClick);
  AddButton(128, 104, 100, 28, 'NEXT PORT', NextPortClick);
  AddButton(234, 104, 112, 28, 'READ ALL', ReadClick);
  AddText(22, 146, 324, 16, 'MIDI CHECK shows the port and whether', 8);
  AddText(22, 164, 324, 16, 'the JD-Xi answers; click a line there to fix it.', 8);
  AddText(22, 182, 324, 16, 'The JD-Xi uses DEVICE ID 10H (17)', 8);
  AddText(22, 200, 324, 16, 'unless it was changed on the unit.', 8);

  AddParamPanel(JDXI_GAP, 246, 'SYSTEM COMMON', JDXI_BLK_SYS_COMMON,
    [$11, $29, $2A, $00, $04, $05], JDXI_STEPPER_NARROW);
  AddParamPanel(376, 246, 'SYSTEM CONTROLLER', JDXI_BLK_SYS_CONTROLLER,
    [$00, $01, $02, $03, $04], JDXI_STEPPER_NARROW);

  AddPanel(368, 8, JDXI_PAGE_WIDTH - 376, 230, 'LOG (TX sent, RX received)');
  FLog := TStyleList.Create(Self);
  FLog.OnGetLine := GetLogLine;
  AddControl(FLog, 378, 32, JDXI_PAGE_WIDTH - 396, 198);

  FShownPort := #0;
  Tick;
end;

procedure TJdxiMidiPage.DeviceChange(Sender: TObject);
begin
  Session.Settings.DeviceId := DeviceOfIndex(FDevice.ItemIndex);
end;

procedure TJdxiMidiPage.ChecksClick(Sender: TObject);
begin
  if Assigned(FOnShowChecks) then
    FOnShowChecks(Self);
end;

procedure TJdxiMidiPage.NextPortClick(Sender: TObject);
begin
  Session.Watch.CyclePort(NowMs);
  Tick;
end;

procedure TJdxiMidiPage.ReadClick(Sender: TObject);
begin
  Session.RequestAll;
end;

procedure TJdxiMidiPage.Tick;
var
  lPort: string;
begin
  if Session.Settings.OutPort = '' then
    lPort := 'none - click NEXT PORT'
  else
    lPort := RolandStripPortIndex(Session.Settings.OutPort);
  if not Session.Connected then
    lPort := lPort + ' (closed)';
  if lPort <> FShownPort then
  begin
    FShownPort := lPort;
    SetText(FPortText, lPort);
  end;
  if FLogRevision <> Session.LogRevision then
  begin
    FLogRevision := Session.LogRevision;
    FLog.SetCount(Session.Log.Count, True);
  end;
end;

function TJdxiMidiPage.GetLogLine(Sender: TObject; AIndex: Integer): string;
begin
  Result := Session.Log[AIndex];
end;

end.
