unit uJdxiPageMidi;

{$IFDEF FPC}
  {$MODE Delphi}
{$ENDIF}

{ De pagina MIDI: poorten en device-ID, de controles van de verbinding (het gedeelde MIDI-tabblad),
  de systeeminstellingen van de JD-Xi en het logboek. }

interface

uses
{$IFDEF FPC}
  Classes, SysUtils,
{$ELSE}
  System.Classes, System.SysUtils,
{$ENDIF}
  uStylePage, uStyleStepper, uStyleList, uStylePlatform, uRolandMidiView, uRolandChannel,
  uJdxiSysEx, uJdxiSession, uJdxiPage;

type
  TJdxiMidiPage = class(TJdxiPage)
  private
    FIn, FOut, FDevice: TStyleStepper;
    FView: TRolandMidiView;
    FLog: TStyleList;
    FLogRevision: Integer;
    FShownChecks: string;
    FOnClose: TNotifyEvent;
    procedure ViewClose(Sender: TObject);
    procedure FillPorts;
    procedure PortChange(Sender: TObject);
    procedure DeviceChange(Sender: TObject);
    procedure ConnectClick(Sender: TObject);
    procedure DisconnectClick(Sender: TObject);
    procedure RefreshClick(Sender: TObject);
    procedure CheckClick(Sender: TObject; AIndex: Integer);
    function GetLogLine(Sender: TObject; AIndex: Integer): string;
    procedure UpdateChecks;
  public
    procedure Setup(ASession: TJdxiSession); override;
    { Regelmatig aanroepen: werkt de controles en het logboek bij. }
    procedure Tick;
    { De X van het MIDI-tabblad. }
    property OnClose: TNotifyEvent read FOnClose write FOnClose;
  end;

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

procedure TJdxiMidiPage.Setup(ASession: TJdxiSession);
var
  lI: Integer;
begin
  inherited Setup(ASession);

  AddPanel(8, 8, 352, 230, 'CONNECTION');
  FIn := AddStepper(22, 36, 324, 24, 'MIDI IN', 90, PortChange);
  FOut := AddStepper(22, 66, 324, 24, 'MIDI OUT', 90, PortChange);
  FDevice := AddStepper(22, 96, 324, 24, 'DEVICE ID', 90, DeviceChange);
  for lI := 0 to 15 do
    FDevice.Items.Add(Format('%.2XH (%d)', [DeviceOfIndex(lI), DeviceOfIndex(lI) + 1]));
  FDevice.Items.Add('7FH (all)');
  FDevice.SetIndexSilent(IndexOfDevice(Session.Settings.DeviceId));
  AddButton(22, 134, 100, 28, 'CONNECT', ConnectClick);
  AddButton(128, 134, 100, 28, 'DISCONNECT', DisconnectClick);
  AddButton(234, 134, 112, 28, 'PORTS', RefreshClick);
  AddText(22, 176, 324, 16, 'The JD-Xi uses DEVICE ID 10H (17)', 8);
  AddText(22, 194, 324, 16, 'unless it was changed on the unit.', 8);
  AddText(22, 212, 324, 16, 'Connecting reads everything from the JD-Xi.', 8);

  FView := TRolandMidiView.Create(Self);
  FView.Parent := Self;
  PlaceControl(FView, 368, 8, JDXI_PAGE_WIDTH - 376, 230);
  FView.Title := 'JD-XI';
  FView.OnCheckClick := CheckClick;
  FView.OnClose := ViewClose;
  FView.OkText := 'THE JD-XI IS CONNECTED';
  FView.NotOkText := 'THE JD-XI CANNOT BE CONTROLLED YET';

  AddParamPanel(JDXI_GAP, 246, 'SYSTEM COMMON', JDXI_BLK_SYS_COMMON,
    [$11, $29, $2A, $00, $04, $05], JDXI_STEPPER_NARROW);
  AddParamPanel(376, 246, 'SYSTEM CONTROLLER', JDXI_BLK_SYS_CONTROLLER,
    [$00, $01, $02, $03, $04], JDXI_STEPPER_NARROW);

  AddPanel(8, 376, JDXI_PAGE_WIDTH - 16, 146, 'LOG (TX sent, RX received)');
  FLog := TStyleList.Create(Self);
  FLog.OnGetLine := GetLogLine;
  AddControl(FLog, 18, 400, JDXI_PAGE_WIDTH - 36, 114);

  FillPorts;
  UpdateChecks;
