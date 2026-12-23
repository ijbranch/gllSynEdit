{-------------------------------------------------------------------------------
The contents of this file are subject to the Mozilla Public License
Version 1.1 (the "License"); you may not use this file except in compliance
with the License. You may obtain a copy of the License at
http://www.mozilla.org/MPL/

Software distributed under the License is distributed on an "AS IS" basis,
WITHOUT WARRANTY OF ANY KIND, either express or implied. See the License for
the specific language governing rights and limitations under the License.

Tests of TSynEdit.FontQuality: the property keeps what it is given, and the
editor text and the line numbers are drawn with the smoothing it names.

A black on white editor is painted into a bitmap and its pixels are sorted:
ClearType leaves coloured fringes, greyscale smoothing leaves greys and no
colour, and no smoothing leaves black and white only.
-------------------------------------------------------------------------------}

unit TestFontQuality;

interface

uses
  DUnitX.TestFramework;

type
  [TestFixture]
  TFontQualityTests = class
  public
    /// <summary>
    ///   Proves the property takes a value at all. The setter used to change only
    ///   Font.Quality, and the font's change handler then put the old value back,
    ///   so FontQuality always read fqClearTypeNatural.
    /// </summary>
    [Test] procedure SetValue_IsKept;
    /// <summary>
    ///   Proves a value survives being stored in a form and loaded again.
    /// </summary>
    [Test] procedure Value_SurvivesStreaming;
    /// <summary>
    ///   Proves the default is unchanged: text and line numbers still use ClearType.
    /// </summary>
    [Test] procedure Default_DrawsClearType;
    /// <summary>
    ///   Proves fqAntialiased switches ClearType off: smoothed, but with no coloured pixel,
    ///   in the text and in the line numbers, whether the gutter uses its own font or not.
    /// </summary>
    [Test] procedure Antialiased_DrawsGreysOnly;
    /// <summary>
    ///   Proves fqNonAntialiased switches smoothing off: black and white pixels only.
    /// </summary>
    [Test] procedure NonAntialiased_DrawsBlackAndWhiteOnly;
    /// <summary>
    ///   Proves one editor's choice does not leak into the next one painted: all editors
    ///   draw through one shared render target.
    /// </summary>
    [Test] procedure TwoEditors_KeepTheirOwnQuality;
    /// <summary>
    ///   Proves changing the quality of a zoomed editor leaves the size that a zoom reset returns to.
    /// </summary>
    [Test] procedure ChangeWhileZoomed_KeepsTheOriginalSize;
    /// <summary>
    ///   Proves the quality change measures wrapped lines again: they break where they do in an
    ///   editor that had the quality before it wrapped, and the scroll bar has the new row count.
    /// </summary>
    [Test] procedure ChangeWhileWrapped_WrapsAgain;
    /// <summary>
    ///   Proves the editor's smoothing does not reach the print font, where it would change the
    ///   letter widths and so the page layout.
    /// </summary>
    [Test] procedure Printing_KeepsClearTypeNatural;
  end;

implementation

uses
  System.Classes,
  System.SysUtils,
  System.UITypes,
  Winapi.Windows,
  Vcl.Controls,
  Vcl.Forms,
  Vcl.Graphics,
  Vcl.StdCtrls,
  SynEdit,
  SynEditTypes,
  SynEditMiscClasses,
  SynEditPrint;

type
  /// <summary>How many pixels of a painted editor are neither black nor white.</summary>
  TPixelCount = record
    /// <summary>Pixels whose red, green and blue differ.</summary>
    Coloured: Integer;
    /// <summary>Grey pixels other than black and white.</summary>
    Grey: Integer;
    /// <summary>Black pixels: zero means that no text was drawn at all.</summary>
    Black: Integer;
  end;

// Sets up a black on white editor with nothing on it but text and line numbers.
procedure PrepareEditor(AEditor: TSynEdit; AGutterFontStyle: Boolean);
begin
  AEditor.SetBounds(0, 0, 400, 120);
  AEditor.BorderStyle := bsNone;
  AEditor.ScrollBars := ssNone;
  AEditor.RightEdge := 0;
  AEditor.Color := clWhite;
  AEditor.Font.Color := clBlack;
  AEditor.Gutter.Color := clWhite;
  AEditor.Gutter.Gradient := False;
  AEditor.Gutter.BorderStyle := gbsNone;
  AEditor.Gutter.ShowLineNumbers := True;
  AEditor.Gutter.UseFontStyle := AGutterFontStyle;
  AEditor.Gutter.Font.Color := clBlack;
  AEditor.Lines.Text := 'WMwm SOS 8069 /\/\'#13#10'illicit kxvz'#13#10'(){}[]';
end;

// Paints the editor and counts pixels from ALeft up to but not including ARight.
function CountPixels(AEditor: TSynEdit; ALeft, ARight: Integer): TPixelCount;
var
  Bmp: Vcl.Graphics.TBitmap;
  Pixel: PRGBQuad;
