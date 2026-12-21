#!/usr/bin/perl -w
###############################################################################
# readme2md.pl: converts a MIOS32 plain text README.txt to Markdown
#
# Usage:
#    readme2md.pl [--title <text>] <README.txt> > README.md
#    readme2md.pl [--title <text>] --in-place <file>
#
#    --title <text>  "# <text>" for a README without a title (the title is
#                    otherwise taken from the file: first underlined line)
#    --in-place      overwrite <file> with the result; use this after
#                    "git mv README.txt README.md" so that git keeps the
#                    history of the file
#
# Conversion of the usual MIOS32 README layout (apps/templates/app_skeleton):
#    $Id$                         -> removed (old SVN artifact)
#    Title + ==== underline       -> "# Title" (first one), later "## Title"
#    "==== / ---- / ~~~~" lines   -> removed (section separators)
#    text between two separators  -> "# Title" (if there is no title yet)
#    first text line before a
#    separator or the copyright,
#    or short + blank line        -> "# Title" (if there is no title yet)
#    "---" ... "---", "- - -" ... (commands) -> fenced code block
#    "Required tools:" after a
#    separator (line ending ":")  -> "## Required tools"
#    Copyright block              -> lines kept with hard line breaks
#    "   o item", "-> item",
#    "- item", "* item"           -> "- item", continuation lines indented
#    "1. item"                    -> kept (Markdown numbered list)
#    tables, diagrams, commands,
#    C code (#define, //, functions)
#    (tabs, aligned columns,
#    indented lines)              -> fenced code block, unchanged
#    other text                   -> paragraph (leading spaces removed)
#    <  *  `  _                   -> escaped outside of URLs and code
#    short lines (definitions),
#    lines with "->", "=", ": "
#    a line ending with ":"       -> hard line breaks ("\" at the end)
#    Latin-1 text                 -> UTF-8
#
# The script compares the words of input and output (markup removed) and
# aborts without writing if any content would be lost.
#
# Runs with the Perl of macOS and Linux (and Git for Windows / MSYS2).
###############################################################################

use strict;
use Encode ();

my $in_place = 0;
my $title;
my $file;

while( @ARGV ) {
  my $arg = shift @ARGV;
  if( $arg eq "--title" ) {
    $title = shift @ARGV;
    die "ERROR: --title expects a text\n" unless defined $title;
  } elsif( $arg eq "--in-place" ) {
    $in_place = 1;
  } elsif( $arg =~ /^-/ ) {
    die "ERROR: unknown option $arg\n";
  } else {
    die "ERROR: only one file allowed\n" if defined $file;
    $file = $arg;
  }
}
die "Usage: $0 [--title <text>] [--in-place] <README.txt>\n" unless defined $file;

open(my $in, '<:raw', $file) or die "ERROR: can't open $file: $!\n";
my $raw = do { local $/; <$in> };
close($in);

