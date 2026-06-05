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
    procedure DockMouseDown(Sender: TObject; Button: TMouseButton;
      Shift: TShiftState; X, Y: Integer);
    procedure DockMouseMove(Sender: TObject; Shift: TShiftState; X, Y: Integer);
    procedure DockMouseUp(Sender: TObject; Button: TMouseButton;
      Shift: TShiftState; X, Y: Integer);
    procedure DockPaint(Sender: TObject);
  private
    FDragging: Boolean;
    FDragDX: Integer;
    FDragDY: Integer;
    procedure InstallEventHandlers;
  public

  end;

var
  Form1: TForm1;

implementation

uses
{$IFDEF LCLGTK2}
  gtk2, gdk2, gdk2x, xlib, xatom, xutil,
{$ENDIF}
  x;

{$R *.lfm}

{ TForm1 }

procedure TForm1.InstallEventHandlers;
begin
  { These assignments mean you do not have to connect these events in
    the Object Inspector / .lfm file.  Only FormCreate and FormShow need
    to stay connected as before. }
  OnMouseDown := @DockMouseDown;
  OnMouseMove := @DockMouseMove;
  OnMouseUp := @DockMouseUp;
  OnPaint := @DockPaint;
end;

procedure TForm1.FormCreate(Sender: TObject);
begin
  BorderStyle := bsNone;
  Width := 64;
  Height := 64;

  Constraints.MinWidth := 64;
  Constraints.MaxWidth := 64;
  Constraints.MinHeight := 64;
  Constraints.MaxHeight := 64;

  Color := clBlack;
  InstallEventHandlers;
end;

procedure TForm1.FormShow(Sender: TObject);
{$IFDEF LCLGTK2}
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
  widget := PGtkWidget(Self.Handle);
  gtk_widget_realize(widget);

  dpy := GDK_DISPLAY_XDISPLAY(gdk_display_get_default);
  win := gdk_x11_drawable_get_xid(widget^.window);

  { Important for Window Maker: class must be DockApp for GTK-style dockapp recognition. }
  resName := 'lazdock';
  resClass := 'DockApp';
  classHint.res_name := PChar(resName);
  classHint.res_class := PChar(resClass);
  XSetClassHint(dpy, win, @classHint);
  XStoreName(dpy, win, 'lazdock');

  { Same style as your GTK C example: make it an undecorated dock window. }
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
  Invalidate;
end;
{$ELSE}
begin
end;
{$ENDIF}

procedure TForm1.DockMouseDown(Sender: TObject; Button: TMouseButton;
  Shift: TShiftState; X, Y: Integer);
begin
  if Button = mbLeft then
  begin
    FDragging := True;
    FDragDX := X;
    FDragDY := Y;
  end;
end;

procedure TForm1.DockMouseMove(Sender: TObject; Shift: TShiftState; X, Y: Integer);
begin
  if FDragging then
  begin
    Left := Mouse.CursorPos.X - FDragDX;
    Top := Mouse.CursorPos.Y - FDragDY;
  end;
end;

procedure TForm1.DockMouseUp(Sender: TObject; Button: TMouseButton;
  Shift: TShiftState; X, Y: Integer);
begin
  if Button = mbLeft then
    FDragging := False;
end;

procedure TForm1.DockPaint(Sender: TObject);
begin
  Canvas.Brush.Color := clBlack;
  Canvas.FillRect(0, 0, ClientWidth, ClientHeight);

  Canvas.Pen.Color := clLime;
  Canvas.Brush.Style := bsClear;
  Canvas.Rectangle(2, 2, 62, 62);

  Canvas.Font.Color := clWhite;
  Canvas.TextOut(9, 25, 'dock');
end;

end.
