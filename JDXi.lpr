program JDXi;

{$MODE Delphi}

uses
{$IFDEF UNIX}
  cthreads,
{$ENDIF}
  Interfaces, Forms, uJdxiMain;

{$R *.res}

begin
  RequireDerivedFormResource := False;
  Application.Initialize;
  Application.CreateForm(TJdxiForm, JdxiForm);
  Application.Run;
end.
