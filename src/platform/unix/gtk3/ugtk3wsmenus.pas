unit uGtk3WSMenus;

{$mode objfpc}{$H+}

interface

uses
  Classes, SysUtils, Menus, Graphics, LCLType, Gtk3WSMenus, Gtk3Widgets,
  LazGtk3, LazCairo1, LazGlib2;

type

  { TGtk3MenuItemEx }

  TGtk3MenuItemEx = class(TGtk3MenuItem)
  strict private
    class function MenuItemDraw(AWidget: PGtkWidget; ACairo: Pcairo_t; AData: GPointer): gboolean; cdecl; static;
  protected
    function CreateWidget(const Params: TCreateParams): PGtkWidget; override;
  end;

  { TGtk3WSMenuItemEx }

  TGtk3WSMenuItemEx = class(TGtk3WSMenuItem)
  published
    class function CreateHandle(const AMenuItem: TMenuItem): HMENU; override;
  end;

  { TGtk3WSPopupMenuEx }

  TGtk3WSPopupMenuEx = class(TGtk3WSPopupMenu)
  published
    class procedure Popup(const APopupMenu: TPopupMenu; const X, Y: integer); override;
  end;

implementation

uses
  LCLIntf, Forms, Controls, ImgList, WSMenus, WSLCLClasses, Gtk3Objects,
  Gtk3Procs, Gtk3Int, LMessages, LCLMessageGlue, LazGObject2, LazGdk3,
  LazGdkPixbuf2;

function gtk_image_menu_item_get_image(image_menu_item: PGtkImageMenuItem): PGtkWidget; external;

{ TGtk3MenuItemEx }

class function TGtk3MenuItemEx.MenuItemDraw(AWidget: PGtkWidget; ACairo: Pcairo_t;
  AData: GPointer): gboolean; cdecl;
var
  ARect: TRect;
  AFactor: Double;
  ACanvas: TCanvas;
  AForm: TCustomForm;
  AParentMenu: TMenu;
  AMenuItem: TMenuItem;
  AAlloc: TGtkAllocation;
  ADC: TGtk3DeviceContext;
  ImageWidth, APPI: Integer;
  ImageList: TCustomImageList;
  Res: TScaledImageListResolution;
begin
  Result := False;

  AMenuItem := TMenuItem(AData);
  if Assigned(AMenuItem.OnDrawItem) then
    Exit;

  AParentMenu := AMenuItem.GetParentMenu;
  if Assigned(AParentMenu) and Assigned(AParentMenu.OnDrawItem) then
    Exit;

  AWidget^.get_allocation(@AAlloc);
  ARect := Rect(0, 0, AAlloc.width, AAlloc.height);

  ADC := TGtk3DeviceContext.CreateFromCairo(AWidget, ACairo);
  ACanvas := TCanvas.Create;
  ACanvas.Handle := HDC(ADC);
  try
    ImageWidth := 0;
    ImageList := nil;
    AMenuItem.GetImageList(ImageList, ImageWidth);
    if (ImageList <> nil) and (AMenuItem.ImageIndex >= 0)
       and (AMenuItem.ImageIndex < ImageList.Count) then
    begin
      if ImageWidth <= 0 then
      begin
        ImageWidth := ImageList.Width;
      end;
      if ImageWidth <= 0 then
      begin
        ImageWidth := GetSystemMetrics(SM_CXSMICON);
      end;
      APPI := 96;
      AFactor := 1;
      AForm := nil;
      if Assigned(AParentMenu) then
      begin
        if AParentMenu.Owner is TCustomForm then
          AForm := TCustomForm(AParentMenu.Owner)
        else if AParentMenu.Parent is TCustomForm then
          AForm := TCustomForm(AParentMenu.Parent);
      end;
      if (AForm = nil) then
      begin
        AForm := Screen.ActiveCustomForm;
      end;
      if Assigned(AForm) then
      begin
        APPI := AForm.PixelsPerInch;
        AFactor := AForm.GetCanvasScaleFactor;
      end;

      Res := ImageList.ResolutionForPPI[ImageWidth, APPI, AFactor];

      if Assigned(Res.Resolution) then
      begin
        Res.Draw(ACanvas, 0, 0, AMenuItem.ImageIndex, AMenuItem.Enabled);
        Result := True;
      end;
    end
    else begin
      ACanvas.StretchDraw(ARect, AMenuItem.Bitmap);
    end;
  finally
    ACanvas.Handle := 0;
    ACanvas.Free;
    ADC.Free;
  end;
