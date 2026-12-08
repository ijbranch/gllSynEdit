{-------------------------------------------------------------------------------
The contents of this file are subject to the Mozilla Public License
Version 1.1 (the "License"); you may not use this file except in compliance
with the License. You may obtain a copy of the License at
http://www.mozilla.org/MPL/

Software distributed under the License is distributed on an "AS IS" basis,
WITHOUT WARRANTY OF ANY KIND, either express or implied. See the License for
the specific language governing rights and limitations under the License.

Fenced code blocks in TSynMarkdownSyn: where a block ends.

Upstream 2c08ba3 (PR #375, merged as d3e5ea3) matches the closing fence against
the line with trailing white space and control characters trimmed.  Before it,
the regex's [ \t]*$ (with PCRE's line-end handling) let only tab, LF, VT, FF
and CR follow a closing fence: any other control character (#1-#8, #14-#31,
the DOS end-of-file mark #26 among them) left the block open, and every
following line was coloured as code.  Measured by probing #0..#32 on the
pre-fix code, 2026-12-09.
-------------------------------------------------------------------------------}

unit TestMarkdownFence;

interface

uses
  DUnitX.TestFramework;

type
  /// <summary>Where TSynMarkdownSyn ends a fenced code block.</summary>
  [TestFixture]
  TMarkdownFenceTests = class
  public
    /// <summary>
    ///   Proves a closing fence followed by spaces, a tab, a form feed or a
    ///   vertical tab ends the block: the cases the code already handled before
    ///   upstream 2c08ba3, kept so the change cannot lose them.
    /// </summary>
    [Test] procedure ClosingFenceWithTrailingBlanks_EndsBlock;
    /// <summary>
    ///   Proves a closing fence followed by another control character (#26,
    ///   the DOS end-of-file mark; #8; #1) ends the block.  Red before upstream
    ///   2c08ba3: the block stayed open, so the rest of the document was
    ///   highlighted as code.
    /// </summary>
    [Test] procedure ClosingFenceWithTrailingControlChar_EndsBlock;
    /// <summary>
    ///   Proves a fence followed by text is not a closing fence, so the tests
    ///   above cannot pass by every fence-like line ending the block.
    /// </summary>
    [Test] procedure FenceFollowedByText_DoesNotEndBlock;
  end;

implementation

uses
  SynHighlighterMarkdown;

/// <summary>Scans Lines with one highlighter, carrying the range from line to line.</summary>
/// <param name="Lines">The document, one element a line.</param>
/// <returns>True when the range after the last line is the initial (no open block) range.</returns>
function EndsOutsideBlock(const Lines: TArray<string>): Boolean;
begin
  var Initial: Pointer;
  var Syn := TSynMarkdownSyn.Create(nil);
  try
    Syn.ResetRange;
    Initial := Syn.GetRange;
    for var I := 0 to High(Lines) do
    begin
      Syn.SetLine(Lines[I], I);
      while not Syn.GetEol do
        Syn.Next;
    end;
    Result := Syn.GetRange = Initial;
  finally
    Syn.Free;
  end;
end;

procedure TMarkdownFenceTests.ClosingFenceWithTrailingBlanks_EndsBlock;
begin
  Assert.IsTrue(EndsOutsideBlock(['```', 'code', '```  ' + #9]), 'backtick fence with trailing blanks');
  Assert.IsTrue(EndsOutsideBlock(['~~~', 'code', '~~~ ']), 'tilde fence with a trailing space');
  Assert.IsTrue(EndsOutsideBlock(['```', 'code', '```' + #12]), 'backtick fence then a form feed');
  Assert.IsTrue(EndsOutsideBlock(['~~~', 'code', '~~~' + #11]), 'tilde fence then a vertical tab');
end;

procedure TMarkdownFenceTests.ClosingFenceWithTrailingControlChar_EndsBlock;
begin
  Assert.IsTrue(EndsOutsideBlock(['```', 'code', '```' + #26]), 'backtick fence then a DOS end-of-file mark (#26)');
  Assert.IsTrue(EndsOutsideBlock(['~~~', 'code', '~~~ ' + #8]), 'tilde fence then a space and a backspace (#8)');
  Assert.IsTrue(EndsOutsideBlock(['```', 'code', '```' + #1]), 'backtick fence then #1');
end;

procedure TMarkdownFenceTests.FenceFollowedByText_DoesNotEndBlock;
begin
  Assert.IsFalse(EndsOutsideBlock(['```', 'code', '``` x']), 'a fence with text after it is not a closing fence');
  Assert.IsFalse(EndsOutsideBlock(['```', 'code']), 'an unclosed block stays open');
end;

initialization
  TDUnitX.RegisterTestFixture(TMarkdownFenceTests);

end.
