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

  public

  end;

var
  Form1: TForm1;

implementation

uses
{$IFDEF LCLGTK2}
  gtk2, gdk2, gdk2x, xlib, xatom,
{$ENDIF}
  ctypes, x;
{$R *.lfm}

{ TForm1 }

procedure TForm1.FormCreate(Sender: TObject);
begin
  BorderStyle := bsNone;
  Width := 64;
  Height := 64;
  Constraints.MinWidth := 64;
  Constraints.MaxWidth := 64;
  Constraints.MinHeight := 64;
  Constraints.MaxHeight := 64;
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
begin
  widget := PGtkWidget(Self.Handle);
  gtk_widget_realize(widget);

  dpy := GDK_DISPLAY_XDISPLAY(gdk_display_get_default);
  win := gdk_x11_drawable_get_xid(widget^.window);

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
{$ELSE}
begin
end;
{$ENDIF}

end.

