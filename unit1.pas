unit Unit1;

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, Forms, Controls, Graphics, Dialogs, ExtCtrls, Math;

type
  TForm1 = class(TForm)
    procedure FormCreate(Sender: TObject);
    procedure FormShow(Sender: TObject);
    procedure FormDestroy(Sender: TObject);
  private
    FTick: Integer;
    FTimer: TTimer;
    FBmp: TBitmap;

    FDisplay: Pointer;      // PDisplay
    FScreen: LongInt;
    FRoot: QWord;           // TWindow
    FWin: QWord;            // TWindow - leader/client
    FIconWin: QWord;        // TWindow - dock-visible icon window
    FGC: Pointer;           // TGC
    FImage: Pointer;        // PXImage
    FImageData: array of Byte;
    FVisual: Pointer;       // PVisual
    FDepth: LongInt;
    FXReady: Boolean;

    procedure DockTimer(Sender: TObject);
    procedure DrawDockBitmap;
    procedure CreateClassicDockappWindows;
    procedure PushBitmapToX;
  public
  end;

var
  Form1: TForm1;

implementation

uses
  ctypes, x, xlib, xutil;

{$R *.lfm}

function BaseNameOf(const S: string): string;
var
  p: SizeInt;
begin
  p := LastDelimiter('/', S);
  if p > 0 then
    Result := Copy(S, p + 1, MaxInt)
  else
    Result := S;
  if Result = '' then Result := 'lazdockx';
end;

function MaskShift(mask: QWord): Integer;
begin
  Result := 0;
  if mask = 0 then Exit;
  while ((mask and 1) = 0) do
  begin
    Inc(Result);
    mask := mask shr 1;
  end;
end;

function MaskBits(mask: QWord): Integer;
begin
  Result := 0;
  while mask <> 0 do
  begin
    if (mask and 1) <> 0 then Inc(Result);
    mask := mask shr 1;
  end;
end;

function ScaleToMask(v: Byte; mask: QWord): QWord;
var
  bits, shift: Integer;
  maxv: QWord;
begin
  if mask = 0 then Exit(0);
  bits := MaskBits(mask);
  shift := MaskShift(mask);
  if bits >= 16 then
    maxv := $ffff
  else
    maxv := (QWord(1) shl bits) - 1;
  Result := ((QWord(v) * maxv + 127) div 255) shl shift;
  Result := Result and mask;
end;

function RGBToXPixel(visual: PVisual; r, g, b: Byte): QWord;
begin
  Result := ScaleToMask(r, visual^.red_mask) or
            ScaleToMask(g, visual^.green_mask) or
            ScaleToMask(b, visual^.blue_mask);
end;

procedure TForm1.FormCreate(Sender: TObject);
begin
  { This form is only a Lazarus/LCL host for TCanvas and TTimer.
    The real dockapp window is created manually with Xlib, like wmcube/wmMoonClock. }
  BorderStyle := bsNone;
  Width := 1;
  Height := 1;
  Left := -2000;
  Top := -2000;

  FBmp := TBitmap.Create;
  FBmp.SetSize(64, 64);

  CreateClassicDockappWindows;
  DrawDockBitmap;
  PushBitmapToX;

  FTimer := TTimer.Create(Self);
  FTimer.Interval := 100;
  FTimer.OnTimer := @DockTimer;
  FTimer.Enabled := True;
end;

procedure TForm1.FormShow(Sender: TObject);
begin
  { Hide the Lazarus form. The visible/dockable object is the Xlib icon window. }
  Hide;
end;

procedure TForm1.FormDestroy(Sender: TObject);
begin
  FTimer := nil;

  if FDisplay <> nil then
  begin
    if FGC <> nil then
      XFreeGC(PDisplay(FDisplay), TGC(FGC));
    if FIconWin <> 0 then
      XDestroyWindow(PDisplay(FDisplay), TWindow(FIconWin));
    if FWin <> 0 then
      XDestroyWindow(PDisplay(FDisplay), TWindow(FWin));
    XCloseDisplay(PDisplay(FDisplay));
  end;

  FreeAndNil(FBmp);
end;

procedure TForm1.CreateClassicDockappWindows;
var
  dpy: PDisplay;
  screen: cint;
  root, win, iconWin: TWindow;
  visual: PVisual;
  depth: cint;
  black, white: QWord;
  sizeHints: TXSizeHints;
  wmHints: TXWMHints;
  classHint: TXClassHint;
  winName, klass: AnsiString;
  argv0: PChar;
  argv: array[0..0] of PChar;
  image: PXImage;
  dataPtr: PChar;