# old files are Latin-1 (Windows-1252): GitHub expects UTF-8
my $utf8 = eval { Encode::decode("UTF-8", my $copy = $raw, Encode::FB_CROAK); 1 };
$raw = Encode::encode("UTF-8", Encode::decode("cp1252", $raw)) if !$utf8;
my @orig = map { s/\s+$//; $_ } split(/\r?\n/, $raw);

# expand tabs (8 columns), remember which lines had tabs
my @had_tab;
my @lines;
foreach my $l (@orig) {
  push @had_tab, ($l =~ /\t/ ? 1 : 0);
  1 while $l =~ s/^([^\t]*)\t/$1 . (" " x (8 - length($1) % 8))/e;
  push @lines, $l;
}

# escape characters which Markdown would interpret; URLs stay as they are
sub esc {
  my ($s) = @_;
  my @parts = split(/((?:https?|ftp):\/\/[^\s<>()"']+[^\s<>()"'.,;:!?])/, $s);
  my $r = "";
  for(my $i = 0; $i < @parts; ++$i) {
    my $p = $parts[$i];
    if( $i % 2 ) {
      $r .= $p;
    } else {
      $p =~ s/([\\<*`])/\\$1/g;
      $p =~ s/(^|[^A-Za-z0-9\\])_/$1\\_/g;
      $p =~ s/^(\s*)([#>+=|])/$1\\$2/;     # would start a heading, quote, list, table
      $p =~ s/^(\s*)(-{3,4}|(?:- ){2,}-?)$/$1\\$2/;     # a single "---" would be a rule
      $r .= $p;
    }
  }
  return $r;
}

sub is_rule { my ($l) = @_; return defined $l && $l =~ /^\s*;?\s*(={3,}|-{5,}|~{3,})$/; }
sub indent  { my ($l) = @_; my ($s) = $l =~ /^(\s*)/; return length($s); }
sub is_item { my ($l) = @_; return $l =~ /^\s*(o\s|->|[-*]\s|\d+[.)]\s)/; }

# looks like a table, a diagram or a command line (keep the layout)
sub is_pre_line {
  my ($i, $base) = @_;
  my $l = $lines[$i];
  return 1 if $had_tab[$i] && $l =~ /\S {2,}\S/;
  return 1 if $l =~ /[|+]-{2,}|-{2,}[|+]|^\s*\|/;
  return 1 if $l =~ /\S {3,}\S/;
  return 1 if $l =~ /^\s*(\/\/|\/\*|\*\/|#\s*(define|include|if|ifdef|ifndef|else|endif)\b)/;   # C code
  return 1 if $l =~ /^\s*(s32|u32|u16|u8|s16|s8|void|int|unsigned|static|extern|const)\s+[*\w]+\s*\(.*\)\s*;/;   # C function
  return 1 if indent($l) >= $base + 2;
  return 0;
}

my @out;
my $title_done = 0;
my $first_text = 0;   # first line with text (no $Id, no separator)
++$first_text while $first_text < @lines && ($lines[$first_text] eq "" || $lines[$first_text] =~ /^\s*\$Id/ || is_rule($lines[$first_text]));
my $after_sep = 1;     # at the start of a section
my $ctx = "";          # "", "item", "sub"
my $item_col = -1;
my $sub_col = -1;

sub blank { push @out, "" if @out && $out[-1] ne "" }

for(my $i = 0; $i < @lines; ++$i) {
  my $line = $lines[$i];

  next if $line =~ /^\s*\$Id.*\$$/;

  if( $line eq "" ) {
    blank();
    $ctx = "" if $i+1 < @lines && $lines[$i+1] ne "" && !is_item($lines[$i+1]) && indent($lines[$i+1]) <= $item_col;
    next;
  }

  # code between two "---" lines (commands, console output)
  if( $line =~ /^\s*(?:-{3,4}|(?:- ){3,}-?)$/ ) {
    my $end = $i + 1;
    ++$end while $end < @lines && $end < $i + 80 && $lines[$end] !~ /^\s*(?:-{3,4}|(?:- ){3,}-?)$/;
    if( $end < @lines && $lines[$end] =~ /^\s*(?:-{3,4}|(?:- ){3,}-?)$/ ) {
      my @code = @lines[$i+1 .. $end-1];
      my $min = 1000;
      foreach (grep { $_ ne "" } @code) { my $n = indent($_); $min = $n if $n < $min; }
      blank();
      push @out, "```", (map { $_ eq "" ? "" : substr($_, $min) } @code), "```", "";
      $i = $end;
      $ctx = "";
      next;
    }
  }

  # the first text line is the title if a separator or the copyright follows,
  # or a blank line follows a short line ("SID Testtone generator")
  if( !$title_done && $i == $first_text && $line !~ m{https?://|www\.} ) {
    my $nx = $i + 1; ++$nx while $nx < @lines && $lines[$nx] eq "";
    (my $t = $line) =~ s/^\s+//;
    # title in two lines, then a blank line and a separator
    if( $i + 3 < @lines && $lines[$i+1] ne "" && !is_rule($lines[$i+1]) && $lines[$i+2] eq "" ) {
      my $ny = $i + 2; ++$ny while $ny < @lines && $lines[$ny] eq "";
      if( $ny < @lines && is_rule($lines[$ny]) ) {
        (my $t2 = $lines[$i+1]) =~ s/^\s+//;
        blank();
        push @out, "# " . esc("$t $t2"), "";
        $title_done = 1;
        $after_sep = 0;
        ++$i;
        next;
      }
    }
    if( ($nx > $i + 1 && $nx < @lines && is_rule($lines[$nx])) ||
        ($i + 1 < @lines && $lines[$i+1] =~ /^\s*Copyright\b/i) ||
        ($i + 1 < @lines && $lines[$i+1] eq "" && $nx < @lines && length($t) < 70 && $t !~ /[.:,;]$/ && !is_item($line)) ) {
      blank();
      push @out, "# " . esc($t), "";
      $title_done = 1;
      $after_sep = 0;
      next;
    }
  }

  # title between two separators (blank lines around it)
  my $pn = $i - 1; --$pn while $pn >= 0 && $lines[$pn] eq "";
  my $nn = $i + 1; ++$nn while $nn < @lines && $lines[$nn] eq "";
  if( !$title_done && $pn >= 0 && is_rule($lines[$pn]) && $nn < @lines && is_rule($lines[$nn]) && !is_rule($line) ) {
    (my $t = $line) =~ s/^\s+//;
    blank();
    push @out, "# " . esc($t), "";
    $title_done = 1;
    $after_sep = 0;
    next;
  }

  # heading: text with an underline, preceded by a blank line or separator
  my $prev = $i > 0 ? $lines[$i-1] : "";
  if( is_rule($lines[$i+1]) && !is_rule($line) && ($prev eq "" || is_rule($prev) || $prev =~ /^\s*\$Id/) ) {
    blank();
    (my $t = $line) =~ s/^\s+//;
    push @out, ($title_done ? "## " : "# ") . esc($t), "";
    $title_done = 1;
    ++$i;
    $ctx = "";
    $after_sep = 1;
    next;
  }

  # separator
  if( is_rule($line) ) {
    blank();
    $ctx = "";
    $after_sep = 1;
    next;
  }

  # section heading: "Required tools:" directly after a separator
  if( $after_sep && $line =~ /^(\S[^:]{0,48}):$/ && $line !~ /https?:/ ) {
    blank();
    push @out, "## " . esc($1), "";
    $ctx = "";
    $after_sep = 0;
    next;
  }
  $after_sep = 0;

  my $col = indent($line);
  (my $text = $line) =~ s/^\s+//;

  # copyright block: keep the lines
  if( $text =~ /^Copyright\b/i && $ctx eq "" ) {
    blank();
    my @blk = ($text);
    while( $i+1 < @lines && $lines[$i+1] ne "" && !is_rule($lines[$i+1]) && $lines[$i+1] !~ /^\s*(?:-{3,4}|(?:- ){3,}-?)$/ ) {
      ++$i;
      (my $t = $lines[$i]) =~ s/^\s+//;
      push @blk, $t;
    }
    for(my $k = 0; $k < @blk; ++$k) {
      push @out, esc($blk[$k]) . ($k < $#blk ? "\\" : "");
    }
    blank();
    next;
  }

  # list items
  if( $text =~ /^(?:o\s+|->\s*|[-*]\s+)(.*)/ || $text =~ /^(\d+[.)]\s+.*)/ ) {
    my $t = $1;
    my $numbered = $text =~ /^\d+[.)]\s/;
    my $marker = $numbered ? "" : "- ";
    my $body = $numbered ? ($t =~ /^(\d+[.)]\s+)(.*)/ ? $1 . esc($2) : $t) : ($t =~ /^((?:https?|ftp):\/\/\S+)$/ ? "<$1>" : esc($t));
    if( ($ctx eq "item" || $ctx eq "sub") && $col > $item_col ) {
      push @out, "  " . $marker . $body;
      $ctx = "sub";
      $sub_col = $col;
    } else {
      blank() if $ctx eq "";
      push @out, $marker . $body;
      $ctx = "item";
      $item_col = $col;
    }
    next;
  }

  # continuation of a list item
  if( ($ctx eq "item" || $ctx eq "sub") && $col > $item_col && $line !~ /^\s*(?:-{3,4}|(?:- ){3,}-?)$/ && !is_pre_line($i, $col) ) {
    push @out, ($ctx eq "sub" && $col > $sub_col ? "    " : "  ") . esc($text);
    next;
  }

  # block of text up to the next blank line: paragraph or code
  $ctx = "";
  my @blk = ($i);
  while( $i+1 < @lines && $lines[$i+1] ne "" && !is_rule($lines[$i+1]) && !is_rule($lines[$i+2] // "") && $lines[$i+1] !~ /^\s*(?:-{3,4}|(?:- ){3,}-?)$/ && !is_item($lines[$i+1]) ) {
    push @blk, ++$i;
  }
  my $base = indent($lines[$blk[0]]);
  my @pre = map { is_pre_line($_, $base) } @blk;
  # short lines: a list of definitions rather than a wrapped paragraph
  my @prose = map { $lines[$blk[$_]] } grep { !$pre[$_] } 0..$#blk;
  my $len = 0; $len += length($_) foreach @prose;
  my $short = @prose >= 2 && ($len / @prose < 50 || !grep { !/->|=|: |\|/ } @prose);
  # a block with indented lines below an introducing line: the indented part is code
  my $k = 0;
  while( $k < @blk ) {
    if( !$pre[$k] && !($base >= 4) ) {
      blank() if !@out || $out[-1] =~ /^```/;
      (my $t = $lines[$blk[$k]]) =~ s/^\s+//;
      # keep the line break after short lines (definitions) and after "...:"
      my $next_prose = $k+1 < @blk && !$pre[$k+1];
      my $cont = $next_prose && $lines[$blk[$k+1]] =~ /^\s*[a-z]/ && $t !~ /[.:;!?)]$/;   # wrapped sentence
      my $br = $next_prose && !$cont && ($short || $t =~ /:$/) ? "\\" : "";
      push @out, esc($t) . $br;
      ++$k;
    } else {
      blank();
      my @code;
      while( $k < @blk && ($pre[$k] || $base >= 4 || ($k+1 < @blk && $pre[$k+1])) ) {
        push @code, $lines[$blk[$k]];
        ++$k;
      }
      my $min = 1000;
      foreach (@code) { my $n = indent($_); $min = $n if $n < $min; }
      push @out, "```", (map { substr($_, $min) } @code), "```", "";
    }
  }
}

# a README without a title
if( !$title_done ) {
  die "ERROR: $file has no title, please specify one with --title\n" unless defined $title;
  unshift @out, "# " . esc($title), "";
} elsif( defined $title ) {
  die "ERROR: $file already has a title, --title isn't needed\n";
}

# remove double and trailing blank lines
my @md;
foreach my $l (@out) {
  next if $l eq "" && (!@md || $md[-1] eq "");
  push @md, $l;
}
pop @md while @md && $md[-1] eq "";

# safety check: the words must be identical
sub norm {
  my @w;
  foreach my $w (@_) {
    $w =~ s/^[<(]+//; $w =~ s/[>):\\]+$//;
    push @w, $w if $w ne "";
  }
  return @w;
}
sub words_txt {
  my @w;
  foreach my $orig (@_) {
    my $l = $orig;
    next if $l =~ /^\s*\$Id.*\$$/;
    next if is_rule($l);
    next if $l =~ /^\s*(?:-{3,4}|(?:- ){3,}-?)$/;
    $l =~ s/^\s*(o\s+|->\s*|[-*]\s+)//;
    push @w, split(/\s+/, $l);
  }
  return norm(@w);
}
sub words_md {
  my @w;
  my $code = 0;
  shift if defined $title;   # skip the added title
  shift if defined $title;
  foreach my $orig (@_) {
    my $l = $orig;
    if( $l =~ /^```$/ ) { $code = !$code; next; }
    if( !$code ) {
      next if $l =~ /^\\?(?:-{3,4}|(?:- ){2,}-?)$/;
      $l =~ s/^#+ //;
      $l =~ s/^\s*-\s+//;
      $l =~ s/\\(.)/$1/g;
    }
    push @w, split(/\s+/, $l);
  }
  return norm(@w);
}
my @a = words_txt(@lines);
my @b = words_md(@md);
for(my $i = 0; $i < @a || $i < @b; ++$i) {
  if( !defined $a[$i] || !defined $b[$i] || $a[$i] ne $b[$i] ) {
    die sprintf("ERROR: $file: content check failed at word %d: '%s' vs '%s' - nothing written\n",
                $i, $a[$i] // "<end>", $b[$i] // "<end>");
  }
}

my $result = join("\n", @md) . "\n";
if( $in_place ) {
  open(my $o, '>:raw', $file) or die "ERROR: can't write $file: $!\n";
  print $o $result;
  close($o);
} else {
  binmode(STDOUT, ':raw');
  print $result;
}
