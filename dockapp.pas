unit DockApp;

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, Graphics,
  ctypes, x, xlib, xutil;

type
  { TDockApp

    Classic Window Maker dockapp output backend.
    Drawing remains Lazarus-style: draw into a 64x64 TBitmap.Canvas,
    then call PutBitmap().

    Internally this creates the classic pair:
      FWin     - leader/client window
      FIconWin - WM_HINTS.icon_window, the dock-visible window
  }

  TDockApp = class
  private
    FDisplay: PDisplay;
    FScreen: cint;
    FRoot: TWindow;
    FWin: TWindow;
    FIconWin: TWindow;
    FGC: TGC;
    FImage: PXImage;
    FImageData: array of Byte;
    FVisual: PVisual;
    FDepth: cint;
    FWidth: Integer;
    FHeight: Integer;
    FReady: Boolean;
    FClosed: Boolean;

    FDragging: Boolean;
    FDragRootX, FDragRootY: Integer;
    FDragWinX, FDragWinY: Integer;

    procedure HandleEvent(const E: TXEvent);
    procedure PutBitmapPixels(Bmp: TBitmap);
  public
    constructor Create;
    destructor Destroy; override;

    function Open(const AName: string; AWidth, AHeight: Integer;
      const AClassName: string = ''): Boolean;
    procedure Close;

    procedure PutBitmap(Bmp: TBitmap);
    procedure ProcessEvents;

    property Ready: Boolean read FReady;
    property Closed: Boolean read FClosed;
    property Window: TWindow read FWin;
    property IconWindow: TWindow read FIconWin;
  end;

implementation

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

constructor TDockApp.Create;
begin
  inherited Create;
end;

destructor TDockApp.Destroy;
begin
  Close;
  inherited Destroy;
end;

function TDockApp.Open(const AName: string; AWidth, AHeight: Integer;
  const AClassName: string): Boolean;
var
  black, white: QWord;
  sizeHints: TXSizeHints;
  wmHints: TXWMHints;
  classHint: TXClassHint;
  winName, wmClassName: AnsiString;
  argv0: PChar;
  argv: array[0..0] of PChar;
  dataPtr: PChar;
begin
  Result := False;
  if FReady then Exit(True);

  FWidth := AWidth;
  FHeight := AHeight;
  if FWidth <= 0 then FWidth := 64;
  if FHeight <= 0 then FHeight := 64;

  FDisplay := XOpenDisplay(nil);
  if FDisplay = nil then
  begin
    WriteLn('dockapp: cannot open X display');
    Exit;
  end;

  FScreen := DefaultScreen(FDisplay);
  FRoot := RootWindow(FDisplay, FScreen);
  FVisual := DefaultVisual(FDisplay, FScreen);
  FDepth := DefaultDepth(FDisplay, FScreen);
  black := QWord(BlackPixel(FDisplay, FScreen));
  white := QWord(WhitePixel(FDisplay, FScreen));

  FWin := XCreateSimpleWindow(FDisplay, FRoot, 0, 0, FWidth, FHeight, 1, white, black);
  FIconWin := XCreateSimpleWindow(FDisplay, FWin, 0, 0, FWidth, FHeight, 1, white, black);

  FillChar(sizeHints, SizeOf(sizeHints), 0);
  sizeHints.flags := USSize or USPosition;
  sizeHints.x := 0;
  sizeHints.y := 0;
  sizeHints.width := FWidth;
  sizeHints.height := FHeight;
  XSetWMNormalHints(FDisplay, FWin, @sizeHints);

  winName := AName;
  if winName = '' then winName := 'lazdock';
  if AClassName <> '' then
    wmClassName := AClassName
  else
    wmClassName := winName;

  classHint.res_name := PChar(winName);
  classHint.res_class := PChar(wmClassName);
  XSetClassHint(FDisplay, FWin, @classHint);
  XStoreName(FDisplay, FWin, PChar(winName));

  XSelectInput(FDisplay, FWin,
    ExposureMask or ButtonPressMask or ButtonReleaseMask or
    PointerMotionMask or StructureNotifyMask);
  XSelectInput(FDisplay, FIconWin,
    ExposureMask or ButtonPressMask or ButtonReleaseMask or
    PointerMotionMask or StructureNotifyMask);

  FillChar(wmHints, SizeOf(wmHints), 0);
  wmHints.initial_state := WithdrawnState;
  wmHints.icon_window := FIconWin;
  wmHints.icon_x := 0;
  wmHints.icon_y := 0;
  wmHints.window_group := FWin;
  wmHints.flags := StateHint or IconWindowHint or IconPositionHint or WindowGroupHint;
  XSetWMHints(FDisplay, FWin, @wmHints);

  argv0 := PChar(winName);
  argv[0] := argv0;
  XSetCommand(FDisplay, FWin, @argv[0], 1);

  SetLength(FImageData, FWidth * FHeight * 4);
  dataPtr := PChar(@FImageData[0]);
  FImage := XCreateImage(FDisplay, FVisual, FDepth, ZPixmap, 0,
    dataPtr, FWidth, FHeight, 32, 0);
  if FImage = nil then
  begin
    WriteLn('dockapp: XCreateImage failed');
    Close;
    Exit;
  end;

  FGC := XCreateGC(FDisplay, FRoot, 0, nil);

  XMapWindow(FDisplay, FWin);
  XFlush(FDisplay);

  FReady := True;
  Result := True;
