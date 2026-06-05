unit Unit1;

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, Forms, Controls, Graphics, Dialogs, ExtCtrls, Math;

type
  TForm1 = class(TForm)
    procedure FormCreate(Sender: TObject);
    procedure FormShow(Sender: TObject);
  private
    FDockDragging: Boolean;
    DragDX, DragDY: Integer;
    FTick: Integer;
    FTimer: TTimer;
    FBmp: TBitmap;
    FPixbuf: Pointer;           // PGdkPixbuf, kept as Pointer outside {$IFDEF}

    procedure DockMouseDown(Sender: TObject; Button: TMouseButton;
      Shift: TShiftState; X, Y: Integer);
    procedure DockMouseMove(Sender: TObject; Shift: TShiftState; X, Y: Integer);
    procedure DockMouseUp(Sender: TObject; Button: TMouseButton;
      Shift: TShiftState; X, Y: Integer);
    procedure DockPaint(Sender: TObject);
    procedure DockTimer(Sender: TObject);

    procedure DrawDockBitmap;
    procedure UpdateGtkDockIcon;
  public
  end;

var
  Form1: TForm1;

implementation

{$IFDEF LCLGTK2}
uses
  gtk2, gdk2, gdk2x, glib2, gdk2pixbuf, x, xlib, xatom, xutil;
{$ENDIF}

{$R *.lfm}

procedure TForm1.FormCreate(Sender: TObject);
begin
  BorderStyle := bsNone;
  Width := 64;
  Height := 64;

  Constraints.MinWidth := 64;
  Constraints.MaxWidth := 64;
  Constraints.MinHeight := 64;
  Constraints.MaxHeight := 64;

  FBmp := TBitmap.Create;
  FBmp.SetSize(64, 64);
  FPixbuf := nil;

  OnMouseDown := @DockMouseDown;
  OnMouseMove := @DockMouseMove;
  OnMouseUp := @DockMouseUp;
  OnPaint := @DockPaint;

  DrawDockBitmap;

  FTimer := TTimer.Create(Self);
  FTimer.Interval := 100;       // 10 fps test animation
  FTimer.OnTimer := @DockTimer;
  FTimer.Enabled := True;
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
  win := GDK_WINDOW_XWINDOW(widget^.window);

  // This is the magic that made Window Maker swallow it.
  resName := 'lazdock';
  resClass := 'DockApp';
  classHint.res_name := PChar(resName);
  classHint.res_class := PChar(resClass);
  XSetClassHint(dpy, win, @classHint);
  XStoreName(dpy, win, 'lazdock');

  // The earlier GTK/EWMH hints. They are harmless/useful for the free window case.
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

  UpdateGtkDockIcon;
  XFlush(dpy);
end;
{$ELSE}
begin
end;
{$ENDIF}

procedure TForm1.DrawDockBitmap;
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
  FBmp.Canvas.TextOut(8, 47, 'dock');

  // simple animation: rotating hand
  cx := 32;
  cy := 28;
  ang := (FTick mod 60) * 2 * Pi / 60.0;
  x2 := cx + Round(Cos(ang) * 20);
  y2 := cy + Round(Sin(ang) * 20);

  FBmp.Canvas.Pen.Color := clYellow;
  FBmp.Canvas.Line(cx, cy, x2, y2);

  FBmp.Canvas.Brush.Color := clRed;
  FBmp.Canvas.Ellipse(cx - 2, cy - 2, cx + 3, cy + 3);
end;

procedure TForm1.UpdateGtkDockIcon;
{$IFDEF LCLGTK2}
var
  xPos, yPos: Integer;
  c: TColor;
  rgb: LongInt;
  pixbuf: PGdkPixbuf;
  pixels: Pguchar;
  row: PByte;
  rowstride: LongInt;
  widget: PGtkWidget;
begin
  // Create the GdkPixbuf once. It owns its pixel buffer.
  // Each timer tick we overwrite its pixels from our Lazarus TBitmap.Canvas.
  if FPixbuf = nil then
    FPixbuf := gdk_pixbuf_new(GDK_COLORSPACE_RGB, True, 8, 64, 64);

  if FPixbuf = nil then
    Exit;

  pixbuf := PGdkPixbuf(FPixbuf);
  pixels := gdk_pixbuf_get_pixels(pixbuf);
  rowstride := gdk_pixbuf_get_rowstride(pixbuf);

  // Convert Lazarus Canvas pixels to RGBA bytes for GdkPixbuf.
  // This is intentionally simple. For faster animation, replace Canvas.Pixels
  // with ScanLine later, but 64x64 is small enough for this test.
  for yPos := 0 to 63 do
  begin
    row := PByte(PtrUInt(pixels) + PtrUInt(yPos * rowstride));
    for xPos := 0 to 63 do
    begin
      c := ColorToRGB(FBmp.Canvas.Pixels[xPos, yPos]);
      rgb := c;
      row[xPos * 4 + 0] := Byte(rgb and $ff);          // R
      row[xPos * 4 + 1] := Byte((rgb shr 8) and $ff);  // G
      row[xPos * 4 + 2] := Byte((rgb shr 16) and $ff); // B
      row[xPos * 4 + 3] := $ff;                        // A
    end;
  end;

  widget := PGtkWidget(Self.Handle);
  gtk_window_set_icon(PGtkWindow(widget), pixbuf);
end;
{$ELSE}
begin
end;
{$ENDIF}

procedure TForm1.DockTimer(Sender: TObject);
begin
  Inc(FTick);
  DrawDockBitmap;
  UpdateGtkDockIcon;
  Invalidate;
end;

procedure TForm1.DockPaint(Sender: TObject);
begin
  if Assigned(FBmp) then
    Canvas.Draw(0, 0, FBmp);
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

end.
