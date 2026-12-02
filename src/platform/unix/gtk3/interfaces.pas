unit Interfaces;

{$mode objfpc}{$H+}

interface

uses
  InterfaceBase, LCLType, Gtk3Int;

type

  { TGtk3WidgetSetEx }

  TGtk3WidgetSetEx = class(TGtk3WidgetSet)
  public
    procedure AppInit(var ScreenInfo: TScreenInfo); override;
    function GetDpiForMonitor(hMonitor: HMONITOR; dpiType: TMonitorDpiType; out dpiX: UINT; out dpiY: UINT): HRESULT; override;
  end;

implementation

uses
  XLib, SysUtils, Forms, LazGLib2, LazGObject2, LazGdk3, LazGtk3;

const
  ThemeCss =
    '/* Double Commander: make tabs and flat buttons distinguishable on dark themes.'+LineEnding +
    '   Application priority: a user gtk-3.0/gtk.css can still override it. */'+LineEnding +
    'notebook > header > tabs > tab {'+LineEnding +
    '  padding: 2px 10px;'+LineEnding +
    '  margin: 0 1px;'+LineEnding +
    '  border: 1px solid alpha(@theme_fg_color, 0.15);'+LineEnding +
    '  border-bottom: none;'+LineEnding +
    '  background-color: alpha(@theme_fg_color, 0.04);'+LineEnding +
    '  color: alpha(@theme_fg_color, 0.65);'+LineEnding +
    '}'+LineEnding +
    'notebook > header > tabs > tab:hover {'+LineEnding +
    '  background-color: alpha(@theme_fg_color, 0.10);'+LineEnding +
    '  color: @theme_fg_color;'+LineEnding +
    '}'+LineEnding +
    'notebook > header > tabs > tab:checked {'+LineEnding +
    '  background-color: alpha(@theme_selected_bg_color, 0.35);'+LineEnding +
    '  color: @theme_fg_color;'+LineEnding +
    '  box-shadow: inset 0 3px @theme_selected_bg_color;'+LineEnding +
    '}'+LineEnding +
    '/* Flat toolbar buttons (drive bar, main toolbar): accent-colored hover/pressed */'+LineEnding +
    'toolbar toolbutton > button.toolbutton:hover {'+LineEnding +
    '  background-image: none;'+LineEnding +
    '  background-color: alpha(@theme_selected_bg_color, 0.35);'+LineEnding +
    '  border-color: @theme_selected_bg_color;'+LineEnding +
    '  box-shadow: none;'+LineEnding +
    '}'+LineEnding +
    'toolbar toolbutton > button.toolbutton:active,'+LineEnding +
    'toolbar toolbutton > button.toolbutton:checked {'+LineEnding +
    '  background-image: none;'+LineEnding +
    '  background-color: alpha(@theme_selected_bg_color, 0.55);'+LineEnding +
    '  border-color: @theme_selected_bg_color;'+LineEnding +
    '  box-shadow: none;'+LineEnding +
    '}'+LineEnding +
    '/* Progress bars: full-height bar, the text is drawn inside (TKASProgressBar) */'+LineEnding +
    'progressbar.horizontal > trough {'+LineEnding +
    '  min-height: 18px;'+LineEnding +
    '}'+LineEnding +
    'progressbar.horizontal > trough > progress {'+LineEnding +
    '  min-height: 16px;'+LineEnding +
    '}'+LineEnding;

{ TGtk3WidgetSetEx }

procedure TGtk3WidgetSetEx.AppInit(var ScreenInfo: TScreenInfo);
var
  AProvider: PGtkCssProvider;
begin
  inherited AppInit(ScreenInfo);
  AProvider:= gtk_css_provider_new;
  if gtk_css_provider_load_from_data(AProvider, PChar(ThemeCss), -1, nil) then
    gtk_style_context_add_provider_for_screen(gdk_screen_get_default,
      PGtkStyleProvider(AProvider), GTK_STYLE_PROVIDER_PRIORITY_APPLICATION);
  g_object_unref(AProvider);
end;

function TGtk3WidgetSetEx.GetDpiForMonitor(hMonitor: HMONITOR;
  dpiType: TMonitorDpiType; out dpiX: UINT; out dpiY: UINT): HRESULT;
var
  ADisplay: PGdkDisplay;
  AMonitor: PGdkMonitor;
  AMonitorRect: TGdkRectangle;
  AWmm, AHmm, AMonitorIdx, ANMon: gint;
  AScreenDpi: gdouble;
  AFallback: UINT;
begin
  Result := S_OK;
  AScreenDpi := gdk_screen_get_resolution(gdk_screen_get_default);

  if AScreenDpi > 0 then
    AFallback := Round(AScreenDpi)
  else
    AFallback := 96;

  dpiX := AFallback;
  dpiY := AFallback;

  if hMonitor = 0 then
    Exit;

  AMonitorIdx := Integer(hMonitor) - 1;
  ADisplay := gdk_display_get_default;

  if ADisplay = nil then
    Exit;

  ANMon := gdk_display_get_n_monitors(ADisplay);
  if (AMonitorIdx < 0) or (AMonitorIdx >= ANMon) then
  begin
    Result := S_FALSE;
    Exit;
  end;

  AMonitor := gdk_display_get_monitor(ADisplay, AMonitorIdx);
  if AMonitor = nil then
  begin
    Result := S_FALSE;
    Exit;
  end;

  case dpiType of
    MDT_RAW_DPI:
    begin
      gdk_monitor_get_geometry(AMonitor, @AMonitorRect);
      AWmm := gdk_monitor_get_width_mm(AMonitor);
      AHmm := gdk_monitor_get_height_mm(AMonitor);
      if AWmm > 0 then
        dpiX := Round(AMonitorRect.width * 25.4 / AWmm)
      else
        dpiX := 96;
      if AHmm > 0 then
        dpiY := Round(AMonitorRect.height * 25.4 / AHmm)
      else
        dpiY := 96;
    end;
  end;
end;

function IsX11: Boolean;
var
  AValue: String;
begin
  AValue:= LowerCase(GetEnvironmentVariable('XDG_SESSION_TYPE'));
  Result:= (AValue = 'x11');
  if not Result then
  begin
    AValue:= LowerCase(GetEnvironmentVariable('GDK_BACKEND'));
    Result:= (AValue = 'x11');
  end;
end;

initialization
  if IsX11 then begin
    WriteLn('XInitThreads: ', XInitThreads);
  end;
  CreateWidgetset(TGtk3WidgetSetEx);

finalization
  FreeWidgetSet;

end.