end;

procedure TDockApp.Close;
begin
  if FDisplay <> nil then
  begin
    { Do not call XDestroyImage here: FImage^.data points into a Pascal
      dynamic array, not Xlib-allocated memory. XCloseDisplay is enough
      for process cleanup of server-side resources. }
    FImage := nil;

    if FGC <> nil then
    begin
      XFreeGC(FDisplay, FGC);
      FGC := nil;
    end;

    if FIconWin <> 0 then
    begin
      XDestroyWindow(FDisplay, FIconWin);
      FIconWin := 0;
    end;

    if FWin <> 0 then
    begin
      XDestroyWindow(FDisplay, FWin);
      FWin := 0;
    end;

    XCloseDisplay(FDisplay);
    FDisplay := nil;
  end;

  FImageData := nil;
  FReady := False;
end;

procedure TDockApp.PutBitmapPixels(Bmp: TBitmap);
var
  xPos, yPos: Integer;
  c: TColor;
  rgb: LongInt;
  r, g, b: Byte;
  pixel: QWord;
begin
  if (not FReady) or (FImage = nil) or (FVisual = nil) then Exit;

  for yPos := 0 to FHeight - 1 do
    for xPos := 0 to FWidth - 1 do
    begin
      c := ColorToRGB(Bmp.Canvas.Pixels[xPos, yPos]);
      rgb := LongInt(c);
      r := Byte(rgb and $ff);
      g := Byte((rgb shr 8) and $ff);
      b := Byte((rgb shr 16) and $ff);
      pixel := RGBToXPixel(FVisual, r, g, b);
      FImage^.f.put_pixel(FImage, xPos, yPos, culong(pixel));
    end;
end;

procedure TDockApp.PutBitmap(Bmp: TBitmap);
begin
  if (not FReady) or (Bmp = nil) then Exit;

  PutBitmapPixels(Bmp);

  XPutImage(FDisplay, TDrawable(FIconWin), FGC, FImage, 0, 0, 0, 0, FWidth, FHeight);
  XPutImage(FDisplay, TDrawable(FWin), FGC, FImage, 0, 0, 0, 0, FWidth, FHeight);
  XFlush(FDisplay);
end;

procedure TDockApp.HandleEvent(const E: TXEvent);
var
  attrs: TXWindowAttributes;
  newX, newY: Integer;
begin
  case E._type of
    Expose:
      begin
        { The next timer tick will repaint. }
      end;

    DestroyNotify:
      FClosed := True;

    ButtonPress:
      if E.xbutton.button = 1 then
      begin
        FDragging := True;
        FDragRootX := E.xbutton.x_root;
        FDragRootY := E.xbutton.y_root;
        FillChar(attrs, SizeOf(attrs), 0);
        if XGetWindowAttributes(FDisplay, FWin, @attrs) <> 0 then
        begin
          FDragWinX := attrs.x;
          FDragWinY := attrs.y;
        end
        else
        begin
          FDragWinX := 0;
          FDragWinY := 0;
        end;
      end;

    MotionNotify:
      if FDragging then
      begin
        newX := FDragWinX + (E.xmotion.x_root - FDragRootX);
        newY := FDragWinY + (E.xmotion.y_root - FDragRootY);
        XMoveWindow(FDisplay, FWin, newX, newY);
        XFlush(FDisplay);
      end;

    ButtonRelease:
      if E.xbutton.button = 1 then
        FDragging := False;
  end;
end;

procedure TDockApp.ProcessEvents;
var
  E: TXEvent;
begin
  if not FReady then Exit;

  while XPending(FDisplay) > 0 do
  begin
    XNextEvent(FDisplay, @E);
    HandleEvent(E);
  end;
end;

end.
