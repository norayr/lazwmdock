unit Unit1;

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, Forms, Graphics, ExtCtrls, Math,
  DockApp;

type
  { TForm1 }

  TForm1 = class(TForm)
    procedure FormCreate(Sender: TObject);
    procedure FormDestroy(Sender: TObject);
    procedure FormShow(Sender: TObject);
  private
    FDock: TDockApp;
    FBmp: TBitmap;
    FTimer: TTimer;
    FTick: Integer;

    procedure DrawFrame;
    procedure TimerTick(Sender: TObject);
  public
  end;

var
  Form1: TForm1;

implementation

{$R *.lfm}

function AppName: string;
var
  p: SizeInt;
begin
  Result := ParamStr(0);
  p := LastDelimiter('/', Result);
  if p > 0 then
    Result := Copy(Result, p + 1, MaxInt);
  if Result = '' then
    Result := 'lazdock';
end;

procedure TForm1.FormCreate(Sender: TObject);
begin
  { The Lazarus form is only a host for TTimer and TBitmap.Canvas.
    The visible Window Maker dockapp is created by TDockApp. }
  { Do not rely on TForm.BorderStyle constants here.
    The real dockapp window is created by TDockApp; this form is hidden. }
  Width := 1;
  Height := 1;
  Left := -2000;
  Top := -2000;
  ShowInTaskBar := stNever;

  FBmp := TBitmap.Create;
  FBmp.SetSize(64, 64);

  FDock := TDockApp.Create;
  if not FDock.Open(AppName, 64, 64) then
    WriteLn('could not create dockapp window');

  DrawFrame;
  FDock.PutBitmap(FBmp);

  FTimer := TTimer.Create(Self);
  FTimer.Interval := 250;  { 4 FPS for demo. Use 1000 for a normal clock. }
  FTimer.OnTimer := @TimerTick;
  FTimer.Enabled := True;
end;

procedure TForm1.FormShow(Sender: TObject);
begin
  Hide;
end;

procedure TForm1.FormDestroy(Sender: TObject);
begin
  FTimer := nil;
  FreeAndNil(FDock);
  FreeAndNil(FBmp);
end;

procedure TForm1.DrawFrame;
var
  cx, cy: Integer;
  ang: Double;
  x2, y2: Integer;
begin
  FBmp.Canvas.Brush.Color := clBlack;
  FBmp.Canvas.FillRect(0, 0, 64, 64);

  FBmp.Canvas.Pen.Color := clLime;
  FBmp.Canvas.Rectangle(2, 2, 62, 62);

  FBmp.Canvas.Font.Color := clWhite;
  FBmp.Canvas.TextOut(5, 47, 'p' + IntToStr(FTick mod 100));

  cx := 32;
  cy := 28;
  ang := (FTick mod 40) * 2 * Pi / 40.0;
  x2 := cx + Round(Cos(ang) * 20);
  y2 := cy + Round(Sin(ang) * 20);

  FBmp.Canvas.Pen.Color := clYellow;
  FBmp.Canvas.Line(cx, cy, x2, y2);

  FBmp.Canvas.Brush.Color := clRed;
  FBmp.Canvas.Ellipse(cx - 2, cy - 2, cx + 3, cy + 3);
end;

procedure TForm1.TimerTick(Sender: TObject);
begin
  Inc(FTick);

  if Assigned(FDock) then
    FDock.ProcessEvents;

  DrawFrame;

  if Assigned(FDock) and FDock.Ready then
    FDock.PutBitmap(FBmp);

  if (FTick mod 20) = 0 then
  begin
    WriteLn('lazdock tick ', FTick);
    Flush(Output);
  end;
end;

end.