begin
  if FXReady then Exit;

  dpy := XOpenDisplay(nil);
  if dpy = nil then
  begin
    WriteLn('lazdockx: cannot open X display');
    Exit;
  end;

  screen := DefaultScreen(dpy);
  root := RootWindow(dpy, screen);
  visual := DefaultVisual(dpy, screen);
  depth := DefaultDepth(dpy, screen);
  black := QWord(BlackPixel(dpy, screen));
  white := QWord(WhitePixel(dpy, screen));

  win := XCreateSimpleWindow(dpy, root, 0, 0, 64, 64, 1, white, black);
  iconWin := XCreateSimpleWindow(dpy, win, 0, 0, 64, 64, 1, white, black);

  FillChar(sizeHints, SizeOf(sizeHints), 0);
  sizeHints.flags := USSize or USPosition;
  sizeHints.x := 0;
  sizeHints.y := 0;
  sizeHints.width := 64;
  sizeHints.height := 64;
  XSetWMNormalHints(dpy, win, @sizeHints);

  winName := BaseNameOf(ParamStr(0));
  klass := winName;  { classic dockapps usually use program name, not DockApp }
  classHint.res_name := PChar(winName);
  classHint.res_class := PChar(klass);
  XSetClassHint(dpy, win, @classHint);
  XStoreName(dpy, win, PChar(winName));

  XSelectInput(dpy, win, ExposureMask or ButtonPressMask or ButtonReleaseMask or PointerMotionMask or StructureNotifyMask);
  XSelectInput(dpy, iconWin, ExposureMask or ButtonPressMask or ButtonReleaseMask or PointerMotionMask or StructureNotifyMask);

  FillChar(wmHints, SizeOf(wmHints), 0);
  wmHints.initial_state := WithdrawnState;
  wmHints.icon_window := iconWin;
  wmHints.icon_x := 0;
  wmHints.icon_y := 0;
  wmHints.window_group := win;
  wmHints.flags := StateHint or IconWindowHint or IconPositionHint or WindowGroupHint;
  XSetWMHints(dpy, win, @wmHints);

  argv0 := PChar(winName);
  argv[0] := argv0;
  XSetCommand(dpy, win, @argv[0], 1);

  FImageData := nil;
  SetLength(FImageData, 64 * 64 * 4);
  dataPtr := PChar(@FImageData[0]);
  image := XCreateImage(dpy, visual, depth, ZPixmap, 0, dataPtr, 64, 64, 32, 0);
  if image = nil then
  begin
    WriteLn('lazdockx: XCreateImage failed');
    Exit;
  end;

  FDisplay := dpy;
  FScreen := screen;
  FRoot := QWord(root);
  FWin := QWord(win);
  FIconWin := QWord(iconWin);
  FVisual := visual;
  FDepth := depth;
  FGC := XCreateGC(dpy, root, 0, nil);
  FImage := image;

  { Like classic dockapps: map the leader window, not necessarily iconWin. }
  XMapWindow(dpy, win);
  XFlush(dpy);

  FXReady := True;
  WriteLn('lazdockx: created classic Xlib dockapp windows');
  Flush(Output);
end;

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
  FBmp.Canvas.TextOut(5, 47, 'x' + IntToStr(FTick mod 100));

  cx := 32;
  cy := 28;
  ang := (FTick mod 40) * 2 * Pi / 40.0;  // full rotation in about 4 seconds
  x2 := cx + Round(Cos(ang) * 20);
  y2 := cy + Round(Sin(ang) * 20);

  FBmp.Canvas.Pen.Color := clYellow;
  FBmp.Canvas.Line(cx, cy, x2, y2);

  FBmp.Canvas.Brush.Color := clRed;
  FBmp.Canvas.Ellipse(cx - 2, cy - 2, cx + 3, cy + 3);
end;

procedure TForm1.PushBitmapToX;
var
  dpy: PDisplay;
  img: PXImage;
  vis: PVisual;
  xPos, yPos: Integer;
  c: TColor;
  rgb: LongInt;
  r, g, b: Byte;
  pixel: QWord;
begin
  if not FXReady then Exit;
  dpy := PDisplay(FDisplay);
  img := PXImage(FImage);
  vis := PVisual(FVisual);
  if (dpy = nil) or (img = nil) or (vis = nil) then Exit;

  for yPos := 0 to 63 do
    for xPos := 0 to 63 do
    begin
      c := ColorToRGB(FBmp.Canvas.Pixels[xPos, yPos]);
      rgb := LongInt(c);
      r := Byte(rgb and $ff);
      g := Byte((rgb shr 8) and $ff);
      b := Byte((rgb shr 16) and $ff);
      pixel := RGBToXPixel(vis, r, g, b);
      img^.f.put_pixel(img, xPos, yPos, culong(pixel));
    end;

  { Copy the same image into both windows, as wmgeneral.RedrawWindow does. }
  XPutImage(dpy, TDrawable(FIconWin), TGC(FGC), img, 0, 0, 0, 0, 64, 64);
  XPutImage(dpy, TDrawable(FWin), TGC(FGC), img, 0, 0, 0, 0, 64, 64);
  XFlush(dpy);
end;

procedure TForm1.DockTimer(Sender: TObject);
begin
  Inc(FTick);
  if (FTick mod 10) = 0 then
  begin
    WriteLn('lazdockx XPutImage tick ', FTick);
    Flush(Output);
  end;

  DrawDockBitmap;
  PushBitmapToX;
end;

end.