end;

procedure TJdxiMidiPage.FillPorts;
var
  lIns, lOuts: TStringList;

  procedure Fill(AStepper: TStyleStepper; APorts: TStringList; var AChosen: string);
  var
    lI, lFound: Integer;
  begin
    AStepper.Items.Clear;
    lFound := -1;
    for lI := 0 to APorts.Count - 1 do
    begin
      AStepper.Items.Add(RolandStripPortIndex(APorts[lI]));
      if (AChosen <> '') and (AStepper.Items[lI] = AChosen) then
        lFound := lI;
    end;
    if lFound >= 0 then
      AStepper.SetIndexSilent(lFound)
    else if AStepper.Items.Count > 0 then
    begin
      AStepper.SetIndexSilent(0);
      if AChosen = '' then
        AChosen := AStepper.Text;
    end;
  end;

begin
  lIns := TStringList.Create;
  lOuts := TStringList.Create;
  try
    Session.Channel.ListPorts(lIns, lOuts);
    Fill(FIn, lIns, Session.Settings.InPort);
    Fill(FOut, lOuts, Session.Settings.OutPort);
  finally
    lOuts.Free;
    lIns.Free;
  end;
end;

procedure TJdxiMidiPage.ViewClose(Sender: TObject);
begin
  if Assigned(FOnClose) then
    FOnClose(Self);
end;

procedure TJdxiMidiPage.PortChange(Sender: TObject);
begin
  Session.Settings.InPort := FIn.Text;
  Session.Settings.OutPort := FOut.Text;
  if Session.Connected then
    Session.Connect;
end;

procedure TJdxiMidiPage.DeviceChange(Sender: TObject);
begin
  Session.Settings.DeviceId := DeviceOfIndex(FDevice.ItemIndex);
end;

procedure TJdxiMidiPage.ConnectClick(Sender: TObject);
begin
  Session.Settings.InPort := FIn.Text;
  Session.Settings.OutPort := FOut.Text;
  Session.Connect;
  UpdateChecks;
end;

procedure TJdxiMidiPage.DisconnectClick(Sender: TObject);
begin
  Session.Disconnect;
  UpdateChecks;
end;

procedure TJdxiMidiPage.RefreshClick(Sender: TObject);
begin
  FillPorts;
end;

procedure TJdxiMidiPage.CheckClick(Sender: TObject; AIndex: Integer);
begin
  if (AIndex = 0) or not Session.Connected then
    ConnectClick(Sender)
  else if AIndex = 1 then
    Session.RequestIdentity
  else
    Session.RequestBlocks(JDXI_BLK_PRG_COMMON, 1);
end;

procedure TJdxiMidiPage.UpdateChecks;
var
  lChecks: TMidiChecks;
  lKey: string;
  lI: Integer;

  procedure Add(AIndex: Integer; const ACaption, ADetail, AFix: string; AOk: Boolean);
  begin
    lChecks[AIndex].Caption := ACaption;
    lChecks[AIndex].Detail := ADetail;
    lChecks[AIndex].Fix := AFix;
    lChecks[AIndex].Ok := AOk;
    lChecks[AIndex].Clickable := True;
  end;

begin
  lChecks := nil;
  SetLength(lChecks, 3);
  Add(0, 'MIDI ports', Session.Settings.InPort + ' / ' + Session.Settings.OutPort,
    'Choose the ports on the left and click here.', Session.Connected);
  Add(1, 'JD-Xi identity', 'Identity Request (family 0E 03)',
    'Power on, USB cable, the JD-Xi ports.|Click to ask again.', Session.Identified);
  Add(2, 'JD-Xi answers SysEx', Format('Data Request, device ID %.2XH', [Session.Settings.DeviceId]),
    'Same DEVICE ID as on the JD-Xi.|Click to read the program name.', Session.Answered and
    Session.Sound.Known[JDXI_BLK_PRG_COMMON]);
  lKey := '';
  for lI := 0 to High(lChecks) do
    lKey := lKey + lChecks[lI].Detail + IntToStr(Ord(lChecks[lI].Ok)) + ';';
  if lKey <> FShownChecks then
  begin
    FShownChecks := lKey;
    FView.SetChecks(lChecks);
  end;
end;

procedure TJdxiMidiPage.Tick;
begin
  UpdateChecks;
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