end;

function TGtk3MenuItemEx.CreateWidget(const Params: TCreateParams): PGtkWidget;
var
  ImageWidth: Integer;
  AMenuIcon: PGtkImage;
  AGtkImage: PGtkWidget;
  ImgPixbuf: PGdkPixbuf;
  ImageList: TCustomImageList;
  AGtkMenuItem: PGtkImageMenuItem;
begin
  if (MenuItem.HasIcon) then
  begin
    ImageWidth:= 0;
    ImageList:= nil;
    MenuItem.GetImageList(ImageList, ImageWidth);
    if (ImageList <> nil) and (MenuItem.ImageIndex >= 0)
       and (MenuItem.ImageIndex < ImageList.Count) then
    begin
      if ImageWidth <= 0 then
      begin
        ImageWidth := ImageList.Width;
      end;
    end;
    if ImageWidth <= 0 then
    begin
      ImageWidth := GetSystemMetrics(SM_CXSMICON);
    end;

    ImgPixbuf := gdk_pixbuf_new(GDK_COLORSPACE_RGB, True, 8, ImageWidth, ImageWidth);
    AMenuIcon := TGtkImage.new_from_pixbuf(ImgPixbuf);
    g_object_unref(PGObject(ImgPixbuf));

    AGtkMenuItem := gtk_image_menu_item_new();
    AGtkMenuItem^.set_image(AMenuIcon);
    AGtkMenuItem^.set_always_show_image(true);
    AGtkImage:= gtk_image_menu_item_get_image(AGtkMenuItem);
    g_signal_connect_data(AGtkImage, 'draw', TGCallback(@MenuItemDraw), MenuItem, nil, G_CONNECT_DEFAULT);

    if (MenuItem.Caption <> cLineCaption) then
    begin
      PGtkMenuItem(AGtkMenuItem)^.use_underline := True;
      PGtkMenuItem(AGtkMenuItem)^.set_label(Pgchar(ReplaceAmpersandsWithUnderscores(MenuItem.Caption)));
      PGtkMenuItem(AGtkMenuItem)^.set_sensitive(MenuItem.Enabled);
    end;

    Exit(AGtkMenuItem)
  end;
  Result:= inherited CreateWidget(Params);
end;

{ TGtk3WSMenuItemEx }

class function TGtk3WSMenuItemEx.CreateHandle(const AMenuItem: TMenuItem): HMENU;
begin
  Result := HMENU(TGtk3MenuItemEx.Create(AMenuItem));

  if AMenuItem.Visible then
  begin
    TGtk3MenuItemEx(Result).show;
  end;
end;

{ TGtk3WSPopupMenuEx }

class procedure TGtk3WSPopupMenuEx.Popup(const APopupMenu: TPopupMenu;
  const X, Y: integer);
// On Wayland the legacy gtk_menu_popup() with absolute coordinates may anchor
// the menu to the wrong parent surface, so e.g. the drive button menu opens far
// below the click. Anchor it explicitly to the form's toplevel window instead.

  procedure SynthesizeRelease(ATarget: TWinControl; AMsgId: Cardinal);
  var
    Msg: TLMMouse;
    Pt: TPoint;
  begin
    Pt := ATarget.ScreenToClient(Point(X, Y));
    FillChar(Msg{%H-}, SizeOf(Msg), 0);
    Msg.Msg := AMsgId;
    Msg.XPos := SmallInt(Pt.X);
    Msg.YPos := SmallInt(Pt.Y);
    LCLMessageGlue.DeliverMessage(ATarget, TLMessage(Msg));
  end;