begin
  Result := Default(TPixelCount);
  AEditor.HandleNeeded;
  Bmp := Vcl.Graphics.TBitmap.Create;
  try
    Bmp.PixelFormat := pf32bit;
    Bmp.SetSize(AEditor.Width, AEditor.Height);
    AEditor.PaintTo(Bmp.Canvas, 0, 0);
    for var Y := 0 to Bmp.Height - 1 do
    begin
      Pixel := Bmp.ScanLine[Y];
      Inc(Pixel, ALeft);
      for var X := ALeft to ARight - 1 do
      begin
        if (Pixel.rgbRed <> Pixel.rgbGreen) or (Pixel.rgbGreen <> Pixel.rgbBlue) then
          Inc(Result.Coloured)
        else if Pixel.rgbRed = 0 then
          Inc(Result.Black)
        else if Pixel.rgbRed <> 255 then
          Inc(Result.Grey);
        Inc(Pixel);
      end;
    end;
  finally
    Bmp.Free;
  end;
end;

type
  /// <summary>Asserts the pixels of one part of a painted editor.</summary>
  /// <param name="APixels">The pixel counts of that part.</param>
  /// <param name="AWhere">The part and gutter setting, for the failure message.</param>
  TPixelCheck = reference to procedure(const APixels: TPixelCount; const AWhere: string);

// Paints an editor of the given quality with both gutter font settings and hands text and gutter to ACheck.
procedure ForTextAndGutter(AQuality: TFontQuality; const ACheck: TPixelCheck);
var
  Form: TForm;
  Ed: TSynEdit;
begin
  for var OwnFont in [False, True] do
  begin
    Form := TForm.CreateNew(nil);
    try
      Ed := TSynEdit.Create(Form);
      Ed.Parent := Form;
      PrepareEditor(Ed, OwnFont);
      Ed.FontQuality := AQuality;
      ACheck(CountPixels(Ed, Ed.GutterWidth, Ed.Width), 'text, UseFontStyle ' + BoolToStr(OwnFont, True));
      ACheck(CountPixels(Ed, 0, Ed.GutterWidth), 'line numbers, UseFontStyle ' + BoolToStr(OwnFont, True));
    finally
      Form.Free;
    end;
  end;
end;

{ TFontQualityTests }

procedure TFontQualityTests.SetValue_IsKept;
var
  Ed: TSynEdit;
begin
  Ed := TSynEdit.Create(nil);
  try
    Assert.AreEqual(TFontQuality.fqClearTypeNatural, Ed.FontQuality, 'default');
    for var Quality := Low(TFontQuality) to High(TFontQuality) do
    begin
      Ed.FontQuality := Quality;
      Assert.AreEqual(Quality, Ed.FontQuality, 'FontQuality');
      Assert.AreEqual(Quality, Ed.Font.Quality, 'Font.Quality');
      Assert.AreEqual(Quality, Ed.Gutter.Font.Quality, 'Gutter.Font.Quality');
    end;
  finally
    Ed.Free;
  end;
end;

procedure TFontQualityTests.Value_SurvivesStreaming;
var
  Source, Target: TSynEdit;
  Stream: TMemoryStream;
begin
  Stream := TMemoryStream.Create;
  Source := TSynEdit.Create(nil);
  Target := TSynEdit.Create(nil);
  try
    Source.FontQuality := fqAntialiased;
    Stream.WriteComponent(Source);
    Stream.Position := 0;
    Stream.ReadComponent(Target);
    Assert.AreEqual(TFontQuality.fqAntialiased, Target.FontQuality);
  finally
    Target.Free;
    Source.Free;
    Stream.Free;
  end;
end;

procedure TFontQualityTests.Default_DrawsClearType;
begin
  ForTextAndGutter(fqClearTypeNatural,
    procedure(const APixels: TPixelCount; const AWhere: string)
    begin
      Assert.IsTrue(APixels.Coloured > 0, 'ClearType leaves coloured pixels: ' + AWhere);
    end);
end;

procedure TFontQualityTests.Antialiased_DrawsGreysOnly;
begin
  ForTextAndGutter(fqAntialiased,
    procedure(const APixels: TPixelCount; const AWhere: string)
    begin
      Assert.AreEqual(0, APixels.Coloured, 'coloured pixels: ' + AWhere);
      Assert.IsTrue(APixels.Grey > 0, 'greyscale smoothing leaves greys: ' + AWhere);
    end);
end;

procedure TFontQualityTests.NonAntialiased_DrawsBlackAndWhiteOnly;
begin
  ForTextAndGutter(fqNonAntialiased,
    procedure(const APixels: TPixelCount; const AWhere: string)
    begin
      Assert.AreEqual(0, APixels.Coloured, 'coloured pixels: ' + AWhere);
      Assert.AreEqual(0, APixels.Grey, 'grey pixels: ' + AWhere);
      Assert.IsTrue(APixels.Black > 0, 'text was drawn: ' + AWhere);
    end);
