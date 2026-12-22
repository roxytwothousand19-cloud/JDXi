program JDXi;

{$MODE Delphi}

uses
{$IFDEF UNIX}
  cthreads,
{$ENDIF}
  Interfaces, Forms, uJdxiMain, uRolandWatch,
  uKnobModel, uRolandMidiView, RtMidi, uDraw, uGfxLcl, uStyleControl, uStyleKnob, uStyleLcd,
  uStyleList, uStylePad, uStylePage, uStylePlatform, uStyleStepper, uTheme, uToolButton,
  uMidiMessages, uRolandChannel, uRolandConnection, uRolandPaths, uRolandMidiCheck, uRolandSysEx, uSysExFile,
  uJdxiFrame, uJdxiPageDrum, uJdxiPageMidi, uJdxiPage, uJdxiPageProgram, uJdxiPageTone,
  uJdxiParams, uJdxiSession, uJdxiSettings, uJdxiSound, uJdxiSysEx;

{$R *.res}

begin
  RequireDerivedFormResource := False;
  Application.Initialize;
  Application.CreateForm(TJdxiForm, JdxiForm);
  Application.Run;
end.