var
  OX, OY: gint;
  ARect: TGdkRectangle;
  AForm: TCustomForm;
  AEvent: PGdkEvent;
  AWindow: PGdkWindow;
  ThisMenu: PGtkWidget;
  ASourceWin: TWinControl;
  ALeftDown, ARightDown, AMiddleDown: Boolean;
begin
  if not Gtk3WidgetSet.IsWayland then
  begin
    inherited Popup(APopupMenu, X, Y);
    Exit;
  end;

  AForm := nil;
  if APopupMenu.PopupComponent is TControl then
    AForm := GetParentForm(TControl(APopupMenu.PopupComponent));
  if (AForm = nil) then
    AForm := Screen.ActiveCustomForm;
  AWindow := nil;
  if Assigned(AForm) and AForm.HandleAllocated then
    AWindow := TGtk3Widget(AForm.Handle).Widget^.get_toplevel^.get_window;
  AEvent := gtk_get_current_event;
  // No toplevel or no trigger event: keep the default behaviour
  if (AEvent = nil) or not Gtk3IsGdkWindow(AWindow) then
  begin
    if Assigned(AEvent) then gdk_event_free(AEvent);
    inherited Popup(APopupMenu, X, Y);
    Exit;
  end;

  ALeftDown := SmallInt(Gtk3WidgetSet.GetKeyState(VK_LBUTTON)) < 0;
  ARightDown := SmallInt(Gtk3WidgetSet.GetKeyState(VK_RBUTTON)) < 0;
  AMiddleDown := SmallInt(Gtk3WidgetSet.GetKeyState(VK_MBUTTON)) < 0;

  ASourceWin := nil;
  if APopupMenu.PopupComponent is TWinControl then
    ASourceWin := TWinControl(APopupMenu.PopupComponent);
  if (ASourceWin = nil) or not ASourceWin.HandleAllocated then
    ASourceWin := FindLCLWindow(Point(X, Y));

  if ARightDown and (ASourceWin <> nil) and ASourceWin.HandleAllocated and
    (TGtk3Widget(ASourceWin.Handle) is TGtk3NoteBook) and
    TGtk3NoteBook(ASourceWin.Handle).RightClickUpPending then
    ARightDown := False;

  // X, Y are "screen" coordinates as produced by TGtk3Widget.ClientToScreen:
  // toplevel-relative position + toplevel origin. Undo the origin part.
  Gtk3SafeWindowOrigin(AWindow, @OX, @OY);
  ARect.x := X - OX;
  ARect.y := Y - OY;
  ARect.width := 1;
  ARect.height := 1;

  Application.CancelHint;
  TGtk3Menu(APopupMenu.Handle).PopupPoint := Point(X, Y);
  ThisMenu := TGtk3Menu(APopupMenu.Handle).Widget;
  gtk_menu_popup_at_rect(PGtkMenu(ThisMenu), AWindow, @ARect,
    GDK_GRAVITY_NORTH_WEST, GDK_GRAVITY_NORTH_WEST, AEvent);
  gdk_event_free(AEvent);

  while ThisMenu^.get_visible do
  begin
    try
      Gtk3WidgetSet.AppProcessMessages;
    except
      if Application.CaptureExceptions then
        Application.HandleException(APopupMenu)
      else
        raise;
    end;
    if Application.Terminated then Break;
    if not ThisMenu^.get_visible then Break;
    Application.Idle(False);
  end;

  if not (ALeftDown or ARightDown or AMiddleDown) then
    Exit;

  if (ASourceWin <> nil) and ASourceWin.HandleAllocated then
  begin
    if ARightDown then
      SynthesizeRelease(ASourceWin, LM_RBUTTONUP);
    if ALeftDown then
      SynthesizeRelease(ASourceWin, LM_LBUTTONUP);
    if AMiddleDown then
      SynthesizeRelease(ASourceWin, LM_MBUTTONUP);
  end;
end;

initialization
  WSMenus.RegisterMenuItem;
  RegisterWSComponent(TMenuItem, TGtk3WSMenuItemEx);
  WSMenus.RegisterMenu;
  WSMenus.RegisterPopupMenu;
  RegisterWSComponent(TPopupMenu, TGtk3WSPopupMenuEx);

end.