end;

procedure TFontQualityTests.TwoEditors_KeepTheirOwnQuality;
var
  Form: TForm;
  Plain, Smooth: TSynEdit;
begin
  Form := TForm.CreateNew(nil);
  try
    Plain := TSynEdit.Create(Form);
    Plain.Parent := Form;
    PrepareEditor(Plain, True);
    Smooth := TSynEdit.Create(Form);
    Smooth.Parent := Form;
    PrepareEditor(Smooth, True);
    Plain.FontQuality := fqAntialiased;
    for var Round := 1 to 2 do
    begin
      Assert.AreEqual(0, CountPixels(Plain, 0, Plain.Width).Coloured, 'greyscale editor');
      Assert.IsTrue(CountPixels(Smooth, 0, Smooth.Width).Coloured > 0, 'ClearType editor painted after it');
    end;
  finally
    Form.Free;
  end;
end;

procedure TFontQualityTests.ChangeWhileZoomed_KeepsTheOriginalSize;
var
  Form: TForm;
  Ed: TSynEdit;
  Original: Integer;
  OriginalGutter: Integer;
begin
  Form := TForm.CreateNew(nil);
  try
    Ed := TSynEdit.Create(Form);
    Ed.Parent := Form;
    PrepareEditor(Ed, True);
    Original := Ed.Font.Size;
    OriginalGutter := Ed.Gutter.Font.Size;
    Ed.Zoom(4);
    Assert.AreEqual(Original + 4, Ed.Font.Size, 'zoomed');
    Ed.FontQuality := fqAntialiased;
    Assert.AreEqual(Original + 4, Ed.Font.Size, 'still zoomed');
    Ed.ZoomReset;
    Assert.AreEqual(Original, Ed.Font.Size, 'zoom reset');
    Assert.AreEqual(OriginalGutter, Ed.Gutter.Font.Size, 'zoom reset, gutter');
  finally
    Form.Free;
  end;
end;

procedure TFontQualityTests.ChangeWhileWrapped_WrapsAgain;
const
  // OCR A Extended at 14 points was the only one of 558 monospaced font and size pairs measured on
  // 2026-12-24 whose letters differ in width between the two qualities.  Where it is not installed
  // the editor falls back to its default font, and this test then proves nothing about the wrap.
  CFonts: array [0..2] of string = ('OCR A Extended', 'Consolas', 'Courier New');
var
  Form: TForm;
  Changed, Fresh: TSynEdit;

  function ScrollMax(AEditor: TSynEdit): Integer;
  var
    Info: TScrollInfo;
  begin
    Info := Default(TScrollInfo);
    Info.cbSize := SizeOf(Info);
    Info.fMask := SIF_RANGE;
    Assert.IsTrue(GetScrollInfo(AEditor.Handle, SB_VERT, Info), 'GetScrollInfo');
    Result := Info.nMax;
  end;

  function NewEditor(const AFont: string; ASize: Integer): TSynEdit;
  begin
    Result := TSynEdit.Create(Form);
    Result.Parent := Form;
    PrepareEditor(Result, True);
    Result.Font.Name := AFont;
    Result.Font.Size := ASize;
    Result.ScrollBars := ssVertical;
    Result.Lines.Text := StringOfChar('m', 2000);
    Result.HandleNeeded;
  end;

begin
  for var FontName in CFonts do
    for var Size := 7 to 16 do
    begin
      Form := TForm.CreateNew(nil);
      try
        Changed := NewEditor(FontName, Size);
        Changed.WordWrap := True;
        Changed.FontQuality := fqAntialiased;
        Fresh := NewEditor(FontName, Size);
        Fresh.FontQuality := fqAntialiased;
        Fresh.WordWrap := True;
        Assert.AreEqual(Fresh.DisplayRowCount, Changed.DisplayRowCount, Format('rows, %s %d', [FontName, Size]));
        Assert.IsTrue(ScrollMax(Fresh) > 1, 'the scroll bar has a range');
        Assert.AreEqual(ScrollMax(Fresh), ScrollMax(Changed), Format('scroll range, %s %d', [FontName, Size]));
      finally
        Form.Free;
      end;
    end;
end;

procedure TFontQualityTests.Printing_KeepsClearTypeNatural;
var
  Ed: TSynEdit;
  Print: TSynEditPrint;
begin
  Ed := TSynEdit.Create(nil);
  Print := TSynEditPrint.Create(nil);
  try
    Ed.FontQuality := fqAntialiased;
    Print.SynEdit := Ed;
    Assert.AreEqual(TFontQuality.fqClearTypeNatural, Print.Font.Quality);
  finally
    Print.Free;
    Ed.Free;
  end;
end;

initialization
  TDUnitX.RegisterTestFixture(TFontQualityTests);

end.
