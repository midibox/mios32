#!/usr/bin/perl -w
###############################################################################
# changelog2md.pl: converts a MIOS32 plain text CHANGELOG.txt to Markdown
#
# Usage:
#    changelog2md.pl [--title <text>] <CHANGELOG.txt> > CHANGELOG.md
#    changelog2md.pl [--title <text>] --in-place <file>
#
#    --title <text>  first line of the document: "# <text>"
#                    (default: "Change Log")
#    --in-place      overwrite <file> with the result; use this after
#                    "git mv CHANGELOG.txt CHANGELOG.md" so that git keeps the
#                    history of the file
#
# Conversion of the usual MIOS32 changelog layout:
#    $Id$                       -> removed (old SVN artifact)
#    Title + ~~~~ underline     -> "## Title"
#    "   o item"                -> "- item", continuation lines indented by 2
#    "     - sub item"          -> "  - sub item", continuation indented by 4
#    "-------" separator        -> "---"
#    other text                 -> paragraph (leading spaces removed)
#    <  *  _                    -> escaped, so that Markdown keeps them
#
# The script compares the words of input and output (markup removed) and
# aborts without writing if any content would be lost.
#
# Runs with the Perl of macOS and Linux (and Git for Windows / MSYS2).
###############################################################################

use strict;

my $title = "Change Log";
my $in_place = 0;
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
die "Usage: $0 [--title <text>] [--in-place] <CHANGELOG.txt>\n" unless defined $file;

open(my $in, '<:raw', $file) or die "ERROR: can't open $file: $!\n";
my @lines = map { s/\r?\n$//; s/\s+$//; $_ } <$in>;
close($in);

# escape characters which Markdown would interpret
sub esc {
  my ($s) = @_;
  $s =~ s/([\\<*`])/\\$1/g;
  $s =~ s/(^|[^A-Za-z0-9])_/$1\\_/g;
  return $s;
}

my @out = ("# " . esc($title), "");
my $ctx = "";          # "" (paragraph), "item", "sub", "quote"
my $item_col = -1;     # indentation of the "o" of the current item
my $sub_col = -1;      # indentation of the "-" of the current sub item

sub blank { push @out, "" if @out && $out[-1] ne "" }

for(my $i = 0; $i < @lines; ++$i) {
  my $line = $lines[$i];

  next if $line =~ /^\s*\$Id.*\$$/;

  if( $line eq "" ) {
    blank();
    next;
  }

  # heading: text with a ~~~ or === underline
  if( $i+1 < @lines && $lines[$i+1] =~ /^\s*(~{3,}|={3,})$/ ) {
    blank();
    (my $t = $line) =~ s/^\s+//;
    push @out, "## " . esc($t), "";
    ++$i;
    $ctx = "";
    next;
  }

  # separator
  if( $line =~ /^\s*-{3,}$/ ) {
    blank();
    push @out, "---", "";
    $ctx = "";
    next;
  }

  my ($ind) = $line =~ /^(\s*)/;
  my $col = length($ind);
  (my $text = $line) =~ s/^\s+//;

  # quoted forum posts
  if( $text =~ /^>/ ) {
    blank() if $ctx ne "quote";
    $text =~ s/^((?:>\s?)+)(.*)/$1 . esc($2)/e;
    push @out, $text;
    $ctx = "quote";
    next;
  }

  # item
  if( $text =~ /^o\s+(.*)/ ) {
    blank() if $ctx eq "" || $ctx eq "quote";
    push @out, "- " . esc($1);
    $ctx = "item";
    $item_col = $col;
    next;
  }

  if( $ctx eq "item" || $ctx eq "sub" ) {
    if( $col > $item_col ) {
      if( $text =~ /^([-+*])\s+(.*)/ ) {
        push @out, "  - " . esc($2);
        $ctx = "sub";
        $sub_col = $col;
      } elsif( $ctx eq "sub" && $col > $sub_col ) {
        push @out, "    " . esc($text);
      } else {
        push @out, "  " . esc($text);
        $ctx = "item";
      }
      next;
    }
    blank();   # less indented: the item has ended
  } elsif( $ctx eq "quote" ) {
    blank();
  }

  # plain paragraph text (a leading list marker stays a list)
  $ctx = "";
  if( $text =~ /^([-+*])\s+(.*)/ ) {
    push @out, "- " . esc($2);
  } else {
    push @out, esc($text);
  }
}

# remove double and trailing blank lines
my @md;
foreach my $l (@out) {
  next if $l eq "" && (!@md || $md[-1] eq "");
  push @md, $l;
}
pop @md while @md && $md[-1] eq "";

# safety check: the words must be identical
sub words_txt {
  my @w;
  for(my $i = 0; $i < @_; ++$i) {
    my $l = $_[$i];
    next if $l =~ /^\s*\$Id.*\$$/;
    next if $l =~ /^\s*(~{3,}|={3,}|-{3,})$/;
    $l =~ s/^\s*o\s+//;
    $l =~ s/^\s*[-+*]\s+//;
    push @w, split(/\s+/, $l);
  }
  return grep { $_ ne "" } @w;
}
sub words_md {
  my @w;
  for(my $i = 1; $i < @_; ++$i) {   # skip the "# title" line
    my $l = $_[$i];
    next if $l =~ /^---$/;
    $l =~ s/^## //;
    $l =~ s/^\s*-\s+//;
    $l =~ s/\\(.)/$1/g;
    push @w, split(/\s+/, $l);
  }
  return grep { $_ ne "" } @w;
}
my @a = words_txt(@lines);
my @b = words_md(@md);
for(my $i = 0; $i < @a || $i < @b; ++$i) {
  if( !defined $a[$i] || !defined $b[$i] || $a[$i] ne $b[$i] ) {
    die sprintf("ERROR: content check failed at word %d: '%s' vs '%s' - nothing written\n",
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
