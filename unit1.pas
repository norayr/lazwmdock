unit Unit1;

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, Forms, Controls, Graphics, Dialogs;

type
  { TForm1 }

  TForm1 = class(TForm)
    procedure FormCreate(Sender: TObject);
    procedure FormShow(Sender: TObject);
  private
    FDockDragging: Boolean;
    DragDX, DragDY: Integer;
    FIconFile: String;

    procedure DockMouseDown(Sender: TObject; Button: TMouseButton;
      Shift: TShiftState; X, Y: Integer);
    procedure DockMouseMove(Sender: TObject; Shift: TShiftState; X, Y: Integer);
    procedure DockMouseUp(Sender: TObject; Button: TMouseButton;
      Shift: TShiftState; X, Y: Integer);
    procedure DockPaint(Sender: TObject);
  public
  end;

var
  Form1: TForm1;

implementation

{$IFDEF LCLGTK2}
uses
  gtk2, gdk2, gdk2x, x, xlib, xatom, xutil;
{$ENDIF}

{$R *.lfm}

procedure BuildDockBitmap(Bmp: TBitmap; const LabelText: String);
begin
  Bmp.SetSize(64, 64);

  Bmp.Canvas.Brush.Color := clBlack;
  Bmp.Canvas.FillRect(0, 0, 64, 64);

  Bmp.Canvas.Pen.Color := clLime;
  Bmp.Canvas.Rectangle(2, 2, 62, 62);
  Bmp.Canvas.Rectangle(3, 3, 61, 61);

  Bmp.Canvas.Pen.Color := clWhite;
  Bmp.Canvas.Line(12, 32, 52, 32);
  Bmp.Canvas.Line(32, 12, 32, 52);

  Bmp.Canvas.Font.Color := clWhite;
  Bmp.Canvas.Brush.Style := bsClear;
  Bmp.Canvas.TextOut(8, 48, LabelText);
  Bmp.Canvas.Brush.Style := bsSolid;
end;

procedure TForm1.FormCreate(Sender: TObject);
var
  Bmp: TBitmap;
begin
  BorderStyle := bsNone;
  Width := 64;
  Height := 64;

  Constraints.MinWidth := 64;
  Constraints.MaxWidth := 64;
  Constraints.MinHeight := 64;
  Constraints.MaxHeight := 64;

  Color := clBlack;

  { Keep these connected in code, not in the Object Inspector. }
  OnMouseDown := @DockMouseDown;
  OnMouseMove := @DockMouseMove;
  OnMouseUp := @DockMouseUp;
  OnPaint := @DockPaint;

  { Build the icon with Lazarus drawing primitives.  We save it to BMP,
    then ask GTK/GdkPixbuf to use it as the real X11 application icon.
    Window Maker's Dock currently shows the appicon, not the form surface. }
  Bmp := TBitmap.Create;
  try
    BuildDockBitmap(Bmp, 'dock');
    FIconFile := GetTempDir(False) + DirectorySeparator + 'lazdock-icon.bmp';
    Bmp.SaveToFile(FIconFile);

    { Also try the normal LCL icon path.  The GTK direct path below is the
      more important one, but this is harmless. }
    Application.Icon.Assign(Bmp);
    Self.Icon.Assign(Bmp);
  finally
    Bmp.Free;
  end;

  {$IFDEF LCLGTK2}
  { Important: this forces the GTK widget to exist before Window Maker decides
    which appicon to use.  We then set the GTK window icon directly. }
  if FIconFile <> '' then
    gtk_window_set_icon_from_file(GTK_WINDOW(PGtkWidget(Self.Handle)),
      PChar(FIconFile), nil);
  {$ENDIF}
end;

procedure TForm1.DockPaint(Sender: TObject);
begin
  Canvas.Brush.Color := clBlack;
  Canvas.FillRect(0, 0, 64, 64);

  Canvas.Pen.Color := clLime;
  Canvas.Rectangle(2, 2, 62, 62);
  Canvas.Rectangle(3, 3, 61, 61);

  Canvas.Pen.Color := clWhite;
  Canvas.Line(12, 32, 52, 32);
  Canvas.Line(32, 12, 32, 52);

  Canvas.Font.Color := clWhite;
  Canvas.Brush.Style := bsClear;
  Canvas.TextOut(8, 48, 'form');
  Canvas.Brush.Style := bsSolid;
end;

procedure TForm1.DockMouseDown(Sender: TObject; Button: TMouseButton;
  Shift: TShiftState; X, Y: Integer);
begin
  if Button = mbLeft then
  begin
    FDockDragging := True;
    DragDX := X;
    DragDY := Y;
  end;
end;

procedure TForm1.DockMouseMove(Sender: TObject; Shift: TShiftState; X, Y: Integer);
begin
  if FDockDragging then
  begin
    Left := Mouse.CursorPos.X - DragDX;
    Top := Mouse.CursorPos.Y - DragDY;
  end;
end;

procedure TForm1.DockMouseUp(Sender: TObject; Button: TMouseButton;
  Shift: TShiftState; X, Y: Integer);
begin
  if Button = mbLeft then
    FDockDragging := False;
end;

{$IFDEF LCLGTK2}

procedure InstallDockHints(AForm: TForm1);
var
  dpy: PDisplay;
  win: TWindow;
  atomWindowType, atomDock: TAtom;
  atomState, atomSticky: TAtom;
  layerAtom: TAtom;
  layer: LongInt;
  widget: PGtkWidget;
  classHint: TXClassHint;
  resName, resClass: AnsiString;
begin
  widget := PGtkWidget(AForm.Handle);
  gtk_widget_realize(widget);

  { Re-apply the GTK window icon as late as possible too. }
  if AForm.FIconFile <> '' then
    gtk_window_set_icon_from_file(GTK_WINDOW(widget), PChar(AForm.FIconFile), nil);

  dpy := GDK_DISPLAY_XDISPLAY(gdk_display_get_default);
  win := GDK_WINDOW_XWINDOW(widget^.window);

  { This is the bit that made Window Maker swallow the app. }
  resName := 'lazdock';
  resClass := 'DockApp';
  classHint.res_name := PChar(resName);
  classHint.res_class := PChar(resClass);
  XSetClassHint(dpy, win, @classHint);
  XStoreName(dpy, win, 'lazdock');

  atomWindowType := XInternAtom(dpy, '_NET_WM_WINDOW_TYPE', False);
  atomDock := XInternAtom(dpy, '_NET_WM_WINDOW_TYPE_DOCK', False);
  XChangeProperty(dpy, win, atomWindowType, XA_ATOM, 32,
                  PropModeReplace, @atomDock, 1);

  atomState := XInternAtom(dpy, '_NET_WM_STATE', False);
  atomSticky := XInternAtom(dpy, '_NET_WM_STATE_STICKY', False);
  XChangeProperty(dpy, win, atomState, XA_ATOM, 32,
                  PropModeReplace, @atomSticky, 1);

  layerAtom := XInternAtom(dpy, '_WIN_LAYER', False);
  layer := 6;
  XChangeProperty(dpy, win, layerAtom, XA_CARDINAL, 32,
                  PropModeReplace, @layer, 1);

  XFlush(dpy);
end;

{$ENDIF}

procedure TForm1.FormShow(Sender: TObject);
begin
  {$IFDEF LCLGTK2}
  InstallDockHints(Self);
  {$ENDIF}
end;

end.
